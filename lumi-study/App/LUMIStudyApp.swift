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
                else { RootTabs() }
            }
            .environmentObject(store).accentColor(Lumi.mint)
            .preferredColorScheme(store.data.preferences.appearance == "Tối" ? .dark : store.data.preferences.appearance == "Sáng" ? .light : nil)
            .onReceive(ticks) { _ in if phase == .active && !store.loading { store.tick() } }
            .onChange(of: phase) { state in if state == .active { store.tick(); store.refreshDerived(); store.consumeNotificationAction() } else if !store.loading { store.persist() } }
            .onOpenURL { store.handleURL($0) }
            .alert("LUMI Study", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("Đã hiểu") { store.error = nil } } message: { Text(store.error ?? "") }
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
        .onAppear { store.consumeNotificationAction() }
    }
}
