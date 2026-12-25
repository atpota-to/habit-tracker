// A match's scorecard (docs/ios/port/12-screens-trackers.md §8.4;
// `src/screens/tracker/game/Scorecard.jsx`): the totals, the rounds so far, each
// of which can be changed, and the way to score the next one. Darts cricket is
// played on its grid, so the grid comes before the turns. The match in play on
// its page and a finished one in `MatchSheet` share it.

import SwiftUI
import TrackerKit

struct ScorecardView: View {
    let tracker: TrackerRef
    let session: EntryRef
    var editable = true
    @TrackerPageModel private var page
    @Environment(MatchActions.self) private var matches
    @State private var editing: OpenRound?
    @AccessibilityFocusState private var focus: ScoreFocus?

    private struct OpenRound: Identifiable {
        let row: RoundRow
        var id: Int { row.index }
    }

    var body: some View {
        let isCricket = Scorecard.isCricket(tracker), rows = page.rounds(tracker, session)
        VStack(alignment: .leading, spacing: Space.s4) {
            TotalsView(totals: page.matchTotals(tracker, session))
            if editable, isCricket {
                CricketBoardView(tracker: tracker, session: session).accessibilityFocused($focus, equals: .next)
            }
            if !rows.isEmpty {
                RoundsTable(rows: rows, opponent: Scorecard.isVersus(tracker) ? Scorecard.oppName(session.entry) : nil, isCricket: isCricket,
                            editable: editable, focus: $focus, onEdit: { editing = OpenRound(row: $0) }, onDelete: delete)
            }
            if editable, !isCricket {
                RoundForm(tracker: tracker, session: session, label: "Add round \(rows.count + 1)") {
                    matches.addRound(tracker, session, $0).ok
                }
                .accessibilityFocused($focus, equals: .next)
            }
        }
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
        .sheet(item: $editing) { open in
            RoundSheet(tracker: tracker, session: session, row: open.row, onClose: { editing = nil }) { round in
                if matches.editRound(tracker, session, at: open.row.index, round).ok { editing = nil }
            }
        }
    }

    /// Its row goes: the round in its place takes VoiceOver, else the one
    /// before, else the next round's form.
    private func delete(_ row: RoundRow) {
        guard matches.deleteRound(tracker, session, at: row.index).ok else { return }
        let left = page.rounds(tracker, matches.match(session.rkey, of: tracker) ?? session).count
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            focus = left == 0 ? .next : .round(min(row.index, left - 1))
        }
    }
}

/// Where VoiceOver goes after a round is deleted.
enum ScoreFocus: Hashable {
    case round(Int)
    /// The way to score the next one.
    case next
}

// MARK: - The totals

private struct TotalsView: View {
    let totals: [TrackerPageViewModel.MatchTotal]

    var body: some View {
        HStack(spacing: Space.s2) {
            ForEach(totals, id: \.isMine) { TotalCard(total: $0) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Your side is the tracker's solid, the side it is about.
private struct TotalCard: View {
    let total: TrackerPageViewModel.MatchTotal
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.card)
        let card = VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: total.who).type(.secondary, weight: .bold).lineLimit(1)
            PartFigure(total.figure)
            if let note = total.note { Text(verbatim: note).type(.caption, weight: .semibold) }
        }
        .padding(EdgeInsets(top: Space.s3, leading: Space.s4, bottom: Space.s3, trailing: Space.s4))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        if total.isMine {
            card.foregroundStyle(label.palette.onSolid).background(label.palette.solid, in: shape).solidRing(in: shape)
        } else {
            card.foregroundStyle(label.palette.inkDeep).background(label.palette.tint, in: shape)
        }
    }
}

// MARK: - The rounds

/// Columns as wide as the page while their words fit, sliding sideways past
/// that.
struct MatchTable<Rows: View>: View {
    /// The narrowest it reads at.
    let least: CGFloat
    @ViewBuilder let rows: (_ width: CGFloat) -> Rows
    @State private var width: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            let width = max(least, width)
            rows(width).frame(width: width, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollEdges(.horizontal)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct RoundsTable: View {
    let rows: [RoundRow]
    /// Nil for a game against nobody.
    let opponent: String?
    let isCricket: Bool
    let editable: Bool
    let focus: AccessibilityFocusState<ScoreFocus?>.Binding
    let onEdit: (RoundRow) -> Void
    let onDelete: (RoundRow) -> Void
    @ScaledMetric(relativeTo: .subheadline) private var number: CGFloat = 64
    @ScaledMetric(relativeTo: .subheadline) private var least: CGFloat = 72

    private static let menu: CGFloat = 52

    var body: some View {
        let sides: CGFloat = opponent == nil ? 1 : 2, menu = editable ? Self.menu : 0
        MatchTable(least: number + sides * least + menu) { width in
            let side = (width - number - menu) / sides
            VStack(alignment: .leading, spacing: 0) {
                line(TableLine(first: isCricket ? "Turn" : "Round", mine: "You", opponent: opponent, number: number, side: side, isHead: true))
                    .accessibilityElement(children: .combine)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hairline(.bottom)
                ForEach(rows, id: \.index) { row in
                    HStack(spacing: 0) {
                        line(TableLine(first: "\(row.n)", mine: words(row.mine), opponent: opponent.map { _ in words(row.opp) }, number: number, side: side))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: Scorecard.spoken(row, opponent: opponent, isCricket: isCricket)))
                        if editable {
                            MoreMenu(label: "Change \(isCricket ? "turn" : "round") \(row.n)", items: actions(on: row))
                                .accessibilityFocused(focus, equals: .round(row.index))
                                .frame(width: Self.menu, alignment: .trailing)
                                .padding(.vertical, 6)
                        }
                    }
                    .hairline(.bottom, row.index == rows.last?.index ? .clear : Palette.rule)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: isCricket ? "Turns so far" : "Rounds so far"))
    }

    private func line(_ line: TableLine) -> some View { line }

    /// A turn breaks between its numbers, never inside "19 ×1".
    private func words(_ side: String) -> String { isCricket ? LineBreaks.keepParts(side) : side }

    private func actions(on row: RoundRow) -> [MenuItem] {
        let delete = MenuItem(title: "Delete", role: .destructive) { onDelete(row) }
        // A turn is marks on a grid: thrown again, not typed.
        return isCricket ? [delete] : [MenuItem(title: "Edit") { onEdit(row) }, delete]
    }
}

private struct TableLine: View {
    let first: String
    let mine: String
    let opponent: String?
    let number: CGFloat
    let side: CGFloat
    var isHead = false

    var body: some View {
        HStack(spacing: 0) {
            cell(first, width: number, isQuiet: true)
            cell(mine, width: side)
            if let opponent { cell(opponent, width: side) }
        }
    }

    private func cell(_ words: String, width: CGFloat, isQuiet: Bool = false) -> some View {
        Text(verbatim: words)
            .type(isHead ? .caption : .rowSm, weight: isHead || isQuiet ? .bold : .heavy)
            .foregroundStyle(isHead || isQuiet ? Palette.dim : Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(EdgeInsets(top: 6, leading: Space.s2, bottom: 6, trailing: Space.s2))
            .frame(width: width, alignment: .leading)
    }
}
