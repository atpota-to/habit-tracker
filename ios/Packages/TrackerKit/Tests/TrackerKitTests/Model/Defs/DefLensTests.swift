import Foundation
import Testing
import TrackerKit

/// The shared def lenses of `Model/Defs/` (01 §2.2, §4.6): every property
/// of every lens reads and writes its own key, and the keys, kinds and
/// defaults are the lexicon files' own, read where they are (00 C-51).
///
/// 01 §6.13's rows about these lenses (4, 9 and 10) are in
/// `LensRoundTripTests`.
@Suite struct DefLensTests {
    // MARK: One typed property of a lens

    struct Prop<L: LexiconObject> {
        /// The JSON key.
        let key: String
        /// A value the property can hold, as the record holds it.
        let sample: JSONValue
        /// What the getter gives when the key is missing: nil, or the
        /// property's fallback.
        let fallback: JSONValue?
        /// The property is an enum, so a string that is no case of it reads
        /// as nil.
        let isEnum: Bool
        /// The typed getter's answer, as JSON.
        let read: (L) -> JSONValue?
        /// The typed setter: with the sample, or with nil.
        let write: (inout L, Bool) -> Void
    }

    static func prop<L: LexiconObject, T: JSONConvertible & Equatable>(
        _ key: String, _ path: WritableKeyPath<L, T?>, _ sample: T, isEnum: Bool = false
    ) -> Prop<L> {
        Prop(
            key: key, sample: sample.json, fallback: nil, isEnum: isEnum,
            read: { $0[keyPath: path]?.json },
            write: { lens, set in lens[keyPath: path] = set ? sample : nil })
    }

    static func choice<L: LexiconObject, T: LexEnum>(_ key: String, _ path: WritableKeyPath<L, T?>, _ sample: T) -> Prop<L> {
        prop(key, path, sample, isEnum: true)
    }

    /// A property that is never nil: it reads `fallback` for a missing key.
    static func prop<L: LexiconObject, T: JSONConvertible & Equatable>(
        _ key: String, _ path: WritableKeyPath<L, T>, _ sample: T, fallback: T
    ) -> Prop<L> {
        Prop(
            key: key, sample: sample.json, fallback: fallback.json, isEnum: false,
            read: { $0[keyPath: path].json },
            write: { lens, set in
                if set { lens[keyPath: path] = sample } else { lens.remove(key) }
            })
    }

    // MARK: One lens and what the lexicons say of it

    struct Def<L: LexiconObject> {
        /// The def's name in the lexicons: `goal` for `#goal`. nil for a
        /// blob, which is a type of the lexicon language and no def.
        let name: String?
        /// The lexicons that declare it (01 §1.2).
        let declaredIn: [TrackerCollection]
        let props: [Prop<L>]
        /// Keys the web writes that no lexicon declares (01 §2.10).
        var offLexicon: Set<String> = []
        /// What the lens's `effective…` properties give for an object with
        /// no keys, by the key each stands in for.
        var defaults: [String: JSONValue] = [:]
        /// The ones of `defaults` that are the web's and no lexicon
        /// `default`.
        var websOwnDefaults: Set<String> = []
    }

    protocol Checked {
        var label: String { get }
        var name: String? { get }
        func checkReadsAndWrites() throws
        func checkAgainst(_ lexicons: [LexiconFiles.Lexicon])
    }

    /// Values of every kind, to put where a property expects one kind.
    fileprivate static let anything: [JSONValue] = [
        .null, true, false, 0, 7, -1, 1.5, "", "2", "true", "hologram", [], [1, "a"], [:], ["a": 1],
    ]

    /// Whether a property whose sample is `sample` reads `value` as
    /// something: the kinds match.
    fileprivate static func takes(_ value: JSONValue, like sample: JSONValue, isEnum: Bool) -> Bool {
        switch (sample, value) {
        case (.string, .string): !isEnum
        case (.int, .int), (.bool, .bool), (.array, .array), (.object, .object): true
        default: false
        }
    }

    /// Whether `value` is what a lexicon property's schema allows.
    fileprivate static func fits(_ value: JSONValue, _ schema: JSONObject) -> Bool {
        switch schema["type"]?.stringValue {
        case "string":
            guard let text = value.stringValue else { return false }
            if let allowed = schema["enum"]?.arrayValue, !allowed.contains(.string(text)) { return false }
            if let most = schema["maxLength"]?.intValue, text.utf8.count > most { return false }
            if let most = schema["maxGraphemes"]?.intValue, text.count > most { return false }
            return true
        case "integer":
            guard case .int(let number) = value else { return false }
            if let least = schema["minimum"]?.intValue, number < least { return false }
            if let most = schema["maximum"]?.intValue, number > most { return false }
            return true
        case "boolean":
            return value.boolValue != nil
        case "array":
            guard let items = value.arrayValue, let item = schema["items"]?.objectValue else { return false }
            if let most = schema["maxLength"]?.intValue, items.count > most { return false }
            return items.allSatisfy { fits($0, item) }
        case "ref", "blob":
            return value.objectValue != nil
        default:
            return false
        }
    }

