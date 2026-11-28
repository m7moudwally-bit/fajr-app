import Foundation
import AlarmKit
import AppIntents
import SwiftUI
import UserNotifications

struct PrayerAlarmData: AlarmMetadata {
    var kind: String
}

@MainActor
final class AlarmService {
    static let shared = AlarmService()
    let manager = AlarmManager.shared
    let daysAhead = 4

    func requestAuthorization() async -> Bool {
        do {
            switch manager.authorizationState {
            case .authorized: return true
            case .denied: return false
            default: return try await manager.requestAuthorization() == .authorized
            }
        } catch { return false }
    }

    func cancelAll() {
        for a in (try? manager.alarms) ?? [] { try? manager.cancel(id: a.id) }
    }

    var calculator: PrayerCalculator? {
        guard let lat = Store.latitude, let lng = Store.longitude else { return nil }
        return PrayerCalculator(latitude: lat, longitude: lng, method: Store.method)
    }

    /// يمسح كل المنبهات ويجدول الأيام الجاية من الأول
    func rescheduleAll() async {
        guard let calc = calculator, await requestAuthorization() else { return }
        // منبه فجر/قيام لسه شغال ومستني إثبات: متلغيش تكراراته
        if let k = Store.activeWake, !Store.recentlyVerified(k) { return }
        cancelAll()
        let now = Date()
        let cal = Calendar.current
        for off in 0..<daysAhead {
            let day = cal.date(byAdding: .day, value: off, to: now)!
            let t = calc.times(for: day)
            for p in Prayer.five where Store.isEnabled(p) {
                guard let time = t[p] else { continue }
                if time > now { await schedule(Self.prayerConfig(p, at: time)) }
                if Store.preAlert3 {
                    let pre = time.addingTimeInterval(-3 * 60)
                    if pre > now { await schedule(Self.preConfig(p, at: pre)) }
                }
                if p == .fajr && Store.preFajr10 {
                    let pre = time.addingTimeInterval(-10 * 60)
                    if pre > now { await schedule(Self.simpleConfig(title: "باقي ١٠ دقايق على الفجر", kind: "prefajr", sound: "pre_fajr10.caf", at: pre)) }
                }
            }
            if Store.qiyamOn {
                let q: Date
                if Store.qiyamAuto {
                    q = calc.qiyam(after: cal.date(byAdding: .day, value: -1, to: day)!)
                } else {
                    let start = cal.startOfDay(for: day)
                    q = start.addingTimeInterval(Double(Store.qiyamMinutes) * 60)
                }
                if q > now { await schedule(Self.wakeConfig(.qiyam, at: q)) }
            }
        }
    }

    func schedule(_ c: AlarmManager.AlarmConfiguration<PrayerAlarmData>) async {
        _ = try? await manager.schedule(id: UUID(), configuration: c)
    }

    // MARK: - أنواع المنبهات

    static func attributes(_ alert: AlarmPresentation.Alert, kind: String, tint: Color = .green) -> AlarmAttributes<PrayerAlarmData> {
        AlarmAttributes<PrayerAlarmData>(presentation: AlarmPresentation(alert: alert), metadata: PrayerAlarmData(kind: kind), tintColor: tint)
    }

    static func prayerConfig(_ p: Prayer, at date: Date) -> AlarmManager.AlarmConfiguration<PrayerAlarmData> {
        if p == .fajr && Store.fajrPhoto { return wakeConfig(.fajr, at: date) }
        let sound = AdhanSound(id: p == .fajr ? Store.fajrSound : Store.otherSound, name: "", note: "").file
        return simpleConfig(title: "حان الآن موعد أذان \(p.arabic)", kind: p.rawValue, sound: sound, at: date)
    }

    static func preConfig(_ p: Prayer, at date: Date) -> AlarmManager.AlarmConfiguration<PrayerAlarmData> {
        simpleConfig(title: "اقتربت صلاة \(p.arabic)", kind: "pre_\(p.rawValue)", sound: "pre_\(p.rawValue).caf", at: date, tint: .orange)
    }

