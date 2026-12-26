import Foundation
import Mockable
import Testing
@testable import DataSources

/// A variable that moves a login's folder and is exported only in the login
/// shell (#784): every read of the data source and the CLI it runs see the
/// same value, and only a fetch or a readiness check asks the shell.
@Suite
struct SourceEnvironmentTests {
    final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [String] = []
        var names: [String] { lock.withLock { all } }
        func record(_ name: String) { lock.withLock { all.append(name) } }
    }

    private func shell(_ values: [String: String], _ asked: Asked = Asked()) -> ShellEnvironment {
        ShellEnvironment(process: [:], asking: { name in asked.record(name); return values[name] })
    }

    @Test func `should answer from the app's environment without asking the shell`() async {
        let asked = Asked()
        let environment = SourceEnvironment(app: { _ in "/app" }, shell: shell(["ACME_HOME": "/shell"], asked), fromShell: ["ACME_HOME"])

        await environment.ask()

        #expect(environment.value("ACME_HOME") == "/app")
        #expect(asked.names.isEmpty)
    }

    @Test func `should answer from the shell only once it was asked, and only for a variable the definition names`() async {
        let environment = SourceEnvironment(app: { _ in nil }, shell: shell(["ACME_HOME": "/shell", "OTHER": "x"]), fromShell: ["ACME_HOME"])
        #expect(environment.value("ACME_HOME") == nil)

        await environment.ask()

        #expect(environment.value("ACME_HOME") == "/shell")
        #expect(environment.value("OTHER") == nil)
    }

    @Test func `should tell a program the shell's value unless the call sets or drops the variable itself`() async {
        let environment = SourceEnvironment(app: { _ in nil }, shell: shell(["A": "/a", "B": "/b", "C": "/c"]), fromShell: ["A", "B", "C"])
        await environment.ask()

        let told = environment.told(ProcessEnvironment(unset: ["B"], set: ["C": "/own", "PROBE": "1"]))

        #expect(told.set == ["A": "/a", "C": "/own", "PROBE": "1"])
        #expect(told.unset == ["B"])
    }

    @Test func `should not ask again for a variable just found missing, and ask again later`() async {
        let asked = Asked()
        let clock = Clock()
        let shell = ShellEnvironment(process: [:], asking: { name in asked.record(name); return nil }, now: { clock.now })
        await shell.ask(["ACME_HOME"])
        await shell.ask(["ACME_HOME"])
        #expect(asked.names.count == 1)

        clock.now += 121
        await shell.ask(["ACME_HOME"])
        #expect(asked.names.count == 2)
    }

    final class Clock: @unchecked Sendable { var now = Date(timeIntervalSince1970: 0) }

    @Test func `should run the CLI with the folder only the login shell exports`() async throws {
        final class Ran: @unchecked Sendable { var environments: [ProcessEnvironment] = [] }
        let ran = Ran()
        let executor = MockCLIExecutor()
        given(executor).locate(.any).willReturn("/usr/local/bin/acme")
        given(executor).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willReturn(CLIResult(output: "ok", exitCode: 0))
        var platform = Platform.bare
        platform.runCLI = { call in ran.environments.append(call.environment); return executor }
        let source = DataSources.make(
            DataSourceDefinition(kind: "cli", fetch: .cli(CLICall(cli: "acme")), mapping: .usage(UsageMapping()), loginShell: ["ACME_HOME"]),
            providerId: "acme", platform: platform, network: MockNetworkClient(), loginShell: shell(["ACME_HOME": "/work"]),
            environment: { _ in nil }, homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })

        _ = try await source.fetchResponse()

        #expect(ran.environments.last?.set == ["ACME_HOME": "/work"])
    }

    @Test func `should keep the variables the shell may set when a definition is written out and read back`() throws {
        let definition = DataSourceDefinition(kind: "cli", fetch: .cli(CLICall(cli: "acme")), mapping: .usage(UsageMapping()), loginShell: ["ACME_HOME"])
        let back = try JSONDecoder().decode(DataSourceDefinition.self, from: JSONEncoder().encode(definition))
        #expect(back.loginShell == ["ACME_HOME"])
    }
}
