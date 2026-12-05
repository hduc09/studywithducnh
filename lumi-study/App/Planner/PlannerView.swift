import SwiftUI
import UniformTypeIdentifiers

struct PlannerView: View {
    @EnvironmentObject var store: AppStore
    @State private var day = Date()
    @State private var week = false
    @State private var addTask = false
    @State private var addingBlock = false
    @State private var editingBlock: ScheduleBlock?
    @State private var proposal: PlanProposal?
    @State private var reminders = false
    var body: some View {
        Screen(title: "Kế hoạch", eyebrow: "Vừa sức · có khoảng nghỉ") {
            HStack { DatePicker("Ngày", selection: $day, displayedComponents: .date).labelsHidden(); Spacer(); Toggle("Tuần", isOn: $week).toggleStyle(.switch).fixedSize() }
            HStack { QuietButton(title: "Thêm việc", icon: "plus") { addTask = true }; Spacer(); QuietButton(title: "Chọn giờ", icon: "calendar.badge.plus") { addingBlock = true } }
            PrimaryButton(title: "Xem trước gợi ý lịch", icon: "wand.and.stars") { proposal = Planner.propose(data: store.data, day: day, now: store.now.wall) }
            if store.canUndo { QuietButton(title: "Hoàn tác lần sắp lịch vừa rồi", icon: "arrow.uturn.backward") { store.undoPlan() } }
            if week {
                ForEach(0..<7, id: \.self) { offset in
                    let date = store.calendar.date(byAdding: .day, value: offset, to: store.calendar.dateInterval(of: .weekOfYear, for: day)!.start)!
                    VStack(alignment: .leading, spacing: 8) {
                        Text(date.formatted(.dateTime.weekday(.wide).day().month().locale(Locale(identifier: "vi_VN")))).font(.headline)
                        let blocks = Planner.blocks(on: date, data: store.data)
                        if blocks.isEmpty { Text("Còn trống · thả việc vào đây để chọn giờ").font(.caption).foregroundColor(Lumi.secondary).padding(.vertical, 16) }
                        ForEach(blocks) { block in Button { editingBlock = store.data.blocks.first { $0.id == block.id } } label: { TimelineRow(block: block).allowsHitTesting(false) }.buttonStyle(.plain) }
                    }.lumiCard().onDrop(of: [UTType.text], isTargeted: nil) { providers in acceptDrop(providers, date: date) }
                }
            } else {
                SectionHeading(title: "Lịch trong ngày", subtitle: "Kéo việc chưa xếp vào lịch hoặc chọn giờ bằng biểu mẫu.")
                let blocks = Planner.blocks(on: day, data: store.data)
                VStack(spacing: 0) {
                    if blocks.isEmpty { Text("Thả việc vào đây để chọn giờ học").font(.subheadline).foregroundColor(Lumi.secondary).frame(maxWidth: .infinity).padding(.vertical, 32) }
                    ForEach(blocks) { block in
                        Button { editingBlock = store.data.blocks.first { $0.id == block.id } } label: { TimelineRow(block: block).allowsHitTesting(false) }.buttonStyle(.plain)
                    }
                }.lumiCard().onDrop(of: [UTType.text], isTargeted: nil) { providers in acceptDrop(providers, date: day) }
            }
            let unscheduled = store.data.tasks.filter { task in (task.status == .todo || task.status == .inProgress) && !store.data.blocks.contains { $0.taskID == task.id && $0.end > store.now.wall } }
            SectionHeading(title: "Chưa xếp lịch", subtitle: "Việc chưa làm vẫn ở đây; không tự dồn sang ngày mai.")
            if unscheduled.isEmpty { EmptyCard(icon: "tray", title: "Không có việc chờ xếp", message: "Thêm việc mới khi bạn đã sẵn sàng. Lịch cố định và phiên khóa luôn được giữ lại.") }
            ForEach(unscheduled) { TaskCard(task: $0) }
            QuietButton(title: "Báo thức & Nhắc học", icon: "bell.badge") { reminders = true }
        }
        .sheet(isPresented: $addTask) { TaskEditor() }
        .sheet(isPresented: $addingBlock) { ScheduleEditor(day: day) }
        .sheet(item: $editingBlock) { ScheduleEditor(existing: $0, day: day) }
        .sheet(item: $proposal) { PlanPreview(proposal: $0) }
        .sheet(isPresented: $reminders) { RemindersView() }
    }
    private func acceptDrop(_ providers: [NSItemProvider], date: Date) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let text = object as? String, let id = UUID(uuidString: text) else { return }
            DispatchQueue.main.async {
                guard let task = store.data.tasks.first(where: { $0.id == id }) else { return }
                let start = max(store.calendar.date(bySettingHour: store.data.preferences.dayStartHour, minute: 0, second: 0, of: date)!, store.now.wall.addingTimeInterval(60))
                editingBlock = .init(taskID: task.id, title: task.title, start: start, end: start.addingTimeInterval(Double(min(task.estimatedMinutes, store.data.preferences.sessionMinutes) * 60)))
            }
        }; return true
    }
}
struct PlanPreview: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var proposal: PlanProposal
    var body: some View {
        NavigationView {
            List {
                Section { Text("Kiểm tra trước khi áp dụng. Lịch cố định, phiên đã khóa và thời gian đã qua được giữ lại. Có thể Hoàn tác sau khi áp dụng.") }
                Section("Các phiên được đề xuất") {
                    ForEach(proposal.after.filter { !proposal.before.contains($0) }) { block in
                        VStack(alignment: .leading, spacing: 6) { Text(block.title).font(.headline); Text("\(timeText(block.start, zone: store.data.preferences.timeZoneID)) · \(block.minutes) phút").font(.subheadline); Text(block.reason).font(.caption).foregroundColor(.secondary) }
                    }
                    if proposal.after == proposal.before { Text("Không có thay đổi phù hợp trong khoảng thời gian còn lại.") }
                }
                if !proposal.unplaced.isEmpty { Section("Chưa xếp được · giữ trong danh sách") { ForEach(proposal.unplaced, id: \.self) { Text($0) } } }
            }.navigationTitle("Xem trước lịch").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Áp dụng") { store.apply(proposal); dismiss() } } }
        }.navigationViewStyle(.stack)
    }
}
struct WeekdayPicker: View {
    @Binding var weekdays: [Int]
    let labels = [(2, "T2"), (3, "T3"), (4, "T4"), (5, "T5"), (6, "T6"), (7, "T7"), (1, "CN")]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 8) {
            ForEach(labels, id: \.0) { day in
                Button { if weekdays.contains(day.0) { weekdays.removeAll { $0 == day.0 } } else { weekdays.append(day.0) } } label: { Text(day.1).font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44).background(weekdays.contains(day.0) ? Lumi.mint.opacity(0.2) : Lumi.secondary.opacity(0.08)).cornerRadius(10) }.buttonStyle(.plain).accessibilityLabel(day.1 + (weekdays.contains(day.0) ? ", đã chọn" : ""))
            }
        }
    }
}
struct ScheduleEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State var block: ScheduleBlock
    @State private var confirmDelete = false
    var existing: Bool
    init(existing: ScheduleBlock? = nil, day: Date) {
        self.existing = existing != nil
        let c = Calendar.current
        let start = c.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
        _block = State(initialValue: existing ?? .init(title: "", start: start, end: start.addingTimeInterval(25 * 60)))
    }
    var body: some View {
        NavigationView {
            Form {
                Section("Nội dung") {
                    Toggle("Lịch trường / học thêm / không rảnh", isOn: $block.fixed)
                    if block.fixed { TextField("Tên khoảng bận", text: $block.title) }
                    else { Picker("Công việc", selection: $block.taskID) { Text("Chọn việc").tag(Optional<UUID>.none); ForEach(store.data.tasks.filter { $0.status != .cancelled && $0.status != .completed }) { Text($0.title).tag(Optional($0.id)) } } }
                }
                Section("Thời gian") { DatePicker("Bắt đầu", selection: $block.start); DatePicker("Kết thúc", selection: $block.end); Toggle("Khóa phiên, giữ khi sắp lại", isOn: $block.locked) }
                Section("Lặp theo ngày · bỏ trống để hẹn một lần") { WeekdayPicker(weekdays: $block.weekdays) }
                if existing { Section { Button("Xóa lịch", role: .destructive) { confirmDelete = true } } }
            }.navigationTitle(existing ? "Điều chỉnh lịch" : "Chọn giờ học").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Lưu") { if !block.fixed, let task = store.data.tasks.first(where: { $0.id == block.taskID }) { block.title = task.title }; if store.saveBlock(block) { dismiss() } }.disabled(block.fixed ? block.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : block.taskID == nil) }
                }
                .confirmationDialog("Xóa lịch này? Thông báo tương ứng sẽ được hủy.", isPresented: $confirmDelete) { Button("Xóa lịch", role: .destructive) { store.change { $0.blocks.removeAll { $0.id == block.id } }; dismiss() } }
        }.navigationViewStyle(.stack)
    }
}
