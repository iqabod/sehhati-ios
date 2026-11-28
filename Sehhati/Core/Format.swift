import Foundation

// MARK: - Language

enum Lang: String, CaseIterable { case ar, en }

/// The app's language. Patient screens are in Arabic and English; clinic and admin screens stay Arabic.
enum L10n {
    nonisolated(unsafe) static var lang: Lang = .ar
}

/// The Arabic text is the key: `L("احجز")` gives the English when English is on, the Arabic otherwise.
/// `{name}` placeholders are filled from `args`.
func L(_ ar: String, _ args: [String: CustomStringConvertible] = [:]) -> String {
    var s = L10n.lang == .en ? (EN[ar] ?? ar) : ar
    for (k, v) in args { s = s.replacingOccurrences(of: "{\(k)}", with: v.description) }
    return s
}
var isEn: Bool { L10n.lang == .en }

// MARK: - Dates and times (Iraqi Arabic names, Baghdad time)

enum Fmt {
    static let daysAr = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
    static let daysEn = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    static let monthsAr = ["كانون الثاني", "شباط", "آذار", "نيسان", "أيار", "حزيران", "تموز", "آب", "أيلول", "تشرين الأول", "تشرين الثاني", "كانون الأول"]
    static let monthsEn = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        return c
    }()

    static func date(_ iso: String) -> Date {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return Date() }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) ?? Date()
    }
    static func iso(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }
    static var today: String { iso(Date()) }
    static func addDays(_ iso: String, _ n: Int) -> String { Fmt.iso(cal.date(byAdding: .day, value: n, to: date(iso)) ?? Date()) }
    static func weekday(_ iso: String) -> Int { cal.component(.weekday, from: date(iso)) - 1 } // 0 = Sunday
    static func dayName(_ i: Int) -> String { (isEn ? daysEn : daysAr)[i % 7] }

    static func longDate(_ iso: String) -> String {
        let d = date(iso)
        let c = cal.dateComponents([.day, .month], from: d)
        return "\(dayName(weekday(iso))) \(c.day ?? 1) \((isEn ? monthsEn : monthsAr)[(c.month ?? 1) - 1])"
    }
    static func fullDate(_ iso: String) -> String {
        let c = cal.dateComponents([.day, .month, .year], from: date(iso))
        return "\(c.day ?? 1) \((isEn ? monthsEn : monthsAr)[(c.month ?? 1) - 1]) \(c.year ?? 2000)"
    }
    static func relativeDay(_ iso: String) -> String {
        if iso == today { return isEn ? "Today" : "اليوم" }
        if iso == addDays(today, 1) { return isEn ? "Tomorrow" : "باچر" }
        if iso == addDays(today, -1) { return isEn ? "Yesterday" : "أمس" }
        return dayName(weekday(iso))
    }
    /// minutes since midnight → "6:15 PM" / "6:15 م"
    static func time(_ min: Int) -> String {
        var h = min / 60; let m = min % 60
        let pm = h >= 12
        if h > 12 { h -= 12 }
        if h == 0 { h = 12 }
        return String(format: "%d:%02d ", h, m) + (isEn ? (pm ? "PM" : "AM") : (pm ? "م" : "ص"))
    }
    static func hm(_ min: Int) -> String { String(format: "%02d:%02d", min / 60, min % 60) }
    static func minutes(_ hm: String) -> Int? {
        let p = hm.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2, p[0] < 24, p[1] < 60 else { return nil }
        return p[0] * 60 + p[1]
    }
    static func dateAt(_ iso: String, _ min: Int) -> String { "\(longDate(iso)) \(isEn ? "at" : "الساعة") \(time(min))" }

    /// A moment in milliseconds → "اليوم 9:05 ص" or "السبت 28 تشرين الثاني · 9:05 ص"
    static func stamp(_ ms: Double) -> String {
        let d = Date(timeIntervalSince1970: ms / 1000)
        let c = cal.dateComponents([.hour, .minute], from: d)
        let min = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let day = iso(d)
        let rel = relativeDay(day)
        if day == today || day == addDays(today, -1) { return "\(rel) \(time(min))" }
        return "\(longDate(day)) · \(time(min))"
    }
    static func nowMin() -> Int { let c = cal.dateComponents([.hour, .minute], from: Date()); return (c.hour ?? 0) * 60 + (c.minute ?? 0) }

    /// 25000 → "25,000 د.ع" / "25,000 IQD"
    static func money(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_US")
        let s = f.string(from: NSNumber(value: abs(n))) ?? "\(abs(n))"
        return (n < 0 ? "−" : "") + s + (isEn ? " IQD" : " د.ع")
    }

    static func hours(days: [Bool], from: Int, to: Int) -> String {
        let on = days.enumerated().filter { $0.element }.map { $0.offset }
        let daysText: String
        if on.count == 7 { daysText = isEn ? "Every day" : "كل يوم" }
        else if on.isEmpty { daysText = isEn ? "No working days" : "ماكو دوام" }
        else if on.count == 6, let off = days.firstIndex(of: false) { daysText = isEn ? "Every day except \(dayName(off))" : "كل الأيام عدا \(dayName(off))" }
        else { daysText = [6, 0, 1, 2, 3, 4, 5].filter { days[$0] }.map { dayName($0) }.joined(separator: isEn ? ", " : "، ") }
        return "\(daysText) · " + (isEn ? "\(time(from)) to \(time(to))" : "من \(time(from)) إلى \(time(to))")
    }

    /// "+9647701234567" → "+964 770 123 4567"
    static func phone(_ e164: String?) -> String {
        guard let p = e164, p.hasPrefix("+964"), p.count == 14 else { return e164 ?? "" }
        let d = Array(p.dropFirst(4))
        return "+964 \(String(d[0..<3])) \(String(d[3..<6])) \(String(d[6..<10]))"
    }
}
