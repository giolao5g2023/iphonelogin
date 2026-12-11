import Foundation

enum RouterDashboardCardKind: String, Identifiable, Codable, CaseIterable {
    case systemAndResource = "Hệ thống & Tài nguyên"
    case tcpAndOffload = "TCP (BBR + fq) & Offload"
    case packetDropAlerts = "Cảnh báo Rớt gói (Drop)"
    case activeInterfaces = "Danh sách Giao diện & Tunnel"

    var id: String { rawValue }

    var descriptionText: String {
        switch self {
        case .systemAndResource:
            return "Hostname, uptime, load 1 phút và bộ nhớ RAM"
        case .tcpAndOffload:
            return "Trạng thái điều khiển TCP, hàng đợi qdisc và flow offload"
        case .packetDropAlerts:
            return "Theo dõi tăng rớt gói RX/TX trên từng giao diện"
        case .activeInterfaces:
            return "Tổng quan trạng thái và thông lượng các cổng/tunnel"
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
        guard let data = UserDefaults.standard.data(forKey: profilesKey) else {
            // Lần chạy đầu: tạo hồ sơ mẫu và lưu lại để UUID không đổi giữa các lần mở app.
            let samples = ManagedRouterProfile.sampleDefaultProfiles()
            saveProfiles(samples)
            return samples
        }
        // Danh sách rỗng là hợp lệ (người dùng đã xóa hết) nên không tạo lại hồ sơ mẫu.
        return (try? JSONDecoder().decode([ManagedRouterProfile].self, from: data)) ?? []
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
