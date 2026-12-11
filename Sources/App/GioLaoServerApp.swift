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
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .blur(radius: lockManager.isLocked ? 14 : 0)
                .allowsHitTesting(!lockManager.isLocked)

                if lockManager.isLocked {
                    VStack(spacing: 18) {
                        Image(systemName: lockManager.biometricTypeLabel == "Touch ID" ? "touchid" : "faceid")
                            .font(.system(size: 52))
                            .foregroundStyle(Color.accentColor)

                        VStack(spacing: 6) {
                            Text("Gió Lào Server đang khóa")
                                .font(.title3.weight(.bold))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("Xác thực bằng \(lockManager.biometricTypeLabel) để truy cập danh sách router và cấu hình mạng.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 24)
                        }

                        if let err = lockManager.errorMessage, !err.isEmpty {
                            Text(err)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.orange)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 24)
                        }

                        Button {
                            Task { await lockManager.authenticate() }
                        } label: {
                            HStack(spacing: 8) {
                                if lockManager.isAuthenticating {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Image(systemName: "lock.open.fill")
                                }
                                Text(lockManager.isAuthenticating ? "Đang xác thực..." : "Mở khóa bằng \(lockManager.biometricTypeLabel)")
                                    .fontWeight(.semibold)
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(lockManager.isAuthenticating)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemBackground).ignoresSafeArea())
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeInOut(duration: 0.2), value: lockManager.isLocked)
            .onChange(of: scenePhase, initial: true) { _, newPhase in
                lockManager.handleScenePhase(newPhase)
            }
        }
    }
}
