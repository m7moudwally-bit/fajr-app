import SwiftUI
import AVFoundation
import UIKit

// MARK: - البيانات
struct QWord: Decodable {
    let code: Int, font: Int, vid: Int, type: String
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        code = try c.decode(Int.self); font = try c.decode(Int.self); vid = try c.decode(Int.self); type = try c.decode(String.self)
    }
    var glyph: String { String(UnicodeScalar(UInt32(code)).map(Character.init) ?? " ") }
}
struct QLine: Decodable { let n: Int; let w: [QWord] }
struct QuranData: Decodable {
    let fonts: [String]
    let ch: [[QAny]]
    let juz: [Int]
    let pages: [[QLine]]
}
enum QAny: Decodable {
    case s(String), i(Int)
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int.self) { self = .i(i) } else { self = .s(try c.decode(String.self)) }
    }
    var str: String { if case .s(let s) = self { return s }; return "" }
    var int: Int { if case .i(let i) = self { return i }; return 0 }
}

@MainActor
final class Quran: ObservableObject {
    static let shared = Quran()
    let data: QuranData?
    /// الآية (رقمها العام) → صفحتها
    private(set) var pageOf: [Int: Int] = [:]
    private(set) var cumulative: [Int] = [0]

    init() {
        if let u = Bundle.main.url(forResource: "quran", withExtension: "json"), let d = try? Data(contentsOf: u) {
            data = try? JSONDecoder().decode(QuranData.self, from: d)
        } else { data = nil }
        guard let data else { return }
        for c in data.ch { cumulative.append(cumulative.last! + c[2].int) }
        for (i, page) in data.pages.enumerated() {
            for l in page { for w in l.w where w.type == "w" || w.type == "e" { if pageOf[w.vid] == nil { pageOf[w.vid] = i + 1 } } }
        }
    }
    func surahAyah(_ vid: Int) -> (Int, Int) {
        var s = 1
        while s < cumulative.count && cumulative[s] < vid { s += 1 }
        return (s, vid - cumulative[s - 1])
    }
    func surahName(_ s: Int) -> String { data?.ch[safe: s - 1]?[0].str ?? "" }
    func surahStart(_ s: Int) -> Int { data?.ch[safe: s - 1]?[1].int ?? 1 }
    func surahOnPage(_ p: Int) -> Int {
        guard let page = data?.pages[safe: p - 1] else { return 1 }
        for l in page { for w in l.w where w.type == "w" { return surahAyah(w.vid).0 } }
        return 1
    }
    func juzOfPage(_ p: Int) -> Int { (data?.juz.lastIndex { $0 <= p } ?? 0) + 1 }
}

extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

// MARK: - التلاوة (الحصري المعلّم، آية بآية)
@MainActor
final class Reciter: ObservableObject {
    @Published var playingVid: Int?
    @Published var page: Int = Store.lastPage
    private var player: AVPlayer?
    private var obs: NSObjectProtocol?

    func play(_ vid: Int) {
        let (s, a) = Quran.shared.surahAyah(vid)
        let url = URL(string: String(format: "https://everyayah.com/data/Husary_Muallim_128kbps/%03d%03d.mp3", s, a))!
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let item = AVPlayerItem(url: url)
        if let obs { NotificationCenter.default.removeObserver(obs) }
        obs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.next() }
        }
        player = AVPlayer(playerItem: item)
        player?.play()
        playingVid = vid
        if let p = Quran.shared.pageOf[vid], p != page { page = p }
    }
    func next() {
        guard let v = playingVid, v < 6236 else { stop(); return }
        play(v + 1)
    }
    func stop() { player?.pause(); playingVid = nil }
}

// MARK: - الألوان
struct MTheme {
    let bg, paper, frameA, frameB, ink, head, headInk, hilite: Color
    static func of(_ t: MushafTheme) -> MTheme {
        switch t {
        case .white: MTheme(bg: Color(white: 0.93), paper: .white, frameA: Color(red: 0.36, green: 0.23, blue: 0.10), frameB: Color(red: 0.79, green: 0.64, blue: 0.36), ink: .black, head: Color(red: 0.17, green: 0.11, blue: 0.06), headInk: Color(red: 0.91, green: 0.79, blue: 0.54), hilite: Color(red: 0.95, green: 0.87, blue: 0.69))
        case .cream: MTheme(bg: Color(red: 0.94, green: 0.90, blue: 0.82), paper: Color(red: 0.98, green: 0.965, blue: 0.92), frameA: Color(red: 0.36, green: 0.23, blue: 0.10), frameB: Color(red: 0.79, green: 0.64, blue: 0.36), ink: Color(red: 0.11, green: 0.10, blue: 0.08), head: Color(red: 0.17, green: 0.11, blue: 0.06), headInk: Color(red: 0.91, green: 0.79, blue: 0.54), hilite: Color(red: 0.95, green: 0.87, blue: 0.69))
        case .night: MTheme(bg: Color(red: 0.03, green: 0.05, blue: 0.09), paper: Color(red: 0.063, green: 0.10, blue: 0.165), frameA: Color(red: 0.16, green: 0.24, blue: 0.36), frameB: Color(red: 0.79, green: 0.64, blue: 0.36), ink: Color(red: 0.93, green: 0.89, blue: 0.82), head: Color(red: 0.043, green: 0.08, blue: 0.13), headInk: Color(red: 0.91, green: 0.76, blue: 0.48), hilite: Color(red: 0.14, green: 0.21, blue: 0.31))
        }
    }
}

