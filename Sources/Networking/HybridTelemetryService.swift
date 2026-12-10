import Foundation

enum ProcNetDevParser {
    static func parse(raw: String) -> [InterfaceTrafficStat] {
        var results: [InterfaceTrafficStat] = []
        for line in raw.split(separator: "\n").dropFirst(2) {
            let parts = line.split(separator: ":")
            guard parts.count == 2 else { continue }
            let iface = parts[0].trimmingCharacters(in: .whitespaces)
            let cols = parts[1].split(whereSeparator: { $0.isWhitespace })
            guard cols.count >= 12,
                  let rxBytes = UInt64(cols[0]),
                  let rxDrop = UInt64(cols[3]),
                  let txBytes = UInt64(cols[8]),
                  let txDrop = UInt64(cols[11]) else { continue }

            results.append(
                InterfaceTrafficStat(
                    name: iface,
                    rxBytes: rxBytes,
                    txBytes: txBytes,
                    rxDropped: rxDrop,
                    txDropped: txDrop
                )
            )
        }
        return results
    }
}

final class HybridRouterTelemetryService: @unchecked Sendable {
    private let sshRunner: SSHCommandExecuting

    init(sshRunner: SSHCommandExecuting) {
        self.sshRunner = sshRunner
    }

    func collectTelemetry(
        candidates: [RouterEndpointCandidate],
        sshUsername: String,
        sshKeyID: String,
        ubusUsername: String?,
        ubusPassword: String?
    ) async throws -> (telemetry: RouterNativeTelemetry, usedEndpoint: RouterEndpointCandidate) {
        var lastError: Error = SSHRunnerError.connectionFailed("KhÃ´ng cÃ³ Ä‘Æ°á»ng káº¿t ná»‘i kháº£ dá»¥ng.")

        for endpoint in candidates {
            do {
                let rawBundle = try await sshRunner.runCommand(
                    """
                    echo "===PROC_NET_DEV==="
                    cat /proc/net/dev
                    echo "===SYSCTL==="
                    sysctl -n net.ipv4.tcp_congestion_control net.core.default_qdisc 2>/dev/null
                    echo "===FW_OFFLOAD==="
                    uci -q get firewall.@defaults[0].flow_offloading
                    uci -q get firewall.@defaults[0].flow_offloading_hw
                    echo "===UPTIME_LOAD_MEM==="
                    cat /proc/uptime /proc/loadavg 2>/dev/null
                    free -b 2>/dev/null | awk '/Mem:/ {print $2, $7}'
                    echo "===MODEL==="
                    cat /tmp/sysinfo/model 2>/dev/null || uname -m
                    echo "===HOSTNAME==="
                    uci -q get system.@system[0].hostname || hostname
                    """,
                    host: endpoint.host,
                    port: endpoint.sshPort,
                    username: sshUsername,
                    keyID: sshKeyID
                )

                var sysInfo: [String: Any] = [:]
                var netDump: [String: Any] = [:]

                if let ubusURL = endpoint.ubusURL,
                   let uUser = ubusUsername, !uUser.isEmpty,
                   let uPass = ubusPassword, !uPass.isEmpty {
                    let client = UbusRPCClient(timeout: 3.5)
                    if (try? await client.login(endpointURL: ubusURL, username: uUser, password: uPass)) != nil {
                        sysInfo = (try? await client.call(endpointURL: ubusURL, object: "system", method: "info")) ?? [:]
                        netDump = (try? await client.call(endpointURL: ubusURL, object: "network.interface", method: "dump")) ?? [:]
                    }
                }

                let telemetry = parseBundle(rawBundle: rawBundle, sysInfo: sysInfo, netDump: netDump)
                return (telemetry, endpoint)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private func parseBundle(rawBundle: String, sysInfo: [String: Any], netDump: [String: Any]) -> RouterNativeTelemetry {
        let procSec = section(rawBundle, start: "===PROC_NET_DEV===", end: "===SYSCTL===")
        let sysctlSec = section(rawBundle, start: "===SYSCTL===", end: "===FW_OFFLOAD===")
        let offloadSec = section(rawBundle, start: "===FW_OFFLOAD===", end: "===UPTIME_LOAD_MEM===")
        let sysStatSec = section(rawBundle, start: "===UPTIME_LOAD_MEM===", end: "===MODEL===")
        let modelSec = section(rawBundle, start: "===MODEL===", end: "===HOSTNAME===").trimmingCharacters(in: .whitespacesAndNewlines)
        let hostSec = section(rawBundle, start: "===HOSTNAME===", end: nil).trimmingCharacters(in: .whitespacesAndNewlines)

        let interfaces = ProcNetDevParser.parse(raw: procSec)

        let sysctlLines = sysctlSec.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }
        let bbr = sysctlLines.first
        let qdisc = sysctlLines.count > 1 ? sysctlLines[1] : nil

        let offloadLines = offloadSec.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }
        let swOffload = offloadLines.first.map { $0 == "1" }
        let hwOffload = offloadLines.count > 1 ? (offloadLines[1] == "1") : nil

        let statLines = sysStatSec.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }
        let fallbackUptime = UInt64(Double(statLines.first?.split(separator: " ").first ?? "0") ?? 0)
        let fallbackLoad = Double(statLines.dropFirst().first?.split(separator: " ").first ?? "0") ?? 0
        let memParts = statLines.dropFirst(2).first?.split(separator: " ") ?? []
        let fallbackTotalMem = UInt64(memParts.first ?? "0") ?? 0
        let fallbackFreeMem = UInt64(memParts.dropFirst().first ?? "0") ?? 0

        let uptime = (sysInfo["uptime"] as? NSNumber)?.uint64Value ?? fallbackUptime
        let loads = sysInfo["load"] as? [NSNumber] ?? []
        let load1m = loads.first.map { $0.doubleValue / 65536.0 } ?? fallbackLoad

        let memDict = sysInfo["memory"] as? [String: Any]
        let totalMem = (memDict?["total"] as? NSNumber)?.uint64Value ?? fallbackTotalMem
        let freeMem = (memDict?["free"] as? NSNumber)?.uint64Value ?? fallbackFreeMem

        return RouterNativeTelemetry(
            hostname: (sysInfo["hostname"] as? String) ?? (hostSec.isEmpty ? "OpenWrt" : hostSec),
            modelText: modelSec.isEmpty ? "OpenWrt" : modelSec,
            uptimeSeconds: uptime,
            load1m: load1m,
            freeMemoryBytes: freeMem,
            totalMemoryBytes: totalMem,
            wanIPv4: extractWanIPv4(from: netDump),
            tcpCongestionControl: bbr,
            defaultQdisc: qdisc,
            flowOffloadEnabled: swOffload,
            flowOffloadHWEnabled: hwOffload,
            interfaces: interfaces,
            collectedAt: Date()
        )
    }

    private func section(_ text: String, start: String, end: String?) -> String {
        guard let sRange = text.range(of: start) else { return "" }
        let sub = text[sRange.upperBound...]
        if let end, let eRange = sub.range(of: end) {
            return String(sub[..<eRange.lowerBound])
        }
        return String(sub)
    }

    private func extractWanIPv4(from netDump: [String: Any]) -> String? {
        guard let list = netDump["interface"] as? [[String: Any]] else { return nil }
        let wan = list.first { ($0["interface"] as? String) == "wan" }
            ?? list.first { ($0["l3_device"] as? String)?.hasPrefix("pppoe") == true }
        guard let addrs = wan?["ipv4-address"] as? [[String: Any]] else { return nil }
        return addrs.first?["address"] as? String
    }
}
