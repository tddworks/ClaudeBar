import AppKit
import SwiftUI

/// The popover: the panel under the menu bar item that hosts ClaudeBar's
/// content (menu-bar design). It sits under the item on the screen whose menu
/// bar was clicked, sizes itself to the content, and closes on a click
/// outside it, on Esc, or when the Space changes.
///
/// The content is hosted only while the panel is open, so it appears and
/// disappears with it, as it did inside `MenuBarExtra`.
@MainActor
final class MenuBarPanel: NSPanel, MenuBarPopover, NSWindowDelegate {
    /// The gap between the menu bar and the panel's top edge.
    private static let gap: CGFloat = 4

    private var content: (() -> AnyView)?
    private weak var anchor: NSView?
    private var spaceObserver: NSObjectProtocol?
    private var outsideClickMonitor: Any?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .fullSizeContentView],
                   backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow
        delegate = self
    }

    /// What the panel shows, built each time it opens.
    func setContent(_ content: @escaping () -> AnyView) {
        self.content = content
    }

    // Borderless windows refuse key status by default; the popover's text
    // fields and keyboard shortcuts need it.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Esc closes it, like a menu.
    override func cancelOperation(_ sender: Any?) {
        close()
    }

    // MARK: - MenuBarPopover

    var isShown: Bool { isVisible }

    func show(below anchor: NSView?) {
        guard let content else { return }
        self.anchor = anchor
        // The content draws its own rounded surface (`.surface(.panel)`).
        let hosting = NSHostingView(rootView: content())
        hosting.sizingOptions = [.intrinsicContentSize, .minSize, .maxSize]
        contentView = hosting
        setContentSize(hosting.fittingSize)
        place()
        NSApp.activate()
        makeKeyAndOrderFront(nil)
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        // When `activate()` is declined the panel never becomes key, so
        // `windowDidResignKey` never fires. A global mouse-down monitor still
        // sees a click in another app or on the desktop (#745). Mouse monitors
        // need no Accessibility permission, unlike keyboard monitors.
        startOutsideClickMonitor()
    }

    override func close() {
        stopOutsideClickMonitor()
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
        spaceObserver = nil
        orderOut(nil)
        // The content goes with the panel: it appears again on the next open.
        contentView = nil
    }

    /// A click on the item itself is left to the item, which closes it —
    /// closing here too would reopen it.
    private func closeUnlessClickIsOnAnchor(_ event: NSEvent) {
        if let anchorWindow = anchor?.window, event.window === anchorWindow {
            return
        }
        close()
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            MainActor.assumeIsolated { self?.closeUnlessClickIsOnAnchor(event) }
        }
    }

    private func stopOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
        }
        outsideClickMonitor = nil
    }

    // MARK: - NSWindowDelegate

    /// A click anywhere else closes it. A click on the item itself is left
    /// to the item, which closes it — closing here too would reopen it.
    func windowDidResignKey(_ notification: Notification) {
        if let event = NSApp.currentEvent, event.type == .leftMouseDown || event.type == .rightMouseDown {
            closeUnlessClickIsOnAnchor(event)
            return
        }
        close()
    }

    /// The content grew or shrank: keep the top edge under the menu bar.
    func windowDidResize(_ notification: Notification) {
        place()
    }

    // MARK: - Placement

    /// Under the item, centred on it, kept inside its screen.
    private func place() {
        guard let anchor, let anchorWindow = anchor.window else {
            center()
            return
        }
        let item = anchorWindow.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let screen = anchorWindow.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? item
        let size = frame.size
        var x = item.midX - size.width / 2
        x = min(max(x, visible.minX + Self.gap), visible.maxX - size.width - Self.gap)
        let y = item.minY - Self.gap - size.height
        let origin = NSPoint(x: x, y: y)
        guard frame.origin != origin else { return }
        setFrameOrigin(origin)
    }
}
