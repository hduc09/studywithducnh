import Foundation
#if canImport(Darwin)
import Darwin
#endif

public struct ClockSample: Codable, Equatable {
    public var wall: Date; public var uptime: TimeInterval; public var bootID: String
    public init(wall: Date, uptime: TimeInterval, bootID: String) { self.wall = wall; self.uptime = uptime; self.bootID = bootID }
    private static let fallbackProcessID = "process-" + UUID().uuidString
    #if canImport(Darwin)
    private static let tickSeconds: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom) / 1_000_000_000
    }()
    #endif
    public static func now() -> ClockSample {
        var bootID = "unknown"
        #if canImport(Darwin)
        var size = 0
        if sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0 {
            var bytes = [CChar](repeating: 0, count: size)
            if sysctlbyname("kern.bootsessionuuid", &bytes, &size, nil, 0) == 0 { bootID = String(cString: bytes) }
        }
        #endif
        #if canImport(Darwin)
        // Unlike mach_absolute_time/systemUptime, this also advances during device sleep.
        let continuousSeconds = Double(mach_continuous_time()) * tickSeconds
        #else
        let continuousSeconds = ProcessInfo.processInfo.systemUptime
        #endif
        return .init(wall: Date(), uptime: continuousSeconds, bootID: bootID == "unknown" ? fallbackProcessID : bootID)
    }
    public func advanced(_ seconds: Double) -> ClockSample { .init(wall: wall.addingTimeInterval(seconds), uptime: uptime + seconds, bootID: bootID) }
}
public enum SegmentKind: String, Codable { case study, rest, pause }
public enum SessionStatus: String, Codable {
    case running, paused, resting, awaitingEnd, finished, needsReview, discarded
    public var isTerminal: Bool { self == .finished || self == .needsReview || self == .discarded }
}
public struct SessionSegment: Codable, Identifiable, Equatable {
    public var id = UUID(); public var kind: SegmentKind; public var start: ClockSample
    public var end: ClockSample?; public var seconds: Double = 0
    public init(kind: SegmentKind, start: ClockSample) { self.kind = kind; self.start = start }
    public func measured(at now: ClockSample) -> (seconds: Double, suspicious: Bool) {
        if end != nil { return (seconds, false) }
        let wall = now.wall.timeIntervalSince(start.wall)
        let sameBoot = start.bootID != "unknown" && start.bootID == now.bootID && now.uptime >= start.uptime
        let elapsed = sameBoot ? now.uptime - start.uptime : max(0, wall)
        return (max(0, elapsed), !sameBoot || wall < 0 || abs(elapsed - wall) > 120 || (kind == .study && elapsed > 4 * 3600))
    }
}
public struct StudySession: Codable, Identifiable, Equatable {
    public var id = UUID(); public var taskID: UUID?; public var subject: Subject; public var topic: String
    public var exams: [Exam]; public var activity: Activity; public var startedAt: Date
    public var limitSeconds: Double?; public var segments: [SessionSegment] = []
    public var status: SessionStatus = .running; public var source = "Timer"; public var note = ""
    public var understanding: Int?; public var questionCount: Int?; public var reviewReason: String?
    public init(task: StudyTask, limitSeconds: Double?, now: ClockSample) {
        taskID = task.id; subject = task.subject; topic = task.topic.isEmpty ? task.title : task.topic
        exams = task.exams; activity = task.activity; startedAt = now.wall; self.limitSeconds = limitSeconds
        segments = [.init(kind: .study, start: now)]
    }
    public var recordedSeconds: Double { segments.filter { $0.kind == .study && $0.end != nil }.reduce(0) { $0 + $1.seconds } }
    public func elapsed(at now: ClockSample) -> Double {
        let running = segments.last.flatMap { $0.end == nil && $0.kind == .study ? $0.measured(at: now).seconds : nil } ?? 0
        return min(limitSeconds ?? .greatestFiniteMagnitude, recordedSeconds + running)
    }
    public func remaining(at now: ClockSample) -> Double? { limitSeconds.map { max(0, $0 - elapsed(at: now)) } }
    public var official: Bool { status == .finished }
}
public enum SessionEngine {
    private static func close(_ session: inout StudySession, at now: ClockSample) {
        guard let index = session.segments.indices.last, session.segments[index].end == nil else { return }
        let measure = session.segments[index].measured(at: now)
        let isStudy = session.segments[index].kind == .study
        let cap = isStudy ? max(0, (session.limitSeconds ?? .greatestFiniteMagnitude) - session.recordedSeconds) : .greatestFiniteMagnitude
        let length = min(measure.seconds, cap)
        session.segments[index].seconds = length
        session.segments[index].end = session.segments[index].start.advanced(length)
        if measure.suspicious {
            session.reviewReason = "Đồng hồ thay đổi, thiết bị khởi động lại hoặc phiên kéo dài bất thường. Hãy đối chiếu trước khi tính giờ."
        }
    }
    @discardableResult public static func reconcile(_ session: inout StudySession, now: ClockSample) -> Bool {
        guard session.status == .running, let remaining = session.remaining(at: now), remaining <= 0 else { return false }
        close(&session, at: now); session.status = .awaitingEnd; return true
    }
    public static func pause(_ session: inout StudySession, now: ClockSample, rest: Bool = false) {
        guard !session.status.isTerminal, session.status != .awaitingEnd || rest else { return }
        if session.status == .paused && !rest || session.status == .resting && rest { return }
        close(&session, at: now)
        session.segments.append(.init(kind: rest ? .rest : .pause, start: now)); session.status = rest ? .resting : .paused
    }
    public static func resume(_ session: inout StudySession, now: ClockSample) {
        guard session.status == .paused || session.status == .resting else { return }
        close(&session, at: now); session.segments.append(.init(kind: .study, start: now)); session.status = .running
    }
    public static func extend(_ session: inout StudySession, minutes: Int, now: ClockSample) {
        guard (session.status == .awaitingEnd || session.status == .resting), (session.remaining(at: now) ?? 1) <= 0, minutes > 0 else { return }
        close(&session, at: now)
        session.limitSeconds = (session.limitSeconds ?? session.recordedSeconds) + Double(minutes * 60)
        session.segments.append(.init(kind: .study, start: now)); session.status = .running
    }
    @discardableResult public static func finish(_ session: inout StudySession, now: ClockSample) -> Bool {
        guard !session.status.isTerminal else { return false }
        close(&session, at: now); session.status = session.reviewReason == nil ? .finished : .needsReview; return true
    }
    public static func manual(task: StudyTask, start: Date, minutes: Int, existing: [StudySession]) -> StudySession {
        let sample = ClockSample(wall: start, uptime: 0, bootID: "manual")
        var session = StudySession(task: task, limitSeconds: nil, now: sample)
        session.source = "Nhập tay"; _ = finish(&session, now: sample.advanced(Double(minutes * 60)))
        if overlaps(session, with: existing) {
            session.status = .needsReview; session.reviewReason = "Chồng lấn một phiên đã ghi nhận. Sửa thời gian hoặc loại bản trùng trước khi tính."
        }
        return session
    }
    public static func overlaps(_ candidate: StudySession, with others: [StudySession]) -> Bool {
        let ranges = candidate.segments.filter { $0.kind == .study && $0.seconds > 0 }.map { DateInterval(start: $0.start.wall, duration: $0.seconds) }
        return others.filter { $0.id != candidate.id && $0.status != .discarded }.contains { other in
            other.segments.filter { $0.kind == .study }.contains { segment in
                ranges.contains { range in
                    let end = segment.start.wall.addingTimeInterval(segment.seconds)
                    return max(range.start, segment.start.wall) < min(range.end, end)
                }
            }
        }
    }
}
