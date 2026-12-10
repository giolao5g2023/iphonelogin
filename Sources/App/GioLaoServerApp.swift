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
                        Text("GiÃ³ LÃ o Server Ä‘ang khÃ³a")
                            .font(.title3.weight(.bold))
                        if let err = lockManager.errorMessage {
                            Text(err).font(.caption).foregroundStyle(.orange)
                        }
                        Button("Má»Ÿ khÃ³a báº±ng \(lockManager.biometricTypeLabel)") {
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
