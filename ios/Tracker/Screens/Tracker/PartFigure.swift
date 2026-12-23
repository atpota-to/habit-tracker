// The large figure in a tracker's own part (docs/ios/port/
// 12-screens-trackers.md §8.1, §8.4): how long its clock has run, a match's
// score.

import SwiftUI
import TrackerKit

/// 40 on 44, or 28 on 32 in the board's inspector, and smaller where its line
/// is too short for it. It stops growing where the app's other figures do.
///
/// The sizes are tried in turn because a `minimumScaleFactor` with an exact line
/// height draws the figure cut short in a card that has words under it.
struct PartFigure: View {
    let text: String
    var compact = false

    init(_ text: String, compact: Bool = false) {
        self.text = text
        self.compact = compact
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if !compact { figure(.question) }
            figure(.subtitle)
            figure(.row)
        }
        .dynamicTypeSize(...DynamicTypeSize.largestForFigures)
    }

    private func figure(_ role: TypeRole) -> some View {
        Text(verbatim: text).type(role, weight: .heavy, face: .display).lineLimit(1)
    }
}
