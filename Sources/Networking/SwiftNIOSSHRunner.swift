import CryptoKit
import Foundation
import NIOCore
import NIOSSH
import NIOTransportServices

protocol SSHCommandExecuting: Sendable {
    func runCommand(_ command: String, host: String, port: Int, username: String, keyID: String) async throws -> String
}

enum SSHRunnerError: Error, LocalizedError {
    case connectionFailed(String)
    case commandFailed(exitCode: Int, stderr: String)

    var errorDescription: String? {
        switch self {
        case .connectionFailed(let detail):
            return "KhÃ´ng káº¿t ná»‘i Ä‘Æ°á»£c SSH: \(detail)"
        case .commandFailed(let code, let stderr):
            return "Lá»‡nh SSH lá»—i (\(code)): \(stderr)"
        }
    }
}

final class SwiftNIOSSHCommandRunner: SSHCommandExecuting, @unchecked Sendable {
    private let keyStore: KeychainKeyStore
    private let connectTimeout: TimeAmount

    init(keyStore: KeychainKeyStore, connectTimeout: TimeAmount = .seconds(4)) {
        self.keyStore = keyStore
        self.connectTimeout = connectTimeout
    }

    func runCommand(
        _ command: String,
        host: String,
        port: Int,
        username: String,
        keyID: String
    ) async throws -> String {
        let curveKey = try keyStore.loadPrivateKey(keyID: keyID)
        let nioPrivateKey = NIOSSHPrivateKey(ed25519Key: curveKey)

        let group = NIOTSLegacyClientEventLoopGroup(loopCount: 1)
        defer { try? group.syncShutdownGracefully() }

        let authDelegate = Ed25519AuthDelegate(username: username, privateKey: nioPrivateKey)
        let serverAuthDelegate = PermissiveHostKeyDelegate()

        let bootstrap = NIOTSConnectionBootstrap(group: group)
            .connectTimeout(connectTimeout)
            .channelInitializer { channel in
                channel.eventLoop.makeCompletedFuture {
                    let sshHandler = NIOSSHHandler(
                        role: .client(
                            .init(
                                userAuthDelegate: authDelegate,
                                serverAuthDelegate: serverAuthDelegate
                            )
                        ),
                        allocator: channel.allocator,
                        inboundChildChannelInitializer: nil
                    )
                    try channel.pipeline.syncOperations.addHandler(sshHandler)
                }
            }

        let channel = try await bootstrap.connect(host: host, port: port).get()
        defer { try? channel.close().wait() }

        let sshHandler = try await channel.pipeline.handler(type: NIOSSHHandler.self).get()
        let outputBox = CommandOutputBox()

        let childChannel = try await sshHandler.createChannel(nil, channelType: .session) { child, _ in
            child.eventLoop.makeCompletedFuture {
                try child.pipeline.syncOperations.addHandler(
                    ExecChannelHandler(command: command, outputBox: outputBox)
                )
            }
        }.get()

        try await childChannel.closeFuture.get()

        let snapshot = outputBox.snapshot()
        if let code = snapshot.exitCode, code != 0 {
            throw SSHRunnerError.commandFailed(exitCode: code, stderr: snapshot.stderr)
        }
        return snapshot.stdout
    }
}

private final class Ed25519AuthDelegate: NIOSSHClientUserAuthenticationDelegate {
    private let username: String
    private let privateKey: NIOSSHPrivateKey
    private var attempted = false

    init(username: String, privateKey: NIOSSHPrivateKey) {
        self.username = username
        self.privateKey = privateKey
    }

    func nextAuthenticationType(
        availableMethods: NIOSSHAvailableUserAuthenticationMethods,
        nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
    ) {
        if availableMethods.contains(.publicKey) && !attempted {
            attempted = true
            nextChallengePromise.succeed(
                .init(
                    username: username,
                    serviceName: "ssh-connection",
                    offer: .privateKey(.init(privateKey: privateKey))
                )
            )
        } else {
            nextChallengePromise.succeed(nil)
        }
    }
}

private final class PermissiveHostKeyDelegate: NIOSSHClientServerAuthenticationDelegate {
    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        validationCompletePromise.succeed(())
    }
}

private final class CommandOutputBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stdoutData = Data()
    private var stderrData = Data()
    private var exitCode: Int?

    func appendStdout(_ d: Data) { lock.lock(); stdoutData.append(d); lock.unlock() }
    func appendStderr(_ d: Data) { lock.lock(); stderrData.append(d); lock.unlock() }
    func setExitCode(_ c: Int) { lock.lock(); exitCode = c; lock.unlock() }

    func snapshot() -> (stdout: String, stderr: String, exitCode: Int?) {
        lock.lock()
        defer { lock.unlock() }
        return (
            String(decoding: stdoutData, as: UTF8.self),
            String(decoding: stderrData, as: UTF8.self),
            exitCode
        )
    }
}

private final class ExecChannelHandler: ChannelInboundHandler {
    typealias InboundIn = SSHChannelData
    typealias OutboundOut = SSHChannelData

    private let command: String
    private let outputBox: CommandOutputBox

    init(command: String, outputBox: CommandOutputBox) {
        self.command = command
        self.outputBox = outputBox
    }

    func channelActive(context: ChannelHandlerContext) {
        let req = SSHChannelRequestEvent.ExecRequest(command: command, wantReply: true)
        context.triggerUserOutboundEvent(req, promise: nil)
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let payload = unwrapInboundIn(data)
        guard case .byteBuffer(var buf) = payload.data,
              let bytes = buf.readBytes(length: buf.readableBytes) else { return }
        let chunk = Data(bytes)
        if payload.type == .channel {
            outputBox.appendStdout(chunk)
        } else if payload.type == .stdErr {
            outputBox.appendStderr(chunk)
        }
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if let status = event as? SSHChannelRequestEvent.ExitStatus {
            outputBox.setExitCode(status.exitCode)
        }
        context.fireUserInboundEventTriggered(event)
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        outputBox.setExitCode(-1)
        outputBox.appendStderr(Data(error.localizedDescription.utf8))
        context.close(promise: nil)
    }
}
