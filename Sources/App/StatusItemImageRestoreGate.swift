import Diagnostics
import Foundation

/// Puts the menu bar icon back when SwiftUI replaces it with its transparent
/// placeholder — without feeding the loop some display setups fall into,
/// where every restore makes SwiftUI replace it again (#727), and without
/// ever leaving the icon blank for good.
///
/// It is in one of three states (countdown-colon design, *Content writes*):
/// calm, a burst of replacements restored at most once a second, or paused
/// after a storm. A pause ends on its own — the latest icon goes back — or
/// at once when the label changes. Each storm that comes back soon pauses
/// twice as long, up to a minute.
@MainActor
final class StatusItemImageRestoreGate<Image: Equatable> {
    /// Replacements inside one second that make a storm.
    static var stormLimit: Int { 32 }
    /// The first pause after a storm.
    static var shortestPause: TimeInterval { 5 }
    /// The longest a pause grows to.
    static var longestPause: TimeInterval { 60 }
    /// A storm this long after the last pause ended starts again at the
    /// shortest pause.
    static var calmPeriod: TimeInterval { 120 }

    /// Replacements less than a second apart: restored through a write gate,
    /// at most once a second, and counted for a storm.
    private struct Burst {
        let restores: StatusItemWriteGate<Image>
        var lastReplacedAt: TimeInterval
        var countedSince: TimeInterval
        var replacements: Int
    }

    private enum State {
        /// No replacement in the last second: the next one is restored at once.
        case calm
        case burst(Burst)
        /// After a storm: replacements are ignored until `until`.
        case paused(until: TimeInterval)
    }

    private let now: StatusItemWriteGate<Image>.Now
    private let schedule: StatusItemWriteGate<Image>.Scheduler
    private let report: (_ replacements: Int, _ pause: TimeInterval) -> Void
    private let restore: @MainActor (Image) -> Void

    private var state = State.calm
    /// The icon last asked for — what goes back when a pause ends.
    private var latest: Image?
    /// The last pause: how long it was, and when it ends.
    private var lastPause: (length: TimeInterval, endsAt: TimeInterval)?
    /// Bumped whenever a pause ends, so its timer knows it is stale.
    private var pauseGeneration = 0

    init(
        now: @escaping StatusItemWriteGate<Image>.Now = StatusItemClock.monotonicNow,
        schedule: @escaping StatusItemWriteGate<Image>.Scheduler = StatusItemWriteGate<Image>.scheduleOnMainRunLoop,
        report: @escaping (_ replacements: Int, _ pause: TimeInterval) -> Void = { count, pause in
            AppLog.ui.error("Status item: icon replaced \(count) times in one second; restoring again in \(Int(pause))s")
        },
        restore: @escaping @MainActor (Image) -> Void
    ) {
        self.now = now
        self.schedule = schedule
        self.report = report
        self.restore = restore
    }

    /// Whether restores are paused after a storm.
    var isPaused: Bool {
        if case .paused = state { true } else { false }
    }

    /// Whether a label write that changes nothing waits: while paused it
    /// would only put the icon back early and feed the storm.
    var holdsUnchangedLabel: Bool { isPaused }

    /// The icon was replaced; `image` is the one to put back.
    func submit(_ image: Image) {
        latest = image
        let time = now()
        switch state {
        case .paused(let until) where time < until:
            return
        case .calm, .paused:
            endPause()
            startBurst(with: image, at: time)
        case .burst(var burst):
            guard time - burst.lastReplacedAt < 1 else {
                startBurst(with: image, at: time)
                return
            }
            if time - burst.countedSince >= 1 {
                burst.countedSince = time
                burst.replacements = 0
            }
            burst.replacements += 1
            burst.lastReplacedAt = time
            guard burst.replacements < Self.stormLimit else {
                pause(after: burst.replacements, at: time)
                return
            }
            state = .burst(burst)
            burst.restores.submit(image)
        }
    }

    /// The label changed, and the driver is writing it: a pause is over.
    func labelChanged() {
        guard isPaused else { return }
        endPause()
        state = .calm
    }

    /// A fresh write gate per burst, so a trailing restore left over from the
    /// last one never lands; the first replacement goes back at once.
    private func startBurst(with image: Image, at time: TimeInterval) {
        state = .burst(Burst(
            restores: StatusItemWriteGate(minimumInterval: 1, now: now, schedule: schedule, write: restore),
            lastReplacedAt: time, countedSince: time, replacements: 1
        ))
        restore(image)
    }

    /// Drops the burst, and its pending restore with it, for a pause that
    /// grows while storms keep coming back.
    private func pause(after replacements: Int, at time: TimeInterval) {
        let length = lastPause.map { time - $0.endsAt < Self.calmPeriod ? min($0.length * 2, Self.longestPause) : nil }
            .flatMap { $0 } ?? Self.shortestPause
        lastPause = (length, time + length)
        state = .paused(until: time + length)
        report(replacements, length)
        let generation = pauseGeneration
        schedule(length) { [weak self] in
            guard let self, generation == self.pauseGeneration else { return }
            self.endPause()
            self.state = .calm
            if let latest = self.latest { self.restore(latest) }
        }
    }

    private func endPause() {
        guard isPaused else { return }
        pauseGeneration += 1
    }
}
