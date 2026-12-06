import SwiftUI
import PhotosUI
import CoreImage.CIFilterBuiltins

// MARK: - More

struct ClinicMoreView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        let a = app.account
        let isDoctor = a?.role == "doctor"
        ZStack {
            AppBackground(tint: Palette.navy)
            ReadableScroll {
                VStack(spacing: 10) {
                    if a?.can("schedule") == true { link("clock.fill", "أوقات الدوام والإجازات") { HoursView() } }
                    if isDoctor {
                        link("person.badge.key.fill", "موظفين العيادة") { StaffView() }
                        link("building.2.fill", "الفروع") { BranchesView() }
                        link("doc.badge.plus", "وثائق التوثيق") { DocumentsView() }
                    }
                    link("bell.fill", "الإشعارات (طلبات الحجز الجديدة)") { NotificationsView() }
                    link("qrcode", "رمز QR للعيادة") { QrView() }
                    link("tv.fill", "شاشة الانتظار") { QueueDisplayView() }
                    link("paintbrush.fill", "طريقة العرض") { SettingsView() }
                    ActionButton(title: "تسجيل خروج", color: Palette.red, outline: true) { Task { await app.logout() } }
                    if app.isTrial { Notice(text: "وضع تجريبي: كل البيانات هنا أمثلة على هالجهاز بس، مو مرضى حقيقيين.") }
                }
                .padding(18)
            }
        }
        .navigationTitle("المزيد")
    }
    private func link<D: View>(_ icon: String, _ title: String, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack { Image(systemName: icon).foregroundStyle(Palette.navy).frame(width: 30); Text(title).font(.headline).foregroundStyle(Palette.ink); Spacer(); Image(systemName: "chevron.left").foregroundStyle(Palette.faint) }
                .surface(radius: 18)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Waiting-room screen

struct QueueDisplayView: View {
    @Environment(AppState.self) private var app
    @State private var visits: [Visit] = []
    var body: some View {
        let serving = visits.first { $0.status == "in_consultation" }
        let waiting = visits.filter { $0.status == "waiting" }
        ZStack {
            Palette.navy.ignoresSafeArea()
            VStack(spacing: 24) {
                Text("الرقم اللي داخل هسه").font(.title.weight(.bold)).foregroundStyle(.white.opacity(0.8))
                Text(serving.map { "\($0.ticket ?? 0)" } ?? "–").font(.system(size: 140, weight: .black)).foregroundStyle(.white).contentTransition(.numericText())
                Text("ينتظرون").font(.title2.weight(.bold)).foregroundStyle(.white.opacity(0.8))
                HStack(spacing: 12) {
                    ForEach(waiting.prefix(6)) { v in
                        Text("\(v.ticket ?? 0)").font(.largeTitle.weight(.heavy)).foregroundStyle(Palette.navy).frame(width: 82, height: 82).background(.white, in: RoundedRectangle(cornerRadius: 18))
                    }
                }
                if waiting.isEmpty { Text("ماكو أحد ينتظر").foregroundStyle(.white.opacity(0.7)) }
                Text("الأسماء ما تظهر هنا حفاظاً على خصوصية المرضى").font(.footnote).foregroundStyle(.white.opacity(0.6))
            }
            .padding()
        }
        .animation(.snappy, value: serving?.ticket)
        .task { while !Task.isCancelled { if let r: Visits = try? await app.api.get("/api/doctor/visits") { visits = r.visits }; try? await Task.sleep(nanoseconds: 5_000_000_000) } }
        .navigationTitle("شاشة الانتظار")
        .navigationBarTitleDisplayMode(.inline)
        // White back button and title on the dark screen (navy on navy could not be seen).
        .toolbarBackground(Palette.navy, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .tint(.white)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

// MARK: - Ledger

let incomeCats = [("visit", "كشفية"), ("procedure", "إجراء / فحص"), ("other_income", "وارد ثاني")]
let expenseCats = [("rent", "إيجار"), ("salaries", "رواتب"), ("supplies", "مستلزمات وأدوية"), ("utilities", "كهرباء وماء وإنترنت"), ("maintenance", "صيانة"), ("other_expense", "مصروف ثاني")]

struct LedgerView: View {
    @Environment(AppState.self) private var app
    @State private var tab = 0
    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            VStack(spacing: 0) {
                if app.account?.can("reports") == true {
                    Picker("", selection: $tab) { Text("اليوم").tag(0); Text("التقارير").tag(1) }.pickerStyle(.segmented).padding(.horizontal, 18).padding(.top, 8)
                }
                if tab == 0 { DayLedgerView() } else { ReportsView() }
            }
        }
        .navigationTitle("الحسابات")
    }
}

struct DayLedgerView: View {
    @Environment(AppState.self) private var app
    @State private var day = Fmt.today
    @State private var l: DayLedger?
    @State private var error = ""
    @State private var msg = ""
    @State private var adding: String?         // income | expense
    @State private var voidOf: LedgerEntry?
    @State private var voidReason = ""
    @State private var closing = false
    @State private var forceAsk: String?

    var body: some View {
        ReadableScroll {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button { day = Fmt.addDays(day, -1) } label: { Image(systemName: "chevron.right") }
                    Spacer()
                    Text(Fmt.longDate(day)).font(.headline)
                    Spacer()
                    Button { day = Fmt.addDays(day, 1) } label: { Image(systemName: "chevron.left") }.disabled(day >= Fmt.today)
                }
                .surface(radius: 16)
                if !error.isEmpty { Notice(text: error, tone: .bad) }
                if !msg.isEmpty { Notice(text: msg, tone: .ok) }
                if let l {
                    // Three across when they fit; they wrap on small phones or with big text.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                        total("الوارد", l.totals.income, Palette.green)
                        total("المصروف", l.totals.expenses, Palette.red)
                        total("الصافي", l.totals.net, Palette.navy)
                    }
                    if let c = l.closed {
                        Notice(text: "اليوم مسكّر \(Fmt.stamp(c.closedAt)). ما ينضاف عليه شي؛ أي تصحيح ينسجل بيوم مفتوح ويا ملاحظة.", tone: .ok)
                    } else {
                        if !l.unpaidVisits.isEmpty {
                            SectionTitle(text: "زيارات خلصت بدون كشفية (\(l.unpaidVisits.count))")
                            ForEach(l.unpaidVisits) { u in
                                HStack {
                                    Text("رقم \(u.ticket ?? 0) · \(u.patientName)").font(.subheadline.weight(.bold))
                                    Spacer()
                                    Button(Fmt.money(l.defaultFee)) { Task { await post(["kind": "income", "category": "visit", "amount": l.defaultFee, "visitId": u.visitId]) } }.buttonStyle(.borderedProminent).tint(Palette.green)
                                    Button("مجاناً") { Task { await post(["kind": "income", "category": "visit", "amount": 0, "visitId": u.visitId, "note": "مجاناً"]) } }.buttonStyle(.bordered)
                                }
                                .surface(radius: 16)
                            }
                        }
                        HStack(spacing: 8) {
                            ActionButton(title: "+ وارد", color: Palette.green, small: true) { adding = "income" }
                            ActionButton(title: "+ مصروف", color: Palette.red, outline: true, small: true) { adding = "expense" }
                        }
                    }
                    SectionTitle(text: "المبالغ (\(l.entries.count))")
                    if l.entries.isEmpty { Text("ماكو مبالغ مسجّلة بهاليوم.").foregroundStyle(Palette.body).surface() }
                    ForEach(l.entries) { e in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.label + (e.patientName.map { " · " + $0 } ?? "")).font(.subheadline.weight(.bold)).strikethrough(e.voided)
                                if !e.note.isEmpty { Text(e.note).font(.caption).foregroundStyle(Palette.body) }
                                Text([Fmt.stamp(e.at), e.by].compactMap { $0 }.joined(separator: " · ")).font(.caption2).foregroundStyle(Palette.faint)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text((e.kind == "expense" ? "− " : "+ ") + Fmt.money(abs(e.amount))).font(.subheadline.weight(.heavy))
                                    .foregroundStyle(e.amount < 0 ? Palette.body : e.kind == "expense" ? Palette.red : Palette.green)
                                if e.voids == nil && !e.voided && l.closed == nil { Button("إلغاء") { voidReason = ""; voidOf = e }.font(.caption.weight(.bold)).tint(Palette.red) }
                                if e.voided { Text("ملغى").font(.caption2.weight(.bold)).foregroundStyle(Palette.red) }
                            }
                        }
                        .surface(radius: 16)
                    }
                    if l.closed == nil && app.account?.can("ledger_close") == true && day <= Fmt.today {
                        ActionButton(title: "سكّر اليوم", color: Palette.navy) { closing = true }
                        Text("بعد التسكير ما يتغير أي مبلغ بهاليوم.").font(.footnote).foregroundStyle(Palette.body)
                    }
                    Text("هالحسابات للتسجيل بس. التطبيق ما يستلم ولا يدفع أي فلوس.").font(.footnote).foregroundStyle(Palette.body)
                } else { ProgressView().frame(maxWidth: .infinity, minHeight: 160) }
            }
            .padding(18)
        }
        .refreshable { await load() }
        .task(id: day) { await load() }
        .sheet(item: Binding(get: { adding.map { KindTarget(kind: $0) } }, set: { if $0 == nil { adding = nil } })) { t in
            LedgerEntrySheet(kind: t.kind, defaultFee: l?.defaultFee ?? 0) { b in await post(b) }
        }
        .alert("إلغاء المبلغ", isPresented: Binding(get: { voidOf != nil }, set: { if !$0 { voidOf = nil } })) {
            TextField("سبب الإلغاء", text: $voidReason)
            Button("ألغِ المبلغ", role: .destructive) { if let e = voidOf { Task { await act("/api/clinic/ledger/\(API.enc(e.id))/void", ["reason": voidReason]) } } }
            Button("رجوع", role: .cancel) {}
        } message: { Text("المبلغ ما ينمسح؛ ينضاف قيد يلغيه ويبقى الاثنين بالسجل.") }
        .confirmationDialog("تسكّر \(Fmt.longDate(day))؟ بعدها ما يتغير.", isPresented: $closing, titleVisibility: .visible) {
            Button("سكّر اليوم") { Task { await close(force: false) } }
        }
        .confirmationDialog(forceAsk ?? "", isPresented: Binding(get: { forceAsk != nil }, set: { if !$0 { forceAsk = nil } }), titleVisibility: .visible) {
            Button("سكّر اليوم رغم ذلك", role: .destructive) { Task { await close(force: true) } }
            Button("رجوع", role: .cancel) {}
        }
    }

    private func total(_ t: String, _ n: Int, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t).font(.caption.weight(.bold)).foregroundStyle(Palette.body); Text(Fmt.money(n)).font(.subheadline.weight(.heavy)).foregroundStyle(c).minimumScaleFactor(0.6).lineLimit(1) }
            .surface(radius: 16, padding: 10)
    }
    private func load() async {
        do { l = try await app.api.get("/api/clinic/ledger" + API.q(["day": day])); error = "" }
        catch { self.error = error.localizedDescription; app.handle(error) }
    }
    private func post(_ b: [String: Any]) async {
        var b = b; b["day"] = day
        await act("/api/clinic/ledger", b)
    }
    private func close(force: Bool) async {
        do { l = try await app.api.post("/api/clinic/ledger/close", ["day": day, "force": force]); error = ""; msg = "انسكّر اليوم" }
        catch let e as APIError where e.code == "patients_waiting" { forceAsk = e.message }
        catch { self.error = error.localizedDescription }
    }
    private func act(_ path: String, _ b: [String: Any]) async {
        do { l = try await app.api.post(path, b); error = ""; msg = "" } catch { self.error = error.localizedDescription }
    }
}

