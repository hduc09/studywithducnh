import XCTest
import SQLite3
@testable import LumiCore

final class LumiCoreTests: XCTestCase {
    let date = Date(timeIntervalSince1970: 1_790_000_000)
    var sample: ClockSample { .init(wall: date, uptime: 1000, bootID: "test-boot") }
    func task(minutes: Int = 30) -> StudyTask { var t = StudyTask(title: "Ôn điện phân", subject: .chemistry, topic: "Điện phân"); t.estimatedMinutes = minutes; t.exams = [.thpt, .hsa]; return t }
    func utcData() -> AppData { var data = AppData(); data.preferences.timeZoneID = "UTC"; return data }

    func testThirtyMinutesWallWithTenMinutesRestRecordsTwentyStudy() {
        var s = StudySession(task: task(), limitSeconds: nil, now: sample)
        SessionEngine.pause(&s, now: sample.advanced(20 * 60), rest: true)
        SessionEngine.finish(&s, now: sample.advanced(30 * 60))
        XCTAssertEqual(s.recordedSeconds, 20 * 60); XCTAssertEqual(s.segments.last?.kind, .rest)
        XCTAssertEqual(s.segments.last?.seconds, 10 * 60); XCTAssertTrue(s.official)
    }
    func testThirtyMinuteCountdownWithTenMinutePauseEndsAfterFortyWall() {
        var s = StudySession(task: task(), limitSeconds: 1800, now: sample)
        SessionEngine.pause(&s, now: sample.advanced(600))
        SessionEngine.resume(&s, now: sample.advanced(1200))
        XCTAssertEqual(s.remaining(at: sample.advanced(1800)), 600)
        XCTAssertFalse(SessionEngine.reconcile(&s, now: sample.advanced(2399)))
        XCTAssertTrue(SessionEngine.reconcile(&s, now: sample.advanced(2400)))
        XCTAssertEqual(s.recordedSeconds, 1800); XCTAssertEqual(s.status, .awaitingEnd)
    }
    func testAppAwayPastCountdownIsCappedAtScheduledStudyEnd() {
        var s = StudySession(task: task(), limitSeconds: 1800, now: sample)
        SessionEngine.reconcile(&s, now: sample.advanced(7200))
        XCTAssertEqual(s.recordedSeconds, 1800)
        XCTAssertEqual(s.segments[0].end?.wall, date.addingTimeInterval(1800))
        XCTAssertFalse(s.official)
    }
    func testAdditionalStudyIsSeparateSegment() {
        var s = StudySession(task: task(), limitSeconds: 1800, now: sample)
        SessionEngine.reconcile(&s, now: sample.advanced(1800)); SessionEngine.extend(&s, minutes: 10, now: sample.advanced(2400))
        SessionEngine.finish(&s, now: sample.advanced(3000))
        XCTAssertEqual(s.recordedSeconds, 2400); XCTAssertEqual(s.segments.filter { $0.kind == .study }.count, 2)
    }
    func testFinishIsIdempotent() {
        var s = StudySession(task: task(), limitSeconds: nil, now: sample)
        XCTAssertTrue(SessionEngine.finish(&s, now: sample.advanced(1200)))
        let original = s
        XCTAssertFalse(SessionEngine.finish(&s, now: sample.advanced(1800)))
        XCTAssertEqual(s, original)
    }
    func testSerializationRestoresLiveTimerWithoutResetOrDuplicate() throws {
        var s = StudySession(task: task(), limitSeconds: 1800, now: sample)
        SessionEngine.pause(&s, now: sample.advanced(300)); SessionEngine.resume(&s, now: sample.advanced(600))
        let restored = try JSONDecoder().decode(StudySession.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(restored.id, s.id); XCTAssertEqual(restored.elapsed(at: sample.advanced(1200)), 900)
        XCTAssertEqual(restored.remaining(at: sample.advanced(1200)), 900)
    }
    func testMonotonicClockWinsWhenWallClockMovesAndRequiresReconciliation() {
        var s = StudySession(task: task(), limitSeconds: nil, now: sample)
        let shifted = ClockSample(wall: date.addingTimeInterval(4000), uptime: sample.uptime + 600, bootID: "test-boot")
        XCTAssertEqual(s.elapsed(at: shifted), 600)
        SessionEngine.finish(&s, now: shifted)
        XCTAssertEqual(s.recordedSeconds, 600); XCTAssertEqual(s.status, .needsReview); XCTAssertFalse(s.official)
    }
    func testRebootDoesNotInventTrustedTime() {
        var s = StudySession(task: task(), limitSeconds: nil, now: sample)
        SessionEngine.finish(&s, now: .init(wall: date.addingTimeInterval(600), uptime: 10, bootID: "new-boot"))
        XCTAssertEqual(s.status, .needsReview)
    }
    func testAbnormalLongCountUpNeedsConfirmation() {
        var s = StudySession(task: task(), limitSeconds: nil, now: sample)
        SessionEngine.finish(&s, now: sample.advanced(5 * 3600))
        XCTAssertEqual(s.status, .needsReview)
    }
    func testDualExamTagNeverDoublesStudyMinutes() {
        var s = StudySession(task: task(), limitSeconds: nil, now: sample)
        SessionEngine.finish(&s, now: sample.advanced(2700))
        XCTAssertEqual(s.exams.count, 2)
        XCTAssertEqual(Analytics.seconds(in: .init(start: date, duration: 3600), sessions: [s]), 2700)
    }
    func testMidnightSplitsOnlyTheActualStudyInterval() {
        var data = utcData(); let c = data.preferences.calendar
        let start = c.startOfDay(for: date).addingTimeInterval(23.5 * 3600)
        let clock = ClockSample(wall: start, uptime: 0, bootID: "midnight")
        var s = StudySession(task: task(), limitSeconds: nil, now: clock); SessionEngine.finish(&s, now: clock.advanced(3600)); data.sessions = [s]
        let days = Analytics.days(ending: start.addingTimeInterval(3600), count: 2, data: data)
        XCTAssertEqual(days.map(\.seconds), [1800, 1800])
    }
    func testTimezoneChangesRedistributeDaysWithoutChangingTotal() {
        var data = utcData(); var s = StudySession(task: task(), limitSeconds: nil, now: sample); SessionEngine.finish(&s, now: sample.advanced(1800)); data.sessions = [s]
        let before = Analytics.days(ending: date.addingTimeInterval(86400), count: 7, data: data).reduce(0) { $0 + $1.seconds }
        data.preferences.timeZoneID = "Asia/Ho_Chi_Minh"
        XCTAssertEqual(Analytics.days(ending: date.addingTimeInterval(86400), count: 7, data: data).reduce(0) { $0 + $1.seconds }, before)
    }
    func testOverlappingManualSessionIsPendingAndExcludedFromOfficialTotals() {
        let first = SessionEngine.manual(task: task(), start: date, minutes: 30, existing: [])
        let overlap = SessionEngine.manual(task: task(), start: date.addingTimeInterval(600), minutes: 30, existing: [first])
        XCTAssertEqual(overlap.status, .needsReview)
        XCTAssertEqual(Analytics.seconds(in: .init(start: date, duration: 7200), sessions: [first, overlap]), 1800)
    }
    func testAdjacentSessionsAreNotOverlapping() {
        let first = SessionEngine.manual(task: task(), start: date, minutes: 30, existing: [])
        let second = SessionEngine.manual(task: task(), start: date.addingTimeInterval(1800), minutes: 30, existing: [first])
        XCTAssertTrue(second.official)
    }
    func testDeletingTaskDoesNotDeleteStudyHistory() {
        var data = utcData(); let t = task(); data.tasks = [t]
        data.sessions = [SessionEngine.manual(task: t, start: date, minutes: 20, existing: [])]
        data.tasks.removeAll()
        XCTAssertEqual(Analytics.seconds(in: .init(start: date, duration: 3600), sessions: data.sessions), 1200)
    }
    func testPlannerRespectsBusyLockedDailyLimitAndLeavesOverloadVisible() {
        var data = utcData(); let c = data.preferences.calendar; let day = c.startOfDay(for: date)
        data.preferences.dayStartHour = 18; data.preferences.dayEndHour = 22; data.preferences.dailyLimit = 60; data.preferences.sessionMinutes = 25
        let t = task(minutes: 180); data.tasks = [t]
        var busy = ScheduleBlock(title: "Học thêm", start: day.addingTimeInterval(18 * 3600), end: day.addingTimeInterval(19 * 3600)); busy.fixed = true
        var locked = ScheduleBlock(taskID: t.id, title: "Phiên khóa", start: day.addingTimeInterval(20 * 3600), end: day.addingTimeInterval(20.5 * 3600)); locked.locked = true
        data.blocks = [busy, locked]
        let proposal = Planner.propose(data: data, day: day, now: day.addingTimeInterval(17 * 3600))
        XCTAssertTrue(proposal.after.contains(locked)); XCTAssertTrue(proposal.after.contains(busy)); XCTAssertFalse(proposal.unplaced.isEmpty)
        let additions = proposal.after.filter { $0.id != locked.id && $0.id != busy.id }
        XCTAssertLessThanOrEqual(additions.reduce(0) { $0 + $1.minutes } + locked.minutes, 60)
        for block in additions { XCTAssertFalse(max(block.start, busy.start) < min(block.end, busy.end)); XCTAssertFalse(max(block.start, locked.start) < min(block.end, locked.end)) }
    }
    func testPlannerFortyFiveMinuteBudgetAndBreaksAreReal() {
        var data = utcData(); let day = data.preferences.calendar.startOfDay(for: date)
        data.tasks = [task(minutes: 100)]; data.preferences.dailyLimit = 180
        let result = Planner.propose(data: data, day: day, now: day.addingTimeInterval(17 * 3600), budget: 45)
        let blocks = result.after.sorted { $0.start < $1.start }
        XCTAssertEqual(blocks.reduce(0) { $0 + $1.minutes }, 45)
        XCTAssertGreaterThanOrEqual(blocks[1].start.timeIntervalSince(blocks[0].end), 300)
    }
    func testRecurringBusyBlockIsExpandedOnCorrectWeekday() {
        var data = utcData(); let c = data.preferences.calendar, day = c.startOfDay(for: date)
        var block = ScheduleBlock(title: "Lịch trường", start: day.addingTimeInterval(7 * 3600), end: day.addingTimeInterval(11 * 3600)); block.fixed = true; block.weekdays = [c.component(.weekday, from: day)]
        data.blocks = [block]
        XCTAssertEqual(Planner.blocks(on: day.addingTimeInterval(7 * 86400), data: data).count, 1)
        XCTAssertEqual(Planner.blocks(on: day.addingTimeInterval(86400), data: data).count, 0)
    }
    func testNoQuestionEvidenceMeansInsufficientDataEvenWithStudyHours() {
        let result = Analytics.evidence(subject: .math, topic: "Tích phân", questions: [], now: date)
        XCTAssertEqual(result.state, "Chưa đủ dữ liệu"); XCTAssertEqual(result.independent, 0)
    }
    func testRepeatedSameQuestionDoesNotInflateMastery() {
        let questions = (0..<20).map { i -> QuestionAttempt in var q = QuestionAttempt(questionKey: "same-source-q1", subject: .math, topic: "Tích phân", correct: true); q.date = date.addingTimeInterval(Double(i)); return q }
        let result = Analytics.evidence(subject: .math, topic: "Tích phân", questions: questions, now: date)
        XCTAssertEqual(result.independent, 1); XCTAssertEqual(result.state, "Chưa đủ dữ liệu")
    }
    func testHintsAndSolutionsAreNotIndependentCorrectEvidence() {
        let questions = (0..<10).map { i -> QuestionAttempt in var q = QuestionAttempt(questionKey: "q\(i)", subject: .math, topic: "T", correct: true); q.assistance = .hint; return q }
        XCTAssertEqual(Analytics.evidence(subject: .math, topic: "T", questions: questions, now: date).independent, 0)
    }
    func testMasteryNeedsIndependentNewAndDelayedRecallEvidence() {
        var questions = (0..<10).map { i -> QuestionAttempt in var q = QuestionAttempt(questionKey: "q\(i)", subject: .math, topic: "T", correct: i < 8); q.date = date.addingTimeInterval(-4 * 86400); return q }
        XCTAssertNotEqual(Analytics.evidence(subject: .math, topic: "T", questions: questions, now: date).state, "Tương đối vững")
        for i in 0..<3 { var q = QuestionAttempt(questionKey: "q\(i)", subject: .math, topic: "T", correct: true); q.date = date; q.isRetry = true; questions.append(q) }
        XCTAssertEqual(Analytics.evidence(subject: .math, topic: "T", questions: questions, now: date).state, "Tương đối vững")
    }
    func testOldEvidenceBecomesDueForReview() {
        var questions: [QuestionAttempt] = []
        for i in 0..<5 { var q = QuestionAttempt(questionKey: "q\(i)", subject: .math, topic: "T", correct: true); q.date = date.addingTimeInterval(-20 * 86400); questions.append(q) }
        XCTAssertEqual(Analytics.evidence(subject: .math, topic: "T", questions: questions, now: date).state, "Cần ôn lại")
    }
    func testDifferentFormatsAndConditionsAreNotMergedInScoreTrend() {
        let a = PracticeAttempt(subject: .math, exam: .thpt, source: "A", formatID: "2026", score: 8, maxScore: 10, minutes: 90)
        var b = a; b.formatID = "2027"; XCTAssertNotEqual(a.comparisonKey, b.comparisonKey)
        b = a; b.conditions = "Có gợi ý"; XCTAssertNotEqual(a.comparisonKey, b.comparisonKey)
        b = a; b.fullExam = false; XCTAssertNotEqual(a.comparisonKey, b.comparisonKey)
    }
    func testReviewPresetChangesWithOutcome() {
        var card = ReviewItem(subject: .math, topic: "T", front: "Q", back: "A")
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!
        card.record(.good, now: date, intervals: [1, 3, 7], calendar: c); XCTAssertEqual(card.due, date.addingTimeInterval(86400))
        card.record(.good, now: date, intervals: [1, 3, 7], calendar: c); XCTAssertEqual(card.due, date.addingTimeInterval(3 * 86400))
        card.record(.again, now: date, intervals: [1, 3, 7], calendar: c); XCTAssertEqual(card.stage, 0)
    }
    func testNotificationIDsStableWhenScheduleChangesAndTimesUpdate() {
        var data = utcData(); data.preferences.notificationsEnabled = true; data.preferences.quietEnabled = false
        let t = task(); data.tasks = [t]
        data.blocks = [.init(taskID: t.id, title: t.title, start: date.addingTimeInterval(3600), end: date.addingTimeInterval(5400))]
        let before = NotificationPlan.events(data: data, now: sample)
        data.blocks[0].start = date.addingTimeInterval(7200); data.blocks[0].end = date.addingTimeInterval(9000)
        let after = NotificationPlan.events(data: data, now: sample)
        XCTAssertEqual(before.count, 1); XCTAssertEqual(after.count, 1); XCTAssertNotEqual(before[0].fireAt, after[0].fireAt)
        XCTAssertEqual(before[0].taskID, after[0].taskID)
        XCTAssertEqual(before[0].id, after[0].id)
        XCTAssertEqual(NotificationPlan.events(data: data, now: sample), after)
    }
    func testPauseCancelsTimerEventAndResumeMovesEndByPauseDuration() {
        var data = utcData(); data.preferences.notificationsEnabled = true; data.preferences.quietEnabled = false
        data.sessions = [.init(task: task(), limitSeconds: 1800, now: sample)]
        let before = NotificationPlan.events(data: data, now: sample).first!
        SessionEngine.pause(&data.sessions[0], now: sample.advanced(600))
        XCTAssertTrue(NotificationPlan.events(data: data, now: sample.advanced(600)).isEmpty)
        SessionEngine.resume(&data.sessions[0], now: sample.advanced(1200))
        let after = NotificationPlan.events(data: data, now: sample.advanced(1200)).first!
        XCTAssertEqual(before.id, after.id); XCTAssertEqual(after.fireAt.timeIntervalSince(before.fireAt), 600)
    }
    func testSnoozeReplacesRatherThanNestingIDs() {
        let id = NotificationPlan.snoozeID(original: "lumi.reminder.a")
        XCTAssertEqual(NotificationPlan.snoozeID(original: id), id)
    }
    func testNotificationPrivacyHidesTaskAndQueueRemainsBounded() {
        var data = utcData(); data.preferences.notificationsEnabled = true; data.preferences.hideNotificationDetails = true; data.preferences.quietEnabled = false
        data.reminders = (0..<100).map { Reminder(title: "Bài cá nhân \($0)", date: date.addingTimeInterval(Double(3600 + $0 * 60))) }
        let events = NotificationPlan.events(data: data, now: sample)
        XCTAssertLessThanOrEqual(events.count, 60); XCTAssertTrue(events.allSatisfy { !$0.title.contains("cá nhân") && !$0.body.contains("cá nhân") })
    }
    func testDeletingTaskAndReminderRemovesPlannedEvents() {
        var data = utcData(); data.preferences.notificationsEnabled = true; data.preferences.quietEnabled = false
        let t = task(); data.tasks = [t]; data.blocks = [.init(taskID: t.id, title: t.title, start: date.addingTimeInterval(3600), end: date.addingTimeInterval(5400))]
        data.tasks = []; data.blocks = []; data.reminders = []
        XCTAssertTrue(NotificationPlan.events(data: data, now: sample).isEmpty)
    }
    func testSQLiteRoundtripAndTaskDeletionPreserveSessions() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let repo = try SQLiteRepository(url: directory.appendingPathComponent("lumi.sqlite"))
        var data = utcData(); data.tasks = [task()]; data.sessions = [SessionEngine.manual(task: data.tasks[0], start: date, minutes: 30, existing: [])]
        try repo.save(data); XCTAssertEqual(try repo.load(), data)
        data.tasks = []; try repo.save(data)
        let restored = try repo.load(); XCTAssertTrue(restored.tasks.isEmpty); XCTAssertEqual(restored.sessions.count, 1)
    }
    func testSQLiteMigratesVersionOneWithoutDroppingRecords() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        var db: OpaquePointer?; XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        for table in SQLiteRepository.tables + ["metadata"] { XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE \(table) (id TEXT PRIMARY KEY, payload BLOB NOT NULL)", nil, nil, nil), SQLITE_OK) }
        sqlite3_exec(db, "PRAGMA user_version=1", nil, nil, nil); sqlite3_close(db)
        let repo = try SQLiteRepository(url: url); var data = utcData(); data.tasks = [task()]; try repo.save(data); XCTAssertEqual(try repo.load().tasks.count, 1)
    }
    func testUnknownDatabaseVersionIsNotOverwritten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        var db: OpaquePointer?; sqlite3_open(url.path, &db); sqlite3_exec(db, "PRAGMA user_version=99", nil, nil, nil); sqlite3_close(db)
        XCTAssertThrowsError(try SQLiteRepository(url: url))
    }
    func testBackupRejectsTraversalAndNewerVersion() throws {
        var package = BackupPackage(data: utcData(), files: [.init(path: "Materials/../../secret", data: Data())])
        XCTAssertThrowsError(try package.validate())
        package = BackupPackage(data: utcData(), files: []); package.version = 99; XCTAssertThrowsError(try package.validate())
    }
    func testSchemaValidationUsesRealRequiredTypesAndBounds() throws {
        let schema: [String: Any] = ["type": "object", "required": ["video_id"], "additionalProperties": false, "properties": ["video_id": ["type": "integer", "minimum": 1], "query": ["type": "string"]]]
        XCTAssertNoThrow(try IntegrationSafety.validate(arguments: ["video_id": 12], schema: schema))
        XCTAssertThrowsError(try IntegrationSafety.validate(arguments: [:], schema: schema))
        XCTAssertThrowsError(try IntegrationSafety.validate(arguments: ["video_id": "12"], schema: schema))
        XCTAssertThrowsError(try IntegrationSafety.validate(arguments: ["video_id": true], schema: schema))
        XCTAssertThrowsError(try IntegrationSafety.validate(arguments: ["video_id": 0], schema: schema))
        XCTAssertThrowsError(try IntegrationSafety.validate(arguments: ["video_id": 12, "invented": "x"], schema: schema))
    }
    func testCredentialsAndOpaqueURLsAreNotPersistedInIntegrationCache() throws {
        let response: [String: Any] = ["token": "private-sentinel", "url": "https://example.com/private-token-path?token=private-sentinel", "content": [["text": "Link https://example.com/?key=private-sentinel"]], "study_stats": ["avg_score_10": 8.2]]
        let bytes = try JSONSerialization.data(withJSONObject: IntegrationSafety.redact(response))
        let text = String(data: bytes, encoding: .utf8)!
        XCTAssertFalse(text.contains("private-sentinel")); XCTAssertFalse(text.contains("https://")); XCTAssertTrue(text.contains("avg_score_10"))
    }
    func testExternalTotalsOnlyComeFromStudyStats() {
        XCTAssertNil(IntegrationSafety.aggregateStats(from: ["state": ["streak": 99]]))
        let result = IntegrationSafety.aggregateStats(from: ["result": ["study_stats": ["avg_score_10": 7.5]]])
        XCTAssertEqual(result?["avg_score_10"] as? Double, 7.5)
    }
    func testCSVQuotesFieldsAndNeutralizesFormulaInjection() {
        var data = utcData(); var t = task(); t.topic = "=HYPERLINK(\"danger\")"
        data.sessions = [SessionEngine.manual(task: t, start: date, minutes: 20, existing: [])]
        let csv = Analytics.csv(data: data)
        XCTAssertTrue(csv.contains("'=HYPERLINK")); XCTAssertTrue(csv.contains("\"\"danger\"\""))
    }
    func testBareCredentialEchoIsRedactedBeforeCaching() throws {
        let response = ["text": "Credential echo: sentinel-secret-12345"]
        let bytes = try JSONSerialization.data(withJSONObject: IntegrationSafety.redact(response, secrets: ["sentinel-secret-12345"]))
        XCTAssertFalse(String(data: bytes, encoding: .utf8)!.contains("sentinel-secret-12345"))
    }
    func testPlannerUsesKnownGoalGapWithoutTreatingUnknownAsWeak() {
        var data = utcData(); let day = data.preferences.calendar.startOfDay(for: date)
        var math = StudyTask(title: "Toán", subject: .math); math.estimatedMinutes = 25
        var physics = StudyTask(title: "Lý", subject: .physics); physics.estimatedMinutes = 25
        var goal = ExamGoal(subject: .physics, exam: .thpt, target: 9); goal.baseline = 5
        data.goals = [goal]; data.tasks = [math, physics]
        let result = Planner.propose(data: data, day: day, now: day.addingTimeInterval(17 * 3600), budget: 25)
        XCTAssertEqual(result.after.first?.taskID, physics.id)
        XCTAssertTrue(result.after.first?.reason.contains("mục tiêu") == true)
    }
    func testBreakAfterCountdownCanExtendWithoutCountingBreak() {
        var s = StudySession(task: task(), limitSeconds: 1800, now: sample)
        SessionEngine.reconcile(&s, now: sample.advanced(1800)); SessionEngine.pause(&s, now: sample.advanced(1800), rest: true)
        SessionEngine.extend(&s, minutes: 10, now: sample.advanced(2400)); SessionEngine.finish(&s, now: sample.advanced(3000))
        XCTAssertEqual(s.recordedSeconds, 2400)
        XCTAssertEqual(s.segments.filter { $0.kind == .rest }.first?.seconds, 600)
    }
    func testSnoozeSurvivesOriginalFireButCancelsAfterReminderMoveOrDelete() {
        var data = utcData(); data.preferences.notificationsEnabled = true; data.preferences.quietEnabled = false
        let reminder = Reminder(title: "Ôn", date: date.addingTimeInterval(3600)); data.reminders = [reminder]
        let original = NotificationPlan.events(data: data, now: sample)[0]
        XCTAssertTrue(NotificationPlan.snoozeStillValid(originalID: original.id, sourceFireAt: original.fireAt, sessionID: nil, data: data, now: sample.advanced(3700)))
        data.reminders[0].date = date.addingTimeInterval(7200)
        XCTAssertFalse(NotificationPlan.snoozeStillValid(originalID: original.id, sourceFireAt: original.fireAt, sessionID: nil, data: data, now: sample.advanced(3700)))
        data.reminders = []
        XCTAssertFalse(NotificationPlan.snoozeStillValid(originalID: original.id, sourceFireAt: original.fireAt, sessionID: nil, data: data, now: sample.advanced(3700)))
    }
    func testPortableBackupKeepsDurationWithoutExportingBootIdentity() throws {
        var data = utcData()
        let privateSample = ClockSample(wall: date, uptime: 13371337, bootID: "private-boot-sentinel")
        var session = StudySession(task: task(), limitSeconds: nil, now: privateSample)
        SessionEngine.finish(&session, now: privateSample.advanced(1800)); data.sessions = [session]
        let backup = BackupPackage(data: data, files: [])
        let bytes = try JSONEncoder().encode(backup)
        let text = String(data: bytes, encoding: .utf8)!
        XCTAssertFalse(text.contains("private-boot-sentinel")); XCTAssertFalse(text.contains("13371337"))
        XCTAssertEqual(backup.data.sessions[0].recordedSeconds, 1800)
        XCTAssertEqual(Analytics.seconds(in: .init(start: date, duration: 3600), sessions: backup.data.sessions), 1800)
    }
}
