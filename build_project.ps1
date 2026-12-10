$ErrorActionPreference = "Stop"
$TargetRoot = "D:\GIOLAO-SERVER-IOS"

$Directories = @(
    ".github\workflows",
    "Resources",
    "Sources\App",
    "Sources\Models",
    "Sources\Security",
    "Sources\Networking",
    "Sources\ViewModels",
    "Sources\Views"
)

foreach ($dir in $Directories) {
    $fullDir = Join-Path -Path $TargetRoot -ChildPath $dir
    if (-not (Test-Path -Path $fullDir)) {
        New-Item -ItemType Directory -Path $fullDir -Force | Out-Null
    }
}

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-ProjectFile {
    param(
        [Parameter(Mandatory = $true)][string]$RelativePath,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $fullPath = Join-Path -Path $TargetRoot -ChildPath $RelativePath
    $parent = Split-Path -Path $fullPath -Parent
    if (-not (Test-Path -Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $normalized = ($Content -replace "`r`n", "`n") -replace "`r", "`n"
    $normalized = $normalized.TrimStart("`n")
    if (-not $normalized.EndsWith("`n")) {
        $normalized += "`n"
    }
    $windowsText = $normalized -replace "`n", "`r`n"
    [System.IO.File]::WriteAllText($fullPath, $windowsText, $Utf8NoBom)
    Write-Host "Da ghi: $RelativePath" -ForegroundColor Green
}

Write-ProjectFile -RelativePath ".github\workflows\build-ipa.yml" -Content @'
name: Build Unsigned IPA

on:
  push:
    branches: [ main, master ]
  workflow_dispatch:

jobs:
  build-ios-ipa:
    runs-on: macos-15

    steps:
      - name: Tai ma nguon
        uses: actions/checkout@v4

      - name: Cai dat XcodeGen
        run: brew install xcodegen

      - name: Sinh du an Xcode tu project.yml
        run: xcodegen generate

      - name: Giai quyet Swift Package Dependencies
        run: xcodebuild -resolvePackageDependencies -project GioLaoServer.xcodeproj -scheme GioLaoServer

      - name: Build ung dung Release (Khong ky chung chi)
        run: |
          xcodebuild clean build \
            -project GioLaoServer.xcodeproj \
            -scheme GioLaoServer \
            -configuration Release \
            -sdk iphoneos \
            -derivedDataPath build \
            CODE_SIGNING_ALLOWED=NO \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGN_IDENTITY=""

      - name: Dong goi thanh file .ipa
        run: |
          mkdir -p Payload
          cp -r "build/Build/Products/Release-iphoneos/Gió Lào Server.app" Payload/
          zip -r -y GioLaoServer-unsigned.ipa Payload

      - name: Tai len Artifact IPA
        uses: actions/upload-artifact@v4
        with:
          name: GioLaoServer-IPA
          path: GioLaoServer-unsigned.ipa
          retention-days: 30
'@

Write-ProjectFile -RelativePath "project.yml" -Content @'
name: GioLaoServer
options:
  bundleIdPrefix: vn.giolao
  deploymentTarget:
    iOS: "17.0"
  xcodeVersion: "16.0"

packages:
  SwiftNIO:
    url: https://github.com/apple/swift-nio.git
    from: 2.76.0
  SwiftNIOTransportServices:
    url: https://github.com/apple/swift-nio-transport-services.git
    from: 1.22.0
  SwiftNIOSSH:
    url: https://github.com/apple/swift-nio-ssh.git
    from: 0.9.1

targets:
  GioLaoServer:
    type: application
    platform: iOS
    sources:
      - path: Sources
    info:
      path: Resources/Info.plist
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: vn.giolao.server
        PRODUCT_NAME: "Gió Lào Server"
        MARKETING_VERSION: "1.0.0"
        CURRENT_PROJECT_VERSION: "1"
        SWIFT_VERSION: "5.10"
        GENERATE_INFOPLIST_FILE: NO
        CODE_SIGNING_ALLOWED: NO
        CODE_SIGNING_REQUIRED: NO
    dependencies:
      - package: SwiftNIO
        product: NIOCore
      - package: SwiftNIOTransportServices
        product: NIOTransportServices
      - package: SwiftNIOSSH
        product: NIOSSH
'@

Write-ProjectFile -RelativePath "Resources\Info.plist" -Content @'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>vi</string>
    <key>CFBundleDisplayName</key>
    <string>Gió Lào Server</string>
    <key>CFBundleExecutable</key>
    <string>$(EXECUTABLE_NAME)</string>
    <key>CFBundleIdentifier</key>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$(PRODUCT_NAME)</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$(MARKETING_VERSION)</string>
    <key>CFBundleVersion</key>
    <string>$(CURRENT_PROJECT_VERSION)</string>
    <key>LSRequiresIPhoneOS</key>
    <true/>
    <key>UIApplicationSceneManifest</key>
    <dict>
        <key>UIApplicationSupportsMultipleScenes</key>
        <false/>
    </dict>
    <key>UILaunchScreen</key>
    <dict/>
    <key>UISupportedInterfaceOrientations</key>
    <array>
        <string>UIInterfaceOrientationPortrait</string>
    </array>
    <key>NSFaceIDUsageDescription</key>
    <string>Gió Lào Server sử dụng Face ID để bảo vệ quyền truy cập danh sách router và cấu hình mạng.</string>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Gió Lào Server cần truy cập mạng nội bộ để kết nối tới router OpenWrt qua LAN.</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
</dict>
</plist>
'@

Write-ProjectFile -RelativePath "Sources\Models\RouterModels.swift" -Content @'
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
    case autoPreferLAN = "Tự động (Ưu tiên LAN)"
    case autoPreferVPN = "Tự động (Ưu tiên VPN)"
    case lanOnly = "Chỉ dùng LAN"
    case vpnOnly = "Chỉ dùng VPN"

    var id: String { rawValue }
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
'@

Write-ProjectFile -RelativePath "Sources\Models\DashboardConfig.swift" -Content @'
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
'@

Write-ProjectFile -RelativePath "Sources\Security\KeychainKeyStore.swift" -Content @'
import CryptoKit
import Foundation
import Security

enum KeychainKeyStoreError: Error, LocalizedError {
    case keyNotFound
    case invalidKeyData
    case unhandledStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .keyNotFound:
            return "Chưa tạo hoặc chưa tìm thấy khóa SSH Ed25519 trong Keychain."
        case .invalidKeyData:
            return "Dữ liệu khóa SSH Ed25519 không hợp lệ."
        case .unhandledStatus(let status):
            return "Lỗi lưu trữ Keychain (mã \(status))."
        }
    }
}

struct StoredEd25519KeyInfo: Identifiable, Equatable {
    let id: String
    let label: String
    let openSSHPublicKey: String
}

final class KeychainKeyStore: @unchecked Sendable {
    private let service: String

    init(service: String = "vn.giolao.server.ssh.ed25519") {
        self.service = service
    }

    @discardableResult
    func generateAndSaveKey(keyID: String, comment: String = "giolaoserver-iphone") throws -> StoredEd25519KeyInfo {
        let privateKey = Curve25519.Signing.PrivateKey()
        try saveRawSeed(privateKey.rawRepresentation, for: keyID)
        let pub = Self.makeOpenSSHPublicKey(from: privateKey.publicKey, comment: comment)
        return StoredEd25519KeyInfo(id: keyID, label: comment, openSSHPublicKey: pub)
    }

    func saveRawSeed(_ rawSeed: Data, for keyID: String) throws {
        guard rawSeed.count == 32 else { throw KeychainKeyStoreError.invalidKeyData }
        let query = baseQuery(for: keyID)
        let updates: [String: Any] = [
            kSecValueData as String: rawSeed,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let status = SecItemUpdate(query as CFDictionary, updates as CFDictionary)
        if status == errSecSuccess { return }

        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = rawSeed
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainKeyStoreError.unhandledStatus(addStatus)
            }
            return
        }
        throw KeychainKeyStoreError.unhandledStatus(status)
    }

    func loadPrivateKey(keyID: String) throws -> Curve25519.Signing.PrivateKey {
        var query = baseQuery(for: keyID)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { throw KeychainKeyStoreError.keyNotFound }
        guard status == errSecSuccess else { throw KeychainKeyStoreError.unhandledStatus(status) }
        guard let rawSeed = item as? Data, rawSeed.count == 32 else {
            throw KeychainKeyStoreError.invalidKeyData
        }
        return try Curve25519.Signing.PrivateKey(rawRepresentation: rawSeed)
    }

    func openSSHPublicKey(keyID: String, comment: String = "giolaoserver-iphone") throws -> String {
        let priv = try loadPrivateKey(keyID: keyID)
        return Self.makeOpenSSHPublicKey(from: priv.publicKey, comment: comment)
    }

    func deleteKey(keyID: String) throws {
        let status = SecItemDelete(baseQuery(for: keyID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainKeyStoreError.unhandledStatus(status)
        }
    }

    func listKeyIDs() -> [String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: kCFBooleanTrue,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let rows = result as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { $0[kSecAttrAccount as String] as? String }.sorted()
    }

    private func baseQuery(for keyID: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: keyID
        ]
    }

    static func makeOpenSSHPublicKey(from publicKey: Curve25519.Signing.PublicKey, comment: String) -> String {
        let keyType = "ssh-ed25519"
        let typeBytes = Data(keyType.utf8)
        let rawPub = publicKey.rawRepresentation

        var blob = Data()
        blob.append(uint32BigEndian(UInt32(typeBytes.count)))
        blob.append(typeBytes)
        blob.append(uint32BigEndian(UInt32(rawPub.count)))
        blob.append(rawPub)

        return "\(keyType) \(blob.base64EncodedString()) \(comment)"
    }

    private static func uint32BigEndian(_ value: UInt32) -> Data {
        var big = value.bigEndian
        return Data(bytes: &big, count: MemoryLayout<UInt32>.size)
    }
}
'@

