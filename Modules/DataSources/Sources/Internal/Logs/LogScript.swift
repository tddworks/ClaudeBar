import Foundation

/// The script tier of a vendor's log (daily-usage design §9): a whole answer
/// handed to a QuickJS script — `read(answer)` — each record it returns
/// carrying its `at` or `day`, and its tokens. The script's rules are a
/// mapping's: QuickJS, no file, network or process, and it never sees the key.
///
/// A record with `at` stands for an hour bucket, one with `day` for a day
/// total — the grain comes from what the vendor wrote, not from what was
/// asked for. `at` is read `yyyy-MM-dd HH:mm` in `zone`, the clock the
/// buckets are cut in; a `day` is read `yyyy-MM-dd` there, its instant the
/// day's midnight on that clock. A refused answer throws: a read that failed
/// is not an empty day.
struct LogScript: Sendable {
    let file: String
    let source: String?
    let engine: any ScriptEngine

    init(file: String, source: String?, engine: any ScriptEngine) {
        self.file = file
        self.source = source
        self.engine = engine
    }

    /// The answer's records, timed in `zone` — the call's clock.
    func records(from answer: Response, zone: TimeZone) throws -> [LogRecord] {
        guard let source else {
            throw UsageError.parseFailed("Usage-log script '\(file)' is missing")
        }
        let output: String?
        do {
            output = try engine.evaluate("JSON.stringify(read(JSON.parse(__input)))",
                                         after: [DecimalScript.source, source],
                                         strings: ["__input": answer.text],
                                         functions: [:],
                                         localTime: zone)
        } catch ScriptEngineError.load(let exception) {
            throw UsageError.parseFailed("Usage-log script '\(file)' failed to load: \(exception)")
        } catch ScriptEngineError.run(let exception) {
            throw UsageError.parseFailed(exception)
        }
        guard let text = output, let data = text.data(using: .utf8) else {
            throw UsageError.parseFailed("Usage-log script '\(file)' returned nothing")
        }
        let records: [ScriptRecord]
        do {
            records = try JSONDecoder().decode([ScriptRecord].self, from: data)
        } catch {
            throw UsageError.parseFailed("Usage-log script '\(file)' returned an unexpected shape: \(error.localizedDescription)")
        }
        return try records.map { try record($0, zone: zone) }
    }

    /// One record as the log keeps it: timed on the vendor's clock, its grain
    /// what the record names.
    private func record(_ script: ScriptRecord, zone: TimeZone) throws -> LogRecord {
        let tokens = script.tokens
        guard tokens != nil || script.cost != nil else {
            throw UsageError.parseFailed("Usage-log script '\(file)' returned a record without usage")
        }
        let grain: LogRecord.Grain
        switch (script.at, script.day) {
        case (.some(let text), .none):
            grain = .hour
            guard script.grain == nil || script.grain == "hour" else {
                throw UsageError.parseFailed("Usage-log script '\(file)' returned a record at '\(text)' whose grain is '\(script.grain!)'")
            }
            guard let time = Self.date(text, format: "yyyy-MM-dd HH:mm", zone: zone) else {
                throw UsageError.parseFailed("Usage-log script '\(file)' returned a record at '\(text)', which is no hour on this clock")
            }
            return LogRecord(at: time, id: script.id, model: script.model,
                             input: tokens?.input ?? 0, output: tokens?.output ?? 0,
                             cacheWrite: tokens?.cacheWrite ?? 0, cacheRead: tokens?.cacheRead ?? 0,
                             total: tokens?.total, cost: script.cost, grain: grain)
        case (.none, .some(let text)):
            grain = .day
            guard script.grain == nil || script.grain == "day" else {
                throw UsageError.parseFailed("Usage-log script '\(file)' returned a record day '\(text)' whose grain is '\(script.grain!)'")
            }
            guard let day = Self.date(text, format: "yyyy-MM-dd", zone: zone) else {
                throw UsageError.parseFailed("Usage-log script '\(file)' returned a record day '\(text)', which is no date")
            }
            return LogRecord(at: day, id: script.id, model: script.model,
                             input: tokens?.input ?? 0, output: tokens?.output ?? 0,
                             cacheWrite: tokens?.cacheWrite ?? 0, cacheRead: tokens?.cacheRead ?? 0,
                             total: tokens?.total, cost: script.cost, grain: grain)
        default:
            throw UsageError.parseFailed("Usage-log script '\(file)' returned a record that names neither an hour nor a day, or both")
        }
    }

    /// `text` read with `format` in `zone`. Text the format doesn't give back
    /// unchanged — `2026-02-30`, or an hour after a bare day — has no time.
    static func date(_ text: String, format: String, zone: TimeZone) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        formatter.timeZone = zone
        guard let date = formatter.date(from: text), formatter.string(from: date) == text else { return nil }
        return date
    }

    /// One record a script returns, in the vendor's own words.
    private struct ScriptRecord: Decodable {
        var id: String?
        var model: String?
        /// An hour's label, `yyyy-MM-dd HH:mm`, on the vendor's clock.
        var at: String?
        /// A day's label, `yyyy-MM-dd`.
        var day: String?
        /// What the record stands for — `hour` or `day`. Read to agree with
        /// `at` and `day`; the label tells the two apart by itself.
        var grain: String?
        var tokens: Tokens?
        /// The log's own cost, which wins over any price.
        var cost: Decimal?

        struct Tokens: Decodable {
            var total: Int?
            var input: Int?
            var output: Int?
            var cacheWrite: Int?
            var cacheRead: Int?
        }
    }
}
