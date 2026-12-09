import Foundation
import UserNotifications

/// Action chosen on a post-focus notification.
enum NotificationAction: Sendable {
    case markDone(TaskRef)
    case switchTask
    case open
}

enum Notifier {
    static var available: Bool { Bundle.main.bundleIdentifier != nil && Bundle.main.bundlePath.hasSuffix(".app") }

    private static let catTask = "FOCUS_DONE_TASK"
    private static let catRecurring = "FOCUS_DONE_RECURRING"
    private static let actDone = "MARK_DONE"
    private static let actSwitch = "SWITCH_TASK"

    static func requestAuthorizationIfNeeded() {
        guard available else { return }
        let done = UNNotificationAction(identifier: actDone, title: "Mark task done", options: [])
        let sw = UNNotificationAction(identifier: actSwitch, title: "Switch task", options: [.foreground])
        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories([
            UNNotificationCategory(identifier: catTask, actions: [done, sw], intentIdentifiers: []),
            // Recurring tasks can't be ticked from here (Tasks plugin owns the next occurrence).
            UNNotificationCategory(identifier: catRecurring, actions: [sw], intentIdentifiers: [])
        ])
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func notify(finished kind: SessionKind, task: TaskRef? = nil,
                       pomodoros: Int? = nil, recurring: Bool = false) {
        guard available else { return }
        let content = UNMutableNotificationContent()
        switch kind {
        case .focus:
            content.title = "Focus complete"
            if let task {
                content.body = task.title + (pomodoros.map { " · 🍅 \($0)" } ?? "")
                content.categoryIdentifier = recurring ? catRecurring : catTask
                content.userInfo = [
                    "path": task.path,
                    "blockId": task.blockId ?? "",
                    "title": task.title
                ]
            } else {
                content.body = "Time for a break."
            }
        case .shortBreak, .longBreak:
            content.title = "Break over"
            content.body = "Ready for the next focus session?"
        }
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    static func action(identifier: String, userInfo: [AnyHashable: Any]) -> NotificationAction {
        switch identifier {
        case actDone:
            // userInfo is untrusted input: validate before building a ref.
            if let path = userInfo["path"] as? String, let title = userInfo["title"] as? String,
               !path.isEmpty, !title.isEmpty {
                let id = (userInfo["blockId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                return .markDone(TaskRef(path: path, blockId: id, title: title))
            }
            return .open
        case actSwitch: return .switchTask
        default: return .open
        }
    }
}

/// Delivers notification actions back to the app model.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private let handler: @Sendable (NotificationAction) -> Void

    init(handler: @escaping @Sendable (NotificationAction) -> Void) {
        self.handler = handler
        super.init()
    }

    func install() {
        guard Notifier.available else { return }
        UNUserNotificationCenter.current().delegate = self
    }

    // Show banners even while the app is frontmost (menu bar app, window often open).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let action = Notifier.action(identifier: response.actionIdentifier,
                                     userInfo: response.notification.request.content.userInfo)
        handler(action)
    }
}
