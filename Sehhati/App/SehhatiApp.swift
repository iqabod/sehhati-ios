import SwiftUI

@main
struct SehhatiApp: App {
    @UIApplicationDelegateAdaptor(PushDelegate.self) private var push
    @State private var app = AppState()

    @ViewBuilder private var root: some View {
        #if DEBUG
        if let shot = Shot.name { ShotRoot(name: shot) } else { RootView() }
        #else
        RootView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
                .environment(app)
                .environment(\.layoutDirection, app.layoutDirection)
                .preferredColorScheme(app.colorScheme)
                .modifier(AppTextSize(chosen: app.typeSize))
                .keyboardDoneButton()
                .tint(AppState.platform == "clinic" ? Palette.navy : Palette.teal)
        }
    }
}

#if CLINIC_APP
/// The doctors' app: sign-in first. Only doctors and clinic staff get in; the server decides who is who.
struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let key = app.account.map { "\($0.role)-\($0.id)" } ?? "signed-out"
        Group {
            if app.restoring {
                ZStack { AppBackground(); ProgressView() }
            } else if let a = app.account, a.isClinic {
                ClinicTabs()
            } else {
                DoctorWelcomeView()
            }
        }
        .id(key)
        .task { await app.restore() }
        .modifier(OpenNotificationsOnTap())
    }
}
#else
/// The patients' app: no sign-in needed to look around. Guests browse doctors and book with their phone number.
struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        // Reading the language here redraws everything when it changes. Guests and patients share the
        // same screens, so signing in while booking keeps the booking on screen.
        let key = app.settings.lang
        Group {
            if app.restoring {
                ZStack { AppBackground(); ProgressView() }
            } else {
                PatientTabs()
            }
        }
        .id(key)
        .task { await app.restore() }
        .modifier(OpenNotificationsOnTap())
    }
}
#endif

/// Tapping a push opens the notifications list on top of whatever is on screen.
struct OpenNotificationsOnTap: ViewModifier {
    @Environment(AppState.self) private var app
    @State private var show = false

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .openNotifications)) { _ in if app.account != nil { show = true } }
            .sheet(isPresented: $show) { NavigationStack { NotificationsView() } }
    }
}
