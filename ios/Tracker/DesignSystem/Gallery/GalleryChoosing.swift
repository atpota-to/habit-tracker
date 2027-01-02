// The gallery's "Choosing" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/11-Choosing.jsx`: examples of the primitives in
// `DesignSystem/Choosing/`. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryChoosing: View {
    var body: some View {
        GallerySwitching()
        GalleryWantAGoal()
        GalleryWhoCanSeeIt()
        GalleryCountIt()
        GalleryKinds()
        GalleryCheckboxes()
        GalleryColours()
        GalleryIdeas()
        GallerySelects()
        GalleryChipRadios()
        GallerySteppers()
        GalleryStars()
    }
}

private struct GallerySwitching: View {
    @State private var view = "list"
    @State private var profile = "trackers"
    @State private var feed = "following"
    @State private var unit = "km"
    @State private var precision = "0.1"

    var body: some View {
        GalleryGroup("Switching views", on: .page) {
            VStack(spacing: Space.s4) {
                Segmented(
                    kind: .nav, items: [.init(value: "list", title: "List"), .init(value: "board", title: "Board")],
                    selection: view, onChange: { view = $0 }, label: "View")
                Segmented(
                    kind: .nav,
                    items: [
                        .init(value: "trackers", title: "Trackers"), .init(value: "checkins", title: "Check-ins"),
                        .init(value: "badges", title: "Badges"),
                    ],
                    selection: profile, onChange: { profile = $0 }, label: "Profile view")
            }
        }
        GalleryGroup("Filtering", on: .canvas) {
            VStack(alignment: .leading, spacing: Space.s4) {
                filter(stretch: true)
                GalleryNote("An iPad’s headers size to their words:")
                filter(stretch: false)
            }
        }
        GalleryGroup("A form value", on: .page) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ConceptField(label: "Unit", text: $unit)
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel("How precise", note: "fixed once you log").accessibilityHidden(true)
                    Segmented(
                        kind: .radio,
                        items: [
                            .init(value: "1", title: "5"), .init(value: "0.1", title: "5.2"),
                            .init(value: "0.01", title: "5.25"),
                        ],
                        selection: precision, onChange: { precision = $0 }, label: "How precise")
                }
            }
        }
    }

    private func filter(stretch: Bool) -> some View {
        Segmented(
            kind: .filter,
            items: [
                .init(value: "following", title: "Following"), .init(value: "all", title: "All"),
                .init(value: "discover", title: "Discover"),
            ],
            selection: feed, onChange: { feed = $0 }, label: "Show check-ins from", stretch: stretch)
    }
}

private struct GalleryWantAGoal: View {
    @State private var goal = "reach"
    @State private var km = 20.0
    @State private var period = "week"
    @State private var counting = "total"

    var body: some View {
        GalleryGroup("Want a goal?", note: "The chosen card opens its own settings.", on: .page) {
            ChoiceGroup(legend: "Goal", hideLegend: true, selection: $goal) {
                card("none", "No goal", "Just keep a record")
                card("streak", "Do it often", "A streak: every day, or 3 times a week")
                ChoiceCard(
                    value: "reach", title: "Reach an amount", description: "20 km a week, in total", align: .center
                ) {
                    VStack(spacing: Space.s3) {
                        ConceptStepper(value: $km, range: 1...500, unit: "km", label: "Goal in km")
                        Segmented(
                            kind: .radio,
                            items: [
                                .init(value: "day", title: "a day"), .init(value: "week", title: "a week"),
                                .init(value: "month", title: "a month"),
                            ],
                            selection: period, onChange: { period = $0 }, label: "Every", surface: .sunken)
                        Segmented(
                            kind: .radio,
                            items: [
                                .init(value: "total", title: "in total"), .init(value: "mean", title: "on average"),
                                .init(value: "latest", title: "latest one"),
                            ],
                            selection: counting, onChange: { counting = $0 }, label: "Counting", surface: .sunken)
                    }
                }
                card("range", "Stay in a range", "Like 7 to 9 hours of sleep")
                card("limit", "Stay under a limit", "Like fewer than 2 coffees a day")
            }
        }
    }

    private func card(_ value: String, _ title: String, _ words: String) -> some View {
        ChoiceCard(value: value, title: title, description: words, align: .center)
    }
}

private struct GalleryWhoCanSeeIt: View {
    @State private var who = "unlisted"

    var body: some View {
        GalleryGroup("Who can see it", on: .page) {
            ChoiceGroup(legend: "Who can see it", selection: $who) {
                ChoiceCard(
                    value: "public", title: "Public",
                    description: "On your profile and in the feed. Like a Bluesky post, anyone can read it.", badge: "Default")
                ChoiceCard(
                    value: "unlisted", title: "Off your profile",
                    description: "Kept out of the feed and off your profile. Still public data, like an unlisted link.")
                ChoiceCard(
                    value: "space", title: "A private space",
                    description: "Only you, or a group or circle you pick. It can’t be moved out later. A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it.")
            }
        }
    }
}

