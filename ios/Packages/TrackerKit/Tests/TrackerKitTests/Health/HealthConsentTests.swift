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
// the policy, gate and device-state suites reads a clock or a locale; the
// words, flow, join and review suites pin `JSCalendar(timeZone:
// Europe/London)` and `en_US`.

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

// MARK: - HealthWordsTests

/// The words (25 §2 to §8): W1 to W10 and W13 of 25 §9.6, then each copy
/// table row for row, and `HealthFlags.shipping`, which reads the words
/// version.
///
/// Environment (25 §9.6): `JSCalendar(timeZone: Europe/London)`, `en_US`.
/// A short day in words (`.dayMonthShort`) is compared loosely (W6: ICU
/// versions differ in punctuation). A long one (`.dayMonthLong`, `en_US`
/// `MMMM d`, W11) has no punctuation to differ in, so it is compared exactly.
@Suite struct HealthWordsTests {
    static let dates = DateWords(locale: JSCoreFixture.enUS, cal: JSCoreFixture.london)
    static let phone = HealthWords.Context(device: .iPhone, dates: dates, spaces: true)
    static let pad = HealthWords.Context(device: .iPad, dates: dates, spaces: true)
    static let noSpaces = HealthWords.Context(device: .iPhone, dates: dates, spaces: false)

    func p(_ id: String) throws -> HealthPreset {
        try #require(HealthPresets.preset(id), "\(id) is no preset")
    }

    func loose(_ s: String) -> String { JSCoreFixture.loose(s) }

    // MARK: 25 §9.6 W1 to W10

