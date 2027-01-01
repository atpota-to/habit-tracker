// The gallery's "Data display" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/20-Data.jsx`: the charts every tile, card
// and inspector draws, the progress bar, and a tracker's metric tiles. DEBUG
// only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryData: View {
    private let days = GalleryWeek.letters
    private let longDays = GalleryWeek.longDays
    private let run = GalleryWeek.run
    private let mood = GalleryWeek.mood

    var body: some View {
        GalleryGroup(
            "MiniBars",
            note: "A week of amounts. Empty days are soft stubs; today’s dashed bar is the amount still to come."
        ) {
            GallerySpecimens(minimum: 270) {
                GallerySpecimen("On a tile, 5.9 km still to come") {
                    GalleryFrame(.tint, .brick) {
                        FrameTitle("Run")
                        Spacer(minLength: 0)
                        MiniBars(
                            values: run, labels: days, pending: .amount(5.9), height: 72,
                            label: "Run this week: Thursday 8.0 km, Saturday 6.1 km, 5.9 km to go tonight")
                    }
                }
                GallerySpecimen("Today logged") {
                    GalleryFrame(.tint, .slate) {
                        FrameTitle("Water")
                        Spacer(minLength: 0)
                        MiniBars(
                            values: [8, 7, 8, 6, 8, 8, 5], labels: days, longLabels: longDays, max: 8,
                            format: { "\(jsNumberString($0)) glasses" })
                    }
                }
                GallerySpecimen("On a check-in card") {
                    GalleryFrame(.solid, .brick) {
                        FrameTitle("Run, this week")
                        MiniBars(
                            values: run, labels: days, pending: .amount(5.9), height: 64, tone: .solid,
                            label: "Run this week: Thursday 8.0 km, Saturday 6.1 km, today not yet")
                    }
                }
                GallerySpecimen("On the check-in surface") {
                    GalleryFrame(.dark, .brick) {
                        FrameTitle("Run, this week")
                        MiniBars(
                            values: run, labels: days, pending: .half, height: 64, tone: .dark,
                            label: "Run this week: Thursday 8.0 km, Saturday 6.1 km, today not yet")
                    }
                }
                GallerySpecimen("As tall as its tile") {
                    GalleryFrame(.tint, .moss) {
                        FrameTitle("Walk")
                        MiniBars(values: [3, 5, nil, 4, 6, 2, 4], labels: days, longLabels: longDays, fill: true)
                    }
                    .frame(height: 220)
                }
            }
            GallerySpecimens(minimum: 150) {
                ForEach(TrackerLabel.allCases, id: \.self) { label in
                    GalleryFrame(.tint, label) {
                        FrameTitle(label.rawValue)
                        Spacer(minLength: 0)
                        MiniBars(
                            values: run, labels: days, pending: .amount(5.9), height: 48, label: "\(label.rawValue) sample week")
                    }
                }
            }
        }

        GalleryGroup("MiniLine", note: "Ratings with dots. The hollow dashed point is today, not rated yet.") {
            GallerySpecimens(minimum: 270) {
                GallerySpecimen("On a tile, with the average") {
                    GalleryFrame(.tint, .plum) {
                        FrameTitle("Mood", meta: "Average 3.3 · not rated today")
                        Spacer(minLength: 0)
                        MiniLine(
                            values: mood, labels: days, pending: true, baseline: 3.3, height: 56,
                            label: "Mood this week: 3, 4, 2, 3, 4, 4. Not yet today.")
                    }
                }
                GallerySpecimen("On a check-in card") {
                    GalleryFrame(.solid, .plum) {
                        FrameTitle("Your last six days")
                        MiniLine(
                            values: mood, labels: days.dropLast() + ["Today"], pending: true, tone: .solid,
                            label: "Your last six days: 3, 4, 2, 3, 4, 4. Yesterday was Good.")
                    }
                }
                GallerySpecimen("On the check-in surface") {
                    GalleryFrame(.dark, .plum) {
                        FrameTitle("Mood, this week")
                        MiniLine(
                            values: mood, labels: days.dropLast() + ["Today"], pending: true, height: 70, tone: .dark,
                            label: "Monday 3, Tuesday 4, Wednesday 2, Thursday 3, Friday 4, Saturday 4. Today not yet.")
                        FrameTitle("Average 3.3. Yesterday: Good.")
                    }
                }
                GallerySpecimen("A missed day breaks the line") {
                    GalleryFrame(.tint, .kraft) {
                        FrameTitle("Sleep quality")
                        Spacer(minLength: 0)
                        MiniLine(values: [4, 3, nil, 2, 3, 5, 4], labels: days, longLabels: longDays, height: 56)
                    }
                }
            }
        }

        GalleryGroup("DayBoxes", note: "Yes or no. Done is filled, missed is an outline, today not yet is dashed.") {
            GallerySpecimens(minimum: 270) {
                GallerySpecimen("A week") {
                    GalleryFrame(.tint, .moss) {
                        FrameTitle("Stretch")
                        Spacer(minLength: 0)
                        DayBoxes(
                            days: [.missed, .done, .done, .done, .done, .done, .pending],
                            label: "Done Tuesday to Saturday. Not yet today.")
                    }
                }
                GallerySpecimen("Two weeks, small") {
                    GalleryFrame(.tint, .moss) {
                        FrameTitle("Meditate")
                        Spacer(minLength: 0)
                        DayBoxes(
                            days: [.missed] + Array(repeating: .done, count: 13), size: .sm,
                            label: "13 days in a row, every day since Monday last week")
                    }
                }
                GallerySpecimen("Steps of a project") {
                    GalleryFrame(.tint, .kraft) {
                        FrameTitle("Kitchen reno")
                        Spacer(minLength: 0)
                        DayBoxes(
                            days: Array(repeating: .done, count: 5) + Array(repeating: .todo, count: 4), columns: 9, size: .sm,
                            label: "5 of 9 steps done")
                    }
                }
                GallerySpecimen("On a check-in card, days still ahead") {
                    GalleryFrame(.solid, .moss) {
                        FrameTitle("Stretch, this week")
                        DayBoxes(days: [.missed, .done, .done, .pending, .future, .future, .future], tone: .solid)
                    }
                }
            }
        }

        GalleryGroup("Ring", note: "A daily count against its target.") {
            GallerySpecimens(minimum: 150) {
                ForEach([(5.0, "Five of eight"), (8, "Target reached"), (0, "Nothing yet")], id: \.0) { value, caption in
                    GallerySpecimen(caption) {
                        GalleryFrame(.tint, .slate) {
                            FrameTitle("Water")
                            Spacer(minLength: 0)
                            Ring(value: value, max: 8, unit: "glasses")
                        }
                    }
                }
            }
        }

        GalleryGroup("TrendLine", note: "A measurement over time, one plain line.") {
            GallerySpecimens(minimum: 270) {
                GallerySpecimen("On a tile") {
                    GalleryFrame(.tint, .grey) {
                        FrameTitle("Weight", meta: "−0.6 kg this month")
                        Spacer(minLength: 0)
                        TrendLine(values: GalleryWeek.weightMonth, label: "Weight this month, from 72.0 to 71.4 kg")
                    }
                }
                GallerySpecimen("On a panel") {
                    GalleryFrame(.surface, .slate) {
                        FrameTitle("Resting heart rate", meta: "58 bpm")
                        TrendLine(
                            values: [61, 60, 61, 59, 60, 58, 59, 58], height: 48, tone: .surface,
                            label: "Resting heart rate from 61 to 58 bpm")
                    }
                }
                GallerySpecimen("On a tracker’s solid") {
                    GalleryFrame(.solid, .slate) {
                        FrameTitle("Resting heart rate")
                        TrendLine(
                            values: [61, 60, 61, 59, 60, 58, 59, 58], height: 48, tone: .solid,
                            format: { "\(jsNumberString($0)) bpm" })
                    }
                }
            }
        }

        GalleryGroup("MonthGrid", note: "Days with an entry in the solid, today ringed, days to come outlined.") {
            GallerySpecimens(minimum: 270) {
                GallerySpecimen("A tracker’s page") {
                    GalleryFrame(.surface, .brick) {
                        FrameTitle("October", meta: "47.6 km · 7 runs")
                        MonthGrid(
                            days: 31, startWeekday: 3, done: Self.runDays, today: 18, weekdays: days,
                            label: "October so far: ran on the 2nd, 4th, 7th, 9th, 11th, 15th and 17th")
                    }
                }
                GallerySpecimen("The inspector, small, today logged") {
                    GalleryFrame(.surface, .moss) {
                        FrameTitle("October · 18 days")
                        MonthGrid(days: 31, startWeekday: 3, done: Set(1...18), today: 18, size: .sm, monthName: "October")
                    }
                }
            }
        }

        GalleryGroup("HBar", note: "A distribution: one split bar on a tile, or rows with their values as text.") {
            GallerySpecimens(minimum: 270) {
                GallerySpecimen("Stacked, on a tile") {
                    GalleryFrame(.tint, .mustard) {
                        FrameTitle("Reading")
                        FrameFigure("4h 10m")
                        Spacer(minLength: 0)
                        HBar(segments: [
                            .init(title: "Fiction", value: 145), .init(title: "Non-fiction", value: 68),
                            .init(title: "Articles", value: 37),
                        ])
                        FrameMeta("Fiction 58%, then non-fiction")
                    }
                }
                GallerySpecimen("Rows, on a tile") {
                    GalleryFrame(.tint, .mustard) {
                        FrameTitle("Reading by kind")
                        HBar(
                            segments: [
                                .init(title: "Fiction", value: 145, display: "2h 25m"),
                                .init(title: "Non-fiction", value: 68, display: "1h 08m"),
                                .init(title: "Articles", value: 37, display: "37m"),
                            ], layout: .rows, label: "Reading this week by kind")
                    }
                }
                GallerySpecimen("Rows, on a panel") {
                    GalleryFrame(.surface, .plum) {
                        FrameTitle("Mood answers, October")
                        HBar(
                            segments: [
                                .init(title: "Great", value: 3), .init(title: "Good", value: 7),
                                .init(title: "Okay", value: 5), .init(title: "Low", value: 2),
                                .init(title: "Awful", value: 0),
                            ], layout: .rows, tone: .surface, label: "Mood answers in October")
                    }
                }
            }
        }

        GalleryGroup("RouteLine", note: "A route as a line in its label’s colour, no map.") {
            GallerySpecimens(minimum: 270) {
                GallerySpecimen("On a tile, the tint") {
                    GalleryFrame(.tint, .brick) {
                        FrameTitle("Run", meta: "27.5 km this week")
                        Spacer(minLength: 0)
                        GalleryLoop(160, 100, pad: 7, label: "Route of the run on Saturday, 10.2 km", tone: .tint)
                    }
                }
                GallerySpecimen("On a page, the surface") {
                    GalleryFrame(.surface, .moss) {
                        GalleryLoop(320, 180, pad: 10, label: "Route of the ride today, 24.3 km", size: .lg)
                    }
                }
                GallerySpecimen("Small, a History row") {
                    GalleryFrame(.surface, .slate) {
                        HStack(alignment: .top, spacing: Space.s4) {
                            FrameTitle("Sat 17")
                            VStack(alignment: .leading, spacing: 6) {
                                Text(verbatim: "10.2 km · 52:10 · 5:07 /km").type(.rowSm, weight: .heavy)
                                GalleryLoop(64, 48, pad: 5, label: "Route of the run on Saturday, 10.2 km", size: .sm)
                            }
                        }
                    }
                }
                GallerySpecimen("On a check-in card, kept whole: it ends where it starts") {
                    GalleryFrame(.solid, .brick) {
                        GalleryLoop(160, 100, pad: 7, whole: true, tone: .solid)
                    }
                }
            }
        }

        GalleryGroup(
            "ProgressBar",
            note: "Linear progress toward a goal. With a label VoiceOver reads it; without, it is decorative."
        ) {
            GallerySpecimens(minimum: 270) {
                GallerySpecimen("Label, on a panel") { GalleryMovingBar() }
                GallerySpecimen("Ink, the level bar") {
                    GalleryFrame(.surface, .grey) {
                        FrameTitle("Level 9", meta: "340 XP to 10")
                        ProgressBar(
                            value: 62, max: 100, tone: .ink, size: .sm, label: "Level 9", valueText: "340 XP to level 10")
                    }
                }
                GallerySpecimen("On a label solid") {
                    GalleryFrame(.solid, .brick) {
                        FrameFigure("14.1", unit: "of 20 km")
                        ProgressBar(value: 14.1, max: 20, tone: .onSolid)
                        FrameTitle("5.9 km to go this week.")
                    }
                }
                GallerySpecimen("Tint, on a tile (a metric’s target)") {
                    Tile(color: .brick, title: "This month", value: "47.6", unit: "km", note: "At least 80 km", size: .auto) {
                        ProgressBar(value: 47.6, max: 80, tone: .tint)
                    }
                }
                GallerySpecimen("With a mark: where the pace stands today (D-30)") {
                    GalleryFrame(.solid, .moss) {
                        FrameFigure("7", unit: "of 24 books")
                        ProgressBar(value: 7, max: 24, tone: .onSolid, mark: 0.42)
                        FrameTitle("17 books to go, 3 books behind the pace for 31 Dec.")
                    }
                }
                GallerySpecimen("A mark past the fill, on a panel") {
                    GalleryFrame(.surface, .slate) {
                        FrameTitle("So far")
                        ProgressBar(value: 19, max: 24, mark: 0.7)
                    }
                }
            }
            GallerySpecimens(minimum: 150) {
                ForEach(Array(TrackerLabel.allCases.enumerated()), id: \.element) { i, label in
                    GalleryFrame(.surface, label) {
                        FrameTitle(label.rawValue)
                        ProgressBar(value: Double(30 + i * 10), max: 100)
                    }
                }
            }
            GallerySpecimens(minimum: 150) {
                ForEach(Array(TrackerLabel.allCases.enumerated()), id: \.element) { i, label in
                    GalleryFrame(.tint, label) {
                        FrameTitle(label.rawValue)
                        Spacer(minLength: 0)
                        ProgressBar(value: Double(30 + i * 10), max: 100, tone: .tint)
                    }
                }
            }
        }

        GalleryGroup(
            "Metric tiles",
            note: "A tracker’s metrics on its page: the name, the figure, the period and the target, read only. An at-most target draws no bar. A figure still loading is a block over its period and target."
        ) {
            GallerySpecimens(minimum: 300) {
                GallerySpecimen("Two metrics") {
                    Board(label: "Metrics") {
                        Tile(
                            color: .slate, title: "This week’s distance", value: "42.3", unit: "km", note: "At least 60 km",
                            size: .auto
                        ) {
                            ProgressBar(value: 42.3, max: 60, tone: .tint)
                        }
                        Tile(
                            color: .slate, title: "Pace", value: "2:31", unit: "/km", note: "This month · at most 2:30 /km",
                            size: .auto)
                    }
                }
                GallerySpecimen("Loading") {
                    LoadingRegion(label: "Loading the figures") {
                        Board(label: "Metrics") {
                            Tile(color: .slate, title: "Speed", valuePending: true, note: "All time · at least 25 km/h", size: .auto)
                        }
                    }
                }
            }
        }
    }

    private static let runDays: Set<Int> = [2, 4, 7, 9, 11, 15, 17]
}

