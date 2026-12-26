import Foundation

/// What a variable is for one data source — the one owner of that answer
/// (#784). Its key, who is signed in, its recovery and the CLI it runs all
/// read it here, so they can't be two logins'. The app's own environment
/// first; for a variable the definition says the login shell may set, else
/// what the shell answered.
struct SourceEnvironment: Sendable {
    let app: @Sendable (String) -> String?
    let shell: ShellEnvironment?
    /// The variables the definition lets the login shell set.
    let fromShell: [String]

    /// Never waits: the shell's part is what `ask()` has learned.
    func value(_ name: String) -> String? {
        let own = app(name)
        guard own?.isEmpty ?? true, fromShell.contains(name) else { return own }
        return shell?.known(name)
    }

    /// Asks the shell for the variables the app's environment lacks — before
    /// a fetch or a readiness check, never where a page only looks.
    func ask() async {
        await shell?.ask(fromShell.filter { app($0)?.isEmpty ?? true })
    }

    /// A program's environment with the variables only the shell set. What
    /// the call sets or drops itself stays as it says.
    func told(_ call: ProcessEnvironment) -> ProcessEnvironment {
        var set = call.set
        for name in fromShell where set[name] == nil && !call.unset.contains(name) && app(name)?.isEmpty ?? true {
            set[name] = shell?.known(name)
        }
        return ProcessEnvironment(unset: call.unset, defaults: call.defaults, set: set)
    }
}

extension Platform {
    /// This platform, each program it runs told what `environment` knows, a
    /// CLI in a terminal and one over pipes alike. Told per run, so it hears
    /// what the shell last answered.
    func runningPrograms(in environment: SourceEnvironment) -> Platform {
        var platform = self
        if let runCLI {
            platform.runCLI = { call in runCLI(call.running(in: environment.told(call.environment))) }
        }
        platform.processes?.told = { environment.told($0) }
        return platform
    }
}
