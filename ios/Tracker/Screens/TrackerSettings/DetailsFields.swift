// A tracker's details: its name, the question a check-in asks, a description,
// its colour and its emoji, and a workout's sport in its settings (D-28; New
// tracker asks it in step 1) (docs/ios/port/12-screens-trackers.md §10.4; the
// web's `DetailsFields.jsx`).

import SwiftUI
import TrackerKit

struct NameField: View {
    /// The most it takes, in UTF-16 units.
    static let maxLength = 100

    let form: DraftForm
    var focus: FocusState<Bool>.Binding?
    @Environment(TrackerStore.self) private var store

    var body: some View {
        FormTight {
            ConceptField(
                label: "Name", text: form.binding(\.name), prompt: SettingsWords.nameExample(form.draft),
                maxLength: Self.maxLength, focus: focus)
            // What it reads from Apple Health may stay here; its name doesn't.
            if TrackerForm.healthPreset(form.draft)?.isSensitive == true, !form.isInSpace {
                FormNote(HealthWords.sensitiveNameNote(store.healthDeviceWord))
            }
        }
    }
}

/// A workout's sport: it changes the words, the figure a row reads and what a
/// cadence counts, never a stored figure.
struct SportField: View {
    let form: DraftForm

    var body: some View {
        if form.healthLocks.sport {
            FormTight {
                ReadRow(title: "Sport", value: word)
                LockLine(HealthWords.filledInLock)
            }
        } else {
            SelectMenu(
                label: "Sport", lead: "Sport", look: .outline, options: SettingsWords.sportOptions(form.draft.config.sport),
                selection: Binding { stored } set: { sport in form.edit { TrackerForm.setSport($0, sport, locks: form.locks) } })
        }
    }

    private var stored: String { (form.draft.config.sport ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private var word: String {
        SettingsWords.sportOptions(form.draft.config.sport).first { $0.value == stored }?.label ?? stored
    }
}

/// The question a check-in asks; none for one that logs itself, which is never
/// asked about.
struct PromptField: View {
    static let maxLength = 120

    let form: DraftForm
    @Environment(TrackerStore.self) private var store

    var body: some View {
        if let example = SettingsWords.questionExample(form.draft, viewer: store.unitsViewer) {
            ConceptField(
                label: "What the check-in asks", text: form.binding(\.prompt), prompt: example, maxLength: Self.maxLength)
        }
    }
}

struct DescriptionField: View {
    static let maxLength = 1000

    let form: DraftForm

    var body: some View {
        ConceptTextArea(
            label: "Description", note: "optional", text: form.binding(\.description), minLines: 2, maxLength: Self.maxLength)
    }
}

struct ColourField: View {
    let form: DraftForm
    @Environment(\.layoutMode) private var layout

    var body: some View {
        FormGroup(label: "Colour") {
            Swatches(
                selection: TrackerLabel(rawValue: form.draft.color) ?? .grey,
                onChange: { color in form.edit { $0.with(\.color, color.rawValue) } },
                surface: layout == .desktop ? .canvas : .page)
        }
    }
}

/// An emoji for the tracker, from words in its name; none by default.
struct EmojiField: View {
    let form: DraftForm

    var body: some View {
        let icon = form.draft.icon, found = EmojiSearch.suggest(form.draft.name, limit: 7)
        let list = icon.isEmpty || found.contains(icon) ? found : [icon] + found.prefix(6)
        if !list.isEmpty {
            FormGroup(label: "Emoji", note: "optional") {
                PickGroup(
                    label: FieldLabel.name("Emoji", note: "optional"),
                    options: [PickOption(value: "", title: "None")] + list.map { PickOption(value: $0, title: $0) },
                    selection: icon, onChange: { icon in form.edit { $0.with(\.icon, icon) } }, columns: 4)
            }
            .trackerLabel(TrackerLabel(rawValue: form.draft.color) ?? .grey)
        }
    }
}

extension TrackerDraft {
    /// The draft with one value changed.
    func with<Value>(_ path: WritableKeyPath<TrackerDraft, Value>, _ value: Value) -> TrackerDraft {
        var draft = self
        draft[keyPath: path] = value
        return draft
    }
}
