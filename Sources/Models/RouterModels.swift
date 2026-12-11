import Foundation

enum RouterReachability: String, Codable {
    case online
    case degraded
    case offline
    case checking
}

enum ActiveRouteKind: String, Codable {
    case lan = "LAN"
    case vpn = "VPN / Tailscale"
    case none = "Chưa kết nối"
}

enum RouteSelectionPolicy: String, Codable, CaseIterable, Identifiable {
    // rawValue được lưu trong UserDefaults nên phải cố định, không dùng chữ hiển thị.
    case autoPreferLAN
    case autoPreferVPN
    case lanOnly
    case vpnOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .autoPreferLAN: return "Tự động (Ưu tiên LAN)"
        case .autoPreferVPN: return "Tự động (Ưu tiên VPN)"
        case .lanOnly: return "Chỉ dùng LAN"
        case .vpnOnly: return "Chỉ dùng VPN"
        }
    }
}

struct RouterEndpointCandidate: Codable, Equatable, Hashable, Sendable {
    var label: String
    var isLAN: Bool
    var host: String
    var sshPort: Int
    var ubusURL: URL?
}

struct ManagedRouterProfile: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var name: String
    var roleSubtitle: String
    var sshUsername: String
    var sshKeyID: String
    var ubusUsername: String?
    var ubusPassword: String?
    var lanEndpoint: RouterEndpointCandidate?
    var vpnEndpoint: RouterEndpointCandidate?
    var luciURLString: String?
    var routePolicy: RouteSelectionPolicy

    func orderedCandidates() -> [RouterEndpointCandidate] {
        switch routePolicy {
        case .autoPreferLAN:
            return [lanEndpoint, vpnEndpoint].compactMap { $0 }
        case .autoPreferVPN:
            return [vpnEndpoint, lanEndpoint].compactMap { $0 }
        case .lanOnly:
            return [lanEndpoint].compactMap { $0 }
        case .vpnOnly:
            return [vpnEndpoint].compactMap { $0 }
        }
    }

    func activeLuCIURL(usedEndpoint: RouterEndpointCandidate?) -> URL? {
        if let custom = luciURLString?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty,
           let url = URL(string: custom) {
            return url
        }
        guard let host = usedEndpoint?.host ?? orderedCandidates().first?.host,
              !host.isEmpty else {
            return nil
        }
        return URL(string: "http://\(host)/cgi-bin/luci/")
    }

    static func sampleDefaultProfiles() -> [ManagedRouterProfile] {
        [
            ManagedRouterProfile(
                id: UUID(),
                name: "MT_MEDIA",
                roleSubtitle: "x86 Router & Server · OpenWrt",
                sshUsername: "root",
                sshKeyID: "mt_media_ed25519",
                ubusUsername: "root",
                ubusPassword: nil,
                lanEndpoint: RouterEndpointCandidate(
                    label: "LAN",
                    isLAN: true,
                    host: "192.168.199.1",
                    sshPort: 22,
                    ubusURL: URL(string: "http://192.168.199.1/ubus")
                ),
                vpnEndpoint: RouterEndpointCandidate(
                    label: "VPN / Domain",
                    isLAN: false,
                    host: "rtmp.vn",
                    sshPort: 22,
                    ubusURL: URL(string: "http://rtmp.vn/ubus")
                ),
                luciURLString: "http://rtmp.vn/cgi-bin/luci/",
                routePolicy: .autoPreferLAN
            )
        ]
    }
}

struct InterfaceTrafficStat: Identifiable, Codable, Equatable, Sendable {
    var id: String { name }
    let name: String
    let rxBytes: UInt64
    let txBytes: UInt64
    let rxDropped: UInt64
    let txDropped: UInt64
}

struct RouterNativeTelemetry: Codable, Equatable, Sendable {
    let hostname: String
    let modelText: String
    let uptimeSeconds: UInt64
    let load1m: Double
    let freeMemoryBytes: UInt64
    let totalMemoryBytes: UInt64
    let wanIPv4: String?
    let tcpCongestionControl: String?
    let defaultQdisc: String?
    let flowOffloadEnabled: Bool?
    let flowOffloadHWEnabled: Bool?
    let interfaces: [InterfaceTrafficStat]
    let collectedAt: Date
}

struct DropAlertSummary: Identifiable, Equatable {
    let id = UUID()
    let interfaceName: String
    let direction: String
    let deltaCount: UInt64
    let totalCount: UInt64
}

struct RouterFleetItem: Identifiable, Equatable {
    let id: UUID
    var name: String
    var subtitle: String
    var status: RouterReachability
    var activeRoute: ActiveRouteKind
    var activeEndpointLabel: String
    var wanSummary: String
    var uptimeText: String
    var tcpProfileText: String
    var dropAlerts: [DropAlertSummary]
    var lastUpdated: Date?

    var hasDropAlert: Bool { !dropAlerts.isEmpty }
}
