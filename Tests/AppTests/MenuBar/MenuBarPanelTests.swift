import AppKit
import SwiftUI
import Testing
@testable import ClaudeBar

/// The popover under the menu bar item: it sizes itself to ClaudeBar's
/// content, draws it, stays under the menu bar as the content grows, and
/// lets the content go when it closes (menu-bar design).
@Suite(.serialized)
@MainActor
struct MenuBarPanelTests {
    @Observable
    final class Box {
        var height: CGFloat = 200
    }

    struct Content: View {
        let box: Box
        var body: some View {
            Color.red.frame(width: 300, height: box.height)
        }
    }

    /// A stand-in for the menu bar item's button, in a window of its own.
    private func anchor() -> (NSWindow, NSView) {
        let window = NSWindow(contentRect: NSRect(x: 200, y: 600, width: 40, height: 24),
                              styleMask: .borderless, backing: .buffered, defer: false)
        // Made in code, so `close()` would release it a second time.
        window.isReleasedWhenClosed = false
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 40, height: 24))
        window.contentView = view
        return (window, view)
    }

    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }

    @Test func `should size the popover to ClaudeBar's content`() {
        let panel = MenuBarPanel()
        let box = Box()
        panel.setContent { AnyView(Content(box: box)) }
        let (window, view) = anchor()

        panel.show(below: view)
        settle()
        defer { panel.close(); window.close() }

        #expect(panel.isShown)
        #expect(panel.frame.size == NSSize(width: 300, height: 200))
    }

    @Test func `should open just under the item`() {
        let panel = MenuBarPanel()
        let box = Box()
        panel.setContent { AnyView(Content(box: box)) }
        let (window, view) = anchor()

        panel.show(below: view)
        settle()
        defer { panel.close(); window.close() }

        #expect(panel.frame.maxY <= window.frame.minY)
        #expect(window.frame.minY - panel.frame.maxY < 10)
    }

    @Test func `should stay under the menu bar when its content grows`() {
        let panel = MenuBarPanel()
        let box = Box()
        panel.setContent { AnyView(Content(box: box)) }
        let (window, view) = anchor()
        panel.show(below: view)
        settle()
        defer { panel.close(); window.close() }
        let top = panel.frame.maxY

        box.height = 320
        settle()

        #expect(panel.frame.height == 320)
        #expect(panel.frame.maxY == top)
    }

    @Test func `should draw ClaudeBar's content`() throws {
        let panel = MenuBarPanel()
        let box = Box()
        panel.setContent { AnyView(Content(box: box)) }
        let (window, view) = anchor()
        panel.show(below: view)
        settle()
        defer { panel.close(); window.close() }

        let content = try #require(panel.contentView)
        let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: bitmap)
        let middle = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2))

        let rgb = try #require(middle.usingColorSpace(.sRGB))

        // System red: clearly red, and opaque, not the panel's clear background.
        #expect(rgb.redComponent > rgb.greenComponent + 0.4)
        #expect(rgb.alphaComponent > 0.9)
    }

    @Test func `should let the content go when it closes, so it appears afresh next time`() {
        let panel = MenuBarPanel()
        let box = Box()
        panel.setContent { AnyView(Content(box: box)) }
        let (window, view) = anchor()
        panel.show(below: view)
        settle()

        panel.close()
        window.close()

        #expect(!panel.isShown)
        #expect(panel.contentView == nil)
    }
}
