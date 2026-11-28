import SwiftUI
import CoreLocation
import AVFoundation

struct MoreView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink { QiblaView() } label: { Label("القبلة", systemImage: "location.north.circle") }
                NavigationLink { SettingsView() } label: { Label("الإعدادات والتنبيهات", systemImage: "gearshape") }
                NavigationLink { AdhanPicker() } label: { Label("صوت الأذان", systemImage: "speaker.wave.2") }
            }
            .listRowBackground(Color.card)
            .scrollContentBackground(.hidden).background(Color.night)
            .navigationTitle("المزيد")
        }
    }
}

// MARK: - القبلة
struct QiblaView: View {
    @ObservedObject var loc = LocationService.shared
    let kaaba = CLLocationCoordinate2D(latitude: 21.4225, longitude: 39.8262)

    var bearing: Double {
        guard let l = loc.location?.coordinate ?? Store.latitude.map({ CLLocationCoordinate2D(latitude: $0, longitude: Store.longitude ?? 0) }) else { return 0 }
        let φ1 = l.latitude * .pi / 180, φ2 = kaaba.latitude * .pi / 180
        let Δλ = (kaaba.longitude - l.longitude) * .pi / 180
        let y = sin(Δλ) * cos(φ2), x = cos(φ1) * sin(φ2) - sin(φ1) * cos(φ2) * cos(Δλ)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
    var distanceKm: Int {
        guard let l = loc.location else { return 0 }
        return Int(l.distance(from: CLLocation(latitude: kaaba.latitude, longitude: kaaba.longitude)) / 1000)
    }
    var diff: Double { ((bearing - loc.heading) + 540).truncatingRemainder(dividingBy: 360) - 180 }

    var body: some View {
        VStack(spacing: 20) {
            Text("امسك الموبايل مفرود، ولفّ لحد ما السهم ييجي على الكعبة").foregroundStyle(Color.muted).multilineTextAlignment(.center)
            ZStack {
                Circle().fill(Color.card).overlay(Circle().stroke(Color.card2, lineWidth: 2))
                ForEach([("ش", 0.0), ("ق", 90.0), ("ج", 180.0), ("غ", 270.0)], id: \.0) { t, a in
                    Text(t).font(.headline).offset(y: -130).rotationEffect(.degrees(a - loc.heading))
                }
                VStack(spacing: 0) {
                    Image(systemName: "cube.fill").font(.title).foregroundStyle(Color.gold)
                    Image(systemName: "arrowtriangle.up.fill").font(.system(size: 50)).foregroundStyle(Color.gold)
                    Spacer()
                }
                .frame(height: 260)
                .rotationEffect(.degrees(bearing - loc.heading))
                Circle().fill(Color.ink).frame(width: 14)
            }
            .frame(width: 300, height: 300)
            .environment(\.layoutDirection, .leftToRight)
            Text("\(Int(bearing))°").font(.system(size: 40, weight: .heavy))
            if distanceKm > 0 { Text("المسافة لمكة \(distanceKm) كم").foregroundStyle(Color.muted) }
            if abs(diff) < 4 {
                Text("إنت في اتجاه القبلة").font(.headline).foregroundStyle(.green)
                    .frame(maxWidth: .infinity, minHeight: 50).background(Color.green.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
            }
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.night).foregroundStyle(Color.ink)
        .navigationTitle("القبلة")
        .onAppear { loc.startHeading() }
        .onDisappear { loc.stopHeading() }
    }
}

// MARK: - اختيار الأذان
final class Previewer: ObservableObject {
    @Published var playing: String?
    var player: AVAudioPlayer?
    func toggle(_ file: String) {
        if playing == file { player?.stop(); playing = nil; return }
        guard let u = Bundle.main.url(forResource: file, withExtension: nil) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player = try? AVAudioPlayer(contentsOf: u); player?.play(); playing = file
    }
}

struct AdhanPicker: View {
    @State private var forFajr = true
    @State private var fajr = Store.fajrSound
    @State private var other = Store.otherSound
    @StateObject private var pv = Previewer()

    var body: some View {
        List {
            Picker("", selection: $forFajr) {
                Text("أذان الفجر").tag(true)
                Text("باقي الصلوات").tag(false)
            }.pickerStyle(.segmented).listRowBackground(Color.night)
            Section {
                ForEach(Store.sounds) { s in
                    HStack(spacing: 12) {
                        Button { pv.toggle(s.file) } label: {
                            Image(systemName: pv.playing == s.file ? "stop.fill" : "play.fill")
                                .frame(width: 40, height: 40).background(Color.card2, in: Circle())
                        }.buttonStyle(.borderless)
                        VStack(alignment: .leading) {
                            Text(s.name).font(.headline)
                            Text(s.note).font(.footnote).foregroundStyle(Color.muted)
                        }
                        Spacer()
                        Image(systemName: (forFajr ? fajr : other) == s.id ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.gold)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if forFajr { fajr = s.id; Store.fajrSound = s.id } else { other = s.id; Store.otherSound = s.id }
                        Task { await AlarmService.shared.rescheduleAll() }
                    }
                }
            } footer: { Text("كل التسجيلات متنقية ومعلّية") }
            .listRowBackground(Color.card)
        }
        .scrollContentBackground(.hidden).background(Color.night)
        .navigationTitle("صوت الأذان")
        .onDisappear { pv.player?.stop() }
    }
}

// MARK: - الإعدادات
struct SettingsView: View {
    @State private var enabled = Dictionary(uniqueKeysWithValues: Prayer.five.map { ($0, Store.isEnabled($0)) })
    @State private var pre3 = Store.preAlert3
    @State private var preFajr = Store.preFajr10
    @State private var fajrPhoto = Store.fajrPhoto
    @State private var qiyamOn = Store.qiyamOn
    @State private var qiyamAuto = Store.qiyamAuto
    @State private var qiyamPhoto = Store.qiyamPhoto
    @State private var qiyamTime = Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(Store.qiyamMinutes) * 60)
    @State private var mode = Store.verifyMode
    @State private var method = Store.methodChoice
    @State private var showCamera = false
    @State private var msg: String?

    func apply() { Task { await AlarmService.shared.rescheduleAll() } }

    var body: some View {
        Form {
            Section("الصلوات") {
                ForEach(Prayer.five) { p in
                    Toggle(p.arabic, isOn: Binding(get: { enabled[p] ?? true }, set: { enabled[p] = $0; Store.setEnabled(p, $0); apply() }))
                }
            }
            Section("التنبيهات") {
                Toggle(isOn: Binding(get: { pre3 }, set: { pre3 = $0; Store.preAlert3 = $0; apply() })) {
                    VStack(alignment: .leading) { Text("تنبيه صوتي قبل كل صلاة"); Text("قبلها بـ ٣ دقايق: «اقتربت صلاة …»").font(.caption).foregroundStyle(Color.muted) }
                }
                Toggle("تنبيه قبل الفجر بـ ١٠ دقايق", isOn: Binding(get: { preFajr }, set: { preFajr = $0; Store.preFajr10 = $0; apply() }))
            }
            Section("الفجر والقيام") {
                Toggle("الفجر ميقفش غير بإثبات", isOn: Binding(get: { fajrPhoto }, set: { fajrPhoto = $0; Store.fajrPhoto = $0; apply() }))
                Toggle("قيام الليل", isOn: Binding(get: { qiyamOn }, set: { qiyamOn = $0; Store.qiyamOn = $0; apply() }))
                if qiyamOn {
                    Toggle("تلقائي (أول الثلث الأخير)", isOn: Binding(get: { qiyamAuto }, set: { qiyamAuto = $0; Store.qiyamAuto = $0; apply() }))
                    if !qiyamAuto {
                        DatePicker("الميعاد", selection: Binding(get: { qiyamTime }, set: {
                            qiyamTime = $0
                            let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                            Store.qiyamMinutes = (c.hour ?? 3) * 60 + (c.minute ?? 0); apply()
                        }), displayedComponents: .hourAndMinute)
                    }
                    Toggle("القيام ميقفش غير بإثبات", isOn: Binding(get: { qiyamPhoto }, set: { qiyamPhoto = $0; Store.qiyamPhoto = $0; apply() }))
                }
                Picker("طريقة الإثبات", selection: Binding(get: { mode }, set: { mode = $0; Store.verifyMode = $0; apply() })) {
                    ForEach(VerifyMode.allCases, id: \.self) { Text($0.arabic).tag($0) }
                }
                if mode == .registered {
                    Button(PhotoVerifier.hasReference ? "غيّر صورة المكان" : "صوّر المكان المسجّل") { showCamera = true }
                }
                NavigationLink { AdhanPicker() } label: { HStack { Text("صوت الأذان"); Spacer(); Text(Store.soundName(Store.fajrSound)).foregroundStyle(Color.gold) } }
            }
            Section("المكان والحساب") {
                HStack { Text("المكان"); Spacer(); Text(Store.placeName.isEmpty ? "تلقائي بالـ GPS" : Store.placeName).foregroundStyle(Color.muted) }
                Picker("طريقة الحساب", selection: Binding(get: { method }, set: { method = $0; Store.methodChoice = $0; apply() })) {
                    Text("تلقائي حسب البلد").tag("auto")
                    ForEach(CalcMethod.allCases, id: \.self) { Text($0.arabic).tag($0.rawValue) }
                }
            }
            Section {
                Button("جرّب صوت الأذان بعد ١٠ ثواني") {
                    Task { await AlarmService.shared.schedule(AlarmService.simpleConfig(title: "تجربة الأذان", kind: "test",
                        sound: AdhanSound(id: Store.otherSound, name: "", note: "").file, at: Date().addingTimeInterval(10))) }
                    msg = "اقفل الشاشة واستنى ١٠ ثواني."
                }
                Button("جرّب تنبيه «اقتربت الصلاة»") {
                    Task { await AlarmService.shared.schedule(AlarmService.preConfig(.dhuhr, at: Date().addingTimeInterval(10))) }
                    msg = "اقفل الشاشة واستنى ١٠ ثواني."
                }
            } footer: {
                if let e = ExpiryWatcher.expirationDate() {
                    Text("صلاحية التطبيق لحد: \(e.formatted(date: .complete, time: .shortened))")
                }
            }
        }
        .scrollContentBackground(.hidden).background(Color.night)
        .navigationTitle("الإعدادات")
        .fullScreenCover(isPresented: $showCamera) {
            CameraView { img in msg = PhotoVerifier.saveReference(img) ? "اتسجل المكان." : "الصورة مش واضحة، جرب تاني." }.ignoresSafeArea()
        }
        .alert(msg ?? "", isPresented: Binding(get: { msg != nil }, set: { if !$0 { msg = nil } })) { Button("تمام", role: .cancel) {} }
    }
}
