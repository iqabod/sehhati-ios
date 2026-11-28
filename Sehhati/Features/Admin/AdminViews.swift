import SwiftUI
import PhotosUI

/// Platform admin. Each tab follows the admin's role; the server refuses anything the role does not open.
struct AdminTabs: View {
    @Environment(AppState.self) private var app
    var body: some View {
        let a = app.account
        TabView {
            if a?.adminCan("analytics") == true { NavigationStack { AdminOverviewView() }.tabItem { Label("نظرة عامة", systemImage: "chart.bar.fill") } }
            if a?.adminCan("doctors") == true || a?.adminCan("approvals") == true { NavigationStack { AdminDoctorsView() }.tabItem { Label("الأطباء", systemImage: "stethoscope") } }
            if a?.adminCan("patients") == true { NavigationStack { AdminPatientsView() }.tabItem { Label("المرضى", systemImage: "person.2.fill") } }
            if a?.adminCan("finance") == true { NavigationStack { AdminFinanceView() }.tabItem { Label("المالية", systemImage: "banknote.fill") } }
            NavigationStack { AdminMoreView() }.tabItem { Label("المزيد", systemImage: "ellipsis.circle.fill") }
        }
    }
}

private let doctorStatus: [String: (String, Color, Color)] = [
    "pending": ("ينتظر الموافقة", Palette.amberLight, Palette.amber), "active": ("فعّال", Palette.greenLight, Palette.green),
    "suspended": ("موقوف", Palette.redLight, Palette.red), "archived": ("مؤرشف", Palette.navyLight, Palette.body),
]

// MARK: - Overview

struct AdminOverviewView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            Loader(load: { () async throws -> Analytics in try await app.api.get("/api/admin/analytics?days=14") }) { a, _ in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach([("patients", "المرضى"), ("activeDoctors", "أطباء فعّالين"), ("pendingDoctors", "ينتظرون موافقة"), ("bookings", "الحجوزات"), ("visits", "الزيارات"), ("cancelled", "الملغية")], id: \.0) { k in
                                VStack(alignment: .leading, spacing: 2) { Text(k.1).font(.caption.weight(.bold)).foregroundStyle(Palette.body); Text("\(a.totals[k.0] ?? 0)").font(.title2.weight(.black)) }.surface(radius: 16, padding: 12)
                            }
                        }
                        SectionTitle(text: "الحجوزات آخر 14 يوم")
                        Bars(values: a.days.map { Double($0.bookings) }, labels: a.days.map { String($0.day.suffix(2)) }).frame(height: 150).surface()
                        if !a.bySpecialty.isEmpty {
                            SectionTitle(text: "حسب الاختصاص")
                            ForEach(a.bySpecialty.sorted { $0.n > $1.n }) { s in HStack { Text(s.label.isEmpty ? "—" : s.label); Spacer(); Text("\(s.n)").fontWeight(.heavy) }.surface(radius: 14, padding: 10) }
                        }
                        if !a.topDoctors.isEmpty {
                            SectionTitle(text: "أكثر الأطباء حجوزات")
                            ForEach(a.topDoctors.sorted { $0.n > $1.n }.prefix(5)) { s in HStack { Text(s.label); Spacer(); Text("\(s.n)").fontWeight(.heavy) }.surface(radius: 14, padding: 10) }
                        }
                        if app.isTrial { Notice(text: "وضع تجريبي: الأرقام من بيانات أمثلة على هالجهاز.") }
                    }
                    .padding(18)
                }
            }
        }
        .navigationTitle("نظرة عامة")
    }
}

