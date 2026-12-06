import SwiftUI
import PhotosUI

/// Doctor and clinic staff. Staff see only what their permissions open; the server checks each request,
/// and the medical record is the doctor's alone.
struct ClinicTabs: View {
    @Environment(AppState.self) private var app
    var body: some View {
        let a = app.account
        TabView {
            NavigationStack { TodayView() }.tabItem { Label("اليوم", systemImage: "house.fill") }
            if a?.can("appointments") == true { NavigationStack { ClinicAppointmentsView() }.tabItem { Label("المواعيد", systemImage: "calendar") } }
            if a?.can("patients") == true { NavigationStack { ClinicPatientsView() }.tabItem { Label("المرضى", systemImage: "person.2.fill") } }
            if a?.can("ledger") == true { NavigationStack { LedgerView() }.tabItem { Label("الحسابات", systemImage: "banknote.fill") } }
            NavigationStack { ClinicMoreView() }.tabItem { Label("المزيد", systemImage: "ellipsis.circle.fill") }
        }
    }
}

let visitLabels: [String: (String, Color, Color)] = [
    "waiting": ("ينتظر", Palette.amberLight, Palette.amber), "in_consultation": ("داخل المعاينة", Palette.navyLight, Palette.navy),
    "completed": ("خلص", Palette.greenLight, Palette.green), "no_show": ("ما حضر", Palette.redLight, Palette.red), "cancelled": ("انشال", Palette.navyLight, Palette.body),
]
let sourceLabels = ["app": "من التطبيق", "walk_in": "حضر للعيادة", "phone": "بالهاتف", "whatsapp": "واتساب", "referral": "إحالة"]

// MARK: - Today

struct TodayView: View {
    @Environment(AppState.self) private var app
    @State private var dash: Dashboard?
    @State private var visits: [Visit] = []
    @State private var appts: [Appointment] = []
    @State private var msg = ""
    @State private var error = ""
    @State private var walkIn = false
    @State private var busy = false
    @State private var home: ClinicHome?
    @State private var sheet: HomeSheet?
    @State private var openFile: ClinicPatient?
    @State private var push: String?

    enum HomeSheet: Identifiable {
        case book, walkIn, pick(String), entry(String), shortcuts
        var id: String { switch self { case .book: "book"; case .walkIn: "walk"; case .pick(let p): "pick-" + p; case .entry(let k): "entry-" + k; case .shortcuts: "shortcuts" } }
    }

