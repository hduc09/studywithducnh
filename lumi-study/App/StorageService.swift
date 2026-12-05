import Foundation

final class StorageService: @unchecked Sendable {
    let directory: URL
    let demo: Bool
    private let queue = DispatchQueue(label: "com.lumi.sqlite", qos: .userInitiated)
    private var repository: SQLiteRepository?
    init(demo: Bool, testing: Bool) {
        self.demo = demo
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let testID = ProcessInfo.processInfo.environment["LUMI_TEST_ID"].map { String($0.filter { $0.isLetter || $0.isNumber }.prefix(50)) } ?? UUID().uuidString
        directory = root.appendingPathComponent(testing ? "LUMI-Tests-\(testID)" : (demo ? "LUMI-Demo" : "LUMI"), isDirectory: true)
    }
    func load() async throws -> AppData {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do { let repo = try SQLiteRepository(url: self.directory.appendingPathComponent("lumi.sqlite")); self.repository = repo; continuation.resume(returning: try repo.load()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }
    func save(_ data: AppData, completion: @escaping (Error?) -> Void) {
        queue.async {
            do { guard let repo = self.repository else { throw StorageError.database("Kho dữ liệu chưa mở") }; try repo.save(data); completion(nil) }
            catch { completion(error) }
        }
    }
}
