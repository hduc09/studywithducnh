import Foundation

public struct NotificationEvent: Identifiable, Equatable {
    public var id: String; public var title: String; public var body: String; public var fireAt: Date
    public var taskID: UUID?; public var sessionID: UUID?; public var sound: String; public var category: String
}
public enum NotificationPlan {
    public static func events(data: AppData, now: ClockSample) -> [NotificationEvent] {
        guard data.preferences.notificationsEnabled else { return [] }
        let c = data.preferences.calendar, p = data.preferences
        var items: [NotificationEvent] = []
        func append(id: String, title: String, body: String, date: Date, taskID: UUID? = nil, sessionID: UUID? = nil, sound: String, category: String = "LUMI_STUDY") {
            guard date > now.wall else { return }
            let hour = c.component(.hour, from: date)
            let quiet = p.quietStart == p.quietEnd ? true : (p.quietStart < p.quietEnd ? hour >= p.quietStart && hour < p.quietEnd : hour >= p.quietStart || hour < p.quietEnd)
            // User-requested focus completion is never silently dropped; quiet hours make it silent.
            if p.quietEnabled && quiet && !category.hasPrefix("LUMI_TIMER") { return }
            items.append(.init(id: "lumi." + id, title: p.hideNotificationDetails ? "LUMI Study" : title, body: p.hideNotificationDetails ? "Đến giờ học của bạn. Mở app để xem." : body, fireAt: date, taskID: taskID, sessionID: sessionID, sound: p.quietEnabled && quiet ? "silent" : sound, category: category))
        }
        for offset in 0..<7 {
            let day = c.date(byAdding: .day, value: offset, to: now.wall)!
            for block in Planner.blocks(on: day, data: data) where !block.fixed {
                guard let taskID = block.taskID, let task = data.tasks.first(where: { $0.id == taskID }), task.status == .todo || task.status == .inProgress else { continue }
                let key = "block.\(block.id).\(Int(c.startOfDay(for: block.start).timeIntervalSince1970))"
                append(id: key, title: "Sắp đến giờ học", body: "\(task.subject.name) · \(task.title) · \(block.minutes) phút", date: block.start, taskID: taskID, sound: p.sound)
            }
            for reminder in data.reminders where reminder.enabled {
                var date = reminder.date
                if !reminder.weekdays.isEmpty {
                    guard reminder.weekdays.contains(c.component(.weekday, from: day)) else { continue }
                    let comp = c.dateComponents([.hour, .minute], from: reminder.date)
                    date = c.date(bySettingHour: comp.hour ?? 0, minute: comp.minute ?? 0, second: 0, of: day)!
                } else if !c.isDate(date, inSameDayAs: day) { continue }
                let key = "reminder.\(reminder.id).\(Int(c.startOfDay(for: date).timeIntervalSince1970))"
                append(id: key, title: reminder.title, body: reminder.kind, date: date.addingTimeInterval(Double(-reminder.leadMinutes * 60)), taskID: reminder.taskID, sound: reminder.sound)
            }
        }
        for review in data.reviews where review.due > now.wall {
            append(id: "review.\(review.id)", title: "Đến lúc ôn lại", body: "\(review.subject.name) · \(review.topic)", date: review.due, sound: p.sound)
        }
        if let session = data.activeSession, session.status == .running, let remaining = session.remaining(at: now), remaining > 0 {
            append(id: "timer.\(session.id)", title: "Phiên tập trung đã hết giờ", body: "Mở app để ghi kết quả. Công việc chưa tự được đánh dấu hoàn thành.", date: now.wall.addingTimeInterval(remaining), taskID: session.taskID, sessionID: session.id, sound: p.sound, category: "LUMI_TIMER")
        }
        if let session = data.activeSession, session.status == .resting, let segment = session.segments.last {
            let remaining = Double(p.breakMinutes * 60) - segment.measured(at: now).seconds
            if remaining > 0 { append(id: "rest.\(session.id).\(segment.id)", title: "Giờ nghỉ đã hết", body: "Bạn có thể tiếp tục khi sẵn sàng. Chưa tự bắt đầu tính giờ học.", date: now.wall.addingTimeInterval(remaining), taskID: session.taskID, sessionID: session.id, sound: p.sound, category: "LUMI_TIMER_BREAK") }
        }
        // Stable identifiers, closest events first, space left for a test notification and snooze.
        return Array(Dictionary(grouping: items, by: \.id).compactMap { $0.value.first }.sorted { $0.fireAt < $1.fireAt }.prefix(60))
    }
    public static func snoozeID(original: String) -> String {
        original.hasPrefix("lumi.snooze.") ? original : "lumi.snooze." + original
    }
    public static func snoozeStillValid(originalID: String, sourceFireAt: Date?, sessionID: UUID?, data: AppData, now: ClockSample) -> Bool {
        guard data.preferences.notificationsEnabled else { return false }
        if originalID.hasPrefix("lumi.timer.") || originalID.hasPrefix("lumi.rest.") { return sessionID != nil && data.activeSession?.id == sessionID }
        guard let fire = sourceFireAt else { return false }
        // Reconstruct the original day's queue, including events that have already fired.
        let virtual = ClockSample(wall: fire.addingTimeInterval(-1), uptime: now.uptime + fire.timeIntervalSince(now.wall) - 1, bootID: now.bootID)
        return events(data: data, now: virtual).contains { $0.id == originalID && abs($0.fireAt.timeIntervalSince(fire)) < 1 }
    }
}
