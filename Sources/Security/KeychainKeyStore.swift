import CryptoKit
import Foundation
import Security

enum KeychainKeyStoreError: Error, LocalizedError {
    case keyNotFound
    case invalidKeyData
    case unhandledStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .keyNotFound:
            return "Chưa tạo hoặc chưa tìm thấy khóa SSH Ed25519 trong Keychain."
        case .invalidKeyData:
            return "Dữ liệu khóa SSH Ed25519 không hợp lệ."
        case .unhandledStatus(let status):
            return "Lỗi lưu trữ Keychain (mã \(status))."
        }
    }
}

struct StoredEd25519KeyInfo: Identifiable, Equatable {
    let id: String
    let label: String
    let openSSHPublicKey: String
}

final class KeychainKeyStore: @unchecked Sendable {
    private let service: String

    init(service: String = "vn.giolao.server.ssh.ed25519") {
        self.service = service
    }

    @discardableResult
    func generateAndSaveKey(keyID: String, comment: String = "giolaoserver-iphone") throws -> StoredEd25519KeyInfo {
        let privateKey = Curve25519.Signing.PrivateKey()
        try saveRawSeed(privateKey.rawRepresentation, for: keyID)
        let pub = Self.makeOpenSSHPublicKey(from: privateKey.publicKey, comment: comment)
        return StoredEd25519KeyInfo(id: keyID, label: comment, openSSHPublicKey: pub)
    }

    func saveRawSeed(_ rawSeed: Data, for keyID: String) throws {
        guard rawSeed.count == 32 else { throw KeychainKeyStoreError.invalidKeyData }
        let query = baseQuery(for: keyID)
        let updates: [String: Any] = [
            kSecValueData as String: rawSeed,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let status = SecItemUpdate(query as CFDictionary, updates as CFDictionary)
        if status == errSecSuccess { return }

        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = rawSeed
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainKeyStoreError.unhandledStatus(addStatus)
            }
            return
        }
        throw KeychainKeyStoreError.unhandledStatus(status)
    }

    func loadPrivateKey(keyID: String) throws -> Curve25519.Signing.PrivateKey {
        var query = baseQuery(for: keyID)
        query[kSecReturnData as String] = kCFBooleanTrue as Any
        query[kSecMatchLimit as String] = kSecMatchLimitOne as Any

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { throw KeychainKeyStoreError.keyNotFound }
        guard status == errSecSuccess else { throw KeychainKeyStoreError.unhandledStatus(status) }
        guard let rawSeed = item as? Data, rawSeed.count == 32 else {
            throw KeychainKeyStoreError.invalidKeyData
        }
        return try Curve25519.Signing.PrivateKey(rawRepresentation: rawSeed)
    }

    func openSSHPublicKey(keyID: String, comment: String = "giolaoserver-iphone") throws -> String {
        let priv = try loadPrivateKey(keyID: keyID)
        return Self.makeOpenSSHPublicKey(from: priv.publicKey, comment: comment)
    }

    func deleteKey(keyID: String) throws {
        let status = SecItemDelete(baseQuery(for: keyID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainKeyStoreError.unhandledStatus(status)
        }
    }

    func listKeyIDs() -> [String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: kCFBooleanTrue as Any,
            kSecMatchLimit as String: kSecMatchLimitAll as Any
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let rows = result as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { $0[kSecAttrAccount as String] as? String }.sorted()
    }

    private func baseQuery(for keyID: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: keyID
        ]
    }

    static func makeOpenSSHPublicKey(from publicKey: Curve25519.Signing.PublicKey, comment: String) -> String {
        let keyType = "ssh-ed25519"
        let typeBytes = Data(keyType.utf8)
        let rawPub = publicKey.rawRepresentation

        var blob = Data()
        blob.append(uint32BigEndian(UInt32(typeBytes.count)))
        blob.append(typeBytes)
        blob.append(uint32BigEndian(UInt32(rawPub.count)))
        blob.append(rawPub)

        return "\(keyType) \(blob.base64EncodedString()) \(comment)"
    }

    private static func uint32BigEndian(_ value: UInt32) -> Data {
        var big = value.bigEndian
        return Data(bytes: &big, count: MemoryLayout<UInt32>.size)
    }
}
