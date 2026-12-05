import Foundation
import UserNotifications
import UIKit

struct SnoozeContext: Identifiable {
    var id: String; var title: String; var body: String; var taskID: String?; var sessionID: String?; var sourceFireAt: Double?
}
actor NotificationService {
    static let shared = NotificationService()
    let center = UNUserNotificationCenter.current()
    func request() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false }
    func status() async -> String {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus { case .authorized: return "Đã cho phép"; case .provisional: return "Cho phép tạm thời"; case .denied: return "Đã tắt trong Cài đặt iOS"; default: return "Chưa xin quyền" }
    }
    func rebuild(data: AppData, now: ClockSample) async {
        let pending = await center.pendingNotificationRequests()
        let managed = pending.filter { $0.identifier.hasPrefix("lumi.") && !$0.identifier.hasPrefix("lumi.snooze.") && $0.identifier != "lumi.test" }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: managed)
        guard data.preferences.notificationsEnabled else {
            center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.identifier.hasPrefix("lumi.") }.map(\.identifier)); return
        }
        guard !Task.isCancelled else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let events = NotificationPlan.events(data: data, now: now)
        let allSnoozes = pending.filter { $0.identifier.hasPrefix("lumi.snooze.") }
        let snoozed = allSnoozes.filter { request in
            let info = request.content.userInfo
            let fire = (info["sourceFireAt"] as? Double).map(Date.init(timeIntervalSince1970:))
            let session = (info["session"] as? String).flatMap(UUID.init(uuidString:))
            return NotificationPlan.snoozeStillValid(originalID: String(request.identifier.dropFirst("lumi.snooze.".count)), sourceFireAt: fire, sessionID: session, data: data, now: now)
        }
        center.removePendingNotificationRequests(withIdentifiers: allSnoozes.filter { request in !snoozed.contains { $0.identifier == request.identifier } }.map(\.identifier))
        let validTaskIDs = Set(data.tasks.filter { $0.status == .todo || $0.status == .inProgress }.map { $0.id.uuidString })
        center.removePendingNotificationRequests(withIdentifiers: snoozed.filter { request in if let id = request.content.userInfo["task"] as? String { return !validTaskIDs.contains(id) }; return false }.map(\.identifier))
        if data.preferences.hideNotificationDetails {
            for request in snoozed where request.content.title != "LUMI Study" {
                let nextDate = (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate() ?? (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                if let content = request.content.mutableCopy() as? UNMutableNotificationContent, let date = nextDate, date > Date() {
                    content.title = "LUMI Study"; content.body = "Đến giờ học của bạn. Mở app để xem."
                    try? await center.add(.init(identifier: request.identifier, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)))
                }
            }
            let delivered = await center.deliveredNotifications()
            center.removeDeliveredNotifications(withIdentifiers: delivered.filter { $0.request.identifier.hasPrefix("lumi.") }.map { $0.request.identifier })
        }
        let space = max(0, 62 - snoozed.count)
        for event in events.prefix(space) {
            guard !Task.isCancelled else { return }
            let content = UNMutableNotificationContent(); content.title = event.title; content.body = event.body
            content.threadIdentifier = event.sessionID == nil ? "lumi.study" : "lumi.focus"
            content.categoryIdentifier = event.category
            content.userInfo["sourceFireAt"] = event.fireAt.timeIntervalSince1970
            if let task = event.taskID { content.userInfo["task"] = task.uuidString }
            if let session = event.sessionID { content.userInfo["session"] = session.uuidString }
            content.sound = sound(named: event.sound)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, event.fireAt.timeIntervalSinceNow), repeats: false)
            try? await center.add(.init(identifier: event.id, content: content, trigger: trigger))
        }
    }
    private func sound(named name: String) -> UNNotificationSound? {
        if name == "silent" { return nil }
        if name == "default" { return .default }
        let file = SoundFiles.directory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: file.path) ? UNNotificationSound(named: .init(rawValue: name)) : .default
    }
    func test(sound name: String) async throws {
        let content = UNMutableNotificationContent(); content.title = "LUMI Study"; content.body = "Thông báo thử · sẵn sàng cho một phiên học."; content.sound = sound(named: name)
        try await center.add(.init(identifier: "lumi.test", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
    }
    func snooze(_ notification: UNNotification, minutes: Int) async {
        guard let content = notification.request.content.mutableCopy() as? UNMutableNotificationContent else { return }
        let id = NotificationPlan.snoozeID(original: notification.request.identifier)
        try? await center.add(.init(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(minutes * 60), repeats: false)))
        center.removeDeliveredNotifications(withIdentifiers: [notification.request.identifier])
    }
    func snooze(_ context: SnoozeContext, minutes: Int, preferences: Preferences) async {
        let content = UNMutableNotificationContent(); content.title = context.title; content.body = context.body
        content.categoryIdentifier = context.sessionID == nil ? "LUMI_STUDY" : "LUMI_TIMER"
        content.threadIdentifier = "lumi.study"
        if let id = context.taskID { content.userInfo["task"] = id }
        if let id = context.sessionID { content.userInfo["session"] = id }
        if let fire = context.sourceFireAt { content.userInfo["sourceFireAt"] = fire }
        let date = Date().addingTimeInterval(Double(minutes * 60)), hour = preferences.calendar.component(.hour, from: date)
        let quiet = preferences.quietStart < preferences.quietEnd ? (hour >= preferences.quietStart && hour < preferences.quietEnd) : (hour >= preferences.quietStart || hour < preferences.quietEnd)
        content.sound = sound(named: preferences.quietEnabled && quiet ? "silent" : preferences.sound)
        try? await center.add(.init(identifier: NotificationPlan.snoozeID(original: context.id), content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(minutes * 60), repeats: false)))
        center.removeDeliveredNotifications(withIdentifiers: [context.id])
    }
}
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current(); center.delegate = self
        let start = UNNotificationAction(identifier: "START", title: "Bắt đầu", options: [.foreground])
        let view = UNNotificationAction(identifier: "VIEW", title: "Xem việc", options: [.foreground])
        let complete = UNNotificationAction(identifier: "COMPLETE", title: "Hoàn thành", options: [.foreground])
        let snoozes = [5, 10, 15].map { UNNotificationAction(identifier: "SNOOZE\($0)", title: "Hoãn \($0) phút", options: []) }
        let end = UNNotificationAction(identifier: "END", title: "Ghi kết quả", options: [.foreground])
        let snoozeMenu = UNNotificationAction(identifier: "SNOOZE_MENU", title: "Hoãn…", options: [.foreground])
        let resume = UNNotificationAction(identifier: "RESUME", title: "Tiếp tục học", options: [.foreground])
        center.setNotificationCategories([
            .init(identifier: "LUMI_STUDY", actions: [start, view, complete, snoozeMenu], intentIdentifiers: []),
            .init(identifier: "LUMI_TIMER", actions: [end] + snoozes, intentIdentifiers: []),
            .init(identifier: "LUMI_TIMER_BREAK", actions: [resume] + snoozes, intentIdentifiers: [])
        ])
        try? SoundFiles.installBuiltIns(); return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner, .sound, .list]) }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.actionIdentifier != "SNOOZE_MENU", response.actionIdentifier.hasPrefix("SNOOZE"), let minutes = Int(response.actionIdentifier.replacingOccurrences(of: "SNOOZE", with: "")) {
            Task { await NotificationService.shared.snooze(response.notification, minutes: minutes); completionHandler() }; return
        }
        var info = response.notification.request.content.userInfo
        info["originalID"] = response.notification.request.identifier
        info["title"] = response.notification.request.content.title
        info["body"] = response.notification.request.content.body
        info["action"] = response.actionIdentifier == UNNotificationDefaultActionIdentifier ? "VIEW" : response.actionIdentifier
        UserDefaults.standard.set(info, forKey: "lumi.pendingAction")
        center.removeDeliveredNotifications(withIdentifiers: [response.notification.request.identifier])
        Task { @MainActor in AppStore.current?.consumeNotificationAction(); completionHandler() }
    }
}
