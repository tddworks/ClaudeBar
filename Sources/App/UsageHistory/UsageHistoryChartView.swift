import Charts
import SwiftUI
import Quotas
import DataSources
import Providers

/// *DAILY USAGE — LAST 30 DAYS* — a login's usage history as a chart: one
/// bar a day, with two choices — what is counted (cost, tokens or cache)
/// and how the bars split (by kind, or by model, from the day's lines).
/// Hovering a bar shows its day, named by model when split by model.
/// Its *Hit rate* reading shows the cache's share of the input instead, a
/// line read whole on an axis from the lowest rate (rounded down to 5%) to
/// 100% (daily-usage design §8).
/// Its *24h* range shows the last twenty-four hours instead, a bar an hour,
/// with the login's running quota window behind them (daily-usage design §7).
/// Everything it says, `Days` and `RecentHours` answer.
struct UsageHistoryChartView: View {
    let days: Days
    /// The last twenty-four hours, when the login has them.
    let lastTwentyFourHours: RecentHours?
    /// The login's quotas — `RecentHours` picks the window they mark.
    let quotas: [UsageQuota]
    @State private var count: Reading
    @State private var split: Split
    @State private var range: Period
    @State private var selectedDate: Date?

    @Environment(\.appTheme) private var theme

    init(days: Days, lastTwentyFourHours: RecentHours? = nil, quotas: [UsageQuota] = []) {
        self.days = days
        self.lastTwentyFourHours = lastTwentyFourHours
        self.quotas = quotas
        _count = State(initialValue: .unit(days.defaultUnit))
        _split = State(initialValue: .kind)
        _range = State(initialValue: .days)
    }

    /// Which range the bars cover — the hours only when the login has them.
    enum Period: String, CaseIterable, Identifiable {
        case days = "30d"
        case hours = "24h"

        var id: String { rawValue }
    }

    /// How the bars split — by model only when the log names models.
    enum Split: String, CaseIterable, Identifiable {
        case kind = "by kind"
        case models = "by model"

        var id: String { rawValue }
    }

    /// What a bar reads: a total in a unit, or the cache hit rate — a
    /// share, which no bar stacks and no range sums (daily-usage design §8).
    enum Reading: Hashable, Identifiable {
        case unit(Days.Unit)
        case hitRate

        var label: String {
            switch self {
            case .unit(let unit): unit.label
            case .hitRate: "Hit rate"
            }
        }

        var id: String { label }
    }

    /// The reading on show — the chosen one, unless it is no longer offered.
    private var shownReading: Reading {
        counts.contains(count) ? count : .unit(days.defaultUnit)
    }

    /// Whether the cache hit rate is on show.
    private var showsHitRate: Bool { shownReading == .hitRate }

    /// The unit on show — the hit rate is read from the cache's tokens, so
    /// what it names when the rate is on show is the cache.
    private var shownCount: Days.Unit {
        if case .unit(let unit) = shownReading { return unit }
        return .cache
    }

    /// The split on show — the chosen one, unless it is no longer offered.
    /// The hours are never split by model: the day says which model.
    private var shownSplit: Split {
        split == .models && (!days.hasModels || shownRange == .hours || showsHitRate) ? .kind : split
    }

    /// The range on show — the chosen one, unless it is no longer offered.
    private var shownRange: Period {
        range == .hours && lastTwentyFourHours == nil ? .days : range
    }

    private var ranges: [Period] { lastTwentyFourHours == nil ? [.days] : Period.allCases }

    /// The hours, while they are the range on show.
    private var shownHours: RecentHours? {
        shownRange == .hours ? lastTwentyFourHours : nil
    }

    private var rangeSelection: Binding<Period> {
        Binding(get: { shownRange }, set: { range = $0; selectedDate = nil })
    }

    /// Whether the split chips are offered: models named, and days on show.
    private var offersSplit: Bool { days.hasModels && shownRange == .days && !showsHitRate }

    private var countSelection: Binding<Reading> {
        Binding(get: { shownReading }, set: { count = $0 })
    }

    private var splitSelection: Binding<Split> {
        Binding(get: { shownSplit }, set: { split = $0 })
    }

    /// What is counted — the units `Days` offers, cost only when a day holds
    /// one, and the hit rate when a day read from the cache.
    private var counts: [Reading] {
        days.units.map(Reading.unit) + (days.offersCacheHitRate ? [.hitRate] : [])
    }

    private var splits: [Split] { days.hasModels ? Split.allCases : [.kind] }

