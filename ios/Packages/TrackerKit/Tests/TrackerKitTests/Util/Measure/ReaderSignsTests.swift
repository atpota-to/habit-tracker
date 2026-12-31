// A figure in the reader's own signs on every screen: a German reader's
// "5,90 km" beside "1.250", an Egyptian's one set of digits (the web's
// check-units, "the reader's signs"). What is written once for others, a post
// or a card, keeps a point.

import Foundation
import Testing
@testable import TrackerKit

struct ReaderSignsTests {
    typealias B = HomeBench

    static let de = Locale(identifier: "de_DE"), ar = Locale(identifier: "ar_EG"), en = Units.enUS

    private static func viewer(_ locale: Locale, _ system: UnitSystem = .metric) -> UnitsViewer {
        UnitsViewer(system: system, did: B.did, locale: locale)
    }

    /// Every text a model prints; a record it holds isn't printed.
    private static func texts(in value: Any, _ out: inout [String]) {
        if value is TrackerRef || value is EntryRef { return }
        if let text = value as? String { out.append(text) }
        for child in Mirror(reflecting: value).children { texts(in: child.value, &out) }
    }

    /// What Home, Trackers, the board, a tracker's page and its ledger say.
    private static func screens(_ b: HomeBench, _ locale: Locale, _ system: UnitSystem) -> [String] {
        let viewer = viewer(locale, system), cal = B.cal, now = b.now, ctx = b.context
        let window = BoardTiles.boardWeek(now, cal: cal)
        var out: [String] = []
        for t in b.trackers {
            let entries = b.entriesByTracker[t.uri] ?? []
            out.append(HomeModel.trackerSubtitle(t, entries, now: now, ctx: ctx, device: nil, viewer: viewer, cal: cal, locale: locale))
            out.append(BoardTiles.rowReading(t, entries, now: now, ctx: ctx, device: nil, viewer: viewer, cal: cal, locale: locale))
            texts(in: BoardTiles.metricLines(t, entries, now: now, cal: cal, locale: locale, viewer: viewer) as Any, &out)
            texts(in: BoardTiles.tileModel(t, entries, now: now, ctx: ctx, device: nil, viewer: viewer, cal: cal, locale: locale), &out)
            texts(in: TrackerPage.heroModel(t, entries, now: now, cal: cal, locale: locale, context: ctx, viewer: viewer), &out)
        }
        texts(in: Kept.ledgerRows(b.trackers, entriesByTracker: b.entriesByTracker, window: window, now: now, cal: cal, locale: locale,
                                  viewer: viewer, ctx: ctx), &out)
        texts(in: HomeModel.newWeekReadings(trackers: b.trackers, entriesByTracker: b.entriesByTracker, now: now, cal: cal, locale: locale,
                                            viewer: viewer), &out)
        return out.filter { !$0.contains("at://") }
    }

    private static let worlds = ["artboard", "count", "dashboards", "metrics,private-fields", "workouts", "areas"]

    @Test(arguments: worlds, [UnitSystem.metric, .imperial])
    func everyScreen(_ world: String, _ system: UnitSystem) throws {
        let b = try B(world)
        let german = Self.screens(b, Self.de, system), arabic = Self.screens(b, Self.ar, system)
        #expect(german.contains { $0.contains(/\d,\d/) } && arabic.contains { $0.contains("٫") })
        // A point in German only parts thousands; a figure at set places in
        // Arabic is never in 0 to 9.
        #expect(german.filter { $0.contains(/\d\.\d{1,2}(?!\d)/) } == [])
        #expect(arabic.filter { $0.contains(/[0-9][.,][0-9]|[٠-٩]:[٠-٩]/) } == [])
        #expect(Self.screens(b, Self.en, system).allSatisfy { !$0.contains(/\d,\d{1,2}(?!\d)/) })
    }

    @Test func aFigureAndItsPace() throws {
        let b = try B("workouts"), run = try b.t("Running"), entries = try b.e("Running")
        let row = try #require(entries.max { ($0.pageDay ?? "") < ($1.pageDay ?? "") })
        func line(_ locale: Locale) -> String? { Workout.rowFigure(run, row, locale: locale, viewer: Self.viewer(locale)) }
        let english = try #require(line(Self.en))
        #expect(line(Self.de) == english.replacing(".", with: ","))
        // Its clocks stay in 0 to 9: two numbers in those digits with no word
        // between them are drawn from the right, the pace before the time.
        #expect(try #require(line(Self.ar)).contains(/^[٠-٩]+٫?[٠-٩]* km · [0-9]+:[0-9]{2} · [0-9]+:[0-9]{2} \/km/))
        #expect(Units.formatSpeed(seconds: 3600, metres: 24300, system: .metric, locale: Self.de) == "24,3 km/h")
    }

