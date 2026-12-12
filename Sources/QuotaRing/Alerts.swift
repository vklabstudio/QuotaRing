import Foundation
import UserNotifications

enum AlertRules {
    /// Returns the thresholds newly crossed for `key`. Each threshold fires once,
    /// and re-arms only after usage falls 5 points below it (so a 69-71% wobble does not spam).
    static func update(key: String, percent: Double, thresholds: [Int], fired: inout Set<String>) -> [Int] {
        var hits: [Int] = []
        for t in thresholds.sorted() {
            let k = "\(key)@\(t)"
            if percent >= Double(t) {
                if fired.insert(k).inserted { hits.append(t) }
            } else if percent < Double(t) - 5 {
                fired.remove(k)
            }
        }
        return hits
    }
}

enum Notifier {
    // Notifications need a real app bundle; a bare binary has no bundle id and would crash.
    static var available: Bool { Bundle.main.bundleIdentifier != nil }

    static func requestPermission() {
        guard available else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func send(title: String, body: String) {
        guard available else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }
}
