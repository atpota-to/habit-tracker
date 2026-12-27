// The inputs of the gallery's "Check-in" page off their cards (docs/ios/port/
// 10-design-system.md §11), after the web's
// `src/ui/gallery/sections/22-Checkin.jsx`: figures too long for their slot, and
// every input on a page. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryInputs: View {
    static let runPicks = [
        PickOption(value: 5.0, title: "5 km"), PickOption(value: 5.9, title: "5.9 km", sub: "reaches 20"),
        PickOption(value: 10.0, title: "10 km"),
    ]

    @State private var km = 5.9
    @State private var mood: Int? = 4
    @State private var stretched: YesNoInput.Answer? = .yes
    @State private var cups = 3.0
    @State private var note = ""
    @State private var startedAt: Date?
    @Environment(\.locale) private var locale

    var body: some View {
        GalleryGroup("The inputs on a page", note: "The same inputs off a card: a log sheet, a tracker’s page.") {
            GallerySpecimens(minimum: 320, spacing: Space.s4) {
                light("AmountInput, its Log in the sheet’s foot", .brick, title: "Log a run") {
                    AmountInput(
                        value: $km, step: 0.1, unit: "km", label: "The run in km", picks: Self.runPicks, showLog: false, surface: .page)
                    GalleryNote("Value: \(StepValue.text(km, step: 0.1, locale: locale)) km")
                }
                light("RatingInput", .plum, title: "Mood today") {
                    RatingInput(value: mood, label: "Mood today", surface: .page, layout: .phone) { mood = $0 }
                }
                light("YesNoInput", .moss, title: "Stretch today") {
                    YesNoInput(value: stretched, label: "Stretch today", surface: .page, layout: .phone) { stretched = .yes } onNo: { stretched = .no }
                }
                light("CountInput", .slate, title: "Coffee") {
                    CountInput(value: $cups, unit: "cups", label: "Cups of coffee today", surface: .page) { _ in }
                }
                light("NoteInput", .mustard) {
                    NoteInput(text: $note, label: "Note", prompt: "How did it go?", minLines: 3, maxLength: 120, surface: .page) { _ in }
                }
                light("ClockFace", .mustard) {
                    TimelineView(.periodic(from: startedAt ?? .now, by: 1)) { tick in
                        ClockFace(
                            running: startedAt != nil, elapsed: startedAt.map { 3972 + Int(tick.date.timeIntervalSince($0)) } ?? 0,
                            line: startedAt == nil ? "Nothing yet today" : "Since 19:24", timerLabel: "Reading", surface: .page,
                            onStart: { startedAt = .now }, onStop: { startedAt = nil })
                    }
                }
            }
        }
    }

    private func light(
        _ caption: String, _ color: TrackerLabel, title: String? = nil, @ViewBuilder input: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            GalleryNote(caption)
            GalleryInputPlate(title: title, input: input).trackerLabel(color)
        }
    }
}

private struct GalleryInputPlate<Input: View>: View {
    let title: String?
    @ViewBuilder let input: Input

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            if let title { Text(verbatim: title).type(.section).accessibilityAddTraits(.isHeader) }
            input
        }
        .padding(Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: .rounded(Radius.card))
        .innerRing(Palette.rule, in: .rounded(Radius.card))
    }
}

/// Figures wider than the slot between the nudges, on a card and on a page.
struct GalleryLongFigures: View {
    var body: some View {
        GalleryGroup(
            "Long figures",
            note: "A figure that would run under a nudge steps down to fit; a short one keeps the full size. A measured distance keeps two places."
        ) {
            GallerySpecimens(minimum: 340, spacing: Space.s4) {
                GalleryLongFigure(start: 157.4, unit: "lb", label: "Weight in lb")
                GalleryLongFigure(start: 10, decimals: 2, unit: "km", label: "Distance in km")
                GalleryLongFigure(start: 100, decimals: 2, unit: "km", label: "Distance in km")
            }
        }
    }
}

private struct GalleryLongFigure: View {
    let decimals: Int?
    let unit: String
    let label: String
    @State private var value: Double

    init(start: Double, decimals: Int? = nil, unit: String, label: String) {
        self.decimals = decimals
        self.unit = unit
        self.label = label
        _value = State(initialValue: start)
    }

    var body: some View {
        VStack(spacing: Space.s2) {
            AmountInput(value: $value, step: 0.1, decimals: decimals, unit: unit, label: label) { _ in }
                .padding(EdgeInsets(top: Space.s4, leading: 22, bottom: Space.s4, trailing: Space.s5))
                .background(TrackerLabel.brick.palette.solid, in: .rounded(Radius.checkinCard))
            AmountInput(
                value: $value, step: 0.1, decimals: decimals, unit: unit, label: "\(label), on a page", showLog: false, surface: .page
            )
            .padding(Space.s4)
            .background(Palette.surface, in: .rounded(Radius.card))
            .innerRing(Palette.rule, in: .rounded(Radius.card))
        }
        .trackerLabel(.brick)
    }
}

#Preview("Inputs") {
    ScrollView { VStack(spacing: Space.s7) { GalleryLongFigures(); GalleryInputs() }.padding() }
}
#endif
