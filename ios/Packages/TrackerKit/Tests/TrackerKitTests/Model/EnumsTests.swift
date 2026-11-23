import Foundation
import Testing
import TrackerKit

/// The enums of `Model/Enums.swift` (01 §4.5): their raw values against the
/// lexicon files themselves, read where they are (00 C-51), and against the
/// web's own lists where no lexicon declares one (`js-model-enums.json`).
@Suite struct EnumsTests {
    // MARK: The table: a lexicon's enum, and the Swift enum that mirrors it

    /// What a lexicon's `enum` or `knownValues` has to be.
    struct Mirror {
        /// The Swift enum's name.
        let name: String
        /// Its raw values, in the order of its cases.
        let cases: [String]
        /// Whether the lexicon lists every case. Where it does not, it
        /// lists some of them, in their order: one substrate's input
        /// methods, the substrates an entry can name.
        let whole: Bool
    }

    private static func raws<E: LexEnum>(_ type: E.Type) -> [String] {
        type.allCases.map(\.rawValue)
    }

    private static func whole<E: LexEnum>(_ type: E.Type) -> Mirror {
        Mirror(name: "\(type)", cases: raws(type), whole: true)
    }

    private static func part<E: LexEnum>(_ type: E.Type) -> Mirror {
        Mirror(name: "\(type)", cases: raws(type), whole: false)
    }

    /// Every place a lexicon lists values, as `def.property`, and its
    /// mirror. A shared def has one row for all of its copies.
    private static func mirrors() -> [String: Mirror] {
        [
            // the six trackers
            "main.inputMethod": part(InputMethod.self),
            "main.visibility": whole(TrackerVisibility.self),
            "main.engagement": whole(Engagement.self),
            "goal.type": whole(GoalType.self),
            "goal.basis": whole(GoalBasis.self),
            "goal.aggregation": whole(GoalAggregation.self),
            "goal.direction": whole(GoalDirection.self),
            "goal.period": whole(GoalPeriod.self),
            "goal.scope": whole(GoalScope.self),
            "cadence.frequency": whole(CadenceFrequency.self),
            // number
            "preset.op": whole(PresetOp.self),
            "entry.method": whole(EntryControlMethod.self),
            "connection.metric": whole(ConnectionMetric.self),
            "connectionFilter.op": whole(ConnectionFilterOp.self),
            // dataset and game
            "field.type": whole(FieldType.self),
            "main.format": whole(GameFormat.self),
            "main.entryMode": whole(GameEntryMode.self),
            "main.resultMode": whole(GameResultMode.self),
            "scoring.aggregation": whole(ScoringAggregation.self),
            "scoring.direction": whole(ScoringDirection.self),
            // entry, and a participant's copy of the same field
            "main.trackerKind": part(Substrate.self),
            "main.result": whole(GameResult.self),
            // challenge
            "main.substrate": part(Substrate.self),
            "template.inputMethod": part(InputMethod.self),
            "main.joinedVia": whole(JoinedVia.self),
            // dashboard.widget
            "main.type": part(WidgetType.self),
            "config.period": whole(WidgetPeriod.self),
            "config.aggregation": whole(WidgetAggregation.self),
            "config.stat": whole(WidgetStat.self),
            // preferences
            "main.hand": whole(Hand.self),
            "main.theme": whole(ThemePreference.self),
            "main.scheme": whole(PaletteScheme.self),
            "main.uiStyle": whole(UIStyle.self),
            "main.navOrder.items": whole(NavTab.self),
            "main.defaultEngagement": whole(Engagement.self),
            "main.defaultVisibility": whole(TrackerVisibility.self),
            "trackerItem.size": whole(QuickLogSize.self),
            // checkins
            "schedule.kind": whole(ScheduleKind.self),
            "schedule.period": whole(SchedulePeriod.self),
        ]
    }

