import Foundation

enum MCPError: LocalizedError {
    case invalidURL, http(Int), rpc(Int, [String]), malformed, timeout, disconnected, unsafeRedirect, unsupported
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Nhập URL HTTPS MCP hợp lệ; có thể dùng HTTP trên localhost."
        case .http(let code): return code == 401 || code == 403 ? "Kết nối hết quyền hoặc cần thông tin xác thực riêng của app." : "Máy chủ trả HTTP \(code). Kiểm tra transport và URL MCP."
        case .rpc(let code, _): return "Máy chủ trả lỗi MCP \(code). Kiểm tra schema và quyền học liệu."
        case .timeout: return "Kết nối quá thời gian chờ. Dữ liệu học trên máy vẫn dùng được."
        case .disconnected: return "Đã ngắt kết nối."
        case .unsafeRedirect: return "Máy chủ chuyển sang địa chỉ khác nguồn; app không chuyển thông tin xác thực."
        case .unsupported: return "Chưa tìm được phiên bản hoặc transport MCP tương thích."
        case .malformed: return "Phản hồi MCP không đúng định dạng được hỗ trợ."
        }
    }
}
struct MCPTool: Identifiable {
    var name: String; var description: String; var schema: [String: Any]
    var id: String { name }
    var permitted: Bool { IntegrationSafety.readTools.contains(name) }
}
final class SameOriginRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let old = task.originalRequest?.url, let next = request.url, old.scheme == next.scheme, old.host == next.host, old.port == next.port else { completionHandler(nil); return }
        completionHandler(request)
    }
}
enum RPCWire {
    static func response(_ object: [String: Any]) throws -> [String: Any] {
        if let error = object["error"] as? [String: Any] { throw MCPError.rpc(error["code"] as? Int ?? -1, (error["data"] as? [String: Any])?["supported"] as? [String] ?? []) }
        guard let result = object["result"] as? [String: Any] else { throw MCPError.malformed }; return result
    }
    static func execute(_ request: URLRequest, id: Int?, notification: Bool = false) async throws -> ([String: Any], String?) {
        let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForRequest = 20; config.timeoutIntervalForResource = 35
        let session = URLSession(configuration: config, delegate: SameOriginRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        return try await withThrowingTaskGroup(of: ([String: Any], String?).self) { group in
            group.addTask {
                let (bytes, response) = try await session.bytes(for: request)
                guard let http = response as? HTTPURLResponse else { throw MCPError.malformed }
                guard (200..<300).contains(http.statusCode) else { throw MCPError.http(http.statusCode) }
                let sessionID = http.value(forHTTPHeaderField: "Mcp-Session-Id")
                if notification { return ([:], sessionID) }
                let isSSE = http.value(forHTTPHeaderField: "Content-Type")?.lowercased().contains("text/event-stream") == true
                if isSSE {
                    var dataLines: [String] = [], count = 0
                    for try await line in bytes.lines {
                        try Task.checkCancellation(); count += line.utf8.count
                        guard count < 12 * 1024 * 1024 else { throw MCPError.malformed }
                        if line.isEmpty {
                            if let data = dataLines.joined(separator: "\n").data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let wanted = id, (obj["id"] as? Int) == wanted { return (try responseObject(obj), sessionID) }
                            dataLines = []
                        } else if line.hasPrefix("data:") { dataLines.append(String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)) }
                    }
                    if let data = dataLines.joined(separator: "\n").data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return (try responseObject(obj), sessionID) }
                    throw MCPError.malformed
                }
                var data = Data()
                for try await byte in bytes { data.append(byte); if data.count > 12 * 1024 * 1024 { throw MCPError.malformed } }
                guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw MCPError.malformed }
                if let id = id, let returned = obj["id"] as? Int, returned != id { throw MCPError.malformed }
                return (try responseObject(obj), sessionID)
            }
            group.addTask { try await Task.sleep(nanoseconds: 25_000_000_000); throw MCPError.timeout }
            guard let result = try await group.next() else { throw MCPError.timeout }; group.cancelAll(); return result
        }
    }
    private static func responseObject(_ object: [String: Any]) throws -> [String: Any] { try response(object) }
}
final class LegacySSE: NSObject, URLSessionDataDelegate {
    private let lock = NSLock()
    private var buffer = Data()
    private var endpointWaiter: CheckedContinuation<URL, Error>?
    private var waiters: [Int: CheckedContinuation<[String: Any], Error>] = [:]
    private var session: URLSession?
    private var origin: URL?
    func open(_ request: URLRequest) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock(); endpointWaiter = continuation; origin = request.url; lock.unlock()
            let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForRequest = 25; config.timeoutIntervalForResource = 3600
            session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            session?.dataTask(with: request).resume()
            Task { try? await Task.sleep(nanoseconds: 20_000_000_000); self.failEndpoint(MCPError.timeout) }
        }
    }
    func request(id: Int, send: @escaping () async throws -> Void) async throws -> [String: Any] {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock(); waiters[id] = continuation; lock.unlock()
                Task { do { try await send() } catch { self.finish(id, result: .failure(error)) } }
                Task { try? await Task.sleep(nanoseconds: 25_000_000_000); self.finish(id, result: .failure(MCPError.timeout)) }
            }
        }, onCancel: { self.finish(id, result: .failure(CancellationError())) })
    }
    private func finish(_ id: Int, result: Result<[String: Any], Error>) { lock.lock(); let waiter = waiters.removeValue(forKey: id); lock.unlock(); waiter?.resume(with: result) }
    private func failEndpoint(_ error: Error) { lock.lock(); let waiter = endpointWaiter; endpointWaiter = nil; lock.unlock(); waiter?.resume(throwing: error) }
    func stop() {
        session?.invalidateAndCancel(); failEndpoint(MCPError.disconnected)
        lock.lock(); let all = waiters; waiters = [:]; lock.unlock(); all.values.forEach { $0.resume(throwing: MCPError.disconnected) }
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.value(forHTTPHeaderField: "Content-Type")?.contains("text/event-stream") == true else { completionHandler(.cancel); failEndpoint(MCPError.unsupported); return }; completionHandler(.allow)
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let old = origin, let next = request.url, old.host == next.host, old.scheme == next.scheme, old.port == next.port else { completionHandler(nil); failEndpoint(MCPError.unsafeRedirect); return }; completionHandler(request)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        buffer.append(data)
        guard buffer.count < 12 * 1024 * 1024 else { stop(); return }
        while let range = buffer.range(of: Data("\n\n".utf8)) ?? buffer.range(of: Data("\r\n\r\n".utf8)) {
            let event = String(data: buffer[..<range.lowerBound], encoding: .utf8) ?? ""; buffer.removeSubrange(..<range.upperBound)
            let lines = event.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
            let type = lines.first { $0.hasPrefix("event:") }.map { String($0.dropFirst(6)).trimmingCharacters(in: .whitespaces) }
            let payload = lines.filter { $0.hasPrefix("data:") }.map { String($0.dropFirst(5)).trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
            if type == "endpoint", let origin = origin, let endpoint = URL(string: payload, relativeTo: origin)?.absoluteURL {
                guard endpoint.host == origin.host, endpoint.scheme == origin.scheme, endpoint.port == origin.port else { failEndpoint(MCPError.unsafeRedirect); continue }
                lock.lock(); let waiter = endpointWaiter; endpointWaiter = nil; lock.unlock(); waiter?.resume(returning: endpoint)
            } else if let bytes = payload.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any], let id = object["id"] as? Int {
                do { finish(id, result: .success(try RPCWire.response(object))) } catch { finish(id, result: .failure(error)) }
            }
        }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        failEndpoint(error ?? MCPError.disconnected)
        lock.lock(); let all = waiters; waiters = [:]; lock.unlock(); all.values.forEach { $0.resume(throwing: error ?? MCPError.disconnected) }
    }
}
actor MCPTransport {
    private let url: URL; private let bearer: String
    private var endpoint: URL; private var legacy: LegacySSE?
    private var sessionID: String?; private var nextID = 0
    private(set) var version = "2026-07-28"
    private(set) var transportName = "Streamable HTTP"
    deinit { legacy?.stop() }
    init(url: String, bearer: String) throws {
        guard let parsed = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)), let host = parsed.host, parsed.user == nil, parsed.password == nil,
              parsed.scheme == "https" || (parsed.scheme == "http" && ["localhost", "127.0.0.1", "::1"].contains(host)) else { throw MCPError.invalidURL }
        self.url = parsed; endpoint = parsed; self.bearer = bearer
    }
    private func request(method: String, params: [String: Any], notification: Bool = false) async throws -> [String: Any] {
        try Task.checkCancellation(); nextID += 1; let id = nextID
        var parameters = params
        let modern = version == "2026-07-28"
        if modern { parameters["_meta"] = ["io.modelcontextprotocol/protocolVersion": version, "io.modelcontextprotocol/clientCapabilities": [:], "io.modelcontextprotocol/clientInfo": ["name": "LUMI Study", "version": "1.0"]] }
        var object: [String: Any] = ["jsonrpc": "2.0", "method": method, "params": parameters]
        if !notification { object["id"] = id }
        var request = URLRequest(url: endpoint); request.httpMethod = "POST"; request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type"); request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(version, forHTTPHeaderField: "MCP-Protocol-Version")
        if modern { request.setValue(method, forHTTPHeaderField: "Mcp-Method"); if let name = params["name"] as? String { request.setValue(name, forHTTPHeaderField: "Mcp-Name") } }
        if !modern, let sessionID = sessionID { request.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id") }
        if !bearer.isEmpty { request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONSerialization.data(withJSONObject: object)
        if let legacy = legacy, !notification {
            let outgoing = request
            return try await legacy.request(id: id) { _ = try await RPCWire.execute(outgoing, id: nil, notification: true) }
        }
        let (result, returnedSession) = try await RPCWire.execute(request, id: notification ? nil : id, notification: notification)
        if !modern, let returnedSession = returnedSession { sessionID = returnedSession }; return result
    }
    func connect() async throws -> [MCPTool] {
        do { _ = try await request(method: "server/discover", params: [:]) }
        catch {
            if case MCPError.http(let code) = error, code == 401 || code == 403 { throw error }
            version = "2025-11-25"
            do { try await initialize() }
            catch {
                if case MCPError.http(let code) = error, code == 401 || code == 403 { throw error }
                var get = URLRequest(url: url); get.setValue("text/event-stream", forHTTPHeaderField: "Accept"); if !bearer.isEmpty { get.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
                let bridge = LegacySSE(); legacy = bridge; endpoint = try await bridge.open(get); transportName = "HTTP + SSE (2024)"; version = "2024-11-05"
                try await initialize()
            }
        }
        var tools: [MCPTool] = [], cursor: String?
        for _ in 0..<10 {
            let result = try await request(method: "tools/list", params: cursor.map { ["cursor": $0] } ?? [:])
            guard let list = result["tools"] as? [[String: Any]] else { throw MCPError.malformed }
            tools += list.compactMap { tool in guard let name = tool["name"] as? String, let schema = tool["inputSchema"] as? [String: Any] else { return nil }; return .init(name: name, description: IntegrationSafety.redact(tool["description"] as? String ?? "") as? String ?? "", schema: schema) }
            cursor = result["nextCursor"] as? String; if cursor == nil { break }
        }
        return tools
    }
    private func initialize() async throws {
        let result = try await request(method: "initialize", params: ["protocolVersion": version, "capabilities": [:], "clientInfo": ["name": "LUMI Study", "version": "1.0"]])
        guard let selected = result["protocolVersion"] as? String, ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"].contains(selected) else { throw MCPError.unsupported }
        version = selected; _ = try await request(method: "notifications/initialized", params: [:], notification: true)
    }
    func call(tool: MCPTool, arguments: [String: Any]) async throws -> [String: Any] {
        guard tool.permitted else { throw MCPError.unsupported }; try IntegrationSafety.validate(arguments: arguments, schema: tool.schema)
        return try await request(method: "tools/call", params: ["name": tool.name, "arguments": arguments])
    }
    func close() async {
        legacy?.stop(); legacy = nil
        if let id = sessionID {
            var request = URLRequest(url: endpoint); request.httpMethod = "DELETE"; request.setValue(id, forHTTPHeaderField: "Mcp-Session-Id"); request.setValue(version, forHTTPHeaderField: "MCP-Protocol-Version"); if !bearer.isEmpty { request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
            let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForRequest = 10
            let session = URLSession(configuration: config, delegate: SameOriginRedirect(), delegateQueue: nil)
            _ = try? await session.data(for: request); session.invalidateAndCancel()
        }; sessionID = nil
    }
}