    // MARK: The lenses

    private static let uri = "at://did:plc:abc/to.atpota.tracker.number/3kabc"
    private static let blob: JSONObject = ["$type": "blob", "ref": ["$link": "bafkreiabc"], "mimeType": "image/jpeg", "size": 12345]

    static func goal() -> Def<Goal> {
        Def(
            name: "goal", declaredIn: [.number, .time, .list, .dataset, .game, .challenge],
            props: [
                choice("type", \.type, .reach),
                choice("basis", \.basis, .field),
                prop("key", \.key, "weight"),
                choice("aggregation", \.aggregation, .latest),
                choice("direction", \.direction, .decrease),
                prop("targetValue", \.targetValue, 4000),
                prop("min", \.min, -5),
                prop("max", \.max, 90),
                prop("deadline", \.deadline, "2026-12-31T00:00:00.000Z"),
                prop("cadence", \.cadence, Cadence(raw: ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80])),
                prop("startValue", \.startValue, 825),
                choice("period", \.period, .rolling),
                prop("rollingWindowDays", \.rollingWindowDays, 30),
                choice("scope", \.scope, .overall),
            ],
            defaults: ["basis": Goal().effectiveBasis.json, "startValue": .int(Goal().effectiveStartValue)],
            // The lexicon says "Default 0" in startValue's description only.
            websOwnDefaults: ["startValue"])
    }

    static func cadence() -> Def<Cadence> {
        Def(
            name: "cadence", declaredIn: [.number, .time, .list, .dataset, .game, .challenge],
            props: [
                choice("frequency", \.frequency, .weekly),
                prop("timesPerPeriod", \.timesPerPeriod, 3),
                prop("rate", \.rate, 80),
            ],
            defaults: ["timesPerPeriod": .int(Cadence().effectiveTimesPerPeriod)])
    }

    static func source() -> Def<TrackerSource> {
        Def(
            name: "source", declaredIn: [.number, .time, .list, .dataset, .game, .project],
            props: [
                prop("uri", \.uri, uri),
                prop("did", \.did, "did:plc:abc"),
                prop("handle", \.handle, "alex.example.com"),
            ])
    }

    static func share() -> Def<ShareConfig> {
        Def(
            name: "share", declaredIn: [.time, .game, .project],
            props: [
                prop("enabled", \.enabled, true),
                prop("every", \.every, 3),
                prop("includeStreak", \.includeStreak, false),
                prop("message", \.message, "Keeping myself honest."),
                choice("trigger", \.trigger, .goal),
            ],
            offLexicon: ["trigger"],
            defaults: [
                "enabled": .bool(ShareConfig().effectiveEnabled), "every": .int(ShareConfig().effectiveEvery),
                "includeStreak": .bool(ShareConfig().effectiveIncludeStreak), "trigger": ShareConfig().effectiveTrigger.json,
            ],
            websOwnDefaults: ["trigger"])
    }

    static func reminder() -> Def<Reminder> {
        Def(
            name: "reminder", declaredIn: [.number, .time, .game],
            props: [
                prop("time", \.time, "07:30"),
                prop("daysOfWeek", \.daysOfWeek, [0, 6]),
                prop("enabled", \.enabled, false),
            ],
            defaults: ["enabled": .bool(Reminder().effectiveEnabled)])
    }

    static func rating() -> Def<RatingDef> {
        Def(
            name: "rating", declaredIn: [.number, .challenge],
            props: [
                prop("min", \.min, 1),
                prop("max", \.max, 5),
                prop("labels", \.labels, ["awful", "bad", "ok", "good", "great"]),
            ])
    }

    static func preset() -> Def<Preset> {
        Def(
            name: "preset", declaredIn: [.number],
            props: [
                prop("id", \.id, "3kpreset"),
                prop("label", \.label, "A glass"),
                prop("value", \.value, 250),
                choice("op", \.op, .add),
                prop("note", \.note, "after lunch"),
            ],
            defaults: ["op": Preset().effectiveOp.json])
    }

    static func entryConfig() -> Def<EntryConfig> {
        Def(
            name: "entry", declaredIn: [.number],
            props: [
                choice("method", \.method, .slider),
                prop("min", \.min, 0),
                prop("max", \.max, 1200),
                prop("step", \.step, 5),
                prop("options", \.options, [EntryOption(raw: ["label": "Small", "value": 250]), EntryOption(raw: ["value": 500])]),
            ],
            defaults: ["method": EntryConfig().effectiveMethod.json])
    }

    static func entryOption() -> Def<EntryOption> {
        Def(
            name: "entryOption", declaredIn: [.number],
            props: [
                prop("label", \.label, "Small"),
                prop("value", \.value, 250),
            ])
    }

    static func connection() -> Def<ConnectionConfig> {
        Def(
            name: "connection", declaredIn: [.number],
            props: [
                prop("collection", \.collection, "fm.teal.alpha.feed.play"),
                choice("metric", \.metric, .distinct),
                prop("field", \.field, "artists.0.artistName"),
                prop("dateField", \.dateField, "playedTime"),
                prop("filters", \.filters, [
                    ConnectionFilter(raw: ["path": "embed.$type", "op": "eq", "equals": "app.bsky.embed.external"]),
                    ConnectionFilter(raw: ["path": "reply", "op": "absent"]),
                ]),
                prop("connectedAt", \.connectedAt, "2026-10-01T08:00:00.000Z"),
                prop("backfilledAt", \.backfilledAt, "2026-10-02T09:30:00.000Z"),
            ],
            defaults: ["metric": ConnectionConfig().effectiveMetric.json, "dateField": .string(ConnectionConfig().effectiveDateField)])
    }

    static func connectionFilter() -> Def<ConnectionFilter> {
        Def(
            name: "connectionFilter", declaredIn: [.number],
            props: [
                prop("path", \.path, "langs"),
                choice("op", \.op, .contains),
                prop("equals", \.equals, "en"),
            ],
            defaults: ["op": ConnectionFilter().effectiveOp.json])
    }

    static func field() -> Def<FieldDef> {
        Def(
            name: "field", declaredIn: [.dataset, .game, .challenge],
            props: [
                prop("key", \.key, "weight"),
                prop("label", \.label, "Weight"),
                choice("type", \.type, .rating),
                prop("unit", \.unit, "kg"),
                prop("scale", \.scale, 1),
                prop("min", \.min, 1),
                prop("max", \.max, 5),
                prop("labels", \.labels, ["light", "heavy"]),
                prop("vocabulary", \.vocabulary, ["Squat", "Bench"]),
                prop("required", \.required, true),
            ],
            defaults: [
                "type": FieldDef().effectiveType.json, "scale": .int(FieldDef().effectiveScale), "required": .bool(FieldDef().effectiveRequired),
            ],
            // `f.type || 'number'` is the JS's; the lexicon requires a type.
            websOwnDefaults: ["type"])
    }

    static func rollup() -> Def<RollupDef> {
        Def(
            name: "rollup", declaredIn: [.dataset, .game, .challenge],
            props: [
                prop("key", \.key, "volume"),
                prop("label", \.label, "Volume"),
                prop("expr", \.expr, "reps * weight"),
                prop("unit", \.unit, "kg"),
                prop("scale", \.scale, 1),
            ],
            defaults: ["scale": .int(RollupDef().effectiveScale)])
    }

    static func scoring() -> Def<ScoringRule> {
        Def(
            name: "scoring", declaredIn: [.game],
            props: [
                prop("key", \.key, "score"),
                choice("aggregation", \.aggregation, .last),
                choice("direction", \.direction, .low),
            ],
            defaults: ["aggregation": ScoringRule().effectiveAggregation.json, "direction": ScoringRule().effectiveDirection.json])
    }

    static func milestone() -> Def<Milestone> {
        Def(
            name: "milestone", declaredIn: [.project, .challenge],
            props: [
                prop("id", \.id, "3kms1"),
                prop("title", \.title, "Order the tiles"),
                prop("done", \.done, true),
                prop("trackerUri", \.trackerUri, uri),
                prop("weight", \.weight, 3),
                prop("dueDate", \.dueDate, "2026-11-01T00:00:00.000Z"),
                prop("doneAt", \.doneAt, "2026-10-20T08:00:00.000Z"),
                prop("order", \.order, 2),
            ],
            defaults: ["weight": .int(Milestone().effectiveWeight)])
    }

    static func fieldValue() -> Def<FieldValue> {
        Def(
            name: "fieldValue", declaredIn: [.entry],
            props: [
                prop("key", \.key, "reps", fallback: ""),
                prop("value", \.value, 10),
                prop("text", \.text, "Squat"),
                prop("choice", \.choice, "Barbell"),
            ])
    }

    static func round() -> Def<GameRound> {
        Def(
            name: "round", declaredIn: [.entry],
            props: [
                prop("index", \.index, 0),
                prop("fields", \.fields, [FieldValue(raw: ["key": "score", "value": 60])]),
                prop("oppFields", \.oppFields, [FieldValue(raw: ["key": "score", "value": 45]), FieldValue(raw: ["key": "note", "text": "bust"])]),
            ])
    }

    static func image() -> Def<EntryImage> {
        Def(
            name: "image", declaredIn: [.entry],
            props: [
                prop("image", \.image, BlobRef(raw: blob)),
                prop("alt", \.alt, "A tomato plant in a pot"),
            ])
    }

    static func blobRef() -> Def<BlobRef> {
        Def(
            name: nil, declaredIn: [],
            props: [
                prop("$type", \.lexType, "blob"),
                prop("mimeType", \.mimeType, "image/jpeg"),
                prop("size", \.size, 12345),
            ])
    }

    static func all() -> [any Checked] {
        [
            goal(), cadence(), source(), share(), reminder(), rating(), preset(), entryConfig(), entryOption(), connection(),
            connectionFilter(), field(), rollup(), scoring(), milestone(), fieldValue(), round(), image(), blobRef(),
        ]
    }

    /// The defs whose lenses are the record lenses' own (`Model/Records/`),
    /// checked with them.
    private static let defsOfTheRecordLenses: Set<String> = [
        "template", "config", "quickLog", "trackerItem", "folderItem", "checkin", "pause", "schedule",
    ]

    // MARK: The tests

    /// Every property of every lens: nil (or its fallback) for a missing
    /// key, its value for a value of its kind, nil for any other kind with
    /// the value left where it is; a setter writes its own key and nil
    /// removes it; keys the lens does not know stay.
    @Test func everyPropertyReadsAndWritesItsOwnKey() throws {
        let lenses = Self.all()
        #expect(lenses.count == 19)
        for lens in lenses {
            try lens.checkReadsAndWrites()
        }
    }

    /// Every lens against its def in `lexicons/*.json`: the lexicons that
    /// declare it, one shape in all of them, the same keys, a sample of the
    /// kind each key is declared as, and the same defaults.
    @Test(.lexicons) func everyLensIsItsLexiconDef() throws {
        let lexicons = try LexiconFiles.all()
        let lenses = Self.all()
        for lens in lenses {
            lens.checkAgainst(lexicons)
        }
        // And every def of the lexicons has a lens: here, or among the
        // record lenses.
        let declared = Set(lexicons.flatMap(\.sharedDefs))
        let here = Set(lenses.compactMap { $0.name })
        #expect(here.isDisjoint(with: Self.defsOfTheRecordLenses))
        #expect(declared == here.union(Self.defsOfTheRecordLenses), "defs with no lens: \(declared.subtracting(here).subtracting(Self.defsOfTheRecordLenses).sorted())")
    }

    /// 01 §1.2 and §6.14: `#goal` and `#cadence` are one shape in the six
    /// lexicons that declare them, descriptions aside.
    @Test(.lexicons) func goalAndCadenceAreOneShapeInSixLexicons() throws {
        let lexicons = try LexiconFiles.all()
        let six: [TrackerCollection] = [.number, .time, .list, .dataset, .game, .challenge]
        for def in ["goal", "cadence"] {
            let copies = try six.map { try LexiconFiles.lexicon(of: $0, in: lexicons) }
            let first = try #require(copies.first)
            let shape = LexiconFiles.withoutDescriptions(try #require(first.defs[def]))
            #expect(Set(lexicons.filter { $0.defs[def] != nil }.map(\.id)) == Set(six.map(\.nsid)))
            #expect(!first.properties(of: def).isEmpty)
            for copy in copies {
                #expect(Set(copy.properties(of: def).keys) == Set(first.properties(of: def).keys), "\(copy.name) #\(def)")
                #expect(copy.defs[def].map(LexiconFiles.withoutDescriptions) == shape, "\(copy.name) #\(def)")
            }
        }
    }

    /// The `effective…` properties: the key's value when it is there and of
    /// its kind, the default when it is missing, `null`, of another kind,
    /// or an enum value this app does not know. Nothing is written.
    @Test func readDefaults() {
        let goal = Goal(raw: ["basis": "count", "startValue": 825])
        #expect(goal.effectiveBasis == .count && goal.effectiveStartValue == 825)
        for raw in [[:], ["basis": .null, "startValue": .null], ["basis": "hologram", "startValue": "825"], ["basis": 1, "startValue": 1.5]] as [JSONObject] {
            let goal = Goal(raw: raw)
            #expect(goal.effectiveBasis == .value && goal.effectiveStartValue == 0)
            #expect(goal.raw == raw)
        }

        #expect(Cadence(raw: ["timesPerPeriod": 8]).effectiveTimesPerPeriod == 8)
        #expect(Cadence(raw: ["timesPerPeriod": "8"]).effectiveTimesPerPeriod == 1)
        #expect(Cadence().effectiveTimesPerPeriod == 1)

        let share = ShareConfig(raw: ["enabled": true, "every": 3, "includeStreak": false, "trigger": "streak"])
        #expect(share.effectiveEnabled && share.effectiveEvery == 3 && !share.effectiveIncludeStreak && share.effectiveTrigger == .streak)
        for raw in [[:], ["enabled": 1, "every": "3", "includeStreak": 0, "trigger": "hourly"], ["enabled": .null, "every": .null, "includeStreak": .null, "trigger": .null]] as [JSONObject] {
            let share = ShareConfig(raw: raw)
            #expect(!share.effectiveEnabled && share.effectiveEvery == 1 && share.effectiveIncludeStreak && share.effectiveTrigger == .cadence)
        }

        #expect(Reminder().effectiveEnabled)
        #expect(!Reminder(raw: ["enabled": false]).effectiveEnabled)
        #expect(Reminder(raw: ["enabled": "false"]).effectiveEnabled)

        #expect(Preset().effectiveOp == .set)
        #expect(Preset(raw: ["op": "add"]).effectiveOp == .add)
        #expect(Preset(raw: ["op": "multiply"]).effectiveOp == .set)

        #expect(EntryConfig().effectiveMethod == .manual)
        #expect(EntryConfig(raw: ["method": "cycle"]).effectiveMethod == .cycle)
        #expect(EntryConfig(raw: ["method": "dial"]).effectiveMethod == .manual)

        #expect(ConnectionConfig().effectiveMetric == .count && ConnectionConfig().effectiveDateField == "createdAt")
        let play = ConnectionConfig(raw: ["metric": "sum", "dateField": "playedTime"])
        #expect(play.effectiveMetric == .sum && play.effectiveDateField == "playedTime")
        // connection.js: `connection.dateField || 'createdAt'`.
        #expect(ConnectionConfig(raw: ["metric": "median", "dateField": ""]).effectiveMetric == .count)
        #expect(ConnectionConfig(raw: ["dateField": ""]).effectiveDateField == "createdAt")
        #expect(ConnectionConfig(raw: ["dateField": 5]).effectiveDateField == "createdAt")
        #expect(ConnectionConfig(raw: ["dateField": ""]).dateField == "")

        #expect(ConnectionFilter().effectiveOp == .eq)
        #expect(ConnectionFilter(raw: ["op": "absent"]).effectiveOp == .absent)
        #expect(ConnectionFilter(raw: ["op": "matches"]).effectiveOp == .eq)

        #expect(FieldDef().effectiveType == .number && FieldDef().effectiveScale == 0 && !FieldDef().effectiveRequired)
        let field = FieldDef(raw: ["type": "duration", "scale": 2, "required": true])
        #expect(field.effectiveType == .duration && field.effectiveScale == 2 && field.effectiveRequired)
        // 01 §6.13 tests 2 and 3, for a column: a scale that is a string
        // and a type this app does not know.
        let odd = FieldDef(raw: ["type": "hologram", "scale": "2", "required": "yes"])
        #expect(odd.type == nil && odd.scale == nil && odd.required == nil)
        #expect(odd.effectiveType == .number && odd.effectiveScale == 0 && !odd.effectiveRequired)
        #expect(odd.raw == ["type": "hologram", "scale": "2", "required": "yes"])
        // A scale is cut to its whole part and held to 0...6.
        #expect(FieldDef(raw: ["scale": 9]).effectiveScale == 6)
        #expect(FieldDef(raw: ["scale": -2]).effectiveScale == 0)
        #expect(FieldDef(raw: ["scale": 2.9]).effectiveScale == 2)
        #expect(FieldDef(raw: ["scale": 2.9]).scale == nil)
        #expect(RollupDef().effectiveScale == 0)
        #expect(RollupDef(raw: ["scale": 3]).effectiveScale == 3)
        #expect(RollupDef(raw: ["scale": "3"]).effectiveScale == 0)
        #expect(RollupDef(raw: ["scale": 12]).effectiveScale == 6)

        #expect(ScoringRule().effectiveAggregation == .sum && ScoringRule().effectiveDirection == .high)
        let golf = ScoringRule(raw: ["key": "strokes", "aggregation": "count", "direction": "low"])
        #expect(golf.effectiveAggregation == .count && golf.effectiveDirection == .low)
        #expect(ScoringRule(raw: ["aggregation": "max", "direction": "up"]).effectiveAggregation == .sum)
        #expect(ScoringRule(raw: ["aggregation": "max", "direction": "up"]).effectiveDirection == .high)

        #expect(Milestone().effectiveWeight == 1)
        #expect(Milestone(raw: ["weight": 3]).effectiveWeight == 3)
        #expect(Milestone(raw: ["weight": "3"]).effectiveWeight == 1)
    }

    /// 01 §6.8's `hasActiveGoal` rows, at the goal: active by its `type`
    /// being there and not `null`, whatever it is.
    @Test func aGoalIsActiveByItsType() {
        #expect(Goal(raw: ["type": "streak"]).isActive)
        #expect(!Goal(raw: [:]).isActive)
        #expect(!Goal(raw: ["type": .null]).isActive)
        #expect(Goal(raw: ["type": "frobnicate"]).isActive)
        #expect(Goal(raw: ["type": "frobnicate"]).type == nil)
        #expect(Goal(raw: ["type": "frobnicate"]).typeRaw == "frobnicate")
        // JS `goal?.type != null`: anything but a missing key and null.
        for type in ["", 0, false, [], [:], "none"] as [JSONValue] {
            #expect(Goal(raw: ["type": type]).isActive, "\(type)")
        }
        #expect(Goal(raw: ["type": 0]).typeRaw == nil)
        // The other keys do not make a goal.
        #expect(!Goal(raw: ["targetValue": 10, "cadence": ["frequency": "daily"], "basis": "count"]).isActive)
        // No goal at all (`goalOf(t)?.type`).
        #expect(Goal(json: .null) == nil)
        #expect(Goal(json: "streak") == nil)
        #expect((Goal(json: ["type": "reach"])?.isActive ?? false))
    }

    /// The same against `kinds.js#hasActiveGoal` itself, for a tracker with
    /// every kind of thing where its goal is and where the goal's type is.
    @Test func aGoalIsActiveAsTheWebSaysItIs() throws {
        let rows = try JSEnumsFixture.load().activeGoal
        #expect(rows.count >= 20)
        #expect(rows.contains { $0.active } && rows.contains { !$0.active })
        for row in rows {
            let goal = row.value["goal"].flatMap { Goal(json: $0) }
            #expect((goal?.isActive ?? false) == row.active, "\(row.value)")
        }
    }

    /// A step is linked by JS truthiness of its `trackerUri`
    /// (`if (m.trackerUri)`), not by its kind.
    @Test func aMilestoneIsLinkedByTruthiness() {
        #expect(!Milestone(raw: ["id": "m", "title": "T"]).isLinked)
        #expect(!Milestone(raw: ["id": "m", "title": "T", "trackerUri": ""]).isLinked)
        #expect(!Milestone(raw: ["trackerUri": .null]).isLinked)
        #expect(!Milestone(raw: ["trackerUri": 0]).isLinked)
        #expect(!Milestone(raw: ["trackerUri": false]).isLinked)
        #expect(Milestone(raw: ["trackerUri": .string(Self.uri)]).isLinked)
        #expect(Milestone(raw: ["trackerUri": " "]).isLinked)
        #expect(Milestone(raw: ["trackerUri": 1]).isLinked)
        #expect(Milestone(raw: ["trackerUri": [:]]).isLinked)
        #expect(Milestone(raw: ["trackerUri": 1]).trackerUri == nil)
    }

    /// A list of lenses keeps the objects and leaves the rest out, so a
    /// typed read of 01 §6.12's `stripLinkedDone` rows sees two steps of
    /// the four items. The raw list still has all four: a chokepoint that
    /// has to pass every item through reads `raw`.
    @Test func aListOfLensesKeepsItsObjects() throws {
        let rows: JSONValue = [
            ["id": "a", "title": "A", "done": true, "doneAt": "X"],
            ["id": "b", "title": "B", "trackerUri": "U", "done": true, "doneAt": "Y", "order": 1],
            "junk",
            .null,
        ]
        let items = try #require(rows.arrayValue)
        let steps = try #require([Milestone](json: rows))
        #expect(steps.map(\.id) == ["a", "b"])
        #expect(steps.map(\.isLinked) == [false, true])
        #expect(steps.map(\.done) == [true, true])
        #expect(steps[1].order == 1 && steps[1].doneAt == "Y")
        #expect(steps.json == .array(Array(items.prefix(2))))

        let config = EntryConfig(raw: ["options": [["value": 1], "junk", .null, 5, ["label": "x"], [1]]])
        #expect(config.options?.map(\.value) == [1, nil])
        #expect(config.options?.map(\.label) == [nil, "x"])
        #expect(config.raw["options"]?.arrayValue?.count == 6)

        // A cell that names no column reads the fallback and stays as it is.
        let round = GameRound(raw: ["index": 2, "fields": [["key": "score", "value": 60], ["value": 5], 7], "oppFields": []])
        #expect(round.fields?.map(\.key) == ["score", ""])
        #expect(round.fields?.map(\.value) == [60, 5])
        #expect(round.fields?[1].raw == ["value": 5])
        #expect(round.oppFields == [])
        #expect(GameRound(raw: ["index": 0]).oppFields == nil)

        // Numbers and strings in a list of the other.
        #expect(Reminder(raw: ["daysOfWeek": [0, "1", 6, 2.5, .null]]).daysOfWeek == [0, 6])
        #expect(RatingDef(raw: ["labels": ["low", 2, .null, "high"]]).labels == ["low", "high"])
        #expect(FieldDef(raw: ["vocabulary": "Squat"]).vocabulary == nil)

        // Writing a typed list back writes what was read.
        var edited = config
        let read = edited.options
        edited.options = read
        #expect(edited.raw["options"] == [["value": 1], ["label": "x"]])
    }

    /// A cell holds one of three, by its column's type, and none is made
    /// up for a cell that has none.
    @Test func aCellHoldsWhatItsColumnDoes() {
        var cell = FieldValue()
        #expect(cell.key == "" && cell.value == nil && cell.text == nil && cell.choice == nil)
        #expect(cell.raw.isEmpty)
        cell.key = "reps"
        cell.value = 10
        #expect(cell.raw == ["key": "reps", "value": 10])
        cell.value = 0                                                // a toggle that is off is 0, not absent
        #expect(cell.raw == ["key": "reps", "value": 0])
        cell.value = nil
        cell.text = ""
        #expect(cell.raw == ["key": "reps", "text": ""])
        #expect(FieldValue(raw: ["key": 5, "value": "10"]).key == "")
        #expect(FieldValue(raw: ["key": 5, "value": "10"]).value == nil)
    }

    /// `BlobRef.cid` is `images.js#imageCid`, for every whole and broken
    /// blob of the fixture; where the JS makes a text out of a ref that is
    /// no CID, it is nil.
    @Test func aBlobsCid() throws {
        let web = try JSEnumsFixture.load()
        #expect(web.blobCid.count >= 20 && web.coerced.count >= 10)
        for row in web.blobCid {
            #expect(BlobRef(json: row.blob)?.cid == row.cid, "\(row.blob)")
            // As an entry's image, the way imageCid is handed one.
            #expect(EntryImage(raw: ["image": row.blob]).image?.cid == row.cid, "\(row.blob)")
        }
        for row in web.coerced {
            #expect(BlobRef(json: row.blob)?.cid == nil, "\(row.blob), where the JS gives \(row.js)")
        }
        #expect(web.blobCid.contains { $0.cid != nil } && web.blobCid.contains { $0.cid == nil })

        // Reading the CID takes nothing from the blob, and an edit beside
        // it keeps the ref.
        var blob = BlobRef(raw: Self.blob)
        #expect(blob.cid == "bafkreiabc" && blob.lexType == "blob" && blob.mimeType == "image/jpeg" && blob.size == 12345)
        blob.mimeType = "image/png"
        #expect(blob.cid == "bafkreiabc")
        #expect(blob.raw == ["$type": "blob", "ref": ["$link": "bafkreiabc"], "mimeType": "image/png", "size": 12345])
    }

    /// A lens inside a lens: an edit of the inner one, written back, keeps
    /// what the outer and the inner hold beside it.
    @Test func anEditInsideANestedLens() throws {
        var goal = Goal(raw: [
            "type": "streak", "futureGoalKey": "x",
            "cadence": ["frequency": "daily", "timesPerPeriod": 2, "futureCadenceKey": [1, .null]],
        ])
        var cadence = try #require(goal.cadence)
        #expect(cadence.frequency == .daily && cadence.effectiveTimesPerPeriod == 2)
        cadence.frequency = .weekly
        cadence.timesPerPeriod = nil
        goal.cadence = cadence
        #expect(goal.raw == ["type": "streak", "futureGoalKey": "x", "cadence": ["frequency": "weekly", "futureCadenceKey": [1, .null]]])
        goal.cadence = nil
        #expect(goal.raw == ["type": "streak", "futureGoalKey": "x"])

        var image = EntryImage(raw: ["image": .object(Self.blob), "alt": "A pot", "futureKey": true])
        #expect(image.image?.cid == "bafkreiabc")
        image.alt = nil
        #expect(image.raw == ["image": .object(Self.blob), "futureKey": true])

        var connection = ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "filters": [["path": "reply", "op": "absent", "futureKey": 1]]])
        var filters = try #require(connection.filters)
        filters[0].op = .exists
        filters.append(ConnectionFilter(raw: ["path": "langs", "op": "contains", "equals": "en"]))
        connection.filters = filters
        #expect(connection.raw["filters"] == [["path": "reply", "op": "exists", "futureKey": 1], ["path": "langs", "op": "contains", "equals": "en"]])
        #expect(connection.filters?.map(\.effectiveOp) == [.exists, .contains])
    }
}

