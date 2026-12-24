// Actions under a swipe of a row (docs/ios/port/23-swiftui-xcode27.md §6.7), in a
// page whose scroll view is a `.swipeActionsContainer()`.

import SwiftUI

extension View {
    /// `.swipeActions` from the row's end, and no swipe while there are none: an
    /// empty one still slides the row aside over nothing, and the next press
    /// only puts it back instead of opening the row.
    @ViewBuilder func swipeActions(
        if hasSome: Bool, allowsFullSwipe: Bool = true, @ViewBuilder actions: () -> some View
    ) -> some View {
        if hasSome { swipeActions(edge: .trailing, allowsFullSwipe: allowsFullSwipe, content: actions) } else { self }
    }
}
