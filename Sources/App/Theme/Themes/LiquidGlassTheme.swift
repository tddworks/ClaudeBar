import SwiftUI

// MARK: - Liquid Glass Theme

/// macOS Liquid Glass: the popover is clear glass the desktop bends through,
/// under a black shade; cards are dark-tinted glass, pills and buttons glass. Before macOS 26 it falls
/// back to the system's material; with Reduce Transparency it is solid.
public struct LiquidGlassTheme: AppThemeProvider {
    // MARK: - Identity

    public let id = "glass"
    public let displayName = "Liquid Glass"
    public let icon = "drop.fill"
    public let colorScheme: ColorScheme? = .dark

    // MARK: - Surfaces

    /// Clear glass under a black shade, dark-tinted glass cards.
    public var surfaceStyle: AnySurfaceStyle { AnySurfaceStyle(GlassSurfaceStyle()) }


    /// None: the desktop shows through the glass.
    @MainActor public var backdrop: AnyView? { nil }

    // MARK: - Background

    /// Only for windows of its own (sheets), which have no desktop behind them.
    public var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [Color(white: 0.07), Color(white: 0.07)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    public var showBackgroundOrbs: Bool { false }

    // MARK: - Cards & Glass

    public var cardGradient: LinearGradient {
        LinearGradient(
            colors: [Color.black.opacity(0.30), Color.black.opacity(0.22)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    public var glassBackground: Color { Color.white.opacity(0.08) }
    public var glassBorder: Color { Color.white.opacity(0.18) }
    public var glassHighlight: Color { Color.white.opacity(0.30) }

    public var cardCornerRadius: CGFloat { 16 }
    public var pillCornerRadius: CGFloat { 20 }

    // MARK: - Typography

    public var textPrimary: Color { Color.white.opacity(0.92) }
    public var textSecondary: Color { Color.white.opacity(0.70) }
    public var textTertiary: Color { Color.white.opacity(0.48) }
    public var fontDesign: Font.Design { .default }

    // MARK: - Status Colors

    public var statusHealthy: Color { Color(red: 0.20, green: 0.84, blue: 0.29) }
    public var statusWarning: Color { Color(red: 1.00, green: 0.75, blue: 0.20) }
    public var statusCritical: Color { Color(red: 1.00, green: 0.42, blue: 0.40) }
    public var statusDepleted: Color { Color(red: 0.90, green: 0.25, blue: 0.30) }

    // MARK: - Accents

    public var accentPrimary: Color { Color(red: 0.25, green: 0.60, blue: 1.00) }
    public var accentSecondary: Color { Color(red: 0.45, green: 0.75, blue: 1.00) }

    public var accentGradient: LinearGradient {
        LinearGradient(colors: [accentSecondary, accentPrimary],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    public var pillGradient: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.28), Color.white.opacity(0.18)],
                       startPoint: .top, endPoint: .bottom)
    }

    public var shareGradient: LinearGradient {
        LinearGradient(colors: [accentSecondary, accentPrimary],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: - Interactive States

    public var hoverOverlay: Color { Color.white.opacity(0.08) }
    public var pressedOverlay: Color { Color.white.opacity(0.14) }

    // MARK: - Progress Bar

    public var progressTrack: Color { Color.white.opacity(0.14) }

    // MARK: - Initializer

    public init() {}
}
