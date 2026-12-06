import SwiftUI

// The top of the clinic's «اليوم» screen: alerts worked out by rules on the server, the shortcuts this person
// chose, and today's timeline. Everything follows the person's clinic permissions (the server decides).

/// What a shortcut is called and which icon it shows.
let homeActionInfo: [String: (String, String)] = [
    "book": ("احجز موعد", "calendar.badge.plus"), "walk_in": ("مريض مباشر", "person.crop.circle.badge.plus"),
    "call_next": ("نادِ التالي", "megaphone.fill"), "add_patient": ("مريض جديد", "person.badge.plus"),
    "patients": ("المرضى", "person.2.fill"), "new_rx": ("وصفة", "pills.fill"), "new_note": ("ملاحظة طبية", "square.and.pencil"),
    "upload_rx": ("صوّر وصفة", "camera.fill"), "add_income": ("وارد", "arrow.down.circle.fill"), "add_expense": ("مصروف", "arrow.up.circle.fill"),
    "reports": ("التقارير", "chart.bar.fill"), "schedule": ("الدوام", "clock.fill"), "display": ("شاشة الانتظار", "tv.fill"),
]

struct HomeAlerts: View {
    let alerts: [ClinicHome.Alert]
    var body: some View {
        if !alerts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(alerts, id: \.self) { a in
                    Label(a.text, systemImage: a.level == "warn" ? "exclamationmark.triangle.fill" : "info.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(a.level == "warn" ? Palette.amber : Palette.navy)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(a.level == "warn" ? Palette.amberLight : Palette.navyLight, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }
}

struct HomeShortcuts: View {
    let actions: [String]
    let onTap: (String) -> Void
    let onEdit: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(text: "اختصارات")
                Button("تعديل", action: onEdit).font(.subheadline.weight(.bold))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                ForEach(actions, id: \.self) { a in
                    let info = homeActionInfo[a] ?? (a, "circle")
                    Button { onTap(a) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: info.1).font(.title2).foregroundStyle(Palette.navy)
                            Text(info.0).font(.footnote.weight(.bold)).foregroundStyle(Palette.ink).multilineTextAlignment(.center).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 78).padding(.vertical, 6)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("shortcut-\(a)")
                }
            }
        }
    }
}

struct HomeTimeline: View {
    let items: [ClinicHome.Item]
    let canOpen: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "جدول اليوم (\(items.count))")
            if items.isEmpty { Text("ماكو مواعيد اليوم.").foregroundStyle(Palette.body).surface() }
            ForEach(items) { t in
                let row = HStack(alignment: .top, spacing: 10) {
                    Text(Fmt.time(t.startMin)).font(.subheadline.weight(.heavy)).foregroundStyle(Palette.navy).frame(minWidth: 64, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.patientName.isEmpty ? "مريض" : t.patientName).font(.headline).foregroundStyle(Palette.ink)
                        // Kind and state as words, not colour alone.
                        HStack(spacing: 6) {
                            Pill(text: kindLabels[t.kind] ?? t.kind, bg: t.kind == "urgent" ? Palette.redLight : Palette.navyLight, fg: t.kind == "urgent" ? Palette.red : Palette.navy)
                            Pill(text: arrival(t), bg: t.arrival == nil ? Palette.amberLight : Palette.greenLight, fg: t.arrival == nil ? Palette.amber : Palette.green)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .surface()
                if canOpen, let pid = t.patientId {
                    NavigationLink { PatientFileView(patientId: pid) } label: { row }.buttonStyle(.plain)
                } else { row }
            }
        }
    }
    private func arrival(_ t: ClinicHome.Item) -> String {
        switch t.arrival {
        case "waiting": return "وصل، رقم \(t.ticket ?? 0)"
        case "in_consultation": return "داخل المعاينة"
        case "completed": return "خلص"
        case "no_show": return "ما حضر"
        default: return t.status == "pending" ? "ينتظر تأكيد" : t.status == "no_show" ? "ما حضر" : t.status == "completed" ? "خلص" : "ما وصل بعد"
        }
    }
}

