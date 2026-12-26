// docs/ios/port/13-screens-social-you.md §20.1 and §20.2: the vectors Node 22
// printed for challenges' figures, a new challenge, profile tiles and the
// private space's words, table by table. The rest of §20 is in each type's
// own suite.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SocialVectorsTests {
    typealias G = Groups
    typealias B = SocialBench
    typealias P = FriendsProfile

    static let noon = B.cal.make(2026, 9, 18, 12)
    static let gb = DateWords(locale: B.gb, cal: B.cal)
    static let viewers = [B.metric, B.imperial]

    static func challenge(_ substrate: String, _ goal: String, _ template: String) -> ChallengeRef {
        B.ch(B.json("""
            {"substrate":"\(substrate)","goal":\(goal),"template":\(template),
             "startDate":"2026-10-01T12:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z"}
            """), window: false)
    }

    static func sum(_ target: Int? = nil) -> String {
        #"{"type":"reach","basis":"value","aggregation":"sum","direction":"increase"\#(target.map { #","targetValue":\#($0)"# } ?? "")}"#
    }

    static let km = #"{"inputMethod":"value","unit":"m","scale":3,"dimension":"distance"}"#
    static let kmTarget = challenge("number", sum(100_000_000), km)
    static let kmMost = challenge("number", sum(), km)
    static let freeKm = challenge("number", sum(1000), #"{"inputMethod":"value","unit":"km","scale":1}"#)

    static func workout(_ sport: String, _ goal: String) -> ChallengeRef {
        let c = challenge("dataset", goal, "{}")
        return B.with(c, ["template": ["inputMethod": "form", "entryMode": "workout", "sport": .string(sport), "fields": B.columns(sport)]])
    }

    static let runsMost = workout("run", #"{"type":"reach","basis":"count"}"#)
    static let runsTarget = workout("run", #"{"type":"reach","basis":"count","targetValue":12}"#)
    static let moving = workout("run", #"{"type":"reach","basis":"field","key":"moving","aggregation":"sum","targetValue":18000}"#)
    static let distField = workout("ride", #"{"type":"reach","basis":"field","key":"distance","aggregation":"sum","targetValue":400000000}"#)

    static func row(_ id: String, _ current: Double, you: Bool = false) -> RankedRow {
        RankedRow(id: id, current: current, progress: nil, you: you, statusCurrent: nil)
    }

    /// Both viewers' reading, metric first.
    static func both<T>(_ read: (UnitsViewer) -> T) -> [T] { viewers.map(read) }

    static func what(_ c: ChallengeRef) -> [String] { both { G.whatWords(c.challenge, locale: B.us, viewer: $0) } }
    static func unit(_ c: ChallengeRef) -> [String] { both { G.challengeUnit(c.challenge, viewer: $0) } }
    static func note(_ c: ChallengeRef) -> [String] { both { G.boardNote(c.challenge, viewer: $0) } }
    static func reads(_ c: ChallengeRef, _ n: Double) -> [String] { both { G.fmtFor(c.challenge, kind: "reach", locale: B.us, viewer: $0)(n) } }
    static func line(_ c: ChallengeRef) -> [String] { both { G.rowLine(c.challenge, now: noon, words: B.words, cal: B.cal, viewer: $0).words } }
    static func join(_ c: ChallengeRef) -> [String] { both { G.joinSentence(c, words: B.words, cal: B.cal, viewer: $0) } }
    static func field(_ c: ChallengeRef) -> [TargetField?] { both { ChallengeEdit.targetField(c.challenge, viewer: $0) } }

    static func standing(_ c: ChallengeRef, _ current: Double, of target: Double? = nil) -> [String] {
        both { viewer in
            let s = G.standingFor(v: c.challenge, status: GoalStatus(type: "reach", current: current, target: target), now: noon, cal: B.cal,
                                  locale: B.us, viewer: viewer)
            return s.map { "\($0.strong) \($0.rest)" } ?? ""
        }
    }

    static func gap(_ c: ChallengeRef, _ rows: [RankedRow]) -> [String] {
        both { G.gapWords(G.rankRows(rows, c.challenge), c.challenge, locale: B.us, viewer: $0) }
    }

    static func together(_ c: ChallengeRef, _ figures: [Double]) -> [String] {
        both { viewer in
            G.togetherWords(figures.enumerated().map { row("\($0.offset)", $0.element) }, c.challenge, locale: B.us, viewer: viewer)
        }
    }

    static func joined(_ scope: String) -> String {
        "Joining is public: your name and \(scope) show on the board. Leave any time; what you log stays yours."
    }

    // MARK: §20.1

    @Test func aRowSaysItsRuleAndWhen() {
        let line = G.rowLine(Self.freeKm.challenge, now: B.cal.make(2026, 9, 20, 12), words: Self.gb, cal: B.cal, viewer: B.metric)
        #expect(line.rule == "Reach 100 km between 1 and 31 October" && line.when == "11 days left")
        #expect(line.words == "Reach 100 km between 1 and 31 October · 11 days left")
    }

    @Test func theGapToWhoeverIsNext() {
        func free(_ rows: RankedRow...) -> String { Self.gap(Self.freeKm, rows)[0] }
        #expect(free(Self.row("you", 10, you: true), Self.row("b", 10)) == "Level with 1st")
        #expect(free(Self.row("you", 10, you: true), Self.row("b", 10), Self.row("c", 5)) == "5.0 km ahead of 3rd")
        #expect(free(Self.row("you", 10, you: true), Self.row("b", 4)) == "6.0 km ahead of 2nd")

        let streak = Self.challenge("number", #"{"type":"streak","cadence":{"frequency":"daily"}}"#, #"{"inputMethod":"toggle"}"#)
        func days(_ mine: Double, _ other: Double) -> String {
            let rows = G.rankRows([Self.row("you", mine, you: true), Self.row("b", other)], streak.challenge)
            return G.gapWords(rows, streak.challenge, fmt: { $0 == 1 ? "1 day" : "\(jsNumberString($0 ?? 0)) days" }, unit: "", locale: B.gb, viewer: B.metric)
        }
        #expect(days(5, 7) == "2 days to 1st" && days(7, 5) == "2 days ahead of 2nd")
    }

    @Test func whyTheTotalsDiffer() {
        func words(_ counted: Int, _ xp: Int) -> String { YouSettings.xpDifferenceWords(counted, xp, locale: B.gb) }
        #expect(words(1140, 1140).isEmpty)
        #expect(words(1240, 1140) == "This device counts 1,240 XP. Your total, 1,140 XP, comes from the server, which hasn’t counted your latest yet.")
        #expect(words(1140, 1240) == "This device counts 1,140 XP. Your total, 1,240 XP, comes from the server, which also sees what other people’s records add.")
    }

    /// The owner's edit of a challenge that is running, by who else is in it.
    @Test func whatARunningChallengeLetsYouChange() {
        let now = B.cal.make(2026, 9, 20, 12)
        func model(_ others: Int?) -> EditModel { ChallengeEdit.editModel(Self.freeKm, now: now, others: others, cal: B.cal, viewer: B.metric) }
        #expect(model(nil).end == EditFieldState(editable: true, reason: "It can only move later until who has joined can be read.", min: "2026-10-31"))
        #expect(model(0).end == EditFieldState(editable: true, reason: "", min: "2026-10-20"))
        #expect(model(2).end == EditFieldState(editable: true, reason: "Someone else has joined, so it can only move later.", min: "2026-10-31"))
        for others in [nil, 0, 2] {
            #expect(model(others).start == EditFieldState(editable: false, reason: "Fixed once it starts."))
        }
        let sooner = ChallengeEditDraft(name: "x", about: "", start: "2026-10-01", end: "2026-10-25", target: "")
        let held = ChallengeEdit.editFields(Self.freeKm, draft: sooner, model: model(nil), viewer: B.metric, locale: B.gb)
        #expect(held.fields == nil)
        #expect(held.problem == EditProblem(field: .end, message: "It can only move later until who has joined can be read."))
    }

    /// The card gate's table: each mode, by how far your follows were read.
    @Test func whoMayRespondToACard() {
        let states: [OwnRecordsState] = [.known, .wait, .failed, .offline]
        let failed = "Likes and replies wait for who you follow, which couldn’t be loaded."
        let offline = "Likes and replies wait for who you follow, which loads when you’re back online."
        func gates(_ mode: String) -> [CardGate] { states.map { FriendsFeedTests.gate(mode, own: $0) } }
        func denied(_ edge: Bool, _ reasons: String...) -> [CardGate] {
            reasons.map { CardGate(allowed: false, reason: $0, needsEdge: edge) }
        }
        #expect(gates("everyone") == Array(repeating: CardGate(allowed: true, reason: "", needsEdge: false), count: 4))
        #expect(gates("followers") == denied(false, "Only followers can respond here.", "", failed, offline))
        let owner = "Only people the owner follows can respond here."
        #expect(gates("following") == denied(true, owner, owner, owner, owner))
        #expect(gates("mutuals") == denied(true, "Only mutuals can respond here.", "", failed, offline))
        let off = "Responses are turned off here."
        #expect(gates("nobody") == denied(false, off, off, off, off))
    }

    // MARK: §20.2 A

    @Test func whatStoppedCountingWithNoNames() {
        func words(_ key: String, _ label: String, _ name: String?) -> String {
            Challenge.stoppedWords(GoalStatus(stopped: ChallengeCountProblem(key: key, label: label)), trackerName: name)
        }
        #expect(words("hr", "Heart rate", "Ride") == "Heart rate is private now, so Ride doesn’t count here.")
        #expect(words("hr", "", "") == "hr is private now, so your tracker doesn’t count here.")
        #expect(words("", "", " ") == "What it counts is private now, so your tracker doesn’t count here.")
        #expect(words("", "", nil) == "What it counts is private now, so your tracker doesn’t count here.")
    }

    @Test func whatYourPrivateSpaceHolds() {
        func words(_ count: Int, _ columns: Int, _ routes: Int) -> String {
            SpacesView.personalWords(exists: true, count: count, forms: 0, columns: columns, routes: routes)
        }
        #expect(words(1, 1, 1) == "1 tracker, 1 column and routes of 1 workout" && words(4, 0, 0) == "4 trackers")
    }

    @Test func theFormsWhosePartsItKeeps() {
        let hr = #"{"key":"hr","label":"Heart rate","type":"number","visibility":"private"}"#
        func form(_ name: String, _ fields: String, routes: Bool = false, workout: Bool = true, space: String? = nil) -> TrackerRef {
            B.T("dataset", name.lowercased(), """
                {"name":"\(name)","inputMethod":"form"\(workout ? #","entryMode":"workout","sport":"run""# : ""),"fields":[\(fields)]\(routes ? #","routes":{"visibility":"private"}"# : "")}
                """, space: space)
        }
        func column(_ key: String, _ label: String?, _ visibility: String = "private") -> String {
            #"{"key":"\#(key)"\#(label.map { #","label":"\#($0)""# } ?? ""),"type":"number","visibility":"\#(visibility)"}"#
        }
        let calories = column("calories", "Calories")
        let forms = [
            form("Three", "\(hr),\(calories)", routes: true),
            form("Swims", "\(hr),\(calories),\(column("a", "A")),\(column("b", nil))", routes: true),
            form("Running", hr, routes: true),
            form("Ride", "\(hr),\(column("calories", "Calories", "unlisted"))", workout: false),
            form("Lifts", "\(hr),\(column("power", "Power"))", workout: false),
            form("Cycling", column("distance", "Distance", "public"), routes: true),
            form("Hidden", hr, workout: false, space: B.SPACE),
        ]
        let got = SpacesView.formsWithPrivateColumns(forms, spaceOf: \.space)
        #expect(got.map(\.name) == ["Cycling", "Lifts", "Ride", "Running", "Swims", "Three"])
        #expect(got.map(\.subtitle) == ["Routes", "Heart rate and Power", "Heart rate", "Heart rate and routes",
                                        "Heart rate, Calories, 2 more and routes", "Heart rate, Calories and routes"])
        #expect(got[0].columns.isEmpty && got[4].columns == ["Heart rate", "Calories", "A", "b"])
    }

    // MARK: §20.2 B

    @Test func aMeasuredChallenge() {
        let target = Self.kmTarget, most = Self.kmMost
        #expect(Self.unit(target) == ["km", "mi"])
        #expect(Self.what(target) == ["Reach 100 km", "Reach 62.14 mi"] && Self.what(most) == ["Most km", "Most mi"])
        #expect(Self.line(most) == ["Most km in October · 13 days left", "Most mi in October · 13 days left"])
        #expect(Self.note(target) == ["km", "mi"].map { "Totals in \($0), from each person’s tracker for this challenge." })
        #expect(Self.reads(target, 47600) == ["47.60", "29.58"])
        #expect(Self.field(target) == [TargetField(kind: .amount, value: 100, unit: "km", step: 0.1), TargetField(kind: .amount, value: 62.14, unit: "mi", step: 0.1)])
        #expect(Self.join(target) == [Self.joined("October km"), Self.joined("October mi")])
        #expect(G.qualifyWords(target, tracker: B.run, words: B.words, cal: B.cal)
            == "What you log in Run from October 1 counts, so you log once. It’s public and measures distance, so it qualifies.")
        #expect(Self.standing(target, 47600, of: 100_000) == ["47.60 of 100 km", "29.58 of 62.14 mi"])
        #expect(Self.standing(most, 47600) == ["47.60 km", "29.58 mi"])
        #expect(Self.together(most, [100_000, 260_500]) == ["361 km together", "224 mi together"])
        #expect(Self.gap(most, [Self.row("a", 52000), Self.row("you", 47600, you: true)]) == ["4.40 km to 1st", "2.73 mi to 1st"])
        #expect(Self.gap(most, [Self.row("you", 52000, you: true), Self.row("a", 47600)]) == ["4.40 km ahead of 2nd", "2.73 mi ahead of 2nd"])
        #expect(Self.what(Self.distField) == ["Reach 400 km", "Reach 248.55 mi"] && Self.reads(Self.distField, 47600) == ["47.6", "29.58"])
    }

    /// Nothing measured, so either system reads the same.
    @Test func whatUnitsNeverChange() {
        func same<T: Equatable>(_ got: [T], _ want: T) -> Bool { got == [want, want] }
        let runs = Self.runsMost, twelve = Self.runsTarget, moving = Self.moving, free = Self.freeKm
        #expect(same(Self.unit(runs), "") && same(Self.what(runs), "Most runs") && same(Self.line(runs), "Most runs in October · 13 days left"))
        #expect(same(Self.note(runs), "Entries, from each person’s tracker for this challenge.") && same(Self.join(runs), Self.joined("your progress")))
        #expect(G.qualifyWords(runs, tracker: B.workout("run", "run"), words: B.words, cal: B.cal)
            == "What you log in Running from October 1 counts, so you log once. It’s public and is set up the same way, so it qualifies.")
        #expect(same(Self.standing(runs, 5), "5 runs") && same(Self.together(runs, [3, 5]), "8 runs together"))
        #expect(same(Self.what(twelve), "Reach 12 runs") && same(Self.standing(twelve, 5, of: 12), "5 of 12 runs"))
        #expect(same(Self.field(twelve), TargetField(kind: .count, value: 12, unit: "runs", step: 1)))
        #expect(same(Self.what(moving), "Reach 5h") && same(Self.reads(moving, 47600), "13h 13m"))
        #expect(same(Self.note(moving), "Totals in hours and minutes, from each person’s tracker for this challenge."))
        #expect(same(Self.field(moving), TargetField(kind: .hours, value: 5, unit: "hours", step: 0.5)))
        #expect(same(Self.join(moving), Self.joined("October time")) && same(Self.standing(moving, 9000, of: 18000), "2h 30m of 5h"))
        #expect(same(Self.what(free), "Reach 100 km") && same(Self.reads(free, 47600), "47,600.0"))
        #expect(G.qualifyWords(free, tracker: B.run, words: B.words, cal: B.cal)
            == "What you log in Run from October 1 counts, so you log once. It’s public and uses km, so it qualifies.")
    }

    // MARK: §20.2 C

    @Test func whatANewChallengeCounts() {
        let run = B.T("number", "mrun", #"{"name":"Run","inputMethod":"value","unit":"m","scale":3,"dimension":"distance"}"#)
        let mine = [B.workout("wrun", "run"), run, B.lifts]
        func tracker(_ t: TrackerRef) -> ChallengeDraft {
            var d = G.emptyDraft(now: Self.noon, cal: B.cal)
            (d.source, d.trackerUri) = (.tracker, t.uri)
            return d
        }
        func amount(_ unit: String, _ scale: Double, _ dimension: String? = nil) -> ChallengeDraft {
            var d = G.emptyDraft(now: Self.noon, cal: B.cal)
            (d.source, d.kind, d.unit, d.scale, d.dimension) = (.scratch, "amount", unit, scale, dimension)
            return d
        }
        let distance = DraftMetric(substrate: .number, inputMethod: "value", unit: "m", scale: 3, dimension: "distance")
        let count = MetricTarget(unit: "", step: 1)
        struct Case { let draft: ChallengeDraft, metric: DraftMetric, first: [String], target: [MetricTarget], stored: [Int] }
        let kmTargets = [MetricTarget(unit: "km", step: 0.1, decimals: 2), MetricTarget(unit: "mi", step: 0.1, decimals: 2)]
        let cases = [
            Case(draft: tracker(mine[0]), metric: DraftMetric(substrate: .dataset, inputMethod: "form", entryMode: "workout", sport: "run"),
                 first: ["Most runs", "Most runs"], target: [count, count], stored: [10, 10]),
            Case(draft: tracker(mine[1]), metric: distance, first: ["Most km", "Most mi"], target: kmTargets, stored: [10_000_000, 16_093_440]),
            Case(draft: tracker(mine[2]), metric: DraftMetric(substrate: .dataset, inputMethod: "form"),
                 first: ["Most rows", "Most rows"], target: [count, count], stored: [10, 10]),
            Case(draft: amount("km", 0, "distance"), metric: distance, first: ["Most km", "Most mi"], target: kmTargets, stored: [10_000_000, 16_093_440]),
            Case(draft: amount("pages", 1), metric: DraftMetric(substrate: .number, inputMethod: "value", unit: "pages", scale: 1),
                 first: ["Most pages", "Most pages"], target: [MetricTarget(unit: "pages", step: 0.1), MetricTarget(unit: "pages", step: 0.1)], stored: [100, 100]),
            Case(draft: amount("kg", 0, "mass"), metric: DraftMetric(substrate: .number, inputMethod: "value", unit: "g", scale: 1, dimension: "mass"),
                 first: ["Most kg", "Most lb"], target: [MetricTarget(unit: "kg", step: 0.1, decimals: 1), MetricTarget(unit: "lb", step: 0.1, decimals: 1)],
                 stored: [100_000, 45_359]),
        ]
        for c in cases {
            let m = G.metricOf(c.draft, trackers: mine)
            #expect(m == c.metric)
            #expect(Self.both { G.winOptions(m, viewer: $0).map(\.title) } == c.first.map { [$0, "Reach a target", "Every day"] })
            #expect(Self.both { G.metricTarget(m, viewer: $0) } == c.target)
            let goals = Self.both { G.goalForWin("reach", m, target: "10", viewer: $0, locale: B.gb) }
            #expect(goals.map { $0?["targetValue"]?.intValue } == c.stored)
            #expect(goals.allSatisfy { ($0?["basis"] == "count") == (c.metric.substrate == .dataset) })
        }
        #expect(G.scratchTemplate(distance) == ["inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance"])
    }

    @Test func whatCountsFromScratch() {
        #expect(G.scratchKinds.map(\.title) == ["An amount", "A count", "Yes or no", "Time spent", "Entries"])
        #expect(G.scratchKinds.map(\.inputMethod) == [.value, .counter, .toggle, .clock, .note])
    }

    /// The offer under a typed unit.
    @Test func aUnitItKnows() {
        let known: [(String, MeasureDimension, MeasureUnit)] = [
            ("km", .distance, .km), ("mi", .distance, .mi), ("miles", .distance, .mi), ("m", .distance, .m),
            ("kg", .mass, .kg), ("lbs", .mass, .lb), ("°C", .temperature, .celsius),
        ]
        for (typed, dimension, unit) in known {
            #expect(Units.recogniseUnit(typed) == RecognisedUnit(dimension: dimension, unit: unit), "\(typed)")
        }
        for typed in ["10 km", "pages", "steps"] { #expect(Units.recogniseUnit(typed) == nil, "\(typed)") }
    }

    // MARK: §20.2 D

    static func discovered(_ t: TrackerRef) -> DiscoveryRow {
        DiscoveryRow(uri: t.uri, did: B.MIRA, kind: t.substrate?.rawValue ?? "", name: t.tracker.name, record: t.value)
    }

    static func tile(_ t: TrackerRef, _ values: [String], partial: Bool = false) -> [String] {
        let entries = values.enumerated().map { B.E(t, "e\($0.offset)", $0.element) }
        return both { viewer in
            let tile = P.trackerTile(discovered(t), entries: entries, now: noon, partial: partial, dates: Dates(cal: B.cal, words: gb), locale: B.gb, viewer: viewer)
            return "\(tile.value ?? "") \(tile.unit) \(tile.note)"
        }
    }

    static func rows(_ fields: String...) -> [String] {
        fields.enumerated().map { #"{"date":"2026-10-1\#($0.offset + 3)","fields":[\#($0.element)]}"# }
    }

    static func meters(_ n: Int) -> String { #"{"key":"distance","value":\#(n)}"# }

    @Test func someonesTiles() {
        let far = Self.rows(Self.meters(10_200_000), Self.meters(7_100_000), Self.meters(10_200_000))
        let run = B.T("dataset", "run", B.workout("run", "run").value, did: B.MIRA)
        #expect(Self.tile(run, far) == ["27.5 km this week", "17.09 mi this week"])
        #expect(Self.tile(run, far, partial: true) == ["27.5 km lately", "17.09 mi lately"])
        let hidden = B.with(run, ["fields": B.columns("run", ["distance": ["visibility": "unlisted"]])])
        #expect(Self.tile(hidden, far) == ["3 runs this week", "3 runs this week"])
        #expect(Self.tile(run, Self.rows(#"{"key":"moving","value":1800}"#)) == ["1 run this week", "1 run this week"])
        let swim = B.T("dataset", "swim", B.workout("swim", "swim").value, did: B.MIRA)
        #expect(Self.tile(swim, Self.rows(Self.meters(1_500_000))) == ["1,500 m this week", "1,640 yd this week"])
        let amount = B.T("number", "run", """
            {"name":"Run","inputMethod":"value","unit":"m","scale":3,"dimension":"distance",
             "goal":{"type":"reach","aggregation":"sum","period":"week","targetValue":20000000}}
            """, did: B.MIRA)
        #expect(Self.tile(amount, [#"{"date":"2026-10-13","value":5230000}"#, #"{"date":"2026-10-15","value":10000000}"#])
            == ["15.23 km this week", "9.46 mi this week"])
        #expect(Self.both { P.discoverLine(Self.discovered(amount), locale: B.gb, viewer: $0) }
            == ["An amount · 20 km a week", "An amount · 12.43 mi a week"])
        #expect(P.discoverKinds.map(\.label) == ["Any kind", "Yes or no", "A count", "An amount", "A rating", "Time spent", "Notes",
                                                 "A form", "A workout", "A project", "A game"])
        // A row counts as an entry here, though its tile says runs (13 §19.1 item 27).
        let thrice = B.with(run, ["goal": ["type": "reach", "basis": "count", "aggregation": "sum", "period": "week", "targetValue": 3]])
        #expect(Self.both { P.discoverLine(Self.discovered(thrice), locale: B.gb, viewer: $0) } == Array(repeating: "A workout · 3 entries a week", count: 2))
        let form = Self.discovered(B.lifts)
        #expect(P.matchesKind(form, kind: "dataset") && !P.matchesKind(form, kind: "workout"))
    }
}
