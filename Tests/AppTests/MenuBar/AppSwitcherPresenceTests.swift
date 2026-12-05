import AppKit
import Testing
@testable import ClaudeBar

/// ClaudeBar lives in the menu bar, but while its Settings window is open she
/// can switch back to it like any app: with ⌘Tab or from the Dock. Once the
/// window closes it leaves both again (menu-bar design). On a fake
/// application, so no test changes the real app's policy.
@Suite
@MainActor
struct AppSwitcherPresenceTests {
    final class FakeApplication: ActivationPolicyHolder {
        var policy: NSApplication.ActivationPolicy = .accessory
        var activations = 0
        @discardableResult
        func setActivationPolicy(_ policy: NSApplication.ActivationPolicy) -> Bool {
            self.policy = policy
            return true
        }
        func activate() { activations += 1 }
    }

    private let app = FakeApplication()

    @Test func `should stay out of the app switcher while no window is open`() {
        _ = AppSwitcherPresence(app: app)

        #expect(app.policy == .accessory)
    }

    @Test func `should be in the app switcher and the Dock while Settings is open`() {
        let presence = AppSwitcherPresence(app: app)

        presence.settingsWindow(isOpen: true)

        #expect(app.policy == .regular)
    }

    @Test func `should stay in front when Settings opens`() {
        let presence = AppSwitcherPresence(app: app)

        presence.settingsWindow(isOpen: true)

        #expect(app.activations == 1)
    }

    @Test func `should leave the app switcher and the Dock when Settings closes`() {
        let presence = AppSwitcherPresence(app: app)
        presence.settingsWindow(isOpen: true)

        presence.settingsWindow(isOpen: false)

        #expect(app.policy == .accessory)
    }
}