    /// One stacked part of one day's bar.
    private struct Segment: Identifiable {
        let date: Date
        let kind: String
        let value: Double
        var id: String { "\(date.timeIntervalSince1970)-\(kind)" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            // The chips wrap whole onto a second line when the card is too
            // narrow for them all; a chip's own words never break. The legend
            // sits on its own line under them, so it never takes their width.
            FlowRow(spacing: 4, lineSpacing: 4) {
                if theme.isOutlined {
                    if ranges.count > 1 {
                        InkSegmentedPicker(title: "Range", options: ranges, selection: rangeSelection, label: \.rawValue)
                    }
                    InkSegmentedPicker(title: "Count", options: counts, selection: countSelection, label: \.label)
                    if offersSplit {
                        InkSegmentedPicker(title: "Split", options: splits, selection: splitSelection, label: \.rawValue)
                    }
                } else {
                    if ranges.count > 1 {
                        ForEach(ranges) { choice in
                            chip(choice, selection: rangeSelection, shown: shownRange)
                        }
                        Rectangle()
                            .fill(theme.glassBorder)
                            .frame(width: 1, height: 10)
                            .padding(.horizontal, 2)
                    }
                    ForEach(counts) { choice in
                        chip(choice, selection: countSelection, shown: shownReading)
                    }
                    if offersSplit {
                        ForEach(splits) { choice in
                            chip(choice, selection: splitSelection, shown: shownSplit)
                        }
                    }
                }
            }
            legend
            Group {
                if let hours = shownHours {
                    hourChart(hours)
                } else {
                    chart
                }
            }
            .frame(height: 110)
            if shownSplit == .models {
                modelsList
            }
        }
        .padding(12)
        .surface(.card)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            HStack(spacing: 5) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(colors[0])
                Text(shownRange == .hours ? "HOURLY USAGE — LAST 24 HOURS" : "DAILY USAGE — LAST 30 DAYS")
                    .font(theme.font(size: 8, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .tracking(0.3)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(headline)
                    .font(theme.displayFont(size: 13))
                    .foregroundStyle(theme.textPrimary)
                Text(caption)
                    .font(theme.font(size: 8, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
            }
        }
    }

    private func chip<T: Identifiable & Equatable>(_ choice: T, selection: Binding<T>, shown: T) -> some View where T.ID == String {
        let isOn = shown == choice
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { selection.wrappedValue = choice }
        } label: {
            Text(choice.id)
                .font(theme.font(size: 9, weight: isOn ? .bold : .medium))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .contentShape(theme.controlShape)
        }
        .buttonStyle(.plain)
        // A filter chip's look, said by the theme.
        .surface(.segment, selected: isOn)
    }