// MARK: - الشاشة الرئيسية للمصحف
struct MushafView: View {
    @StateObject private var rec = Reciter()
    @State private var theme = Store.mushafTheme
    @State private var showIndex = false
    @State private var selected: Int?
    @State private var bookmarks = Store.bookmarks
    let q = Quran.shared

    var body: some View {
        let t = MTheme.of(theme)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { showIndex = true } label: { Image(systemName: "list.bullet").frame(width: 44, height: 44) }
                VStack(alignment: .leading, spacing: 0) {
                    Text("سورة \(q.surahName(q.surahOnPage(rec.page)))").font(.headline)
                    Text("الجزء \(q.juzOfPage(rec.page)) · صفحة \(rec.page)").font(.caption)
                }
                Spacer()
                ForEach(MushafTheme.allCases, id: \.self) { m in
                    Circle().fill(MTheme.of(m).paper).frame(width: 26, height: 26)
                        .overlay(Circle().stroke(theme == m ? Color.gold : .gray, lineWidth: 2))
                        .onTapGesture { theme = m; Store.mushafTheme = m }
                }
                Button {
                    if bookmarks.contains(rec.page) { bookmarks.removeAll { $0 == rec.page } } else { bookmarks.append(rec.page) }
                    Store.bookmarks = bookmarks
                } label: { Image(systemName: bookmarks.contains(rec.page) ? "bookmark.fill" : "bookmark").frame(width: 44, height: 44) }
            }
            .foregroundStyle(theme == .night ? Color.ink : t.frameA)
            .padding(.horizontal, 10)

            TabView(selection: $rec.page) {
                ForEach(1...604, id: \.self) { p in
                    PageView(page: p, theme: t, playing: rec.playingVid, selected: selected) { vid in selected = vid }
                        .tag(p)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .onChange(of: rec.page) { _, p in Store.lastPage = p; selected = nil }

            if rec.playingVid != nil || selected != nil {
                HStack(spacing: 12) {
                    if let v = rec.playingVid {
                        Button { rec.stop() } label: { Image(systemName: "pause.fill").frame(width: 44, height: 44).background(t.frameB, in: Circle()) }
                        let (s, a) = q.surahAyah(v)
                        Text("\(q.surahName(s)) · الآية \(a) · الحصري المعلّم").font(.subheadline.bold())
                    } else if let v = selected {
                        Button { rec.play(v) } label: { Image(systemName: "play.fill").frame(width: 44, height: 44).background(t.frameB, in: Circle()) }
                        let (s, a) = q.surahAyah(v)
                        Text("استمع من \(q.surahName(s)) · الآية \(a)").font(.subheadline.bold())
                    }
                    Spacer()
                }
                .foregroundStyle(theme == .night ? Color.ink : t.frameA)
                .padding(10).background(t.paper.opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 12).padding(.bottom, 6)
            }
        }
        .background(t.bg)
        .sheet(isPresented: $showIndex) {
            MushafIndex(bookmarks: bookmarks) { p in rec.page = p; showIndex = false }
        }
    }
}

// MARK: - صفحة
struct PageView: View {
    let page: Int
    let theme: MTheme
    let playing: Int?
    let selected: Int?
    var onTap: (Int) -> Void
    let q = Quran.shared

    var body: some View {
        GeometryReader { geo in
            let lines = q.data?.pages[safe: page - 1] ?? []
            let inner = geo.size.width - 2 * 26
            let size = fontSize(lines: lines, width: inner)
            let lineH = (geo.size.height - 70) / 15
            ZStack {
                theme.frameA
                theme.frameB.padding(6)
                theme.frameA.padding(9)
                theme.paper.padding(16).overlay(RoundedRectangle(cornerRadius: 2).stroke(theme.frameB, lineWidth: 1.5).padding(16))
                VStack(spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                        lineView(l, size: size, width: inner).frame(height: lineH)
                    }
                    Spacer(minLength: 0)
                    Text("\(page)").font(.caption).foregroundStyle(theme.ink.opacity(0.7))
                }
                .padding(.vertical, 28).padding(.horizontal, 26)
            }
            .environment(\.layoutDirection, .rightToLeft)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
    }

