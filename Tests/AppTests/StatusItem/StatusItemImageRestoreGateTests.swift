import Foundation
import Testing
@testable import ClaudeBar

/// SwiftUI can replace the menu bar icon with its transparent placeholder,
/// and on some display setups every restore makes it do so again (#727). The
/// restore gate keeps the icon on screen while bounding that loop: calm,
/// burst, or paused with a back-off — never blank for good.
@Suite
@MainActor
struct StatusItemImageRestoreGateTests {
    /// A virtual clock, the timers the gate asked for, and what it restored.
    @MainActor
    final class Harness {
        struct Timer {
            let delay: TimeInterval
            let fire: @MainActor @Sendable () -> Void
        }

        var time: TimeInterval = 0
        var timers: [Timer] = []
        var restored: [Int] = []
        var pauses: [TimeInterval] = []

        lazy var gate = StatusItemImageRestoreGate<Int>(
            now: { [unowned self] in time },
            schedule: { [unowned self] delay, fire in timers.append(Timer(delay: delay, fire: fire)) },
            report: { [unowned self] _, pause in pauses.append(pause) },
            restore: { [unowned self] in restored.append($0) }
        )

        /// `count` replacements a millisecond apart, each asking for `image`.
        func storm(of image: Int, count: Int = StatusItemImageRestoreGate<Int>.stormLimit) {
            for _ in 0..<count {
                gate.submit(image)
                time += 0.001
            }
        }

        /// Moves the clock on and fires every timer due by then.
        func advance(by seconds: TimeInterval) {
            time += seconds
            let due = timers.filter { $0.delay <= seconds }
            timers.removeAll { $0.delay <= seconds }
            for timer in due { timer.fire() }
        }
    }

    @Test
    func `should keep the icon visible when the menu opens and closes quickly`() {
        let harness = Harness()

        harness.gate.submit(1)
        harness.time = 0.1
        harness.gate.submit(1)

        #expect(harness.restored == [1, 1])
        #expect(harness.timers.isEmpty)
    }

    @Test
    func `should restore at most once a second during a burst, with the latest icon`() {
        let harness = Harness()

        harness.gate.submit(1)
        harness.time = 0.1
        harness.gate.submit(2)
        harness.gate.submit(3)
        harness.gate.submit(4)
        #expect(harness.restored == [1, 2])

        harness.advance(by: 1)
        #expect(harness.restored == [1, 2, 4])
    }

    @Test
    func `should stop restoring when the icon is replaced 32 times in one second`() {
        let harness = Harness()

        harness.storm(of: 1)
        let restoredBeforeTheStorm = harness.restored
        harness.gate.submit(1)

        #expect(harness.gate.isPaused)
        #expect(harness.restored == restoredBeforeTheStorm)
        #expect(harness.pauses == [5])
    }

    @Test
    func `should bring the icon back once the pause is over`() {
        let harness = Harness()
        harness.storm(of: 1)
        let restoredBeforeThePause = harness.restored.count

        harness.advance(by: 5)

        #expect(!harness.gate.isPaused)
        #expect(harness.restored.count == restoredBeforeThePause + 1)
        #expect(harness.restored.last == 1)
    }

    @Test
    func `should restore at once on the first replacement after the pause`() {
        let harness = Harness()
        harness.storm(of: 1)
        harness.time += 5
        let restoredBefore = harness.restored.count

        harness.gate.submit(2)

        #expect(harness.restored.count == restoredBefore + 1)
        #expect(harness.restored.last == 2)
    }

    @Test
    func `should restore again as soon as the label changes`() {
        let harness = Harness()
        harness.storm(of: 1)

        harness.gate.labelChanged()
        harness.gate.submit(2)

        #expect(!harness.gate.isPaused)
        #expect(harness.restored.last == 2)
    }

    @Test
    func `should not bring back an old icon once the label changed during the pause`() {
        let harness = Harness()
        harness.storm(of: 1)
        harness.gate.labelChanged()
        let restoredAfterTheChange = harness.restored

        harness.advance(by: 5)

        #expect(harness.restored == restoredAfterTheChange)
    }

    @Test
    func `should hold an unchanged label back only while paused`() {
        let harness = Harness()
        #expect(!harness.gate.holdsUnchangedLabel)

        harness.storm(of: 1)
        #expect(harness.gate.holdsUnchangedLabel)

        harness.advance(by: 5)
        #expect(!harness.gate.holdsUnchangedLabel)
    }

    @Test
    func `should wait longer after each storm that comes back soon, up to a minute`() {
        let harness = Harness()

        for _ in 0..<6 {
            harness.storm(of: 1)
            harness.advance(by: harness.pauses.last ?? 0)
            harness.time += 2
        }

        #expect(harness.pauses == [5, 10, 20, 40, 60, 60])
    }

    @Test
    func `should wait the shortest pause again after two calm minutes`() {
        let harness = Harness()
        harness.storm(of: 1)
        harness.advance(by: 5)
        harness.storm(of: 1)
        harness.advance(by: 10)

        harness.time += 121  // two calm minutes after the second pause
        harness.storm(of: 1)

        #expect(harness.pauses == [5, 10, 5])
    }
}
