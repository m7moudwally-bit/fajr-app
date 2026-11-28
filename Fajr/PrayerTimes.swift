import Foundation

enum Prayer: String, CaseIterable, Codable, Identifiable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha
    var id: String { rawValue }
    var arabic: String {
        switch self {
        case .fajr: "الفجر"
        case .sunrise: "الشروق"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }
    static let five: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]
}

enum CalcMethod: String, CaseIterable, Codable {
    case egypt, ummAlQura
    var arabic: String { self == .egypt ? "الهيئة المصرية" : "أم القرى (السعودية)" }
}

struct DayTimes {
    var times: [Prayer: Date]
    var qiyam: Date      // أول الثلث الأخير من الليلة اللي جاية
}

struct PrayerCalculator {
    let latitude: Double
    let longitude: Double
    let method: CalcMethod

    private func rad(_ d: Double) -> Double { d * .pi / 180 }
    private func deg(_ r: Double) -> Double { r * 180 / .pi }
    private func fix(_ a: Double, _ b: Double) -> Double { let r = a.truncatingRemainder(dividingBy: b); return r < 0 ? r + b : r }

    private func julian(_ y: Int, _ m: Int, _ d: Int) -> Double {
        var y = y, m = m
        if m <= 2 { y -= 1; m += 12 }
        let a = Double(y / 100), b = 2 - a + floor(a / 4)
        return floor(365.25 * Double(y + 4716)) + floor(30.6001 * Double(m + 1)) + Double(d) + b - 1524.5
    }

    private func sun(_ jd: Double) -> (decl: Double, eqt: Double) {
        let d = jd - 2451545.0
        let g = fix(357.529 + 0.98560028 * d, 360)
        let q = fix(280.459 + 0.98564736 * d, 360)
        let l = fix(q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)), 360)
        let e = 23.439 - 0.00000036 * d
        let ra = fix(deg(atan2(cos(rad(e)) * sin(rad(l)), cos(rad(l)))) / 15, 24)
        return (deg(asin(sin(rad(e)) * sin(rad(l)))), q / 15 - ra)
    }

    private func isRamadan(_ date: Date) -> Bool {
        Calendar(identifier: .islamicUmmAlQura).component(.month, from: date) == 9
    }

    func times(for date: Date) -> [Prayer: Date] {
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        var local = Calendar(identifier: .gregorian); local.timeZone = .current
        let c = local.dateComponents([.year, .month, .day], from: date)
        let jd = julian(c.year!, c.month!, c.day!) - longitude / 360
        let fajrAngle = method == .egypt ? 19.5 : 18.5

        func noon(_ t: Double) -> Double { fix(12 - sun(jd + t / 24).eqt, 24) }
        func angleTime(_ angle: Double, _ t: Double, ccw: Bool) -> Double {
            let decl = sun(jd + t / 24).decl
            let n = noon(t)
            let v = (-sin(rad(angle)) - sin(rad(decl)) * sin(rad(latitude))) / (cos(rad(decl)) * cos(rad(latitude)))
            let h = deg(acos(max(-1, min(1, v)))) / 15
            return n + (ccw ? -h : h)
        }
        func asrTime(_ t: Double) -> Double {
            let decl = sun(jd + t / 24).decl
            let a = -deg(atan(1 / (1 + tan(rad(abs(latitude - decl))))))
            return angleTime(a, t, ccw: false)
        }
        var f = angleTime(fajrAngle, 5, ccw: true)
        var sr = angleTime(0.833, 6, ccw: true)
        var dh = noon(12)
        var a = asrTime(13)
        var m = angleTime(0.833, 18, ccw: false)
        var i = angleTime(17.5, 18, ccw: false)
        f = angleTime(fajrAngle, f, ccw: true); sr = angleTime(0.833, sr, ccw: true); dh = noon(dh); a = asrTime(a)
        m = angleTime(0.833, m, ccw: false); i = angleTime(17.5, i, ccw: false)
        if method == .ummAlQura { i = m + (isRamadan(date) ? 2.0 : 1.5) }

        let base = utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day))!
        func toDate(_ hours: Double) -> Date {
            let secs = (hours - longitude / 15) * 3600
            let d = base.addingTimeInterval(secs)
            // حذف الثواني (زي التقاويم الرسمية)
            let t = floor(d.timeIntervalSinceReferenceDate / 60) * 60
            return Date(timeIntervalSinceReferenceDate: t)
        }
        return [.fajr: toDate(f), .sunrise: toDate(sr), .dhuhr: toDate(dh), .asr: toDate(a), .maghrib: toDate(m), .isha: toDate(i)]
    }

    /// أول الثلث الأخير من الليل اللي بيبدأ مغرب يوم `date`
    func qiyam(after date: Date) -> Date {
        let today = times(for: date)
        let next = times(for: Calendar.current.date(byAdding: .day, value: 1, to: date)!)
        let m = today[.maghrib]!, f = next[.fajr]!
        let t = m.addingTimeInterval(f.timeIntervalSince(m) * 2 / 3)
        return Date(timeIntervalSinceReferenceDate: floor(t.timeIntervalSinceReferenceDate / 60) * 60)
    }
}
