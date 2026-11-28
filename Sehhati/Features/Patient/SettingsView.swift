import SwiftUI

/// Language, appearance, Glass mode, text size, Easy mode, and which server to use.
struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var server = ""

    var body: some View {
        @Bindable var app = app
        Form {
            Section(L("اللغة") + " · Language") {
                Picker("Language", selection: $app.settings.lang) { Text("العربية").tag("ar"); Text("English").tag("en") }.pickerStyle(.segmented)
                if app.account?.isPatient == false { Text(L("صفحات العيادة والإدارة تبقى بالعربي.")).font(.footnote).foregroundStyle(Palette.body) }
            }
            Section(L("المظهر")) {
                Picker(L("المظهر"), selection: $app.settings.theme) {
                    Text(L("مثل الجهاز")).tag("system"); Text(L("فاتح")).tag("light"); Text(L("داكن")).tag("dark")
                }.pickerStyle(.segmented)
                Toggle(isOn: $app.settings.glass) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("وضع الزجاج (Glass)")).font(.body.weight(.bold))
                        Text(glassNote).font(.footnote).foregroundStyle(Palette.body)
                    }
                }
            }
            Section(L("القراءة")) {
                Picker(L("حجم الخط"), selection: $app.settings.textSize) { Text(L("عادي")).tag(0); Text(L("كبير")).tag(1); Text(L("أكبر")).tag(2) }
                Toggle(isOn: $app.settings.easy) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("الوضع السهل (كبار السن)")).font(.body.weight(.bold))
                        Text(L("خط أكبر، أزرار أكبر، وأشياء أقل بالشاشة.")).font(.footnote).foregroundStyle(Palette.body)
                    }
                }
            }
            Section {
                TextField("https://sehhati.example.com", text: $server)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                Button(L("احفظ عنوان الخادم")) {
                    let s = server.trimmingCharacters(in: .whitespaces)
                    if s.isEmpty || s.hasPrefix("https://") || s.hasPrefix("http://") {
                        Task { await app.logout(); app.settings.serverURL = s }
                    }
                }
                .disabled(server == app.settings.serverURL)
            } header: {
                Text(L("الخادم"))
            } footer: {
                Text(app.isTrial ? L("فارغ = وضع التجربة على هالجهاز. اكتب عنوان خادم صحتي حتى تستخدم الحسابات الحقيقية.") : L("مربوط بخادم صحتي. تغيير العنوان يطلّعك من حسابك."))
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle(L("طريقة العرض"))
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("تم")) { dismiss() } } }
        .onAppear { server = app.settings.serverURL }
    }

    private var glassNote: String {
        if #available(iOS 26.0, *) { return L("زجاج iOS الجديد (Liquid Glass) للبطاقات والأزرار.") }
        return L("زجاج شفاف. الزجاج الكامل (Liquid Glass) يحتاج iOS 26.")
    }
}