    /// The enums that conform to `LexEnum`: the 37 of 01 §4.5 that a record
    /// can hold.
    private static func lexEnums() -> [any LexEnum.Type] {
        [
            Substrate.self, InputMethod.self, TrackerVisibility.self, Engagement.self,
            GoalType.self, GoalBasis.self, GoalAggregation.self, GoalDirection.self, GoalPeriod.self, GoalScope.self, CadenceFrequency.self,
            PresetOp.self, EntryControlMethod.self, ConnectionMetric.self, ConnectionFilterOp.self,
            FieldType.self, GameFormat.self, GameEntryMode.self, GameResultMode.self, ScoringAggregation.self, ScoringDirection.self,
            GameResult.self, JoinedVia.self,
            WidgetType.self, WidgetPeriod.self, WidgetAggregation.self, WidgetStat.self, WidgetSourceBasis.self,
            Hand.self, ThemePreference.self, PaletteScheme.self, UIStyle.self, NavTab.self, QuickLogSize.self,
            ScheduleKind.self, SchedulePeriod.self, ShareTrigger.self,
        ]
    }

    /// The enums no lexicon lists the values of. Each is checked against
    /// the web's own list in `theListsTheWebKeeps`.
    private static let offLexicon: Set<String> = ["WidgetSourceBasis", "ShareTrigger"]

    /// Whether `part` is some of `whole`'s items, in `whole`'s order.
    private static func isSubsequence(_ part: [String], of whole: [String]) -> Bool {
        var rest = whole[...]
        for item in part {
            guard let at = rest.firstIndex(of: item) else { return false }
            rest = rest[(at + 1)...]
        }
        return true
    }

    private static func values(_ property: JSONValue?) -> [String] {
        (property?.objectValue?["enum"]?.arrayValue ?? []).compactMap(\.stringValue)
    }

    // MARK: Against the lexicon files

