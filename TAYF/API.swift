import Foundation

enum APIError: Error { case unauthorized, network, server(Int) }

/// PostgREST + RPC client. Only an auth-invalid response (401) may clear the session.
enum API {
    static var token: String? { Keychain.read("access_token") }

    static func userId() -> String? {
        guard let t = token else { return nil }
        let parts = t.split(separator: ".")
        guard parts.count > 1 else { return nil }
        var b = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return j["sub"] as? String
    }

    private static func request(_ path: String, method: String, body: Any? = nil, prefer: String? = nil) async throws -> Data {
        guard let url = URL(string: Config.supabaseURL + path) else { throw APIError.network }
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.timeoutInterval = 20
        r.setValue(Config.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + (token ?? Config.anonKey), forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let p = prefer { r.setValue(p, forHTTPHeaderField: "Prefer") }
        if let b = body { r.httpBody = try JSONSerialization.data(withJSONObject: b) }
        do {
            let (d, resp) = try await URLSession.shared.data(for: r)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 { throw APIError.unauthorized }
            guard (200..<300).contains(code) else { throw APIError.server(code) }
            return d
        } catch let e as APIError { throw e } catch { throw APIError.network }
    }

    static func upload(_ path: String, _ data: Data, contentType: String) async throws {
        guard let url = URL(string: Config.supabaseURL + "/storage/v1/object/" + path) else { throw APIError.network }
        var r = URLRequest(url: url)
        r.httpMethod = "PUT"
        r.timeoutInterval = 60
        r.setValue(Config.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + (token ?? Config.anonKey), forHTTPHeaderField: "Authorization")
        r.setValue(contentType, forHTTPHeaderField: "Content-Type")
        r.setValue("true", forHTTPHeaderField: "x-upsert")
        r.setValue("0", forHTTPHeaderField: "cache-control")
        r.httpBody = data
        do {
            let (_, resp) = try await URLSession.shared.data(for: r)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 { throw APIError.unauthorized }
            guard (200..<300).contains(code) else { throw APIError.server(code) }
        } catch let e as APIError { throw e } catch { throw APIError.network }
    }

    /// true = present, false = definitively missing (404), nil = unknown (network, permission, anything else).
    static func avatarExists(_ path: String) async -> Bool? {
        guard let url = URL(string: Config.supabaseURL + "/storage/v1/object/authenticated/" + path) else { return nil }
        var r = URLRequest(url: url)
        r.timeoutInterval = 20
        r.setValue(Config.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + (token ?? Config.anonKey), forHTTPHeaderField: "Authorization")
        guard let (_, resp) = try? await URLSession.shared.data(for: r) else { return nil }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 200 { return true }
        if code == 404 { return false }
        return nil
    }

    static func imageData(_ path: String) async -> Data? {
        guard let url = URL(string: Config.supabaseURL + "/storage/v1/object/authenticated/" + path) else { return nil }
        var r = URLRequest(url: url)
        r.timeoutInterval = 30
        r.setValue(Config.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + (token ?? Config.anonKey), forHTTPHeaderField: "Authorization")
        guard let (d, resp) = try? await URLSession.shared.data(for: r),
              let code = (resp as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) else { return nil }
        return d
    }

    static func get(_ path: String) async throws -> [[String: Any]] {
        let d = try await request("/rest/v1/" + path, method: "GET")
        return (try? JSONSerialization.jsonObject(with: d) as? [[String: Any]]) ?? []
    }
    @discardableResult
    static func post(_ path: String, _ body: [String: Any]) async throws -> Data {
        try await request("/rest/v1/" + path, method: "POST", body: body, prefer: "return=representation")
    }
    @discardableResult
    static func patch(_ path: String, _ body: [String: Any]) async throws -> Data {
        try await request("/rest/v1/" + path, method: "PATCH", body: body, prefer: "return=representation")
    }
    @discardableResult
    static func rpc(_ name: String, _ args: [String: Any]) async throws -> Data {
        try await request("/rest/v1/rpc/" + name, method: "POST", body: args)
    }
}