    var body: some View {
        let serving = visits.first { $0.status == "in_consultation" }
        let waiting = visits.filter { $0.status == "waiting" }
        let checkedIn = Set(visits.compactMap(\.appointmentId))
        let toCheckIn = appts.filter { $0.day == Fmt.today && $0.status == "confirmed" && !checkedIn.contains($0.id) }
        let pending = appts.filter { $0.status == "pending" }
        let hidden = Set(home?.hidden ?? [])
        ZStack {
            AppBackground(tint: Palette.navy)
            ScrollViewReader { proxy in
            ReadableScroll {
                VStack(alignment: .leading, spacing: 12) {
                    header(proxy)
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    if !msg.isEmpty { Notice(text: msg, tone: .ok) }
                    if let h = home, !hidden.contains("alerts") { HomeAlerts(alerts: h.alerts) }
                    // The most used action stays where it always was; the shortcuts add to it.
                    ActionButton(title: "+ إضافة مريض مباشر", color: Palette.navy) { walkIn = true }
                    if let h = home, !h.actions.isEmpty {
                        HomeShortcuts(actions: h.actions, onTap: { a in Task { await run(a) } }, onEdit: { sheet = .shortcuts })
                    }
                    if let h = home, !hidden.contains("timeline"), app.account?.can("appointments") == true {
                        HomeTimeline(items: h.timeline, canOpen: app.account?.can("patients") == true).id("timeline")
                    }
                    HStack {
                        SectionTitle(text: "بالعيادة هسه (\(waiting.count + (serving == nil ? 0 : 1)))").id("queue")
                        NavigationLink { QueueDisplayView() } label: { Label("شاشة الانتظار", systemImage: "tv").font(.subheadline.weight(.bold)) }.buttonStyle(.bordered)
                    }
                    if serving == nil, let first = waiting.first {
                        ActionButton(title: "نادِ التالي: رقم \(first.ticket ?? 0)", color: Palette.green, busy: busy) { Task { await act { let _: OK = try await app.api.post("/api/doctor/queue/next") } } }
                    }
                    if let s = serving { visitCard(s, waitingCount: waiting.count) }
                    ForEach(waiting) { visitCard($0, waitingCount: waiting.count) }
                    if serving == nil && waiting.isEmpty { Text("ماكو أحد ينتظر هسه.").foregroundStyle(Palette.body).surface() }
                    if !toCheckIn.isEmpty {
                        SectionTitle(text: "مواعيد اليوم: سجّل الحضور لما يوصل")
                        ForEach(toCheckIn) { a in
                            HStack {
                                VStack(alignment: .leading) { Text(Fmt.time(a.startMin)).font(.headline); Text(a.patientName ?? "").font(.subheadline) }
                                Spacer()
                                ActionButton(title: "وصل، سجّل حضوره", color: Palette.navy, small: true) { Task { await act { let _: OK = try await app.api.post("/api/doctor/appointments/\(API.enc(a.id))/check-in") } } }.frame(width: 170)
                            }
                            .surface()
                        }
                    }
                    if app.account?.can("appointments") == true {
                        SectionTitle(text: "طلبات تحتاج ردك (\(pending.count))").id("requests")
                        if pending.isEmpty { Text("ماكو طلبات جديدة.").foregroundStyle(Palette.body).surface() }
                        ForEach(pending) { a in RequestCard(appt: a) { await load() } }
                    }
                }
                .padding(18)
            }
            .refreshable { await load() }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { while !Task.isCancelled { await load(); try? await Task.sleep(nanoseconds: 10_000_000_000) } }
        .sheet(isPresented: $walkIn) { WalkInSheet { m in msg = m; Task { await load() } } }
        .sheet(item: $sheet) { s in
            switch s {
            case .book: ManualBookingSheet { m in msg = m; Task { await load() } }
            case .walkIn: WalkInSheet { m in msg = m; Task { await load() } }
            case .pick(let purpose):
                PatientPickerSheet(title: purpose == "add_patient" ? "مريض جديد" : "اختار المريض", startNew: purpose == "add_patient") { p in
                    Task { try? await Task.sleep(nanoseconds: 450_000_000); openFile = p }
                }
            case .entry(let kind):
                LedgerEntrySheet(kind: kind, defaultFee: 0) { body in
                    do { let _: Done = try await app.api.post("/api/clinic/ledger", body); msg = kind == "income" ? "انسجل الوارد" : "انسجل المصروف"; await load() }
                    catch { self.error = error.localizedDescription }
                }
            case .shortcuts:
                ShortcutsEditor(available: home?.available ?? [], chosen: home?.actions ?? []) { Task { await load() } }
            }
        }
        .navigationDestination(item: $openFile) { PatientFileView(patientId: $0.id) }
        .navigationDestination(item: $push) { where_ in
            switch where_ {
            case "patients": ClinicPatientsView()
            case "reports": ReportsView()
            case "schedule": HoursView()
            case "ledger": LedgerView()
            default: QueueDisplayView()
            }
        }
    }

    /// What each shortcut does. The server already left out the ones this person may not use.
    private func run(_ action: String) async {
        switch action {
        case "book": sheet = .book
        case "walk_in": sheet = .walkIn
        case "call_next": await act { let _: OK = try await app.api.post("/api/doctor/queue/next") }
        case "add_patient", "new_rx", "new_note", "upload_rx": sheet = .pick(action)
        case "add_income": sheet = .entry("income")
        case "add_expense": sheet = .entry("expense")
        case "patients", "reports", "schedule", "display": push = action
        default: break
        }
    }

    private func header(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("هلا \(app.account?.fullName.split(separator: " ").prefix(2).joined(separator: " ") ?? "")").font(.title.weight(.heavy)).foregroundStyle(.white)
            Text([app.account?.staff.map { "\($0.doctorName) · \($0.title == "manager" ? "مدير العيادة" : "الاستقبال")" }, Fmt.longDate(Fmt.today), dash?.doctor.paused == true ? "الحجز موقّف" : nil].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
            // Each number opens the part of the screen it counts.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                tile("مواعيد اليوم", home?.counts["todayAppointments"] ?? dash?.counts["todayAppointments"]) { withAnimation { proxy.scrollTo("timeline", anchor: .top) } }
                tile("تحتاج تأكيد", home?.counts["needConfirmation"] ?? dash?.counts["needConfirmation"]) { withAnimation { proxy.scrollTo("requests", anchor: .top) } }
                tile("ينتظرون", home?.counts["waiting"] ?? dash?.counts["waitingNow"]) { withAnimation { proxy.scrollTo("queue", anchor: .top) } }
                tile("داخل المعاينة", home?.counts["inConsultation"]) { withAnimation { proxy.scrollTo("queue", anchor: .top) } }
                tile("خلصوا اليوم", home?.counts["seenToday"] ?? dash?.counts["seenToday"]) {}
                tile("مراجعات اليوم", home?.counts["followupsToday"]) { withAnimation { proxy.scrollTo("timeline", anchor: .top) } }
                if let m = home?.money, !(home?.hidden.contains("money") ?? false) {
                    tile("وارد اليوم (د.ع)", m.income) { push = nil; Task { try? await Task.sleep(nanoseconds: 100_000_000); push = "ledger" } }
                }
            }
        }
        .padding(18)
        .background(Palette.navy, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func tile(_ t: String, _ n: Int?, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.8)).lineLimit(2)
                Text(n.map { $0 >= 10_000 ? Fmt.money($0).replacingOccurrences(of: " د.ع", with: "") : String($0) } ?? "–").font(.title2.weight(.black)).foregroundStyle(.white)
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
            // Compact, three across on a phone, so the live queue stays near the top.
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 8)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func visitCard(_ v: Visit, waitingCount: Int) -> some View {
        let l = visitLabels[v.status] ?? (v.status, Palette.navyLight, Palette.body)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("\(v.ticket ?? 0)").font(.title3.weight(.black)).foregroundStyle(v.status == "in_consultation" ? .white : Palette.navy)
                    .frame(width: 46, height: 46).background(v.status == "in_consultation" ? Palette.navy : Palette.navyLight, in: Circle())
                VStack(alignment: .leading) {
                    Text(v.patient.fullName).font(.headline)
                    Text("وصل \(Fmt.stamp(v.arrivedAt)) · \(sourceLabels[v.source] ?? v.source)\(v.reason.map { $0.isEmpty ? "" : " · " + $0 } ?? "")").font(.caption).foregroundStyle(Palette.body)
                }
                Spacer()
                Pill(text: l.0, bg: l.1, fg: l.2)
            }
            HStack(spacing: 8) {
                if v.status == "in_consultation" {
                    if app.account?.role == "doctor" {
                        NavigationLink { PatientFileView(patientId: v.patient.id) } label: { Text("افتح ملفه").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                    }
                    ActionButton(title: "خلصت المعاينة", color: Palette.green, small: true) { Task { await status(v, "completed") } }
                } else {
                    if waitingCount > 1 { ActionButton(title: "أخّر دوره", color: Palette.navy, outline: true, small: true) { Task { await act { let _: OK = try await app.api.post("/api/doctor/visits/\(API.enc(v.id))/defer") } } } }
                    ActionButton(title: "ما حضر", color: Palette.body, outline: true, small: true) { Task { await status(v, "no_show") } }
                }
            }
        }
        .surface()
    }

