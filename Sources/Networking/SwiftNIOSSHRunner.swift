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
            return "Không kết nối được SSH: \(detail)"
        case .commandFailed(let code, let stderr):
            return "Lệnh SSH lỗi (\(code)): \(stderr)"
        }
    }
}

final class SwiftNIOSSHCommandRunner: SSHCommandExecuting, @unchecked Sendable {
    private let keyStore: KeychainKeyStore
    private let connectTimeout: TimeAmount
    private let commandTimeout: TimeAmount

    init(
        keyStore: KeychainKeyStore,
        connectTimeout: TimeAmount = .seconds(4),
        commandTimeout: TimeAmount = .seconds(15)
    ) {
        self.keyStore = keyStore
        self.connectTimeout = connectTimeout
        self.commandTimeout = commandTimeout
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

        let group = NIOTSEventLoopGroup(loopCount: 1)
        defer {
            Task {
                try? await group.shutdownGracefully()
            }
        }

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
        let outputBox = CommandOutputBox()

        // Hết giờ thì đóng kết nối để các await bên dưới được giải phóng, tránh treo vô hạn
        // (nếu treo, nút làm mới bị khóa và semaphore không bao giờ được trả).
        let deadline = channel.eventLoop.scheduleTask(in: commandTimeout) {
            outputBox.markTimedOut()
            channel.close(promise: nil)
        }
        defer {
            deadline.cancel()
            Task {
                try? await channel.close().get()
            }
        }

        // createChannel phải được gọi từ event loop của kết nối, nên đi qua flatMap.
        let childChannel: Channel = try await channel.pipeline.handler(type: NIOSSHHandler.self)
            .flatMap { sshHandler -> EventLoopFuture<Channel> in
                let childPromise = channel.eventLoop.makePromise(of: Channel.self)
                sshHandler.createChannel(childPromise, channelType: .session) { (child: Channel, channelType: SSHChannelType) in
                    guard channelType == .session else {
                        return child.eventLoop.makeFailedFuture(SSHRunnerError.connectionFailed("Channel type không hợp lệ."))
                    }
                    return child.eventLoop.makeCompletedFuture {
                        try child.pipeline.syncOperations.addHandler(
                            ExecChannelHandler(command: command, outputBox: outputBox)
                        )
                    }
                }
                return childPromise.futureResult
            }
            .get()
        try await childChannel.closeFuture.get()

        let snapshot = outputBox.snapshot()
        if snapshot.timedOut {
            throw SSHRunnerError.connectionFailed("Hết thời gian chờ phản hồi SSH.")
        }
        if let code = snapshot.exitCode, code != 0 {
            throw SSHRunnerError.commandFailed(exitCode: code, stderr: snapshot.stderr)
        }
        return snapshot.stdout
    }
}

private final class Ed25519AuthDelegate: NIOSSHClientUserAuthenticationDelegate, @unchecked Sendable {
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

private final class PermissiveHostKeyDelegate: NIOSSHClientServerAuthenticationDelegate, @unchecked Sendable {
    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        validationCompletePromise.succeed(())
    }
}

private final class CommandOutputBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stdoutData = Data()
    private var stderrData = Data()
    private var exitCode: Int?
    private var timedOut = false

    func markTimedOut() { lock.lock(); timedOut = true; lock.unlock() }
    func appendStdout(_ d: Data) { lock.lock(); stdoutData.append(d); lock.unlock() }
    func appendStderr(_ d: Data) { lock.lock(); stderrData.append(d); lock.unlock() }
    func setExitCode(_ c: Int) { lock.lock(); exitCode = c; lock.unlock() }

    func snapshot() -> (stdout: String, stderr: String, exitCode: Int?, timedOut: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (
            String(decoding: stdoutData, as: UTF8.self),
            String(decoding: stderrData, as: UTF8.self),
            exitCode,
            timedOut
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
            let code = Self.extractExitCode(from: status) ?? 0
            outputBox.setExitCode(code)
        }
        context.fireUserInboundEventTriggered(event)
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        outputBox.setExitCode(-1)
        outputBox.appendStderr(Data(error.localizedDescription.utf8))
        context.close(promise: nil)
    }

    private static func extractExitCode(from status: Any) -> Int? {
        for child in Mirror(reflecting: status).children {
            if let v = child.value as? Int { return v }
            if let v = child.value as? UInt32 { return Int(v) }
        }
        return nil
    }
}
