// The gallery's "Fields" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/12-Fields.jsx`: examples of the primitives in
// `DesignSystem/Fields/`. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryFields: View {
    @Environment(\.locale) private var locale
    @State private var weight = "71.4"
    @State private var goal = "twenty"
    @State private var glasses = "8"
    @State private var empty = ""
    @State private var note = ""
    @State private var bio = "Runner, slow gardener, reads on the bus."
    @State private var garden = "Garlic in, bed three. Mulched with the last of the straw."
    @State private var ideas = ""
    @State private var people = "mira"
    @State private var other = ""
    @State private var trackers = ""
    @State private var handles = ""

    var body: some View {
        GalleryGroup("The details", note: "The label above, 52 high, an outline at 3:1.", on: .page) {
            GalleryDetails(active: false)
        }

        GalleryGroup("On the desktop canvas", note: "The field being asked about is ringed in ink.", on: .canvas) {
            GalleryDetails(active: true)
        }

        GalleryGroup("Numbers, hints and errors", note: "A unit inside the field; an error is ink with an icon, never red.", on: .page) {
            VStack(spacing: Space.s4) {
                ConceptField(
                    label: "Weight", text: $weight, hint: "Your last was 71.6 kg on Friday.", unit: "kg", kind: .number)
                ConceptField(
                    label: "Goal", text: $goal,
                    error: StepValue.typed(goal, locale: locale, places: 1) == nil ? "Use a number, like 20." : nil, unit: "km", kind: .number)
                ConceptField(label: "Glasses a day", text: $glasses, unit: "glasses", kind: .number)
            }
        }

        GalleryGroup("Locked, disabled, empty", note: "A setting that can’t change says why.", on: .page) {
            VStack(spacing: Space.s4) {
                ConceptField(
                    label: "Unit", note: "fixed once you log", text: .constant("km"),
                    hint: "Runs are already logged in km.", readOnly: true)
                ConceptField(label: "Handle", text: .constant("@alexrivera.bsky.social"), disabled: true)
                ConceptField(label: "Name", text: $empty, prompt: "Run, Water, Guitar")
            }
        }

        GalleryGroup("Text areas", note: "A note, a bio with a count, a journal entry.", on: .page) {
            VStack(spacing: Space.s4) {
                ConceptTextArea(
                    label: "Note", text: $note, prompt: "How did it go?",
                    hint: "Run is public, so this entry and its note will be too.", minLines: 2)
                ConceptTextArea(label: "Bio", text: $bio, maxLength: 60, showCount: true)
                ConceptTextArea(label: "Garden log", text: $garden, active: true)
                ConceptTextArea(label: "Review", text: .constant("Read only, as a book’s review from another app is."), readOnly: true)
            }
        }

        GalleryGroup("Search", note: "52 high on a phone, with Clear once there is text.", on: .page) {
            VStack(spacing: Space.s4) {
                ConceptSearchField(
                    label: "Search tracker ideas", text: $ideas, prompt: "Or search ideas: water, sleep, guitar")
                ConceptSearchField(
                    label: "Find people", text: $people, prompt: "Find people by name or handle", onClear: {})
                ConceptField(
                    label: "Something else to track", hideLabel: true, text: $other,
                    prompt: "Something else? Type it", leading: .plus)
            }
        }

        GalleryGroup("Search in a desktop header", note: "44 high with its key, which hides while it is in use.", on: .canvas) {
            VStack(spacing: Space.s4) {
                ConceptSearchField(
                    label: "Search trackers", text: $trackers, prompt: "Search trackers", size: .sm, kbd: "/", onClear: {})
                ConceptSearchField(
                    label: "Find people by name", text: $handles, prompt: "Find people by name or handle", size: .sm)
            }
            .environment(\.layoutMode, .desktop)
            .environment(\.keyboardHintsVisible, true)
        }
    }
}

private struct GalleryDetails: View {
    let active: Bool
    @State private var name = "Run"
    @State private var asks = "How far did you run?"
    @State private var unit = "km"
    @State private var step = "0.1"
    /// Return goes from the name to the question.
    @FocusState private var focus: FocusedField?

    private enum FocusedField { case name, asks }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            ConceptField(label: "Name", text: $name, maxLength: 5)
                .focused($focus, equals: .name)
                .submitLabel(.next)
                .onSubmit { focus = .asks }
            ConceptField(label: "What the check-in asks", text: $asks, active: active)
                .focused($focus, equals: .asks)
            ConceptField(label: "Unit", text: $unit)
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel("How precise", note: "fixed once you log")
                Segmented(
                    kind: .radio,
                    items: [
                        SegmentItem(value: "1", title: "5"), SegmentItem(value: "0.1", title: "5.2"),
                        SegmentItem(value: "0.01", title: "5.25"),
                    ],
                    selection: step, onChange: { step = $0 }, label: "How precise, fixed once you log")
            }
        }
    }
}
#endif
