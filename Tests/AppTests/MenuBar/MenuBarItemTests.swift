import AppKit
import Testing
@testable import ClaudeBar

/// ClaudeBar's menu bar item, as the person sees it: it shows the label, it
/// is always there, and a click opens ClaudeBar (menu-bar design). On a fake
/// button and popover, so no test touches the real menu bar.
@Suite
@MainActor
struct MenuBarItemTests {
    final class FakeButton: MenuBarButton {
        var image: NSImage? { didSet { imageWrites += 1 } }
        var toolTip: String? { didSet { tooltipWrites += 1 } }
        var effectiveAppearance = NSAppearance(named: .aqua)!
        var accessibilityLabel: String?
        var imageWrites = 0
        var tooltipWrites = 0
        func setAccessibilityLabel(_ label: String?) { accessibilityLabel = label }
    }

    final class FakePopover: MenuBarPopover {
        var isShown = false
        var opens = 0
        func show(below anchor: NSView?) { isShown = true; opens += 1 }
        func close() { isShown = false }
    }

    private let button = FakeButton()
    private let popover = FakePopover()
    private var item: MenuBarItem { MenuBarItem(button: button, popover: popover) }
    private let label = NSImage(size: NSSize(width: 40, height: 16))

    @Test func `should show the label from the moment ClaudeBar starts`() {
        let item = item

        item.show(label, tooltip: "Claude 62% · 4:40")

        #expect(button.image === label)
        #expect(button.toolTip == "Claude 62% · 4:40")
        #expect(button.accessibilityLabel == "Claude 62% · 4:40")
    }

    @Test func `should keep showing the label when the popover opens and closes`() {
        let item = item
        item.show(label, tooltip: "62%")

        item.toggle()
        item.toggle()

        #expect(button.image === label)
        #expect(button.imageWrites == 1)
    }

    @Test func `should write the label only when it changed`() {
        let item = item
        let next = NSImage(size: NSSize(width: 44, height: 16))

        item.show(label, tooltip: "62%")
        item.show(label, tooltip: "62%")
        item.show(next, tooltip: "62%")

        #expect(button.imageWrites == 2)
        #expect(button.tooltipWrites == 1)
    }

    @Test func `should name the item ClaudeBar for VoiceOver when the label has no words`() {
        let item = item

        item.show(label, tooltip: "")

        #expect(button.toolTip == nil)
        #expect(button.accessibilityLabel == "ClaudeBar")
    }

    @Test func `should open ClaudeBar on a click and close it on the next`() {
        let item = item

        item.toggle()
        #expect(item.isOpen)

        item.toggle()
        #expect(!item.isOpen)
    }

    @Test func `should open ClaudeBar once when asked to open while it is open`() {
        let item = item

        item.open()
        item.open()

        #expect(item.isOpen)
        #expect(popover.opens == 1)
    }
}

/// ClaudeBar lives in the menu bar, so closing its last window — Settings —
/// never quits it (menu-bar design).
@Suite
@MainActor
struct AppDelegateLifetimeTests {
    @Test func `should keep running when Settings, its last window, closes`() {
        #expect(!AppDelegate().applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }
}