private struct GalleryCountIt: View {
    var body: some View {
        GalleryGroup("Count it with", note: "Joining a challenge; the last one can’t be chosen yet.", on: .page) {
            GalleryCountItWith(offersLater: true)
        }
    }
}

/// How a challenge is counted: here, and in the Overlays page's Join sheet.
struct GalleryCountItWith: View {
    var offersLater = false
    @State private var how = "mine"

    var body: some View {
        ChoiceGroup(legend: "Count it with", selection: $how) {
            ChoiceCard(
                value: "mine", title: "Your Run tracker",
                description: "Runs you log from 1 November count, so you log once. It’s public and uses km, so it qualifies.",
                emoji: "🏃", color: .brick)
            ChoiceCard(
                value: "copy", title: "A new tracker for this",
                description: "Starts empty, set up exactly like everyone else’s. Your check-in would ask for it as well as Run.")
            if offersLater {
                ChoiceCard(
                    value: "later", title: "Not yet", description: "Nothing to count it with until November.",
                    disabled: true)
            }
        }
    }
}

private struct GalleryKinds: View {
    @State private var kind = "amount"

    var body: some View {
        GalleryGroup("What do you want to track?", on: .page) {
            ChoiceGroup(legend: "Kind of tracker", hideLegend: true, selection: $kind) {
                ChoiceGrid {
                    tile("yesno", "Yes or no", "Meditated, vitamins", .yesNo)
                    tile("count", "A count", "Glasses of water, pages", .count)
                    tile("amount", "An amount", "Km run, kg, money", .amount)
                    tile("rating", "A rating", "Mood, energy, pain", .rating)
                    tile("time", "Time spent", "Sleep, practice, a clock", .time)
                    tile("notes", "Notes", "A garden log, a journal", .notes)
                    tile("form", "A form", "Workouts, meals", .form)
                    tile("project", "A project", "Steps to a finish line", .project)
                }
                ChoiceCard(
                    value: "auto", layout: .wide, title: "From another app",
                    description: "Logs itself from Bluesky posts or teal.fm plays", icon: .plug, outline: true)
            }
        }
    }

    private func tile(_ value: String, _ title: String, _ words: String, _ icon: ConceptIcon) -> some View {
        ChoiceCard(value: value, layout: .tile, title: title, description: words, icon: icon)
    }
}

private struct GalleryCheckboxes: View {
    @State private var evening = true
    @State private var morning = false
    @State private var follow = true
    @State private var streak = true
    @State private var remind = false
    @State private var lunch = false
    @State private var time = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 18, hour: 12, minute: 30)) ?? .now

    var body: some View {
        GalleryGroup("Checkboxes", on: .page) {
            VStack(alignment: .leading, spacing: Space.s5) {
                CheckboxList(legend: "Ask me in", hint: "Leave both off to log it yourself.") {
                    Toggle(isOn: $evening) { CheckboxLabel("Evening check-in") }
                        .toggleStyle(.conceptCheckbox(row: true, trailing: "20:30"))
                    Toggle(isOn: $morning) { CheckboxLabel("Morning check-in") }
                        .toggleStyle(.conceptCheckbox(row: true, trailing: "07:00"))
                    CheckboxRow("At lunch", isOn: $lunch) {
                        DatePicker(selection: $time, displayedComponents: .hourAndMinute) { Text(verbatim: "Time at lunch") }
                            .labelsHidden()
                    }
                }
                Toggle(isOn: $follow) { CheckboxLabel("Also follow Mira") }.toggleStyle(.conceptCheckbox)
                Toggle(isOn: $streak) {
                    CheckboxLabel("Show my streak on my profile", description: "Check-in records are public.")
                }
                .toggleStyle(.conceptCheckbox)
                ChoiceCard(
                    type: .checkbox, title: "Remind me at 20:30", description: "Needs notifications on this device.",
                    isOn: remind, action: { remind.toggle() })
            }
        }
    }
}

private struct GalleryColours: View {
    @State private var colour = TrackerLabel.brick
    @State private var onCanvas = TrackerLabel.slate
    @State private var own = TrackerLabel.moss

    var body: some View {
        GalleryGroup("Colour", on: .page) {
            VStack(alignment: .leading, spacing: Space.s2) {
                FieldLabel(DesignStrings.swatches).accessibilityHidden(true)
                Swatches(selection: colour, onChange: { colour = $0 })
            }
        }
        GalleryGroup("Colour on the canvas", note: "The gap in the ring takes the canvas’s colour.", on: .canvas) {
            Swatches(selection: onCanvas, onChange: { onCanvas = $0 }, surface: .canvas)
        }
        GalleryGroup("Six and any colour", note: "The last circle opens every colour, and wears one that is none of the six.", on: .page) {
            Swatches(
                selection: ColourPickerWords.six.contains(own) ? own : nil, onChange: { own = $0 }, options: ColourPickerWords.six,
                more: SwatchMore(
                    chosen: ColourPickerWords.six.contains(own) ? nil : own, label: ColourPickerWords.more(own),
                    onOpen: { own = .ownSample }))
        }
    }
}

private struct GalleryIdeas: View {
    @State private var picked = ["Running", "Water", "Mood", "Reading"]
    @State private var lined = ["Running", "Sleep"]

