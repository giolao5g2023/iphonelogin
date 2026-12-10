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
            Section("ThÃ´ng sá»‘ há»‡ thá»‘ng & NhÃ¢n Kernel") {
                LabeledContent("ÄÆ°á»ng káº¿t ná»‘i", value: activeRouteLabel)
                if let wan = telemetry.wanIPv4 {
                    LabeledContent("IPv4 WAN", value: wan).font(.subheadline.monospaced())
                }
                LabeledContent("Thiáº¿t bá»‹", value: telemetry.modelText)
                LabeledContent("Load (1m)", value: String(format: "%.2f", telemetry.load1m))
                LabeledContent("Äiá»u khiá»ƒn TCP", value: (telemetry.tcpCongestionControl ?? "N/A").uppercased())
                LabeledContent("HÃ ng Ä‘á»£i Qdisc", value: telemetry.defaultQdisc ?? "máº·c Ä‘á»‹nh")
                LabeledContent(
                    "Chuyá»ƒn táº£i luá»“ng",
                    value: telemetry.flowOffloadHWEnabled == true ? "HW Báº¬T" : (telemetry.flowOffloadEnabled == true ? "SW Báº¬T" : "Táº®T")
                )
            }

            Section("Bá»™ Ä‘áº¿m RX / TX / Drop (\(filteredInterfaces.count))") {
                Toggle("Chá»‰ hiá»‡n giao diá»‡n cÃ³ rá»›t gÃ³i (Drop)", isOn: $onlyDrops)

                ForEach(filteredInterfaces) { iface in
                    let p = prevMap[iface.name]
                    let rxDelta = (p != nil && iface.rxDropped > p!.rxDropped) ? iface.rxDropped - p!.rxDropped : 0
                    let txDelta = (p != nil && iface.txDropped > p!.txDropped) ? iface.txDropped - p!.txDropped : 0

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(iface.name).font(.body.weight(.semibold).monospaced())
                            Spacer()
                            if rxDelta > 0 || txDelta > 0 {
                                Text("DROP TÄ‚NG")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.18))
                                    .foregroundStyle(.orange)
                                    .clipShape(Capsule())
                            }
                        }

                        Text("RX: \(ByteCountFormatter.string(fromByteCount: Int64(clamping: iface.rxBytes), countStyle: .binary)) Â· TX: \(ByteCountFormatter.string(fromByteCount: Int64(clamping: iface.txBytes), countStyle: .binary))")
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
        .searchable(text: $searchText, prompt: "TÃ¬m giao diá»‡n (eth0, pppoe-wan, 5GVPN...)")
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
