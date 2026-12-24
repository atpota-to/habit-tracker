// The questions a match asks (docs/ios/port/12-screens-trackers.md §8.4;
// `GameFoot.jsx#WhoSheet`, `#EndSheet`): who it is against, as it starts or
// afterwards, and how it ended where you say.

import SwiftUI
import TrackerKit

struct WhoSheet: View {
    enum Purpose {
        case start
        /// The match in play is against someone else.
        case change(from: String)
    }

    let tracker: TrackerRef
    let purpose: Purpose
    let onClose: () -> Void
    /// A name, or "" for nobody in particular.
    let onSave: (String) -> Void
    @TrackerPageModel private var page
    @State private var who: String

    init(tracker: TrackerRef, purpose: Purpose, onClose: @escaping () -> Void, onSave: @escaping (String) -> Void) {
        self.tracker = tracker
        self.purpose = purpose
        self.onClose = onClose
        self.onSave = onSave
        let name = if case .change(let from) = purpose { from } else { "" }
        _who = State(initialValue: name)
    }

    var body: some View {
        let recent = Scorecard.recentOpponents(page.entries(of: tracker)), name = JSText.trim(who)
        SheetScaffold(title: isStart ? "Start a match" : "Change who you're playing", escapeCloses: false, onClose: onClose) {
            VStack(alignment: .leading, spacing: Space.s4) {
                // Never focused as it opens: a press on someone played before is
                // quicker than the keyboard.
                ConceptField(label: "Who are you playing?", note: "optional", text: $who, prompt: recent.first ?? "A name", maxLength: 64)
                    .submitLabel(isStart ? .go : .done)
                    .onSubmit { onSave(name) }
                if !recent.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel("Played before").accessibilityHidden(true)
                        PickGroup(label: "Played before", options: recent.map { PickOption(value: $0, title: $0) },
                                  selection: recent.first { JSText.utf8Equal($0, name) }, onChange: { who = $0 })
                    }
                }
                LogPrivacy(sentence: TrackerPageLog.privacy(for: tracker, what: "match"))
            }
        } footer: {
            Button("Cancel", action: onClose).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            Button(isStart ? "Start" : "Save") { onSave(name) }.buttonStyle(.concept(.label, full: true))
        }
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
    }

    private var isStart: Bool { if case .start = purpose { true } else { false } }
}

struct EndSheet: View {
    /// "112 to 98 against Sam".
    let words: String
    let onClose: () -> Void
    let onEnd: (GameResult) -> Void
    @State private var result: GameResult?

    var body: some View {
        SheetScaffold(title: "How did it end?", description: words.isEmpty ? nil : words, escapeCloses: false, onClose: onClose) {
            ChoiceGroup(legend: "The result", hideLegend: true, selection: $result) {
                ForEach(Scorecard.results, id: \.value) { ChoiceCard(value: Optional($0.value), title: $0.label) }
            }
        } footer: {
            Button("Cancel", action: onClose).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            Button("End the match") { if let result { onEnd(result) } }
                .buttonStyle(.concept(.label, full: true))
                .disabled(result == nil)
        }
    }
}
