import UIKit
import Vision
import SwiftUI
import CoreMotion

enum PhotoVerifier {
    static let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let printURL = docs.appendingPathComponent("reference.print")
    static let photoURL = docs.appendingPathComponent("reference.jpg")
    static var hasReference: Bool { FileManager.default.fileExists(atPath: printURL.path) }

    static func featurePrint(_ image: UIImage) -> VNFeaturePrintObservation? {
        guard let cg = image.cgImage else { return nil }
        let req = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([req])
        return req.results?.first
    }

    static func saveReference(_ image: UIImage) -> Bool {
        guard let fp = featurePrint(image),
              let data = try? NSKeyedArchiver.archivedData(withRootObject: fp, requiringSecureCoding: true) else { return false }
        try? data.write(to: printURL)
        try? image.jpegData(compressionQuality: 0.6)?.write(to: photoURL)
        return true
    }

    static func matchesReference(_ image: UIImage) -> Bool {
        guard let data = try? Data(contentsOf: printURL),
              let ref = try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: data),
              let fp = featurePrint(image) else { return false }
        var distance: Float = 99
        try? fp.computeDistance(&distance, to: ref)
        return distance <= 0.85
    }

    /// يتعرّف على حنفية / حوض / حمام في أي مكان
    static let faucetWords = ["sink", "faucet", "tap", "bathroom", "washbasin", "basin", "bathtub", "shower", "toilet", "plumbing", "lavatory", "restroom", "kitchen_sink"]
    static func looksLikeFaucet(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        let req = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([req])
        let results = req.results ?? []
        return results.contains { obs in
            obs.confidence > 0.15 && faucetWords.contains { obs.identifier.lowercased().contains($0) }
        }
    }

    static func check(_ image: UIImage) -> Bool {
        switch Store.verifyMode {
        case .registered: return hasReference ? matchesReference(image) : looksLikeFaucet(image)
        default: return looksLikeFaucet(image)
        }
    }
}

/// كاميرا بس، من غير ألبوم الصور
struct CameraView: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ p: CameraView) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// شاشة الإثبات اللي بتظهر لما المنبه يرن
struct VerifyView: View {
    let kind: WakeKind
    var onDone: () -> Void
    @State private var mode = Store.verifyMode
    @State private var showCamera = false
    @State private var fails = 0
    @State private var message = ""
    @State private var steps = 0
    @State private var walking = false
    private let pedometer = CMPedometer()
    private let goal = 30

    var body: some View {
        VStack(spacing: 22) {
            Text(kind == .fajr ? "الصلاة خير من النوم" : "قيام الليل")
                .font(.custom("Amiri-Bold", size: 38)).foregroundStyle(Color.gold)
                .padding(.top, 60)
            if mode == .steps || walking {
                VStack(spacing: 10) {
                    Text("\(min(steps, goal)) / \(goal)").font(.system(size: 64, weight: .heavy)).monospacedDigit()
                    Text("امشي لحد ما العداد يكمل").foregroundStyle(Color.muted)
                }.padding(.top, 30)
                .onAppear(perform: startSteps)
            } else {
                Image(systemName: "drop.fill").font(.system(size: 70)).foregroundStyle(Color.gold).padding(.top, 30)
                Text(mode == .registered && PhotoVerifier.hasReference ? "صوّر المكان اللي سجّلته" : "صوّر أي حنفية أو حوض")
                    .font(.title3)
                if !message.isEmpty { Text(message).foregroundStyle(.orange).multilineTextAlignment(.center) }
            }
            Spacer()
            if !(mode == .steps || walking) {
                Button { showCamera = true } label: {
                    Label("صوّر", systemImage: "camera.fill").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 60)
                }.buttonStyle(.borderedProminent).tint(Color.gold).foregroundStyle(Color.night)
                if fails >= 3 {
                    Button("الصورة مش راضية؟ امشي ٣٠ خطوة بدلها") { walking = true }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.night)
        .foregroundStyle(Color.ink)
        .environment(\.layoutDirection, .rightToLeft)
        .fullScreenCover(isPresented: $showCamera) { CameraView { img in handle(img) }.ignoresSafeArea() }
    }

    func handle(_ img: UIImage) {
        if PhotoVerifier.check(img) { finish() }
        else { fails += 1; message = "مش واضح إنها حنفية. قرّب أكتر وصوّر تاني." }
    }

    func startSteps() {
        guard CMPedometer.isStepCountingAvailable() else { finish(); return }
        pedometer.startUpdates(from: Date()) { data, _ in
            let n = data?.numberOfSteps.intValue ?? 0
            DispatchQueue.main.async {
                steps = n
                if n >= goal { pedometer.stopUpdates(); finish() }
            }
        }
    }

    func finish() {
        Task { @MainActor in
            await AlarmService.shared.verified(kind)
            onDone()
        }
    }
}
