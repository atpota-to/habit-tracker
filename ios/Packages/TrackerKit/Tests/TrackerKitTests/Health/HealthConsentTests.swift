import Foundation
import Testing
import TrackerKit

// 25 §9.6's vectors for the Health opt-in, in the suites 00 §4.6 names.
// The web has no such feature, so no row here comes from a JS run: the
// expectations are the spec's tables, copied row for row, and beside them
// the cases the tables leave to the prose of 25 §2.3, §2.5, §5.2, §9.2 and
// §9.4.
//
// Environment (25 §9.6): today is 2026-10-20 and
// `flags = HealthFlags(copying: true, minimumWordsVersion: 1)`. Nothing in
// these three suites reads a clock or a locale.

// MARK: - HealthPolicyTests

/// The allow-list, what follows from it, and the presets (25 §2.3, §2.5).
@Suite struct HealthPolicyTests {
    static let copying = HealthFlags(copying: true, minimumWordsVersion: 1)

    /// 25 §2.3's first row, exactly.
    static let everyday: Set<String> = [
        "steps", "walkingRunningDistance", "activeEnergy", "exerciseMinutes", "standHours", "flightsClimbed", "bodyMass",
        "bodyFat", "sleep", "mindfulSession", "workout", "water", "caffeine", "toothbrushing",
    ]

    /// 25 §2.3's second row: the ids it names, and "every other id".
    static let sensitive = [
        "stateOfMind", "menstrualFlow", "menopausalState", "restingHeartRate", "hrvSDNN", "hrvRMSSD", "bloodPressure",
        "alcoholicDrinks", "bleedingAfterMenopause", "medications", "sexualActivity",
    ]

    /// 25 §2.3 "Save to Apple Health": the everyday metrics 20 §4 has share
    /// types for.
    static let saved: Set<String> = ["bodyMass", "bodyFat", "mindfulSession", "workout", "water", "caffeine", "toothbrushing"]

    @Test func theAllowListIsTheSpecs() {
        #expect(HealthPolicy.everydayMetrics == Self.everyday)
        #expect(HealthPolicy.everydayMetrics.count == 14)
        // Each is an id of the catalog: a misspelt one would let nothing through and say nothing.
        for id in HealthPolicy.everydayMetrics {
            #expect(HealthMetric(rawValue: id) != nil, "\(id)")
        }
    }

    @Test func everyMetricHasItsTier() {
        for id in Self.everyday {
            #expect(HealthPolicy.tier(of: id) == .everyday, "\(id)")
            #expect(HealthPolicy.linkLivesInRecord(id), "\(id)")
            #expect(HealthPolicy.mayCopy(id, flags: Self.copying), "\(id)")
        }
        for id in Self.sensitive {
            #expect(HealthPolicy.tier(of: id) == .sensitive, "\(id)")
            #expect(!HealthPolicy.linkLivesInRecord(id), "\(id)")
            #expect(!HealthPolicy.mayCopy(id, flags: Self.copying), "\(id)")
            #expect(!HealthPolicy.maySave(id), "\(id)")
        }
        // The catalog has no third kind: each of 20 §4's ids is in one row or the other.
        for metric in HealthMetric.allCases {
            let expected: HealthTier = Self.everyday.contains(metric.rawValue) ? .everyday : .sensitive
            #expect(HealthPolicy.tier(of: metric.rawValue) == expected, "\(metric.rawValue)")
            #expect(expected == .everyday || Self.sensitive.contains(metric.rawValue), "\(metric.rawValue)")
        }
    }

    /// Fail-safe: a string that is not exactly an everyday id is sensitive.
    @Test func whatIsNotOnTheListIsSensitive() {
        let strangers = [
            "", " ", "Steps", "STEPS", "steps ", " steps", "steps\n", "steps\u{0}", "step", "stepss", "st\u{E9}ps",
            "water,steps", "everyday", "sensitive", "to.atpota.tracker.steps", "HKQuantityTypeIdentifierStepCount",
        ]
        for id in strangers {
            #expect(HealthPolicy.tier(of: id) == .sensitive, "\(id.debugDescription)")
            #expect(!HealthPolicy.mayCopy(id, flags: Self.copying), "\(id.debugDescription)")
            #expect(!HealthPolicy.maySave(id), "\(id.debugDescription)")
            #expect(!HealthPolicy.linkLivesInRecord(id), "\(id.debugDescription)")
        }
    }

    @Test func copyingNeedsTheFlag() {
        let off = HealthFlags(copying: false, minimumWordsVersion: 1)
        for id in Self.everyday {
            #expect(!HealthPolicy.mayCopy(id, flags: off), "\(id)")
        }
        // The words version is the gate's to read, not this function's.
        #expect(HealthPolicy.mayCopy("steps", flags: HealthFlags(copying: true, minimumWordsVersion: 99)))
        #expect(HealthFlags(copying: true, minimumWordsVersion: 1) == Self.copying)
        #expect(HealthFlags(copying: true, minimumWordsVersion: 2) != Self.copying)
    }

