// The cards of the gallery's "Check-in" page (docs/ios/port/
// 10-design-system.md §11), after the web's
// `src/ui/gallery/sections/22-Checkin.jsx`: one card of each input as an iPhone
// draws it, and the whole check-in as an iPad does. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryCheckinCards: View {
    @State private var mood: Int?
    @State private var km = 5.9
    @State private var stretched: YesNoInput.Answer?
    @State private var glasses = 5.0
    @State private var note = "Garlic up in bed three. Watered the beans."
    @State private var startedAt: Date? = .now.addingTimeInterval(-42)
    @State private var category = "fiction"

    var body: some View {
        GalleryGroup("CheckinCard", note: "The card fills the page under the bar; the next one peeks out behind it.") {
            GallerySpecimens(minimum: 340, spacing: Space.s4) {
                moodCard
                runCard
                strengthCard
                stretchCard
                waterCard
                gardenCard
            }
        }
        GalleryGroup("CheckinCard, a running clock", note: "It ticks. What the time is spent on is locked until Stop.") {
            GallerySpecimens(minimum: 340, spacing: Space.s4) { readingCard }
        }
    }

    private var moodCard: some View {
        GalleryCheckinPage("Rating, with the week for context", current: 3, color: .plum) {
            CheckinCard(
                color: .plum, icon: .mood, name: "Mood", offProfile: true, question: "How was today, overall?",
                position: "Question 3 of 6", hint: "Tap an answer to log it and move on.", headingLevel: 3, onBack: {}, onNote: {},
                onLater: {}, peekColor: .brick, layout: .phone
            ) {
                MiniLine(
                    values: GalleryWeek.mood, labels: ["M", "T", "W", "T", "F", "S", "Today"], pending: true, tone: .solid,
                    label: "Your last six days: 3, 4, 2, 3, 4, 4. Yesterday was Good.")
            } input: { _ in
                RatingInput(value: mood, label: "How was today, overall?", layout: .phone) { mood = $0 }
            }
        }
    }

    private var runCard: some View {
        GalleryCheckinPage(
            "Amount, after the undo strip", current: 4, color: .brick, undo: "Mood: Good", foot: "Drag the number, or tap it to type"
        ) {
            CheckinCard(
                color: .brick, icon: .run, name: "Run", meta: "This week: 14.1 of 20 km", question: "How far did you run?",
                headingLevel: 3, onBack: {}, no: ("No run today", {}), onLater: {}, peekColor: .kraft, layout: .phone
            ) { _ in
                AmountInput(
                    value: $km, step: 0.1, unit: "km", label: "Distance in km", picks: GalleryInputs.runPicks, onLog: { _ in })
            }
        }
    }

    private var strengthCard: some View {
        GalleryCheckinPage(
            "A workout: the same as last time", current: 5, color: .kraft, undo: "Run: 5.9 km", foot: "Each lift is saved as its own row"
        ) {
            CheckinCard(
                color: .kraft, icon: .strength, name: "Strength", meta: "2 of 3 this week", question: "Did you train today?",
                headingLevel: 3, onBack: {}, no: ("No training today", {}), onLater: {}, peekColor: .mustard, layout: .phone
            ) { _ in
                RepeatForm(
                    title: "Same as Thursday?",
                    rows: [.init(name: "Squat", detail: "5 × 5 · 80 kg"), .init(name: "Bench", detail: "5 × 5 · 55 kg")],
                    onRepeat: {}, onEdit: {}, headingLevel: 4)
            }
        }
    }

    private var stretchCard: some View {
        GalleryCheckinPage("Yes or no", current: 2, color: .moss, undo: "Water: 8 of 8") {
            CheckinCard(
                color: .moss, icon: .stretch, name: "Stretch", meta: "5-day streak", question: "Did you stretch today?",
                hint: "Tap to log it.", headingLevel: 3, onBack: {}, onNote: {}, onLater: {}, peekColor: .plum, layout: .phone
            ) { _ in
                YesNoInput(value: stretched, label: "Did you stretch today?", layout: .phone) { stretched = .yes } onNo: { stretched = .no }
            }
        }
    }

    private var waterCard: some View {
        GalleryCheckinPage("A count, on the first card: Back is off", current: 1, color: .slate) {
            CheckinCard(
                color: .slate, icon: .water, name: "Water", meta: "Goal 8 a day", question: "How many glasses today?",
                headingLevel: 3, onBack: {}, backDisabled: true, onNote: {}, onLater: {}, peekColor: .moss, layout: .phone
            ) { _ in
                CountInput(
                    value: $glasses, range: 0...20, unit: "glasses", target: "of 8", label: "Glasses of water today",
                    picks: [
                        PickOption(value: 6, title: "6"), PickOption(value: 8, title: "8", sub: "reaches 8"),
                        PickOption(value: 10, title: "10"),
                    ]
                ) { _ in }
            }
        }
    }

    private var gardenCard: some View {
        GalleryCheckinPage("A note", current: 6, color: .mustard, undo: "Strength: same as Thursday") {
            CheckinCard(
                color: .mustard, icon: .garden, name: "Garden log", meta: "Last note Thursday",
                question: "Anything in the garden today?", headingLevel: 3, onBack: {}, no: ("Nothing today", {}), onLater: {},
                layout: .phone
            ) { _ in
                NoteInput(
                    text: $note, logLabel: "Log the note", label: "Anything in the garden today?", hideLabel: true,
                    prompt: "What happened in the garden?", minLines: 5
                ) { _ in }
            }
        }
    }

    private var readingCard: some View {
        GalleryCheckinPage("Since 21:02", current: 6, color: .mustard) {
            CheckinCard(
                color: .mustard, icon: .book, name: "Reading", meta: "1h 06m today", question: "Reading now?",
                hint: "Start the clock and keep using the app.", headingLevel: 3, onBack: {}, onLater: {}, layout: .phone
            ) { _ in
                TimelineView(.periodic(from: startedAt ?? .now, by: 1)) { tick in
                    ClockFace(
                        running: startedAt != nil, elapsed: startedAt.map { Int(tick.date.timeIntervalSince($0)) } ?? 3960,
                        line: startedAt == nil ? "1h 06m today" : "Since 21:02",
                        categories: [
                            PickOption(value: "fiction", title: "Fiction"), PickOption(value: "non-fiction", title: "Non-fiction"),
                            PickOption(value: "articles", title: "Articles"),
                        ],
                        category: category, timerLabel: "Reading", onCategory: { category = $0 }, onStart: { startedAt = .now },
                        onStop: { startedAt = nil })
                }
            }
        }
    }
}

