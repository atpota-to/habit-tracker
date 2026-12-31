// GoalCards against `src/screens/tracker/settings/GoalFields.jsx`: the
// vectors of docs/ios/port/12-screens-trackers.md §10.6, and what the web's
// own functions answer in Node.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GoalCardsTests {
    static let cal = StoreVectors.london
    static let locale = Locale(identifier: "en_US")
    static let now = cal.make(2026, 12, 17, 12, 0)
    static let metric = UnitsViewer(system: .metric, did: nil)
    static let imperial = UnitsViewer(system: .imperial, did: nil)

    static func goal(_ json: String) -> Goal { Goal(raw: StoreVectors.object(json)) }

    static func cards(_ draft: String, _ goal: String? = nil, viewer: UnitsViewer = metric) -> GoalCards {
        GoalCards(shape: TrackerForm.shapeOf(TrackerDraft(draft), system: viewer.system), goal: goal.map(Self.goal),
                  model: GoalFormModel(cal: cal, locale: locale, viewer: viewer))
    }

    static func workout(_ sport: SportID, _ viewer: UnitsViewer = metric) -> GoalCards {
        let d = TrackerForm.pickSport(TrackerForm.pickKind(.empty, .workout, viewer: viewer), sport.rawValue, system: viewer.system)
        return GoalCards(shape: TrackerForm.shapeOf(d, system: viewer.system), goal: nil, model: GoalFormModel(cal: cal, locale: locale, viewer: viewer))
    }

    static func line(_ c: GoalCards, _ g: Goal?) -> String {
        TrackerForm.goalLine(for: g, shape: c.shape, viewer: c.model.viewer, now: now, cal: cal, locale: locale)
    }

    static let run = #"{"substrate":"dataset","inputMethod":"form","name":"Run","config":{"entryMode":"workout","sport":"run","fields":[{"id":"a","key":"distance","label":"Distance","type":"number","dimension":"distance"},{"id":"b","key":"moving","label":"Moving time","type":"duration","unit":"s","scale":0},{"id":"c","key":"hr","label":"Average heart rate","type":"number","unit":"bpm","scale":0},{"id":"d","key":"hrMax","label":"Maximum heart rate","type":"number","unit":"bpm","scale":0}]}}"#
    static let lift = #"{"substrate":"dataset","inputMethod":"form","name":"Lift","config":{"fields":[{"id":"a","key":"note","label":"Note","type":"text"},{"id":"b","key":"weight","label":"Weight","type":"number","dimension":"mass"},{"id":"c","key":"reps","label":"Reps","type":"number","unit":"reps","scale":0}],"rollups":[{"id":"d","key":"volume","label":"Volume","expr":"reps * weight"}]}}"#

    @Test func theKindsAnInputTakes() {
        let amount = Self.cards(#"{"substrate":"number","inputMethod":"value","config":{"unit":"km"}}"#)
        let cards = amount.cards(now: Self.now)
        #expect(cards.map(\.title) == ["No goal", "Do it often", "Reach an amount", "Stay in a range", "Stay under a limit"])
        #expect(cards.map(\.description) == ["Just keep a record", "A streak: every day, or 3 times a week", "Add it up to a target",
                                             "Like 7 to 9 hours of sleep", "Like fewer than 2 coffees a day"])
        #expect(cards.map(\.chosen) == [true, false, false, false, false])
        #expect(cards.allSatisfy { !$0.disabled })
        // A project's goal is to finish its steps.
        #expect(Self.cards(#"{"substrate":"project"}"#).kinds.isEmpty)
        #expect(Self.cards("{}").kinds.isEmpty)
    }

    @Test func theChosenCardSaysItsGoal() {
        let c = Self.cards(#"{"substrate":"number","inputMethod":"value","config":{"unit":"km","scale":0}}"#,
                           #"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":20,"period":"week"}"#)
        let reach = c.cards(now: Self.now).first { $0.id == .reach }
        #expect(reach?.chosen == true)
        #expect(reach?.description == "20 km a week, in total")
    }

    /// With no start of its own, a total counts from the day the tracker was
    /// made, as its page says.
    @Test func aStartFromTheTrackersOwnDay() {
        let goal = Self.goal(#"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":24,"countFrom":"start","deadline":"2026-12-31T12:00:00Z"}"#)
        func line(_ createdAt: String?) -> String {
            let d = TrackerDraft(#"{"substrate":"number","inputMethod":"value","config":{"unit":"books","scale":0}}"#)
            return Self.line(GoalCards(shape: TrackerForm.shapeOf(d, system: .metric), goal: goal,
                                       model: GoalFormModel(cal: Self.cal, locale: Self.locale, viewer: Self.metric), createdAt: createdAt), goal)
        }
        #expect(line("2026-03-04T10:00:00Z") == "24 books from Mar 4, 2026 to Dec 31, 2026")
        #expect(line(nil) == "24 books in all by Dec 31, 2026")
    }

    /// Picking the chosen kind again keeps its goal; another starts its own.
    @Test func pickingAKind() {
        let c = Self.cards(#"{"substrate":"number","inputMethod":"value","config":{"unit":"km"}}"#, #"{"type":"limit","targetValue":3}"#)
        #expect(c.pick(.limit) == .unchanged)
        #expect(c.pick(GoalChoice.none) == .start(nil))
        #expect(c.pick(.streak) == .start(Self.goal(#"{"type":"streak","cadence":{"frequency":"daily"}}"#)))
    }

    @Test func aFormWithNothingToMeasure() {
        let c = Self.cards(#"{"substrate":"dataset","inputMethod":"form","config":{"fields":[{"id":"a","key":"note","label":"Note","type":"text"}]}}"#)
        let cards = c.cards(now: Self.now)
        // A Reach counts its rows.
        #expect(cards.filter(\.disabled).map(\.id) == [.range, .limit])
        #expect(cards.filter(\.disabled).map(\.description) == ["Add a number column to measure", "Add a number column to measure"])
        #expect(c.start(.reach) == Self.goal(#"{"type":"reach","basis":"count","targetValue":10}"#))
        #expect(c.start(.range) == nil)
        #expect(c.start(.streak) == Self.goal(#"{"type":"streak","cadence":{"frequency":"weekly"}}"#))
    }

    /// §10.6's starting figures, stored scaled at the tracker's precision.
    @Test(arguments: [
        (#"{"substrate":"number","inputMethod":"value","config":{"unit":"km","scale":1}}"#, GoalChoice.reach, #"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":100,"period":"week","scope":"current"}"#),
        (#"{"substrate":"number","inputMethod":"counter","config":{"unit":"glasses"}}"#, .reach, #"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":8,"period":"day","scope":"current"}"#),
        (#"{"substrate":"number","inputMethod":"toggle"}"#, .reach, #"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":5,"period":"week","scope":"current"}"#),
        (#"{"substrate":"time","inputMethod":"clock"}"#, .reach, #"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":18000,"period":"week","scope":"current"}"#),
        (#"{"substrate":"list","inputMethod":"note"}"#, .reach, #"{"type":"reach","basis":"count","targetValue":10}"#),
        (#"{"substrate":"game","inputMethod":"scorecard"}"#, .reach, #"{"type":"reach","basis":"count","targetValue":10}"#),
        (#"{"substrate":"number","inputMethod":"rating","config":{"rating":{"min":1,"max":5}}}"#, .reach, #"{"type":"reach"}"#),
        (#"{"substrate":"number","inputMethod":"value"}"#, .range, #"{"type":"range","min":1,"max":10}"#),
        (#"{"substrate":"number","inputMethod":"value"}"#, .limit, #"{"type":"limit","targetValue":2,"direction":"decrease","cadence":{"frequency":"daily"}}"#),
        (#"{"substrate":"number","inputMethod":"toggle"}"#, .limit, #"{"type":"limit","targetValue":0,"direction":"decrease","cadence":{"frequency":"daily"}}"#),
        (#"{"substrate":"time","inputMethod":"clock"}"#, .limit, #"{"type":"limit","targetValue":3600,"direction":"decrease","cadence":{"frequency":"daily"}}"#),
        (#"{"substrate":"number","inputMethod":"value"}"#, .streak, #"{"type":"streak","cadence":{"frequency":"daily"}}"#),
        (#"{"substrate":"game","inputMethod":"scorecard"}"#, .streak, #"{"type":"streak","cadence":{"frequency":"weekly"}}"#),
    ])
    func whatAKindStartsOn(_ draft: String, _ kind: GoalChoice, _ want: String) {
        #expect(Self.cards(draft).start(kind) == Self.goal(want))
    }

    /// `s2.mjs`: a workout's Reach starts on its sport's week.
    @Test func aWorkoutsReachStartsOnItsWeek() {
        let metric: [SportID: String] = [.run: "20 km", .walk: "20 km", .hike: "20 km", .ride: "100 km", .swim: "5,000 m", .row: "20,000 m"]
        for (sport, want) in metric {
            let c = Self.workout(sport)
            #expect(Self.line(c, c.start(.reach)) == "\(want) a week, in total")
        }
        let imperial: [SportID: String] = [.run: "12 mi", .ride: "60 mi", .swim: "5,000 yd", .row: "20,000 yd"]
        for (sport, want) in imperial {
            let c = Self.workout(sport, Self.imperial)
            #expect(Self.line(c, c.start(.reach)) == "\(want) a week, in total")
        }
    }

    /// Another kind of the same form binds its first number.
    @Test func aFormsGoalBindsItsFirstNumber() {
        let c = Self.cards(Self.lift)
        #expect(c.start(.reach) == Self.goal(#"{"type":"reach","basis":"count","targetValue":10}"#))
        // 10 kg, in grams at 1.
        #expect(c.start(.range) == Self.goal(#"{"type":"range","basis":"field","key":"weight","min":10000,"max":100000}"#))
        #expect(c.start(.limit) == Self.goal(#"{"type":"limit","basis":"field","key":"weight","targetValue":100000,"direction":"decrease","cadence":{"frequency":"daily"}}"#))
        // Imperial: 10 lb.
        let pounds = Self.cards(Self.lift, viewer: Self.imperial).start(.limit)
        #expect(pounds?.raw["targetValue"] == .int(45359))
    }

    @Test func goalOnOffersWhatItCanRead() {
        let run = Self.cards(Self.run, #"{"type":"reach","basis":"count","targetValue":10}"#)
        #expect(run.goalOn(.reach)?.value == "count::")
        #expect(run.goalOn(.reach)?.options.map(\.label) == ["Runs", "Distance", "Moving time", "Average heart rate", "Maximum heart rate"])
        // A limit has no count, and one bound to nothing asks for one.
        let bare = Self.cards(Self.run, #"{"type":"limit"}"#)
        #expect(bare.goalOn(.limit)?.value.isEmpty == true)
        #expect(bare.goalOn(.limit)?.options.map(\.label) == ["Choose one", "Distance", "Moving time", "Average heart rate", "Maximum heart rate"])
        #expect(bare.goalOn(.limit)?.options.first?.disabled == true)
        #expect(Self.cards(Self.lift).goalOn(.reach)?.options.map(\.label) == ["Choose one", "Row count", "Weight", "Reps", "Volume"])
        // A streak is on nothing, and a tracker that isn't a form has one figure.
        #expect(run.goalOn(.streak) == nil)
        #expect(Self.cards(#"{"substrate":"number","inputMethod":"value"}"#).goalOn(.reach) == nil)
    }

    /// A column that reads another way starts its own goal; one that reads
    /// alike keeps the figures.
    @Test func movingAGoal() {
        let week = #"{"type":"reach","basis":"field","key":"distance","aggregation":"sum","direction":"increase","targetValue":30000000,"period":"week","scope":"current"}"#
        let run = Self.cards(Self.run, week)
        #expect(Self.line(run, run.move(.reach, to: "field:moving")) == "5h a week, in total")
        #expect(run.move(.reach, to: "count::") == Self.goal(#"{"type":"reach","basis":"count","targetValue":10}"#))
        #expect(run.move(.reach, to: "field:hr")?.raw["targetValue"] == .int(10))
        #expect(run.move(.reach, to: "field:gone") == nil)
        let time = Self.cards(Self.run, #"{"type":"limit","basis":"field","key":"distance","targetValue":10000000}"#)
        #expect(Self.line(time, time.move(.limit, to: "field:moving")) == "Under 1h a day")
        let range = Self.cards(Self.run, #"{"type":"range","basis":"field","key":"distance","min":1,"max":2}"#)
        #expect(Self.line(range, range.move(.range, to: "field:moving")) == "30m to 1h")
        // Back to the distance: its sport's week again.
        let moving = Self.cards(Self.run, #"{"type":"reach","basis":"field","key":"moving","targetValue":3600}"#)
        #expect(Self.line(moving, moving.move(.reach, to: "field:distance")) == "20 km a week, in total")
        // Average to Maximum heart rate.
        let heart = Self.cards(Self.run, #"{"type":"limit","basis":"field","key":"hr","targetValue":150,"cadence":{"frequency":"weekly"}}"#)
        #expect(heart.move(.limit, to: "field:hrMax")
            == Self.goal(#"{"type":"limit","basis":"field","key":"hrMax","targetValue":150,"cadence":{"frequency":"weekly"}}"#))
    }

    /// A count's noun and what a source counts go in one beside a 1; a unit
    /// someone typed stays as they typed it.
    @Test func aGoalsUnitGoesInOneBesideA1() throws {
        func said(_ cards: GoalCards) throws -> String {
            let ctx = try #require(cards.context(.reach))
            return [0.0, 1, 2].map { GoalFormModel.goalUnit(ctx, $0) }.joined(separator: " ")
        }
        func from(_ collection: String, _ unit: String, _ metric: String = "count") -> GoalCards {
            Self.cards(#"{"substrate":"number","inputMethod":"value","config":{"unit":"\#(unit)"},"connection":{"collection":"\#(collection)","metric":"\#(metric)"}}"#)
        }
        #expect(try said(from("app.bsky.feed.post", "posts")) == "posts post posts")
        #expect(try said(from("social.popfeed.feed.log", "films")) == "films film films")
        #expect(try said(from("app.bsky.feed.post", "posts", "sum")) == "posts posts posts", "one it adds up stays as it is")
        #expect(try said(Self.cards(#"{"substrate":"number","inputMethod":"counter","config":{"unit":"glasses"}}"#)) == "glasses glasses glasses")
        #expect(try said(Self.cards(#"{"substrate":"number","inputMethod":"value"}"#)) == "  ")
        #expect(try said(Self.cards(#"{"substrate":"list","inputMethod":"note"}"#)) == "notes note notes")
        #expect(try said(Self.cards(#"{"substrate":"list","inputMethod":"composer"}"#)) == "entries entry entries")
        #expect(try said(Self.cards(#"{"substrate":"list","inputMethod":"choice"}"#)) == "picks pick picks")
        #expect(try said(Self.cards(#"{"substrate":"game","inputMethod":"scorecard"}"#)) == "matches match matches")
    }

    /// A form's too, on its count.
    @Test func aRowCountsNounGoesInOne() throws {
        func said(_ cards: GoalCards) throws -> String {
            var ctx = try #require(cards.context(.reach))
            ctx.basis = .count
            return [1.0, 2].map { GoalFormModel.goalUnit(ctx, $0) }.joined(separator: " ")
        }
        #expect(try said(Self.cards(Self.lift)) == "row rows")
        #expect(try said(Self.workout(.run)) == "run runs")
        #expect(try said(Self.workout(.swim)) == "swim swims")
    }

    /// Where a new checkpoint starts from.
    @Test func whereAReachStandsNow() {
        func entry(_ i: Int, _ value: String) -> EntryRef {
            StoreVectors.row("entry", "e\(i)", StoreVectors.object(value))
        }
        let books = Self.cards(#"{"substrate":"number","inputMethod":"value","config":{"unit":"books"}}"#,
                               #"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":24}"#)
        let read = [entry(1, #"{"date":"2026-11-01","value":5}"#), entry(2, #"{"date":"2026-11-02","value":10}"#)]
        #expect(books.current(entries: read, now: Self.now) == 15)
        #expect(books.current(entries: nil, now: Self.now) == nil)
        #expect(books.current(entries: [], now: Self.now) == nil)
        // A time tracker's in hours.
        let time = Self.cards(#"{"substrate":"time","inputMethod":"clock"}"#, #"{"type":"reach","aggregation":"sum","targetValue":360000}"#)
        let sessions = [entry(3, #"{"date":"2026-11-01","value":302400,"startedAt":"2026-11-01T08:00:00.000Z"}"#)]
        #expect(time.current(entries: sessions, now: Self.now) == 84)
        // A measured one in its owner's unit.
        let km = Self.cards(#"{"substrate":"number","inputMethod":"value","config":{"dimension":"distance"}}"#,
                            #"{"type":"reach","aggregation":"sum","targetValue":400000000}"#)
        #expect(km.current(entries: [entry(4, #"{"date":"2026-11-01","value":123456789}"#)], now: Self.now) == 123.456789)
        // Only a reach has a plan.
        let limit = Self.cards(#"{"substrate":"number","inputMethod":"value"}"#, #"{"type":"limit","targetValue":2}"#)
        #expect(limit.current(entries: read, now: Self.now) == nil)
    }
}