    /// 25 §2.3: saved "where 20 §4 has share types", and a sensitive type
    /// never, though HealthKit could take five of them.
    @Test func whatMayBeSaved() {
        for metric in HealthMetric.allCases {
            #expect(HealthPolicy.maySave(metric.rawValue) == Self.saved.contains(metric.rawValue), "\(metric.rawValue)")
        }
        let writableAndSensitive = HealthMetric.allCases.filter { $0.isWritable && !HealthPolicy.maySave($0.rawValue) }
        #expect(Set(writableAndSensitive.map(\.rawValue)) == [
            "bloodPressure", "alcoholicDrinks", "stateOfMind", "menstrualFlow", "menopausalState",
        ])
    }

    @Test func theTiersRawValues() {
        #expect(HealthTier.everyday.rawValue == "everyday" && HealthTier.sensitive.rawValue == "sensitive")
        #expect(HealthPresetGroup.allCases.map(\.rawValue) == [
            "activity", "body", "sleepAndMindfulness", "workouts", "foodAndDrink", "selfCare", "keptHere",
        ])
    }

    // MARK: The presets

    /// One row of 25 §2.5's table: preset id, metric, group, and whether
    /// the id column marks it `(event)`.
    struct Row {
        let id: String
        let metric: String
        let group: HealthPresetGroup
        var isEvent = false

        init(_ id: String, _ metric: String, _ group: HealthPresetGroup, isEvent: Bool = false) {
            self.id = id
            self.metric = metric
            self.group = group
            self.isEvent = isEvent
        }
    }

    static let table: [Row] = [
        Row("steps", "steps", .activity),
        Row("distance", "walkingRunningDistance", .activity),
        Row("activeEnergy", "activeEnergy", .activity),
        Row("exerciseMinutes", "exerciseMinutes", .activity),
        Row("standHours", "standHours", .activity),
        Row("flights", "flightsClimbed", .activity),
        Row("weight", "bodyMass", .body),
        Row("bodyFat", "bodyFat", .body),
        Row("sleep", "sleep", .sleepAndMindfulness),
        Row("mindfulMinutes", "mindfulSession", .sleepAndMindfulness),
        Row("meditated", "mindfulSession", .sleepAndMindfulness),
        Row("mindfulSessions", "mindfulSession", .sleepAndMindfulness, isEvent: true),
        Row("workouts", "workout", .workouts, isEvent: true),
        Row("workedOut", "workout", .workouts),
        Row("water", "water", .foodAndDrink),
        Row("caffeine", "caffeine", .foodAndDrink),
        Row("brushedTeeth", "toothbrushing", .selfCare),
        Row("stateOfMind", "stateOfMind", .keptHere),
        Row("menstrualFlow", "menstrualFlow", .keptHere),
        Row("menopause", "menopausalState", .keptHere),
        Row("restingHeartRate", "restingHeartRate", .keptHere),
        Row("hrv", "hrvSDNN", .keptHere),
        Row("bloodPressure", "bloodPressure", .keptHere),
        Row("alcoholicDrinks", "alcoholicDrinks", .keptHere),
    ]

    @Test func everyRowOfThePresetTable() throws {
        #expect(HealthPresets.all.count == 24)
        #expect(HealthPresets.all.map(\.id) == Self.table.map(\.id))
        for row in Self.table {
            let preset = try #require(HealthPresets.preset(row.id), "\(row.id)")
            #expect(preset.id == row.id)
            #expect(preset.metric == row.metric, "\(row.id)")
            #expect(preset.group == row.group, "\(row.id)")
            #expect(preset.isEvent == row.isEvent, "\(row.id)")
        }
        #expect(Set(HealthPresets.all.map(\.id)).count == 24)
        // The groups come in the picker's order, each in one run.
        var groups: [HealthPresetGroup] = []
        for preset in HealthPresets.all where groups.last != preset.group { groups.append(preset.group) }
        #expect(groups == HealthPresetGroup.allCases)
    }

    /// The last heading holds the sensitive tier and nothing else, and each
    /// preset has its row of `HealthMapping` (25 §11.2), in the same order.
    @Test func thePresetsLineUpWithTheTierAndTheMapping() throws {
        #expect(HealthMapping.all.map(\.id) == HealthPresets.all.map(\.id))
        for preset in HealthPresets.all {
            #expect((preset.group == .keptHere) == (HealthPolicy.tier(of: preset.metric) == .sensitive), "\(preset.id)")
            let row = try #require(HealthMapping.row(preset.id), "\(preset.id)")
            #expect(row.metric.rawValue == preset.metric, "\(preset.id)")
            // A preset the person may save is one the policy lets save.
            #expect(!row.canSave || HealthPolicy.maySave(preset.metric), "\(preset.id)")
            // The two timed presets are the ones on the time substrate.
            #expect(preset.isEvent == (row.substrate == .time), "\(preset.id)")
        }
    }

    @Test func aPresetByItsID() {
        #expect(HealthPresets.preset("weight")?.metric == "bodyMass")
        for id in ["", "Weight", "bodyMass", "weight ", "hrvRMSSD", "symptoms"] {
            #expect(HealthPresets.preset(id) == nil, "\(id.debugDescription)")
        }
    }

    /// 25 §3.1 and §9.4: steps, sleep, meditation → meditated, weight. The
    /// other keys are `firstRunIdeas.js`'s.
    @Test func firstRunsPresets() {
        #expect(HealthPresets.firstRun(ideaKey: "steps")?.id == "steps")
        #expect(HealthPresets.firstRun(ideaKey: "sleep")?.id == "sleep")
        #expect(HealthPresets.firstRun(ideaKey: "meditation")?.id == "meditated")
        #expect(HealthPresets.firstRun(ideaKey: "weight")?.id == "weight")
        for key in ["running", "water", "mood", "reading", "workouts", "journal", "stretching", "coffee", "", "Steps",
                    "idea:steps", "meditated", "bodyMass"] {
            #expect(HealthPresets.firstRun(ideaKey: key) == nil, "\(key.debugDescription)")
        }
        // First run asks for no destination and saves nothing: each is an everyday type that reads.
        for key in ["steps", "sleep", "meditation", "weight"] {
            let preset = HealthPresets.firstRun(ideaKey: key)
            #expect(preset.map { HealthPolicy.tier(of: $0.metric) } == .everyday, "\(key)")
            #expect(preset.flatMap { HealthMapping.row($0.id) }?.directions.contains(.read) == true, "\(key)")
        }
    }

    // MARK: Candidates

    static func tracker(_ substrate: Substrate, _ value: JSONObject) -> TrackerRef {
        let collection = substrate.collection.nsid
        return RepoRecord(uri: "at://did:plc:abc/\(collection)/3l2x", rkey: "3l2x", collection: collection, value: value)
    }

    static func candidates(_ substrate: Substrate, _ value: JSONObject) -> [String] {
        HealthPresets.candidates(for: tracker(substrate, value)).map(\.id)
    }

    /// First run's four ideas, as `firstRunIdeas.js` makes them, each fit
    /// the preset first run offers for them.
    @Test func firstRunsIdeasAreCandidatesForTheirPresets() {
        let ideas: [(key: String, value: JSONObject)] = [
            ("steps", ["name": "Steps", "inputMethod": "value", "unit": "steps"]),
            ("sleep", ["name": "Sleep", "inputMethod": "value", "unit": "hrs", "scale": 1]),
            ("meditation", ["name": "Meditation", "inputMethod": "toggle"]),
            ("weight", ["name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1]),
        ]
        for (key, value) in ideas {
            let preset = HealthPresets.firstRun(ideaKey: key)
            #expect(preset.map { HealthPresets.candidates(for: Self.tracker(.number, value)).contains($0) } == true, "\(key)")
        }
    }

    @Test func candidatesGoByTheUnit() {
        func number(_ input: String, _ unit: String?) -> [String] {
            var value: JSONObject = ["name": "A tracker", "inputMethod": .string(input)]
            if let unit { value["unit"] = .string(unit) }
            return Self.candidates(.number, value)
        }
        #expect(number("value", "mL") == ["water"])
        #expect(number("value", "ml") == ["water"] && number("value", " ML ") == ["water"])
        #expect(number("value", "fl oz") == ["water"])
        // 20 §9: water can be counted in cups, though not by a whole-number counter (250 mL would be 1, 100 mL 0).
        #expect(number("counter", "cups") == [])
        func cups(_ input: String, scale: JSONValue) -> [String] {
            Self.candidates(.number, ["name": "A tracker", "inputMethod": .string(input), "unit": "cups", "scale": scale])
        }
        #expect(cups("counter", scale: 0) == [] && cups("value", scale: 0) == [])
        #expect(cups("counter", scale: 1) == ["water"] && cups("value", scale: 2) == ["water"])
        #expect(cups("value", scale: 1.9) == ["water"] && cups("value", scale: 0.9) == [] && cups("value", scale: "1") == [])
        // Offered units are taken at any scale: the tracker keeps its own.
        #expect(Self.candidates(.number, ["inputMethod": "value", "unit": "fl oz", "scale": 0]) == ["water"])
        #expect(Self.candidates(.number, ["inputMethod": "value", "unit": "kg", "scale": 0]) == ["weight"])
        #expect(number("value", "kg") == ["weight"] && number("value", "lb") == ["weight"])
        #expect(number("value", "km") == ["distance"] && number("value", "mi") == ["distance"])
        #expect(number("value", "steps") == ["steps"] && number("counter", "steps") == ["steps"])
        #expect(number("value", "kcal") == ["activeEnergy"])
        #expect(number("value", "min") == ["exerciseMinutes", "mindfulMinutes"])
        #expect(number("value", "hrs") == ["standHours", "sleep"] && number("value", "hours") == ["standHours", "sleep"])
        #expect(number("counter", "flights") == ["flights"])
        #expect(number("value", "%") == ["bodyFat"])
        #expect(number("value", "mg") == ["caffeine"])
        #expect(number("value", "bpm") == ["restingHeartRate"])
        #expect(number("value", "ms") == ["hrv"])
        #expect(number("counter", "drinks") == ["alcoholicDrinks"])
        // 25 §5.2: the unit cannot map. Water in glasses is nothing Apple Health counts.
        #expect(number("counter", "glasses") == [])
        #expect(number("value", "words") == [] && number("value", "$") == [] && number("value", "mm") == [])
        // A number with no unit is none of the rows that count in one.
        #expect(number("value", nil) == [] && number("value", "") == [])
        // A row with no unit takes a tracker with none.
        #expect(number("toggle", nil) == ["meditated", "workedOut", "brushedTeeth"])
        #expect(number("toggle", "  ") == ["meditated", "workedOut", "brushedTeeth"])
        #expect(number("toggle", "times") == [])
        #expect(number("counter", nil) == ["brushedTeeth"])
        #expect(number("rating", nil) == ["stateOfMind"])
        #expect(number("rating", "stars") == [])
        #expect(number("timer", nil) == [] && number("dial", nil) == [])
    }

    @Test func candidatesOfTheOtherSubstrates() {
        #expect(Self.candidates(.time, ["name": "Sitting", "categories": ["Morning"]]) == ["mindfulSessions", "workouts"])
        #expect(Self.candidates(.project, ["name": "Kitchen"]) == [])
        #expect(Self.candidates(.game, ["name": "Darts"]) == [])
        #expect(Self.candidates(.list, ["name": "Journal", "inputMethod": "composer"]) == [])
        #expect(Self.candidates(.list, ["name": "Notes", "inputMethod": "note"]) == [])

        // A choice list needs the row's words, every one of them, as they are written.
        func list(_ words: [JSONValue]) -> [String] {
            Self.candidates(.list, ["name": "A list", "inputMethod": "choice", "vocabulary": .array(words)])
        }
        #expect(list(["none", "light", "medium", "heavy", "unspecified"]) == ["menstrualFlow"])
        #expect(list(["heavy", "unspecified", "spotting", "none", "light", "medium"]) == ["menstrualFlow"])
        #expect(list(["perimenopause", "menopause", "none"]) == ["menopause"])
        #expect(list(["none", "light", "medium", "heavy"]) == [])
        #expect(list(["None", "Light", "Medium", "Heavy", "Unspecified"]) == [])
        #expect(list(["red", "white"]) == [] && list([]) == [])
        #expect(Self.candidates(.list, ["name": "No words", "inputMethod": "choice"]) == [])
        #expect(list(["none", "light", "medium", "heavy", "unspecified", "perimenopause", "menopause"]) == ["menstrualFlow", "menopause"])

        // A form needs the row's columns, as numbers, in its unit or in none.
        func form(_ fields: [JSONValue]) -> [String] {
            Self.candidates(.dataset, ["name": "A form", "fields": .array(fields)])
        }
        #expect(form([["key": "systolic", "type": "number"], ["key": "diastolic", "type": "number"]]) == ["bloodPressure"])
        #expect(form([["key": "diastolic", "type": "number", "unit": "mmHg"], ["key": "pulse", "type": "number"],
                      ["key": "systolic", "unit": "mmhg"]]) == ["bloodPressure"])
        #expect(form([["key": "systolic", "type": "number"]]) == [])
        #expect(form([["key": "systolic", "type": "text"], ["key": "diastolic", "type": "number"]]) == [])
        #expect(form([["key": "systolic", "type": "gauge"], ["key": "diastolic", "type": "number"]]) == [])
        #expect(form([["key": "systolic", "type": "number", "unit": "kPa"], ["key": "diastolic", "type": "number"]]) == [])
        #expect(form([["key": "Systolic", "type": "number"], ["key": "diastolic", "type": "number"]]) == [])
        #expect(form([]) == [] && Self.candidates(.dataset, ["name": "No columns"]) == [])
    }

    /// 20 §10: a Health link and a connection exclude each other
    /// (connection.js#hasConnection: `!!tracker?.value?.connection?.collection`).
    @Test func aConnectedTrackerHasNoCandidates() {
        func steps(_ connection: JSONValue?) -> [String] {
            var value: JSONObject = ["name": "Steps", "inputMethod": "value", "unit": "steps"]
            if let connection { value["connection"] = connection }
            return Self.candidates(.number, value)
        }
        #expect(steps(nil) == ["steps"])
        #expect(steps(["collection": "app.bsky.feed.post", "metric": "count"]) == [])
        #expect(steps(["collection": 1]) == [])                    // truthy, whatever it is
        // No connection as the JS reads it: no collection, or a falsy one.
        #expect(steps(["metric": "count"]) == ["steps"])
        #expect(steps(["collection": ""]) == ["steps"])
        #expect(steps(["collection": .null]) == ["steps"])
        #expect(steps(.null) == ["steps"] && steps("app.bsky.feed.post") == ["steps"] && steps([]) == ["steps"])
    }

    /// Every preset of the web's catalogue (`onboardingPresets.js`, as the
    /// package ships it), made a tracker: the ones Apple Health could fill
    /// in, by shape alone. Water counts glasses there and has none; Coffee
    /// counts whole cups, which cannot hold Apple Health's water (20 §9), so
    /// it has none either.
    @Test func candidatesForTheWebsPresets() throws {
        let url = try #require(TrackerKitResource.onboardingPresets.url)
        let presets = try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue?["presets"]?.objectValue)
        #expect(presets.count == 70)
        var found: [String: [String]] = [:]
        for (id, preset) in presets {
            let value = try #require(preset.objectValue, "\(id)")
            let substrate = try #require(value["substrate"]?.stringValue.flatMap(Substrate.init(rawValue:)), "\(id)")
            let ids = Self.candidates(substrate, value)
            if !ids.isEmpty { found[id] = ids }
        }
        let yesOrNo = ["meditated", "workedOut", "brushedTeeth"]
        let hours = ["standHours", "sleep"]
        let timed = ["mindfulSessions", "workouts"]
        let expected: [String: [String]] = [
            "gen-sleep": hours, "gen-mood": ["stateOfMind"], "gen-meditate": yesOrNo, "gen-steps": ["steps"],
            "farmer-chores": yesOrNo, "farmer-harvest": ["weight"], "gardener-water": yesOrNo, "gardener-harvest": ["weight"],
            "writer-daily": yesOrNo, "artist-sketch": yesOrNo, "artist-hours": hours, "engineer-ship": yesOrNo,
            "engineer-focus": hours, "parent-read": yesOrNo, "parent-dinner": yesOrNo, "athlete-workout": yesOrNo,
            "athlete-run": ["distance"], "athlete-rhr": ["restingHeartRate"], "student-study": yesOrNo, "student-hours": hours,
            "musician-practice": yesOrNo, "musician-minutes": ["exerciseMinutes", "mindfulMinutes"], "cook-home": yesOrNo,
            "reader-daily": yesOrNo, "reader-timer": timed, "games-playtime": timed,
            "athlete-timer": timed, "musician-timer": timed, "engineer-focus-timer": timed,
        ]
        #expect(found == expected)
        for id in Set(found.keys).symmetricDifference(expected.keys).sorted() {
            Issue.record("\(id): \(found[id] ?? []) and not \(expected[id] ?? [])")
        }
    }
}

// MARK: - HealthGateTests

/// The gate (25 §9.4): the publish, save and read vectors, the hold order
/// they stand for, the states, and the two questions for posts and glance
/// surfaces.
@Suite struct HealthGateTests {
    /// Everything a gate function takes. `b` is 25 §9.6's base case **B**.
    struct Case {
        var link: HealthLink?
        var source: HealthLinkSource?
        var entry: HealthDeviceEntry?
        var tracker = HealthTrackerFacts(uri: "at://did:plc:abc/to.atpota.tracker.number/3l2x", exists: true, archived: false,
                                         repo: .publicRepo, hasManualEntries: false, copiedCount: 0)
        var flags = HealthFlags(copying: true, minimumWordsVersion: 1)
        var day = "2026-10-20"
        var mode = PublishMode.forward
        var isAuto = false
        var facts = HealthDeviceFacts(available: true, request: .unnecessary, save: .notApplicable, hasFigures: true, device: .iPhone)
        var offer = HealthOffer.noOffer

        /// **B**: record link `{metric: steps, direction: read, publish:
        /// true, publishFrom: "2026-10-20"}`, tracker `{exists, not
        /// archived, repo: publicRepo}`, entry `{syncHere: true, receipt:
        /// {wordsVersion: 1, copy: {from: "2026-10-20", copyPast: false,
        /// wordsVersion: 1, repo: publicRepo}}}`.
        static var b: Case {
            Case(
                link: HealthLink(raw: ["metric": "steps", "direction": "read", "publish": true, "publishFrom": "2026-10-20"]),
                source: .record,
                entry: HealthDeviceEntry(syncHere: true, receipt: HealthReceipt(wordsVersion: 1, copy: CopyConsent(
                    confirmedAt: "2026-10-20T09:12:01.000Z", wordsVersion: 1, from: "2026-10-20", copyPast: false,
                    repo: .publicRepo, origin: .settings))))
        }

