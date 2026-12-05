import SwiftUI

struct StudyNote: Identifiable, Codable {
    var id = UUID()
    var title: String
    var detail: String
    var completed = false
    var createdAt = Date()
}

@MainActor
final class NoteStore: ObservableObject {
    @Published private(set) var notes: [StudyNote] {
        didSet {
            if let data = try? JSONEncoder().encode(notes) {
                UserDefaults.standard.set(data, forKey: "study-notes-v1")
            }
        }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: "study-notes-v1"),
           let saved = try? JSONDecoder().decode([StudyNote].self, from: data) {
            notes = saved
        } else {
            notes = []
        }
    }

    func add(title: String, detail: String) {
        notes.insert(StudyNote(title: title, detail: detail), at: 0)
    }

    func toggle(_ note: StudyNote) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[index].completed.toggle()
    }

    func delete(ids: Set<UUID>) {
        notes.removeAll { ids.contains($0.id) }
    }
}

@main
struct StudyNoteApp: App {
    @StateObject private var store = NoteStore()

    var body: some Scene {
        WindowGroup {
            NotesView(store: store)
                .tint(.indigo)
        }
    }
}

struct NotesView: View {
    @ObservedObject var store: NoteStore
    @State private var query = ""
    @State private var showingEditor = false

    private var filteredNotes: [StudyNote] {
        store.notes.filter {
            query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)
                || $0.detail.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Mỗi ngày một chút", systemImage: "sparkles")
                            .font(.headline)
                        Text("Lưu ý tưởng. Ghi bài học. Hoàn thành từng việc.")
                            .font(.subheadline)
                        Text("\(store.notes.filter { $0.completed }.count)/\(store.notes.count) ghi chú đã hoàn thành")
                            .font(.caption.weight(.semibold))
                            .padding(.top, 4)
                    }
                    .foregroundStyle(.white)
                    .padding(.vertical, 12)
                    .listRowBackground(
                        LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                }

                Section("Ghi chú của bạn") {
                    if filteredNotes.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: query.isEmpty ? "note.text.badge.plus" : "magnifyingglass")
                                .font(.system(size: 36))
                                .foregroundStyle(.indigo)
                            Text(query.isEmpty ? "Bắt đầu bằng một ghi chú" : "Không tìm thấy ghi chú")
                                .font(.headline)
                            if query.isEmpty {
                                Button("Thêm ghi chú") { showingEditor = true }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    }

                    ForEach(filteredNotes) { note in
                        HStack(alignment: .top, spacing: 12) {
                            Button {
                                store.toggle(note)
                            } label: {
                                Image(systemName: note.completed ? "checkmark.circle.fill" : "circle")
                                    .font(.title2)
                                    .foregroundStyle(note.completed ? .green : .indigo)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(note.completed ? "Đánh dấu chưa xong" : "Đánh dấu hoàn thành")

                            VStack(alignment: .leading, spacing: 6) {
                                Text(note.title)
                                    .font(.headline)
                                    .strikethrough(note.completed)
                                if !note.detail.isEmpty {
                                    Text(note.detail)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                }
                                Text(note.createdAt, style: .date)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .onDelete { offsets in
                        let visible = filteredNotes
                        store.delete(ids: Set(offsets.map { visible[$0].id }))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Study Note")
            .searchable(text: $query, prompt: "Tìm ghi chú")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showingEditor = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Thêm ghi chú")
                }
            }
            .sheet(isPresented: $showingEditor) {
                NoteEditor { title, detail in store.add(title: title, detail: detail) }
            }
        }
    }
}

struct NoteEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var detail = ""
    let onSave: (String, String) -> Void

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tiêu đề") {
                    TextField("Hôm nay bạn học được gì?", text: $title)
                }
                Section("Nội dung") {
                    TextEditor(text: $detail)
                        .frame(minHeight: 180)
                        .accessibilityLabel("Nội dung ghi chú")
                }
            }
            .navigationTitle("Ghi chú mới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onSave(cleanTitle, detail.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                    .disabled(cleanTitle.isEmpty)
                }
            }
        }
    }
}
