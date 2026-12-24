// A game's foot (docs/ios/port/12-screens-trackers.md §8.4;
// `src/screens/tracker/game/GameFoot.jsx`): Log a past one and Start a match,
// which first asks who it is against; with one in play, its end, as the scores
// have it, or as you say where you pick the result.

import SwiftUI
import TrackerKit

struct GameFootView: View {
    let tracker: TrackerRef
    var size: ButtonSize = .lg
    @TrackerPageModel private var page
    @Environment(MatchActions.self) private var matches
    @State private var sheet: FootSheet?

    private enum FootSheet: Identifiable {
        case who
        /// The match it ends, which its words still need as the sheet goes.
        case end(EntryRef)

        var id: Int { if case .who = self { 0 } else { 1 } }
    }

    var body: some View {
        let live = matches.live(tracker), color = TrackerLabels.colorIdOf(tracker)
        Group {
            if let live { endButton(live) } else { startButtons }
        }
        .frame(maxWidth: .infinity)
        .trackerLabel(color)
        .announces(live.map { Scorecard.playingWords($0.entry) } ?? "")
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .who:
                WhoSheet(tracker: tracker, purpose: .start, onClose: { self.sheet = nil }, onSave: start)
            case .end(let match):
                EndSheet(words: page.endWords(tracker, match), onClose: { self.sheet = nil }) { end(match, as: $0) }.trackerLabel(color)
            }
        }
        // Ended or discarded on another device: nothing is left to ask.
        .onChange(of: live == nil) { _, isOver in if isOver, case .end = sheet { sheet = nil } }
    }

    // MARK: - Starting one

    private var startButtons: some View {
        ButtonRow(spacing: Space.s2) {
            Button("Log a past one") { page.router.openLogSheet(trackerUri: tracker.uri) }
                .buttonStyle(.concept(.secondary, size: size))
                .accessibilityLabel(Text(verbatim: "Log a past one: a match of \(page.name(of: tracker, or: "the game"))"))
            Button("Start a match") {
                guard Scorecard.isVersus(tracker) else { return start(against: "") }
                // Its Undo would bring a second match into play, over the sheet.
                matches.dropDiscardUndo(of: tracker)
                sheet = .who
            }
            .buttonStyle(.concept(.label, size: size, full: true))
            .footAction()
        }
    }

    /// The scorecard takes focus: the first round is the next thing to do.
    private func start(against opponent: String) {
        if matches.start(tracker, against: opponent).ok { sheet = nil }
    }

    // MARK: - Ending it

    private func endButton(_ live: EntryRef) -> some View {
        let mode = GameModel.resultModeOf(tracker), picksResult = mode == "manual"
        let words = picksResult
            ? "End the match" : GameModel.endButton(resultMode: mode, picked: nil, derived: GameModel.derivedResult(tracker, live.entry)).label
        return Button(words) { if picksResult { sheet = .end(live) } else { end(live) } }
            .buttonStyle(.concept(.label, size: size, full: true))
    }

    private func end(_ live: EntryRef, as result: GameResult? = nil) {
        guard matches.end(tracker, live, as: result).ok else { return }
        let wasAsked = sheet != nil
        sheet = nil
        Task {
            // A sheet hands focus back first, to the button that went with the match.
            try? await Task.sleep(for: .milliseconds(wasAsked ? 600 : 50))
            page.router.focus.focusFoot()
        }
    }
}
