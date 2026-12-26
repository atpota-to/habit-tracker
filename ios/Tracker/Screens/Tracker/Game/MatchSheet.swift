// One match, to correct (docs/ios/port/12-screens-trackers.md §8.4;
// `src/screens/tracker/game/MatchSheet.jsx`): what Edit opens on a game's row in
// History. Its rounds are written as they change; who it was against and how it
// ended wait for Save changes. It keeps its end and its day, and nothing is
// shared.

import SwiftUI
import TrackerKit

struct MatchSheet: View {
    let tracker: TrackerRef
    let rkey: String
    let onClose: () -> Void
    @TrackerPageModel private var page
    @Environment(MatchActions.self) private var matches
    @State private var result: GameResult?
    @State private var who = ""
    /// Kept so that the sheet still draws its match as it goes.
    @State private var last: EntryRef?

    var body: some View {
        let found = matches.match(rkey, of: tracker)
        Group {
            if let session = found ?? last { sheet(session) } else { SheetScaffold(title: "Match", onClose: onClose) {} }
        }
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
        .onAppear {
            result = stored(found)
            who = found?.entry.opponent ?? ""
        }
        .onChange(of: found, initial: true) { _, found in if let found { last = found } }
        // A round corrected above can turn the result round, and another device
        // can change either: both follow until they are touched here.
        .onChange(of: stored(last)) { old, new in if result == old { result = new } }
        .onChange(of: last?.entry.opponent) { old, new in if who == old ?? "" { who = new ?? "" } }
        // Deleted while it was open.
        .onChange(of: found == nil) { _, isGone in if isGone { onClose() } }
    }

    private func stored(_ session: EntryRef?) -> GameResult? { session?.entry.result }

    @ViewBuilder private func sheet(_ session: EntryRef) -> some View {
        let mode = GameModel.resultModeOf(tracker), versus = Scorecard.isVersus(tracker)
        let hasResult = jsTruthy(session.value["result"])
        let picksResult = (jsTruthy(session.value["endedAt"]) || hasResult) && (mode != "none" || hasResult)
        let newResult = picksResult && result != stored(session) ? result : nil
        let isNewWho = versus && JSText.trim(who) != JSText.trim(session.entry.opponent ?? "")
        SheetScaffold(title: page.matchTitle(tracker, session), escapeCloses: false, onClose: onClose) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ScorecardView(tracker: tracker, session: session)
                if versus { ConceptField(label: "Against", note: "optional", text: $who, maxLength: 64) }
                if picksResult {
                    ChipRadioGroup(legend: "The result", options: Scorecard.results.map { ChipOption(value: Optional($0.value), title: $0.label) },
                                   selection: $result)
                    // The scores decide the others.
                    if mode == "manual" { PageNote("Changing a round leaves the result as you picked it.") }
                }
                if versus { LogPrivacy(sentence: TrackerPageLog.privacy(for: tracker, what: "match")) }
            }
        } footer: {
            Button("Close", action: onClose).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            if picksResult || versus {
                Button("Save changes") { save(session, who: isNewWho ? who : nil, result: newResult) }
                    .buttonStyle(.concept(.label, full: true))
                    .disabled(newResult == nil && !isNewWho)
            }
        }
    }

    private func save(_ session: EntryRef, who: String?, result: GameResult?) {
        if let who, !matches.setOpponent(tracker, session, who).ok { return }
        if let result, result != .draw { matches.setResult(tracker, matches.match(rkey, of: tracker) ?? session, result) }
    }
}