    @Test func w1CopyCardPublic() throws {
        #expect(HealthWords.copyCard(try p("steps"), repo: .publicRepo)
            == "Each day’s steps becomes an entry in the tracker. Entries are public data, kept off your profile and the feed.")
    }

    @Test func w2CopyCardSpace() throws {
        #expect(HealthWords.copyCard(try p("workouts"), repo: .personalSpace)
            == "Each workout becomes an entry in the tracker, in its private space.")
    }

    @Test func w3CopyConfirm() throws {
        let words = HealthWords.copyConfirm(try p("water"), tracker: "Water", repo: .publicRepo, groupName: nil, takeOver: false, Self.phone)
        #expect(words.title == "Copy your water into Water?")
        #expect(words.message == "From today, each day’s water from Apple Health becomes an entry in Water. Entries are public data: any app can read them, though they stay off your profile and the feed.")
    }

    @Test func w4ExplainerFirstRun() throws {
        let lines = HealthWords.explainer(
            [try p("steps"), try p("sleep"), try p("weight")], trackers: ["Steps", "Sleep", "Weight"], read: true, save: false,
            where: .device, repo: .publicRepo, firstRun: true, Self.phone)
        #expect(lines == [
            "It asks whether this app may read your steps, sleep and weight. The app reads them only to fill in those trackers.",
            "It may then ask how much history to share. The tracker fills in only as far back as you allow.",
            "What the app reads stays on this iPhone.",
            "You can change what the app does in each tracker’s settings, and what Apple Health allows in Settings › Privacy & Security › Health.",
        ])
    }

    @Test func w5NothingYet() throws {
        #expect(HealthWords.nothingYet(try p("water"))
            == "Nothing from Apple Health yet. If you expected some, check that this app may read water in Settings › Privacy & Security › Health.")
    }

    @Test func w6Limited() throws {
        let words = HealthWords.limited(try p("steps"), from: "2026-09-21", Self.phone)
        #expect(loose(words) == loose("Apple Health shares your steps from Sep 21, so earlier days stay blank. To share more, change it in Settings › Privacy & Security › Health."))
        // The copy tables' `{21 Sep}` is the same placeholder in en_GB. ICU
        // writes en_GB's short September "Sep" or "Sept" by its CLDR version
        // (Linux's swift-foundation-icu and Apple's differ, as DateWords
        // says), so the month is read either way.
        let british = HealthWords.Context(device: .iPhone, dates: DateWords(locale: Locale(identifier: "en_GB"), cal: JSCoreFixture.london),
                                          spaces: true)
        let limited = loose(HealthWords.limited(try p("steps"), from: "2026-09-21", british)).replacingOccurrences(of: "Sept ", with: "Sep ")
        #expect(limited.contains("from 21 Sep so earlier"))
    }

    @Test func w7ToW9ReviewLines() {
        #expect(HealthWords.reviewLine(HealthLinkSummary(preset: "water", read: true, save: true, figures: .device(locked: false)),
                                       status: nil, here: true, Self.phone)
            == "Reads water, saves what you log · Only on this iPhone")
        #expect(HealthWords.reviewLine(HealthLinkSummary(preset: "steps", read: true, save: false, figures: .copied(since: "2026-10-20")),
                                       status: nil, here: false, Self.phone)
            == "Reads steps · Copied into the tracker")
        #expect(HealthWords.reviewLine(HealthLinkSummary(preset: "water", read: false, save: true, figures: .notApplicable),
                                       status: .notAllowed, here: true, Self.phone)
            == "Saves what you log · Saving not allowed")
    }

    @Test func w10SettingsValue() {
        #expect(HealthWords.settingsValue(linkedCount: 1) == "1 tracker")
        #expect(HealthWords.settingsValue(linkedCount: 3) == "3 trackers")
        #expect(HealthWords.settingsValue(linkedCount: 0) == "Not used")
        #expect(HealthWords.settingsValue(linkedCount: nil) == nil)
        // A count below none is none.
        #expect(HealthWords.settingsValue(linkedCount: -1) == "Not used")
    }

    /// W11's sentences, as the words give them (`HealthJoinConsent.card`
    /// puts them on the card).
    @Test func w11JoinWords() throws {
        let steps = try p("steps")
        #expect(HealthWords.joinSuffix(Self.phone)
            == " Its figures from Apple Health stay on this iPhone, so they count only once you copy them in.")
        let box = HealthWords.joinCheckbox(steps, tracker: "Steps", from: "2026-11-01", isGroup: false, Self.phone)
        #expect(box.title == "Copy my steps into Steps")
        #expect(box.description == "Each day’s steps from November 1 becomes public data, like an unlisted link.")
        #expect(HealthWords.joinBlocker(steps, tracker: "Steps") == "Tick “Copy my steps” to count Steps, or pick a new tracker.")
    }

    // MARK: 25 §9.6 W13, over every string

    /// Every string the words produce, for every preset, repo, device and
    /// state the functions take.
    static func everyString() -> [String] {
        var out: [String] = []
        let contexts = [phone, pad, noSpaces]
        let repos: [HealthRepo] = [.publicRepo, .personalSpace, .groupSpace]
        let trackers = ["Water", "", "  "]
        let days = ["2026-10-20", "2026-03-12", "not a day"]
        let counts = [0, 1, 2, 214]
        let figures: [FiguresWhere] = [.notApplicable, .device(locked: false), .device(locked: true), .copied(since: "2026-10-12"),
                                       .copied(since: "?"), .copiedElsewhere]
        let savings: [SavingState] = [.off, .on, .notAllowed, .locked]
        let stops = HealthWords.Stopping.allCases
        let wheres: [HealthWhere] = [.device, .tracker]
        let bools = [false, true]

        out += [HealthWords.name, HealthWords.settingsPath, HealthWords.healthAppPath, HealthWords.copiedIntoTracker,
                HealthWords.defaultBadge, HealthWords.keptHereNote, HealthWords.firstRunTitle, HealthWords.firstRunLede,
                HealthWords.firstRunLegend, HealthWords.firstRunNote, HealthWords.whatItReadsLegend, HealthWords.saveTitle,
                HealthWords.unitLabel, HealthWords.fixedWhileFilling, HealthWords.pickBlocker, HealthWords.checkinBlocked,
                HealthWords.whereLegend, HealthWords.previewTile, HealthWords.notUsed, HealthWords.joinElsewhere,
                HealthWords.elsewhereDeviceOnlyNote, HealthWords.elsewhereCopyingNote, HealthWords.elsewhereSavingNote,
                HealthWords.whatItUsesLegend, HealthWords.whatItUsesLock, HealthWords.fillTitle, HealthWords.changeIt,
                HealthWords.cancel, HealthWords.next, HealthWords.chooseAtLeastOne, HealthWords.nothingChanged,
                HealthWords.keepUsingIt, HealthWords.copyThem, HealthWords.explainerTitle, HealthWords.continueButton,
                HealthWords.continueHint, HealthWords.lastSevenDays, HealthWords.tryAgain, HealthWords.done, HealthWords.saved,
                HealthWords.sectionTitle, HealthWords.howLoggedValue, HealthWords.howLoggedLock, HealthWords.useAppleHealth,
                HealthWords.fillsInLabel, HealthWords.savesLabel, HealthWords.figuresLabel, HealthWords.limitedNote,
                HealthWords.copiedPublicNote, HealthWords.copiedSpaceNote, HealthWords.stopUsing, HealthWords.useAgain,
                HealthWords.removeFailedToast, HealthWords.reviewTitle, HealthWords.newTrackerFromHealth,
                HealthWords.onOtherDevices, HealthWords.stopSwipe, HealthWords.useHereButton, HealthWords.allowsHeading,
                HealthWords.allowsText, HealthWords.howHeading, HealthWords.stopEverythingButton,
                HealthWords.linkedElsewhereStays, HealthWords.nothingUsesToast, HealthWords.checkinSetupWhy,
                HealthWords.sharingCopying]
        for card in [HealthWords.newTrackerCard, HealthWords.keepCopied, HealthWords.deleteCopied] {
            out += [card.title, card.description]
        }
        for row in [HealthWords.sensitiveSaveRow, HealthWords.copiedFromTodayRow, HealthWords.notUsedRow, HealthWords.needsAccessRow,
                    HealthWords.pausedRow] {
            out += [row.label, row.value]
        }
        for words in [HealthWords.outcomeFailed, HealthWords.reviewEmpty] {
            out += [words.title, words.message]
        }
        out += counts.compactMap { HealthWords.settingsValue(linkedCount: $0) }
        out += counts.map { HealthWords.firstRunStatus(ticked: $0) }
        out += counts.map { HealthWords.copiedLegend(count: $0) }
        out += [nil, 0, 1, 58].flatMap { count in bools.flatMap { allowed in
            let card = HealthWords.removeSavedCheckbox(count: count, allowed: allowed)
            return [card.title, card.description]
        } }
        out += stops.map(HealthWords.stopButton)
        out += counts.flatMap { n in [HealthWords.stopEverything(count: n).title, HealthWords.stopEverything(count: n).message] }
        out += counts.flatMap { n in counts.map { HealthWords.stopEverythingCopiedLegend(entries: n, trackers: $0) } }
        out += [[], ["Steps"], ["Steps", "Sleep"], ["Steps", "Sleep", "Weight"]].map(HealthWords.firstRunJoin)
        out += bools.map { HealthWords.elsewhereRow(available: $0).value }
        // The labels of the rows whose values the loops below read, each as one element too.
        let rows = [HealthWords.elsewhereRow(available: true), HealthWords.unitRow("steps"), HealthWords.todayRow("1,250 mL"),
                    HealthWords.historyRow(from: "2026-09-21", phone), HealthWords.sensitiveWhereRow(phone),
                    HealthWords.savesRow(.on), HealthWords.copiedFromTodayRow, HealthWords.notUsedRow,
                    HealthWords.fillsInRow(HealthLinkSummary(preset: "water", read: true, save: false, figures: .device(locked: false)))]
            + HealthPresets.all.flatMap { [HealthWords.whatItUsesRow($0), HealthWords.aboutCountsRow($0)] }
            + [HealthWords.figuresRow(.copiedElsewhere, phone), HealthWords.aboutFiguresRow(.copiedElsewhere, here: true, phone)]
            .compactMap { $0 }
        out += rows.flatMap { [$0.label, $0.accessibilityLabel] }
        out += ["Steps", "Steps copy", ""].map { HealthWords.duplicatedToast(copyName: $0) }

        for c in contexts {
            out += [HealthWords.device(c.device), HealthWords.onlyHere(c), HealthWords.firstRunPrivacy(c),
                    HealthWords.sensitiveNameNote(c), HealthWords.joinSuffix(c), HealthWords.joinSensitive(c), HealthWords.useHere(c),
                    HealthWords.keepOnDevice(c), HealthWords.heldNote(c), HealthWords.copyFromHereToo(c),
                    HealthWords.onThisDevice(c), HealthWords.sharingDeviceOnly(c), HealthWords.exportNote(c),
                    HealthWords.signOutLine(c), HealthWords.receiptNotSaved(c), HealthWords.sensitiveWhereRow(c).value,
                    HealthWords.outcomeUnavailable(c).title, HealthWords.outcomeUnavailable(c).message]
            out += [HealthWords.deviceCard(c).title, HealthWords.deviceCard(c).description]
            out += HealthPresetGroup.allCases.map { HealthWords.groupHeading($0, c) }
            out += HealthWords.facts(c)
            out += days.flatMap { [HealthWords.historyRow(from: $0, c).value] }
            for f in figures {
                out += [HealthWords.figuresRow(f, c)?.value, HealthWords.aboutFiguresRow(f, here: true, c)?.value,
                        HealthWords.aboutFiguresRow(f, here: false, c)?.value].compactMap { $0 }
            }
            out += savings.map { HealthWords.savesRow($0).value }
            for tracker in trackers {
                out += [HealthWords.readySavingRefusedToast(tracker: tracker), HealthWords.readyRestrictedToast(tracker: tracker, c),
                        HealthWords.joinNeedsAccess(tracker: tracker, c), HealthWords.logsItself(tracker: tracker),
                        HealthWords.onlyInApp(tracker: tracker), HealthWords.chooseTitle(tracker: tracker),
                        HealthWords.needsAccessNote(tracker: tracker, c), HealthWords.useHereLabel(tracker: tracker, c),
                        HealthWords.outcomeRestricted(tracker: tracker, c).title, HealthWords.outcomeRestricted(tracker: tracker, c).message,
                        HealthWords.reviewRowLabel(tracker: tracker, line: "Reads water")]
                out += bools.flatMap { [HealthWords.readyToast(tracker: tracker, copying: $0, c),
                                        HealthWords.outcomeTitle(tracker: tracker, takeOver: $0, c)] }
                for stop in stops {
                    out += [0, 1, 214].flatMap { deleted in [0, 1, 58].map { removed in
                        HealthWords.stopToast(stop, tracker: tracker, deleted: deleted, removed: removed, c)
                    } }
                }
            }
            for preset in HealthPresets.all {
                out += [HealthWords.presetTitle(preset), HealthWords.presetDescription(preset), HealthWords.noun(preset),
                        HealthWords.dataName(preset), HealthWords.sensitiveWhereLock(preset), HealthWords.sensitiveSaveLock(preset),
                        HealthWords.whatItUsesRow(preset).value, HealthWords.nothingYet(preset), HealthWords.notAllowed(preset),
                        HealthWords.aboutCountsRow(preset).value, HealthWords.firstRunRow(preset, pick: "Meditation").description]
                out += [HealthWords.saveLine(preset), HealthWords.saveCheckbox(preset)?.title].compactMap { $0 }
                out += ["glasses", "", "fl oz"].compactMap { HealthWords.unitCannotMap(preset, trackerUnit: $0) }
                out += bools.map { HealthWords.saveRefused(preset, alsoReads: $0) }
                out += days.map { HealthWords.limited(preset, from: $0, c) }
                out += wheres.map { HealthWords.bothNote(preset, where: $0, c) }
                for repo in repos {
                    out += [HealthWords.copyCard(preset, repo: repo)]
                    out += HealthWords.whereCards(preset, repo: repo, c).flatMap { [$0.title, $0.description] }
                    out += [HealthWords.copyPrivacyNote(repo: repo)].compactMap { $0 }
                }
                for saving in bools {
                    for manual in bools {
                        out += [HealthWords.fillCheckbox(preset, saving: saving, hasManualEntries: manual).description]
                    }
                }
                for count in counts {
                    for day in days {
                        let card = HealthWords.copyPastCheckbox(preset, count: count, from: day, c)
                        out += [card.title, card.description]
                    }
                }
                for tracker in trackers {
                    out += [HealthWords.joinBlocker(preset, tracker: tracker)]
                    for isGroup in bools {
                        let card = HealthWords.joinCheckbox(preset, tracker: tracker, from: "2026-11-01", isGroup: isGroup, c)
                        out += [card.title, card.description]
                    }
                    for stop in stops {
                        for leave in bools {
                            let words = HealthWords.stopConfirm(stop, preset, tracker: tracker, figuresLeave: leave, c)
                            out += [words.title, words.message]
                        }
                    }
                    for repo in repos {
                        for group in [nil, "Runners", " "] {
                            for takeOver in bools {
                                let words = HealthWords.copyConfirm(preset, tracker: tracker, repo: repo, groupName: group,
                                                                    takeOver: takeOver, c)
                                out += [words.title, words.message]
                            }
                        }
                        for read in bools {
                            for save in bools {
                                for destination in wheres {
                                    for firstRun in bools {
                                        out += HealthWords.explainer([preset], trackers: [tracker], read: read, save: save,
                                                                     where: destination, repo: repo, firstRun: firstRun, c)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            out += HealthWords.explainer(HealthPresets.all, trackers: ["A", "B"], read: true, save: false, where: .device,
                                         repo: .publicRepo, firstRun: true, c)
            // Every summary the gate can make, including a preset id with no words.
            for preset in HealthPresets.all.map(\.id) + ["hrvRMSSD", "bleedingAfterMenopause", ""] {
                for read in bools {
                    for save in bools {
                        for f in figures {
                            let s = HealthLinkSummary(preset: preset, read: read, save: save, figures: f)
                            out += [HealthWords.fillsInRow(s).value]
                            out += HealthWords.elsewhereNotes(s)
                            out += HealthWords.takeOverRows(s, c).flatMap { [$0.label, $0.value] }
                            for status in [nil] + HoldReason.allCases {
                                out += bools.map { HealthWords.reviewLine(s, status: status, here: $0, c) }
                            }
                        }
                    }
                }
            }
        }
        return out
    }

    @Test func w13NoStringBreaksTheCopyRules() {
        let strings = Self.everyString()
        #expect(strings.count > 10_000)
        var broken: [String] = []
        for s in strings {
            let lower = s.lowercased()
            // `""` is fine: no names for `firstRunJoin`, a summary that neither reads nor saves.
            var ok = !s.contains("!")
            // No em dash, and no en dash either (25 §2.4: no dashes).
            ok = ok && !s.unicodeScalars.contains { $0 == "\u{2014}" || $0 == "\u{2013}" }
            ok = ok && !lower.contains("healthkit") && !lower.contains("encrypt")
            // Curly apostrophes and quotes only (12 §12.3).
            ok = ok && !s.unicodeScalars.contains { $0 == "'" || $0 == "\"" }
            ok = ok && !s.contains("  ")
            // "private" only in "private space".
            ok = ok && lower.components(separatedBy: "private").dropFirst().allSatisfy { $0.hasPrefix(" space") }
            if !ok { broken.append(s) }
        }
        #expect(broken.isEmpty, "\(broken.prefix(5))")
    }

    /// The property catches what it is for.
    @Test func w13CheckWouldCatchABadString() {
        let lower = "Copied figures stay private.".lowercased()
        #expect(!lower.components(separatedBy: "private").dropFirst().allSatisfy { $0.hasPrefix(" space") })
        let fine = "in its private space. in your private space".lowercased()
        #expect(fine.components(separatedBy: "private").dropFirst().allSatisfy { $0.hasPrefix(" space") })
    }

    // MARK: §2.4 The fixed words

    @Test func theFixedWords() {
        #expect(HealthWords.name == "Apple Health")
        #expect(HealthWords.device(.iPhone) == "this iPhone")
        #expect(HealthWords.device(.iPad) == "this iPad")
        #expect(HealthWords.settingsPath == "Settings › Privacy & Security › Health")
        #expect(HealthWords.healthAppPath == "in Apple Health, tap Summary, then your picture or initials, then Apps")
        #expect(HealthWords.consentVersion == 1)
    }

    /// `HealthFlags.shipping` is declared beside the words version it reads.
    @Test func theShippingFlags() {
        #expect(HealthFlags.shipping == HealthFlags(copying: FeatureFlags.healthCopying, minimumWordsVersion: HealthWords.consentVersion))
        #expect(HealthFlags.shipping == HealthFlags(copying: true, minimumWordsVersion: 1))
        // A receipt given under the words as they read now passes it, an older one does not.
        var b = HealthGateTests.Case.b
        b.flags = .shipping
        #expect(b.publish() == .publish(backfill: false))
        b.copy?.wordsVersion = HealthWords.consentVersion - 1
        #expect(b.publish() == .hold(.staleConsent))
    }

    // MARK: §2.2 Where its figures go

    @Test func theDestinationCards() throws {
        #expect(HealthWords.deviceCard(Self.phone)
            == HealthWords.Card(title: "Only on this iPhone", description: "The app shows them here and never sends them anywhere."))
        #expect(HealthWords.deviceCard(Self.pad).title == "Only on this iPad")
        #expect(HealthWords.defaultBadge == "Default")
        #expect(HealthWords.copiedIntoTracker == "Copied into the tracker")
        #expect(HealthWords.copyCard(try p("steps"), repo: .groupSpace)
            == "Each day’s steps becomes an entry in the tracker, in its private space.")
        #expect(HealthWords.copyCard(try p("workouts"), repo: .publicRepo)
            == "Each workout becomes an entry in the tracker. Entries are public data, kept off your profile and the feed.")
        #expect(HealthWords.whereCards(try p("water"), repo: .publicRepo, Self.phone) == [
            HealthWords.deviceCard(Self.phone),
            HealthWords.Card(title: "Copied into the tracker", description: HealthWords.copyCard(try p("water"), repo: .publicRepo)),
        ])
    }

    // MARK: §2.5 The presets

    /// 25 §2.5's table: title, description, noun in sentences, save line.
    static let presetTable: [(id: String, title: String, description: String, noun: String, save: String?)] = [
        ("steps", "Steps", "Each day’s steps", "steps", nil),
        ("distance", "Walking and running", "How far you walked or ran each day", "walking and running distance", nil),
        ("activeEnergy", "Active energy", "Energy burned moving, each day", "active energy", nil),
        ("exerciseMinutes", "Exercise minutes", "Minutes of brisk activity each day", "exercise minutes", nil),
        ("standHours", "Stand hours", "Hours in which you stood for a minute or more", "stand hours", nil),
        ("flights", "Flights climbed", "Flights of stairs each day", "flights climbed", nil),
        ("weight", "Weight", "Your latest weight each day", "weight", "Each weight you log here goes into Apple Health too."),
        ("bodyFat", "Body fat", "Your latest body fat each day", "body fat", "Each reading you log here goes into Apple Health too."),
        ("sleep", "Sleep", "Hours asleep each night", "sleep", nil),
        ("mindfulMinutes", "Mindful minutes", "Minutes of mindfulness each day", "mindful minutes", nil),
        ("meditated", "Meditated", "Yes on any day with mindful minutes", "mindful minutes", nil),
        ("mindfulSessions", "Mindful sessions", "Each session, timed", "mindful session",
         "Each session you time here goes into Apple Health as mindful minutes."),
        ("workouts", "Workouts", "Each workout, as a timed session", "workout",
         "Sessions in the categories you match to a workout go into Apple Health as workouts."),
        ("workedOut", "Worked out", "Yes on any day with a workout", "workouts", nil),
        ("water", "Water", "How much you drank each day", "water", "Each amount you log here goes into Apple Health too."),
        ("caffeine", "Caffeine", "Caffeine each day, in mg", "caffeine", "Each amount you log here goes into Apple Health too."),
        ("brushedTeeth", "Brushed teeth", "Each time you brush", "toothbrushing", "Each time you mark it here goes into Apple Health too."),
        ("stateOfMind", "State of mind", "Your daily mood from Apple Health", "state of mind", nil),
        ("menstrualFlow", "Menstrual flow", "Each day’s flow", "menstrual flow", nil),
        ("menopause", "Menopause", "Your menopause stage", "menopause stage", nil),
        ("restingHeartRate", "Resting heart rate", "Each day’s resting heart rate", "resting heart rate", nil),
        ("hrv", "Heart rate variability", "Each day’s average, in ms", "heart rate variability", nil),
        ("bloodPressure", "Blood pressure", "Each reading", "blood pressure", nil),
        ("alcoholicDrinks", "Alcoholic drinks", "Drinks each day", "alcoholic drinks", nil),
    ]

    @Test func everyRowOfThePresetWords() throws {
        #expect(HealthPresets.all.map(\.id) == Self.presetTable.map(\.id))
        for row in Self.presetTable {
            let preset = try p(row.id)
            #expect(HealthWords.presetTitle(preset) == row.title, "\(row.id)")
            #expect(HealthWords.presetDescription(preset) == row.description, "\(row.id)")
            #expect(HealthWords.presetCard(preset) == HealthWords.Card(title: row.title, description: row.description), "\(row.id)")
            #expect(HealthWords.noun(preset) == row.noun, "\(row.id)")
            #expect(HealthWords.saveLine(preset) == row.save, "\(row.id)")
            #expect(HealthWords.saveCheckbox(preset)
                == row.save.map { HealthWords.Card(title: "Save what you log here to Apple Health", description: $0) }, "\(row.id)")
            // A save line exactly where the mapping's row may save (25 §2.5, 20 §9).
            #expect((row.save != nil) == (HealthMapping.row(row.id)?.canSave == true), "\(row.id)")
            // No preset falls back to the stand-in words.
            #expect(HealthWords.presetTitle(preset) != HealthWords.name, "\(row.id)")
        }
    }

    /// An event preset's noun reads after `each`; every other sentence takes
    /// its plural.
    @Test func anEventPresetsDataName() throws {
        for row in Self.presetTable {
            let preset = try p(row.id)
            let expected = row.id == "workouts" ? "workouts" : row.id == "mindfulSessions" ? "mindful sessions" : row.noun
            #expect(HealthWords.dataName(preset) == expected, "\(row.id)")
        }
    }

    @Test func theGroupHeadings() {
        #expect(HealthPresetGroup.allCases.map { HealthWords.groupHeading($0, Self.phone) } == [
            "Activity", "Body", "Sleep and mindfulness", "Workouts", "Food and drink", "Self care", "Kept on this iPhone only",
        ])
        #expect(HealthWords.groupHeading(.keptHere, Self.pad) == "Kept on this iPad only")
        #expect(HealthWords.keptHereNote == "The app never sends these anywhere or saves them to Apple Health.")
    }

    // MARK: §3.1 First run

    @Test func firstRunsStep() throws {
        #expect(HealthWords.firstRunTitle == "Fill some in from Apple Health?")
        #expect(HealthWords.firstRunLede == "Optional. You can change it any time.")
        #expect(HealthWords.firstRunLegend == "From Apple Health")
        let rows = try [("steps", "Steps"), ("sleep", "Sleep"), ("meditation", "Meditation"), ("weight", "Weight")].map { idea, pick in
            HealthWords.firstRunRow(try #require(HealthPresets.firstRun(ideaKey: idea)), pick: pick)
        }
        #expect(rows == [
            HealthWords.Card(title: "Steps", description: "Each day’s steps"),
            HealthWords.Card(title: "Sleep", description: "Hours asleep each night"),
            HealthWords.Card(title: "Meditation", description: "Yes on any day with mindful minutes"),
            HealthWords.Card(title: "Weight", description: "Your latest weight each day"),
        ])
        #expect(HealthWords.firstRunNote == "These fill in by themselves, so no check-in asks for them.")
        #expect(HealthWords.firstRunPrivacy(Self.phone) == "What Apple Health fills in stays on this iPhone.")
        #expect(HealthWords.firstRunPrivacy(Self.pad) == "What Apple Health fills in stays on this iPad.")
        #expect(HealthWords.firstRunStatus(ticked: 2) == "2 from Apple Health")
        #expect(HealthWords.firstRunStatus(ticked: 1) == "1 from Apple Health")
        #expect(HealthWords.firstRunStatus(ticked: 0) == "None from Apple Health")
        #expect(HealthWords.firstRunJoin(["Steps", "Sleep"]) == "Steps and Sleep fill in from Apple Health, so they stay on Trackers.")
        #expect(HealthWords.firstRunJoin(["Steps"]) == "Steps fills in from Apple Health, so it stays on Trackers.")
        #expect(HealthWords.firstRunJoin(["Steps", "Sleep", "Weight"])
            == "Steps, Sleep and Weight fill in from Apple Health, so they stay on Trackers.")
        #expect(HealthWords.firstRunJoin([]) == "")
        #expect(HealthWords.firstRunJoin(["", "Steps"]) == "Steps fills in from Apple Health, so it stays on Trackers.")
    }

    // MARK: §3.2 New tracker

    @Test func newTrackersWords() throws {
        #expect(HealthWords.newTrackerCard
            == HealthWords.Card(title: "From Apple Health", description: "Fills in from steps, sleep, workouts and more"))
        #expect(HealthWords.whatItReadsLegend == "What it reads")
        #expect(HealthWords.sensitiveNameNote(Self.phone)
            == "Its name and how it’s set up are public data. Only what Apple Health fills in stays on this iPhone.")
        #expect(HealthWords.saveTitle == "Save what you log here to Apple Health")
        #expect(HealthWords.unitRow("steps") == HealthWords.Row(label: "Unit", value: "steps"))
        #expect(HealthWords.fixedWhileFilling == "Fixed while it fills in from Apple Health.")
        #expect(HealthWords.pickBlocker == "Pick what it reads to continue")
        #expect(HealthWords.checkinBlocked == "It fills in from Apple Health, so a check-in doesn’t ask for it.")
        #expect(HealthWords.whereLegend == "Where its figures go")
        #expect(HealthWords.sensitiveWhereRow(Self.phone) == HealthWords.Row(label: "Where its figures go", value: "Only on this iPhone"))
        #expect(HealthWords.sensitiveWhereLock(try p("stateOfMind")) == "Fixed for state of mind. The app never sends it anywhere.")
        #expect(HealthWords.readyToast(tracker: "Steps", copying: false, Self.phone)
            == "Steps is ready. It fills in from Apple Health on this iPhone.")
        #expect(HealthWords.readyToast(tracker: "Steps", copying: true, Self.phone)
            == "Steps is ready. Its figures from Apple Health are copied in each day.")
        #expect(HealthWords.readyRestrictedToast(tracker: "Steps", Self.phone)
            == "Steps is ready to log by hand. Apple Health is restricted on this iPhone.")
        #expect(HealthWords.readySavingRefusedToast(tracker: "Water")
            == "Water is ready. Apple Health didn’t allow saving, so it only fills in from there.")
        #expect(HealthWords.previewTile == "Fills in from Apple Health once it’s made")
    }

    // MARK: §3.5 A challenge's Join sheet

    @Test func joinSheetsWords() throws {
        let steps = try p("steps")
        let group = HealthWords.joinCheckbox(steps, tracker: "Steps", from: "2026-11-01", isGroup: true, Self.phone)
        #expect(group.description == "Each day’s steps from November 1 goes into the group’s space.")
        #expect(HealthWords.joinElsewhere == "It fills in from Apple Health on another device. Join from there, or pick a new tracker.")
        #expect(HealthWords.joinNeedsAccess(tracker: "Steps", Self.phone)
            == "Apple Health needs to ask this iPhone again. Do that in Steps’s settings, or pick a new tracker.")
        #expect(HealthWords.joinSensitive(Self.phone) == "Its figures from Apple Health never leave this iPhone, so it can’t count.")
        // An event preset reads `Each workout` where the others read `Each day’s steps`.
        let workouts = HealthWords.joinCheckbox(try p("workouts"), tracker: "Gym", from: "2026-11-01", isGroup: false, Self.phone)
        #expect(workouts.title == "Copy my workouts into Gym")
        #expect(workouts.description == "Each workout from November 1 becomes public data, like an unlisted link.")
    }

    // MARK: §3.6 and §3.7

    @Test func siriAndASecondDevice() {
        #expect(HealthWords.logsItself(tracker: "Steps") == "Steps logs itself from Apple Health, so there’s nothing to log by hand.")
        #expect(HealthWords.onlyInApp(tracker: "Cycle") == "Cycle shows its figures only in the app.")
        #expect(HealthWords.elsewhereRow(available: true) == HealthWords.Row(label: "Apple Health", value: "On another device"))
        #expect(HealthWords.elsewhereRow(available: false) == HealthWords.Row(label: "Apple Health", value: "On an iPhone or iPad"))
        #expect(HealthWords.elsewhereNotes(HealthLinkSummary(preset: "steps", read: true, save: false, figures: .device(locked: false)))
            == ["Its figures from Apple Health show only on that device."])
        #expect(HealthWords.elsewhereNotes(HealthLinkSummary(preset: "water", read: true, save: true, figures: .copied(since: "2026-10-12")))
            == ["Its figures are copied in from another device.", "What you log here goes into Apple Health from that device."])
        #expect(HealthWords.elsewhereNotes(HealthLinkSummary(preset: "water", read: false, save: true, figures: .notApplicable))
            == ["What you log here goes into Apple Health from that device."])
        #expect(HealthWords.useHere(Self.phone) == "Use Apple Health on this iPhone")
        #expect(HealthWords.useHere(Self.pad) == "Use Apple Health on this iPad")
    }

    // MARK: §4.2 Choose

    @Test func chooseStepsWords() throws {
        let water = try p("water")
        #expect(HealthWords.chooseTitle(tracker: "Water") == "Apple Health for Water")
        #expect(HealthWords.chooseTitle(tracker: "") == "Apple Health for this tracker")
        #expect(HealthWords.chooseTitle(tracker: " \n") == "Apple Health for this tracker")
        #expect(HealthWords.whatItUsesLegend == "What it uses")
        #expect(HealthWords.whatItUsesRow(water) == HealthWords.Row(label: "What it uses", value: "Water"))
        #expect(HealthWords.whatItUsesLock == "Fixed once figures are copied in.")
        #expect(HealthWords.fillCheckbox(water, saving: false, hasManualEntries: false) == HealthWords.Card(
            title: "Fill it in from Apple Health",
            description: "Each day’s water comes from Apple Health, from every app and device that adds it, and you stop logging it by hand."))
        #expect(HealthWords.fillCheckbox(water, saving: true, hasManualEntries: false).description
            == "Each day’s water comes from Apple Health, from every app and device that adds it.")
        #expect(HealthWords.fillCheckbox(try p("workouts"), saving: false, hasManualEntries: false).description
            == "Each workout in Apple Health shows here, from every app and device that adds it.")
        #expect(HealthWords.fillCheckbox(water, saving: true, hasManualEntries: true).description
            == "Each day’s water comes from Apple Health, from every app and device that adds it. Days you logged by hand keep their entries.")
        #expect(HealthWords.saveCheckbox(try p("steps")) == nil)
        #expect(HealthWords.sensitiveSaveRow == HealthWords.Row(label: "Saves to Apple Health", value: "Off"))
        #expect(HealthWords.sensitiveSaveLock(try p("stateOfMind")) == "Not for state of mind. Log it in Apple Health, and it shows here.")
        #expect(HealthWords.bothNote(water, where: .device, Self.phone)
            == "What you log here goes into Apple Health. The day shows Apple Health’s total, on this iPhone only, so none of it goes into your account.")
        #expect(HealthWords.bothNote(water, where: .tracker, Self.phone)
            == "What you log here goes into Apple Health. The day shows Apple Health’s total, and that total is copied into the tracker.")
        #expect(HealthWords.bothNote(try p("workouts"), where: .device, Self.phone)
            == "What you time here is saved in the tracker and in Apple Health. Sessions other apps add show on this iPhone only.")
        #expect(HealthWords.bothNote(try p("mindfulSessions"), where: .tracker, Self.phone)
            == "What you time here is saved in the tracker and in Apple Health. Sessions other apps add are copied in too.")
        let takeOver = HealthWords.takeOverRows(
            HealthLinkSummary(preset: "water", read: true, save: true, figures: .copied(since: "2026-10-12")), Self.phone)
        #expect(takeOver.map(\.label) == ["Fills in from Apple Health", "Saves to Apple Health", "Its figures"])
        #expect(takeOver.map(\.value).prefix(2) == ["Water", "On"])
        #expect(loose(takeOver[2].value) == "Copied in since Oct 12")
        #expect(HealthWords.changeIt == "Change it")
        #expect(HealthWords.cancel == "Cancel" && HealthWords.next == "Next")
        #expect(HealthWords.chooseAtLeastOne == "Choose at least one to continue")
        #expect(HealthWords.nothingChanged == "Nothing has changed")
    }

    // MARK: §4.3 Stop confirmations

    @Test func stopConfirmations() throws {
        let water = try p("water")
        let leave = " The figures it showed from Apple Health leave the tracker, since they were never in your account. Apple Health keeps them."
        #expect(HealthWords.stopConfirm(.all, water, tracker: "Water", figuresLeave: false, Self.phone) == HealthWords.TitleAndMessage(
            title: "Stop using Apple Health for Water?",
            message: "It stops filling in from Apple Health and stops saving to it. You log it by hand from now on."))
        #expect(HealthWords.stopConfirm(.all, water, tracker: "Water", figuresLeave: true, Self.phone).message
            == "It stops filling in from Apple Health and stops saving to it. You log it by hand from now on." + leave)
        #expect(HealthWords.stopConfirm(.reading, water, tracker: "Water", figuresLeave: false, Self.phone) == HealthWords.TitleAndMessage(
            title: "Stop filling in Water from Apple Health?", message: "You log it by hand from now on."))
        #expect(HealthWords.stopConfirm(.reading, water, tracker: "Water", figuresLeave: true, Self.phone).message
            == "You log it by hand from now on." + leave)
        // Saving and copying go on reading, so nothing leaves.
        #expect(HealthWords.stopConfirm(.saving, water, tracker: "Water", figuresLeave: true, Self.phone) == HealthWords.TitleAndMessage(
            title: "Stop saving Water to Apple Health?", message: "What you log from now on stays in the tracker only."))
        #expect(HealthWords.stopConfirm(.copying, water, tracker: "Water", figuresLeave: true, Self.phone) == HealthWords.TitleAndMessage(
            title: "Keep water on this iPhone from now on?",
            message: "New figures stop being copied into Water. They show on this iPhone only."))
        // Saving and copying in one change: the two rows, joined (Build corrections).
        #expect(HealthWords.stopConfirm(.savingAndCopying, water, tracker: "Water", figuresLeave: true, Self.phone)
            == HealthWords.TitleAndMessage(
                title: "Stop saving Water to Apple Health, and keep water on this iPhone from now on?",
                message: "What you log from now on stays in the tracker only. New figures stop being copied into Water. They show on this iPhone only."))
        #expect(HealthWords.copiedLegend(count: 214) == "The 214 entries it copied")
        #expect(HealthWords.copiedLegend(count: 1) == "The 1 entry it copied")
        #expect(HealthWords.keepCopied == HealthWords.Card(title: "Keep them", description: "They stay in your account as they are."))
        #expect(HealthWords.deleteCopied == HealthWords.Card(
            title: "Delete them", description: "They leave your account. Apps that already read them may keep a copy."))
        #expect(HealthWords.removeSavedCheckbox(count: 58, allowed: true) == HealthWords.Card(
            title: "Also remove the 58 entries this app saved to Apple Health", description: "Left off, they stay in Apple Health."))
        #expect(HealthWords.removeSavedCheckbox(count: 58, allowed: false).description
            == "Apple Health no longer lets this app change them. You can remove them in Apple Health.")
        #expect(HealthWords.removeSavedCheckbox(count: nil, allowed: true).title == "Also remove the entries this app saved to Apple Health")
        #expect(HealthWords.keepUsingIt == "Keep using it")
        #expect(HealthWords.Stopping.allCases.map(HealthWords.stopButton)
            == ["Stop", "Stop filling in", "Stop saving", "Stop copying", "Stop saving and copying"])
    }

    // MARK: §4.4 Copy confirmation

    @Test func copyConfirmations() throws {
        let water = try p("water")
        let publicSentence = "Entries are public data: any app can read them, though they stay off your profile and the feed."
        #expect(HealthWords.copyConfirm(water, tracker: "Water", repo: .personalSpace, groupName: nil, takeOver: false, Self.phone)
            == HealthWords.TitleAndMessage(
                title: "Copy your water into Water?",
                message: "From today, each day’s water from Apple Health becomes an entry in Water, in your private space."))
        #expect(HealthWords.copyConfirm(water, tracker: "Water", repo: .groupSpace, groupName: "Runners", takeOver: false, Self.phone)
            .message == "From today, each day’s water from Apple Health becomes an entry in Water, in the Runners group’s space.")
        #expect(HealthWords.copyConfirm(water, tracker: "Water", repo: .groupSpace, groupName: nil, takeOver: false, Self.phone)
            .message == "From today, each day’s water from Apple Health becomes an entry in Water, in the group’s space.")
        #expect(HealthWords.copyConfirm(water, tracker: "Water", repo: .publicRepo, groupName: nil, takeOver: true, Self.phone).message
            == "Water’s figures are copied into your account from another device. From now on this iPhone copies them too. " + publicSentence)
        #expect(HealthWords.copyConfirm(water, tracker: "Water", repo: .personalSpace, groupName: nil, takeOver: true, Self.pad).message
            == "Water’s figures are copied into your account from another device. From now on this iPad copies them too.")
        #expect(HealthWords.copyPrivacyNote(repo: .publicRepo) == nil)
        #expect(HealthWords.copyPrivacyNote(repo: .personalSpace) == "Only you can ask for it.")
        #expect(HealthWords.copyPrivacyNote(repo: .groupSpace) == "Only the group’s members can ask for it.")
        let past = HealthWords.copyPastCheckbox(water, count: 214, from: "2026-03-12", Self.phone)
        #expect(past.title == "Also copy the 214 days already here")
        #expect(loose(past.description) == loose("From Mar 12. Left off, copying starts today."))
        #expect(HealthWords.copyPastCheckbox(water, count: 1, from: "2026-03-12", Self.phone).title == "Also copy the 1 day already here")
        #expect(HealthWords.keepOnDevice(Self.phone) == "Keep on this iPhone")
        #expect(HealthWords.copyThem == "Copy them")
        // Event presets read `each workout` for `each day’s water`, and `sessions` for `days`.
        let workouts = try p("workouts")
        #expect(HealthWords.copyConfirm(workouts, tracker: "Workouts", repo: .publicRepo, groupName: nil, takeOver: false, Self.phone)
            == HealthWords.TitleAndMessage(
                title: "Copy your workouts into Workouts?",
                message: "From today, each workout from Apple Health becomes an entry in Workouts. " + publicSentence))
        #expect(HealthWords.copyPastCheckbox(workouts, count: 214, from: "2026-03-12", Self.phone).title
            == "Also copy the 214 sessions already here")
    }

    // MARK: §4.5 The explainer

    @Test func theExplainer() throws {
        let water = try p("water")
        #expect(HealthWords.explainerTitle == "Apple Health asks next")
        let later = "You can change what the app does in the tracker’s settings, and what Apple Health allows in Settings › Privacy & Security › Health."
        let history = "It may then ask how much history to share. The tracker fills in only as far back as you allow."
        #expect(HealthWords.explainer([water], trackers: ["Water"], read: true, save: true, where: .device, repo: .publicRepo,
                                      firstRun: false, Self.phone) == [
            "It asks whether this app may read your water. The app reads it only to fill in Water.",
            "It also asks whether the app may save what you log in Water.",
            history,
            "What the app reads stays on this iPhone.",
            later,
        ])
        #expect(HealthWords.explainer([water], trackers: ["Water"], read: false, save: true, where: .device, repo: .publicRepo,
                                      firstRun: false, Self.phone) == [
            "It asks whether this app may save what you log in Water.",
            later,
        ])
        #expect(HealthWords.explainer([water], trackers: ["Water"], read: true, save: false, where: .tracker, repo: .publicRepo,
                                      firstRun: false, Self.phone)[2] == "Each day’s water is copied into Water as public data.")
        #expect(HealthWords.explainer([water], trackers: ["Water"], read: true, save: false, where: .tracker, repo: .groupSpace,
                                      firstRun: false, Self.phone)[2] == "Each day’s water is copied into Water, in its private space.")
        #expect(HealthWords.explainer([try p("workouts")], trackers: ["Gym"], read: true, save: false, where: .tracker,
                                      repo: .publicRepo, firstRun: false, Self.pad) == [
            "It asks whether this app may read your workouts. The app reads it only to fill in Gym.",
            history,
            "Each workout is copied into Gym as public data.",
            later,
        ])
        #expect(HealthWords.explainer([water], trackers: ["Water"], read: true, save: false, where: .device, repo: .publicRepo,
                                      firstRun: false, Self.pad)[2] == "What the app reads stays on this iPad.")
        #expect(HealthWords.continueButton == "Continue")
        #expect(HealthWords.continueHint == "Opens Apple Health’s request")
    }

    // MARK: §4.7 Outcome

    @Test func theOutcome() throws {
        let water = try p("water")
        #expect(HealthWords.outcomeTitle(tracker: "Water", takeOver: false, Self.phone) == "Water uses Apple Health")
        #expect(HealthWords.outcomeTitle(tracker: "Water", takeOver: true, Self.phone) == "Water uses Apple Health on this iPhone")
        #expect(HealthWords.todayRow("1,250 mL") == HealthWords.Row(label: "Today", value: "1,250 mL"))
        #expect(HealthWords.lastSevenDays == "Last 7 days")
        #expect(HealthWords.savesRow(.on) == HealthWords.Row(label: "Saves to Apple Health", value: "On"))
        #expect(HealthWords.savesRow(.notAllowed) == HealthWords.Row(label: "Saves to Apple Health", value: "Not allowed"))
        // 25 §8: each read row is one element.
        #expect(HealthWords.savesRow(.notAllowed).accessibilityLabel == "Saves to Apple Health, Not allowed")
        let refused = "Apple Health doesn’t allow saving water. To allow it, go to Settings › Privacy & Security › Health."
        #expect(HealthWords.saveRefused(water, alsoReads: false) == refused + " What you log stays in the tracker.")
        #expect(HealthWords.saveRefused(water, alsoReads: true) == refused + " It only fills in from there for now.")
        #expect(HealthWords.copiedFromTodayRow == HealthWords.Row(label: "Its figures", value: "Copied in from today"))
        #expect(HealthWords.outcomeRestricted(tracker: "Water", Self.phone) == HealthWords.TitleAndMessage(
            title: "Apple Health isn’t available", message: "Apple Health is restricted on this iPhone, so Water can’t use it."))
        #expect(HealthWords.outcomeUnavailable(Self.phone) == HealthWords.TitleAndMessage(
            title: "Apple Health isn’t available", message: "This iPhone can’t use Apple Health."))
        #expect(HealthWords.outcomeUnavailable(Self.pad).message == "This iPad can’t use Apple Health.")
        #expect(HealthWords.outcomeFailed == HealthWords.TitleAndMessage(title: "Apple Health didn’t answer", message: "Nothing changed. Try again."))
        #expect(HealthWords.tryAgain == "Try again" && HealthWords.done == "Done" && HealthWords.saved == "Saved.")
    }

    // MARK: §5 A tracker's Apple Health section

    @Test func theSection() throws {
        let water = try p("water")
        #expect(HealthWords.sectionTitle == "Apple Health")
        #expect(HealthWords.howLoggedValue == "Filled in from Apple Health")
        #expect(HealthWords.howLoggedLock == "To log it by hand, stop it filling in from Apple Health.")
        #expect(HealthWords.notUsedRow == HealthWords.Row(label: "Apple Health", value: "Not used"))
        #expect(HealthWords.useAppleHealth == "Use Apple Health")
        let both = HealthLinkSummary(preset: "water", read: true, save: true, figures: .device(locked: false))
        #expect(HealthWords.fillsInRow(both) == HealthWords.Row(label: "Fills in from Apple Health", value: "Water"))
        #expect(HealthWords.fillsInRow(HealthLinkSummary(preset: "water", read: false, save: true, figures: .notApplicable)).value == "Off")
        #expect(HealthWords.savesRow(.off).value == "Off" && HealthWords.savesRow(.locked).value == "Off")
        #expect(HealthWords.figuresRow(.device(locked: true), Self.phone) == HealthWords.Row(label: "Its figures", value: "Only on this iPhone"))
        #expect(loose(try #require(HealthWords.figuresRow(.copied(since: "2026-10-12"), Self.phone)).value) == "Copied in since Oct 12")
        #expect(HealthWords.figuresRow(.copiedElsewhere, Self.phone)
            == HealthWords.Row(label: "Its figures", value: "Copied in from another device"))
        #expect(HealthWords.figuresRow(.notApplicable, Self.phone) == nil)
        #expect(HealthWords.historyRow(from: "2026-09-21", Self.phone).label == "History")
        #expect(loose(HealthWords.historyRow(from: "2026-09-21", Self.phone).value) == "From Sep 21")
        #expect(HealthWords.notAllowed(water)
            == "Apple Health doesn’t allow saving water. To allow it, go to Settings › Privacy & Security › Health.")
        #expect(HealthWords.limitedNote == "Earlier days stay blank. To share more, go to Settings › Privacy & Security › Health.")
        #expect(HealthWords.copiedPublicNote == "Copied figures are public data, like an unlisted link.")
        #expect(HealthWords.copiedSpaceNote == "Only members can ask for them.")
        #expect(HealthWords.stopUsing == "Stop using Apple Health")
        #expect(HealthWords.heldNote(Self.phone) == "On this iPhone they show here only.")
        #expect(HealthWords.copyFromHereToo(Self.phone) == "Copy from this iPhone too")
        #expect(HealthWords.needsAccessRow == HealthWords.Row(label: "Apple Health", value: "Needs to ask again"))
        #expect(HealthWords.needsAccessNote(tracker: "Water", Self.phone)
            == "Apple Health needs to ask this iPhone again before Water can fill in here.")
        #expect(HealthWords.useAgain == "Use Apple Health again")
        #expect(HealthWords.pausedRow == HealthWords.Row(label: "Apple Health", value: "Paused while archived"))
    }

    /// §5.2's *Not linked, unit cannot map* note, for the row the owner has
    /// yet to rule on (§12): the units New tracker offers for the preset.
    @Test func aUnitAppleHealthCannotCountIn() throws {
        #expect(HealthWords.unitCannotMap(try p("water"), trackerUnit: "glasses")
            == "Apple Health counts water in mL or fl oz, not glasses. A new tracker from Apple Health can use it.")
        #expect(HealthWords.unitCannotMap(try p("caffeine"), trackerUnit: " cups ")
            == "Apple Health counts caffeine in mg, not cups. A new tracker from Apple Health can use it.")
        #expect(HealthWords.unitCannotMap(try p("distance"), trackerUnit: "laps")
            == "Apple Health counts walking and running distance in km or mi, not laps. A new tracker from Apple Health can use it.")
        // Nothing to say for a preset with no unit, or a tracker with none.
        #expect(HealthWords.unitCannotMap(try p("meditated"), trackerUnit: "times") == nil)
        #expect(HealthWords.unitCannotMap(try p("water"), trackerUnit: "  ") == nil)
    }

    @Test func stopToasts() {
        #expect(HealthWords.stopToast(.all, tracker: "Water", deleted: 0, removed: 0, Self.phone) == "Water no longer uses Apple Health.")
        #expect(HealthWords.stopToast(.reading, tracker: "Water", deleted: 0, removed: 0, Self.phone)
            == "Water no longer fills in from Apple Health.")
        #expect(HealthWords.stopToast(.saving, tracker: "Water", deleted: 0, removed: 0, Self.phone) == "Water no longer saves to Apple Health.")
        // F8's toast.
        #expect(HealthWords.stopToast(.copying, tracker: "Water", deleted: 0, removed: 0, Self.phone)
            == "Its figures stay on this iPhone from now on.")
        #expect(HealthWords.stopToast(.all, tracker: "Water", deleted: 214, removed: 58, Self.phone)
            == "Water no longer uses Apple Health. Deleted 214 entries. Removed 58 from Apple Health.")
        #expect(HealthWords.stopToast(.reading, tracker: "Water", deleted: 1, removed: 0, Self.phone)
            == "Water no longer fills in from Apple Health. Deleted 1 entry.")
        #expect(HealthWords.stopToast(.savingAndCopying, tracker: "Water", deleted: 214, removed: 58, Self.pad)
            == "Water no longer saves to Apple Health. Its figures stay on this iPad from now on. Deleted 214 entries. Removed 58 from Apple Health.")
        #expect(HealthWords.stopToast(.all, tracker: "", deleted: 0, removed: 0, Self.phone) == "This tracker no longer uses Apple Health.")
        #expect(HealthWords.removeFailedToast == "Couldn’t remove what it saved to Apple Health. You can remove it in Apple Health.")
    }

    // MARK: §6 The Apple Health screen

    @Test func theReviewScreen() {
        #expect(HealthWords.reviewTitle == "Apple Health")
        #expect(HealthWords.reviewEmpty == HealthWords.TitleAndMessage(
            title: "No tracker uses Apple Health",
            message: "A tracker can fill in from steps, sleep, workouts and more, or save what you log."))
        #expect(HealthWords.newTrackerFromHealth == "New tracker from Apple Health")
        #expect(HealthWords.onThisDevice(Self.phone) == "On this iPhone")
        #expect(HealthWords.onOtherDevices == "On other devices")
        #expect(HealthWords.stopSwipe == "Stop")
        #expect(HealthWords.useHereButton == "Use here")
        #expect(HealthWords.useHereLabel(tracker: "Steps", Self.phone) == "Use Apple Health for Steps on this iPhone")
        #expect(HealthWords.allowsHeading == "What Apple Health allows")
        #expect(HealthWords.allowsText == "Apple Health decides what this app may read and save. Stopping a tracker here doesn’t change that; only you can, in Settings › Privacy & Security › Health, or in Apple Health: tap Summary, then your picture or initials, then Apps.")
        #expect(HealthWords.howHeading == "How this app uses Apple Health")
        #expect(HealthWords.facts(Self.phone) == [
            "It reads only the types you link to a tracker, and only to fill that tracker in.",
            "What it reads stays on this iPhone unless you copy a tracker’s figures in. Copied figures are public data, or stay in the tracker’s private space.",
            "Reproductive health, state of mind, heart and blood pressure readings and alcohol never leave this iPhone.",
            "It saves to Apple Health only what you log, never a figure it worked out.",
            "It never uses Apple Health data for ads or marketing, never sells it, and shares it only as you choose here.",
            "It keeps nothing from Apple Health in iCloud.",
        ])
        #expect(HealthWords.facts(Self.noSpaces)[1]
            == "What it reads stays on this iPhone unless you copy a tracker’s figures in. Copied figures are public data.")
        #expect(HealthWords.stopEverythingButton == "Stop everything")
        #expect(HealthWords.stopEverything(count: 3) == HealthWords.TitleAndMessage(
            title: "Stop using Apple Health?",
            message: "All 3 trackers stop using Apple Health. Those that filled in from it are logged by hand from now on. What Apple Health allows this app stays as it is until you change it in Settings › Privacy & Security › Health."))
        #expect(HealthWords.stopEverything(count: 1).message.hasPrefix("1 tracker stops using Apple Health."))
        #expect(HealthWords.stopEverythingCopiedLegend(entries: 214, trackers: 2) == "The 214 entries copied into 2 trackers")
        #expect(HealthWords.stopEverythingCopiedLegend(entries: 1, trackers: 1) == "The 1 entry copied into 1 tracker")
        #expect(HealthWords.linkedElsewhereStays == "Anything linked only on another device stays linked there.")
        #expect(HealthWords.nothingUsesToast == "Nothing uses Apple Health now.")
    }

    /// The parts of a review line beyond W7 to W9.
    @Test func reviewLineParts() {
        func line(_ preset: String, read: Bool, save: Bool, _ figures: FiguresWhere, _ status: HoldReason? = nil, here: Bool = true,
                  _ c: HealthWords.Context = Self.phone) -> String {
            HealthWords.reviewLine(HealthLinkSummary(preset: preset, read: read, save: save, figures: figures), status: status, here: here, c)
        }
        #expect(line("stateOfMind", read: true, save: false, .device(locked: true)) == "Reads state of mind · Only on this iPhone")
        #expect(line("steps", read: true, save: false, .device(locked: false), here: false) == "Reads steps · Only on that device")
        #expect(line("steps", read: true, save: false, .copiedElsewhere) == "Reads steps · Copied in from another device")
        #expect(line("steps", read: true, save: false, .device(locked: false), .needsAccess) == "Reads steps · Only on this iPhone · Needs to ask again")
        #expect(line("steps", read: true, save: false, .device(locked: false), .archived) == "Reads steps · Only on this iPhone · Paused while archived")
        #expect(line("workouts", read: true, save: true, .device(locked: false), here: true, Self.pad)
            == "Reads workouts, saves what you log · Only on this iPad")
        // A reason that is no status adds nothing.
        #expect(line("steps", read: true, save: false, .device(locked: false), .deviceOnly) == "Reads steps · Only on this iPhone")
        // A link of a metric no preset reads still says what it does.
        #expect(line("hrvRMSSD", read: true, save: false, .device(locked: true)) == "Reads from Apple Health · Only on this iPhone")
        #expect(HealthWords.reviewRowLabel(tracker: "Water", line: "Reads water, saves what you log · Only on this iPhone")
            == "Water, Reads water, saves what you log · Only on this iPhone")
    }

    // MARK: §7 Every other surface

    @Test func otherSurfaces() throws {
        #expect(HealthWords.aboutCountsRow(try p("steps")) == HealthWords.Row(label: "Counts", value: "Apple Health · Steps"))
        #expect(HealthWords.aboutFiguresRow(.device(locked: false), here: true, Self.phone)
            == HealthWords.Row(label: "Its figures", value: "On this iPhone only"))
        #expect(HealthWords.aboutFiguresRow(.copied(since: "2026-10-12"), here: true, Self.phone)?.value == "Copied in")
        #expect(HealthWords.aboutFiguresRow(.device(locked: false), here: false, Self.phone)?.value == "On another device")
        #expect(HealthWords.aboutFiguresRow(.notApplicable, here: true, Self.phone) == nil)
        #expect(HealthWords.sharingDeviceOnly(Self.phone)
            == "Its figures come from Apple Health and stay on this iPhone, so nothing posts to Bluesky.")
        #expect(HealthWords.checkinSetupWhy == "Logs itself from Apple Health, so a check-in doesn’t ask it")
        #expect(HealthWords.sharingCopying == "It logs itself from Apple Health, so there is nothing to post to Bluesky as you log.")
        #expect(HealthWords.exportNote(Self.phone) == "Its figures from Apple Health stay on this iPhone, so they aren’t in the file.")
        #expect(HealthWords.duplicatedToast(copyName: "Steps copy") == "Made Steps copy. The copy doesn’t use Apple Health.")
        #expect(HealthWords.signOutLine(Self.phone)
            == "This iPhone stops reading Apple Health for this account and forgets which trackers use it here.")
        #expect(HealthWords.signOutLine(Self.pad).hasPrefix("This iPad stops reading"))
        #expect(HealthWords.receiptNotSaved(Self.phone) == "Couldn’t save that on this iPhone. Try again.")
    }

    // MARK: The helpers

    @Test func aTrackerWithNoName() {
        #expect(HealthWords.joinNeedsAccess(tracker: "", Self.phone)
            == "Apple Health needs to ask this iPhone again. Do that in this tracker’s settings, or pick a new tracker.")
        #expect(HealthWords.logsItself(tracker: "  ") == "This tracker logs itself from Apple Health, so there’s nothing to log by hand.")
        #expect(HealthWords.outcomeTitle(tracker: "", takeOver: false, Self.phone) == "This tracker uses Apple Health")
        // A name is trimmed as JS trims it.
        #expect(HealthWords.chooseTitle(tracker: "\u{FEFF} Water ") == "Apple Health for Water")
    }

    @Test func aDayThatIsNoDayIsWrittenAsItIs() {
        #expect(HealthWords.historyRow(from: "2026-13-45", Self.phone).value == "From 2026-13-45")
    }

    /// homeModel.js#listWords, which the words keep under MOVE(2n2) until
    /// 2n2 lands, read through the two sentences that list names.
    @Test func listWords() throws {
        func join(_ names: [String]) -> String { HealthWords.firstRunJoin(names) }
        #expect(join(["Water"]).hasPrefix("Water fills in"))
        #expect(join(["Water", "Run"]).hasPrefix("Water and Run fill in"))
        #expect(join(["Water", "Run", "Mood"]).hasPrefix("Water, Run and Mood fill in"))
        #expect(join(["", "Water", "", "Run"]).hasPrefix("Water and Run fill in"))
        #expect(join(["", ""]) == "")
        let two = HealthWords.explainer([try p("steps"), try p("water")], trackers: ["Steps", "Water"], read: true, save: false,
                                        where: .device, repo: .publicRepo, firstRun: true, Self.phone)
        #expect(two.first == "It asks whether this app may read your steps and water. The app reads them only to fill in those trackers.")
    }
}

