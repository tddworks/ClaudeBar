import AppKit
import SwiftUI

// MARK: - Tint

/// A glass tint as plain numbers, so the finish can be decided without a
/// `Color` environment.
public struct GlassTint: Sendable, Equatable {
    public let white: Double
    public let opacity: Double

    public init(white: Double, opacity: Double) {
        self.white = white
        self.opacity = opacity
    }

    var color: Color { Color(white: white).opacity(opacity) }

    /// Dark enough that macOS 27 composites it as an opaque-looking material.
    var isNearBlack: Bool { opacity > 0 && white <= 0.2 }
}

// MARK: - Finish

/// Which finish a glass surface gets on this Mac, for this person.
public enum GlassFinish: Equatable, Sendable {
    /// Liquid Glass. `fillsTintBehind`: the tint is a fill under clear glass,
    /// because macOS 27 turns a near-black glass tint opaque.
    case liquidGlass(fillsTintBehind: Bool)
    /// Before macOS 26: the system's material.
    case material
    /// Reduce Transparency: nothing to see through.
    case solid

    public init(osMajorVersion: Int, reduceTransparency: Bool, tint: GlassTint) {
        if reduceTransparency {
            self = .solid
        } else if osMajorVersion < 26 {
            self = .material
        } else {
            self = .liquidGlass(fillsTintBehind: osMajorVersion >= 27 && tint.isNearBlack)
        }
    }
}

// MARK: - Style

/// Liquid Glass: the panel is clear glass the desktop bends through, all the
/// way down; cards are dark-tinted glass, so their words read on any desktop; pills and controls are glass
/// that answers the pointer, a selected one lit with `selectedTint`.
public struct GlassSurfaceStyle: SurfaceStyle {
    public let cardTint: GlassTint
    public let selectedTint: GlassTint
    /// What a card is filled with when Reduce Transparency is on.
    public let solidCard: Color

    public init(
        cardTint: GlassTint = GlassTint(white: 0, opacity: 0.28),
        selectedTint: GlassTint = GlassTint(white: 1, opacity: 0.22),
        solidCard: Color = Color(white: 0.14)
    ) {
        self.cardTint = cardTint
        self.selectedTint = selectedTint
        self.solidCard = solidCard
    }

    @MainActor
    public func makeBody(_ configuration: SurfaceConfiguration) -> some View {
        GlassSurface(style: self, configuration: configuration)
    }
}

/// Reads the environment the finish depends on, then draws it.
private struct GlassSurface: View {
    let style: GlassSurfaceStyle
    let configuration: SurfaceConfiguration
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var role: SurfaceRole { configuration.role }
    private var shape: AnyShape { configuration.shape }
    private var theme: any AppThemeProvider { configuration.theme }

    /// Cards carry the dark tint, a chosen pill or segment the light one.
    private var tint: GlassTint? {
        switch role {
        case .card: style.cardTint
        case .pill, .segment: configuration.isSelected ? style.selectedTint : nil
        case .panel, .control, .track, .status: nil
        }
    }

    private var finish: GlassFinish {
        GlassFinish(
            osMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
            reduceTransparency: reduceTransparency,
            tint: tint ?? GlassTint(white: 1, opacity: 0)
        )
    }

    var body: some View {
        if role == .segment && !configuration.isSelected {
            // An unchosen segment is only its words, on the track's glass.
            configuration.content.foregroundStyle(theme.textSecondary)
        } else if role == .segment {
            surfaced.foregroundStyle(theme.textPrimary)
        } else {
            surfaced
        }
    }

    @ViewBuilder private var surfaced: some View {
        switch finish {
        case .liquidGlass(let fillsTintBehind):
            if #available(macOS 26.0, *) {
                configuration.content
                    .background {
                        if fillsTintBehind, let tint { shape.fill(tint.color) }
                    }
                    .glassEffect(glass(fillsTintBehind: fillsTintBehind), in: shape)
                    .background { if role == .panel { ClearWindow() } }
            } else {
                material
            }
        case .material:
            material
        case .solid:
            configuration.content
                .background(shape.fill(solidFill))
                .overlay(shape.stroke(.white.opacity(0.30), lineWidth: 0.5).allowsHitTesting(false))
        }
    }

    @available(macOS 26.0, *)
    private func glass(fillsTintBehind: Bool) -> Glass {
        switch role {
        case .panel: return .clear
        case .track: return .regular
        case .status:
            // Glass lit faintly with the status, so the dot and word carry it.
            return configuration.tint.map { .regular.tint($0.opacity(0.18)) } ?? .regular
        case .control: return .regular.interactive()
        case .card, .pill, .segment:
            if fillsTintBehind { return .clear }
            let base: Glass = role == .card ? .regular : .regular.interactive()
            return tint.map { base.tint($0.color) } ?? base
        }
    }

    private var solidFill: Color {
        switch role {
        case .panel: .black
        case .card, .track: style.solidCard
        case .status: (configuration.tint ?? .clear).opacity(0.35)
        case .pill, .segment, .control: configuration.isSelected ? Color(white: 0.32) : Color(white: 0.2)
        }
    }

    private var material: some View {
        configuration.content
            .background {
                if role == .panel {
                    shape.fill(.ultraThinMaterial)
                } else {
                    shape.fill(.regularMaterial).overlay(shape.fill((tint ?? GlassTint(white: 0, opacity: 0)).color))
                }
            }
            .overlay(shape.stroke(.white.opacity(0.24), lineWidth: 0.5).allowsHitTesting(false))
    }
}

/// The popover's window goes clear and shadowless, so the panel's glass
/// bends the desktop itself, not the window's own material.
private struct ClearWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
        }
    }
}
