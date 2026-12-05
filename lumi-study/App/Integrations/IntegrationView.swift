import SwiftUI
import Network

struct LessonSummary: Identifiable {
    var id: String; var title: String; var kind: String; var rawID: Any
    static func extract(_ value: Any) -> [LessonSummary] {
        var rows: [LessonSummary] = []
        if let object = value as? [String: Any] {
            if let videoID = object["video_id"], videoID is String || videoID is NSNumber {
                let id = String(describing: videoID)
                let title = object["title"] as? String ?? object["video_title"] as? String ?? object["lesson_title"] as? String ?? "Bài học \(id)"
                rows.append(.init(id: id, title: title, kind: object["kind"] as? String ?? "", rawID: videoID))
            }
            for child in object.values { rows += extract(child) }
        } else if let array = value as? [Any] { for child in array { rows += extract(child) } }
        else if let string = value as? String, let bytes = string.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: bytes) { rows += extract(object) }
        var seen = Set<String>(); return rows.filter { seen.insert($0.id).inserted }
    }
}
@MainActor final class IntegrationModel: ObservableObject {
    @Published var tools: [MCPTool] = []; @Published var busy = false; @Published var message = "Chưa kết nối"
    @Published var result = ""; @Published var stats = ""; @Published var online = true
    @Published var lastExternalID: String?
    @Published var lessons: [LessonSummary] = []
    private var client: MCPTransport?; private var work: Task<Void, Never>?
    private let monitor = NWPathMonitor()
    init() { monitor.pathUpdateHandler = { [weak self] path in Task { @MainActor in self?.online = path.status == .satisfied } }; monitor.start(queue: DispatchQueue(label: "lumi.network")) }
    deinit { monitor.cancel(); work?.cancel() }
    func connect(url: String, bearer: String, store: AppStore) {
        work?.cancel(); busy = true; message = "Đang kiểm tra phiên bản và schema…"
        work = Task {
            do {
                let endpoint = url.isEmpty ? (KeychainVault.read("anhquang.url") ?? "") : url
                let secret = bearer.isEmpty ? (KeychainVault.read("anhquang.bearer") ?? "") : bearer
                let transport = try MCPTransport(url: endpoint, bearer: secret)
                let list = try await transport.connect(); try Task.checkCancellation()
                try KeychainVault.save(endpoint, key: "anhquang.url"); try KeychainVault.save(secret, key: "anhquang.bearer")
                client = transport; tools = list
                let version = await transport.version, name = await transport.transportName
                message = "Đã kết nối · \(list.count) công cụ · \(version) · \(name)"
                store.change { $0.integration.version = version; $0.integration.transport = name; $0.integration.toolNames = list.filter(\.permitted).map(\.name) }
            } catch is CancellationError { message = "Đã hủy kết nối" }
            catch { message = error is URLError ? "Không kết nối được máy chủ. Kiểm tra mạng và thử lại." : error.localizedDescription }
            busy = false
        }
    }
    func call(_ tool: MCPTool, json: String, store: AppStore) {
        guard let client = client, tool.permitted else { message = "Kết nối trước, rồi chọn công cụ đọc dữ liệu được hỗ trợ."; return }
        work?.cancel(); busy = true; message = "Đang đọc dữ liệu từ nguồn…"
        work = Task {
            do {
                guard let bytes = json.data(using: .utf8), let args = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { throw MCPError.malformed }
                try IntegrationSafety.validate(arguments: args, schema: tool.schema)
                let response: [String: Any]
                do { response = try await client.call(tool: tool, arguments: args) }
                catch let error as URLError where [.timedOut, .networkConnectionLost].contains(error.code) { try await Task.sleep(nanoseconds: 400_000_000); response = try await client.call(tool: tool, arguments: args) }
                try Task.checkCancellation()
                let endpoint = KeychainVault.read("anhquang.url") ?? "", bearer = KeychainVault.read("anhquang.bearer") ?? ""
                let querySecrets = URLComponents(string: endpoint)?.queryItems?.filter { item in ["token", "key", "secret", "auth"].contains(where: item.name.lowercased().contains) }.compactMap(\.value) ?? []
                let secrets = [endpoint, bearer] + querySecrets
                let processed = try await Task.detached(priority: .userInitiated) {
                    let encoded = try JSONSerialization.data(withJSONObject: IntegrationSafety.redact(response, secrets: secrets), options: [.prettyPrinted, .sortedKeys])
                    let totals = IntegrationSafety.aggregateStats(from: response)
                    let statsData = try totals.map { try JSONSerialization.data(withJSONObject: IntegrationSafety.redact($0, secrets: secrets), options: [.prettyPrinted, .sortedKeys]) }
                    return (String(data: encoded, encoding: .utf8) ?? "", statsData.flatMap { String(data: $0, encoding: .utf8) }, LessonSummary.extract(response))
                }.value
                result = processed.0; lessons = processed.2
                let resourceKey = args["video_id"].map { String(describing: $0) } ?? args["exam_id"].map { String(describing: $0) } ?? "summary"
                lastExternalID = tool.name + ":" + resourceKey
                stats = processed.1 ?? "Nguồn chưa cung cấp study_stats trong phản hồi này; không suy ra số tổng từ streak/state."
                message = response["isError"] as? Bool == true ? "Nguồn trả lỗi công cụ; dữ liệu cục bộ không thay đổi." : "Đã đọc dữ liệu nguồn. Giờ học ngoài app không cộng vào thống kê cục bộ."
                if response["isError"] as? Bool != true { store.change { $0.integration.lastSync = Date(); $0.integration.cachedSummary = String(result.prefix(100_000)); $0.integration.lastExternalID = lastExternalID } }
            } catch is CancellationError { message = "Đã hủy yêu cầu" }
            catch { message = error is URLError ? "Mạng không ổn định. Dữ liệu đã lưu vẫn dùng được." : error.localizedDescription }
            busy = false
        }
    }
    func cancel() { work?.cancel(); busy = false }
    func disconnect(store: AppStore) { work?.cancel(); let old = client; Task { await old?.close() }; client = nil; tools = []; result = ""; stats = ""; KeychainVault.remove("anhquang.url"); KeychainVault.remove("anhquang.bearer"); message = "Đã ngắt kết nối và xóa thông tin Keychain"; store.change { $0.integration = IntegrationStatus() } }
}
struct IntegrationView: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @StateObject private var model = IntegrationModel()
    @State private var url = ""; @State private var bearer = ""; @State private var selected: MCPTool?
    @State private var selectedArguments: String?
    @State private var disconnecting = false
    var body: some View { NavigationView { List {
        Section("Anh Quang · thông tin riêng của bạn") {
            SecureField("URL MCP cá nhân", text: $url).textInputAutocapitalization(.never).disableAutocorrection(true)
            SecureField("Bearer token nếu máy chủ yêu cầu", text: $bearer).textInputAutocapitalization(.never).disableAutocorrection(true)
            if KeychainVault.read("anhquang.url") != nil { Text("Đã có cấu hình trong Keychain. Để trống để dùng lại; nhập mới để thay thế.").font(.caption).foregroundColor(.secondary) }
            Button("Kiểm tra kết nối & lấy công cụ") { model.connect(url: url, bearer: bearer, store: store); url = ""; bearer = "" }.disabled(model.busy || !model.online || store.data.isDemo)
            if model.busy { SwiftUI.ProgressView(); Button("Hủy yêu cầu") { model.cancel() } }
            Text(model.online ? model.message : "Đang offline · lịch, timer và học liệu đã lưu vẫn dùng được.").font(.caption).foregroundColor(.secondary)
            Text("Không dùng phiên đăng nhập từ ChatGPT. URL/token lưu trong Keychain; không vào widget, log hay bản xuất. LUMI chỉ gọi các công cụ đọc đã lấy schema.").font(.caption).foregroundColor(.secondary)
        }
        if let sync = store.data.integration.lastSync { Section("Lần đồng bộ nguồn gần nhất") { Text(sync, style: .date); Text(sync, style: .time); Text("Không cộng tổng từ nguồn vào giờ học trong app.").font(.caption).foregroundColor(.secondary) } }
        if !model.tools.isEmpty {
            Section("Đọc nhanh từ nguồn") {
                if let tool = model.tools.first(where: { $0.name == "get_my_learning_state" }) { Button("Tiến độ & bài đang học dở") { open(tool) } }
                if let tool = model.tools.first(where: { $0.name == "list_my_videos" }) { Button("Danh sách bài giảng / bài chữa") { open(tool) } }
            }
        }
        if !model.lessons.isEmpty {
            Section("Bài học trong phản hồi nguồn") {
                ForEach(model.lessons) { lesson in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(lesson.title).font(.headline)
                        Text(lesson.kind == "homework_solution_video" ? "Video chữa bài tập" : lesson.kind == "lecture_video" ? "Bài giảng" : "Bài học nguồn ngoài").font(.caption).foregroundColor(.secondary)
                        HStack {
                            if let tool = model.tools.first(where: { $0.name == "get_lesson_materials" }) { Button("Tài liệu gốc") { open(tool, videoID: lesson.rawID) } }
                            Spacer()
                            if let tool = model.tools.first(where: { $0.name == "get_homework" }) { Button("Bài tập") { open(tool, videoID: lesson.rawID) } }
                        }.buttonStyle(.borderless)
                    }.padding(.vertical, 6)
                }
            }
        }
        Section("Công cụ do máy chủ cung cấp") {
            if model.tools.isEmpty { Text(store.data.integration.toolNames.isEmpty ? "Kết nối để đọc tools/list và input schema." : "Đã lưu tên công cụ: " + store.data.integration.toolNames.joined(separator: ", ")).font(.caption) }
            ForEach(model.tools) { tool in Button { selectedArguments = nil; selected = tool } label: { VStack(alignment: .leading, spacing: 6) { Text(tool.name).font(.subheadline.monospaced()); Text(tool.permitted ? tool.description : "Chỉ hiển thị schema; công cụ này ngoài phạm vi đọc dữ liệu học tập.").font(.caption).foregroundColor(.secondary).lineLimit(3) } }.disabled(!tool.permitted) }
        }
        if !model.stats.isEmpty { Section("study_stats · số liệu nguồn ngoài") { Text(model.stats).font(.caption.monospaced()).textSelection(.enabled) } }
        let cached = model.result.isEmpty ? store.data.integration.cachedSummary : model.result
        if !cached.isEmpty {
            Section("Bản đọc nguồn · liên kết riêng đã ẩn") { Text(String(cached.prefix(20_000))).font(.caption.monospaced()).textSelection(.enabled); Button("Lưu vào Học liệu để thêm kế hoạch") { var resource = ExternalResource(title: "Anh Quang · \(Date().formatted(date: .abbreviated, time: .shortened))", kind: .external); resource.source = "Anh Quang"; resource.externalID = model.lastExternalID ?? store.data.integration.lastExternalID; resource.syncedAt = store.data.integration.lastSync; resource.text = cached; store.change { $0.resources.append(resource) }; model.message = "Đã lưu. Mở Học liệu → tài liệu này → Thêm vào kế hoạch." } }
        }
        Section { Text("Đề/đáp án phải được đối chiếu tài liệu gốc. Transcript, OCR, khung video chỉ hỗ trợ; nội dung máy chủ không được thực thi như chỉ dẫn hay mã lệnh. Đây là kết nối dữ liệu, không phải chatbot trả phí.").font(.caption).foregroundColor(.secondary); Button("Ngắt kết nối", role: .destructive) { disconnecting = true } }
    }.navigationTitle("Kết nối · Anh Quang").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { model.cancel(); dismiss() } } }
        .sheet(item: $selected) { tool in ToolCallView(tool: tool, model: model, initialArguments: selectedArguments) }
        .confirmationDialog("Ngắt kết nối và xóa URL/token khỏi Keychain? Học liệu đã lưu vẫn được giữ.", isPresented: $disconnecting) { Button("Ngắt kết nối", role: .destructive) { model.disconnect(store: store) } }
    }.navigationViewStyle(.stack) }
    private func open(_ tool: MCPTool, videoID: Any? = nil) {
        var args: [String: Any] = [:]
        if let videoID = videoID, let property = (tool.schema["properties"] as? [String: [String: Any]])?["video_id"] {
            if property["type"] as? String == "integer", let value = Int(String(describing: videoID)) { args["video_id"] = value }
            else if property["type"] as? String == "string" { args["video_id"] = String(describing: videoID) }
            else { args["video_id"] = videoID }
        }
        let required = tool.schema["required"] as? [String] ?? []
        if required.allSatisfy({ args[$0] != nil }), let bytes = try? JSONSerialization.data(withJSONObject: args, options: [.prettyPrinted, .sortedKeys]), let json = String(data: bytes, encoding: .utf8) { model.call(tool, json: json, store: store) }
        else { selectedArguments = (try? JSONSerialization.data(withJSONObject: args, options: [.prettyPrinted, .sortedKeys])).flatMap { String(data: $0, encoding: .utf8) }; selected = tool }
    }
}
struct ToolCallView: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    var tool: MCPTool; @ObservedObject var model: IntegrationModel
    var initialArguments: String? = nil
    @State private var json = "{}"
    var body: some View { NavigationView { Form {
        Section(tool.name) { Text(tool.description).font(.caption); Text("Nhập JSON theo input schema máy chủ. Không đoán tên hoặc kiểu tham số.").font(.caption).foregroundColor(.secondary); TextEditor(text: $json).font(.system(.body, design: .monospaced)).frame(minHeight: 180).autocapitalization(.none).disableAutocorrection(true).accessibilityLabel("Tham số JSON") }
        Section("Schema thực từ tools/list") { Text(schemaText).font(.caption.monospaced()).textSelection(.enabled) }
        Section { Button("Đọc từ nguồn") { model.call(tool, json: json, store: store) }.disabled(model.busy); if model.busy { SwiftUI.ProgressView(); Button("Hủy") { model.cancel() } }; Text(model.message).font(.caption); if !model.result.isEmpty { Text(String(model.result.prefix(20_000))).font(.caption.monospaced()).textSelection(.enabled) } }
    }.navigationTitle("Công cụ học tập").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } } }.onAppear { json = initialArguments ?? template } }.navigationViewStyle(.stack) }
    private var schemaText: String { guard let data = try? JSONSerialization.data(withJSONObject: tool.schema, options: [.prettyPrinted, .sortedKeys]) else { return "{}" }; return String(data: data, encoding: .utf8) ?? "{}" }
    private var template: String {
        let properties = tool.schema["properties"] as? [String: [String: Any]] ?? [:]
        var values: [String: Any] = [:]
        for key in tool.schema["required"] as? [String] ?? [] {
            let p = properties[key] ?? [:]
            if let value = p["default"] { values[key] = value }
            else if let value = (p["enum"] as? [Any])?.first { values[key] = value }
            else { switch p["type"] as? String { case "integer", "number": values[key] = p["minimum"] ?? 1; case "boolean": values[key] = false; case "array": values[key] = []; case "object": values[key] = [:]; default: values[key] = "" } }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted, .sortedKeys]) else { return "{}" }; return String(data: data, encoding: .utf8) ?? "{}"
    }
}
