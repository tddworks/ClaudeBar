import Foundation
import Testing
@testable import DataSources

/// `jsonLines`: one record per matching line, read incrementally — only what
/// was appended since the last scan, the whole file when it changed under us.
@Suite
struct JSONLinesReaderTests {
    static let records = UsageLog.Records(
        files: "~/logs/*.jsonl",
        where: Match(path: "$.kind", equals: .string("reply")),
        at: "$.at",
        id: ["$.reply.id", "$.request"],
        model: "$.reply.model",
        tokens: UsageLog.Tokens(input: "$.reply.usage.in", output: "$.reply.usage.out",
                                cacheWrite: "$.reply.usage.cacheIn", cacheWrite1h: "$.reply.usage.split.hour",
                                cacheRead: "$.reply.usage.cacheHit")
    )

    static func line(_ model: String, id: String = UUID().uuidString, at: String = "2026-03-11T10:00:00.000Z") -> String {
        #"{"kind":"reply","request":"q_\#(id)","reply":{"id":"r_\#(id)","model":"\#(model)","usage":{"in":10,"out":5}},"at":"\#(at)"}"#
    }

    /// A reader with no glob of its own: these tests name the files, and read
    /// them whole, so what is under test is the scanning, not the finding.
    private func reader(_ records: UsageLog.Records = Self.records, kept: URL? = nil) -> JSONLinesReader {
        JSONLinesReader(glob: "", shapes: records.shapes.map { RecordShape($0, zone: Zones.seoul) }, kept: kept)
    }

    private func makeFile(_ content: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("session.jsonl")
        try content.write(to: url, atomically: false, encoding: .utf8)
        return url
    }

