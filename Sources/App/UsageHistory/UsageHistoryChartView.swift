import Charts
import SwiftUI
import Quotas
import DataSources
import Providers

/// *DAILY USAGE — LAST 30 DAYS* — a login's usage history as a chart: one
/// bar a day, with two choices — what is counted (cost, tokens or cache)
/// and how the bars split (by kind, or by model, from the day's lines).
/// Hovering a bar shows its day, named by model when split by model.
/// Its *24h* range shows the last twenty-four hours instead, a bar an hour,
/// with the login's running quota window behind them (daily-usage design §7).
/// Everything it says, `Days` and `RecentHours` answer.
struct UsageHistoryChartView: View {
    let days: Days
    /// The last twenty-four hours, when the login has them.
    let lastDay: RecentHours?
    /// The login's quotas — `RecentHours` picks the window they mark.
    let quotas: [UsageQuota]
    @State private var count: Days.Unit
    @State private var split: Split
    @State private var range: Period
    @State private var selectedDate: Date?

    @Environment(\.appTheme) private var theme

    init(days: Days, lastDay: RecentHours? = nil, quotas: [UsageQuota] = []) {
        self.days = days
        self.lastDay = lastDay
        self.quotas = quotas
        _count = State(initialValue: days.defaultUnit)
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

    /// The count on show — the chosen one, unless it is no longer offered.
    private var shownCount: Days.Unit {
        counts.contains(count) ? count : days.defaultUnit
    }

    /// The split on show — the chosen one, unless it is no longer offered.
    /// The hours are never split by model: the day says which model.
    private var shownSplit: Split {
        split == .models && (!days.hasModels || shownRange == .hours) ? .kind : split
    }

    /// The range on show — the chosen one, unless it is no longer offered.
    private var shownRange: Period {
        range == .hours && lastDay == nil ? .days : range
    }

    private var ranges: [Period] { lastDay == nil ? [.days] : Period.allCases }

    /// The hours, while they are the range on show.
    private var shownHours: RecentHours? {
        shownRange == .hours ? lastDay : nil
    }

    private var rangeSelection: Binding<Period> {
        Binding(get: { shownRange }, set: { range = $0; selectedDate = nil })
    }

    /// Whether the split chips are offered: models named, and days on show.
    private var offersSplit: Bool { days.hasModels && shownRange == .days }

    private var countSelection: Binding<Days.Unit> {
        Binding(get: { shownCount }, set: { count = $0 })
    }

    private var splitSelection: Binding<Split> {
        Binding(get: { shownSplit }, set: { split = $0 })
    }

    /// What is counted — the units `Days` offers, cost only when a day holds one.
    private var counts: [Days.Unit] { days.units }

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
            HStack(spacing: 4) {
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
                        chip(choice, selection: countSelection, shown: shownCount)
                    }
                    if offersSplit {
                        ForEach(splits) { choice in
                            chip(choice, selection: splitSelection, shown: shownSplit)
                        }
                    }
                }
                Spacer(minLength: 0)
                legend
            }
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
                .foregroundStyle(isOn ? theme.textPrimary : theme.textTertiary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(theme.controlShape.fill(isOn ? theme.progressTrack : Color.clear))
                .overlay(theme.controlShape.stroke(theme.glassBorder, lineWidth: isOn ? 0 : 1))
        }
        .buttonStyle(.plain)
    }

    /// The colours' names, when a bar has more than one part. Models keep
    /// their names in the list under the chart.
    @ViewBuilder
    private var legend: some View {
        if shownSplit != .models, kinds.count > 1 || window != nil {
            HStack(spacing: 8) {
                if kinds.count > 1 {
                    ForEach(Array(zip(kinds, colors)), id: \.0) { kind, color in
                        HStack(spacing: 3) {
                            Circle().fill(color).frame(width: 5, height: 5)
                            Text(kind)
                                .font(theme.font(size: 8, weight: .medium))
                                .foregroundStyle(theme.textTertiary)
                        }
                    }
                }
                if let window {
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 1.5).fill(Self.windowColor.opacity(0.35)).frame(width: 8, height: 6)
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
        guard let hours = shownHours, let selectedDate else { return nil }
        return hours.hours.first { $0.start <= selectedDate && selectedDate < $0.end }
    }

    /// The login's running quota window on the hours on show — `RecentHours`
    /// picks it.
    private var window: DateInterval? {
        shownHours?.window(of: quotas)
    }

    /// The hovered bar's value, else the range's total — in the unit on
    /// show, which `Days` and `RecentHours` answer. An hour whose day kept
    /// no hours has no value.
    private var headline: String {
        if let hours = shownHours {
            if let hour = selectedHour {
                return hours.value(of: hour, in: shownCount).map { unit($0) } ?? "—"
            }
            return unit(hours.total(in: shownCount))
        }
        if let day = selectedDay { return unit(days.value(of: day, in: shownCount)) }
        return unit(days.total(in: shownCount))
    }

    private var caption: String {
        if shownHours != nil {
            // A total that leaves out hours whose day kept none says so.
            guard let hour = selectedHour else {
                return shownHours?.hasUnknownHours == true ? "24-hour total · some hours not kept" : "24-hour total"
            }
            let time = hour.start.formatted(.dateTime.hour().minute())
            return hour.isKnown ? time : "\(time) · hours not kept"
        }
        return selectedDay?.formattedDate ?? "30-day total"
    }

    /// The window band's colour — the quota's, not a count's.
    private static let windowColor = Color.yellow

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

    private var kinds: [String] {
        switch shownSplit {
        case .models: modelKinds
        case .kind:
            switch shownCount {
            case .cost: ["Cost"]
            case .tokens: unsplitShown ? ["Input", "Output", "Tokens"] : ["Input", "Output"]
            case .cache: ["Cache write", "Cache read"]
            }
        }
    }

    /// Whether the hours on show hold tokens their log didn't split — a
    /// part of their own, so a total-only log's hours aren't drawn empty.
    private var unsplitShown: Bool { shownHours?.hasUnsplitTokens ?? false }

    private var colors: [Color] {
        switch shownSplit {
        case .models: modelColors
        case .kind:
            switch shownCount {
            case .cost: [.yellow]
            case .tokens: unsplitShown ? [.green, .mint, .teal] : [.green, .mint]
            case .cache: [.blue, .cyan]
            }
        }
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
                switch shownCount {
                case .cost:
                    [Segment(date: day.date, kind: "Cost", value: NSDecimalNumber(decimal: day.totalCost).doubleValue)]
                case .tokens:
                    [Segment(date: day.date, kind: "Input", value: Double(day.inputTokens)),
                     Segment(date: day.date, kind: "Output", value: Double(day.outputTokens))]
                case .cache:
                    [Segment(date: day.date, kind: "Cache write", value: Double(day.cacheCreationTokens)),
                     Segment(date: day.date, kind: "Cache read", value: Double(day.cacheReadTokens))]
                }
            }
        }
    }

    private var chart: some View {
        Chart(segments) { segment in
            BarMark(
                x: .value("Day", segment.date, unit: .day),
                y: .value(shownCount.label, segment.value)
            )
            .foregroundStyle(by: .value("Kind", segment.kind))
            .opacity(selectedDate == nil || Calendar.current.isDate(segment.date, inSameDayAs: selectedDate!) ? 1 : 0.35)
        }
        .chartForegroundStyleScale(domain: kinds, range: colors)
        .chartLegend(.hidden)
        .chartXSelection(value: $selectedDate)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: true)
                    .font(theme.font(size: 7))
                    .foregroundStyle(theme.textTertiary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(theme.progressTrack)
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(UsageFormat.value(amount, in: shownCount, whole: true))
                            .font(theme.font(size: 7))
                            .foregroundStyle(theme.textTertiary)
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: shownCount)
        .animation(.easeInOut(duration: 0.25), value: shownSplit)
    }

    // MARK: - Hours

    /// One hour's stacked parts, by kind, in the unit on show — the same
    /// kinds as a day's bar.
    private func hourSegments(_ hours: RecentHours) -> [Segment] {
        hours.hours.flatMap { hour -> [Segment] in
            guard let spend = hour.spend else { return [] }
            switch shownCount {
            case .cost:
                return [Segment(date: hour.start, kind: "Cost", value: spend.value(in: .cost))]
            case .tokens:
                return [Segment(date: hour.start, kind: "Input", value: Double(spend.inputTokens)),
                        Segment(date: hour.start, kind: "Output", value: Double(spend.outputTokens)),
                        Segment(date: hour.start, kind: "Tokens", value: Double(spend.unsplitTokens))]
            case .cache:
                return [Segment(date: hour.start, kind: "Cache write", value: Double(spend.cacheCreationTokens)),
                        Segment(date: hour.start, kind: "Cache read", value: Double(spend.cacheReadTokens))]
            }
        }
    }

    /// The last twenty-four hours, a bar an hour: the running window a band
    /// behind its hours, and an hour whose day kept no hours a faint slot,
    /// never a zero.
    private func hourChart(_ hours: RecentHours) -> some View {
        let segments = hourSegments(hours)
        let unknown = hours.hours.filter { !$0.isKnown }
        let tallest = hours.hours.compactMap { hours.value(of: $0, in: shownCount) }.max() ?? 0
        // An unknown hour's slot is a fifth of the tallest bar — of the
        // axis' first step when no known hour held anything, so it shows.
        let slot = tallest > 0 ? tallest * 0.2 : 0.2
        let first = hours.hours.first?.start ?? hours.now
        let last = hours.hours.last?.end ?? hours.now
        let band = window.flatMap { window -> (start: Date, end: Date)? in
            let start = max(window.start, first), end = min(window.end, last)
            return start < end ? (start, end) : nil
        }
        return Chart {
            if let band {
                RectangleMark(xStart: .value("Window start", band.start), xEnd: .value("Window end", band.end))
                    .foregroundStyle(Self.windowColor.opacity(0.10))
            }
            ForEach(unknown, id: \.start) { hour in
                RectangleMark(xStart: .value("Hour", hour.start), xEnd: .value("Hour end", hour.end),
                              yStart: .value(shownCount.label, 0.0), yEnd: .value(shownCount.label, slot))
                    .foregroundStyle(theme.textTertiary.opacity(0.15))
            }
            ForEach(segments) { segment in
                BarMark(
                    x: .value("Hour", segment.date, unit: .hour),
                    y: .value(shownCount.label, segment.value)
                )
                .foregroundStyle(by: .value("Kind", segment.kind))
                .opacity(selectedHour == nil || selectedHour?.start == segment.date ? 1 : 0.35)
            }
        }
        .chartForegroundStyleScale(domain: kinds, range: colors)
        .chartLegend(.hidden)
        .chartXScale(domain: first...last)
        .chartXSelection(value: $selectedDate)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                AxisValueLabel(format: .dateTime.hour(), centered: false)
                    .font(theme.font(size: 7))
                    .foregroundStyle(theme.textTertiary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(theme.progressTrack)
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(UsageFormat.value(amount, in: shownCount, whole: true))
                            .font(theme.font(size: 7))
                            .foregroundStyle(theme.textTertiary)
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: shownCount)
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
