// A tracker's details: its emoji and its name, the question a check-in asks,
// a description, its colour (six swatches and Any colour, web D-37), and a
// workout's sport in its settings (D-28; New tracker asks it in step 1)
// (docs/ios/port/12-screens-trackers.md §10.4; the web's `DetailsFields.jsx`).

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
            HStack(alignment: .top, spacing: Space.s3) {
                EmojiButton(form: form)
                ConceptField(
                    label: "Name", text: form.binding(\.name), prompt: SettingsWords.nameExample(form.draft),
                    maxLength: Self.maxLength, focus: focus)
            }
            .environment(\.controlsShareALine, true)
            // What it reads from Apple Health may stay here; its name doesn't.
            if TrackerForm.healthPreset(form.draft)?.isSensitive == true, !form.isInSpace {
                FormNote(HealthWords.sensitiveNameNote(store.healthDeviceWord))
            }
        }
    }
}

/// The tracker's emoji, beside its name (web D-37): a button the size of a
/// field that opens Pick an emoji. New tracker's Next opens it too while there
/// is none (`DraftForm.askedEmoji`).
struct EmojiButton: View {
    let form: DraftForm
    @State private var isPicking = false

    var body: some View {
        let shown = DetailsMark.emoji(form.draft, isSettings: form.isSettings)
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(DetailsMark.label).namesItsControl()
            Button { isPicking = true } label: {
                Group {
                    if shown.isEmpty {
                        ConceptIconView(.plus, size: 20, scales: false)
                    } else {
                        EmojiView(shown, size: 26, scales: false)
                    }
                }
                .frame(width: Size.fieldH, height: Size.fieldH)
            }
            .buttonStyle(EmojiButtonStyle(hasEmoji: !shown.isEmpty))
            .trackerLabel(TrackerLabels.colorIdOf(form.draft.color))
            .accessibilityLabel(Text(verbatim: DetailsMark.buttonName(shown)))
        }
        .fixedSize()
        .onChange(of: form.askedEmoji) { _, asked in if asked > 0 { isPicking = true } }
        .sheet(isPresented: $isPicking) {
            EmojiSheet(value: shown, name: form.draft.name) { emoji in form.edit { $0.with(\.icon, emoji) } }
        }
    }
}

/// A field's box with an emoji on the tracker's tint, or a plus on the
/// surface inside a field's line.
private struct EmojiButtonStyle: ButtonStyle {
    let hasEmoji: Bool

    func makeBody(configuration: Configuration) -> some View {
        EmojiButtonFace(hasEmoji: hasEmoji, isPressed: configuration.isPressed) { configuration.label }
    }
}

private struct EmojiButtonFace<Mark: View>: View {
    let hasEmoji: Bool
    let isPressed: Bool
    @ViewBuilder let mark: Mark
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.field)
        mark
            .foregroundStyle(Palette.ink)
            .background(hasEmoji ? label.palette.tint : Palette.surface, in: shape)
            .innerRing(hasEmoji ? .clear : Palette.lineField, in: shape)
            .contentShape(shape)
            .pressState(isPressed, in: shape)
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

/// Six swatches and Any colour, which opens Pick a colour: grey and every
/// other colour are in its sheet. A colour of the owner's own is said by its
/// hex, beside the label.
struct ColourField: View {
    let form: DraftForm
    @State private var isPicking = false
    @Environment(\.layoutMode) private var layout
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let color = TrackerLabels.colorIdOf(form.draft.color)
        let isOther = !ColourPickerWords.six.contains(color)
        FormGroup(label: "Colour", note: ColourPickerWords.fieldNote(color)) {
            Swatches(
                selection: isOther ? nil : color,
                onChange: { color in form.edit { $0.with(\.color, color.rawValue) } },
                options: ColourPickerWords.six,
                surface: layout == .desktop ? .canvas : .page,
                more: SwatchMore(chosen: isOther ? color : nil, label: ColourPickerWords.more(color), onOpen: { isPicking = true }))
        }
        .sheet(isPresented: $isPicking) {
            ColourSheet(
                value: form.draft.color, emoji: DetailsMark.sampleEmoji(form.draft, isSettings: form.isSettings),
                name: form.draft.name, theme: colorScheme == .dark ? .dark : .light
            ) { color in form.edit { $0.with(\.color, color) } }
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
