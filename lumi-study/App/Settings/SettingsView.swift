import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State private var reminders = false; @State private var integration = false
    var body: some View { NavigationView { Form {
        Section("Nhịp học của bạn") {
            TextField("Năm học", text: binding(\.schoolYear))
            Stepper("Năm thi \(store.data.preferences.examYear)", value: Binding(get: { store.data.preferences.examYear }, set: { value in store.change { $0.preferences.examYear = value; $0.preferences.hsaFormatConfirmed = false; $0.preferences.hsaFormatID = nil } }), in: 2026...2040)
            NavigationLink("Mục tiêu điểm & mốc thi") { GoalsView() }
            NavigationLink("Lịch trường / khung tự học") { AvailabilitySettings() }
            NavigationLink("Dạng thức HSA theo năm") { ExamFormatsView() }
            Picker("Nhánh HSA", selection: binding(\.hsaBranch)) { ForEach(["Chưa quyết định", "Khoa học", "Tiếng Anh"], id: \.self) { Text($0).tag($0) } }
            Picker("Múi giờ", selection: binding(\.timeZoneID)) { ForEach(Array(Set(["Asia/Ho_Chi_Minh", "Asia/Bangkok", "Asia/Tokyo", "Europe/London", "America/New_York", TimeZone.current.identifier])).sorted(), id: \.self) { Text($0).tag($0) } }
            TextField("Mã múi giờ khác (IANA)", text: Binding(get: { store.data.preferences.timeZoneID }, set: { value in if TimeZone(identifier: value) != nil { store.change { $0.preferences.timeZoneID = value } } }))
        }
        Section("Tập trung và ôn tập") {
            Stepper("Phiên học \(store.data.preferences.sessionMinutes) phút", value: binding(\.sessionMinutes), in: 5...120, step: 5)
            Stepper("Nghỉ \(store.data.preferences.breakMinutes) phút", value: binding(\.breakMinutes), in: 1...30)
            NavigationLink("Preset ngày ôn") { ReviewSettings() }
            Button("Báo thức & Nhắc học") { reminders = true }
        }
        Section("Giao diện") { Picker("Màu sắc", selection: binding(\.appearance)) { ForEach(["Hệ thống", "Sáng", "Tối"], id: \.self) { Text($0).tag($0) } }; Toggle("Hiện câu động lực", isOn: binding(\.showMotivation)); Text("Tôn trọng cỡ chữ, VoiceOver và Reduce Motion của iOS. Dữ liệu học nằm trên máy, không cần tài khoản.").font(.caption).foregroundColor(.secondary) }
        Section("Kết nối") { Button("Anh Quang") { integration = true }; Text("Cấu hình riêng trong app, không dùng phiên đăng nhập ChatGPT.").font(.caption).foregroundColor(.secondary) }
        Section("Dữ liệu và widget") { NavigationLink("Sao lưu / khôi phục / xuất CSV") { BackupView() }; NavigationLink("Kiểm tra widget & TrollStore") { WidgetDiagnostics() }; Button(store.data.isDemo ? "Thoát minh họa, về dữ liệu thật" : "Xem chế độ Minh họa riêng biệt") { store.switchDemo(!store.data.isDemo); dismiss() } }
        Section("LUMI Study 1.0") { Text("Được thiết kế cho iOS 15.5+. Không yêu cầu jailbreak, không dùng daemon hoặc quyền chạy nền vô hạn.").font(.caption); Text("Thành thạo dựa trên bằng chứng bài làm; thời gian học chỉ đo sự đầu tư. Không dự báo chắc chắn điểm thi.").font(.caption).foregroundColor(.secondary) }
    }.navigationTitle("Hồ sơ & Cài đặt").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } } }
        .sheet(isPresented: $reminders) { RemindersView() }.sheet(isPresented: $integration) { IntegrationView() }
    }.navigationViewStyle(.stack) }
    private func binding<T>(_ path: WritableKeyPath<Preferences, T>) -> Binding<T> { Binding(get: { store.data.preferences[keyPath: path] }, set: { value in store.change { $0.preferences[keyPath: path] = value } }) }
}
struct AvailabilitySettings: View {
    @EnvironmentObject var store: AppStore
    @State private var add = false; @State private var existing: ScheduleBlock?
    var body: some View { Form {
        Section("Giới hạn tự học") {
            Stepper("Tối đa \(store.data.preferences.dailyLimit) phút / ngày", value: Binding(get: { store.data.preferences.dailyLimit }, set: { value in store.change { $0.preferences.dailyLimit = value } }), in: 30...480, step: 15)
            Stepper("Bắt đầu từ \(store.data.preferences.dayStartHour):00", value: Binding(get: { store.data.preferences.dayStartHour }, set: { value in store.change { $0.preferences.dayStartHour = value } }), in: 0...max(0, store.data.preferences.dayEndHour - 1))
            Stepper("Kết thúc trước \(store.data.preferences.dayEndHour):00", value: Binding(get: { store.data.preferences.dayEndHour }, set: { value in store.change { $0.preferences.dayEndHour = value } }), in: min(23, store.data.preferences.dayStartHour + 1)...23)
            Text("Gợi ý lịch trừ khoảng bận, giữ phiên khóa, dành nghỉ giữa phiên và chừa 10 phút dự phòng cuối khung.").font(.caption).foregroundColor(.secondary)
        }
        Section("Lịch trường · học thêm · không rảnh") { Button("Thêm khoảng bận") { add = true }; ForEach(store.data.blocks.filter(\.fixed)) { block in Button { existing = block } label: { VStack(alignment: .leading, spacing: 6) { Text(block.title); Text("\(timeText(block.start, zone: store.data.preferences.timeZoneID))–\(timeText(block.end, zone: store.data.preferences.timeZoneID)) · \(block.weekdays.isEmpty ? "Một lần" : "Lặp theo ngày đã chọn")").font(.caption).foregroundColor(.secondary) } } } }
    }.navigationTitle("Khung học & khoảng bận").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $add) { ScheduleEditor(existing: fixedTemplate, day: Date()) }
        .sheet(item: $existing) { ScheduleEditor(existing: $0, day: $0.start) }
    }
    private var fixedTemplate: ScheduleBlock { var b = ScheduleBlock(title: "", start: Date(), end: Date().addingTimeInterval(3600)); b.fixed = true; b.locked = true; return b }
}
struct ReviewSettings: View {
    @EnvironmentObject var store: AppStore
    @State private var text = ""; @State private var saved = false
    var body: some View { Form { Section("Các khoảng cách, đơn vị ngày") { TextField("Ví dụ 1,3,7,14,30", text: $text).keyboardType(.numbersAndPunctuation); Text("Preset có thể đổi theo nhịp nhớ của bạn; không khẳng định tối ưu cho mọi người. Thẻ mới và lần đánh giá tiếp theo sẽ dùng preset này.").font(.caption).foregroundColor(.secondary); Button("Lưu preset") { let days = text.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }; guard !days.isEmpty, days.count <= 10, days.allSatisfy({ $0 > 0 && $0 <= 365 }), days == days.sorted(), Set(days).count == days.count else { store.error = "Nhập 1–10 số ngày tăng dần, từ 1 đến 365."; return }; store.change { $0.preferences.reviewDays = days }; saved = true }; if saved { Text("Đã lưu").foregroundColor(Lumi.mint) } } }.navigationTitle("Lịch ôn linh hoạt").onAppear { text = store.data.preferences.reviewDays.map(String.init).joined(separator: ",") } }
}
struct GoalsView: View {
    @EnvironmentObject var store: AppStore
    @State private var add = false; @State private var goal: ExamGoal?
    var body: some View { List {
        Section { Button("Thêm mục tiêu / ngày thi") { add = true }; if store.data.goals.isEmpty { Text("Chưa đặt mục tiêu. Có thể bổ sung sau; không có ngày thi mặc định.").font(.caption).foregroundColor(.secondary) } }
        ForEach(store.data.goals) { item in Button { goal = item } label: { VStack(alignment: .leading, spacing: 6) { Text("\(item.exam.rawValue) · \(item.subject?.name ?? "Tổng điểm")").font(.headline); Text("Mục tiêu \(item.target, specifier: "%.1f") · hiện tại \(item.baseline.map { String(format: "%.1f", $0) } ?? "Chưa biết")"); if let date = item.date { Text("\(date.formatted(date: .abbreviated, time: .omitted)) · \(item.dateConfirmed ? "Đã xác nhận" : "Dự kiến")").font(.caption).foregroundColor(.secondary) } } } }
    }.navigationTitle("Mục tiêu & mốc thi").navigationBarTitleDisplayMode(.inline).sheet(isPresented: $add) { GoalEditor() }.sheet(item: $goal) { GoalEditor(existing: $0) } }
}
struct GoalEditor: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State private var goal: ExamGoal; @State private var dateEnabled: Bool; @State private var baselineKnown: Bool
    @State private var baselineText = ""; @State private var targetText = ""; @State private var deleting = false
    let existing: Bool
    init(existing: ExamGoal? = nil) { self.existing = existing != nil; _goal = State(initialValue: existing ?? .init(subject: .math, exam: .thpt, target: 8)); _dateEnabled = State(initialValue: existing?.date != nil); _baselineKnown = State(initialValue: existing?.baseline != nil) }
    var body: some View { NavigationView { Form {
        Picker("Kỳ thi", selection: $goal.exam) { ForEach(Exam.allCases) { Text($0.rawValue).tag($0) } }
        Picker("Môn / tổng", selection: $goal.subject) { Text("Tổng điểm HSA").tag(Optional<Subject>.none); ForEach(Subject.allCases) { Text($0.name).tag(Optional($0)) } }
        TextField("Điểm mục tiêu", text: $targetText).keyboardType(.decimalPad)
        Toggle("Tôi biết điểm hiện tại", isOn: $baselineKnown); if baselineKnown { TextField("Điểm hiện tại", text: $baselineText).keyboardType(.decimalPad) } else { Text("Chưa biết · không xem là yếu").font(.caption).foregroundColor(.secondary) }
        Toggle("Thêm ngày thi", isOn: $dateEnabled)
        if dateEnabled { DatePicker("Ngày bạn nhập", selection: Binding(get: { goal.date ?? Date() }, set: { goal.date = $0 }), displayedComponents: .date); Toggle("Tôi đã xác nhận ngày thi chính thức", isOn: $goal.dateConfirmed); if !goal.dateConfirmed { Text("Lưu là dự kiến").font(.caption).foregroundColor(.secondary) } }
        if existing { Button("Xóa mục tiêu", role: .destructive) { deleting = true } }
    }.navigationTitle("Mục tiêu của bạn").navigationBarTitleDisplayMode(.inline).onAppear { targetText = String(format: "%.1f", goal.target); baselineText = goal.baseline.map { String(format: "%.1f", $0) } ?? "" }
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Lưu") {
            let maxScore = goal.exam == .hsa && goal.subject == nil ? 150.0 : 10.0
            guard let target = Double(targetText.replacingOccurrences(of: ",", with: ".")), target >= 0, target <= maxScore else { store.error = "Kiểm tra thang điểm mục tiêu (tối đa \(Int(maxScore)))."; return }
            goal.target = target
            if baselineKnown { guard let baseline = Double(baselineText.replacingOccurrences(of: ",", with: ".")), baseline >= 0, baseline <= maxScore else { store.error = "Kiểm tra điểm hiện tại."; return }; goal.baseline = baseline } else { goal.baseline = nil }
            if !dateEnabled { goal.date = nil; goal.dateConfirmed = false } else if goal.date == nil { goal.date = Date() }
            store.change { state in if let i = state.goals.firstIndex(where: { $0.id == goal.id }) { state.goals[i] = goal } else { state.goals.append(goal) } }; dismiss()
        } } }
        .confirmationDialog("Xóa mục tiêu này?", isPresented: $deleting) { Button("Xóa", role: .destructive) { store.change { $0.goals.removeAll { $0.id == goal.id } }; dismiss() } }
    }.navigationViewStyle(.stack) }
}
struct ExamFormatsView: View {
    @EnvironmentObject var store: AppStore
    @State private var adding = false
    var body: some View { List {
        Section { Text("Năm thi đã chọn: \(store.data.preferences.examYear)"); Text("Toán–Lý–Hóa không bao phủ toàn bộ HSA. Lập thêm việc cho Văn–Ngôn ngữ và nhánh đã chọn. Dạng đề phải có năm, nguồn và phiên bản.").font(.caption).foregroundColor(.secondary) }
        ForEach(store.data.formats) { format in Section("\(format.id) · năm \(format.year)") { ForEach(format.parts, id: \.name) { part in Text("\(part.name): \(part.questions) câu · \(part.minutes) phút") }; Text("Thang điểm \(format.maxScore, specifier: "%.0f")"); Text(format.note).font(.caption); if let url = URL(string: format.source), ["https", "http"].contains(url.scheme) { Link("Mở nguồn để kiểm tra", destination: url) }; Text("Kiểm tra nguồn: \(format.verifiedAt)").font(.caption).foregroundColor(.secondary); if format.year == store.data.preferences.examYear { Button("Tôi xác nhận dùng phiên bản này") { store.change { $0.preferences.hsaFormatConfirmed = true; $0.preferences.hsaFormatID = format.id } } } } }
        Section { if !store.data.formats.contains(where: { $0.year == store.data.preferences.examYear }) { Text("Chưa có dạng thức đã xác nhận cho năm này. Không áp dụng tự động bản 2026.").foregroundColor(.orange) }; Button("Thêm dạng đề đã đối chiếu nguồn") { adding = true } }
    }.navigationTitle("HSA · nguồn & phiên bản").navigationBarTitleDisplayMode(.inline).sheet(isPresented: $adding) { ExamFormatEditor() } }
}
struct ExamFormatEditor: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State private var version = ""; @State private var source = ""; @State private var year = 2027; @State private var maxScore = 150
    @State private var names = ["", "", ""]; @State private var counts = [0, 0, 0]; @State private var minutes = [0, 0, 0]
    var body: some View { NavigationView { Form {
        TextField("Mã phiên bản riêng", text: $version); Stepper("Năm \(year)", value: $year, in: 2026...2040); TextField("Link tài liệu chính thức bạn đã kiểm tra", text: $source).textInputAutocapitalization(.never); Stepper("Thang điểm \(maxScore)", value: $maxScore, in: 1...1000)
        ForEach(0..<3, id: \.self) { i in Section("Phần \(i + 1)") { TextField("Tên phần", text: $names[i]); Stepper("\(counts[i]) câu", value: $counts[i], in: 0...200); Stepper("\(minutes[i]) phút", value: $minutes[i], in: 0...240) } }
    }.navigationTitle("Dạng đề tự khai").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Lưu") {
        guard let url = URL(string: source), url.scheme == "https", !store.data.formats.contains(where: { $0.id == version }) else { store.error = "Nguồn cần là URL HTTPS và mã phiên bản phải khác bản đã lưu."; return }
        let parts = (0..<3).map { ExamPart(names[$0], counts[$0], minutes[$0]) }
        let format = ExamFormatVersion(id: version, year: year, source: source, verifiedAt: Date().formatted(.iso8601.year().month().day().dateSeparator(.dash)), maxScore: Double(maxScore), parts: parts, note: "Do bạn nhập và đối chiếu nguồn; chưa được LUMI xác minh độc lập.")
        store.change { $0.formats.append(format) }; dismiss()
    }.disabled(version.isEmpty || names.contains(where: \.isEmpty) || counts.contains(0) || minutes.contains(0)) } } }.navigationViewStyle(.stack) }
}
