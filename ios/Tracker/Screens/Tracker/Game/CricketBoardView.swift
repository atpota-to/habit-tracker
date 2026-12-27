// Darts cricket's grid (docs/ios/port/12-screens-trackers.md §8.4;
// `src/screens/tracker/game/Scorecard.jsx#CricketBoard`): 20 down to 15 and the
// bull, your marks on one side of each number and theirs on the other. A press
// on a number adds a mark to the turn; Score the turn writes it, and the darts
// change hands.

import SwiftUI
import TrackerKit

struct CricketBoardView: View {
    let tracker: TrackerRef
    let session: EntryRef
    @Environment(MatchActions.self) private var matches
    @State private var turn = CricketTurn()
    /// Marks pressed, as a count, for the haptic.
    @State private var presses = 0
    @AccessibilityFocusState private var isOnThrower: Bool
    /// The least the numbers' column reads at, and a side's marks.
    @ScaledMetric(relativeTo: .callout) private var keyLeast: CGFloat = 58
    @ScaledMetric(relativeTo: .callout) private var markLeast: CGFloat = 26

    var body: some View {
        let opponent = Scorecard.oppName(session.entry)
        let grid = Scorecard.cricketGrid(session.entry, pending: turn.pending, thrower: turn.thrower)
        let words = Scorecard.turnWords(session.entry, pending: turn.pending, thrower: turn.thrower, opponent: opponent)
        VStack(alignment: .leading, spacing: Space.s3) {
            Segmented(
                kind: .radio, items: [SegmentItem(value: MatchSide.mine, title: "You throw"), SegmentItem(value: .opp, title: "\(opponent) throws")],
                selection: turn.thrower, onChange: { turn.thrower = $0 }, label: "Who is throwing")
                .accessibilityFocused($isOnThrower)
            MatchTable(least: keyLeast + 2 * markLeast) { width in
                // The numbers keep the width their words need, so at a large
                // text size they are on the screen to be pressed.
                let side = min(width * 0.38, (width - keyLeast) / 2)
                VStack(spacing: Space.s1) {
                    head(opponent, side: side)
                    ForEach(grid.rows) { row in
                        CricketRow(row: row, side: side, key: width - 2 * side) { press(row.key) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: Scorecard.targetWords(row, thrower: turn.thrower, opponent: opponent)))
                            .accessibilityValue(Text(verbatim: Scorecard.standingWords(row, opponent: opponent)))
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { press(row.key) }
                    }
                }
                .padding(.vertical, Space.s1)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Marks on 20 down to 15 and the bull. Press a number to add a mark this turn."))
            .haptic(.select, trigger: presses)
            PageNote(words)
            HStack(spacing: Space.s2) {
                Button("Score the turn", action: score).buttonStyle(.concept(.secondary, size: .md, waits: turn.pendingCount == 0))
                if turn.pendingCount > 0 { Button("Clear") { turn.clear() }.buttonStyle(.concept(.text, size: .sm)) }
            }
        }
        .announces(words)
        .onChange(of: session.rkey, initial: true) { turn.show(session.rkey) }
        .task(id: session.rkey) {
            guard matches.takeStarted(session.rkey) else { return }
            // Once the sheet that started it has gone.
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { isOnThrower = true }
        }
    }

    /// Whose marks are whose; the one throwing is underlined. A name wider than
    /// its side goes on over the numbers' column.
    private func head(_ opponent: String, side: CGFloat) -> some View {
        HStack(spacing: 0) {
            headWord("You", isThrowing: turn.thrower == .mine).frame(minWidth: side)
            Spacer(minLength: 0)
            headWord(opponent, isThrowing: turn.thrower == .opp).frame(minWidth: side)
        }
        .accessibilityElement(children: .combine)
    }

