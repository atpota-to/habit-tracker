// The gallery's "Tiles, ledger and rows" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/21-Tiles.jsx`: the boards of D5 and DD3,
// DD1's week and D4's list, with Alex's week. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryTiles: View {
    var body: some View {
        GalleryGroup(
            "Tile on a Board, phone",
            note: "D5. Two columns; wide tiles take both. The water tile’s plus is its one action. On a phone tiles take D5’s 26-point radius and 150-point height.",
            on: .page
        ) {
            GalleryPhoneBoard()
        }
        GalleryGroup(
            "Tile actions: held and busy",
            note: "D15, and someone else’s tracker: its emoji on a chip with the dots level with it, the name at a section’s size, whose it is at the foot; with no emoji the dots end the name’s line. A worded action wraps rather than overflow. Held: the words dim, and a press still reaches the screen, so it can say why. Busy: a spinner, and a press does nothing.",
            on: .page
        ) {
            GalleryTileActions()
        }
        GalleryGroup(
            "Tile on a Board, desktop",
            note: "DD3. Tiles open the inspector; the one it shows has an ink ring. The inspector shows Run, with its primary at the foot.",
            on: .canvas, padding: 20
        ) {
            GalleryDeskBoard()
        }
        GalleryGroup(
            "Ledger, in a Card",
            note: "DD1. Each row is one thing to VoiceOver. On a phone the table scrolls sideways inside its card.",
            on: .canvas
        ) {
            GalleryLedger()
        }
        GalleryGroup(
            "TrackerRow, Disclosure, SelectMenu",
            note: "D4. One-tap actions: add, a toggle, a word, a link to the log sheet, a clock. A finished check-in folds into a disclosure.",
            on: .page
        ) {
            GalleryPhoneList()
        }
        GalleryGroup(
            "TrackerRow with its metrics",
            note: "D-26. A tracker’s metrics as read-only lines under its row: the label, the figure and a target, at most three, then how many more. The row reads them; a tap on them opens it.",
            on: .page
        ) {
            GalleryMetricRows()
        }
    }
}

private enum GalleryRange: String, CaseIterable {
    case week, month, year

    static let options = [
        SelectItem(value: Self.week, title: "This week"), SelectItem(value: .month, title: "This month"),
        SelectItem(value: .year, title: "This year"),
    ]
}

private enum GalleryGrouping: String, CaseIterable {
    case checkin, colour, flat
}

// MARK: - Boards

private struct GalleryPhoneBoard: View {
    @State private var water = 5.0
    @State private var range = GalleryRange.week

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SelectMenu(label: "Show", look: .bare, options: GalleryRange.options, selection: $range)
                .padding(.leading, -6)
            Board(label: "Board, this week") {
                Tile(
                    color: .brick, title: "Run", value: "14.1", unit: "/ 20 km", valueSize: .xl, note: "5.9 to go tonight",
                    target: .perform {}, linkLabel: "Run, 14.1 of 20 km this week, 5.9 to go. Open Run", span: 2, layout: .row
                ) {
                    MiniBars(
                        values: GalleryWeek.run, labels: GalleryWeek.letters, pending: .amount(5.9), height: 72,
                        label: "Thursday 8.0 km, Saturday 6.1 km, 5.9 km to go tonight")
                }
                Tile(
                    color: .slate, title: "Water",
                    action: TileAction(label: "Add a glass of water", icon: .plus) { water = min(8, water + 1) }
                ) {
                    Ring(value: water, max: 8, size: Size.ringPhoneTile, unit: "glasses")
                }
                Tile(color: .moss, title: "Meditate", value: "13", unit: "days", valueSize: .lg) {
                    DayBoxes(days: [.missed] + Array(repeating: .done, count: 13), size: .sm, label: "13 days running")
                }
                Tile(color: .plum, title: "Mood", meta: "Average 3.3 · not rated today", size: .auto, span: 2) {
                    MiniLine(
                        values: GalleryWeek.mood, labels: GalleryWeek.letters, pending: true, baseline: 3.3, height: 56,
                        label: "Mood this week: 3, 4, 2, 3, 4, 4. Not rated today.")
                }
                Tile(
                    color: .mustard, title: "Reading", value: "4h 10m", valueSize: .sm, caption: "Fiction 58%, then non-fiction"
                ) {
                    HBar(
                        segments: [
                            .init(title: "Fiction", value: 145), .init(title: "Non-fiction", value: 68),
                            .init(title: "Articles", value: 37),
                        ],
                        label: "Reading, 4 hours 10 minutes this week: fiction 2 hours 25, non-fiction 1 hour 8, articles 37 minutes")
                }
                Tile(color: .kraft, title: "Kitchen reno", value: "5 of 9", valueSize: .sm, caption: "Next: splashback") {
                    DayBoxes(
                        days: Array(repeating: .done, count: 5) + Array(repeating: .todo, count: 4), columns: 9, size: .sm)
                }
            }
        }
        .environment(\.layoutMode, .phone)
    }
}

