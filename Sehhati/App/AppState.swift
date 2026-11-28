import Foundation
import SwiftUI
import Observation

struct Settings: Codable, Equatable {
    var lang: String = "ar"          // ar | en (patient screens)
    var theme: String = "system"     // system | light | dark
    var glass: Bool = true           // Liquid Glass on iOS 26, frosted glass before
    var textSize: Int = 0            // 0 normal, 1 large, 2 larger
    var easy: Bool = false           // older users: bigger everything
    var serverURL: String = ""       // empty = trial mode on this phone
}

@MainActor
@Observable
final class AppState {
    var settings: Settings { didSet { save(); apply() } }
    var account: Account?
    var restoring = true
    let demo = DemoBackend()
    private(set) var api: API

    var isTrial: Bool { settings.serverURL.trimmingCharacters(in: .whitespaces).isEmpty }

    init() {
        let saved = UserDefaults.standard.data(forKey: "settings").flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
        settings = saved
        api = API(backend: demo, baseURL: nil)
        apply()
    }

    private func save() { if let d = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(d, forKey: "settings") } }

    /// Language and server follow the settings. Clinic and admin screens stay Arabic.
    func apply() {
        let wantsEn = settings.lang == "en" && (account == nil || account?.isPatient == true)
        L10n.lang = wantsEn ? .en : .ar
        if isTrial { api.backend = demo; api.baseURL = nil }
        else if let u = URL(string: settings.serverURL.trimmingCharacters(in: .whitespaces)) { api.backend = RemoteBackend(base: u); api.baseURL = u }
    }

    var colorScheme: ColorScheme? { settings.theme == "dark" ? .dark : settings.theme == "light" ? .light : nil }
    var layoutDirection: LayoutDirection { L10n.lang == .en ? .leftToRight : .rightToLeft }
    var typeSize: DynamicTypeSize { settings.easy ? .xxxLarge : [.large, .xLarge, .xxLarge][min(max(settings.textSize, 0), 2)] }

    // MARK: session

    func restore() async {
        defer { restoring = false }
        guard Keychain.get() != nil || isTrial else { return }
        if isTrial, await demo.currentToken() == nil { return }
        do {
            let s: SessionCheck = try await api.get("/api/session")
            account = s.user
        } catch let e as APIError where e.status == 401 {
            Keychain.set(nil)
        } catch {
            // Offline: stay signed out on this launch rather than guessing the role.
        }
        apply()
    }

    func signedIn(token: String?, user: Account) {
        if let token { Keychain.set(token) }
        account = user
        apply()
    }

    func logout() async {
        let _: OK? = try? await api.post("/api/auth/logout")
        Keychain.set(nil)
        await demo.signOut()
        account = nil
        apply()
    }

    /// The server says the session ended (suspended, signed out elsewhere).
    func handle(_ error: Error) {
        if let e = error as? APIError, e.status == 401, account != nil {
            Keychain.set(nil)
            account = nil
            apply()
        }
    }
}