/// Simple bar chart drawn with shapes.
struct Bars: View {
    let values: [Double]
    let labels: [String]
    var body: some View {
        let top = max(values.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(values.indices, id: \.self) { i in
                VStack(spacing: 3) {
                    if values[i] > 0 { Text("\(Int(values[i]))").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.body) }
                    RoundedRectangle(cornerRadius: 4).fill(Palette.teal.gradient).frame(height: max(3, CGFloat(values[i] / top) * 100))
                    Text(labels[i]).font(.system(size: 9)).foregroundStyle(Palette.faint)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(zip(labels, values).map { "\($0): \(Int($1))" }.joined(separator: "، "))
    }
}

// MARK: - Doctors

struct AdminDoctorsView: View {
    @Environment(AppState.self) private var app
    @State private var filter = "all"
    @State private var list: AdminDoctors?
    @State private var error = ""
    @State private var creating = false
    @State private var action: (AdminDoctor, String)?
    @State private var note = ""

    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if app.account?.adminCan("doctors") == true { ActionButton(title: "+ إضافة طبيب", color: Palette.navy) { creating = true } }
                    Text("حساب الطبيب ينعمل من الإدارة بس. ما أكو تسجيل أطباء للعامة.").font(.footnote).foregroundStyle(Palette.body)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(["all", "pending", "active", "suspended", "archived"], id: \.self) { s in Chip(text: (s == "all" ? "الكل" : doctorStatus[s]?.0 ?? s) + " \(s == "all" ? list?.doctors.count ?? 0 : list?.counts?[s] ?? 0)", on: filter == s, color: Palette.navy) { filter = s } } }
                    }
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    ForEach((list?.doctors ?? []).filter { filter == "all" || $0.status == filter }) { d in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                DoctorAvatar(name: d.name, photoUrl: d.photoUrl, size: 48)
                                VStack(alignment: .leading) { Text(d.name).font(.headline); Text(d.specialty).font(.subheadline).foregroundStyle(Palette.tealDark) }
                                Spacer()
                                let st = doctorStatus[d.status] ?? (d.status, Palette.navyLight, Palette.body)
                                Pill(text: st.0, bg: st.1, fg: st.2)
                            }
                            if let p = d.phone { Text(Fmt.phone(p)).font(.caption).environment(\.layoutDirection, .leftToRight) }
                            HStack(spacing: 6) {
                                if d.isDemo { Pill(text: "تجريبي", bg: Palette.amberLight, fg: Palette.amber) }
                                if d.verified { Pill(text: "موثّق") }
                            }
                            HStack(spacing: 8) {
                                NavigationLink { AdminDoctorDocsView(doctor: d) { await load() } } label: { Text("الصورة والوثائق").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                                if d.status == "pending" || d.status == "suspended" { Button { Task { await set(d, "active", "") } } label: { Text(d.status == "pending" ? "وافق" : "رجّعه").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(Palette.green) }
                                if d.status == "active" { Button(role: .destructive) { note = ""; action = (d, "suspended") } label: { Text("أوقف").frame(maxWidth: .infinity) }.buttonStyle(.bordered) }
                                if d.status != "archived" { Button { note = ""; action = (d, "archived") } label: { Text("أرشف").frame(maxWidth: .infinity) }.buttonStyle(.bordered) }
                            }
                        }
                        .surface()
                    }
                }
                .padding(18)
            }
            .refreshable { await load() }
        }
        .navigationTitle("الأطباء")
        .task { await load() }
        .sheet(isPresented: $creating) { NewDoctorSheet { Task { await load() } } }
        .alert(actionTitle, isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } })) {
            TextField("السبب (لازم)", text: $note)
            Button("تأكيد", role: .destructive) { if let a = action { Task { await set(a.0, a.1, note) } } }
            Button("رجوع", role: .cancel) {}
        } message: { Text("السبب ينحفظ بسجل العمليات. الطبيب الموقوف ما يظهر للمرضى ويطلع من حسابه.") }
    }
    private var actionTitle: String { action?.1 == "archived" ? "أرشفة الطبيب" : "إيقاف الطبيب" }
    private func load() async {
        do { list = try await app.api.get("/api/admin/doctors"); error = "" } catch { self.error = error.localizedDescription; app.handle(error) }
    }
    private func set(_ d: AdminDoctor, _ to: String, _ note: String) async {
        do { let _: OK = try await app.api.post("/api/admin/doctors/\(API.enc(d.id))/status", ["status": to, "note": note]); await load() }
        catch { self.error = error.localizedDescription }
    }
}

