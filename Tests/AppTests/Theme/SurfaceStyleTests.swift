import AppKit
import SwiftUI
import Testing
@testable import ClaudeBar

/// A theme says how its surfaces are drawn; views only say what a surface is.
/// A new look is a new `SurfaceStyle`, never an edit to a view.
@MainActor
@Suite
struct SurfaceStyleTests {
    @Test(arguments: ["light", "dark", "cli", "christmas", "pop", "platformer"])
    func `should paint every existing theme's surfaces as before`(id: String) throws {
        let theme = try #require(ThemeRegistry.shared.theme(for: id))
        #expect(theme.surfaceStyle.base is PaintedSurfaceStyle)
    }

    @Test func `should offer Liquid Glass among the built-in themes`() {
        #expect(ThemeRegistry.shared.theme(for: "glass")?.displayName == "Liquid Glass")
    }

    @Test func `should draw Liquid Glass surfaces as glass`() {
        #expect(LiquidGlassTheme().surfaceStyle.base is GlassSurfaceStyle)
    }

    @Test func `should keep the glass when the person chose their own status colours`() {
        let policy = StatusColorPolicy(
            overrides: StatusColorOverrides(healthy: RGBColorValue(red: 0, green: 1, blue: 0)),
            highContrastEnabled: false
        )
        let theme = ThemeRegistry.shared.resolveTheme(
            for: "glass", systemColorScheme: .dark, statusColors: policy
        )
        #expect(theme is StatusColorOverridingTheme)
        #expect(theme.surfaceStyle.base is GlassSurfaceStyle)
        #expect(theme.colorScheme == .dark)
    }

    @Test func `should let the desktop show through the Liquid Glass popover`() {
        #expect(LiquidGlassTheme().backdrop == nil)
        #expect(DarkTheme().backdrop != nil)
    }

    // MARK: - A chosen chip

    /// The letters' and the fill's colours of a chosen chip, as printed on a
    /// card of the theme's: the left half stands for the letters.
    private func chosenChipColors(in theme: any AppThemeProvider) throws -> (letters: RGBColorValue, fill: RGBColorValue) {
        let chip = HStack(spacing: 0) { Rectangle(); Color.clear }
            .frame(width: 40, height: 20)
            .surface(.segment, in: Rectangle(), selected: true)
            .padding(20)
            .surface(.card, in: Rectangle())
            .background(theme.backgroundGradient)
            .environment(\.appTheme, theme)
        let image = try #require(ImageRenderer(content: chip).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        func color(x: Int) throws -> RGBColorValue {
            let color = try #require(bitmap.colorAt(x: x, y: 30)?.usingColorSpace(.sRGB))
            return RGBColorValue(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
        }
        return (try color(x: 30), try color(x: 50))
    }

    @Test(arguments: ["light", "dark", "cli", "christmas", "pop", "platformer"])
    func `should keep a chosen chip's words readable (#791)`(id: String) throws {
        let theme = try #require(ThemeRegistry.shared.theme(for: id))
        let chip = try chosenChipColors(in: theme)
        #expect(RGBColorValue.contrastRatio(chip.letters, chip.fill) >= 4.5)
    }

    // MARK: - Colour scheme

    @Test(arguments: [
        ("light", ColorScheme.light), ("pop", .light), ("platformer", .light),
        ("dark", .dark), ("cli", .dark), ("christmas", .dark), ("glass", .dark),
    ])
    func `should print each theme in its own colour scheme`(id: String, scheme: ColorScheme) throws {
        let theme = try #require(ThemeRegistry.shared.theme(for: id))
        #expect(theme.colorScheme == scheme)
    }

    @Test func `should follow macOS when the theme is System`() {
        #expect(SystemTheme().colorScheme == nil)
    }
}

/// Which finish a glass surface gets, from what this Mac can draw and what
/// the person asked for.
@Suite
struct GlassFinishTests {
    private let black = GlassTint(white: 0, opacity: 0.28)

    @Test func `should draw Liquid Glass on macOS 26`() {
        let finish = GlassFinish(osMajorVersion: 26, reduceTransparency: false, tint: black)
        #expect(finish == .liquidGlass(fillsTintBehind: false))
    }

    @Test func `should fill a near-black tint behind clear glass on macOS 27`() {
        let finish = GlassFinish(osMajorVersion: 27, reduceTransparency: false, tint: black)
        #expect(finish == .liquidGlass(fillsTintBehind: true))
    }

    @Test func `should keep a light tint inside the glass on macOS 27`() {
        let light = GlassTint(white: 1, opacity: 0.22)
        let finish = GlassFinish(osMajorVersion: 27, reduceTransparency: false, tint: light)
        #expect(finish == .liquidGlass(fillsTintBehind: false))
    }

    @Test func `should fall back to material before macOS 26`() {
        #expect(GlassFinish(osMajorVersion: 15, reduceTransparency: false, tint: black) == .material)
    }

    @Test(arguments: [15, 26, 27])
    func `should draw solid surfaces when Reduce Transparency is on`(os: Int) {
        #expect(GlassFinish(osMajorVersion: os, reduceTransparency: true, tint: black) == .solid)
    }
}

/// The theme's light or dark reaches the windows themselves, so their
/// material (what glass is made of) turns dark with a dark theme.
@MainActor
@Suite
struct WindowAppearanceTests {
    @Test func `should make every window dark for a dark theme`() {
        #expect(WindowAppearance(for: .dark).name == .darkAqua)
    }

    @Test func `should make every window light for a light theme`() {
        #expect(WindowAppearance(for: .light).name == .aqua)
    }

    @Test func `should leave windows to macOS when the theme follows it`() {
        #expect(WindowAppearance(for: nil).name == nil)
    }
}
