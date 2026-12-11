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
                Section("Bảo mật ứng dụng") {
                    Toggle("Khóa bằng \(lockManager.biometricTypeLabel)", isOn: $lockManager.isBiometricLockEnabled)
                }

                Section("Tạo khóa SSH Ed25519 (Keychain)") {
                    TextField("Tên định danh khóa (Key ID)", text: $newKeyID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Tạo & Lưu khóa SSH mới") {
                        createKey()
                    }
                    .disabled(newKeyID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if !generatedPublicKey.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Public Key (dán vào /etc/dropbear/authorized_keys trên OpenWrt):")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(generatedPublicKey)
                                .font(.caption2.monospaced())
                                .textSelection(.enabled)
                            Button("Sao chép Public Key") {
                                UIPasteboard.general.string = generatedPublicKey
                                statusBanner = "Đã sao chép Public Key vào bộ nhớ tạm."
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }

                Section("Khóa đang lưu trong Keychain (\(keyIDs.count))") {
                    if keyIDs.isEmpty {
                        Text("Chưa có khóa nào.")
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
            .navigationTitle("Cài đặt & Khóa SSH")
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
            statusBanner = "Đã tạo khóa \(cleanID) trong Keychain."
            reloadKeys()
        } catch {
            statusBanner = error.localizedDescription
        }
    }
}
