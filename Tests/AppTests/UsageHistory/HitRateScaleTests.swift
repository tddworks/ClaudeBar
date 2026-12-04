import Testing
import Foundation
@testable import ClaudeBar

/// The *Hit rate* reading's line: where its axis starts, what it labels,
/// and where it breaks (daily-usage design §8).
@Suite
struct HitRateScaleTests {
    private let start = Date(timeIntervalSince1970: 1_763_000_000)
    private func day(_ n: Int) -> Date { start.addingTimeInterval(Double(n) * 86_400) }

    @Test func `should start the hit rate axis at the lowest rate rounded down to 5%`() {
        #expect(HitRateScale.floor(of: [0.981, 0.937, nil, 0.99]) == 0.90)
        #expect(HitRateScale.floor(of: [0.97, 0.96]) == 0.95)
    }

    @Test func `should start the axis at the rate itself when the lowest rate is a multiple of 5%`() {
        #expect(HitRateScale.floor(of: [0.95, 0.99]) == 0.95)
    }

    @Test func `should keep the full 0–100% axis when no day has a rate`() {
        #expect(HitRateScale.floor(of: [nil, nil]) == 0)
        #expect(HitRateScale.floor(of: []) == 0)
    }

    @Test func `should keep a 95–100% axis when every rate is 100%`() {
        #expect(HitRateScale.floor(of: [1.0, 1.0]) == 0.95)
    }

    @Test func `should never start the axis below 0%`() {
        #expect(HitRateScale.floor(of: [0.0, 0.5]) == 0)
    }

    @Test func `should label the floor and the top with round steps between`() {
        #expect(HitRateScale.ticks(from: 0.90) == [0.90, 0.95, 1.0])
        #expect(HitRateScale.ticks(from: 0.95) == [0.95, 1.0])
        #expect(HitRateScale.ticks(from: 0.75) == [0.75, 0.90, 1.0])
        #expect(HitRateScale.ticks(from: 0) == [0, 0.25, 0.50, 0.75, 1.0])
    }

    @Test func `should break the line on a day without a rate`() {
        let points = HitRateScale.points([(day(0), 0.95), (day(1), 0.96), (day(2), nil), (day(3), 0.97)])
        #expect(points.map(\.rate) == [0.95, 0.96, 0.97])
        #expect(points.map(\.run) == [0, 0, 1])
    }

    @Test func `should draw no point for a day without a rate, never a zero`() {
        let points = HitRateScale.points([(day(0), nil), (day(1), 0.9), (day(2), nil)])
        #expect(points == [HitRateScale.Point(date: day(1), rate: 0.9, run: 0)])
    }
}
