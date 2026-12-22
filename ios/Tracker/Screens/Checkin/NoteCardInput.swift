// A journal's card: a line or more, then Log (docs/ios/port/
// 11-screens-home-checkin.md §4.5; `CardInput.jsx#NoteCard`).

import SwiftUI
import TrackerKit

struct NoteCardInput: View {
    let ask: CheckinCardAsk
    @State private var text: String
    @Environment(\.layoutMode) private var layout

    init(ask: CheckinCardAsk) {
        self.ask = ask
        _text = State(initialValue: ask.face.answered.last?.entry.note ?? "")
    }

    var body: some View {
        NoteInput(
            text: $text, logLabel: ask.face.answered.isEmpty ? "Log the note" : "Save the note", label: ask.face.question,
            hideLabel: true, prompt: CheckinFlow.notePrompt(ask.tracker), minLines: layout == .phone ? 5 : 4,
            maxLength: CheckinNote.maxLength
        ) { ask.answer(.note($0)) }
    }
}

nonisolated enum CheckinNote {
    /// The most a note holds, in UTF-16 units.
    static let maxLength = 3000
}
