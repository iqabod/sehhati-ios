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

/// Signed out → welcome. Signed in → the screens for the role the server gave this account.
struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        // Reading the language here redraws everything when it changes.
        let key = "\(app.settings.lang)-\(app.account?.role ?? "-")"
        Group {
            if app.restoring {
                ZStack { AppBackground(); ProgressView() }
            } else if let a = app.account {
                if a.isPatient { PatientTabs() }
                else if a.isClinic { ClinicTabs() }
                else if a.isAdmin { AdminTabs() }
                else { WelcomeView() }
            } else {
                WelcomeView()
            }
        }
        .id(key)
        .task { await app.restore() }
    }
}
