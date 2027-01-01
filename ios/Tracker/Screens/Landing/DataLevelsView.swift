// "How your data works" in the three words the app uses for who can see a
// tracker (docs/ios/port/11-screens-home-checkin.md §10.2; `src/screens/
// landing/DataLevels.jsx`; the words are `DataLevel`'s). The landing's alone.
// On iPad they stand on a panel, beside their heading.

import SwiftUI
import TrackerKit

struct DataLevelsView: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let list = LandingWordList(words: DataLevel.words) { $0.icon }
        if layout == .phone {
            list.landingInset()
        } else {
            list
                .padding(.vertical, Space.s1)
                .padding(.horizontal, Space.s5)
                .background(Palette.surface, in: .rounded(Radius.cardLarge))
                .innerRing(Palette.fill2, in: .rounded(Radius.cardLarge))
        }
    }
}

private extension DataLevel {
    var icon: ConceptIcon {
        switch self {
        case .everyone: .globe
        case .offProfile: .eyeOff
        case .space: .lock
        }
    }
}

#Preview("DataLevelsView") {
    ScrollView { DataLevelsView().padding() }.background(Palette.page)
}

#Preview("DataLevelsView, iPad") {
    DataLevelsView().padding().background(Palette.canvas).environment(\.layoutMode, .desktop)
}