private struct GalleryTileActions: View {
    @State private var done = false
    @State private var pressed = 0

    var body: some View {
        Board(label: "Tile actions") {
            Tile(
                color: .brick, emoji: "🏃", title: "Run", titleSize: .lg, more: dots("Run"),
                notes: [TileNote(words: "An amount · 40 km a week", phrases: ["An amount", "40 km a week"])],
                byline: "@jonasberg.bsky.social",
                action: TileAction(label: "Track this too: Run", icon: .plus, text: "Track this too") { pressed += 1 }, size: .auto)
            Tile(
                color: .slate, emoji: "💧", title: "Water", titleSize: .lg, more: dots("Water"), value: "6", unit: "glasses",
                valueSize: .sm, note: "today",
                action: TileAction(
                    label: "Track this too: Water (your trackers couldn’t be loaded)", icon: .plus, text: "Track this too",
                    held: true) { pressed += 1 },
                size: .auto)
            Tile(
                color: .moss, emoji: "🤸", title: "Stretch every morning before work", titleSize: .lg, more: dots("Stretch"),
                notes: [TileNote(words: "Yes or no · every day", phrases: ["Yes or no", "every day"])], byline: "@sam.bsky.social",
                action: TileAction(
                    label: "Track this too: Stretch (your trackers are still loading)", icon: .plus, text: "Track this too",
                    busy: true) { pressed += 1 },
                size: .auto)
            Tile(
                color: .plum, title: "Mood", titleSize: .lg, more: dots("Mood"), note: "A rating", byline: "@mira.bsky.social",
                action: TileAction(label: "Track this too: Mood", icon: .plus, text: "Track this too") { pressed += 1 }, size: .auto)
            Tile(
                color: .moss, title: "Meditate", value: done ? "14" : "13", unit: "days running", valueSize: .sm,
                action: TileAction(label: "Meditate done today", icon: .check, pressed: done) { done.toggle() }, size: .auto)
        }
        .environment(\.layoutMode, .phone)
        GalleryNote("Pressed: \(pressed)")
    }

    private func dots(_ name: String) -> MoreMenu {
        MoreMenu(label: "More: report \(name)", items: [MenuItem(title: "Report this tracker", icon: .flag) {}])
    }
}

