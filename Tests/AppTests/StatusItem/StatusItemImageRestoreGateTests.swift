import Foundation
import Testing
@testable import ClaudeBar

@MainActor
struct StatusItemImageRestoreGateTests {
    @Test func `should keep the icon visible when the menu opens and closes quickly`() {
        var time: TimeInterval = 0
        var images: [Int] = []
        let gate = StatusItemImageRestoreGate<Int>(
            now: { time }, schedule: { _, _ in Issue.record("Unexpected deferred restore") },
            restore: { images.append($0) }
        )
        gate.submit(1)
        time = 0.1
        gate.submit(1)
        #expect(images == [1, 1])
    }

    @Test func `should pause a storm until a refresh changes the label`() {
        var time: TimeInterval = 0
        var timers: [@MainActor @Sendable () -> Void] = []
        var images: [Int] = []
        var counts: [Int] = []
        let gate = StatusItemImageRestoreGate<Int>(
            now: { time }, schedule: { _, fire in timers.append(fire) },
            report: { counts.append($0) }, restore: { images.append($0) }
        )
        gate.submit(1)
        #expect(images == [1])
        time = 0.1
        gate.submit(2)
        gate.submit(3)
        gate.submit(4)
        #expect(images == [1, 2])
        #expect(timers.count == 1)
        time = 1.1
        timers.removeFirst()()
        #expect(images == [1, 2, 4])
        gate.submit(5)
        gate.submit(6)
        for image in 7...64 {
            time += 0.001
            gate.submit(image)
        }
        time += 1
        for fire in timers { fire() }
        gate.submit(65)
        #expect(images == [1, 2, 4, 5, 6])
        #expect(counts == [32])
        #expect(!gate.allowsContentWrite(changed: false))
        gate.submit(65)
        #expect(images == [1, 2, 4, 5, 6])
        #expect(gate.allowsContentWrite(changed: true))
        gate.submit(66)
        #expect(images == [1, 2, 4, 5, 6, 66])
    }
}