/// The check-in's way out, as its bar reads it.
private let galleryLeave = FocusExit("Leave", accessibilityLabel: "Leave the check-in. Answers so far are saved") {}

/// An iPhone's check-in page: how far along, the undo strip, the card.
struct GalleryCheckinPage<Card: View>: View {
    private let caption: String
    private let current: Int
    private let color: TrackerLabel
    private let undo: String?
    private let foot: String?
    private let card: Card
    /// A phone's height, and more as the words grow, where a screen scrolls.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 700

    init(
        _ caption: String, current: Int, color: TrackerLabel, undo: String? = nil, foot: String? = nil, @ViewBuilder card: () -> Card
    ) {
        self.caption = caption
        self.current = current
        self.color = color
        self.undo = undo
        self.foot = foot
        self.card = card()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            GalleryNote(caption)
            VStack(spacing: 10) {
                FocusBar(surface: .checkin, layout: .phone, exit: galleryLeave, step: "\(current) of 6") {
                    SegmentedProgress(total: 6, current: current, color: color, layout: .phone)
                }
                // As `App/FocusScreen.swift` holds it.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                VStack(spacing: 10) {
                    if let undo { UndoStrip(text: undo, onUndo: {}, onNote: {}, layout: .phone) }
                    card
                    if let foot {
                        Text(verbatim: foot).type(.caption, weight: .semibold).foregroundStyle(Palette.checkinDim)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding([.horizontal, .bottom], Space.s3)
            }
            .frame(minHeight: height)
            .background(Palette.checkinPage, in: .rounded(Radius.card))
        }
    }
}

