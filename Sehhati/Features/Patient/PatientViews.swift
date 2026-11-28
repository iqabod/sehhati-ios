import SwiftUI

struct PatientTabs: View {
    var body: some View {
        TabView {
            NavigationStack { DoctorsView() }.tabItem { Label(L("الدكاترة"), systemImage: "stethoscope") }
            NavigationStack { MyAppointmentsView() }.tabItem { Label(L("مواعيدي"), systemImage: "calendar") }
            NavigationStack { AccountTab() }.tabItem { Label(L("حسابي"), systemImage: "person.crop.circle") }
        }
    }
}

// MARK: - Doctors

struct DoctorsView: View {
    @Environment(AppState.self) private var app
    @State private var q = ""
    @State private var spec = "الكل"
    @State private var area = "الكل"
    @State private var list: DoctorList?
    @State private var error = ""
    @State private var turns: [Turn] = []

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    ForEach(turns) { TurnCard(turn: $0) }
                    TextField(L("اسم الدكتور أو الاختصاص"), text: $q)
                        .padding(.horizontal, 14).frame(minHeight: 50).surface(radius: 16, padding: 0)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["الكل"] + (list?.specialties ?? []), id: \.self) { s in Chip(text: L(s), on: s == spec) { spec = s } }
                        }
                    }
                    if !(list?.areas ?? []).isEmpty || area != "الكل" {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Image(systemName: "mappin.and.ellipse").foregroundStyle(Palette.body)
                                ForEach(["الكل"] + (list?.areas ?? []), id: \.self) { a in Chip(text: a == "الكل" ? L("كل المناطق") : a, on: a == area, color: Palette.navy) { area = a } }
                            }
                        }
                    }
                    SectionTitle(text: L("الأطباء المتاحين"), trailing: list.map { L("{n} دكتور", ["n": $0.doctors.count]) })
                    if app.isTrial { Notice(text: L("الأطباء المعروضين بيانات تجريبية، مو أطباء حقيقيين.")) }
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    if let list {
                        if list.doctors.isEmpty { EmptyStateView(title: L("ماكو أطباء بهالبحث"), icon: "magnifyingglass") }
                        ForEach(list.doctors) { d in
                            NavigationLink(value: d) { DoctorRow(doctor: d) }.buttonStyle(.plain)
                        }
                    } else { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
                }
                .padding(18)
            }
            .refreshable { await load() }
        }
        .navigationDestination(for: Doctor.self) { DoctorDetailView(doctorId: $0.id) }
        .task(id: "\(q)|\(spec)|\(area)") {
            try? await Task.sleep(nanoseconds: q.isEmpty ? 0 : 300_000_000)
            await load()
        }
        .task { await pollTurns() }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(spacing: 12) {
            if let a = app.account { Initial(name: a.fullName, size: 46) }
            else { Image(systemName: "heart.text.square.fill").font(.system(size: 26)).foregroundStyle(.white).frame(width: 46, height: 46).background(Palette.teal, in: RoundedRectangle(cornerRadius: 14)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(app.account.map { L("هلا، {name}", ["name": $0.fullName.split(separator: " ").first.map(String.init) ?? ""]) } ?? L("هلا بيك")).font(.title2.weight(.heavy)).foregroundStyle(Palette.ink)
                Text(L("اختار دكتور واحجز موعدك بخطوتين")).font(.subheadline).foregroundStyle(Palette.body)
            }
            Spacer()
            if app.account != nil { NavigationLink { NotificationsView() } label: {
                Image(systemName: "bell.fill").font(.title3).foregroundStyle(Palette.tealDark).frame(width: 44, height: 44).surface(radius: 14, padding: 0)
            }
            .accessibilityLabel(L("الإشعارات")) }
        }
    }

    private func load() async {
        do { list = try await app.api.get("/api/doctors" + API.q(["q": q, "specialty": spec == "الكل" ? "" : spec, "area": area == "الكل" ? "" : area])); error = "" }
        catch { self.error = error.localizedDescription; app.handle(error) }
    }

    /// The patient's turn at a clinic today, refreshed every 10 seconds while this screen is open.
    private func pollTurns() async {
        while !Task.isCancelled {
            if app.account == nil { turns = [] }
            else if let t: Turns = try? await app.api.get("/api/queue/mine") { turns = t.turns }
            try? await Task.sleep(nanoseconds: 10_000_000_000)
        }
    }
}

