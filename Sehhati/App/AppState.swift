import Foundation
import SwiftUI
import Observation

struct Settings: Codable, Equatable {
    var lang: String = "ar"          // ar | en (patient screens)
    var theme: String = "light"      // kept for saved settings; the apps are light only
    var textSize: Int = 0            // 0 normal, 1 large, 2 larger
    var easy: Bool = false           // older users: bigger everything
    var serverURL: String = ""       // empty = trial mode on this phone
}

@MainActor
@Observable
final class AppState {
    #if CLINIC_APP
    /// The doctors' app: doctors and clinic staff only.
    nonisolated static let platform = "clinic"
    #else
    /// The patients' app: guests and patients only.
    nonisolated static let platform = "patient"
    #endif
    var settings: Settings { didSet { save(); apply() } }
    var account: Account?
    var restoring = true
    let demo = DemoBackend(platform: AppState.platform)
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
        let wantsEn = AppState.platform == "patient" && settings.lang == "en" && (account == nil || account?.isPatient == true)
        L10n.lang = wantsEn ? .en : .ar
        if isTrial { api.backend = demo; api.baseURL = nil }
        else if let u = URL(string: settings.serverURL.trimmingCharacters(in: .whitespaces)) { api.backend = RemoteBackend(base: u); api.baseURL = u }
    }

    /// Always light, with white backgrounds (no dark mode).
    var colorScheme: ColorScheme? { .light }
    var layoutDirection: LayoutDirection { L10n.lang == .en ? .leftToRight : .rightToLeft }
    var typeSize: DynamicTypeSize { settings.easy ? .xxxLarge : [.large, .xLarge, .xxLarge][min(max(settings.textSize, 0), 2)] }

    // MARK: session

    func restore() async {
        defer { restoring = false }
        guard Keychain.get() != nil || isTrial else { return }
        if isTrial, await demo.currentToken() == nil { return }
        do {
            let s: SessionCheck = try await api.get("/api/session")
            // A session saved by an older version for an account this app is not for is dropped.
            if AppState.fits(s.user) { account = s.user; enablePush() } else { Keychain.set(nil) }
        } catch let e as APIError where e.status == 401 || e.code == "wrong_platform" {
            Keychain.set(nil)
        } catch {
            // Offline: stay signed out on this launch rather than guessing the role.
        }
        apply()
    }

    /// Which accounts this app signs in. The server enforces the same.
    static func fits(_ a: Account) -> Bool { platform == "clinic" ? a.isClinic : a.isPatient }

    func signedIn(token: String?, user: Account) {
        if let token { Keychain.set(token) }
        account = user
        apply()
        enablePush()
    }

    func logout() async {
        await dropPushToken()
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