    /// The colours' names, when a bar has more than one part. Models keep
    /// their names in the list under the chart.
    @ViewBuilder
    private var legend: some View {
        if shownSplit != .models, kinds.count > 1 || window != nil {
            HStack(spacing: 8) {
                if kinds.count > 1 {
                    ForEach(kinds, id: \.self) { kind in
                        HStack(spacing: 3) {
                            Circle().fill(Self.color(of: kind)).frame(width: 5, height: 5)
                            Text(Self.label(of: kind))
                                .font(theme.font(size: 8, weight: .medium))
                                .foregroundStyle(theme.textTertiary)
                        }
                    }
                }
                if let window {
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 1.5).fill(windowColor.opacity(0.35)).frame(width: 8, height: 6)
                        Text(Self.windowLabel(window))
                            .font(theme.font(size: 8, weight: .medium))
                            .foregroundStyle(theme.textTertiary)
                    }
                }
            }
        }
    }

    private var selectedDay: DailyUsageStat? {
        guard shownRange == .days, let selectedDate else { return nil }
        return days.stats.first { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }

    /// The hovered hour, while the hours are on show.
    private var selectedHour: RecentHours.Hour? {
        guard let selectedDate else { return nil }
        return shownHours?.hour(at: selectedDate)
    }

    /// The login's running quota window on the hours on show — `RecentHours`
    /// picks it.
    private var window: DateInterval? {
        shownHours?.window(of: quotas)
    }

    /// The hovered bar's value, else the range's total — in the unit on
    /// show, which `Days` and `RecentHours` answer. An hour whose day kept
    /// no hours has no value, nor do hours none of which is known.
    private var headline: String {
        if showsHitRate { return hitRateHeadline }
        if let hours = shownHours {
            let value = selectedHour.map { hours.value(of: $0, in: shownCount) } ?? hours.total(in: shownCount)
            return value.map { unit($0) } ?? "—"
        }
        if let day = selectedDay { return unit(days.value(of: day, in: shownCount)) }
        return unit(days.total(in: shownCount))
    }

    private var caption: String {
        if showsHitRate { return hitRateCaption }
        if let hours = shownHours {
            guard let hour = selectedHour else { return hours.hasUnknownHours ? "known hours" : "24-hour total" }
            let time = hour.start.formatted(.dateTime.hour().minute())
            return hour.isKnown ? time : "\(time) · hours not kept"
        }
        return selectedDay?.formattedDate ?? "30-day total"
    }

    /// The hovered bar's hit rate, else the range's — "—" when it asked nothing.
    private var hitRateHeadline: String {
        let rate: Double?
        if let hours = shownHours {
            rate = selectedHour.map { hours.cacheHitRate(of: $0) } ?? hours.cacheHitRate
        } else {
            rate = selectedDay.map { days.cacheHitRate(of: $0) } ?? days.cacheHitRate
        }
        return rate.map(UsageFormat.share) ?? "—"
    }

    /// The range, or the hovered bar's date or hour and how much of its
    /// input the cache served.
    private var hitRateCaption: String {
        let when: String, spend: Spend?
        if let hours = shownHours {
            guard let hour = selectedHour else { return hours.hasUnknownHours ? "known hours' rate" : "24-hour rate" }
            when = hour.start.formatted(.dateTime.hour().minute())
            guard hour.isKnown else { return "\(when) · hours not kept" }
            spend = hour.spend
        } else {
            guard let day = selectedDay else { return "30-day rate" }
            when = day.formattedDate
            spend = day.spend
        }
        guard let spend, spend.cacheHitRateIfAsked != nil else { return "\(when) · no input" }
        return "\(when) · \(UsageFormat.count(spend.cacheReadTokens)) read"
            + " · \(UsageFormat.count(spend.cacheCreationTokens)) written"
            + " · \(UsageFormat.count(spend.inputTokens)) fresh"
    }

    /// The hit rate's points on show — a day's or an hour's rate, the line
    /// broken where one has none (`HitRateScale`).
    private var hitRatePoints: [HitRateScale.Point] {
        if let hours = shownHours {
            return HitRateScale.points(hours.hours.map { ($0.start, hours.cacheHitRate(of: $0)) })
        }
        return HitRateScale.points(days.stats.map { ($0.date, days.cacheHitRate(of: $0)) })
    }

    /// Where the hit rate's axis starts, while the rate is on show — nil
    /// for every other reading, whose axis starts at 0.
    private var hitRateFloor: Double? {
        showsHitRate ? HitRateScale.floor(of: hitRatePoints.map(\.rate)) : nil
    }

    /// A y-axis value: a share when the hit rate is on show, else in the unit.
    private func axisLabel(_ amount: Double) -> String {
        showsHitRate ? UsageFormat.share(amount) : UsageFormat.value(amount, in: shownCount, whole: true)
    }

    /// The hit rate's line colour — the cache's read.
    private static let hitRateColor = Color.cyan

    /// The window band's colour — the theme's accent, apart from every
    /// count's colour (cost is yellow).
    private var windowColor: Color { theme.accentPrimary }

    /// A window's name in the legend: its length, `5h window`.
    private static func windowLabel(_ window: DateInterval) -> String {
        let hours = window.duration / 3600
        let length = hours == hours.rounded() ? "\(Int(hours))h" : String(format: "%.1fh", hours)
        return "\(length) window"
    }

    /// The value in the unit on show — money when cost, tokens otherwise.
    private func unit(_ value: Double) -> String {
        UsageFormat.value(value, in: shownCount)
    }

    // MARK: - Chart

    /// The models the days name, and the unnamed line when a day holds one.
    private var modelKinds: [String] {
        let unnamed = days.stats.contains { $0.lines.contains { $0.model.isEmpty } }
        return unnamed ? days.models + [""] : days.models
    }

    /// The parts a bar stacks by kind — the range's spend's own, so the
    /// legend names what the bars hold (`Spend.parts(in:)`).
    private var kinds: [Spend.Part.Kind] {
        // The hit rate is one share, not parts.
        if showsHitRate { return [] }
        let spend = shownHours.map { $0.spend ?? .none } ?? days.spend
        return spend.parts(in: shownCount).map(\.kind)
    }

    /// The chart's colour key: the models, or the kinds by their names.
    private var keys: [String] {
        if showsHitRate { return [Reading.hitRate.label] }
        return shownSplit == .models ? modelKinds : kinds.map(Self.label(of:))
    }

    private var colors: [Color] {
        if showsHitRate { return [Self.hitRateColor] }
        return shownSplit == .models ? modelColors : kinds.map(Self.color(of:))
    }

    /// A part's name on the legend — the page's words.
    private static func label(of kind: Spend.Part.Kind) -> String {
        switch kind {
        case .cost: "Cost"
        case .input: "Input"
        case .output: "Output"
        case .tokens: "Tokens"
        case .cacheWrite: "Cache write"
        case .cacheRead: "Cache read"
        }
    }

    private static func color(of kind: Spend.Part.Kind) -> Color {
        switch kind {
        case .cost: .yellow
        case .input: .green
        case .output: .mint
        case .tokens: .teal
        case .cacheWrite: .blue
        case .cacheRead: .cyan
        }
    }

    /// A spend's stacked parts on `date`, by kind, in the unit on show.
    private func segments(of spend: Spend, on date: Date) -> [Segment] {
        spend.parts(in: shownCount, on: kinds).map { Segment(date: date, kind: Self.label(of: $0.kind), value: $0.value) }
    }

    /// The models' colours — hues far apart, cycled when the log names more
    /// models than the palette holds. The unnamed line is grey.
    private var modelColors: [Color] {
        modelKinds.map { ModelColors.color(of: $0, in: days) }
    }

    /// The colour the chart gives `model` — its place among the days' models.
    private func color(of model: String) -> Color {
        ModelColors.color(of: model, in: days)
    }

    private var segments: [Segment] {
        days.stats.flatMap { day -> [Segment] in
            switch shownSplit {
            case .models:
                day.lines.map { Segment(date: day.date, kind: $0.model, value: $0.spend.value(in: shownCount)) }
            case .kind:
                segments(of: day.spend, on: day.date)
            }
        }
    }

    private var chart: some View {
        Chart {
            if showsHitRate {
                hitRateMarks(unit: .day) { date in
                    selectedDate.map { Calendar.current.isDate(date, inSameDayAs: $0) }
                }
            } else {
                ForEach(segments) { segment in
                    BarMark(
                        x: .value("Day", segment.date, unit: .day),
                        y: .value(shownCount.label, segment.value)
                    )
                    .foregroundStyle(by: .value("Kind", segment.kind))
                    .opacity(selectedDate == nil || Calendar.current.isDate(segment.date, inSameDayAs: selectedDate!) ? 1 : 0.35)
                }
            }
        }
        .chartForegroundStyleScale(domain: keys, range: colors)
        .hitRateScale(hitRateFloor)
        .chartLegend(.hidden)
        .chartXSelection(value: $selectedDate)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: true)
                    .font(theme.font(size: 7))
                    .foregroundStyle(theme.textTertiary)
            }
        }
        .chartYAxis { yAxis }
        .animation(.easeInOut(duration: 0.25), value: shownReading)
        .animation(.easeInOut(duration: 0.25), value: shownSplit)
    }

    /// The y-axis: the hit rate's floor, top and round steps between, so a
    /// raised floor is always labelled; three automatic values otherwise.
    @AxisContentBuilder
    private var yAxis: some AxisContent {
        if let floor = hitRateFloor {
            AxisMarks(position: .trailing, values: HitRateScale.ticks(from: floor)) { value in
                AxisGridLine().foregroundStyle(theme.progressTrack)
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(axisLabel(amount))
                            .font(theme.font(size: 7))
                            .foregroundStyle(theme.textTertiary)
                    }
                }
            }
        } else {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(theme.progressTrack)
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(axisLabel(amount))
                            .font(theme.font(size: 7))
                            .foregroundStyle(theme.textTertiary)
                    }
                }
            }
        }
    }

    /// The hit rate as a line with a point a day or an hour — a line, not
    /// bars, because its axis need not start at 0 and a bar's length from a
    /// raised floor would lie. A run ends where a day or hour has no rate,
    /// so the line breaks there, never dropping to 0 nor bridging the gap.
    /// `isSelected` says whether a point is the hovered one, nil when none is.
    @ChartContentBuilder
    private func hitRateMarks(unit: Calendar.Component, isSelected: @escaping (Date) -> Bool?) -> some ChartContent {
        let label = Reading.hitRate.label
        ForEach(hitRatePoints, id: \.date) { point in
            LineMark(
                x: .value("Date", point.date, unit: unit),
                y: .value(label, point.rate),
                series: .value("Run", point.run)
            )
            .foregroundStyle(by: .value("Kind", label))
            .lineStyle(StrokeStyle(lineWidth: 1.5))
            .opacity(selectedDate == nil ? 1 : 0.5)
            PointMark(
                x: .value("Date", point.date, unit: unit),
                y: .value(label, point.rate)
            )
            .foregroundStyle(by: .value("Kind", label))
            .symbolSize(isSelected(point.date) == true ? 36 : 14)
            .opacity(isSelected(point.date) == false ? 0.35 : 1)
        }
    }

    // MARK: - Hours

    /// One hour's stacked parts, by kind, in the unit on show — the same
    /// kinds as a day's bar.
    private func hourSegments(_ hours: RecentHours) -> [Segment] {
        hours.hours.flatMap { hour -> [Segment] in
            hour.spend.map { segments(of: $0, on: hour.start) } ?? []
        }
    }

    /// The last twenty-four hours, a bar an hour: the running window a band
    /// behind its hours, and an hour whose day kept no hours a faint slot,
    /// never a zero.
    private func hourChart(_ hours: RecentHours) -> some View {
        let segments = hourSegments(hours)
        let unknown = hours.hours.filter { !$0.isKnown }
        let band = window.flatMap { $0.intersection(with: hours.interval) }
        return Chart {
            if let band, band.duration > 0 {
                RectangleMark(xStart: .value("Window start", band.start), xEnd: .value("Window end", band.end))
                    .foregroundStyle(windowColor.opacity(0.10))
            }
            // The chart's full height, so a slot shows even when no known hour held anything.
            ForEach(unknown, id: \.start) { hour in
                RectangleMark(xStart: .value("Hour", hour.start), xEnd: .value("Hour end", hour.end))
                    .foregroundStyle(theme.textTertiary.opacity(0.08))
            }
            if showsHitRate {
                hitRateMarks(unit: .hour) { date in
                    selectedHour.map { $0.start == date }
                }
            } else {
                ForEach(segments) { segment in
                    BarMark(
                        x: .value("Hour", segment.date, unit: .hour),
                        y: .value(shownCount.label, segment.value)
                    )
                    .foregroundStyle(by: .value("Kind", segment.kind))
                    .opacity(selectedHour == nil || selectedHour?.start == segment.date ? 1 : 0.35)
                }
            }
        }
        .chartForegroundStyleScale(domain: keys, range: colors)
        .hitRateScale(hitRateFloor)
        .chartLegend(.hidden)
        .chartXScale(domain: hours.interval.start...hours.interval.end)
        .chartXSelection(value: $selectedDate)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                AxisValueLabel(format: .dateTime.hour(), centered: false)
                    .font(theme.font(size: 7))
                    .foregroundStyle(theme.textTertiary)
            }
        }
        .chartYAxis { yAxis }
        .animation(.easeInOut(duration: 0.25), value: shownReading)
    }

    // MARK: - Formatting

    /// The models' colour key and parts, wrapped — a log may name several.
    /// Always shown, so hovering a day never makes the card taller: the
    /// thirty-day parts, or the hovered day's, in the same rows.
    private var modelsList: some View {
        let lines = selectedDay.map { days.lines(in: shownCount, on: $0) } ?? days.lines(in: shownCount)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], alignment: .leading, spacing: 4) {
            ForEach(lines, id: \.model) { line in
                HStack(spacing: 4) {
                    Circle().fill(color(of: line.model)).frame(width: 5, height: 5)
                    Text(ModelUsageLine.displayName(line.model))
                        .font(theme.font(size: 9, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                    Text(unit(line.spend.value(in: shownCount)))
                        .font(theme.font(size: 9, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                }
            }
        }
        .padding(.top, 2)
    }
}

/// A unit's name on a chip and on the chart's axis — the page's words, not
/// the kernel's.
extension Days.Unit: @retroactive Identifiable {
    var label: String {
        switch self {
        case .cost: "Cost"
        case .tokens: "Tokens"
        case .cache: "Cache"
        }
    }

    /// The word under a card's total — what the number is.
    var caption: String {
        switch self {
        case .cost: "spent"
        case .tokens: "tokens"
        case .cache: "cache tokens"
        }
    }

    public var id: String { label }
}

private extension View {
    /// The hit rate's y-axis runs from its floor to 100% whatever the line
    /// reaches, so the top is always 100% and the floor is a round rate
    /// (`HitRateScale.floor`); every other reading keeps its own scale.
    @ViewBuilder
    func hitRateScale(_ floor: Double?) -> some View {
        if let floor { chartYScale(domain: floor...1.0) } else { self }
    }
}