struct KindTarget: Identifiable { let kind: String; var id: String { kind } }

struct LedgerEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    let kind: String
    let defaultFee: Int
    let save: ([String: Any]) async -> Void
    @State private var category = ""
    @State private var amount = ""
    @State private var note = ""
    var cats: [(String, String)] { kind == "income" ? incomeCats : expenseCats }
    var body: some View {
        NavigationStack {
            ReadableForm {
                Section("النوع") { Picker("النوع", selection: $category) { ForEach(cats, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.inline).labelsHidden() }
                Section("المبلغ بالدينار") { TextField("مثلاً 25000", text: $amount).keyboardType(.numberPad).environment(\.layoutDirection, .leftToRight) }
                Section("ملاحظة (اختياري)") { TextField("ملاحظة", text: $note) }
            }
            .navigationTitle(kind == "income" ? "وارد جديد" : "مصروف جديد")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("احفظ") { Task { await save(["kind": kind, "category": category, "amount": Int(amount.filter(\.isNumber)) ?? 0, "note": note]); dismiss() } }
                        .disabled(category.isEmpty || Int(amount.filter(\.isNumber)) == nil)
                }
            }
            .onAppear { category = cats[0].0; if kind == "income" && defaultFee > 0 { amount = "\(defaultFee)" } }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

struct ReportsView: View {
    @Environment(AppState.self) private var app
    @State private var range = 7
    @State private var r: Report?
    @State private var error = ""
    var body: some View {
        ReadableScroll {
            VStack(alignment: .leading, spacing: 12) {
                Picker("", selection: $range) { Text("7 أيام").tag(7); Text("30 يوم").tag(30); Text("90 يوم").tag(90) }.pickerStyle(.segmented)
                if !error.isEmpty { Notice(text: error, tone: .bad) }
                if let r {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        stat("الوارد", Fmt.money(r.totals.income)); stat("المصروف", Fmt.money(r.totals.expenses))
                        stat("الصافي", Fmt.money(r.totals.net)); stat("الزيارات", "\(r.totals.visits)")
                        stat("معدّل الزيارة", Fmt.money(r.totals.avgPerVisit))
                    }
                    if !r.openDays.isEmpty { Notice(text: "أيام ماضية بعدها مو مسكّرة: \(r.openDays.map(Fmt.longDate).joined(separator: "، "))") }
                    if !r.categories.isEmpty {
                        SectionTitle(text: "حسب النوع")
                        ForEach(r.categories) { c in HStack { Text(c.label); Spacer(); Text(Fmt.money(c.total)).fontWeight(.heavy).foregroundStyle(c.kind == "expense" ? Palette.red : Palette.green) }.surface(radius: 14, padding: 10) }
                    }
                    SectionTitle(text: "حسب اليوم")
                    ForEach(r.rows.reversed()) { row in
                        HStack { Text(Fmt.longDate(row.day)).font(.subheadline.weight(.bold)); if !row.closed { Pill(text: "مفتوح", bg: Palette.amberLight, fg: Palette.amber) }; Spacer(); Text(Fmt.money(row.net)).fontWeight(.heavy) }
                            .surface(radius: 14, padding: 10)
                    }
                } else { ProgressView().frame(maxWidth: .infinity, minHeight: 160) }
            }
            .padding(18)
        }
        .task(id: range) {
            do { r = try await app.api.get("/api/clinic/reports" + API.q(["from": Fmt.addDays(Fmt.today, -(range - 1)), "to": Fmt.today])); error = "" }
            catch { self.error = error.localizedDescription }
        }
    }
    private func stat(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t).font(.caption.weight(.bold)).foregroundStyle(Palette.body); Text(v).font(.headline.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.6) }.surface(radius: 16, padding: 10)
    }
}

