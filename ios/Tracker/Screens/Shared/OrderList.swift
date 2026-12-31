// A list while its order is being changed (docs/ios/port/12-screens-trackers.md
// §8.3; `src/screens/shared/OrderList.jsx`): each row its name, the line under
// it, and Move up and Move down, with nothing else on it. Behind "Change the
// order" on a project's steps and a time tracker's categories, so the rows you
// edit keep their width for the words. A row held drags too, and either says
// where it went.

import SwiftUI
import TrackerKit

struct OrderListRow<ID: Hashable & Sendable>: Identifiable, Sendable {
    let id: ID
    let title: String
    var subtitle: String?
}

struct OrderList<ID: Hashable & Sendable>: View {
    /// VoiceOver's name for the list.
    let label: String
    let rows: [OrderListRow<ID>]
    /// The row to its new slot, counted as if it had been taken out first.
    let move: (ID, Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ConceptList(label: label) {
            ForEach(rows) { row in
                let index = rows.firstIndex { $0.id == row.id } ?? 0
                MovableRow(
                    title: row.title, subtitle: row.subtitle, place: "\(index + 1) of \(rows.count)",
                    isFirst: index == 0, isLast: index == rows.count - 1
                ) { take(row.id, to: index + $0) }
            }
            .reorderable()
        }
        .reorderContainer(for: OrderListRow<ID>.self) { change in
            guard let moved = change.sources.first,
                  let to = RowOrder.slot(of: moved, before: change.destination.position.next, in: rows.map(\.id)) else { return }
            take(moved, to: to)
        }
        .animation(Motion.card.unless(reduceMotion), value: rows.map(\.id))
        // On an iPad the round buttons show on a card, not on the canvas.
        .listCard()
    }

    private func take(_ id: ID, to slot: Int) {
        guard rows.indices.contains(slot), let row = rows.first(where: { $0.id == id }) else { return }
        move(id, slot)
        MovableRow.say(RowOrder.moved(row.title, to: slot, of: rows.count))
    }
}

/// A row's title, then up and down. VoiceOver hears its place, and moves it from
/// the row too.
struct MovableRow: View {
    let title: String
    var subtitle: String?
    /// "2 of 4".
    let place: String
    let isFirst: Bool
    let isLast: Bool
    /// -1 is up, 1 down.
    let move: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // At the largest text the buttons go under the title.
        let isLarge = textSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s2))
        layout {
            // As tall as a check-in's, with room round the buttons.
            ListRow(title: title, subtitle: subtitle, size: .lg).placed(place)
                .accessibilityActions {
                    if !isFirst { Button("Move up") { move(-1) } }
                    if !isLast { Button("Move down") { move(1) } }
                }
                // Before its buttons, which are as tall as it.
                .accessibilitySortPriority(1)
            MoveButtons(name: title, isFirst: isFirst, isLast: isLast, place: place, move: move)
                .padding(isLarge ? EdgeInsets(top: 0, leading: 6, bottom: 10, trailing: 0) : EdgeInsets())
        }
        .accessibilityElement(children: .contain)
    }

    /// Where it went, over what VoiceOver says of the button pressed.
    static func say(_ words: String) {
        var said = AttributedString(words)
        said.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(said).post()
    }
}

/// "Change the order", under a list being edited, then "Done".
struct OrderButton: View {
    @Binding var isOrdering: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(isOrdering ? "Done" : "Change the order") {
            withAnimation(Motion.quick.unless(reduceMotion)) { isOrdering.toggle() }
        }
        // Outlined, so that it shows on an iPad's canvas too.
        .buttonStyle(.concept(isOrdering ? .primary : .outline, size: .sm))
    }
}
