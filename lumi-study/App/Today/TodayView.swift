import SwiftUI

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    @State private var adding = false
    @State private var proposal: PlanProposal?
    var body: some View {
        Screen(title: "Hôm nay,\ntừng chút một.", eyebrow: store.now.wall.formatted(.dateTime.weekday(.wide).day().month().locale(Locale(identifier: "vi_VN")))) {
            if let goal = store.data.goals.filter({ $0.date != nil }).sorted(by: { $0.date! < $1.date! }).first, let date = goal.date {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "flag").foregroundColor(Lumi.mint)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(goal.exam.rawValue) · \(date.formatted(date: .abbreviated, time: .omitted))").font(.subheadline.weight(.semibold))
                        Text(goal.dateConfirmed ? "Ngày thi bạn đã xác nhận" : "Ngày dự kiến · chưa xác nhận").font(.caption).foregroundColor(Lumi.secondary)
                    }
                    Spacer()
                    Text("\(max(0, store.calendar.dateComponents([.day], from: store.calendar.startOfDay(for: store.now.wall), to: store.calendar.startOfDay(for: date)).day ?? 0)) ngày").font(.subheadline.monospacedDigit())
                }.lumiCard()
            }
            if let task = store.nextTask {
                VStack(alignment: .leading, spacing: 18) {
                    HStack { Text("VIỆC TIẾP THEO").font(.caption.weight(.semibold)).tracking(1.5).foregroundColor(Lumi.secondary); Spacer(); Image(systemName: "arrow.up.right").foregroundColor(Lumi.mint) }
                    SubjectTag(subject: task.subject)
                    Text(task.title).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    Text("\(task.estimatedMinutes) phút · \(task.activity.rawValue)").font(.subheadline).foregroundColor(Lumi.secondary)
                    if !task.topic.isEmpty { Text(task.topic).font(.subheadline) }
                    PrimaryButton(title: store.active == nil ? "Bắt đầu học" : "Tiếp tục phiên đang học", icon: "play.fill") {
                        if store.active != nil { store.selectedTab = 2 } else { store.start(task, minutes: min(task.estimatedMinutes, store.data.preferences.sessionMinutes)) }
                    }.accessibilityIdentifier("today.start")
                }.lumiCard()
            } else {
                EmptyCard(icon: "sun.max", title: "Một ngày mới, một việc vừa sức", message: "Thêm việc bạn muốn học. LUMI sẽ giúp bạn chọn giờ và ghi lại tiến bộ thật.")
                PrimaryButton(title: "Thêm việc đầu tiên", icon: "plus") { adding = true }.accessibilityIdentifier("today.addFirst")
            }
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ĐÃ HỌC").font(.caption.weight(.medium)).foregroundColor(Lumi.secondary)
                    Text("\(store.todayMinutes)").font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit() + Text(" phút").font(.caption)
                    Text("Kế hoạch \(store.todayBlocks.filter { !$0.fixed }.reduce(0) { $0 + $1.minutes }) phút").font(.caption).foregroundColor(Lumi.secondary)
                }.lumiCard()
                VStack(alignment: .leading, spacing: 8) {
                    Text("ĐÃ HOÀN THÀNH").font(.caption.weight(.medium)).foregroundColor(Lumi.secondary)
                    Text("\(store.data.tasks.filter { $0.completedAt.map { store.calendar.isDate($0, inSameDayAs: store.now.wall) } ?? false }.count)").font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit() + Text(" việc").font(.caption)
                    Text("Theo xác nhận của bạn").font(.caption).foregroundColor(Lumi.secondary)
                }.lumiCard()
            }
            HStack { QuietButton(title: "Thêm việc", icon: "plus") { adding = true }; Spacer(); QuietButton(title: "Sắp lại hôm nay", icon: "slider.horizontal.3") { proposal = Planner.propose(data: store.data, day: store.now.wall, now: store.now.wall) } }
            Button { proposal = Planner.propose(data: store.data, day: store.now.wall, now: store.now.wall, budget: 45) } label: { HStack { Image(systemName: "leaf"); Text("Hôm nay chỉ còn 45 phút"); Spacer(); Image(systemName: "chevron.right") }.font(.subheadline).foregroundColor(Lumi.mint).padding(.vertical, 12) }
            SectionHeading(title: "Nhịp học hôm nay", subtitle: "\(store.data.preferences.timeZoneID) · chạm để xem việc")
            if store.todayBlocks.isEmpty { EmptyCard(icon: "calendar", title: "Lịch còn trống", message: "Chọn giờ trong Kế hoạch hoặc xem trước gợi ý. Lịch tự động luôn dành khoảng nghỉ và dự phòng.") }
            else { VStack(spacing: 0) { ForEach(store.todayBlocks) { block in TimelineRow(block: block) } }.lumiCard() }
            let due = store.data.reviews.filter { $0.due <= store.now.wall }
            if !due.isEmpty {
                Button { store.selectedTab = 4 } label: {
                    HStack(spacing: 14) { Image(systemName: "arrow.triangle.2.circlepath").font(.title2); VStack(alignment: .leading, spacing: 5) { Text("\(due.count) bài đến lúc ôn lại").font(.headline); Text("Một lượt nhớ lại trước khi học mới.").font(.caption) }; Spacer(); Image(systemName: "chevron.right") }.foregroundColor(Lumi.text).lumiCard()
                }.buttonStyle(.plain)
            }
            let unfinished = store.data.tasks.filter { $0.status == .inProgress }
            if !unfinished.isEmpty { SectionHeading(title: "Đang dang dở"); ForEach(unfinished) { TaskCard(task: $0) } }
            if store.data.preferences.showMotivation { Text("“Cố gắng để không phải hối hận.”").font(.subheadline.italic()).foregroundColor(Lumi.secondary).padding(.vertical, 8).frame(maxWidth: .infinity) }
        }
        .sheet(isPresented: $adding) { TaskEditor() }
        .sheet(item: $proposal) { PlanPreview(proposal: $0) }
    }
}
extension PlanProposal: Identifiable { public var id: Date { day } }
struct TimelineRow: View {
    @EnvironmentObject var store: AppStore
    var block: ScheduleBlock
    var task: StudyTask? { store.data.tasks.first { $0.id == block.taskID } }
    var body: some View {
        Button { if let task = task { store.selectedTask = task } else { store.selectedTab = 1 } } label: {
            HStack(alignment: .top, spacing: 14) {
                Text(timeText(block.start, zone: store.data.preferences.timeZoneID)).font(.caption.monospacedDigit()).foregroundColor(Lumi.secondary).frame(width: 44, alignment: .leading)
                RoundedRectangle(cornerRadius: 3).fill(task.map { Color(hex: $0.subject.hex) } ?? Lumi.secondary).frame(width: 3, height: 40)
                VStack(alignment: .leading, spacing: 5) {
                    Text(block.title).font(.subheadline.weight(.semibold)).strikethrough(task?.status == .completed).foregroundColor(Lumi.text)
                    Text("\(block.minutes) phút" + (block.fixed ? " · Bận cố định" : "") + (block.locked ? " · Đã khóa" : "")).font(.caption).foregroundColor(Lumi.secondary)
                }
                Spacer(minLength: 0)
                if task?.status == .completed { Image(systemName: "checkmark.circle.fill").foregroundColor(Lumi.mint) }
            }.padding(.vertical, 12).frame(minHeight: 56)
        }.buttonStyle(.plain)
    }
}
struct TaskCard: View {
    @EnvironmentObject var store: AppStore
    var task: StudyTask
    var body: some View {
        Button { store.selectedTask = task } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: task.subject.symbol).font(.title3).foregroundColor(Color(hex: task.subject.hex)).frame(width: 40, height: 44).background(Color(hex: task.subject.hex).opacity(0.1)).cornerRadius(12)
                VStack(alignment: .leading, spacing: 6) {
                    Text(task.title).font(.headline).foregroundColor(Lumi.text)
                    Text("\(task.subject.name) · \(task.estimatedMinutes) phút · \(task.status.rawValue)").font(.caption).foregroundColor(Lumi.secondary)
                    if task.exams.contains(.hsa) { Text(task.exams.map(\.rawValue).joined(separator: " + ")).font(.caption2.weight(.semibold)).foregroundColor(Color(hex: "B79BFF")) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundColor(Lumi.secondary)
            }.lumiCard()
        }.buttonStyle(.plain).onDrag { NSItemProvider(object: task.id.uuidString as NSString) }
    }
}
