import Diagnostics
import Foundation

@MainActor
final class StatusItemImageRestoreGate<Image: Equatable> {
    private let now: StatusItemWriteGate<Image>.Now
    private let restore: @MainActor (Image) -> Void
    private var lastWipe: TimeInterval?
    private let report: (Int) -> Void
    private let makeGate: () -> StatusItemWriteGate<Image>
    private var writes: StatusItemWriteGate<Image>?
    private var windowStart: TimeInterval?
    private var wipes = 0

    init(
        now: @escaping StatusItemWriteGate<Image>.Now = StatusItemClock.monotonicNow,
        schedule: StatusItemWriteGate<Image>.Scheduler? = nil,
        report: @escaping (Int) -> Void = { count in
            AppLog.ui.error("Status item: paused image restores after \(count) wipes in one second until label content changes")
        },
        restore: @escaping @MainActor (Image) -> Void
    ) {
        self.restore = restore
        self.now = now
        self.report = report
        makeGate = {
            if let schedule {
                return StatusItemWriteGate(minimumInterval: 1, now: now, schedule: schedule, write: restore)
            }
            return StatusItemWriteGate(minimumInterval: 1, now: now, write: restore)
        }
        writes = makeGate()
    }

    func submit(_ image: Image) {
        guard writes != nil else { return }
        let time = now()
        if windowStart.map({ time - $0 >= 1 }) ?? true {
            windowStart = time
            wipes = 0
        }
        wipes += 1
        if wipes >= 32 {
            self.writes = nil // Retire the pending flush along with the gate.
            report(wipes)
            return
        }
        let startsBurst = lastWipe.map { time - $0 >= 1 } ?? true
        lastWipe = time
        if startsBurst {
            // Retire any stale flush before the synchronous write can trigger KVO.
            writes = makeGate()
            restore(image)
        } else {
            // The second wipe gets the coalescer's immediate leading write.
            writes?.submit(image)
        }
    }

    func allowsContentWrite(changed: Bool) -> Bool {
        guard writes == nil else { return true }
        guard changed else { return false }
        writes = makeGate()
        lastWipe = nil
        windowStart = nil
        return true
    }
}