// MARK: - Frames

/// Specimens side by side, as many as fit. Built all at once, unlike
/// `GalleryGrid`: a lazy grid's guess at what is off the screen moves what is on
/// it, as the largest-text audit resizes the words and as a figure is dragged.
struct GallerySpecimens<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content
    @ScaledMetric private var column: CGFloat

    /// - Parameter minimum: A column's least width at the default text size.
    init(minimum: CGFloat, spacing: CGFloat = Space.s3, @ViewBuilder content: () -> Content) {
        _column = ScaledMetric(wrappedValue: minimum, relativeTo: .footnote)
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        BoardLayout(columns: .fitting(column, least: 1), gap: spacing) {
            // As tall as each is: held to its row's height, as a tile is, words
            // that wrap are cut to a line.
            ForEach(subviews: content) { $0.fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// An example under a line that says what it is.
struct GallerySpecimen<Content: View>: View {
    private let caption: String
    private let content: Content

    init(_ caption: String, @ViewBuilder content: () -> Content) {
        self.caption = caption
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: caption).type(.caption, weight: .bold).foregroundStyle(Palette.dim)
            content
        }
    }
}

/// What a chart stands on: a tile's tint, a check-in card, the check-in's page
/// or a panel.
struct GalleryFrame<Content: View>: View {
    enum Ground { case tint, solid, dark, surface }

    private let ground: Ground
    private let label: TrackerLabel
    private let content: Content

    init(_ ground: Ground, _ label: TrackerLabel, @ViewBuilder content: () -> Content) {
        self.ground = ground
        self.label = label
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle.rounded(ground == .solid ? Radius.checkinCard : Radius.card)
        VStack(alignment: .leading, spacing: ground == .tint ? Space.s2 : Space.s3) { content }
            .padding(.vertical, ground == .tint ? 16 : 18)
            .padding(.horizontal, ground == .tint || ground == .dark ? 18 : 20)
            .frame(maxWidth: .infinity, minHeight: ground == .tint ? 120 : nil, alignment: .topLeading)
            .foregroundStyle(ink)
            .background(fill, in: shape)
            .innerRing(ground == .surface ? Palette.fill2 : .clear, width: 1, in: shape)
            .environment(\.routeHole, .surface)
            .environment(\.galleryGround, ground == .solid ? label.palette.onSolid : ground == .dark ? Palette.checkinDim : nil)
            .trackerLabel(label)
    }

    private var ink: Color {
        switch ground {
        case .tint, .surface: Palette.ink
        case .solid: label.palette.onSolid
        case .dark: Palette.checkinInk
        }
    }

    private var fill: Color {
        switch ground {
        case .tint: label.palette.tint
        case .solid: label.palette.solid
        case .dark: Palette.checkin
        case .surface: Palette.surface
        }
    }
}

extension EnvironmentValues {
    /// The quiet words of a coloured frame.
    @Entry fileprivate var galleryGround: Color?
}

private struct FrameTitle: View {
    private let words: String
    private let meta: String?
    @Environment(\.galleryGround) private var quiet
    @Environment(\.trackerLabel) private var label

    init(_ words: String, meta: String? = nil) {
        self.words = words
        self.meta = meta
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                title
                if let meta {
                    Spacer(minLength: 0)
                    FrameMeta(meta)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                title
                if let meta { FrameMeta(meta) }
            }
        }
    }

    private var title: some View {
        Text(verbatim: words).type(.rowSm, weight: .heavy).foregroundStyle(quiet ?? Palette.ink)
    }
}