    private func status(_ v: Visit, _ to: String) async { await act { let _: OK = try await app.api.post("/api/doctor/visits/\(API.enc(v.id))/status", ["status": to]) } }

    private func act(_ f: () async throws -> Void) async {
        busy = true; defer { busy = false }
        do { try await f(); msg = ""; error = "" } catch { self.error = error.localizedDescription }
        await load()
    }

    private func load() async {
        do {
            dash = try await app.api.get("/api/doctor/dashboard")
            let v: Visits = try await app.api.get("/api/doctor/visits")
            visits = v.visits
            if app.account?.can("appointments") == true {
                let a: Appointments = try await app.api.get("/api/doctor/appointments" + API.q(["from": Fmt.today, "to": Fmt.addDays(Fmt.today, 13)]))
                appts = a.appointments
            }
            home = try? await app.api.get("/api/doctor/home")
            error = ""
        } catch { self.error = error.localizedDescription; app.handle(error) }
    }
}

struct RequestCard: View {
    @Environment(AppState.self) private var app
    let appt: Appointment
    let changed: () async -> Void
    @State private var error = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(Fmt.dateAt(appt.day, appt.startMin)).font(.headline); Spacer(); StatusPill(status: appt.status) }
            HStack(spacing: 6) {
                Text(appt.patientName ?? "").font(.subheadline.weight(.bold))
                if let k = appt.kind, k != "new" { Pill(text: kindLabels[k] ?? k, bg: Palette.navyLight, fg: Palette.navy) }
            }
            if let p = appt.patientPhone {
                HStack(spacing: 6) {
                    Text(Fmt.phone(p)).font(.footnote).environment(\.layoutDirection, .leftToRight)
                    if appt.source == nil || appt.source == "app" { Label("مؤكد برمز التحقق", systemImage: "checkmark.seal.fill").font(.caption2.weight(.bold)).foregroundStyle(Palette.green) }
                }
            }
            if let r = appt.reason, !r.isEmpty { Text("سبب الزيارة: \(r)").font(.footnote).foregroundStyle(Palette.body) }
            if !error.isEmpty { Notice(text: error, tone: .bad) }
            HStack(spacing: 8) {
                if appt.status == "pending" {
                    ActionButton(title: "قبول", color: Palette.green, small: true) { Task { await set("confirmed") } }
                    ActionButton(title: "رفض", color: Palette.red, outline: true, small: true) { Task { await set("rejected") } }
                } else if appt.status == "confirmed" {
                    ActionButton(title: "خلصت الزيارة", color: Palette.green, small: true) { Task { await set("completed") } }
                    ActionButton(title: "ما حضر", color: Palette.body, outline: true, small: true) { Task { await set("no_show") } }
                    ActionButton(title: "إلغاء", color: Palette.red, outline: true, small: true) { Task { await set("cancelled") } }
                }
            }
        }
        .surface()
    }
    private func set(_ s: String) async {
        do { let _: OK = try await app.api.post("/api/doctor/appointments/\(API.enc(appt.id))/status", ["status": s]); await changed() }
        catch { self.error = error.localizedDescription }
    }
}

// MARK: - Walk-in

