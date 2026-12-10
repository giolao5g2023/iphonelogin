import Foundation

enum RouterDashboardCardKind: String, Identifiable, Codable, CaseIterable {
    case systemAndResource = "Há»‡ thá»‘ng & TÃ i nguyÃªn"
    case tcpAndOffload = "TCP (BBR + fq) & Offload"
    case packetDropAlerts = "Cáº£nh bÃ¡o Rá»›t gÃ³i (Drop)"
    case activeInterfaces = "Danh sÃ¡ch Giao diá»‡n & Tunnel"

    var id: String { rawValue }

    var descriptionText: String {
        switch self {
        case .systemAndResource:
            return "Hostname, uptime, load 1 phÃºt vÃ  bá»™ nhá»› RAM"
        case .tcpAndOffload:
            return "Tráº¡ng thÃ¡i Ä‘iá»u khiá»ƒn TCP, hÃ ng Ä‘á»£i qdisc vÃ  flow offload"
        case .packetDropAlerts:
            return "Theo dÃµi tÄƒng rá»›t gÃ³i RX/TX trÃªn tá»«ng giao diá»‡n"
        case .activeInterfaces:
            return "Tá»•ng quan tráº¡ng thÃ¡i vÃ  thÃ´ng lÆ°á»£ng cÃ¡c cá»•ng/tunnel"
        }
    }

    var iconName: String {
        switch self {
        case .systemAndResource: return "cpu"
        case .tcpAndOffload: return "speedometer"
        case .packetDropAlerts: return "exclamationmark.triangle"
        case .activeInterfaces: return "network"
        }
    }
}

struct DashboardCardSetting: Identifiable, Codable, Equatable {
    var id: RouterDashboardCardKind { kind }
    let kind: RouterDashboardCardKind
    var isEnabled: Bool
}

struct RouterDashboardConfig: Codable, Equatable {
    var primaryInterfaceName: String?
    var cardSettings: [DashboardCardSetting]
    var showThroughputGraph: Bool

    static func defaultConfig(for telemetry: RouterNativeTelemetry? = nil) -> RouterDashboardConfig {
        let suggested = Self.suggestPrimaryInterface(from: telemetry?.interfaces ?? [])
        return RouterDashboardConfig(
            primaryInterfaceName: suggested,
            cardSettings: [
                DashboardCardSetting(kind: .systemAndResource, isEnabled: true),
                DashboardCardSetting(kind: .tcpAndOffload, isEnabled: true),
                DashboardCardSetting(kind: .packetDropAlerts, isEnabled: true),
                DashboardCardSetting(kind: .activeInterfaces, isEnabled: true)
            ],
            showThroughputGraph: true
        )
    }

    static func suggestPrimaryInterface(from interfaces: [InterfaceTrafficStat]) -> String? {
        let priorityNames = ["pppoe-wan", "wan", "eth0", "br-lan", "5GVPN", "glb0", "tap0"]
        for name in priorityNames {
            if let match = interfaces.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                return match.name
            }
        }
        return interfaces.first(where: { $0.name != "lo" })?.name
    }
}

struct LuCIMenuShortcut: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    let routerID: UUID
    var title: String
    var urlString: String
}

enum LocalPersistence {
    private static let profilesKey = "GioLaoServer.Profiles.v1"
    private static let shortcutsKey = "GioLaoServer.LuCIShortcuts.v1"
    private static let dashboardKey = "GioLaoServer.DashboardConfigs.v1"

    static func loadProfiles() -> [ManagedRouterProfile] {
        guard let data = UserDefaults.standard.data(forKey: profilesKey),
              let decoded = try? JSONDecoder().decode([ManagedRouterProfile].self, from: data),
              !decoded.isEmpty else {
            return ManagedRouterProfile.sampleDefaultProfiles()
        }
        return decoded
    }

    static func saveProfiles(_ profiles: [ManagedRouterProfile]) {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: profilesKey)
        }
    }

    static func loadShortcuts() -> [LuCIMenuShortcut] {
        guard let data = UserDefaults.standard.data(forKey: shortcutsKey),
              let decoded = try? JSONDecoder().decode([LuCIMenuShortcut].self, from: data) else {
            return []
        }
        return decoded
    }

    static func saveShortcuts(_ list: [LuCIMenuShortcut]) {
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: shortcutsKey)
        }
    }

    static func loadDashboardConfigs() -> [UUID: RouterDashboardConfig] {
        guard let data = UserDefaults.standard.data(forKey: dashboardKey),
              let decoded = try? JSONDecoder().decode([UUID: RouterDashboardConfig].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveDashboardConfigs(_ map: [UUID: RouterDashboardConfig]) {
        if let data = try? JSONEncoder().encode(map) {
            UserDefaults.standard.set(data, forKey: dashboardKey)
        }
    }
}
