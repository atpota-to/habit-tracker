// A few things to do with what is shown, behind the three dots
// (docs/ios/port/10-design-system.md §9.7; the web's `Menu.jsx`): Report,
// Block, Leave. The system draws the menu, and finds it room.

import SwiftUI
import TrackerKit

struct MenuItem: Identifiable {
    var title: String
    var icon: ConceptIcon?
    var role: ButtonRole?
    var disabled: Bool
    /// A line over it: it does more than the ones before.
    var separated: Bool
    var action: () -> Void

    /// Its words, which no two in a menu share.
    var id: String { title }

    init(
        title: String, icon: ConceptIcon? = nil, role: ButtonRole? = nil, disabled: Bool = false,
        separated: Bool = false, action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.role = role
        self.disabled = disabled
        self.separated = separated
        self.action = action
    }
}

struct MoreMenu: View {
    private let label: String
    private let icon: ConceptIcon
    private let variant: IconButtonVariant
    /// What it offers: a feed card's long press offers the same.
    let items: [MenuItem]

    /// - Parameters:
    ///   - label: What is in it: "More: block or report".
    ///   - variant: `.fill` in a header, `.bare` in a card or a row.
    init(label: String, icon: ConceptIcon = .dots, variant: IconButtonVariant = .bare, items: [MenuItem]) {
        self.label = label
        self.icon = icon
        self.variant = variant
        self.items = items
    }

    var body: some View {
        Menu {
            MenuItems(items)
        } label: {
            IconButtonFace(icon, variant: variant)
        }
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label))
    }
}

/// The items by themselves, for the long press on the same card or row:
///
///     .contextMenu { MenuItems(items) }
struct MenuItems: View {
    private let items: [MenuItem]

    init(_ items: [MenuItem]) { self.items = items }

    var body: some View {
        ForEach(items) { item in
            if item.separated { Divider() }
            Button(role: item.role, action: item.action) {
                if let icon = item.icon {
                    Label { Text(verbatim: item.title) } icon: { icon.image }
                } else {
                    Text(verbatim: item.title)
                }
            }
            .disabled(item.disabled)
        }
    }
}

#Preview("MoreMenu") {
    MoreMenu(
        label: "More: block or report",
        items: [
            MenuItem(title: "Report", icon: .flag) {}, MenuItem(title: "Block", icon: .block) {},
            MenuItem(title: "Mute", icon: .eyeOff, disabled: true) {},
            MenuItem(title: "Leave group", icon: .leave, separated: true) {},
        ]
    )
    .foregroundStyle(Palette.ink)
    .padding()
}
