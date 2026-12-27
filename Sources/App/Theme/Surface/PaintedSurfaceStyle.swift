import SwiftUI

/// Gradients, lines and shadows, from the theme's values. Pop's and
/// Platformer's paper, ink outline, hard shadow and rivets are their values
/// (`cardBorderWidth`, `cardShadow`, `cardRivetSize`), not another style.
public struct PaintedSurfaceStyle: SurfaceStyle {
    public init() {}

    @MainActor @ViewBuilder
    public func makeBody(_ configuration: SurfaceConfiguration) -> some View {
        let theme = configuration.theme
        let shape = configuration.shape
        switch configuration.role {
        case .panel:
            // The theme's backdrop is the panel; nothing is laid on top.
            configuration.content
        case .card:
            configuration.content
                .background(
                    ZStack {
                        shape.fill(theme.cardGradient).themeShadow(theme)
                        shape.stroke(theme.glassBorder, lineWidth: theme.cardBorderWidth)
                    }
                )
                .themeRivets()
        case .pill:
            // On: the accent, glowing (printed: inked, on a hard shadow).
            // Off: the glass fill, lit under the pointer.
            configuration.content
                .background(
                    ZStack {
                        if configuration.isSelected {
                            if theme.isOutlined {
                                shape.fill(theme.accentGradient).themeShadow(theme, scale: 0.5)
                            } else {
                                shape.fill(theme.accentGradient)
                                    .shadow(color: theme.accentPrimary.opacity(0.3), radius: 6, y: 2)
                            }
                        } else {
                            shape.fill(configuration.isHovered ? theme.hoverOverlay : theme.glassBackground)
                        }
                        shape.stroke(configuration.isSelected && !theme.isOutlined
                                         ? theme.accentPrimary.opacity(0.5) : theme.glassBorder,
                                     lineWidth: theme.cardBorderWidth)
                    }
                )
        case .status:
            // Printed: filled with the status, inked. Otherwise the glass
            // fill, edged in the status.
            let status = configuration.tint ?? theme.statusHealthy
            configuration.content
                .background(
                    shape.fill(theme.isOutlined ? status : theme.glassBackground)
                        .themeShadow(theme, scale: 0.5)
                        .overlay(shape.stroke(theme.isOutlined ? theme.glassBorder : status.opacity(0.5),
                                              lineWidth: theme.isOutlined ? theme.cardBorderWidth * 0.8 : 1))
                )
        case .segment:
            // On: tinted with the accent, in the theme's main text colour
            // (printed: inked with the line colour, lettered in card paper,
            // which only an opaque card can letter). Off: outlined and quiet.
            if configuration.isSelected {
                if theme.isOutlined {
                    configuration.content
                        .foregroundStyle(theme.cardGradient)
                        .background(shape.fill(theme.glassBorder))
                } else {
                    configuration.content
                        .foregroundStyle(theme.textPrimary)
                        .background(shape.fill(theme.accentPrimary.opacity(0.22)))
                        .overlay(shape.stroke(theme.accentPrimary.opacity(0.6), lineWidth: 1))
                }
            } else {
                configuration.content
                    .foregroundStyle(theme.textSecondary)
                    .overlay(shape.stroke(theme.glassBorder.opacity(0.35), lineWidth: 1))
            }
        case .track:
            configuration.content
                .background(shape.fill(theme.cardGradient))
                .overlay(shape.stroke(theme.glassBorder, lineWidth: theme.cardBorderWidth * 0.8))
        case .control:
            configuration.content
                .background(shape.fill(theme.glassBackground).themeShadow(theme, scale: 0.6))
                .overlay(shape.stroke(theme.isOutlined ? theme.glassBorder : .clear,
                                      lineWidth: theme.cardBorderWidth))
        }
    }
}
