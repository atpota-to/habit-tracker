// The match in play and its scorecard (docs/ios/port/12-screens-trackers.md
// §8.4; `src/screens/tracker/game/GameParts.jsx#GameTop`), with Change for who
// it is against and Discard. The foot ends it. The screen stays on while it is
// up.

import SwiftUI
import TrackerKit

struct GameTopView: View {
    let tracker: TrackerRef
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    @TrackerPageModel private var page
    @Environment(MatchActions.self) private var matches
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isChangingWho = false

    var body: some View {
        if let session = matches.live(tracker) {
            let canScore = !compact && !page.isArchived(tracker)
            VStack(alignment: .leading, spacing: 0) {
                SectionHead(title: "Match in play", headingLevel: headingLevel, meta: compact ? nil : page.matchMeta(tracker, session)) {
                    if canScore { actions(session) }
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

    private func actions(_ session: EntryRef) -> some View {
        // The two never fit one line at the largest text sizes.
        let wraps = textSize.isAccessibilitySize
        return (wraps ? AnyLayout(FlowLayout(spacing: Space.s1, lineSpacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s1))) {
            if Scorecard.isVersus(tracker) {
                Button("Change") { isChangingWho = true }
                    .accessibilityLabel(Text(verbatim: "Change who you are playing"))
            }
            Button("Discard") {
                // It goes with the match, so what is left to do takes VoiceOver.
                if matches.discard(tracker, session).ok { page.router.focus.focusFoot() }
            }
            .buttonStyle(.concept(.text, size: .sm, icon: .close))
            .accessibilityLabel(Text(verbatim: "Discard this match"))
        }
        .buttonStyle(.concept(.text, size: .sm))
        .fixedSize(horizontal: !wraps, vertical: true)
        .padding(.trailing, -Space.s1)
        .padding(.leading, wraps ? -Space.s2 : 0)
    }
}