struct AdminDoctorDocsView: View {
    @Environment(AppState.self) private var app
    let doctor: AdminDoctor
    var changed: () async -> Void = {}
    @State private var docs: [DoctorDoc] = []
    @State private var note = ""
    @State private var error = ""
    @State private var msg = ""
    @State private var preview: UIImage?
    @State private var photoUrl: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var busy = false
    var body: some View {
        Form {
            if app.account?.adminCan("doctors") == true {
                Section(header: Text("صورة الطبيب"), footer: Text("الصورة تظهر للمرضى بقائمة الأطباء وصفحة الطبيب بعد الموافقة عليه. استخدم صورة حقيقية للطبيب نفسه وبموافقته.")) {
                    HStack(spacing: 14) {
                        DoctorAvatar(name: doctor.name, photoUrl: photoUrl, size: 84)
                        VStack(alignment: .leading, spacing: 8) {
                            PhotosPicker(selection: $photoItem, matching: .images) { Label(photoUrl == nil ? "أضف صورة" : "غيّر الصورة", systemImage: "photo") }.disabled(busy)
                            if photoUrl != nil { Button("شيل الصورة", role: .destructive) { Task { await removePhoto() } }.disabled(busy) }
                            if busy { ProgressView() }
                        }
                    }
                    if !msg.isEmpty { Text(msg).foregroundStyle(Palette.green) }
                }
            }
            if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            if docs.isEmpty { Section { Text("الطبيب ما رفع وثائق بعد.").foregroundStyle(Palette.body) } }
            ForEach(docs) { d in
                Section("\(d.kind) · \(Fmt.stamp(d.uploadedAt))") {
                    Text(["pending": "قيد المراجعة", "accepted": "مقبولة", "rejected": "مرفوضة"][d.status] ?? d.status).fontWeight(.bold)
                    if !d.note.isEmpty { Text(d.note).font(.footnote) }
                    Button("شوف الصورة") { Task { await show(d) } }
                    if d.status == "pending" {
                        TextField("ملاحظة للطبيب", text: $note)
                        Button("اقبل الوثيقة") { Task { await review(d, "accepted") } }
                        Button("ارفض الوثيقة", role: .destructive) { Task { await review(d, "rejected") } }.disabled(note.count < 3)
                    }
                }
            }
        }
        .navigationTitle(doctor.name)
        .task { photoUrl = doctor.photoUrl; await load() }
        .onChange(of: photoItem) { _, it in if let it { Task { await setPhoto(it) } } }
        .sheet(item: Binding(get: { preview.map { Shown(image: $0) } }, set: { if $0 == nil { preview = nil } })) { s in
            NavigationStack { Image(uiImage: s.image).resizable().scaledToFit().toolbar { Button("إغلاق") { preview = nil } } }
        }
    }
    struct Shown: Identifiable { let image: UIImage; var id: ObjectIdentifier { ObjectIdentifier(image) } }
    private func load() async {
        do { let r: Docs = try await app.api.get("/api/admin/doctors/\(API.enc(doctor.id))/documents"); docs = r.documents } catch { self.error = error.localizedDescription }
    }
    private func setPhoto(_ it: PhotosPickerItem) async {
        busy = true; error = ""; msg = ""; defer { busy = false; photoItem = nil }
        guard let data = try? await it.loadTransferable(type: Data.self), let url = ImageTools.jpegDataURL(data, maxSide: 800) else { error = "ما گدرنا نجهّز الصورة، اختار صورة ثانية"; return }
        struct R: Decodable { let photoUrl: String? }
        do { let r: R = try await app.api.call("PUT", "/api/admin/doctors/\(API.enc(doctor.id))/photo", ["photo": url]); photoUrl = r.photoUrl; msg = "انحفظت الصورة"; await changed() }
        catch { self.error = error.localizedDescription }
    }
    private func removePhoto() async {
        busy = true; error = ""; msg = ""; defer { busy = false }
        do { let _: OK = try await app.api.call("DELETE", "/api/admin/doctors/\(API.enc(doctor.id))/photo"); photoUrl = nil; msg = "انشالت الصورة"; await changed() }
        catch { self.error = error.localizedDescription }
    }
    private func show(_ d: DoctorDoc) async {
        do { let data = try await app.api.raw("/api/admin/documents/\(API.enc(d.id))"); preview = UIImage(data: data); if preview == nil { error = "ما گدرنا نفتح الصورة" } }
        catch { self.error = error.localizedDescription }
    }
    private func review(_ d: DoctorDoc, _ s: String) async {
        do { let _: OK = try await app.api.post("/api/admin/documents/\(API.enc(d.id))/review", ["status": s, "note": note]); note = ""; await load() }
        catch { self.error = error.localizedDescription }
    }
}

