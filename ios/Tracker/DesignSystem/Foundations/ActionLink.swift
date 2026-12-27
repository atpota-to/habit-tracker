// Where a press leads (docs/ios/port/10-design-system.md §9, "href →
// ActionTarget"; the web's `LinkOrButton.jsx`).

import SwiftUI

/// What pressing something does: run an action, or open a page of the
/// navigation stack around it. A screen registers `navigationDestination(for:)`
/// for the values it passes.
///
/// A primitive that may lead nowhere takes `ActionTarget?` and draws the same
/// thing, not pressable, for `nil`.
enum ActionTarget {
    case perform(() -> Void)
    case navigate(AnyHashable)
}

/// Opens a link's page where the stack around it is not made of the links' own
/// values, which such a stack would pass over without a word.
@MainActor protocol PageOpener: AnyObject {
    func openPage(_ value: AnyHashable)
}

extension EnvironmentValues {
    /// Nil where the stack opens the links itself.
    @Entry var pageOpener: (any PageOpener)?
}

/// A button or a navigation link, whichever its target asks for. It looks like
/// its label; give it a `ButtonStyle` for more.
struct ActionLink<Label: View>: View {
    let target: ActionTarget
    @ViewBuilder let label: () -> Label
    @Environment(\.pageOpener) private var opener

    var body: some View {
        switch target {
        case .perform(let action): Button(action: action, label: label)
        case .navigate(let value):
            if let opener { Button { opener.openPage(value) } label: { label() } } else { link(value.wrapped) }
        }
    }

    /// The link holds the value itself, not the `AnyHashable` round it, whose
    /// type no `navigationDestination(for:)` names.
    private func link(_ value: some Hashable) -> NavigationLink<Label, Never> {
        NavigationLink(value: value, label: label)
    }
}

extension AnyHashable {
    fileprivate var wrapped: any Hashable { base as? any Hashable ?? self }
}

#Preview("ActionLink") {
    NavigationStack {
        VStack(spacing: Space.s4) {
            ActionLink(target: .perform {}) { Text(verbatim: "Runs an action") }
            ActionLink(target: .navigate(7)) { Text(verbatim: "Opens a page") }
        }
        .navigationDestination(for: Int.self) { Text(verbatim: "Page \($0)") }
    }
}
