import Foundation

// Shapes returned by the Sehhati server (the same API as the Android and web app).
// Fields the server may leave out are optional, so a newer server never breaks the app.

struct Account: Codable, Equatable {
    let id: String
    let phone: String
    let role: String              // patient | doctor | clinic_staff | admin | super_admin
    var fullName: String
    var gender: String?
    var birthDate: String?
    var doctorId: String?
    var doctorStatus: String?
    var staff: StaffInfo?
    var admin: AdminInfo?

    struct StaffInfo: Codable, Equatable { let title: String; let perms: [String]; let doctorName: String }
    struct AdminInfo: Codable, Equatable { let perms: [String]; let roleName: String }

    var isPatient: Bool { role == "patient" }
    var isClinic: Bool { role == "doctor" || role == "clinic_staff" }
    var isAdmin: Bool { role == "admin" || role == "super_admin" }
    func can(_ perm: String) -> Bool { staff.map { $0.perms.contains(perm) } ?? true }
    func adminCan(_ perm: String) -> Bool { role == "super_admin" || (admin?.perms.contains(perm) ?? false) }
}

struct VerifyResult: Decodable {
    let status: String            // logged_in | needs_profile
    let token: String?
    let expiresAt: Double?
    let user: Account?
    let registrationToken: String?
}
struct SessionResult: Decodable { let token: String?; let expiresAt: Double?; let user: Account }
struct SessionCheck: Decodable { let role: String; let user: Account }

struct Hours: Codable { let days: [Bool]; let fromMin: Int; let toMin: Int; let slotMin: Int; let breaks: [[Int]]? }
struct Branch: Codable, Identifiable, Hashable { let id: String; let name: String; let city: String?; let area: String?; let address: String?; let phone: String?; let active: Bool? }

struct Doctor: Codable, Identifiable, Hashable {
    static func == (a: Doctor, b: Doctor) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
    let id: String
    let name: String
    let gender: String?
    let specialty: String
    let bio: String?
    let yearsExperience: Int?
    let qualification: String?
    let clinicAddress: String?
    let feeIqd: Int
    let hours: Hours
    let isDemo: Bool?
    let verified: Bool?
    let branches: [Branch]?
    var photoUrl: String? = nil
    var area: String? = nil
}
struct DoctorList: Decodable { let doctors: [Doctor]; let specialties: [String]?; let areas: [String]? }
struct DoctorOne: Decodable { let doctor: Doctor }
struct Slots: Decodable {
    let taken: [String: [Int]]
    let closed: [String: String]?
    let paused: Bool?
    struct Now: Decodable { let day: String; let min: Int }
    let now: Now?
}

struct Appointment: Codable, Identifiable {
    let id: String
    let doctorId: String
    let doctorName: String?
    let specialty: String?
    let day: String
    let startMin: Int
    var status: String
    let source: String?
    var kind: String? = nil
    let reason: String?
    let patientName: String?
    let patientPhone: String?
    let branch: String?
    struct Moved: Codable { let day: String; let startMin: Int }
    let movedFrom: Moved?
}
struct Appointments: Decodable { let appointments: [Appointment] }
struct AppointmentOne: Decodable { let appointment: Appointment }

struct Note: Codable, Identifiable { let id: Int; let title: String; let body: String; let at: Double; let read: Bool }
struct Notes: Decodable { let notifications: [Note] }

struct Turn: Codable, Identifiable {
    var id: String { visitId }
    let visitId: String; let doctorName: String; let ticket: Int; let status: String; let ahead: Int; let nowServing: Int?; let waitMin: Int
}
struct Turns: Decodable { let turns: [Turn] }

struct RxItem: Codable, Hashable { var name: String; var dose: String; var frequency: String; var duration: String; var note: String }
struct Prescription: Codable, Identifiable {
    let id: String; let number: Int; let kind: String; let status: String; let items: [RxItem]; let notes: String
    let createdAt: Double; let cancelReason: String?; let doctorName: String?; let specialty: String?
}
struct Prescriptions: Decodable { let prescriptions: [Prescription] }
struct LinkResult: Decodable { let url: String }

