import Foundation
import UserNotifications

final class NotificationService: Sendable {
    func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }

    func notifyCompletion(taskName: String, exitCode: Int32) {
        let content = UNMutableNotificationContent()
        content.title = exitCode == 0 ? "Task Completed" : "Task Failed"
        content.body = exitCode == 0
            ? "\(taskName) finished successfully."
            : "\(taskName) exited with code \(exitCode)."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
