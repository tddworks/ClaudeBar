import AppKit
import Alerting
import Diagnostics
import UserNotifications

/// Receives `claudebar://` URLs for the app's whole lifetime.
///
/// SwiftUI delivers a URL to a window scene and then to the `.onOpenURL`
/// views inside it. The popover is not a scene, so a handler on its content
/// never sees the URL. Worse, SwiftUI presents the only window scene it has,
/// the Settings window, to deliver it, which is how `claudebar://open` used to
/// open Settings. AppKit hands URLs to the application delegate before any of
/// that, so the routing lives here.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Runs each action. The app installs it once its scenes exist; actions
    /// that arrive earlier (a launch triggered by the URL itself) wait here.
    var onAction: ((URLSchemeAction) -> Void)? {
        didSet { deliverPending() }
    }

    private var pending: [URLSchemeAction] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let action = URLSchemeAction(url: url) else {
                AppLog.ui.info("Received unhandled URL: \(url.absoluteString)")
                continue
            }
            AppLog.ui.info("Received URL action: \(action.name)")
            pending.append(action)
        }
        deliverPending()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A notification's button (In use: *Use for New Sessions*, *Undo*)
        // opens its `claudebar://` link through the routing above.
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().delegate = self
        }
    }

    /// ClaudeBar lives in the menu bar: closing Settings never quits it. With
    /// the Settings window as its only SwiftUI scene, SwiftUI would otherwise
    /// quit the app when that window closes (menu-bar design).
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func deliverPending() {
        guard let onAction, !pending.isEmpty else { return }
        let actions = pending
        pending.removeAll()
        actions.forEach(onAction)
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == Alerting.linkAction,
              let link = (response.notification.request.content.userInfo["link"] as? String).flatMap(URL.init(string:)) else { return }
        await MainActor.run { application(NSApplication.shared, open: [link]) }
    }
}