/// Choose which shortcuts show and in which order. Saved on the server, so it follows the person to any phone.
struct ShortcutsEditor: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let available: [String]
    @State var chosen: [String]
    let saved: () -> Void
    @State private var error = ""

    var body: some View {
        NavigationStack {
            ReadableForm {
                Section(footer: Text("من 1 لحد 9 اختصارات. اسحب حتى ترتبها.")) {
                    ForEach(chosen, id: \.self) { a in Label(homeActionInfo[a]?.0 ?? a, systemImage: homeActionInfo[a]?.1 ?? "circle") }
                        .onMove { chosen.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { if chosen.count > 1 { chosen.remove(atOffsets: $0) } }
                }
                let rest = available.filter { !chosen.contains($0) }
                if !rest.isEmpty {
                    Section("أضف") {
                        ForEach(rest, id: \.self) { a in
                            Button { if chosen.count < 9 { chosen.append(a) } } label: { Label(homeActionInfo[a]?.0 ?? a, systemImage: "plus.circle") }
                                .disabled(chosen.count >= 9)
                        }
                    }
                }
                Section { Button("رجّع الاختيار الأصلي") { Task { await save(nil) } } }
                if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("الاختصارات")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("احفظ") { Task { await save(chosen) } } }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func save(_ list: [String]?) async {
        do {
            let _: Prefs = try await app.api.call("PUT", "/api/me/prefs", ["key": "home.actions", "value": list.map { $0 as Any } ?? NSNull()])
            saved(); dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

/// Find a patient in the clinic's registry, or register a new one with a short form, then hand the choice back.
struct PatientPickerSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    var title = "اختار المريض"
    var startNew = false
    let picked: (ClinicPatient) -> Void
    @State private var q = ""
    @State private var found: [ClinicPatient] = []
    @State private var creating = false
    @State private var name = ""
    @State private var phone = ""
    @State private var age = ""
    @State private var gender = "male"
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ReadableForm {
                if creating {
                    Section("مريض جديد") {
                        TextField("اسم المريض", text: $name)
                        TextField("رقم الموبايل (اختياري، يمنع التكرار)", text: $phone).keyboardType(.phonePad)
                        TextField("العمر (اختياري)", text: $age).keyboardType(.numberPad)
                        Picker("الجنس", selection: $gender) { Text("ذكر").tag("male"); Text("أنثى").tag("female") }.pickerStyle(.segmented)
                    }
                    Section {
                        Button(busy ? "جاري الحفظ..." : "سجّل المريض") { Task { await create() } }.disabled(busy || name.trimmingCharacters(in: .whitespaces).count < 2)
                        Button("رجوع للبحث") { creating = false }
                    }
                } else {
                    Section { TextField("ابحث بالاسم أو الرقم أو رقم المريض", text: $q) }
                    Section("سجل العيادة") {
                        ForEach(found) { p in
                            Button { picked(p); dismiss() } label: {
                                VStack(alignment: .leading) {
                                    Text(p.fullName).font(.headline)
                                    Text(["رقم \(p.number)", p.phone.map(Fmt.phone), p.ageYears.map { "\($0) سنة" }].compactMap { $0 }.joined(separator: " · ")).font(.caption)
                                }
                            }
                        }
                        if found.isEmpty { Text(q.isEmpty ? "سجل العيادة فارغ." : "ماكو مريض بهالبحث.").foregroundStyle(Palette.body) }
                    }
                    Section { Button("+ مريض جديد") { creating = true; name = q.allSatisfy(\.isNumber) ? "" : q } }
                }
                if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            }
            .navigationTitle(title)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .task(id: q) { try? await Task.sleep(nanoseconds: 250_000_000); if let r: ClinicPatients = try? await app.api.get("/api/doctor/patients" + API.q(["q": q])) { found = r.patients } }
            .onAppear { if startNew { creating = true } }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func create() async {
        busy = true; error = ""; defer { busy = false }
        var b: [String: Any] = ["fullName": name, "gender": gender]
        if !phone.isEmpty { b["phone"] = phone }
        if !age.isEmpty { b["ageYears"] = age }
        do { let r: ClinicPatientOne = try await app.api.post("/api/doctor/patients", b); picked(r.patient); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
