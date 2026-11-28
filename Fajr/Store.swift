import Foundation
import SwiftUI

enum VerifyMode: String, CaseIterable, Codable {
    case anyFaucet, registered, steps
    var arabic: String {
        switch self {
        case .anyFaucet: "أي حنفية أو حوض"
        case .registered: "مكان مسجّل"
        case .steps: "تمشي ٣٠ خطوة"
        }
    }
}

enum WakeKind: String, Codable { case fajr, qiyam
    var arabic: String { self == .fajr ? "الفجر" : "قيام الليل" }
}

enum MushafTheme: String, CaseIterable, Codable { case white, cream, night }

struct AdhanSound: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let note: String
    var file: String { "adhan_\(id).caf" }
}

/// كل إعدادات التطبيق في مكان واحد
enum Store {
    static let d = UserDefaults.standard

    static func bool(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }
    static func str(_ k: String, _ def: String) -> String { d.string(forKey: k) ?? def }

    static var latitude: Double? {
        get { d.object(forKey: "lat") as? Double }
        set { d.set(newValue, forKey: "lat") }
    }
    static var longitude: Double? {
        get { d.object(forKey: "lng") as? Double }
        set { d.set(newValue, forKey: "lng") }
    }
    static var placeName: String {
        get { str("placeName", "") }
        set { d.set(newValue, forKey: "placeName") }
    }
    static var countryCode: String {
        get { str("country", "EG") }
        set { d.set(newValue, forKey: "country") }
    }
    /// "auto" أو اسم طريقة
    static var methodChoice: String {
        get { str("method", "auto") }
        set { d.set(newValue, forKey: "method") }
    }
    static var method: CalcMethod {
        if let m = CalcMethod(rawValue: methodChoice) { return m }
        return countryCode == "SA" ? .ummAlQura : .egypt
    }

    static func isEnabled(_ p: Prayer) -> Bool { bool("on_\(p.rawValue)", true) }
    static func setEnabled(_ p: Prayer, _ v: Bool) { d.set(v, forKey: "on_\(p.rawValue)") }

    static var preAlert3: Bool { get { bool("pre3", true) } set { d.set(newValue, forKey: "pre3") } }
    static var preFajr10: Bool { get { bool("preFajr", true) } set { d.set(newValue, forKey: "preFajr") } }
    static var fajrPhoto: Bool { get { bool("fajrPhoto", true) } set { d.set(newValue, forKey: "fajrPhoto") } }

    static var qiyamOn: Bool { get { bool("qiyamOn", false) } set { d.set(newValue, forKey: "qiyamOn") } }
    static var qiyamAuto: Bool { get { bool("qiyamAuto", true) } set { d.set(newValue, forKey: "qiyamAuto") } }
    /// دقائق من نص الليل
    static var qiyamMinutes: Int { get { d.object(forKey: "qiyamMin") as? Int ?? 180 } set { d.set(newValue, forKey: "qiyamMin") } }
    static var qiyamPhoto: Bool { get { bool("qiyamPhoto", false) } set { d.set(newValue, forKey: "qiyamPhoto") } }

    static var verifyMode: VerifyMode {
        get { VerifyMode(rawValue: str("verifyMode", "anyFaucet")) ?? .anyFaucet }
        set { d.set(newValue.rawValue, forKey: "verifyMode") }
    }

    static var fajrSound: String { get { str("fajrSound", "jazi") } set { d.set(newValue, forKey: "fajrSound") } }
    static var otherSound: String { get { str("otherSound", "jazi") } set { d.set(newValue, forKey: "otherSound") } }

    static var fontScale: Double { get { d.object(forKey: "fontScale") as? Double ?? 1.0 } set { d.set(newValue, forKey: "fontScale") } }
    static var mushafTheme: MushafTheme {
        get { MushafTheme(rawValue: str("mTheme", "cream")) ?? .cream }
        set { d.set(newValue.rawValue, forKey: "mTheme") }
    }
    static var lastPage: Int { get { d.object(forKey: "lastPage") as? Int ?? 1 } set { d.set(newValue, forKey: "lastPage") } }
    static var bookmarks: [Int] { get { d.array(forKey: "bookmarks") as? [Int] ?? [] } set { d.set(newValue, forKey: "bookmarks") } }

    // حالة المنبهات اللي محتاجة صورة
    static func verifiedAt(_ k: WakeKind) -> Date? { d.object(forKey: "verified_\(k.rawValue)") as? Date }
    static func setVerified(_ k: WakeKind) { d.set(Date(), forKey: "verified_\(k.rawValue)") }
    static func recentlyVerified(_ k: WakeKind) -> Bool {
        verifiedAt(k).map { Date().timeIntervalSince($0) < 3 * 3600 } ?? false
    }
    static var pendingVerify: WakeKind? {
        get { WakeKind(rawValue: str("pendingVerify", "")) }
        set { d.set(newValue?.rawValue ?? "", forKey: "pendingVerify") }
    }
    static var activeWake: WakeKind? {
        get {
            guard let at = d.object(forKey: "activeWakeAt") as? Date, Date().timeIntervalSince(at) < 2 * 3600 else { return nil }
            return WakeKind(rawValue: str("activeWake", ""))
        }
        set {
            d.set(newValue?.rawValue ?? "", forKey: "activeWake")
            d.set(newValue == nil ? nil : Date(), forKey: "activeWakeAt")
        }
    }

    static let sounds: [AdhanSound] = {
        guard let url = Bundle.main.url(forResource: "sounds", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([AdhanSound].self, from: data) else {
            return [AdhanSound(id: "jazi", name: "محمد جازي", note: "من «حي على الصلاة»")]
        }
        return list.filter { Bundle.main.url(forResource: "adhan_\($0.id)", withExtension: "caf") != nil }
    }()
    static func soundName(_ id: String) -> String { sounds.first { $0.id == id }?.name ?? "محمد جازي" }
}

extension Color {
    static let night = Color(red: 0.055, green: 0.10, blue: 0.17)
    static let card = Color(red: 0.086, green: 0.15, blue: 0.24)
    static let card2 = Color(red: 0.11, green: 0.20, blue: 0.33)
    static let gold = Color(red: 0.91, green: 0.76, blue: 0.48)
    static let muted = Color(red: 0.66, green: 0.71, blue: 0.78)
    static let ink = Color(red: 0.96, green: 0.94, blue: 0.90)
}
