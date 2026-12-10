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
            biometricTypeLabel = "Máº­t mÃ£ thiáº¿t bá»‹"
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
            let ok = try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Má»Ÿ khÃ³a GiÃ³ LÃ o Server")
            isLocked = !ok
        } catch {
            isLocked = true
            errorMessage = error.localizedDescription
        }
    }
}
