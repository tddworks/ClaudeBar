import Foundation
import SwiftTerm

/// Minimal delegate for headless terminal rendering.
/// Only implements required methods - we don't need to send data back.
private final class RenderDelegate: TerminalDelegate {
    func send(source: Terminal, data: ArraySlice<UInt8>) {
        // No-op: we're only reading, not sending
    }
}

/// Renders raw terminal output with ANSI escape sequences into clean text.
///
/// Uses SwiftTerm's terminal emulator to properly handle cursor movements,
/// screen clearing, and other terminal control sequences that would otherwise
/// corrupt the output when captured from a PTY.
///
/// Example:
/// ```swift
/// let renderer = TerminalRenderer()
/// let raw = "Hello\u{1B}[5CWorld"  // "Hello" + move 5 right + "World"
/// let clean = renderer.render(raw)  // "Hello     World"
/// ```
public final class TerminalRenderer {
    private let cols: Int
    private let rows: Int

    /// Scrollback capacity in lines. Output longer than `rows + scrollback`
    /// loses its OLDEST lines — for `claude /usage` that's the quota sections
    /// at the top, so keep this comfortably above the tallest known screen.
    private let scrollback = 2000

    /// The screen a CLI draws on: the terminal a fetch opens is this size,
    /// and its output is rendered at it, so both read these two values.
    public static let cols = 160
    public static let rows = 50

    /// Creates a terminal renderer with the specified dimensions.
    /// - Parameters:
    ///   - cols: Number of columns (default: the fetch's screen, `Self.cols`)
    ///   - rows: Number of rows (default: the fetch's screen, `Self.rows`)
    public init(cols: Int = TerminalRenderer.cols, rows: Int = TerminalRenderer.rows) {
        self.cols = cols
        self.rows = rows
    }

    /// Renders raw terminal output into clean text.
    ///
    /// - Parameter raw: Raw terminal output containing ANSI escape sequences
    /// - Returns: Clean rendered text as it would appear in a terminal
    public func render(_ raw: String) -> String {
        extractScreenText(from: terminal(showing: raw))
    }

    /// Only what the screen shows now, without the rows that scrolled off:
    /// what a CLI has since erased or painted over is not in it.
    public func visibleScreen(_ raw: String) -> String {
        let terminal = terminal(showing: raw)
        return (0..<rows).compactMap { terminal.getLine(row: $0).map(text(of:)) }.joined(separator: "\n")
    }

    private func terminal(showing raw: String) -> Terminal {
        let delegate = RenderDelegate()
        // Enable convertEol to handle \n as \r\n (newline + carriage return)
        let options = TerminalOptions(cols: cols, rows: rows, convertEol: true, scrollback: scrollback)
        let terminal = Terminal(delegate: delegate, options: options)
        // A mode the emulator doesn't know is logged with `print` in debug
        // builds; Windows' pseudo console sets one (win32-input-mode) on every
        // run, and the screen never depends on it.
        terminal.silentLog = true

        // Feed the raw output to the terminal emulator
        terminal.feed(text: raw)
        return terminal
    }

    /// Extracts text content from the terminal buffer, including scrollback.
    ///
    /// Output taller than the terminal (e.g. `claude /usage`'s usage-contribution
    /// report) scrolls its earlier lines off the visible screen into scrollback;
    /// reading only the visible rows would silently drop them.
    private func extractScreenText(from terminal: Terminal) -> String {
        var lines: [String] = []

        // Iterate the whole buffer (scrollback + visible screen).
        // getScrollInvariantLine returns nil past the end of the buffer, and
        // for rows trimmed off the front when scrollback overflows.
        for row in 0..<(rows + scrollback) {
            guard let line = terminal.getScrollInvariantLine(row: row) else {
                continue
            }

            lines.append(text(of: line))
        }

        // Join lines and trim trailing empty lines
        return lines
            .reversed()
            .drop(while: { $0.isEmpty })
            .reversed()
            .joined(separator: "\n")
    }

    /// One row's text, its empty cells as spaces and its ends trimmed.
    private func text(of line: BufferLine) -> String {
        var lineText = ""
        for col in 0..<cols {
            let char = line[col].getCharacter()
            // Replace null character (empty cell) with space
            lineText.append(char == "\0" ? " " : char)
        }
        return lineText.trimmingCharacters(in: CharacterSet(charactersIn: " \t\0"))
    }
}