struct WalkInSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let done: (String) -> Void
    @State private var q = ""
    @State private var found: [ClinicPatient] = []
    @State private var picked: ClinicPatient?
    @State private var creating = false
    @State private var name = ""
    @State private var phone = ""
    @State private var age = ""
    @State private var gender = "male"
    @State private var source = "walk_in"
    @State private var reason = ""
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ReadableForm {
                if let p = picked {
                    Section("المريض") { Text("\(p.fullName) · رقم \(p.number)").font(.headline) }
                    Section("من وين إجه؟") {
                        Picker("المصدر", selection: $source) { ForEach(["walk_in", "phone", "whatsapp", "referral"], id: \.self) { Text(sourceLabels[$0] ?? $0).tag($0) } }.pickerStyle(.segmented)
                        TextField("سبب الزيارة (اختياري)", text: $reason)
                    }
                    Section { Button(busy ? "جاري الإضافة..." : "أضفه لقائمة الانتظار") { Task { await add(p) } }.disabled(busy); Button("غيّر المريض") { picked = nil } }
                } else if creating {
                    Section("مريض جديد") {
                        TextField("اسم المريض", text: $name)
                        TextField("رقم الموبايل (اختياري، يمنع التكرار)", text: $phone).keyboardType(.phonePad)
                        TextField("العمر (اختياري)", text: $age).keyboardType(.numberPad)
                        Picker("الجنس", selection: $gender) { Text("ذكر").tag("male"); Text("أنثى").tag("female") }.pickerStyle(.segmented)
                    }
                    Section { Button(busy ? "جاري الحفظ..." : "سجّل المريض") { Task { await create() } }.disabled(busy || name.count < 2); Button("رجوع للبحث") { creating = false } }
                } else {
                    Section { TextField("ابحث بالاسم أو الرقم أو رقم المريض", text: $q) }
                    Section("سجل العيادة") {
                        ForEach(found) { p in Button { picked = p } label: { VStack(alignment: .leading) { Text(p.fullName).font(.headline); Text("رقم \(p.number)\(p.phone.map { " · " + Fmt.phone($0) } ?? "")").font(.caption) } } }
                        if found.isEmpty { Text(q.isEmpty ? "سجل العيادة فارغ." : "ماكو مريض بهالبحث.").foregroundStyle(Palette.body) }
                    }
                    Section { Button("+ مريض جديد") { creating = true; name = q.allSatisfy(\.isNumber) ? "" : q } }
                }
                if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            }
            .navigationTitle("إضافة مريض مباشر")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .task(id: q) { try? await Task.sleep(nanoseconds: 250_000_000); if let r: ClinicPatients = try? await app.api.get("/api/doctor/patients" + API.q(["q": q])) { found = r.patients } }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func create() async {
        busy = true; error = ""; defer { busy = false }
        var b: [String: Any] = ["fullName": name, "gender": gender]
        if !phone.isEmpty { b["phone"] = phone }
        if !age.isEmpty { b["ageYears"] = age }
        do { let r: ClinicPatientOne = try await app.api.post("/api/doctor/patients", b); picked = r.patient; creating = false }
        catch { self.error = error.localizedDescription }
    }
    private func add(_ p: ClinicPatient) async {
        busy = true; error = ""; defer { busy = false }
        do {
            struct R: Decodable { struct V: Decodable { let ticket: Int? }; let visit: V }
            let r: R = try await app.api.post("/api/doctor/visits", ["patientId": p.id, "source": source, "reason": reason])
            done("انضاف \(p.fullName) لقائمة الانتظار، رقمه \(r.visit.ticket ?? 0)")
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Appointments (14 days)

struct ClinicAppointmentsView: View {
    @Environment(AppState.self) private var app
    @State private var list: [Appointment]?
    @State private var error = ""
    @State private var msg = ""
    @State private var booking = false
    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            ReadableScroll {
                VStack(alignment: .leading, spacing: 10) {
                    ActionButton(title: "+ حجز موعد لمريض", color: Palette.navy) { booking = true }
                    if !msg.isEmpty { Notice(text: msg, tone: .ok) }
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    if let list {
                        let active = list.filter { ["pending", "confirmed"].contains($0.status) }
                        if active.isEmpty { EmptyStateView(title: "ماكو مواعيد بهالأسبوعين", icon: "calendar") }
                        ForEach(Array(Set(active.map(\.day))).sorted(), id: \.self) { day in
                            SectionTitle(text: Fmt.longDate(day))
                            ForEach(active.filter { $0.day == day }) { RequestCard(appt: $0) { await load() } }
                        }
                    } else { ProgressView().frame(maxWidth: .infinity, minHeight: 160) }
                }
                .padding(18)
            }
            .refreshable { await load() }
        }
        .navigationTitle("المواعيد")
        .task { await load() }
        .sheet(isPresented: $booking) { ManualBookingSheet { m in msg = m; Task { await load() } } }
    }
    private func load() async {
        do { let r: Appointments = try await app.api.get("/api/doctor/appointments" + API.q(["from": Fmt.today, "to": Fmt.addDays(Fmt.today, 13)])); list = r.appointments }
        catch { self.error = error.localizedDescription; app.handle(error) }
    }
}

// MARK: - Patients and the medical record

struct ClinicPatientsView: View {
    @Environment(AppState.self) private var app
    @State private var q = ""
    @State private var list: [ClinicPatient]?
    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            ReadableScroll {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("ابحث بالاسم أو رقم الموبايل أو رقم المريض", text: $q).padding(.horizontal, 14).frame(minHeight: 50).surface(radius: 16, padding: 0)
                    Text("المرضى اللي حجزوا عندك أو سجلتهم بالعيادة بس").font(.footnote).foregroundStyle(Palette.body)
                    if let list {
                        if list.isEmpty { EmptyStateView(title: q.isEmpty ? "سجل العيادة فارغ" : "ماكو مريض بهالبحث", icon: "person.2") }
                        ForEach(list) { p in
                            NavigationLink { PatientFileView(patientId: p.id) } label: {
                                HStack {
                                    Initial(name: p.fullName, size: 44, color: Palette.navy)
                                    VStack(alignment: .leading) {
                                        Text(p.fullName).font(.headline).foregroundStyle(Palette.ink)
                                        Text("رقم \(p.number)\(p.phone.map { " · " + Fmt.phone($0) } ?? "") · \(p.visits ?? 0) زيارة").font(.caption).foregroundStyle(Palette.body)
                                    }
                                    Spacer()
                                    if p.hasApp { Pill(text: "عنده التطبيق") }
                                }
                                .surface()
                            }.buttonStyle(.plain)
                        }
                    } else { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
                }
                .padding(18)
            }
        }
        .navigationTitle("مرضاي")
        .task(id: q) { try? await Task.sleep(nanoseconds: 250_000_000); if let r: ClinicPatients = try? await app.api.get("/api/doctor/patients" + API.q(["q": q])) { list = r.patients } }
    }
}

