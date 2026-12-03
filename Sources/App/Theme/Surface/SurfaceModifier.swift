import SwiftUI

/// Hands a surface to the theme's style. Decides nothing itself.
private struct SurfaceModifier: ViewModifier {
    let role: SurfaceRole
    let shape: AnyShape?
    var isSelected = false
    var isHovered = false
    var tint: Color?
    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        theme.surfaceStyle.makeBody(SurfaceConfiguration(
            role: role,
            shape: shape ?? role.defaultShape(in: theme),
            theme: theme,
            content: AnyView(content),
            isSelected: isSelected,
            isHovered: isHovered,
            tint: tint
        ))
    }
}

extension SurfaceRole {
    /// The shape a role takes when the view names none.
    @MainActor
    func defaultShape(in theme: any AppThemeProvider) -> AnyShape {
        switch self {
        case .panel: AnyShape(Rectangle())
        case .card: AnyShape(RoundedRectangle(cornerRadius: theme.cardCornerRadius))
        case .pill, .status: AnyShape(RoundedRectangle(cornerRadius: theme.pillCornerRadius))
        case .control, .segment, .track: theme.controlShape
        }
    }
}

extension View {
    /// Puts this view on a surface of the theme's: `.surface(.card)`,
    /// `.surface(.pill, in: Capsule())`. The view says what it is; the
    /// theme's `surfaceStyle` says how it looks.
    /// `selected`: a chip or tab that is on, or the one main action.
    public func surface(_ role: SurfaceRole, in shape: some Shape,
                        selected: Bool = false, hovered: Bool = false) -> some View {
        modifier(SurfaceModifier(role: role, shape: AnyShape(shape), isSelected: selected, isHovered: hovered))
    }

    /// A status pill in the status's colour: `.surface(.status, tint: color)`.
    public func surface(_ role: SurfaceRole, tint: Color) -> some View {
        modifier(SurfaceModifier(role: role, shape: nil, tint: tint))
    }

    /// Puts this view on a surface in its role's own shape.
    public func surface(_ role: SurfaceRole, selected: Bool = false, hovered: Bool = false) -> some View {
        modifier(SurfaceModifier(role: role, shape: nil, isSelected: selected, isHovered: hovered))
    }
}
