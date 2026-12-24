// A game's record over its finished matches, and who it was won and lost
// against (docs/ios/port/12-screens-trackers.md §8.4;
// `src/screens/tracker/game/GameParts.jsx`).

import SwiftUI
import TrackerKit

struct GamePartsView: View {
    let tracker: TrackerRef
    let entries: [EntryRef]
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    @TrackerPageModel private var page

    var body: some View {
        let record = page.record(tracker, entries)
        if !record.isEmpty {
            SectionBlock(title: "Record", headingLevel: headingLevel) {
                ConceptList(label: "The record so far") {
                    ForEach(record, id: \.label) { ListRow(title: $0.label, value: ListRowValue($0.value), size: .sm) }
                }
            }
            let rivals = compact ? [] : page.headToHead(tracker, entries)
            if !rivals.isEmpty {
                SectionBlock(title: "Head to head", headingLevel: headingLevel) {
                    ConceptList(label: "Head to head, won and lost") {
                        ForEach(rivals, id: \.label) { row in
                            ListRow(title: row.label, subtitle: row.games.map { "\($0) \($0 == 1 ? "match" : "matches")" },
                                    value: ListRowValue(row.value), size: .sm)
                        }
                    }
                }
            }
        } else if !compact {
            SectionBlock(title: "Record", headingLevel: headingLevel) {
                PageNote("No finished matches yet. Start one, or log one you played.")
            }
        }
    }
}
