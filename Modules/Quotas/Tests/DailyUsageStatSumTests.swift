import Foundation
import Testing
@testable import Quotas

/// Two days of one date add up to one day: every count, the cost, the time
/// and the savings, and each model's lines as one line — so several logins'
/// days read as one range never drop a field (CANONICAL §5, `DailyUsageStat`).
@Suite
struct DailyUsageStatSumTests {
    private let date = Date(timeIntervalSince1970: 1_760_000_000)
    private let large = ModelUsageLine(model: "acme-large-2", totalTokens: 100, cost: 4)
    private let small = ModelUsageLine(model: "acme-small-1", totalTokens: 50, cost: 1)

    @Test func `should add every count, the cost, the time and the savings of two days of one date`() {
        let personal = DailyUsageStat(date: date, totalCost: 4, totalTokens: 100, workingTime: 600, sessionCount: 1,
                                      inputTokens: 80, outputTokens: 20, cacheCreationTokens: 5, cacheReadTokens: 40,
                                      cachedSavings: 1)
        let work = DailyUsageStat(date: date, totalCost: 2, totalTokens: 50, workingTime: 300, sessionCount: 2,
                                  inputTokens: 30, outputTokens: 20, cacheCreationTokens: 1, cacheReadTokens: 4,
                                  cachedSavings: Decimal(string: "0.5")!)

        #expect(personal + work == DailyUsageStat(date: date, totalCost: 6, totalTokens: 150, workingTime: 900,
                                                  sessionCount: 3, inputTokens: 110, outputTokens: 40,
                                                  cacheCreationTokens: 6, cacheReadTokens: 44,
                                                  cachedSavings: Decimal(string: "1.5")!))
    }

    /// A day a vendor's log counts knows no sessions — a count of its rows
    /// would be a count of its models — and two days added up know their
    /// sessions only when both do (daily-usage design §9).
    @Test func `should not know sessions when one day of the sum does not`() {
        let counted = DailyUsageStat(date: date, totalCost: 4, totalTokens: 100, workingTime: 600, sessionCount: 1)
        let total = DailyUsageStat(date: date, totalCost: 2, totalTokens: 50, workingTime: 0, sessionCount: nil)

        let sum = counted + total

        #expect(sum.sessionCount == nil)
        #expect((total + total).sessionCount == nil)
        #expect((counted + counted).sessionCount == 2)
    }

    /// A day kept before sessions could be unknown decodes as known.
    @Test func `should decode a day kept without a session key as one that knows its sessions`() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let known = DailyUsageStat(date: date, totalCost: 1, totalTokens: 10, workingTime: 60, sessionCount: 2)
        let unknown = DailyUsageStat(date: date, totalCost: 1, totalTokens: 10, workingTime: 0, sessionCount: nil)

        let decodedKnown = try decoder.decode(DailyUsageStat.self, from: encoder.encode(known))
        let decodedUnknown = try decoder.decode(DailyUsageStat.self, from: encoder.encode(unknown))

        #expect(decodedKnown.sessionCount == 2)
        #expect(decodedUnknown.sessionCount == nil)
    }

    /// A day keeps one line per model, in name order: a model both days name
    /// is one line.
    @Test func `should keep one line per model when two days of one date add up`() {
        let personal = DailyUsageStat(date: date, totalCost: 5, totalTokens: 150, workingTime: 0, sessionCount: 1,
                                      lines: [large, small])
        let work = DailyUsageStat(date: date, totalCost: 4, totalTokens: 100, workingTime: 0, sessionCount: 1,
                                  lines: [large])

        #expect((personal + work).lines == [large + large, small])
    }

    /// A day keeps one line per project, so a sum over days never drops the
    /// split a day carries.
    @Test func `should keep one line per project when two days of one date add up`() {
        let marron = ProjectUsageLine(project: "marron", totalTokens: 100, cost: 2)
        let api = ProjectUsageLine(project: "api", totalTokens: 50, cost: 3)
        let personal = DailyUsageStat(date: date, totalCost: 5, totalTokens: 150, workingTime: 0, sessionCount: 1,
                                      projects: [marron])
        let work = DailyUsageStat(date: date, totalCost: 3, totalTokens: 50, workingTime: 0, sessionCount: 1,
                                  projects: [marron, api])

        #expect((personal + work).projects == [api, marron + marron])
    }

    /// A day with a split added to one without keeps the other's spend as
    /// the sum's remainder, never as more of a named project.
    @Test func `should keep a day without a split as the remainder of the sum`() {
        let marron = ProjectUsageLine(project: "marron", totalTokens: 100, cost: 2)
        let split = DailyUsageStat(date: date, totalCost: 2, totalTokens: 100, workingTime: 0, sessionCount: 1,
                                   projects: [marron])
        let unsplit = DailyUsageStat(date: date, totalCost: 3, totalTokens: 50, workingTime: 0, sessionCount: 1)

        #expect((split + unsplit).projectSplit == [marron, ProjectUsageLine(project: "", totalTokens: 50, cost: 3)])
    }
}
