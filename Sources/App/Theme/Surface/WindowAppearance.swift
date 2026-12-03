import AppKit
import SwiftUI

/// The theme's light or dark, told to the app itself. `preferredColorScheme`
/// reaches the views but not a window's own material, which is what glass is
/// made of; without this a dark theme's glass would render light.
@MainActor
struct WindowAppearance {
    let name: NSAppearance.Name?

    init(for scheme: ColorScheme?) {
        name = switch scheme {
        case .dark: .darkAqua
        case .light: .aqua
        case nil: nil
        @unknown default: nil
        }
    }

    func apply() {
        let wanted = name.flatMap(NSAppearance.init(named:))
        guard NSApplication.shared.appearance?.name != wanted?.name else { return }
        NSApplication.shared.appearance = wanted
    }
}
