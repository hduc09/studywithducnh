import SwiftUI
import UniformTypeIdentifiers

struct LumiFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .data] }
    var bytes: Data
    init(_ bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws { guard let bytes = configuration.file.regularFileContents else { throw StorageError.invalidBackup }; self.bytes = bytes }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: bytes) }
}
struct BackupView: View {
    @EnvironmentObject var store: AppStore
    @State private var exporting = false; @State private var importing = false; @State private var busy = false
    @State private var document = LumiFile(Data()); @State private var contentType = UTType.json
    @State private var name = "LUMI-backup"; @State private var pending: BackupPackage?; @State private var status = ""
    var body: some View { Form {
        Section("Dữ liệu trên máy") { Text("SQLite có giao dịch và migration phiên bản 1 → 2. Không phụ thuộc iCloud. Sao lưu gồm việc, lịch, các đoạn học, kết quả, sổ lỗi, thẻ ôn và học liệu đã nhập."); Text("Không chứa URL/token Keychain. Dữ liệu Minh họa không được trộn vào dữ liệu thật.").font(.caption).foregroundColor(.secondary) }
        Section("Xuất") { Button("Tạo bản sao lưu có học liệu") { export(csv: false) }.disabled(busy); Button("Xuất lịch sử giờ học CSV") { export(csv: true) }.disabled(busy) }
        Section("Khôi phục") { Button("Chọn bản sao lưu JSON") { importing = true }.disabled(busy || store.active != nil); Button("Hoàn tác lần khôi phục gần nhất") { undoRestore() }.disabled(busy || store.active != nil); Text("Kết thúc phiên đang chạy trước khi khôi phục. App giữ một điểm khôi phục gần nhất và không ghi đè các tệp gốc trùng tên.").font(.caption).foregroundColor(.secondary) }
        if busy { SwiftUI.ProgressView("Đang xử lý ngoài luồng giao diện…") }
        if !status.isEmpty { Section { Text(status).font(.caption) } }
    }.navigationTitle("Sao lưu & Xuất dữ liệu").navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $exporting, document: document, contentType: contentType, defaultFilename: name) { result in if case .failure = result { status = "Chưa xuất file. Có thể thử lại." } else { status = "Đã xuất file theo nơi bạn chọn." } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { result in if case .success(let url) = result { readBackup(url) } }
        .confirmationDialog("Thay dữ liệu hiện tại bằng bản sao lưu đã kiểm tra? Kết nối Keychain không thay đổi.", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) { Button("Khôi phục") { if let package = pending { restore(package) }; pending = nil } }
    }
    private func export(csv: Bool) {
        busy = true; let snapshot = store.data, directory = store.directory
        Task {
            do {
                let bytes = try await Task.detached(priority: .userInitiated) {
                    if csv { return Data(Analytics.csv(data: snapshot).utf8) }
                    var files: [BackupFile] = []
                    for resource in snapshot.resources { if let path = resource.localFile { guard path.hasPrefix("Materials/"), !path.contains("..") else { throw StorageError.invalidBackup }; files.append(.init(path: path, data: try Data(contentsOf: directory.appendingPathComponent(path)))) } }
                    for sound in SoundFiles.list() where sound.hasPrefix("custom-") { files.append(.init(path: "Sounds/" + sound, data: try Data(contentsOf: SoundFiles.directory.appendingPathComponent(sound)))) }
                    let package = BackupPackage(data: snapshot, files: files); try package.validate(); return try JSONEncoder().encode(package)
                }.value
                document = LumiFile(bytes); contentType = csv ? .commaSeparatedText : .json; name = csv ? "LUMI-gio-hoc" : "LUMI-backup-v2"; exporting = true
            } catch { status = "Không tạo được bản xuất. Kiểm tra tệp đính kèm và dung lượng; giới hạn sao lưu 200 MB." }
            busy = false
        }
    }
    private func readBackup(_ url: URL) {
        busy = true
        Task {
            let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let package = try await Task.detached(priority: .userInitiated) {
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max
                    guard size <= 300 * 1024 * 1024 else { throw StorageError.invalidBackup }
                    let package = try JSONDecoder().decode(BackupPackage.self, from: Data(contentsOf: url, options: .mappedIfSafe)); try package.validate(); return package
                }.value
                guard package.data.isDemo == store.data.isDemo else { throw StorageError.invalidBackup }
                pending = package; status = "Đã kiểm tra bản v\(package.version): \(package.data.tasks.count) việc, \(package.data.sessions.count) phiên, \(package.files.count) tệp."
            } catch { status = "Không đọc được bản sao lưu, sai phiên bản hoặc khác chế độ thật/Minh họa." }
            busy = false
        }
    }
    private func restore(_ package: BackupPackage) {
        busy = true; let directory = store.directory, previous = store.data
        Task {
            do {
                let restored = try await Task.detached(priority: .userInitiated) {
                    var data = package.data; var renamed: [String: String] = [:]
                    try JSONEncoder().encode(previous).write(to: directory.appendingPathComponent("RecentRestore.json"), options: .atomic)
                    for file in package.files {
                        let sound = file.path.hasPrefix("Sounds/")
                        let base = sound ? SoundFiles.directory : directory
                        let originalPath = sound ? String(file.path.dropFirst(7)) : file.path
                        var targetPath = originalPath
                        let original = base.appendingPathComponent(originalPath)
                        if FileManager.default.fileExists(atPath: original.path), (try? Data(contentsOf: original)) != file.data {
                            targetPath = (sound ? "custom-restore-" : "Materials/") + UUID().uuidString + "." + original.pathExtension
                        }
                        renamed[file.path] = sound ? "Sounds/" + targetPath : targetPath
                        let destination = base.appendingPathComponent(targetPath)
                        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try file.data.write(to: destination, options: .atomic)
                    }
                    for i in data.resources.indices { if let old = data.resources[i].localFile { data.resources[i].localFile = renamed[old] ?? old } }
                    if let replacement = renamed["Sounds/" + data.preferences.sound] { data.preferences.sound = String(replacement.dropFirst(7)) }
                    for i in data.reminders.indices { if let replacement = renamed["Sounds/" + data.reminders[i].sound] { data.reminders[i].sound = String(replacement.dropFirst(7)) } }
                    guard data.sessions.filter({ !$0.status.isTerminal }).count <= 1 else { throw StorageError.invalidBackup }
                    for i in data.sessions.indices where data.sessions[i].official {
                        if SessionEngine.overlaps(data.sessions[i], with: Array(data.sessions.prefix(i)).filter(\.official)) { data.sessions[i].status = .needsReview; data.sessions[i].reviewReason = "Bản khôi phục có khoảng học chồng lấn; cần đối chiếu." }
                    }
                    return data
                }.value
                store.change { $0 = restored }; status = "Đã khôi phục. Bạn có thể hoàn tác lần gần nhất."
            } catch { status = "Khôi phục chưa hoàn tất. Dữ liệu trước đó vẫn được giữ; thử Hoàn tác nếu cần." }
            busy = false
        }
    }
    private func undoRestore() {
        busy = true; let directory = store.directory
        Task { do { let previous = try await Task.detached { try JSONDecoder().decode(AppData.self, from: Data(contentsOf: directory.appendingPathComponent("RecentRestore.json"))) }.value; store.change { $0 = previous }; status = "Đã trở lại dữ liệu trước lần khôi phục gần nhất." } catch { status = "Chưa có điểm khôi phục gần nhất." }; busy = false }
    }
}
struct WidgetDiagnostics: View {
    @EnvironmentObject var store: AppStore
    var body: some View { List {
        Section("Dữ liệu dùng chung") { Label(store.sharedContainerAvailable ? "Mở được App Group" : "Chưa mở được App Group", systemImage: store.sharedContainerAvailable ? "checkmark.circle" : "exclamationmark.circle"); Text(WidgetSnapshot.group).font(.caption.monospaced()); Text("Widget chỉ đọc snapshot tối thiểu; không chứa URL/token, không đọc trực tiếp SQLite.").font(.caption).foregroundColor(.secondary) }
        Section("Thêm widget trên iOS 15.5") { Text("1. Mở LUMI Study ít nhất một lần và hoàn tất hoặc bỏ qua thiết lập.\n2. Nhấn giữ màn hình chính → dấu + → tìm LUMI Study.\n3. Chọn Việc tiếp theo, Hôm nay, Kế hoạch hoặc Tiến bộ.\n4. Chạm widget để kiểm tra đúng việc / timer / báo cáo."); Text("Nếu cài qua TrollStore mà widget chưa hiện, mở lại app và kiểm tra đăng ký app trong TrollStore. App không tự sửa cấu hình hệ thống hoặc giả định thiết bị jailbreak.").font(.caption).foregroundColor(.secondary) }
        Section("Phạm vi đã biết") { Text("iOS 15.5: widget màn hình chính/Today và thông báo màn hình khóa. Không có nút pause hoạt động trực tiếp trong widget. Không dùng Live Activities hay Lock Screen accessory widget trong bản nền tảng này."); Text("App Group, widget và notification trên IPA cài qua TrollStore cần kiểm tra trên iPhone thật. Compile hoặc simulator không chứng minh bước cài thật.").font(.caption).foregroundColor(.secondary) }
    }.navigationTitle("Widget & TrollStore").navigationBarTitleDisplayMode(.inline) }
}
