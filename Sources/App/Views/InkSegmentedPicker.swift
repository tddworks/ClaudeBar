import SwiftUI
import DataSources
import Providers

/// A segmented picker in an outlined theme's ink: one outlined capsule, the
/// chosen option filled with ink, which slides to the option you pick.
/// macOS can't restyle SwiftUI's segmented `Picker`, so this draws its own
/// look (round, or square in a theme with square controls) and hands VoiceOver a real `Picker` for the same choice.
struct InkSegmentedPicker<Option: Hashable & Identifiable>: View {
    let title: String
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                segment(option)
            }
        }
        .padding(2)
        .surface(.track)
        .accessibilityRepresentation {
            Picker(title, selection: $selection) {
                ForEach(options) { option in
                    Text(label(option)).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private func segment(_ option: Option) -> some View {
        let isOn = selection == option
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selection = option }
        } label: {
            Text(label(option))
                .font(theme.font(size: 9.5, weight: .heavy))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .contentShape(theme.controlShape)
        }
        .buttonStyle(.plain)
        .surface(.segment, selected: isOn)
    }
}
