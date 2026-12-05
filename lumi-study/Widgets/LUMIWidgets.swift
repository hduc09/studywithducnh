import SwiftUI
import WidgetKit

struct LumiEntry: TimelineEntry { var date: Date; var snapshot: WidgetSnapshot }
struct LumiProvider: TimelineProvider {
    func placeholder(in context: Context) -> LumiEntry { .init(date: Date(), snapshot: .empty) }
    func getSnapshot(in context: Context, completion: @escaping (LumiEntry) -> Void) { completion(.init(date: Date(), snapshot: WidgetSnapshot.load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LumiEntry>) -> Void) {
        let snapshot = WidgetSnapshot.load(), now = Date()
        let transitions = snapshot.tasks.flatMap { task -> [Date] in guard let start = task.start else { return [] }; return [start, start.addingTimeInterval(Double(task.minutes * 60))] }.filter { $0 > now && $0 < now.addingTimeInterval(6 * 3600) }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: snapshot.timeZoneID) ?? .current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let dates = ([now, midnight] + transitions).sorted()
        completion(.init(entries: dates.map { .init(date: $0, snapshot: snapshot) }, policy: .after(now.addingTimeInterval(30 * 60))))
    }
}
private extension Color { init(lumiHex hex: String) { let value = UInt64(hex, radix: 16) ?? 0; self.init(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255) } }
struct LumiWidgetView: View {
    @Environment(\.colorScheme) var colorScheme
    var entry: LumiEntry; var kind: String
    var background: Color { colorScheme == .dark ? Color(lumiHex: "0B1020") : Color(lumiHex: "F6F5F1") }
    var foreground: Color { colorScheme == .dark ? Color(lumiHex: "F5F7FC") : Color(lumiHex: "182234") }
    var mint: Color { colorScheme == .dark ? Color(lumiHex: "77E2C3") : Color(lumiHex: "0E6B57") }
    func subjectInk(_ hex: String) -> Color {
        let light = ["7C9CFF": "3654AC", "F2BD63": "835500", "58CCB5": "006A58", "E59BA6": "9A3D54", "B79BFF": "6740A4", "9EB8CA": "426178"]
        return Color(lumiHex: colorScheme == .dark ? hex : (light[hex] ?? "426178"))
    }
    var next: WidgetTask? { entry.snapshot.tasks.first { !$0.done && ($0.start?.addingTimeInterval(Double($0.minutes * 60)) ?? .distantFuture) > entry.date } }
    var stale: Bool { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: entry.snapshot.timeZoneID) ?? .current; return !c.isDate(entry.date, inSameDayAs: entry.snapshot.updatedAt) || entry.date.timeIntervalSince(entry.snapshot.updatedAt) > 24 * 3600 }
    var body: some View {
        if #available(iOS 17.0, *) { content.containerBackground(background, for: .widget) }
        else { content.padding(16).background(background) }
    }
    var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Label("LUMI", systemImage: "sparkle").font(.system(size: 11, weight: .bold)).foregroundColor(mint); Spacer(); if stale && entry.snapshot.configured { Text("Dữ liệu cũ").font(.caption2).foregroundColor(.secondary) } }
            if !entry.snapshot.configured {
                Text("Một nhịp học\ncủa riêng bạn.").font(.headline)
                Text("Mở app để thiết lập widget.").font(.caption).foregroundColor(.secondary)
            } else if stale {
                Text("Mở app để cập nhật\nnhịp học hôm nay.").font(.headline)
                Text("Cập nhật gần nhất:").font(.caption).foregroundColor(.secondary)
                Text(entry.snapshot.updatedAt, style: .date).font(.caption).foregroundColor(.secondary)
            } else if kind == "next" {
                if let next = next {
                    Text(next.subject).font(.caption.weight(.semibold)).foregroundColor(subjectInk(next.color))
                    Text(next.title).font(.headline).lineLimit(2)
                    Spacer(minLength: 0)
                    HStack { if let start = next.start { Text(start, style: .time) }; Text("· \(next.minutes) phút") }.font(.caption).foregroundColor(.secondary)
                } else { Text("Đã hết việc\ntrong lịch hôm nay.").font(.headline); Text("Mở app để xem việc chưa xếp.").font(.caption).foregroundColor(.secondary) }
            } else if kind == "today" {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) { Text("\(entry.snapshot.studiedMinutes)").font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit(); Text("phút đã học").font(.caption).foregroundColor(.secondary); Text("/ \(entry.snapshot.plannedMinutes) kế hoạch").font(.caption2).foregroundColor(.secondary) }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 10) { ForEach(entry.snapshot.tasks.prefix(3)) { task in taskLink(task) }; if entry.snapshot.tasks.isEmpty { Text("Chưa có lịch").font(.caption).foregroundColor(.secondary) } }.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else if kind == "plan" {
                Text("Khoảng học tiếp theo").font(.title3.bold())
                ForEach(entry.snapshot.tasks.prefix(5)) { task in taskLink(task) }
                if entry.snapshot.tasks.isEmpty { Text("Chưa có phiên trong kế hoạch.").font(.subheadline).foregroundColor(.secondary) }
                Spacer(minLength: 0)
                Divider()
                HStack { Text("\(entry.snapshot.reviewCount) bài đến hạn ôn"); Spacer(); Text("\(entry.snapshot.studiedMinutes)/\(entry.snapshot.plannedMinutes) phút") }.font(.caption).foregroundColor(.secondary)
            } else {
                HStack(alignment: .bottom, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) { Text("7 ngày qua").font(.caption).foregroundColor(.secondary); Text("\(entry.snapshot.weekMinutes.reduce(0, +)) phút").font(.title2.bold()) }
                    HStack(alignment: .bottom, spacing: 5) { ForEach(Array(entry.snapshot.weekMinutes.enumerated()), id: \.offset) { _, value in RoundedRectangle(cornerRadius: 3).fill(mint.opacity(value == 0 ? 0.15 : 0.85)).frame(height: max(3, 50 * Double(value) / Double(max(1, entry.snapshot.weekMinutes.max() ?? 1)))) } }.frame(maxWidth: .infinity, maxHeight: 55, alignment: .bottom)
                }
                Text(entry.snapshot.insight).font(.caption).foregroundColor(.secondary).lineLimit(3)
            }
            if let title = entry.snapshot.activeTitle { Text("Phiên đang mở · \(title)").font(.caption2).foregroundColor(mint).lineLimit(1) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).foregroundColor(foreground)
            .widgetURL(URL(string: kind == "next" ? (next.map { "lumi://task/\($0.id)" } ?? "lumi://planner") : kind == "progress" ? "lumi://progress" : kind == "today" ? "lumi://today" : "lumi://planner"))
    }
    func taskLink(_ task: WidgetTask) -> some View {
        Link(destination: URL(string: "lumi://task/\(task.id)")!) {
            HStack(alignment: .top, spacing: 8) { RoundedRectangle(cornerRadius: 2).fill(Color(lumiHex: task.color)).frame(width: 3); VStack(alignment: .leading, spacing: 3) { Text(task.title).strikethrough(task.done, color: foreground).font(.caption.weight(.semibold)).lineLimit(2); HStack { if let start = task.start { Text(start, style: .time) }; Text("\(task.minutes) phút") }.font(.caption2).foregroundColor(.secondary) }; Spacer(minLength: 0) }.frame(minHeight: 28)
        }
    }
}
struct NextTaskWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "lumi.next", provider: LumiProvider()) { LumiWidgetView(entry: $0, kind: "next") }.configurationDisplayName("Việc tiếp theo").description("Môn, việc và thời lượng. Chạm để mở đúng việc.").supportedFamilies([.systemSmall]) }
}
struct TodayWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "lumi.today", provider: LumiProvider()) { LumiWidgetView(entry: $0, kind: "today") }.configurationDisplayName("Hôm nay").description("Phút học và tối đa ba việc trong lịch.").supportedFamilies([.systemMedium]) }
}
struct PlanWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "lumi.plan", provider: LumiProvider()) { LumiWidgetView(entry: $0, kind: "plan") }.configurationDisplayName("Kế hoạch").description("Timeline gần nhất, bài đến hạn ôn và mục tiêu ngày.").supportedFamilies([.systemLarge]) }
}
struct ProgressWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "lumi.progress", provider: LumiProvider()) { LumiWidgetView(entry: $0, kind: "progress") }.configurationDisplayName("Tiến bộ").description("Phút học trong tuần và nhận xét từ dữ liệu đã lưu.").supportedFamilies([.systemMedium]) }
}
@main struct LUMIWidgetBundle: WidgetBundle { var body: some Widget { NextTaskWidget(); TodayWidget(); PlanWidget(); ProgressWidget() } }
