import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import ImageIO

enum ResourceService {
    static func importFile(_ url: URL, into directory: URL) async throws -> ExternalResource {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try await Task.detached(priority: .userInitiated) {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey])
            guard (values.fileSize ?? Int.max) <= 100 * 1024 * 1024 else { throw StorageError.invalidBackup }
            let kind: ResourceKind
            if values.contentType?.conforms(to: .pdf) == true { kind = .pdf }
            else if values.contentType?.conforms(to: .image) == true { kind = .image }
            else if values.contentType?.conforms(to: .audio) == true { kind = .audio }
            else { throw StorageError.invalidBackup }
            let materialDirectory = directory.appendingPathComponent("Materials", isDirectory: true)
            try FileManager.default.createDirectory(at: materialDirectory, withIntermediateDirectories: true)
            let ext = String(url.pathExtension.filter { $0.isLetter || $0.isNumber }.prefix(8))
            let path = "Materials/\(UUID().uuidString).\(ext)"
            let destination = directory.appendingPathComponent(path)
            var coordinatorError: NSError?, copyError: Error?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinatorError) { reading in do { try FileManager.default.copyItem(at: reading, to: destination) } catch { copyError = error } }
            if let error = coordinatorError { throw error }
            if let error = copyError { throw error }
            var item = ExternalResource(title: url.deletingPathExtension().lastPathComponent, kind: kind); item.localFile = path
            if kind == .pdf && PDFDocument(url: destination) == nil { throw StorageError.database("PDF không đọc được") }
            return item
        }.value
    }
    static func thumbnail(_ url: URL) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1800, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }.value
    }
}
struct ResourceDetail: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    var resource: ExternalResource
    @State private var text = ""; @State private var addingTask = false; @State private var image: UIImage?
    @StateObject private var audio = SoundPlayer()
    var current: ExternalResource { store.data.resources.first { $0.id == resource.id } ?? resource }
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if let file = current.localFile {
                    let url = store.directory.appendingPathComponent(file)
                    if current.kind == .pdf { PDFReader(url: url, page: current.page) { page in store.change { state in if let index = state.resources.firstIndex(where: { $0.id == current.id }) { state.resources[index].page = page } } } }
                    else if current.kind == .image {
                        ScrollView([.vertical, .horizontal]) { if let image = image { Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: 1000).accessibilityLabel("Ảnh đề / tài liệu gốc") } else { Text("Đang đọc ảnh, hoặc ảnh không hỗ trợ.").padding(24) } }.task { image = await ResourceService.thumbnail(url) }
                    } else { VStack(spacing: 24) { Image(systemName: "waveform").font(.largeTitle); Text(current.title); PrimaryButton(title: audio.playing ? "Dừng nghe" : "Nghe âm thanh", icon: audio.playing ? "stop" : "play.fill") { if audio.playing { audio.stop() } else { audio.play(url) } } }.padding(24) }
                } else {
                    TextEditor(text: $text).padding(12).accessibilityLabel("Nội dung học liệu").onAppear { text = current.text }
                    if current.kind == .external { Text("Nguồn ngoài · bản lưu \(current.syncedAt?.formatted(date: .abbreviated, time: .shortened) ?? "chưa rõ") · liên kết riêng đã ẩn").font(.caption).foregroundColor(.secondary).padding(12) }
                }
                QuietButton(title: "Thêm vào kế hoạch", icon: "calendar.badge.plus") { addingTask = true }.padding(12)
            }.background(Lumi.background).navigationTitle(current.title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(current.localFile == nil ? "Lưu & đóng" : "Đóng") { if current.localFile == nil { store.change { state in if let i = state.resources.firstIndex(where: { $0.id == current.id }) { state.resources[i].text = text } } }; audio.stop(); dismiss() } } }
                .sheet(isPresented: $addingTask) { TaskEditor(task: linkedTask) }
        }.navigationViewStyle(.stack)
    }
    private var linkedTask: StudyTask { var task = StudyTask(title: current.title, subject: current.subject); task.resourceID = current.id; task.activity = current.kind == .external ? .lecture : .theory; return task }
}
struct PDFReader: View {
    var url: URL; var page: Int; var onPage: (Int) -> Void
    @State private var document: PDFDocument?; @State private var failed = false
    var body: some View {
        Group {
            if let document = document { PDFKitView(document: document, initialPage: page, onPage: onPage) }
            else if failed { Text("Không đọc được PDF. File gốc vẫn được giữ; thử nhập lại từ Files.").padding(24) }
            else { SwiftUI.ProgressView("Đang đọc PDF…") }
        }.task { let doc = await Task.detached(priority: .userInitiated) { PDFDocument(url: url) }.value; document = doc; failed = doc == nil }
    }
}
struct PDFKitView: UIViewRepresentable {
    var document: PDFDocument; var initialPage: Int; var onPage: (Int) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onPage: onPage) }
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView(); view.autoScales = true; view.displayMode = .singlePageContinuous; view.displayDirection = .vertical
        view.document = document; if let page = document.page(at: min(max(0, initialPage), max(0, document.pageCount - 1))) { view.go(to: page) }
        context.coordinator.token = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: view, queue: .main) { [weak view, weak coordinator = context.coordinator] _ in
            guard let view = view, let page = view.currentPage, let doc = view.document else { return }; coordinator?.onPage(doc.index(for: page))
        }; return view
    }
    func updateUIView(_ view: PDFView, context: Context) { context.coordinator.onPage = onPage }
    final class Coordinator {
        var onPage: (Int) -> Void; var token: NSObjectProtocol?
        init(onPage: @escaping (Int) -> Void) { self.onPage = onPage }
        deinit { if let token = token { NotificationCenter.default.removeObserver(token) } }
    }
}
