import Foundation
import UserNotifications

/// Shows banners even though the menu bar app is technically always "frontmost-less".
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// Schedules a local notification 5 minutes before a visible pass. Pending notifications
/// survive app restarts (they're owned by the system), so state is read back from there.
@MainActor
final class ReminderService: ObservableObject {
    @Published private(set) var scheduled: Set<String> = []
    @Published var denied = false

    private let leadTime: TimeInterval = 5 * 60
    private var center: UNUserNotificationCenter? {
        // Bare `swift run` executables have no bundle and would crash here.
        Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
    }

    init() {
        center?.delegate = NotificationDelegate.shared
        Task { await refresh() }
    }

    static func key(_ p: Pass) -> String { "pass-\(p.target.id)-\(Int(p.start.timeIntervalSince1970))" }

    func isScheduled(_ p: Pass) -> Bool { scheduled.contains(Self.key(p)) }

    func refresh() async {
        guard let center else { return }
        let pending = await center.pendingNotificationRequests()
        scheduled = Set(pending.map(\.identifier).filter { $0.hasPrefix("pass-") })
    }

    func toggle(_ p: Pass) async {
        guard let center else { return }
        let id = Self.key(p)
        if scheduled.contains(id) {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            scheduled.remove(id)
            return
        }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        denied = !granted
        guard granted else { return }

        let c = UNMutableNotificationContent()
        c.title = "\(p.target.name) is coming over"
        let dirs = ["N","NE","E","SE","S","SW","W","NW"]
        let from = dirs[Int((p.startAz + 22.5).truncatingRemainder(dividingBy: 360) / 45)]
        let mins = Int((p.duration / 60).rounded())
        c.body = "Visible in 5 minutes. Look \(from), reaching \(Int(p.maxElevation))° up, for about \(max(mins, 1)) min."
        c.sound = .default

        let fireIn = max(2, p.start.addingTimeInterval(-leadTime).timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fireIn, repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
            scheduled.insert(id)
        } catch {
            denied = true
        }
    }
}