    private static let ideas = [
        "Running", "Water", "Mood", "Books", "Sleep", "Meditation", "Strength training", "Steps", "Weight", "Journal",
        "Reading", "Films", "Guitar practice", "Coffee",
    ]

    var body: some View {
        GalleryGroup("Ideas", on: .page) {
            VStack(alignment: .leading, spacing: Space.s3) {
                ChipToggleGroup(
                    label: "What would you like to keep track of?",
                    options: Self.ideas.map { ChipOption(value: $0, title: $0) }
                        + [ChipOption(value: "posts", title: "Bluesky posts", note: "counts itself")],
                    selection: $picked)
                GalleryNote("\(picked.count) picked")
                // With a second line (D-60): what each chip stands for.
                ChipToggleGroup(
                    label: "Ideas with a second line",
                    options: [
                        ChipOption(value: "Running", title: "Running", sub: "500 km a year"),
                        ChipOption(value: "Water", title: "Water", sub: "8 a day"),
                        ChipOption(value: "Sleep", title: "Sleep", sub: "7 to 9 hrs"),
                        ChipOption(value: "Journal", title: "Journal"),
                        ChipOption(value: "posts", title: "Bluesky posts", sub: "counts itself"),
                    ],
                    selection: $lined)
            }
        }
    }
}

private struct GallerySelects: View {
    @State private var running = "public"
    @State private var water = "unlisted"
    @State private var group = "checkin"
    @State private var span = "week"

    private let who = [
        SelectItem(value: "public", title: "Public"), SelectItem(value: "unlisted", title: "Off your profile"),
    ]

    var body: some View {
        GalleryGroup("Select", on: .page) {
            VStack(alignment: .leading, spacing: Space.s4) {
                row("Running", $running)
                row("Water", $water)
                SelectMenu(
                    label: "Group by", lead: "Group by", look: .outline,
                    options: [
                        SelectItem(value: "checkin", title: "Check-in"), SelectItem(value: "colour", title: "Colour"),
                    ],
                    selection: $group)
                SelectMenu(
                    label: "Show", look: .bare,
                    options: [
                        SelectItem(value: "week", title: "This week"), SelectItem(value: "month", title: "This month"),
                    ],
                    selection: $span)
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel("Who can see it").accessibilityHidden(true)
                    SelectMenu(label: "Who can see it", look: .field, options: who, selection: $running)
                }
            }
        }
    }

    private func row(_ name: String, _ selection: Binding<String>) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(verbatim: name).type(.row, weight: .bold)
                Spacer(minLength: Space.s3)
                SelectMenu(label: "\(name) visibility", options: who, selection: selection)
            }
            VStack(alignment: .leading) {
                Text(verbatim: name).type(.row, weight: .bold)
                SelectMenu(label: "\(name) visibility", options: who, selection: selection)
            }
        }
    }
}

private struct GalleryChipRadios: View {
    @State private var day = DayChoice.today
    @State private var date = Date.now
    @State private var unit = "km"

    var body: some View {
        GalleryGroup("Chip radios", on: .page) {
            VStack(alignment: .leading, spacing: Space.s4) {
                DayPicker(day: $day, date: $date, range: ...Date.now)
                ChipRadioGroup(
                    legend: "Unit",
                    options: [
                        ChipOption(value: "km", title: "km"), ChipOption(value: "mi", title: "miles"),
                        ChipOption(value: "steps", title: "steps", disabled: true),
                    ],
                    selection: $unit)
            }
        }
    }
}

private struct GallerySteppers: View {
    @State private var goal = 5.5
    @State private var coffee = 2.0
    @State private var lifted = 1250.5
    @Environment(\.locale) private var locale

    var body: some View {
        GalleryGroup("Stepper", on: .page) {
            VStack(spacing: Space.s4) {
                ConceptStepper(value: $goal, step: 0.5, range: 0.5...50, unit: "km", label: "Weekly goal in km")
                    .padding(Space.s4)
                    .background(Palette.sunken, in: .rounded(Radius.choice))
                ConceptStepper(value: $coffee, range: 0...3, unit: "cups", label: "Coffee limit", surface: .page)
                ConceptStepper(
                    value: $lifted, step: 5, decimals: 1, unit: "kg", label: "Lifted in kg",
                    format: { Units.formatNumberIn($0, "kg", trim: true, locale: locale) }, surface: .page)
            }
        }
    }
}

private struct GalleryStars: View {
    @State private var stars: Int? = 7

    var body: some View {
        GalleryGroup("Star rating", note: "A press on a star’s leading half gives the half; one on the rating shown takes it away.", on: .page) {
            VStack(alignment: .leading, spacing: Space.s4) {
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel("Your stars").accessibilityHidden(true)
                    StarRating(value: stars, onChange: { stars = $0 }, label: "Your stars", color: .plum)
                }
                VStack(alignment: .leading, spacing: Space.s1) {
                    StarRating(value: 9, size: .sm, readOnly: true, color: .kraft)
                    GalleryNote("Read only, a row’s figure: \(A11yText.starText(9)).")
                }
            }
        }
    }
}
#endif