private struct GalleryDeskBoard: View {
    @State private var selected: String? = "run"
    @State private var grouping = GalleryGrouping.checkin
    @State private var range = GalleryRange.week
    @Environment(\.layoutMode) private var mode

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s6) {
            ButtonRow(spacing: Space.s2) {
                SelectMenu(
                    label: "Group by", lead: "Group by", look: .outline,
                    options: [
                        .init(value: .checkin, title: "Check-in"), .init(value: .colour, title: "Colour"),
                        .init(value: .flat, title: "Nothing"),
                    ], selection: $grouping)
                SelectMenu(label: "Show", lead: "Show", look: .outline, options: GalleryRange.options, selection: $range)
            }
            SectionBlock(title: "Evening check-in", headingLevel: 3, meta: "20:30 · 6 to go") {
                Board(label: "Evening check-in") { evening }
            }
            SectionBlock(title: "Morning check-in", headingLevel: 3, meta: "Done at 07:12") {
                Board(label: "Morning check-in") { morning }
            }
            if selected == "run" { inspector }
        }
    }

    private func pick(_ id: String) -> ActionTarget { .perform { selected = id } }

    @ViewBuilder private var evening: some View {
        Tile(
            color: .brick, title: "Run", value: "14.1", unit: "of 20 km", target: pick("run"),
            linkLabel: "Run, 14.1 of 20 km this week. Open in the panel", selected: selected == "run", size: .lg
        ) {
            MiniBars(
                values: GalleryWeek.run, pending: .amount(5.9), height: 52,
                label: "Thursday 8.0 km, Saturday 6.1 km, 5.9 km to go tonight")
        }
        Tile(
            color: .slate, title: "Water", action: TileAction(label: "Add a glass of water", icon: .plus) {},
            target: pick("water"), linkLabel: "Water, 5 of 8 glasses today. Open in the panel", selected: selected == "water",
            size: .lg
        ) {
            Ring(value: 5, max: 8, unit: "glasses")
        }
        Tile(
            color: .moss, title: "Stretch", value: "5", unit: "days running", target: pick("stretch"),
            selected: selected == "stretch", size: .lg
        ) {
            DayBoxes(
                days: [.missed, .done, .done, .done, .done, .done, .pending], label: "Done Tuesday to Saturday. Not yet today.")
        }
        Tile(
            color: .plum, title: "Mood", offProfile: true, meta: "Average 3.3", target: pick("mood"),
            selected: selected == "mood", size: .lg
        ) {
            MiniLine(values: GalleryWeek.mood, pending: true, height: 70, label: "3, 4, 2, 3, 4, 4. Not yet today.")
        }
        Tile(
            color: .kraft, title: "Strength", meta: "2 of 3 this week", target: pick("strength"),
            selected: selected == "strength", size: .lg
        ) {
            TileSession(when: "Thursday", rows: ["Squat 5×5 · 80 kg", "Bench 5×5 · 55 kg"])
        }
        Tile(color: .mustard, title: "Garden log", target: pick("garden"), selected: selected == "garden", size: .lg) {
            TileQuote(text: "Garlic in, bed three. Mulched with the last of the straw.", when: "Thursday")
        }
    }

    @ViewBuilder private var morning: some View {
        Tile(
            color: .moss, title: "Meditate", value: "13", unit: "days running", target: pick("meditate"),
            selected: selected == "meditate"
        ) {
            DayBoxes(days: Array(repeating: .done, count: 7), label: "Done every day this week")
        }
        Tile(
            color: .grey, title: "Weight", meta: "−0.6 kg this month", value: "71.4", unit: "kg", target: pick("weight"),
            selected: selected == "weight"
        ) {
            TrendLine(values: GalleryWeek.weightMonth, label: "Weight this month, from 72.0 to 71.4 kg")
        }
    }

    private var inspector: some View {
        InspectorPanel(title: "Run", headingLevel: 3) {
            RowIcon(emoji: "🏃", size: .s32)
        } actions: {
            Button("Edit") {}.buttonStyle(.concept(.secondary, size: .sm))
        } onClose: {
            selected = nil
        } foot: {
            Pick("5 km") {}
            Button("Log a run") {}.buttonStyle(.concept(.label, size: .md, full: true))
        } content: {
            VStack(alignment: .leading, spacing: Space.s2) {
                FigureLabel("This week")
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { figure }
                    VStack(alignment: .leading, spacing: 0) { figure }
                }
                ProgressBar(value: 14.1, max: 20)
                Text(verbatim: "5.9 km to go this week.").type(.secondary, weight: .semibold).foregroundStyle(Palette.ink2)
                FigureLabel("October · 47.6 km").padding(.top, Space.s3)
                MonthGrid(
                    days: 31, startWeekday: 3, done: [2, 4, 7, 9, 11, 15, 17], today: 18, weekdays: GalleryWeek.letters,
                    size: .sm, label: "October so far: runs on the 2nd, 4th, 7th, 9th, 11th, 15th and 17th")
            }
            .padding(.top, Space.s5)
        }
        .frame(height: 560)
        .trackerLabel(.brick)
    }

    @ViewBuilder private var figure: some View {
        Text(verbatim: "14.1").type(.tileXL)
        Text(verbatim: "of 20 km").type(.row, weight: .bold).foregroundStyle(Palette.dim)
    }

    private struct FigureLabel: View {
        let words: String
        init(_ words: String) { self.words = words }
        var body: some View { Text(verbatim: words).type(.secondary, weight: .bold).foregroundStyle(Palette.dim) }
    }
}