    func uiFont(_ idx: Int, _ size: CGFloat) -> UIFont {
        let name = q.data?.fonts[safe: idx] ?? ""
        return UIFont(name: name, size: size) ?? .systemFont(ofSize: size)
    }
    func width(_ w: QWord, _ size: CGFloat) -> CGFloat {
        (w.glyph as NSString).size(withAttributes: [.font: uiFont(w.font, size)]).width
    }
    /// حجم خط واحد للصفحة كلها، محسوب من أطول سطر
    func fontSize(lines: [QLine], width: CGFloat) -> CGFloat {
        let ref: CGFloat = 100
        let widest = lines.filter { $0.w.first?.type == "w" || $0.w.first?.type == "e" }
            .map { $0.w.reduce(0) { $0 + self.width($1, ref) } }.max() ?? 1
        let s = ref * width / max(widest, 1) * 0.98
        return min(s, page <= 2 ? 30 : 40)
    }

    @ViewBuilder
    func lineView(_ l: QLine, size: CGFloat, width: CGFloat) -> some View {
        if let first = l.w.first, first.type == "h" {
            Text(first.glyph).font(.custom(q.data?.fonts[safe: first.font] ?? "", fixedSize: size * 1.25))
                .foregroundStyle(theme.headInk)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 20).fill(theme.head).overlay(RoundedRectangle(cornerRadius: 20).stroke(theme.frameB, lineWidth: 2)).padding(.vertical, 3))
        } else if let first = l.w.first, first.type == "b" {
            Text(l.w.map(\.glyph).joined()).font(.custom(q.data?.fonts[safe: first.font] ?? "", fixedSize: size))
                .foregroundStyle(theme.ink).frame(maxWidth: .infinity)
        } else {
            let natural = l.w.reduce(0) { $0 + self.width($1, size) }
            let justify = natural > width * 0.72 && page > 2
            let gap = justify && l.w.count > 1 ? max(0, (width - natural) / CGFloat(l.w.count - 1)) : size * 0.08
            HStack(spacing: gap) {
                ForEach(Array(l.w.enumerated()), id: \.offset) { _, w in
                    Text(w.glyph)
                        .font(.custom(q.data?.fonts[safe: w.font] ?? "", fixedSize: size))
                        .foregroundStyle(theme.ink)
                        .background(highlighted(w) ? theme.hilite : .clear)
                        .onTapGesture { if w.vid > 0 { onTap(w.vid) } }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
    func highlighted(_ w: QWord) -> Bool { w.vid != 0 && (w.vid == playing || w.vid == selected) && w.type != "q" }
}

// MARK: - الفهرس
struct MushafIndex: View {
    let bookmarks: [Int]
    var go: (Int) -> Void
    @State private var tab = 0
    let q = Quran.shared
    var body: some View {
        NavigationStack {
            List {
                Picker("", selection: $tab) { Text("السور").tag(0); Text("الأجزاء").tag(1); Text("العلامات").tag(2) }
                    .pickerStyle(.segmented)
                Button { go(Store.lastPage) } label: { Label("آخر قراءة · صفحة \(Store.lastPage)", systemImage: "clock.arrow.circlepath") }
                if tab == 0 {
                    ForEach(1...114, id: \.self) { s in
                        Button { go(q.surahStart(s)) } label: { HStack { Text("\(s). \(q.surahName(s))"); Spacer(); Text("\(q.surahStart(s))").foregroundStyle(.secondary) } }
                    }
                } else if tab == 1 {
                    ForEach(0..<30, id: \.self) { j in
                        Button { go(q.data?.juz[j] ?? 1) } label: { HStack { Text("الجزء \(j + 1)"); Spacer(); Text("\(q.data?.juz[j] ?? 1)").foregroundStyle(.secondary) } }
                    }
                } else {
                    if bookmarks.isEmpty { Text("مفيش علامات لسه. دوس علامة الشريط فوق في أي صفحة.").foregroundStyle(.secondary) }
                    ForEach(bookmarks.sorted(), id: \.self) { p in
                        Button { go(p) } label: { Text("صفحة \(p) · سورة \(q.surahName(q.surahOnPage(p)))") }
                    }
                }
            }
            .navigationTitle("الفهرس")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}