struct DoctorRow: View {
    let doctor: Doctor
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DoctorAvatar(name: doctor.name, photoUrl: doctor.photoUrl, gender: doctor.gender, size: 60)
            VStack(alignment: .leading, spacing: 4) {
                Text(doctor.name).font(.headline).foregroundStyle(Palette.ink)
                Text([L(doctor.specialty), doctor.yearsExperience.map { L("{n} سنة خبرة", ["n": $0]) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline.weight(.bold)).foregroundStyle(Palette.tealDark)
                if let bio = doctor.bio, !bio.isEmpty { Text(L(bio)).font(.footnote).foregroundStyle(Palette.body).lineLimit(2) }
                if let area = doctor.area, !area.isEmpty { Label(area, systemImage: "mappin").font(.caption.weight(.semibold)).foregroundStyle(Palette.body) }
                HStack {
                    Label(Fmt.hours(days: doctor.hours.days, from: doctor.hours.fromMin, to: doctor.hours.toMin), systemImage: "clock").font(.caption).foregroundStyle(Palette.body).lineLimit(1)
                    Spacer()
                    Text(Fmt.money(doctor.feeIqd)).font(.subheadline.weight(.heavy)).foregroundStyle(Palette.ink)
                }
            }
        }
        .surface()
    }
}

// MARK: - Doctor page and booking

/// Free times are worked out here from the doctor's hours and what the server says is taken or closed.
/// The server checks everything again when booking.
struct DoctorDetailView: View {
    @Environment(AppState.self) private var app
    let doctorId: String
    var changing: Appointment? = nil
    @State private var doctor: Doctor?
    @State private var slots: Slots?
    @State private var day = Fmt.today
    @State private var picked: Int?
    @State private var reason = ""
    @State private var branch: String?
    @State private var error = ""
    @State private var done: String?
    @State private var busy = false
    @State private var askPhone = false
    @Environment(\.dismiss) private var dismiss