// MARK: - The week

private struct GalleryLedger: View {
    @State private var opened = 0

    var body: some View {
        ConceptCard(title: "This week", headingLevel: 3, action: .init(label: "All trackers", target: .perform {}), pad: .lg) {
            Ledger(
                caption: "Every tracker, Monday to today, grouped by check-in",
                days: GalleryWeek.days.map { .init(short: $0.short, long: $0.long, isToday: $0.today) },
                groups: Self.groups { opened += 1 },
                footnote: "Mood is off your profile. The rest is public. Dashed days are still to come tonight.",
                scrollLabel: "This week, scrolls sideways")
        }
        GalleryNote("Run is a link. Presses so far: \(opened)")
    }

    private static func groups(open: @escaping () -> Void) -> [Ledger.Group] {[
        .init(id: "evening", title: "Evening check-in", rows: [
            .init(
                id: "water", name: "Water", color: .slate,
                cells: ["8", "7", "8", "6", "8", "8"].map { .value($0) } + [.partial("5")], summary: "4 days at 8"),
            .init(
                id: "stretch", name: "Stretch", color: .moss,
                cells: [.nothing()] + Array(repeating: .done(), count: 5) + [.pending()], summary: "5-day streak"),
            .init(
                id: "mood", name: "Mood", color: .plum, offProfile: true,
                cells: ["3", "4", "2", "3", "4", "4"].map { .value($0) } + [.pending()], summary: "Average 3.3"),
            .init(
                id: "run", name: "Run", color: .brick, target: .perform(open),
                cells: [.nothing(), .nothing(), .nothing(), .value("8.0"), .nothing(), .value("6.1"), .pending()],
                summary: "14.1 of 20 km"),
            .init(
                id: "strength", name: "Strength", color: .kraft,
                cells: [.done(), .nothing(), .nothing(), .done(), .nothing(), .nothing(), .pending()], summary: "2 of 3"),
            .init(
                id: "garden", name: "Garden log", color: .mustard,
                cells: [.nothing(), .note(), .nothing(), .note(), .nothing(), .nothing(), .pending()], summary: "2 notes"),
        ]),
        .init(id: "morning", title: "Morning check-in", rows: [
            .init(
                id: "meditate", name: "Meditate", color: .moss, cells: Array(repeating: .done(), count: 7),
                summary: "13-day streak"),
            .init(
                id: "weight", name: "Weight", color: .grey,
                cells: ["71.8", "71.9", "71.7", "71.6", "71.6", "71.5", "71.4"].map { .value($0) }, summary: "−0.4 kg"),
        ]),
        .init(id: "none", title: "Not in a check-in", rows: [
            .init(
                id: "reading", name: "Reading", color: .mustard,
                cells: [.value("40m"), .nothing(), .value("55m"), .value("30m"), .nothing(), .value("1h 20m"), .value("1h 06m")],
                summary: "4h 31m")
        ]),
    ]}
}

// MARK: - Rows

