import SwiftUI
import Security

/// Session holder. Real Supabase Google/PKCE sign-in comes next; this stores tokens in the Keychain.
final class Session: ObservableObject {
    @Published var signedIn = false
    init() {
        // CI screenshot mode only (no real session is created).
        if ProcessInfo.processInfo.environment["TAYF_PREVIEW_HOME"] == "1" { signedIn = true }
        else { signedIn = Keychain.read("access_token") != nil }
    }
    func signOut() { Keychain.delete("access_token"); Keychain.delete("refresh_token"); signedIn = false }
}

enum Keychain {
    static func save(_ key: String, _ value: String) {
        delete(key)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key,
                                kSecValueData as String: Data(value.utf8)]
        SecItemAdd(q as CFDictionary, nil)
    }
    static func read(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func delete(_ key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
    }
}
