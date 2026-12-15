import Testing
import AppKit
@testable import ClaudeBar

/// Each window of a dual-window readout keeps its own status colour, in the
/// stacked form and in the single-line form alike. The single-line drawing
/// used to paint the whole joined text with the worse of the two statuses, so
/// a healthy window read as warning beside a worse one (5h green and 7d amber
/// stacked, yet both amber on one line).
@Suite @MainActor
struct MenuBarDualWindowColorsTests {
    private func pixels(_ image: NSImage) throws -> NSBitmapImageRep {
        // Force deferred drawing at Retina scale; do not depend on NSApp's theme.
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(image.size.width * 2),
            pixelsHigh: Int(image.size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = image.size
        let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }

    /// The quota text starts after the 16pt provider logo and the 3pt spacing
    /// (38 bitmap pixels at Retina scale), so the scans below see only the
    /// readout's own ink, never the logo's artwork.
    private let quotaTextOriginX = 38

    /// Bitmap columns and rows holding solid ink within `tolerance` of `expected`.
    private func ink(of bitmap: NSBitmapImageRep, near expected: NSColor, tolerance: CGFloat = 0.08) throws
        -> (columns: [Int], rows: [Int]) {
        var columns = Set<Int>(), rows = Set<Int>()
        for y in 0..<bitmap.pixelsHigh {
            for x in quotaTextOriginX..<bitmap.pixelsWide {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), c.alphaComponent > 0.6 else { continue }
                if abs(c.redComponent - expected.redComponent) < tolerance,
                   abs(c.greenComponent - expected.greenComponent) < tolerance,
                   abs(c.blueComponent - expected.blueComponent) < tolerance {
                    columns.insert(x)
                    rows.insert(y)
                }
            }
        }
        return (columns.sorted(), rows.sorted())
    }

    private func colors(_ theme: any AppThemeProvider) -> (healthy: NSColor, warning: NSColor) {
        (NSColor(theme.menuBarStatusColor(for: .healthy, darkMenuBar: true)).usingColorSpace(.deviceRGB)!,
         NSColor(theme.menuBarStatusColor(for: .warning, darkMenuBar: true)).usingColorSpace(.deviceRGB)!)
    }

    @Test(arguments: [false, true])
    func `should tint each window by its own status in both label forms`(stacked: Bool) throws {
        let theme = DarkTheme()
        let content = StatusItemLabelDriver.LabelContent(
            label: MenuBarLabel(text: "5h 40% | 7d 60%", status: .warning, segments: [
                .init(text: "5h 40%", status: .healthy),
                .init(text: "7d 60%", status: .warning),
            ]),
            primaryProviderId: "codex", primaryProviderName: "Personal",
            fallbackStatus: .warning, sessionPhase: nil, themeModeId: "dark", stacked: stacked
        )
        let bitmap = try pixels(StatusItemLabelDriver.compose(content, theme: theme))
        let (healthy, warning) = colors(theme)
        let healthyInk = try ink(of: bitmap, near: healthy)
        let warningInk = try ink(of: bitmap, near: warning)

        // Both windows' inks are on show — the healthy window is not painted
        // in the readout's worse colour.
        #expect(healthyInk.columns.count > 4, "No healthy ink in the label")
        #expect(warningInk.columns.count > 4, "No warning ink in the label")

        // And each ink fills only its own window's place: 5h's ink never
        // reaches into 7d's rows in the stack, or columns on one line.
        if stacked {
            let healthyRows = healthyInk.rows, warningRows = warningInk.rows
            let separatedVertically = healthyRows.last! < warningRows.first! || healthyRows.first! > warningRows.last!
            #expect(separatedVertically, "Windows' inks share rows: \(healthyRows) vs \(warningRows)")
        } else {
            let separatedHorizontally = healthyInk.columns.last! < warningInk.columns.first!
            #expect(separatedHorizontally, "5h's ink does not sit before 7d's: \(healthyInk.columns) vs \(warningInk.columns)")
        }
    }

    @Test func `should keep the whole single-window label in its own status`() throws {
        let theme = DarkTheme()
        let content = StatusItemLabelDriver.LabelContent(
            label: MenuBarLabel(text: "5h 40%", status: .healthy),
            primaryProviderId: "codex", primaryProviderName: "Personal",
            fallbackStatus: .healthy, sessionPhase: nil, themeModeId: "dark"
        )
        let bitmap = try pixels(StatusItemLabelDriver.compose(content, theme: theme))
        let (healthy, warning) = colors(theme)
        #expect(try ink(of: bitmap, near: healthy).columns.count > 4)
        #expect(try ink(of: bitmap, near: warning).columns.isEmpty, "Single-window label carries a second window's colour")
    }
}
