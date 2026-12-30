// The match in play and its scorecard (docs/ios/port/12-screens-trackers.md
// §8.4; `src/screens/tracker/game/GameParts.jsx#GameTop`), with who it is
// against and Discard behind three dots. The foot ends it. The screen stays on
// while it is up.

import SwiftUI
import TrackerKit

struct GameTopView: View {
    let tracker: TrackerRef
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    @TrackerPageModel private var page
    @Environment(MatchActions.self) private var matches
    @State private var isChangingWho = false

    var body: some View {
        if let session = matches.live(tracker) {
            let canScore = !compact && !page.isArchived(tracker)
            VStack(alignment: .leading, spacing: 0) {
                SectionHead(title: "Match in play", headingLevel: headingLevel, meta: compact ? nil : page.matchMeta(tracker, session)) {
                    if canScore { MoreMenu(label: "More for this match", items: menu(session)) }
                }
                .sectionHeadInset()
                if compact {
                    Text(verbatim: page.matchLine(tracker, session)).type(.secondary, weight: .bold)
                        .foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        // Started here, where there is no scorecard to take focus.
                        .onAppear { _ = matches.takeStarted(session.rkey) }
                } else {
                    ScorecardView(tracker: tracker, session: session, editable: canScore)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Match in play"))
            .keepsAwake(canScore)
            .sheet(isPresented: $isChangingWho) {
                WhoSheet(tracker: tracker, purpose: .change(from: session.entry.opponent ?? ""), onClose: { isChangingWho = false }) { name in
                    if matches.setOpponent(tracker, session, name).ok { isChangingWho = false }
                }
            }
        }
    }

    private func menu(_ session: EntryRef) -> [MenuItem] {
        let isVersus = Scorecard.isVersus(tracker)
        let who = MenuItem(title: "Change who you're playing") { isChangingWho = true }
        let discard = MenuItem(title: "Discard the match", role: .destructive, separated: isVersus) {
            // It goes with the match, so what is left to do takes VoiceOver.
            if matches.discard(tracker, session).ok { page.router.focus.focusFoot() }
        }
        return isVersus ? [who, discard] : [discard]
    }
}
