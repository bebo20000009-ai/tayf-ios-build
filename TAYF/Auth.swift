import SwiftUI
import AuthenticationServices
import CryptoKit

/// Supabase Google sign-in with PKCE through the system browser.
final class AuthService: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published var busy = false
    @Published var failed = false
    private var web: ASWebAuthenticationSession?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    private static func b64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    func signIn(session: Session) {
        busy = true; failed = false
        var raw = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, raw.count, &raw)
        let verifier = Self.b64url(Data(raw))
        let challenge = Self.b64url(Data(SHA256.hash(data: Data(verifier.utf8))))
        var c = URLComponents(string: Config.supabaseURL + "/auth/v1/authorize")!
        c.queryItems = [
            .init(name: "provider", value: "google"),
            .init(name: "redirect_to", value: Config.redirect),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "s256"),
            .init(name: "scopes", value: "openid email profile"),
        ]
        let s = ASWebAuthenticationSession(url: c.url!, callbackURLScheme: "com.tayf.app") { [weak self] url, _ in
            guard let self = self else { return }
            guard let url = url,
                  let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "code" })?.value else {
                DispatchQueue.main.async { self.busy = false }
                return
            }
            Task { await self.exchange(code: code, verifier: verifier, session: session) }
        }
        s.presentationContextProvider = self
        s.prefersEphemeralWebBrowserSession = false
        web = s
        s.start()
    }

    @MainActor private func finish(_ ok: Bool) { busy = false; failed = !ok }

    private func exchange(code: String, verifier: String, session: Session) async {
        var r = URLRequest(url: URL(string: Config.supabaseURL + "/auth/v1/token?grant_type=pkce")!)
        r.httpMethod = "POST"
        r.setValue(Config.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["auth_code": code, "code_verifier": verifier])
        do {
            let (data, resp) = try await URLSession.shared.data(for: r)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let j = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let at = j["access_token"] as? String else { await finish(false); return }
            Keychain.save("access_token", at)
            if let rt = j["refresh_token"] as? String { Keychain.save("refresh_token", rt) }
            await MainActor.run { session.signedIn = true; busy = false }
        } catch { await finish(false) }
    }
}