        /// The save gate's base: link `{metric: water, direction: both}`,
        /// record, synced here, status `allowed`, `isAuto: false`.
        static var saving: Case {
            var c = Case(link: HealthLink(raw: ["metric": "water", "direction": "both"]), source: .record,
                         entry: HealthDeviceEntry(syncHere: true))
            c.facts.save = .allowed
            return c
        }

        /// The copy consent of the entry's receipt.
        var copy: CopyConsent? {
            get { entry?.receipt?.copy }
            set { entry?.receipt?.copy = newValue }
        }

        func with(_ change: (inout Case) -> Void) -> Case {
            var changed = self
            change(&changed)
            return changed
        }

        func publish() -> PublishDecision {
            HealthGate.publish(link: link, source: source, entry: entry, tracker: tracker, day: day, mode: mode, flags: flags)
        }

        func save() -> SaveDecision {
            HealthGate.save(link: link, source: source, entry: entry, tracker: tracker, isAuto: isAuto, status: facts.save)
        }

        func read() -> ReadDecision {
            HealthGate.read(link: link, source: source, entry: entry, tracker: tracker, available: facts.available, flags: flags)
        }

        func state() -> HealthLinkState {
            HealthGate.state(link: link, source: source, entry: entry, tracker: tracker, facts: facts, offer: offer, flags: flags)
        }
    }

    typealias Change = (inout Case) -> Void

    /// P3: a day before the consent day, asked by the copy-past job, with a
    /// consent that took the days from 12 March.
    static var p3: Case {
        Case.b.with {
            $0.day = "2026-10-19"
            $0.mode = .copyPast
            $0.copy?.copyPast = true
            $0.copy?.pastFrom = "2026-03-12"
        }
    }

    // MARK: Publish

    @Test func publishVectors() {
        let rows: [(id: String, input: Case, expected: PublishDecision)] = [
            ("P1", Case.b, .publish(backfill: false)),
            ("P2", Case.b.with { $0.day = "2026-10-19" }, .hold(.beforeFrom)),
            ("P3", Self.p3, .publish(backfill: true)),
            ("P4", Case.b.with { $0.day = "2026-10-19"; $0.mode = .copyPast; $0.copy?.copyPast = false }, .hold(.beforeFrom)),
            ("P5", Case.b.with { $0.link?.publish = false }, .hold(.deviceOnly)),
            ("P6", Case.b.with { $0.link?.metric = "stateOfMind"; $0.source = .device; $0.entry?.receipt = nil }, .hold(.sensitive)),
            ("P7", Case.b.with { $0.link?.metric = "bleedingAfterMenopause" }, .hold(.sensitive)),
            ("P8", Case.b.with { $0.entry = nil }, .hold(.notSyncedHere)),
            ("P9", Case.b.with { $0.copy = nil }, .hold(.noConsentHere)),
            ("P10", Case.b.with { $0.copy?.wordsVersion = 0 }, .hold(.staleConsent)),
            ("P11", Case.b.with { $0.flags.copying = false }, .hold(.copyingOff)),
            ("P12", Case.b.with { $0.tracker.archived = true }, .hold(.archived)),
            ("P13", Case.b.with { $0.copy?.repo = .personalSpace }, .hold(.repoChanged)),
            ("P14", Case.b.with { $0.link?.direction = .write }, .hold(.noRead)),
            ("P15", Case.b.with { $0.link = nil }, .hold(.notLinked)),
            ("P16", Case.b.with { $0.link?.direction = .both; $0.day = "2026-10-21" }, .publish(backfill: false)),
            ("P17", Case.b.with { $0.link?.publishFrom = "2026-11-01"; $0.day = "2026-11-02" }, .hold(.staleConsent)),
            ("P18", Self.p3.with { $0.day = "2026-03-11" }, .hold(.beforeFrom)),
            ("P19", Self.p3.with { $0.copy?.pastFrom = nil }, .hold(.beforeFrom)),
            ("P20", Case.b.with {
                $0.copy = CopyConsent(confirmedAt: "2026-10-20T09:12:01.000Z", wordsVersion: 1, from: "2026-10-20", copyPast: true,
                                      pastFrom: "2026-10-01", repo: .publicRepo, origin: .challengeJoin)
                $0.day = "2026-10-05"
                $0.mode = .copyPast
            }, .publish(backfill: true)),
        ]
        #expect(rows.count == 20)
        for row in rows {
            #expect(row.input.publish() == row.expected, "\(row.id)")
        }
    }

    /// 25 §9.4: "first hold wins; this order is the contract". Each hold
    /// alone, each before every later one, and each with all the later ones
    /// at once.
    @Test func theFirstHoldWinsInPublish() {
        let holds: [(reason: HoldReason, wrong: Change)] = [
            (.notLinked, { $0.link = nil }),
            (.noRead, { $0.link?.direction = .write }),
            (.notLinked, { $0.tracker.exists = false }),
            (.archived, { $0.tracker.archived = true }),
            (.sensitive, { $0.link?.metric = "stateOfMind" }),
            (.copyingOff, { $0.flags.copying = false }),
            (.deviceOnly, { $0.link?.publish = false }),
            (.notSyncedHere, { $0.entry?.syncHere = false }),
            (.noConsentHere, { $0.copy = nil }),
            (.staleConsent, { $0.copy?.wordsVersion = 0 }),
            (.repoChanged, { $0.copy?.repo = .groupSpace }),
            (.beforeFrom, { $0.day = "2026-10-19" }),
        ]
        for first in holds.indices {
            let reason = holds[first].reason
            #expect(Case.b.with(holds[first].wrong).publish() == .hold(reason), "\(first) alone")
            // The later ones are put wrong first, so the earlier one finds what it changes.
            var all = Case.b
            for later in holds.indices.reversed() where later > first {
                #expect(Case.b.with(holds[later].wrong).with(holds[first].wrong).publish() == .hold(reason), "\(first) before \(later)")
                holds[later].wrong(&all)
            }
            holds[first].wrong(&all)
            #expect(all.publish() == .hold(reason), "\(first) before all")
        }
        // Whichever mode asks.
        for first in holds.indices.dropLast() {
            #expect(Case.b.with(holds[first].wrong).with { $0.mode = .copyPast }.publish() == .hold(holds[first].reason), "\(first)")
        }
    }

    /// The other ways each hold comes about.
    @Test func theOtherWaysToAHold() {
        // A link that reads nothing: no direction, or one this build does not know.
        #expect(Case.b.with { $0.link?.direction = nil }.publish() == .hold(.noRead))
        #expect(Case.b.with { $0.link?.raw["direction"] = "sideways" }.publish() == .hold(.noRead))
        #expect(Case.b.with { $0.link = HealthLink() }.publish() == .hold(.noRead))
        // Sensitive: a link held on the device whatever its metric, a link with no metric, one whose source is not known.
        #expect(Case.b.with { $0.source = .device }.publish() == .hold(.sensitive))
        #expect(Case.b.with { $0.source = nil }.publish() == .hold(.sensitive))
        #expect(Case.b.with { $0.link?.metric = nil }.publish() == .hold(.sensitive))
        #expect(Case.b.with { $0.link?.raw["metric"] = 7 }.publish() == .hold(.sensitive))
        for metric in ["stateOfMind", "menstrualFlow", "menopausalState", "restingHeartRate", "hrvSDNN", "hrvRMSSD", "bloodPressure",
                       "alcoholicDrinks", "Steps", ""] {
            #expect(Case.b.with { $0.link?.metric = metric }.publish() == .hold(.sensitive), "\(metric.debugDescription)")
        }
        // Device only: anything but `true` in the record.
        #expect(Case.b.with { $0.link?.publish = nil }.publish() == .hold(.deviceOnly))
        #expect(Case.b.with { $0.link?.raw["publish"] = "true" }.publish() == .hold(.deviceOnly))
        #expect(Case.b.with { $0.link?.raw["publish"] = 1 }.publish() == .hold(.deviceOnly))
        // No consent here: no receipt at all.
        #expect(Case.b.with { $0.entry?.receipt = nil }.publish() == .hold(.noConsentHere))
        // Stale: the words changed meaning since.
        #expect(Case.b.with { $0.flags.minimumWordsVersion = 2 }.publish() == .hold(.staleConsent))
        #expect(Case.b.with { $0.flags.minimumWordsVersion = 2; $0.copy?.wordsVersion = 2 }.publish() == .publish(backfill: false))
        #expect(Case.b.with { $0.flags.minimumWordsVersion = 0; $0.copy?.wordsVersion = 0 }.publish() == .publish(backfill: false))
        // The repo: each kind against each other.
        for consented in [HealthRepo.publicRepo, .personalSpace, .groupSpace] {
            for actual in [HealthRepo.publicRepo, .personalSpace, .groupSpace] {
                let decision = Case.b.with { $0.copy?.repo = consented; $0.tracker.repo = actual }.publish()
                #expect(decision == (consented == actual ? .publish(backfill: false) : .hold(.repoChanged)), "\(consented) \(actual)")
            }
        }
    }

    /// Every everyday metric is copied on the same terms: B with each.
    @Test func everyEverydayMetricPublishes() {
        for metric in HealthPolicy.everydayMetrics {
            #expect(Case.b.with { $0.link?.metric = metric }.publish() == .publish(backfill: false), "\(metric)")
        }
    }

    /// 25 §9.3, §9.4: the record's `publishFrom` is the consent day of the
    /// device that turned copying on. A device that took over later copies
    /// from its own, later, consent day; a consent from before it is stale.
    @Test func theConsentDayAgainstTheRecords() {
        func decision(publishFrom: JSONValue?, from: String, day: String) -> PublishDecision {
            Case.b.with {
                $0.link?.raw["publishFrom"] = publishFrom
                $0.copy?.from = from
                $0.day = day
            }.publish()
        }
        // The same day: this device turned it on.
        #expect(decision(publishFrom: "2026-10-20", from: "2026-10-20", day: "2026-10-20") == .publish(backfill: false))
        // A take-over on the 25th: copies from the 25th, holds the days the other device copied.
        #expect(decision(publishFrom: "2026-10-20", from: "2026-10-25", day: "2026-10-25") == .publish(backfill: false))
        #expect(decision(publishFrom: "2026-10-20", from: "2026-10-25", day: "2026-10-24") == .hold(.beforeFrom))
        // Turned off and on again a day later, elsewhere.
        #expect(decision(publishFrom: "2026-10-21", from: "2026-10-20", day: "2026-10-22") == .hold(.staleConsent))
        // A record that copies and says no day (an older build, a hand edit): nothing makes the consent stale.
        #expect(decision(publishFrom: nil, from: "2026-10-20", day: "2026-10-20") == .publish(backfill: false))
        // A record that holds something there that is no day: nothing says the consent is recent enough.
        let odd: [JSONValue] = ["", "soon", "2026-10", "2026-10-2", "20261020", 20_261_020, .null, true, ["2026-10-20"]]
        for value in odd {
            #expect(decision(publishFrom: value, from: "2026-10-20", day: "2026-10-20") == .hold(.staleConsent), "\(value)")
        }
    }

