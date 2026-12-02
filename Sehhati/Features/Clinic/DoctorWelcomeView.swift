import SwiftUI

/// Front door of «صحتي للأطباء». Sign-in is required. Doctor accounts are made by Sehhati's team and
/// staff accounts by their doctor, so there is no sign-up here and no role to pick.
struct DoctorWelcomeView: View {
    @Environment(AppState.self) private var app
    @State private var showLogin = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ReadableScroll {
                    VStack(spacing: 18) {
                        HStack {
                            Spacer()
                            Button { showSettings = true } label: { Label("طريقة العرض", systemImage: "textformat.size").font(.subheadline.weight(.bold)) }
                                .buttonStyle(.bordered).tint(Palette.navy)
                        }
                        VStack(spacing: 10) {
                            Image(systemName: "stethoscope").font(.system(size: 50, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 104, height: 104)
                                .background(Palette.navy, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                            Text("صحتي للأطباء").font(.system(size: 34, weight: .black)).foregroundStyle(Palette.ink)
                            Text("عيادتك كلها بمكان واحد: الدور، المواعيد، المرضى، الوصفات والحسابات").font(.headline).foregroundStyle(Palette.body).multilineTextAlignment(.center)
                        }
                        .padding(.top, 20)
                        ActionButton(title: "تسجيل الدخول", color: Palette.navy) { showLogin = true }
                        VStack(alignment: .leading, spacing: 6) {
                            Label("للأطباء وموظفي العيادات بس", systemImage: "lock.fill").font(.headline)
                            Text("حساب الطبيب تسويه إدارة صحتي، وموظف الاستقبال يضيفه الطبيب من التطبيق. ادخل برقمك المسجّل.").font(.footnote).foregroundStyle(Palette.body)
                            Text("المرضى يحجزون من تطبيق «صحتي».").font(.footnote).foregroundStyle(Palette.body)
                        }
                        .surface()
                        if app.isTrial {
                            Notice(text: "وضع التجربة: بيانات أمثلة على هالجهاز بس. الرمز 123456. الدكتور 0770 123 4567، الاستقبال 0780 111 2222. تكدر تربط الخادم من «طريقة العرض».")
                        }
                    }
                    .padding(20)
                }
            }
            .navigationDestination(isPresented: $showLogin) { LoginView(reason: "ادخل برقم الموبايل المسجّل بحساب العيادة.") }
            .sheet(isPresented: $showSettings) { NavigationStack { SettingsView() } }
        }
    }
}
