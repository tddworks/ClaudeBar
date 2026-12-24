import SwiftUI
import Quotas
import DataSources
import Providers

/// Displays a single extension metric card with value, unit, progress bar, and optional delta.
/// Follows the same glassmorphism style as DailyUsageCardView.
struct ExtensionMetricCardView: View {
    let metric: ExtensionMetric
    let delay: Double

    @Environment(\.appTheme) private var theme
    @State private var isHovering = false
    @State private var animateProgress = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header row with icon and label
            HStack(alignment: .top, spacing: 0) {
                HStack(spacing: 5) {
                    if let iconName = metric.icon {
                        Image(systemName: iconName)
                            .popoverFont(9, weight: .bold)
                            .foregroundStyle(accentColor)
                    }

                    Text(metric.label.uppercased())
                        .popoverFont(8, weight: .medium)
                        .foregroundStyle(theme.textSecondary)
                        .tracking(0.3)
                }

                Spacer(minLength: 4)
            }

            // Large value display
            HStack(alignment: .firstTextBaseline) {
                Text(metric.value)
                    .popoverDisplayFont(24)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Spacer()

                Text(metric.unit)
                    .popoverFont(11, weight: .medium)
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            // Progress bar (if progress provided)
            if let progress = metric.progress {
                QuotaProgressBar(
                    percent: progress * 100,
                    fill: LinearGradient(
                        colors: [accentColor.opacity(0.8), accentColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    animate: animateProgress,
                    delay: delay
                )
            }

            // When the count starts over, as on a quota's card
            if let countdown = metric.resetCountdown(at: Date()) {
                HStack(spacing: 3) {
                    Image(systemName: "clock.fill")
                        .popoverFont(7)

                    Text(countdown)
                        .popoverFont(8, weight: .medium)
                }
                .foregroundStyle(theme.textTertiary)
                .lineLimit(1)
            }

            // Delta comparison line
            if let delta = metric.delta {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.triangle.swap")
                        .popoverFont(7)

                    Text(deltaText(delta))
                        .popoverFont(8, weight: .medium)
                }
                .foregroundStyle(theme.textTertiary)
                .lineLimit(1)
            }
        }
        .padding(12)
        .surface(.card)
        .scaleEffect(isHovering ? 1.015 : 1.0)
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .onHover { isHovering = $0 }
        .onAppear {
            animateProgress = true
        }
    }

    // MARK: - Private

    private var accentColor: Color {
        if let hex = metric.color {
            return Color(hex: hex) ?? theme.accentPrimary
        }
        return theme.accentPrimary
    }

    private func deltaText(_ delta: MetricDelta) -> String {
        if let pct = delta.percent {
            return "Vs \(delta.vs) \(delta.value) (\(String(format: "%.1f", abs(pct)))%)"
        }
        return "Vs \(delta.vs) \(delta.value)"
    }
}

// MARK: - Color from Hex

extension Color {
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard hex.count == 6,
              let int = UInt64(hex, radix: 16) else {
            return nil
        }
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
