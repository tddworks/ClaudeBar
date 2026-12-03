import AppKit

/// What `MenuBarItem` needs of the button it shows its label in: the
/// `NSStatusItem`'s button in the app, a fake in tests, so no test touches the
/// real menu bar.
@MainActor
protocol MenuBarButton: AnyObject {
    var image: NSImage? { get set }
    var toolTip: String? { get set }
    var effectiveAppearance: NSAppearance { get }
    func setAccessibilityLabel(_ label: String?)
}

extension NSStatusBarButton: MenuBarButton {}

/// What opens under the item: the popover. `MenuBarPanel` in the app.
@MainActor
protocol MenuBarPopover: AnyObject {
    var isShown: Bool { get }
    func show(below anchor: NSView?)
    func close()
}

/// CLAUDEBAR'S MENU BAR ITEM — the one thing the person sees up there: it
/// shows the label, it is always there, and a click opens ClaudeBar
/// (menu-bar design). ClaudeBar creates it and is the only writer of its
/// pixels, so nothing can wipe the label and nothing writes back.
@MainActor
final class MenuBarItem {
    private let button: any MenuBarButton
    private let popover: any MenuBarPopover
    /// The `NSStatusItem` the button belongs to, kept alive for the app's
    /// lifetime; nil for a fake.
    private let statusItem: NSStatusItem?
    private var appearanceObservation: NSKeyValueObservation?

    /// The label on show, so an unchanged one is never written again.
    private(set) var image: NSImage?
    /// The tooltip on show. Re-setting an identical string still crosses
    /// into the system's status-item service, so it is written only when it
    /// changes (#281). `nil` until the first write.
    private var tooltip: String?

    init(button: any MenuBarButton, popover: any MenuBarPopover, statusItem: NSStatusItem? = nil) {
        self.button = button
        self.popover = popover
        self.statusItem = statusItem
    }

    /// The item in the system menu bar, created now and kept where the person
    /// put it: AppKit saves its place under `autosaveName`.
    static func inMenuBar(popover: any MenuBarPopover) -> MenuBarItem {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "ClaudeBar"
        // A new item always has a button; only the per-display copies
        // AppKit draws for other screens don't, and those are AppKit's.
        let button = statusItem.button!
        button.imagePosition = .imageOnly
        let item = MenuBarItem(button: button, popover: popover, statusItem: statusItem)
        button.target = item.clickTarget
        button.action = #selector(ClickTarget.clicked)
        return item
    }

    /// Shows `image` with `tooltip`, writing only what changed.
    func show(_ image: NSImage, tooltip: String) {
        if image !== self.image {
            self.image = image
            button.image = image
        }
        guard tooltip != self.tooltip else { return }
        self.tooltip = tooltip
        button.toolTip = tooltip.isEmpty ? nil : tooltip
        button.setAccessibilityLabel(tooltip.isEmpty ? "ClaudeBar" : tooltip)
    }

    /// The appearance the label is drawn for: light or dark menu bar.
    var appearance: NSAppearance { button.effectiveAppearance }

    /// Calls `change` whenever the menu bar turns light or dark — a system
    /// change, or on macOS 26 the wallpaper behind the bar.
    func onAppearanceChange(_ change: @escaping @MainActor () -> Void) {
        guard let button = button as? NSStatusBarButton else { return }
        appearanceObservation = button.observe(\.effectiveAppearance) { _, _ in
            Task { @MainActor in change() }
        }
    }

    // MARK: - The popover

    var isOpen: Bool { popover.isShown }

    /// Opens ClaudeBar under the item; a no-op when it is open.
    func open() {
        guard !popover.isShown else { return }
        popover.show(below: button as? NSView)
    }

    func close() {
        popover.close()
    }

    /// A click on the item: opens ClaudeBar, or closes it when open.
    func toggle() {
        popover.isShown ? close() : open()
    }

    /// `NSButton` wants an Objective-C target; the item stays a Swift class.
    private lazy var clickTarget = ClickTarget { [weak self] in self?.toggle() }

    final class ClickTarget: NSObject {
        private let click: @MainActor () -> Void
        init(_ click: @escaping @MainActor () -> Void) { self.click = click }
        @MainActor @objc func clicked() { click() }
    }
}