// Clinic
struct Dashboard: Decodable {
    struct D: Decodable { let id: String; let name: String; let status: String; let paused: Bool }
    let doctor: D
    let counts: [String: Int]
}
struct VisitPatient: Codable { let id: String; let fullName: String; let number: Int; let phone: String? }
struct Visit: Codable, Identifiable {
    let id: String; let ticket: Int?; var status: String; let source: String; let reason: String?
    let arrivedAt: Double; let appointmentId: String?; let patient: VisitPatient
}
struct Visits: Decodable { let visits: [Visit] }
struct ClinicPatient: Codable, Identifiable, Hashable {
    static func == (a: ClinicPatient, b: ClinicPatient) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
    let id: String; let number: Int; let fullName: String; let phone: String?; let ageYears: Int?; let birthDate: String?
    let gender: String?; let hasApp: Bool; let visits: Int?; let lastVisit: Double?
}
struct ClinicPatients: Decodable { let patients: [ClinicPatient] }
struct ClinicPatientOne: Decodable { let patient: ClinicPatient }
struct PatientFile: Decodable {
    struct V: Decodable, Identifiable { let id: String; let day: String; let source: String; let reason: String?; let status: String }
    struct A: Decodable, Identifiable { let id: String; let day: String; let start_min: Int; let status: String }
    let patient: ClinicPatient; let visits: [V]; let appointments: [A]
}
struct MedicalNote: Codable, Identifiable {
    let id: String; let version: Int; let createdAt: Double; let complaint: String; let diagnosis: String; let notes: String; let vitals: [String: String]
}
struct NoteVersion: Codable, Identifiable {
    var id: Int { version }
    let version: Int; let complaint: String; let diagnosis: String; let notes: String; let reason: String; let editedAt: Double; let editor: String?
}
struct Records: Decodable { let notes: [MedicalNote]; let prescriptions: [Prescription] }
struct NoteOne: Decodable { let note: MedicalNote }
struct NoteHistory: Decodable { let versions: [NoteVersion] }
struct PrescriptionOne: Decodable { let prescription: Prescription }

struct LedgerEntry: Codable, Identifiable {
    let id: String; let kind: String; let category: String; let label: String; let amount: Int; let note: String
    let patientName: String?; let voids: String?; let voided: Bool; let by: String?; let at: Double
}
struct DayLedger: Decodable {
    struct Totals: Decodable { let income: Int; let expenses: Int; let net: Int }
    struct Closed: Decodable { let income: Int; let expenses: Int; let net: Int; let visits: Int; let closedAt: Double }
    struct Unpaid: Decodable, Identifiable { var id: String { visitId }; let visitId: String; let ticket: Int?; let patientName: String }
    let day: String; let today: String; let defaultFee: Int; let totals: Totals; let closed: Closed?; let entries: [LedgerEntry]; let unpaidVisits: [Unpaid]
}
struct Report: Decodable {
    struct Row: Decodable, Identifiable { var id: String { day }; let day: String; let income: Int; let expenses: Int; let net: Int; let visits: Int; let closed: Bool }
    struct Totals: Decodable { let income: Int; let expenses: Int; let net: Int; let visits: Int; let avgPerVisit: Int }
    struct Cat: Decodable, Identifiable { var id: String { kind + category }; let kind: String; let category: String; let total: Int; let label: String }
    let from: String; let to: String; let rows: [Row]; let totals: Totals; let categories: [Cat]; let openDays: [String]
}
struct Schedule: Codable {
    var workDays: String; var fromMin: Int; var toMin: Int; var slotMin: Int; var breaks: [[Int]]; var dailyCap: Int?; var paused: Bool
    struct Closed: Codable, Identifiable { var id: String { day }; let day: String; let reason: String }
    var closed: [Closed]
}
struct StaffMember: Codable, Identifiable { let id: String; let fullName: String; let phone: String; let title: String; let perms: [String]; let status: String }
struct StaffList: Decodable { let staff: [StaffMember] }
struct Branches: Decodable { let branches: [Branch] }
struct QrInfo: Decodable { struct Scans: Decodable { let total: Int; let week: Int }; let url: String; let scans: Scans }
struct DoctorDoc: Codable, Identifiable { let id: String; let kind: String; let status: String; let note: String; let uploadedAt: Double }
struct MyDocs: Decodable { let status: String; let documents: [DoctorDoc] }
struct Docs: Decodable { let documents: [DoctorDoc] }

