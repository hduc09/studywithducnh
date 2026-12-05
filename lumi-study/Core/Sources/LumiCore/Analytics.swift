import Foundation

public struct DayTotal: Identifiable, Equatable {
    public var date: Date; public var seconds: Double; public var id: Date { date }
}
public struct TopicEvidence: Identifiable, Equatable {
    public var subject: Subject; public var topic: String; public var state: String
    public var independent: Int; public var correct: Int; public var delayed: Int; public var latest: Date?
    public var reasons: [String]; public var id: String { subject.rawValue + ":" + topic }
}
public enum Analytics {
    public static func seconds(in range: DateInterval, sessions: [StudySession], subject: Subject? = nil) -> Double {
        sessions.filter { $0.official && (subject == nil || $0.subject == subject) }.reduce(0) { total, session in
            total + session.segments.filter { $0.kind == .study }.reduce(0) { value, segment in
                let end = segment.start.wall.addingTimeInterval(segment.seconds)
                return value + max(0, min(end, range.end).timeIntervalSince(max(segment.start.wall, range.start)))
            }
        }
    }
    public static func days(ending date: Date, count: Int, data: AppData) -> [DayTotal] {
        let c = data.preferences.calendar
        return (0..<count).reversed().compactMap { offset in
            guard let day = c.date(byAdding: .day, value: -offset, to: c.startOfDay(for: date)),
                  let end = c.date(byAdding: .day, value: 1, to: day) else { return nil }
            return DayTotal(date: day, seconds: seconds(in: DateInterval(start: day, end: end), sessions: data.sessions))
        }
    }
    public static func evidence(subject: Subject, topic: String, questions: [QuestionAttempt], now: Date) -> TopicEvidence {
        let attempts = questions.filter { $0.subject == subject && $0.topic == topic && !$0.questionKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.sorted { $0.date < $1.date }
        // First independent NEW attempt per source/question; repeated successes cannot inflate evidence.
        var first: [String: QuestionAttempt] = [:]
        for question in attempts where !question.isRetry && question.assistance == .none {
            if first[question.questionKey] == nil { first[question.questionKey] = question }
        }
        let correct = first.values.filter { $0.correct && !$0.leftBlank }.count
        let delayedKeys = Set(attempts.filter { q in
            guard q.isRetry, q.correct, q.assistance == .none, let original = first[q.questionKey] else { return false }
            return q.date.timeIntervalSince(original.date) >= 3 * 86400
        }.map(\.questionKey))
        let latest = attempts.last?.date
        let state: String
        if first.count < 3 { state = "Chưa đủ dữ liệu" }
        else if let latest = latest, now.timeIntervalSince(latest) > 14 * 86400 { state = "Cần ôn lại" }
        else if first.count >= 10 && Double(correct) / Double(first.count) >= 0.8 && delayedKeys.count >= 3 { state = "Tương đối vững" }
        else if first.count >= 5 { state = "Đang luyện" }
        else { state = "Đang học" }
        var reasons = ["\(correct)/\(first.count) câu mới tự làm đúng; \(delayedKeys.count) câu làm lại đúng sau ít nhất 3 ngày."]
        if first.count < 10 { reasons.append("Còn thiếu bằng chứng câu mới độc lập.") }
        if delayedKeys.count < 3 { reasons.append("Chưa đủ lần làm lại cách quãng, không gợi ý.") }
        return .init(subject: subject, topic: topic, state: state, independent: first.count, correct: correct, delayed: delayedKeys.count, latest: latest, reasons: reasons)
    }
    public static func topics(data: AppData, now: Date) -> [TopicEvidence] {
        var catalog = data.topics
        for q in data.questions where !catalog.contains(where: { $0.subject == q.subject && $0.title == q.topic }) { catalog.append(Topic(subject: q.subject, title: q.topic)) }
        for m in data.mistakes where !catalog.contains(where: { $0.subject == m.subject && $0.title == m.topic }) { catalog.append(Topic(subject: m.subject, title: m.topic)) }
        return catalog.map { evidence(subject: $0.subject, topic: $0.title, questions: data.questions, now: now) }
    }
    public static func weeklyNotes(data: AppData, now: Date) -> [String] {
        let days = self.days(ending: now, count: 7, data: data)
        let minutes = Int(days.reduce(0) { $0 + $1.seconds } / 60)
        let openErrors = data.mistakes.filter { $0.reviews.last?.correct != true }
        var notes = ["7 ngày gần nhất: \(minutes) phút đã đối chiếu từ các đoạn học; không tính nghỉ và phiên chờ xác nhận."]
        if data.questions.isEmpty { notes.append("Chưa có câu làm độc lập để đánh giá kiến thức. Ghi kết quả sau buổi luyện tiếp theo.") }
        for group in Dictionary(grouping: openErrors, by: { $0.subject.name + " · " + $0.topic }).sorted(by: { $0.value.count > $1.value.count }).prefix(3) {
            notes.append("Ưu tiên \(group.key): \(group.value.count) lỗi chưa được làm lại đúng. Mở Sổ lỗi để xem căn cứ.")
        }
        let overdue = data.tasks.filter { $0.status == .todo || $0.status == .inProgress }.filter { ($0.deadline ?? .distantFuture) < now }.count
        if overdue > 0 { notes.append("\(overdue) việc đã qua hạn. Xem trước một kế hoạch nhẹ hơn; không tự dồn sang ngày mai.") }
        return notes
    }
    public static func csv(data: AppData) -> String {
        func escape(_ text: String) -> String {
            // Prevent spreadsheet formula execution when a user opens exported text in Excel.
            let safe = ["=", "+", "-", "@", "\t", "\r"].contains(where: { text.hasPrefix($0) }) ? "'" + text : text
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = ["id,mon,chu_de,hoat_dong,giay_da_ghi,giay_tinh_chinh_thuc,nguon,trang_thai,bat_dau"]
        let formatter = ISO8601DateFormatter()
        for s in data.sessions {
            lines.append([s.id.uuidString, s.subject.name, s.topic, s.activity.rawValue, String(Int(s.recordedSeconds)), String(Int(s.official ? s.recordedSeconds : 0)), s.source, s.status.rawValue, formatter.string(from: s.startedAt)].map(escape).joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")
    }
}
