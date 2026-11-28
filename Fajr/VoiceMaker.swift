import AVFoundation

/// يعمل ملفات صوت «اقتربت صلاة …» بصوت عربي من الموبايل نفسه، ويحطها في Library/Sounds
@MainActor
final class VoiceMaker: NSObject {
    static let shared = VoiceMaker()
    private let synth = AVSpeechSynthesizer()
    private let version = 2

    var soundsDir: URL {
        let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Sounds")
        try? FileManager.default.createDirectory(at: lib, withIntermediateDirectories: true)
        return lib
    }

    var phrases: [(String, String)] {
        Prayer.five.map { ("pre_\($0.rawValue)", "اقتربت صلاة \($0.arabic)… استعد للصلاة") } +
        [("pre_fajr10", "باقي عشر دقائق على أذان الفجر")]
    }

    func bestVoice() -> AVSpeechSynthesisVoice? {
        let ar = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("ar") }
        return ar.sorted { $0.quality.rawValue > $1.quality.rawValue }.first ?? AVSpeechSynthesisVoice(language: "ar-SA")
    }

    func makeAllIfNeeded() async {
        if UserDefaults.standard.integer(forKey: "voiceVersion") == version,
           phrases.allSatisfy({ FileManager.default.fileExists(atPath: soundsDir.appendingPathComponent($0.0 + ".caf").path) }) { return }
        for (name, text) in phrases { await make(name: name, text: text) }
        UserDefaults.standard.set(version, forKey: "voiceVersion")
    }

    private func make(name: String, text: String) async {
        let url = soundsDir.appendingPathComponent(name + ".caf")
        try? FileManager.default.removeItem(at: url)
        let u = AVSpeechUtterance(string: text)
        u.voice = bestVoice()
        u.rate = 0.42
        u.preUtteranceDelay = 0.3
        var file: AVAudioFile?
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var finished = false
            synth.write(u) { buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 {
                    if !finished { finished = true; cont.resume() }
                    return
                }
                if file == nil {
                    file = try? AVAudioFile(forWriting: url, settings: pcm.format.settings,
                                            commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
                }
                try? file?.write(from: pcm)
            }
        }
        file = nil
    }
}