struct NewDoctorSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let done: () -> Void
    @State private var fullName = ""
    @State private var phone = ""
    @State private var gender = "male"
    @State private var specialty = ""
    @State private var qualification = ""
    @State private var years = ""
    @State private var fee = "25000"
    @State private var clinicName = ""
    @State private var city = "بغداد"
    @State private var area = ""
    @State private var address = ""
    @State private var error = ""
    @State private var busy = false
    let specs = ["باطنية", "أطفال", "نسائية وتوليد", "جلدية", "عظام ومفاصل", "قلبية", "أسنان", "عيون", "أنف وأذن وحنجرة", "نفسية", "جملة عصبية", "مسالك بولية"]
    var body: some View {
        NavigationStack {
            Form {
                Section("الطبيب") {
                    TextField("الاسم الكامل", text: $fullName)
                    TextField("رقم الموبايل", text: $phone).keyboardType(.phonePad).environment(\.layoutDirection, .leftToRight)
                    Picker("الجنس", selection: $gender) { Text("ذكر").tag("male"); Text("أنثى").tag("female") }.pickerStyle(.segmented)
                    Picker("الاختصاص", selection: $specialty) { Text("اختار").tag(""); ForEach(specs, id: \.self) { Text($0).tag($0) } }
                    TextField("المؤهل (اختياري)", text: $qualification)
                    TextField("سنوات الخبرة (اختياري)", text: $years).keyboardType(.numberPad)
                    TextField("سعر الكشف بالدينار", text: $fee).keyboardType(.numberPad)
                }
                Section("العيادة") {
                    TextField("اسم العيادة", text: $clinicName)
                    TextField("المدينة", text: $city)
                    TextField("المنطقة", text: $area)
                    TextField("العنوان", text: $address)
                }
                Section(footer: Text("الحساب يبدأ «ينتظر الموافقة». الطبيب يدخل برقمه، ويظهر للمرضى بعد ما توافق عليه.")) {
                    Button(busy ? "جاري الحفظ..." : "أنشئ حساب الطبيب") { Task { await save() } }.disabled(busy || fullName.count < 5 || specialty.isEmpty || clinicName.count < 2)
                }
                if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            }
            .navigationTitle("طبيب جديد")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
    private func save() async {
        busy = true; error = ""; defer { busy = false }
        var b: [String: Any] = ["fullName": fullName, "phone": phone, "gender": gender, "specialty": specialty, "qualification": qualification, "feeIqd": fee,
                                "clinic": ["name": clinicName, "city": city, "area": area, "address": address]]
        if !years.isEmpty { b["yearsExperience"] = years }
        do { let _: OK = try await app.api.post("/api/admin/doctors", b); done(); dismiss() } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Patients (account support, no medical content)

struct AdminPatientsView: View {
    @Environment(AppState.self) private var app
    @State private var q = ""
    @State private var r: AdminPatients?
    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("ابحث بالاسم أو الرقم", text: $q).padding(.horizontal, 14).frame(minHeight: 50).surface(radius: 16, padding: 0)
                    Text("حسابات المرضى والحجوزات بس. السجل الطبي ما يظهر للإدارة.").font(.footnote).foregroundStyle(Palette.body)
                    if let r {
                        Text("\(r.total) حساب").font(.subheadline.weight(.bold))
                        ForEach(r.patients) { p in
                            NavigationLink { AdminPatientView(id: p.id) } label: {
                                HStack {
                                    VStack(alignment: .leading) { Text(p.fullName).font(.headline).foregroundStyle(Palette.ink); Text(Fmt.phone(p.phone)).font(.caption).foregroundStyle(Palette.body).environment(\.layoutDirection, .leftToRight) }
                                    Spacer()
                                    if p.status == "suspended" { Pill(text: "موقوف", bg: Palette.redLight, fg: Palette.red) }
                                    Text("\(p.bookings ?? 0) حجز").font(.caption.weight(.bold))
                                }
                                .surface(radius: 16)
                            }.buttonStyle(.plain)
                        }
                    } else { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
                }
                .padding(18)
            }
        }
        .navigationTitle("المرضى")
        .task(id: q) { try? await Task.sleep(nanoseconds: 300_000_000); r = try? await app.api.get("/api/admin/patients" + API.q(["q": q])) }
    }
}