    static func simpleConfig(title: String, kind: String, sound: String, at date: Date, tint: Color = .green) -> AlarmManager.AlarmConfiguration<PrayerAlarmData> {
        let stop = AlarmButton(text: "إيقاف", textColor: .white, systemImageName: "stop.fill")
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title), stopButton: stop)
        return .alarm(schedule: .fixed(date), attributes: attributes(alert, kind: kind, tint: tint),
                      stopIntent: nil, secondaryIntent: nil, sound: .named(sound))
    }

    /// منبه ميقفش غير بالصورة أو الخطوات
    static func wakeConfig(_ k: WakeKind, at date: Date) -> AlarmManager.AlarmConfiguration<PrayerAlarmData> {
        let needsProof = k == .fajr ? Store.fajrPhoto : Store.qiyamPhoto
        let title = k == .fajr ? "الصلاة خير من النوم" : "قيام الليل"
        let soundId = k == .fajr ? Store.fajrSound : Store.otherSound
        let sound = AdhanSound(id: soundId, name: "", note: "").file
        if !needsProof {
            return simpleConfig(title: title, kind: k.rawValue, sound: sound, at: date)
        }
        let snooze = AlarmButton(text: "غفوة", textColor: .white, systemImageName: "zzz")
        let proof = AlarmButton(text: Store.verifyMode == .steps ? "امشي عشان يقف" : "صوّر عشان يقف", textColor: .white,
                                systemImageName: Store.verifyMode == .steps ? "figure.walk" : "camera.fill")
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title), stopButton: snooze,
                                            secondaryButton: proof, secondaryButtonBehavior: .custom)
        return .alarm(schedule: .fixed(date), attributes: attributes(alert, kind: k.rawValue),
                      stopIntent: WakeSnoozeIntent(kind: k.rawValue), secondaryIntent: OpenProofIntent(kind: k.rawValue),
                      sound: .named(sound))
    }

    nonisolated static func scheduleRepeat(_ k: WakeKind, after seconds: TimeInterval) async {
        let c = await MainActor.run { wakeConfig(k, at: Date().addingTimeInterval(seconds)) }
        _ = try? await AlarmManager.shared.schedule(id: UUID(), configuration: c)
    }

    /// بعد الإثبات: نلغي التكرارات ونجدول من جديد
    func verified(_ k: WakeKind) async {
        Store.setVerified(k)
        Store.activeWake = nil
        Store.pendingVerify = nil
        await rescheduleAll()
    }
}

/// «غفوة»: لو مفيش إثبات، يرجع يرن بعد ٣٠ ثانية
struct WakeSnoozeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "غفوة"
    @Parameter(title: "kind") var kind: String
    init() { kind = "fajr" }
    init(kind: String) { self.kind = kind }
    func perform() async throws -> some IntentResult {
        let k = WakeKind(rawValue: kind) ?? .fajr
        if !Store.recentlyVerified(k) {
            Store.activeWake = k
            await AlarmService.scheduleRepeat(k, after: 30)
        }
        return .result()
    }
}

/// «صوّر / امشي»: يفتح التطبيق على شاشة الإثبات
struct OpenProofIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "إثبات الاستيقاظ"
    static let openAppWhenRun = true
    @Parameter(title: "kind") var kind: String
    init() { kind = "fajr" }
    init(kind: String) { self.kind = kind }
    func perform() async throws -> some IntentResult {
        let k = WakeKind(rawValue: kind) ?? .fajr
        Store.pendingVerify = k
        Store.activeWake = k
        if !Store.recentlyVerified(k) {
            // أمان: لو قفلت التطبيق من غير إثبات يرجع يرن بعد دقيقتين
            await AlarmService.scheduleRepeat(k, after: 120)
        }
        return .result()
    }
}

/// تنبيه قبل انتهاء صلاحية التطبيق
enum ExpiryWatcher {
    static func expirationDate() -> Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let start = text.range(of: "<plist"), let end = text.range(of: "</plist>") else { return nil }
        let xml = Data(text[start.lowerBound..<end.upperBound].utf8)
        let plist = try? PropertyListSerialization.propertyList(from: xml, format: nil) as? [String: Any]
        return plist?["ExpirationDate"] as? Date
    }

    static func scheduleReminder() async {
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        center.removePendingNotificationRequests(withIdentifiers: ["expiry"])
        guard let exp = expirationDate() else { return }
        let fire = exp.addingTimeInterval(-24 * 3600)
        guard fire > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = "تطبيق الفجر محتاج تجديد بكرة"
        content.body = "وصّل الموبايل باللاب وجدده من iloader، وإلا الأذان هيقف."
        content.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        try? await center.add(UNNotificationRequest(identifier: "expiry", content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }
}
