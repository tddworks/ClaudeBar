import Testing
import Foundation
import Quotas
import DataSources
import Monitoring
@testable import ClaudeBar

/// The recap written out as one HTML file: what the card says, in the card's
/// words, plus the day-by-day, model-by-model and project-by-project shape
/// read from their own owners, in every unit the recap offers —
/// self-contained, nothing fetched, everything escaped.
@Suite
struct RecapHTMLReportTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private let monday = Date(timeIntervalSince1970: 1_760_000_000)
    private let tuesday = Date(timeIntervalSince1970: 1_760_086_400)
    private let large = ModelUsageLine(model: "acme-large-2", totalTokens: 100, cost: 12)
    private let small = ModelUsageLine(model: "acme-small-1", totalTokens: 400, cost: 2)

    /// A priced day with the plain sums a report tells beside a total.
    private func day(_ date: Date, cost: Decimal, tokens: Int = 10, lines: [ModelUsageLine] = []) -> DailyUsageStat {
        DailyUsageStat(date: date, totalCost: cost, totalTokens: tokens, workingTime: 3_600,
                       sessionCount: 2, cachedSavings: 1, lines: lines)
    }

    private func priced(_ stats: DailyUsageStat...) -> Days { Days(stats, knowsCost: true) }

    /// The days a recap was read for.
    private var week: DateRange { DateRange.week(containing: monday, calendar: calendar) }

    private func read(this: [String: Days], before: [String: Days] = [:]) -> Recap {
        Recap(range: week, this: this, before: before)
    }

    private func report(_ recap: Recap, range: RecapRange = .this(.week)) -> RecapHTMLReport {
        RecapHTMLReport(recap: recap, range: range, name: { $0 })
    }

    private var twoProviders: Recap {
        read(this: ["a": priced(day(monday, cost: 15)), "b": priced(day(tuesday, cost: 5))],
              before: ["a": priced(day(monday, cost: 10))])
    }

    @Test func `should tell the total in the recap's unit, and what it is compared with`() {
        let html = report(twoProviders).html

        #expect(html.contains("$20.00"))
        #expect(html.contains("+100%"))
        #expect(html.contains("This week"))
        #expect(html.contains("vs same point last week"))
        #expect(html.contains("spent"))
    }

    @Test func `should name every provider with its value and share`() {
        let html = report(twoProviders).html

        #expect(html.contains("$15.00"))
        #expect(html.contains("$5.00"))
        #expect(html.contains("75%"))
        #expect(html.contains("25%"))
    }

    @Test func `should draw a bar for every day of the range, and mark the biggest one`() {
        let recap = read(this: ["a": priced(day(monday, cost: 9), day(tuesday, cost: 11))])
        let html = report(recap).html

        #expect(html.components(separatedBy: #"style="height:"#).count == 3)
        #expect(html.contains("peak"))
    }

    @Test func `should read every model the range names`() {
        let recap = read(this: ["a": priced(day(monday, cost: 12, lines: [large])),
                                 "b": priced(day(monday, cost: 2, lines: [small]))])
        let html = report(recap).html

        #expect(html.contains("large-2"))
        #expect(html.contains("small-1"))
    }

    @Test func `should tell the tokens beside a dollar total, the time worked and the sessions`() {
        let recap = read(this: ["a": priced(day(monday, cost: 12), day(tuesday, cost: 8))])
        let html = report(recap).html

        #expect(html.contains("20 tokens"))
        #expect(html.contains("2h 0m"))
        #expect(html.contains("4 sessions"))
    }

    // MARK: - The money line

    /// A partly priced range reads in tokens, and the report says what the
    /// priced side spent — naming who was counted and who it can't count.
    @Test func `should tell the money line beside a tokens total, naming who was counted`() {
        let unpriced = Days([day(monday, cost: 0, tokens: 900)], knowsCost: true)
        let recap = read(this: ["a": priced(day(monday, cost: 12, tokens: 100)), "b": unpriced],
                         before: ["a": priced(day(monday, cost: 10, tokens: 50)), "b": unpriced])
        let html = report(recap).html

        #expect(html.contains("$12.00"))
        #expect(html.contains("via a — b unpriced"))
        #expect(html.contains("+20%"))
    }

    /// The line is the mirror of the tokens: gone beside a dollar total.
    @Test func `should have no money line when the report reads in dollars`() {
        let html = report(twoProviders).html

        #expect(!html.contains("unpriced"))
        #expect(!html.contains(#"class="money""#))
    }

    /// A name read from a log is text to the page, never markup.
    @Test func `should escape the money line's names`() {
        let unpriced = Days([day(monday, cost: 0, tokens: 900)], knowsCost: true)
        let recap = read(this: ["<i>b</i>": unpriced, "a": priced(day(monday, cost: 12, tokens: 100))])
        let html = report(recap).html

        #expect(html.contains("via a — &lt;i&gt;b&lt;/i&gt; unpriced"))
    }

    @Test func `should write the days the recap sums`() {
        let october = DateRange.week(containing: calendar.date(from: DateComponents(year: 2026, month: 10, day: 19))!,
                                     calendar: calendar)
        let recap = Recap(range: october, this: ["a": priced(day(monday, cost: 1))], before: [:])

        #expect(report(recap).html.contains("2026"))
    }

    /// Two days that tie: the peak is the one the recap names its biggest day.
    @Test func `should mark only the recap's biggest day as the peak when two days tie`() {
        let recap = read(this: ["a": priced(day(monday, cost: 10), day(tuesday, cost: 10))])

        #expect(report(recap).html.components(separatedBy: "day peak").count == 2)
    }

    /// A model reads the hue the app's chart and mix give it: its place among
    /// the range's models in name order — not its place in the mix.
    @Test func `should colour each model as the app does`() {
        let big = ModelUsageLine(model: "zeta-big", totalTokens: 100, cost: 20)
        let little = ModelUsageLine(model: "alpha-little", totalTokens: 100, cost: 1)
        let recap = read(this: ["a": priced(day(monday, cost: 21, lines: [big, little]))])
        let html = report(recap).html

        #expect(html.contains(#"<span class="dot c1"></span><span class="name">\#(little.displayName)<"#))
        #expect(html.contains(#"<span class="dot c2"></span><span class="name">\#(big.displayName)<"#))
    }

    @Test func `should write the app's palette for light and for dark`() {
        let html = report(twoProviders).html

        #expect(html.contains(".c1{background:\(ModelColors.hex(ModelColors.palette[0], dark: false))}"))
        #expect(html.contains(".c1{background:\(ModelColors.hex(ModelColors.palette[0], dark: true))}"))
    }

    @Test func `should escape the names it writes`() {
        let sneaky = ModelUsageLine(model: "<em>opus</em>", totalTokens: 100, cost: 12)
        let recap = read(this: ["<script>alert(1)</script>": priced(day(monday, cost: 12, lines: [sneaky]))])
        let html = report(recap).html

        #expect(html.contains("&lt;script&gt;"))
        #expect(!html.contains("<script>alert"))
        #expect(html.contains("&lt;em&gt;"))
        #expect(!html.contains("<em>"))
    }

    /// A name from a log is data to the page's script too: it can never end
    /// the element the data sits in.
    @Test func `should keep a name from closing the page's data`() {
        let sneaky = ModelUsageLine(model: "</script><script>alert(1)</script>", totalTokens: 100, cost: 12)
        let recap = read(this: ["a": priced(day(monday, cost: 12, lines: [sneaky]))])
        let html = report(recap).html

        #expect(!html.contains("alert(1)</script>"))
        #expect(html.components(separatedBy: "</script>").count == 3)
    }

    @Test func `should travel alone — its own stylesheet and script, nothing fetched, light and dark`() {
        let html = report(twoProviders).html

        #expect(html.contains("<style"))
        #expect(html.contains("prefers-color-scheme"))
        #expect(!html.contains("src="))
        #expect(!html.contains("href="))
        #expect(!html.contains("http"))
    }

    /// Without its script the page still says the recap: the plain markup is whole.
    @Test func `should say the whole recap in plain markup, for a reader whose browser runs no script`() {
        let html = report(twoProviders).html
        let plain = html.components(separatedBy: "<script")[0]

        #expect(plain.contains("$20.00"))
        #expect(plain.contains("Where it went"))
        #expect(plain.contains("Day by day"))
        #expect(plain.contains("Highlights"))
    }

    // MARK: - What the reader can switch to

    @Test func `should offer the tokens beside a dollar recap, each with its own total`() throws {
        let page = try data(of: report(twoProviders))
        let views = try #require(page["views"] as? [String: [String: Any]])

        #expect(page["unit"] as? String == "cost")
        #expect((page["units"] as? [[String: String]])?.map { $0["id"] } == ["cost", "tokens"])
        #expect(views["cost"]?["total"] as? String == "$20.00")
        #expect(views["tokens"]?["total"] as? String == "20")
    }

    /// One unpriced provider turns the whole recap to tokens — the page too.
    @Test func `should never offer dollars when one provider prices nothing`() throws {
        let recap = read(this: ["a": priced(day(monday, cost: 15)),
                                 "b": Days([day(tuesday, cost: 0)], knowsCost: false)])
        let page = try data(of: report(recap))

        #expect((page["units"] as? [[String: String]])?.map { $0["id"] } == ["tokens"])
    }

    @Test func `should tell each provider's change against the range before`() {
        let html = report(twoProviders).html

        #expect(html.contains(#"<span class="chg up">+50%</span>"#))
    }

    @Test func `should name every project the range names, and what is left unnamed`() {
        let site = ProjectUsageLine(project: "site", cost: 9)
        let worked = DailyUsageStat(date: monday, totalCost: 12, totalTokens: 10, workingTime: 0, sessionCount: 1,
                                    projects: [site])
        let html = report(read(this: ["a": priced(worked)])).html

        #expect(html.contains("Projects"))
        #expect(html.contains(#"<span class="name">site</span><span class="val">$9.00</span>"#))
        #expect(html.contains(#"<span class="name">—</span><span class="val">$3.00</span>"#))
    }

    @Test func `should leave the projects out when no log names one`() {
        #expect(!report(twoProviders).html.contains("Projects"))
    }

    /// A day's own figures, and what it held of every split — each part naming its row.
    @Test func `should tell each day's own figures and what it held of every split`() throws {
        let recap = read(this: ["a": priced(day(monday, cost: 12, lines: [large]), day(tuesday, cost: 2, lines: [small]))])
        let page = try data(of: report(recap))
        let days = try #require(page["days"] as? [[String: Any]])
        let view = try #require((page["views"] as? [String: [String: Any]])?["cost"])
        let tuesdays = try #require((view["days"] as? [[String: Any]])?[1])
        let models = try #require((tuesdays["parts"] as? [[[String: Any]]])?[1])

        #expect((days[1]["facts"] as? [[String: String]])?.contains { $0["k"] == "Sessions" && $0["v"] == "2" } == true)
        #expect(models.map { $0["value"] as? String } == ["$2.00"])
        #expect(models.map { $0["row"] as? Int } == [1])
    }

    @Test func `should tell the active days, the average over them and over the sessions`() {
        let recap = read(this: ["a": priced(day(monday, cost: 12), day(tuesday, cost: 8))])
        let html = report(recap).html

        #expect(html.contains("2 of 2"))
        #expect(html.contains("$10.00"))
        #expect(html.contains("$5.00"))
    }

    /// Each highlight's figure says how it moved and what it was before.
    @Test func `should tell each figure's change and what it was before`() {
        let recap = read(this: ["a": priced(day(monday, cost: 12), day(tuesday, cost: 8))],
                         before: ["a": priced(day(monday, cost: 5))])
        let html = report(recap).html

        #expect(html.contains(#"<div class="k">Sessions</div><div class="v">4</div><div class="c flat">+100% <span class="was">was 2</span></div>"#))
        #expect(html.contains(#"<div class="k">Per active day</div><div class="v">$10.00</div><div class="c warn">+100% <span class="was">was $5.00</span></div>"#))
        // The range before may run fewer days: its active days are a count alone.
        #expect(html.contains(#"<div class="k">Active days</div><div class="v">2 of 2</div><div class="c flat">+100% <span class="was">was 1</span></div>"#))
    }

    @Test func `should tell the tokens by kind when the logs keep them`() {
        let kinds = DailyUsageStat(date: monday, totalCost: 1, totalTokens: 1_500, workingTime: 0, sessionCount: 1,
                                   inputTokens: 1_000, outputTokens: 500, cacheReadTokens: 3_000)
        let html = report(read(this: ["a": priced(kinds)])).html

        #expect(html.contains("Tokens by kind"))
        #expect(html.contains("Cache read"))
        #expect(html.contains("75%"))
    }

    // MARK: - Hour by hour

    private func hour(_ hour: Int, cost: Decimal) -> HourUsageLine {
        HourUsageLine(hour: hour, spend: Spend(totalTokens: 10, cost: cost))
    }

    @Test func `should shade each hour of each day against the busiest hour of the range`() throws {
        let worked = day(monday, cost: 10).with(hours: .known([hour(9, cost: 8), hour(14, cost: 2)]))
        let html = report(read(this: ["a": priced(worked)])).html
        let plain = html.components(separatedBy: "<script")[0]

        #expect(plain.contains("Hour by hour"))
        #expect(plain.contains(#"<i class="h4" title="09:00–10:00 · $8.00"></i>"#))
        #expect(plain.contains(#"<i class="h1" title="14:00–15:00 · $2.00"></i>"#))
        #expect(plain.contains("Busiest hour:"))
        #expect(plain.contains("09:00–10:00 · $8.00"))
    }

    @Test func `should tell each day's hours in every unit the reader can switch to`() throws {
        let worked = day(monday, cost: 10).with(hours: .known([hour(9, cost: 8), hour(14, cost: 2)]))
        let page = try data(of: report(read(this: ["a": priced(worked)])))
        let views = try #require(page["views"] as? [String: [String: Any]])
        let tokens = try #require((views["tokens"]?["hours"] as? [String: Any])?["rows"] as? [[String: Any]])

        #expect((tokens[0]["cells"] as? [[String: Any]])?.map { $0["h"] as? Int } == [9, 14])
        #expect((tokens[0]["cells"] as? [[String: Any]])?.map { $0["value"] as? String } == ["10", "10"])
    }

    /// A day kept before hours were: it says so, never twenty-four empty cells.
    @Test func `should say a day's hours were not kept, beside the days that kept theirs`() {
        let worked = day(monday, cost: 10).with(hours: .known([hour(9, cost: 10)]))
        let html = report(read(this: ["a": priced(worked, day(tuesday, cost: 4))])).html

        #expect(html.contains("no hours kept for this day"))
    }

    @Test func `should leave the hour by hour out when no day kept its hours`() throws {
        let page = try data(of: report(twoProviders))
        let cost = try #require((page["views"] as? [String: [String: Any]])?["cost"])

        #expect(!report(twoProviders).html.contains("<h2>Hour by hour</h2>"))
        #expect(cost["hours"] == nil)
    }

    /// The page's data, as its script reads it.
    private func data(of report: RecapHTMLReport) throws -> [String: Any] {
        let html = report.html
        let start = try #require(html.range(of: #"<script type="application/json" id="recap-data">"#))
        let end = try #require(html.range(of: "</script>", range: start.upperBound..<html.endIndex))
        let json = try JSONSerialization.jsonObject(with: Data(html[start.upperBound..<end.lowerBound].utf8))
        return try #require(json as? [String: Any])
    }

    @Test func `should say the range held nothing when it did`() {
        let recap = read(this: ["a": priced(DailyUsageStat.empty(for: monday))])

        #expect(report(recap).html.contains("Nothing this week."))
    }

    @Test func `should say the month's words when the range is a month`() {
        let html = report(twoProviders, range: .last(.month)).html

        #expect(html.contains("Last month"))
        #expect(html.contains("vs the month before"))
        #expect(html.contains("The month"))
    }

    /// An empty range is said, never zeros — and with nothing to compare, no
    /// change is written either.
    @Test func `should say an empty month held nothing`() {
        let recap = read(this: ["a": priced(DailyUsageStat.empty(for: monday))])

        #expect(report(recap, range: .last(.month)).html.contains("Nothing last month."))
    }
}