private struct FrameMeta: View {
    private let words: String
    @Environment(\.trackerLabel) private var label

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.caption, weight: .bold).foregroundStyle(label.palette.ink)
    }
}

private struct FrameFigure: View {
    private let value: String
    private let unit: String?

    init(_ value: String, unit: String? = nil) {
        self.value = value
        self.unit = unit
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: value).type(.tileMD)
            if let unit { Text(verbatim: unit).type(.secondary, weight: .bold) }
        }
    }
}

// MARK: - Examples

/// A made-up loop, no real place: a wobbly oval drawn from a formula, cut short
/// at both ends as a public route is, encoded and decoded as a stored route
/// would be, then projected.
private struct GalleryLoop: View {
    private let route: RouteProjection?
    private let label: String?
    private let size: RouteLine.Size
    private let tone: RouteLine.Tone

    init(
        _ width: Double, _ height: Double, pad: Double, whole: Bool = false, label: String? = nil,
        size: RouteLine.Size = .md, tone: RouteLine.Tone = .surface
    ) {
        let points = (0..<160).map { i in
            let turn = whole ? Double(i) / 159 : 0.07 + Double(i) / 159 * 0.86
            let a = 2 * Double.pi * turn
            let r = 1 + 0.16 * sin(3 * a + 0.4) + 0.07 * cos(7 * a + 1)
            return GeoPoint(lat: 0.012 * r * sin(a), lon: 0.018 * r * cos(a))
        }
        route = WorkoutRoute.projectRoute(
            polyline: WorkoutRoute.encodePolyline(points), width: width, height: height, pad: pad)
        self.label = label
        self.size = size
        self.tone = tone
    }

    var body: some View {
        if let route {
            RouteLine(
                points: route.points.map { CGPoint(x: $0.x, y: $0.y) }, start: CGPoint(x: route.start.x, y: route.start.y),
                end: CGPoint(x: route.end.x, y: route.end.y), viewBox: CGSize(width: route.width, height: route.height),
                label: label, size: size, tone: tone)
        }
    }
}

/// A bar whose fill moves as something is logged.
private struct GalleryMovingBar: View {
    @State private var run = 14.1

    var body: some View {
        let words = "\(jsNumberString((run * 10).rounded() / 10)) of 20 km"
        GalleryFrame(.surface, .brick) {
            FrameTitle("This week")
            FrameFigure(jsNumberString((run * 10).rounded() / 10), unit: "of 20 km")
            ProgressBar(value: run, max: 20, label: "Run this week", valueText: words)
            Button {
                run = run > 17 ? 2.1 : run + 3
            } label: {
                Text(verbatim: "Log 3 km")
            }
            .buttonStyle(.concept(.secondary, size: .sm))
        }
    }
}

#Preview("Data display") {
    DesignGallery(GalleryPlace(section: .data))
}
#endif