Write-ProjectFile -RelativePath "Sources\Networking\UbusRPCClient.swift" -Content @'
import Foundation

enum UbusRPCError: Error, LocalizedError {
    case invalidResponse
    case httpStatus(Int)
    case rpcCode(Int, String)
    case missingToken

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Phản hồi HTTP không hợp lệ từ ubus."
        case .httpStatus(let code): return "Lỗi HTTP \(code) khi gọi ubus."
        case .rpcCode(let code, let msg): return "ubus trả lỗi \(code): \(msg)"
        case .missingToken: return "Không nhận được phiên đăng nhập ubus."
        }
    }
}

actor UbusRPCClient {
    private let session: URLSession
    private var rpcToken: String?

    init(timeout: TimeInterval = 4.0) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 2.0
        self.session = URLSession(configuration: config)
    }

    func login(endpointURL: URL, username: String, password: String) async throws -> String {
        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "call",
            "params": [
                "00000000000000000000000000000000",
                "session",
                "login",
                ["username": username, "password": password]
            ]
        ]

        let rootObj = try await postJSON(url: endpointURL, payload: payload)
        guard let result = rootObj["result"] as? [Any],
              let code = result.first as? Int,
              code == 0,
              result.count > 1,
              let body = result[1] as? [String: Any],
              let token = body["ubus_rpc_session"] as? String,
              !token.isEmpty else {
            throw UbusRPCError.missingToken
        }

        self.rpcToken = token
        return token
    }

    func call(endpointURL: URL, object: String, method: String, params: [String: Any] = [:]) async throws -> [String: Any] {
        guard let token = rpcToken else { throw UbusRPCError.missingToken }

        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": Int.random(in: 10...999999),
            "method": "call",
            "params": [token, object, method, params]
        ]

        let rootObj = try await postJSON(url: endpointURL, payload: payload)
        guard let result = rootObj["result"] as? [Any],
              let code = result.first as? Int else {
            throw UbusRPCError.invalidResponse
        }
        guard code == 0 else {
            throw UbusRPCError.rpcCode(code, "Lỗi gọi \(object).\(method)")
        }
        if result.count > 1, let dict = result[1] as? [String: Any] {
            return dict
        }
        return [:]
    }

    private func postJSON(url: URL, payload: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UbusRPCError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw UbusRPCError.httpStatus(http.statusCode)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UbusRPCError.invalidResponse
        }
        return json
    }
}
'@

