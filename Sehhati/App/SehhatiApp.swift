import SwiftUI

@main
struct SehhatiApp: App {
    @State private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(\.layoutDirection, app.layoutDirection)
                .preferredColorScheme(app.colorScheme)
                .dynamicTypeSize(app.typeSize)
                .tint(Palette.teal)
        }
    }
}

/// Guests and patients → the patient screens. Doctors, staff and admins → their own screens, after signing in.
struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        // Reading the language here redraws everything when it changes. Guests and patients share the
        // same screens, so signing in while booking keeps the booking on screen.
        let a = app.account
        let key = "\(app.settings.lang)-\(a == nil || a?.isPatient == true ? "patient" : a!.role)"
        Group {
            if app.restoring {
                ZStack { AppBackground(); ProgressView() }
            } else if let a = app.account, !a.isPatient {
                if a.isClinic { ClinicTabs() }
                else if a.isAdmin { AdminTabs() }
                else { PatientTabs() }
            } else {
                // No sign-in needed to look around: guests browse doctors and book with their phone number.
                PatientTabs()
            }
        }
        .id(key)
        .task { await app.restore() }
    }
}
