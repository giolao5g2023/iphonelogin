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
        case .all:
            return viewModel.items
        case .alerts:
            return viewModel.items.filter { $0.hasDropAlert || $0.status == .degraded }
        case .lan:
            return viewModel.items.filter { $0.activeRoute == .lan }
        case .vpn:
            return viewModel.items.filter { $0.activeRoute == .vpn }
        case .offline:
            return viewModel.items.filter { $0.status == .offline }
        }
    }

    private var onlineCount: Int {
        viewModel.items.filter { $0.status == .online || $0.status == .degraded }.count
    }

    private var alertCount: Int {
        viewModel.items.filter { $0.hasDropAlert || $0.status == .degraded }.count
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        summaryBadge(
                            title: "Thiết bị",
                            value: "\(viewModel.items.count)",
                            tint: .blue
                        )
                        summaryBadge(
                            title: "Trực tuyến",
                            value: "\(onlineCount)",
                            tint: .green
                        )
                        summaryBadge(
                            title: "Cảnh báo",
                            value: "\(alertCount)",
                            tint: alertCount > 0 ? .orange : .secondary
                        )
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(FilterMode.allCases, id: \.self) { mode in
                                Button {
                                    filter = mode
                                } label: {
                                    Text(mode.rawValue)
                                        .font(.footnote.weight(filter == mode ? .semibold : .regular))
                                        .lineLimit(1)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(
                                            filter == mode
                                                ? Color.accentColor
                                                : Color(.secondarySystemGroupedBackground)
                                        )
                                        .foregroundStyle(filter == mode ? .white : .primary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            }

            Section("Danh sách Router (\(filteredItems.count))") {
                if filteredItems.isEmpty {
                    VStack(spacing: 8) {
                        Text("Không có router phù hợp bộ lọc \"\(filter.rawValue)\".")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        Button("Thêm Router mới", action: onAddRouter)
                            .font(.footnote.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                } else {
                    ForEach(filteredItems) { item in
                        Button {
                            onSelectRouter(item)
                        } label: {
                            routerCardRow(item)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if let profile = viewModel.profiles.first(where: { $0.id == item.id }) {
                                Button("Sửa") {
                                    onEditProfile(profile)
                                }
                                .tint(.indigo)
                            }
                        }
                    }
                    .onDelete { offsets in
                        let idsToDelete = Set(offsets.map { filteredItems[$0].id })
                        let profileOffsets = IndexSet(
                            viewModel.profiles.enumerated().compactMap { idx, profile in
                                idsToDelete.contains(profile.id) ? idx : nil
                            }
                        )
                        viewModel.deleteProfiles(at: profileOffsets)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Gió Lào Server")
        .navigationBarTitleDisplayMode(.large)
        .refreshable {
            await viewModel.refreshAll()
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button(action: onOpenSettings) {
                    Image(systemName: "key.shield")
                }
                .accessibilityLabel("Cài đặt và Khóa SSH")

                Button(action: onAddRouter) {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Thêm Router")
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await viewModel.refreshAll() }
                } label: {
                    if viewModel.isRefreshingAll {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(viewModel.isRefreshingAll)
                .accessibilityLabel("Làm mới tất cả")
            }
        }
    }

    @ViewBuilder
    private func routerCardRow(_ item: RouterFleetItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(statusColor(item.status))
                    .frame(width: 10, height: 10)

                Text(item.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(item.activeEndpointLabel.isEmpty ? item.activeRoute.rawValue : item.activeEndpointLabel)
                    .font(.caption2.weight(.semibold).monospaced())
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(routeTint(item.activeRoute).opacity(0.15))
                    .foregroundStyle(routeTint(item.activeRoute))
                    .clipShape(Capsule())
            }

            Text(item.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text(item.wanSummary)
                    .lineLimit(1)
                Text("·")
                Text(item.uptimeText)
                    .lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(.primary)

            if !item.tcpProfileText.isEmpty {
                Text(item.tcpProfileText)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !item.dropAlerts.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(item.dropAlerts) { alert in
                        Text("⚠️ \(alert.interfaceName) \(alert.direction) rớt +\(alert.deltaCount) (tổng \(alert.totalCount))")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(.vertical, 4)
    }

    private func summaryBadge(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func statusColor(_ status: RouterReachability) -> Color {
        switch status {
        case .online: return .green
        case .degraded: return .orange
        case .offline: return .red
        case .checking: return .blue
        }
    }

    private func routeTint(_ route: ActiveRouteKind) -> Color {
        switch route {
        case .lan: return .blue
        case .vpn: return .purple
        case .none: return .secondary
        }
    }
}
