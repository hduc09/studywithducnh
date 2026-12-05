import SwiftUI

struct ProgressView: View {
    @EnvironmentObject var store: AppStore
    @State private var practice = false
    @State private var question = false
    @State private var sessions = false
    @State private var evidence: TopicEvidence?
    @State private var comparison = ""
    var groups: [String: [PracticeAttempt]] { Dictionary(grouping: store.data.practices, by: \.comparisonKey) }
    var body: some View {
        Screen(title: "Tiến bộ\ncó căn cứ.", eyebrow: "Nhìn lại để đi tiếp") {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) { VStack(alignment: .leading, spacing: 4) { Text("GIỜ HỌC · 7 NGÀY").font(.caption.weight(.semibold)).tracking(1); Text(minutesText(Int(store.dayTotals.suffix(7).reduce(0) { $0 + $1.seconds } / 60))).font(.title.weight(.bold)) }; Spacer(); Image(systemName: "chart.bar.xaxis").font(.title2).foregroundColor(Lumi.mint) }
                WeekBars(days: store.dayTotals)
                Text("Đơn vị: phút học · không tính nghỉ, tạm dừng và phiên chờ đối chiếu.").font(.caption).foregroundColor(Lumi.secondary)
            }.lumiCard()
            SectionHeading(title: "Phân bổ theo môn", subtitle: "7 ngày gần nhất · HSA là nhãn, không cộng giờ lần thứ hai")
            VStack(spacing: 16) {
                ForEach(Subject.allCases) { subject in
                    let amount = store.subjectTotals[subject] ?? 0
                    if amount > 0 || [.math, .physics, .chemistry].contains(subject) {
                        HStack { SubjectTag(subject: subject); Spacer(); Text(minutesText(Int(amount / 60))).font(.subheadline.monospacedDigit()) }
                    }
                }
            }.lumiCard()
            let pending = store.data.sessions.filter { $0.status == .needsReview }
            if !pending.isEmpty { QuietButton(title: "\(pending.count) phiên cần đối chiếu", icon: "exclamationmark.circle") { sessions = true } }
            SectionHeading(title: "Thực hiện kế hoạch", subtitle: "Việc có lịch trong 7 ngày · xác nhận hoàn thành được lưu riêng")
            let weekStart = store.calendar.date(byAdding: .day, value: -6, to: store.calendar.startOfDay(for: store.now.wall))!
            let plannedIDs = Set(store.data.blocks.filter { $0.start >= weekStart && $0.start <= store.now.wall }.compactMap(\.taskID))
            let scoped = store.data.tasks.filter { plannedIDs.contains($0.id) }
            VStack(alignment: .leading, spacing: 12) {
                Text("\(scoped.filter { $0.status == .completed }.count)/\(scoped.count) việc đã hoàn thành").font(.headline)
                Text("\(scoped.filter { $0.status == .cancelled }.count) đã hủy · \(scoped.filter { $0.history.contains { $0.note.contains("dời") || $0.note.contains("gợi ý") } }.count) có điều chỉnh lịch").font(.subheadline).foregroundColor(Lumi.secondary)
                let onTime = scoped.filter { task in guard let finish = task.completedAt, let deadline = task.deadline else { return false }; return finish <= deadline }.count
                Text("\(onTime) việc hoàn thành đúng hạn có đặt deadline.").font(.caption).foregroundColor(Lumi.secondary)
                Text("Dự kiến \(scoped.reduce(0) { $0 + $1.estimatedMinutes }) phút · thực tế \(Int(store.data.sessions.filter { $0.official && $0.taskID.map { plannedIDs.contains($0) } == true }.reduce(0) { $0 + $1.recordedSeconds } / 60)) phút cho các việc này.").font(.caption).foregroundColor(Lumi.secondary)
            }.lumiCard()
            SectionHeading(title: "Dấu vết hoạt động", subtitle: "Mỗi ô là một ngày · đậm hơn khi có nhiều phút học")
            HStack(spacing: 10) { ForEach(store.dayTotals.suffix(7)) { day in VStack(spacing: 8) { RoundedRectangle(cornerRadius: 8).fill(Lumi.mint.opacity(day.seconds == 0 ? 0.08 : min(1, 0.25 + day.seconds / 7200))).frame(height: 34); Text(day.date, format: .dateTime.day()).font(.caption2).foregroundColor(Lumi.secondary) }.accessibilityElement(children: .ignore).accessibilityLabel("\(day.date.formatted(date: .abbreviated, time: .omitted)): \(Int(day.seconds / 60)) phút") } }.lumiCard()
            SectionHeading(title: "Kiến thức", subtitle: "Quy tắc theo dõi của app; không dự báo chắc chắn điểm thi")
            if store.topicEvidence.isEmpty { EmptyCard(icon: "square.stack.3d.up", title: "Chưa đủ dữ liệu", message: "Ghi câu làm, mức hỗ trợ và nguồn câu hỏi. Giờ học hoặc số video không tự biến thành mức thành thạo.") }
            ForEach(store.topicEvidence) { item in
                Button { evidence = item } label: {
                    VStack(alignment: .leading, spacing: 10) { HStack { SubjectTag(subject: item.subject); Spacer(); Image(systemName: "chevron.right").foregroundColor(Lumi.secondary) }; Text(item.topic).font(.headline); Text(item.state).font(.subheadline.weight(.semibold)).foregroundColor(Lumi.mint); Text(item.reasons.joined(separator: " ")).font(.caption).foregroundColor(Lumi.secondary).multilineTextAlignment(.leading) }.lumiCard()
                }.buttonStyle(.plain)
            }
            HStack { QuietButton(title: "Ghi một câu làm", icon: "checkmark.square") { question = true }; Spacer(); QuietButton(title: "Nhập điểm", icon: "plus") { practice = true } }
            SectionHeading(title: "Xu hướng điểm", subtitle: "Chỉ so sánh cùng cấu trúc, thang điểm, phần thi và điều kiện")
            if groups.isEmpty { EmptyCard(icon: "chart.xyaxis.line", title: "Chưa có điểm thi thử", message: "Nhập điểm nhanh hoặc kết quả từng câu. Điểm tổng không tạo ra thống kê chủ đề giả.") }
            else {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Nhóm đề tương đương", selection: $comparison) { Text("Chọn nhóm đề").tag(""); ForEach(groups.keys.sorted(), id: \.self) { key in let first = groups[key]!.first!; Text("\(first.exam.rawValue) · \(first.subject.name) · \(first.formatID) · \(groups[key]!.count) đề").tag(key) } }.pickerStyle(.menu)
                    let series = (groups[comparison] ?? []).sorted { $0.date < $1.date }
                    if series.count >= 2 { ScoreLine(series: series) }
                    else { Text("Cần ít nhất 2 đề tương đương để vẽ xu hướng.").font(.subheadline).foregroundColor(Lumi.secondary) }
                    ForEach(series) { p in HStack { VStack(alignment: .leading, spacing: 4) { Text(p.source).font(.subheadline); Text(p.date, style: .date).font(.caption).foregroundColor(Lumi.secondary) }; Spacer(); Text("\(p.score, specifier: "%.1f")/\(p.maxScore, specifier: "%.0f")").font(.headline.monospacedDigit()) } }
                }.lumiCard()
            }
            SectionHeading(title: "Nhìn lại tuần này")
            VStack(alignment: .leading, spacing: 16) { ForEach(Array(store.weeklyNotes.enumerated()), id: \.offset) { _, note in Text(note).font(.subheadline).fixedSize(horizontal: false, vertical: true) }; QuietButton(title: "Xem dữ liệu phiên học", icon: "list.bullet") { sessions = true } }.lumiCard()
        }
        .sheet(isPresented: $practice) { PracticeEditor() }
        .sheet(isPresented: $question) { QuestionEditor() }
        .sheet(isPresented: $sessions) { SessionHistoryView() }
        .sheet(item: $evidence) { EvidenceDetail(evidence: $0) }
    }
}
struct WeekBars: View {
    var days: [DayTotal]
    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            ForEach(days.suffix(7)) { day in
                VStack(spacing: 8) {
                    Text("\(Int(day.seconds / 60))").font(.caption2.monospacedDigit()).foregroundColor(Lumi.secondary)
                    RoundedRectangle(cornerRadius: 7).fill(day.seconds > 0 ? Lumi.mint : Lumi.secondary.opacity(0.12)).frame(height: max(4, 110 * day.seconds / max(60, days.map(\.seconds).max() ?? 60)))
                    Text(day.date, format: .dateTime.weekday(.narrow)).font(.caption2).foregroundColor(Lumi.secondary)
                }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel("\(day.date.formatted(date: .abbreviated, time: .omitted)), \(Int(day.seconds / 60)) phút học")
            }
        }.frame(height: 160, alignment: .bottom)
    }
}
struct ScoreLine: View {
    var series: [PracticeAttempt]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Điểm / \(series.first?.maxScore ?? 10, specifier: "%.0f")").font(.caption).foregroundColor(Lumi.secondary)
            GeometryReader { proxy in
                Path { path in
                    for (i, item) in series.enumerated() {
                        let point = CGPoint(x: proxy.size.width * Double(i) / Double(max(1, series.count - 1)), y: proxy.size.height * (1 - item.score / max(1, item.maxScore)))
                        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }.stroke(Lumi.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                ForEach(Array(series.enumerated()), id: \.element.id) { i, item in Circle().fill(Lumi.mint).frame(width: 7, height: 7).position(x: proxy.size.width * Double(i) / Double(max(1, series.count - 1)), y: proxy.size.height * (1 - item.score / max(1, item.maxScore))) }
            }.frame(height: 110).padding(.horizontal, 4).accessibilityHidden(true)
            HStack { if let first = series.first { Text(first.date, style: .date) }; Spacer(); if let last = series.last { Text(last.date, style: .date) } }.font(.caption2).foregroundColor(Lumi.secondary)
        }
    }
}
struct EvidenceDetail: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    var evidence: TopicEvidence
    var body: some View {
        NavigationView { List {
            Section("Căn cứ đánh giá") { Text(evidence.topic).font(.headline); Text(evidence.state); ForEach(evidence.reasons, id: \.self) { Text($0) }; Text("Quy tắc của LUMI: dưới 3 câu mới độc lập là chưa đủ dữ liệu; từ 5 câu là đang luyện. Tương đối vững cần ít nhất 10 câu, đúng ≥80% và ít nhất 3 câu làm lại đúng sau ≥3 ngày không gợi ý. Sau 14 ngày không đánh giá, gắn nhãn cần ôn lại.").font(.caption).foregroundColor(.secondary) }
            Section("Các lượt làm liên quan") { ForEach(store.data.questions.filter { $0.subject == evidence.subject && $0.topic == evidence.topic }.sorted { $0.date > $1.date }) { q in VStack(alignment: .leading, spacing: 6) { Text(q.questionKey); Text("\(q.correct ? "Đúng" : "Chưa đúng") · \(q.assistance.rawValue) · \(q.isRetry ? "Làm lại" : "Câu mới")").font(.caption); Text(q.date, style: .date).font(.caption).foregroundColor(.secondary) } } }
        }.navigationTitle("Bằng chứng").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } } } }.navigationViewStyle(.stack)
    }
}