    var days: [String] { (0..<14).map { Fmt.addDays(Fmt.today, $0) } }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                if let d = doctor {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top, spacing: 12) {
                            DoctorAvatar(name: d.name, photoUrl: d.photoUrl, gender: d.gender, size: 84)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(d.name).font(.title2.weight(.heavy)).foregroundStyle(Palette.ink)
                                Text(L(d.specialty)).font(.headline).foregroundStyle(Palette.tealDark)
                                if let q = d.qualification, d.verified == true { Text(q).font(.subheadline).foregroundStyle(Palette.body) }
                            }
                        }
                        .surface()
                        VStack(alignment: .leading, spacing: 8) {
                            Label(Fmt.hours(days: d.hours.days, from: d.hours.fromMin, to: d.hours.toMin), systemImage: "clock")
                            Label(L("سعر الكشف {price} · الدفع بالعيادة", ["price": Fmt.money(d.feeIqd)]), systemImage: "banknote")
                            ForEach(d.branches ?? []) { b in Label([b.name, b.area, b.address].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "), systemImage: "mappin.and.ellipse") }
                        }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.body).surface()
                        if let changing { Notice(text: L("موعدك الحالي {when}. اختار الوقت الجديد.", ["when": Fmt.dateAt(changing.day, changing.startMin)]), tone: .ok) }
                        SectionTitle(text: L("١. اختار اليوم"))
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) { ForEach(days, id: \.self) { dayChip($0, d) } }
                        }
                        SectionTitle(text: L("٢. اختار الوقت"))
                        slotGrid(d)
                        if (d.branches?.count ?? 0) > 1 && changing == nil {
                            SectionTitle(text: L("أي فرع؟"))
                            Picker(L("الفرع"), selection: $branch) { ForEach(d.branches ?? []) { Text($0.name).tag(Optional($0.id)) } }.pickerStyle(.inline)
                        }
                        if changing == nil && !app.settings.easy { LabeledField(label: L("سبب الزيارة (اختياري)"), text: $reason, placeholder: L("مثلاً: ألم بالمعدة من أسبوع"), multiline: true) }
                        if !error.isEmpty { Notice(text: error, tone: .bad) }
                        if let picked {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(Fmt.dateAt(day, picked)).font(.headline)
                                Text(L("سعر الكشف {price} · الدفع بالعيادة", ["price": Fmt.money(d.feeIqd)])).font(.subheadline).foregroundStyle(Palette.body)
                                ActionButton(title: changing == nil ? L("أكّد الحجز") : L("أكّد تغيير الموعد"), busy: busy) {
                                    // Guests confirm with their phone number first; the booking is made right after the code.
                                    if app.account == nil { askPhone = true } else { Task { await book(d, picked) } }
                                }
                                if app.account == nil { Text(L("بعد ما تضغط، نطلب رقم موبايلك ونرسلك رمز حتى نثبت الحجز.")).font(.footnote).foregroundStyle(Palette.body) }
                            }
                            .surface(tint: Palette.teal)
                        }
                    }
                    .padding(18)
                } else if !error.isEmpty { Notice(text: error, tone: .bad).padding() }
                else { ProgressView().frame(maxWidth: .infinity, minHeight: 200) }
            }
        }
        .navigationTitle(L("حجز موعد"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(isPresented: $askPhone) {
            NavigationStack {
                LoginView(reason: L("حتى نثبت حجزك ويوصلك تأكيد الدكتور، اكتب رقم موبايلك.")) {
                    askPhone = false
                    if let d = doctor, let m = picked {
                        Task {
                            try? await Task.sleep(nanoseconds: 400_000_000)
                            if app.account?.isPatient == true { await book(d, m) }
                            else { error = L("هالرقم مسجّل كحساب عيادة أو إدارة. الحجز يكون من حساب مريض.") }
                        }
                    }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("إغلاق")) { askPhone = false } } }
            }
        }
        .alert(done ?? "", isPresented: Binding(get: { done != nil }, set: { if !$0 { done = nil; dismiss() } })) { Button(L("تم")) {} }
    }

    private func free(_ d: Doctor, _ iso: String) -> [Int] {
        let wd = Fmt.weekday(iso)
        guard d.hours.days.indices.contains(wd), d.hours.days[wd], slots?.closed?[iso] == nil, slots?.paused != true else { return [] }
        let taken = Set(slots?.taken[iso] ?? [])
        let nowMin = iso == Fmt.today ? (slots?.now?.min ?? Fmt.nowMin()) : -1
        let breaks = d.hours.breaks ?? []
        return stride(from: d.hours.fromMin, to: d.hours.toMin, by: max(d.hours.slotMin, 5)).filter { m in
            m > nowMin && !taken.contains(m) && !breaks.contains { $0.count == 2 && m >= $0[0] && m < $0[1] }
        }
    }

    private func dayChip(_ iso: String, _ d: Doctor) -> some View {
        let n = free(d, iso).count
        let on = iso == day
        return Button { day = iso; picked = nil } label: {
            VStack(spacing: 2) {
                Text(Fmt.relativeDay(iso)).font(.caption.weight(.bold))
                Text(Fmt.longDate(iso).split(separator: " ").dropFirst().prefix(1).joined()).font(.title3.weight(.heavy))
                Text(n > 0 ? L("{n} فارغ", ["n": n]) : L("ماكو")).font(.caption2.weight(.bold)).foregroundStyle(on ? .white : (n > 0 ? Palette.green : Palette.faint))
            }
            .foregroundStyle(on ? .white : Palette.ink)
            .frame(width: 74, height: 82)
            .background(on ? Palette.teal : Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Fmt.longDate(iso)), \(n)")
    }

    @ViewBuilder private func slotGrid(_ d: Doctor) -> some View {
        let list = free(d, day)
        if let reason = slots?.closed?[day] { Notice(text: L(reason)) }
        else if list.isEmpty { Notice(text: L("ماكو مواعيد فارغة بهاليوم. اختار يوم ثاني.")) }
        else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 8)], spacing: 8) {
                ForEach(list, id: \.self) { m in
                    Button { picked = m } label: {
                        Text(Fmt.time(m)).font(.subheadline.weight(.heavy)).frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(picked == m ? .white : Palette.ink)
                            .background(picked == m ? Palette.teal : Palette.card, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private func load() async {
        do {
            let one: DoctorOne = try await app.api.get("/api/doctors/\(API.enc(doctorId))")
            doctor = one.doctor
            branch = one.doctor.branches?.first?.id
            slots = try await app.api.get("/api/doctors/\(API.enc(doctorId))/slots" + API.q(["from": Fmt.today, "to": Fmt.addDays(Fmt.today, 13)]))
            if let first = days.first(where: { !free(one.doctor, $0).isEmpty }) { day = first }
        } catch { self.error = error.localizedDescription; app.handle(error) }
    }

    private func book(_ d: Doctor, _ m: Int) async {
        busy = true; error = ""; defer { busy = false }
        do {
            if let c = changing {
                let _: OK = try await app.api.post("/api/appointments/\(API.enc(c.id))/reschedule", ["day": day, "startMin": m])
                done = L("انرسل طلب تغيير الموعد")
            } else {
                var body: [String: Any] = ["doctorId": d.id, "day": day, "startMin": m, "reason": reason]
                if (d.branches?.count ?? 0) > 1, let branch { body["clinicId"] = branch }
                let _: AppointmentOne = try await app.api.post("/api/appointments", body)
                done = L("طلبك عند {doctor}، {when}. العيادة راح تأكده، ويوصلك إشعار أول ما يتأكد.", ["doctor": d.name, "when": Fmt.dateAt(day, m)])
            }
        } catch {
            self.error = error.localizedDescription
            slots = try? await app.api.get("/api/doctors/\(API.enc(doctorId))/slots" + API.q(["from": Fmt.today, "to": Fmt.addDays(Fmt.today, 13)]))
        }
    }
}

// MARK: - Turn at the clinic

struct TurnCard: View {
    let turn: Turn
    var body: some View {
        let inside = turn.status == "in_consultation"
        VStack(alignment: .leading, spacing: 8) {
            Text(L("دورك بالعيادة") + " · " + turn.doctorName).font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.85))
            if inside {
                Text(L("تفضل، دورك هسه")).font(.title.weight(.black)).foregroundStyle(.white)
            } else {
                HStack(spacing: 14) {
                    VStack { Text(L("رقمك")).font(.caption.weight(.bold)); Text("\(turn.ticket)").font(.system(size: 40, weight: .black)) }
                        .foregroundStyle(Palette.navy).frame(width: 86, height: 86).background(.white, in: RoundedRectangle(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(turn.ahead == 0 ? L("انت التالي") : L("قبلك {n} مرضى", ["n": turn.ahead])).font(.title2.weight(.black))
                        Text(turn.nowServing.map { L("الرقم اللي داخل هسه: {n}", ["n": $0]) } ?? L("الدكتور بعده ما نادى أحد")).font(.subheadline.weight(.bold))
                        if turn.waitMin > 0 { Text(L("الانتظار تقريباً {m} دقيقة", ["m": turn.waitMin])).font(.subheadline.weight(.bold)) }
                    }
                    .foregroundStyle(.white)
                }
            }
            Text(L("يتحدث كل 10 ثواني")).font(.caption).foregroundStyle(.white.opacity(0.75))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(inside ? Palette.green : Palette.navy, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - My appointments

struct MyAppointmentsView: View {
    @Environment(AppState.self) private var app
    @State private var list: [Appointment]?
    @State private var error = ""
    @State private var cancelOf: Appointment?

    @State private var showLogin = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if app.account == nil {
                        EmptyStateView(title: L("حجوزاتك تظهر هنا"), sub: L("سجّل دخول برقمك حتى تشوف حجوزاتك وحالتها."), icon: "calendar")
                        ActionButton(title: L("سجّل دخول برقمك")) { showLogin = true }
                    } else {
                    if !error.isEmpty { Notice(text: error, tone: .bad) }
                    if let list {
                        let up = list.filter { ["pending", "confirmed"].contains($0.status) && $0.day >= Fmt.today }
                        let past = list.filter { !up.map(\.id).contains($0.id) }
                        if list.isEmpty { EmptyStateView(title: L("ماعندك مواعيد بعد"), sub: L("اختار دكتور واحجز موعدك بخطوتين"), icon: "calendar") }
                        if !up.isEmpty { SectionTitle(text: L("القادمة ({n})", ["n": up.count])) }
                        ForEach(up) { row($0, active: true) }
                        if !past.isEmpty { SectionTitle(text: L("السابقة والملغية ({n})", ["n": past.count])) }
                        ForEach(past) { row($0, active: false) }
                        Notice(text: L("يوصلك إشعار لما العيادة تأكد موعدك أو تغيّره."), tone: .ok)
                    } else { ProgressView().frame(maxWidth: .infinity, minHeight: 160) }
                    }
                }
                .padding(18)
            }
            .refreshable { await load() }
        }
        .navigationTitle(L("مواعيدي"))
        .task(id: app.account?.id) { if app.account != nil { await load() } }
        .navigationDestination(isPresented: $showLogin) { LoginView() }
        .confirmationDialog(L("متأكد تريد تلغي؟"), isPresented: Binding(get: { cancelOf != nil }, set: { if !$0 { cancelOf = nil } }), titleVisibility: .visible) {
            Button(L("نعم، ألغِ الموعد"), role: .destructive) { if let a = cancelOf { Task { await cancel(a) } } }
            Button(L("لا، خلّي الموعد"), role: .cancel) {}
        }
    }

    private func row(_ a: Appointment, active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(a.doctorName ?? "").font(.headline)
                Spacer()
                StatusPill(status: a.status)
            }
            Text(L(a.specialty ?? "")).font(.subheadline.weight(.bold)).foregroundStyle(Palette.tealDark)
            Label(Fmt.dateAt(a.day, a.startMin), systemImage: "calendar").font(.subheadline.weight(.semibold))
            if let b = a.branch { Label(b, systemImage: "mappin").font(.footnote) }
            if let m = a.movedFrom { Text(L("كان {when}", ["when": Fmt.dateAt(m.day, m.startMin)])).font(.footnote).foregroundStyle(Palette.body) }
            if active {
                HStack {
                    NavigationLink { DoctorDetailView(doctorId: a.doctorId, changing: a) } label: { Text(L("غيّر الوقت")).frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                    Button(role: .destructive) { cancelOf = a } label: { Text(a.status == "pending" ? L("إلغاء الطلب") : L("إلغاء الموعد")).frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                }
            }
        }
        .surface()
    }

    private func load() async {
        guard app.account != nil else { return }
        do { let r: Appointments = try await app.api.get("/api/appointments"); list = r.appointments; error = "" }
        catch { self.error = error.localizedDescription; app.handle(error) }
    }
    private func cancel(_ a: Appointment) async {
        do { let _: OK = try await app.api.post("/api/appointments/\(API.enc(a.id))/cancel"); await load() }
        catch { self.error = error.localizedDescription }
    }
}

struct StatusPill: View {
    let status: String
    var body: some View {
        let m: [String: (String, Color, Color)] = [
            "pending": (L("بانتظار موافقة الدكتور"), Palette.amberLight, Palette.amber), "confirmed": (L("مؤكد"), Palette.greenLight, Palette.green),
            "rejected": (L("الدكتور اعتذر"), Palette.redLight, Palette.red), "cancelled": (L("ملغي"), Palette.navyLight, Palette.body),
            "completed": (L("تمت الزيارة"), Palette.tealLight, Palette.tealDark), "no_show": (L("ما حضر"), Palette.redLight, Palette.red),
        ]
        let v = m[status] ?? (status, Palette.navyLight, Palette.body)
        return Pill(text: v.0, bg: v.1, fg: v.2)
    }
}

// MARK: - Notifications

struct NotificationsView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        ZStack {
            AppBackground()
            Loader(load: { () async throws -> Notes in try await app.api.get("/api/notifications") }) { notes, _ in
                ScrollView {
                    VStack(spacing: 10) {
                        if notes.notifications.isEmpty { EmptyStateView(title: L("ماكو إشعارات"), sub: L("تأكيد الحجز وأي تغيير بالموعد يوصلك هنا"), icon: "bell") }
                        ForEach(notes.notifications) { n in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack { Text(L(n.title)).font(.headline); Spacer(); if !n.read { Pill(text: L("جديد")) } }
                                Text(n.body).font(.subheadline).foregroundStyle(Palette.body)
                                Text(Fmt.stamp(n.at)).font(.caption).foregroundStyle(Palette.faint)
                            }
                            .surface()
                        }
                    }
                    .padding(18)
                }
            }
        }
        .navigationTitle(L("الإشعارات"))
        .onDisappear { Task { let _: OK? = try? await app.api.post("/api/notifications/read") } }
    }
}

