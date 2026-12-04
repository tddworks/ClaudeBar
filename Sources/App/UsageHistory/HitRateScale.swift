import Foundation

/// The *Hit rate* reading's line: where its y-axis starts, which rates it
/// labels, and where the line breaks (daily-usage design §8).
///
/// A cache that works sits near the top, so a 0–100% axis draws every day
/// the same. The axis starts at the lowest rate on show rounded down to 5%,
/// and the rate is a line, not a bar: a bar's length from a raised floor
/// would lie, a point's height does not.
enum HitRateScale {
    /// One drawn point: a day's or hour's rate, and which unbroken run of
    /// the line it belongs to.
    struct Point: Equatable {
        let date: Date
        let rate: Double
        let run: Int
    }

    /// Where the axis starts: the lowest rate rounded down to a multiple of
    /// 5%, never below 0% — 0% when nothing has a rate, and 95% when every
    /// rate is 100%, so the axis still has a height.
    static func floor(of rates: [Double?]) -> Double {
        guard let lowest = rates.compactMap({ $0 }).min() else { return 0 }
        // A tiny nudge so 0.95, stored as 0.9499…, stays 95%.
        let steps = (lowest * 20 + 1e-9).rounded(.down)
        return max(0, min(0.95, steps / 20))
    }

    /// The rates the axis labels: its floor, its top, and round steps
    /// between — 5% on a narrow axis, 10% on a middling one, 25% on a wide
    /// one — leaving out a step that would crowd the floor's label.
    static func ticks(from floor: Double) -> [Double] {
        let bottom = Int((floor * 100).rounded())
        let span = 100 - bottom
        guard span > 0 else { return [1] }
        let step = span <= 10 ? 5 : span <= 30 ? 10 : 25
        let first = (bottom + step - 1) / step * step
        let between = stride(from: first, through: 100, by: step).filter { Double($0 - bottom) > Double(step) / 2 }
        let ticks = [bottom] + between
        return ticks.map { Double($0) / 100 }
    }

    /// The points the line draws, in order — none for a day or hour with no
    /// rate, which starts a new run, so the line breaks there instead of
    /// dropping to 0 or bridging the gap.
    static func points(_ rates: [(date: Date, rate: Double?)]) -> [Point] {
        var run = 0
        var points: [Point] = []
        var broken = false
        for (date, rate) in rates {
            guard let rate else {
                broken = !points.isEmpty
                continue
            }
            if broken { run += 1; broken = false }
            points.append(Point(date: date, rate: rate, run: run))
        }
        return points
    }
}
