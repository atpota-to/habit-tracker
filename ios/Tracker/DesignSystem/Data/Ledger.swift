// The week as a table: a row for each tracker, grouped by check-in, a column
// for each day and one for the week (docs/ios/port/10-design-system.md §9.9;
// the web's `Ledger.jsx`). Artboard DD1, "This week".

import SwiftUI
import TrackerKit

struct Ledger: View {
    /// A column: "Mon 12", and "Monday" to a reader.
    typealias Day = A11yText.LedgerDay
    /// What a tracker has on a day.
    typealias Cell = A11yText.LedgerCell

    struct Row: Identifiable {
        var id: String
        var name: String
        var color: TrackerLabel?
        /// Draws the crossed eye after the name, and says so.
        var offProfile: Bool
        /// Where the name leads: the tracker's page.
        var target: ActionTarget?
        /// One for each day; a day without one has nothing.
        var cells: [Cell]
        /// The week's column: "4 days at 8".
        var summary: String?

        init(
            id: String, name: String, color: TrackerLabel?, offProfile: Bool = false, target: ActionTarget? = nil,
            cells: [Cell], summary: String?
        ) {
            self.id = id
            self.name = name
            self.color = color
            self.offProfile = offProfile
            self.target = target
            self.cells = cells
            self.summary = summary
        }
    }

    struct Group: Identifiable {
        var id: String
        /// "Evening check-in"; `nil` for the only group.
        var title: String?
        var rows: [Row]

        init(id: String, title: String?, rows: [Row]) {
            self.id = id
            self.title = title
            self.rows = rows
        }
    }

    private let caption: String
    private let days: [Day]
    private let summaryLabel: String
    private let groups: [Group]
    private let footnote: String?
    private let footnoteKind: PrivacyKind
    private let widths: LedgerWidths
    private let words: LedgerWords
    private let scrollLabel: String?
    @State private var scrolls = false
    /// The table grows with its words, and scrolls sooner for it.
    @ScaledMetric(relativeTo: .footnote) private var textScale: CGFloat = 1

    /// - Parameters:
    ///   - caption: What the table is, for VoiceOver ("Every tracker, Monday to
    ///     today, grouped by check-in").
    ///   - footnote: The screen's privacy sentence, under the table.
    ///   - minWidth: The least it is wide: on a phone it scrolls sideways.
    ///   - scrollLabel: What VoiceOver calls the part that scrolls, while it
    ///     does ("This week, scrolls sideways").
    init(
        caption: String, days: [Day], summaryLabel: String = DesignStrings.thisWeek, groups: [Group],
        footnote: String? = nil, footnoteKind: PrivacyKind = .offProfile, minWidth: CGFloat = 620,
        nameWidth: CGFloat = 132, summaryWidth: CGFloat = 118, words: LedgerWords = .default, scrollLabel: String? = nil
    ) {
        self.caption = caption
        self.days = days
        self.summaryLabel = summaryLabel
        self.groups = groups
        self.footnote = footnote
        self.footnoteKind = footnoteKind
        widths = LedgerWidths(least: minWidth, name: nameWidth, summary: summaryWidth)
        self.words = words
        self.scrollLabel = scrollLabel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            scroller
            if let footnote, !footnote.isEmpty { PrivacyNote(kind: footnoteKind) { Text(verbatim: footnote) } }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: caption))
    }

    private var scroller: some View {
        let widths = widths.scaled(by: max(textScale, 1))
        return ScrollView(.horizontal) {
            table(widths)
                // The space outside the first and last columns.
                .padding(.horizontal, LedgerWidths.gap)
                .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in max(width, widths.least) }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.width > $0.containerSize.width + 1 } action: { _, now in
            scrolls = now
        }
        .scrollEdges(.horizontal)
        // Its own fades are its edges: the system's blur would be a second one
        // over the row that meets a bar.
        .scrollEdgeEffectHidden()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: scrolls ? scrollLabel ?? "" : ""))
        .padding(.horizontal, -LedgerWidths.gap)
    }

    private func table(_ widths: LedgerWidths) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heads(widths)
            ForEach(groups) { group in
                if let title = group.title, !title.isEmpty {
                    Text(verbatim: title).type(.caption, weight: .bold)
                        .foregroundStyle(Palette.dim)
                        .heading(3)
                        .padding(EdgeInsets(top: Space.s3, leading: 4, bottom: 2, trailing: 4))
                }
                ForEach(group.rows) { row in
                    LedgerRowView(row: row, days: days, summaryLabel: summaryLabel, words: words, widths: widths)
                        .trackerLabel(row.color)
                }
            }
        }
    }

    /// Each row reads its days by name, so the heads are not read alone.
    private func heads(_ widths: LedgerWidths) -> some View {
        LedgerColumns(widths: widths) {
            Color.clear.frame(height: 0)
        } days: {
            ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                Text(verbatim: day.short).type(.micro, weight: day.isToday ? .heavy : .bold)
                    .foregroundStyle(day.isToday ? Palette.ink : Palette.dim)
                    .fixedSize()
                    .frame(minWidth: 0, maxWidth: .infinity)
            }
        } summary: {
            Text(verbatim: summaryLabel).type(.micro, weight: .bold)
                .foregroundStyle(Palette.dim)
                .lineLimit(1)
        }
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }
}