// MARK: - HealthLinkFlowTests

/// The link sheet's steps and effects (25 §4, §9.6 F1 to F12), then the
/// paths the vectors leave to §4's prose: stopping, taking over, copying
/// the days already here, New tracker, a failed request.
///
/// Environment (25 §9.6): today is 2026-10-20 in Europe/London, `en_US`,
/// `flags = HealthFlags(copying: true, minimumWordsVersion: 1)`.
@Suite struct HealthLinkFlowTests {
    static let cal = JSCoreFixture.london
    static let words = HealthWords.Context(device: .iPhone, dates: DateWords(locale: JSCoreFixture.enUS, cal: cal), spaces: true)
    static let flags = HealthFlags(copying: true, minimumWordsVersion: 1)
    static let facts = HealthTrackerFacts(uri: "at://did:plc:abc/to.atpota.tracker.number/3l2x", exists: true, archived: false,
                                          repo: .publicRepo, hasManualEntries: false, copiedCount: 0)
    /// 2026-10-20 09:12:04 and 09:12:09 in London (BST): the explainer and
    /// the request of 25 §9.2's example.
    static let shown = cal.make(2026, 9, 20, 9, 12, 4)
    static let asked = cal.make(2026, 9, 20, 9, 12, 9)

    static func choice(_ preset: String, read: Bool = true, save: Bool = false, _ destination: HealthWhere = .device,
                       copyPast: Bool = false) -> HealthChoice {
        HealthChoice(preset: preset, read: read, save: save, destination: destination, copyPast: copyPast)
    }

