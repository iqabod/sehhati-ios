import SwiftUI

// Views used by both apps (patients and doctors).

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
                ReadableScroll {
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
        .onAppear { app.clearBadge() }
        .onDisappear { Task { let _: OK? = try? await app.api.post("/api/notifications/read") } }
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