// MARK: - Prescriptions

struct MyPrescriptionsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var error = ""
    var body: some View {
        ZStack {
            AppBackground()
            Loader(load: { () async throws -> Prescriptions in try await app.api.get("/api/my/prescriptions") }) { r, _ in
                ScrollView {
                    VStack(spacing: 12) {
                        if !error.isEmpty { Notice(text: error, tone: .bad) }
                        if r.prescriptions.isEmpty { EmptyStateView(title: L("ماكو وصفات بعد"), sub: L("لما الدكتور يكتبلك وصفة بالتطبيق تظهر هنا وتكدر تنزّلها PDF"), icon: "doc.text") }
                        ForEach(r.prescriptions) { rx in RxCard(rx: rx) { Task { await open(rx) } } }
                        Text(L("الوصفات هنا للاطلاع والطباعة. اسأل الصيدلي أو دكتورك إذا عندك أي سؤال عن الدواء.")).font(.footnote).foregroundStyle(Palette.body)
                    }
                    .padding(18)
                }
            }
        }
        .navigationTitle(L("وصفاتي"))
    }
    private func open(_ rx: Prescription) async {
        do {
            let l: LinkResult = try await app.api.post("/api/prescriptions/\(API.enc(rx.id))/link")
            if let u = app.api.absolute(l.url) { openURL(u) }
        } catch { self.error = error.localizedDescription }
    }
}