    static func flow(_ origin: HealthLinkFlow.Origin = .settings, original: HealthChoice? = nil, _ choice: HealthChoice,
                     tracker: String = "Water") -> HealthLinkFlow {
        HealthLinkFlow(origin: origin, original: original, choice: choice, tracker: tracker, words: words)
    }

    /// One flow and the tracker's facts, sent events in turn.
    struct Run {
        var flow: HealthLinkFlow
        var tracker = HealthLinkFlowTests.facts
        var flags = HealthLinkFlowTests.flags

        init(_ flow: HealthLinkFlow) { self.flow = flow }

        @discardableResult
        mutating func send(_ event: HealthFlowEvent, at now: Date = HealthLinkFlowTests.shown) -> [HealthFlowEffect] {
            flow.send(event, now: now, cal: HealthLinkFlowTests.cal, tracker: tracker, flags: flags)
        }
    }

    static let water = choice("water", save: true)
    static let receipt = HealthReceipt(explainedAt: "2026-10-20T08:12:04.000Z", wordsVersion: 1, requestedRead: ["water"],
                                       requestedSave: ["water"], requestedAt: "2026-10-20T08:12:09.000Z")

    /// F1 and F2: up to Apple's sheet.
    static func f2() -> Run {
        var run = Run(flow(.settings, water))
        run.send(.next(request: .shouldRequest))
        run.send(.continueToSystem, at: asked)
        return run
    }

