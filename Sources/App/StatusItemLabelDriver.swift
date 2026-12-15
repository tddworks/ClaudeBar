import AppKit
import CoreText
import SwiftUI
import Quotas
import Monitoring
import Activity
import Diagnostics
import Providers

/// Draws the menu bar item's label (menu-bar design): what it shows, never
/// the item itself, which `MenuBarItem` owns.
///
/// The label is drawn here, not hosted by a SwiftUI scene, because a scene's
/// label can stop re-evaluating after sleep (issue #192). It owns two things:
///
/// 1. **The pixels** — an `ObservationRenderSync` reads the observable state
///    (monitor, settings, session), composes the label and tells the item to
///    show it.
/// 2. **The background-refresh lifecycle** — a second sync watches the refresh
///    cadence/target settings and restarts `QuotaMonitor.startMonitoring`,
///    replacing the label's `.task(id:)`.
///
/// Lives for the app's lifetime; the closure retain cycles this creates are
/// intentional and harmless.
@MainActor
final class StatusItemLabelDriver {
    private let monitor: QuotaMonitor
    private let settings: AppSettings
    private let sessionMonitor: SessionMonitor

    private let item: MenuBarItem
    private var labelSync: ObservationRenderSync<LabelContent>?
    private var loopSync: ObservationRenderSync<RefreshLoopKey>?
    private var blinkSync: ObservationRenderSync<Bool>?
    private var streamConsumer: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?

    /// Drives the countdown: every tick re-reads the label (picking up the
    /// current wall clock) and flips `blinkPhase`. See `startBlinkTimer`.
    private var blinkTimer: Timer?
    private var blinkPhase = true

    /// The content on show, so an unchanged render never redraws.
    private var lastContent: LabelContent?
    private var lastLabelSelection: [String]?

    /// Coalesces renders into actual button writes: at most one per
    /// `minimumWriteInterval`, plus the trailing flush. Everything the pixels
    /// depend on — image, position, tooltip, accessibility — goes through it,
    /// so no render can push more than one update per interval into the
    /// system's status-item service (issue #281).
    private var writeGate: StatusItemWriteGate<LabelContent>?

    init(item: MenuBarItem, monitor: QuotaMonitor, settings: AppSettings, sessionMonitor: SessionMonitor,
         restWhenEmpty: RestWhenEmpty? = nil) {
        self.item = item
        self.monitor = monitor
        self.settings = settings
        self.sessionMonitor = sessionMonitor
        self.restWhenEmpty = restWhenEmpty
    }

    /// *Rest when empty*: a resting product's readout stays, dimmed.
    private let restWhenEmpty: RestWhenEmpty?

    // No deinit: this object lives for the app's lifetime, so the wake
    // observer is intentionally never removed (and a nonisolated deinit
    // could not touch the @MainActor-isolated observer under Swift 6).

    // MARK: - Label Rendering

    /// Everything the menu-bar pixels depend on. Reading these properties
    /// inside the sync's `read` registers observation for each of them.
    struct LabelContent: Equatable {
        var label: MenuBarLabel?
        var additionalLabels: [MenuBarProviderLabel] = []
        var primaryProviderId: String? = nil
        var primaryProviderName: String? = nil
        /// Short account names by lineup id, for providers with several
        /// enabled logins — `MenuBarAccountName`.
        var accountNames: [String: String] = [:]
        var fallbackStatus: QuotaStatus
        var sessionPhase: ClaudeSession.Phase?
        var themeModeId: String
        /// Whether a dual-window label should render as two stacked smaller
        /// lines instead of one long "A | B" line (opt-in setting).
        var stacked: Bool = false
        /// The user-selected text size for the stacked lines. Carried in the
        /// content (not read at draw time) so changing the size in Settings
        /// invalidates the observation sync and repaints the label.
        var stackedSize: MenuBarStackedSize = .default
        /// Carried like `stackedSize` so a Settings change repaints.
        var statusColors: StatusColorPolicy = .default
        /// The High Contrast palette is per-appearance and `render` skips
        /// identical content, so an appearance flip must change the content.
        var isDarkAppearance: Bool = true
        /// Global Appearance preference, included so toggling repaints immediately.
        var nativeMenuBarIconsEnabled: Bool = false
        /// Blink phase for an H:MM countdown's separator colon. Only alternates
        /// while the label actually holds a countdown colon, so a "2d" or "45m"
        /// label keeps comparing equal across ticks and never repaints for the
        /// blink alone (see `render`'s early-out).
        var colonVisible: Bool = true
        /// *Rest when empty*: the primary readout's product is resting, so
        /// it is drawn dimmed.
        var primaryIsResting: Bool = false
        /// The additional readouts' lineup ids whose product is resting.
        var restingIds: Set<String> = []
    }

