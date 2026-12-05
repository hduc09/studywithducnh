import Foundation

public struct PlanProposal: Equatable {
    public var day: Date; public var before: [ScheduleBlock]; public var after: [ScheduleBlock]
    public var unplaced: [String]; public var reasons: [String]
}
public enum Planner {
    public static func blocks(on day: Date, data: AppData) -> [ScheduleBlock] {
        data.blocks.compactMap { $0.occurrence(on: day, calendar: data.preferences.calendar) }.sorted { $0.start < $1.start }
    }
    public static func propose(data: AppData, day: Date, now: Date, budget: Int? = nil) -> PlanProposal {
        let c = data.preferences.calendar, p = data.preferences
        let startOfDay = c.startOfDay(for: day)
        let endOfDay = c.date(byAdding: .day, value: 1, to: startOfDay)!
        let windowStart = c.date(bySettingHour: p.dayStartHour, minute: 0, second: 0, of: day)!
        let windowEnd = c.date(bySettingHour: p.dayEndHour, minute: 0, second: 0, of: day)!
        let before = data.blocks
        let keep = data.blocks.filter { block in
            block.fixed || block.locked || !block.weekdays.isEmpty || !c.isDate(block.start, inSameDayAs: day) || block.start < now
        }
        let busy = keep.compactMap { $0.occurrence(on: day, calendar: c) }
        var slots: [DateInterval] = []
        let start = max(windowStart, now)
        let finish = windowEnd.addingTimeInterval(-10 * 60) // Real buffer; never fills every minute.
        if finish > start { slots = [.init(start: start, end: finish)] }
        for block in busy {
            slots = slots.flatMap { slot -> [DateInterval] in
                guard block.start < slot.end && block.end > slot.start else { return [slot] }
                var result: [DateInterval] = []
                if block.start > slot.start { result.append(.init(start: slot.start, end: block.start)) }
                if block.end < slot.end { result.append(.init(start: block.end, end: slot.end)) }
                return result
            }
        }
        let studied = Int(Analytics.seconds(in: .init(start: startOfDay, end: endOfDay), sessions: data.sessions) / 60)
        let lockedFuture = busy.filter { !$0.fixed && $0.end > now }.reduce(0) { $0 + Int($1.end.timeIntervalSince(max(now, $1.start)) / 60) }
        var remainingBudget = max(0, min(p.dailyLimit - studied - lockedFuture, budget ?? p.dailyLimit))
        let candidates = data.tasks.filter { $0.status == .todo || $0.status == .inProgress }.sorted {
            score($0, data: data, now: now) > score($1, data: data, now: now)
        }
        var additions: [ScheduleBlock] = [], unplaced: [String] = [], reasons: [String] = []
        for task in candidates {
            let completed = data.sessions.filter { $0.taskID == task.id && $0.official }.reduce(0) { $0 + Int($1.recordedSeconds / 60) }
            let reserved = keep.filter { $0.taskID == task.id && $0.end > now }.reduce(0) { $0 + $1.minutes }
            var needed = max(0, task.estimatedMinutes - completed - reserved)
            let reason = explanation(task, data: data, now: now)
            while needed > 0 && remainingBudget > 0 && !slots.isEmpty {
                var slot = slots.removeFirst()
                let fit = Int(slot.duration / 60)
                let chunk = min(needed, remainingBudget, max(10, p.sessionMinutes), fit)
                if chunk < min(10, needed) { continue }
                var block = ScheduleBlock(taskID: task.id, title: task.title, start: slot.start, end: slot.start.addingTimeInterval(Double(chunk * 60)))
                block.reason = reason; additions.append(block)
                needed -= chunk; remainingBudget -= chunk
                let next = block.end.addingTimeInterval(Double(max(0, p.breakMinutes) * 60))
                if next < slot.end { slot = .init(start: next, end: slot.end); slots.insert(slot, at: 0) }
            }
            if needed > 0 { unplaced.append("\(task.title) · còn \(needed) phút chưa xếp") }
            if additions.contains(where: { $0.taskID == task.id }) { reasons.append("\(task.title): \(reason)") }
        }
        return .init(day: day, before: before, after: keep + additions, unplaced: unplaced, reasons: reasons)
    }
    private static func score(_ task: StudyTask, data: AppData, now: Date) -> Double {
        let deadline = task.deadline.map { max(-72, min(168, $0.timeIntervalSince(now) / 3600)) } ?? 168
        let errors = data.mistakes.filter { $0.subject == task.subject && $0.topic == task.topic && $0.reviews.last?.correct != true }.count
        let goalGap = data.goals.filter { $0.subject == task.subject }.compactMap { goal in goal.baseline.map { max(0, goal.target - $0) } }.max() ?? 0
        return Double(task.priority * 20) + (168 - deadline) + (task.activity == .review ? 30 : 0) + Double(min(errors, 5) * 8) + min(30, goalGap * 6)
    }
    private static func explanation(_ task: StudyTask, data: AppData, now: Date) -> String {
        let errors = data.mistakes.filter { $0.subject == task.subject && $0.topic == task.topic && $0.reviews.last?.correct != true }.count
        if let deadline = task.deadline, deadline < now.addingTimeInterval(86400) { return "Hạn gần; giữ khoảng nghỉ và phần thời gian dự phòng." }
        if task.activity == .review { return "Việc ôn đã tạo; ưu tiên trước phần luyện mới." }
        if errors > 0 { return "Có \(errors) lỗi chưa làm lại đúng trong Sổ lỗi." }
        if let goal = data.goals.first(where: { $0.subject == task.subject && $0.baseline != nil && $0.target > $0.baseline! }) {
            return "Theo mục tiêu môn bạn nhập: từ \(goal.baseline!) lên \(goal.target) điểm, không phải dự báo điểm thi."
        }
        return "Theo mức ưu tiên bạn đặt. Chưa dùng thời gian học để suy ra thành thạo."
    }
    public static func conflict(_ candidate: ScheduleBlock, data: AppData, ignoring id: UUID? = nil) -> Bool {
        blocks(on: candidate.start, data: data).filter { $0.id != id }.contains { max(candidate.start, $0.start) < min(candidate.end, $0.end) }
    }
}
