// A tracker's body (docs/ios/port/12-screens-trackers.md §7.3, artboards D6
// and DD3; `src/screens/tracker/TrackerBody.jsx`): what is happening now, its
// metrics, the month of days logged, where it is asked and who can see it, the
// part that fits what it tracks, and its history. The page draws it under the
// coloured head; the board's inspector draws it compact, under a figure of its
// own.
//
// One fact, one place: a tile that prints what the head prints is left out, and
// the month's total and the week's rows a tile prints yield to it.

import SwiftUI
import TrackerKit

struct TrackerBodyView: View {
    let tracker: TrackerRef
    /// The board's inspector.
    var compact = false
    var headingLevel = 2
    /// False where it only reads.
    var editable = true
    /// False where the page draws the history itself, in its rail.
    var history = true
    /// False where the page draws a timer's double stop itself, over its foot.
    var conflicts = true

    var body: some View {
        MinuteClock { now in
            // Only a clock running on this tracker counts toward its figures.
            ClockReader(of: tracker.uri) { clock in
                Parts(tracker: tracker, now: now, clock: clock, compact: compact, headingLevel: headingLevel, editable: editable,
                      history: history, conflicts: conflicts)
            }
        }
        .environment(\.compactSections, compact)
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
    }
}

private struct Parts: View {
    let tracker: TrackerRef
    let now: Date
    let clock: ClockReading
    let compact: Bool
    let headingLevel: Int
    let editable: Bool
    let history: Bool
    let conflicts: Bool
    @TrackerPageModel private var page
    /// Apple Health was asked since this was opened, so having nothing is so.
    @State private var hasLooked = false

    var body: some View {
        let nothingYet = editable ? page.nothingFromHealth(tracker) : nil
        let tiles = page.tiles(tracker, now: now, clock: clock)
        let yields = TrackerPage.metricYields(tracker, tiles)
        let substrate = tracker.substrate, isLibrary = Library.libraryOf(tracker) != nil
        VStack(alignment: .leading, spacing: compact ? Space.s5 : Space.s6) {
            if compact { TrackerFigure(hero: page.hero(tracker, now: now, clock: clock)) }
            if hasLooked, let nothingYet { FormNote(nothingYet) }
            // What is happening now comes first: a double stop or the running
            // clock, the match in play, a project's steps.
            switch substrate {
            case .time: TimeTopView(tracker: tracker, headingLevel: headingLevel, compact: compact, conflicts: conflicts)
            case .game: GameTopView(tracker: tracker, headingLevel: headingLevel, compact: compact)
            case .project:
                ProjectStepsView(tracker: tracker, context: page.context(now: now), now: now, headingLevel: headingLevel,
                                 editable: editable, compact: compact)
            default: EmptyView()
            }
            if !compact, Workout.isWorkout(tracker) { RouteHeadView(tracker: tracker, entries: entries, now: now) }
            MetricTilesView(tiles: tiles, tracker: tracker, compact: compact)
            if substrate != .project {
                GoalPlanView(tracker: tracker, now: now, headingLevel: headingLevel, compact: compact, editable: editable)
            }
            // A library's shelf or diary is the page, read from the other app's
            // records.
            if isLibrary, history, !compact, editable { LibraryPartsView(tracker: tracker, headingLevel: headingLevel) }
            if substrate != .project, !isLibrary {
                MonthSection(tracker: tracker, now: now, headingLevel: headingLevel, compact: compact, totalIsShown: yields.monthTotal)
            }
            AboutRows(tracker: tracker, now: now, editable: editable)
            ownPart(tiles, yields, isLibrary: isLibrary)
            if history, substrate != .project, !isLibrary {
                HistorySection(tracker: tracker, now: now, headingLevel: headingLevel, compact: compact)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: nothingYet != nil) {
            guard nothingYet != nil else { return }
            await page.store.readHealth(tracker.uri)
            hasLooked = true
        }
    }

    private var entries: [EntryRef] { page.entries(of: tracker) }

    /// The part that fits what it tracks.
    @ViewBuilder private func ownPart(_ tiles: [MetricTile], _ yields: MetricYields, isLibrary: Bool) -> some View {
        switch tracker.substrate {
        case .number where !compact && !isLibrary: NumberWeek(tracker: tracker, now: now, headingLevel: headingLevel, without: yields.weekRows)
        case .time: TimePartsView(tracker: tracker, entries: entries, now: now, headingLevel: headingLevel, compact: compact)
        case .dataset where !compact:
            if Workout.isWorkout(tracker) {
                WorkoutPartsView(tracker: tracker, entries: entries, now: now, context: page.context(now: now), tiles: tiles,
                                 headingLevel: headingLevel)
            } else {
                DatasetParts(tracker: tracker, tiles: tiles, headingLevel: headingLevel)
            }
        case .game: GamePartsView(tracker: tracker, entries: entries, headingLevel: headingLevel, compact: compact)
        default: EmptyView()
        }
    }
}
