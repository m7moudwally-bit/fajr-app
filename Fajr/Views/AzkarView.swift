import SwiftUI

struct Zikr: Codable, Identifiable { let n: String; let t: String; let c: String; let s: String; var id: String { n + t.prefix(8) } }
struct AzkarData: Codable { let m: [Zikr]; let p: [Zikr] }

struct AzkarView: View {
    @State private var data: AzkarData? = {
        guard let u = Bundle.main.url(forResource: "azkar", withExtension: "json"), let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(AzkarData.self, from: d)
    }()
    @AppStorage("fontScale") private var scale = 1.0

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Section {
                        Text("من كتاب «حصن المسلم»، بترتيبه، والعدد المطلوب تحت كل ذكر")
                            .font(.footnote).foregroundStyle(Color.muted)
                        HStack(spacing: 18) {
                            Button("الصباح") { withAnimation { proxy.scrollTo("m", anchor: .top) } }
                            Button("المساء") { withAnimation { proxy.scrollTo("e", anchor: .top) } }
                            Button("بعد الصلاة") { withAnimation { proxy.scrollTo("p", anchor: .top) } }
                        }.buttonStyle(.borderless).foregroundStyle(Color.gold)
                    }.listRowBackground(Color.night)

                    Section { ForEach(data?.m ?? []) { z in ZikrRow(z: z, scale: scale) } }
                        header: { Text("أذكار الصباح · بعد الفجر لحد الشروق").foregroundStyle(Color.gold) }.id("m")

                    Section {
                        Text("نفس أذكار الصباح بنفس الترتيب، وتقول «أمسينا» مكان «أصبحنا»، و«هذه الليلة» مكان «هذا اليوم»، ويتزود عليها:")
                            .font(.system(size: 15 * scale)).foregroundStyle(Color.muted)
                        ZikrRow(z: Zikr(n: "+", t: "أعوذ بكلمات الله التامات من شر ما خلق", c: "٣ مرات", s: "مسلم"), scale: scale)
                    } header: { Text("أذكار المساء · بعد العصر لحد المغرب").foregroundStyle(Color.gold) }.id("e")

                    Section { ForEach(data?.p ?? []) { z in ZikrRow(z: z, scale: scale) } }
                        header: { Text("أذكار بعد الصلاة").foregroundStyle(Color.gold) }.id("p")
                }
                .scrollContentBackground(.hidden)
                .background(Color.night)
            }
            .navigationTitle("الأذكار")
            .toolbar { FontScaleButtons(scale: $scale) }
        }
    }
}

struct ZikrRow: View {
    let z: Zikr
    let scale: Double
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(z.n).font(.footnote.bold()).foregroundStyle(Color.gold)
                .frame(width: 26, height: 26).background(Color.card2, in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(z.t).font(.custom("Amiri-Regular", size: 20 * scale)).lineSpacing(8)
                Text("\(Text(z.c).bold().foregroundColor(.gold)) · \(z.s)").font(.footnote).foregroundStyle(Color.muted)
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.card)
    }
}

struct FontScaleButtons: ToolbarContent {
    @Binding var scale: Double
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button { scale = max(0.8, scale - 0.1) } label: { Text("أ−").font(.headline) }
            Button { scale = min(1.8, scale + 0.1) } label: { Text("أ+").font(.headline) }
        }
    }
}
