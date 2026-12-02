import DataSources
import Foundation

/// The shell lines behind *In use* (`ShellLines` on disk): a function per CLI that reads the login
/// chosen in ClaudeBar (`~/.claudebar/in-use/<provider>`, see
/// `LoginsInUse`) and starts the CLI on that folder. An empty record runs the
/// CLI exactly as before. The lines live between two markers, so installing
/// twice writes them once and removing takes out nothing else; fish gets a
/// file of its own.
struct ShellSetup: ShellLines {
    static let begin = "# >>> claudebar in-use >>>"
    static let end = "# <<< claudebar in-use <<<"

    let commands: [TerminalCommand]
    let home: URL

    /// A CLI is wrapped once, however many products run it.
    init(commands: [TerminalCommand], home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.commands = commands.reduce(into: []) { kept, command in
            if !kept.contains(where: { $0.name == command.name }) { kept.append(command) }
        }
        self.home = home
    }

    /// Where the lines go. Terminal on macOS starts bash as a login shell,
    /// which reads `.bash_profile`.
    func file(for shell: LoginShell) -> URL {
        switch shell {
        case .zsh: home.appendingPathComponent(".zshrc")
        case .bash: home.appendingPathComponent(".bash_profile")
        case .fish: home.appendingPathComponent(".config/fish/conf.d/claudebar-in-use.fish")
        }
    }

    func isInstalled(_ shell: LoginShell) -> Bool {
        (try? String(contentsOf: file(for: shell), encoding: .utf8))?.contains(Self.begin) ?? false
    }

    /// The lines, as the setup sheet shows them and `install` writes them.
    /// The folder is held in a local named `claudebar_folder`, a name no CLI
    /// variable is likely to share, since the empty-variable tests read the
    /// configured names.
    func lines(for shell: LoginShell) -> String {
        let existing = (try? String(contentsOf: file(for: shell), encoding: .utf8)) ?? ""
        let body = commands.map { command -> String in
            let record = "$HOME/.claudebar/in-use/\(command.name)"
            if shell == .fish {
                return """
                function \(command.name)
                    set -l claudebar_folder (cat "\(record)" 2>/dev/null)
                    if test -n "$claudebar_folder"\(Self.leftAlone(command, in: .fish))
                        \(command.assignments(folder: "$claudebar_folder", quoted: false)) command \(command.name) $argv
                    else
                        command \(command.name) $argv
                    end
                end
                """
            }
            // An alias always wins over a function, so one for this CLI is
            // replaced, and the function runs the program it named.
            let alias = Self.alias(command.name, in: existing.removingBlock())
            let program = alias ?? "command \(command.name)"
            return """
            \(alias == nil ? "" : "unalias \(command.name) 2>/dev/null\n")function \(command.name) {
              local claudebar_folder; claudebar_folder="$(cat "\(record)" 2>/dev/null)"
              if [ -n "$claudebar_folder" ]\(Self.leftAlone(command, in: shell)); then \(command.assignments(folder: "$claudebar_folder")) \(program) "$@"; else \(program) "$@"; fi
            }
            """
        }
        let names = commands.map(\.name).joined(separator: " and ")
        return """
        \(Self.begin)
        # ClaudeBar → In use: new \(names) sessions start on the login chosen in ClaudeBar.
        # Delete this block, or turn it off in ClaudeBar's Settings, to go back.
        \(body.joined(separator: "\n"))
        \(Self.end)

        """
    }

    /// The rest of the test that leaves the person's own value alone: the
    /// folder applies only while every variable of the CLI is empty — a value
    /// the terminal already set (`export VAR=…`, `VAR=… claude`) wins as it
    /// is. One variable set keeps the whole command as the person had it, so
    /// a CLI's variables are read together, in name order.
    private static func leftAlone(_ command: TerminalCommand, in shell: LoginShell) -> String {
        command.variables.map { name in
            shell == .fish ? "; and test -z \"$\(name)\"" : " && [ -z \"${\(name):-}\" ]"
        }.joined()
    }

    /// Writes the block, replacing any earlier one, and keeps the rest of the file.
    func install(_ shell: LoginShell) throws {
        let url = file(for: shell)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let block = lines(for: shell)
        let rest = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").removingBlock()
        let text = shell == .fish ? block : rest + (rest.isEmpty || rest.hasSuffix("\n") ? "" : "\n") + block
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    /// Takes the block out — and fish's own file with it.
    func remove(_ shell: LoginShell) throws {
        let url = file(for: shell)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        if shell == .fish {
            try FileManager.default.removeItem(at: url)
        } else {
            try Data(text.removingBlock().utf8).write(to: url, options: .atomic)
        }
    }

    /// Brings a block that is already in `shell`'s file up to date, where it
    /// lies — a file without a complete block is left alone. A symlinked file
    /// is rewritten through to its target, the link left in place. Whether
    /// anything was written.
    @discardableResult
    func refresh(_ shell: LoginShell) throws -> Bool {
        // A symlinked file is updated through to its target, the link left in place.
        let url = file(for: shell).resolvingSymlinksInPath()
        guard let text = try? String(contentsOf: url, encoding: .utf8), let block = text.blockRange else { return false }
        // The marker's line ends the block: the file's own newline after it stays.
        let lines = lines(for: shell).trimmingCharacters(in: .newlines)
        guard text[block] != Substring(lines) else { return false }
        let updated = String(text[..<block.lowerBound]) + lines + String(text[block.upperBound...])
        try Data(updated.utf8).write(to: url, options: .atomic)
        return true
    }

    /// The program an `alias name=…` line in `text` runs, the last one winning.
    static func alias(_ name: String, in text: String) -> String? {
        let pattern = #"(?m)^\s*alias\s+"# + NSRegularExpression.escapedPattern(for: name) + #"=(['"]?)(.+?)\1\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.matches(in: text, range: range).last,
              let value = Range(match.range(at: 2), in: text) else { return nil }
        return String(text[value])
    }
}

private extension String {
    /// Where ClaudeBar's block lies in the text, its `end` included and the
    /// newline after it left out — `nil` unless both markers are there.
    var blockRange: Range<String.Index>? {
        guard let start = range(of: ShellSetup.begin),
              let end = range(of: ShellSetup.end, range: start.upperBound..<endIndex) else { return nil }
        return start.lowerBound..<end.upperBound
    }

    /// The text without ClaudeBar's block.
    func removingBlock() -> String {
        guard let block = blockRange else { return self }
        var after = block.upperBound
        if after < endIndex, self[after] == "\n" { after = index(after: after) }
        return String(self[..<block.lowerBound] + self[after...])
    }
}
