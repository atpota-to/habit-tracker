// A tracker's own widget (docs/ios/port/21-appintents-siri.md §10.4): its
// emoji and name on its colour's tint, then the head of its page: "This
// week", "14.1 of 20 km", the bar its goal has, and what is left. Its one
// button is the board tile's: a tick that marks a yes or no done where it
// stands, a plus that opens anything else's log sheet. A tap anywhere else
// opens the log sheet too, or the page when the widget was set up that way.
// The Lock Screen has its few words alone.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct TrackerGlanceView: View {
    let reading: GlanceReading<TrackerGlance>
    let family: WidgetFamily

    var body: some View {
        switch reading {
        case .nothing(let words, let path):
            GlanceNothing(words: words, family: family).widgetURL(GlanceLink.url(path))
        case .ready(let glance):
            TrackerGlanceFace(glance: glance, family: family)
                .dynamicTypeSize(...DynamicTypeSize.largestInWidget)
                .trackerLabel(glance.tracker.labelID)
                .widgetURL(GlanceLink.url(glance.path))
        }
    }
}

private struct TrackerGlanceFace: View {
    let glance: TrackerGlance
    let family: WidgetFamily
    @Environment(\.trackerLabel) private var colour
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.dynamicTypeSize) private var textSize

    private var tracker: TrackerSnapshot { glance.tracker }
    private var figure: GlanceFigure? { glance.figure }
    /// Said where there is no figure to say.
    private var inApp: String { tracker.figuresInApp ? "Its figures show in the app." : "Open the app to bring it up to date." }

    var body: some View {
        switch family {
        case .accessoryInline: inline
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        default: home
        }
    }

    // MARK: The Home Screen

    /// How much of the widget is drawn. They are tried in order and the
    /// first that fits whole is the one drawn, so everything is chosen in
    /// one place: the header and the words can't each take their roomy form
    /// and overflow together.
    private struct Fit {
        /// The name may take a line of its own under the emoji and the button.
        var nameWraps = true
        var label = false
        var bar = true
        /// The lines the note may take: `nil` is every line it needs, 0 none.
        var note: Int? = 0
    }

    /// What gives way as room runs out. With a figure: the label first
    /// ("5.9 km to go this week" says which week), then the note, which is
    /// drawn whole or not at all, then the bar; the name is squeezed onto the
    /// button's row only when nothing else is left. With no figure the note is
    /// all there is to say, so it is cut before it goes.
    private var fits: [Fit] {
        if let value = figure?.value, !value.isEmpty {
            return [
                Fit(label: true, note: nil), Fit(note: nil), Fit(label: true), Fit(), Fit(bar: false),
                Fit(nameWraps: false), Fit(nameWraps: false, bar: false),
            ]
        }
        return [Fit(note: nil), Fit(note: 2), Fit(note: 1), Fit(nameWraps: false, note: 1)]
    }

    private var home: some View {
        ViewThatFits(in: .vertical) {
            ForEach(Array(fits.enumerated()), id: \.offset) { _, fit in
                VStack(alignment: .leading, spacing: Space.s1) {
                    header(wraps: fit.nameWraps)
                    HStack(alignment: .bottom, spacing: Space.s4) {
                        words(fit).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        if let week { GlanceWeek(days: week) }
                    }
                }
            }
        }
    }

    /// The last seven days, where there is room beside the words: a medium
    /// widget at the sizes of text its words leave that room at.
    private var week: [GlanceDay]? {
        guard family == .systemMedium, textSize <= .xxLarge, let week = glance.week, !week.isEmpty else { return nil }
        return week
    }

    /// The emoji, the name and the button on one row where the name fits
    /// whole; else the name on a line of its own under them, so the button is
    /// never what cuts it.
    @ViewBuilder private func header(wraps: Bool) -> some View {
        if wraps {
            ViewThatFits(in: .horizontal) {
                headerRow(name: true, isWhole: true)
                VStack(alignment: .leading, spacing: Space.s1) {
                    headerRow(name: false, isWhole: false)
                    name
                }
            }
        } else {
            headerRow(name: true, isWhole: false)
        }
    }

    private func headerRow(name showsName: Bool, isWhole: Bool) -> some View {
        HStack(spacing: Space.s2) {
            GlanceChip(emoji: tracker.mark)
            if showsName, isWhole { name.fixedSize() } else if showsName { name }
            Spacer(minLength: Space.s2)
            action
        }
        .frame(height: GlanceRoundButton.side)
    }

    private var name: some View {
        Text(verbatim: tracker.name).type(.rowSm, weight: .heavy).lineLimit(1).foregroundStyle(ink).privacySensitive()
    }

    /// The board tile's button (10 §9.9): a tick for a yes or no, done where
    /// it stands; a plus for anything else, which opens its log sheet. Each a
    /// button with an intent, since a small widget takes no `Link`.
    @ViewBuilder private var action: some View {
        if glance.isHabit {
            Toggle(isOn: glance.isDone, intent: MarkHabitDoneIntent(habit: HabitEntity(snapshot: tracker), value: !glance.isDone)) {
                Text(verbatim: glance.isDone ? "Done today" : "Mark \(tracker.name) done")
            }
            .toggleStyle(GlanceRoundTick())
        } else if tracker.takesLog {
            Button(intent: OpenLogSheetIntent(tracker: TrackerEntity(snapshot: tracker))) { GlanceRoundButton(mark: .plus) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "Log \(tracker.name)"))
        }
    }

    @ViewBuilder private func words(_ fit: Fit) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let figure, let value = figure.value, !value.isEmpty {
                // "This week", over the figure.
                if fit.label, !figure.label.isEmpty {
                    Text(verbatim: figure.label).type(.caption, weight: .bold).lineLimit(1).foregroundStyle(deep)
                }
                HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
                    GlanceLine(words: value, roles: family == .systemMedium ? [.tileLG, .tileMD, .subtitle] : [.tileMD, .subtitle, .section])
                        .foregroundStyle(ink).widgetAccentable()
                    if !figure.unit.isEmpty {
                        Text(verbatim: figure.unit).type(.caption, weight: .bold).lineLimit(1).foregroundStyle(deep)
                    }
                }
                .privacySensitive()
                if fit.bar, let progress = figure.progress { GlanceBar(progress: progress, mark: figure.mark).padding(.vertical, 2) }
                if fit.note != 0, !figure.shortNote.isEmpty { noteLine(figure.shortNote, lines: fit.note) }
            } else if let figure {
                // Nothing to print yet: the note is all it says.
                if !figure.shortNote.isEmpty { noteLine(figure.shortNote, lines: fit.note) }
            } else {
                noteLine(inApp, lines: fit.note)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: figure?.spoken ?? inApp))
    }

    private func noteLine(_ words: String, lines: Int?) -> some View {
        Text(verbatim: words).type(.caption, weight: .semibold).lineLimit(lines).fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(deep).privacySensitive()
    }

    /// The system's own colours where it draws the widget in them.
    private var ink: AnyShapeStyle { mode.isSystemColoured ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.ink) }
    private var deep: AnyShapeStyle { mode.isSystemColoured ? AnyShapeStyle(.secondary) : AnyShapeStyle(colour.palette.inkDeep) }

    // MARK: The Lock Screen

    private var inline: some View {
        Label {
            ViewThatFits(in: .horizontal) {
                if let line = figure?.line { Text(verbatim: "\(tracker.name) · \(line)") }
                if let line = figure?.line { Text(verbatim: line) }
                Text(verbatim: tracker.name)
            }
        } icon: {
            Image(systemName: glance.isHabit ? (glance.isDone ? "checkmark.circle.fill" : "circle") : "chart.bar.fill")
        }
        .privacySensitive()
    }

    private var circular: some View {
        Group {
            if let progress = figure?.progress {
                Gauge(value: progress) {
                    EmptyView()
                } currentValueLabel: {
                    Text(verbatim: figure?.value ?? "").minimumScaleFactor(0.5)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        if glance.isHabit {
                            ConceptIconView(.check, size: 22, scales: false).opacity(glance.isDone ? 1 : 0.35).widgetAccentable()
                        } else {
                            EmojiView(tracker.mark, size: 16, scales: false).luminanceToAlpha()
                            if let value = figure?.value, !value.isEmpty {
                                Text(verbatim: value).type(.rowSm, weight: .heavy, face: .display).lineLimit(1).minimumScaleFactor(0.5)
                            }
                        }
                    }
                    .padding(4)
                }
            }
        }
        .privacySensitive()
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: tracker.name))
        .accessibilityValue(Text(verbatim: figure?.spoken ?? (glance.isHabit ? (glance.isDone ? "Done today" : "Not done yet") : inApp)))
    }

    /// Three lines where they fit whole, and two at larger text: the name
    /// and the figure stay, the bar or the note goes.
    private var rectangular: some View {
        ViewThatFits(in: .vertical) {
            card(isFull: true)
            card(isFull: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: glance.spoken))
    }

    private func card(isFull: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: tracker.name).type(.rowSm, weight: .heavy).lineLimit(1).widgetAccentable().privacySensitive()
            if let line = figure?.line {
                GlanceLine(words: line, roles: [.section, .row, .caption]).privacySensitive()
                if !isFull {
                    EmptyView()
                } else if let progress = figure?.progress {
                    GlanceBar(progress: progress, mark: nil)
                } else if let note = figure?.shortNote, !note.isEmpty {
                    Text(verbatim: note).type(.caption).lineLimit(1).privacySensitive()
                }
            } else {
                GlanceLine(words: figure?.shortNote ?? inApp, roles: [.row, .caption], lines: isFull ? 2 : 1).privacySensitive()
            }
        }
    }
}

