import Foundation

/// Environment variables as the user's shell sees them. An app started from
/// Finder, the Dock or Login Items doesn't inherit what `~/.zshrc` exports, so
/// a variable missing from the app's own environment is read from the login
/// shell (#170). A value found there is kept for the session; a miss is asked
/// again, so a key exported later is found without a restart.
///
/// The lookup blocks its caller for up to the shell's timeout, so give it only
/// to a credential lookup that reaches the environment last.
final class ShellEnvironment: @unchecked Sendable {
    private let process: [String: String]
    private let shell: LoginShellEnvironment?
    private let lock = NSLock()
    private var found: [String: String] = [:]

    init(process: [String: String] = ProcessInfo.processInfo.environment,
                cliExecutor: any CLIExecutor = DataSources.systemExecutor()) {
        self.process = process
        self.shell = DataSources.makeLoginShellEnvironment(cliExecutor: cliExecutor)
    }

    func value(_ name: String) -> String? {
        if let value = process[name], !value.isEmpty { return value }
        if let value = lock.withLock({ found[name] }) { return value }
        guard let shell,
              let value = Self.wait({ await shell.value(ofEnvVar: name) }) else { return nil }
        lock.withLock { found[name] = value }
        return value
    }

    /// The credential lookup is synchronous; the shell is not. The caller
    /// blocks until the shell answers, and it may itself hold one of the
    /// shared pool's few threads, so the lookup runs on a thread of its own:
    /// on a busy pool a pooled task could wait past the timeout and read a
    /// variable the shell does set as missing.
    private static func wait(_ work: @escaping @Sendable () async -> String?) -> String? {
        let done = DispatchSemaphore(value: 0)
        let result = Box()
        Task(executorPreference: lookupThread) {
            result.value = await work()
            done.signal()
        }
        // The shell has its own 10-second timeout; this only guards against a
        // lookup that never ends.
        guard done.wait(timeout: .now() + 15) == .success else { return nil }
        return result.value
    }

    private static let lookupThread = LookupThread()

    private final class Box: @unchecked Sendable { var value: String? }

    /// The login-shell lookups' own thread: lookups run on it one after
    /// another, never on the shared pool.
    private final class LookupThread: TaskExecutor, @unchecked Sendable {
        private let queue = DispatchQueue(label: "ClaudeBar.ShellEnvironment")

        func enqueue(_ job: consuming ExecutorJob) {
            let job = UnownedJob(job)
            queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
        }
    }
}