    /// F4: copying chosen on a tracker with no link.
    static func f4() -> (Run, [HealthFlowEffect]) {
        var run = Run(flow(.settings, choice("steps", .tracker), tracker: "Steps"))
        let effects = run.send(.next(request: .unnecessary))
        return (run, effects)
    }

    /// F7: copying stopped.
    static func f7() -> (Run, [HealthFlowEffect]) {
        var run = Run(flow(.settings, original: choice("steps", .tracker), choice("steps"), tracker: "Steps"))
        let effects = run.send(.next(request: .unnecessary))
        return (run, effects)
    }

    // MARK: 25 §9.6 F1 to F12

    @Test func f1NextGoesToTheExplainer() {
        var run = Run(Self.flow(.settings, Self.water))
        #expect(run.send(.next(request: .shouldRequest)) == [])
        #expect(run.flow.step == .explain)
        #expect(run.flow.blocker == nil)
    }

    @Test func f2ContinueAsksAppleHealth() {
        var run = Run(Self.flow(.settings, Self.water))
        run.send(.next(request: .shouldRequest))
        #expect(run.send(.continueToSystem, at: Self.asked) == [.requestAccess(read: ["water"], save: ["water"])])
        #expect(run.flow.step == .waiting)
    }

    @Test func f3TheSheetCompletes() {
        var run = Self.f2()
        let effects = run.send(.systemFinished(.completed(save: .allowed, limitedFrom: nil)))
        #expect(run.flow.step == .outcome)
        #expect(run.flow.outcome == .linked(save: .allowed, limitedFrom: nil))
        #expect(effects == [
            .apply(HealthApply(choice: Self.water, linkIn: .record, consent: nil, receiptRequest: Self.receipt)),
            .haptic(.success),
            .announce("Water uses Apple Health"),
        ])
    }

    @Test func f4CopyingGoesToTheCopyStep() {
        let (run, effects) = Self.f4()
        #expect(run.flow.step == .confirmCopy)
        #expect(effects == [])
        #expect(run.flow.copyAdded)
        #expect(!run.flow.copyTakesOver)
    }

    /// F5: `Keep on this iPhone`. Apple Health need not ask, so nothing is
    /// requested; the new link still has an outcome, with its haptic and
    /// announcement, as F3's does.
    @Test func f5KeepOnThisDevice() {
        var (run, _) = Self.f4()
        let effects = run.send(.keepOnDevice)
        #expect(run.flow.choice.destination == .device)
        #expect(run.flow.step == .outcome)
        #expect(effects == [
            .apply(HealthApply(choice: Self.choice("steps"), linkIn: .record, consent: nil)),
            .haptic(.success),
            .announce("Steps uses Apple Health"),
        ])
        #expect(!effects.contains { if case .requestAccess = $0 { true } else { false } })
    }

    @Test func f6CopyThem() throws {
        var (run, _) = Self.f4()
        let effects = run.send(.confirmCopy)
        #expect(run.flow.step == .outcome)
        let consent = CopyConsent(confirmedAt: "2026-10-20T08:12:04.000Z", wordsVersion: 1, from: "2026-10-20", copyPast: false,
                                  pastFrom: nil, repo: .publicRepo, origin: .settings)
        #expect(effects == [
            .apply(HealthApply(choice: Self.choice("steps", .tracker), linkIn: .record, consent: consent)),
            .haptic(.success),
            .announce("Steps uses Apple Health"),
        ])
    }

    @Test func f7StoppingCopyingGoesToTheStopStep() {
        let (run, effects) = Self.f7()
        #expect(run.flow.step == .confirmStop)
        #expect(run.flow.stopping == .copying)
        // 25 §4.3: `.warning` haptic on appear.
        #expect(effects == [.haptic(.warning)])
    }

    @Test func f8StopCopyingClosesWithItsToast() {
        var (run, _) = Self.f7()
        let effects = run.send(.confirmStop(keepCopied: true, removeSaved: false))
        #expect(run.flow.step == .closed)
        #expect(effects == [
            .apply(HealthApply(choice: Self.choice("steps"), linkIn: .record, stopCopying: true, deleteCopied: false)),
            .toast("Its figures stay on this iPhone from now on."),
            .close,
        ])
    }

    @Test func f9ASensitivePresetNeverCopiesOrSaves() {
        let start = Self.choice("stateOfMind")
        var run = Run(Self.flow(.settings, start, tracker: "Mood"))
        #expect(run.send(.setDestination(.tracker)) == [])
        #expect(run.send(.setSave(true)) == [])
        #expect(run.flow.choice == start)
        #expect(run.flow.choice.destination == .device && !run.flow.choice.save)
        // Whatever it was made with.
        let forced = Self.flow(.settings, Self.choice("stateOfMind", save: true, .tracker, copyPast: true), tracker: "Mood")
        #expect(forced.choice == start)
    }

    @Test func f10RestrictedWritesNothing() {
        var run = Self.f2()
        let effects = run.send(.systemFinished(.restricted))
        #expect(run.flow.step == .outcome)
        #expect(run.flow.outcome == .restricted)
        #expect(!effects.contains { if case .apply = $0 { true } else { false } })
        #expect(effects == [.announce("Apple Health isn’t available")])
    }

    @Test func f11ChooseAtLeastOne() {
        var run = Run(Self.flow(.settings, Self.choice("water", read: false, save: false)))
        let effects = run.send(.next(request: .unknown))
        #expect(run.flow.step == .choose)
        #expect(run.flow.blocker == "Choose at least one to continue")
        #expect(effects == [.announce("Choose at least one to continue")])
        // A change clears it.
        run.send(.setRead(true))
        #expect(run.flow.blocker == nil)
    }

    @Test func f12FirstRunClosesWithTheRequest() {
        var run = Run(HealthLinkFlow.firstRun([Self.choice("steps"), Self.choice("sleep")], words: Self.words))
        #expect(run.send(.next(request: .shouldRequest)) == [])
        #expect(run.flow.step == .explain)
        #expect(run.flow.presets.map(\.id) == ["steps", "sleep"])
        #expect(run.send(.continueToSystem, at: Self.asked) == [.requestAccess(read: ["steps", "sleep"], save: [])])
        let effects = run.send(.systemFinished(.completed(save: .notApplicable, limitedFrom: nil)))
        #expect(run.flow.step == .closed)
        let receipt = HealthReceipt(explainedAt: "2026-10-20T08:12:04.000Z", wordsVersion: 1, requestedRead: ["steps", "sleep"],
                                    requestedSave: [], requestedAt: "2026-10-20T08:12:09.000Z")
        #expect(effects == [.recordRequest(receipt), .close])
    }

    // MARK: Choose

    @Test func nothingHasChanged() {
        var run = Run(Self.flow(.settings, original: Self.water, Self.water))
        #expect(run.send(.next(request: .unnecessary)) == [.announce("Nothing has changed")])
        #expect(run.flow.step == .choose)
        #expect(run.flow.blocker == "Nothing has changed")
        // Where figures go is no change for a link that only saves.
        let saving = Self.choice("water", read: false, save: true)
        var other = Run(Self.flow(.settings, original: saving, Self.choice("water", read: false, save: true, .tracker)))
        #expect(other.send(.next(request: .unnecessary)) == [.announce("Nothing has changed")])
    }

    @Test func whatItUses() {
        var run = Run(Self.flow(.settings, Self.water))
        run.send(.setPreset("caffeine"))
        #expect(run.flow.choice.preset == "caffeine")
        // A preset with no save line drops saving.
        run.send(.setPreset("steps"))
        #expect(run.flow.choice == Self.choice("steps"))
        // An id that is no preset is passed over.
        run.send(.setPreset("hrvRMSSD"))
        #expect(run.flow.choice.preset == "steps")
        // Fixed once figures are copied in.
        var copied = Run(Self.flow(.settings, Self.water))
        copied.tracker.copiedCount = 3
        copied.send(.setPreset("caffeine"))
        #expect(copied.flow.choice.preset == "water")
    }

    @Test func copyingSwitchedOff() {
        var run = Run(Self.flow(.settings, Self.choice("steps")))
        run.flags = HealthFlags(copying: false, minimumWordsVersion: 1)
        run.send(.setDestination(.tracker))
        #expect(run.flow.choice.destination == .device)
        // A choice that came in copying is kept on the device at Next.
        var came = Run(Self.flow(.settings, Self.choice("steps", .tracker)))
        came.flags = run.flags
        came.send(.next(request: .unnecessary))
        #expect(came.flow.choice.destination == .device)
        #expect(came.flow.step == .outcome)
    }

    @Test func eventsAStepDoesNotTake() {
        var run = Run(Self.flow(.settings, Self.water))
        let before = run.flow
        for event: HealthFlowEvent in [.continueToSystem, .confirmCopy, .keepOnDevice, .confirmStop(keepCopied: true, removeSaved: false),
                                       .cancelStop, .retry, .done, .systemFinished(.failed), .setCopyPast(true)] {
            #expect(run.send(event) == [], "\(event)")
        }
        #expect(run.flow == before)
        // The explainer has no way out but Continue (25 §4.5).
        run.send(.next(request: .shouldRequest))
        #expect(run.send(.cancel) == [])
        #expect(run.flow.step == .explain)
        run.send(.continueToSystem)
        #expect(run.send(.cancel) == [])
        #expect(run.flow.step == .waiting)
    }

    @Test func cancelWritesNothing() {
        var run = Run(Self.flow(.settings, Self.water))
        #expect(run.send(.cancel) == [.close])
        #expect(run.flow.step == .closed)
        var copy = Self.f4().0
        #expect(copy.send(.cancel) == [.close])
    }

    // MARK: What Apple Health is asked

    @Test func onlyTheTypesTheChangeAdds() {
        // Saving added to a link that reads: only the save type.
        let adding = Self.flow(.settings, original: Self.choice("water"), Self.water)
        #expect(adding.requestRead == [] && adding.requestSave == ["water"])
        // Another preset of another metric: its types.
        let other = Self.flow(.settings, original: Self.choice("water"), Self.choice("caffeine"))
        #expect(other.requestRead == ["caffeine"] && other.requestSave == [])
        // Another preset of the same metric asks nothing new.
        let same = Self.flow(.settings, original: Self.choice("mindfulMinutes"), Self.choice("meditated"))
        #expect(same.requestRead == [] && same.requestSave == [])
        // A take-over and an ask-again ask for all of it.
        let takeOver = Self.flow(.takeOver, original: Self.water, Self.water)
        #expect(takeOver.requestRead == ["water"] && takeOver.requestSave == ["water"])
        let again = HealthLinkFlow.askAgain(Self.water, tracker: "Water", words: Self.words)
        #expect(again.requestRead == ["water"] && again.requestSave == ["water"])
        // A preset's metric, not its id.
        #expect(Self.flow(.settings, Self.choice("weight", save: true)).requestSave == ["bodyMass"])
    }

    @Test func anUnknownAnswerShowsTheExplainer() {
        var run = Run(Self.flow(.settings, Self.water))
        run.send(.next(request: .unknown))
        #expect(run.flow.step == .explain)
    }

    @Test func savingAddedWithoutAsking() {
        var run = Run(Self.flow(.settings, original: Self.choice("water"), Self.water))
        run.flow.saveStatus = .denied
        let effects = run.send(.next(request: .unnecessary))
        #expect(run.flow.outcome == .linked(save: .denied, limitedFrom: nil))
        #expect(effects.first == .apply(HealthApply(choice: Self.water, linkIn: .record)))
    }

    @Test func aLimitedWindowGoesIntoTheChange() {
        var run = Self.f2()
        let effects = run.send(.systemFinished(.completed(save: .allowed, limitedFrom: "2026-09-21")))
        #expect(run.flow.outcome == .linked(save: .allowed, limitedFrom: "2026-09-21"))
        #expect(effects.first == .apply(HealthApply(choice: Self.water, linkIn: .record, receiptRequest: Self.receipt,
                                                    limitedFrom: "2026-09-21")))
        // A window that is no day is none.
        var bad = Self.f2()
        bad.send(.systemFinished(.completed(save: .allowed, limitedFrom: "Sept")))
        #expect(bad.flow.outcome == .linked(save: .allowed, limitedFrom: nil))
    }

    @Test func aSensitiveLinkIsKeptOnTheDevice() {
        var run = Run(Self.flow(.settings, Self.choice("menstrualFlow"), tracker: "Cycle"))
        run.send(.next(request: .shouldRequest))
        run.send(.continueToSystem, at: Self.asked)
        let effects = run.send(.systemFinished(.completed(save: .notApplicable, limitedFrom: nil)))
        guard case .apply(let apply) = effects.first else {
            Issue.record("no apply")
            return
        }
        #expect(apply.linkIn == .device)
        #expect(apply.receiptRequest?.requestedRead == ["menstrualFlow"])
    }

    @Test func aFailedRequestIsTriedAgain() {
        var run = Self.f2()
        #expect(run.send(.systemFinished(.failed)) == [.announce("Apple Health didn’t answer")])
        #expect(run.flow.outcome == .failed)
        // Try again asks again, without the explainer.
        let later = Self.cal.make(2026, 9, 20, 9, 13, 0)
        #expect(run.send(.retry, at: later) == [.requestAccess(read: ["water"], save: ["water"])])
        #expect(run.flow.step == .waiting)
        let effects = run.send(.systemFinished(.completed(save: .allowed, limitedFrom: nil)))
        guard case .apply(let apply) = effects.first else {
            Issue.record("no apply")
            return
        }
        #expect(apply.receiptRequest?.explainedAt == "2026-10-20T08:12:04.000Z")
        #expect(apply.receiptRequest?.requestedAt == "2026-10-20T08:13:00.000Z")
        // Retry only follows a failure.
        #expect(run.send(.retry) == [])
        #expect(run.send(.done) == [.close])
        #expect(run.flow.step == .closed)
    }

    @Test func unavailableWritesNothing() {
        var run = Self.f2()
        #expect(run.send(.systemFinished(.unavailable)) == [.announce("Apple Health isn’t available")])
        #expect(run.flow.outcome == .unavailable)
    }

    // MARK: Stopping

    @Test func stopUsingAppleHealth() {
        var run = Run(HealthLinkFlow.stopping(Self.water, tracker: "Water", words: Self.words))
        run.flow.savedCount = 58
        #expect(run.flow.step == .confirmStop)
        #expect(run.flow.stopping == .all)
        #expect(run.flow.figuresLeave)
        let effects = run.send(.confirmStop(keepCopied: false, removeSaved: true))
        #expect(run.flow.step == .closed)
        // No copied entries, so nothing to delete.
        #expect(effects == [
            .apply(HealthApply(choice: nil, linkIn: .record, removeSaved: true)),
            .toast("Water no longer uses Apple Health. Removed 58 from Apple Health."),
            .close,
        ])
        // Keep using it closes: there is no Choose behind it.
        var kept = Run(HealthLinkFlow.stopping(Self.water, tracker: "Water", words: Self.words))
        #expect(kept.send(.cancelStop) == [.close])
        #expect(kept.flow.step == .closed)
    }

    /// The flow made at the stop step has no `send` to play its haptic, so
    /// the view runs `openingEffects` as the sheet appears (25 §4.3, §8).
    /// A flow that opens on Choose has none: the stop step reached by Next
    /// plays it there (F7).
    @Test func theStopStepOpensWithItsWarning() {
        var stop = HealthLinkFlow.stopping(Self.water, tracker: "Water", words: Self.words)
        #expect(stop.openingEffects == [.haptic(.warning)])
        #expect(stop.send(.cancelStop, now: Self.shown, cal: Self.cal, tracker: Self.facts, flags: Self.flags) == [.close])
        #expect(stop.openingEffects == [])
        #expect(Self.flow(.settings, original: Self.water, Self.choice("water")).openingEffects == [])
        #expect(HealthLinkFlow.askAgain(Self.water, tracker: "Water", words: Self.words).openingEffects == [])
        #expect(HealthLinkFlow.firstRun([Self.choice("steps")], words: Self.words).openingEffects == [])
    }

    /// Saving and copying turned off in one change: one stop step with both
    /// parts (25 §4.3, Build corrections), the copied entries' radio
    /// offered, and a toast that names both.
    @Test func stopSavingAndCopyingInOneChange() {
        var run = Run(Self.flow(.settings, original: Self.choice("water", save: true, .tracker), Self.choice("water")))
        run.flow.consentHere = true
        run.flow.savedCount = 58
        run.tracker.copiedCount = 214
        #expect(run.send(.next(request: .unnecessary)) == [.haptic(.warning)])
        #expect(run.flow.step == .confirmStop)
        #expect(run.flow.stopping == .savingAndCopying)
        #expect(!run.flow.figuresLeave)
        let effects = run.send(.confirmStop(keepCopied: false, removeSaved: true))
        #expect(effects == [
            .apply(HealthApply(choice: Self.choice("water"), linkIn: .record, stopCopying: true, deleteCopied: true, removeSaved: true)),
            .toast("Water no longer saves to Apple Health. Its figures stay on this iPhone from now on. Deleted 214 entries. Removed 58 from Apple Health."),
            .close,
        ])
        // Kept, the toast names the two stops alone.
        var kept = Run(Self.flow(.settings, original: Self.choice("water", save: true, .tracker), Self.choice("water")))
        kept.flow.consentHere = true
        kept.tracker.copiedCount = 214
        kept.send(.next(request: .unnecessary))
        #expect(kept.send(.confirmStop(keepCopied: true, removeSaved: false)) == [
            .apply(HealthApply(choice: Self.choice("water"), linkIn: .record, stopCopying: true)),
            .toast("Water no longer saves to Apple Health. Its figures stay on this iPhone from now on."),
            .close,
        ])
    }

    @Test func stoppingWhatALinkDid() {
        let copying = Self.choice("steps", .tracker)
        var run = Run(HealthLinkFlow.stopping(copying, tracker: "Steps", words: Self.words))
        run.tracker.copiedCount = 214
        #expect(run.flow.stopping == .reading)
        #expect(!run.flow.figuresLeave)
        let effects = run.send(.confirmStop(keepCopied: false, removeSaved: true))
        #expect(effects == [
            .apply(HealthApply(choice: nil, linkIn: .record, stopCopying: true, deleteCopied: true)),
            .toast("Steps no longer fills in from Apple Health. Deleted 214 entries."),
            .close,
        ])
        let saveOnly = HealthLinkFlow.stopping(Self.choice("water", read: false, save: true), tracker: "Water", words: Self.words)
        #expect(saveOnly.stopping == .saving)
        // A sensitive link is the device's to remove.
        var mood = Run(HealthLinkFlow.stopping(Self.choice("stateOfMind"), tracker: "Mood", words: Self.words))
        guard case .apply(let apply) = mood.send(.confirmStop(keepCopied: true, removeSaved: false)).first else {
            Issue.record("no apply")
            return
        }
        #expect(apply.linkIn == .device && apply.choice == nil)
    }

    @Test func whatAChangeTurnsOff() {
        func stopping(_ original: HealthChoice, _ choice: HealthChoice) -> HealthWords.Stopping? {
            Self.flow(.settings, original: original, choice).stopping
        }
        #expect(stopping(Self.water, Self.choice("water", read: false, save: true)) == .reading)
        #expect(stopping(Self.water, Self.choice("water")) == .saving)
        #expect(stopping(Self.choice("steps", .tracker), Self.choice("steps")) == .copying)
        #expect(stopping(Self.choice("water", save: true, .tracker), Self.choice("water")) == .savingAndCopying)
        // Reading off ends copying with it: the reading stop's words say so.
        #expect(stopping(Self.choice("water", save: true, .tracker), Self.choice("water", read: false, save: true)) == .reading)
        #expect(stopping(Self.choice("water"), Self.water) == nil)
        #expect(Self.flow(.settings, Self.water).stopping == nil)
        // Reading stops on figures kept here: they leave the tracker.
        #expect(Self.flow(.settings, original: Self.water, Self.choice("water", read: false, save: true)).figuresLeave)
        #expect(!Self.flow(.settings, original: Self.choice("water", .tracker), Self.choice("water", read: false, save: true)).figuresLeave)
    }

    @Test func stopSavingAsPartOfAChange() {
        var run = Run(Self.flow(.settings, original: Self.water, Self.choice("water")))
        run.flow.savedCount = 4
        run.send(.next(request: .unnecessary))
        #expect(run.flow.step == .confirmStop)
        // Keep using it goes back to Choose, with the choice as it was left.
        #expect(run.send(.cancelStop) == [])
        #expect(run.flow.step == .choose)
        #expect(run.flow.choice == Self.choice("water"))
        run.send(.next(request: .unnecessary))
        // The radio is not offered for a stop of saving, so Delete them is passed over.
        run.tracker.copiedCount = 9
        let effects = run.send(.confirmStop(keepCopied: false, removeSaved: true))
        #expect(effects == [
            .apply(HealthApply(choice: Self.choice("water"), linkIn: .record, removeSaved: true)),
            .toast("Water no longer saves to Apple Health. Removed 4 from Apple Health."),
            .close,
        ])
    }

    @Test func stopCopyingAndDeleteThem() {
        var (run, _) = Self.f7()
        run.tracker.copiedCount = 1
        let effects = run.send(.confirmStop(keepCopied: false, removeSaved: true))
        #expect(effects == [
            .apply(HealthApply(choice: Self.choice("steps"), linkIn: .record, stopCopying: true, deleteCopied: true)),
            .toast("Its figures stay on this iPhone from now on. Deleted 1 entry."),
            .close,
        ])
    }

    // MARK: Copying

    @Test func onlyCopyingAdded() {
        var run = Run(Self.flow(.settings, original: Self.choice("steps"), Self.choice("steps", .tracker), tracker: "Steps"))
        run.send(.next(request: .unnecessary))
        #expect(run.flow.step == .confirmCopy)
        let effects = run.send(.confirmCopy)
        let consent = CopyConsent(confirmedAt: "2026-10-20T08:12:04.000Z", wordsVersion: 1, from: "2026-10-20", copyPast: false,
                                  repo: .publicRepo, origin: .settings)
        #expect(effects == [.apply(HealthApply(choice: Self.choice("steps", .tracker), linkIn: .record, consent: consent)),
                            .toast("Saved."), .close])
        // Kept on the device after all, the change is none.
        var kept = Run(Self.flow(.settings, original: Self.choice("steps"), Self.choice("steps", .tracker), tracker: "Steps"))
        kept.send(.next(request: .unnecessary))
        #expect(kept.send(.keepOnDevice) == [.close])
    }

    @Test func alsoCopyTheDaysAlreadyHere() {
        var (run, _) = Self.f4()
        // No earlier day shown: the box is not there to tick.
        run.send(.setCopyPast(true))
        #expect(!run.flow.choice.copyPast)
        run.flow.pastFrom = "2026-03-12"
        run.send(.setCopyPast(true))
        #expect(run.flow.choice.copyPast)
        guard case .apply(let apply) = run.send(.confirmCopy).first else {
            Issue.record("no apply")
            return
        }
        #expect(apply.consent?.copyPast == true)
        #expect(apply.consent?.pastFrom == "2026-03-12")
        #expect(apply.choice?.copyPast == true)
        // A day that is not before today is no history.
        var (late, _) = Self.f4()
        late.flow.pastFrom = "2026-10-20"
        late.send(.setCopyPast(true))
        #expect(!late.flow.choice.copyPast)
    }

    /// The box starts off (25 §4.4): a choice handed in with `copyPast`
    /// set is no consent to copy the earlier days until it is ticked.
    @Test func theCopyPastBoxStartsOff() {
        var run = Run(Self.flow(.settings, Self.choice("steps", .tracker, copyPast: true), tracker: "Steps"))
        run.flow.pastFrom = "2026-03-12"
        #expect(!run.flow.choice.copyPast)
        run.send(.next(request: .unnecessary))
        #expect(run.flow.step == .confirmCopy)
        #expect(!run.flow.choice.copyPast)
        guard case .apply(let apply) = run.send(.confirmCopy).first else {
            Issue.record("no apply")
            return
        }
        #expect(apply.consent?.copyPast == false && apply.consent?.pastFrom == nil)
        #expect(apply.choice?.copyPast == false)
    }

    @Test func theCopiedFiguresInAGroupsSpace() {
        var (run, _) = Self.f4()
        run.tracker.repo = .groupSpace
        guard case .apply(let apply) = run.send(.confirmCopy).first else {
            Issue.record("no apply")
            return
        }
        #expect(apply.consent?.repo == .groupSpace)
    }

    @Test func copyingAgainWhereThisDeviceHoldsNoConsent() {
        let copying = Self.choice("steps", save: false, .tracker)
        // The record copies and this device has no consent: the copy step, in take-over words.
        var run = Run(Self.flow(.settings, original: copying, copying, tracker: "Steps"))
        #expect(run.flow.copyAdded && run.flow.copyTakesOver)
        // With a consent here, saving added needs no copy step.
        var held = Run(Self.flow(.settings, original: Self.choice("water", .tracker), Self.choice("water", save: true, .tracker)))
        held.flow.consentHere = true
        #expect(!held.flow.copyAdded)
        held.send(.next(request: .shouldRequest))
        #expect(held.flow.step == .explain)
        // Unchanged, it is Nothing has changed; asked again, the consent is the take-over's.
        #expect(run.send(.next(request: .unnecessary)) == [.announce("Nothing has changed")])
        var again = Run(HealthLinkFlow.askAgain(copying, tracker: "Steps", words: Self.words))
        again.send(.next(request: .unnecessary))
        #expect(again.flow.step == .confirmCopy)
        guard case .apply(let apply) = again.send(.confirmCopy).first else {
            Issue.record("no apply")
            return
        }
        #expect(apply.consent?.origin == .takeOver)
    }

    // MARK: Taking over

    @Test func takingOverOnThisDevice() {
        let record = Self.choice("water", save: true, .tracker)
        var run = Run(Self.flow(.takeOver, original: record, record))
        // The record's choices are read rows: nothing changes them here.
        run.send(.setSave(false))
        run.send(.setDestination(.device))
        #expect(run.flow.choice == record)
        run.send(.next(request: .shouldRequest))
        #expect(run.flow.step == .confirmCopy)
        #expect(run.flow.copyTakesOver)
        run.send(.confirmCopy)
        #expect(run.flow.step == .explain)
        run.send(.continueToSystem, at: Self.asked)
        let effects = run.send(.systemFinished(.completed(save: .allowed, limitedFrom: nil)))
        guard case .apply(let apply) = effects.first else {
            Issue.record("no apply")
            return
        }
        #expect(apply.consent?.origin == .takeOver)
        #expect(apply.receiptRequest == Self.receipt)
        #expect(!apply.stopCopying)
        #expect(effects.last == .announce("Water uses Apple Health on this iPhone"))
    }

    /// `Keep on this iPhone` in take-over words declines copying from this
    /// device only: the record keeps copying (25 §9.3: a take-over leaves
    /// the record alone), with no stop step, and this device is left as
    /// §5.2's *copying held*.
    @Test func takingOverButKeepingItOnThisDevice() {
        let record = Self.choice("water", save: true, .tracker)
        var run = Run(Self.flow(.takeOver, original: record, record))
        run.send(.next(request: .unnecessary))
        #expect(run.flow.step == .confirmCopy)
        let effects = run.send(.keepOnDevice)
        #expect(run.flow.choice == record)
        #expect(run.flow.stopping == nil)
        #expect(run.flow.step == .outcome)
        #expect(effects == [
            .apply(HealthApply(choice: record, linkIn: .record)),
            .haptic(.success),
            .announce("Water uses Apple Health on this iPhone"),
        ])
        // Through Apple's sheet the same: the receipt, and no consent.
        var asked = Run(Self.flow(.takeOver, original: record, record))
        asked.send(.next(request: .shouldRequest))
        asked.send(.keepOnDevice)
        #expect(asked.flow.step == .explain)
        asked.send(.continueToSystem, at: Self.asked)
        #expect(asked.send(.systemFinished(.completed(save: .allowed, limitedFrom: nil))).first
            == .apply(HealthApply(choice: record, linkIn: .record, receiptRequest: Self.receipt)))
    }

    /// The same where copying is held in settings: saving stopped, then
    /// `Keep on this iPhone` at the copy step, which reads as a take-over.
    /// Copying goes on for the record, and the toast is saving's alone.
    @Test func aHeldCopyKeptOnThisDeviceInSettings() {
        var run = Run(Self.flow(.settings, original: Self.choice("water", save: true, .tracker), Self.choice("water", .tracker)))
        #expect(run.send(.next(request: .unnecessary)) == [.haptic(.warning)])
        #expect(run.flow.stopping == .saving)
        #expect(run.send(.confirmStop(keepCopied: true, removeSaved: false)) == [])
        #expect(run.flow.step == .confirmCopy && run.flow.copyTakesOver)
        #expect(run.send(.keepOnDevice) == [
            .apply(HealthApply(choice: Self.choice("water", .tracker), linkIn: .record)),
            .toast("Water no longer saves to Apple Health."),
            .close,
        ])
        // Asked again on a link that copies: declined here, the record is as it was.
        let copying = Self.choice("steps", .tracker)
        var again = Run(HealthLinkFlow.askAgain(copying, tracker: "Steps", words: Self.words))
        again.send(.next(request: .unnecessary))
        #expect(again.flow.step == .confirmCopy)
        let effects = again.send(.keepOnDevice)
        #expect(again.flow.step == .outcome)
        #expect(effects == [.apply(HealthApply(choice: copying, linkIn: .record)), .haptic(.success), .announce("Steps uses Apple Health")])
    }

    // MARK: New tracker and first run

    @Test func newTrackerMakesItsOwnToast() {
        var run = Run(Self.flow(.newTracker, Self.water))
        run.send(.next(request: .shouldRequest))
        run.send(.continueToSystem, at: Self.asked)
        let effects = run.send(.systemFinished(.completed(save: .denied, limitedFrom: nil)))
        #expect(run.flow.step == .closed)
        #expect(run.flow.outcome == .linked(save: .denied, limitedFrom: nil))
        #expect(effects == [.apply(HealthApply(choice: Self.water, linkIn: .record, receiptRequest: Self.receipt)), .close])
        // Asked nothing, it is made at once.
        var quiet = Run(Self.flow(.newTracker, Self.choice("steps")))
        #expect(quiet.send(.next(request: .unnecessary)) == [.apply(HealthApply(choice: Self.choice("steps"), linkIn: .record)), .close])
    }

    @Test func newTrackerWithAppleHealthRestricted() {
        var run = Run(Self.flow(.newTracker, Self.water))
        run.send(.next(request: .shouldRequest))
        run.send(.continueToSystem)
        // Made without a link: the flow writes none and closes.
        #expect(run.send(.systemFinished(.restricted)) == [.close])
        #expect(run.flow.outcome == .restricted)
        // A failed request shows the outcome, to try again.
        var failed = Run(Self.flow(.newTracker, Self.water))
        failed.send(.next(request: .shouldRequest))
        failed.send(.continueToSystem)
        #expect(failed.send(.systemFinished(.failed)) == [.announce("Apple Health didn’t answer")])
        #expect(failed.flow.step == .outcome)
    }

    @Test func firstRunWithoutAsking() {
        var run = Run(HealthLinkFlow.firstRun([Self.choice("steps"), Self.choice("weight")], words: Self.words))
        #expect(run.send(.next(request: .unnecessary)) == [.recordRequest(HealthReceipt(wordsVersion: 1)), .close])
        // A failed or restricted request goes on with nothing recorded.
        var failed = Run(HealthLinkFlow.firstRun([Self.choice("steps")], words: Self.words))
        failed.send(.next(request: .shouldRequest))
        failed.send(.continueToSystem)
        #expect(failed.send(.systemFinished(.failed)) == [.close])
        #expect(failed.flow.outcome == .failed)
        // First run asks to read the weight's metric, and never to save.
        let weight = HealthLinkFlow.firstRun([Self.choice("weight", save: true), Self.choice("weight")], words: Self.words)
        #expect(weight.requestRead == ["bodyMass"] && weight.requestSave == [])
    }
}