// MARK: - Hours

struct HoursView: View {
    @Environment(AppState.self) private var app
    @State private var s: Schedule?
    @State private var from = Date()
    @State private var to = Date()
    @State private var error = ""
    @State private var msg = ""
    @State private var leaveDay = Date()
    @State private var leaveReason = ""

    var body: some View {
        ReadableForm {
            if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            if !msg.isEmpty { Section { Text(msg).foregroundStyle(Palette.green) } }
            if s != nil {
                let sb = Binding(get: { s! }, set: { s = $0 })
                Section("أيام الدوام") {
                    ForEach(0..<7, id: \.self) { i in
                        Toggle(Fmt.dayName(i), isOn: Binding(get: { Array(sb.wrappedValue.workDays)[safe: i] == "1" }, set: { on in
                            var c = Array(sb.wrappedValue.workDays.padding(toLength: 7, withPad: "0", startingAt: 0)); c[i] = on ? "1" : "0"; s?.workDays = String(c)
                        }))
                    }
                }
                Section("الوقت") {
                    DatePicker("من", selection: $from, displayedComponents: .hourAndMinute)
                    DatePicker("لحد", selection: $to, displayedComponents: .hourAndMinute)
                    Stepper("مدة الموعد: \(sb.wrappedValue.slotMin) دقيقة", value: sb.slotMin, in: 5...120, step: 5)
                }
                Section(footer: Text("لما توقف الحجز، المرضى ما يكدرون يحجزون من التطبيق. المواعيد المؤكدة تبقى.")) {
                    Toggle("إيقاف الحجز مؤقتاً", isOn: sb.paused)
                }
                Section { Button("احفظ الأوقات") { Task { await save() } } }
                Section("الإجازات") {
                    DatePicker("اليوم", selection: $leaveDay, in: Date()..., displayedComponents: .date)
                    TextField("السبب (مثلاً سفر)", text: $leaveReason)
                    Button("سكّر هاليوم للحجز") { Task { await closed(Fmt.iso(leaveDay), open: false) } }
                    ForEach(sb.wrappedValue.closed) { c in
                        HStack { Text(Fmt.longDate(c.day)); if !c.reason.isEmpty { Text("· \(c.reason)").foregroundStyle(Palette.body) }; Spacer(); Button("افتحه") { Task { await closed(c.day, open: true) } }.buttonStyle(.borderless) }
                    }
                }
            } else { ProgressView() }
        }
        .navigationTitle("أوقات الدوام")
        .task { await load() }
    }

