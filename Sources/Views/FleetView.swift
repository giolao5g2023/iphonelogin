import SwiftUI

struct FleetView: View {
    @ObservedObject var viewModel: FleetViewModel
    let onSelectRouter: (RouterFleetItem) -> Void
    let onEditProfile: (ManagedRouterProfile) -> Void
    let onAddRouter: () -> Void
    let onOpenSettings: () -> Void

    @State private var filter: FilterMode = .all

    enum FilterMode: String, CaseIterable {
        case all = "Táº¥t cáº£"
        case alerts = "Cáº£nh bÃ¡o"
        case lan = "LAN"
        case vpn = "VPN"
        case offline = "Ngoáº¡i tuyáº¿n"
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

            Section("Danh sÃ¡ch Router (\(filteredItems.count))") {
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
                                Text("Â·")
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
                                        Text("âš ï¸ \(alert.interfaceName) \(alert.direction) rá»›t +\(alert.deltaCount) (tá»•ng \(alert.totalCount))")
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
                            Button("Sá»­a") { onEditProfile(profile) }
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
        .navigationTitle("GiÃ³ LÃ o Server")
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