// MARK: - The checks behind the table

extension DefLensTests.Def: DefLensTests.Checked {
    var label: String { "\(L.self)" }

    func checkReadsAndWrites() throws {
        // The object with every property set to its sample.
        let whole = JSONObject(props.map { ($0.key, $0.sample) }) { first, _ in first }
        #expect(whole.count == props.count, "\(label): a key is listed twice")

        // A missing key.
        let empty = L()
        #expect(empty.raw.isEmpty)
        for property in props {
            #expect(property.read(empty) == property.fallback, "\(label).\(property.key) of an empty object")
        }

        // Every key there.
        let lens = L(raw: whole)
        for property in props {
            #expect(property.read(lens) == property.sample, "\(label).\(property.key)")
        }
        #expect(lens.raw == whole)
        #expect(lens.json == .object(whole))
        #expect(L(json: .object(whole)) == lens)

        // A setter writes its own key and no other.
        var built = L()
        for property in props {
            var one = L()
            property.write(&one, true)
            #expect(one.raw == [property.key: property.sample], "\(label).\(property.key) written alone")
            property.write(&built, true)
        }
        #expect(built == lens)

        // nil removes the key, and keys the lens does not know stay.
        let unknown: JSONObject = ["futureKey": ["a": [1, .null]], "$future": .null]
        var kept = L(raw: whole.merging(unknown) { mine, _ in mine })
        for property in props {
            #expect(property.read(kept) == property.sample, "\(label).\(property.key) beside unknown keys")
            property.write(&kept, false)
            #expect(kept.raw[property.key] == nil, "\(label).\(property.key) set to nil")
        }
        #expect(kept.raw == unknown, "\(label)")

        // A value of another kind reads as nil (or the fallback) and stays.
        for property in props {
            for value in DefLensTests.anything where !DefLensTests.takes(value, like: property.sample, isEnum: property.isEnum) {
                let odd = L(raw: [property.key: value])
                #expect(property.read(odd) == property.fallback, "\(label).\(property.key) holding \(value)")
                #expect(odd.raw == [property.key: value])
            }
        }

        // JSON text and Codable are the object itself, not `{"raw":…}`.
        let text = try TrackerJSON.encode(.object(whole))
        #expect(try TrackerJSON.encode(lens.json) == text, "\(label)")
        #expect(try TrackerJSON.decoder.decode(L.self, from: text) == lens, "\(label)")
        #expect(try TrackerJSON.decode(try TrackerJSON.encoder.encode(lens)) == .object(whole), "\(label)")
    }