    /// A day is compared as text, so a day that is not a day key holds:
    /// the entry's, the consent's and the first past day agreed to.
    @Test func whatIsNotADayHolds() {
        for odd in ["", "2026-10-2", "2026-10-200", "9999", "2026/10/20", "tomorrow", "\u{0662}\u{0660}\u{0662}\u{0666}-10-20"] {
            #expect(Case.b.with { $0.day = odd }.publish() == .hold(.beforeFrom), "day \(odd.debugDescription)")
            #expect(Case.b.with { $0.copy?.from = odd; $0.link?.publishFrom = nil }.publish() == .hold(.noConsentHere),
                    "from \(odd.debugDescription)")
            #expect(Self.p3.with { $0.copy?.pastFrom = odd }.publish() == .hold(.beforeFrom), "pastFrom \(odd.debugDescription)")
        }
        // The copy-past job copies the consent day and later as the forward sync does.
        #expect(Self.p3.with { $0.day = "2026-10-20" }.publish() == .publish(backfill: false))
        #expect(Self.p3.with { $0.day = "2026-10-21" }.publish() == .publish(backfill: false))
        // The bounds of what it took: 12 March to the day before the consent day.
        #expect(Self.p3.with { $0.day = "2026-03-12" }.publish() == .publish(backfill: true))
        #expect(Self.p3.with { $0.day = "2025-12-31" }.publish() == .hold(.beforeFrom))
        // The forward sync never copies an earlier day, whatever the consent took.
        #expect(Self.p3.with { $0.mode = .forward }.publish() == .hold(.beforeFrom))
        // `pastFrom` without `copyPast` takes nothing.
        #expect(Self.p3.with { $0.copy?.copyPast = false }.publish() == .hold(.beforeFrom))
    }

    // MARK: Save

    @Test func saveVectors() {
        let rows: [(id: String, input: Case, expected: SaveDecision)] = [
            ("S1", Case.saving, .save),
            ("S2", Case.saving.with { $0.isAuto = true }, .hold(.derived)),
            ("S3", Case.saving.with { $0.facts.save = .denied }, .hold(.notAllowed)),
            ("S4", Case.saving.with { $0.facts.save = .notDetermined }, .hold(.needsAccess)),
            ("S5", Case.saving.with { $0.link?.direction = .read }, .hold(.noSave)),
            ("S6", Case.saving.with { $0.link?.metric = "stateOfMind" }, .hold(.sensitive)),
            ("S7", Case.saving.with { $0.link?.metric = "steps" }, .hold(.sensitive)),
            ("S8", Case.saving.with { $0.entry?.syncHere = false }, .hold(.notSyncedHere)),
        ]
        #expect(rows.count == 8)
        for row in rows {
            #expect(row.input.save() == row.expected, "\(row.id)")
        }
    }

    /// 25 §9.4's order for `save`.
    @Test func theFirstHoldWinsInSave() {
        let holds: [(reason: HoldReason, wrong: Change)] = [
            (.noSave, { $0.link?.direction = .read }),
            (.sensitive, { $0.link?.metric = "stateOfMind" }),
            (.derived, { $0.isAuto = true }),
            (.archived, { $0.tracker.archived = true }),
            (.notSyncedHere, { $0.entry = nil }),
            (.needsAccess, { $0.facts.save = .notDetermined }),
        ]
        for first in holds.indices {
            let reason = holds[first].reason
            #expect(Case.saving.with(holds[first].wrong).save() == .hold(reason), "\(first) alone")
            var all = Case.saving
            for later in holds.indices.reversed() where later > first {
                #expect(Case.saving.with(holds[later].wrong).with(holds[first].wrong).save() == .hold(reason), "\(first) before \(later)")
                holds[later].wrong(&all)
            }
            holds[first].wrong(&all)
            #expect(all.save() == .hold(reason), "\(first) before all")
            // `denied` stands where `notDetermined` does.
            if reason != .needsAccess {
                #expect(Case.saving.with { $0.facts.save = .denied }.with(holds[first].wrong).save() == .hold(reason), "\(first) before denied")
            }
        }
    }

    @Test func theOtherWaysSavingHolds() {
        // No link, a link with no direction, a link that only reads.
        #expect(Case.saving.with { $0.link = nil }.save() == .hold(.noSave))
        #expect(Case.saving.with { $0.link?.direction = nil }.save() == .hold(.noSave))
        // A write-only link saves as a `both` one does.
        #expect(Case.saving.with { $0.link?.direction = .write }.save() == .save)
        // The policy, for each metric of the catalog and for one it does not know.
        for metric in HealthMetric.allCases.map(\.rawValue) + ["bleedingAfterMenopause", ""] {
            let expected: SaveDecision = HealthPolicyTests.saved.contains(metric) ? .save : .hold(.sensitive)
            #expect(Case.saving.with { $0.link?.metric = metric }.save() == expected, "\(metric)")
        }
        #expect(Case.saving.with { $0.link?.metric = nil }.save() == .hold(.sensitive))
        // A link held on the device is never saved from, whatever it names.
        #expect(Case.saving.with { $0.source = .device }.save() == .hold(.sensitive))
        #expect(Case.saving.with { $0.source = nil }.save() == .hold(.sensitive))
        // "Otherwise save": a status that is neither undecided nor refused.
        #expect(Case.saving.with { $0.facts.save = .notApplicable }.save() == .save)
        // Saving goes by the row too (25 §2.5 gives these three no save line): a link that reads minutes
        // a day, or "any that day", saves nothing though its metric can be saved. Nor does one whose row
        // cannot be told.
        func saves(_ raw: JSONObject) -> SaveDecision { Case.saving.with { $0.link = HealthLink(raw: raw) }.save() }
        #expect(saves(["metric": "mindfulSession", "direction": "both"]) == .save)
        #expect(saves(["metric": "mindfulSession", "direction": "both", "aggregation": "sum"]) == .hold(.noSave))
        #expect(saves(["metric": "mindfulSession", "direction": "both", "aggregation": "any"]) == .hold(.noSave))
        #expect(saves(["metric": "mindfulSession", "direction": "write", "aggregation": "latest"]) == .hold(.noSave))
        #expect(saves(["metric": "workout", "direction": "both"]) == .save)
        #expect(saves(["metric": "workout", "direction": "both", "aggregation": "any"]) == .hold(.noSave))
        // An aggregation this build cannot read tells no row of the two metrics with several, so the
        // link saves nothing: it is not the per-sample row, which would save a daily figure as sessions.
        for metric in ["mindfulSession", "workout"] {
            for aggregation: JSONValue in ["median", "SUM", 5, .null, true] {
                #expect(saves(["metric": .string(metric), "direction": "both", "aggregation": aggregation]) == .hold(.noSave),
                        "\(metric) \(aggregation)")
            }
        }
        // A metric with one row is that row, however the link adds its days up.
        #expect(saves(["metric": "bodyMass", "direction": "both", "aggregation": "mean"]) == .save)
        #expect(saves(["metric": "water", "direction": "both", "aggregation": "median"]) == .save)
        #expect(saves(["metric": "toothbrushing", "direction": "both", "aggregation": "any"]) == .save)
        // It comes after the policy and before the rest of the order.
        #expect(saves(["metric": "stateOfMind", "direction": "both", "aggregation": "latest"]) == .hold(.sensitive))
        let minutes = Case.saving.with { $0.link = HealthLink(raw: ["metric": "mindfulSession", "direction": "both", "aggregation": "sum"]) }
        #expect(minutes.with { $0.isAuto = true; $0.tracker.archived = true; $0.entry = nil; $0.facts.save = .denied }.save() == .hold(.noSave))
        #expect(minutes.with { $0.source = .device }.save() == .hold(.sensitive))
        // Saving asks for no consent to copy and reads no flag: the receipt and `publish` are not its business.
        #expect(Case.saving.with { $0.link?.publish = true; $0.entry?.receipt = nil }.save() == .save)
        // A tracker in a space saves like any other.
        #expect(Case.saving.with { $0.tracker.repo = .groupSpace }.save() == .save)
    }

    // MARK: Read

    @Test func readVectors() {
        #expect(Case.b.read() == .read(toOutbox: true), "R1")
        #expect(Case.b.with { $0.link?.publish = false }.read() == .read(toOutbox: false), "R2")
        #expect(Case.b.with { $0.link?.direction = .write }.read() == .skip(.noRead), "R3")
        #expect(Case.b.with { $0.facts.available = false }.read() == .skip(.unavailable), "R4")
        #expect(Case.b.with { $0.entry = nil }.read() == .skip(.notSyncedHere), "R5")
    }

    /// 25 §9.4's order for `read`.
    @Test func theFirstSkipWinsInRead() {
        let skips: [(reason: HoldReason, wrong: Change)] = [
            (.noRead, { $0.link?.direction = .write }),
            (.unavailable, { $0.facts.available = false }),
            (.notSyncedHere, { $0.entry?.syncHere = false }),
            (.archived, { $0.tracker.archived = true }),
        ]
        for first in skips.indices {
            let reason = skips[first].reason
            #expect(Case.b.with(skips[first].wrong).read() == .skip(reason), "\(first) alone")
            var all = Case.b
            for later in skips.indices.reversed() where later > first {
                #expect(Case.b.with(skips[later].wrong).with(skips[first].wrong).read() == .skip(reason), "\(first) before \(later)")
                skips[later].wrong(&all)
            }
            skips[first].wrong(&all)
            #expect(all.read() == .skip(reason), "\(first) before all")
        }
        #expect(Case.b.with { $0.link = nil }.read() == .skip(.noRead))
        #expect(Case.b.with { $0.link?.direction = nil }.read() == .skip(.noRead))
    }

    /// `toOutbox` is whether `publish` would copy a day on or after the
    /// consent day: every hold of the publish gate that `read` does not
    /// skip for makes it false, and the figures are read all the same.
    @Test func whatIsReadForTheOutbox() {
        let held: [Change] = [
            { $0.tracker.exists = false },
            { $0.link?.metric = "stateOfMind" },
            { $0.source = .device },
            { $0.flags.copying = false },
            { $0.link?.publish = nil },
            { $0.copy = nil },
            { $0.entry?.receipt = nil },
            { $0.copy?.wordsVersion = 0 },
            { $0.link?.publishFrom = "2026-11-01" },
            { $0.copy?.repo = .personalSpace },
            { $0.copy?.from = "" },
        ]
        for (index, wrong) in held.enumerated() {
            let c = Case.b.with(wrong)
            #expect(c.read() == .read(toOutbox: false), "\(index)")
            #expect(c.with { $0.day = $0.copy?.from ?? "2026-10-20" }.publish() != .publish(backfill: false), "\(index)")
        }
        // A `both` link reads. A consent that starts later (a challenge yet to begin) still says the pass is worth running:
        // each entry is asked for by its own day.
        #expect(Case.b.with { $0.link?.direction = .both }.read() == .read(toOutbox: true))
        let later = Case.b.with { $0.copy?.from = "2026-11-01"; $0.link?.publishFrom = "2026-11-01" }
        #expect(later.read() == .read(toOutbox: true))
        #expect(later.publish() == .hold(.beforeFrom) && later.with { $0.day = "2026-11-01" }.publish() == .publish(backfill: false))
        // A sensitive link on this device is read, for this device only.
        let local = Case(link: HealthLink(metric: "menstrualFlow", direction: .read, linkedAt: "2026-10-20T09:20:00.000Z"),
                         source: .device, entry: HealthDeviceEntry(syncHere: true, metric: "menstrualFlow"))
        #expect(local.read() == .read(toOutbox: false))
    }

    // MARK: State

    static func summary(_ preset: String, read: Bool = true, save: Bool = false, _ figures: FiguresWhere) -> HealthLinkSummary {
        HealthLinkSummary(preset: preset, read: read, save: save, figures: figures)
    }

    static let copiedB = summary("steps", .copied(since: "2026-10-20"))

    @Test func stateVectors() {
        // T1
        #expect(Case(link: nil, source: nil, entry: nil, offer: .link(["water"])).state() == .notLinked(.link(["water"])))
        // T2
        #expect(Case.b.with { $0.facts.available = false }.state() == .unavailableHere(Self.copiedB))
        // T3
        #expect(Case.b.with { $0.entry = nil }.state() == .elsewhere(Self.copiedB))
        // T4
        #expect(Case.b.with { $0.facts.request = .shouldRequest }.state() == .needsAccess(Self.copiedB))
        // T5
        #expect(Case.b.with { $0.facts.request = .unnecessary; $0.facts.hasFigures = false }.state()
            == .active(HealthActiveLink(summary: Self.copiedB, saving: .off, limitedFrom: nil, nothingYet: true)))
        // T6
        #expect(Case.b.with { $0.copy = nil }.state()
            == .active(HealthActiveLink(summary: Self.summary("steps", .copiedElsewhere), saving: .off, limitedFrom: nil, nothingYet: false)))
        // T7: a link kept on the device, found through `effectiveLink`.
        let entry = HealthDeviceEntry(
            syncHere: true, metric: "menstrualFlow",
            localLink: ["metric": "menstrualFlow", "direction": "read", "linkedAt": "2026-10-20T09:20:00.000Z"],
            limitedFrom: "2026-09-21")
        let effective = HealthGate.effectiveLink(record: nil, device: entry)
        var t7 = Case(link: effective?.link, source: effective?.source, entry: entry)
        t7.facts.hasFigures = true
        #expect(effective?.source == .device)
        #expect(t7.state() == .active(HealthActiveLink(
            summary: Self.summary("menstrualFlow", .device(locked: true)), saving: .locked, limitedFrom: "2026-09-21", nothingYet: false)))
        // T8
        #expect(Case.b.with { $0.tracker.archived = true }.state() == .paused(Self.copiedB))
        // T9
        let t9 = Case.saving.with { $0.link?.direction = .write; $0.facts.save = .denied }
        #expect(t9.state() == .active(HealthActiveLink(
            summary: Self.summary("water", read: false, save: true, .notApplicable), saving: .notAllowed, limitedFrom: nil,
            nothingYet: false)))
    }

    /// 25 §5.2 lists the states; the order between them is `read`'s:
    /// no Apple Health here, then not synced here, then archived. Then
    /// Apple Health asking again, then active.
    @Test func theFirstStateThatApplies() {
        let states: [(name: String, wrong: Change)] = [
            ("unavailableHere", { $0.facts.available = false }),
            ("elsewhere", { $0.entry?.syncHere = false }),
            ("paused", { $0.tracker.archived = true }),
            ("needsAccess", { $0.facts.request = .shouldRequest }),
        ]
        func name(_ state: HealthLinkState) -> String {
            switch state {
            case .notLinked: "notLinked"
            case .unavailableHere: "unavailableHere"
            case .elsewhere: "elsewhere"
            case .needsAccess: "needsAccess"
            case .active: "active"
            case .paused: "paused"
            }
        }
        #expect(name(Case.b.state()) == "active")
        for first in states.indices {
            var all = Case.b
            for later in states.indices.reversed() where later >= first { states[later].wrong(&all) }
            #expect(name(all.state()) == states[first].name)
            #expect(name(Case.b.with(states[first].wrong).state()) == states[first].name)
        }
        // No link comes first of all, and so does a tracker that is gone.
        var gone = Case.b
        for state in states { state.wrong(&gone) }
        #expect(gone.with { $0.link = nil }.state() == .notLinked(.noOffer))
        #expect(gone.with { $0.tracker.exists = false }.state() == .notLinked(.noOffer))
    }

    /// The offer is the caller's and is passed through, except where
    /// nothing can be offered (25 §5.1: the section shows for a tracker
    /// with no link only where Apple Health is available).
    @Test func whatATrackerWithNoLinkIsOffered() {
        let unlinked = Case(link: nil, source: nil, entry: nil)
        for offer in [HealthOffer.noOffer, .link(["water"]), .link(["exerciseMinutes", "mindfulMinutes"]), .newTrackerOnly(unit: "glasses")] {
            #expect(unlinked.with { $0.offer = offer }.state() == .notLinked(offer))
            #expect(unlinked.with { $0.offer = offer; $0.facts.available = false }.state() == .notLinked(.noOffer))
            #expect(unlinked.with { $0.offer = offer; $0.tracker.exists = false }.state() == .notLinked(.noOffer))
            // A linked tracker's state has no offer in it.
            #expect(Case.b.with { $0.offer = offer }.state() == Case.b.state())
        }
        // An archived tracker, or one this device has an entry for but no link, is offered as any other.
        #expect(unlinked.with { $0.offer = .link(["water"]); $0.tracker.archived = true }.state() == .notLinked(.link(["water"])))
        #expect(unlinked.with { $0.offer = .link(["water"]); $0.entry = HealthDeviceEntry(syncHere: true) }.state()
            == .notLinked(.link(["water"])))
        // `noOffer` is a case of its own, never Optional's nil (00 §6.4 pitfall 2).
        let offer: HealthOffer? = .noOffer
        #expect(offer != nil)
    }

    /// Apple Health would ask again: the request status says so, or a link
    /// that saves has a save type that was never decided. `unknown` alone
    /// is not it.
    @Test func whenAppleHealthNeedsToAskAgain() {
        let water = Self.summary("water", save: true, .device(locked: false))
        #expect(Case.saving.with { $0.facts.request = .shouldRequest }.state() == .needsAccess(water))
        #expect(Case.saving.with { $0.facts.save = .notDetermined }.state() == .needsAccess(water))
        #expect(Case.saving.with { $0.facts.request = .unknown; $0.facts.save = .notDetermined }.state() == .needsAccess(water))
        #expect(Case.saving.with { $0.facts.request = .unknown }.state()
            == .active(HealthActiveLink(summary: water, saving: .on, limitedFrom: nil, nothingYet: false)))
        #expect(Case.b.with { $0.facts.request = .unknown }.state() == Case.b.state())
        // A link that does not save is not held up by a save status.
        #expect(Case.b.with { $0.facts.save = .notDetermined }.state() == Case.b.state())
        #expect(Case.b.with { $0.facts.save = .denied }.state() == Case.b.state())
    }

    /// The `Its figures` row (25 §5.2), state by state.
    @Test func whereTheFiguresAre() {
        func figures(_ c: Case) -> FiguresWhere? {
            switch c.state() {
            case .unavailableHere(let s), .elsewhere(let s), .needsAccess(let s), .paused(let s): s.figures
            case .active(let active): active.summary.figures
            case .notLinked: nil
            }
        }
        #expect(figures(Case.b) == .copied(since: "2026-10-20"))
        // Only on this device: the record does not copy, or copying does not ship.
        #expect(figures(Case.b.with { $0.link?.publish = false }) == .device(locked: false))
        #expect(figures(Case.b.with { $0.link?.publish = nil; $0.link?.publishFrom = nil }) == .device(locked: false))
        #expect(figures(Case.b.with { $0.flags.copying = false }) == .device(locked: false))
        // Locked: a sensitive metric, wherever its link is kept, and a link kept on the device.
        #expect(figures(Case.b.with { $0.link?.metric = "restingHeartRate" }) == .device(locked: true))
        #expect(figures(Case.b.with { $0.source = .device }) == .device(locked: true))
        #expect(figures(Case.b.with { $0.link?.metric = "stateOfMind"; $0.flags.copying = false }) == .device(locked: true))
        // Copied by another device: this one's consent is missing, stale, or for another repo.
        #expect(figures(Case.b.with { $0.entry?.receipt = nil }) == .copiedElsewhere)
        #expect(figures(Case.b.with { $0.copy?.wordsVersion = 0 }) == .copiedElsewhere)
        #expect(figures(Case.b.with { $0.link?.publishFrom = "2026-11-01" }) == .copiedElsewhere)
        #expect(figures(Case.b.with { $0.copy?.repo = .groupSpace }) == .copiedElsewhere)
        // Since the day the record says. A device that took over later still says since when the tracker's figures are copied.
        #expect(figures(Case.b.with { $0.copy?.from = "2026-10-25" }) == .copied(since: "2026-10-20"))
        // A record that says no day: since this device's consent day.
        #expect(figures(Case.b.with { $0.link?.publishFrom = nil; $0.copy?.from = "2026-10-25" }) == .copied(since: "2026-10-25"))
        // On a device that does not sync it, only the record can say; with no day there, it is copied elsewhere.
        #expect(figures(Case.b.with { $0.entry = nil; $0.link?.publishFrom = nil }) == .copiedElsewhere)
        #expect(figures(Case.b.with { $0.entry = nil; $0.link?.publishFrom = "soon" }) == .copiedElsewhere)
        #expect(figures(Case.b.with { $0.entry = nil; $0.link?.publish = false }) == .device(locked: false))
        #expect(figures(Case.b.with { $0.facts.available = false; $0.entry = nil }) == .copied(since: "2026-10-20"))
        // An archived tracker's figures are where they were.
        #expect(figures(Case.b.with { $0.tracker.archived = true; $0.link?.publish = false }) == .device(locked: false))
        // A link that reads nothing has none.
        #expect(figures(Case.saving.with { $0.link?.direction = .write; $0.link?.publish = true }) == .notApplicable)
        #expect(figures(Case.saving) == .device(locked: false))
    }

    /// The `Saves to Apple Health` row of an active link.
    @Test func whetherAnActiveLinkSaves() {
        func saving(_ c: Case) -> SavingState? {
            if case .active(let active) = c.state() { active.saving } else { nil }
        }
        #expect(saving(Case.saving) == .on)
        #expect(saving(Case.saving.with { $0.link?.direction = .write }) == .on)
        #expect(saving(Case.saving.with { $0.facts.save = .denied }) == .notAllowed)
        #expect(saving(Case.saving.with { $0.link?.direction = .read }) == .off)
        #expect(saving(Case.b) == .off)
        // An everyday type HealthKit has nothing to save for: off, not locked.
        #expect(saving(Case.saving.with { $0.link?.metric = "steps" }) == .off)
        // A row that only reads: off, and never waiting on Apple Health.
        let minutes = Case.saving.with { $0.link = HealthLink(raw: ["metric": "mindfulSession", "direction": "both", "aggregation": "sum"]) }
        #expect(saving(minutes) == .off && saving(minutes.with { $0.facts.save = .denied }) == .off)
        #expect(saving(minutes.with { $0.facts.save = .notDetermined }) == .off)
        // A row that cannot be told (an aggregation this build cannot read): off, and its summary
        // names the metric's first row, never the per-sample one that saves.
        let median = Case.saving.with { $0.link = HealthLink(raw: ["metric": "mindfulSession", "direction": "both", "aggregation": "median"]) }
        #expect(saving(median) == .off)
        if case .active(let active) = median.state() {
            #expect(active.summary.preset == "mindfulMinutes" && active.summary.save)
        } else {
            Issue.record("a median mindful link is active")
        }
        let workout = Case.saving.with { $0.link = HealthLink(raw: ["metric": "workout", "direction": "both", "aggregation": 2]) }
        #expect(saving(workout) == .off)
        if case .active(let active) = workout.state() { #expect(active.summary.preset == "workouts") }
        // A sensitive type: locked, whatever the link's direction says and whatever Apple Health allows.
        #expect(saving(Case.saving.with { $0.link?.metric = "stateOfMind" }) == .locked)
        #expect(saving(Case.saving.with { $0.link?.metric = "stateOfMind"; $0.link?.direction = .read }) == .locked)
        #expect(saving(Case.saving.with { $0.source = .device }) == .locked)
        #expect(saving(Case.saving.with { $0.link?.metric = "bloodPressure"; $0.facts.save = .denied }) == .locked)
    }

    /// `History` and the nothing-yet note (25 §4.7, §5.2): the note shows
    /// for a link that reads and has no figure, and never with a limited
    /// window, which says a read was granted.
    @Test func theLimitedWindowAndTheNothingYetNote() {
        func active(_ c: Case) -> HealthActiveLink? {
            if case .active(let active) = c.state() { active } else { nil }
        }
        let none = Case.b.with { $0.facts.hasFigures = false }
        #expect(active(none)?.nothingYet == true && active(none)?.limitedFrom == nil)
        let limited = none.with { $0.entry?.limitedFrom = "2026-09-21" }
        #expect(active(limited)?.nothingYet == false && active(limited)?.limitedFrom == "2026-09-21")
        #expect(active(Case.b.with { $0.entry?.limitedFrom = "2026-09-21" })?.limitedFrom == "2026-09-21")
        // Something there that is no day is not shown as one.
        let odd = none.with { $0.entry?.limitedFrom = "last month" }
        #expect(active(odd)?.limitedFrom == nil && active(odd)?.nothingYet == true)
        // A link that reads nothing has neither.
        let saves = Case.saving.with { $0.link?.direction = .write; $0.facts.hasFigures = false; $0.entry?.limitedFrom = "2026-09-21" }
        #expect(active(saves)?.nothingYet == false && active(saves)?.limitedFrom == nil)
        #expect(active(Case.saving.with { $0.facts.hasFigures = false })?.nothingYet == true)
    }

    /// A link names its metric; the summary names the preset (25 §2.5).
    @Test func thePresetOfALink() {
        func preset(_ raw: JSONObject) -> String? {
            let c = Case(link: HealthLink(raw: raw), source: .record, entry: HealthDeviceEntry(syncHere: true))
            if case .active(let active) = c.state() { return active.summary.preset }
            return nil
        }
        #expect(preset(["metric": "bodyMass", "direction": "both"]) == "weight")
        #expect(preset(["metric": "walkingRunningDistance", "direction": "read"]) == "distance")
        #expect(preset(["metric": "toothbrushing", "direction": "both", "aggregation": "any"]) == "brushedTeeth")
        // One metric, three presets: the aggregation tells them apart.
        #expect(preset(["metric": "mindfulSession", "direction": "read", "aggregation": "sum"]) == "mindfulMinutes")
        #expect(preset(["metric": "mindfulSession", "direction": "read", "aggregation": "any"]) == "meditated")
        #expect(preset(["metric": "mindfulSession", "direction": "both"]) == "mindfulSessions")
        #expect(preset(["metric": "workout", "direction": "both"]) == "workouts")
        #expect(preset(["metric": "workout", "direction": "read", "aggregation": "any"]) == "workedOut")
        // An aggregation none of the metric's rows has: the metric's first row.
        #expect(preset(["metric": "mindfulSession", "direction": "read", "aggregation": "latest"]) == "mindfulMinutes")
        // A metric with no row, and no metric: what the link says.
        #expect(preset(["metric": "hrvRMSSD", "direction": "read"]) == "hrvRMSSD")
        #expect(preset(["metric": "bleedingAfterMenopause", "direction": "read"]) == "bleedingAfterMenopause")
        #expect(preset(["direction": "read"]) == "")
    }

    // MARK: The link in effect

    @Test func theLinkInEffect() {
        let record = HealthLink(raw: ["metric": "steps", "direction": "read"])
        let local: JSONObject = ["metric": "menstrualFlow", "direction": "read", "linkedAt": "2026-10-20T09:20:00.000Z"]

        #expect(HealthGate.effectiveLink(record: nil, device: nil) == nil)
        #expect(HealthGate.effectiveLink(record: nil, device: HealthDeviceEntry(syncHere: true)) == nil)

        let fromRecord = HealthGate.effectiveLink(record: record, device: nil)
        #expect(fromRecord == HealthEffectiveLink(link: record, source: .record))
        #expect(fromRecord?.link == record && fromRecord?.source == .record)
        // The device's entry for an everyday link holds no link of its own (25 §9.2's first entry).
        let synced = HealthGate.effectiveLink(record: record, device: HealthDeviceEntry(syncHere: true, metric: "steps"))
        #expect(synced == fromRecord)

        let fromDevice = HealthGate.effectiveLink(record: nil, device: HealthDeviceEntry(syncHere: true, localLink: local))
        #expect(fromDevice == HealthEffectiveLink(link: HealthLink(raw: local), source: .device))
        // Both: the device's, which is the stricter. Whether this device syncs it does not change which link it is.
        for syncHere in [true, false] {
            let both = HealthGate.effectiveLink(record: record, device: HealthDeviceEntry(syncHere: syncHere, localLink: local))
            #expect(both?.link.metric == "menstrualFlow" && both?.source == .device)
        }
    }

    /// 25 §9.3: a record that holds a sensitive metric (an older build, a
    /// hand edit) is treated as sensitive, though its link is the record's.
    @Test func aSensitiveMetricInTheRecord() {
        let c = Case.b.with { $0.link?.metric = "menstrualFlow" }
        #expect(c.source == .record)
        #expect(c.publish() == .hold(.sensitive))
        #expect(c.read() == .read(toOutbox: false))
        #expect(!HealthGate.mayLeaveDevice(link: c.link, source: c.source, flags: c.flags))
        #expect(!HealthGate.onGlanceSurfaces(link: c.link, source: c.source))
        #expect(c.state() == .active(HealthActiveLink(
            summary: Self.summary("menstrualFlow", .device(locked: true)), saving: .locked, limitedFrom: nil, nothingYet: false)))
    }

    // MARK: Posts, exports and glance surfaces

    /// 25 §9.4: true only when the effective link is nil, or reads nothing
    /// (`write`), or is everyday, record-held and `publish == true`.
    @Test func whatMayLeaveTheDevice() {
        func leaves(_ c: Case) -> Bool { HealthGate.mayLeaveDevice(link: c.link, source: c.source, flags: c.flags) }
        #expect(leaves(Case(link: nil, source: nil, entry: nil)))
        #expect(leaves(Case.saving.with { $0.link?.direction = .write }))
        #expect(leaves(Case.b))
        #expect(leaves(Case.b.with { $0.link?.direction = .both }))
        // Device-only figures.
        #expect(!leaves(Case.b.with { $0.link?.publish = false }))
        #expect(!leaves(Case.b.with { $0.link?.publish = nil }))
        #expect(!leaves(Case.saving))
        // Sensitive, or held on the device.
        #expect(!leaves(Case.b.with { $0.link?.metric = "stateOfMind" }))
        #expect(!leaves(Case.b.with { $0.source = .device }))
        #expect(!leaves(Case.b.with { $0.source = nil }))
        #expect(!leaves(Case.b.with { $0.link?.metric = "bleedingAfterMenopause" }))
        // With copying switched off, nothing read from Apple Health leaves.
        #expect(!leaves(Case.b.with { $0.flags.copying = false }))
        #expect(leaves(Case.saving.with { $0.link?.direction = .write; $0.flags.copying = false }))
        // It asks about the link, not about this device's consent: what the record copies is public data already.
        #expect(leaves(Case.b.with { $0.entry = nil }))
        // A sensitive link that only saves reads nothing (the policy lets no such link save; the answer is still about figures).
        #expect(leaves(Case.b.with { $0.link?.metric = "stateOfMind"; $0.link?.direction = .write }))
    }

    /// 25 §9.4: false for a sensitive or device-held link, else true.
    @Test func whatShowsOnGlanceSurfaces() {
        func shows(_ c: Case) -> Bool { HealthGate.onGlanceSurfaces(link: c.link, source: c.source) }
        #expect(shows(Case(link: nil, source: nil, entry: nil)))
        #expect(shows(Case.b))
        // Everyday figures kept on the device show like any figure (25 §3.6).
        #expect(shows(Case.b.with { $0.link?.publish = false }))
        #expect(shows(Case.saving))
        for metric in HealthPolicy.everydayMetrics {
            #expect(shows(Case.b.with { $0.link?.metric = metric }), "\(metric)")
        }
        for metric in HealthPolicyTests.sensitive {
            #expect(!shows(Case.b.with { $0.link?.metric = metric }), "\(metric)")
        }
        #expect(!shows(Case.b.with { $0.source = .device }))
        #expect(!shows(Case.b.with { $0.source = nil }))
        #expect(!shows(Case.b.with { $0.link?.metric = nil }))
    }

    @Test func theReasonsAndTheirNames() {
        #expect(HoldReason.allCases.map(\.rawValue) == [
            "notLinked", "noRead", "noSave", "unavailable", "notSyncedHere", "archived", "sensitive", "copyingOff", "deviceOnly",
            "noConsentHere", "staleConsent", "repoChanged", "beforeFrom", "derived", "needsAccess", "notAllowed",
        ])
        #expect(DeviceWord.iPhone.rawValue == "iPhone" && DeviceWord.iPad.rawValue == "iPad")
        #expect(HealthLinkSource.record.rawValue == "record" && HealthLinkSource.device.rawValue == "device")
        #expect(PublishMode.forward.rawValue == "forward" && PublishMode.copyPast.rawValue == "copyPast")
    }
}

