import AppKit

/// What `AppSwitcherPresence` needs of the application: its activation
/// policy, and bringing it forward.
@MainActor
protocol ActivationPolicyHolder: AnyObject {
    @discardableResult
    func setActivationPolicy(_ policy: NSApplication.ActivationPolicy) -> Bool
    func activate()
}

extension NSApplication: ActivationPolicyHolder {}

/// Whether ClaudeBar shows in ⌘Tab and the Dock (menu-bar design).
///
/// ClaudeBar is a menu bar app (`LSUIElement`): it has no Dock icon and no
/// place in the app switcher. That is right for the popover, but a Settings
/// window hidden behind another app's window could then only be found again
/// through the popover's gear. So while Settings is open ClaudeBar is a
/// regular app, and once it closes ClaudeBar goes back to the menu bar.
@MainActor
final class AppSwitcherPresence {
    private let app: ActivationPolicyHolder

    init(app: ActivationPolicyHolder = NSApplication.shared) {
        self.app = app
    }

    func settingsWindow(isOpen: Bool) {
        app.setActivationPolicy(isOpen ? .regular : .accessory)
        // Turning regular can leave the app behind the one she came from;
        // Settings was just asked for, so keep it in front.
        if isOpen { app.activate() }
    }
}
