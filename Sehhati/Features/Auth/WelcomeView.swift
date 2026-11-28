import SwiftUI

/// Front door: no "are you a doctor?" choice. Everyone signs in with a phone number; the server decides the role.
struct WelcomeView: View {
    @Environment(AppState.self) private var app
    @State private var showSettings = false
    @State private var showLogin = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 18) {
                        HStack {
                            Button { showSettings = true } label: {
                                Label(L("طريقة العرض"), systemImage: "textformat.size").font(.subheadline.weight(.bold))
                            }
                            .buttonStyle(.bordered).tint(Palette.tealDark)
                            Spacer()
                            Button(app.settings.lang == "en" ? "العربية" : "English") { app.settings.lang = app.settings.lang == "en" ? "ar" : "en" }
                                .buttonStyle(.bordered).tint(Palette.tealDark)
                                .accessibilityLabel(app.settings.lang == "en" ? "التبديل إلى العربية" : "Switch to English")
                        }
                        VStack(spacing: 10) {
                            Image(systemName: "heart.text.square.fill").font(.system(size: 64)).foregroundStyle(.white)
                                .frame(width: 112, height: 112)
                                .background(Palette.teal, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                                .shadow(color: Palette.teal.opacity(0.35), radius: 18, y: 8)
                            Text(L("صحتي")).font(.system(size: 42, weight: .black)).foregroundStyle(Palette.ink)
                            Text(L("اختار دكتورك واحجز موعدك من بيتك")).font(.title3.weight(.semibold)).foregroundStyle(Palette.body).multilineTextAlignment(.center)
                        }
                        .padding(.top, 24)
                        VStack(spacing: 10) {
                            step(1, "person.crop.circle", L("سجّل برقم موبايلك"))
                            step(2, "stethoscope", L("اختار الدكتور والاختصاص"))
                            step(3, "calendar", L("احجز الوقت اللي يناسبك"))
                        }
                        ActionButton(title: L("ابدأ")) { showLogin = true }
                        Text(L("إذا عندك حساب، نفس الخطوة تدخلك لحسابك.")).font(.footnote).foregroundStyle(Palette.body)
                        if app.isTrial {
                            Notice(text: L("وضع التجربة: البيانات تجريبية ومحفوظة على هالجهاز بس. رمز التحقق 123456. تكدر تربط الخادم من «طريقة العرض»."))
                        }
                    }
                    .padding(20)
                }
            }
            .navigationDestination(isPresented: $showLogin) { LoginView() }
            .sheet(isPresented: $showSettings) { NavigationStack { SettingsView() } }
        }
    }

    private func step(_ n: Int, _ icon: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(Palette.tealDark)
                .frame(width: 42, height: 42).background(Palette.tealLight, in: RoundedRectangle(cornerRadius: 12))
            Text("\(n). \(text)").font(.headline).foregroundStyle(Palette.ink)
            Spacer()
        }
        .surface(radius: 18, padding: 12)
    }
}
