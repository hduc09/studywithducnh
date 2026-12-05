import SwiftUI
import UniformTypeIdentifiers

struct LearningView: View {
    @EnvironmentObject var store: AppStore
    @State private var section = "Học liệu"; @State private var query = ""
    @State private var importing = false; @State private var busy = false
    @State private var addNote = false; @State private var addMistake = false; @State private var addReview = false; @State private var addPractice = false
    @State private var resource: ExternalResource?; @State private var mistake: MistakeEntry?; @State private var review: ReviewItem?
    @State private var connection = false
    var body: some View {
        Screen(title: "Góc học liệu", eyebrow: "Hiểu · sửa · nhớ lại") {
            Picker("Nội dung", selection: $section) { ForEach(["Học liệu", "Sổ lỗi", "Ôn tập", "Thi thử"], id: \.self) { Text($0).tag($0) } }.pickerStyle(.segmented)
            HStack { Image(systemName: "magnifyingglass").foregroundColor(Lumi.secondary); TextField("Tìm trong mục đang mở", text: $query) }.padding(14).background(Lumi.surface).cornerRadius(14)
            if busy { SwiftUI.ProgressView("Đang nhập tài liệu…").frame(maxWidth: .infinity) }
            switch section {
            case "Học liệu":
                HStack { QuietButton(title: "Nhập Files", icon: "square.and.arrow.down") { importing = true }; Spacer(); QuietButton(title: "Ghi chú", icon: "square.and.pencil") { addNote = true } }
                if store.data.resources.isEmpty { EmptyCard(icon: "books.vertical", title: "Tủ sách đang chờ bạn", message: "Nhập PDF, ảnh hoặc ghi chú. Trang đang đọc được lưu lại; liên kết tài liệu với việc học và lỗi sai.") }
                ForEach(store.data.resources.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }) { item in
                    Button { resource = item } label: {
                        HStack(spacing: 16) { Image(systemName: item.kind == .pdf ? "doc.richtext" : item.kind == .image ? "photo" : "doc.text").font(.title2).foregroundColor(Lumi.mint); VStack(alignment: .leading, spacing: 6) { Text(item.title).font(.headline); Text(item.kind.rawValue + (item.kind == .pdf ? " · trang \(item.page + 1)" : "")).font(.caption).foregroundColor(Lumi.secondary) }; Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundColor(Lumi.secondary) }.lumiCard()
                    }.buttonStyle(.plain)
                }
                QuietButton(title: "Kết nối Anh Quang", icon: "link") { connection = true }
            case "Sổ lỗi":
                PrimaryButton(title: "Lưu một lỗi cần sửa", icon: "plus") { addMistake = true }
                if store.data.mistakes.isEmpty { EmptyCard(icon: "pencil.and.outline", title: "Mỗi lỗi là một đầu mối", message: "Lưu đề gốc, nguồn, đáp án đối chiếu và điều tự nhắc. Một lỗi chưa làm lại đúng sẽ được ưu tiên khi lên lịch.") }
                ForEach(store.data.mistakes.filter { query.isEmpty || ($0.topic + $0.question).localizedCaseInsensitiveContains(query) }.sorted { $0.createdAt > $1.createdAt }) { item in
                    Button { mistake = item } label: { VStack(alignment: .leading, spacing: 10) { SubjectTag(subject: item.subject); Text(item.topic).font(.headline); Text(item.question).font(.subheadline).lineLimit(3); Text(item.cause.rawValue + " · " + (item.reviews.last?.correct == true ? "Đã làm lại đúng" : "Cần xem lại")).font(.caption).foregroundColor(Lumi.secondary) }.lumiCard() }.buttonStyle(.plain)
                }
            case "Ôn tập":
                PrimaryButton(title: "Tạo flashcard", icon: "plus") { addReview = true }
                Text("Lịch ôn \(store.data.preferences.reviewDays.map(String.init).joined(separator: "–")) ngày · chỉnh trong Cài đặt. Đây là preset, không phải lịch tối ưu cho mọi người.").font(.caption).foregroundColor(Lumi.secondary)
                if store.data.reviews.isEmpty { EmptyCard(icon: "rectangle.on.rectangle", title: "Chưa có thẻ ôn", message: "Tạo từ một lỗi đã có lời giải đối chiếu hoặc ghi công thức kèm điều kiện áp dụng.") }
                ForEach(store.data.reviews.filter { query.isEmpty || ($0.topic + $0.front).localizedCaseInsensitiveContains(query) }.sorted { $0.due < $1.due }) { item in Button { review = item } label: { VStack(alignment: .leading, spacing: 10) { HStack { SubjectTag(subject: item.subject); Spacer(); Text(item.due <= store.now.wall ? "Đến hạn" : item.due.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundColor(item.due <= store.now.wall ? Lumi.mint : Lumi.secondary) }; Text(item.front).font(.headline).multilineTextAlignment(.leading) }.lumiCard() }.buttonStyle(.plain) }
            default:
                PrimaryButton(title: "Nhập kết quả đề", icon: "plus") { addPractice = true }
                if store.data.practices.isEmpty { EmptyCard(icon: "doc.text.magnifyingglass", title: "Chưa có đề đã làm", message: "Ghi nguồn, phiên bản đề và điều kiện làm bài để việc so sánh có ý nghĩa.") }
                ForEach(store.data.practices.sorted { $0.date > $1.date }.filter { query.isEmpty || $0.source.localizedCaseInsensitiveContains(query) }) { p in VStack(alignment: .leading, spacing: 10) { SubjectTag(subject: p.subject); Text(p.source).font(.headline); Text("\(p.score, specifier: "%.1f") / \(p.maxScore, specifier: "%.0f") · \(p.minutes) phút").font(.title3.weight(.semibold)); Text("\(p.formatID) · \(p.section) · \(p.conditions)").font(.caption).foregroundColor(Lumi.secondary) }.lumiCard() }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image, .audio], allowsMultipleSelection: false) { result in
            switch result { case .success(let urls): if let url = urls.first { importFile(url) }; case .failure: store.error = "Không mở được tệp. Bạn có thể thử lại từ Files." }
        }
        .sheet(isPresented: $addNote) { ResourceNoteEditor() }
        .sheet(isPresented: $addMistake) { MistakeEditor() }
        .sheet(isPresented: $addReview) { ReviewEditor() }
        .sheet(isPresented: $addPractice) { PracticeEditor() }
        .sheet(item: $resource) { ResourceDetail(resource: $0) }
        .sheet(item: $mistake) { MistakeDetail(original: $0) }
        .sheet(item: $review) { ReviewPlayer(original: $0) }
        .sheet(isPresented: $connection) { IntegrationView() }
    }
    private func importFile(_ url: URL) {
        busy = true
        Task {
            do { let item = try await ResourceService.importFile(url, into: store.directory); store.change { $0.resources.append(item) } }
            catch { store.error = "Nhập tài liệu thất bại. Kiểm tra file và thử lại; giới hạn mỗi file là 100 MB." }
            busy = false
        }
    }
}
struct ResourceNoteEditor: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State private var title = ""; @State private var text = ""; @State private var subject: Subject = .math
    var body: some View { NavigationView { Form { TextField("Tên ghi chú", text: $title); Picker("Môn", selection: $subject) { ForEach(Subject.allCases) { Text($0.name).tag($0) } }; TextEditor(text: $text).frame(minHeight: 220).accessibilityLabel("Nội dung ghi chú") }.navigationTitle("Ghi chú mới").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Lưu") { var item = ExternalResource(title: title, kind: .note); item.text = text; item.subject = subject; store.change { $0.resources.append(item) }; dismiss() }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) } } }.navigationViewStyle(.stack) }
}
