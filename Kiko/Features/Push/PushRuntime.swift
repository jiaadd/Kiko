import UIKit
import UserNotifications

@MainActor
final class PushRuntime: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PushRuntime()
    static let changed = Notification.Name("KikoPushChanged")
    let registration = PushRegistration()
    private(set) var permission: PushPermission = .unknown
    private(set) var latestToken: Data?
    private(set) var apnsFailed = false
    private var refreshTask: Task<Void, Never>?
    private var refreshID = UUID()
    var onEvent: ((UUID, Date) -> Void)?
    var allowsForeground: (() -> Bool)?
    private var earlyEvent: (id: UUID, received: Date)?
    func start() {
        UNUserNotificationCenter.current().delegate = self
        registration.onChange = { NotificationCenter.default.post(name: Self.changed, object: nil) }
    }
    func installEventHandler(_ handler: @escaping (UUID, Date) -> Void) {
        onEvent = handler
        if let earlyEvent { self.earlyEvent = nil; if Date().timeIntervalSince(earlyEvent.received) < 60 { handler(earlyEvent.id, earlyEvent.received) } }
    }
    func refresh() {
        // Builds without a push environment do not contact APNs or its backend.
        guard let environment = PushEnvironment.current else { return }
        refreshID = UUID(); let id = refreshID; refreshTask?.cancel()
        refreshTask = Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            guard id == self.refreshID, !Task.isCancelled else { return }
            self.permission = Self.permission(settings.authorizationStatus)
            NotificationCenter.default.post(name: Self.changed, object: nil)
            await self.registration.reconcile(permission: self.permission, token: self.latestToken, environment: environment)
        }
    }
    func enable() async {
        guard PushEnvironment.current != nil else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            do { _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) }
            catch { apnsFailed = true }
        } else if let url = URL(string: UIApplication.openSettingsURLString) { _ = await UIApplication.shared.open(url) }
        refresh()
    }
    func receivedToken(_ token: Data) {
        guard PushAttempt.token(token) != nil else { registrationFailed(); return }
        let changed = latestToken != token || apnsFailed
        latestToken = token; registration.updateToken(token); apnsFailed = false
        if changed { refresh() }
    }
    func registrationFailed() {
        latestToken = nil; registration.updateToken(nil); apnsFailed = true; refresh()
    }
    func suspend() { refreshID = UUID(); refreshTask?.cancel(); refreshTask = nil; registration.end() }
    func consume(_ response: UNNotificationResponse) {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let raw = response.notification.request.content.userInfo["event_id"] as? String,
              let id = UUID(uuidString: raw), raw.count == 36 else { return }
        let received = Date()
        if let onEvent { onEvent(id, received) } else { earlyEvent = (id, received) }
    }
    private static func permission(_ status: UNAuthorizationStatus) -> PushPermission {
        switch status { case .authorized, .provisional, .ephemeral: return .allowed; case .denied: return .denied; case .notDetermined: return .notDetermined; @unknown default: return .unknown }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in self.consume(response); completionHandler() }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in
            // Only server generic text plus opaque event UUID is accepted by this module.
            let content = notification.request.content
            let valid = content.title == "Kiko" && content.body == "You have a new notification." && (content.userInfo["event_id"] as? String).flatMap(UUID.init(uuidString:)) != nil
            completionHandler(valid && self.allowsForeground?() == true ? [.banner, .sound] : [])
        }
    }
}
