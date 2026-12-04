import Foundation
import Testing
@testable import DataSources

/// `json`: one document per file, one record; the time may come from the
/// file's path.
@Suite
struct JSONLogReaderTests {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func file(_ name: String, _ content: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: false, encoding: .utf8)
        return url
    }

    private let rule = UsageLog.At.FromPath(pattern: #"run-(\d{8}T\d{4})"#, format: "yyyyMMdd'T'HHmm", timeZone: "UTC")

    /// A reader that finds its own files: its log is this folder, read from
    /// the beginning of time, so the test never hands it a file list.
    private func reader(at: UsageLog.At) -> JSONLogReader {
        JSONLogReader(glob: "\(dir.path)/**", shapes: [RecordShape(UsageLog.Shape(
            at: at, tokens: UsageLog.Tokens(total: "$.used"), cost: "$.spent"), zone: Zones.seoul)])
    }

    private func read(_ reader: JSONLogReader) -> [LogRecord] {
        reader.records(since: .distantPast)
    }

    @Test func `should count a summary file as one record, timed by its path in the rule's time zone`() throws {
        _ = try file("run-20261003T2330/summary.json", #"{"used":1200,"spent":"0.75"}"#)
        let records = read(reader(at: .fromPath(rule)))
        #expect(records.count == 1)
        #expect(records[0].tokens == 1200)
        #expect(records[0].cost == Decimal(string: "0.75"))
        #expect(records[0].at == ISO8601DateFormatter().date(from: "2026-10-03T23:30:00Z"))
    }

    @Test func `should not count a file whose path carries no time, that is broken, or that says nothing about usage`() throws {
        _ = try file("other/summary.json", #"{"used":1}"#)
        _ = try file("run-20261003T0100/summary.json", "{ nope")
        _ = try file("run-20261003T0200/summary.json", #"{"title":"x"}"#)
        #expect(read(reader(at: .fromPath(rule))).isEmpty)
    }

    @Test func `should time a summary file by a field inside it when the rule says so`() throws {
        _ = try file("a/summary.json", #"{"when":"2026-10-03T08:00:00Z","used":5}"#)
        #expect(read(reader(at: "$.when")).first?.at == ISO8601DateFormatter().date(from: "2026-10-03T08:00:00Z"))
    }

    @Test(arguments: ["America/Los_Angeles", "Asia/Shanghai"])
    func `should time a written-out date in the rule's time zone, or the person's when it names none`(zone: String) throws {
        _ = try file("desk/today.json", #"{"day":"2026-05-28","used":74422}"#)
        let local = UsageLog.At.Formatted(field: "$.day", format: "yyyy-MM-dd")
        let named = UsageLog.At.Formatted(field: "$.day", format: "yyyy-MM-dd", timeZone: zone)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        let midnight = calendar.date(from: DateComponents(year: 2026, month: 5, day: 28))

        #expect(read(reader(at: .formatted(named))).first?.at == midnight)
        // The reader's person is in Seoul: the 28th began there at 15:00 UTC on the 27th.
        #expect(read(reader(at: .formatted(local))).first?.at == ISO8601DateFormatter().date(from: "2026-05-27T15:00:00Z"))
    }

    @Test(arguments: ["2026-02-30", "May 28 2026", "2026-05-28T08:00:00Z"])
    func `should not count a file whose date doesn't fit the rule's format`(text: String) throws {
        _ = try file("desk/today.json", #"{"day":"\#(text)","used":5}"#)
        #expect(read(reader(at: .formatted(.init(field: "$.day", format: "yyyy-MM-dd")))).isEmpty)
    }

    @Test(arguments: ["-5", "74422.5", "\"lots\""])
    func `should not count a file whose token count isn't a whole, positive number`(count: String) throws {
        _ = try file("a/summary.json", #"{"when":"2026-10-03T08:00:00Z","used":\#(count)}"#)
        #expect(read(reader(at: "$.when")).isEmpty)
    }

    @Test func `should keep a dated-field time rule when the definition is written out and read back`() throws {
        let formatted = try JSONDecoder().decode(UsageLog.At.self, from: Data(#"{"field":"$.day","format":"yyyy-MM-dd"}"#.utf8))
        #expect(formatted == .formatted(.init(field: "$.day", format: "yyyy-MM-dd")))
        #expect(try JSONDecoder().decode(UsageLog.At.self, from: JSONEncoder().encode(formatted)) == formatted)
    }

    @Test func `should read a time rule given as a field or as a path pattern, and keep it when written out and read back`() throws {
        let field = try JSONDecoder().decode(UsageLog.At.self, from: Data(#""$.ts""#.utf8))
        let path = try JSONDecoder().decode(UsageLog.At.self, from: Data(#"{"fromPath":"x_(\\d+)","format":"yyyyMMdd","timeZone":"UTC"}"#.utf8))
        #expect(field == .field("$.ts"))
        #expect(path == .fromPath(.init(pattern: #"x_(\d+)"#, format: "yyyyMMdd", timeZone: "UTC")))
        #expect(try JSONDecoder().decode(UsageLog.At.self, from: JSONEncoder().encode(path)) == path)
    }
}
