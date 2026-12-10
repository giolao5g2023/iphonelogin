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
                Section("Báº£o máº­t á»©ng dá»¥ng") {
                    Toggle("KhÃ³a báº±ng \(lockManager.biometricTypeLabel)", isOn: $lockManager.isBiometricLockEnabled)
                }

                Section("Táº¡o khÃ³a SSH Ed25519 (Keychain)") {
                    TextField("TÃªn Ä‘á»‹nh danh khÃ³a (Key ID)", text: $newKeyID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Táº¡o & LÆ°u khÃ³a SSH má»›i") {
                        createKey()
                    }
                    .disabled(newKeyID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if !generatedPublicKey.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Public Key (dÃ¡n vÃ o /etc/dropbear/authorized_keys trÃªn OpenWrt):")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(generatedPublicKey)
                                .font(.caption2.monospaced())
                                .textSelection(.enabled)
                            Button("Sao chÃ©p Public Key") {
                                UIPasteboard.general.string = generatedPublicKey
                                statusBanner = "ÄÃ£ sao chÃ©p Public Key vÃ o bá»™ nhá»› táº¡m."
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }

                Section("KhÃ³a Ä‘ang lÆ°u trong Keychain (\(keyIDs.count))") {
                    if keyIDs.isEmpty {
                        Text("ChÆ°a cÃ³ khÃ³a nÃ o.")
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
            .navigationTitle("CÃ i Ä‘áº·t & KhÃ³a SSH")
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
            statusBanner = "ÄÃ£ táº¡o khÃ³a \(cleanID) trong Keychain."
            reloadKeys()
        } catch {
            statusBanner = error.localizedDescription
        }
    }
}