Write-ProjectFile -RelativePath "Sources\Networking\SwiftNIOSSHRunner.swift" -Content @'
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
'@

Write-ProjectFile -RelativePath "Sources\Networking\HybridTelemetryService.swift" -Content @'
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
        var lastError: Error = SSHRunnerError.connectionFailed("Không có đường kết nối khả dụng.")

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
'@

Write-ProjectFile -RelativePath "Sources\ViewModels\FleetViewModel.swift" -Content @'
import Foundation
import SwiftUI

actor AsyncSemaphore {
    private var permits: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(permits: Int) { self.permits = max(1, permits) }

    func acquire() async {
        if permits > 0 { permits -= 1; return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if let next = waiters.first {
            waiters.removeFirst()
            next.resume()
        } else {
            permits += 1
        }
    }
}

@MainActor
final class FleetViewModel: ObservableObject {
    @Published private(set) var profiles: [ManagedRouterProfile]
    @Published private(set) var items: [RouterFleetItem]
    @Published private(set) var isRefreshingAll: Bool = false
    @Published private(set) var refreshingRouterIDs: Set<UUID> = []

    private let telemetryService: HybridRouterTelemetryService
    private let maxConcurrent: Int
    private var previousTelemetryByID: [UUID: RouterNativeTelemetry] = [:]
    private var latestTelemetryByID: [UUID: RouterNativeTelemetry] = [:]
    private var activeEndpointByID: [UUID: RouterEndpointCandidate] = [:]

    init(
        telemetryService: HybridRouterTelemetryService,
        initialProfiles: [ManagedRouterProfile] = LocalPersistence.loadProfiles(),
        maxConcurrent: Int = 3
    ) {
        self.telemetryService = telemetryService
        self.maxConcurrent = max(1, maxConcurrent)
        self.profiles = initialProfiles
        self.items = initialProfiles.map { Self.makePlaceholder(from: $0) }
    }

    func upsertProfile(_ profile: ManagedRouterProfile) {
        if let idx = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[idx] = profile
        } else {
            profiles.append(profile)
        }
        LocalPersistence.saveProfiles(profiles)

        if let itemIdx = items.firstIndex(where: { $0.id == profile.id }) {
            items[itemIdx].name = profile.name
            items[itemIdx].subtitle = profile.roleSubtitle
        } else {
            items.append(Self.makePlaceholder(from: profile))
        }
    }

    func deleteProfiles(at offsets: IndexSet) {
        let ids = offsets.map { profiles[$0].id }
        profiles.remove(atOffsets: offsets)
        LocalPersistence.saveProfiles(profiles)
        items.removeAll { ids.contains($0.id) }
        for id in ids {
            previousTelemetryByID.removeValue(forKey: id)
            latestTelemetryByID.removeValue(forKey: id)
            activeEndpointByID.removeValue(forKey: id)
        }
    }

    func telemetry(for routerID: UUID) -> RouterNativeTelemetry? { latestTelemetryByID[routerID] }
    func previousTelemetry(for routerID: UUID) -> RouterNativeTelemetry? { previousTelemetryByID[routerID] }
    func activeEndpoint(for routerID: UUID) -> RouterEndpointCandidate? { activeEndpointByID[routerID] }

    func luciURL(for routerID: UUID) -> URL? {
        guard let profile = profiles.first(where: { $0.id == routerID }) else { return nil }
        return profile.activeLuCIURL(usedEndpoint: activeEndpointByID[routerID])
    }

    func refreshAll() async {
        guard !profiles.isEmpty, !isRefreshingAll else { return }
        isRefreshingAll = true
        defer { isRefreshingAll = false }

        let semaphore = AsyncSemaphore(permits: maxConcurrent)
        let snapshot = profiles
        for p in snapshot { setStatus(routerID: p.id, status: .checking) }

        await withTaskGroup(of: Void.self) { group in
            for profile in snapshot {
                group.addTask { [weak self] in
                    guard let self else { return }
                    await semaphore.acquire()
                    defer { Task { await semaphore.release() } }
                    await self.performRefresh(profile: profile)
                }
            }
        }
    }

    func refresh(routerID: UUID) async {
        guard let profile = profiles.first(where: { $0.id == routerID }),
              !refreshingRouterIDs.contains(routerID) else { return }
        refreshingRouterIDs.insert(routerID)
        setStatus(routerID: routerID, status: .checking)
        defer { refreshingRouterIDs.remove(routerID) }
        await performRefresh(profile: profile)
    }

    private func performRefresh(profile: ManagedRouterProfile) async {
        let candidates = profile.orderedCandidates()
        guard !candidates.isEmpty else {
            markOffline(profile: profile, reason: "Chưa cấu hình đường kết nối LAN/VPN")
            return
        }

        do {
            let res = try await telemetryService.collectTelemetry(
                candidates: candidates,
                sshUsername: profile.sshUsername,
                sshKeyID: profile.sshKeyID,
                ubusUsername: profile.ubusUsername,
                ubusPassword: profile.ubusPassword
            )

            let prev = latestTelemetryByID[profile.id]
            if let prev { previousTelemetryByID[profile.id] = prev }
            latestTelemetryByID[profile.id] = res.telemetry
            activeEndpointByID[profile.id] = res.usedEndpoint

            let drops = computeDropAlerts(current: res.telemetry, previous: prev)
            let reachability: RouterReachability = drops.contains { $0.deltaCount > 0 } ? .degraded : .online
            let routeKind: ActiveRouteKind = res.usedEndpoint.isLAN ? .lan : .vpn
            let wanText = res.telemetry.wanIPv4.map { "WAN \($0)" } ?? "WAN: theo giao diện"

            let cc = (res.telemetry.tcpCongestionControl ?? "N/A").uppercased()
            let qdisc = res.telemetry.defaultQdisc ?? "default"
            let offload = (res.telemetry.flowOffloadHWEnabled == true) ? "HW ON" : ((res.telemetry.flowOffloadEnabled == true) ? "SW ON" : "TẮT")

            let updated = RouterFleetItem(
                id: profile.id,
                name: profile.name,
                subtitle: "\(res.telemetry.modelText) · \(res.usedEndpoint.host)",
                status: reachability,
                activeRoute: routeKind,
                activeEndpointLabel: "\(res.usedEndpoint.label) :\(res.usedEndpoint.sshPort)",
                wanSummary: wanText,
                uptimeText: "Chạy \(formatUptime(res.telemetry.uptimeSeconds))",
                tcpProfileText: "TCP: \(cc) + \(qdisc) · Offload: \(offload)",
                dropAlerts: drops,
                lastUpdated: res.telemetry.collectedAt
            )
            upsertItem(updated)
        } catch {
            markOffline(profile: profile, reason: error.localizedDescription)
        }
    }

    private func computeDropAlerts(current: RouterNativeTelemetry, previous: RouterNativeTelemetry?) -> [DropAlertSummary] {
        let prevMap = Dictionary(uniqueKeysWithValues: (previous?.interfaces ?? []).map { ($0.name, $0) })
        var alerts: [DropAlertSummary] = []

        for iface in current.interfaces {
            let p = prevMap[iface.name]
            let rxDelta = (p != nil && iface.rxDropped > p!.rxDropped) ? iface.rxDropped - p!.rxDropped : 0
            let txDelta = (p != nil && iface.txDropped > p!.txDropped) ? iface.txDropped - p!.txDropped : 0

            if rxDelta > 0 {
                alerts.append(DropAlertSummary(interfaceName: iface.name, direction: "RX", deltaCount: rxDelta, totalCount: iface.rxDropped))
            }
            if txDelta > 0 {
                alerts.append(DropAlertSummary(interfaceName: iface.name, direction: "TX", deltaCount: txDelta, totalCount: iface.txDropped))
            }
        }
        return alerts.sorted { $0.deltaCount > $1.deltaCount }
    }

    private func setStatus(routerID: UUID, status: RouterReachability) {
        if let idx = items.firstIndex(where: { $0.id == routerID }) { items[idx].status = status }
    }

    private func upsertItem(_ item: RouterFleetItem) {
        if let idx = items.firstIndex(where: { $0.id == item.id }) { items[idx] = item }
        else { items.append(item) }
    }

    private func markOffline(profile: ManagedRouterProfile, reason: String) {
        let prev = items.first { $0.id == profile.id }
        upsertItem(
            RouterFleetItem(
                id: profile.id,
                name: profile.name,
                subtitle: reason,
                status: .offline,
                activeRoute: .none,
                activeEndpointLabel: "",
                wanSummary: prev?.wanSummary ?? "Ngoại tuyến",
                uptimeText: prev?.uptimeText ?? "--",
                tcpProfileText: prev?.tcpProfileText ?? "",
                dropAlerts: prev?.dropAlerts ?? [],
                lastUpdated: prev?.lastUpdated
            )
        )
    }

    private static func makePlaceholder(from profile: ManagedRouterProfile) -> RouterFleetItem {
        let host = profile.orderedCandidates().first?.host ?? ""
        return RouterFleetItem(
            id: profile.id,
            name: profile.name,
            subtitle: host.isEmpty ? profile.roleSubtitle : "\(profile.roleSubtitle) · \(host)",
            status: .checking,
            activeRoute: .none,
            activeEndpointLabel: "",
            wanSummary: "Đang kiểm tra...",
            uptimeText: "--",
            tcpProfileText: "",
            dropAlerts: [],
            lastUpdated: nil
        )
    }

    private func formatUptime(_ seconds: UInt64) -> String {
        let d = seconds / 86_400
        let h = (seconds % 86_400) / 3_600
        return d > 0 ? "\(d)n \(h)g" : "\(h)g \((seconds % 3_600) / 60)p"
    }
}
'@

