import SwiftUI
import WidgetKit

@MainActor final class AppStore: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var loading = true
    @Published var storageError: String?
    @Published var error: String?
    @Published var selectedTab = 0
    @Published var showSettings = false
    @Published var showOnboarding = false
    @Published var selectedTask: StudyTask?
    @Published var lastFinished: StudySession?
    @Published var pendingSnooze: SnoozeContext?
    @Published var dayTotals: [DayTotal] = []
    @Published var topicEvidence: [TopicEvidence] = []
    @Published var weeklyNotes: [String] = []
    @Published var subjectTotals: [Subject: Double] = [:]
    @Published var sharedContainerAvailable = false
    @Published var now = ClockSample.now()
    private var storage: StorageService
    private var generation = UUID()
    private var notificationWork: Task<Void, Never>?
    private var undoBlocks: [ScheduleBlock]?
    private var widgetRevision = 0
    let testing: Bool
    static weak var current: AppStore?
    var directory: URL { storage.directory }
    var calendar: Calendar { data.preferences.calendar }
    var active: StudySession? { data.activeSession }
    var todayMinutes: Int { Int((dayTotals.last?.seconds ?? 0) / 60) }
    var todayBlocks: [ScheduleBlock] { Planner.blocks(on: now.wall, data: data) }
    var upcoming: [(ScheduleBlock, StudyTask)] {
        todayBlocks.compactMap { block in
            guard !block.fixed, let id = block.taskID, let task = data.tasks.first(where: { $0.id == id }), task.status != .cancelled, task.status != .completed else { return nil }
            return (block, task)
        }.sorted { $0.0.start < $1.0.start }
    }
    var nextTask: StudyTask? { upcoming.first(where: { $0.0.end > now.wall })?.1 ?? data.tasks.filter { $0.status == .inProgress || $0.status == .todo }.sorted { $0.priority > $1.priority }.first }
    init() {
        let args = ProcessInfo.processInfo.arguments
        testing = args.contains("--uitest")
        storage = StorageService(demo: args.contains("--demo"), testing: testing)
        if let index = args.firstIndex(of: "--tab"), args.indices.contains(index + 1) { selectedTab = Int(args[index + 1]) ?? 0 }
        Self.current = self
        Task { await open(demo: args.contains("--demo")) }
    }
    func open(demo: Bool) async {
        loading = true; storageError = nil
        do {
            var loaded = try await storage.load()
            if demo { loaded = DemoData.make(now: Date()) }
            if testing { loaded.preferences.onboardingDone = true }
            data = loaded; loading = false; showOnboarding = !loaded.preferences.onboardingDone
            tick(); refreshDerived(); if demo { persist() }
            if !demo { refreshNotifications(); consumeNotificationAction() }
        } catch { loading = false; storageError = error.localizedDescription }
    }
    func retryStorage() { Task { await open(demo: storage.demo) } }
    func switchDemo(_ demo: Bool) {
        guard active == nil else { error = "Kết thúc phiên đang học trước khi chuyển dữ liệu."; return }
        notificationWork?.cancel(); storage = StorageService(demo: demo, testing: testing)
        Task { await open(demo: demo) }
    }
    func change(_ body: (inout AppData) -> Void) {
        body(&data); persist(); refreshDerived(); refreshNotifications()
    }
    func persist() {
        guard !loading else { return }
        let backgroundID = UIApplication.shared.beginBackgroundTask(withName: "LUMI-save")
        storage.save(data) { error in
            Task { @MainActor in
                if let error = error { self.error = error.localizedDescription }
                if backgroundID != .invalid { UIApplication.shared.endBackgroundTask(backgroundID) }
            }
        }
    }
    func refreshDerived() {
        let token = UUID(); generation = token
        let snapshot = data, date = now.wall
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                let c = snapshot.preferences.calendar
                let start = c.date(byAdding: .day, value: -6, to: c.startOfDay(for: date))!
                let end = c.date(byAdding: .day, value: 1, to: c.startOfDay(for: date))!
                let subjects = Dictionary(uniqueKeysWithValues: Subject.allCases.map { ($0, Analytics.seconds(in: .init(start: start, end: end), sessions: snapshot.sessions, subject: $0)) })
                return (Analytics.days(ending: date, count: 7, data: snapshot), Analytics.topics(data: snapshot, now: date), Analytics.weeklyNotes(data: snapshot, now: date), subjects)
            }.value
            guard generation == token else { return }
            dayTotals = result.0; topicEvidence = result.1; weeklyNotes = result.2; subjectTotals = result.3
            writeWidgetSnapshot()
        }
    }
    private func writeWidgetSnapshot() {
        guard !testing else { return }
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetSnapshot.group) else { sharedContainerAvailable = false; return }
        sharedContainerAvailable = true
        // Demo cannot overwrite the real widget snapshot.
        guard !data.isDemo else { return }
        let rows = todayBlocks.filter { !$0.fixed }.compactMap { block -> WidgetTask? in
            guard let task = data.tasks.first(where: { $0.id == block.taskID }) else { return nil }
            return WidgetTask(id: task.id.uuidString, title: task.title, subject: task.subject.name, color: task.subject.hex, start: block.start, minutes: block.minutes, done: task.status == .completed)
        }
        let summary = WidgetSnapshot(updatedAt: now.wall, timeZoneID: data.preferences.timeZoneID, demo: false, configured: data.preferences.onboardingDone, studiedMinutes: todayMinutes, plannedMinutes: todayBlocks.filter { !$0.fixed }.reduce(0) { $0 + $1.minutes }, tasks: rows, reviewCount: data.reviews.filter { $0.due <= now.wall }.count, weekMinutes: dayTotals.map { Int($0.seconds / 60) }, insight: data.questions.isEmpty ? "Chưa đủ dữ liệu bài làm để đánh giá kiến thức." : "\(data.questions.count) lượt làm đã ghi. Mở để xem bằng chứng.", activeTitle: active?.topic)
        widgetRevision += 1; let revision = widgetRevision
        Task { await WidgetSnapshotWriter.shared.write(summary, container: container, revision: revision) }
    }
    private func refreshNotifications() {
        guard !data.isDemo, !testing else { return }
        let old = notificationWork, snapshot = data, sample = now
        old?.cancel()
        notificationWork = Task {
            if let old = old { await old.value }
            guard !Task.isCancelled else { return }
            await NotificationService.shared.rebuild(data: snapshot, now: sample)
        }
    }
    func tick() {
        let oldDay = calendar.startOfDay(for: now.wall)
        now = .now()
        if calendar.startOfDay(for: now.wall) != oldDay { refreshDerived(); refreshNotifications() }
        if let index = data.sessions.firstIndex(where: { !$0.status.isTerminal }), SessionEngine.reconcile(&data.sessions[index], now: now) {
            persist(); refreshDerived(); refreshNotifications()
        }
    }
    func saveTask(_ task: StudyTask) {
        guard !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, task.estimatedMinutes > 0 else { return }
        change { state in
            if let index = state.tasks.firstIndex(where: { $0.id == task.id }) { state.tasks[index] = task } else { state.tasks.append(task) }
            if !task.topic.isEmpty && !state.topics.contains(where: { $0.subject == task.subject && $0.title == task.topic }) { state.topics.append(.init(subject: task.subject, title: task.topic)) }
        }
    }
    func deleteTask(_ task: StudyTask) {
        guard active?.taskID != task.id else { error = "Kết thúc phiên của việc này trước khi xóa."; return }
        change { $0.tasks.removeAll { $0.id == task.id }; $0.blocks.removeAll { $0.taskID == task.id }; $0.reminders.removeAll { $0.taskID == task.id } }
    }
    func complete(_ id: UUID) {
        change { state in
            guard let index = state.tasks.firstIndex(where: { $0.id == id }) else { return }
            state.tasks[index].status = .completed; state.tasks[index].completedAt = now.wall
            state.tasks[index].history.append(.init("Bạn xác nhận hoàn thành", date: now.wall))
        }
    }
    func start(_ task: StudyTask, minutes: Int? = nil, countUp: Bool = false) {
        guard active == nil else { selectedTab = 2; error = "Bạn đang có một phiên học. Tiếp tục hoặc kết thúc phiên đó trước."; return }
        tick()
        change { state in
            let duration = countUp ? nil : Double((minutes ?? state.preferences.sessionMinutes) * 60)
            state.sessions.append(.init(task: task, limitSeconds: duration, now: now))
            if let index = state.tasks.firstIndex(where: { $0.id == task.id }) { state.tasks[index].status = .inProgress }
        }
        selectedTask = nil; selectedTab = 2
    }
    func control(_ action: String) {
        tick()
        guard let index = data.sessions.firstIndex(where: { !$0.status.isTerminal }) else { return }
        change { state in
            switch action {
            case "pause": SessionEngine.pause(&state.sessions[index], now: now)
            case "rest": SessionEngine.pause(&state.sessions[index], now: now, rest: true)
            case "resume": SessionEngine.resume(&state.sessions[index], now: now)
            case "extend": SessionEngine.extend(&state.sessions[index], minutes: 10, now: now)
            case "finish":
                if SessionEngine.finish(&state.sessions[index], now: now) {
                    if SessionEngine.overlaps(state.sessions[index], with: state.sessions) { state.sessions[index].status = .needsReview; state.sessions[index].reviewReason = "Trùng khoảng học với bản ghi khác. Hãy đối chiếu." }
                    lastFinished = state.sessions[index]
                }
            default: break
            }
        }
    }
    func saveSessionFeedback(id: UUID, note: String, rating: Int?, questions: Int?) {
        change { state in guard let i = state.sessions.firstIndex(where: { $0.id == id }) else { return }; state.sessions[i].note = note; state.sessions[i].understanding = rating; state.sessions[i].questionCount = questions }
    }
    func confirmSession(_ id: UUID) {
        guard let index = data.sessions.firstIndex(where: { $0.id == id }) else { return }
        guard !SessionEngine.overlaps(data.sessions[index], with: data.sessions.filter { $0.official }) else { error = "Khoảng học vẫn chồng lấn. Sửa thời gian hoặc loại bản trùng trước."; return }
        change { $0.sessions[index].status = .finished; $0.sessions[index].reviewReason = nil }
    }
    func saveBlock(_ block: ScheduleBlock) -> Bool {
        guard block.end > block.start else { error = "Giờ kết thúc phải sau giờ bắt đầu."; return false }
        guard !Planner.conflict(block, data: data, ignoring: block.id) else { error = "Khoảng này bị trùng lịch đã có. Hãy chọn giờ khác."; return false }
        if !block.fixed {
            let scheduled = Planner.blocks(on: block.start, data: data).filter { !$0.fixed && $0.id != block.id }.reduce(0) { $0 + $1.minutes }
            guard scheduled + block.minutes <= data.preferences.dailyLimit else { error = "Vượt giới hạn tự học trong ngày. Điều chỉnh thời lượng hoặc giới hạn trước."; return false }
        }
        change { state in
            if let index = state.blocks.firstIndex(where: { $0.id == block.id }) { state.blocks[index] = block } else { state.blocks.append(block) }
            if let i = state.tasks.firstIndex(where: { $0.id == block.taskID }) { state.tasks[i].history.append(.init("Chọn/dời lịch: \(block.start.formatted(date: .numeric, time: .shortened))")) }
        }; return true
    }
    func apply(_ proposal: PlanProposal) {
        undoBlocks = data.blocks
        change { state in
            state.blocks = proposal.after
            for i in state.tasks.indices where proposal.after.contains(where: { $0.taskID == state.tasks[i].id && $0.reason != "Bạn chọn giờ" }) { state.tasks[i].history.append(.init("Áp dụng gợi ý lịch", date: now.wall)) }
        }
    }
    func undoPlan() { guard let old = undoBlocks else { return }; change { $0.blocks = old }; undoBlocks = nil }
    var canUndo: Bool { undoBlocks != nil }
    func handleURL(_ url: URL) {
        guard url.scheme == "lumi" else { return }
        switch url.host {
        case "task": if let id = UUID(uuidString: url.lastPathComponent) { selectedTask = data.tasks.first { $0.id == id }; selectedTab = 0 }
        case "focus": selectedTab = 2
        case "progress": selectedTab = 3
        case "planner": selectedTab = 1
        default: selectedTab = 0
        }
    }
    func consumeNotificationAction() {
        guard !loading else { return }
        guard let pending = UserDefaults.standard.dictionary(forKey: "lumi.pendingAction"), let action = pending["action"] as? String else { return }
        UserDefaults.standard.removeObject(forKey: "lumi.pendingAction")
        let task = (pending["task"] as? String).flatMap(UUID.init(uuidString:)).flatMap { id in data.tasks.first { $0.id == id } }
        if action == "SNOOZE_MENU" {
            pendingSnooze = .init(id: pending["originalID"] as? String ?? "lumi.reminder", title: pending["title"] as? String ?? "LUMI Study", body: pending["body"] as? String ?? "Đến giờ học", taskID: pending["task"] as? String, sessionID: pending["session"] as? String, sourceFireAt: pending["sourceFireAt"] as? Double)
        }
        else if action == "START", let task = task { start(task) }
        else if action == "RESUME" { control("resume"); selectedTab = 2 }
        else if action == "COMPLETE", let task = task { if active?.taskID == task.id { control("finish") }; complete(task.id) }
        else if action == "END", let sessionID = pending["session"] as? String, active?.id.uuidString == sessionID { control("finish") }
        else if pending["session"] != nil { selectedTab = 2 }
        else if let task = task { selectedTask = task }
    }
}
actor WidgetSnapshotWriter {
    static let shared = WidgetSnapshotWriter()
    private var latest = 0
    func write(_ snapshot: WidgetSnapshot, container: URL, revision: Int) {
        guard revision >= latest else { return }; latest = revision
        do { try JSONEncoder().encode(snapshot).write(to: container.appendingPathComponent(WidgetSnapshot.fileName), options: .atomic); WidgetCenter.shared.reloadAllTimelines() }
        catch { /* The widget keeps its previous snapshot and displays its stale state. */ }
    }
}
