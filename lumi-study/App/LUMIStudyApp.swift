import SwiftUI

@main struct LUMIStudyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = AppStore()
    @Environment(\.scenePhase) private var phase
    private let ticks = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some Scene {
        WindowGroup {
            Group {
                if store.loading { VStack(spacing: 20) { Label("LUMI", systemImage: "sparkle").font(.largeTitle.bold()).foregroundColor(Lumi.mint); SwiftUI.ProgressView("Đang mở dữ liệu trên máy…") }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Lumi.background) }
                else if let error = store.storageError {
                    VStack(alignment: .leading, spacing: 24) { Image(systemName: "externaldrive.badge.exclamationmark").font(.largeTitle).foregroundColor(Lumi.mint); Text("Chưa mở được dữ liệu").font(.title.bold()); Text(error).foregroundColor(Lumi.secondary); Text("App giữ nguyên kho dữ liệu hiện có, không thay bằng một kho trống.").font(.subheadline); PrimaryButton(title: "Thử mở lại", icon: "arrow.clockwise") { store.retryStorage() } }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Lumi.background)
                }
                else { RootTabs() }
            }
            .environmentObject(store).accentColor(Lumi.mint)
            .environment(\.locale, Locale(identifier: "vi_VN"))
            .environment(\.timeZone, TimeZone(identifier: store.data.preferences.timeZoneID) ?? .current)
            .preferredColorScheme(store.data.preferences.appearance == "Tối" ? .dark : store.data.preferences.appearance == "Sáng" ? .light : nil)
            .onReceive(ticks) { _ in if phase == .active && !store.loading && store.storageError == nil { store.tick() } }
            .onChange(of: phase) { state in guard !store.loading, store.storageError == nil else { return }; if state == .active { store.tick(); store.refreshDerived(); store.consumeNotificationAction() } else { store.persist() } }
            .onOpenURL { store.handleURL($0) }
            .overlay(ErrorPresenter(store: store).frame(width: 0, height: 0))
        }
    }
}
struct ErrorPresenter: UIViewControllerRepresentable {
    @ObservedObject var store: AppStore
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }
    func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let message = store.error else { return }
        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }), var presenter = scene.windows.first(where: \.isKeyWindow)?.rootViewController else { return }
            while let next = presenter.presentedViewController { presenter = next }
            guard !(presenter is UIAlertController), !presenter.isBeingDismissed else { return }
            let alert = UIAlertController(title: "LUMI Study", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Đã hiểu", style: .default) { _ in store.error = nil })
            presenter.present(alert, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }
}
struct RootTabs: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        TabView(selection: $store.selectedTab) {
            NavigationView { TodayView() }.navigationViewStyle(.stack).tabItem { Label("Hôm nay", systemImage: "sun.max") }.tag(0)
            NavigationView { PlannerView() }.navigationViewStyle(.stack).tabItem { Label("Kế hoạch", systemImage: "calendar") }.tag(1)
            NavigationView { FocusView() }.navigationViewStyle(.stack).tabItem { Label("Tập trung", systemImage: "timer") }.tag(2)
            NavigationView { ProgressView() }.navigationViewStyle(.stack).tabItem { Label("Tiến bộ", systemImage: "chart.bar") }.tag(3)
            NavigationView { LearningView() }.navigationViewStyle(.stack).tabItem { Label("Học liệu", systemImage: "books.vertical") }.tag(4)
        }.safeAreaInset(edge: .bottom) {
            if let session = store.active {
                Button { store.selectedTab = 2 } label: { HStack { Image(systemName: session.status == .running ? "timer" : "pause.circle"); Text(session.topic).lineLimit(1); Spacer(); Text(clockText(session.remaining(at: store.now) ?? session.elapsed(at: store.now))).monospacedDigit(); Image(systemName: "chevron.up") }.font(.subheadline.weight(.medium)).padding(14).foregroundColor(Lumi.text).background(Lumi.surface).overlay(Rectangle().fill(Lumi.border).frame(height: 1), alignment: .top) }.buttonStyle(.plain).accessibilityLabel("Tiếp tục phiên \(session.topic)")
            }
        }
        .sheet(isPresented: $store.showSettings) { SettingsView() }
        .sheet(isPresented: $store.showOnboarding) { OnboardingView() }
        .sheet(item: $store.selectedTask) { TaskDetail(original: $0) }
        .sheet(item: $store.lastFinished) { SessionFeedbackView(session: $0) }
        .sheet(item: $store.pendingSnooze) { SnoozeOptionsView(context: $0) }
        .onAppear { store.consumeNotificationAction() }
    }
}