Write-ProjectFile -RelativePath "Sources\App\BiometricAppLockManager.swift" -Content @'
import Foundation
import LocalAuthentication
import SwiftUI

@MainActor
final class BiometricAppLockManager: ObservableObject {
    @Published var isBiometricLockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isBiometricLockEnabled, forKey: Self.storageKey)
            isLocked = isBiometricLockEnabled
        }
    }
    @Published private(set) var isLocked: Bool
    @Published private(set) var isAuthenticating: Bool = false
    @Published private(set) var biometricTypeLabel: String = "Face ID"
    @Published private(set) var errorMessage: String?

    private static let storageKey = "GioLaoServer.BiometricLock.v1"

    init() {
        let enabled = UserDefaults.standard.object(forKey: Self.storageKey) as? Bool ?? false
        self.isBiometricLockEnabled = enabled
        self.isLocked = enabled
        updateBiometryLabel()
    }

    func updateBiometryLabel() {
        let ctx = LAContext()
        var err: NSError?
        if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
            biometricTypeLabel = (ctx.biometryType == .touchID) ? "Touch ID" : "Face ID"
        } else {
            biometricTypeLabel = "Mật mã thiết bị"
        }
    }

    func handleScenePhase(_ phase: ScenePhase) {
        guard isBiometricLockEnabled else { isLocked = false; return }
        switch phase {
        case .background:
            isLocked = true
        case .active:
            if isLocked && !isAuthenticating {
                Task { await authenticate() }
            }
        default:
            break
        }
    }

    func authenticate() async {
        guard isBiometricLockEnabled, !isAuthenticating else { return }
        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        let ctx = LAContext()
        do {
            let ok = try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Mở khóa Gió Lào Server")
            isLocked = !ok
        } catch {
            isLocked = true
            errorMessage = error.localizedDescription
        }
    }
}
'@

