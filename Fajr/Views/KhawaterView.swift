import SwiftUI
import UniformTypeIdentifiers

struct Khatera: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
}

@MainActor
final class KhawaterStore: ObservableObject {
    @Published var items: [Khatera] = [] { didSet { save() } }
    let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("khawater.json")

    init() {
        if let d = try? Data(contentsOf: url), let list = try? JSONDecoder().decode([Khatera].self, from: d) {
            items = list
        } else if let u = Bundle.main.url(forResource: "khawater", withExtension: "json"),
                  let d = try? Data(contentsOf: u), let list = try? JSONDecoder().decode([String].self, from: d) {
            items = list.map { Khatera(text: $0) }
        }
    }
    func save() { try? JSONEncoder().encode(items).write(to: url, options: .atomic) }

    var exportText: String { items.map { "●●" + $0.text }.joined(separator: "\n\n\n") }
    func importText(_ s: String) {
        let parts = s.components(separatedBy: "●●").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !parts.isEmpty { items = parts.map { Khatera(text: $0) } }
    }
}

struct KhawaterView: View {
    @StateObject private var store = KhawaterStore()
    @AppStorage("fontScale") private var scale = 1.0
    @State private var editing: Khatera?
    @State private var adding = false
    @State private var importing = false
    @State private var confirmImport: String?

    var exportURL: URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("خواطر.txt")
        try? store.exportText.write(to: u, atomically: true, encoding: .utf8)
        return u
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("\(store.items.count) دعاء وخاطرة · اسحب للشمال للمسح، واضغط مطوّل واسحب للترتيب")
                        .font(.footnote).foregroundStyle(Color.muted)
                }.listRowBackground(Color.night)
                ForEach(store.items) { k in
                    Text(k.text)
                        .font(.custom("Amiri-Regular", size: 20 * scale)).lineSpacing(8)
                        .padding(.vertical, 8)
                        .listRowBackground(Color.card)
                        .contentShape(Rectangle())
                        .onTapGesture { editing = k }
                }
                .onDelete { store.items.remove(atOffsets: $0) }
                .onMove { store.items.move(fromOffsets: $0, toOffset: $1) }
            }
            .scrollContentBackground(.hidden)
            .background(Color.night)
            .navigationTitle("خواطر")
            .toolbar {
                FontScaleButtons(scale: $scale)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        ShareLink(item: exportURL) { Label("نسخة احتياطية (إرسال الملف)", systemImage: "square.and.arrow.up") }
                        Button { importing = true } label: { Label("استرجاع من ملف", systemImage: "square.and.arrow.down") }
                    } label: { Image(systemName: "externaldrive") }
                    Button { adding = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(item: $editing) { k in
                EditKhatera(text: k.text) { new in
                    if let i = store.items.firstIndex(where: { $0.id == k.id }) { store.items[i].text = new }
                }
            }
            .sheet(isPresented: $adding) {
                EditKhatera(text: "") { new in if !new.isEmpty { store.items.insert(Khatera(text: new), at: 0) } }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText]) { r in
                if case .success(let u) = r, u.startAccessingSecurityScopedResource() {
                    confirmImport = try? String(contentsOf: u, encoding: .utf8)
                    u.stopAccessingSecurityScopedResource()
                }
            }
            .alert("هتستبدل الخواطر الحالية بالملف ده؟", isPresented: Binding(get: { confirmImport != nil }, set: { if !$0 { confirmImport = nil } })) {
                Button("استبدال", role: .destructive) { if let s = confirmImport { store.importText(s) } }
                Button("إلغاء", role: .cancel) {}
            }
        }
    }
}

struct EditKhatera: View {
    @State var text: String
    var onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .font(.custom("Amiri-Regular", size: 20)).padding()
                .scrollContentBackground(.hidden).background(Color.night)
                .navigationTitle("تعديل").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("حفظ") { onSave(text.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() } }
                    ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}
