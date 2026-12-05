import Foundation

enum DemoData {
    static func make(now: Date) -> AppData {
        var data = AppData(); data.isDemo = true; data.preferences.onboardingDone = true
        let c = data.preferences.calendar
        let subjects: [Subject] = [.math, .physics, .chemistry]
        let titles = ["Luyện tích phân từng phần", "Ôn dao động điều hòa", "Ôn điện phân"]
        let topics = ["Nguyên hàm · Tích phân", "Dao động", "Điện phân"]
        for i in 0..<3 {
            var task = StudyTask(title: titles[i], subject: subjects[i], topic: topics[i]); task.estimatedMinutes = [50, 25, 30][i]; task.exams = [.thpt, .hsa]
            task.priority = 3 - i; task.deadline = c.date(byAdding: .day, value: 2 + i, to: now)
            data.tasks.append(task); data.topics.append(.init(subject: subjects[i], title: topics[i]))
            let start = c.date(bySettingHour: 18 + i, minute: i == 0 ? 0 : 10, second: 0, of: now)!
            data.blocks.append(.init(taskID: task.id, title: task.title, start: start, end: start.addingTimeInterval(Double(task.estimatedMinutes * 60))))
        }
        for offset in 0..<7 {
            let start = c.date(byAdding: .day, value: -offset, to: now)!.addingTimeInterval(-4 * 3600)
            let subject = subjects[offset % 3]
            let task = StudyTask(title: "Phiên minh họa", subject: subject, topic: topics[offset % 3])
            let sample = ClockSample(wall: start, uptime: 1000, bootID: "demo")
            var session = StudySession(task: task, limitSeconds: nil, now: sample)
            _ = SessionEngine.finish(&session, now: sample.advanced(Double([35, 50, 70, 25, 55, 90, 45][offset] * 60)))
            data.sessions.append(session)
        }
        var mistake = MistakeEntry(subject: .chemistry, topic: "Điện phân", question: "Đối chiếu điều kiện áp dụng công thức trước khi thay số.")
        mistake.cause = .sign; mistake.selfReminder = "Kiểm tra đơn vị và điện cực."; mistake.source = "Minh họa, không phải đề thi"
        data.mistakes.append(mistake)
        var review = ReviewItem(subject: .chemistry, topic: "Điện phân", front: "Trước khi dùng công thức, cần kiểm tra gì?", back: "Đơn vị, điều kiện áp dụng và dữ kiện đề.")
        review.mistakeID = mistake.id; review.due = now.addingTimeInterval(-3600); data.reviews.append(review)
        for i in 0..<6 { var q = QuestionAttempt(questionKey: "demo-source-\(i)", subject: .math, topic: topics[0], correct: i != 2); q.date = now.addingTimeInterval(Double(-i * 3600)); data.questions.append(q) }
        var note = ExternalResource(title: "Một góc học tập gọn gàng", kind: .note); note.text = "Minh họa\n\nChọn một việc vừa sức. Học xong, ghi lại điều đã hiểu và một lỗi muốn tránh lần sau."; data.resources.append(note)
        return data
    }
}
