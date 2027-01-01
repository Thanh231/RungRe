import Foundation
import UserNotifications

/// Gửi thông báo trên iPhone. Huawei Health sẽ chuyển thông báo này sang đồng hồ.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    private let center = UNUserNotificationCenter.current()
    private var lastID: String?

    func setUp() {
        center.delegate = self
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func send(title: String, body: String, after seconds: Double = 0) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        // Mỗi lần một mã mới để đồng hồ rung lại; xoá cái cũ cho đỡ chồng chất.
        if let old = lastID { center.removeDeliveredNotifications(withIdentifiers: [old]) }
        let id = UUID().uuidString
        lastID = id
        let trigger = seconds > 0 ? UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false) : nil
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    // Vẫn hiện thông báo khi app đang mở.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
