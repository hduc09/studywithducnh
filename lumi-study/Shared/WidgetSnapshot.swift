import Foundation

struct WidgetTask: Codable, Identifiable {
    var id: String; var title: String; var subject: String; var color: String; var start: Date?; var minutes: Int; var done: Bool
}
struct WidgetSnapshot: Codable {
    static let group = "group.com.hduc09.lumistudy"
    static let fileName = "lumi-widget.json"
    var updatedAt: Date; var timeZoneID: String; var demo: Bool; var configured: Bool; var studiedMinutes: Int; var plannedMinutes: Int
    var tasks: [WidgetTask]; var reviewCount: Int; var weekMinutes: [Int]; var insight: String; var activeTitle: String?
    static var empty: WidgetSnapshot { .init(updatedAt: .distantPast, timeZoneID: "Asia/Ho_Chi_Minh", demo: false, configured: false, studiedMinutes: 0, plannedMinutes: 0, tasks: [], reviewCount: 0, weekMinutes: [], insight: "Mở LUMI Study để thiết lập.", activeTitle: nil) }
    static func load() -> WidgetSnapshot {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent(fileName),
              let data = try? Data(contentsOf: url), let snapshot = try? JSONDecoder().decode(Self.self, from: data) else { return .empty }
        return snapshot
    }
}