struct PatientFileView: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    let patientId: String
    @State private var file: PatientFile?
    @State private var rec: Records?
    @State private var tab = 0
    @State private var error = ""
    @State private var msg = ""
    @State private var noteSheet: MedicalNote?? = nil   // .some(nil) = new note
    @State private var rxSheet = false
    @State private var historyOf: MedicalNote?
    @State private var cancelOf: Prescription?
    @State private var cancelReason = ""
    @State private var scanItem: PhotosPickerItem?
    @State private var bookFor: ClinicPatient?

    var isDoctor: Bool { app.account?.role == "doctor" }

    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            ReadableScroll {
                VStack(alignment: .leading, spacing: 12) {
                    if let p = file?.patient {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(p.fullName).font(.title2.weight(.heavy))
                            Text("رقم المريض \(p.number)\(p.phone.map { " · " + Fmt.phone($0) } ?? "")").font(.subheadline)
                            if p.phone != nil {
                                Label(p.hasApp ? "الرقم مؤكد برمز التحقق (حساب بالتطبيق)" : "الرقم مكتوب من العيادة، مو مؤكد برمز", systemImage: p.hasApp ? "checkmark.seal.fill" : "exclamationmark.circle")
                                    .font(.caption.weight(.bold)).foregroundStyle(p.hasApp ? Palette.green : Palette.amber)
                            }
                            Text([p.ageYears.map { "\($0) سنة" }, p.gender == "male" ? "ذكر" : p.gender == "female" ? "أنثى" : nil].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Palette.body)
                        }
                        .surface()
                    }
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    if !msg.isEmpty { Notice(text: msg, tone: .ok) }
                    if app.account?.can("appointments") == true, let p = file?.patient {
                        ActionButton(title: "احجزله موعد", color: Palette.navy, outline: true, small: true) { bookFor = p }
                    }
                    if isDoctor {
                        HStack(spacing: 8) {
                            ActionButton(title: "+ ملاحظة", color: Palette.navy, small: true) { noteSheet = .some(nil) }
                            ActionButton(title: "+ وصفة", color: Palette.green, small: true) { rxSheet = true }
                        }
                        PhotosPicker(selection: $scanItem, matching: .images) { Label("صوّر أو اختار وصفة ورقية", systemImage: "camera.fill").frame(maxWidth: .infinity, minHeight: 44) }
                            .buttonStyle(.bordered).tint(Palette.navy)
                        Picker("القسم", selection: $tab) {
                            Text("السجل الطبي (\(rec?.notes.count ?? 0))").tag(0); Text("الوصفات (\(rec?.prescriptions.count ?? 0))").tag(1); Text("الزيارات (\(file?.visits.count ?? 0))").tag(2)
                        }.pickerStyle(.segmented)
                    } else {
                        Notice(text: "السجل الطبي والوصفات يشوفها الدكتور بس.")
                    }
                    if isDoctor && tab == 0 { notesList }
                    if isDoctor && tab == 1 { rxList }
                    if !isDoctor || tab == 2 { visitsList }
                }
                .padding(18)
            }
            .refreshable { await load() }
        }
        .navigationTitle("ملف المريض")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: Binding(get: { noteSheet.map { NoteEditTarget(note: $0) } }, set: { if $0 == nil { noteSheet = nil } })) { t in
            NoteEditor(patientId: patientId, editing: t.note) { m in msg = m; Task { await load() } }
        }
        .sheet(isPresented: $rxSheet) { RxEditor(patientId: patientId) { m in msg = m; tab = 1; Task { await load() } } }
        .sheet(item: $historyOf) { n in NoteHistoryView(noteId: n.id) }
        .sheet(item: $bookFor) { p in ManualBookingSheet(done: { m in msg = m; Task { await load() } }, preset: p) }
        .alert("إلغاء الوصفة", isPresented: Binding(get: { cancelOf != nil }, set: { if !$0 { cancelOf = nil } })) {
            TextField("سبب الإلغاء", text: $cancelReason)
            Button("ألغِ الوصفة", role: .destructive) { if let r = cancelOf { Task { await cancelRx(r) } } }
            Button("رجوع", role: .cancel) {}
        } message: { Text("الوصفة تبقى بالسجل ومكتوب عليها «ملغاة».") }
        .onChange(of: scanItem) { _, item in if let item { Task { await uploadScan(item) } } }
    }

    private var notesList: some View {
        VStack(spacing: 10) {
            if rec?.notes.isEmpty ?? true { Text("ماكو ملاحظات بعد.").foregroundStyle(Palette.body).surface() }
            ForEach(rec?.notes ?? []) { n in
                VStack(alignment: .leading, spacing: 6) {
                    HStack { Text(Fmt.stamp(n.createdAt)).font(.subheadline.weight(.heavy)).foregroundStyle(Palette.navy); Spacer(); if n.version > 1 { Pill(text: "معدّلة · نسخة \(n.version)", bg: Palette.amberLight, fg: Palette.amber) } }
                    if !n.vitals.isEmpty { Text(n.vitals.sorted { $0.key < $1.key }.map { "\(vitalName($0.key)) \($0.value)" }.joined(separator: " · ")).font(.footnote.weight(.bold)).foregroundStyle(Palette.navy) }
                    if !n.complaint.isEmpty { Text("الشكوى: \(n.complaint)") }
                    if !n.diagnosis.isEmpty { Text("التشخيص: \(n.diagnosis)") }
                    if !n.notes.isEmpty { Text("ملاحظات: \(n.notes)") }
                    HStack {
                        Button("عدّل") { noteSheet = .some(n) }.buttonStyle(.bordered)
                        if n.version > 1 { Button("شوف التعديلات") { historyOf = n }.buttonStyle(.bordered) }
                    }
                }
                .font(.subheadline).surface()
            }
        }
    }

    private var rxList: some View {
        VStack(spacing: 10) {
            if rec?.prescriptions.isEmpty ?? true { Text("ماكو وصفات بعد.").foregroundStyle(Palette.body).surface() }
            ForEach(rec?.prescriptions ?? []) { rx in
                VStack(spacing: 6) {
                    RxCard(rx: rx, showDoctor: false) { Task { await openPdf(rx) } }
                    if rx.status == "issued" { Button("ألغِ الوصفة", role: .destructive) { cancelReason = ""; cancelOf = rx } }
                }
            }
        }
    }

    private var visitsList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(file?.visits ?? []) { v in
                HStack { Text(Fmt.longDate(v.day)).font(.subheadline.weight(.bold)); Text(sourceLabels[v.source] ?? v.source).font(.caption); Spacer(); Text(visitLabels[v.status]?.0 ?? v.status).font(.caption.weight(.bold)) }
            }
            ForEach(file?.appointments ?? []) { a in Text("\(Fmt.dateAt(a.day, a.start_min)) · \(a.status)").font(.caption).foregroundStyle(Palette.body) }
            if (file?.visits.isEmpty ?? true) && (file?.appointments.isEmpty ?? true) { Text("ماكو زيارات.").foregroundStyle(Palette.body) }
        }
        .surface()
    }

    private func vitalName(_ k: String) -> String { ["bp": "الضغط", "pulse": "النبض", "temp": "الحرارة", "weight": "الوزن", "sugar": "السكر", "spo2": "الأوكسجين"][k] ?? k }

    private func load() async {
        do {
            file = try await app.api.get("/api/doctor/patients/\(API.enc(patientId))")
            if isDoctor { rec = try await app.api.get("/api/doctor/patients/\(API.enc(patientId))/records") }
            error = ""
        } catch { self.error = error.localizedDescription; app.handle(error) }
    }
    private func openPdf(_ rx: Prescription) async {
        do { let l: LinkResult = try await app.api.post("/api/prescriptions/\(API.enc(rx.id))/link"); if let u = app.api.absolute(l.url) { openURL(u) } }
        catch { self.error = error.localizedDescription }
    }
    private func cancelRx(_ rx: Prescription) async {
        do { let _: PrescriptionOne = try await app.api.post("/api/doctor/prescriptions/\(API.enc(rx.id))/cancel", ["reason": cancelReason]); msg = "انلغت الوصفة رقم \(rx.number)"; await load() }
        catch { self.error = error.localizedDescription }
    }
    private func uploadScan(_ item: PhotosPickerItem) async {
        defer { scanItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let url = ImageTools.jpegDataURL(data, maxSide: 1800) else { error = "ما گدرنا نجهّز الصورة، اختار صورة ثانية"; return }
        do {
            let r: PrescriptionOne = try await app.api.post("/api/doctor/patients/\(API.enc(patientId))/scans", ["image": url])
            msg = "انحفظت الوصفة الورقية رقم \(r.prescription.number) كما هي، بدون قراءة آلية"; tab = 1; await load()
        } catch { self.error = error.localizedDescription }
    }
}