    private func set(_ sched: Schedule) {
        s = sched
        from = Fmt.cal.date(bySettingHour: sched.fromMin / 60, minute: sched.fromMin % 60, second: 0, of: Date()) ?? Date()
        to = Fmt.cal.date(bySettingHour: sched.toMin / 60 % 24, minute: sched.toMin % 60, second: 0, of: Date()) ?? Date()
    }
    private func mins(_ d: Date) -> Int { let c = Fmt.cal.dateComponents([.hour, .minute], from: d); return (c.hour ?? 0) * 60 + (c.minute ?? 0) }
    private func load() async {
        do { set(try await app.api.get("/api/doctor/schedule")) } catch { self.error = error.localizedDescription; app.handle(error) }
    }
    private func save() async {
        guard let s else { return }
        do {
            let r: Schedule = try await app.api.call("PUT", "/api/doctor/schedule", ["workDays": s.workDays, "fromMin": mins(from), "toMin": mins(to), "slotMin": s.slotMin, "breaks": s.breaks, "paused": s.paused])
            set(r); msg = "انحفظت الأوقات"; error = ""
        } catch { self.error = error.localizedDescription }
    }
    private func closed(_ day: String, open: Bool) async {
        let b: [String: Any] = open ? ["day": day, "open": true] : ["day": day, "reason": leaveReason]
        do { let r: Schedule = try await app.api.post("/api/doctor/closed-days", b); set(r); leaveReason = ""; error = "" }
        catch { self.error = error.localizedDescription }
    }
}

extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

// MARK: - Staff

let staffPerms = [("queue", "الدور والزيارات"), ("appointments", "المواعيد"), ("patients", "سجل المرضى"), ("ledger", "تسجيل الحسابات"), ("ledger_close", "تسكير اليوم"), ("reports", "التقارير"), ("schedule", "أوقات الدوام")]

struct StaffView: View {
    @Environment(AppState.self) private var app
    @State private var list: [StaffMember] = []
    @State private var name = ""
    @State private var phone = ""
    @State private var title = "reception"
    @State private var error = ""
    @State private var msg = ""
    var body: some View {
        ReadableForm {
            Section(footer: Text("الموظف يدخل برقمه ورمز يوصله. يشوف الدور والمواعيد والحسابات حسب الصلاحيات اللي تنطيه، وما يشوف السجل الطبي أبداً.")) {
                TextField("اسم الموظف", text: $name)
                TextField("رقم الموبايل", text: $phone).keyboardType(.phonePad).environment(\.layoutDirection, .leftToRight)
                Picker("الوظيفة", selection: $title) { Text("استقبال").tag("reception"); Text("مدير العيادة").tag("manager") }.pickerStyle(.segmented)
                Button("أضف الموظف") { Task { await add() } }.disabled(name.count < 3 || phone.count < 10)
            }
            if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            if !msg.isEmpty { Section { Text(msg).foregroundStyle(Palette.green) } }
            ForEach(list) { m in
                Section("\(m.fullName) · \(m.title == "manager" ? "مدير العيادة" : "استقبال")") {
                    Text(Fmt.phone(m.phone)).environment(\.layoutDirection, .leftToRight)
                    ForEach(staffPerms, id: \.0) { p in
                        Toggle(p.1, isOn: Binding(get: { m.perms.contains(p.0) }, set: { on in
                            let perms = on ? m.perms + [p.0] : m.perms.filter { $0 != p.0 }
                            Task { await update(m, ["perms": perms]) }
                        }))
                    }
                    if m.status == "active" { Button("أوقف الحساب", role: .destructive) { Task { await update(m, ["status": "suspended"]) } } }
                    else { Button("رجّع الحساب") { Task { await update(m, ["status": "active"]) } } }
                    Button("شيل الموظف", role: .destructive) { Task { await update(m, ["status": "removed"]) } }
                }
            }
        }
        .navigationTitle("موظفين العيادة")
        .task { await load() }
    }
    private func load() async { if let r: StaffList = try? await app.api.get("/api/clinic/staff") { list = r.staff } }
    private func add() async {
        do { let _: OK = try await app.api.post("/api/clinic/staff", ["fullName": name, "phone": phone, "title": title]); msg = "انضاف \(name). يكدر يدخل برقمه هسه"; name = ""; phone = ""; error = ""; await load() }
        catch { self.error = error.localizedDescription }
    }
    private func update(_ m: StaffMember, _ b: [String: Any]) async {
        do { let _: OK = try await app.api.post("/api/clinic/staff/\(API.enc(m.id))", b); error = ""; await load() } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Branches

struct BranchesView: View {
    @Environment(AppState.self) private var app
    @State private var list: [Branch] = []
    @State private var name = ""
    @State private var city = ""
    @State private var area = ""
    @State private var address = ""
    @State private var error = ""
    var body: some View {
        ReadableForm {
            Section("فرع جديد") {
                TextField("اسم الفرع", text: $name)
                TextField("المدينة", text: $city)
                TextField("المنطقة", text: $area)
                TextField("العنوان", text: $address)
                Button("أضف الفرع") { Task { await add() } }.disabled(name.count < 2)
            }
            if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            Section("الفروع") {
                ForEach(list) { b in
                    Toggle(isOn: Binding(get: { b.active ?? true }, set: { on in Task { await set(b, on) } })) {
                        VStack(alignment: .leading) { Text(b.name).font(.headline); Text([b.city, b.area, b.address].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption) }
                    }
                }
            }
        }
        .navigationTitle("الفروع")
        .task { await load() }
    }
    private func load() async { if let r: Branches = try? await app.api.get("/api/clinic/branches") { list = r.branches } }
    private func add() async {
        do { let _: OK = try await app.api.post("/api/clinic/branches", ["name": name, "city": city, "area": area, "address": address]); name = ""; area = ""; address = ""; error = ""; await load() }
        catch { self.error = error.localizedDescription }
    }
    private func set(_ b: Branch, _ on: Bool) async {
        do { let _: OK = try await app.api.post("/api/clinic/branches/\(API.enc(b.id))", ["active": on]); await load() } catch { self.error = error.localizedDescription }
    }
}

// MARK: - QR

struct QrView: View {
    @Environment(AppState.self) private var app
    @State private var info: QrInfo?
    @State private var error = ""
    var body: some View {
        ZStack {
            AppBackground(tint: Palette.navy)
            ReadableScroll {
                VStack(spacing: 14) {
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    if let info, let img = QR.image(info.url) {
                        Image(uiImage: img).interpolation(.none).resizable().scaledToFit().frame(width: 240, height: 240).padding(16).background(.white, in: RoundedRectangle(cornerRadius: 20))
                        Text(info.url).font(.footnote.monospaced()).environment(\.layoutDirection, .leftToRight).textSelection(.enabled)
                        Text("انمسح \(info.scans.total) مرة · هالأسبوع \(info.scans.week)").font(.subheadline.weight(.bold))
                        ShareLink(item: Image(uiImage: img), preview: SharePreview("رمز العيادة", image: Image(uiImage: img))) { Label("شارك الرمز أو اطبعه", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.borderedProminent).tint(Palette.navy)
                        Text("علّقه بالعيادة: المريض يمسحه بكاميرة موبايله ويفتح صفحة الحجز عندك مباشرة.").font(.footnote).foregroundStyle(Palette.body).multilineTextAlignment(.center)
                        if app.isTrial { Notice(text: "بالوضع التجريبي الرابط مثال بس وما يفتح صفحة حقيقية.") }
                    } else if error.isEmpty { ProgressView().frame(minHeight: 200) }
                }
                .padding(18)
            }
        }
        .navigationTitle("رمز QR للعيادة")
        .task { do { info = try await app.api.get("/api/clinic/qr") } catch { self.error = error.localizedDescription } }
    }
}

enum QR {
    static func image(_ text: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8); f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Verification documents

struct DocumentsView: View {
    @Environment(AppState.self) private var app
    @State private var docs: MyDocs?
    @State private var kind = "license"
    @State private var item: PhotosPickerItem?
    @State private var error = ""
    @State private var msg = ""
    let kinds = [("license", "إجازة ممارسة المهنة"), ("id_card", "الهوية"), ("degree", "الشهادة"), ("other", "وثيقة ثانية")]
    var body: some View {
        ReadableForm {
            Section(footer: Text("الوثائق تنحفظ على الخادم ويشوفها فريق الإدارة بس حتى يوثّقون حسابك. ما تظهر للمرضى.")) {
                Picker("نوع الوثيقة", selection: $kind) { ForEach(kinds, id: \.0) { Text($0.1).tag($0.0) } }
                PhotosPicker(selection: $item, matching: .images) { Label("اختار صورة الوثيقة", systemImage: "photo") }
            }
            if !error.isEmpty { Section { Text(error).foregroundStyle(Palette.red) } }
            if !msg.isEmpty { Section { Text(msg).foregroundStyle(Palette.green) } }
            Section("وثائقك") {
                ForEach(docs?.documents ?? []) { d in
                    VStack(alignment: .leading) {
                        HStack { Text(kinds.first { $0.0 == d.kind }?.1 ?? d.kind).font(.headline); Spacer(); Text(["pending": "قيد المراجعة", "accepted": "مقبولة", "rejected": "مرفوضة"][d.status] ?? d.status).font(.caption.weight(.bold)) }
                        if !d.note.isEmpty { Text(d.note).font(.caption).foregroundStyle(Palette.body) }
                        Text(Fmt.stamp(d.uploadedAt)).font(.caption2).foregroundStyle(Palette.faint)
                    }
                }
                if docs?.documents.isEmpty ?? true { Text("ما رفعت وثائق بعد.").foregroundStyle(Palette.body) }
            }
        }
        .navigationTitle("وثائق التوثيق")
        .task { docs = try? await app.api.get("/api/doctor/documents") }
        .onChange(of: item) { _, it in if let it { Task { await upload(it) } } }
    }
    private func upload(_ it: PhotosPickerItem) async {
        defer { item = nil }
        guard let data = try? await it.loadTransferable(type: Data.self), let url = ImageTools.jpegDataURL(data, maxSide: 1800) else { error = "ما گدرنا نجهّز الصورة"; return }
        do { docs = try await app.api.post("/api/doctor/documents", ["kind": kind, "image": url]); msg = "انرفعت الوثيقة، تنتظر مراجعة الإدارة"; error = "" }
        catch { self.error = error.localizedDescription }
    }
}