struct AdminPatientView: View {
    @Environment(AppState.self) private var app
    let id: String
    @State private var p: AdminPatientOne?
    @State private var note = ""
    @State private var reason = ""
    @State private var error = ""
    var body: some View {
        Form {
            if let p {
                Section("الحساب") {
                    Text(p.patient.fullName).font(.headline)
                    Text(Fmt.phone(p.patient.phone)).environment(\.layoutDirection, .leftToRight)
                    Text("سجّل \(Fmt.stamp(p.patient.createdAt)) · \(p.patient.bookings ?? 0) حجز · ما حضر \(p.patient.noShows ?? 0)").font(.footnote)
                }
                Section(footer: Text("الإيقاف يطلّع المريض من حسابه هسه. السبب ينحفظ بالملاحظات.")) {
                    TextField("السبب", text: $reason)
                    if p.patient.status == "suspended" { Button("رجّع الحساب") { Task { await status("active") } }.disabled(reason.count < 3) }
                    else { Button("أوقف الحساب", role: .destructive) { Task { await status("suspended") } }.disabled(reason.count < 3) }
                }
                Section("الحجوزات") {
                    if p.appointments.isEmpty { Text("ماكو حجوزات").foregroundStyle(Palette.body) }
                    ForEach(p.appointments) { a in HStack { Text(Fmt.dateAt(a.day, a.startMin)).font(.footnote); Spacer(); Text(a.doctor).font(.footnote.weight(.bold)) } }
                }
                Section("ملاحظات الدعم") {
                    TextField("ملاحظة جديدة", text: $note, axis: .vertical)
                    Button("أضف الملاحظة") { Task { await add() } }.disabled(note.count < 2)
                    ForEach(p.notes) { n in VStack(alignment: .leading) { Text(n.body); Text("\(n.by) · \(Fmt.stamp(n.at))").font(.caption2).foregroundStyle(Palette.faint) } }
                }
            } else { ProgressView() }
            if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
        }
        .navigationTitle("حساب مريض")
        .task { await load() }
    }
    private func load() async { do { p = try await app.api.get("/api/admin/patients/\(API.enc(id))") } catch { self.error = error.localizedDescription } }
    private func add() async {
        do { let _: OK = try await app.api.post("/api/admin/patients/\(API.enc(id))/notes", ["body": note]); note = ""; await load() } catch { self.error = error.localizedDescription }
    }
    private func status(_ s: String) async {
        do { let _: OK = try await app.api.post("/api/admin/patients/\(API.enc(id))/status", ["status": s, "reason": reason]); reason = ""; await load() } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Finance

struct AdminFinanceView: View {
    @Environment(AppState.self) private var app
    @State private var days = 30
    @State private var f: Finance?
    @State private var error = ""
    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("", selection: $days) { Text("اليوم").tag(1); Text("7 أيام").tag(7); Text("30 يوم").tag(30) }.pickerStyle(.segmented)
                    Text("هذا اللي سجّلته كل عيادة بحساباتها. المنصة ما تستلم ولا تحوّل أي فلوس.").font(.footnote).foregroundStyle(Palette.body)
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    if let f {
                        HStack(spacing: 8) {
                            box("الوارد", f.totals.income, Palette.green); box("المصروف", f.totals.expenses, Palette.red); box("الصافي", f.totals.net, Palette.navy)
                        }
                        ForEach(f.clinics) { c in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(c.name).font(.headline); Text(c.specialty).font(.caption).foregroundStyle(Palette.tealDark)
                                HStack { Text("وارد \(Fmt.money(c.income))"); Spacer(); Text("صافي \(Fmt.money(c.net))").fontWeight(.heavy) }.font(.footnote)
                                Text("\(c.visits) زيارة").font(.caption).foregroundStyle(Palette.body)
                            }
                            .surface(radius: 16)
                        }
                    } else { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
                }
                .padding(18)
            }
        }
        .navigationTitle("المالية")
        .task(id: days) {
            do { f = try await app.api.get("/api/admin/finance" + API.q(["from": Fmt.addDays(Fmt.today, -(days - 1)), "to": Fmt.today])); error = "" } catch { self.error = error.localizedDescription }
        }
    }
    private func box(_ t: String, _ n: Int, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t).font(.caption.weight(.bold)).foregroundStyle(Palette.body); Text(Fmt.money(n)).font(.subheadline.weight(.heavy)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.6) }.surface(radius: 16, padding: 10)
    }
}

// MARK: - More: security, roles, audit

struct AdminMoreView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        let a = app.account
        List {
            Section { Text(a?.fullName ?? "").font(.headline); Text(a?.role == "super_admin" ? "مالك المنصة" : a?.admin?.roleName ?? "إدارة").foregroundStyle(Palette.body) }
            Section {
                if a?.adminCan("security") == true { NavigationLink("الأمان والجلسات") { AdminSecurityView() } }
                if a?.role == "super_admin" { NavigationLink("أدوار الإدارة") { AdminRolesView() } }
                if a?.adminCan("audit") == true { NavigationLink("سجل العمليات") { AdminAuditView() } }
                NavigationLink("طريقة العرض") { SettingsView() }
            }
            Section { Button("تسجيل خروج", role: .destructive) { Task { await app.logout() } } }
            if app.isTrial { Section { Text("وضع تجريبي: بيانات أمثلة على هالجهاز بس.").foregroundStyle(Palette.amber) } }
        }
        .navigationTitle("المزيد")
    }
}