/// The table's measures at the default text size.
nonisolated struct LedgerWidths: Hashable, Sendable {
    var least: CGFloat
    var name: CGFloat
    var summary: CGFloat
    /// A cell's height.
    var cell: CGFloat = Size.cell

    /// Between columns.
    static let gap: CGFloat = 6

    /// A row's height: the 44 points of its name's target, 12 of them between
    /// cells (00 §8 I-30; the web's rows are 37 apart).
    var pitch: CGFloat { max(cell + 12, Size.target) }

    func scaled(by scale: CGFloat) -> LedgerWidths {
        LedgerWidths(least: least * scale, name: name * scale, summary: summary * scale, cell: cell * scale)
    }
}

/// One line of the table: the name's column, the days' in equal parts, and the
/// week's. A stack for each line, all measured alike, where `Grid` would do for
/// the drawing alone: a modifier on a `GridRow` goes to each of its cells, and
/// a row here is one thing to VoiceOver.
private struct LedgerColumns<Name: View, Days: View, Summary: View>: View {
    let widths: LedgerWidths
    @ViewBuilder let name: Name
    @ViewBuilder let days: Days
    @ViewBuilder let summary: Summary

    var body: some View {
        HStack(spacing: LedgerWidths.gap) {
            name.frame(width: widths.name, alignment: .leading)
            days
            summary
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .frame(width: widths.summary, alignment: .trailing)
        }
    }
}

private struct LedgerRowView: View {
    let row: Ledger.Row
    let days: [Ledger.Day]
    let summaryLabel: String
    let words: LedgerWords
    let widths: LedgerWidths

    var body: some View {
        LedgerColumns(widths: widths) {
            if let target = row.target {
                ActionLink(target: target) { LedgerName(row: row, height: widths.pitch) }.buttonStyle(LedgerNameStyle())
            } else {
                LedgerName(row: row, height: widths.pitch)
            }
        } days: {
            ForEach(days.indices, id: \.self) { i in
                LedgerCellView(cell: row.cells.indices.contains(i) ? row.cells[i] : .nothing(), height: widths.cell)
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        } summary: {
            Text(verbatim: row.summary ?? "").type(.caption, weight: .bold)
                .foregroundStyle(Palette.ink3)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityHidden(true)
        }
        // One element, which presses as its name does: there, when a press is a
        // touch (the middle of the row is Wednesday).
        .accessibilityElement(children: .combine)
        .accessibilityActivationPoint(UnitPoint(x: 0.1, y: 0.5))
        .accessibilityLabel(Text(verbatim: A11yText.offProfileName(row.name, offProfile: row.offProfile, words: words.offProfile)))
        .accessibilityValue(Text(verbatim: A11yText.ledgerRowText(
            cells: row.cells, days: days, summary: row.summary, words: words, summaryLabel: summaryLabel)))
    }
}

private struct LedgerName: View {
    let row: Ledger.Row
    let height: CGFloat
    @Environment(\.trackerLabel) private var label