// MARK: - HealthDeviceStateTests

/// The device file as a value (25 §9.2): D1 to D5, and the rest of what
/// §9.2 says of reading it.
@Suite struct HealthDeviceStateTests {
    /// 25 §9.2's example, as the spec prints it.
    static let example = """
    {
      "version": 1,
      "trackers": {
        "at://did:plc:abc/to.atpota.tracker.number/3l2x": {
          "syncHere": true,
          "metric": "steps",
          "localLink": null,
          "limitedFrom": "2026-09-21",
          "receipt": {
            "explainedAt": "2026-10-20T09:12:04.000Z",
            "wordsVersion": 1,
            "requestedRead": ["steps"],
            "requestedSave": [],
            "requestedAt": "2026-10-20T09:12:09.000Z",
            "copy": {
              "confirmedAt": "2026-10-20T09:12:01.000Z",
              "wordsVersion": 1,
              "from": "2026-10-20",
              "copyPast": false,
              "pastFrom": null,
              "repo": "publicRepo",
              "origin": "settings"
            }
          }
        },
        "at://did:plc:abc/to.atpota.tracker.list/3l2y": {
          "syncHere": true,
          "metric": "menstrualFlow",
          "localLink": { "metric": "menstrualFlow", "direction": "read", "linkedAt": "2026-10-20T09:20:00.000Z" },
          "limitedFrom": null,
          "receipt": { "explainedAt": "…", "wordsVersion": 1, "requestedRead": ["menstrualFlow"], "requestedSave": [], "requestedAt": "…", "copy": null }
        }
      }
    }
    """