// MARK: - HealthJoinConsentTests

/// A challenge's Join sheet (25 §3.5, §9.6 W11 and W12): each state's card,
/// from the gate's own states, and the consent a Join gives.
@Suite struct HealthJoinConsentTests {
    typealias Case = HealthGateTests.Case
    static let words = DateWords(locale: JSCoreFixture.enUS, cal: JSCoreFixture.london)

    func steps() throws -> HealthPreset { try #require(HealthPresets.preset("steps")) }

    func card(_ state: HealthLinkState, preset: HealthPreset, start: String? = "2026-11-01", group: Bool = false,
              flags: HealthFlags = HealthFlags(copying: true, minimumWordsVersion: 1)) -> HealthJoinConsent.Card {
        HealthJoinConsent.card(state: state, preset: preset, trackerName: "Steps", challengeStart: start, today: "2026-10-20",
                               isGroup: group, device: .iPhone, words: Self.words, flags: flags)
    }

    /// B with its figures on this device only.
    static var deviceOnly: Case { Case.b.with { $0.link?.publish = false; $0.link?.publishFrom = nil } }

    @Test func w11ADeviceOnlyTracker() throws {
        let state = Self.deviceOnly.state()
        let card = card(state, preset: try steps())
        #expect(card.descriptionSuffix == " Its figures from Apple Health stay on this iPhone, so they count only once you copy them in.")
        #expect(card.checkbox?.label == "Copy my steps into Steps")
        #expect(card.checkbox?.description == "Each day’s steps from November 1 becomes public data, like an unlisted link.")
        #expect(card.blocker == "Tick “Copy my steps” to count Steps, or pick a new tracker.")
        #expect(card.disabledReason == nil)
    }

    @Test func aGroupsChallengeAndOneUnderWay() throws {
        let state = Self.deviceOnly.state()
        let group = card(state, preset: try steps(), group: true)
        #expect(group.checkbox?.description == "Each day’s steps from November 1 goes into the group’s space.")
        // Begun already: from its first day, which the consent copies as
        // history (`pastFrom`), so the box names the first day it makes
        // public. With no first day, or one that is no day: from today.
        #expect(card(state, preset: try steps(), start: "2026-10-01").checkbox?.description
            == "Each day’s steps from October 1 becomes public data, like an unlisted link.")
        for start in [nil, "soon"] {
            #expect(card(state, preset: try steps(), start: start).checkbox?.description.contains("October 20") == true, "\(start ?? "nil")")
        }
        // The box names the first day the consent the Join gives copies, whichever it is.
        for start in ["2026-10-01", "2026-10-20", "2026-11-01", nil, "soon"] {
            let consent = HealthJoinConsent.consent(challengeStart: start, today: "2026-10-20", repo: .publicRepo, now: Date(timeIntervalSince1970: 0))
            let first = try #require(JSCoreFixture.london.parseLocal(day: consent.pastFrom ?? consent.from))
            let named = Self.words.string(first, .dayMonthLong)
            #expect(card(state, preset: try steps(), start: start).checkbox?.description.contains(named) == true, "\(start ?? "nil")")
        }
        // An event preset reads `each workout`.
        let workouts = try #require(HealthPresets.preset("workouts"))
        #expect(card(state, preset: workouts).checkbox?.label == "Copy my workouts into Steps")
        #expect(card(state, preset: workouts).checkbox?.description.hasPrefix("Each workout from") == true)
    }

