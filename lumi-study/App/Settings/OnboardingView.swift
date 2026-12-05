import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @State private var step = 0
    var body: some View { NavigationView { ScrollView { VStack(alignment: .leading, spacing: 28) {
        HStack { HStack { Image(systemName: "sparkle"); Text("LUMI").tracking(3).font(.headline) }.foregroundColor(Lumi.mint); Spacer(); Button("Bỏ qua") { finish() }.font(.subheadline).frame(minHeight: 44) }
        Text(step == 0 ? "Một nhịp học\ncủa riêng bạn." : step == 1 ? "Đặt hướng đi,\nkhông đặt áp lực." : "Dành chỗ cho\ncuộc sống thật.").font(.largeTitle.weight(.bold)).fixedSize(horizontal: false, vertical: true)
        Text(step == 0 ? "Học một việc, hiểu một chút, ghi lại điều đã tiến bộ. Không cần tài khoản và dùng được khi mất mạng." : step == 1 ? "Điểm chưa biết sẽ được giữ là chưa biết. Ngày thi chỉ được coi là chính thức khi bạn xác nhận." : "Thêm lịch trường, học thêm và khoảng nghỉ muốn giữ. Bạn luôn có thể điều chỉnh sau.").font(.body).foregroundColor(Lumi.secondary)
        if step == 0 {
            VStack(alignment: .leading, spacing: 18) { TextField("Năm học", text: Binding(get: { store.data.preferences.schoolYear }, set: { value in store.change { $0.preferences.schoolYear = value } })); Stepper("Năm thi \(store.data.preferences.examYear)", value: Binding(get: { store.data.preferences.examYear }, set: { value in store.change { $0.preferences.examYear = value } }), in: 2026...2040); Text("Múi giờ gợi ý: Asia/Ho_Chi_Minh. Có thể đổi trong Cài đặt.").font(.caption).foregroundColor(Lumi.secondary); Toggle("Cố gắng để không phải hối hận", isOn: Binding(get: { store.data.preferences.showMotivation }, set: { value in store.change { $0.preferences.showMotivation = value } })) }.lumiCard()
        } else if step == 1 {
            NavigationLink { GoalsView() } label: { Label("Nhập mục tiêu, điểm hiện tại & ngày thi", systemImage: "flag").frame(minHeight: 48) }
            Picker("Nhánh HSA", selection: Binding(get: { store.data.preferences.hsaBranch }, set: { value in store.change { $0.preferences.hsaBranch = value } })) { ForEach(["Chưa quyết định", "Khoa học", "Tiếng Anh"], id: \.self) { Text($0).tag($0) } }
            NavigationLink("Kiểm tra cấu trúc HSA theo năm") { ExamFormatsView() }
        } else {
            NavigationLink { AvailabilitySettings() } label: { Label("Thiết lập khung tự học & khoảng bận", systemImage: "calendar").frame(minHeight: 48) }
            Stepper("Phiên ưa thích \(store.data.preferences.sessionMinutes) phút", value: Binding(get: { store.data.preferences.sessionMinutes }, set: { value in store.change { $0.preferences.sessionMinutes = value } }), in: 5...120, step: 5)
            Text("Chỉ xin quyền thông báo khi bạn bật nhắc học. Kết nối Anh Quang là tùy chọn, lịch và timer luôn hoạt động độc lập.").font(.caption).foregroundColor(Lumi.secondary)
        }
        HStack(spacing: 8) { ForEach(0..<3, id: \.self) { index in Capsule().fill(index == step ? Lumi.mint : Lumi.secondary.opacity(0.2)).frame(width: index == step ? 32 : 12, height: 5) } }.accessibilityLabel("Bước \(step + 1) trên 3")
        PrimaryButton(title: step < 2 ? "Tiếp tục" : "Bắt đầu với LUMI", icon: "arrow.right") { if step < 2 { step += 1 } else { finish() } }
    }.padding(24).padding(.vertical, 16) }.background(Lumi.background.ignoresSafeArea()).foregroundColor(Lumi.text).navigationBarTitleDisplayMode(.inline) }.navigationViewStyle(.stack).interactiveDismissDisabled() }
    private func finish() { store.change { $0.preferences.onboardingDone = true }; store.showOnboarding = false }
}
