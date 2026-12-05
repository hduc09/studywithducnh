import Foundation
import SQLite3

public enum StorageError: LocalizedError {
    case database(String), unsupportedVersion, invalidBackup
    public var errorDescription: String? {
        switch self {
        case .database(let text): return "Không lưu được dữ liệu: " + text
        case .unsupportedVersion: return "Dữ liệu thuộc phiên bản mới hơn. Hãy cập nhật app trước."
        case .invalidBackup: return "Bản sao lưu không hợp lệ hoặc chứa đường dẫn không an toàn."
        }
    }
}
public final class SQLiteRepository {
    private var db: OpaquePointer?
    public static let tables = ["goals", "formats", "topics", "tasks", "blocks", "sessions", "practices", "questions", "mistakes", "reviews", "reminders", "resources"]
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    public init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else { throw StorageError.database("Mở SQLite thất bại") }
        sqlite3_busy_timeout(db, 4000)
        do { try execute("PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON;"); try migrate() }
        catch { sqlite3_close(db); db = nil; throw error }
    }
    deinit { sqlite3_close(db) }
    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw StorageError.database(String(cString: sqlite3_errmsg(db))) }
    }
    private func migrate() throws {
        var query: OpaquePointer?; sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &query, nil)
        defer { sqlite3_finalize(query) }
        let version = sqlite3_step(query) == SQLITE_ROW ? Int(sqlite3_column_int(query, 0)) : 0
        guard version <= 2 else { throw StorageError.unsupportedVersion }
        try execute("BEGIN IMMEDIATE")
        do {
            if version < 1 {
                try execute("CREATE TABLE IF NOT EXISTS metadata (id TEXT PRIMARY KEY, payload BLOB NOT NULL)")
                for table in Self.tables { try execute("CREATE TABLE IF NOT EXISTS \(table) (id TEXT PRIMARY KEY, payload BLOB NOT NULL)") }
                try execute("PRAGMA user_version=1")
            }
            if version < 2 {
                for table in Self.tables { try execute("ALTER TABLE \(table) ADD COLUMN updated_at REAL NOT NULL DEFAULT 0") }
                try execute("PRAGMA user_version=2")
            }
            try execute("COMMIT")
        } catch { try? execute("ROLLBACK"); throw error }
    }
    private func write<T: Encodable>(_ item: T, id: String, table: String) throws {
        let data = try JSONEncoder().encode(item)
        var query: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT INTO \(table)(id,payload) VALUES(?,?)", -1, &query, nil) == SQLITE_OK else { throw StorageError.database("Chuẩn bị ghi thất bại") }
        defer { sqlite3_finalize(query) }
        sqlite3_bind_text(query, 1, id, -1, transient)
        _ = data.withUnsafeBytes { sqlite3_bind_blob(query, 2, $0.baseAddress, Int32(data.count), transient) }
        guard sqlite3_step(query) == SQLITE_DONE else { throw StorageError.database(String(cString: sqlite3_errmsg(db))) }
    }
    private func rows<T: Decodable>(_ type: T.Type, table: String) throws -> [T] {
        var query: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT payload FROM \(table) ORDER BY rowid", -1, &query, nil) == SQLITE_OK else { throw StorageError.database("Đọc bảng thất bại") }
        defer { sqlite3_finalize(query) }
        var items: [T] = []
        while true {
            let result = sqlite3_step(query)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW, let bytes = sqlite3_column_blob(query, 0) else { throw StorageError.database("Bản ghi hỏng") }
            let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(query, 0)))
            items.append(try JSONDecoder().decode(T.self, from: data))
        }
        return items
    }
    private struct Metadata: Codable { var schemaVersion: Int; var isDemo: Bool; var preferences: Preferences; var integration: IntegrationStatus }
    public func load() throws -> AppData {
        var data = AppData()
        if let meta = try rows(Metadata.self, table: "metadata").first {
            guard meta.schemaVersion <= 2 else { throw StorageError.unsupportedVersion }
            data.preferences = meta.preferences; data.isDemo = meta.isDemo; data.integration = meta.integration
        }
        data.goals = try rows(ExamGoal.self, table: "goals"); data.tasks = try rows(StudyTask.self, table: "tasks")
        let formats = try rows(ExamFormatVersion.self, table: "formats"); if !formats.isEmpty { data.formats = formats }
        data.topics = try rows(Topic.self, table: "topics"); data.blocks = try rows(ScheduleBlock.self, table: "blocks")
        data.sessions = try rows(StudySession.self, table: "sessions"); data.practices = try rows(PracticeAttempt.self, table: "practices")
        data.questions = try rows(QuestionAttempt.self, table: "questions"); data.mistakes = try rows(MistakeEntry.self, table: "mistakes")
        data.reviews = try rows(ReviewItem.self, table: "reviews"); data.reminders = try rows(Reminder.self, table: "reminders")
        data.resources = try rows(ExternalResource.self, table: "resources"); return data
    }
    public func save(_ data: AppData) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            for table in Self.tables + ["metadata"] { try execute("DELETE FROM \(table)") }
            try write(Metadata(schemaVersion: 2, isDemo: data.isDemo, preferences: data.preferences, integration: data.integration), id: "settings", table: "metadata")
            for item in data.goals { try write(item, id: item.id.uuidString, table: "goals") }
            for item in data.formats { try write(item, id: item.id, table: "formats") }
            for item in data.topics { try write(item, id: item.id.uuidString, table: "topics") }
            for item in data.tasks { try write(item, id: item.id.uuidString, table: "tasks") }
            for item in data.blocks { try write(item, id: item.id.uuidString, table: "blocks") }
            for item in data.sessions { try write(item, id: item.id.uuidString, table: "sessions") }
            for item in data.practices { try write(item, id: item.id.uuidString, table: "practices") }
            for item in data.questions { try write(item, id: item.id.uuidString, table: "questions") }
            for item in data.mistakes { try write(item, id: item.id.uuidString, table: "mistakes") }
            for item in data.reviews { try write(item, id: item.id.uuidString, table: "reviews") }
            for item in data.reminders { try write(item, id: item.id.uuidString, table: "reminders") }
            for item in data.resources { try write(item, id: item.id.uuidString, table: "resources") }
            try execute("COMMIT")
        } catch { try? execute("ROLLBACK"); throw error }
    }
}
public struct BackupFile: Codable, Equatable { public var path: String; public var data: Data }
public struct BackupPackage: Codable {
    public var version = 2; public var exportedAt = Date(); public var data: AppData; public var files: [BackupFile]
    public init(data: AppData, files: [BackupFile]) {
        var portable = data
        // Boot identity/raw clock anchors are device-local, never part of a portable export.
        // Segment durations and wall timestamps retain the study history. An imported open
        // session deliberately takes the timestamp/reconciliation path on another device.
        for i in portable.sessions.indices {
            for j in portable.sessions[i].segments.indices {
                portable.sessions[i].segments[j].start.uptime = 0
                portable.sessions[i].segments[j].start.bootID = "portable-backup"
                if var end = portable.sessions[i].segments[j].end { end.uptime = 0; end.bootID = "portable-backup"; portable.sessions[i].segments[j].end = end }
            }
        }
        self.data = portable; self.files = files
    }
    public func validate() throws {
        guard version == 2, data.schemaVersion <= 2, files.reduce(0, { $0 + $1.data.count }) <= 200 * 1024 * 1024 else { throw StorageError.invalidBackup }
        for file in files {
            guard !file.path.isEmpty, !file.path.hasPrefix("/"), !file.path.contains(".."), !file.path.contains("\\"), !file.path.contains(":"), file.path.hasPrefix("Materials/") || file.path.hasPrefix("Sounds/") else { throw StorageError.invalidBackup }
        }
        guard Set(data.tasks.map(\.id)).count == data.tasks.count, Set(data.sessions.map(\.id)).count == data.sessions.count else { throw StorageError.invalidBackup }
    }
}