struct RxCard: View {
    let rx: Prescription
    var showDoctor = true
    let openPdf: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    if showDoctor { Text(rx.doctorName ?? "").font(.headline) }
                    Text(L("وصفة رقم {n}", ["n": rx.number]) + " · " + Fmt.stamp(rx.createdAt)).font(.footnote).foregroundStyle(Palette.body)
                }
                Spacer()
                if rx.status == "cancelled" { Pill(text: L("ملغاة"), bg: Palette.redLight, fg: Palette.red) }
            }
            if rx.status == "cancelled" { Notice(text: L("الدكتور ألغى هالوصفة ({reason}). لا تستخدمها.", ["reason": rx.cancelReason ?? ""]), tone: .bad) }
            if rx.kind == "typed" {
                ForEach(Array(rx.items.enumerated()), id: \.offset) { i, it in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(i + 1). \(it.name)  \(it.dose)").font(.headline).environment(\.layoutDirection, .leftToRight).frame(maxWidth: .infinity, alignment: isEn ? .leading : .trailing)
                        Text([it.frequency, it.duration.isEmpty ? "" : L("لمدة {d}", ["d": it.duration])].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline.weight(.semibold))
                        if !it.note.isEmpty { Text(it.note).font(.footnote).foregroundStyle(Palette.body) }
                    }
                }
                if !rx.notes.isEmpty { Text(L("تعليمات الدكتور") + ": " + rx.notes).font(.subheadline) }
            } else {
                Text(L("وصفة ورقية صوّرها الدكتور. افتح الـ PDF حتى تشوفها كاملة.")).font(.subheadline).foregroundStyle(Palette.body)
            }
            ActionButton(title: L("افتح PDF"), outline: true, small: true, action: openPdf)
        }
        .surface()
    }
}