    static let stepsURI = "at://did:plc:abc/to.atpota.tracker.number/3l2x"
    static let flowURI = "at://did:plc:abc/to.atpota.tracker.list/3l2y"
    static let groupURI = "at://did:plc:abc/space/to.atpota.tracker.group/3k1/did:plc:bob/to.atpota.tracker.number/3l2z"

    static let stepsEntry = HealthDeviceEntry(
        syncHere: true, metric: "steps", localLink: nil, limitedFrom: "2026-09-21",
        receipt: HealthReceipt(
            explainedAt: "2026-10-20T09:12:04.000Z", wordsVersion: 1, requestedRead: ["steps"], requestedSave: [],
            requestedAt: "2026-10-20T09:12:09.000Z",
            copy: CopyConsent(confirmedAt: "2026-10-20T09:12:01.000Z", wordsVersion: 1, from: "2026-10-20", copyPast: false,
                              pastFrom: nil, repo: .publicRepo, origin: .settings)))

    static let flowEntry = HealthDeviceEntry(
        syncHere: true, metric: "menstrualFlow",
        localLink: ["metric": "menstrualFlow", "direction": "read", "linkedAt": "2026-10-20T09:20:00.000Z"], limitedFrom: nil,
        receipt: HealthReceipt(explainedAt: "…", wordsVersion: 1, requestedRead: ["menstrualFlow"], requestedSave: [],
                               requestedAt: "…", copy: nil))

