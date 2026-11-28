import SwiftUI
import CoreLocation
import BackgroundTasks
import CoreText

@main
struct FajrApp: App {
    @Environment(\.scenePhase) private var phase

    init() {
        FontLoader.registerAll()
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.mahmoud.fajr.refresh", using: nil) { task in
            Task { @MainActor in
                await AlarmService.shared.rescheduleAll()
                FajrApp.scheduleRefresh()
                task.setTaskCompleted(success: true)
            }
        }
    }

    static func scheduleRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: "com.mahmoud.fajr.refresh")
        req.earliestBeginDate = Date().addingTimeInterval(8 * 3600)
        try? BGTaskScheduler.shared.submit(req)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar_EG"))
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, p in if p == .background { FajrApp.scheduleRefresh() } }
    }
}

enum FontLoader {
    static func registerAll() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for u in urls where u.lastPathComponent.hasPrefix("QCF4") {
            CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil)
        }
    }
}

/// الموقع: تلقائي، ويعرف الدولة عشان يختار طريقة الحساب
final class LocationService: NSObject, CLLocationManagerDelegate, ObservableObject {
    static let shared = LocationService()
    private let m = CLLocationManager()
    @Published var heading: Double = 0
    @Published var location: CLLocation?
    var onUpdate: (() -> Void)?

    override init() {
        super.init()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyKilometer
        m.distanceFilter = 3000
    }
    func start() {
        m.requestWhenInUseAuthorization()
        m.startUpdatingLocation()
    }
    func startHeading() { m.startUpdatingHeading() }
    func stopHeading() { m.stopUpdatingHeading() }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last else { return }
        location = l
        let moved: Bool = {
            guard let lat = Store.latitude, let lng = Store.longitude else { return true }
            return CLLocation(latitude: lat, longitude: lng).distance(from: l) > 3000
        }()
        guard moved else { return }
        Store.latitude = l.coordinate.latitude
        Store.longitude = l.coordinate.longitude
        CLGeocoder().reverseGeocodeLocation(l, preferredLocale: Locale(identifier: "ar")) { marks, _ in
            if let p = marks?.first {
                Store.countryCode = p.isoCountryCode ?? Store.countryCode
                Store.placeName = [p.locality, p.country].compactMap { $0 }.joined(separator: " · ")
            }
            DispatchQueue.main.async { self.onUpdate?() }
        }
        onUpdate?()
    }
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

struct RootView: View {
    @State private var tab = 0
    @State private var verifyKind: WakeKind?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TabView(selection: $tab) {
            TimesView().tag(0).tabItem { Label("المواعيد", systemImage: "clock") }
            MushafView().tag(1).tabItem { Label("المصحف", systemImage: "book") }
            AzkarView().tag(2).tabItem { Label("الأذكار", systemImage: "text.book.closed") }
            KhawaterView().tag(3).tabItem { Label("الخواطر", systemImage: "heart.text.square") }
            MoreView().tag(4).tabItem { Label("المزيد", systemImage: "ellipsis.circle") }
        }
        .tint(Color.gold)
        .fullScreenCover(item: $verifyKind) { k in
            VerifyView(kind: k) { verifyKind = nil }
        }
        .task {
            LocationService.shared.onUpdate = { Task { await AlarmService.shared.rescheduleAll() } }
            LocationService.shared.start()
            _ = await AlarmService.shared.requestAuthorization()
            await ExpiryWatcher.scheduleReminder()
            await VoiceMaker.shared.makeAllIfNeeded()
            await AlarmService.shared.rescheduleAll()
            checkPending()
        }
        .onChange(of: phase) { _, p in
            if p == .active {
                checkPending()
                Task { await AlarmService.shared.rescheduleAll() }
            }
        }
    }

    func checkPending() {
        if let k = Store.pendingVerify ?? Store.activeWake, !Store.recentlyVerified(k) {
            verifyKind = k
        }
    }
}

extension WakeKind: Identifiable { public var id: String { rawValue } }