// MARK: - Account

struct AccountTab: View {
    @Environment(AppState.self) private var app
    var body: some View { if app.account == nil { GuestAccountView() } else { AccountView() } }
}

struct AccountView: View {
    @Environment(AppState.self) private var app
    @State private var name = ""
    @State private var msg = ""
    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Initial(name: app.account?.fullName ?? "•", size: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(app.account?.fullName ?? "").font(.title3.weight(.heavy))
                            Text(Fmt.phone(app.account?.phone)).font(.subheadline.weight(.semibold)).environment(\.layoutDirection, .leftToRight)
                            Text(app.isTrial ? L("وضع تجريبي: الحساب على هالجهاز بس") : L("حسابك محفوظ بأمان على خادم صحتي")).font(.footnote).foregroundStyle(app.isTrial ? Palette.amber : Palette.green)
                        }
                    }
                    .surface()
                    VStack(alignment: .leading, spacing: 10) {
                        LabeledField(label: L("الاسم"), text: $name)
                        ActionButton(title: L("حفظ"), small: true, disabled: name.trimmingCharacters(in: .whitespaces).count < 3 || name == app.account?.fullName) { Task { await save() } }
                        if !msg.isEmpty { Notice(text: msg, tone: .ok) }
                    }
                    .surface()
                    NavigationLink { MyPrescriptionsView() } label: { row("doc.text.fill", L("وصفاتي الطبية")) }.buttonStyle(.plain)
                    NavigationLink { NotificationsView() } label: { row("bell.fill", L("الإشعارات")) }.buttonStyle(.plain)
                    NavigationLink { SettingsView() } label: { row("paintbrush.fill", L("طريقة العرض")) }.buttonStyle(.plain)
                    ActionButton(title: L("تسجيل خروج"), color: Palette.red, outline: true) { Task { await app.logout() } }
                }
                .padding(18)
            }
        }
        .navigationTitle(L("حسابي"))
        .onAppear { name = app.account?.fullName ?? "" }
    }
    private func row(_ icon: String, _ t: String) -> some View {
        HStack { Image(systemName: icon).foregroundStyle(Palette.tealDark).frame(width: 30); Text(t).font(.headline); Spacer(); Image(systemName: isEn ? "chevron.right" : "chevron.left").foregroundStyle(Palette.faint) }
            .surface(radius: 18)
    }
    private func save() async {
        struct R: Decodable { let user: Account }
        do { let r: R = try await app.api.call("PATCH", "/api/me", ["fullName": name]); app.account?.fullName = r.user.fullName; msg = L("انحفظ") }
        catch { msg = error.localizedDescription }
    }
}