/// The check-in as an iPad draws it: the queue, the card, and what is known.
struct GalleryDeskCheckin: View {
    @State private var mood: Int?

    var body: some View {
        GalleryGroup("CheckinCard on iPad", note: "Wider type, the keys’ hints with a keyboard, the undo strip as a pill.") {
            VStack(spacing: Space.s6) {
                FocusBar(surface: .checkin, layout: .desktop, exit: galleryLeave, step: "3 of 6", context: "Evening check-in") {
                    SegmentedProgress(total: 6, current: 3, color: .plum, layout: .desktop)
                }
                // The bar keeps the page's own edges.
                .padding(.horizontal, -Space.s5)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                UndoStrip(text: "Stretch: done", onUndo: {}, layout: .desktop)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: Space.s8) {
                        queue.frame(width: Size.focusColW).padding(.top, Space.s2)
                        card.frame(minWidth: 480, maxWidth: 640)
                        panels.frame(width: Size.focusColW).padding(.top, Space.s2)
                    }
                    VStack(spacing: Space.s6) {
                        card
                        queue
                        panels
                    }
                }
                Text(verbatim: "Keys: 1 to 5 answers, ← goes back, N adds a note, L saves it for later, Esc leaves. You can turn keys off in Settings.")
                    .type(.caption, weight: .semibold, line: 20)
                    .foregroundStyle(Palette.checkinFaint)
                    .multilineTextAlignment(.center)
            }
            .padding(EdgeInsets(top: 0, leading: Space.s5, bottom: Space.s8, trailing: Space.s5))
            .frame(maxWidth: .infinity)
            .background(Palette.checkinPage, in: .rounded(Radius.card))
        }
    }

    private var queue: some View {
        CheckinQueue(
            title: "Tonight", headingLevel: 3,
            items: [
                .init(id: "water", name: "Water", color: .slate, state: .done, reading: "8 of 8", onSelect: {}),
                .init(id: "stretch", name: "Stretch", color: .moss, state: .done, reading: "Done", onSelect: {}),
                .init(id: "mood", name: "Mood", color: .plum, state: .current),
                .init(id: "run", name: "Run", color: .brick),
                .init(id: "strength", name: "Strength", color: .kraft),
                .init(id: "garden", name: "Garden log", color: .mustard),
            ])
    }

    private var card: some View {
        CheckinCard(
            color: .plum, icon: .mood, name: "Mood", offProfile: true, question: "How was today, overall?",
            position: "Question 3 of 6", hint: "Pick one to log it and move on.", headingLevel: 3, onBack: {}, onNote: {}, onLater: {},
            keys: true, layout: .desktop
        ) { _ in
            RatingInput(value: mood, label: "How was today, overall?", layout: .desktop) { mood = $0 }
        }
    }

    private var panels: some View {
        VStack(spacing: Space.s4) {
            CheckinPanel(title: "Mood, this week", headingLevel: 3, note: "Average 3.3. Yesterday: Good.") {
                MiniLine(
                    values: GalleryWeek.mood, labels: ["M", "T", "W", "T", "F", "S", "Today"], pending: true, tone: .dark,
                    label: "Monday 3, Tuesday 4, Wednesday 2, Thursday 3, Friday 4, Saturday 4. Today not yet.")
            }
            CheckinPanel(title: "Your note yesterday", headingLevel: 3, text: "Long day, good dinner with Sam.")
        }
        .trackerLabel(.plum)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: A11yText.aboutLabel("Mood")))
    }
}

#Preview("Cards") {
    ScrollView { VStack(spacing: Space.s7) { GalleryCheckinCards() }.padding() }
}

#Preview("On iPad") {
    ScrollView { GalleryDeskCheckin().padding() }
}
#endif