// Admin
struct AdminDoctor: Codable, Identifiable { let id: String; let name: String; let specialty: String; var status: String; let verified: Bool; let isDemo: Bool; let phone: String?; var photoUrl: String? = nil }
struct AdminDoctors: Decodable { let doctors: [AdminDoctor]; let counts: [String: Int]? }
struct AdminPatient: Codable, Identifiable { let id: String; let fullName: String; let phone: String; let status: String; let age: Int?; let bookings: Int?; let noShows: Int?; let createdAt: Double }
struct AdminPatients: Decodable { let total: Int; let patients: [AdminPatient] }
struct AdminPatientOne: Decodable {
    struct A: Decodable, Identifiable { let id: String; let day: String; let startMin: Int; let status: String; let doctor: String }
    struct N: Decodable, Identifiable { let id: Int; let body: String; let at: Double; let by: String }
    let patient: AdminPatient; let appointments: [A]; let notes: [N]
}
struct Analytics: Decodable {
    struct Day: Decodable, Identifiable { var id: String { day }; let day: String; let bookings: Int; let visits: Int; let patients: Int }
    struct Label: Decodable, Identifiable { var id: String { label }; let label: String; let n: Int }
    let days: [Day]; let totals: [String: Int]; let bySpecialty: [Label]; let topDoctors: [Label]
}
struct Finance: Decodable {
    struct Clinic: Decodable, Identifiable { let id: String; let name: String; let specialty: String; let income: Int; let expenses: Int; let net: Int; let visits: Int }
    struct Totals: Decodable { let income: Int; let expenses: Int; let net: Int; let visits: Int }
    let clinics: [Clinic]; let totals: Totals
}
struct Security: Decodable {
    struct Stat: Decodable { let day: Int; let week: Int }
    struct Ev: Decodable, Identifiable { var id: String { "\(at)\(action)" }; let at: Double; let actor: String; let action: String }
    struct S: Decodable, Identifiable { var id: String { role }; let role: String; let n: Int }
    let stats: [String: Stat]; let sessions: [S]; let events: [Ev]; let suspended: Int; let demoCodes: Bool
}
struct AdminRoles: Decodable {
    struct R: Decodable, Identifiable { let id: String; let name: String; let perms: [String]; let members: Int }
    struct A: Decodable, Identifiable { let id: String; let phone: String; let fullName: String?; let owner: Bool; let status: String; let roleName: String }
    let roles: [R]; let admins: [A]
}
struct AuditEntry: Decodable, Identifiable { let id: Int; let at: Double; let actor: String; let action: String; let target: String?; let ok: Int }
struct Audit: Decodable { let entries: [AuditEntry] }
struct OK: Decodable {}

/// The clinic home screen (GET /api/doctor/home).
struct ClinicHome: Decodable {
    struct D: Decodable { let id: String; let name: String; let specialty: String?; let paused: Bool }
    struct Money: Decodable { let income: Int; let expenses: Int; let net: Int }
    struct Item: Decodable, Identifiable {
        let id: String; let startMin: Int; let kind: String; let status: String; let source: String
        let patientId: String?; let patientName: String; let arrival: String?; let ticket: Int?
    }
    struct Alert: Decodable, Hashable { let kind: String; let level: String; let text: String; let count: Int? }
    let doctor: D
    let today: String
    let counts: [String: Int]
    let money: Money?
    let timeline: [Item]
    let alerts: [Alert]
    let actions: [String]
    let available: [String]
    let hidden: [String]
}
struct Prefs: Decodable { let prefs: [String: AnyJSON] }
/// Any JSON value, for settings we only pass through.
struct AnyJSON: Decodable { init(from d: Decoder) throws { _ = try? d.singleValueContainer() } }

/// Kinds of visit, as the clinic and the patient see them.
let kindLabels: [String: String] = ["new": "كشف جديد", "followup": "مراجعة", "procedure": "إجراء", "urgent": "مستعجل"]
struct Done: Decodable {}
