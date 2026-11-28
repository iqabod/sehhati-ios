import Foundation
import Security

struct APIError: LocalizedError {
    let status: Int
    let code: String
    let message: String
    var errorDescription: String? { message }
}

/// Where requests go: the real server, or the trial data kept on this phone.
protocol Backend: Sendable {
    func send(_ method: String, _ path: String, _ body: [String: Any]?) async throws -> Data
}

// MARK: - Keychain (the session token never goes to UserDefaults)

enum Keychain {
    static let service = "iq.sehhati.session"
    static func get() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func set(_ v: String?) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        SecItemDelete(base as CFDictionary)
        guard let v, let d = v.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = d
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}

// MARK: - The real server

struct RemoteBackend: Backend {
    let base: URL
    /// patient | clinic: the server signs in only this app's accounts and locks the session to it.
    var platform: String = AppState.platform

    func send(_ method: String, _ path: String, _ body: [String: Any]?) async throws -> Data {
        guard let url = URL(string: path, relativeTo: base) else { throw APIError(status: 0, code: "bad_url", message: L("عنوان الخادم مو صحيح")) }
        var r = URLRequest(url: url, timeoutInterval: body?["image"] != nil ? 60 : 15)
        r.httpMethod = method
        r.setValue("app", forHTTPHeaderField: "X-Sehhati-Client")
        r.setValue(platform, forHTTPHeaderField: "X-Sehhati-Platform")
        if let t = Keychain.get() { r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp): (Data, URLResponse)
        do { (data, resp) = try await URLSession.shared.data(for: r) } catch {
            let timeout = (error as? URLError)?.code == .timedOut
            throw APIError(status: 0, code: timeout ? "timeout" : "network",
                           message: L(timeout ? "الاتصال بطيء هسه. جرّب مرة ثانية بعد شوية" : "ما گدرنا نوصل للخادم. تأكد إن الإنترنت شغّال وجرّب مرة ثانية"))
        }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if !(200..<300).contains(status) {
            let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            throw APIError(status: status, code: j?["error"] as? String ?? "http_\(status)", message: L(j?["message"] as? String ?? "صار خلل، جرّب مرة ثانية"))
        }
        return data
    }
}

// MARK: - Typed calls

@MainActor
final class API {
    var backend: Backend
    var baseURL: URL?
    init(backend: Backend, baseURL: URL?) { self.backend = backend; self.baseURL = baseURL }

    private let decoder = JSONDecoder()
    func call<T: Decodable>(_ method: String, _ path: String, _ body: [String: Any]? = nil) async throws -> T {
        let data = try await backend.send(method, path, body)
        do { return try decoder.decode(T.self, from: data) } catch {
            throw APIError(status: 0, code: "decode", message: L("الخادم رجّع شي ما نفهمه. حدّث التطبيق أو جرّب بعدين"))
        }
    }
    func get<T: Decodable>(_ path: String) async throws -> T { try await call("GET", path) }
    func post<T: Decodable>(_ path: String, _ body: [String: Any] = [:]) async throws -> T { try await call("POST", path, body) }
    func raw(_ path: String) async throws -> Data { try await backend.send("GET", path, nil) }

    static func q(_ items: [String: String]) -> String {
        var c = URLComponents()
        c.queryItems = items.filter { !$0.value.isEmpty }.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        let s = c.percentEncodedQuery ?? ""
        return s.isEmpty ? "" : "?" + s
    }
    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? s }

    /// A full link for the phone's browser (prescription PDFs, the clinic QR page).
    func absolute(_ path: String) -> URL? { baseURL.flatMap { URL(string: path, relativeTo: $0)?.absoluteURL } }
}