Write-ProjectFile -RelativePath "Sources\App\GioLaoServerApp.swift" -Content @'
import SwiftUI

@main
struct GioLaoServerApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var lockManager = BiometricAppLockManager()

    private let keyStore: KeychainKeyStore
    @StateObject private var fleetViewModel: FleetViewModel

    init() {
        let store = KeychainKeyStore()
        self.keyStore = store
        let runner = SwiftNIOSSHCommandRunner(keyStore: store)
        let service = HybridRouterTelemetryService(sshRunner: runner)
        _fleetViewModel = StateObject(wrappedValue: FleetViewModel(telemetryService: service))
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                FleetRootNavigationView(
                    fleetViewModel: fleetViewModel,
                    keyStore: keyStore,
                    lockManager: lockManager
                )
                .blur(radius: lockManager.isLocked ? 14 : 0)
                .allowsHitTesting(!lockManager.isLocked)

                if lockManager.isLocked {
                    VStack(spacing: 16) {
                        Image(systemName: "faceid")
                            .font(.system(size: 48))
                            .foregroundStyle(Color.accentColor)
                        Text("Gió Lào Server đang khóa")
                            .font(.title3.weight(.bold))
                        if let err = lockManager.errorMessage {
                            Text(err).font(.caption).foregroundStyle(.orange)
                        }
                        Button("Mở khóa bằng \(lockManager.biometricTypeLabel)") {
                            Task { await lockManager.authenticate() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemBackground))
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                lockManager.handleScenePhase(newPhase)
            }
        }
    }
}
'@

Write-ProjectFile -RelativePath "Sources\Views\FleetView.swift" -Content @'
import SwiftUI

struct FleetView: View {
    @ObservedObject var viewModel: FleetViewModel
    let onSelectRouter: (RouterFleetItem) -> Void
    let onEditProfile: (ManagedRouterProfile) -> Void
    let onAddRouter: () -> Void
    let onOpenSettings: () -> Void

    @State private var filter: FilterMode = .all

    enum FilterMode: String, CaseIterable {
        case all = "Tất cả"
        case alerts = "Cảnh báo"
        case lan = "LAN"
        case vpn = "VPN"
        case offline = "Ngoại tuyến"
    }

    private var filteredItems: [RouterFleetItem] {
        switch filter {
        case .all: return viewModel.items
        case .alerts: return viewModel.items.filter { $0.hasDropAlert || $0.status == .degraded }
        case .lan: return viewModel.items.filter { $0.activeRoute == .lan }
        case .vpn: return viewModel.items.filter { $0.activeRoute == .vpn }
        case .offline: return viewModel.items.filter { $0.status == .offline }
        }
    }

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(FilterMode.allCases, id: \.self) { mode in
                            Button {
                                filter = mode
                            } label: {
                                Text(mode.rawValue)
                                    .font(.footnote.weight(filter == mode ? .semibold : .regular))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(filter == mode ? Color.accentColor : Color(.secondarySystemGroupedBackground))
                                    .foregroundStyle(filter == mode ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
            }

            Section("Danh sách Router (\(filteredItems.count))") {
                ForEach(filteredItems) { item in
                    Button {
                        onSelectRouter(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Circle()
                                    .fill(statusColor(item.status))
                                    .frame(width: 10, height: 10)
                                Text(item.name)
                                    .font(.headline)
                                Spacer()
                                Text(item.activeEndpointLabel.isEmpty ? item.activeRoute.rawValue : item.activeEndpointLabel)
                                    .font(.caption2.weight(.semibold).monospaced())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.accentColor.opacity(0.14))
                                    .foregroundStyle(Color.accentColor)
                                    .clipShape(Capsule())
                            }

                            Text(item.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 12) {
                                Text(item.wanSummary)
                                Text("·")
                                Text(item.uptimeText)
                            }
                            .font(.caption)

                            if !item.tcpProfileText.isEmpty {
                                Text(item.tcpProfileText)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }

                            if !item.dropAlerts.isEmpty {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(item.dropAlerts) { alert in
                                        Text("⚠️ \(alert.interfaceName) \(alert.direction) rớt +\(alert.deltaCount) (tổng \(alert.totalCount))")
                                            .font(.caption.weight(.medium).monospacedDigit())
                                            .foregroundStyle(.orange)
                                    }
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.orange.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        if let profile = viewModel.profiles.first(where: { $0.id == item.id }) {
                            Button("Sửa") { onEditProfile(profile) }
                                .tint(.indigo)
                        }
                    }
                }
                .onDelete { offsets in
                    viewModel.deleteProfiles(at: offsets)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Gió Lào Server")
        .refreshable { await viewModel.refreshAll() }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button(action: onOpenSettings) {
                    Image(systemName: "key.shield")
                }
                Button(action: onAddRouter) {
                    Image(systemName: "plus")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await viewModel.refreshAll() }
                } label: {
                    if viewModel.isRefreshingAll { ProgressView() }
                    else { Image(systemName: "arrow.clockwise") }
                }
                .disabled(viewModel.isRefreshingAll)
            }
        }
    }

    private func statusColor(_ status: RouterReachability) -> Color {
        switch status {
        case .online: return .green
        case .degraded: return .orange
        case .offline: return .red
        case .checking: return .blue
        }
    }
}
'@

Write-ProjectFile -RelativePath "Sources\Views\RouterFormView.swift" -Content @'
import SwiftUI

