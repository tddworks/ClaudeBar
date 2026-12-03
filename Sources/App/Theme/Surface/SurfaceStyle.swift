import SwiftUI

// MARK: - Surface role

/// What a surface is, said by the view that puts it there. How it is drawn
/// is the theme's `surfaceStyle`.
public enum SurfaceRole: Sendable, CaseIterable {
    /// The popover itself.
    case panel
    /// A card of content.
    case card
    /// A tab, badge or chip.
    case pill
    /// A round button.
    case control
    /// A filter chip or a picker's segment: reads as a choice inside a card,
    /// unlike the navigation pills.
    case segment
    /// What segments, or a row's bar, sit in.
    case track
    /// A pill that says a status, in the status's colour (`tint`).
    case status
}

// MARK: - Configuration

/// Everything a style needs to draw one surface.
@MainActor
public struct SurfaceConfiguration {
    public let role: SurfaceRole
    public let shape: AnyShape
    public let theme: any AppThemeProvider
    /// The content the surface stands behind.
    public let content: AnyView
    /// A chip or tab that is on, or the one main action.
    public var isSelected = false
    /// Under the pointer.
    public var isHovered = false
    /// The colour the surface speaks in: a status pill's status.
    public var tint: Color?
}

// MARK: - Style

/// How a theme draws its surfaces, shaped like SwiftUI's `ButtonStyle`.
/// A new look is a new type conforming to this; no view changes for it.
public protocol SurfaceStyle: Sendable {
    associatedtype Body: View
    @MainActor @ViewBuilder func makeBody(_ configuration: SurfaceConfiguration) -> Body
}

/// A theme's one surface style, whatever its type.
public struct AnySurfaceStyle: Sendable {
    /// The style inside, for the rare caller that needs to know its look.
    public let base: any SurfaceStyle

    public init(_ style: some SurfaceStyle) {
        base = style
    }

    @MainActor func makeBody(_ configuration: SurfaceConfiguration) -> AnyView {
        AnyView(base.makeBody(configuration))
    }
}

public extension AnySurfaceStyle {
    /// Gradients, lines and shadows: every theme before Liquid Glass.
    static let painted = AnySurfaceStyle(PaintedSurfaceStyle())
}
