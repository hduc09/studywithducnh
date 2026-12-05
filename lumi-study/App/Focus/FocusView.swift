import SwiftUI

struct FocusView: View {
    @ScaledMetric(relativeTo: .largeTitle) private var timerFont: CGFloat = 50
    @EnvironmentObject var store: AppStore
    @State private var subject: Subject = .math
    @State private var topic = ""
    @State private var mode = "25/5"
    @State private var minutes = 25
    @State private var selectedTaskID: UUID?
    @State private var manual = false
    @State private var history = false
    @State private var endConfirm = false
    var body: some View {
        Screen(title: "Một việc.\nMột khoảng lặng.", eyebrow: "Tập trung") {
            if let session = store.active {
                VStack(spacing: 24) {
                    SubjectTag(subject: session.subject)
                    Text(session.topic).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                    ZStack {
                        Circle().stroke(Lumi.secondary.opacity(0.12), lineWidth: 6)
                        Circle().trim(from: 0, to: min(1, max(0, session.limitSeconds.map { session.elapsed(at: store.now) / max(1, $0) } ?? 1))).stroke(Lumi.mint, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                        VStack(spacing: 10) {
                            Text(display(session)).font(.system(size: timerFont, weight: .light, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).accessibilityIdentifier("focus.clock")
                            Text(status(session)).font(.caption.weight(.semibold)).foregroundColor(Lumi.secondary).multilineTextAlignment(.center)
                        }.padding(18)
                    }.frame(maxWidth: 270).aspectRatio(1, contentMode: .fit).accessibilityElement(children: .combine)
                    Text("Đã học \(minutesText(Int(session.elapsed(at: store.now) / 60))) · chỉ tính đoạn học").font(.subheadline).foregroundColor(Lumi.secondary).multilineTextAlignment(.center)
                    if session.status == .awaitingEnd {
                        PrimaryButton(title: "Ghi kết quả", icon: "checkmark") { store.control("finish") }
                        QuietButton(title: "Học thêm 10 phút", icon: "plus") { store.control("extend") }
                    } else {
                        if session.status == .running { PrimaryButton(title: "Tạm dừng", icon: "pause.fill") { store.control("pause") }.accessibilityIdentifier("focus.pause") }
                        else if (session.remaining(at: store.now) ?? 1) > 0 { PrimaryButton(title: "Tiếp tục", icon: "play.fill") { store.control("resume") }.accessibilityIdentifier("focus.resume") }
                        else { PrimaryButton(title: "Học thêm 10 phút", icon: "plus") { store.control("extend") } }
                        HStack { QuietButton(title: "Nghỉ", icon: "cup.and.saucer") { store.control("rest") }; Spacer(); QuietButton(title: "Kết thúc", icon: "stop") { endConfirm = true }.accessibilityIdentifier("focus.finish") }
                    }
                }.frame(maxWidth: .infinity).lumiCard()
                Text("Khóa máy hoặc chuyển tab không làm mất phiên. LUMI không tính thời gian nghỉ và tạm dừng.").font(.caption).foregroundColor(Lumi.secondary)
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    Text("CHỌN NHỊP HỌC").font(.caption.weight(.semibold)).tracking(1.5).foregroundColor(Lumi.secondary)
                    Picker("Chế độ", selection: $mode) { Text("25/5").tag("25/5"); Text("50/10").tag("50/10"); Text("Tùy chỉnh").tag("custom"); Text("Đếm tiến").tag("up") }.pickerStyle(.segmented)
                    Picker("Công việc", selection: $selectedTaskID) { Text("Phiên học tự chọn").tag(Optional<UUID>.none); ForEach(store.data.tasks.filter { $0.status == .todo || $0.status == .inProgress }) { Text($0.title).tag(Optional($0.id)) } }
                    if selectedTaskID == nil {
                        Picker("Môn", selection: $subject) { ForEach(Subject.allCases) { Text($0.name).tag($0) } }
                        TextField("Chủ đề phiên này", text: $topic).padding(14).background(Lumi.background).cornerRadius(12).accessibilityIdentifier("focus.topic")
                    }
                    if mode == "custom" { Stepper("\(minutes) phút học", value: $minutes, in: 5...240, step: 5) }
                    if mode != "up" { Text(mode == "50/10" ? "50 phút học · 10 phút nghỉ" : (mode == "25/5" ? "25 phút học · 5 phút nghỉ" : "Thời lượng do bạn chọn")).font(.caption).foregroundColor(Lumi.secondary) }
                    PrimaryButton(title: "Bắt đầu tập trung", icon: "play.fill") { begin() }.disabled(selectedTaskID == nil && topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).opacity(selectedTaskID == nil && topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
                }.lumiCard()
                EmptyCard(icon: "moon.stars", title: "Học vừa sức, đều đặn", message: "Hết giờ chỉ dừng đoạn học. Bạn tự xác nhận việc đã hoàn thành khi ghi kết quả.")
            }
            HStack { QuietButton(title: "Nhập phiên ngoài app", icon: "square.and.pencil") { manual = true }; Spacer() }
            QuietButton(title: "Lịch sử & phiên cần đối chiếu", icon: "clock.arrow.circlepath") { history = true }
            BackgroundMusicView()
        }
        .sheet(isPresented: $manual) { ManualSessionView() }
        .sheet(isPresented: $history) { SessionHistoryView() }
        .confirmationDialog("Kết thúc và ghi thời gian đã học?", isPresented: $endConfirm) { Button("Kết thúc phiên") { store.control("finish") } }
    }
    private func begin() {
        let duration = mode == "25/5" ? 25 : mode == "50/10" ? 50 : minutes
        if mode == "25/5" || mode == "50/10" { store.change { $0.preferences.breakMinutes = mode == "25/5" ? 5 : 10 } }
        let task: StudyTask
        if let found = store.data.tasks.first(where: { $0.id == selectedTaskID }) { task = found }
        else { var new = StudyTask(title: topic.trimmingCharacters(in: .whitespacesAndNewlines), subject: subject, topic: topic); new.estimatedMinutes = duration; store.saveTask(new); task = new }
        store.start(task, minutes: duration, countUp: mode == "up")
    }
    private func display(_ s: StudySession) -> String {
        if s.status == .resting, let last = s.segments.last { return clockText(max(0, Double(store.data.preferences.breakMinutes * 60) - last.measured(at: store.now).seconds)) }
        return clockText(s.remaining(at: store.now) ?? s.elapsed(at: store.now))
    }
    private func status(_ s: StudySession) -> String {
        switch s.status { case .running: return s.limitSeconds == nil ? "ĐANG HỌC · ĐẾM TIẾN" : "ĐANG TẬP TRUNG"; case .paused: return "ĐÃ TẠM DỪNG"; case .resting: return "GIỜ NGHỈ · KHÔNG CỘNG GIỜ"; case .awaitingEnd: return "HẾT GIỜ · CHƯA HOÀN THÀNH VIỆC"; default: return "ĐÃ KẾT THÚC" }
    }
}
struct SessionFeedbackView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var session: StudySession
    @State private var note = ""
    @State private var rating = 0
    @State private var count = ""
    @State private var complete = false
    @State private var mistake = false
    var body: some View {
        NavigationView {
            Form {
                Section { Text(minutesText(Int(session.recordedSeconds / 60))).font(.largeTitle.bold()); Text(session.status == .needsReview ? "Chờ đối chiếu · chưa vào tổng chính thức" : "Đã lưu giờ học").foregroundColor(session.status == .needsReview ? .orange : Lumi.mint); if let reason = session.reviewReason { Text(reason).font(.caption) } }
                Section("Ghi nhanh · có thể bỏ qua") {
                    TextField("Bạn đã làm được gì?", text: $note)
                    Picker("Mức hiểu tự đánh giá", selection: $rating) { Text("Bỏ qua").tag(0); Text("Cần xem lại").tag(1); Text("Hiểu một phần").tag(2); Text("Khá rõ").tag(3); Text("Có thể giải thích").tag(4) }
                    TextField("Số câu đã làm (không bắt buộc)", text: $count).keyboardType(.numberPad)
                    Text("Tự đánh giá và số câu tổng không được dùng để tự nâng thành thạo. Ghi từng câu trong Tiến bộ để có bằng chứng.").font(.caption).foregroundColor(.secondary)
                    if session.taskID != nil { Toggle("Tôi xác nhận công việc đã hoàn thành", isOn: $complete) }
                }
                Section { Button("Lưu một lỗi cần xem lại") { mistake = true } }
            }.navigationTitle("Sau phiên học").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Bỏ qua") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Lưu") { store.saveSessionFeedback(id: session.id, note: note, rating: rating == 0 ? nil : rating, questions: Int(count)); if complete, let id = session.taskID { store.complete(id) }; dismiss() } } }
                .sheet(isPresented: $mistake) { MistakeEditor(subject: session.subject, topic: session.topic) }
        }.navigationViewStyle(.stack)
    }
}
struct ManualSessionView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var existing: StudySession?
    @State private var subject: Subject = .math
    @State private var topic = ""
    @State private var start = Date().addingTimeInterval(-25 * 60)
    @State private var minutes = 25
    var body: some View {
        NavigationView {
            Form {
                Section("Phiên nhập tay") { Picker("Môn", selection: $subject) { ForEach(Subject.allCases) { Text($0.name).tag($0) } }; TextField("Chủ đề", text: $topic); DatePicker("Bắt đầu", selection: $start); Stepper("\(minutes) phút học", value: $minutes, in: 1...480) }
                Section { Text("Chỉ nhập thời gian học, đã trừ nghỉ. Phiên chồng lấn sẽ chờ đối chiếu, không cộng ngay vào tổng.").font(.caption).foregroundColor(.secondary) }
            }.navigationTitle(existing == nil ? "Học ngoài app" : "Sửa thời gian").navigationBarTitleDisplayMode(.inline)
                .onAppear { if let s = existing { subject = s.subject; topic = s.topic; start = s.startedAt; minutes = max(1, Int(s.recordedSeconds / 60)) } }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Lưu") {
                    guard start.addingTimeInterval(Double(minutes * 60)) <= Date().addingTimeInterval(30) else { store.error = "Phiên nhập tay phải kết thúc trong quá khứ."; return }
                    let task = StudyTask(title: topic, subject: subject, topic: topic)
                    var s = SessionEngine.manual(task: task, start: start, minutes: minutes, existing: store.data.sessions.filter { $0.id != existing?.id })
                    if let old = existing { s.id = old.id; s.taskID = old.taskID; s.exams = old.exams; s.note = old.note + "\nĐã sửa thời gian thủ công." }
                    store.change { state in if let i = state.sessions.firstIndex(where: { $0.id == s.id }) { state.sessions[i] = s } else { state.sessions.append(s) } }; dismiss()
                }.disabled(topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) } }
        }.navigationViewStyle(.stack)
    }
}
struct SessionHistoryView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var editing: StudySession?
    @State private var discarding: StudySession?
    var body: some View {
        NavigationView {
            List {
                if store.data.sessions.isEmpty { Text("Chưa có phiên học. Bắt đầu một việc vừa sức để ghi nhận thời gian.") }
                ForEach(store.data.sessions.sorted { $0.startedAt > $1.startedAt }) { s in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(s.subject.name) · \(s.topic)").font(.headline)
                        Text("\(minutesText(Int(s.recordedSeconds / 60))) · \(s.source) · \(s.startedAt.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundColor(.secondary)
                        if s.status == .needsReview {
                            Text(s.reviewReason ?? "Cần đối chiếu").font(.caption).foregroundColor(.orange)
                            HStack { Button("Xác nhận đúng") { store.confirmSession(s.id) }; Spacer(); Button("Sửa") { editing = s }; Spacer(); Button("Loại trùng", role: .destructive) { discarding = s } }.buttonStyle(.borderless)
                        } else { Text(s.status == .discarded ? "Đã loại · không tính giờ" : s.official ? "Đã đối chiếu" : "Đang diễn ra").font(.caption).foregroundColor(.secondary) }
                    }.padding(.vertical, 6)
                }
            }.navigationTitle("Lịch sử học").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } } }
                .sheet(item: $editing) { ManualSessionView(existing: $0) }
                .confirmationDialog("Loại phiên này khỏi thống kê? Bản ghi vẫn được giữ để đối chiếu.", isPresented: Binding(get: { discarding != nil }, set: { if !$0 { discarding = nil } })) { Button("Loại phiên", role: .destructive) { if let id = discarding?.id { store.change { state in if let i = state.sessions.firstIndex(where: { $0.id == id }) { state.sessions[i].status = .discarded } } }; discarding = nil } }
        }.navigationViewStyle(.stack)
    }
}