struct RouterFormView: View {
    let existingProfile: ManagedRouterProfile?
    let availableKeyIDs: [String]
    let onSave: (ManagedRouterProfile) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var roleSubtitle: String = "OpenWrt Router"
    @State private var sshUsername: String = "root"
    @State private var sshKeyID: String = "mt_media_ed25519"
    @State private var lanHost: String = "192.168.199.1"
    @State private var lanPort: String = "22"
    @State private var vpnHost: String = ""
    @State private var vpnPort: String = "22"
    @State private var luciURLString: String = ""
    @State private var routePolicy: RouteSelectionPolicy = .autoPreferLAN

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin Router") {
                    TextField("Tên router (vd: MT_MEDIA)", text: $name)
                    TextField("Mô tả (vd: x86 Router & Server)", text: $roleSubtitle)
                    Picker("Chế độ chọn đường", selection: $routePolicy) {
                        ForEach(RouteSelectionPolicy.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                }

                Section("Đường kết nối LAN") {
                    TextField("IP LAN (vd: 192.168.199.1)", text: $lanHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Cổng SSH LAN", text: $lanPort)
                        .keyboardType(.numberPad)
                }

                Section("Đường kết nối Từ xa / VPN / Tailscale") {
                    TextField("Host / IP VPN (vd: rtmp.vn hoặc 100.64.x.x)", text: $vpnHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Cổng SSH VPN", text: $vpnPort)
                        .keyboardType(.numberPad)
                }

                Section("Xác thực SSH & LuCI Web") {
                    TextField("Tài khoản SSH", text: $sshUsername)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if !availableKeyIDs.isEmpty {
                        Picker("Khóa SSH đã tạo", selection: $sshKeyID) {
                            ForEach(availableKeyIDs, id: \.self) { id in
                                Text(id).tag(id)
                            }
                        }
                    }
                    TextField("Mã khóa Keychain (Key ID)", text: $sshKeyID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Địa chỉ LuCI Web (tùy chọn)", text: $luciURLString)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(existingProfile == nil ? "Thêm Router" : "Sửa Router")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Lưu") {
                        saveAndClose()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let p = existingProfile {
                    name = p.name
                    roleSubtitle = p.roleSubtitle
                    sshUsername = p.sshUsername
                    sshKeyID = p.sshKeyID
                    lanHost = p.lanEndpoint?.host ?? ""
                    lanPort = String(p.lanEndpoint?.sshPort ?? 22)
                    vpnHost = p.vpnEndpoint?.host ?? ""
                    vpnPort = String(p.vpnEndpoint?.sshPort ?? 22)
                    luciURLString = p.luciURLString ?? ""
                    routePolicy = p.routePolicy
                }
            }
        }
    }

    private func saveAndClose() {
        let cleanLAN = lanHost.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanVPN = vpnHost.trimmingCharacters(in: .whitespacesAndNewlines)

        let lanEP: RouterEndpointCandidate? = cleanLAN.isEmpty ? nil : RouterEndpointCandidate(
            label: "LAN",
            isLAN: true,
            host: cleanLAN,
            sshPort: Int(lanPort) ?? 22,
            ubusURL: URL(string: "http://\(cleanLAN)/ubus")
        )

        let vpnEP: RouterEndpointCandidate? = cleanVPN.isEmpty ? nil : RouterEndpointCandidate(
            label: "VPN",
            isLAN: false,
            host: cleanVPN,
            sshPort: Int(vpnPort) ?? 22,
            ubusURL: URL(string: "http://\(cleanVPN)/ubus")
        )

        let profile = ManagedRouterProfile(
            id: existingProfile?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            roleSubtitle: roleSubtitle.trimmingCharacters(in: .whitespacesAndNewlines),
            sshUsername: sshUsername.trimmingCharacters(in: .whitespacesAndNewlines),
            sshKeyID: sshKeyID.trimmingCharacters(in: .whitespacesAndNewlines),
            ubusUsername: existingProfile?.ubusUsername,
            ubusPassword: existingProfile?.ubusPassword,
            lanEndpoint: lanEP,
            vpnEndpoint: vpnEP,
            luciURLString: luciURLString.trimmingCharacters(in: .whitespacesAndNewlines),
            routePolicy: routePolicy
        )
        onSave(profile)
        dismiss()
    }
}
'@

Write-ProjectFile -RelativePath "Sources\Views\RouterDetailView.swift" -Content @'
import SwiftUI

struct RouterTelemetryDetailView: View {
    let routerTitle: String
    let activeRouteLabel: String
    let telemetry: RouterNativeTelemetry
    let previousTelemetry: RouterNativeTelemetry?
    let isRefreshing: Bool
    let onRefresh: () -> Void
    let onOpenLuCI: (() -> Void)?

    @State private var searchText: String = ""
    @State private var onlyDrops: Bool = false

    private var prevMap: [String: InterfaceTrafficStat] {
        Dictionary(uniqueKeysWithValues: (previousTelemetry?.interfaces ?? []).map { ($0.name, $0) })
    }

    private var filteredInterfaces: [InterfaceTrafficStat] {
        telemetry.interfaces.filter { iface in
            let matchSearch = searchText.isEmpty || iface.name.localizedCaseInsensitiveContains(searchText)
            let p = prevMap[iface.name]
            let hasDrop = iface.rxDropped > 0 || iface.txDropped > 0
                || iface.rxDropped > (p?.rxDropped ?? iface.rxDropped)
                || iface.txDropped > (p?.txDropped ?? iface.txDropped)
            return matchSearch && (!onlyDrops || hasDrop)
        }
    }

    var body: some View {
        List {
            Section("Thông số hệ thống & Nhân Kernel") {
                LabeledContent("Đường kết nối", value: activeRouteLabel)
                if let wan = telemetry.wanIPv4 {
                    LabeledContent("IPv4 WAN", value: wan).font(.subheadline.monospaced())
                }
                LabeledContent("Thiết bị", value: telemetry.modelText)
                LabeledContent("Load (1m)", value: String(format: "%.2f", telemetry.load1m))
                LabeledContent("Điều khiển TCP", value: (telemetry.tcpCongestionControl ?? "N/A").uppercased())
                LabeledContent("Hàng đợi Qdisc", value: telemetry.defaultQdisc ?? "mặc định")
                LabeledContent(
                    "Chuyển tải luồng",
                    value: telemetry.flowOffloadHWEnabled == true ? "HW BẬT" : (telemetry.flowOffloadEnabled == true ? "SW BẬT" : "TẮT")
                )
            }

            Section("Bộ đếm RX / TX / Drop (\(filteredInterfaces.count))") {
                Toggle("Chỉ hiện giao diện có rớt gói (Drop)", isOn: $onlyDrops)

                ForEach(filteredInterfaces) { iface in
                    let p = prevMap[iface.name]
                    let rxDelta = (p != nil && iface.rxDropped > p!.rxDropped) ? iface.rxDropped - p!.rxDropped : 0
                    let txDelta = (p != nil && iface.txDropped > p!.txDropped) ? iface.txDropped - p!.txDropped : 0

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(iface.name).font(.body.weight(.semibold).monospaced())
                            Spacer()
                            if rxDelta > 0 || txDelta > 0 {
                                Text("DROP TĂNG")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.18))
                                    .foregroundStyle(.orange)
                                    .clipShape(Capsule())
                            }
                        }

                        Text("RX: \(ByteCountFormatter.string(fromByteCount: Int64(clamping: iface.rxBytes), countStyle: .binary)) · TX: \(ByteCountFormatter.string(fromByteCount: Int64(clamping: iface.txBytes), countStyle: .binary))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)

                        HStack(spacing: 14) {
                            Text("RX Drop: \(iface.rxDropped)\(rxDelta > 0 ? " (+\(rxDelta))" : "")")
                                .foregroundStyle(rxDelta > 0 ? .orange : .primary)
                            Text("TX Drop: \(iface.txDropped)\(txDelta > 0 ? " (+\(txDelta))" : "")")
                                .foregroundStyle(txDelta > 0 ? .orange : .primary)
                        }
                        .font(.caption.monospacedDigit())
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .searchable(text: $searchText, prompt: "Tìm giao diện (eth0, pppoe-wan, 5GVPN...)")
        .navigationTitle(routerTitle)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { onRefresh() }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let onOpenLuCI {
                    Button(action: onOpenLuCI) {
                        Image(systemName: "safari")
                    }
                }
                Button(action: onRefresh) {
                    if isRefreshing { ProgressView() }
                    else { Image(systemName: "arrow.clockwise") }
                }
            }
        }
    }
}
'@

Write-ProjectFile -RelativePath "Sources\Views\FullLuCIBrowserView.swift" -Content @'
import SwiftUI
import WebKit

struct FullLuCIMenuBrowserView: View {
    let routerID: UUID
    let routerName: String
    let baseLuCIURL: URL
    let activeRouteLabel: String
    @Binding var shortcuts: [LuCIMenuShortcut]

