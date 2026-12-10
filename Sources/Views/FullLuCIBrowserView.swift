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
                        Text("Káº¿t ná»‘i HTTP khÃ´ng mÃ£ hÃ³a â€” chá»‰ dÃ¹ng qua LAN tin cáº­y hoáº·c VPN/Tailscale.")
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
                    Button("ÄÃ³ng") { dismiss() }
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