    /// Starts drawing the label into the item. Call once at app startup,
    /// alongside `startMonitoringLifecycle`.
    func start() {
        guard labelSync == nil else { return }
        writeGate = StatusItemWriteGate(
            minimumInterval: Self.minimumWriteInterval,
            write: { [weak self] content in self?.show(content) }
        )
        let sync = ObservationRenderSync(
            read: { [self] in currentLabelContent() },
            render: { [self] content in render(content) }
        )
        labelSync = sync
        sync.start()
        startBlinkLifecycle()

        // Nothing observable feeds `LabelContent.isDarkAppearance`; the menu
        // bar turns light or dark on a system change and, on macOS 26, when
        // the wallpaper behind it changes brightness.
        item.onAppearanceChange { [weak self] in self?.labelSync?.renderNow() }

        // Belt-and-braces: re-read after wake, in case the clock moved on
        // while the Mac slept.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.labelSync?.renderNow() }
        }
    }

    private func currentLabelContent() -> LabelContent {
        let primaryQuotaKey = settings.menuBarPercentageQuotaKey.isEmpty
            ? (monitor.login(id: settings.menuBarPercentageProviderId).flatMap { monitor.usage(of: $0) }?.quotas.first?.quotaType.quotaKey ?? "session")
            : settings.menuBarPercentageQuotaKey
        let freshLabel = monitor.menuBarLabel(
            providerId: settings.menuBarPercentageProviderId,
            primaryQuotaKey: primaryQuotaKey,
            secondaryQuotaKey: settings.menuBarSecondaryQuotaKey,
            showPercentage: settings.menuBarPercentageEnabled,
            showDuration: settings.menuBarDurationEnabled,
            mode: settings.usageDisplayMode
        )

        let selection = [settings.menuBarPercentageProviderId,
                         settings.menuBarPercentageQuotaKey, settings.menuBarSecondaryQuotaKey,
                         String(settings.menuBarPercentageEnabled), String(settings.menuBarDurationEnabled),
                         settings.usageDisplayMode.rawValue]
        let label = freshLabel ?? (lastLabelSelection == selection
            ? lastKnownLabel(whenFreshIsMissing: freshLabel) : nil)
        lastLabelSelection = selection
        let additionalLabels = monitor.additionalMenuBarLabels(
            providerIds: settings.menuBarAdditionalProviderIds,
            configurations: settings.menuBarProviderSettings,
            showPercentage: settings.menuBarPercentageEnabled,
            showDuration: settings.menuBarDurationEnabled,
            mode: settings.usageDisplayMode
        )
        let hasCountdownColon = ([label].compactMap { $0 } + additionalLabels.map(\.label))
            .contains { !CountdownColon.ranges(in: $0.text).isEmpty }
        let primaryProvider = monitor.lineup.first { $0.id == settings.menuBarPercentageProviderId }
        let showsQuota = settings.menuBarPercentageEnabled || settings.menuBarDurationEnabled
        let shownIds = [settings.menuBarPercentageProviderId] + additionalLabels.map(\.providerId)
        let accountNames = MenuBarAccountName.names(Dictionary(uniqueKeysWithValues: Set(shownIds).compactMap { id in
            monitor.login(id: id)
                .flatMap { monitor.product(of: $0)?.accounts.hasSeveral == true ? (id, settings.shown($0.displayName)) : nil }
        }))
        let primaryProviderName = Self.showsPrimaryLogo(
            showsQuota: showsQuota,
            hasOtherReadouts: !additionalLabels.isEmpty,
            hasAccountName: accountNames[settings.menuBarPercentageProviderId] != nil,
            logoAlways: settings.menuBarProviderLogoEnabled
        ) ? primaryProvider.map { settings.shown(monitor.lineupName(of: $0)) } : nil

        let resting = Set(shownIds.filter { id in
            monitor.login(id: id).flatMap { monitor.product(of: $0) }.map { restWhenEmpty?.isResting($0) == true } ?? false
        })

        return LabelContent(
            label: label,
            additionalLabels: additionalLabels,
            primaryProviderId: primaryProviderName == nil ? nil : settings.menuBarPercentageProviderId,
            primaryProviderName: primaryProviderName,
            // Hidden labels still keep the icon: the full names decide that above.
            accountNames: settings.menuBarAccountLabelsEnabled ? accountNames : [:],
            fallbackStatus: effectiveSelectedProviderStatus,
            sessionPhase: sessionMonitor.activeSession?.phase,
            themeModeId: settings.themeMode,
            stacked: settings.menuBarStackedEnabled,
            stackedSize: settings.menuBarStackedSize,
            statusColors: settings.statusColorPolicy,
            isDarkAppearance: isDarkAppearance,
            nativeMenuBarIconsEnabled: settings.nativeMenuBarIconsEnabled,
            colonVisible: hasCountdownColon ? blinkPhase : true,
            primaryIsResting: resting.contains(settings.menuBarPercentageProviderId),
            restingIds: resting.subtracting([settings.menuBarPercentageProviderId])
        )
    }

    /// Read from the button, not `NSApp`: on macOS 26 the bar is transparent
    /// and picks light or dark ink from the wallpaper behind it, independent
    /// of the system appearance setting.
    private var isDarkAppearance: Bool {
        let appearance = item.appearance
        return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    /// Bridges a momentarily-missing menu-bar label. The configured quota window
    /// can briefly vanish from a snapshot (cold start before the first success, a
    /// parse gap), which would otherwise collapse the menu bar to a lone icon. As
    /// long as the menu-bar provider is enabled and still holds a snapshot, keep
    /// the last value we showed instead of blanking the number. Returns nil when
    /// we have nothing to fall back to, so the normal "no data yet" icon shows.
    private func lastKnownLabel(whenFreshIsMissing freshLabel: MenuBarLabel?) -> MenuBarLabel? {
        guard freshLabel == nil, let previous = lastContent?.label else { return nil }
        let providerHasSnapshot = monitor.lineup.contains {
            $0.id == settings.menuBarPercentageProviderId && $0.snapshot != nil
        }
        return providerHasSnapshot ? previous : nil
    }

    /// Status of the selected provider under the person's status policy.
    /// Mirrors the dropdown's status logic for the icon-only fallback.
    private var effectiveSelectedProviderStatus: QuotaStatus {
        monitor.selectedLogin.flatMap { monitor.usage(of: $0) }?.overallStatus(under: settings.statusPolicy) ?? .healthy
    }

    private func render(_ content: LabelContent) {
        // Skip when nothing changed: the item already shows it, and nothing
        // but this driver writes the item (menu-bar design).
        if content == lastContent {
            // The screen already shows this content, so a flush still armed
            // from an earlier render is stale: point it at what is visible
            // now instead of letting it publish an older value (issue #281).
            writeGate?.reconcile(content)
            return
        }
        // Everything past this point is a write into the system's status-item
        // service. Coalesce instead of pushing every render straight through:
        // macOS 26 aborts under a rapid stream of such writes (issue #281),
        // and the blink tick alone rendered twice a second.
        writeGate?.submit(content)
    }

    /// The write gate's single sink: one label shown on the item. Runs at
    /// most once per `minimumWriteInterval`, plus the trailing flush.
    private func show(_ content: LabelContent) {
        // A flush can publish what is already on show.
        guard content != lastContent else { return }
        let image = Self.compose(content, theme: resolvedTheme(for: content))
        lastContent = content
        let primaryText = [content.primaryProviderName, content.label?.text, content.primaryIsResting ? RestText.readoutSuffix : nil]
            .compactMap { $0 }.joined(separator: " ")
        let additionalTexts = content.additionalLabels.map { label in
            content.restingIds.contains(label.providerId) ? "\(label.text) \(RestText.readoutSuffix)" : label.text
        }
        let tooltip = settings.shown(([primaryText].filter { !$0.isEmpty } + additionalTexts)
            .joined(separator: " | "))
        item.show(image, tooltip: tooltip)
    }

    private func resolvedTheme(for content: LabelContent) -> any AppThemeProvider {
        ThemeRegistry.shared.resolveTheme(
            for: content.themeModeId,
            systemColorScheme: content.isDarkAppearance ? .dark : .light,
            statusColors: content.statusColors
        )
    }

    /// Whether the primary readout starts with its provider's logo: when
    /// there are readouts to tell apart — another provider, or an account
    /// name — or when the person asked for it always. Never without a readout.
    static func showsPrimaryLogo(showsQuota: Bool, hasOtherReadouts: Bool, hasAccountName: Bool, logoAlways: Bool) -> Bool {
        showsQuota && (hasOtherReadouts || hasAccountName || logoAlways)
    }

    /// Whether the themed status icon stands in for the readout. Not beside a
    /// logo: the logo only shows when a readout was asked for, so a logo
    /// without one is waiting for its first reading, and alone it says so.
    static func showsStatusIcon(hasLabel: Bool, showsLogo: Bool) -> Bool {
        !hasLabel && !showsLogo
    }

    // MARK: - Image Composition

    /// Composes the full status-item image: optional session glyph, then the
    /// usage text — or the themed status icon when no label is configured or
    /// no quota data exists yet. Mirrors the old SwiftUI label exactly.
    static func compose(_ content: LabelContent, theme: any AppThemeProvider) -> NSImage {
        var parts: [NSImage] = []

        // Only surface the session glyph while Claude is working (`isWorking`). A
        // finished/idle (.stopped) or .ended session must not leave a lone
        // orange glyph sitting in the menu bar — that reads as a frozen crash
        // (the user's report) since `Stop` fires at the end of every turn.
        var showsSessionGlyph = false
        if let phase = content.sessionPhase, phase.isWorking {
            let color = sessionGlyphColor(
                phase: phase, theme: theme, status: content.fallbackStatus,
                showsUsageText: content.label != nil, darkMenuBar: content.isDarkAppearance
            )
            parts.append(symbolImage(sessionGlyphSymbol, color: NSColor(color)))
            showsSessionGlyph = true
        }

        var primary: [NSImage] = []
        if let providerId = content.primaryProviderId {
            primary.append(providerIcon(for: providerId, native: content.nativeMenuBarIconsEnabled, dark: content.isDarkAppearance))
        }

        if let id = content.primaryProviderId, let name = content.accountNames[id] {
            primary.append(StatusBarPercentageImageRenderer.image(text: name, color: .primary))
        }

        if let label = content.label {
            primary.append(quotaImage(label, stacked: content.stacked, size: content.stackedSize,
                                      colonVisible: content.colonVisible, theme: theme, dark: content.isDarkAppearance))
        }
        parts += content.primaryIsResting ? primary.map(dimmed) : primary

        if content.label == nil, showsStatusIcon(hasLabel: false, showsLogo: content.primaryProviderId != nil) {
            if let symbolName = statusIconSymbol(
                theme: theme, status: content.fallbackStatus, besideSessionGlyph: showsSessionGlyph
            ) {
                parts.append(symbolImage(
                    symbolName,
                    color: NSColor(theme.menuBarStatusColor(for: content.fallbackStatus, darkMenuBar: content.isDarkAppearance))
                ))
            }
        }

        for label in content.additionalLabels {
            // Chips stand apart on their own; text needs a separator.
            if !theme.isOutlined || label.stacked {
                parts.append(StatusBarPercentageImageRenderer.image(
                    text: " | ", color: theme.menuBarStatusColor(for: label.status, darkMenuBar: content.isDarkAppearance)
                ))
            }
            var readout = [providerIcon(for: label.providerId, native: content.nativeMenuBarIconsEnabled, dark: content.isDarkAppearance)]
            if let name = content.accountNames[label.providerId] {
                readout.append(StatusBarPercentageImageRenderer.image(text: name, color: .primary))
            }
            readout.append(quotaImage(label.label, stacked: label.stacked, size: label.stackedSize,
                                      colonVisible: content.colonVisible, theme: theme, dark: content.isDarkAppearance))
            parts += content.restingIds.contains(label.providerId) ? readout.map(dimmed) : readout
        }
        return hStack(parts, spacing: 3)
    }

    /// How faint a resting product's readout is drawn.
    static let restingAlpha: CGFloat = 0.4

    /// A readout part, dimmed: *Rest when empty* keeps it in place, quieter.
    static func dimmed(_ image: NSImage) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: restingAlpha)
            return true
        }
    }

    private static func quotaImage(_ label: MenuBarLabel, stacked: Bool, size: MenuBarStackedSize,
                                   colonVisible: Bool, theme: any AppThemeProvider, dark: Bool) -> NSImage {
        if stacked, label.segments.count == 2 {
            return StatusBarStackedImageRenderer.image(
                top: (label.segments[0].text, theme.menuBarStatusColor(for: label.segments[0].status, darkMenuBar: dark)),
                bottom: (label.segments[1].text, theme.menuBarStatusColor(for: label.segments[1].status, darkMenuBar: dark)),
                size: size, colonVisible: colonVisible
            )
        }
        if theme.isOutlined {
            // A printed theme's quota is a candy chip: its status colour,
            // inked, ink text — readable on a light or dark menu bar alike.
            // One pill per readout, so a dual-window chip keeps the worse of
            // its two windows' statuses as its fill.
            let text = StatusBarPercentageImageRenderer.image(
                text: label.text, color: theme.textOnStatus, colonVisible: colonVisible
            )
            return StatusBarChipRenderer.chip(text, fill: theme.statusColor(for: label.status),
                                              ink: theme.glassBorder, shadow: theme.cardShadow != nil)
        }
        // Each window keeps its own status colour here too, as in the stack:
        // painting the joined text with the label's overall (worse) status
        // read a healthy window as warning beside a worse one. The " | "
        // between windows belongs to neither, so it takes the overall status —
        // the same rule the between-providers separator in `compose` follows.
        var parts: [NSImage] = []
        for segment in label.segments {
            if !parts.isEmpty {
                parts.append(StatusBarPercentageImageRenderer.image(
                    text: " | ",
                    color: theme.menuBarStatusColor(for: label.status, darkMenuBar: dark),
                    colonVisible: colonVisible
                ))
            }
            parts.append(StatusBarPercentageImageRenderer.image(
                text: segment.text,
                color: theme.menuBarStatusColor(for: segment.status, darkMenuBar: dark),
                colonVisible: colonVisible
            ))
        }
        return hStack(parts, spacing: 0)
    }

    /// Template assets contain only the mark, never the colored tile. Custom or
    /// future providers without one use their configured SF Symbol. Account IDs
    /// resolve through the same visual identity lookup as colored icons.
    static func providerIcon(for providerId: String, native: Bool, dark: Bool) -> NSImage {
        let assetName = ProviderVisualIdentityLookup.iconAssetName(for: providerId)
        let ink: NSColor = dark ? .white : .black
        if native {
            if let mask = NSImage(named: assetName + "MenuBar") {
                return fittedProviderIcon(mask, ink: ink)
            }
            return symbolImage(ProviderVisualIdentityLookup.symbolIcon(for: providerId), color: ink)
        }
        guard let source = NSImage(named: assetName), source.size.width > 0, source.size.height > 0 else {
            return symbolImage(ProviderVisualIdentityLookup.symbolIcon(for: providerId), color: .labelColor)
        }
        return fittedProviderIcon(source)
    }

    /// Draw into our non-template composite: making only a child NSImage a
    /// template does not tint it once flattened with colored quota text. Fixed
    /// ink comes from the status button's actual appearance, not the app theme.
    /// Do not mutate NSImage(named:) instances shared by the popover.
    static func fittedProviderIcon(_ source: NSImage, ink: NSColor? = nil) -> NSImage {
        guard source.size.width > 0, source.size.height > 0 else { return NSImage(size: .zero) }
        let size = NSSize(width: 16, height: 16)
        let scale = min(size.width / source.size.width, size.height / source.size.height)
        let fitted = NSSize(width: source.size.width * scale, height: source.size.height * scale)
        let icon = NSImage(size: size, flipped: false) { bounds in
            let rect = NSRect(x: (bounds.width - fitted.width) / 2,
                              y: (bounds.height - fitted.height) / 2,
                              width: fitted.width, height: fitted.height)
            source.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            if let ink {
                ink.setFill()
                bounds.fill(using: .sourceIn)
            }
            return true
        }
        icon.isTemplate = false
        return icon
    }

    /// The glyph shown while a Claude Code session is working.
    static let sessionGlyphSymbol = "terminal.fill"

    /// The symbol for the status icon drawn when there is no usage text, or
    /// nil when the session glyph stands in for it. A theme whose icon is the
    /// outline of the glyph (CLI's `terminal`) gets one terminal that fills in
    /// while Claude works, instead of an outline beside a filled copy.
    static func statusIconSymbol(theme: any AppThemeProvider, status: QuotaStatus,
                                 besideSessionGlyph: Bool) -> String? {
        guard let themeIcon = theme.statusBarIconName else {
            return fallbackIconName(for: status)
        }
        if besideSessionGlyph, sessionGlyphFillsIn(themeIcon) {
            return nil
        }
        return themeIcon
    }

    /// The session glyph's colour. It is the session phase colour, except when
    /// the glyph stands in for the theme's status icon: that one terminal is
    /// then the only place the quota status shows, so its shape says Claude is
    /// working and its colour keeps saying how the quota is doing. Otherwise a
    /// critical quota would look healthy for as long as a session runs.
    static func sessionGlyphColor(phase: ClaudeSession.Phase, theme: any AppThemeProvider,
                                  status: QuotaStatus, showsUsageText: Bool,
                                  darkMenuBar: Bool) -> Color {
        guard !showsUsageText, let themeIcon = theme.statusBarIconName,
              sessionGlyphFillsIn(themeIcon) else {
            return phase.color
        }
        return theme.menuBarStatusColor(for: status, darkMenuBar: darkMenuBar)
    }

    /// Whether a theme's icon is the outline of the session glyph.
    private static func sessionGlyphFillsIn(_ themeIcon: String) -> Bool {
        themeIcon + ".fill" == sessionGlyphSymbol
    }

    private static func fallbackIconName(for status: QuotaStatus) -> String {
        switch status {
        case .depleted: "chart.bar.xaxis"
        case .critical: "exclamationmark.triangle.fill"
        case .warning, .healthy: "chart.bar.fill"
        }
    }

    /// Renders an SF Symbol tinted with a fixed color, since the status item
    /// image is non-template (theme colors must survive menu bar appearance).
    private static func symbolImage(_ name: String, color: NSColor) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: name)?
            .withSymbolConfiguration(configuration) else {
            return NSImage(size: .zero)
        }
        let size = symbol.size
        let tinted = NSImage(size: size, flipped: false) { rect in
            symbol.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.isTemplate = false
        return tinted
    }

    /// Composites images horizontally, vertically centered.
    private static func hStack(_ images: [NSImage], spacing: CGFloat) -> NSImage {
        let images = images.filter { $0.size.width > 0 }
        guard !images.isEmpty else { return NSImage(size: .zero) }

        let width = images.map(\.size.width).reduce(0, +) + spacing * CGFloat(images.count - 1)
        let height = images.map(\.size.height).max() ?? 0
        let composed = NSImage(size: NSSize(width: ceil(width), height: ceil(height)), flipped: false) { _ in
            var x: CGFloat = 0
            for image in images {
                image.draw(at: NSPoint(x: x, y: (height - image.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
                x += image.size.width + spacing
            }
            return true
        }
        composed.isTemplate = false
        return composed
    }

    // MARK: - Countdown Tick

    /// One second on, one second off — half the cadence a digital clock
    /// blinks its separator at, so the pulse reads as a slow 1 Hz beat. Also
    /// the rate the label re-reads the wall clock, so a countdown advances
    /// within about a second of the true minute boundary.
    ///
    /// Deliberately equal to `minimumWriteInterval`, and never fired early by
    /// the runloop: a 0.5s tick under the 1s write gate would replace the
    /// bright phase with the dim one inside every window, leaving the colon
    /// permanently dimmed (the pulse would die). At 1s each phase lands on the
    /// window boundary and writes alternate cleanly.
    private static let blinkInterval: TimeInterval = 1.0

    /// Minimum spacing between actual status-item writes. The tick runs at the
    /// same rate (see `blinkInterval`), but probe refreshes, hook events and
    /// wake repaints can still render between ticks, and macOS 26's Control
    /// Center status-items XPC service aborts under a rapid stream of updates
    /// (issue #281) — so every render is coalesced through the gate.
    private static let minimumWriteInterval: TimeInterval = 1.0

    /// Starts watching whether a duration is shown at all, running the
    /// countdown tick only while one is. Sibling of `startMonitoringLifecycle`.
    ///
    /// Before this existed the label had no clock: the countdown text is
    /// computed fresh on every draw, but nothing *caused* a draw on a time
    /// basis. It advanced only as a side effect of something else changing — a
    /// probe result, a Claude Code hook event, opening the dropdown — so on an
    /// idle machine with background refresh off it could sit visibly stale.
    private func startBlinkLifecycle() {
        guard blinkSync == nil else { return }
        let sync = ObservationRenderSync<Bool>(
            read: { [self] in settings.menuBarDurationEnabled },
            render: { [self] showsDuration in
                showsDuration ? startBlinkTimer() : stopBlinkTimer()
            }
        )
        blinkSync = sync
        sync.start()
    }

    private func startBlinkTimer() {
        guard blinkTimer == nil else { return }
        let timer = Timer(timeInterval: Self.blinkInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.blinkPhase.toggle()
                // refreshNow, not renderNow: the tick must keep the equality
                // check so a colon-less label ("2d") never repaints.
                self.labelSync?.refreshNow()
            }
        }
        // .common, not the default mode: a runloop in tracking mode (any menu
        // open) would otherwise stall the tick and freeze the colon mid-pulse.
        RunLoop.main.add(timer, forMode: .common)
        blinkTimer = timer
    }

    private func stopBlinkTimer() {
        guard blinkTimer != nil else { return }
        blinkTimer?.invalidate()
        blinkTimer = nil
        // Never leave the colon parked in its dimmed phase.
        blinkPhase = true
        labelSync?.refreshNow()
    }

    // MARK: - Background Refresh Lifecycle

    /// Identity for the background-refresh loop — replaces the `.task(id:)`
    /// that lived on the (freeze-prone) SwiftUI label.
    struct RefreshLoopKey: Equatable {
        var isEnabled: Bool
        var seconds: Int
        var providerIds: [String]?
        var adaptive: Bool
    }

    /// Starts watching the refresh cadence/target settings and (re)starts the
    /// monitoring loop whenever they change. Call once at app startup.
    func startMonitoringLifecycle() {
        guard loopSync == nil else { return }
        let sync = ObservationRenderSync(
            read: { [self] in currentRefreshLoopKey() },
            render: { [self] key in restartMonitoring(key) }
        )
        loopSync = sync
        sync.start()
    }

    private func currentRefreshLoopKey() -> RefreshLoopKey {
        let interval = settings.refreshInterval
        return RefreshLoopKey(
            isEnabled: interval.isEnabled,
            seconds: interval.seconds ?? 0,
            providerIds: backgroundRefreshProviderIds,
            adaptive: settings.adaptiveRefreshEnabled
        )
    }

    /// While the dropdown is closed we only need the menu-bar provider(s)
    /// fresh, so narrow the periodic refresh to the selected + configured
    /// menu-bar provider when a menu-bar readout is on; otherwise just the
    /// selected provider. Disabled providers are dropped (issue #67).
    private var backgroundRefreshProviderIds: [String]? {
        guard settings.menuBarPercentageEnabled || settings.menuBarDurationEnabled else { return nil }
        let enabledProviderIds = Set(monitor.lineup.map(\.id))
        var seen = Set<String>()
        return ([monitor.selectedProviderId, settings.menuBarPercentageProviderId]
            + settings.menuBarAdditionalProviderIds)
            .filter { enabledProviderIds.contains($0) && seen.insert($0).inserted }
    }

    private func restartMonitoring(_ key: RefreshLoopKey) {
        streamConsumer?.cancel()
        streamConsumer = nil
        guard key.isEnabled else {
            monitor.stopMonitoring()
            return
        }
        AppLog.monitor.info("Background refresh starting (interval: \(key.seconds)s\(key.adaptive ? ", faster while a quota moves" : ""), providers: \(key.providerIds?.joined(separator: ",") ?? "selected"))")
        let stream = monitor.startMonitoring(
            interval: .seconds(key.seconds),
            providerIds: key.providerIds,
            adaptive: key.adaptive
        )
        streamConsumer = Task {
            // Each refresh tick imperatively forces a repaint. We can't rely on
            // the @Observable chain alone: after long idle it can stop delivering
            // invalidations (issue #192), freezing the menu-bar image even while
            // probes keep succeeding. renderNow() dedupes inside render(), so this
            // is cheap and only repaints when the composed image actually changed.
            for await _ in stream {
                self.labelSync?.renderNow()
            }
        }
    }
}

/// Pulses the separator colon of an H:MM countdown by fading it, shared by both
/// status-bar renderers.
///
/// Fading rather than hiding is deliberate. The label is drawn in
/// `monospacedDigitSystemFont`, where only the *digits* are fixed-width —
/// punctuation stays proportional. Substituting a space for the colon would
/// therefore change the label's width twice a second and shove every menu bar
/// item to its left. The glyph always draws at full size; only its alpha
/// changes, so the metrics are identical in both phases.
enum CountdownColonStyle {
    /// Alpha of the colon in its dimmed phase. Low enough to read as a pulse,
    /// high enough that the time never looks like it lost a character.
    private static let dimmedAlpha: CGFloat = 0.25

    /// Dims the countdown colons in `attributed` when the blink phase is off.
    /// A no-op in the visible phase, and for any text with no countdown colon.
    @MainActor
    static func apply(colonVisible: Bool, to attributed: NSMutableAttributedString, baseColor: Color) {
        guard !colonVisible else { return }
        let text = attributed.string
        let ranges = CountdownColon.ranges(in: text)
        guard !ranges.isEmpty else { return }

        let dimmed = NSColor(baseColor).withAlphaComponent(dimmedAlpha)
        for range in ranges {
            attributed.addAttribute(.foregroundColor, value: dimmed, range: NSRange(range, in: text))
        }
    }
}

/// Renders status text as an original-color image because macOS can ignore
/// `Text.foregroundStyle` inside a menu bar item.
/// A label drawn as a printed chip: a pill in `fill`, outlined in `ink`,
/// on a small hard shadow — sized to stay inside the menu bar's 22 pt.
enum StatusBarChipRenderer {
    static let outline: CGFloat = 1.5
    static let shadowOffset: CGFloat = 1.5

    @MainActor
    static func chip(_ content: NSImage, fill: Color, ink: Color, shadow: Bool) -> NSImage {
        let horizontalPadding: CGFloat = 6
        let pillHeight = min(content.size.height + 4, 19)
        let pillWidth = ceil(content.size.width) + horizontalPadding * 2
        let lift = shadow ? shadowOffset : 0
        let size = NSSize(width: pillWidth + lift + outline, height: pillHeight + lift + outline)
        let image = NSImage(size: size, flipped: false) { _ in
            // The pill sits top-left; its shadow falls down and to the right.
            let pill = NSRect(x: outline / 2, y: lift + outline / 2, width: pillWidth, height: pillHeight)
            let radius = pillHeight / 2
            if shadow {
                NSColor(ink).setFill()
                NSBezierPath(roundedRect: pill.offsetBy(dx: lift, dy: -lift), xRadius: radius, yRadius: radius).fill()
            }
            let path = NSBezierPath(roundedRect: pill, xRadius: radius, yRadius: radius)
            NSColor(fill).setFill()
            path.fill()
            path.lineWidth = outline
            NSColor(ink).setStroke()
            path.stroke()
            let origin = NSPoint(x: pill.midX - content.size.width / 2, y: pill.midY - content.size.height / 2)
            content.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        image.isTemplate = false
        return image
    }
}

enum StatusBarPercentageImageRenderer {
    @MainActor
    static func image(text: String, color: Color, colonVisible: Bool = true) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(color),
        ]
        let attributedText = NSMutableAttributedString(string: text, attributes: attributes)
        CountdownColonStyle.apply(colonVisible: colonVisible, to: attributedText, baseColor: color)
        let textSize = attributedText.size()
        let imageSize = NSSize(width: ceil(textSize.width), height: ceil(textSize.height))
        let image = NSImage(size: imageSize, flipped: false) { _ in
            attributedText.draw(at: .zero)
            return true
        }
        image.isTemplate = false

        return image
    }
}