    private func append(_ content: String, to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(content.utf8))
    }

    /// Replaces the file's bytes while keeping its inode, the way an in-place rewrite would.
    private func overwriteInPlace(_ content: String, at url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: Data(content.utf8))
    }

    // MARK: - A line

    @Test func `should count a usage line's model, tokens, identity and time`() {
        let line = #"{"kind":"reply","request":"q_1","reply":{"id":"r_1","model":"m-large","usage":{"in":100,"out":50,"cacheIn":200,"cacheHit":30}},"at":"2026-03-11T10:30:45.123Z"}"#
        let records = reader().read(content: line)
        #expect(records.count == 1)
        #expect(records[0].model == "m-large")
        #expect([records[0].input, records[0].output, records[0].cacheWrite, records[0].cacheRead] == [100, 50, 200, 30] as [Int])
        #expect(records[0].tokens == 150)
        #expect(records[0].id == "r_1\u{1F}q_1")
        #expect(records[0].at == ISO8601Instant.parse("2026-03-11T10:30:45.123Z"))
    }

    @Test func `should count only the lines the log's rule picks out`() {
        let content = """
        {"kind":"ask","reply":{"content":"hello"},"at":"2026-03-11T10:00:00.000Z"}
        \(Self.line("m-large"))
        {"kind":"progress","data":{"kind":"hook"},"at":"2026-03-11T10:00:02.000Z"}
        """
        #expect(reader().read(content: content).map(\.model) == ["m-large"])
    }

    @Test func `should count the hour-long cache writes beside all cache writes`() {
        let line = #"{"kind":"reply","reply":{"model":"m-large","usage":{"cacheIn":200,"split":{"hour":150}}},"at":"2026-03-11T10:00:00.000Z"}"#
        let record = reader().read(content: line).first
        #expect(record?.cacheWrite == 200)
        #expect(record?.cacheWrite1h == 150)
    }

    @Test func `should count only the uncached input when the log's input includes the cache reads`() {
        let records = UsageLog.Records(
            files: "~/logs/*.jsonl", at: "$.at",
            tokens: UsageLog.Tokens(input: "$.in", output: "$.out", cacheRead: "$.cached", inputIncludesCacheRead: true)
        )
        let line = #"{"in":100,"cached":70,"out":5,"at":"2026-03-11T10:00:00.000Z"}"#
        let record = reader(records).read(content: line).first
        #expect(record?.input == 30)
        #expect(record?.cacheRead == 70)
        #expect(record?.tokens == 35)
    }

    @Test func `should count the model's reasoning output as part of its output`() {
        let records = UsageLog.Records(
            files: "~/logs/*.jsonl", at: "$.at",
            tokens: UsageLog.Tokens(input: "$.in", output: "$.out", cacheRead: "$.cached",
                                    reasoningOutput: "$.thought")
        )
        let line = #"{"in":100,"out":5,"thought":40,"cached":70,"at":"2026-03-11T10:00:00.000Z"}"#
        let record = reader(records).read(content: line).first
        #expect(record?.output == 45)
        #expect(record?.tokens == 145)
    }

    @Test func `should count zero for a kind of token a line doesn't mention`() {
        let records = reader().read(content: Self.line("m-large"))
        #expect(records[0].cacheWrite == 0)
        #expect(records[0].cacheRead == 0)
    }

    @Test func `should not count a line that says nothing about usage`() {
        let bare = #"{"kind":"reply","reply":{"model":"m-large"},"at":"2026-03-11T10:00:00.000Z"}"#
        #expect(reader().read(content: bare).isEmpty)
    }

    @Test func `should not count a line without a time or the model the log's rule asks for`() {
        let noTime = #"{"kind":"reply","reply":{"model":"m-large","usage":{"in":1}}}"#
        let noModel = #"{"kind":"reply","reply":{"usage":{"in":1}},"at":"2026-03-11T10:00:00.000Z"}"#
        #expect(reader().read(content: noTime + "\n" + noModel).isEmpty)
    }

    @Test func `should count the good lines and pass over broken ones`() {
        let content = "not json at all\n\(Self.line("m-large"))\n{\"incomplete\": true"
        #expect(reader().read(content: content).count == 1)
    }

    @Test func `should give a line no identity when part of it is missing`() {
        let line = #"{"kind":"reply","reply":{"model":"m-large","usage":{"in":10}},"at":"2026-03-11T10:00:00.000Z"}"#
        #expect(reader().read(content: line).first?.id == nil)
    }

    @Test func `should not pick out a line whose text merely quotes the rule's value`() {
        let content = #"""
        {"kind":"ask","reply":{"content":"the \"reply\" kind"},"at":"2026-03-11T10:00:00.000Z"}
        """#
        #expect(reader().read(content: content).isEmpty)
    }

    // MARK: - A log that writes a record two ways

    /// A reply's usage sits under it; a side call's sits at the top.
    static let twoShapes = UsageLog.Records(files: "~/logs/*.jsonl", shapes: [
        UsageLog.Shape(where: Match(path: "$.reply.role", equals: .string("model")), at: "$.at",
                       tokens: UsageLog.Tokens(input: "$.reply.usage.in", output: "$.reply.usage.out"), cost: "$.reply.usage.usd"),
        UsageLog.Shape(where: Match(path: "$.kind", equals: .string("side")), at: "$.at",
                       tokens: UsageLog.Tokens(input: "$.usage.in", output: "$.usage.out"), cost: "$.usage.usd"),
    ])

    @Test func `should count a line of either shape`() {
        let content = """
        {"kind":"turn","reply":{"role":"model","usage":{"in":100,"out":50,"usd":0.5}},"at":"2026-03-11T10:00:00.000Z"}
        {"kind":"side","usage":{"in":7,"out":3,"usd":0.01},"at":"2026-03-11T10:00:01.000Z"}
        """
        let records = reader(Self.twoShapes).read(content: content)

        #expect(records.map(\.input) == [100, 7])
        #expect(records.map(\.output) == [50, 3])
        #expect(records.map(\.cost) == [Decimal(string: "0.5"), Decimal(string: "0.01")])
    }

    @Test func `should pass over a line no shape picks out`() {
        let content = """
        {"kind":"turn","reply":{"role":"person","usage":{"in":100}},"at":"2026-03-11T10:00:00.000Z"}
        {"kind":"rollup","of":"side","usage":{"in":999},"at":"2026-03-11T10:00:01.000Z"}
        """
        #expect(reader(Self.twoShapes).read(content: content).isEmpty)
    }

    @Test func `should read a line by the first shape whose where holds, and by that shape alone`() {
        let line = #"{"kind":"side","reply":{"role":"model","usage":{"in":100,"out":50}},"usage":{"in":7,"out":3,"usd":0.01},"at":"2026-03-11T10:00:00.000Z"}"#
        let record = reader(Self.twoShapes).read(content: line).first

        #expect(record?.input == 100)
        #expect(record?.output == 50)
        #expect(record?.cost == nil)
    }

    // MARK: - A file, from an offset

    @Test func `should count the lines after where it stopped, holding back a half-written last line`() throws {
        let first = Self.line("m-small")
        let second = Self.line("m-large")
        let unterminated = Self.line("m-tiny")
        let url = try makeFile("\(first)\n\(second)\n\(unterminated)")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let chunk = try reader().read(url, from: UInt64(first.utf8.count + 1))

        #expect(chunk.records.map(\.model) == ["m-large"])
        #expect(chunk.endOffset == UInt64(first.utf8.count + second.utf8.count + 2))
        // The unterminated line still counts, but is left for the next read to finish.
        #expect(chunk.tail.map(\.model) == ["m-tiny"])
    }

    @Test func `should count a very long line and the lines after it`() throws {
        let padding = String(repeating: "x", count: 3 * 1024 * 1024)
        let long = #"{"kind":"reply","reply":{"model":"m-large","content":"\#(padding)","usage":{"in":1,"out":1}},"at":"2026-03-11T10:00:00.000Z"}"#
        let short = Self.line("m-small")
        let url = try makeFile("\(long)\n\(short)\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let chunk = try reader().read(url, from: 0)

        #expect(chunk.records.map(\.model) == ["m-large", "m-small"])
        #expect(chunk.tail.isEmpty)
    }

    // MARK: - Between scans

    @Test func `should count an unchanged log again without rereading it`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reader = reader()

        _ = await reader.records(in: [url])
        let records = await reader.records(in: [url])

        #expect(records.map(\.model) == ["m-large"])
        #expect(await reader.lastScan == JSONLinesReader.ScanSummary(reused: 1, extended: 0, reparsed: 0))
    }

    @Test func `should read only the lines added to a log since it last looked`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reader = reader()

        _ = await reader.records(in: [url])
        try append(Self.line("m-small") + "\n", to: url)
        let records = await reader.records(in: [url])

        #expect(records.map(\.model) == ["m-large", "m-small"])
        #expect(await reader.lastScan == JSONLinesReader.ScanSummary(reused: 0, extended: 1, reparsed: 0))
    }

    @Test func `should count a line once it is finished that was half written when it last looked`() async throws {
        let small = Self.line("m-small")
        let splitAt = small.index(small.startIndex, offsetBy: 40)
        let url = try makeFile(Self.line("m-large") + "\n" + String(small[..<splitAt]))
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reader = reader()

        let before = await reader.records(in: [url])
        try append(String(small[splitAt...]) + "\n", to: url)
        let after = await reader.records(in: [url])

        #expect(before.map(\.model) == ["m-large"])
        #expect(after.map(\.model) == ["m-large", "m-small"])
    }

    @Test func `should count an unended last line once when more is added after it`() async throws {
        // Records without an identity are never deduplicated later, so a tail
        // line counted twice would inflate the totals.
        let bare = #"{"kind":"reply","reply":{"model":"m-small","usage":{"in":10,"out":5}},"at":"2026-03-11T10:00:00.000Z"}"#
        let url = try makeFile(Self.line("m-large") + "\n" + bare)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reader = reader()

        let before = await reader.records(in: [url])
        try append("\n" + Self.line("m-tiny") + "\n", to: url)
        let after = await reader.records(in: [url])

        #expect(before.map(\.model) == ["m-large", "m-small"])
        #expect(after.map(\.model) == ["m-large", "m-small", "m-tiny"])
    }

    @Test func `should reread a log rewritten in place`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reader = reader()

        _ = await reader.records(in: [url])
        try overwriteInPlace(Self.line("m-small") + "\n" + Self.line("m-tiny") + "\n", at: url)
        let records = await reader.records(in: [url])

        #expect(records.map(\.model) == ["m-small", "m-tiny"])
        #expect(await reader.lastScan == JSONLinesReader.ScanSummary(reused: 0, extended: 0, reparsed: 1))
    }

    @Test func `should reread a log that shrank`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n" + Self.line("m-small") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reader = reader()

        _ = await reader.records(in: [url])
        try overwriteInPlace(Self.line("m-tiny") + "\n", at: url)

        #expect(await reader.records(in: [url]).map(\.model) == ["m-tiny"])
    }

    @Test func `should reread a log replaced by a new file`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reader = reader()

        _ = await reader.records(in: [url])
        // An atomic write lands as a new file (new inode) at the same path.
        try (Self.line("m-large") + "\n" + Self.line("m-small") + "\n").write(to: url, atomically: false, encoding: .utf8)
        let records = await reader.records(in: [url])

        #expect(records.map(\.model) == ["m-large", "m-small"])
        #expect(await reader.lastScan == JSONLinesReader.ScanSummary(reused: 0, extended: 0, reparsed: 1))
    }

    @Test func `should forget a log once it is no longer looked at`() async throws {
        let kept = try makeFile(Self.line("m-large") + "\n")
        let dropped = try makeFile(Self.line("m-small") + "\n")
        defer {
            try? FileManager.default.removeItem(at: kept.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: dropped.deletingLastPathComponent())
        }
        let reader = reader()

        _ = await reader.records(in: [kept, dropped])
        let records = await reader.records(in: [kept])

        #expect(records.map(\.model) == ["m-large"])
        #expect(await reader.cachedFileCount == 1)
    }

    // MARK: - Between processes
    // A new reader over the same kept file is the next process: nothing in
    // its memory but what the file holds.

    private func keptFile(beside url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent("scans/log.json")
    }

    @Test func `should count a log the last process read without rereading it`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let kept = keptFile(beside: url)

        _ = await reader(kept: kept).records(in: [url])
        let next = reader(kept: kept)
        let records = await next.records(in: [url])

        #expect(records.map(\.model) == ["m-large"])
        #expect(await next.lastScan == JSONLinesReader.ScanSummary(reused: 1, extended: 0, reparsed: 0))
    }

    @Test func `should read only the lines added since the last process read the log`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let kept = keptFile(beside: url)

        _ = await reader(kept: kept).records(in: [url])
        try append(Self.line("m-small") + "\n", to: url)
        let next = reader(kept: kept)
        let records = await next.records(in: [url])

        #expect(records.map(\.model) == ["m-large", "m-small"])
        #expect(await next.lastScan == JSONLinesReader.ScanSummary(reused: 0, extended: 1, reparsed: 0))
    }

    @Test func `should reread a log rewritten after the last process read it`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let kept = keptFile(beside: url)

        _ = await reader(kept: kept).records(in: [url])
        try overwriteInPlace(Self.line("m-small") + "\n" + Self.line("m-tiny") + "\n", at: url)
        let next = reader(kept: kept)
        let records = await next.records(in: [url])

        #expect(records.map(\.model) == ["m-small", "m-tiny"])
        #expect(await next.lastScan == JSONLinesReader.ScanSummary(reused: 0, extended: 0, reparsed: 1))
    }

    @Test func `should read the log in full when what the last process kept can't be read`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let kept = keptFile(beside: url)
        try FileManager.default.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not what a scan keeps".utf8).write(to: kept)

        let next = reader(kept: kept)
        let records = await next.records(in: [url])

        #expect(records.map(\.model) == ["m-large"])
        #expect(await next.lastScan == JSONLinesReader.ScanSummary(reused: 0, extended: 0, reparsed: 1))
    }

    @Test func `should delete a kept file no scan wrote for a week, and keep a newer one`() async throws {
        let url = try makeFile(Self.line("m-large") + "\n")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let kept = keptFile(beside: url)
        let folder = kept.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stale = folder.appendingPathComponent("left-behind.json")
        let recent = folder.appendingPathComponent("another-log.json")
        for (file, age) in [(stale, JSONLinesReader.keptFor + 3600), (recent, JSONLinesReader.keptFor - 3600)] {
            try Data("{}".utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-age)], ofItemAtPath: file.path)
        }

        _ = await reader(kept: kept).records(in: [url])

        #expect(!FileManager.default.fileExists(atPath: stale.path))
        #expect(FileManager.default.fileExists(atPath: recent.path))
        #expect(FileManager.default.fileExists(atPath: kept.path))
    }
}