private struct GalleryPhoneList: View {
    @State private var stretch = false
    @State private var water = 5
    @State private var clock = false
    @State private var grouping = GalleryGrouping.checkin
    @State private var isMorningOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ButtonRow(spacing: Space.s2) {
                GalleryNote("10 trackers").frame(minHeight: Size.target)
                SelectMenu(
                    label: "Group trackers", look: .bare, size: .sm,
                    options: [
                        .init(value: .checkin, title: "Grouped by check-in"), .init(value: .colour, title: "Grouped by colour"),
                        .init(value: .flat, title: "Not grouped"),
                    ], selection: $grouping)
            }
            .padding(.leading, 6)
            ConceptDisclosure(
                title: "Morning check-in", meta: "Done 07:12 · 2", icon: .check, headingLevel: 3, isExpanded: $isMorningOpen
            ) {
                ConceptList {
                    TrackerRow(
                        color: .moss, emoji: "🧘", name: "Meditate", subtitle: "13-day streak",
                        action: .init(
                            label: "Meditate done today", icon: .check, kind: .toggle, pressed: true, target: .perform {}))
                    TrackerRow(
                        color: .grey, emoji: "⚖️", name: "Weight", subtitle: "71.4 kg · 07:05",
                        action: .init(label: "Log Weight", text: "Log", target: .perform {}))
                }
            }
            SectionBlock(title: "Evening check-in", headingLevel: 3, meta: "20:30 · 6 to go") {
                ConceptList { evening }
            }
            SectionBlock(title: "Not in a check-in", headingLevel: 3) {
                ConceptList { rest }
            }
        }
    }

    @ViewBuilder private var evening: some View {
        TrackerRow(
            color: .slate, emoji: "💧", name: "Water", subtitle: "\(water) of 8 glasses",
            action: .init(label: "Add a glass of water", icon: .plus, target: .perform { water += 1 }))
        TrackerRow(
            color: .moss, emoji: "🤸", name: "Stretch", subtitle: stretch ? "6-day streak" : "5-day streak",
            action: .init(
                label: "Stretch done today", icon: .check, kind: .toggle, pressed: stretch,
                target: .perform { stretch.toggle() }))
        TrackerRow(
            color: .plum, emoji: "🙂", name: "Mood", subtitle: "Not rated yet · off your profile",
            action: .init(label: "Rate Mood", text: "Rate", target: .perform {}))
        TrackerRow(
            color: .brick, emoji: "🏃", name: "Run", subtitle: "14.1 of 20 km this week", target: .perform {},
            action: .init(label: "Log a run", text: "Log", target: .perform {}))
        TrackerRow(
            color: .kraft, emoji: "🏋️", name: "Strength", subtitle: "2 of 3 sessions this week",
            action: .init(label: "Log Strength", text: "Log", target: .perform {}))
        TrackerRow(
            color: .mustard, emoji: "🌱", name: "Garden log", subtitle: "Last note Thursday",
            action: .init(label: "Add a note to Garden log", text: "Note", target: .perform {}))
    }

    @ViewBuilder private var rest: some View {
        TrackerRow(
            color: .mustard, emoji: "📚", name: "Reading", subtitle: clock ? "Running · 0:42" : "1h 06m today",
            action: .init(
                label: clock ? "Stop the Reading clock" : "Start the Reading clock", text: clock ? "Stop" : "Start",
                icon: clock ? .stop : .play, kind: clock ? .solid : .tint, wide: true, target: .perform { clock.toggle() }))
        TrackerRow(
            color: .moss, emoji: "🤸", name: "Stretch, done", subtitle: "Done · 07:12",
            action: .init(label: "Stretch done today", icon: .check, kind: .toggle, pressed: true, target: .perform {}))
        TrackerRow(color: .grey, emoji: "⚖️", name: "Weight", subtitle: "71.4 kg · 07:05")
    }
}

private struct GalleryMetricRows: View {
    @State private var opened = 0
    @State private var logged = 0

    var body: some View {
        ConceptList {
            TrackerRow(
                color: .brick, emoji: "🏃", name: "Run", subtitle: "14.1 of 20 km this week", target: .perform { opened += 1 },
                action: .init(label: "Log Run", text: "Log", target: .perform { logged += 1 }),
                details: .init(lines: [
                    .init(id: "month", label: "This month", text: "47.6 km"),
                    .init(id: "longest", label: "Longest day", text: "12.1 km", target: "at least 10 km"),
                ]))
            TrackerRow(
                color: .slate, emoji: "📋", name: "Ride", subtitle: "2 sessions this week", target: .perform {},
                action: .init(label: "Log Ride", text: "Log", target: .perform {}),
                details: .init(
                    lines: [
                        .init(id: "week", label: "This week’s distance", text: "41.3 km", target: "at least 60 km"),
                        .init(id: "longest", label: "Longest ride", text: "52.4 km"),
                        .init(id: "speed", label: "Speed", text: "24.6 km/h", target: "at least 25 km/h"),
                    ], more: "and 2 more"))
            TrackerRow(
                color: .grey, emoji: "⚖️", name: "Weight", subtitle: "71.4 kg today",
                action: .init(label: "Log Weight", text: "Log", target: .perform {}))
        }
        GalleryNote("Run opened \(opened) times, logged \(logged)")
    }
}

#Preview("Tiles, ledger and rows") {
    DesignGallery(GalleryPlace(section: .tiles))
}
#endif
