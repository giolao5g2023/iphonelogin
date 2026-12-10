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
        let routeLabel = fleetViewModel.activeEndpoint(for: routerID).map { "\($0.label) (\($0.host):\($0.sshPort))" } ?? "ChÆ°a káº¿t ná»‘i"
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
                Text("ChÆ°a cÃ³ dá»¯ liá»‡u tá»« \(title)")
                Button("Thu tháº­p ngay") {
                    Task { await fleetViewModel.refresh(routerID: routerID) }
                }
                .buttonStyle(.borderedProminent)
            }
            .navigationTitle(title)
        }
    }
}
