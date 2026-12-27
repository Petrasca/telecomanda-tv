import Foundation
import Security
import SwiftData
import TVCore

@Model
final class SavedTV {
    var id: UUID
    var name: String
    var host: String
    var model: String
    var mac: String?
    var tokenAuth: Bool

    init(host: String, info: DeviceInfo) {
        id = UUID()
        name = info.name
        self.host = host
        model = info.model
        mac = info.wifiMAC
        tokenAuth = info.tokenAuth
    }

    /// Seriile „The Frame” trec în Art Mode la apăsare scurtă și se opresc doar la apăsare lungă.
    var isFrame: Bool { model.uppercased().contains("LS03") }
}

/// Token-ul de asociere și amprenta certificatului stau în Keychain, nu în baza de date.
enum Keychain {
    static func read(_ key: String) -> String? {
        var query = base(key)
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ key: String, _ value: String?) {
        SecItemDelete(base(key) as CFDictionary)
        guard let value else { return }
        var query = base(key)
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    private static func base(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "telecomanda-tv",
         kSecAttrAccount as String: key]
    }
}
