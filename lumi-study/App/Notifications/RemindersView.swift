import SwiftUI

struct RemindersView: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State private var status = "Đang kiểm tra…"; @State private var add = false; @State private var selected: Reminder?
    var body: some View { NavigationView { List {
        Section("Quyền thông báo") {
            Text(status)
            Toggle("Bật nhắc học", isOn: Binding(get: { store.data.preferences.notificationsEnabled }, set: { on in
                if on { Task { let allowed = await NotificationService.shared.request(); store.change { $0.preferences.notificationsEnabled = allowed }; status = await NotificationService.shared.status(); if !allowed { store.error = "iOS chưa cho phép thông báo. Bạn có thể bật trong Cài đặt hệ thống." } } }
                else { store.change { $0.preferences.notificationsEnabled = false } }
            }))
            Button("Mở cài đặt thông báo iOS") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
            Button("Thử thông báo sau 5 giây") { Task { do { try await NotificationService.shared.test(sound: store.data.preferences.sound); store.error = "Đã đặt thông báo thử sau 5 giây. Kiểm tra quyền, chế độ im lặng và Focus của iOS nếu không nghe tiếng." } catch { store.error = "Chưa đặt được thông báo thử." } } }.disabled(!store.data.preferences.notificationsEnabled)
        }
        Section("Âm thanh và riêng tư") {
            NavigationLink("Chọn chuông · \(SoundFiles.title(store.data.preferences.sound))") { SoundPickerView(selection: Binding(get: { store.data.preferences.sound }, set: { value in store.change { $0.preferences.sound = value } })) }
            Toggle("Ẩn tên bài và tiến độ trên màn hình khóa", isOn: Binding(get: { store.data.preferences.hideNotificationDetails }, set: { value in store.change { $0.preferences.hideNotificationDetails = value } }))
            Toggle("Giữ giờ yên lặng", isOn: Binding(get: { store.data.preferences.quietEnabled }, set: { value in store.change { $0.preferences.quietEnabled = value } }))
            Stepper("Từ \(store.data.preferences.quietStart):00", value: Binding(get: { store.data.preferences.quietStart }, set: { value in store.change { $0.preferences.quietStart = value } }), in: 0...23)
            Stepper("Đến \(store.data.preferences.quietEnd):00", value: Binding(get: { store.data.preferences.quietEnd }, set: { value in store.change { $0.preferences.quietEnd = value } }), in: 0...23)
            Text("Nhắc lịch trong giờ yên lặng sẽ được bỏ qua; chuông hết phiên chuyển sang không âm thanh. Thông báo tuân theo im lặng và Focus của iOS, không reo liên tục như ứng dụng Đồng hồ.").font(.caption).foregroundColor(.secondary)
        }
        Section("Lịch nhắc của bạn") {
            Button("Thêm báo thức / nhắc học") { add = true }
            if store.data.reminders.isEmpty { Text("Chưa đặt nhắc riêng. Các phiên trong Kế hoạch sẽ tự có nhắc bắt đầu khi bật thông báo.").font(.caption).foregroundColor(.secondary) }
            ForEach(store.data.reminders) { reminder in Button { selected = reminder } label: { VStack(alignment: .leading, spacing: 5) { Text(reminder.title); Text("\(timeText(reminder.date, zone: store.data.preferences.timeZoneID)) · \(reminder.weekdays.isEmpty ? "Một lần" : "Lặp hàng tuần") · \(reminder.enabled ? "Bật" : "Tắt")").font(.caption).foregroundColor(.secondary) } } }
        }
    }.navigationTitle("Báo thức & Nhắc học").navigationBarTitleDisplayMode(.inline).task { status = await NotificationService.shared.status() }
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } } }
        .sheet(isPresented: $add) { ReminderEditor() }.sheet(item: $selected) { ReminderEditor(existing: $0) }
    }.navigationViewStyle(.stack) }
}
struct ReminderEditor: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State var reminder: Reminder; @State private var deleting = false
    var existing: Bool
    init(existing: Reminder? = nil) { self.existing = existing != nil; _reminder = State(initialValue: existing ?? .init(title: "", date: Date().addingTimeInterval(3600))) }
    var body: some View { NavigationView { Form {
        TextField("Tên lời nhắc", text: $reminder.title); Toggle("Bật", isOn: $reminder.enabled)
        Picker("Loại", selection: $reminder.kind) { ForEach(["Học tập", "Ôn tập", "Tổng kết tuần"], id: \.self) { Text($0).tag($0) } }
        Picker("Công việc liên quan", selection: $reminder.taskID) { Text("Không liên kết").tag(Optional<UUID>.none); ForEach(store.data.tasks) { Text($0.title).tag(Optional($0.id)) } }
        DatePicker("Thời điểm", selection: $reminder.date); Stepper("Nhắc trước \(reminder.leadMinutes) phút", value: $reminder.leadMinutes, in: 0...60, step: 5)
        Section("Lặp · bỏ trống để hẹn một lần") { WeekdayPicker(weekdays: $reminder.weekdays) }
        NavigationLink("Chuông · \(SoundFiles.title(reminder.sound))") { SoundPickerView(selection: $reminder.sound) }
        if existing { Button("Xóa lời nhắc", role: .destructive) { deleting = true } }
    }.navigationTitle("Lời nhắc").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Lưu") { store.change { state in if let i = state.reminders.firstIndex(where: { $0.id == reminder.id }) { state.reminders[i] = reminder } else { state.reminders.append(reminder) } }; dismiss() }.disabled(reminder.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) } }
        .confirmationDialog("Xóa lời nhắc và thông báo đã đặt?", isPresented: $deleting) { Button("Xóa", role: .destructive) { store.change { $0.reminders.removeAll { $0.id == reminder.id } }; dismiss() } }
    }.navigationViewStyle(.stack) }
}
struct SnoozeOptionsView: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    var context: SnoozeContext
    var body: some View { NavigationView { List {
        Section { Text(context.title).font(.headline); Text("Chọn khoảng hoãn. Cùng một lời nhắc được thay thế, không tạo bản sao liên tiếp.").font(.caption).foregroundColor(.secondary) }
        ForEach([5, 10, 15], id: \.self) { minutes in Button("Hoãn \(minutes) phút") { Task { await NotificationService.shared.snooze(context, minutes: minutes, preferences: store.data.preferences); dismiss() } }.frame(minHeight: 44) }
    }.navigationTitle("Hoãn lời nhắc").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } } } }.navigationViewStyle(.stack) }
}