    @Test func everyStatesCard() throws {
        let steps = try steps()
        // Already copying from here: 13's card.
        #expect(card(Case.b.state(), preset: steps) == .unchanged)
        // Copying from another device, none here (copying held): already
        // copied into the account, so 13's card, and nothing the Join
        // writes moves the other device's day.
        #expect(card(Case.b.with { $0.copy = nil }.state(), preset: steps) == .unchanged)
        #expect(card(Case.b.with { $0.copy?.wordsVersion = 0 }.state(), preset: steps) == .unchanged)
        let elsewhere = "It fills in from Apple Health on another device. Join from there, or pick a new tracker."
        #expect(card(Case.b.with { $0.entry = nil }.state(), preset: steps) == HealthJoinConsent.Card(disabledReason: elsewhere))
        #expect(card(Case.b.with { $0.facts.available = false }.state(), preset: steps) == HealthJoinConsent.Card(disabledReason: elsewhere))
        #expect(card(Case.b.with { $0.facts.request = .shouldRequest }.state(), preset: steps)
            == HealthJoinConsent.Card(disabledReason: "Apple Health needs to ask this iPhone again. Do that in Steps’s settings, or pick a new tracker."))
        #expect(card(Case.b.with { $0.tracker.archived = true }.state(), preset: steps) == .unchanged)
        #expect(card(Case(offer: .link(["steps"])).state(), preset: steps) == .unchanged)
    }

    @Test func aSensitiveTypeCannotCount() throws {
        let flow = try #require(HealthPresets.preset("menstrualFlow"))
        let local = HealthDeviceEntry(syncHere: true, localLink: ["metric": "menstrualFlow", "direction": "read"])
        let state = HealthGate.state(link: HealthGate.effectiveLink(record: nil, device: local)?.link, source: .device, entry: local,
                                     tracker: Case().tracker, facts: Case().facts, offer: .noOffer, flags: Case().flags)
        let sensitive = HealthJoinConsent.Card(disabledReason: "Its figures from Apple Health never leave this iPhone, so it can’t count.")
        #expect(card(state, preset: flow) == sensitive)
        // Whatever the state says of its figures, a sensitive preset never counts.
        #expect(card(Self.deviceOnly.state(), preset: flow) == sensitive)
    }

    /// The record copies from the phone; the iPad syncs the tracker and
    /// holds no consent. Joining from the iPad offers no box and gives no
    /// consent, so the phone's copying goes on (§9.3, P17's `publishFrom`).
    @Test func joiningWhereCopyingIsHeldLeavesTheOtherDevice() throws {
        let phone = Case.b.with { $0.link?.publishFrom = "2026-10-01"; $0.copy?.from = "2026-10-01" }
        #expect(phone.with { $0.day = "2026-11-02" }.publish() == .publish(backfill: false))
        let pad = phone.with { $0.entry = HealthDeviceEntry(syncHere: true); $0.facts.device = .iPad }
        guard case .active(let active) = pad.state() else {
            Issue.record("not active")
            return
        }
        #expect(active.summary.figures == .copiedElsewhere)
        #expect(card(pad.state(), preset: try steps()) == .unchanged)
        #expect(phone.with { $0.day = "2026-11-02" }.publish() == .publish(backfill: false))
    }

    /// With copying switched off (`FeatureFlags.healthCopying`, the App
    /// Review fallback: 25 §0 item 7, §10.2), no card offers the consent: a
    /// tracker Apple Health fills in cannot count, and says so.
    @Test func copyingSwitchedOffOffersNoConsent() throws {
        let off = HealthFlags(copying: false, minimumWordsVersion: 1)
        let cannot = HealthJoinConsent.Card(disabledReason: "Its figures from Apple Health never leave this iPhone, so it can’t count.")
        let deviceOnly = Self.deviceOnly.with { $0.flags = off }
        #expect(card(deviceOnly.state(), preset: try steps(), flags: off) == cannot)
        // The gate would hold every publish, so even a tracker copying from here cannot count now.
        #expect(Case.b.with { $0.flags = off }.publish() == .hold(.copyingOff))
        #expect(card(Case.b.with { $0.flags = off }.state(), preset: try steps(), flags: off) == cannot)
        // A link that only saves is the person's own logs, and no link is 13's card.
        let water = try #require(HealthPresets.preset("water"))
        #expect(card(Case.saving.with { $0.link?.direction = .write }.state(), preset: water, flags: off) == .unchanged)
        #expect(card(Case(offer: .link(["steps"])).state(), preset: try steps(), flags: off) == .unchanged)
    }

    @Test func aLinkThatOnlySaves() throws {
        let water = try #require(HealthPresets.preset("water"))
        let saving = Case.saving.with { $0.link?.direction = .write }
        #expect(card(saving.state(), preset: water) == .unchanged)
        #expect(card(saving.with { $0.entry = nil }.state(), preset: water) == .unchanged)
    }

    @Test func w12TheConsentAJoinGives() {
        let now = JSCoreFixture.london.make(2026, 9, 20, 18, 30)
        let begun = HealthJoinConsent.consent(challengeStart: "2026-10-01", today: "2026-10-20", repo: .publicRepo, now: now)
        #expect(begun == CopyConsent(confirmedAt: "2026-10-20T17:30:00.000Z", wordsVersion: 1, from: "2026-10-20", copyPast: true,
                                     pastFrom: "2026-10-01", repo: .publicRepo, origin: .challengeJoin))
        let later = HealthJoinConsent.consent(challengeStart: "2026-11-01", today: "2026-10-20", repo: .groupSpace, now: now)
        #expect(later.from == "2026-11-01" && !later.copyPast && later.pastFrom == nil && later.origin == .challengeJoin)
        #expect(later.repo == .groupSpace)
        let none = HealthJoinConsent.consent(challengeStart: nil, today: "2026-10-20", repo: .publicRepo, now: now)
        #expect(none.from == "2026-10-20" && !none.copyPast && none.pastFrom == nil)
        // A first day that is no day is none; one that is today takes no history.
        #expect(HealthJoinConsent.consent(challengeStart: "1 Oct", today: "2026-10-20", repo: .publicRepo, now: now) == none)
        #expect(HealthJoinConsent.consent(challengeStart: "2026-10-20", today: "2026-10-20", repo: .publicRepo, now: now) == none)
    }

    /// The gate takes the consent as given: P20, and the challenge's days
    /// from its first day as history only.
    @Test func theGateReadsAJoinsConsent() {
        let consent = HealthJoinConsent.consent(challengeStart: "2026-10-01", today: "2026-10-20", repo: .publicRepo,
                                                now: JSCoreFixture.london.make(2026, 9, 20, 18, 30))
        let joined = Case.b.with { $0.copy = consent }
        #expect(joined.with { $0.day = "2026-10-05"; $0.mode = .copyPast }.publish() == .publish(backfill: true))
        #expect(joined.with { $0.day = "2026-10-05" }.publish() == .hold(.beforeFrom))
        #expect(joined.with { $0.day = "2026-09-30"; $0.mode = .copyPast }.publish() == .hold(.beforeFrom))
        #expect(joined.publish() == .publish(backfill: false))
        // One yet to begin copies from its first day.
        let later = Case.b.with {
            $0.copy = HealthJoinConsent.consent(challengeStart: "2026-11-01", today: "2026-10-20", repo: .publicRepo,
                                                now: JSCoreFixture.london.make(2026, 9, 20, 18, 30))
            $0.link?.publishFrom = "2026-11-01"
        }
        #expect(later.with { $0.day = "2026-10-25" }.publish() == .hold(.beforeFrom))
        #expect(later.with { $0.day = "2026-11-01" }.publish() == .publish(backfill: false))
    }
}

