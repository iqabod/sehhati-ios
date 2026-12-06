import Foundation

/// Trial mode: a small copy of the Sehhati server that lives in memory on this phone, with sample data,
/// so every screen can be tried before a server is connected. It answers the same paths with the same
/// JSON shapes. Nothing leaves the phone; nothing is real. Code: 123456.
///
/// Trial numbers: 0770 000 0000 owner (admin) · 0770 123 4567 doctor · 0780 111 2222 receptionist ·
/// any other Iraqi number is a patient.
actor DemoBackend: Backend {
    typealias J = [String: Any]
    private var token: String?
    private var me: J?                       // the signed-in user
    private var users: [String: J] = [:]     // phone → user
    private var pendingPhone: String?
    private var doctors: [J] = []
    private var appts: [J] = []
    private var visits: [J] = []
    private var cpatients: [J] = []
    private var notes: [J] = []              // medical notes (latest version) + "versions"
    private var rx: [J] = []
    private var ledger: [J] = []
    private var prefs: [String: J] = [:]   // phone → settings (home shortcuts…)
    private var closures: [String: J] = [:]
    private var notifications: [String: [J]] = [:]
    private var staff: [J] = []
    private var docs: [J] = []
    private var crm: [String: [J]] = [:]
    private var audit: [J] = []
    private var roles: [J] = []
    private var seq = 1000
    private var schedule: J = ["workDays": "1111101", "fromMin": 1020, "toMin": 1260, "slotMin": 15, "breaks": [[Int]](), "dailyCap": NSNull(), "paused": false]
    private var closedDays: [J] = []
    private var photos: [String: Data] = [:]  // doctor id → JPEG set by the admin
    /// Which app this is (patient | clinic), like the real server's X-Sehhati-Platform.
    private let platform: String

    init(platform: String = "any") {
        self.platform = platform
        let now = Date().timeIntervalSince1970 * 1000
        func doc(_ id: String, _ name: String, _ g: String, _ spec: String, _ years: Int, _ fee: Int, _ bio: String, _ from: Int, _ to: Int, _ area: String) -> J {
            ["id": id, "name": name, "gender": g, "specialty": spec, "bio": bio, "yearsExperience": years, "qualification": NSNull(), "clinicAddress": "بغداد",
             "feeIqd": fee, "isDemo": true, "verified": false, "status": "active", "area": area, "photoUrl": NSNull(),
             "hours": ["days": [true, true, true, true, true, false, true], "fromMin": from, "toMin": to, "slotMin": 15, "breaks": [[Int]]()],
             "branches": [["id": "cl_\(id)", "name": "عيادة \(name.replacingOccurrences(of: "د. ", with: ""))", "city": "بغداد", "area": area, "address": "شارع رئيسي", "phone": NSNull(), "active": true]]]
        }
        doctors = [
            doc("d1", "د. علي حسن", "male", "باطنية", 12, 25000, "أمراض الجهاز الهضمي والسكر والضغط.", 1020, 1260, "المنصور"),
            doc("d2", "د. سارة كاظم", "female", "نسائية", 9, 30000, "متابعة الحمل وأمراض النساء.", 960, 1200, "الكرادة"),
            doc("d3", "د. مصطفى جبار", "male", "أطفال", 15, 25000, "طب الأطفال وحديثي الولادة.", 1020, 1260, "زيونة"),
            doc("d4", "د. زينب عادل", "female", "أسنان", 7, 20000, "حشوات وتقويم وتنظيف.", 900, 1200, "المنصور"),
            doc("d5", "د. حيدر كريم", "male", "عظام", 11, 35000, "الكسور وآلام المفاصل والظهر.", 1080, 1260, "الأعظمية"),
            doc("d6", "د. نور الهدى سالم", "female", "جلدية", 8, 30000, "الأمراض الجلدية والحساسية.", 1020, 1200, "الكرادة"),
        ]
        users["+9647700000000"] = ["id": "u_owner", "phone": "+9647700000000", "role": "super_admin", "fullName": "مالك المنصة (تجريبي)",
                                   "admin": ["perms": ["doctors", "approvals", "patients", "analytics", "finance", "security", "audit", "admins"], "roleName": "مالك المنصة"]]
        users["+9647701234567"] = ["id": "u_doc", "phone": "+9647701234567", "role": "doctor", "fullName": "د. علي حسن", "doctorId": "d1", "doctorStatus": "active"]
        users["+9647801112222"] = ["id": "u_rec", "phone": "+9647801112222", "role": "clinic_staff", "fullName": "زينب موظفة الاستقبال", "doctorId": "d1", "doctorStatus": "active",
                                   "staff": ["title": "reception", "perms": ["queue", "appointments", "patients", "ledger"], "doctorName": "د. علي حسن"]]
        staff = [["id": "cs_1", "userPhone": "+9647801112222", "fullName": "زينب موظفة الاستقبال", "phone": "+9647801112222", "title": "reception", "perms": ["queue", "appointments", "patients", "ledger"], "status": "active"]]
        // A few patients in the doctor's registry, two of them already at the clinic.
        for (i, n) in ["كاظم جواد الربيعي", "هدى سامي ناصر", "كرار علي حسين"].enumerated() {
            cpatients.append(["id": "cp_\(i)", "number": 1001 + i, "fullName": n, "phone": NSNull(), "ageYears": [66, 41, 23][i], "birthDate": NSNull(),
                              "gender": ["male", "female", "male"][i], "hasApp": false, "visits": 0, "lastVisit": NSNull(), "createdAt": now])
        }
        visits = [
            ["id": "vi_1", "ticket": 1, "status": "waiting", "source": "walk_in", "reason": "مراجعة", "arrivedAt": now - 1_200_000, "appointmentId": NSNull(), "patientId": "cp_0"],
            ["id": "vi_2", "ticket": 2, "status": "waiting", "source": "phone", "reason": "", "arrivedAt": now - 600_000, "appointmentId": NSNull(), "patientId": "cp_1"],
        ]
        seq = 3
        addAudit("demo", "demo.start", "")
    }

    // MARK: helpers
    private func next(_ p: String) -> String { seq += 1; return "\(p)_\(seq)" }
    private var now: Double { Date().timeIntervalSince1970 * 1000 }
    private func out(_ o: J) throws -> Data { try JSONSerialization.data(withJSONObject: o) }
    private func fail(_ s: Int, _ code: String, _ m: String) -> APIError { APIError(status: s, code: code, message: L(m)) }
    private func role() throws -> String { guard let r = me?["role"] as? String else { throw fail(401, "no_session", "سجّل دخول من جديد") }; return r }
    private func addAudit(_ actor: String, _ action: String, _ target: String, ok: Bool = true) {
        audit.insert(["id": audit.count + 1, "at": now, "actor": actor, "action": action, "target": target, "ok": ok ? 1 : 0], at: 0)
    }
    private func actor() -> String { (me?["phone"] as? String).map { String($0.prefix(6)) + "***" + String($0.suffix(3)) } ?? "?" }
    private func notify(_ phone: String?, _ title: String, _ body: String) {
        guard let phone else { return }
        notifications[phone, default: []].insert(["id": seq + Int.random(in: 1...999_999), "title": title, "body": body, "at": now, "read": false], at: 0)
    }
    private func normalize(_ raw: Any?) throws -> String {
        let arabic: [Character: Character] = ["٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4", "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9"]
        let w = String(((raw as? String) ?? "").map { arabic[$0] ?? $0 }.filter { $0.isASCII && ($0.isNumber || $0 == "+") })
        if w.hasPrefix("+"), w.count >= 9 { return w }
        if w.hasPrefix("07"), w.count == 11 { return "+964" + w.dropFirst() }
        if w.hasPrefix("7"), w.count == 10 { return "+964" + w }
        throw fail(422, "bad_phone", "اكتب رقم عراقي صحيح، مثل 07701234567")
    }
    private func doctorFor() throws -> String {
        let r = try role()
        guard r == "doctor" || r == "clinic_staff", let d = me?["doctorId"] as? String else { throw fail(403, "forbidden", "ما عندك صلاحية لهالصفحة") }
        return d
    }
    private func doctorOnly() throws -> String { guard try role() == "doctor" else { throw fail(403, "forbidden", "ما عندك صلاحية لهالصفحة") }; return try doctorFor() }
    private func needPerm(_ p: String) throws {
        if try role() == "clinic_staff", let perms = (me?["staff"] as? J)?["perms"] as? [String], !perms.contains(p) { throw fail(403, "forbidden", "ما عندك صلاحية لهالشي. اطلبها من الدكتور") }
    }
    private func admin() throws { let r = try role(); guard r == "admin" || r == "super_admin" else { throw fail(403, "forbidden", "ما عندك صلاحية لهالصفحة") } }
    private func patientView(_ p: J) -> J {
        var x = p
        let n = visits.filter { ($0["patientId"] as? String) == (p["id"] as? String) && ($0["status"] as? String) == "completed" }.count
        x["visits"] = n
        return x
    }
    private func visitView(_ v: J) -> J {
        var x = v
        let p = cpatients.first { ($0["id"] as? String) == (v["patientId"] as? String) } ?? [:]
        x["patient"] = ["id": p["id"] ?? "", "fullName": p["fullName"] ?? "", "number": p["number"] ?? 0, "phone": p["phone"] ?? NSNull()]
        return x
    }
    private func apptView(_ a: J) -> J {
        var x = a
        if let d = doctors.first(where: { ($0["id"] as? String) == (a["doctorId"] as? String) }) { x["doctorName"] = d["name"]; x["specialty"] = d["specialty"] }
        return x
    }
    func currentToken() -> String? { token }
    func signOut() { token = nil; me = nil }

    // MARK: routing
    func send(_ method: String, _ rawPath: String, _ body: [String: Any]?) async throws -> Data {
        try await Task.sleep(nanoseconds: 150_000_000)
        let comps = URLComponents(string: rawPath)
        let path = comps?.path ?? rawPath
        var qs: [String: String] = [:]
        for i in comps?.queryItems ?? [] { qs[i.name] = i.value ?? "" }
        let b = body ?? [:]
        let p = path.split(separator: "/").map(String.init) // ["api", ...]
        func seg(_ i: Int) -> String { i < p.count ? p[i] : "" }

        switch (method, seg(1), seg(2)) {
        // ── auth ──
        case ("POST", "auth", "otp"):
            if seg(3) == "start" { let ph = try normalize(b["phone"]); pendingPhone = ph; return try out(["phone": ph, "mode": "demo", "cooldownSeconds": 30]) }
            let ph = try normalize(b["phone"])
            guard (b["code"] as? String) == "123456" else { throw fail(400, "wrong", "الرمز غلط، باقي 4 محاولات") }
            // Each app signs in only its own accounts, like the real server.
            let allowed = ["patient": ["patient"], "clinic": ["doctor", "clinic_staff"], "admin": ["admin", "super_admin"]][platform]
            if let allowed {
                if let u = users[ph], !allowed.contains(u["role"] as? String ?? "") {
                    throw fail(403, "wrong_platform", platform == "patient"
                        ? "هذا التطبيق للمرضى. الأطباء وموظفو العيادات يدخلون من تطبيق «صحتي للأطباء»، والإدارة من موقع الإدارة"
                        : "هذا التطبيق للأطباء وموظفي العيادات. المرضى يحجزون من تطبيق «صحتي»، والإدارة تدخل من موقع الإدارة")
                }
                if users[ph] == nil && platform != "patient" { throw fail(403, "not_registered", "هالرقم مو مسجّل بحساب عيادة. حساب الطبيب تسويه إدارة صحتي، وموظف العيادة يضيفه الطبيب") }
            }
            if let u = users[ph] {
                if (u["status"] as? String) == "suspended" { throw fail(403, "suspended", "هالحساب موقوف. تواصل ويا إدارة صحتي") }
                token = UUID().uuidString; me = u; addAudit(actor(), "login.\(u["role"] ?? "")", "")
                return try out(["status": "logged_in", "token": token!, "expiresAt": now + 30 * 864e5, "user": u])
            }
            pendingPhone = ph
            return try out(["status": "needs_profile", "registrationToken": "demo-\(ph)", "phone": ph])
        case ("POST", "patients", "register"):
            if platform != "patient" && platform != "any" { throw fail(403, "wrong_platform", "حساب المريض يتسوى من تطبيق «صحتي»") }
            guard let ph = pendingPhone, (b["registrationToken"] as? String) == "demo-\(ph)" else { throw fail(401, "ticket", "انتهت مهلة التسجيل، ادخل رقمك من جديد") }
            let name = (b["fullName"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard name.count >= 3 else { throw fail(422, "invalid", "اكتب اسمك الكامل") }
            let u: J = ["id": next("u"), "phone": ph, "role": "patient", "fullName": name, "gender": b["gender"] ?? "male", "birthDate": b["birthDate"] ?? "1990-01-01", "createdAt": now, "photoUpdatedAt": NSNull()]
            users[ph] = u; token = UUID().uuidString; me = u
            addAudit(actor(), "patient.register", "")
            return try out(["status": "logged_in", "token": token!, "expiresAt": now + 30 * 864e5, "user": u])
        case ("GET", "session", _):
            guard let me, token != nil else { throw fail(401, "no_session", "سجّل دخول من جديد") }
            return try out(["role": me["role"] ?? "", "user": me])
        case ("POST", "auth", "logout"): signOut(); return try out(["ok": true])
        case ("PATCH", "me", _):
            guard var u = me else { throw fail(401, "no_session", "سجّل دخول من جديد") }
            if let n = b["fullName"] as? String, n.count >= 3 { u["fullName"] = n }
            me = u; users[u["phone"] as? String ?? ""] = u
            return try out(["user": u, "expiresAt": now + 30 * 864e5])

        // ── doctors directory ──
        case ("GET", "doctors", ""):
            let q = (qs["q"] ?? "").trimmingCharacters(in: .whitespaces)
            let sp = qs["specialty"] ?? ""
            let area = qs["area"] ?? ""
            let active = doctors.filter { ($0["status"] as? String) == "active" }
            let list = active.filter { d in
                (sp.isEmpty || sp == "الكل" || (d["specialty"] as? String) == sp)
                    && (area.isEmpty || area == "الكل" || (d["area"] as? String) == area || area == "بغداد")
                    && (q.isEmpty || ((d["name"] as? String) ?? "").contains(q) || ((d["specialty"] as? String) ?? "").contains(q))
            }
            return try out(["doctors": list, "specialties": Array(Set(active.compactMap { $0["specialty"] as? String })).sorted(),
                            "areas": Array(Set(active.compactMap { $0["area"] as? String })).sorted()])
        case ("GET", "doctors", let id) where seg(3) == "photo":
            let isAdmin = ["admin", "super_admin"].contains(me?["role"] as? String ?? "")
            guard let data = photos[id], isAdmin || doctors.contains(where: { ($0["id"] as? String) == id && ($0["status"] as? String) == "active" }) else { throw fail(404, "no_photo", "ماكو صورة") }
            return data
        case ("GET", "doctors", let id):
            guard let d = doctors.first(where: { ($0["id"] as? String) == id && ($0["status"] as? String) == "active" }) else { throw fail(404, "no_doctor", "هالدكتور مو موجود أو مو متاح هسه") }
            if seg(3) == "slots" {
                var taken: J = [:]
                for a in appts where (a["doctorId"] as? String) == id && ["pending", "confirmed"].contains(a["status"] as? String ?? "") {
                    let day = a["day"] as? String ?? ""
                    taken[day] = ((taken[day] as? [Int]) ?? []) + [a["startMin"] as? Int ?? 0]
                }
                var closed: J = [:]
                if id == "d1" { for c in closedDays { closed[c["day"] as? String ?? ""] = "الدكتور مجاز بهاليوم" } }
                return try out(["taken": taken, "closed": closed, "paused": id == "d1" ? (schedule["paused"] as? Bool ?? false) : false, "now": ["day": Fmt.today, "min": Fmt.nowMin()]])
            }
            return try out(["doctor": d])

        // ── patient appointments ──
        case ("GET", "appointments", ""):
            let ph = me?["phone"] as? String
            return try out(["appointments": Array(appts.filter { ($0["patientPhone"] as? String) == ph }.map(apptView).reversed())])
        case ("POST", "appointments", ""):
            guard try role() == "patient" else { throw fail(403, "forbidden", "ما عندك صلاحية لهالعملية") }
            let did = b["doctorId"] as? String ?? "", day = b["day"] as? String ?? "", min = b["startMin"] as? Int ?? -1
            if appts.contains(where: { ($0["doctorId"] as? String) == did && ($0["day"] as? String) == day && ($0["startMin"] as? Int) == min && ["pending", "confirmed"].contains($0["status"] as? String ?? "") }) {
                throw fail(409, "slot_taken", "هالوقت انحجز هسه من شخص ثاني. اختار وقت ثاني")
            }
            let mine = appts.filter { ($0["patientPhone"] as? String) == (me?["phone"] as? String) && ["pending", "confirmed"].contains($0["status"] as? String ?? "") }
            if mine.count >= 3 { throw fail(409, "too_many", "عندك 3 مواعيد قادمة، هذا الحد الأعلى") }
            if mine.contains(where: { ($0["doctorId"] as? String) == did && ($0["day"] as? String) == day }) { throw fail(409, "same_day", "عندك موعد عند نفس الدكتور بهاليوم") }
            let a: J = ["id": next("ap"), "doctorId": did, "day": day, "startMin": min, "status": "pending", "source": "app", "kind": (b["kind"] as? String) == "followup" ? "followup" : "new", "reason": b["reason"] ?? "",
                        "patientName": me?["fullName"] ?? "", "patientPhone": me?["phone"] ?? "", "branch": NSNull(), "movedFrom": NSNull(), "createdAt": now]
            appts.append(a)
            if did == "d1" { notify("+9647701234567", "طلب حجز جديد", "موعد \(Fmt.dateAt(day, min))") }
            addAudit(actor(), "appointment.create", a["id"] as? String ?? "")
            return try out(["appointment": apptView(a)])
        case ("POST", "appointments", let id):
            guard let i = appts.firstIndex(where: { ($0["id"] as? String) == id && ($0["patientPhone"] as? String) == (me?["phone"] as? String) }) else { throw fail(404, "no_appt", "الموعد مو موجود") }
            if seg(3) == "cancel" { appts[i]["status"] = "cancelled" } else {
                appts[i]["movedFrom"] = ["day": appts[i]["day"] ?? "", "startMin": appts[i]["startMin"] ?? 0]
                appts[i]["day"] = b["day"]; appts[i]["startMin"] = b["startMin"]; appts[i]["status"] = "pending"
            }
            return try out(["appointment": apptView(appts[i])])
        case ("GET", "notifications", _):
            return try out(["notifications": notifications[me?["phone"] as? String ?? ""] ?? []])
        case ("POST", "notifications", _):
            let ph = me?["phone"] as? String ?? ""
            notifications[ph] = (notifications[ph] ?? []).map { var n = $0; n["read"] = true; return n }
            return try out(["ok": true])
        case ("GET", "queue", _):
            let ph = me?["phone"] as? String
            let mine = cpatients.filter { ($0["phone"] as? String) == ph }.compactMap { $0["id"] as? String }
            let open = visits.filter { mine.contains($0["patientId"] as? String ?? "") && ["waiting", "in_consultation"].contains($0["status"] as? String ?? "") }
            let turns: [J] = open.map { v in
                let waiting = visits.filter { ($0["status"] as? String) == "waiting" }
                let ahead = waiting.filter { ($0["ticket"] as? Int ?? 0) < (v["ticket"] as? Int ?? 0) }.count
                let serving = visits.first { ($0["status"] as? String) == "in_consultation" }?["ticket"] ?? NSNull()
                return ["visitId": v["id"] ?? "", "doctorName": "د. علي حسن", "ticket": v["ticket"] ?? 0, "status": v["status"] ?? "", "ahead": ahead, "nowServing": serving, "waitMin": (v["status"] as? String) == "waiting" ? (ahead + 1) * 15 : 0]
            }
            return try out(["turns": turns])
        case ("GET", "my", "prescriptions"):
            let ph = me?["phone"] as? String
            let mine = cpatients.filter { ($0["phone"] as? String) == ph }.compactMap { $0["id"] as? String }
            let list: [J] = rx.filter { mine.contains($0["patientId"] as? String ?? "") }.map { var r = $0; r["doctorName"] = "د. علي حسن"; r["specialty"] = "باطنية"; return r }
            return try out(["prescriptions": list])
        case ("POST", "prescriptions", _):
            throw fail(501, "trial", "ملف PDF ينعمل على الخادم. بوضع التجربة تشوف الوصفة داخل التطبيق بس")

        // ── clinic ──
        case ("GET", "doctor", "home"):
            return try out(try home())
        case ("GET", "me", "prefs"):
            _ = try role()
            return try out(["prefs": prefs[me?["phone"] as? String ?? ""] ?? [:]])
        case ("PUT", "me", "prefs"):
            _ = try role()
            let key = b["key"] as? String ?? "", ph = me?["phone"] as? String ?? ""
            let ids = Self.homeActions.map(\.0)
            switch key {
            case "home.actions":
                if let v = b["value"] as? [String] {
                    guard (1...9).contains(v.count), Set(v).count == v.count, v.allSatisfy(ids.contains) else { throw fail(422, "bad_pref", "اختار من 1 لحد 9 اختصارات") }
                }
            case "home.hidden", "calendar.view": break
            default: throw fail(422, "bad_pref", "إعداد مو معروف")
            }
            var mine = prefs[ph] ?? [:]
            if b["value"] == nil || b["value"] is NSNull { mine[key] = nil } else { mine[key] = b["value"] }
            prefs[ph] = mine
            return try out(["prefs": mine])
        case ("GET", "doctor", "dashboard"):
            let d = try doctorFor()
            let today = Fmt.today
            let mineAppts = appts.filter { ($0["doctorId"] as? String) == d }
            return try out(["doctor": ["id": d, "name": "د. علي حسن", "status": "active", "paused": schedule["paused"] ?? false], "today": today, "counts": [
                "todayAppointments": mineAppts.filter { ($0["day"] as? String) == today && ["pending", "confirmed", "completed"].contains($0["status"] as? String ?? "") }.count,
                "needConfirmation": mineAppts.filter { ($0["status"] as? String) == "pending" }.count,
                "waitingNow": visits.filter { ["waiting", "in_consultation"].contains($0["status"] as? String ?? "") }.count,
                "seenToday": visits.filter { ($0["status"] as? String) == "completed" }.count,
                "patients": cpatients.count]])
        case ("GET", "doctor", "visits"):
            _ = try doctorFor()
            let list: [J] = visits.sorted { ($0["ticket"] as? Int ?? 0) < ($1["ticket"] as? Int ?? 0) }.map(visitView)
            return try out(["day": Fmt.today, "visits": list])
        case ("POST", "doctor", "visits"):
            _ = try doctorFor(); try needPerm("queue")
            if seg(3).isEmpty {
                guard let pid = b["patientId"] as? String, cpatients.contains(where: { ($0["id"] as? String) == pid }) else { throw fail(404, "no_patient", "المريض مو موجود بسجل عيادتك") }
                if visits.contains(where: { ($0["patientId"] as? String) == pid && ["waiting", "in_consultation"].contains($0["status"] as? String ?? "") }) { throw fail(409, "already_waiting", "المريض مسجّل بالانتظار هسه") }
                let t = (visits.compactMap { $0["ticket"] as? Int }.max() ?? 0) + 1
                let v: J = ["id": next("vi"), "ticket": t, "status": "waiting", "source": b["source"] ?? "walk_in", "reason": b["reason"] ?? "", "arrivedAt": now, "appointmentId": NSNull(), "patientId": pid]
                visits.append(v); addAudit(actor(), "clinic.visit.walk_in", v["id"] as? String ?? "")
                return try out(["visit": ["id": v["id"]!, "ticket": t]])
            }
            guard let i = visits.firstIndex(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_visit", "الزيارة مو موجودة") }
            if seg(4) == "defer" {
                let max = (visits.compactMap { $0["ticket"] as? Int }.max() ?? 0) + 1
                visits[i]["ticket"] = max
                return try out(["ok": true])
            }
            let to = b["status"] as? String ?? ""
            if to == "in_consultation", visits.contains(where: { ($0["status"] as? String) == "in_consultation" }) { throw fail(409, "busy", "خلّص المعاينة الحالية أول، بعدين نادي غيره") }
            visits[i]["status"] = to
            if to == "completed", let aid = visits[i]["appointmentId"] as? String, let ai = appts.firstIndex(where: { ($0["id"] as? String) == aid }) { appts[ai]["status"] = "completed" }
            addAudit(actor(), "clinic.visit.\(to)", seg(3))
            return try out(["ok": true, "status": to])
        case ("POST", "doctor", "queue"):
            _ = try doctorFor()
            if visits.contains(where: { ($0["status"] as? String) == "in_consultation" }) { throw fail(409, "busy", "خلّص المعاينة الحالية أول، بعدين نادي التالي") }
            guard let i = visits.enumerated().filter({ ($0.element["status"] as? String) == "waiting" }).min(by: { ($0.element["ticket"] as? Int ?? 0) < ($1.element["ticket"] as? Int ?? 0) })?.offset else { throw fail(404, "queue_empty", "ماكو أحد بالانتظار") }
            visits[i]["status"] = "in_consultation"
            let pid = visits[i]["patientId"] as? String
            notify(cpatients.first { ($0["id"] as? String) == pid }?["phone"] as? String, "دورك هسه", "تفضل، رقم \(visits[i]["ticket"] ?? 0)")
            return try out(["visitId": visits[i]["id"] ?? ""])
        case ("GET", "doctor", "appointments"):
            let d = try doctorFor(); try needPerm("appointments")
            let from = qs["from"] ?? Fmt.today, to = qs["to"] ?? from
            let list = appts.filter { ($0["doctorId"] as? String) == d && ($0["day"] as? String ?? "") >= from && ($0["day"] as? String ?? "") <= to }
                .sorted { (($0["day"] as? String ?? ""), ($0["startMin"] as? Int ?? 0)) < (($1["day"] as? String ?? ""), ($1["startMin"] as? Int ?? 0)) }
            let mapped: [J] = list.map(apptView)
            return try out(["appointments": mapped])
        case ("POST", "doctor", "appointments") where seg(3).isEmpty:
            let did = try doctorFor(); try needPerm("appointments")
            guard let cp = cpatients.first(where: { ($0["id"] as? String) == (b["patientId"] as? String) }) else { throw fail(404, "no_patient", "المريض مو موجود بسجل العيادة") }
            let day = b["day"] as? String ?? "", min = b["startMin"] as? Int ?? -1
            guard day >= Fmt.today, day != Fmt.today || min > Fmt.nowMin() else { throw fail(422, "bad_slot", "هالوقت فات") }
            if appts.contains(where: { ($0["doctorId"] as? String) == did && ($0["day"] as? String) == day && ($0["startMin"] as? Int) == min && ["pending", "confirmed"].contains($0["status"] as? String ?? "") }) {
                throw fail(409, "slot_taken", "هالوقت محجوز. اختار وقت ثاني")
            }
            if appts.contains(where: { ($0["clinicPatientId"] as? String) == (cp["id"] as? String) && ($0["day"] as? String) == day && ["pending", "confirmed"].contains($0["status"] as? String ?? "") }) {
                throw fail(409, "same_day", "هالمريض عنده موعد بنفس اليوم")
            }
            let a: J = ["id": next("ap"), "doctorId": did, "day": day, "startMin": min, "status": "confirmed", "source": b["source"] ?? "phone",
                        "kind": (b["kind"] as? String).flatMap { ["new", "followup", "procedure", "urgent"].contains($0) ? $0 : nil } ?? "new", "reason": b["reason"] ?? "",
                        "patientName": cp["fullName"] ?? "", "patientPhone": cp["phone"] ?? NSNull(), "clinicPatientId": cp["id"] ?? "", "branch": NSNull(), "movedFrom": NSNull(), "createdAt": now]
            appts.append(a)
            addAudit(actor(), "appointment.create.clinic", a["id"] as? String ?? "")
            return try out(["appointment": apptView(a)])
        case ("POST", "doctor", "appointments"):
            _ = try doctorFor()
            guard let i = appts.firstIndex(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_appt", "الموعد مو موجود") }
            if seg(4) == "check-in" {
                guard (appts[i]["status"] as? String) == "confirmed" else { throw fail(409, "not_confirmed", "سجّل الحضور للمواعيد المؤكدة بس") }
                let ph = appts[i]["patientPhone"] as? String
                var pid = cpatients.first { ($0["phone"] as? String) == ph }?["id"] as? String
                if pid == nil { pid = next("cp"); cpatients.append(["id": pid!, "number": 1001 + cpatients.count, "fullName": appts[i]["patientName"] ?? "", "phone": ph ?? NSNull(), "ageYears": NSNull(), "birthDate": NSNull(), "gender": NSNull(), "hasApp": true, "createdAt": now]) }
                let t = (visits.compactMap { $0["ticket"] as? Int }.max() ?? 0) + 1
                visits.append(["id": next("vi"), "ticket": t, "status": "waiting", "source": "app", "reason": appts[i]["reason"] ?? "", "arrivedAt": now, "appointmentId": seg(3), "patientId": pid!])
                notify(ph, "انسجل حضورك", "رقمك بالدور \(t) عند د. علي حسن.")
                return try out(["visit": ["id": "v", "ticket": t]])
            }
            let to = b["status"] as? String ?? ""
            appts[i]["status"] = to
            let msg = ["confirmed": "تم تأكيد حجزك", "rejected": "الدكتور اعتذر عن الموعد", "cancelled": "الدكتور ألغى موعدك"][to]
            if let msg { notify(appts[i]["patientPhone"] as? String, msg, "د. علي حسن · \(Fmt.dateAt(appts[i]["day"] as? String ?? "", appts[i]["startMin"] as? Int ?? 0))") }
            return try out(["appointment": apptView(appts[i])])
        case ("GET", "doctor", "patients"):
            _ = try doctorFor()
            if !seg(3).isEmpty {
                guard let pt = cpatients.first(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_patient", "المريض مو موجود بسجل عيادتك") }
                if seg(4) == "records" {
                    _ = try doctorOnly()
                    let n: [J] = notes.filter { ($0["patientId"] as? String) == seg(3) }, r: [J] = rx.filter { ($0["patientId"] as? String) == seg(3) }
                    return try out(["notes": n, "prescriptions": r])
                }
                let vs: [J] = visits.filter { ($0["patientId"] as? String) == seg(3) }.map { ["id": $0["id"] ?? "", "day": Fmt.today, "source": $0["source"] ?? "", "reason": $0["reason"] ?? "", "status": $0["status"] ?? ""] }
                return try out(["patient": patientView(pt), "visits": vs, "appointments": [J]()])
            }
            let q = qs["q"] ?? ""
            let list: [J] = cpatients.filter { q.isEmpty || ($0["fullName"] as? String ?? "").contains(q) || "\($0["number"] ?? "")" == q || ($0["phone"] as? String ?? "").hasSuffix(q) }.map(patientView)
            return try out(["patients": list])
        case ("POST", "doctor", "patients"):
            _ = try doctorFor()
            if seg(3).isEmpty {
                let name = (b["fullName"] as? String ?? "").trimmingCharacters(in: .whitespaces)
                guard name.count >= 2 else { throw fail(422, "invalid_patient", "اكتب اسم المريض") }
                var phone: Any = NSNull()
                if let raw = b["phone"] as? String, !raw.isEmpty {
                    let ph = try normalize(raw)
                    if let dup = cpatients.first(where: { ($0["phone"] as? String) == ph }) { throw fail(409, "duplicate_patient", "هالرقم مسجّل للمريض \(dup["fullName"] ?? "") (رقم \(dup["number"] ?? ""))") }
                    phone = ph
                }
                let pt: J = ["id": next("cp"), "number": 1001 + cpatients.count, "fullName": name, "phone": phone, "ageYears": Int(b["ageYears"] as? String ?? "").map { $0 as Any } ?? NSNull(), "birthDate": NSNull(), "gender": b["gender"] ?? NSNull(), "hasApp": false, "createdAt": now]
                cpatients.append(pt)
                return try out(["patient": patientView(pt)])
            }
            _ = try doctorOnly()
            let pid = seg(3)
            if seg(4) == "notes" {
                let n: J = ["id": next("mn"), "patientId": pid, "version": 1, "createdAt": now, "complaint": b["complaint"] ?? "", "diagnosis": b["diagnosis"] ?? "", "notes": b["notes"] ?? "", "vitals": b["vitals"] ?? [String: String](),
                            "history": [["version": 1, "complaint": b["complaint"] ?? "", "diagnosis": b["diagnosis"] ?? "", "notes": b["notes"] ?? "", "reason": "", "editedAt": now, "editor": "د. علي حسن"]]]
                notes.insert(n, at: 0)
                return try out(["note": n])
            }
            let number = rx.count + 1
            let r: J = ["id": next("rx"), "patientId": pid, "number": number, "kind": seg(4) == "scans" ? "scanned" : "typed", "status": "issued", "items": b["items"] ?? [J](), "notes": b["notes"] ?? "", "createdAt": now, "cancelReason": NSNull()]
            rx.insert(r, at: 0)
            notify(cpatients.first { ($0["id"] as? String) == pid }?["phone"] as? String, "وصفة جديدة", "د. علي حسن كتبلك وصفة.")
            return try out(["prescription": r])
        case ("PUT", "doctor", "notes"):
            _ = try doctorOnly()
            guard let i = notes.firstIndex(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_note", "الملاحظة مو موجودة") }
            guard let reason = b["reason"] as? String, reason.count >= 3 else { throw fail(422, "reason_required", "اكتب سبب التعديل") }
            let v = (notes[i]["version"] as? Int ?? 1) + 1
            for k in ["complaint", "diagnosis", "notes", "vitals"] { notes[i][k] = b[k] ?? notes[i][k] }
            notes[i]["version"] = v
            notes[i]["history"] = [["version": v, "complaint": b["complaint"] ?? "", "diagnosis": b["diagnosis"] ?? "", "notes": b["notes"] ?? "", "reason": reason, "editedAt": now, "editor": "د. علي حسن"]] + (notes[i]["history"] as? [J] ?? [])
            return try out(["note": notes[i]])
        case ("GET", "doctor", "notes"):
            _ = try doctorOnly()
            return try out(["versions": notes.first { ($0["id"] as? String) == seg(3) }?["history"] ?? [J]()])
        case ("POST", "doctor", "prescriptions"):
            _ = try doctorOnly()
            guard let i = rx.firstIndex(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_prescription", "الوصفة مو موجودة") }
            guard (rx[i]["status"] as? String) == "issued" else { throw fail(409, "already_cancelled", "الوصفة ملغاة من قبل") }
            rx[i]["status"] = "cancelled"; rx[i]["cancelReason"] = b["reason"] ?? ""
            return try out(["prescription": rx[i]])
        case ("GET", "doctor", "schedule"):
            _ = try doctorFor(); try needPerm("schedule")
            var s = schedule; s["closed"] = closedDays
            return try out(s)
        case ("PUT", "doctor", "schedule"):
            _ = try doctorFor(); try needPerm("schedule")
            for (k, v) in b { schedule[k] = v }
            var s = schedule; s["closed"] = closedDays
            return try out(s)
        case ("POST", "doctor", "closed-days"):
            _ = try doctorFor(); try needPerm("schedule")
            let day = b["day"] as? String ?? ""
            closedDays.removeAll { ($0["day"] as? String) == day }
            if !(b["open"] as? Bool ?? false) { closedDays.append(["day": day, "reason": b["reason"] ?? ""]) }
            var s = schedule; s["closed"] = closedDays
            return try out(s)
        case ("GET", "doctor", "documents"):
            _ = try doctorOnly()
            return try out(["status": "active", "documents": docs])
        case ("POST", "doctor", "documents"):
            _ = try doctorOnly()
            docs.insert(["id": next("dd"), "kind": b["kind"] ?? "other", "status": "pending", "note": "", "uploadedAt": now], at: 0)
            return try out(["status": "active", "documents": docs])

        case ("GET", "clinic", "ledger"):
            _ = try doctorFor(); try needPerm("ledger")
            return try out(dayLedger(qs["day"] ?? ""))
        case ("POST", "clinic", "ledger"):
            _ = try doctorFor()
            let day = (b["day"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? Fmt.today
            if seg(3) == "close" {
                try needPerm("ledger_close")
                let l = dayLedger(day)
                guard closures[day] == nil else { throw fail(409, "already_closed", "هاليوم مسكّر من قبل") }
                let t = l["totals"] as? J ?? [:]
                closures[day] = ["income": t["income"] ?? 0, "expenses": t["expenses"] ?? 0, "net": t["net"] ?? 0, "visits": visits.filter { ($0["status"] as? String) == "completed" }.count, "closedAt": now]
                return try out(dayLedger(day))
            }
            try needPerm("ledger")
            guard closures[day] == nil else { throw fail(409, "day_closed", "هاليوم مسكّر. أي تصحيح سجّله بيوم مفتوح ويا ملاحظة") }
            if !seg(3).isEmpty, seg(4) == "void" {
                guard let e = ledger.first(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_entry", "المبلغ مو موجود") }
                guard (b["reason"] as? String ?? "").count >= 3 else { throw fail(422, "reason_required", "اكتب سبب الإلغاء") }
                ledger.append(["id": next("le"), "day": e["day"] ?? day, "kind": e["kind"] ?? "", "category": e["category"] ?? "", "label": e["label"] ?? "", "amount": -(e["amount"] as? Int ?? 0),
                               "note": "إلغاء: \(b["reason"] ?? "")", "patientName": e["patientName"] ?? NSNull(), "voids": e["id"] ?? "", "visitId": e["visitId"] ?? NSNull(), "by": me?["fullName"] ?? "", "at": now])
                return try out(dayLedger(e["day"] as? String ?? day))
            }
            let amount = (b["amount"] as? Int) ?? Int(String(describing: b["amount"] ?? "").filter { $0.isNumber }) ?? -1
            guard amount >= 0 else { throw fail(422, "bad_amount", "اكتب المبلغ بالدينار، رقم صحيح من 0 لحد 100 مليون") }
            let labels = ["visit": "كشفية", "procedure": "إجراء / فحص", "other_income": "وارد ثاني", "rent": "إيجار", "salaries": "رواتب", "supplies": "مستلزمات وأدوية", "utilities": "كهرباء وماء وإنترنت", "maintenance": "صيانة", "other_expense": "مصروف ثاني"]
            let cat = b["category"] as? String ?? ""
            var pname: Any = NSNull()
            if let vid = b["visitId"] as? String, let v = visits.first(where: { ($0["id"] as? String) == vid }) { pname = visitView(v)["patient"].flatMap { ($0 as? J)?["fullName"] } ?? NSNull() }
            ledger.append(["id": next("le"), "day": day, "kind": b["kind"] ?? "income", "category": cat, "label": labels[cat] ?? cat, "amount": amount, "note": b["note"] ?? "",
                           "patientName": pname, "voids": NSNull(), "visitId": b["visitId"] ?? NSNull(), "by": me?["fullName"] ?? "", "at": now])
            return try out(dayLedger(day))
        case ("GET", "clinic", "reports"):
            _ = try doctorFor(); try needPerm("reports")
            let days = Set(ledger.compactMap { $0["day"] as? String }).sorted()
            let rows: [J] = days.map { d in
                let l = dayLedger(d); let t = l["totals"] as? J ?? [:]
                return ["day": d, "income": t["income"] ?? 0, "expenses": t["expenses"] ?? 0, "net": t["net"] ?? 0, "visits": d == Fmt.today ? visits.filter { ($0["status"] as? String) == "completed" }.count : 0, "closed": closures[d] != nil]
            }
            let inc = rows.reduce(0) { $0 + ($1["income"] as? Int ?? 0) }, exp = rows.reduce(0) { $0 + ($1["expenses"] as? Int ?? 0) }, vs = rows.reduce(0) { $0 + ($1["visits"] as? Int ?? 0) }
            return try out(["from": qs["from"] ?? Fmt.today, "to": qs["to"] ?? Fmt.today, "rows": rows, "totals": ["income": inc, "expenses": exp, "net": inc - exp, "visits": vs, "avgPerVisit": vs > 0 ? inc / vs : 0],
                            "categories": [J](), "openDays": rows.filter { !($0["closed"] as? Bool ?? false) && ($0["day"] as? String ?? "") < Fmt.today }.map { $0["day"] ?? "" }])
        case ("GET", "clinic", "staff"): _ = try doctorOnly(); return try out(["staff": staff.filter { ($0["status"] as? String) != "removed" }])
        case ("POST", "clinic", "staff"):
            _ = try doctorOnly()
            if seg(3).isEmpty {
                let ph = try normalize(b["phone"])
                if users[ph] != nil { throw fail(409, "phone_in_use", "هالرقم مستخدم لحساب ثاني") }
                let title = b["title"] as? String ?? "reception"
                let perms: [String] = title == "manager" ? ["queue", "appointments", "patients", "ledger", "ledger_close", "reports", "schedule"] : ["queue", "appointments", "patients", "ledger"]
                staff.append(["id": next("cs"), "fullName": b["fullName"] ?? "", "phone": ph, "title": title, "perms": perms, "status": "active"])
                users[ph] = ["id": next("u"), "phone": ph, "role": "clinic_staff", "fullName": b["fullName"] ?? "", "doctorId": "d1", "doctorStatus": "active", "staff": ["title": title, "perms": perms, "doctorName": "د. علي حسن"]]
            } else if let i = staff.firstIndex(where: { ($0["id"] as? String) == seg(3) }) {
                if let s = b["status"] { staff[i]["status"] = s }
                if var u = users[staff[i]["phone"] as? String ?? ""] { u["status"] = (b["status"] as? String) == "active" ? "active" : "suspended"; users[staff[i]["phone"] as? String ?? ""] = u }
            }
            return try out(["staff": staff.filter { ($0["status"] as? String) != "removed" }])
        case ("GET", "clinic", "branches"): _ = try doctorOnly(); return try out(["branches": doctors[0]["branches"] ?? [J]()])
        case ("POST", "clinic", "branches"):
            _ = try doctorOnly()
            var list = doctors[0]["branches"] as? [J] ?? []
            if seg(3).isEmpty { list.append(["id": next("cl"), "name": b["name"] ?? "", "city": b["city"] ?? "", "area": b["area"] ?? "", "address": b["address"] ?? "", "phone": NSNull(), "active": true]) }
            else if let i = list.firstIndex(where: { ($0["id"] as? String) == seg(3) }) { if let a = b["active"] { list[i]["active"] = a } }
            doctors[0]["branches"] = list
            return try out(["branches": list])
        case ("GET", "clinic", "qr"):
            _ = try doctorFor()
            return try out(["url": "https://sehhati.iq/d/d1", "size": 0, "bits": "", "scans": ["total": 0, "week": 0]])

        // ── admin ──
        case ("GET", "admin", "doctors"):
            try admin()
            if !seg(3).isEmpty, seg(4) == "documents" { return try out(["documents": seg(3) == "d1" ? docs : [J]()]) }
            let rows: [J] = doctors.map { ["id": $0["id"] ?? "", "name": $0["name"] ?? "", "specialty": $0["specialty"] ?? "", "status": $0["status"] ?? "", "verified": false, "isDemo": true, "phone": $0["id"] as? String == "d1" ? "+9647701234567" : NSNull(), "photoUrl": $0["photoUrl"] ?? NSNull()] }
            var counts: J = [:]; for r in rows { let s = r["status"] as? String ?? ""; counts[s] = (counts[s] as? Int ?? 0) + 1 }
            return try out(["doctors": rows, "counts": counts])
        case ("PUT", "admin", "doctors") where seg(4) == "photo", ("DELETE", "admin", "doctors") where seg(4) == "photo":
            try admin()
            guard let i = doctors.firstIndex(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_doctor", "الطبيب مو موجود") }
            if method == "DELETE" { photos[seg(3)] = nil; doctors[i]["photoUrl"] = NSNull(); addAudit(actor(), "admin.doctor.photo.delete", seg(3)); return try out(["photoUrl": NSNull()]) }
            let raw = b["photo"] as? String ?? ""
            guard raw.hasPrefix("data:image/jpeg;base64,") || raw.hasPrefix("data:image/png;base64,"), let comma = raw.firstIndex(of: ","),
                  let data = Data(base64Encoded: String(raw[raw.index(after: comma)...])), data.count > 2_000 else { throw fail(415, "bad_photo", "اختار صورة بصيغة JPG أو PNG") }
            guard data.count <= 600_000 else { throw fail(413, "photo_too_large", "الصورة كبيرة. اختار صورة أصغر") }
            photos[seg(3)] = data
            let url = "/api/doctors/\(seg(3))/photo?v=\(Int(now))"
            doctors[i]["photoUrl"] = url
            addAudit(actor(), "admin.doctor.photo.set", seg(3))
            return try out(["photoUrl": url])
        case ("POST", "admin", "doctors"):
            try admin()
            if seg(3).isEmpty {
                let ph = try normalize(b["phone"])
                if users[ph] != nil { throw fail(409, "phone_in_use", "هالرقم مستخدم لحساب ثاني") }
                let id = next("d")
                var d = doctors[0]
                d["id"] = id; d["name"] = b["fullName"] ?? ""; d["specialty"] = b["specialty"] ?? ""; d["status"] = "pending"; d["feeIqd"] = b["feeIqd"] ?? 25000; d["bio"] = b["bio"] ?? ""
                doctors.append(d)
                users[ph] = ["id": next("u"), "phone": ph, "role": "doctor", "fullName": b["fullName"] ?? "", "doctorId": id, "doctorStatus": "pending"]
                addAudit(actor(), "admin.doctor.create", id)
                return try out(["doctor": ["id": id]])
            }
            guard let i = doctors.firstIndex(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_doctor", "الطبيب مو موجود") }
            let to = b["status"] as? String ?? ""
            if ["suspended", "archived"].contains(to), (b["note"] as? String ?? "").count < 3 { throw fail(422, "note_required", "اكتب السبب") }
            doctors[i]["status"] = to
            addAudit(actor(), "admin.doctor.\(to)", seg(3))
            return try out(["doctor": ["id": seg(3), "status": to]])
        case ("POST", "admin", "documents"):
            try admin()
            if let i = docs.firstIndex(where: { ($0["id"] as? String) == seg(3) }) { docs[i]["status"] = b["status"] ?? "pending"; docs[i]["note"] = b["note"] ?? "" }
            return try out(["documents": docs])
        case ("GET", "admin", "documents"): try admin(); throw fail(404, "trial", "صورة الوثيقة تنحفظ على الخادم بس")
        case ("GET", "admin", "approvals"):
            try admin()
            return try out(["doctors": doctors.filter { ($0["status"] as? String) == "pending" }.map { ["id": $0["id"] ?? "", "name": $0["name"] ?? "", "specialty": $0["specialty"] ?? ""] as J }])
        case ("GET", "admin", "patients"):
            try admin()
            let pts = users.values.filter { ($0["role"] as? String) == "patient" }
            if !seg(3).isEmpty {
                guard let u = pts.first(where: { ($0["id"] as? String) == seg(3) }) else { throw fail(404, "no_patient", "الحساب مو موجود") }
                let ap: [J] = appts.filter { ($0["patientPhone"] as? String) == (u["phone"] as? String) }.map { ["id": $0["id"] ?? "", "day": $0["day"] ?? "", "startMin": $0["startMin"] ?? 0, "status": $0["status"] ?? "", "doctor": apptView($0)["doctorName"] ?? ""] }
                return try out(["patient": adminPatient(u), "appointments": ap, "notes": crm[seg(3)] ?? []])
            }
            let q = qs["q"] ?? ""
            let list: [J] = pts.filter { q.isEmpty || ($0["fullName"] as? String ?? "").contains(q) || ($0["phone"] as? String ?? "").contains(q) }.map(adminPatient)
            return try out(["total": pts.count, "patients": list])
        case ("POST", "admin", "patients"):
            try admin()
            let id = seg(3)
            guard let key = users.first(where: { ($0.value["id"] as? String) == id })?.key else { throw fail(404, "no_patient", "الحساب مو موجود") }
            if seg(4) == "status" {
                guard (b["reason"] as? String ?? "").count >= 3 else { throw fail(422, "reason_required", "اكتب السبب") }
                users[key]?["status"] = b["status"]
                crm[id, default: []].insert(["id": seq + 1, "body": "\((b["status"] as? String) == "suspended" ? "إيقاف الحساب" : "إرجاع الحساب"): \(b["reason"] ?? "")", "at": now, "by": me?["fullName"] ?? ""], at: 0)
            } else {
                crm[id, default: []].insert(["id": seq + 1, "body": b["body"] ?? "", "at": now, "by": me?["fullName"] ?? ""], at: 0)
            }
            seq += 1
            let u = users[key]!
            return try out(["patient": adminPatient(u), "appointments": [J](), "notes": crm[id] ?? []])
        case ("GET", "admin", "analytics"):
            try admin()
            let days: [J] = (0..<14).reversed().map { i in
                let d = Fmt.addDays(Fmt.today, -i)
                return ["day": d, "bookings": appts.filter { ($0["day"] as? String) == d }.count, "visits": d == Fmt.today ? visits.filter { ($0["status"] as? String) == "completed" }.count : 0, "patients": 0]
            }
            return try out(["days": days, "totals": ["patients": users.values.filter { ($0["role"] as? String) == "patient" }.count, "activeDoctors": doctors.filter { ($0["status"] as? String) == "active" }.count,
                                                     "pendingDoctors": doctors.filter { ($0["status"] as? String) == "pending" }.count, "bookings": appts.count, "visits": visits.count, "cancelled": appts.filter { ($0["status"] as? String) == "cancelled" }.count],
                            "bySpecialty": Dictionary(grouping: appts, by: { apptView($0)["specialty"] as? String ?? "" }).map { ["label": $0.key, "n": $0.value.count] as J },
                            "topDoctors": Dictionary(grouping: appts, by: { apptView($0)["doctorName"] as? String ?? "" }).map { ["label": $0.key, "n": $0.value.count] as J }])
        case ("GET", "admin", "finance"):
            try admin()
            let t = dayLedger(Fmt.today)["totals"] as? J ?? [:]
            return try out(["clinics": [["id": "d1", "name": "د. علي حسن", "specialty": "باطنية", "income": t["income"] ?? 0, "expenses": t["expenses"] ?? 0, "net": t["net"] ?? 0, "visits": visits.filter { ($0["status"] as? String) == "completed" }.count] as J],
                            "totals": ["income": t["income"] ?? 0, "expenses": t["expenses"] ?? 0, "net": t["net"] ?? 0, "visits": visits.filter { ($0["status"] as? String) == "completed" }.count]])
        case ("GET", "admin", "security"):
            try admin()
            let bad = audit.filter { ($0["ok"] as? Int) == 0 }
            return try out(["stats": ["wrongCodes": ["day": 0, "week": 0], "codeLimits": ["day": 0, "week": 0], "blockedLogins": ["day": 0, "week": 0], "deniedAccess": ["day": bad.count, "week": bad.count]],
                            "sessions": [["role": me?["role"] ?? "", "n": 1] as J], "events": bad.map { ["at": $0["at"] ?? 0, "actor": $0["actor"] ?? "", "action": $0["action"] ?? ""] as J }, "suspended": 0, "demoCodes": true])
        case ("GET", "admin", "roles"):
            try admin()
            return try out(["roles": roles, "admins": [["id": "u_owner", "phone": "+9647700000000", "fullName": "مالك المنصة (تجريبي)", "owner": true, "status": "active", "roleName": "مالك المنصة"] as J]])
        case ("POST", "admin", "roles"):
            try admin()
            roles.append(["id": next("ar"), "name": b["name"] ?? "", "perms": b["perms"] ?? [String](), "members": 0])
            return try out(["roles": roles, "admins": [J]()])
        case ("GET", "admin", "audit"):
            try admin()
            return try out(["entries": audit])
        default:
            throw fail(404, "not_found", "هالقسم يحتاج الخادم الحقيقي")
        }
    }

    private func adminPatient(_ u: J) -> J {
        ["id": u["id"] ?? "", "fullName": u["fullName"] ?? "", "phone": u["phone"] ?? "", "status": u["status"] ?? "active", "age": 30,
         "bookings": appts.filter { ($0["patientPhone"] as? String) == (u["phone"] as? String) }.count, "noShows": 0, "createdAt": u["createdAt"] ?? now]
    }

    /// Home shortcuts and what each needs ("doctor" = the doctor himself). Same list as the server.
    static let homeActions: [(String, String)] = [
        ("book", "appointments"), ("walk_in", "queue"), ("call_next", "queue"), ("add_patient", "patients"), ("patients", "patients"),
        ("new_rx", "doctor"), ("new_note", "doctor"), ("upload_rx", "doctor"), ("add_income", "ledger"), ("add_expense", "ledger"),
        ("reports", "reports"), ("schedule", "schedule"), ("display", "queue"),
    ]
    /// The doctor's home, worked out like the server does: counts, money written down today, today's timeline, rule alerts.
    private func home() throws -> J {
        let did = try doctorFor(); try needPerm("queue")
        let isDoctor = try role() == "doctor"
        let perms = isDoctor ? ["queue", "appointments", "patients", "ledger", "ledger_close", "reports", "schedule"] : ((me?["staff"] as? J)?["perms"] as? [String] ?? [])
        let can = { (p: String) in perms.contains(p) }
        let today = Fmt.today, nowMin = Fmt.nowMin()
        let mine = appts.filter { ($0["doctorId"] as? String) == did }
        let todays = mine.filter { ($0["day"] as? String) == today }
        func st(_ x: J) -> String { x["status"] as? String ?? "" }
        let counts: J = [
            "todayAppointments": todays.filter { ["pending", "confirmed", "completed"].contains(st($0)) }.count,
            "needConfirmation": mine.filter { st($0) == "pending" }.count,
            "waiting": visits.filter { st($0) == "waiting" }.count,
            "inConsultation": visits.filter { st($0) == "in_consultation" }.count,
            "seenToday": visits.filter { st($0) == "completed" }.count,
            "cancelledToday": todays.filter { st($0) == "cancelled" }.count,
            "noShowToday": todays.filter { st($0) == "no_show" }.count + visits.filter { st($0) == "no_show" }.count,
            "newPatientsToday": cpatients.filter { ($0["createdAt"] as? Double ?? 0) >= now - Double(nowMin) * 60_000 }.count,
            "followupsToday": todays.filter { ($0["kind"] as? String) == "followup" && ["pending", "confirmed", "completed"].contains(st($0)) }.count,
        ]
        let timeline: [J] = todays.filter { ["pending", "confirmed", "completed", "no_show"].contains(st($0)) }
            .sorted { ($0["startMin"] as? Int ?? 0) < ($1["startMin"] as? Int ?? 0) }
            .map { a in
                let v = visits.first { ($0["appointmentId"] as? String) == (a["id"] as? String) }
                return ["id": a["id"] ?? "", "startMin": a["startMin"] ?? 0, "kind": a["kind"] ?? "new", "status": st(a), "source": a["source"] ?? "app",
                        "patientId": a["clinicPatientId"] ?? NSNull(), "patientName": a["patientName"] ?? "", "arrival": v?["status"] ?? NSNull(), "ticket": v?["ticket"] ?? NSNull()]
            }
        var alerts: [J] = []
        let long = visits.filter { st($0) == "waiting" && ($0["arrivedAt"] as? Double ?? now) <= now - 30 * 60_000 }
        if can("queue"), let first = long.first {
            alerts.append(["kind": "waiting_long", "level": "warn", "count": long.count,
                           "text": long.count == 1 ? "رقم \(first["ticket"] ?? 0) ينتظر من \(Int((now - (first["arrivedAt"] as? Double ?? now)) / 60_000)) دقيقة" : "\(long.count) مرضى ينتظرون من أكثر من نص ساعة"])
        }
        if can("appointments") {
            let late = timeline.filter { ($0["status"] as? String) == "confirmed" && $0["arrival"] is NSNull && ($0["startMin"] as? Int ?? 0) <= nowMin - 15 }
            if let l = late.first { alerts.append(["kind": "not_arrived", "level": "warn", "count": late.count, "text": late.count == 1 ? "\(l["patientName"] ?? "مريض") ما وصل لموعد \(Fmt.time(l["startMin"] as? Int ?? 0))" : "\(late.count) مواعيد فات وقتها وأصحابها ما وصلوا"]) }
            if let s = timeline.first(where: { ($0["status"] as? String) == "confirmed" && $0["arrival"] is NSNull && ($0["startMin"] as? Int ?? 0) > nowMin && ($0["startMin"] as? Int ?? 0) <= nowMin + 30 }) {
                alerts.append(["kind": "next_soon", "level": "info", "text": "الموعد الجاي \(Fmt.time(s["startMin"] as? Int ?? 0)): \(s["patientName"] ?? "مريض")"])
            }
        }
        if (schedule["paused"] as? Bool) == true { alerts.append(["kind": "paused", "level": "info", "text": "الحجز من التطبيق موقّف هسه"]) }
        let allowed = Self.homeActions.filter { $0.1 == "doctor" ? isDoctor : can($0.1) }.map(\.0)
        let p = prefs[me?["phone"] as? String ?? ""] ?? [:]
        let chosen = (p["home.actions"] as? [String]) ?? ["book", "walk_in", "call_next", "add_patient", "new_rx", "add_expense", "patients", "reports"]
        let t = (dayLedger(today)["totals"] as? J) ?? [:]
        return ["doctor": ["id": did, "name": "د. علي حسن", "specialty": "باطنية", "paused": schedule["paused"] ?? false], "today": today, "nowMin": nowMin,
                "counts": counts, "money": can("ledger") ? t : NSNull(), "timeline": timeline, "alerts": alerts,
                "actions": chosen.filter(allowed.contains), "available": allowed, "hidden": p["home.hidden"] ?? []]
    }

    private func dayLedger(_ raw: String) -> J {
        let day = raw.isEmpty ? Fmt.today : raw
        let rows = ledger.filter { ($0["day"] as? String) == day }
        let voided = Set(rows.compactMap { $0["voids"] as? String })
        let income = rows.filter { ($0["kind"] as? String) == "income" }.reduce(0) { $0 + ($1["amount"] as? Int ?? 0) }
        let expenses = rows.filter { ($0["kind"] as? String) == "expense" }.reduce(0) { $0 + ($1["amount"] as? Int ?? 0) }
        let charged = Set(rows.filter { ($0["voids"] is NSNull || $0["voids"] == nil) && !voided.contains($0["id"] as? String ?? "") }.compactMap { $0["visitId"] as? String })
        let unpaid: [J] = day == Fmt.today ? visits.filter { ($0["status"] as? String) == "completed" && !charged.contains($0["id"] as? String ?? "") }.map {
            ["visitId": $0["id"] ?? "", "ticket": $0["ticket"] ?? 0, "patientName": (visitView($0)["patient"] as? J)?["fullName"] ?? ""]
        } : []
        return ["day": day, "today": Fmt.today, "defaultFee": 25000, "totals": ["income": income, "expenses": expenses, "net": income - expenses],
                "closed": closures[day] ?? NSNull(), "entries": rows.map { var e = $0; e["voided"] = voided.contains(e["id"] as? String ?? ""); return e }, "unpaidVisits": unpaid]
    }
}
