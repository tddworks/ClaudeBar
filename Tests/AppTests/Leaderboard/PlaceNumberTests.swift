import AppKit
import Foundation
import SwiftUI
import Testing
@testable import ClaudeBar

/// The board's place column past the first hundred: a place of three digits
/// reads whole, on one line, and the column keeps its width, so the names
/// beside it stay lined up.
@Suite
@MainActor
struct PlaceNumberTests {
    /// The place column's width on every row.
    private static let columnWidth = 22

    @Test(arguments: RankCardImageTests.themes)
    func `should show a place of 100 or more whole`(themeId: String) throws {
        // The bug: 100, 101, 122 and 123 all read "1…", so two places side by
        // side came out the same; Platformer's broke over two lines instead.
        let theme = try #require(ThemeRegistry.shared.theme(for: themeId))
        let oneDigit = try #require(render(place(7, theme: theme)))

        for (place, next) in [(100, 101), (122, 123)] {
            let shown = try #require(render(self.place(place, theme: theme)))
            let nextShown = try #require(render(self.place(next, theme: theme)))
            #expect(shown.dataProvider?.data != nextShown.dataProvider?.data, "\(place) and \(next) look the same")
            #expect(shown.width == Self.columnWidth && nextShown.width == Self.columnWidth,
                    "\(place): \(shown.width)pt wide, \(next): \(nextShown.width)pt")
            #expect(shown.height <= oneDigit.height, "\(place): \(shown.height)pt high, 7: \(oneDigit.height)pt")
        }

        // RANK_LINE_DUMP=<folder> (as TEST_RUNNER_RANK_LINE_DUMP) writes a strip of places, for a visual check.
        if let folder = ProcessInfo.processInfo.environment["RANK_LINE_DUMP"], ["dark", "pop"].contains(themeId) {
            try write(strip(theme: theme), to: folder, as: "places-\(themeId).png")
        }
    }

    private func place(_ rank: Int, theme: any AppThemeProvider) -> some View {
        PlaceNumber(rank: rank)
            .environment(\.appTheme, theme)
            .environment(\.colorScheme, theme.colorScheme ?? .light)
    }

    /// Places from the top three to past the hundred, each on a row's track.
    private func strip(theme: any AppThemeProvider) -> some View {
        HStack(spacing: 6) {
            ForEach([1, 7, 99, 100, 101, 122, 999], id: \.self) { rank in
                PlaceNumber(rank: rank)
                    .padding(.horizontal, 8)
                    .frame(height: LeaderboardBoardCard.rowHeight)
                    .surface(.track, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(16)
        .background(theme.backgroundGradient)
        .environment(\.appTheme, theme)
        .environment(\.colorScheme, theme.colorScheme ?? .light)
    }

    /// Drawn with the room a row of the board offers it: as high as the row.
    private func render<V: View>(_ view: V) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: nil, height: LeaderboardBoardCard.rowHeight)
        renderer.scale = 1
        return renderer.cgImage
    }

    private func write<V: View>(_ view: V, to folder: String, as name: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
    }
}
