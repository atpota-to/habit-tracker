// The large figure in a tracker's own part (docs/ios/port/
// 12-screens-trackers.md §8.1, §8.4): how long its clock has run, a match's
// score.

import SwiftUI
import TrackerKit

extension View {
    /// 40 on 44, or 28 on 32 in the board's inspector. It stays on one line and
    /// stops growing where the app's other figures do.
    func partFigure(compact: Bool) -> some View {
        type(compact ? .subtitle : .question)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .dynamicTypeSize(...DynamicTypeSize.largestForFigures)
    }
}