// MARK: - HealthReviewTests

/// The Apple Health screen (25 §6, §9.6 Q1, Q2, W10) and the row's value
/// that opens it (§3.4).
@Suite struct HealthReviewTests {
    static let words = HealthWords.Context(device: .iPhone, dates: DateWords(locale: JSCoreFixture.enUS, cal: JSCoreFixture.london),
                                           spaces: true)
    static let flags = HealthFlags(copying: true, minimumWordsVersion: 1)

    static func tracker(_ rkey: String, _ name: String, health: JSONObject? = nil, extra: JSONObject = [:]) -> TrackerRef {
        var value: JSONObject = ["name": .string(name)]
        if let health { value["health"] = .object(health) }
        value.merge(extra) { _, new in new }
        return RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.number/\(rkey)", rkey: rkey,
                          collection: TrackerCollection.number.nsid, value: value)
    }

    static let water: JSONObject = ["metric": "water", "direction": "both", "aggregation": "sum"]
    static let synced = HealthDeviceEntry(syncHere: true, metric: "water")

    func rows(_ trackers: [TrackerRef], _ device: HealthDeviceState, facts: [String: HealthDeviceFacts] = [:]) -> HealthReview.Sections {
        HealthReview.rows(trackers: trackers, device: device, facts: facts, flags: Self.flags, words: Self.words)
    }

    @Test func q1SortedByName() {
        let trackers = ["Water", "steps", "Äpfel"].enumerated().map { Self.tracker("t\($0.offset)", $0.element, health: Self.water) }
        let device = HealthDeviceState(trackers: Dictionary(uniqueKeysWithValues: trackers.map { ($0.uri, Self.synced) }))
        let sections = rows(trackers, device)
        #expect(sections.here.map(\.name) == ["Äpfel", "steps", "Water"])
        #expect(sections.elsewhere.isEmpty)
    }

    @Test func q2ARecordLinkThisDeviceDoesNotSync() {
        let steps = Self.tracker("s", "Steps", health: ["metric": "steps", "direction": "read", "aggregation": "sum", "publish": true,
                                                        "publishFrom": "2026-10-20"])
        let sections = rows([steps], HealthDeviceState())
        #expect(sections.here.isEmpty)
        #expect(sections.elsewhere == [HealthReview.Row(id: steps.uri, name: "Steps", label: nil, line: "Reads steps · Copied into the tracker",
                                                        here: false)])
        // An entry that does not sync it is elsewhere too.
        let notHere = HealthDeviceState(trackers: [steps.uri: HealthDeviceEntry(syncHere: false, metric: "steps")])
        #expect(rows([steps], notHere).elsewhere.map(\.id) == [steps.uri])
    }

    @Test func w10TheRowsValue() {
        #expect(HealthReview.settingsValue(linkedCount: 1) == "1 tracker")
        #expect(HealthReview.settingsValue(linkedCount: 3) == "3 trackers")
        #expect(HealthReview.settingsValue(linkedCount: 0) == "Not used")
        #expect(HealthReview.settingsValue(linkedCount: nil) == nil)
    }

    @Test func aRowsParts() {
        let water = Self.tracker("w", "Water", health: Self.water, extra: ["color": "moss"])
        let sections = rows([water], HealthDeviceState(trackers: [water.uri: Self.synced]))
        #expect(sections.here == [HealthReview.Row(id: water.uri, name: "Water", label: .moss,
                                                   line: "Reads water, saves what you log · Only on this iPhone", here: true)])
        #expect(HealthWords.reviewRowLabel(tracker: "Water", line: sections.here[0].line)
            == "Water, Reads water, saves what you log · Only on this iPhone")
    }

    @Test func eachStatusALineAdds() {
        let water = Self.tracker("w", "Water", health: Self.water)
        let device = HealthDeviceState(trackers: [water.uri: Self.synced])
        func line(_ facts: HealthDeviceFacts) -> String? {
            rows([water], device, facts: [water.uri: facts]).here.first?.line
        }
        let base = HealthDeviceFacts(available: true, request: .unnecessary, save: .allowed, hasFigures: true, device: .iPhone)
        #expect(line(base) == "Reads water, saves what you log · Only on this iPhone")
        var asks = base
        asks.request = .shouldRequest
        #expect(line(asks) == "Reads water, saves what you log · Only on this iPhone · Needs to ask again")
        var denied = base
        denied.save = .denied
        #expect(line(denied) == "Reads water, saves what you log · Only on this iPhone · Saving not allowed")
        let archived = Self.tracker("w", "Water", health: Self.water, extra: ["archivedAt": "2026-10-01T00:00:00.000Z"])
        #expect(rows([archived], device).here.first?.line == "Reads water, saves what you log · Only on this iPhone · Paused while archived")
        // Elsewhere, an archived tracker is paused there too.
        #expect(rows([archived], HealthDeviceState()).elsewhere.first?.line
            == "Reads water, saves what you log · Only on that device · Paused while archived")
    }

    @Test func aSensitiveLinkOnlyThisDeviceKnows() {
        let mood = Self.tracker("m", "Mood")
        let local = HealthDeviceEntry(syncHere: true, metric: "stateOfMind",
                                      localLink: ["metric": "stateOfMind", "direction": "read", "aggregation": "latest"])
        let sections = rows([mood], HealthDeviceState(trackers: [mood.uri: local]))
        #expect(sections.here.map(\.line) == ["Reads state of mind · Only on this iPhone"])
        #expect(HealthReview.linkedCount(trackers: [mood], device: HealthDeviceState(trackers: [mood.uri: local])) == 1)
    }

    @Test func whatHasNoRow() {
        let plain = Self.tracker("p", "Reading")
        // A device entry with no link, and one for a tracker this account does not have.
        let device = HealthDeviceState(trackers: [plain.uri: HealthDeviceEntry(syncHere: true),
                                                  "at://did:plc:bob/to.atpota.tracker.number/x": Self.synced])
        let sections = rows([plain], device)
        #expect(sections.isEmpty)
        #expect(HealthReview.linkedCount(trackers: [plain], device: device) == 0)
        #expect(!HealthReview.Sections(here: [], elsewhere: [HealthReview.Row(id: "a", name: "", label: nil, line: "", here: false)]).isEmpty)
    }

    @Test func theCountBehindTheValue() {
        let water = Self.tracker("w", "Water", health: Self.water)
        let steps = Self.tracker("s", "Steps", health: ["metric": "steps", "direction": "read"])
        let mood = Self.tracker("m", "Mood")
        let plain = Self.tracker("p", "Reading")
        let device = HealthDeviceState(trackers: [
            mood.uri: HealthDeviceEntry(syncHere: true, localLink: ["metric": "stateOfMind", "direction": "read"]),
        ])
        // Record links from every device, and this device's own.
        #expect(HealthReview.linkedCount(trackers: [water, steps, mood, plain], device: device) == 3)
        #expect(HealthReview.settingsValue(linkedCount: HealthReview.linkedCount(trackers: [water, steps, mood, plain], device: device))
            == "3 trackers")
    }
}
