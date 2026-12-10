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
            markOffline(profile: profile, reason: "ChÆ°a cáº¥u hÃ¬nh Ä‘Æ°á»ng káº¿t ná»‘i LAN/VPN")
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
            let wanText = res.telemetry.wanIPv4.map { "WAN \($0)" } ?? "WAN: theo giao diá»‡n"

            let cc = (res.telemetry.tcpCongestionControl ?? "N/A").uppercased()
            let qdisc = res.telemetry.defaultQdisc ?? "default"
            let offload = (res.telemetry.flowOffloadHWEnabled == true) ? "HW ON" : ((res.telemetry.flowOffloadEnabled == true) ? "SW ON" : "Táº®T")

            let updated = RouterFleetItem(
                id: profile.id,
                name: profile.name,
                subtitle: "\(res.telemetry.modelText) Â· \(res.usedEndpoint.host)",
                status: reachability,
                activeRoute: routeKind,
                activeEndpointLabel: "\(res.usedEndpoint.label) :\(res.usedEndpoint.sshPort)",
                wanSummary: wanText,
                uptimeText: "Cháº¡y \(formatUptime(res.telemetry.uptimeSeconds))",
                tcpProfileText: "TCP: \(cc) + \(qdisc) Â· Offload: \(offload)",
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
                wanSummary: prev?.wanSummary ?? "Ngoáº¡i tuyáº¿n",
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
            subtitle: host.isEmpty ? profile.roleSubtitle : "\(profile.roleSubtitle) Â· \(host)",
            status: .checking,
            activeRoute: .none,
            activeEndpointLabel: "",
            wanSummary: "Äang kiá»ƒm tra...",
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