    /// Every `enum` and `knownValues` in `lexicons/*.json` is a Swift enum
    /// with those raw values in that order, and every row of the table
    /// names one that is there.
    @Test(.lexicons) func everyEnumOfTheLexiconsIsASwiftEnum() throws {
        let mirrors = Self.mirrors()
        var used: Set<String> = []
        var count = 0
        for lexicon in try LexiconFiles.all() {
            let sites = LexiconFiles.enumSites(of: lexicon)
            #expect(
                sites.count == LexiconFiles.enumCount(in: .object(lexicon.json)),
                "\(lexicon.fileName) lists values somewhere enumSites does not look")
            for site in sites {
                count += 1
                let place = "\(lexicon.name) \(site.path)"
                #expect(!site.values.isEmpty, "\(place)")
                guard let mirror = mirrors[site.path] else {
                    Issue.record("\(place) lists \(site.values), and no Swift enum is in the table for it")
                    continue
                }
                used.insert(site.path)
                if mirror.whole {
                    #expect(site.values == mirror.cases, "\(place) is not \(mirror.name)'s cases")
                } else {
                    #expect(Self.isSubsequence(site.values, of: mirror.cases), "\(place) is not some of \(mirror.name)'s cases, in their order")
                }
                if let value = site.defaultValue {
                    #expect(site.values.contains(value), "\(place): the default \(value) is not one of its values")
                }
                // The lexicons' two open lists are a check-in's schedule.
                #expect(site.open == site.path.hasPrefix("schedule."), "\(place)")
            }
        }
        #expect(count > 90)
        #expect(used == Set(mirrors.keys), "the table has rows no lexicon has: \(Set(mirrors.keys).subtracting(used).sorted())")
    }

    /// Every `LexEnum` is some lexicon's enum, but the two the web keeps
    /// to itself.
    @Test func everyLexEnumIsInTheTable() {
        let mirrored = Set(Self.mirrors().values.map(\.name))
        let all = Self.lexEnums().map { "\($0)" }
        #expect(all.count == 37)
        #expect(Set(all).count == all.count)
        #expect(Set(all).subtracting(mirrored) == Self.offLexicon)
        #expect(mirrored.isSubset(of: Set(all)))
    }

    /// Every enum `Model/Enums.swift` declares is one this suite checks.
    /// The file is read from the package the tests were built from.
    @Test func everyEnumOfTheFileIsChecked() throws {
        let package = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: package.appendingPathComponent("Package.swift").path) else {
            // The tests were moved away from their package: nothing to read.
            return
        }
        let source = try String(contentsOf: package.appendingPathComponent("Sources/TrackerKit/Model/Enums.swift"), encoding: .utf8)
        var lex: [String] = []
        var others: [String] = []
        for line in source.split(separator: "\n") where line.hasPrefix("public enum ") {
            let head = line.dropFirst("public enum ".count)
            let name = String(head.prefix { $0 != ":" && $0 != " " })
            if head.contains("LexEnum") { lex.append(name) } else { others.append(name) }
        }
        #expect(lex == Self.lexEnums().map { "\($0)" })
        #expect(others == ["GoalChoice", "ReachAggChoice", "TrackerDestination"])
    }

    /// A tracker's `inputMethod` in each substrate's lexicon: the cases of
    /// `InputMethod` are those lists end to end, and the lexicon's default
    /// is `lexiconDefaultInputMethod`.
    @Test(.lexicons) func inputMethodsAreEachSubstratesOwn() throws {
        let lexicons = try LexiconFiles.all()
        var all: [String] = []
        for substrate in Substrate.allCases {
            let lexicon = try LexiconFiles.lexicon(of: substrate.collection, in: lexicons)
            let property = lexicon.properties(of: "main")["inputMethod"]
            let listed = Self.values(property)
            let fallback = property?.objectValue?["default"]?.stringValue
            let required = lexicon.required(of: "main").contains("inputMethod")
            all += listed
            #expect(fallback == substrate.lexiconDefaultInputMethod?.rawValue, "\(substrate)")
            switch substrate {
            case .number, .list:
                // Required, with more than one to choose from and no default.
                #expect(required && fallback == nil && listed.count > 1, "\(substrate)")
            case .time, .dataset, .game:
                // Optional, and the default is the only one there is.
                #expect(!required && fallback != nil && listed == [fallback ?? ""], "\(substrate)")
            case .project:
                #expect(property == nil)
            }
        }
        #expect(all == InputMethod.allCases.map(\.rawValue))

        // A challenge's template can name any but a game's (01 §2.11).
        let challenge = try LexiconFiles.lexicon(of: .challenge, in: lexicons)
        #expect(Self.values(challenge.properties(of: "template")["inputMethod"]) == InputMethod.allCases.filter { $0 != .scorecard }.map(\.rawValue))
    }

    /// The substrates a record can name (01 §3.2, §2.11): an entry any but
    /// `project`, a challenge and a participant any but `game`.
    @Test(.lexicons) func theSubstratesARecordNames() throws {
        let lexicons = try LexiconFiles.all()
        func listed(_ collection: TrackerCollection, _ key: String) throws -> [String] {
            Self.values(try LexiconFiles.lexicon(of: collection, in: lexicons).properties(of: "main")[key])
        }
        #expect(try listed(.entry, "trackerKind") == Substrate.allCases.filter { $0 != .project }.map(\.rawValue))
        #expect(try listed(.challenge, "substrate") == Substrate.allCases.filter { $0 != .game }.map(\.rawValue))
        #expect(try listed(.challengeParticipant, "trackerKind") == Substrate.allCases.filter { $0 != .game }.map(\.rawValue))
    }

    /// `WidgetType` is the lexicon's list and `distribution`, which the
    /// charts editor writes and the lexicon does not have (01 §2.10).
    @Test(.lexicons) func aChartsTypeIsTheLexiconsAndOneMore() throws {
        let widget = try LexiconFiles.lexicon(of: .dashboardWidget, in: try LexiconFiles.all())
        #expect(Self.values(widget.properties(of: "main")["type"]) + ["distribution"] == WidgetType.allCases.map(\.rawValue))
    }

    // MARK: Against the web's own lists

    /// The enums no lexicon declares, and the lists the web keeps beside a
    /// lexicon's, against the JS constants themselves.
    @Test func theListsTheWebKeeps() throws {
        let web = try JSEnumsFixture.load()

        // kinds.js
        #expect(Substrate.allCases.map(\.rawValue) == web.substrateOrder)
        #expect(Set(web.inputMethods.keys) == Set(web.substrateOrder))
        let offered = web.substrateOrder.flatMap { web.inputMethods[$0] ?? [] }
        // INPUT_METHODS is every input method but the retired `timer`.
        #expect(offered == InputMethod.allCases.filter { $0 != .timer }.map(\.rawValue))
        #expect(web.inputMethodMeta == offered)
        #expect(web.inputMethods["project"] == [])
        #expect(GoalChoice.allCases.map(\.rawValue) == web.goalTypes)
        #expect(Set(web.goalsOffered) == Set(web.goalTypes))
        #expect(Set(ReachAggChoice.allCases.map(\.rawValue)) == Set(web.reachAggs))
        #expect(ReachAggChoice.allCases.count == web.reachAggs.count)

        // A choice is a wire value, or the one word that is not.
        #expect(GoalChoice.allCases.filter { $0 != GoalChoice.none }.map(\.rawValue) == GoalType.allCases.map(\.rawValue))
        #expect(ReachAggChoice.allCases.filter { $0 != .count }.map(\.rawValue) == GoalAggregation.allCases.map(\.rawValue))

        // shareTriggers.js, spaces.js
        #expect(Set(ShareTrigger.allCases.map(\.rawValue)) == Set(web.shareTriggers))
        #expect(ShareTrigger.allCases.count == web.shareTriggers.count)
        #expect(ShareTrigger.allCases.first == .cadence && web.shareTriggers.first == "cadence")
        #expect(TrackerDestination.allCases.map(\.rawValue) == web.destinations)

        // charts.js
        #expect(WidgetType.allCases.map(\.rawValue) == web.widgetTypes)
        #expect(WidgetPeriod.allCases.map(\.rawValue) == web.widgetPeriods)
        #expect(WidgetStat.allCases.map(\.rawValue) == web.widgetStats)
        #expect(WidgetAggregation.allCases.map(\.rawValue) == web.widgetAggregations)
        #expect(WidgetSourceBasis.allCases.map(\.rawValue) == web.widgetBases)

        // engagement.js, checkin.js
        #expect(Engagement.allCases.map(\.rawValue) == web.engagementModes)
        #expect(ScheduleKind.allCases.map(\.rawValue) == web.scheduleKinds)
    }

    // MARK: What an enum is in a record

    /// A lens with no properties, to read and write a key of any type
    /// through.
    private struct Holder: LexiconObject {
        var raw: JSONObject
        init(raw: JSONObject) { self.raw = raw }
    }

    private static func roundTrip<E: LexEnum>(_ type: E.Type) throws {
        let name = "\(type)"
        #expect(!type.allCases.isEmpty, "\(name)")
        #expect(Set(type.allCases.map(\.rawValue)).count == type.allCases.count, "\(name)")
        for value in type.allCases {
            #expect(!value.rawValue.isEmpty, "\(name)")
            #expect(value.json == .string(value.rawValue), "\(name).\(value.rawValue)")
            #expect(E(json: .string(value.rawValue)) == value, "\(name).\(value.rawValue)")
            #expect(E(rawValue: value.rawValue) == value, "\(name).\(value.rawValue)")
            // The wire strings are case-sensitive.
            #expect(E(json: .string(value.rawValue.uppercased())) == nil, "\(name).\(value.rawValue)")
            #expect(E(json: .string(" " + value.rawValue)) == nil, "\(name).\(value.rawValue)")
        }
        let others: [JSONValue] = ["", "hologram", "null", "0", .null, true, false, 0, 1, 1.5, [], [:]]
        for other in others {
            #expect(E(json: other) == nil, "\(name) from \(other)")
        }
        // In a lens: an unknown value reads as nil and stays.
        var holder = Holder(raw: ["value": "hologram"])
        #expect(holder.read("value", as: E.self) == nil)
        #expect(holder.raw == ["value": "hologram"])
        holder.write("value", type.allCases.first)
        #expect(holder.raw["value"] == type.allCases.first.map { JSONValue.string($0.rawValue) })
        #expect(holder.read("value", as: [E].self) == nil)
        holder.write("value", Array(type.allCases))
        let wire = type.allCases.map { JSONValue.string($0.rawValue) }
        #expect(holder.raw["value"] == .array(wire))
        // A list of them drops what is not one, as `navOrder` does.
        holder.raw["value"] = .array(["hologram", .null, 3] + wire)
        #expect(holder.read("value", as: [E].self) == Array(type.allCases))
        // Codable is the raw string.
        let data = try JSONEncoder().encode(Array(type.allCases))
        #expect(try TrackerJSON.decode(data) == .array(wire), "\(name)")
        #expect(try JSONDecoder().decode([E].self, from: data) == Array(type.allCases), "\(name)")
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([E].self, from: Data(#"["hologram"]"#.utf8)) }
    }

    /// Every lexicon enum is its raw string in a record and in `Codable`,
    /// and anything else reads as nil.
    @Test func aLexEnumIsItsRawString() throws {
        for type in Self.lexEnums() {
            try Self.roundTrip(type)
        }
    }

    /// The three enums that are not wire values: their raw values are the
    /// web's words all the same.
    @Test func theEnumsOfTheForms() throws {
        #expect(GoalChoice(rawValue: "none") != nil)
        #expect(GoalChoice(rawValue: "streak") == .streak)
        #expect(GoalChoice(rawValue: "open") == nil)
        #expect(ReachAggChoice(rawValue: "count") == .count)
        #expect(TrackerDestination(rawValue: "personal") == .personal)

        // A route carries a destination (00 §3.14).
        let data = try JSONEncoder().encode(TrackerDestination.allCases)
        #expect(String(decoding: data, as: UTF8.self) == #"["public","personal","group"]"#)
        #expect(try JSONDecoder().decode([TrackerDestination].self, from: data) == TrackerDestination.allCases)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(TrackerDestination.self, from: Data(#""private""#.utf8)) }
    }

    /// `none` is a value of two enums, and the word a record holds for it
    /// (00 §6.4 pitfall 2).
    @Test func noneIsACase() {
        let mode = GameResultMode(rawValue: "none")
        #expect(mode != nil)
        #expect(mode?.rawValue == "none")
        #expect(GameResultMode(json: "none") == mode)
        #expect(GameResultMode.none.json == "none")
        #expect(GameResultMode.allCases.contains(GameResultMode.none))
        #expect(GameResultMode(json: .null) == nil)

        #expect(GoalChoice.none.rawValue == "none")
        #expect(GoalChoice.allCases.first == GoalChoice.none)
        // A record never says `none`: it is not a goal type.
        #expect(GoalType(rawValue: "none") == nil)
    }

    /// The cases that are Swift keywords are spelled as the wire has them.
    @Test func keywordsAsRawValues() {
        #expect(TrackerVisibility.public.rawValue == "public")
        #expect(TrackerVisibility(rawValue: "public") == .public)
        #expect(TrackerVisibility(rawValue: "private") == nil)
        #expect(UIStyle.default.rawValue == "default")
        #expect(TrackerDestination.public.rawValue == "public")
        #expect(TrackerVisibility.allCases.map(\.rawValue) == ["public", "unlisted"])
    }
}