struct AdminSecurityView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        Loader(load: { () async throws -> Security in try await app.api.get("/api/admin/security") }) { s, _ in
            List {
                if s.demoCodes { Section { Text("الرمز التجريبي شغّال. لازم ينطفي قبل التشغيل الحقيقي.").foregroundStyle(Palette.red) } }
                Section("آخر يوم / آخر أسبوع") {
                    ForEach([("wrongCodes", "رموز غلط"), ("codeLimits", "تجاوز حد الرموز"), ("blockedLogins", "دخول محظور"), ("deniedAccess", "وصول مرفوض")], id: \.0) { k in
                        HStack { Text(k.1); Spacer(); Text("\(s.stats[k.0]?.day ?? 0) / \(s.stats[k.0]?.week ?? 0)").fontWeight(.heavy) }
                    }
                    HStack { Text("حسابات موقوفة"); Spacer(); Text("\(s.suspended)").fontWeight(.heavy) }
                }
                Section("الجلسات الفعّالة") { ForEach(s.sessions) { x in HStack { Text(x.role); Spacer(); Text("\(x.n)") } } }
                Section("آخر الأحداث") {
                    if s.events.isEmpty { Text("ماكو أحداث").foregroundStyle(Palette.body) }
                    ForEach(s.events.prefix(50)) { e in VStack(alignment: .leading) { Text(e.action).font(.footnote.monospaced()); Text("\(e.actor) · \(Fmt.stamp(e.at))").font(.caption2).foregroundStyle(Palette.faint) } }
                }
            }
        }
        .navigationTitle("الأمان")
    }
}

let adminPermNames = [("doctors", "الأطباء"), ("approvals", "الموافقات والوثائق"), ("patients", "حسابات المرضى"), ("analytics", "الإحصائيات"), ("finance", "المالية"), ("security", "الأمان"), ("audit", "سجل العمليات")]

struct AdminRolesView: View {
    @Environment(AppState.self) private var app
    @State private var r: AdminRoles?
    @State private var name = ""
    @State private var perms: Set<String> = []
    @State private var error = ""
    var body: some View {
        Form {
            Section("دور جديد") {
                TextField("اسم الدور", text: $name)
                ForEach(adminPermNames, id: \.0) { p in Toggle(p.1, isOn: Binding(get: { perms.contains(p.0) }, set: { if $0 { perms.insert(p.0) } else { perms.remove(p.0) } })) }
                Button("أضف الدور") { Task { await add() } }.disabled(name.count < 2 || perms.isEmpty)
            }
            if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            Section("الأدوار") {
                ForEach(r?.roles ?? []) { x in VStack(alignment: .leading) { Text(x.name).font(.headline); Text(x.perms.map { p in adminPermNames.first { $0.0 == p }?.1 ?? p }.joined(separator: "، ")).font(.caption); Text("\(x.members) عضو").font(.caption2) } }
            }
            Section("حسابات الإدارة") {
                ForEach(r?.admins ?? []) { a in VStack(alignment: .leading) { Text(a.fullName ?? Fmt.phone(a.phone)).font(.headline); Text("\(a.roleName) · \(a.status)").font(.caption) } }
            }
        }
        .navigationTitle("أدوار الإدارة")
        .task { await load() }
    }
    private func load() async { do { r = try await app.api.get("/api/admin/roles") } catch { self.error = error.localizedDescription } }
    private func add() async {
        do { let _: OK = try await app.api.post("/api/admin/roles", ["name": name, "perms": Array(perms)]); name = ""; perms = []; error = ""; await load() } catch { self.error = error.localizedDescription }
    }
}

struct AdminAuditView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        Loader(load: { () async throws -> Audit in try await app.api.get("/api/admin/audit") }) { a, _ in
            List(a.entries) { e in
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text(e.action).font(.footnote.monospaced().weight(.bold)); Spacer(); if e.ok == 0 { Text("مرفوض").font(.caption2.weight(.bold)).foregroundStyle(Palette.red) } }
                    Text([e.actor, e.target, Fmt.stamp(e.at)].compactMap { $0 }.joined(separator: " · ")).font(.caption2).foregroundStyle(Palette.body)
                }
            }
        }
        .navigationTitle("سجل العمليات")
    }
}