    /// The example as a value, written out by hand.
    static let d1 = HealthDeviceState(version: 1, trackers: [stepsURI: stepsEntry, flowURI: flowEntry])

    static func state(_ json: String) -> HealthDeviceState? {
        HealthDeviceState(fileData: Data(json.utf8))
    }

    /// D1: encode §9.2's example, decode it: equal; `encoded()` byte-stable
    /// (sorted keys).
    @Test func theExampleRoundTrips() throws {
        let read = HealthDeviceState.decode(Data(Self.example.utf8))
        #expect(read == Self.d1)
        #expect(read.version == 1 && read.trackers.count == 2)

        let bytes = Self.d1.encoded()
        #expect(HealthDeviceState.decode(bytes) == Self.d1)
        #expect(HealthDeviceState(fileData: bytes) == Self.d1)
        #expect(read.encoded() == bytes)
        // The file is the spec's JSON, key for key and `null` for `null`: the example itself, written
        // compactly with every object's keys in order.
        let canonical = try TrackerJSON.encode(TrackerJSON.decode(Data(Self.example.utf8)))
        #expect(bytes == canonical)

        // The same state, however its dictionary came to be, is the same bytes.
        var other = HealthDeviceState()
        other.trackers[Self.flowURI] = Self.flowEntry
        for index in 0..<200 { other.trackers["at://did:plc:pad/to.atpota.tracker.number/\(index)"] = HealthDeviceEntry(syncHere: false) }
        other.trackers[Self.stepsURI] = Self.stepsEntry
        for index in 0..<200 { other.trackers["at://did:plc:pad/to.atpota.tracker.number/\(index)"] = nil }
        #expect(other == Self.d1 && other.encoded() == bytes)
        for _ in 0..<20 { #expect(Self.d1.encoded() == bytes) }
    }

    /// The bytes themselves, for one entry: compact, and the keys of every
    /// object in code-unit order.
    @Test func theBytesOfTheFile() {
        let one = HealthDeviceState(trackers: [Self.stepsURI: Self.stepsEntry])
        let text = #"{"trackers":{"at://did:plc:abc/to.atpota.tracker.number/3l2x":{"limitedFrom":"2026-09-21","localLink":null,"#
            + #""metric":"steps","receipt":{"copy":{"confirmedAt":"2026-10-20T09:12:01.000Z","copyPast":false,"from":"2026-10-20","#
            + #""origin":"settings","pastFrom":null,"repo":"publicRepo","wordsVersion":1},"explainedAt":"2026-10-20T09:12:04.000Z","#
            + #""requestedAt":"2026-10-20T09:12:09.000Z","requestedRead":["steps"],"requestedSave":[],"wordsVersion":1},"#
            + #""syncHere":true}},"version":1}"#
        #expect(String(decoding: one.encoded(), as: UTF8.self) == text)
        #expect(String(decoding: HealthDeviceState().encoded(), as: UTF8.self) == #"{"trackers":{},"version":1}"#)
        #expect(String(decoding: HealthDeviceState(trackers: ["at://x/c/r": HealthDeviceEntry(syncHere: false)]).encoded(), as: UTF8.self)
            == #"{"trackers":{"at://x/c/r":{"limitedFrom":null,"localLink":null,"metric":null,"receipt":null,"syncHere":false}},"version":1}"#)
    }

    /// D2: `decode(nil)`, `decode("{")`, `decode({"version": 2})`: an empty
    /// state, version 1.
    @Test func whatCannotBeReadIsEmpty() {
        let empty = HealthDeviceState()
        #expect(empty.version == 1 && empty.trackers.isEmpty && HealthDeviceState.currentVersion == 1)
        #expect(HealthDeviceState.decode(nil) == empty)
        #expect(HealthDeviceState.decode(Data("{".utf8)) == empty)
        #expect(HealthDeviceState.decode(Data(#"{"version": 2}"#.utf8)) == empty)

        // And the store can tell such a file from an empty one, to move it aside before it writes (25 §9.2).
        let unreadable = [
            "", " ", "{", "null", "[]", "\"version\"", "1", #"{"version": 2}"#, #"{"version": 0, "trackers": {}}"#,
            #"{"version": "1", "trackers": {}}"#, #"{"version": 1.5, "trackers": {}}"#, #"{"trackers": {}}"#,
            #"{"version": null, "trackers": {}}"#, #"{"version": 1, "trackers": []}"#, #"{"version": 1, "trackers": "none"}"#,
            #"{"version": 1, "trackers": {},}"#,
            // A newer file that this build would read by halves.
            #"{"version": 2, "trackers": {"at://did:plc:abc/to.atpota.tracker.number/3l2x": {"syncHere": true}}}"#,
        ]
        for text in unreadable {
            #expect(Self.state(text) == nil, "\(text)")
            #expect(HealthDeviceState.decode(Data(text.utf8)) == empty, "\(text)")
        }
        // An empty file of this version reads, and is empty.
        for text in [#"{"version": 1, "trackers": {}}"#, #"{"version": 1}"#, #"{"version": 1, "trackers": null}"#,
                     #"{"trackers": {}, "version": 1.0, "written": "2026-10-20"}"#] {
            #expect(Self.state(text) == empty, "\(text)")
        }
    }

    static func file(_ entry: String) -> String {
        #"{"version": 1, "trackers": {"at://did:plc:abc/to.atpota.tracker.number/3l2x": \#(entry)}}"#
    }

    static let fullCopy = #"{"confirmedAt": "t", "wordsVersion": 1, "from": "2026-10-20", "copyPast": true, "pastFrom": "2026-03-12", "repo": "groupSpace", "origin": "challengeJoin"}"#

    /// A key that is missing or `null` is nothing there; a key this build
    /// does not know is passed over.
    @Test func entriesAreReadLeniently() throws {
        let bare = try #require(Self.state(Self.file(#"{"syncHere": false}"#)))
        #expect(bare.trackers[Self.stepsURI] == HealthDeviceEntry(syncHere: false))

        let nulls = try #require(Self.state(Self.file(
            #"{"syncHere": true, "metric": null, "localLink": null, "limitedFrom": null, "receipt": null, "later": [1, {"a": null}]}"#)))
        #expect(nulls.trackers[Self.stepsURI] == HealthDeviceEntry(syncHere: true))

        let receipt = try #require(Self.state(Self.file(
            #"{"syncHere": true, "receipt": {"wordsVersion": 3, "requestedRead": [], "requestedSave": ["water"], "seen": true}}"#)))
        #expect(receipt.trackers[Self.stepsURI]?.receipt == HealthReceipt(wordsVersion: 3, requestedSave: ["water"]))

        let copy = try #require(Self.state(Self.file(
            #"{"syncHere": true, "receipt": {"wordsVersion": 1, "requestedRead": ["steps"], "requestedSave": [], "copy": \#(Self.fullCopy)}}"#)))
        #expect(copy.trackers[Self.stepsURI]?.receipt?.copy == CopyConsent(
            confirmedAt: "t", wordsVersion: 1, from: "2026-10-20", copyPast: true, pastFrom: "2026-03-12", repo: .groupSpace,
            origin: .challengeJoin))