    @Environment(\.dismiss) private var dismiss
    @State private var currentURLString: String
    @State private var pageTitle: String = "LuCI Web"
    @State private var isLoading = false
    @State private var reloadTrigger = UUID()

    init(routerID: UUID, routerName: String, baseLuCIURL: URL, activeRouteLabel: String, shortcuts: Binding<[LuCIMenuShortcut]>) {
        self.routerID = routerID
        self.routerName = routerName
        self.baseLuCIURL = baseLuCIURL
        self.activeRouteLabel = activeRouteLabel
        self._shortcuts = shortcuts
        self._currentURLString = State(initialValue: baseLuCIURL.absoluteString)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if URL(string: currentURLString)?.scheme?.lowercased() == "http" {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.open.trianglebadge.exclamationmark").foregroundStyle(.orange)
                        Text("Kết nối HTTP không mã hóa — chỉ dùng qua LAN tin cậy hoặc VPN/Tailscale.")
                            .font(.caption2)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.14))
                }

                SimpleLuCIWebView(
                    url: baseLuCIURL,
                    reloadTrigger: reloadTrigger,
                    isLoading: $isLoading,
                    pageTitle: $pageTitle,
                    currentURLString: $currentURLString
                )
            }
            .navigationTitle(pageTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        shortcuts.append(
                            LuCIMenuShortcut(id: UUID(), routerID: routerID, title: pageTitle, urlString: currentURLString)
                        )
                    } label: {
                        Image(systemName: "bookmark.badge.plus")
                    }
                    Button {
                        reloadTrigger = UUID()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
    }
}

private struct SimpleLuCIWebView: UIViewRepresentable {
    let url: URL
    let reloadTrigger: UUID
    @Binding var isLoading: Bool
    @Binding var pageTitle: String
    @Binding var currentURLString: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView()
        wv.navigationDelegate = context.coordinator
        wv.allowsBackForwardNavigationGestures = true
        wv.load(URLRequest(url: url))
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastReload != reloadTrigger {
            context.coordinator.lastReload = reloadTrigger
            uiView.reload()
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let parent: SimpleLuCIWebView
        var lastReload: UUID?
        init(_ parent: SimpleLuCIWebView) { self.parent = parent }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                if let t = webView.title, !t.isEmpty { self.parent.pageTitle = t }
                if let u = webView.url?.absoluteString { self.parent.currentURLString = u }
            }
        }
    }
}
'@

Write-ProjectFile -RelativePath "Sources\Views\SettingsAndKeysView.swift" -Content @'
import SwiftUI
import UIKit

struct SettingsAndKeysView: View {
    let keyStore: KeychainKeyStore
    @ObservedObject var lockManager: BiometricAppLockManager

