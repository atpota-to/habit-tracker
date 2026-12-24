// The gallery's "Check-in" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/22-Checkin.jsx`: examples of the primitives in
// `DesignSystem/Checkin/`. The cards are in GalleryCheckinCards.swift and the
// inputs in GalleryInputs.swift. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryCheckin: View {
    var body: some View {
        progress
        heroes
        wideHeroes
        GalleryCheckinCards()
        GalleryDeskCheckin()
        GalleryLongFigures()
        GalleryInputs()
        strips
    }

    private var progress: some View {
        GalleryGroup(
            "Progress", note: "One segment per card: done in white, the current one in the label’s bright colour. A light flow uses ink."
        ) {
            VStack(spacing: Space.s3) {
                VStack(spacing: Space.s4) {
                    SegmentedProgress(total: 6, current: 3, color: .plum, layout: .phone, showCount: true)
                    SegmentedProgress(total: 6, current: 4, color: .brick, layout: .phone, showCount: true)
                    SegmentedProgress(
                        total: 6, current: 5, states: [.done, .done, .todo, .done], color: .kraft, layout: .phone, showCount: true)
                    SegmentedProgress(total: 6, current: 3, color: .plum, layout: .desktop, showCount: true)
                    SegmentedProgress(total: 2, current: 1, color: .moss, layout: .desktop, showCount: true)
                }
                .padding(Space.s4)
                .frame(maxWidth: .infinity)
                .background(Palette.checkinPage, in: .rounded(Radius.card))
                SegmentedProgress(
                    total: 4, current: 2, surface: .light, label: "New tracker", valueText: "Step 2 of 4", showCount: true
                )
                .padding(Space.s4)
                .background(Palette.surface, in: .rounded(Radius.card))
                .innerRing(Palette.rule, in: .rounded(Radius.card))
            }
        }
    }

    private var heroes: some View {
        GalleryGroup(
            "CheckinHero",
            note: "The one dark thing on Home, in every state the schedules need. The queue is in the order it will ask."
        ) {
            GallerySpecimens(minimum: 340, spacing: Space.s4) {
                home("Due") {
                    CheckinHero(
                        name: "Evening check-in", remaining: 6, line: "About 2 minutes", streak: "23-day streak",
                        streakTarget: .perform {}, queue: evening, start: .perform {}, layout: .phone, headingLevel: 3)
                }
                home("Next morning: last night’s card, then the morning") {
                    CheckinCatchUp(
                        color: .mustard, text: "Garden log is open until noon, and will be dated Sunday.", answer: .perform {},
                        onLetGo: {}, headingLevel: 3)
                    CheckinHero(
                        name: "Morning check-in", remaining: 2, line: "Under a minute", streak: "24-day streak", queue: morning,
                        start: .perform {}, layout: .phone, headingLevel: 3)
                }
                home("Nothing due: the next time") {
                    CheckinHero(
                        name: "Evening check-in", state: .upcoming, nextTime: "20:30",
                        line: "6 trackers, about 2 minutes. You can start it early.", streak: "23-day streak", queue: evening,
                        start: .perform {}, layout: .phone, headingLevel: 3)
                }
                home("A random moment has passed") {
                    CheckinHero(
                        name: "Mood check-in", state: .waiting, remaining: 1,
                        line: "A moment came at 14:12. One answer, a few seconds.", streak: "9-day streak", queue: mood,
                        start: .perform {}, layout: .phone, headingLevel: 3)
                }
                home("A random or count check-in, part done") {
                    CheckinHero(
                        name: "Mood check-in", state: .partial, done: 2, total: 3,
                        line: "The next moment comes between 15:00 and 20:00, or answer now.", streak: "9-day streak", queue: mood,
                        start: .perform {}, layout: .phone, headingLevel: 3)
                }
                home("Catch-up as the hero") {
                    CheckinHero(
                        name: "Evening check-in", state: .catchup, remaining: 1, line: "Open until noon, and dated Sunday.",
                        streak: "23-day streak", queue: [QueueChip(id: "garden", name: "Garden log", color: .mustard)],
                        start: .perform {}, layout: .phone, headingLevel: 3)
                }
            }
        }
    }

    private var wideHeroes: some View {
        GalleryGroup("CheckinHero, wide", note: "On iPad. With a keyboard it says that Space starts it.", on: .canvas) {
            VStack(spacing: Space.s4) {
                CheckinHero(
                    name: "Evening check-in", remaining: 6, line: "About 2 minutes. It asks at 20:30, or start now.",
                    streak: "23-day streak", streakTarget: .perform {}, queue: evening, start: .perform {}, layout: .desktop,
                    headingLevel: 3)
                CheckinHero(
                    name: "Mood check-in", state: .partial, done: 2, total: 3,
                    line: "The next moment comes between 15:00 and 20:00, or answer now.", streak: "9-day streak", queue: mood,
                    start: .perform {}, layout: .desktop, headingLevel: 3)
                CheckinHero(
                    name: "Mood check-in", state: .waiting, remaining: 1, line: "A moment came at 14:28. Under a minute.",
                    streak: "9-day streak", queue: mood, start: .perform {}, layout: .desktop, headingLevel: 3)
                CheckinHero(
                    name: "Evening check-in", state: .upcoming, nextTime: "20:30",
                    line: "6 trackers, about 2 minutes. You can start it early.", streak: "23-day streak", queue: evening,
                    start: .perform {}, layout: .desktop, headingLevel: 3)
                CheckinHero(
                    name: "Evening check-in", state: .catchup, remaining: 1, line: "Open until noon, and dated Sunday.",
                    streak: "23-day streak", queue: [QueueChip(id: "garden", name: "Garden log", color: .mustard)],
                    start: .perform {}, layout: .desktop, headingLevel: 3)
            }
        }
    }

    private var strips: some View {
        GalleryGroup("UndoStrip", note: "Stays until the next answer. VoiceOver hears its words, never the buttons with them.") {
            VStack(spacing: Space.s3) {
                GalleryStrips()
                UndoStrip(text: "Garden log: saved for later", onUndo: {}, layout: .phone)
                UndoStrip(text: "Stretch: done", onUndo: {}, layout: .desktop)
                UndoStrip(text: "Run: 5.9 km", onUndo: {}, onNote: {}, layout: .desktop)
            }
            .padding(Space.s4)
            .frame(maxWidth: .infinity)
            .background(Palette.checkinPage, in: .rounded(Radius.card))
        }
    }

    private var evening: [QueueChip] { GalleryWeek.evening.map { QueueChip(id: $0.id, name: $0.name, color: $0.label) } }
    private var morning: [QueueChip] { GalleryWeek.morning.map { QueueChip(id: $0.id, name: $0.name, color: $0.label) } }
    private let mood = [QueueChip(id: "mood", name: "Mood", color: .plum)]

    /// A phone's slice of the page a hero sits on.
    private func home(_ caption: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            GalleryNote(caption)
            VStack(spacing: Space.s3) { content() }
                .padding(.vertical, Space.s4)
                .padding(.horizontal, Space.gutter)
                .background(Palette.page, in: .rounded(Radius.card))
                .innerRing(Palette.line, in: .rounded(Radius.card))
        }
    }
}

/// The strip through three answers: Undo brings the next, to see its words
/// come in.
private struct GalleryStrips: View {
    private static let answers = ["Mood: Good", "Run: 5.9 km", "Stretch: done"]
    @State private var index = 0

    var body: some View {
        UndoStrip(text: Self.answers[index], onUndo: { index = (index + 1) % Self.answers.count }, onNote: {}, layout: .phone)
    }
}

#Preview("Check-in") {
    ScrollView { VStack(spacing: Space.s7) { GalleryCheckin() }.padding() }
}
#endif
