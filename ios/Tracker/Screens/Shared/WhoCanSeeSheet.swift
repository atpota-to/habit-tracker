// Who can see a health tracker you are about to copy (D-35;
// docs/ios/port/12-screens-trackers.md §10.10; the web's `WhoCanSeeSheet.jsx`).
// Track this too and Duplicate make the copy in one press; for a health
// tracker, or a workout whose heart rate would be Public with it, this asks
// first, with nothing chosen. Put away, nothing is copied. `WhoCanSeeAsk`
// holds the questions; `OverlayCenter.askWhoCanSee` opens it.

import Observation
import SwiftUI
import TrackerKit

struct WhoCanSeeSheet: View {
    let ask: WhoCanSeeAsk
    let answer: @MainActor (WhoCanSeeAsk.Answer) -> Void
    let close: () -> Void
    @Environment(\.overlayHold) private var hold

    var body: some View {
        WhoCanSeeQuestion(model: hold.keep { WhoCanSeeModel(ask) }, answer: answer, close: close)
    }
}

/// What is chosen so far, kept while a flow comes up under the sheet.
@MainActor @Observable final class WhoCanSeeModel {
    var ask: WhoCanSeeAsk
    init(_ ask: WhoCanSeeAsk) { self.ask = ask }
}

private struct WhoCanSeeQuestion: View {
    @Bindable var model: WhoCanSeeModel
    let answer: @MainActor (WhoCanSeeAsk.Answer) -> Void
    let close: () -> Void

    var body: some View {
        let ask = model.ask
        SheetScaffold(title: ask.title, showClose: false, escapeCloses: false, onClose: close) {
            VStack(alignment: .leading, spacing: Space.s5) {
                if ask.asks.tracker {
                    WhoCanSeeIt(value: ask.visibility.map { $0 == .public ? .public : .unlisted }, hideLegend: true) { audience in
                        model.ask.visibility = audience == .public ? .public : .unlisted
                    }
                }
                if ask.asksHeart {
                    ChoiceGroup(legend: WhoCanSeeAsk.heartTitle, hideLegend: !ask.asks.tracker, selection: $model.ask.heart) {
                        heart(.public, .public)
                        heart(.unlisted, .unlisted)
                    }
                }
            }
        } footer: {
            Button("Cancel", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            Button(ask.action) {
                guard let said = model.ask.answer else { return }
                close()
                answer(said)
            }
            .buttonStyle(.concept(.primary, full: true))
            .disabled(ask.answer == nil)
        }
    }

    private func heart(_ value: TrackerVisibility, _ column: FieldVisibility) -> some View {
        let words = TrackerForm.columnVisibility[column]
        return ChoiceCard(value: value, title: words?.title ?? "", description: words?.description)
    }
}

/// Who can see one tracker of several, in a line of its own: a name and the
/// choice, which says Choose until there is one (first run's last step, New
/// area).
struct WhoSelect: View {
    let name: String
    @Binding var visibility: TrackerVisibility?
    /// What is still to be picked, once a press was stopped by it.
    var missing = ""

    var body: some View {
        SelectMenu(label: "\(name): who can see it", placeholder: "Choose", options: Self.choices, selection: $visibility)
            .accessibilityHint(Text(verbatim: visibility == nil ? missing : ""))
    }

    private static let choices: [SelectItem<TrackerVisibility?>] = [
        SelectItem(value: .public, title: TrackerVisibilityWords.public.title),
        SelectItem(value: .unlisted, title: TrackerVisibilityWords.unlisted.title),
    ]
}

#Preview("WhoCanSeeSheet") {
    Color.clear.sheet(isPresented: .constant(true)) {
        if let ask = WhoCanSeeAsk(["name": "Sleep"], name: "Sleep", starts: .public, action: "Duplicate") {
            WhoCanSeeSheet(ask: ask, answer: { _ in }, close: {})
        }
    }
}
