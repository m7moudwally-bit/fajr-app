import SwiftUI

struct TimesView: View {
    @State private var now = Date()
    @State private var times: [Prayer: Date] = [:]
    @State private var nextPrayer: (Prayer, Date)?
    @State private var qiyam: Date?
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var hijri: String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.locale = Locale(identifier: "ar")
        f.dateFormat = "EEEE d MMMM y"
        return f.string(from: now)
    }
    var gregorian: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "ar_EG"); f.dateFormat = "d MMMM y"
        return f.string(from: now)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                VStack(spacing: 8) {
                    ForEach(Prayer.allCases) { p in row(p) }
                    if let q = qiyam, Store.qiyamOn {
                        HStack {
                            Text("قيام الليل").font(.headline)
                            Spacer()
                            Text(q, style: .time).monospacedDigit()
                        }
                        .padding(.horizontal, 16).frame(minHeight: 50)
                        .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(16)
            }
        }
        .background(Color.night)
        .foregroundStyle(Color.ink)
        .onAppear(perform: reload)
        .onReceive(timer) { t in
            now = t
            if let n = nextPrayer, t >= n.1 { reload() }
        }
    }

    var header: some View {
        ZStack(alignment: .top) {
            MosqueScene().frame(height: 300)
            VStack(spacing: 6) {
                Text(hijri).font(.headline)
                Text("\(gregorian) · \(Store.placeName.isEmpty ? "جاري تحديد المكان" : Store.placeName)")
                    .font(.footnote).foregroundStyle(Color.muted)
                if let n = nextPrayer {
                    Text("باقي على أذان \(n.0.arabic)").foregroundStyle(Color.gold).padding(.top, 18)
                    Text(countdown(to: n.1)).font(.system(size: 56, weight: .heavy)).monospacedDigit()
                        .environment(\.layoutDirection, .leftToRight)
                }
                Text(Store.method.arabic).font(.caption).foregroundStyle(Color.muted)
            }
            .padding(.top, 18)
        }
    }

    func row(_ p: Prayer) -> some View {
        let isNext = nextPrayer?.0 == p
        return HStack {
            Text(isNext ? "\(p.arabic) · الجاية" : p.arabic).font(.headline.weight(isNext ? .heavy : .bold))
            if p == .fajr && Store.fajrPhoto {
                Text("بالصورة").font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.gold.opacity(0.18), in: Capsule()).foregroundStyle(Color.gold)
            }
            Spacer()
            if let t = times[p] { Text(t, style: .time).font(.headline).monospacedDigit() }
            if p != .sunrise {
                Image(systemName: Store.isEnabled(p) ? "bell.fill" : "bell.slash")
                    .foregroundStyle(isNext ? Color.night : (Store.isEnabled(p) ? Color.gold : Color.muted))
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 52)
        .foregroundStyle(isNext ? Color.night : (p == .sunrise ? Color.muted : Color.ink))
        .background(isNext ? Color.gold : Color.card, in: RoundedRectangle(cornerRadius: 14))
    }

    func countdown(to d: Date) -> String {
        let s = max(0, Int(d.timeIntervalSince(now)))
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    func reload() {
        guard let calc = AlarmService.shared.calculator else { return }
        now = Date()
        times = calc.times(for: now)
        let tomorrow = calc.times(for: Calendar.current.date(byAdding: .day, value: 1, to: now)!)
        nextPrayer = Prayer.five.compactMap { p in times[p].map { (p, $0) } }.first { $0.1 > now }
            ?? (Prayer.fajr, tomorrow[.fajr]!)
        qiyam = Store.qiyamAuto ? calc.qiyam(after: now)
            : Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: now)!).addingTimeInterval(Double(Store.qiyamMinutes) * 60)
    }
}

/// مشهد المسجد والهلال
struct MosqueScene: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.075, green: 0.145, blue: 0.24)))
            let dark = GraphicsContext.Shading.color(Color.night)
            // هلال
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.12, y: h * 0.55, width: 30, height: 30)), with: .color(.gold.opacity(0.9)))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.12 + 9, y: h * 0.55 - 5, width: 28, height: 28)), with: .color(Color(red: 0.075, green: 0.145, blue: 0.24)))
            let base = h
            // مآذن
            for x in [w * 0.1, w * 0.86] {
                ctx.fill(Path(CGRect(x: x, y: base - 95, width: 14, height: 95)), with: dark)
                var tip = Path(); tip.move(to: CGPoint(x: x - 3, y: base - 93)); tip.addLine(to: CGPoint(x: x + 7, y: base - 122)); tip.addLine(to: CGPoint(x: x + 17, y: base - 93)); tip.closeSubpath()
                ctx.fill(tip, with: dark)
            }
            // قبة
            var dome = Path()
            dome.move(to: CGPoint(x: w * 0.35, y: base))
            dome.addLine(to: CGPoint(x: w * 0.35, y: base - 55))
            dome.addQuadCurve(to: CGPoint(x: w * 0.65, y: base - 55), control: CGPoint(x: w * 0.5, y: base - 150))
            dome.addLine(to: CGPoint(x: w * 0.65, y: base)); dome.closeSubpath()
            ctx.fill(dome, with: dark)
            ctx.fill(Path(CGRect(x: w * 0.18, y: base - 40, width: w * 0.64, height: 40)), with: dark)
            for (x, ww) in [(w * 0.26, 18.0), (w * 0.5 - 12, 24.0), (w * 0.7, 18.0)] {
                var door = Path()
                door.move(to: CGPoint(x: x, y: base)); door.addLine(to: CGPoint(x: x, y: base - 22))
                door.addQuadCurve(to: CGPoint(x: x + ww, y: base - 22), control: CGPoint(x: x + ww / 2, y: base - 40))
                door.addLine(to: CGPoint(x: x + ww, y: base)); door.closeSubpath()
                ctx.fill(door, with: .color(.gold.opacity(0.6)))
            }
        }
    }
}
