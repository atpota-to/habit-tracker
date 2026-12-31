// An account as Sign in and the Accounts sheet draw it (docs/ios/port/
// 11-screens-home-checkin.md §11.3; `src/screens/accounts/AccountFace.jsx`).

import SwiftUI
import TrackerKit

/// The account a handle named, "Is this you?": its face, its name and its handle.
struct AccountFace: View {
    let account: SignInIdentity

    var body: some View {
        let name = account.identityName, handle = account.identityHandle
        HStack(spacing: Space.s4) {
            Avatar(name: name, size: .s60, imageURL: account.avatar.flatMap(URL.init(string:)))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).type(.row)
                if handle != name { Text(verbatim: handle).type(.secondary, weight: .regular).foregroundStyle(Palette.dim) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Space.s4)
        .foregroundStyle(Palette.ink)
        .background(Palette.surface, in: .rounded(Radius.card))
        .outerRing(Palette.fill2, width: 1, in: .rounded(Radius.card))
        .accessibilityElement(children: .combine)
    }
}

/// A saved account in a list: its face, its name, and its handle with when this
/// device last used it.
struct AccountRow<Trailing: View>: View {
    private let account: AccountEntry
    private let subtitle: String?
    private let busy: String?
    private let isCurrent: Bool
    private let action: (() -> Void)?
    private let trailing: Trailing
    @Environment(\.storeClock) private var clock

    /// - Parameters:
    ///   - subtitle: In place of the handle and when it was last used.
    ///   - busy: What it says while it is on its way: "Opening bsky.social".
    ///   - isCurrent: The account the app is in, which has a check at its end.
    ///   - action: What a press does; nil while the list is edited.
    init(
        _ account: AccountEntry, subtitle: String? = nil, busy: String? = nil, isCurrent: Bool = false, action: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.account = account
        self.subtitle = subtitle
        self.busy = busy
        self.isCurrent = isCurrent
        self.action = action
        self.trailing = trailing()
    }

    var body: some View {
        let subtitle = subtitle ?? AccountList.accountMeta(account, clock.now(), cal: clock.cal)
        if isCurrent {
            ListRow(title: name, a11yValue: subtitle, size: .lg, current: true) {
                avatar
            } subtitle: {
                ListRowSubtitle(text: subtitle)
            } value: {
                ConceptIconView(.check, size: 18, relativeTo: .callout)
            }
        } else {
            ListRow(
                title: name, subtitle: subtitle, value: busy.map { ListRowValue($0) },
                chevron: busy == nil && action != nil && Trailing.self == EmptyView.self,
                target: action.map { .perform($0) }, size: .lg
            ) {
                avatar
            } trailing: {
                trailing
            }
        }
    }

    private var name: String { AccountList.accountName(account) }

    private var avatar: some View {
        Avatar(name: name, size: .s40, imageURL: account.avatar.flatMap(URL.init(string:)))
    }
}