    /// Nothing under a goal, a total or a metric reads otherwise than the page.
    @Test func aLinkedStepsGoal() {
        let t = CheckinBench.tracker("number", "run", [
            "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1,
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 205, "cadence": ["frequency": "weekly"]],
        ])
        let entries = [CheckinBench.entry(t, "2026-10-19", 141)]
        func label(_ locale: Locale) -> String {
            GoalEngine(cal: B.cal, viewer: Self.viewer(locale)).deriveGoalStatus(t, entries: entries, now: CheckinBench.MON_AM).label ?? ""
        }
        #expect([Self.en, Self.de, Self.ar].map(label) == ["14.1 / 20.5 km", "14,1 / 20,5 km", "١٤٫١ / ٢٠٫٥ km"])
    }

    /// Behind by a figure that prints, whichever digits it prints in; by less, on pace.
    @Test func behindThePace() {
        let t = CheckinBench.tracker("number", "run", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1])
        func line(_ behindBy: Double, _ locale: Locale) -> String {
            GoalPace.paceShort(
                .init(whole: false, direction: "increase", end: .init(day: "2026-12-31", value: 20.5),
                      pace: .along(.init(state: .behind, expected: 0, shown: 0, behindBy: behindBy, remaining: 0, daysLeft: 1, elapsed: 1, span: 1)), t: 5),
                fig: TrackerPage.goalFigureWords(t, goal: nil, locale: locale, viewer: Self.viewer(locale)),
                now: CheckinBench.MON_AM, cal: B.cal, locale: locale)
        }
        #expect([Self.en, Self.de, Self.ar].map { line(3.5, $0) } == ["3.5 km behind the pace", "3,5 km behind the pace", "٣٫٥ km behind the pace"])
        #expect([Self.en, Self.de, Self.ar].map { line(0.01, $0) } == ["on pace", "on pace", "on pace"])
    }

    /// The nudges and their figure; the field they fill stays plain (C-266).
    @Test func theStepper() {
        #expect(StepValue.text(5.9, step: 0.1, decimals: 2, locale: Self.de) == "5,90")
        #expect(StepValue.plain(5.9, step: 0.1, decimals: 2) == "5.90")
        #expect(StepValue.stepText(step: 0.1, decimals: 2, locale: Self.de) { _ in "" } == "0,1")
        #expect(StepValue.text(1500.25, step: 0.25, locale: Self.de) == "1500,25")
        #expect(OneTap.action(for: CheckinBench.tracker("number", "w", ["name": "Water", "inputMethod": "counter", "scale": 1, "entry": ["step": 0.5]]),
                              entries: [], running: nil, device: nil, now: CheckinBench.MON_AM, cal: B.cal, locale: Self.de)?.label == "+0,5")
    }

    /// A post is read by everyone, so its figures are the same from everywhere.
    @Test(arguments: worlds) func aPostKeepsItsPoint(_ world: String) throws {
        let b = try B(world), cal = B.cal
        for t in b.trackers {
            let entries = b.entriesByTracker[t.uri] ?? []
            let last = entries.compactMap { $0.value["value"]?.intValue }.last
            func figure(_ locale: Locale) -> ShareFigure {
                let viewer = Self.viewer(locale)
                return ShareLog.logShareFigure(t, entries: entries, valueScaled: last, now: b.now, engine: GoalEngine(cal: cal, viewer: viewer),
                                                metrics: Metrics(cal: cal), locale: locale, cal: cal, viewer: viewer)
            }
            #expect(figure(Self.de) == figure(Self.en) && figure(Self.ar) == figure(Self.en), "\(t.value["name"]?.stringValue ?? "")")
            guard Workout.isWorkout(t) else { continue }
            func line(_ locale: Locale) -> String {
                ShareText.datasetShareLine(t, rows: entries, locale: Self.en, viewer: Self.viewer(locale).forOthers)
            }
            #expect(line(Self.de) == line(Self.en) && line(Self.ar) == line(Self.en))
        }
    }

    /// A thousand too: "1.250 steps" is one and a quarter to most who read it.
    @Test func aPostsThousands() throws {
        let steps = CheckinBench.tracker("number", "steps", ["name": "Steps", "inputMethod": "value", "unit": "steps"])
        let goal = CheckinBench.tracker("number", "steps", ["name": "Steps", "inputMethod": "value", "unit": "steps",
                                                            "goal": ["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 50000]])
        func figure(_ t: TrackerRef, _ stored: Int?, _ locale: Locale) -> String {
            ShareLog.logShareFigure(t, entries: [CheckinBench.entry(t, "2026-10-19", 12500)], valueScaled: stored, now: CheckinBench.MON_AM,
                                    engine: GoalEngine(cal: B.cal, viewer: Self.viewer(locale)), metrics: Metrics(cal: B.cal), locale: locale, cal: B.cal,
                                    viewer: Self.viewer(locale)).valueText
        }
        for locale in [Self.en, Self.de, Self.ar] {
            #expect(figure(steps, 12500, locale) == "12,500 steps" && figure(goal, nil, locale) == "12,500 of 50,000 steps")
        }
        // The check-in's: the evening's run told as steps.
        var evening = try CheckinFlowAccount("evening:done")
        let at = try #require(evening.trackers.firstIndex { $0.value["name"]?.stringValue == "Run" }), run = evening.trackers[at]
        var value = run.value
        value["scale"] = 0
        value["unit"] = "steps"
        value["goal"] = nil
        evening.trackers[at] = TrackerRef(uri: run.uri, rkey: run.rkey, collection: run.collection, value: value)
        evening.entriesByTracker[run.uri] = (evening.entriesByTracker[run.uri] ?? []).map { e in
            var v = e.value
            v["value"] = 12500
            return EntryRef(uri: e.uri, rkey: e.rkey, collection: e.collection, value: v)
        }
        for locale in [Self.en, Self.de, Self.ar] {
            let flow = CheckinFlow(model: CheckinBench.model, words: DateWords(locale: locale, cal: CheckinBench.london), locale: locale, viewer: Self.viewer(locale))
            let reading = try CheckinSummary.Reading(
                checkin: evening.checkin("evening"), occurrence: evening.occurrence("evening-\(CheckinBench.TODAY)-1"), records: evening.records,
                trackers: evening.trackers, entriesByTracker: evening.entriesByTracker, later: [], streak: CheckinOptions(),
                now: CheckinBench.at(CheckinBench.TODAY, "21:14"), partsState: PartsState(read: true, reachable: true), desktop: false)
            let post = try #require(CheckinSummary(flow, reading)).share(showsStreak: false, session: nil, links: AppLinks(origin: "https://app.example"))
            #expect(post?.message.contains("Run: 12,500 steps") == true, "\(post?.message ?? "no post")")
        }
    }

    @Test func aSharedChart() {
        typealias S = SharingBench
        for w in S.account.widgets {
            guard let t = S.account.trackers.first(where: { $0.uri == w.value["tracker"]?.stringValue }) else { continue }
            func line(_ locale: Locale) -> String {
                ShareBoard.chartLine(w, tracker: t, entries: S.account.entries[t.uri] ?? [], now: S.NOW, cal: S.cal, locale: locale, viewer: Self.viewer(locale))
            }
            #expect(line(Self.de) == line(Self.en) && line(Self.ar) == line(Self.en))
        }
    }

    /// Apple Health's counts, as the rest of the app writes them.
    @Test func healthsCounts() {
        typealias W = HealthWords
        let run = HealthCase.preset("workout-run")
        #expect(W.pastFound(1214, run, locale: Self.de) == "1.214 runs found" && W.pastTicked(1214, run, locale: Self.en) == "1,214 runs ticked")
        #expect(W.copiedLegend(1214, sport: nil, .iPhone, locale: Self.de) == "The 1.214 entries it copied")
        #expect(W.copiedLegend(1214, sport: "run", .iPhone, locale: Self.de) == "The 1.214 runs this iPhone copied")
        #expect(W.deletedEntries(1214, sport: "run", locale: Self.de) == " Deleted 1.214 runs.")
        #expect(W.removedSamples(1214, locale: Self.de) == " Removed 1.214 from Apple Health.")
        #expect(W.removedSome(1214, locale: Self.de) == "Removed 1.214 from Apple Health, but couldn’t remove the rest. You can remove it in Apple Health.")
        #expect(W.removeSaved(count: 1214, allowed: true, locale: Self.de).title == "Also remove the 1.214 entries this app saved to Apple Health")
        let context = W.Context(device: .iPhone, dates: DateWords(locale: Self.de, cal: B.cal), spaces: true, today: "2026-10-18")
        #expect(W.copyPast(run, count: 1214, from: "2026-01-01", context).title == "Also copy the 1.214 runs already here")
    }
}
