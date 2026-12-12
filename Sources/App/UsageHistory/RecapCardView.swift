import SwiftUI
import Quotas
import DataSources
import Providers
import Monitoring

/// *RECAP* — the week's or month's story across every provider: the total,
/// the split by provider, the top model, the biggest day, what caching saved,
/// and the range before it. A range choice picks the range. It renders what
/// `Recap` says, in the recap's own unit, and never counts; a range that holds
/// nothing says so, and the choice stays while any range has something. The
/// export button tells `ReportSaver` to save the recap as one HTML report, and
/// the card shows a save that failed.
struct RecapCardView: View {
    /// Every range the card offers, read by the page.
    let recaps: [RecapRange: Recap]
    /// A provider's name, from its id.
    let name: (String) -> String

    @Environment(\.appTheme) private var theme
    @State private var range: RecapRange = .this(.week)
    /// Where a report leaves the app; it holds a save that failed.
    @State private var saver = ReportSaver()

    var body: some View {
        if recaps.values.contains(where: { !$0.isEmpty }), let recap = recaps[range] {
            card(recap)
        }
    }

    // MARK: - The card

    /// The card for one range: the header, then either its highlights or the
    /// note that the range held nothing.
    @ViewBuilder
    private func card(_ recap: Recap) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            chips
            if recap.isEmpty {
                Text(range.emptyNote)
                    .popoverFont(9, weight: .medium)
                    .foregroundStyle(theme.textTertiary)
            } else {
                lead(recap)
                if let cost = recap.cost {
                    money(cost)
                }
                split(recap)
                highlights(recap)
                figures(recap)
            }
        }
        .padding(12)
        .surface(.card)
        .alert("The report could not be saved", isPresented: Binding(
            get: { saver.failure != nil },
            set: { if !$0 { saver.dismissFailure() } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saver.failure ?? "")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .popoverFont(9, weight: .bold)
                    .foregroundStyle(theme.textSecondary)
                Text("RECAP")
                    .popoverFont(8, weight: .medium)
                    .foregroundStyle(theme.textSecondary)
                    .tracking(0.3)
            }
            Spacer(minLength: 4)
            if let chosen = recaps[range], !chosen.isEmpty {
                exportButton
            }
        }
    }

    /// The ranges the card offers, as chips.
    private var chips: some View {
        HStack(spacing: 4) {
            ForEach(RecapRange.allCases) { choice in
                chip(choice)
            }
        }
    }

    /// The person's one gesture: the recap on screen, told to the saver as
    /// an HTML report.
    private var exportButton: some View {
        Button {
            guard let recap = recaps[range] else { return }
            saver.save(RecapHTMLReport(recap: recap, range: range, name: name))
        } label: {
            Image(systemName: "square.and.arrow.up")
                .popoverFont(9, weight: .medium)
                .foregroundStyle(theme.textTertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Save as HTML report")
    }

    /// One range choice, drawn on when it is the one chosen.
    private func chip(_ choice: RecapRange) -> some View {
        let isOn = range == choice
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { range = choice }
        } label: {
            Text(choice.title)
                .font(theme.font(size: 9, weight: isOn ? .bold : .medium))
                .foregroundStyle(isOn ? theme.textPrimary : theme.textTertiary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(theme.controlShape.fill(isOn ? theme.progressTrack : Color.clear))
                .overlay(theme.controlShape.stroke(theme.glassBorder, lineWidth: isOn ? 0 : 1))
        }
        .buttonStyle(.plain)
    }

    /// The range's total in the recap's unit, and the change against the week
    /// before it.
    private func lead(_ recap: Recap) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(UsageFormat.value(recap.total, in: recap.unit))
                .popoverDisplayFont(26)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            VStack(alignment: .leading, spacing: 1) {
                Text(recap.unit.caption)
                    .popoverFont(9, weight: .medium)
                    .foregroundStyle(theme.textTertiary)
                if let tokens = recap.tokens {
                    Text("\(UsageFormat.count(Int(tokens))) tokens")
                        .popoverFont(9, weight: .medium)
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let change = recap.change {
                changeBadge(UsageFormat.change(change), up: change > 0)
            }
        }
    }

    /// The money line: what the priced providers spent, naming who was
    /// counted and who the card can't count. The caption is part of the
    /// value — always visible, never a bare dollar figure.
    private func money(_ cost: Recap.Cost) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(UsageFormat.money(cost.value))
                .popoverDisplayFont(13)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(cost.caption(name))
                .popoverFont(9, weight: .medium)
                .foregroundStyle(theme.textTertiary)
                .lineLimit(1)
            Spacer(minLength: 4)
            changeText(cost.change.map(Recap.Change.relative), of: .total)
                .popoverFont(8, weight: .semibold)
        }
    }

    /// The change against the range before, coloured by its direction, over
    /// what it is compared with.
    private func changeBadge(_ change: String, up: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(change)
                .popoverFont(11, weight: .bold)
                .foregroundStyle(up ? .orange : .green)
            Text(range.comparedWith)
                .popoverFont(7, weight: .medium)
                .foregroundStyle(theme.textTertiary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// The providers the week spans, largest first, each with its total and
    /// share — the sum is never a mystery.
    private func split(_ recap: Recap) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(recap.providers.enumerated()), id: \.element.provider) { index, part in
                HStack(spacing: 6) {
                    Circle()
                        .fill(ModelColors.color(at: index))
                        .frame(width: 6, height: 6)
                    Text(name(part.provider))
                        .popoverFont(9, weight: .medium)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(UsageFormat.value(part.value, in: recap.unit))
                        .popoverFont(9, weight: .medium)
                        .foregroundStyle(theme.textTertiary)
                    Text(UsageFormat.share(part.share))
                        .popoverFont(9, weight: .semibold)
                        .foregroundStyle(theme.textPrimary)
                        .frame(minWidth: 28, alignment: .trailing)
                    // A fixed column, so rows with and without a change line up.
                    changeText(part.change.map(Recap.Change.relative), of: .total)
                        .popoverFont(8, weight: .semibold)
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
    }

    /// The top model and the biggest day, when the week has them. The day is
    /// written in the person's own locale.
    @ViewBuilder
    private func highlights(_ recap: Recap) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let model = recap.topModel {
                highlight("Top model", Text(model.line.displayName))
            }
            if let day = recap.biggestDay {
                highlight("Biggest day", Text(day.date, format: .dateTime.weekday(.wide).month(.wide).day()))
            }
        }
    }

    /// Every figure the range has, each with its change against the range
    /// before — four to a row.
    @ViewBuilder
    private func figures(_ recap: Recap) -> some View {
        let shown = Recap.Figure.shown.compactMap { figure in
            figure.value(of: recap.figures, in: recap.unit, days: recap.days.count).map { (figure, $0) }
        }
        if !shown.isEmpty {
            VStack(spacing: 8) {
                Rectangle().fill(theme.glassBorder).frame(height: 1)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: 4),
                          alignment: .leading, spacing: 6) {
                    ForEach(shown, id: \.0) { figure, value in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(figure.title.uppercased())
                                .popoverFont(7, weight: .medium)
                                .foregroundStyle(theme.textTertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(value)
                                .popoverFont(10, weight: .semibold)
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            changeText(recap.change(of: figure), of: figure)
                                .popoverFont(8, weight: .semibold)
                        }
                    }
                }
            }
        }
    }

    /// A change in words, coloured by whether it is one to warn about — the
    /// signed text always beside the colour; *—* when there is none.
    private func changeText(_ change: Recap.Change?, of figure: Recap.Figure) -> Text {
        guard let change else { return Text("\u{2014}").foregroundColor(theme.textTertiary) }
        let colour: Color = switch figure.warns(change) {
        case true?: .orange
        case false?: .green
        case nil: theme.textTertiary
        }
        return Text(UsageFormat.change(change)).foregroundColor(colour)
    }

    /// One titled line of the highlights.
    private func highlight(_ title: String, _ value: Text) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .popoverFont(8, weight: .medium)
                .foregroundStyle(theme.textTertiary)
            Spacer(minLength: 4)
            value
                .popoverFont(9, weight: .semibold)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
    }
}