    @Environment(\.dismiss) private var dismiss
    @State private var keyIDs: [String] = []
    @State private var newKeyID: String = "mt_media_ed25519"
    @State private var generatedPublicKey: String = ""
    @State private var statusBanner: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Bảo mật ứng dụng") {
                    Toggle("Khóa bằng \(lockManager.biometricTypeLabel)", isOn: $lockManager.isBiometricLockEnabled)
                }

                Section("Tạo khóa SSH Ed25519 (Keychain)") {
                    TextField("Tên định danh khóa (Key ID)", text: $newKeyID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Tạo & Lưu khóa SSH mới") {
                        createKey()
                    }
                    .disabled(newKeyID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if !generatedPublicKey.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Public Key (dán vào /etc/dropbear/authorized_keys trên OpenWrt):")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(generatedPublicKey)
                                .font(.caption2.monospaced())
                                .textSelection(.enabled)
                            Button("Sao chép Public Key") {
                                UIPasteboard.general.string = generatedPublicKey
                                statusBanner = "Đã sao chép Public Key vào bộ nhớ tạm."
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }

                Section("Khóa đang lưu trong Keychain (\(keyIDs.count))") {
                    if keyIDs.isEmpty {
                        Text("Chưa có khóa nào.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(keyIDs, id: \.self) { id in
                            HStack {
                                Text(id).font(.body.monospaced())
                                Spacer()
                                Button("Xem Public Key") {
                                    if let pub = try? keyStore.openSSHPublicKey(keyID: id) {
                                        generatedPublicKey = pub
                                    }
                                }
                                .font(.caption)
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                try? keyStore.deleteKey(keyID: keyIDs[idx])
                            }
                            reloadKeys()
                        }
                    }
                }

                if let statusBanner {
                    Section {
                        Text(statusBanner).font(.caption).foregroundStyle(.green)
                    }
                }
            }
            .navigationTitle("Cài đặt & Khóa SSH")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Xong") { dismiss() }
                }
            }
            .onAppear { reloadKeys() }
        }
    }

    private func reloadKeys() {
        keyIDs = keyStore.listKeyIDs()
    }

    private func createKey() {
        let cleanID = newKeyID.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let info = try keyStore.generateAndSaveKey(keyID: cleanID)
            generatedPublicKey = info.openSSHPublicKey
            statusBanner = "Đã tạo khóa \(cleanID) trong Keychain."
            reloadKeys()
        } catch {
            statusBanner = error.localizedDescription
        }
    }
}
'@

Write-ProjectFile -RelativePath "Sources\Views\FleetRootNavigationView.swift" -Content @'
import SwiftUI

private struct DetailSelection: Identifiable, Hashable { let id: UUID }
private struct LuCIPresentation: Identifiable, Equatable {
    let id: UUID
    let routerName: String
    let baseLuCIURL: URL
    let activeRouteLabel: String
}

struct FleetRootNavigationView: View {
    @ObservedObject var fleetViewModel: FleetViewModel
    let keyStore: KeychainKeyStore
    @ObservedObject var lockManager: BiometricAppLockManager

    @State private var selectedDetail: DetailSelection?
    @State private var activeLuCI: LuCIPresentation?
    @State private var editingProfile: ManagedRouterProfile?
    @State private var showAddRouter = false
    @State private var showSettings = false
    @State private var shortcuts: [LuCIMenuShortcut] = LocalPersistence.loadShortcuts()
    @State private var didInitialLoad = false

    var body: some View {
        NavigationStack {
            FleetView(
                viewModel: fleetViewModel,
                onSelectRouter: { item in selectedDetail = DetailSelection(id: item.id) },
                onEditProfile: { profile in editingProfile = profile },
                onAddRouter: { showAddRouter = true },
                onOpenSettings: { showSettings = true }
            )
            .navigationDestination(item: $selectedDetail) { sel in
                detailView(for: sel.id)
            }
        }
        .sheet(isPresented: $showAddRouter) {
            RouterFormView(
                existingProfile: nil,
                availableKeyIDs: keyStore.listKeyIDs(),
                onSave: { newProfile in
                    fleetViewModel.upsertProfile(newProfile)
                    Task { await fleetViewModel.refresh(routerID: newProfile.id) }
                }
            )
        }
        .sheet(item: $editingProfile) { profile in
            RouterFormView(
                existingProfile: profile,
                availableKeyIDs: keyStore.listKeyIDs(),
                onSave: { updated in
                    fleetViewModel.upsertProfile(updated)
                    Task { await fleetViewModel.refresh(routerID: updated.id) }
                }
            )
        }
        .sheet(isPresented: $showSettings) {
            SettingsAndKeysView(keyStore: keyStore, lockManager: lockManager)
        }
        .sheet(item: $activeLuCI) { modal in
            FullLuCIMenuBrowserView(
                routerID: modal.id,
                routerName: modal.routerName,
                baseLuCIURL: modal.baseLuCIURL,
                activeRouteLabel: modal.activeRouteLabel,
                shortcuts: $shortcuts
            )
        }
        .onChange(of: shortcuts) { _, newValue in
            LocalPersistence.saveShortcuts(newValue)
        }
        .task {
            guard !didInitialLoad else { return }
            didInitialLoad = true
            await fleetViewModel.refreshAll()
        }
    }

    @ViewBuilder
    private func detailView(for routerID: UUID) -> some View {
        let item = fleetViewModel.items.first { $0.id == routerID }
        let title = item?.name ?? "Router"
        let routeLabel = fleetViewModel.activeEndpoint(for: routerID).map { "\($0.label) (\($0.host):\($0.sshPort))" } ?? "Chưa kết nối"
        let luciURL = fleetViewModel.luciURL(for: routerID)

        if let telemetry = fleetViewModel.telemetry(for: routerID) {
            RouterTelemetryDetailView(
                routerTitle: title,
                activeRouteLabel: routeLabel,
                telemetry: telemetry,
                previousTelemetry: fleetViewModel.previousTelemetry(for: routerID),
                isRefreshing: fleetViewModel.refreshingRouterIDs.contains(routerID),
                onRefresh: { Task { await fleetViewModel.refresh(routerID: routerID) } },
                onOpenLuCI: luciURL.map { url in
                    { activeLuCI = LuCIPresentation(id: routerID, routerName: title, baseLuCIURL: url, activeRouteLabel: routeLabel) }
                }
            )
        } else {
            VStack(spacing: 12) {
                Text("Chưa có dữ liệu từ \(title)")
                Button("Thu thập ngay") {
                    Task { await fleetViewModel.refresh(routerID: routerID) }
                }
                .buttonStyle(.borderedProminent)
            }
            .navigationTitle(title)
        }
    }
}
'@

Write-Host "Hoan tat tao du an tai $TargetRoot" -ForegroundColor Cyan