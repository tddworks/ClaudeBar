import Foundation
import Quotas
import Testing
@testable import DataSources

/// A vendor's answer, read by a script: each record the script returns is an
/// hour by its `yyyy-MM-dd HH:mm` label or a day by its bare date, on the
/// vendor's clock, and a refused answer throws — never an empty day
/// (daily-usage design §9).
@Suite
struct LogScriptTests {

    private let zone = TimeZone(identifier: "Asia/Shanghai")!

    private func script(_ body: String) -> LogScript {
        LogScript(file: "acme-usage.js", source: body, engine: QuickJSEngine())
    }

    /// One record an hour stands for: `2026-05-27 14:00` in Shanghai is 06:00 UTC.
    private static let hourJSON = #"{"x_time":["2026-05-27 14:00"],"tokens":[900]}"#
    private static let hourScript = #"""
    function read(answer) {
        return [{ id: answer.x_time[0] + "#m", model: "glm-5", at: answer.x_time[0], grain: "hour",
                  tokens: { input: answer.tokens[0], output: 50, cacheRead: 10 } }];
    }
    """#

    @Test func `should read an hour record at its label on the vendor's clock`() throws {
        let records = try script(Self.hourScript).records(from: Response(text: Self.hourJSON), zone: zone)

        #expect(records.count == 1)
        let record = try #require(records.first)
        #expect(record.at == Date(timeIntervalSince1970: 1_779_861_600)) // 2026-05-27 06:00 UTC
        #expect(record.id == "2026-05-27 14:00#m")
        #expect(record.model == "glm-5")
        #expect(record.grain == .hour)
        #expect(record.input == 900)
        #expect(record.output == 50)
        #expect(record.cacheRead == 10)
    }

    @Test func `should read a day record at the day's midnight on the vendor's clock`() throws {
        let body = #"""
        function read(answer) { return [{ day: "2026-05-27", tokens: { total: 900 } }]; }
        """#
        let records = try script(body).records(from: Response(text: "{}"), zone: zone)

        let record = try #require(records.first)
        #expect(record.at == Date(timeIntervalSince1970: 1_779_811_200)) // 2026-05-26 16:00 UTC, midnight Shanghai
        #expect(record.grain == .day)
        #expect(record.total == 900)
    }

    @Test func `should read a record's grain from its label when the script names none`() throws {
        let body = #"""
        function read(answer) { return [{ at: "2026-05-27 14:00", tokens: { total: 1 } },
                                        { day: "2026-05-26", tokens: { total: 2 } }]; }
        """#
        let records = try script(body).records(from: Response(text: "{}"), zone: zone)

        #expect(records.map { $0.grain } == [.hour, .day])
    }

    @Test func `should keep the cost a record names over any price`() throws {
        let body = #"""
        function read(answer) { return [{ day: "2026-05-26", cost: 0.0105, tokens: { total: 900 } }]; }
        """#
        let records = try script(body).records(from: Response(text: "{}"), zone: zone)

        #expect(records.first?.cost == Decimal(string: "0.0105"))
    }

    @Test func `should throw parseFailed when the script is missing`() {
        let missing = LogScript(file: "gone.js", source: nil, engine: QuickJSEngine())

        #expect(throws: UsageError.self) { try missing.records(from: Response(text: "{}"), zone: zone) }
    }

    @Test func `should throw parseFailed when a record names neither an hour nor a day, or both`() throws {
        let neither = #"function read(answer) { return [{ tokens: { total: 1 } }]; }"#
        #expect(throws: UsageError.self) {
            try script(neither).records(from: Response(text: "{}"), zone: zone)
        }
        let both = #"function read(answer) { return [{ at: "2026-05-27 14:00", day: "2026-05-27", tokens: { total: 1 } }]; }"#
        #expect(throws: UsageError.self) {
            try script(both).records(from: Response(text: "{}"), zone: zone)
        }
    }

    @Test func `should throw parseFailed when a record's grain disagrees with its label`() throws {
        let disagrees = #"function read(answer) { return [{ at: "2026-05-27 14:00", grain: "day", tokens: { total: 1 } }]; }"#
        #expect(throws: UsageError.self) {
            try script(disagrees).records(from: Response(text: "{}"), zone: zone)
        }
    }

    @Test func `should throw parseFailed when a label is no hour or date on the clock`() throws {
        let noHour = #"function read(answer) { return [{ at: "2026-05-27 25:00", tokens: { total: 1 } }]; }"#
        #expect(throws: UsageError.self) {
            try script(noHour).records(from: Response(text: "{}"), zone: zone)
        }
        let noDate = #"function read(answer) { return [{ day: "2026-02-30", tokens: { total: 1 } }]; }"#
        #expect(throws: UsageError.self) {
            try script(noDate).records(from: Response(text: "{}"), zone: zone)
        }
        let anHourAfterABareDay = #"function read(answer) { return [{ day: "2026-05-27 14:00", tokens: { total: 1 } }]; }"#
        #expect(throws: UsageError.self) {
            try script(anHourAfterABareDay).records(from: Response(text: "{}"), zone: zone)
        }
    }

    @Test func `should throw parseFailed when a record carries no usage`() throws {
        let bare = #"function read(answer) { return [{ day: "2026-05-26" }]; }"#
        #expect(throws: UsageError.self) {
            try script(bare).records(from: Response(text: "{}"), zone: zone)
        }
    }

    @Test func `should throw parseFailed when the script refuses the answer`() throws {
        let refuses = #"function read(answer) { if (!answer.data) throw new Error("Invalid usage answer"); return []; }"#
        do {
            _ = try script(refuses).records(from: Response(text: #"{"success":false}"#), zone: zone)
            Issue.record("A refused answer must throw")
        } catch let error as UsageError {
            #expect(error.errorDescription?.contains("Invalid usage answer") == true)
        }
    }

    @Test func `should throw parseFailed when the script returns something no record reads`() throws {
        let shapeless = #"function read(answer) { return [42]; }"#
        #expect(throws: UsageError.self) {
            try script(shapeless).records(from: Response(text: "{}"), zone: zone)
        }
        let nothing = #"function read(answer) { return; }"#
        #expect(throws: UsageError.self) {
            try script(nothing).records(from: Response(text: "{}"), zone: zone)
        }
    }
}
