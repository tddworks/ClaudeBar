import Foundation
import Testing
@testable import Quotas

/// What a part of a day spent: tokens by kind and their cost. It adds up
/// field by field and reads itself in a unit, for a model's line and a
/// project's alike (CANONICAL §5, `Spend`).
@Suite
struct SpendTests {
    private let spend = Spend(inputTokens: 100, outputTokens: 20, cacheCreationTokens: 10,
                              cacheReadTokens: 40, totalTokens: 120, cost: 12)

    @Test func `should add every count and the cost`() {
        let more = Spend(inputTokens: 1, outputTokens: 2, cacheCreationTokens: 3, cacheReadTokens: 4,
                         totalTokens: 3, cost: 0.5)

        #expect(spend + more == Spend(inputTokens: 101, outputTokens: 22, cacheCreationTokens: 13,
                                      cacheReadTokens: 44, totalTokens: 123, cost: 12.5))
    }

    @Test func `should leave what remains of a whole once a part is taken`() {
        let part = Spend(inputTokens: 60, cacheReadTokens: 40, totalTokens: 70, cost: 2)

        #expect(spend - part == Spend(inputTokens: 40, outputTokens: 20, cacheCreationTokens: 10,
                                      totalTokens: 50, cost: 10))
        #expect(spend - spend == .none)
    }

    @Test func `should read itself in the unit asked`() {
        #expect(spend.value(in: .cost) == 12)
        #expect(spend.value(in: .tokens) == 120)
        #expect(spend.value(in: .cache) == 50)
    }

    @Test func `should split itself into parts that add up to its value in each unit`() {
        #expect(spend.parts(in: .cost) == [Spend.Part(kind: .cost, value: 12)])
        #expect(spend.parts(in: .tokens) == [Spend.Part(kind: .input, value: 100), Spend.Part(kind: .output, value: 20)])
        #expect(spend.parts(in: .cache) == [Spend.Part(kind: .cacheWrite, value: 10), Spend.Part(kind: .cacheRead, value: 40)])
        for unit in Days.Unit.allCases {
            #expect(spend.parts(in: unit).reduce(0) { $0 + $1.value } == spend.value(in: unit))
        }
    }

    /// A log that counts tokens only as a total: one part, never an empty bar.
    @Test func `should keep tokens counted only as a total as one unsplit part`() {
        let total = Spend(totalTokens: 900)

        #expect(total.parts(in: .tokens) == [Spend.Part(kind: .tokens, value: 900)])
    }

    @Test func `should keep tokens the split leaves out as an unsplit part beside it`() {
        let mixed = Spend(inputTokens: 100, outputTokens: 20, totalTokens: 1_000)

        #expect(mixed.parts(in: .tokens) == [Spend.Part(kind: .input, value: 100), Spend.Part(kind: .output, value: 20),
                                             Spend.Part(kind: .tokens, value: 880)])
    }

    @Test func `should split nothing spent into input and output`() {
        #expect(Spend.none.parts(in: .tokens) == [Spend.Part(kind: .input, value: 0), Spend.Part(kind: .output, value: 0)])
    }

    @Test func `should read the share of input served from the cache`() {
        #expect(Spend(inputTokens: 25, cacheReadTokens: 75).cacheHitRateIfAsked == 0.75)
        #expect(Spend(inputTokens: 10).cacheHitRateIfAsked == 0)
    }

    @Test func `should count cache writes as misses in the hit rate`() {
        let spend = Spend(inputTokens: 20, cacheCreationTokens: 80, cacheReadTokens: 900)

        #expect(spend.cacheHitRateIfAsked == 0.9)
        #expect(spend.cacheHitRate == 0.9)
        #expect(spend.askedInputTokens == 1_000)
    }

    @Test func `should read a zero hit rate when the input was only written to the cache`() {
        #expect(Spend(cacheCreationTokens: 10).cacheHitRateIfAsked == 0)
    }

    @Test func `should have no hit rate when nothing was read, written or asked`() {
        #expect(Spend(outputTokens: 20).cacheHitRateIfAsked == nil)
        #expect(Spend(outputTokens: 20).cacheHitRate == 0)
    }

    @Test
    func `should lay a day that read nothing on the kinds of a range that counts only totals`() {
        let rangeKinds = Spend(totalTokens: 900).parts(in: .tokens).map(\.kind)

        #expect(Spend.none.parts(in: .tokens, on: rangeKinds) == [Spend.Part(kind: .tokens, value: 0)])
        #expect(Spend(totalTokens: 300).parts(in: .tokens, on: rangeKinds) == [Spend.Part(kind: .tokens, value: 300)])
    }

    @Test
    func `should give a kind a day doesn't hold as zero when laid on its range's kinds`() {
        let day = Spend(inputTokens: 100, totalTokens: 100)

        #expect(day.parts(in: .tokens, on: [.input, .output, .tokens]) == [
            Spend.Part(kind: .input, value: 100), Spend.Part(kind: .output, value: 0), Spend.Part(kind: .tokens, value: 0),
        ])
    }
}
