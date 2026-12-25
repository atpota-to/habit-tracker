// "Add a note" in a check-in (docs/ios/port/11-screens-home-checkin.md §4.4;
// `src/screens/checkin/NoteSheet.jsx`). On a card not answered yet the note
// waits and rides the answer; on one already logged it is written to that entry.

import SwiftUI
import TrackerKit

struct NoteSheet: View {
    let session: CheckinSessionViewModel
    let item: SequenceItem
    /// The note it opened on.
    @State private var initial: String
    @State private var text: String
    @FocusState private var isWriting: Bool
    @Environment(\.pageColorScheme) private var pageColorScheme
    @Environment(\.verticalSizeClass) private var height

    init(session: CheckinSessionViewModel, item: SequenceItem) {
        self.session = session
        self.item = item
        let note = session.note(for: item)
        _initial = State(initialValue: note)
        _text = State(initialValue: note)
    }

    var body: some View {
        let words = CheckinNoteWords(item)
        SheetScaffold(title: words.title, description: words.description) {
            VStack(alignment: .leading, spacing: Space.s4) {
                NoteInput(
                    text: $text, logLabel: words.save, allowEmpty: !initial.isEmpty, label: "Note", hideLabel: true,
                    prompt: "How did it go?", minLines: 4, maxLength: CheckinNote.maxLength, surface: .page, focus: $isWriting
                ) { session.saveNote($0, for: item) }
                    // It opens with the keyboard up, which on a phone on its
                    // side leaves the field and its button this much.
                    .environment(\.cardRoom, height == .compact ? .typing : .whole)
                PrivacyNote(kind: words.isPublic ? .public : .offProfile) { Text(verbatim: words.privacy) }
            }
        }
        .trackerLabel(TrackerLabels.colorIdOf(item.tracker))
        // The cards are dark in both themes; a sheet over them is the app's.
        .preferredColorScheme(pageColorScheme)
        .environment(\.colorScheme, pageColorScheme)
        .onAppear { isWriting = true }
    }
}
