// Pull to refresh (docs/ios/port/00-conventions.md C-65), as every page has it.

import SwiftUI

extension View {
    /// `.refreshable`, keeping nothing of a page that has gone. Under a
    /// navigation bar, iOS 27.2 never lets go of a refresh control nor of its
    /// action, and an action written on a page holds the page: its models, and
    /// the account they read.
    func pullsToRefresh(_ refresh: @escaping () async -> Void) -> some View { modifier(PullToRefresh(refresh: refresh)) }
}

private struct PullToRefresh: ViewModifier {
    let refresh: () async -> Void
    @State private var held = Held()

    /// The page's own, and gone with it: the control has only the way to it.
    @MainActor final class Held {
        var refresh: (() async -> Void)?
    }

    func body(content: Content) -> some View {
        held.refresh = refresh
        return content.refreshable { [weak held] in await held?.refresh?() }
    }
}
