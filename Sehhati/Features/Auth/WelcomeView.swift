import SwiftUI

/// The account tab before signing in. Looking around and booking need no account; the phone number is
/// checked by code only when a booking is confirmed. Doctors, clinic staff and admins sign in here with
/// their number: there is no role to pick, the server decides it.
struct GuestAccountView: View {
    @Environment(AppState.self) private var app
    @State private var showLogin = false
    @State private var showStaffLogin = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Spacer()
                        Button(app.settings.lang == "en" ? "العربية" : "English") { app.settings.lang = app.settings.lang == "en" ? "ar" : "en" }
                            .buttonStyle(.bordered).tint(Palette.tealDark)
                            .accessibilityLabel(app.settings.lang == "en" ? "التبديل إلى العربية" : "Switch to English")
                    }
                    VStack(spacing: 10) {
                        Image(systemName: "heart.text.square.fill").font(.system(size: 54)).foregroundStyle(.white)
                            .frame(width: 96, height: 96)
                            .background(Palette.teal, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        Text(L("صحتي")).font(.system(size: 36, weight: .black)).foregroundStyle(Palette.ink)
                        Text(L("اختار دكتورك واحجز موعدك من بيتك")).font(.headline).foregroundStyle(Palette.body).multilineTextAlignment(.center)
                    }
                    VStack(spacing: 10) {
                        step(1, "stethoscope", L("اختار الدكتور والاختصاص"))
                        step(2, "calendar", L("احجز الوقت اللي يناسبك"))
                        step(3, "checkmark.shield", L("أكّد برقم موبايلك ورمز يوصلك"))
                    }
                    ActionButton(title: L("سجّل دخول برقمك")) { showLogin = true }
                    Text(L("تكدر تتصفح وتحجز بدون حساب. رقمك نطلبه بس لما تأكد الحجز.")).font(.footnote).foregroundStyle(Palette.body).multilineTextAlignment(.center)
                    NavigationLink { SettingsView() } label: {
                        HStack { Image(systemName: "textformat.size").foregroundStyle(Palette.tealDark).frame(width: 30); Text(L("طريقة العرض")).font(.headline).foregroundStyle(Palette.ink); Spacer() }
                            .surface(radius: 16)
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("للأطباء وموظفي العيادات")).font(.headline)
                        Text(L("حسابات الأطباء تنعمل من إدارة صحتي، وموظف العيادة يضيفه الطبيب. ادخل برقمك المسجّل.")).font(.footnote).foregroundStyle(Palette.body)
                        ActionButton(title: L("دخول الأطباء والعيادات"), color: Palette.navy, outline: true, small: true) { showStaffLogin = true }
                    }
                    .surface()
                    if app.isTrial {
                        Notice(text: L("وضع التجربة: البيانات تجريبية ومحفوظة على هالجهاز بس. رمز التحقق 123456. تكدر تربط الخادم من «طريقة العرض»."))
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle(L("حسابي"))
        .navigationDestination(isPresented: $showLogin) { LoginView() }
        .navigationDestination(isPresented: $showStaffLogin) { LoginView(reason: L("ادخل برقم الموبايل المسجّل بحساب العيادة.")) }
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