    func checkAgainst(_ lexicons: [LexiconFiles.Lexicon]) {
        guard let name else {
            // A blob is a type of the lexicon language. No lexicon has a
            // def by that name to compare with.
            #expect(declaredIn.isEmpty && defaults.isEmpty)
            return
        }
        let copies = lexicons.filter { $0.defs[name] != nil }
        #expect(Set(copies.map(\.id)) == Set(declaredIn.map(\.nsid)), "#\(name) is declared in \(copies.map(\.name))")
        guard let first = copies.first, let shape = first.defs[name] else {
            Issue.record("no lexicon declares #\(name)")
            return
        }
        // One lens serves every copy, so every copy is one shape.
        for copy in copies.dropFirst() {
            #expect(
                copy.defs[name].map(LexiconFiles.withoutDescriptions) == LexiconFiles.withoutDescriptions(shape),
                "#\(name) in \(copy.name) is not the shape it has in \(first.name)")
        }

        // The same keys: a property for each the lexicon declares, and no
        // other but the ones the web writes off the lexicon.
        let properties = first.properties(of: name)
        let declared = Set(properties.keys)
        #expect(declared.isDisjoint(with: offLexicon), "#\(name)")
        #expect(Set(props.map(\.key)) == declared.union(offLexicon), "\(label) against #\(name)")
        #expect(Set(first.required(of: name)).isSubset(of: declared), "#\(name)")

        // Each sample is a value its key is declared to hold.
        for property in props {
            guard let schema = properties[property.key]?.objectValue else { continue }
            #expect(DefLensTests.fits(property.sample, schema), "\(label).\(property.key): \(property.sample) is not what #\(name) declares")
            #expect(property.isEnum == (schema["enum"] != nil), "\(label).\(property.key)")
        }

        // The same defaults.
        var lexiconDefaults: JSONObject = [:]
        for (key, schema) in properties {
            if let value = schema.objectValue?["default"] { lexiconDefaults[key] = value }
        }
        #expect(websOwnDefaults.isSubset(of: Set(defaults.keys)), "\(label)")
        #expect(defaults.filter { !websOwnDefaults.contains($0.key) } == lexiconDefaults, "\(label) against #\(name)'s defaults")
        #expect(websOwnDefaults.isDisjoint(with: lexiconDefaults.keys), "\(label)")
    }
}