/// Renders a dual-window label as two vertically stacked lines in one image,
/// so the label takes roughly half the menu bar width of the joined "A | B"
/// form. Sibling of `StatusBarPercentageImageRenderer`: same original-color
/// rationale (macOS can ignore `Text.foregroundStyle` in a menu bar item, and
/// each line must keep its own window's status color), but a smaller font so
/// both lines fit inside the menu bar's usable height.
///
/// The line size is user-selectable (`MenuBarStackedSize`): Small keeps the
/// original 9pt look, Medium and Large render 10pt and 11pt. At those larger
/// sizes the two natural line boxes no longer fit inside the 22pt clamp, so
/// the renderer verifies the two lines' measured glyph ink cannot collide and
/// switches anchoring strategies when it would (see `image(top:bottom:size:)`).
enum StatusBarStackedImageRenderer {
    /// The menu bar's usable content height. Status-item images taller than
    /// this get clipped or scaled by the system, so the stack never exceeds it.
    private static let maxHeight: CGFloat = 22

    /// Vertical breathing room between the two lines. When the two natural
    /// line heights plus this gap overflow `maxHeight`, the lines keep their
    /// top/bottom anchors and the overflow is absorbed by the gap and the
    /// fonts' descender space instead of clipping a line.
    private static let lineSpacing: CGFloat = 1

