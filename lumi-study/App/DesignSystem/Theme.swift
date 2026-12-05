import SwiftUI

extension Color {
    init(hex: String) {
        let value = UInt64(hex, radix: 16) ?? 0
        self.init(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
}
enum Lumi {
    static let background = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.043, green: 0.063, blue: 0.125, alpha: 1) : UIColor(red: 0.965, green: 0.961, blue: 0.945, alpha: 1) })
    static let surface = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.082, green: 0.114, blue: 0.176, alpha: 1) : .white })
    static let text = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.961, green: 0.969, blue: 0.988, alpha: 1) : UIColor(red: 0.094, green: 0.133, blue: 0.204, alpha: 1) })
    static let secondary = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.659, green: 0.702, blue: 0.78, alpha: 1) : UIColor(red: 0.36, green: 0.40, blue: 0.46, alpha: 1) })
    static let mint = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.467, green: 0.886, blue: 0.765, alpha: 1) : UIColor(red: 0.055, green: 0.42, blue: 0.34, alpha: 1) })
    static let border = Color.primary.opacity(0.075)
    static let lavender = adaptive(dark: "B79BFF", light: "6740A4")
    static func adaptive(dark: String, light: String) -> Color {
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            let value = UInt64(hex, radix: 16) ?? 0
            return UIColor(red: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
    static func subjectInk(_ subject: Subject) -> Color {
        let light: [Subject: String] = [.math: "3654AC", .physics: "835500", .chemistry: "006A58", .language: "9A3D54", .english: "6740A4", .biology: "426178", .history: "426178", .geography: "426178", .other: "426178"]
        return adaptive(dark: subject.hex, light: light[subject] ?? "426178")
    }
}
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Lumi.surface).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Lumi.border, lineWidth: 1))
            .shadow(color: .black.opacity(0.035), radius: 12, y: 4)
    }
}
extension View { func lumiCard() -> some View { modifier(CardModifier()) } }
struct PrimaryButton: View {
    var title: String; var icon = "arrow.right"; var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack { Text(title).font(.headline); Spacer(minLength: 8); Image(systemName: icon) }
                .padding(.horizontal, 18).padding(.vertical, 15).frame(minHeight: 48)
                .foregroundColor(Color(hex: "0B1020")).background(Color(hex: "77E2C3"))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }.buttonStyle(.plain)
    }
}
struct QuietButton: View {
    var title: String; var icon: String; var action: () -> Void
    var body: some View {
        Button(action: action) { Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).padding(.vertical, 12).padding(.horizontal, 14).frame(minHeight: 44) }
            .foregroundColor(Lumi.mint).background(Lumi.mint.opacity(0.09)).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
struct SubjectTag: View {
    var subject: Subject
    var body: some View { Label(subject.name, systemImage: subject.symbol).font(.caption.weight(.semibold)).foregroundColor(Lumi.subjectInk(subject)).padding(.horizontal, 10).padding(.vertical, 6).background(Color(hex: subject.hex).opacity(0.12)).clipShape(Capsule()) }
}
struct SectionHeading: View {
    var title: String; var subtitle: String? = nil
    var body: some View { VStack(alignment: .leading, spacing: 5) { Text(title).font(.title3.weight(.bold)); if let subtitle = subtitle { Text(subtitle).font(.caption).foregroundColor(Lumi.secondary) } }.frame(maxWidth: .infinity, alignment: .leading) }
}
struct EmptyCard: View {
    var icon: String; var title: String; var message: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: icon).font(.system(size: 28, weight: .light)).foregroundColor(Lumi.mint).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundColor(Lumi.secondary).fixedSize(horizontal: false, vertical: true)
        }.lumiCard()
    }
}
struct Screen<Content: View>: View {
    @EnvironmentObject var store: AppStore
    var title: String; var eyebrow: String; @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(eyebrow.uppercased()).font(.caption.weight(.semibold)).tracking(1.8).foregroundColor(Lumi.secondary)
                        Text(title).font(.largeTitle.weight(.bold)).foregroundColor(Lumi.text).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button { store.showSettings = true } label: { Image(systemName: "person.crop.circle").font(.system(size: 27, weight: .light)).frame(width: 48, height: 48).background(Lumi.surface).clipShape(Circle()) }.foregroundColor(Lumi.text).accessibilityLabel("Hồ sơ và cài đặt")
                }
                if store.data.isDemo { Label("Minh họa · dữ liệu tách biệt", systemImage: "sparkles").font(.caption.weight(.semibold)).foregroundColor(Lumi.lavender).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Lumi.lavender.opacity(0.08)).cornerRadius(12) }
                content()
                Text("LUMI STUDY  /  TỪNG CHÚT MỖI NGÀY").font(.system(size: 10, weight: .medium)).tracking(1.5).foregroundColor(Lumi.secondary).frame(maxWidth: .infinity).padding(.vertical, 12).accessibilityHidden(true)
            }.padding(20).padding(.bottom, 12)
        }.background(Lumi.background.ignoresSafeArea()).foregroundColor(Lumi.text).navigationBarHidden(true)
    }
}
func minutesText(_ minutes: Int) -> String { minutes >= 60 ? "\(minutes / 60) giờ \(minutes % 60) phút" : "\(minutes) phút" }
func clockText(_ seconds: Double) -> String {
    let count = max(0, Int(ceil(seconds))), hours = count / 3600
    return hours > 0 ? String(format: "%02d:%02d:%02d", hours, (count / 60) % 60, count % 60) : String(format: "%02d:%02d", count / 60, count % 60)
}
func timeText(_ date: Date, zone: String) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "vi_VN"); f.timeZone = TimeZone(identifier: zone); f.dateFormat = "HH:mm"; return f.string(from: date) }
func dayText(_ date: Date, zone: String) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "vi_VN"); f.timeZone = TimeZone(identifier: zone); f.dateFormat = "EEEE, d 'tháng' M"; return f.string(from: date) }
