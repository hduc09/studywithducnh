import Foundation

public enum Subject: String, Codable, CaseIterable, Identifiable {
    case math, physics, chemistry, language, english, biology, history, geography, other
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .math: return "Toán"; case .physics: return "Vật lý"; case .chemistry: return "Hóa học"
        case .language: return "Văn · Ngôn ngữ"; case .english: return "Tiếng Anh"
        case .biology: return "Sinh học"; case .history: return "Lịch sử"; case .geography: return "Địa lý"
        case .other: return "Khác"
        }
    }
    public var hex: String {
        switch self {
        case .math: return "7C9CFF"; case .physics: return "F2BD63"; case .chemistry: return "58CCB5"
        case .language: return "E59BA6"; case .english: return "B79BFF"; default: return "9EB8CA"
        }
    }
    public var symbol: String {
        switch self {
        case .math: return "function"; case .physics: return "bolt"; case .chemistry: return "flask"
        case .language: return "text.book.closed"; case .english: return "globe"; default: return "book.closed"
        }
    }
}
public enum Exam: String, Codable, CaseIterable, Identifiable {
    case thpt = "THPT", hsa = "HSA"
    public var id: String { rawValue }
}
public enum Activity: String, Codable, CaseIterable, Identifiable {
    case theory = "Học lý thuyết", lecture = "Xem bài giảng", practice = "Luyện bài"
    case correction = "Chữa lỗi", review = "Ôn lại", mock = "Thi thử"
    public var id: String { rawValue }
}
public enum TaskStatus: String, Codable, CaseIterable {
    case todo = "Chưa làm", inProgress = "Đang làm", completed = "Hoàn thành", cancelled = "Đã hủy"
}
public struct TaskChange: Codable, Equatable {
    public var date: Date; public var note: String
    public init(_ note: String, date: Date = Date()) { self.note = note; self.date = date }
}
public struct StudyTask: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var title: String
    public var subject: Subject
    public var topic: String
    public var exams: [Exam] = [.thpt]
    public var activity: Activity = .practice
    public var estimatedMinutes = 25
    public var deadline: Date?
    public var priority = 2
    public var resourceID: UUID?
    public var status: TaskStatus = .todo
    public var createdAt = Date()
    public var completedAt: Date?
    public var history: [TaskChange] = []
    public init(title: String, subject: Subject, topic: String = "") {
        self.title = title; self.subject = subject; self.topic = topic
    }
}
public struct ScheduleBlock: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var taskID: UUID?
    public var title: String
    public var start: Date
    public var end: Date
    public var locked = false
    public var fixed = false
    public var weekdays: [Int] = [] // Calendar weekday: Sunday=1; empty = one-off.
    public var reason = "Bạn chọn giờ"
    public init(taskID: UUID? = nil, title: String, start: Date, end: Date) {
        self.taskID = taskID; self.title = title; self.start = start; self.end = end
    }
    public var minutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
    public func occurrence(on date: Date, calendar: Calendar) -> ScheduleBlock? {
        if weekdays.isEmpty { return calendar.isDate(start, inSameDayAs: date) ? self : nil }
        guard weekdays.contains(calendar.component(.weekday, from: date)), date >= calendar.startOfDay(for: start) else { return nil }
        let parts = calendar.dateComponents([.hour, .minute], from: start)
        guard let begin = calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: date) else { return nil }
        var copy = self; copy.start = begin; copy.end = begin.addingTimeInterval(end.timeIntervalSince(start)); return copy
    }
}
public struct ExamGoal: Codable, Identifiable, Equatable {
    public var id = UUID(); public var subject: Subject?; public var exam: Exam
    public var target: Double; public var baseline: Double?
    public var date: Date?; public var dateConfirmed = false
    public init(subject: Subject?, exam: Exam, target: Double) { self.subject = subject; self.exam = exam; self.target = target }
}
public struct ExamPart: Codable, Equatable {
    public var name: String; public var questions: Int; public var minutes: Int
    public init(_ name: String, _ questions: Int, _ minutes: Int) { self.name = name; self.questions = questions; self.minutes = minutes }
}
public struct ExamFormatVersion: Codable, Identifiable, Equatable {
    public var id: String; public var year: Int; public var source: String; public var verifiedAt: String
    public var maxScore: Double; public var parts: [ExamPart]; public var note: String
    public static let hsa2026 = ExamFormatVersion(
        id: "hsa-2026-qd01", year: 2026,
        source: "https://www.hsa.edu.vn/huong-dan/dang-thuc-bai-thi", verifiedAt: "2026-12-05",
        maxScore: 150,
        parts: [.init("Toán & xử lý số liệu", 50, 75), .init("Văn học · Ngôn ngữ", 50, 60), .init("Khoa học hoặc Tiếng Anh", 50, 60)],
        note: "Bản 2026 · QĐ 01/QĐ-ĐTSKT. Khoa học: chọn 3/5 chủ đề Lý, Hóa, Sinh, Sử, Địa. Có thể có câu thử nghiệm và thời gian bổ sung. Năm khác cần xác nhận dạng thức riêng."
    )
}
public struct Topic: Codable, Identifiable, Equatable {
    public var id = UUID(); public var subject: Subject; public var title: String
    public init(subject: Subject, title: String) { self.subject = subject; self.title = title }
}
public enum Assistance: String, Codable, CaseIterable { case none = "Tự làm", hint = "Có gợi ý", solution = "Xem lời giải" }
public struct QuestionAttempt: Codable, Identifiable, Equatable {
    public var id = UUID(); public var practiceID: UUID?; public var questionKey: String
    public var subject: Subject; public var topic: String; public var correct: Bool
    public var assistance: Assistance = .none; public var isRetry = false; public var date = Date()
    public var kind = "Trắc nghiệm"; public var leftBlank = false; public var seconds: Int?
    public init(questionKey: String, subject: Subject, topic: String, correct: Bool) {
        self.questionKey = questionKey; self.subject = subject; self.topic = topic; self.correct = correct
    }
}
public struct PracticeAttempt: Codable, Identifiable, Equatable {
    public var id = UUID(); public var subject: Subject; public var exam: Exam
    public var source: String; public var formatID: String; public var score: Double; public var maxScore: Double
    public var minutes: Int; public var date = Date(); public var fullExam = true
    public var conditions = "Tự làm, có bấm giờ"; public var section = "Toàn bài"
    public var unanswered: Int?; public var questionTypes: [String] = ["Trắc nghiệm"]
    public init(subject: Subject, exam: Exam, source: String, formatID: String, score: Double, maxScore: Double, minutes: Int) {
        self.subject = subject; self.exam = exam; self.source = source; self.formatID = formatID
        self.score = score; self.maxScore = maxScore; self.minutes = minutes
    }
    public var comparisonKey: String { "\(exam.rawValue)|\(subject.rawValue)|\(formatID)|\(maxScore)|\(fullExam)|\(section)|\(conditions)" }
}
public enum MistakeCause: String, Codable, CaseIterable {
    case knowledge = "Thiếu kiến thức", method = "Chưa biết phương pháp", reading = "Đọc sai đề"
    case sign = "Dấu · đơn vị · điều kiện", arithmetic = "Tính sai", time = "Thiếu thời gian"
}
public struct MistakeReview: Codable, Equatable { public var date: Date; public var correct: Bool; public var note: String }
public struct MistakeEntry: Codable, Identifiable, Equatable {
    public var id = UUID(); public var subject: Subject; public var topic: String; public var question: String
    public var answer = ""; public var correction = ""; public var source = ""; public var reference = ""
    public var cause: MistakeCause = .knowledge; public var selfReminder = ""; public var imageID: UUID?
    public var createdAt = Date(); public var reviews: [MistakeReview] = []
    public init(subject: Subject, topic: String, question: String) { self.subject = subject; self.topic = topic; self.question = question }
}
public enum ReviewOutcome: String, CaseIterable { case again = "Chưa nhớ", hard = "Còn khó", good = "Nhớ được", easy = "Rất chắc" }
public struct ReviewItem: Codable, Identifiable, Equatable {
    public var id = UUID(); public var mistakeID: UUID?; public var subject: Subject; public var topic: String
    public var front: String; public var back: String; public var conditions = ""; public var due = Date()
    public var stage = 0; public var history: [MistakeReview] = []
    public init(subject: Subject, topic: String, front: String, back: String) { self.subject = subject; self.topic = topic; self.front = front; self.back = back }
    public mutating func record(_ outcome: ReviewOutcome, now: Date, intervals: [Int], calendar: Calendar) {
        let sequence = intervals.isEmpty ? [1, 3, 7, 14, 30] : intervals
        switch outcome {
        case .again: stage = 0; case .hard: stage = max(0, stage - 1)
        case .good: stage = min(sequence.count - 1, history.isEmpty ? 0 : stage + 1)
        case .easy: stage = min(sequence.count - 1, stage + 2)
        }
        history.append(.init(date: now, correct: outcome != .again, note: outcome.rawValue))
        due = calendar.date(byAdding: .day, value: sequence[stage], to: now) ?? now.addingTimeInterval(86400)
    }
}
public enum ResourceKind: String, Codable, CaseIterable { case pdf = "PDF", image = "Ảnh", note = "Ghi chú", link = "Liên kết", audio = "Âm thanh", external = "Anh Quang" }
public struct ExternalResource: Codable, Identifiable, Equatable {
    public var id = UUID(); public var title: String; public var kind: ResourceKind
    public var subject: Subject = .math; public var text = ""; public var localFile: String?
    public var page = 0; public var source = "Cục bộ"; public var externalID: String?; public var syncedAt: Date?
    public init(title: String, kind: ResourceKind) { self.title = title; self.kind = kind }
}
public struct IntegrationStatus: Codable, Equatable {
    public var lastSync: Date?; public var transport = ""; public var version = ""; public var toolNames: [String] = []
    public var cachedSummary = "" // Sanitized content only. Credentials live exclusively in Keychain.
    public var lastExternalID: String?
    public init() {}
}
public struct Reminder: Codable, Identifiable, Equatable {
    public var id = UUID(); public var taskID: UUID?; public var title: String; public var date: Date
    public var weekdays: [Int] = []; public var enabled = true; public var sound = "soft.wav"
    public var leadMinutes = 0; public var kind = "Học tập"
    public init(title: String, date: Date) { self.title = title; self.date = date }
}
public struct Preferences: Codable, Equatable {
    public var schoolYear = "2026–2027"; public var examYear = 2027
    public var timeZoneID = "Asia/Ho_Chi_Minh"; public var hsaBranch = "Chưa quyết định"
    public var dailyLimit = 180; public var dayStartHour = 18; public var dayEndHour = 22
    public var sessionMinutes = 25; public var breakMinutes = 5; public var reviewDays = [1, 3, 7, 14, 30]
    public var showMotivation = true; public var onboardingDone = false
    public var notificationsEnabled = false; public var hideNotificationDetails = false
    public var sound = "soft.wav"; public var quietEnabled = true; public var quietStart = 23; public var quietEnd = 7
    public var appearance = "Hệ thống"; public var hsaFormatConfirmed = false; public var hsaFormatID: String?
    public init() {}
    public var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: timeZoneID) ?? .current; c.firstWeekday = 2; return c }
}
public struct AppData: Codable, Equatable {
    public var schemaVersion = 2; public var isDemo = false; public var preferences = Preferences()
    public var goals: [ExamGoal] = []; public var formats: [ExamFormatVersion] = [.hsa2026]
    public var topics: [Topic] = []; public var tasks: [StudyTask] = []; public var blocks: [ScheduleBlock] = []
    public var sessions: [StudySession] = []; public var practices: [PracticeAttempt] = []; public var questions: [QuestionAttempt] = []
    public var mistakes: [MistakeEntry] = []; public var reviews: [ReviewItem] = []; public var reminders: [Reminder] = []
    public var resources: [ExternalResource] = []; public var integration = IntegrationStatus()
    public init() {}
    public var activeSession: StudySession? { sessions.first { !$0.status.isTerminal } }
}