    var body: some View {
        HStack(spacing: Space.s2) {
            Circle().fill(label.palette.solid)
                .solidRing(in: .circle)
                .frame(width: Size.ledgerDot, height: Size.ledgerDot)
            Text(verbatim: row.name).type(.rowSm, weight: .bold).lineLimit(1).truncationMode(.tail)
            if row.offProfile {
                ConceptIconView(.eyeOff, size: 14, relativeTo: .footnote).foregroundStyle(Palette.dim)
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .contentShape(.rect)
    }
}

private struct LedgerNameStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressState(configuration.isPressed, in: .rounded(Radius.cell), hover: .highlight)
    }
}

private struct LedgerCellView: View {
    let cell: Ledger.Cell
    let height: CGFloat
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let shape = RoundedRectangle.rounded(Radius.cell)
        switch cell {
        case .value(let text, _):
            box { figure(text) }.background(label.palette.tint, in: shape)
        case .done:
            box { ConceptIconView(.check, size: 15, relativeTo: .footnote).foregroundStyle(label.palette.mark) }
                .background(label.palette.tint, in: shape)
        case .note:
            box { ConceptIconView(.noteDoc, size: 15, relativeTo: .footnote).foregroundStyle(label.palette.ink) }
                .background(label.palette.tint, in: shape)
        case .nothing: box {}.innerRing(Palette.rule, width: 1.5, in: shape)
        case .pending: box {}.dashedOutline(Palette.lineDash, in: shape)
        case .partial(let text, _): box { figure(text) }.dashedOutline(label.palette.mark, in: shape)
        // A day still ahead: no mark at all. An outline would read as missed,
        // a dash as still to come tonight.
        case .future: box {}
        }
    }

    private func box(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack { content() }.frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
    }

    private func figure(_ text: String) -> some View {
        Text(verbatim: text).type(.caption, weight: .heavy)
            .foregroundStyle(label.palette.ink)
            .lineLimit(1)
            // "1h 20m" in a column of 44.
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 1)
    }
}

#Preview("Ledger") {
    let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Today"].enumerated().map { i, day in
        Ledger.Day(short: day == "Today" ? day : "\(day.prefix(3)) \(12 + i)", long: day, isToday: day == "Today")
    }
    ScrollView {
        Ledger(
            caption: "Every tracker, Monday to today, grouped by check-in", days: days,
            groups: [
                .init(id: "evening", title: "Evening check-in", rows: [
                    .init(
                        id: "water", name: "Water", color: .slate, target: .perform {},
                        cells: [.value("8"), .value("7"), .value("8"), .value("6"), .value("8"), .value("8"), .partial("5")],
                        summary: "4 days at 8"),
                    .init(
                        id: "mood", name: "Mood", color: .plum, offProfile: true,
                        cells: [.value("3"), .nothing(), .done(), .note(), .value("1h 20m"), .future(), .pending()],
                        summary: "Average 3.3"),
                ])
            ],
            footnote: "Mood is off your profile. The rest is public. Dashed days are still to come tonight."
        )
        .padding()
    }
    .background(Palette.surface)
}

#Preview("Ledger, dark, large text") {
    Ledger(
        caption: "This week", days: [.init(short: "Today", long: "Today", isToday: true)],
        groups: [.init(id: "all", title: nil, rows: [.init(id: "run", name: "Run", color: .brick, cells: [.value("8.0")], summary: "14.1 of 20 km")])]
    )
    .padding()
    .background(Palette.surface)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility2)
}
