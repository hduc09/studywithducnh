import SwiftUI

struct MistakeEditor: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State private var item: MistakeEntry
    init(existing: MistakeEntry? = nil, subject: Subject = .math, topic: String = "") { _item = State(initialValue: existing ?? .init(subject: subject, topic: topic, question: "")) }
    var body: some View { NavigationView { Form {
        Section("Đề gốc và nguồn") { Picker("Môn", selection: $item.subject) { ForEach(Subject.allCases) { Text($0.name).tag($0) } }; TextField("Chủ đề", text: $item.topic); TextEditor(text: $item.question).frame(minHeight: 100).accessibilityLabel("Đề bài gốc"); TextField("Nguồn học liệu", text: $item.source); TextField("Trang / số câu", text: $item.reference); Picker("Ảnh đề đã nhập", selection: $item.imageID) { Text("Không đính kèm").tag(Optional<UUID>.none); ForEach(store.data.resources.filter { $0.kind == .image }) { Text($0.title).tag(Optional($0.id)) } } }
        Section("Đối chiếu") { TextField("Đáp án đã làm", text: $item.answer); TextField("Lời giải / đáp án đối chiếu", text: $item.correction); Picker("Nguyên nhân", selection: $item.cause) { ForEach(MistakeCause.allCases, id: \.self) { Text($0.rawValue).tag($0) } }; TextField("Lời tự nhắc", text: $item.selfReminder); Text("Transcript, OCR và khung video chỉ hỗ trợ. Hãy kiểm tra đề, ký hiệu và đáp án theo tài liệu gốc.").font(.caption).foregroundColor(.secondary) }
    }.navigationTitle("Lưu lỗi sai").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Lưu") { store.change { state in if let i = state.mistakes.firstIndex(where: { $0.id == item.id }) { state.mistakes[i] = item } else { state.mistakes.append(item) } }; dismiss() }.disabled(item.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (item.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && item.imageID == nil)) } } }.navigationViewStyle(.stack) }
}
struct MistakeDetail: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    var original: MistakeEntry
    @State private var editing = false; @State private var card = false; @State private var task = false; @State private var image: ExternalResource?
    var item: MistakeEntry { store.data.mistakes.first { $0.id == original.id } ?? original }
    var body: some View { NavigationView { List {
        Section("Đề và nguồn") { SubjectTag(subject: item.subject); Text(item.topic).font(.headline); Text(item.question).textSelection(.enabled); Text("\(item.source) · \(item.reference)").font(.caption).foregroundColor(.secondary); if let resource = store.data.resources.first(where: { $0.id == item.imageID }) { Button("Xem ảnh gốc") { image = resource } } }
        Section("Đối chiếu") { Text("Đã làm: \(item.answer)"); Text("Lời giải: \(item.correction.isEmpty ? "Chưa đối chiếu" : item.correction)"); Text(item.cause.rawValue); Text(item.selfReminder) }
        Section { Button("Tạo việc chữa lỗi / ôn") { task = true }; Button("Tạo flashcard từ lỗi") { card = true }.disabled(item.correction.isEmpty); Button("Sửa nội dung") { editing = true } }
        Section("Làm lại · tự đối chiếu đề gốc") { Button("Tôi đã làm lại đúng, không gợi ý") { record(correct: true) }; Button("Vẫn chưa đúng") { record(correct: false) }; Text("Chỉ ghi lịch sử lỗi. Muốn thêm bằng chứng kiến thức, ghi lượt làm có mã câu trong Tiến bộ.").font(.caption).foregroundColor(.secondary) }
        Section("Lịch sử") { ForEach(Array(item.reviews.enumerated()), id: \.offset) { _, entry in Text("\(entry.correct ? "Đúng" : "Chưa đúng") · \(entry.date.formatted(date: .abbreviated, time: .shortened))") } }
    }.navigationTitle("Sổ lỗi").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } } }
        .sheet(isPresented: $editing) { MistakeEditor(existing: item) }
        .sheet(isPresented: $card) { ReviewEditor(mistake: item) }
        .sheet(isPresented: $task) { TaskEditor(task: correctionTask) }
        .sheet(item: $image) { ResourceDetail(resource: $0) }
    }.navigationViewStyle(.stack) }
    private var correctionTask: StudyTask { var t = StudyTask(title: "Chữa lỗi · \(item.topic)", subject: item.subject, topic: item.topic); t.activity = .correction; t.deadline = Date().addingTimeInterval(86400); t.priority = 3; return t }
    private func record(correct: Bool) { store.change { state in guard let i = state.mistakes.firstIndex(where: { $0.id == item.id }) else { return }; state.mistakes[i].reviews.append(.init(date: Date(), correct: correct, note: "Tự đối chiếu")) } }
}
struct ReviewEditor: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State var item: ReviewItem
    @State private var formula = false
    init(mistake: MistakeEntry? = nil) {
        var card = ReviewItem(subject: mistake?.subject ?? .math, topic: mistake?.topic ?? "", front: mistake?.question ?? "", back: mistake?.correction ?? "")
        card.mistakeID = mistake?.id; _item = State(initialValue: card)
    }
    var body: some View { NavigationView { Form {
        Picker("Môn", selection: $item.subject) { ForEach(Subject.allCases) { Text($0.name).tag($0) } }; TextField("Chủ đề", text: $item.topic)
        Section("Mặt trước") { TextEditor(text: $item.front).frame(minHeight: 80).accessibilityLabel("Câu hỏi flashcard") }
        Section("Mặt sau · đã đối chiếu nguồn") { TextEditor(text: $item.back).frame(minHeight: 100).accessibilityLabel("Đáp án flashcard"); Toggle("Đây là công thức", isOn: $formula); TextField("Điều kiện áp dụng", text: $item.conditions) }
        DatePicker("Ôn lần đầu", selection: $item.due)
    }.navigationTitle("Flashcard mới").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Lưu") { store.change { $0.reviews.append(item) }; dismiss() }.disabled(item.front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || item.back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (formula && item.conditions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)) } } }.navigationViewStyle(.stack) }
}
struct ReviewPlayer: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    var original: ReviewItem
    @State private var flipped = false
    var item: ReviewItem { store.data.reviews.first { $0.id == original.id } ?? original }
    var body: some View { NavigationView { ScrollView { VStack(alignment: .leading, spacing: 24) {
        SubjectTag(subject: item.subject); Text(item.topic).font(.title3.bold())
        Text(item.front).font(.title2).frame(maxWidth: .infinity, alignment: .leading).lumiCard()
        if flipped {
            VStack(alignment: .leading, spacing: 16) { Text(item.back).font(.body); if !item.conditions.isEmpty { Text("Điều kiện: \(item.conditions)").font(.subheadline).foregroundColor(Lumi.secondary) } }.lumiCard()
            Text("Đánh giá lần nhớ lại này").font(.headline)
            ForEach(ReviewOutcome.allCases, id: \.self) { outcome in QuietButton(title: outcome.rawValue, icon: "arrow.right") { store.change { state in guard let i = state.reviews.firstIndex(where: { $0.id == item.id }) else { return }; state.reviews[i].record(outcome, now: Date(), intervals: state.preferences.reviewDays, calendar: state.preferences.calendar) }; dismiss() } }
        } else { PrimaryButton(title: "Xem đáp án đối chiếu", icon: "arrow.triangle.2.circlepath") { flipped = true } }
    }.padding(20) }.background(Lumi.background).navigationTitle("Nhớ lại trước khi xem").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } } } }.navigationViewStyle(.stack) }
}