        // Without `pastFrom`.
        let noPast = Self.fullCopy.replacingOccurrences(of: #""pastFrom": "2026-03-12", "#, with: "")
        let forward = try #require(Self.state(Self.file(
            #"{"syncHere": true, "receipt": {"wordsVersion": 1, "requestedRead": [], "requestedSave": [], "copy": \#(noPast)}}"#)))
        #expect(forward.trackers[Self.stepsURI]?.receipt?.copy?.pastFrom == nil)
        #expect(forward.trackers[Self.stepsURI]?.receipt?.copy?.copyPast == true)

        // A link is kept as the object it is, keys this build does not know included.
        let link = try #require(Self.state(Self.file(
            #"{"syncHere": true, "localLink": {"metric": "stateOfMind", "direction": "read", "later": {"x": [1, 2.5, null]}}}"#)))
        #expect(link.trackers[Self.stepsURI]?.localLink
            == ["metric": "stateOfMind", "direction": "read", "later": ["x": [1, 2.5, .null]]])
        #expect(HealthDeviceState.decode(link.encoded()) == link)
    }

    /// A value of the wrong kind makes the file one this build cannot read:
    /// reading an entry by halves would write it back by halves. So nothing
    /// here reads as a consent that was not given.
    @Test func aDamagedEntryMakesTheFileUnreadable() {
        func receipt(_ body: String) -> String { Self.file(#"{"syncHere": true, "receipt": \#(body)}"#) }
        func copy(_ body: String) -> String {
            receipt(#"{"wordsVersion": 1, "requestedRead": [], "requestedSave": [], "copy": \#(body)}"#)
        }
        func without(_ key: String) -> String {
            let object = (try? TrackerJSON.decode(Data(Self.fullCopy.utf8)))?.objectValue ?? [:]
            let rest = object.filter { $0.key != key }
            return String(decoding: (try? TrackerJSON.encode(.object(rest))) ?? Data(), as: UTF8.self)
        }
        var damaged = [
            Self.file("null"), Self.file("true"), Self.file("[]"), Self.file("{}"),
            Self.file(#"{"syncHere": "yes"}"#), Self.file(#"{"syncHere": 1}"#), Self.file(#"{"syncHere": null}"#),
            Self.file(#"{"syncHere": true, "metric": 7}"#), Self.file(#"{"syncHere": true, "limitedFrom": 20260921}"#),
            Self.file(#"{"syncHere": true, "localLink": "menstrualFlow"}"#), Self.file(#"{"syncHere": true, "localLink": []}"#),
            Self.file(#"{"syncHere": true, "localLink": false}"#),
            receipt("[]"), receipt(#""given""#), receipt("{}"),
            receipt(#"{"requestedRead": [], "requestedSave": []}"#),
            receipt(#"{"wordsVersion": "1", "requestedRead": [], "requestedSave": []}"#),
            receipt(#"{"wordsVersion": 1, "requestedSave": []}"#), receipt(#"{"wordsVersion": 1, "requestedRead": []}"#),
            receipt(#"{"wordsVersion": 1, "requestedRead": "steps", "requestedSave": []}"#),
            receipt(#"{"wordsVersion": 1, "requestedRead": ["steps", 1], "requestedSave": []}"#),
            receipt(#"{"wordsVersion": 1, "requestedRead": [], "requestedSave": [null]}"#),
            receipt(#"{"wordsVersion": 1, "requestedRead": [], "requestedSave": [], "explainedAt": 1}"#),
            receipt(#"{"wordsVersion": 1, "requestedRead": [], "requestedSave": [], "requestedAt": {}}"#),
            copy("true"), copy("{}"), copy(#""publicRepo""#),
            copy(Self.fullCopy.replacingOccurrences(of: #""copyPast": true"#, with: #""copyPast": "true""#)),
            copy(Self.fullCopy.replacingOccurrences(of: #""from": "2026-10-20""#, with: #""from": 20261020"#)),
            copy(Self.fullCopy.replacingOccurrences(of: #""pastFrom": "2026-03-12""#, with: #""pastFrom": false"#)),
            copy(Self.fullCopy.replacingOccurrences(of: "groupSpace", with: "sharedDrive")),
            copy(Self.fullCopy.replacingOccurrences(of: "groupSpace", with: "GroupSpace")),
            copy(Self.fullCopy.replacingOccurrences(of: "challengeJoin", with: "siri")),
            copy(Self.fullCopy.replacingOccurrences(of: #""wordsVersion": 1"#, with: #""wordsVersion": 1.5"#)),
        ]
        for key in ["confirmedAt", "wordsVersion", "from", "copyPast", "repo", "origin"] {
            damaged.append(copy(without(key)))
        }
        #expect(Self.state(copy(Self.fullCopy)) != nil)
        #expect(Self.state(copy(without("pastFrom"))) != nil)
        for text in damaged {
            #expect(Self.state(text) == nil, "\(text)")
            #expect(HealthDeviceState.decode(Data(text.utf8)).trackers.isEmpty, "\(text)")
        }
        // One damaged entry among good ones takes the file with it: none is dropped quietly.
        let mixed = #"{"version": 1, "trackers": {"at://a/c/1": {"syncHere": true}, "at://a/c/2": {"syncHere": "no"}}}"#
        #expect(Self.state(mixed) == nil)
    }

    /// The types are `Codable` in the file's own form: a `JSONEncoder`
    /// writes the JSON `encoded()` writes, and a `JSONDecoder` reads what
    /// `init(fileData:)` reads.
    @Test func theTypesAreCodableAsTheFile() throws {
        let encoder = TrackerJSON.encoder
        let decoder = TrackerJSON.decoder

        let data = try encoder.encode(Self.d1)
        #expect(try TrackerJSON.decode(data) == Self.d1.json)
        #expect(try decoder.decode(HealthDeviceState.self, from: data) == Self.d1)
        #expect(try decoder.decode(HealthDeviceState.self, from: Data(Self.example.utf8)) == Self.d1)
        #expect(HealthDeviceState(json: Self.d1.json) == Self.d1)

        #expect(try decoder.decode(HealthDeviceEntry.self, from: encoder.encode(Self.stepsEntry)) == Self.stepsEntry)
        #expect(try decoder.decode(HealthDeviceEntry.self, from: encoder.encode(Self.flowEntry)) == Self.flowEntry)
        let receipt = try #require(Self.stepsEntry.receipt)
        #expect(try decoder.decode(HealthReceipt.self, from: encoder.encode(receipt)) == receipt)
        let copy = try #require(receipt.copy)
        #expect(try decoder.decode(CopyConsent.self, from: encoder.encode(copy)) == copy)
        #expect(CopyConsent(json: copy.json) == copy && HealthReceipt(json: receipt.json) == receipt)
        #expect(HealthDeviceEntry(json: Self.flowEntry.json) == Self.flowEntry)

        // What the file's reader refuses, the coders refuse.
        #expect(throws: DecodingError.self) { try decoder.decode(HealthDeviceState.self, from: Data(#"{"version": 2}"#.utf8)) }
        #expect(throws: DecodingError.self) { try decoder.decode(HealthDeviceEntry.self, from: Data(#"{"syncHere": 1}"#.utf8)) }
        #expect(throws: DecodingError.self) { try decoder.decode(CopyConsent.self, from: Data("{}".utf8)) }
        #expect(throws: DecodingError.self) { try decoder.decode(HealthReceipt.self, from: Data("[]".utf8)) }

        // The choice and the small enums are plain `Codable` values.
        let choice = HealthChoice(preset: "water", read: true, save: true, destination: .tracker, copyPast: true)
        #expect(try TrackerJSON.decoder.decode(HealthChoice.self, from: TrackerJSON.encoder.encode(choice)) == choice)
        #expect(try TrackerJSON.decode(TrackerJSON.encoder.encode(choice))
            == ["preset": "water", "read": true, "save": true, "destination": "tracker", "copyPast": true])
        #expect(try TrackerJSON.decoder.decode([DeviceWord].self, from: Data(#"["iPhone","iPad"]"#.utf8)) == [.iPhone, .iPad])
        #expect(try TrackerJSON.decoder.decode([HealthTier].self, from: Data(#"["everyday","sensitive"]"#.utf8)) == [.everyday, .sensitive])
    }

    /// D3: `linkedMetrics()` of D1 (no store, no record links).
    @Test func theMetricsThisDeviceSyncs() {
        #expect(Self.d1.linkedMetrics() == ["menstrualFlow", "steps"])
        #expect(HealthDeviceState().linkedMetrics() == [])

        var state = Self.d1
        // Across accounts, each metric once.
        state.trackers["at://did:plc:bob/to.atpota.tracker.number/3l30"] = HealthDeviceEntry(syncHere: true, metric: "steps")
        state.trackers["at://did:plc:bob/to.atpota.tracker.number/3l31"] = HealthDeviceEntry(syncHere: true, metric: "water")
        #expect(state.linkedMetrics() == ["menstrualFlow", "steps", "water"])
        // Not one this device does not sync, and not an entry with no metric.
        state.trackers["at://did:plc:bob/to.atpota.tracker.number/3l32"] = HealthDeviceEntry(syncHere: false, metric: "bodyMass")
        state.trackers["at://did:plc:bob/to.atpota.tracker.number/3l33"] = HealthDeviceEntry(syncHere: true)
        state.trackers["at://did:plc:bob/to.atpota.tracker.number/3l34"] = HealthDeviceEntry(syncHere: true, metric: "")
        #expect(state.linkedMetrics() == ["menstrualFlow", "steps", "water"])
        state.trackers[Self.stepsURI]?.syncHere = false
        #expect(state.linkedMetrics() == ["menstrualFlow", "steps", "water"])      // bob's steps
        state.trackers["at://did:plc:bob/to.atpota.tracker.number/3l30"] = nil
        #expect(state.linkedMetrics() == ["menstrualFlow", "water"])
        // Only the mirrored `metric` is read: at launch there is no record, and a local link says it there too.
        state.trackers[Self.flowURI]?.metric = nil
        #expect(state.linkedMetrics() == ["water"])
    }

    /// D4: `removeAll(did: "did:plc:abc")`: no trackers left.
    @Test func signOutRemovesTheAccountsEntries() {
        var state = Self.d1
        state.removeAll(did: "did:plc:abc")
        #expect(state.trackers.isEmpty && state.version == 1)

        var other = Self.d1
        other.removeAll(did: "did:plc:bob")
        #expect(other == Self.d1)
        // The DID, whole: not one it begins with, and not another spelling of it.
        for did in ["did:plc:ab", "did:plc:abcd", "did:plc:ABC", "", "did:plc:abc/", "at://did:plc:abc", "abc"] {
            var kept = Self.d1
            kept.removeAll(did: did)
            #expect(kept == Self.d1, "\(did.debugDescription)")
        }
    }

    /// D5: D1 plus a tracker of bob's in a group space abc owns:
    /// `removeAll(did: "did:plc:bob")` takes only that one, and
    /// `removeAll(did: "did:plc:abc")` keeps it.
    @Test func aTrackerInASpaceGoesByItsRecordsDID() {
        var state = Self.d1
        state.trackers[Self.groupURI] = HealthDeviceEntry(syncHere: true, metric: "steps")

        var withoutBob = state
        withoutBob.removeAll(did: "did:plc:bob")
        #expect(withoutBob == Self.d1)

        var withoutAbc = state
        withoutAbc.removeAll(did: "did:plc:abc")
        #expect(Array(withoutAbc.trackers.keys) == [Self.groupURI])

        // abc's own tracker in abc's personal space is abc's.
        let personal = "at://did:plc:abc/space/to.atpota.tracker.personal/self/did:plc:abc/to.atpota.tracker.number/3l40"
        var own = HealthDeviceState(trackers: [personal: HealthDeviceEntry(syncHere: true), Self.groupURI: HealthDeviceEntry(syncHere: true)])
        own.removeAll(did: "did:plc:abc")
        #expect(Array(own.trackers.keys) == [Self.groupURI])

        // A key that names no record is no account's: it stays.
        let strays = ["at://did:plc:abc/space/to.atpota.tracker.group/3k1", "at://did:plc:abc/space", "did:plc:abc", "", "at://",
                      "https://did:plc:abc/x"]
        var stray = HealthDeviceState(trackers: Dictionary(uniqueKeysWithValues: strays.map { ($0, HealthDeviceEntry(syncHere: true)) }))
        stray.removeAll(did: "did:plc:abc")
        #expect(Set(stray.trackers.keys) == Set(strays))
    }

    // MARK: The choice and the repo

    @Test func theDirectionOfAChoice() {
        func direction(read: Bool, save: Bool) -> HealthLinkDirection? {
            HealthChoice(preset: "water", read: read, save: save, destination: .device, copyPast: false).direction
        }
        #expect(direction(read: true, save: true) == .both)
        #expect(direction(read: true, save: false) == .read)
        #expect(direction(read: false, save: true) == .write)
        #expect(direction(read: false, save: false) == nil)
    }

    /// The kind of a tracker's repo, from its record's space.
    @Test func theKindOfARepo() {
        #expect(HealthRepo(space: nil) == .publicRepo && HealthRepo(space: "") == .publicRepo)
        #expect(HealthRepo(space: "at://did:plc:abc/space/to.atpota.tracker.personal/self") == .personalSpace)
        #expect(HealthRepo(space: "at://did:plc:abc/space/to.atpota.tracker.group/3k1") == .groupSpace)
        // A space this app cannot name is read as one other people may be in.
        #expect(HealthRepo(space: "at://did:plc:abc/space/com.example.shared/3k1") == .groupSpace)
        #expect(HealthRepo(space: "at://did:plc:abc/space/to.atpota.tracker.personalx/self") == .groupSpace)
        #expect(HealthRepo(space: "not a space") == .groupSpace)
        // From a record, through `spaceURI`.
        let inGroup = RepoRecord(uri: Self.groupURI, rkey: "3l2z", collection: TrackerCollection.number.nsid, value: [:])
        #expect(HealthRepo(space: inGroup.spaceURI) == .groupSpace)
        let inPublic = RepoRecord(uri: Self.stepsURI, rkey: "3l2x", collection: TrackerCollection.number.nsid, value: [:])
        #expect(HealthRepo(space: inPublic.spaceURI) == .publicRepo)
        #expect(HealthRepo.publicRepo.rawValue == "publicRepo" && HealthRepo.personalSpace.rawValue == "personalSpace"
            && HealthRepo.groupSpace.rawValue == "groupSpace")
        #expect(HealthWhere.device.rawValue == "device" && HealthWhere.tracker.rawValue == "tracker")
        #expect([ConsentOrigin.newTracker, .settings, .takeOver, .challengeJoin, .firstRun].map(\.rawValue)
            == ["newTracker", "settings", "takeOver", "challengeJoin", "firstRun"])
    }
}

// MARK: - A stand-in for HealthAccess

/// `HealthAccess` is a protocol only; the app's probe implements it over
/// HealthKit. This shows it can be met off the main actor and called
/// through `any HealthAccess`, as the store will hold it.
struct FixedHealthAccess: HealthAccess {
    var available = true
    var request = HealthRequestStatus.unnecessary
    var save = HealthSaveStatus.allowed
    var limited: [String: String] = [:]

    func isAvailable() -> Bool { available }
    func requestStatus(read: Set<String>, save: Set<String>) async -> HealthRequestStatus { request }
    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus { metrics.isEmpty ? .notApplicable : save }
    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String] {
        limited.filter { metrics.contains($0.key) }
    }
}

extension HealthGateTests {
    /// The facts a gate call takes, gathered from an access seam.
    @Test func factsFromAnAccessSeam() async {
        let access: any HealthAccess = FixedHealthAccess(request: .shouldRequest, save: .denied, limited: ["steps": "2026-09-21"])
        let facts = HealthDeviceFacts(
            available: access.isAvailable(), request: await access.requestStatus(read: ["water"], save: ["water"]),
            save: access.saveStatus(["water"]), hasFigures: false, device: .iPad)
        #expect(facts == HealthDeviceFacts(available: true, request: .shouldRequest, save: .denied, hasFigures: false, device: .iPad))
        #expect(access.saveStatus([]) == .notApplicable)
        #expect(await access.limitedFrom(["steps", "water"], cal: JSCoreFixture.london) == ["steps": "2026-09-21"])
        #expect(Case.saving.with { $0.facts = facts }.state()
            == .needsAccess(HealthLinkSummary(preset: "water", read: true, save: true, figures: .device(locked: false))))
    }
}
