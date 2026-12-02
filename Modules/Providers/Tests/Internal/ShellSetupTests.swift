import Foundation
import Testing
import Quotas
import DataSources
@testable import Providers

/// The shell lines behind *In use*: each `claude` / `codex` reads the login
/// chosen in ClaudeBar and starts on its folder. Written once between
/// markers, removable without touching anything else in the file.
@Suite(.serialized)
struct ShellSetupTests {
    private let home: URL
    private let setup: ShellSetup

    init() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("shell-setup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        setup = ShellSetup(commands: [
            TerminalCommand(name: "claude", environment: ["CLAUDE_CONFIG_DIR": "{{account.folder}}"]),
            TerminalCommand(name: "codex", environment: ["CODEX_HOME": "{{account.folder}}"]),
            // A second product on the same CLI: wrapped once all the same.
            TerminalCommand(name: "claude", environment: ["CLAUDE_CONFIG_DIR": "{{account.folder}}"]),
        ], home: home)
    }

    // MARK: - Where

    @Test
    func `should write each shell's lines to that shell's own startup file`() {
        #expect(setup.file(for: .zsh).path == home.appendingPathComponent(".zshrc").path)
        #expect(setup.file(for: .bash).path == home.appendingPathComponent(".bash_profile").path)
        #expect(setup.file(for: .fish).path == home.appendingPathComponent(".config/fish/conf.d/claudebar-in-use.fish").path)
    }

    @Test
    func `should set up the person's login shell, zsh when it is unknown`() {
        #expect(LoginShell.login("/bin/bash") == .bash)
        #expect(LoginShell.login("/opt/homebrew/bin/fish") == .fish)
        #expect(LoginShell.login("/bin/zsh") == .zsh)
        #expect(LoginShell.login(nil) == .zsh)
    }

    @Test
    func `should wrap a CLI once however many products run it`() {
        let lines = setup.lines(for: .zsh)

        #expect(lines.components(separatedBy: "function claude {").count == 2)
        #expect(lines.contains("# ClaudeBar → In use: new claude and codex sessions"))
    }

    // MARK: - Install and remove

    @Test
    func `should add one block and keep the rest of the file however often it is installed`() throws {
        try write(".zshrc", "export PATH=\"$HOME/bin:$PATH\"\n")

        try setup.install(.zsh)
        try setup.install(.zsh)

        let text = try read(".zshrc")
        #expect(text.hasPrefix("export PATH=\"$HOME/bin:$PATH\"\n"))
        #expect(text.components(separatedBy: ShellSetup.begin).count == 2)
        #expect(setup.isInstalled(.zsh))
    }

    @Test
    func `should create the startup file when there is none`() throws {
        try setup.install(.zsh)

        #expect(setup.isInstalled(.zsh))
    }

    @Test
    func `should take out only ClaudeBar's block when removed`() throws {
        try write(".zshrc", "alias ll='ls -l'\n")
        try setup.install(.zsh)
        try append(".zshrc", "export EDITOR=vim\n")

        try setup.remove(.zsh)

        #expect(try read(".zshrc") == "alias ll='ls -l'\nexport EDITOR=vim\n")
        #expect(!setup.isInstalled(.zsh))
    }

    @Test
    func `should give fish a file of its own and delete it when removed`() throws {
        try setup.install(.fish)
        #expect(setup.isInstalled(.fish))
        #expect(try read(".config/fish/conf.d/claudebar-in-use.fish").contains("function claude"))

        try setup.remove(.fish)

        #expect(!FileManager.default.fileExists(atPath: setup.file(for: .fish).path))
    }

    // MARK: - A variable the shell already set

    @Test(arguments: LoginShell.allCases)
    func `should leave a variable the shell already set alone`(shell: LoginShell) {
        let lines = setup.lines(for: shell)

        if shell == .fish {
            #expect(lines.contains(#"if test -n "$claudebar_folder"; and test -z "$CLAUDE_CONFIG_DIR""#))
            #expect(lines.contains(#"if test -n "$claudebar_folder"; and test -z "$CODEX_HOME""#))
            // fish reads an unset variable as the empty string, quoted or not.
            #expect(!lines.contains("${"))
        } else {
            #expect(lines.contains(#"if [ -n "$claudebar_folder" ] && [ -z "${CLAUDE_CONFIG_DIR:-}" ]; then CLAUDE_CONFIG_DIR="$claudebar_folder" command claude "$@"; else command claude "$@"; fi"#))
            #expect(lines.contains(#"if [ -n "$claudebar_folder" ] && [ -z "${CODEX_HOME:-}" ]; then CODEX_HOME="$claudebar_folder" command codex "$@"; else command codex "$@"; fi"#))
        }
    }

    @Test
    func `should read every variable of a CLI together when one is already set`() {
        let kimi = ShellSetup(commands: [
            TerminalCommand(name: "kimi", environment: [
                "KIMI_SHARE_DIR": "{{account.folder}}", "KIMI_CODE_HOME": "{{account.folder}}",
            ]),
        ], home: home)

        #expect(kimi.lines(for: .zsh).contains(#"if [ -n "$claudebar_folder" ] && [ -z "${KIMI_CODE_HOME:-}" ] && [ -z "${KIMI_SHARE_DIR:-}" ]; then"#))
        #expect(kimi.lines(for: .fish).contains(#"if test -n "$claudebar_folder"; and test -z "$KIMI_CODE_HOME"; and test -z "$KIMI_SHARE_DIR""#))
    }

    @Test
    func `should keep the folder apart from a CLI variable of the same simple name`() {
        let tool = ShellSetup(commands: [
            TerminalCommand(name: "tool", environment: ["d": "{{account.folder}}"]),
        ], home: home)

        // The test reads the CLI's own variable, not the local holding the folder.
        #expect(tool.lines(for: .zsh).contains(#"local claudebar_folder"#))
        #expect(tool.lines(for: .zsh).contains(#"[ -n "$claudebar_folder" ] && [ -z "${d:-}" ]"#))
        #expect(tool.lines(for: .fish).contains(#"test -n "$claudebar_folder"; and test -z "$d""#))
    }

    // MARK: - Bringing an earlier block up to date

    @Test
    func `should bring an earlier block up to date where it lies`() throws {
        let before = "export PATH=\"$HOME/bin:$PATH\"\n"
        let after = "export EDITOR=vim\n"
        try write(".zshrc", before + oldBlock(.zsh) + after)

        #expect(try setup.refresh(.zsh) == true)

        let text = try read(".zshrc")
        #expect(text == before + setup.lines(for: .zsh) + after)
        #expect(text.components(separatedBy: ShellSetup.begin).count == 2)
        #expect(!text.contains("\n\n"))

        #expect(try setup.refresh(.zsh) == false)
        #expect(try read(".zshrc") == text)

        #expect(setup.isInstalled(.zsh))
        try setup.remove(.zsh)
        #expect(try read(".zshrc") == before + after)
    }

    @Test
    func `should update a symlinked startup file through to its target`() throws {
        let target = home.appendingPathComponent("dotfiles/zshrc", isDirectory: false)
        try write("dotfiles/zshrc", "export EDITOR=vim\n" + oldBlock(.zsh))
        try FileManager.default.createSymbolicLink(
            at: home.appendingPathComponent(".zshrc"),
            withDestinationURL: target
        )

        #expect(try setup.refresh(.zsh) == true)

        // The link is left in place: the target was written, not replaced.
        let link = home.appendingPathComponent(".zshrc")
        #expect(try link.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true)

        let expected = "export EDITOR=vim\n" + setup.lines(for: .zsh)
        #expect(try read("dotfiles/zshrc") == expected)
        #expect(try read(".zshrc") == expected)
    }

    @Test
    func `should leave a file with no complete block alone when refreshing`() throws {
        try write(".zshrc", "export EDITOR=vim\n")

        #expect(try setup.refresh(.zsh) == false)
        #expect(try read(".zshrc") == "export EDITOR=vim\n")

        #expect(try setup.refresh(.bash) == false)
        #expect(!FileManager.default.fileExists(atPath: setup.file(for: .bash).path))

        try write(".bash_profile", ShellSetup.begin + "\n")
        #expect(try setup.refresh(.bash) == false)
        #expect(try read(".bash_profile") == ShellSetup.begin + "\n")
    }

    @Test
    func `should bring fish's own file up to date`() throws {
        try write(".config/fish/conf.d/claudebar-in-use.fish", oldBlock(.fish))

        #expect(try setup.refresh(.fish) == true)

        #expect(try read(".config/fish/conf.d/claudebar-in-use.fish") == setup.lines(for: .fish))
    }

    // MARK: - Helpers

    /// The block ClaudeBar wrote before it left a variable the person set alone.
    private func oldBlock(_ shell: LoginShell) -> String {
        let head = """
        \(ShellSetup.begin)
        # ClaudeBar → In use: new claude and codex sessions start on the login chosen in ClaudeBar.
        # Delete this block, or turn it off in ClaudeBar's Settings, to go back.
        """
        if shell == .fish {
            return """
            \(head)
            function claude
                set -l d (cat "$HOME/.claudebar/in-use/claude" 2>/dev/null)
                if test -n "$d"
                    CLAUDE_CONFIG_DIR=$d command claude $argv
                else
                    command claude $argv
                end
            end
            function codex
                set -l d (cat "$HOME/.claudebar/in-use/codex" 2>/dev/null)
                if test -n "$d"
                    CODEX_HOME=$d command codex $argv
                else
                    command codex $argv
                end
            end
            \(ShellSetup.end)

            """
        }
        return """
        \(head)
        function claude {
          local d; d="$(cat "$HOME/.claudebar/in-use/claude" 2>/dev/null)"
          if [ -n "$d" ]; then CLAUDE_CONFIG_DIR="$d" command claude "$@"; else command claude "$@"; fi
        }
        function codex {
          local d; d="$(cat "$HOME/.claudebar/in-use/codex" 2>/dev/null)"
          if [ -n "$d" ]; then CODEX_HOME="$d" command codex "$@"; else command codex "$@"; fi
        }
        \(ShellSetup.end)

        """
    }

    private func write(_ name: String, _ text: String) throws {
        let url = home.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func append(_ name: String, _ text: String) throws {
        try write(name, try read(name) + text)
    }

    private func read(_ name: String) throws -> String {
        try String(contentsOf: home.appendingPathComponent(name), encoding: .utf8)
    }
}
