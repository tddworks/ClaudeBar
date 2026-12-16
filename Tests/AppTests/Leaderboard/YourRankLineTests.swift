import AppKit
import Foundation
import SwiftUI
import Testing
import Leaderboard
import Providers
import Monitoring
@testable import ClaudeBar

/// *Your rank* past the first hundred: a rank of three digits reads whole, on
/// one line, like a rank of one digit, whatever the theme and the text size.
@Suite
@MainActor
struct YourRankLineTests {
    private let monitor = QuotaMonitor(providers: Providers([], make: { _ in fatalError("no providers added") }),
                                       clock: SystemClock())

    @Test(arguments: RankCardImageTests.themes)
    func `should keep a three-digit rank on one line, in every theme and text size`(themeId: String) throws {
        // The bug: from #100 on, the rank broke over two lines ("#12" over
        // "2"), so the line grew taller than a rank of one digit's. Same
        // name, tokens and gap; only the rank changes.
        let theme = try #require(ThemeRegistry.shared.theme(for: themeId))

        for textSize in PopoverTextSize.allCases {
            let oneDigit = try #require(renderedHeight(of: line(rank: 7, theme: theme, at: textSize)))
            for rank in [100, 122, 999] {
                let threeDigits = try #require(renderedHeight(of: line(rank: rank, theme: theme, at: textSize)))
                #expect(threeDigits <= oneDigit, "#\(rank) at \(textSize): \(threeDigits)pt high, #7: \(oneDigit)pt")
            }
        }

        // RANK_LINE_DUMP=<folder> (as TEST_RUNNER_RANK_LINE_DUMP) writes the line in its card, for a visual check.
        if let folder = ProcessInfo.processInfo.environment["RANK_LINE_DUMP"], ["dark", "pop"].contains(themeId) {
            for rank in [7, 100, 122] {
                try write(card(rank: rank, theme: theme), to: folder, as: "your-rank-\(themeId)-\(rank).png")
            }
        }
    }

    /// *Your rank*'s line with a long name, a big total and a wide gap.
    private func yourRankLine(rank: Int) -> YourRankLine {
        YourRankLine(
            you: Board.Member(rank: rank, username: "tokenwhale", total: 987_600_000, byProvider: ["claude": 3, "codex": 1]),
            name: "@tokenwhale", hidesName: .constant(false),
            tokensLine: "\(LeaderboardStandingsView.tokens(987_600_000)) tokens",
            gapLine: "\(LeaderboardStandingsView.tokens(12_300_000)) behind #998",
            monitor: monitor)
    }

    /// The line as wide as inside *Your rank*'s card in the popover at that size.
    private func line(rank: Int, theme: any AppThemeProvider, at textSize: PopoverTextSize) -> some View {
        yourRankLine(rank: rank)
            .frame(width: textSize.popoverWidth - 2 * 16 - 2 * 14)
            .environment(\.appTheme, theme)
            .environment(\.colorScheme, theme.colorScheme ?? .light)
            .environment(\.popoverTextSize, textSize)
    }

    /// *Your rank*'s card as the popover shows it at the default text size.
    private func card(rank: Int, theme: any AppThemeProvider) -> some View {
        let textSize = PopoverTextSize.default
        return LeaderboardCard {
            CardLabel(text: "YOUR RANK · \(BoardPeriod.sevenDays.label.uppercased())")
            yourRankLine(rank: rank)
        }
        .frame(width: textSize.popoverWidth - 2 * 16)
        .padding(16)
        .background(theme.backgroundGradient)
        .environment(\.appTheme, theme)
        .environment(\.colorScheme, theme.colorScheme ?? .light)
        .environment(\.popoverTextSize, textSize)
    }

    private func renderedHeight<V: View>(of view: V) -> Int? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.cgImage?.height
    }

    private func write<V: View>(_ view: V, to folder: String, as name: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
    }
}
