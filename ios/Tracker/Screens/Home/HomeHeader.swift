// The top of Home, and the column it stands in (docs/ios/port/
// 11-screens-home-checkin.md §3.2, D1, DD1): the greeting over the date, with
// the bell, and on iPad "+ Log something" before it. A phone logs from the plus
// in its tab bar (web D-73). The loading page draws the same frame, so nothing moves
// when the day arrives.

import SwiftUI
import TrackerKit

struct HomeFrame<Content: View, Actions: View>: View {
    private let now: Date
    private let content: Content
    private let actions: Actions
    @Environment(\.layoutMode) private var layout
    @Environment(\.storeClock) private var clock

    /// The widest a phone's column gets: held sideways, or on an iPad's narrow
    /// window, the buttons and rows keep a phone's proportions.
    private static var phoneMax: CGFloat { 560 + 2 * Space.gutter }

    init(now: Date, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.now = now
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        let greeting = HomeModel.greetingFor(now, cal: clock.cal), isPhone = layout == .phone
        VStack(spacing: 0) {
            TabRootHeader(greeting, kicker: HomeModel.dateLine(now, cal: clock.cal, locale: clock.locale), wrapsActions: true,
                          shrinksTitleTo: 26) { actions }
            PageBody { content }
                .padding(.top, isPhone ? 14 : Space.s6)
                .padding(.bottom, Space.s10)
        }
        .frame(maxWidth: isPhone ? Self.phoneMax : nil)
        .frame(maxWidth: .infinity)
        // The greeting says nothing of where you are.
        .placePage(greeting, sceneTitle: "Home")
    }
}

struct HomeActions: View {
    @Environment(\.layoutMode) private var layout
    @Environment(NotificationStore.self) private var notifications
    @Environment(AppRouter.self) private var router

    var body: some View {
        let isPhone = layout == .phone
        let unread = NotificationStore.unreadCount(notifications.items, lastSeen: notifications.lastSeen)
        if !isPhone {
            Button("Log something") { router.openLogSheet() }
                .buttonStyle(.concept(.outline, size: .sm, pill: true, icon: .plus))
        }
        IconButton(label: unread > 0 ? "Notifications, \(unread) new" : "Notifications", icon: .bell,
                   variant: isPhone ? .fill : .outline, badge: unread > 0) { router.openNotifications() }
            .opens(.notifications)
    }
}

/// The phone's column: each block spaced from the one above by what it is.
/// A heading's row is 44 high, so two sections in a row need little between
/// them.
nonisolated struct HomeColumn: Layout {
    enum Block: Sendable { case plain, hero, section, newWeek, lastNight, note }

    func gap(before block: Block, after last: Block?) -> CGFloat {
        guard let last else { return block == .hero ? 6 : 0 }
        return switch block {
        case .newWeek: 4
        case .section: last == .section ? 4 : 12
        case .lastNight: 6
        case .note: 8
        case .plain, .hero: 12
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        return CGSize(width: width, height: place(subviews, in: width) { _, _, _ in })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = place(subviews, in: bounds.width) { view, y, size in
            view.place(at: CGPoint(x: bounds.minX, y: bounds.minY + y), proposal: size)
        }
    }

    private func place(_ subviews: Subviews, in width: CGFloat, _ put: (LayoutSubview, CGFloat, ProposedViewSize) -> Void) -> CGFloat {
        var y: CGFloat = 0
        var last: Block?
        for view in subviews {
            let block = view[HomeBlock.self], size = ProposedViewSize(width: width, height: nil)
            y += gap(before: block, after: last)
            put(view, y, size)
            y += view.sizeThatFits(size).height
            last = block
        }
        return y
    }
}

nonisolated struct HomeBlock: LayoutValueKey {
    static let defaultValue = HomeColumn.Block.plain
}

extension View {
    /// Which of Home's blocks this is, for the space over it on a phone.
    func homeBlock(_ block: HomeColumn.Block) -> some View { layoutValue(key: HomeBlock.self, value: block) }
}