    /// Safety inset above the image's bottom edge when ink anchoring engages.
    /// AppKit's string drawing rounds baselines to pixel boundaries, which can
    /// land actual glyph pixels up to ~0.4pt below the analytic glyph-path
    /// bounds (measured), so pinning ink to exactly y = 0 could shave the
    /// bottom row off descenders.
    private static let bottomInkInset: CGFloat = 0.5

    @MainActor
    static func image(
        top: (text: String, color: Color),
        bottom: (text: String, color: Color),
        size: MenuBarStackedSize = .default,
        colonVisible: Bool = true
    ) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: size.stackedLinePointSize, weight: .semibold)
        // Each line carries its own countdown (or none), so each is styled
        // independently — but both share the phase, so the two colons pulse
        // together instead of drifting against each other.
        func attributedLine(_ line: (text: String, color: Color)) -> NSAttributedString {
            let attributed = NSMutableAttributedString(string: line.text, attributes: [
                .font: font,
                .foregroundColor: NSColor(line.color),
            ])
            CountdownColonStyle.apply(colonVisible: colonVisible, to: attributed, baseColor: line.color)
            return attributed
        }
        let topLine = attributedLine(top)
        let bottomLine = attributedLine(bottom)

        // Lines stay left-aligned: the image is as wide as the wider line and
        // both draw from x = 0, matching how the two windows read as a list.
        let width = ceil(max(topLine.size().width, bottomLine.size().width))
        let naturalHeight = topLine.size().height + lineSpacing + bottomLine.size().height
        let height = min(maxHeight, ceil(naturalHeight))

        // Default layout: line boxes anchored to the image edges, bottom line
        // at y = 0 and the top line's box against the top edge, with any clamp
        // deficit absorbed by the gap and the fonts' descender space. This is
        // the original Small rendering, byte-identical when no collision.
        var topOriginY = height - topLine.size().height
        var bottomOriginY: CGFloat = 0

        // Collision check: at 10pt a descender-bearing top line, and at 11pt
        // every realistic pairing, would let the glyphs themselves overlap
        // under box anchoring (measured -0.3 to -2.2pt of ink clearance).
        // When the measured glyph ink of the two lines would touch, switch to
        // INK anchoring: pin the bottom line's lowest ink just above y = 0 and
        // the top line's highest ink to the top edge. Line boxes may then
        // overflow the image, but a line box is mostly empty ascender and
        // descender allowance; reclaiming that padding restores over +3pt of
        // clearance at 11pt for realistic labels while nothing clips. Small
        // (9pt) always measures positive clearance here, so its rendering is
        // untouched. A line drawn at origin y has its baseline at
        // y + boxHeight - font.ascender, and ink bounds are baseline-relative.
        let topInk = inkBounds(of: topLine)
        let bottomInk = inkBounds(of: bottomLine)
        if !topInk.isNull, !bottomInk.isNull {
            let topInkBottom = topOriginY + topLine.size().height - font.ascender + topInk.minY
            let bottomInkTop = bottomOriginY + bottomLine.size().height - font.ascender + bottomInk.maxY
            if topInkBottom - bottomInkTop < 0 {
                bottomOriginY = bottomInkInset - (bottomLine.size().height - font.ascender) - bottomInk.minY
                topOriginY = height - (topLine.size().height - font.ascender) - topInk.maxY
            }
        }

        // flipped: false, so y grows upward: the bottom line sits at the
        // bottom and the top line is anchored to the image's top edge.
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            bottomLine.draw(at: NSPoint(x: 0, y: bottomOriginY))
            topLine.draw(at: NSPoint(x: 0, y: topOriginY))
            return true
        }
        image.isTemplate = false

        return image
    }

    /// Tight glyph-path bounds of the line's ink, relative to its baseline
    /// origin (CoreText convention: y = 0 is the baseline, descenders are
    /// negative). Null for a line with no ink, e.g. all whitespace.
    private static func inkBounds(of line: NSAttributedString) -> CGRect {
        CTLineGetBoundsWithOptions(CTLineCreateWithAttributedString(line), [.useGlyphPathBounds])
    }
}

extension MenuBarStackedSize {
    /// The point size each stacked line renders at. This mapping lives in the
    /// App layer (not Domain) because it is a rendering concern: Domain models
    /// the user's choice, the renderer decides what it means in points. The
    /// values are capped at 11pt because two lines of measured glyph ink must
    /// still fit inside the menu bar's 22pt content height (see
    /// `StatusBarStackedImageRenderer`).
    var stackedLinePointSize: CGFloat {
        switch self {
        case .small: 9
        case .medium: 10
        case .large: 11
        }
    }

    /// SF Symbol for the settings choice chip. Every chip in the menu bar
    /// section carries a leading icon, so the size options do too.
    var choiceIconName: String {
        switch self {
        case .small: "textformat.size.smaller"
        case .medium: "textformat.size"
        case .large: "textformat.size.larger"
        }
    }
}
