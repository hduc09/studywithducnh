import SwiftUI

struct TaskEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State var task: StudyTask
    @State private var hasDeadline: Bool
    init(task: StudyTask? = nil) {
        _task = State(initialValue: task ?? StudyTask(title: "", subject: .math))
        _hasDeadline = State(initialValue: task?.deadline != nil)
    }
    var body: some View {
        NavigationView {
            Form {
                Section("Bạn sẽ học gì?") {
                    TextField("Tiêu đề công việc", text: $task.title).accessibilityIdentifier("task.title")
                    Picker("Môn học", selection: $task.subject) { ForEach(Subject.allCases) { Text($0.name).tag($0) } }
                    TextField("Chủ đề", text: $task.topic)
                    Picker("Hoạt động", selection: $task.activity) { ForEach(Activity.allCases) { Text($0.rawValue).tag($0) } }
                }
                Section("Mục tiêu kỳ thi · không nhân đôi giờ học") {
                    ForEach(Exam.allCases) { exam in Toggle(exam.rawValue, isOn: Binding(get: { task.exams.contains(exam) }, set: { on in if on { task.exams.append(exam) } else { task.exams.removeAll { $0 == exam } } })) }
                }
                Section("Thời lượng và hạn") {
                    Stepper("Dự kiến \(task.estimatedMinutes) phút", value: $task.estimatedMinutes, in: 5...600, step: 5)
                    Picker("Ưu tiên", selection: $task.priority) { Text("Nhẹ").tag(1); Text("Bình thường").tag(2); Text("Quan trọng").tag(3) }
                    Toggle("Đặt hạn", isOn: $hasDeadline)
                    if hasDeadline { DatePicker("Hạn hoàn thành", selection: Binding(get: { task.deadline ?? Date().addingTimeInterval(86400) }, set: { task.deadline = $0 })) }
                    Picker("Trạng thái", selection: $task.status) { ForEach(TaskStatus.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                }
                Section("Nguồn học liệu") { Picker("Tài liệu", selection: $task.resourceID) { Text("Không liên kết").tag(Optional<UUID>.none); ForEach(store.data.resources) { Text($0.title).tag(Optional($0.id)) } } }
            }.navigationTitle("Công việc").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Lưu") {
                        task.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !hasDeadline { task.deadline = nil } else if task.deadline == nil { task.deadline = Date().addingTimeInterval(86400) }
                        if task.status == .completed && task.completedAt == nil { task.completedAt = Date() }
                        if task.status != .completed { task.completedAt = nil }
                        task.history.append(.init("Lưu công việc")); store.saveTask(task); dismiss()
                    }.disabled(task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).accessibilityIdentifier("task.save") }
                }
        }.navigationViewStyle(.stack)
    }
}
struct TaskDetail: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var original: StudyTask
    @State private var editing = false
    @State private var scheduling = false
    @State private var deleting = false
    @State private var resource: ExternalResource?
    var task: StudyTask { store.data.tasks.first { $0.id == original.id } ?? original }
    var body: some View {
        NavigationView {
            List {
                Section { SubjectTag(subject: task.subject); Text(task.title).font(.title2.bold()); Text(task.topic); Text("\(task.activity.rawValue) · \(task.estimatedMinutes) phút"); Text(task.exams.map(\.rawValue).joined(separator: " + ")).foregroundColor(.secondary); Text(task.status.rawValue) }
                Section {
                    Button("Bắt đầu học") { store.start(task, minutes: min(task.estimatedMinutes, store.data.preferences.sessionMinutes)) }.disabled(task.status == .completed || task.status == .cancelled)
                    Button("Chọn giờ / nhắc học") { scheduling = true }
                    if task.status != .completed { Button("Xác nhận hoàn thành") { store.complete(task.id) } }
                    if let item = store.data.resources.first(where: { $0.id == task.resourceID }) { Button("Mở học liệu: \(item.title)") { resource = item } }
                    Button("Sửa công việc") { editing = true }
                }
                Section("Lịch sử điều chỉnh") { if task.history.isEmpty { Text("Chưa có thay đổi.") }; ForEach(Array(task.history.reversed().enumerated()), id: \.offset) { _, item in VStack(alignment: .leading) { Text(item.note); Text(item.date, style: .date).font(.caption).foregroundColor(.secondary) } } }
                Section { Button("Xóa công việc", role: .destructive) { deleting = true }; Text("Lịch sử học đã ghi vẫn được giữ lại.").font(.caption).foregroundColor(.secondary) }
            }.navigationTitle("Chi tiết việc").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } } }
                .sheet(isPresented: $editing) { TaskEditor(task: task) }
                .sheet(isPresented: $scheduling) { ScheduleEditor(day: store.now.wall) }
                .sheet(item: $resource) { ResourceDetail(resource: $0) }
                .confirmationDialog("Xóa công việc và lịch nhắc tương ứng?", isPresented: $deleting) { Button("Xóa", role: .destructive) { store.deleteTask(task); if store.active?.taskID != task.id { dismiss() } } }
        }.navigationViewStyle(.stack)
    }
}