/// A tracker's emoji on a chip of the page's surface, as someone else's
/// tracker's tile draws it (10 §9.9): the widget itself is on the tracker's
/// tint, where `GlanceBox`'s chip of that tint would not show.
struct GlanceChip: View {
    let emoji: String
    var side: CGFloat = 26
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let shape = RoundedRectangle.rounded(Radius.kbd), drawn = EmojiView(emoji, size: side * 0.6, scales: false)
        shape.fill(mode.isSystemColoured ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Palette.surface))
            .overlay {
                // In the system's one colour a picture is only its outline
                // (`GlanceBox`): what is light in it is drawn more solid.
                if mode.isSystemColoured { drawn.opacity(0.3).overlay { drawn.contrast(1.8).luminanceToAlpha() } } else { drawn }
            }
            .frame(width: side, height: side)
            .privacySensitive()
            .widgetAccentable()
            .accessibilityHidden(true)
    }
}

/// A tracker's last seven days, today last: a full round for a day with
/// something logged, a ring for one without, its letter under each. Told
/// apart by shape, not by colour alone. While the phone is locked every day
/// is a ring: which days were logged is the tracker's, the letters anyone's.
struct GlanceWeek: View {
    let days: [GlanceDay]
    @Environment(\.trackerLabel) private var label
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.redactionReasons) private var redaction

    private static let side: CGFloat = 14

    var body: some View {
        HStack(spacing: Space.s2) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                let isToday = index == days.count - 1
                VStack(spacing: Space.s1) {
                    round(day, isHidden: redaction.contains(.privacy)).frame(width: Self.side, height: Self.side)
                    Text(verbatim: day.letter).type(.micro, weight: isToday ? .heavy : .semibold).lineLimit(1).fixedSize()
                        .foregroundStyle(letter(isToday))
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: redaction.contains(.privacy) ? "The last \(days.count) days" : GlanceDay.spoken(days)))
    }

    @ViewBuilder private func round(_ day: GlanceDay, isHidden: Bool) -> some View {
        if day.isLogged, !isHidden {
            Circle().fill(mode.isSystemColoured ? AnyShapeStyle(.primary) : AnyShapeStyle(label.palette.mark)).widgetAccentable()
        } else {
            Circle().strokeBorder(mode.isSystemColoured ? AnyShapeStyle(.tertiary) : AnyShapeStyle(label.palette.soft), lineWidth: 2)
        }
    }

    private func letter(_ isToday: Bool) -> AnyShapeStyle {
        if mode.isSystemColoured { return isToday ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary) }
        return isToday ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(label.palette.inkDeep)
    }
}