struct NoteEditTarget: Identifiable { let note: MedicalNote?; var id: String { note?.id ?? "new" } }

struct NoteEditor: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let patientId: String
    let editing: MedicalNote?
    let done: (String) -> Void
    @State private var complaint = ""
    @State private var diagnosis = ""
    @State private var notes = ""
    @State private var bp = ""
    @State private var pulse = ""
    @State private var temp = ""
    @State private var weight = ""
    @State private var sugar = ""
    @State private var reason = ""
    @State private var error = ""
    var body: some View {
        NavigationStack {
            ReadableForm {
                Section("الشكوى") { TextField("الشكوى", text: $complaint, axis: .vertical) }
                Section("العلامات الحيوية (اختياري)") {
                    TextField("الضغط مثل 120/80", text: $bp).keyboardType(.numbersAndPunctuation)
                    TextField("النبض", text: $pulse).keyboardType(.numberPad)
                    TextField("الحرارة مثل 37.2", text: $temp).keyboardType(.decimalPad)
                    TextField("الوزن (كغم)", text: $weight).keyboardType(.decimalPad)
                    TextField("السكر", text: $sugar).keyboardType(.numberPad)
                }
                Section("التشخيص") { TextField("التشخيص", text: $diagnosis, axis: .vertical) }
                Section("ملاحظات وخطة العلاج") { TextField("ملاحظات", text: $notes, axis: .vertical).lineLimit(3...8) }
                if editing != nil { Section(footer: Text("التعديل ما يمسح النسخة القديمة. كل نسخة تبقى ويا الوقت والسبب.")) { TextField("سبب التعديل (لازم)", text: $reason) } }
                if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            }
            .navigationTitle(editing == nil ? "ملاحظة زيارة" : "تعديل الملاحظة")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("احفظ") { Task { await save() } }.disabled(editing != nil && reason.count < 3) }
            }
            .onAppear {
                if let n = editing { complaint = n.complaint; diagnosis = n.diagnosis; notes = n.notes; bp = n.vitals["bp"] ?? ""; pulse = n.vitals["pulse"] ?? ""; temp = n.vitals["temp"] ?? ""; weight = n.vitals["weight"] ?? ""; sugar = n.vitals["sugar"] ?? "" }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
    private func save() async {
        var vitals: [String: String] = [:]
        for (k, v) in [("bp", bp), ("pulse", pulse), ("temp", temp), ("weight", weight), ("sugar", sugar)] where !v.isEmpty { vitals[k] = v }
        var b: [String: Any] = ["complaint": complaint, "diagnosis": diagnosis, "notes": notes, "vitals": vitals]
        do {
            if let n = editing {
                b["reason"] = reason; b["baseVersion"] = n.version
                let _: NoteOne = try await app.api.call("PUT", "/api/doctor/notes/\(API.enc(n.id))", b)
                done("انحفظ التعديل. النسخة القديمة باقية بالسجل")
            } else {
                let _: NoteOne = try await app.api.post("/api/doctor/patients/\(API.enc(patientId))/notes", b)
                done("انحفظت الملاحظة")
            }
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct NoteHistoryView: View {
    @Environment(AppState.self) private var app
    let noteId: String
    var body: some View {
        NavigationStack {
            Loader(load: { () async throws -> NoteHistory in try await app.api.get("/api/doctor/notes/\(API.enc(noteId))/history") }) { h, _ in
                List(h.versions) { v in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("نسخة \(v.version) · \(Fmt.stamp(v.editedAt))").font(.headline)
                        Text(v.reason.isEmpty ? "النسخة الأولى" : "سبب التعديل: \(v.reason)").font(.subheadline).foregroundStyle(v.reason.isEmpty ? Palette.body : Palette.amber)
                        if !v.complaint.isEmpty { Text("الشكوى: \(v.complaint)").font(.footnote) }
                        if !v.diagnosis.isEmpty { Text("التشخيص: \(v.diagnosis)").font(.footnote) }
                    }
                }
            }
            .navigationTitle("تعديلات الملاحظة")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

struct RxEditor: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let patientId: String
    let done: (String) -> Void
    @State private var items = [RxItem(name: "", dose: "", frequency: "", duration: "", note: "")]
    @State private var notes = ""
    @State private var error = ""
    @State private var review = false
    let freq = ["مرة باليوم", "مرتين باليوم", "3 مرات باليوم", "كل 8 ساعات", "عند الحاجة"]

    var body: some View {
        NavigationStack {
            ReadableForm {
                ForEach(items.indices, id: \.self) { i in
                    Section("الدواء \(i + 1)") {
                        TextField("اسم الدواء", text: $items[i].name).environment(\.layoutDirection, .leftToRight)
                        TextField("الجرعة مثل 500 mg", text: $items[i].dose)
                        TextField("كم مرة", text: $items[i].frequency)
                        ScrollView(.horizontal, showsIndicators: false) { HStack { ForEach(freq, id: \.self) { f in Chip(text: f, on: items[i].frequency == f, color: Palette.navy) { items[i].frequency = f } } } }
                        TextField("المدة مثل 7 أيام", text: $items[i].duration)
                        TextField("ملاحظة (اختياري)", text: $items[i].note)
                        if items.count > 1 { Button("شيل الدواء", role: .destructive) { items.remove(at: i) } }
                    }
                }
                if items.count < 15 { Section { Button("+ دواء ثاني") { items.append(RxItem(name: "", dose: "", frequency: "", duration: "", note: "")) } } }
                Section("تعليمات عامة (اختياري)") { TextField("تعليمات", text: $notes, axis: .vertical) }
                Section(footer: Text("بعد ما تصدر الوصفة ما تتعدل. إذا بيها غلط تلغيها وتكتب وحدة جديدة.")) {
                    Button("أصدر الوصفة") { review = true }.disabled(!ready)
                }
                if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            }
            .navigationTitle("وصفة جديدة")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .confirmationDialog("أصدر الوصفة؟ بعدها ما تتعدل.", isPresented: $review, titleVisibility: .visible) { Button("أصدر الوصفة") { Task { await issue() } } }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
    private var filled: [RxItem] { items.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty } }
    private var ready: Bool { !filled.isEmpty && filled.allSatisfy { $0.name.count >= 2 && (!$0.dose.isEmpty || !$0.frequency.isEmpty) } }
    private func issue() async {
        let list: [[String: Any]] = filled.map { ["name": $0.name, "dose": $0.dose, "frequency": $0.frequency, "duration": $0.duration, "note": $0.note] }
        do { let r: PrescriptionOne = try await app.api.post("/api/doctor/patients/\(API.enc(patientId))/prescriptions", ["items": list, "notes": notes]); done("انكتبت الوصفة رقم \(r.prescription.number)"); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}

enum ImageTools {
    /// JPEG, longest side at most `maxSide`, as a data URL for the API. The picture is not changed otherwise.
    static func jpegDataURL(_ data: Data, maxSide: CGFloat) -> String? {
        guard let img = UIImage(data: data) else { return nil }
        let s = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * s, height: img.size.height * s)
        let out = UIGraphicsImageRenderer(size: size).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpg = out.jpegData(compressionQuality: 0.85) else { return nil }
        return "data:image/jpeg;base64," + jpg.base64EncodedString()
    }
}

// MARK: - Booking by hand (phone call, WhatsApp, at the desk)

/// The clinic books a future time for a patient in its registry. Confirmed at once; the server checks
/// the doctor's hours, closed days and that the time and the day are free.
struct ManualBookingSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let done: (String) -> Void
    /// Booking from a patient's file: that patient is already chosen.
    var preset: ClinicPatient? = nil
    @State private var doctor: Doctor?
    @State private var slots: Slots?
    @State private var kind = "new"
    @State private var q = ""
    @State private var found: [ClinicPatient] = []
    @State private var patient: ClinicPatient?
    @State private var newName = ""
    @State private var newPhone = ""
    @State private var day = Fmt.today
    @State private var picked: Int?
    @State private var source = "phone"
    @State private var reason = ""
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ReadableForm {
                if let p = patient {
                    Section("المريض") {
                        Text("\(p.fullName) · رقم \(p.number)").font(.headline)
                        Button("غيّر المريض") { patient = nil }
                    }
                    Section("اليوم") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack { ForEach((0..<14).map { Fmt.addDays(Fmt.today, $0) }, id: \.self) { d in Chip(text: Fmt.relativeDay(d), on: d == day, color: Palette.navy) { day = d; picked = nil } } }
                        }
                        Text(Fmt.longDate(day)).font(.footnote).foregroundStyle(Palette.body)
                    }
                    Section("الوقت") {
                        let list = freeTimes()
                        if list.isEmpty { Text(slots?.closed?[day] ?? "ماكو أوقات فارغة بهاليوم").foregroundStyle(Palette.body) }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 8)], spacing: 8) {
                            ForEach(list, id: \.self) { m in
                                Button { picked = m } label: {
                                    Text(Fmt.time(m)).font(.subheadline.weight(.bold)).frame(maxWidth: .infinity, minHeight: 40)
                                        .foregroundStyle(picked == m ? .white : Palette.ink)
                                        .background(picked == m ? Palette.navy : Palette.navyLight, in: RoundedRectangle(cornerRadius: 10))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    Section("نوع الموعد") {
                        Picker("نوع الموعد", selection: $kind) { ForEach(["new", "followup", "procedure", "urgent"], id: \.self) { Text(kindLabels[$0] ?? $0).tag($0) } }.pickerStyle(.segmented)
                    }
                    Section("من وين الحجز؟") {
                        Picker("المصدر", selection: $source) { ForEach(["phone", "whatsapp", "walk_in", "referral"], id: \.self) { Text(sourceLabels[$0] ?? $0).tag($0) } }.pickerStyle(.segmented)
                        TextField("سبب الزيارة (اختياري)", text: $reason)
                    }
                    Section(footer: Text("الحجز من العيادة يتأكد مباشرة. إذا المريض عنده التطبيق يوصله إشعار.")) {
                        Button(busy ? "جاري الحجز..." : "احجز الموعد") { Task { await book(p) } }.disabled(busy || picked == nil)
                    }
                } else {
                    Section { TextField("ابحث بالاسم أو الرقم أو رقم المريض", text: $q) }
                    Section("سجل العيادة") {
                        ForEach(found) { p in Button { patient = p } label: { VStack(alignment: .leading) { Text(p.fullName).font(.headline); Text("رقم \(p.number)\(p.phone.map { " · " + Fmt.phone($0) } ?? "")").font(.caption) } } }
                        if found.isEmpty { Text(q.isEmpty ? "سجل العيادة فارغ." : "ماكو مريض بهالبحث.").foregroundStyle(Palette.body) }
                    }
                    Section("مريض جديد") {
                        TextField("اسم المريض", text: $newName)
                        TextField("رقم الموبايل (اختياري)", text: $newPhone).keyboardType(.phonePad)
                        Button("سجّله واختار الموعد") { Task { await create() } }.disabled(newName.count < 2 || busy)
                    }
                }
                if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            }
            .navigationTitle("حجز موعد لمريض")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .task(id: q) { try? await Task.sleep(nanoseconds: 250_000_000); if let r: ClinicPatients = try? await app.api.get("/api/doctor/patients" + API.q(["q": q])) { found = r.patients } }
            .task { await loadHours() }
            .onAppear { if patient == nil, let p = preset { patient = p; kind = "followup" } }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func freeTimes() -> [Int] {
        guard let d = doctor else { return [] }
        let wd = Fmt.weekday(day)
        guard d.hours.days.indices.contains(wd), d.hours.days[wd], slots?.closed?[day] == nil else { return [] }
        let taken = Set(slots?.taken[day] ?? [])
        let nowMin = day == Fmt.today ? (slots?.now?.min ?? Fmt.nowMin()) : -1
        let breaks = d.hours.breaks ?? []
        return stride(from: d.hours.fromMin, to: d.hours.toMin - d.hours.slotMin + 1, by: max(d.hours.slotMin, 5)).filter { m in
            m > nowMin && !taken.contains(m) && !breaks.contains { $0.count == 2 && m >= $0[0] && m < $0[1] }
        }
    }
    private func loadHours() async {
        do {
            let dash: Dashboard = try await app.api.get("/api/doctor/dashboard")
            let one: DoctorOne = try await app.api.get("/api/doctors/\(API.enc(dash.doctor.id))")
            doctor = one.doctor
            slots = try await app.api.get("/api/doctors/\(API.enc(dash.doctor.id))/slots" + API.q(["from": Fmt.today, "to": Fmt.addDays(Fmt.today, 13)]))
        } catch { self.error = "ما گدرنا نجيب أوقات الدوام: " + error.localizedDescription }
    }
    private func create() async {
        busy = true; error = ""; defer { busy = false }
        var b: [String: Any] = ["fullName": newName]
        if !newPhone.isEmpty { b["phone"] = newPhone }
        do { let r: ClinicPatientOne = try await app.api.post("/api/doctor/patients", b); patient = r.patient; newName = ""; newPhone = "" }
        catch { self.error = error.localizedDescription }
    }
    private func book(_ p: ClinicPatient) async {
        guard let m = picked else { return }
        busy = true; error = ""; defer { busy = false }
        do {
            let _: AppointmentOne = try await app.api.post("/api/doctor/appointments", ["patientId": p.id, "day": day, "startMin": m, "source": source, "reason": reason, "kind": kind])
            done("انحجز موعد \(p.fullName): \(Fmt.dateAt(day, m))")
            dismiss()
        } catch {
            self.error = error.localizedDescription
            slots = try? await app.api.get("/api/doctors/\(API.enc(doctor?.id ?? ""))/slots" + API.q(["from": Fmt.today, "to": Fmt.addDays(Fmt.today, 13)]))
        }
    }
}
