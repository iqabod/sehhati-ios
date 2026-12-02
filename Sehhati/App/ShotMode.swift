#if DEBUG
import SwiftUI

/// Screenshot mode (debug builds only, used by the screen check in CI): opens one screen with trial data.
///   SEHHATI_SHOT=<screen>  — see `screen` below. Nothing here exists in the builds people install.
enum Shot {
    static let name = ProcessInfo.processInfo.environment["SEHHATI_SHOT"]
}

private struct Ignore: Decodable {}

struct ShotRoot: View {
    let name: String
    @Environment(AppState.self) private var app
    @State private var ready = false

    var body: some View {
        Group { if ready { screen } else { ProgressView() } }
            .task { await setup(); ready = true }
    }

    /// Sign in with a trial account the screen needs; the patient also gets one booking.
    private func setup() async {
        let who: String?
        #if CLINIC_APP
        who = name == "welcome" ? nil : name.hasPrefix("reception") ? "07801112222" : "07701234567"
        #else
        who = name.hasPrefix("guest") || name == "login" ? nil : "07712345678"
        #endif
        guard let who else { return }
        do {
            let _: Ignore = try await app.api.post("/api/auth/otp/start", ["phone": who])
            let r: VerifyResult = try await app.api.post("/api/auth/otp/verify", ["phone": who, "code": "123456"])
            if let u = r.user { app.signedIn(token: r.token, user: u); return }
            let s: SessionResult = try await app.api.post("/api/patients/register", ["registrationToken": r.registrationToken ?? "", "fullName": "عبدالرحمن محمد الكريم", "gender": "male", "birthDate": "1990-05-01"])
            app.signedIn(token: s.token, user: s.user)
            let _: Ignore = try await app.api.post("/api/appointments", ["doctorId": "d1", "day": Fmt.addDays(Fmt.today, 1), "startMin": 600, "reason": "مراجعة"])
        } catch {}
    }

    @ViewBuilder private var screen: some View {
        switch name {
        #if CLINIC_APP
        case "welcome": DoctorWelcomeView()
        case "today", "reception": ClinicTabs()
        case "appointments": NavigationStack { ClinicAppointmentsView() }
        case "patients": NavigationStack { ClinicPatientsView() }
        case "file": NavigationStack { PatientFileView(patientId: "cp_0") }
        case "ledger": NavigationStack { LedgerView() }
        case "more": NavigationStack { ClinicMoreView() }
        case "reports": NavigationStack { ReportsView() }
        case "hours": NavigationStack { HoursView() }
        case "display": QueueDisplayView()
        case "booking": NavigationStack { Color.clear.sheet(isPresented: .constant(true)) { ManualBookingSheet { _ in } } }
        #else
        case "guest", "home": PatientTabs()
        case "doctor": NavigationStack { DoctorDetailView(doctorId: "d1") }
        case "appointments": NavigationStack { MyAppointmentsView() }
        case "account": NavigationStack { AccountView() }
        case "guest_account": NavigationStack { GuestAccountView() }
        case "login": NavigationStack { LoginView() }
        #endif
        case "settings": NavigationStack { SettingsView() }
        default: Text("unknown screen: \(name)")
        }
    }
}
#endif