    private func headWord(_ words: String, isThrowing: Bool) -> some View {
        Text(verbatim: words).type(.caption, weight: isThrowing ? .heavy : .bold)
            .foregroundStyle(isThrowing ? Palette.ink : Palette.dim)
            .lineLimit(1)
            .padding(.bottom, 4)
            .overlay(alignment: .bottom) { if isThrowing { Rectangle().fill(Palette.ink).frame(height: 1) } }
            .padding(.horizontal, Space.s2)
    }

    private func press(_ key: String) {
        turn.bump(key, busy: matches.state.busy)
        presses += 1
    }

    private func score() {
        guard let score = turn.commit(busy: matches.state.busy) else { return }
        turn.settled(score, ok: matches.addRound(tracker, session, score.round).ok)
    }
}

// MARK: - A number

private struct CricketRow: View {
    let row: CricketGrid.Row
    /// How wide each side's marks are, and the number between them.
    let side: CGFloat
    let key: CGFloat
    let press: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            MarkCell(cell: row.mine).frame(width: side)
            Button(action: press) {
                HStack(spacing: Space.s1) {
                    Text(verbatim: row.label).type(.row, weight: .heavy, face: .display).strikethrough(row.isDead)
                    if row.pending > 0 { PendingMarks(count: row.pending) }
                }
                .lineLimit(1)
                .padding(.horizontal, Space.s2)
            }
            .buttonStyle(TargetStyle(isDead: row.isDead, width: key))
            .frame(width: key)
            .frame(minHeight: 48)
            .background(Palette.sunken)
            MarkCell(cell: row.opp).frame(width: side)
        }
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(.rounded(Radius.segment))
    }
}

private struct PendingMarks: View {
    let count: Int
    @Environment(\.trackerLabel) private var label

    var body: some View {
        Text(verbatim: "+\(count)").type(.caption, weight: .heavy).foregroundStyle(label.palette.inkDeep)
    }
}

/// A raised key; one both sides have closed lies flat in a dashed line, struck
/// through, since marks there no longer count.
private struct TargetStyle: ButtonStyle {
    let isDead: Bool
    /// The column it stands in.
    let width: CGFloat
    @ScaledMetric(relativeTo: .callout) private var least: CGFloat = 72

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        let key = configuration.label
            .foregroundStyle(isDead ? Palette.dim : Palette.ink)
            .frame(minWidth: min(least, width), minHeight: Size.target)
            .contentShape(shape)
        Group {
            if isDead {
                key.overlay { shape.strokeBorder(Palette.lineDash, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
            } else {
                key.raised(Palette.surface, in: shape)
            }
        }
        .offset(y: configuration.isPressed ? 1 : 0)
    }
}

/// A side's marks on a number, tinted once it is closed.
private struct MarkCell: View {
    let cell: CricketGrid.Cell
    @Environment(\.trackerLabel) private var label

    var body: some View {
        MarkGlyph(marks: cell.marks)
            .foregroundStyle(cell.closed ? label.palette.inkDeep : Palette.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(cell.closed ? label.palette.tint : Palette.sunken)
    }
}

/// One slash, an X, a circled X.
private struct MarkGlyph: View {
    let marks: Int
    @ScaledMetric(relativeTo: .callout) private var size: CGFloat = 22

    var body: some View {
        let marks = min(3, max(0, marks))
        Path { path in
            guard marks > 0 else { return }
            path.move(to: CGPoint(x: 6, y: 18))
            path.addLine(to: CGPoint(x: 18, y: 6))
            if marks > 1 {
                path.move(to: CGPoint(x: 6, y: 6))
                path.addLine(to: CGPoint(x: 18, y: 18))
            }
            if marks > 2 { path.addEllipse(in: CGRect(x: 2.5, y: 2.5, width: 19, height: 19)) }
        }
        .applying(CGAffineTransform(scaleX: size / 24, y: size / 24))
        .stroke(style: StrokeStyle(lineWidth: 2.4 * size / 24, lineCap: .round))
        .frame(width: size, height: size)
    }
}