/// How far a goal has got, with where its plan stands today as a notch.
struct GlanceBar: View {
    let progress: Double
    let mark: Double?
    @Environment(\.trackerLabel) private var label
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        GeometryReader { room in
            ZStack(alignment: .leading) {
                Capsule().fill(mode.isSystemColoured ? AnyShapeStyle(.quaternary) : AnyShapeStyle(label.palette.soft))
                Capsule().fill(mode.isSystemColoured ? AnyShapeStyle(.primary) : AnyShapeStyle(label.palette.mark))
                    .frame(width: max(progress > 0 ? room.size.height : 0, room.size.width * progress))
                    .widgetAccentable()
                if let mark, mark > 0, mark < 1 {
                    Rectangle().fill(mode.isSystemColoured ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.ink))
                        .frame(width: 2).offset(x: room.size.width * mark - 1)
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// A widget's one button, drawn as a board tile's (10 §9.9, `TileActionStyle`):
/// a round of the page's surface with the tracker's ink on it, and the whole of
/// it the tracker's solid once it is on.
struct GlanceRoundButton: View {
    enum Mark: Equatable { case tick(Bool), plus }

    static let side: CGFloat = 32

    let mark: Mark
    @Environment(\.trackerLabel) private var label
    @Environment(\.widgetRenderingMode) private var mode

    private var isOn: Bool { mark == .tick(true) }
    private var icon: ConceptIcon { mark == .plus ? .plus : .check }

    var body: some View {
        Group {
            if mode.isSystemColoured, isOn {
                // One colour: the tick is cut out of the round (`GlanceBox`).
                Circle().overlay { picture.blendMode(.destinationOut) }.compositingGroup()
            } else if mode.isSystemColoured {
                Circle().fill(.quaternary).overlay { picture.foregroundStyle(.primary) }
            } else if isOn {
                Circle().fill(label.palette.solid).solidRing(in: Circle()).overlay { picture.foregroundStyle(label.palette.onSolid) }
            } else {
                Circle().fill(Palette.surface).overlay { picture.foregroundStyle(label.palette.ink) }
            }
        }
        .frame(width: Self.side, height: Self.side)
        // A finger's room, without the row growing to it.
        .frame(width: Size.target, height: Size.target)
        .contentShape(.rect)
        .padding(-(Size.target - Self.side) / 2)
        .widgetAccentable()
    }

    private var picture: some View { ConceptIconView(icon, size: Self.side * 0.5, scales: false) }
}

/// The tick alone: the tracker's name is on the widget already.
private struct GlanceRoundTick: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        GlanceRoundButton(mark: .tick(configuration.isOn))
            .accessibilityRepresentation { configuration.label }
    }
}
