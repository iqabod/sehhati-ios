import SwiftUI

/// Sign-in: phone → code → (new patients, patient app only) name, gender, birth date.
struct LoginView: View {
    @Environment(AppState.self) private var app
    /// Why we ask for the number here (for example: to confirm a booking).
    var reason: String? = nil
    /// Called once the account is signed in.
    var onDone: (() -> Void)? = nil
    enum Step { case phone, code, profile }
    @State private var step: Step = .phone
    @State private var phone = ""
    @State private var code = ""
    @State private var regToken = ""
    @State private var name = ""
    @State private var gender = "male"
    @State private var birth = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
    @State private var error = ""
    @State private var busy = false
    @State private var wait = 0

    var body: some View {
        ZStack {
            AppBackground()
            ReadableScroll {
                VStack(alignment: .leading, spacing: 16) {
                    Text(step == .profile ? L("أكمل بياناتك") : step == .code ? L("رمز التحقق") : L("هلا بيك")).font(.largeTitle.weight(.heavy)).foregroundStyle(Palette.ink)
                    if let reason, step == .phone { Notice(text: reason, tone: .ok) }
                    switch step {
                    case .phone: phoneStep
                    case .code: codeStep
                    case .profile: profileStep
                    }
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    if app.isTrial {
                        Notice(text: AppState.platform == "clinic"
                               ? "وضع التجربة: الرمز 123456. الدكتور 0770 123 4567، موظفة الاستقبال 0780 111 2222."
                               : L("وضع التجربة: الرمز 123456. أي رقم موبايل يدخل كمريض."))
                    }
                }
                .padding(20)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
    }

    private var phoneStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("اكتب رقم موبايلك، ويوصلك رمز تحقق برسالة.")).foregroundStyle(Palette.body)
            LabeledField(label: L("رقم الموبايل"), text: $phone, placeholder: "07XX XXX XXXX", keyboard: .phonePad, ltr: true)
            ActionButton(title: busy ? L("جاري الإرسال...") : L("أرسل رمز التحقق"), busy: busy, disabled: phone.filter(\.isNumber).count < 9) { Task { await send() } }
        }
        .surface()
    }

    private var codeStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("دزّينا رمز من 6 أرقام على {phone}", ["phone": phone])).foregroundStyle(Palette.body)
            LabeledField(label: L("اكتب رمز التحقق"), text: $code, placeholder: "••••••", keyboard: .numberPad, ltr: true)
                .onChange(of: code) { _, v in if v.filter(\.isNumber).count == 6 { Task { await verify() } } }
            ActionButton(title: busy ? L("جاري التحقق...") : L("تحقق"), busy: busy, disabled: code.count < 6) { Task { await verify() } }
            HStack {
                Button(L("غيّر الرقم")) { step = .phone; code = "" }
                Spacer()
                Button(wait > 0 ? L("إعادة الإرسال بعد {n} ثانية", ["n": wait]) : L("ما وصلني، أرسل مرة ثانية")) { Task { await send() } }.disabled(wait > 0)
            }
            .font(.subheadline.weight(.bold))
        }
        .surface()
    }

    private var profileStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("مرة وحدة بس، حتى الدكتور يعرفك لما تحجز عنده.")).foregroundStyle(Palette.body)
            LabeledField(label: L("الاسم الكامل"), text: $name, placeholder: L("مثلاً: أحمد محمد علي"))
            Text(L("الجنس")).font(.subheadline.weight(.heavy))
            Picker(L("الجنس"), selection: $gender) { Text(L("ذكر")).tag("male"); Text(L("أنثى")).tag("female") }.pickerStyle(.segmented)
            DatePicker(L("تاريخ الميلاد"), selection: $birth, in: ...Date(), displayedComponents: .date).font(.subheadline.weight(.heavy))
            ActionButton(title: busy ? L("جاري إنشاء الحساب...") : L("إنشاء الحساب"), busy: busy, disabled: name.trimmingCharacters(in: .whitespaces).count < 3) { Task { await register() } }
            Text(L("بتسجيلك توافق على شروط الاستخدام وسياسة الخصوصية. بياناتك الصحية ما تنشارك ويا أحد غير دكتورك.")).font(.footnote).foregroundStyle(Palette.body)
        }
        .surface()
    }

    private func send() async {
        busy = true; error = ""; defer { busy = false }
        do {
            struct R: Decodable { let cooldownSeconds: Int? }
            let r: R = try await app.api.post("/api/auth/otp/start", ["phone": phone])
            step = .code
            wait = r.cooldownSeconds ?? 60
            Task { while wait > 0 { try? await Task.sleep(nanoseconds: 1_000_000_000); wait -= 1 } }
        } catch { self.error = error.localizedDescription }
    }

    private func verify() async {
        guard !busy else { return }
        busy = true; error = ""; defer { busy = false }
        do {
            let r: VerifyResult = try await app.api.post("/api/auth/otp/verify", ["phone": phone, "code": code])
            if r.status == "needs_profile" { regToken = r.registrationToken ?? ""; step = .profile; return }
            if let u = r.user { app.signedIn(token: r.token, user: u); onDone?() }
        } catch { self.error = error.localizedDescription; code = "" }
    }

    private func register() async {
        busy = true; error = ""; defer { busy = false }
        do {
            let r: SessionResult = try await app.api.post("/api/patients/register", ["registrationToken": regToken, "fullName": name, "gender": gender, "birthDate": Fmt.iso(birth)])
            app.signedIn(token: r.token, user: r.user)
            onDone?()
        } catch { self.error = error.localizedDescription }
    }
}
