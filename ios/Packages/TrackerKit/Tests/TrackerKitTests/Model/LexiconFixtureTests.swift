// The lexicons against the model (docs/ios/port/01-model.md §6.14, C-51).
// Reads the repo's `lexicons/*.json` in place (Support/Lexicons.swift) and
// ports `scripts/validate-lexicons.js` check for check (items 1–10; the
// script prints "All 28 lexicons OK." at HEAD), then the Swift-side checks
// (items 11–14): every declared key is reachable through its lens, every
// enum and knownValues list equals its Swift enum, the required lists are
// as 01 §2 documents them, and the collection registry matches the files.

import Foundation
import Testing
@testable import TrackerKit

@Suite(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout: no lexicons/ to read"))
struct LexiconFixtureTests {
    private func lexicons() throws -> LexiconSet {
        try #require(try LexiconSet.load())
    }

    private func props(_ lex: LexiconSet, _ short: String) -> JSONObject {
        dig(lex.doc(short), "defs", "main", "record", "properties")?.objectValue ?? [:]
    }

    private func keys(_ v: JSONValue?) -> Set<String> {
        Set(v?.objectValue.map { Array($0.keys) } ?? [])
    }

    private func strings(_ v: JSONValue?) -> [String]? {
        v?.arrayValue?.map { $0.stringValue ?? "?" }
    }

    // MARK: 1. Every file

    @Test func item1EveryFile() throws {
        let lex = try lexicons()
        #expect(lex.fileNames.count == 29)
        for name in lex.fileNames {
            let doc = try #require(lex.files[name]?.json)
            #expect(dig(doc, "lexicon") == 1, "\(name): lexicon must be 1")
            let id = dig(doc, "id")?.stringValue ?? ""
            #expect(id.hasPrefix("app.ethogram."), "\(name): id prefix")
            #expect("\(id).json" == name, "\(name): filename should match id")
            let main = dig(doc, "defs", "main")
            let type = dig(main, "type")?.stringValue
            #expect(type == "record" || type == "space" || type == "permission-set", "\(name): defs.main.type")
            if type == "permission-set" {
                // What a sign-in asks for, as one titled line (D-33).
                for key in ["title", "detail"] {
                    let words = dig(main, key)?.stringValue ?? ""
                    #expect(!JSText.trim(words).isEmpty, "\(name): a permission set needs a \(key)")
                }
                let permissions = dig(main, "permissions")?.arrayValue ?? []
                #expect(!permissions.isEmpty, "\(name): a permission set needs permissions")
                for p in permissions {
                    let resource = dig(p, "resource")?.stringValue
                    let type = dig(p, "type")?.stringValue
                    #expect(type == "permission" && (resource == "repo" || resource == "space"), "\(name): each is a permission, for repo or space")
                    let names = resource == "space" ? [dig(p, "spaceType")?.stringValue ?? ""] : strings(dig(p, "collection")) ?? []
                    #expect(!names.isEmpty && names.allSatisfy { $0.hasPrefix("app.ethogram.") }, "\(name): only app.ethogram.* names")
                }
                continue
            }
            #expect(jsTruthy(dig(main, "key")), "\(name): defs.main.key is required")
            if type == "space" {
                let title = dig(main, "title")?.stringValue ?? ""
                #expect(!JSText.trim(title).isEmpty && title.count <= 64, "\(name): a space needs a title")
                #expect(dig(main, "name") == nil, "\(name): a space has a title, not a name")
                let collections = dig(main, "collections")?.arrayValue ?? []
                #expect(!collections.isEmpty, "\(name): non-empty collections")
                #expect(!collections.contains("*"), "\(name): no wildcard")
                for c in collections {
                    #expect((c.stringValue?.split(separator: ".", omittingEmptySubsequences: false).count ?? 0) >= 3,
                            "\(name): \(c) is not an NSID")
                }
            } else {
                let required = strings(dig(main, "record", "required")) ?? []
                #expect(required.contains("createdAt"), "\(name): record.required must include createdAt")
            }
        }
    }

    // MARK: 2. Parity, 3. metrics

    @Test func item2Parity() throws {
        let lex = try lexicons()
        for (def, names) in [("goal", ["number", "time", "list", "dataset", "game"]),
                             ("cadence", ["number", "time", "list", "dataset", "game"]),
                             ("checkpoint", ["number", "time", "list", "dataset", "game"]),
                             ("reached", ["number", "time", "list", "dataset", "game", "project"]),
                             ("metric", ["number", "time", "dataset"])] {
            // OrderedJSON equality includes key order: the script's
            // JSON.stringify compare.
            let copies = names.map { lex.ordered($0)?["defs"]?[def] }
            let first = try #require(copies[0], "#\(def) missing in \(names[0])")
            for (name, copy) in zip(names, copies) {
                #expect(copy == first, "#\(def) differs or is missing in \(name)")
            }
        }
        // The script's D-30 checks: the challenge takes no checkpoints and no
        // countFrom; #goal.countFrom is a string, knownValues ['all', 'start'].
        let challengeDefs = dig(lex.doc("challenge"), "defs")
        #expect(dig(challengeDefs, "goal", "properties", "checkpoints") == nil && dig(challengeDefs, "checkpoint") == nil,
                "challenge: its #goal takes no checkpoints (D-30)")
        #expect(dig(challengeDefs, "goal", "properties", "countFrom") == nil, "challenge: its #goal takes no countFrom (D-30)")
        let countFrom = dig(lex.doc("number"), "defs", "goal", "properties", "countFrom")
        #expect(dig(countFrom, "type") == "string" && strings(dig(countFrom, "knownValues")) == ["all", "start"])
        // Swift adds the limits the goal form caps at (goalPace.js
        // `MAX_CHECKPOINTS`, goalForm.js `CHECKPOINT_NAME_MAX` and its bytes;
        // 01 §2.2): at most 12 checkpoints, a name of 300 bytes, 60 graphemes.
        let checkpoints = dig(lex.doc("number"), "defs", "goal", "properties", "checkpoints")
        #expect(dig(checkpoints, "type") == "array" && dig(checkpoints, "maxLength") == 12
                && dig(checkpoints, "items", "ref") == "#checkpoint")
        let checkpointName = dig(lex.doc("number"), "defs", "checkpoint", "properties", "name")
        #expect(dig(checkpointName, "maxLength") == 300 && dig(checkpointName, "maxGraphemes") == 60)
        // The challenge's #goal is number's less the three plan keys, each
        // remaining property byte-identical and in the same order, and its
        // #cadence is number's (01 §2.11 item 7: beyond those three keys, only
        // the #goal's own description differs).
        let plan: Set<String> = ["startDate", "countFrom", "checkpoints"]
        guard case .object(let numberGoal)? = lex.ordered("number")?["defs"]?["goal"]?["properties"],
              case .object(let challengeGoal)? = lex.ordered("challenge")?["defs"]?["goal"]?["properties"] else {
            Issue.record("number or challenge: no #goal properties")
            return
        }
        #expect(plan.isSubset(of: numberGoal.map(\.key)), "number's #goal lacks a plan key")
        #expect(challengeGoal == numberGoal.filter { !plan.contains($0.key) })
        #expect(lex.ordered("challenge")?["defs"]?["cadence"] == lex.ordered("number")?["defs"]?["cadence"])
        let numberRest = lex.ordered("number")?["defs"]?["goal"].map { goalBesides($0, plan) }
        let challengeRest = lex.ordered("challenge")?["defs"]?["goal"].map { goalBesides($0, plan) }
        #expect(numberRest != nil && numberRest == challengeRest)
    }

    /// A `#goal` def without its description and without `drop`'s properties.
    private func goalBesides(_ goal: OrderedJSON, _ drop: Set<String>) -> OrderedJSON {
        guard case .object(let members) = goal else { return goal }
        return .object(members.compactMap { m in
            if m.key == "description" { return nil }
            guard m.key == "properties", case .object(let props) = m.value else { return m }
            return OrderedJSON.Member(m.key, .object(props.filter { !drop.contains($0.key) }))
        })
    }

    @Test func item3Metrics() throws {
        let lex = try lexicons()
        for name in ["number", "time", "dataset"] {
            let m = props(lex, name)["metrics"]
            #expect(dig(m, "type") == "array" && dig(m, "maxLength") == 8 && dig(m, "items", "ref") == "#metric",
                    "\(name): metrics must be an array of #metric, at most 8")
        }
        for name in ["list", "game", "project"] {
            #expect(dig(lex.doc(name), "defs", "metric") == nil && props(lex, name)["metrics"] == nil,
                    "\(name): carries metrics")
        }
    }

    // MARK: 4. entryPart, 5. the spaces, 6. column visibility

    @Test func item4EntryPart() throws {
        let lex = try lexicons()
        let main = dig(lex.doc("entryPart"), "defs", "main")
        #expect(dig(main, "type") == "record")
        let required = strings(dig(main, "record", "required")) ?? []
        for key in ["entry", "tracker", "fields", "createdAt"] { #expect(required.contains(key), "required \(key)") }
        let p = props(lex, "entryPart")
        for key in ["entry", "tracker"] {
            #expect(dig(p[key], "type") == "string" && dig(p[key], "format") == "at-uri", "\(key) is an at-uri")
        }
        #expect(dig(p["fields"], "type") == "array")
        #expect(dig(p["fields"], "items", "ref") == "app.ethogram.entry#fieldValue")
        let entryMax = dig(props(lex, "entry")["fields"], "maxLength")
        #expect(entryMax == 32)
        #expect(dig(p["fields"], "maxLength") == entryMax)
        #expect(dig(main, "key") == dig(lex.doc("entry"), "defs", "main", "key"))
        #expect(dig(main, "key") == "any")
        #expect(dig(lex.doc("entry"), "defs", "fieldValue") != nil)
    }

    @Test func item5Spaces() throws {
        let lex = try lexicons()
        let personal = strings(dig(lex.doc("personal"), "defs", "main", "collections")) ?? []
        let group = strings(dig(lex.doc("group"), "defs", "main", "collections")) ?? []
        for part in ["app.ethogram.entryPart", "app.ethogram.folderPart"] {
            #expect(personal.contains(part))
            #expect(!group.contains(part))
        }
    }

    @Test func item6ColumnVisibility() throws {
        let lex = try lexicons()
        let vis = dig(lex.doc("dataset"), "defs", "field", "properties", "visibility")
        #expect(dig(vis, "type") == "string")
        #expect(strings(dig(vis, "knownValues")) == ["public", "unlisted", "private"])
        #expect(dig(vis, "default") == nil && dig(vis, "enum") == nil)
        for name in ["challenge", "game"] {
            for (def, schema) in dig(lex.doc(name), "defs")?.objectValue ?? [:] {
                let p = dig(schema, "properties")?.objectValue ?? [:]
                let isField = p["key"] != nil && p["label"] != nil && p["type"] != nil
                #expect(!(isField && p["visibility"] != nil), "\(name)#\(def) carries visibility")
            }
        }
    }

    // MARK: 7. Workouts, 8. routes, 9. folderPart

    @Test func item7Workouts() throws {
        let lex = try lexicons()
        let modes = ["generic", "workout"]
        let sports = ["run", "ride", "swim", "walk", "hike", "row"]
        func open(_ prop: JSONValue?, _ values: [String], default def: JSONValue? = nil, _ what: String) {
            #expect(dig(prop, "type") == "string", "\(what): a string")
            #expect(strings(dig(prop, "knownValues")) == values, "\(what): knownValues")
            #expect(dig(prop, "enum") == nil, "\(what): no enum")
            #expect(dig(prop, "default") == def, "\(what): default")
        }
        let ds = props(lex, "dataset")
        let tpl = dig(lex.doc("challenge"), "defs", "template", "properties")
        open(ds["entryMode"], modes, default: "generic", "dataset entryMode")
        open(ds["sport"], sports, "dataset sport")
        open(dig(tpl, "entryMode"), modes, "template entryMode")
        open(dig(tpl, "sport"), sports, "template sport")
        for name in ["number", "time", "list", "game", "project"] {
            #expect(props(lex, name)["sport"] == nil, "\(name) carries sport")
            if name != "game" { #expect(props(lex, name)["entryMode"] == nil, "\(name) carries entryMode") }
        }
        #expect(strings(dig(props(lex, "game")["entryMode"], "enum")) == ["generic", "cricket"])
    }

    @Test func item8Routes() throws {
        let lex = try lexicons()
        let route = dig(lex.doc("entry"), "defs", "route")
        #expect(dig(route, "type") == "object")
        #expect(strings(dig(route, "required"))?.contains("polyline") == true)
        let rp = dig(route, "properties")?.objectValue ?? [:]
        #expect(dig(rp["polyline"], "type") == "string")
        #expect((dig(rp["polyline"], "maxLength")?.intValue ?? 0) >= 7200)
        #expect(dig(rp["trimmed"], "type") == "integer" && dig(rp["trimmed"], "minimum") == 0)
        #expect(rp.keys.sorted() == ["polyline", "trimmed"])
        let entryRoute = props(lex, "entry")["route"]
        #expect(dig(entryRoute, "type") == "ref" && dig(entryRoute, "ref") == "#route")
        #expect(!(strings(dig(lex.doc("entry"), "defs", "main", "record", "required")) ?? []).contains("route"))
        let partRecord = dig(lex.doc("entryPart"), "defs", "main", "record")
        #expect(dig(partRecord, "properties", "route", "type") == "ref")
        #expect(dig(partRecord, "properties", "route", "ref") == "app.ethogram.entry#route")
        let partRequired = strings(dig(partRecord, "required")) ?? []
        #expect(partRequired.contains("fields") && !partRequired.contains("route"))
        let dsRoutes = props(lex, "dataset")["routes"]
        #expect(dig(dsRoutes, "type") == "ref" && dig(dsRoutes, "ref") == "#routeSettings")
        #expect(!(strings(dig(lex.doc("dataset"), "defs", "main", "record", "required")) ?? []).contains("routes"))
        let settings = dig(lex.doc("dataset"), "defs", "routeSettings")
        #expect(dig(settings, "type") == "object")
        #expect(strings(dig(settings, "required"))?.contains("visibility") == true)
        let vis = dig(settings, "properties", "visibility")
        #expect(dig(vis, "type") == "string" && strings(dig(vis, "knownValues")) == ["public", "private"])
        #expect(dig(vis, "enum") == nil && dig(vis, "default") == nil)
        // `routes` sits right after `sport`, in the file's order.
        guard case .object(let members)? = lex.ordered("dataset")?["defs"]?["main"]?["record"]?["properties"] else {
            Issue.record("dataset: no record.properties")
            return
        }
        let order = members.map(\.key)
        #expect(order.firstIndex(of: "routes") == order.firstIndex(of: "sport").map { $0 + 1 })
        for name in ["number", "time", "list", "game", "project"] {
            #expect(props(lex, name)["routes"] == nil && dig(lex.doc(name), "defs", "routeSettings") == nil,
                    "\(name) carries routes")
        }
        for name in ["number", "time", "list", "dataset", "game", "project", "challenge"] {
            #expect(dig(lex.doc(name), "defs", "route") == nil, "\(name) defines #route")
        }
        let tpl = dig(lex.doc("challenge"), "defs", "template", "properties")
        #expect(dig(tpl, "routes") == nil && dig(tpl, "route") == nil)
    }

    @Test func item9FolderPart() throws {
        let lex = try lexicons()
        let main = dig(lex.doc("folderPart"), "defs", "main")
        #expect(dig(main, "type") == "record")
        let required = strings(dig(main, "record", "required")) ?? []
        for key in ["folder", "members", "createdAt"] { #expect(required.contains(key), "required \(key)") }
        let p = props(lex, "folderPart")
        #expect(dig(p["folder"], "type") == "string" && dig(p["folder"], "format") == "at-uri")
        #expect(dig(p["members"], "type") == "array")
        #expect(dig(p["members"], "items", "type") == "string" && dig(p["members"], "items", "format") == "at-uri")
        let folderMax = dig(props(lex, "folder")["members"], "maxLength")
        #expect(folderMax == 1000)
        #expect(dig(p["members"], "maxLength") == folderMax)
        for key in ["createdAt", "updatedAt"] {
            #expect(dig(p[key], "type") == "string" && dig(p[key], "format") == "datetime", "\(key) is a datetime")
        }
        #expect(dig(main, "key") == "any")
        #expect(!props(lex, "folder").keys.contains { $0.lowercased().contains("part") })
    }

    // MARK: 10. The in-app copy of the spaces, 12. the registry

    @Test func item10SpaceCollections() throws {
        let lex = try lexicons()
        for type in SpaceType.allCases {
            let declared = strings(dig(lex.doc(type.rawValue), "defs", "main", "collections"))
            #expect(declared == type.collections.map(\.nsid), "\(type): SPACE_COLLECTIONS differs from the lexicon")
            #expect(dig(lex.doc(type.rawValue), "defs", "main", "key")?.stringValue == type.keyRule)
            #expect(dig(lex.doc(type.rawValue), "defs", "main", "title")?.stringValue == type.displayName)
        }
        #expect(SpaceType.personal.collections.count == 16)
        #expect(SpaceType.group.collections.count == 11)
    }

    @Test func item12Registry() throws {
        let lex = try lexicons()
        #expect(lex.recordIds.count == 26)
        #expect(Set(lex.recordIds) == Set(TrackerCollection.allCases.map(\.nsid)))
        #expect(lex.spaceIds == SpaceType.allCases.map(\.nsid).sorted())
        // The record keys: trackers and the TID-keyed records `tid`, the
        // singletons `literal:self`, the rest `any` (01 §3.3).
        let keys: [String: String] = [
            "number": "tid", "time": "tid", "list": "tid", "dataset": "tid", "game": "tid", "project": "tid",
            "folder": "tid", "challenge": "tid", "comment": "tid", "dashboard": "tid", "dashboard.widget": "tid",
            "entry": "any", "entryPart": "any", "folderPart": "any", "challengeParticipant": "any", "follow": "any",
            "like": "any", "block": "any", "checkin": "any",
            "checkins": "literal:self", "preferences": "literal:self", "progress": "literal:self",
            "referral": "literal:self", "profile": "literal:self", "timer": "literal:self",
            "privateSettings": "literal:self",
        ]
        for c in TrackerCollection.allCases {
            #expect(dig(lex.doc(c.rawValue), "defs", "main", "key")?.stringValue == keys[c.rawValue], "\(c) key")
        }
    }

    // MARK: 11. Every declared key through its lens; the required lists

    @Test func item11EveryKeyThroughItsLens() throws {
        let lex = try lexicons()
        var trackerUnion: Set<String> = []
        for c in TrackerCollection.allCases {
            let short = c.rawValue
            let declared = Set(props(lex, short).keys)
            let table = try #require(LensTables.record(short), "\(short): no lens table")
            let known = Set(table.props.keys)
            #expect(declared.isSubset(of: known), "\(short): the lens misses \(declared.subtracting(known).sorted())")
            if let substrate = Substrate(rawValue: short) {
                trackerUnion.formUnion(declared)
                #expect(Kinds.allowedKeys[substrate] == declared.union(["$type"]), "\(short): Kinds.allowedKeys")
            } else {
                let extra = LensTables.offLexicon[short] ?? []
                #expect(known == declared.union(extra), "\(short): lens keys beyond the lexicon \(known.subtracting(declared.union(extra)).sorted())")
            }
        }
        // The superset tracker lens reads exactly the six lexicons' keys,
        // plus `$type` and the off-lexicon `health` (C-8).
        let trackerKeys = Set(LensTables.trackerShared.keys).union(["entryMode"])
        #expect(trackerKeys == trackerUnion.union(LensTables.trackerOffLexicon))

        // Every def of every record lexicon has its lens, which reads every
        // key of every copy and nothing more than their union (plus 2.10's).
        var defKeys: [String: Set<String>] = [:]
        for id in lex.recordIds {
            for (name, schema) in dig(lex.byId[id], "defs")?.objectValue ?? [:] where name != "main" {
                guard let table = LensTables.defs[name] else {
                    Issue.record("\(id)#\(name): no lens")
                    continue
                }
                let declared = keys(dig(schema, "properties"))
                #expect(declared.isSubset(of: Set(table.props.keys)),
                        "\(id)#\(name): \(table.name) misses \(declared.subtracting(table.props.keys).sorted())")
                defKeys[name, default: []].formUnion(declared)
            }
        }
        for (name, table) in LensTables.defs {
            let union = defKeys[name] ?? []
            #expect(!union.isEmpty, "#\(name): no lexicon declares it")
            #expect(Set(table.props.keys) == union.union(LensTables.offLexicon[name] ?? []), "#\(name): \(table.name) keys")
        }
    }

    @Test func requiredListsAsDocumented() throws {
        // 01 §2's (R) marks, record by record.
        let lex = try lexicons()
        let records: [String: [String]] = [
            "number": ["name", "inputMethod", "visibility", "createdAt"],
            "time": ["name", "visibility", "createdAt"],
            "list": ["name", "inputMethod", "visibility", "createdAt"],
            "dataset": ["name", "fields", "visibility", "createdAt"],
            "game": ["name", "roundFields", "visibility", "createdAt"],
            "project": ["name", "milestones", "visibility", "createdAt"],
            "entry": ["tracker", "date", "visibility", "createdAt"],
            "entryPart": ["entry", "tracker", "fields", "createdAt"],
            "folder": ["name", "members", "visibility", "createdAt"],
            "folderPart": ["folder", "members", "createdAt"],
            "challenge": ["name", "substrate", "startDate", "endDate", "createdAt"],
            "challengeParticipant": ["challenge", "tracker", "createdAt"],
            "comment": ["subject", "text", "createdAt"],
            "follow": ["subject", "createdAt"], "like": ["subject", "createdAt"], "block": ["subject", "createdAt"],
            "dashboard": ["title", "widgets", "createdAt"],
            "dashboard.widget": ["dashboard", "type", "createdAt"],
            "preferences": ["createdAt"], "progress": ["createdAt"], "profile": ["createdAt"],
            "referral": ["referrer", "createdAt"],
            "timer": ["tracker", "startedAt", "createdAt"],
            "checkins": ["checkins", "createdAt"],
            "checkin": ["checkin", "date", "n", "startedAt", "createdAt"],
            "privateSettings": ["createdAt"],
        ]
        for c in TrackerCollection.allCases {
            #expect(strings(dig(lex.doc(c.rawValue), "defs", "main", "record", "required")) == records[c.rawValue],
                    "\(c): record.required")
        }
        let defs: [String: [String]] = [
            "cadence": ["frequency"], "rating": ["min", "max"], "field": ["key", "label", "type"],
            "rollup": ["key", "expr"], "milestone": ["id", "title"], "metric": ["key", "label", "basis", "aggregation", "period"],
            "checkpoint": ["value"], "reached": ["kind", "at"],
            "routeSettings": ["visibility"], "precision": ["unit", "places"], "source": ["uri"], "preset": ["value"], "entryOption": ["value"],
            "reminder": ["time"], "connection": ["collection"], "connectionFilter": ["path"], "share": ["enabled"],
            "fieldValue": ["key"], "image": ["image"], "route": ["polyline"], "trackerItem": ["uri", "size"],
            "folderItem": ["id", "name"], "checkin": ["id", "name", "trackers", "schedule"], "pause": ["start"],
            "schedule": ["kind"], "checkinTimes": ["checkin", "updatedAt"],
        ]
        for id in lex.recordIds {
            for (name, schema) in dig(lex.byId[id], "defs")?.objectValue ?? [:] where name != "main" {
                #expect(strings(dig(schema, "required")) == defs[name], "\(id)#\(name): required")
            }
        }
        // A lens getter with a fallback (never nil) reads a required key.
        #expect(records["number"]!.contains("name") && records["folder"]!.contains("name"))
        #expect(records["challenge"]!.contains("name") && records["comment"]!.contains("text"))
        #expect(records["dashboard"]!.contains("title") && defs["fieldValue"]!.contains("key"))
        #expect(TrackerValue().name == "" && FolderValue().name == "" && ChallengeValue().name == "")
        #expect(CommentValue().text == "" && DashboardValue().title == "" && FieldValue().key == "")
    }

    // MARK: 13. Enums

    /// What a lexicon enum or knownValues list must equal, by lexicon and
    /// path; nil for a list the model doesn't map (a test failure).
    private func expected(_ short: String, _ path: String) -> (values: [String], open: Bool)? {
        func all<E: LexEnum>(_: E.Type) -> [String] { E.allCases.map(\.rawValue) }
        let last = path.split(separator: ".").last.map(String.init) ?? path
        switch (short, path) {
        case ("challenge", "#main.substrate"), ("challengeParticipant", "#main.trackerKind"):
            return (all(Substrate.self).filter { $0 != "game" }, false)       // 2.11 item 2
        case ("entry", "#main.trackerKind"):
            return (all(Substrate.self).filter { $0 != "project" }, false)
        case ("dashboard.widget", "#main.type"):
            return (all(WidgetType.self).filter { $0 != "distribution" }, false)   // 2.10: off-lexicon
        case ("challenge", "#template.inputMethod"):
            return (all(InputMethod.self).filter { $0 != "scorecard" }, false)     // 2.11 item 3
        case (_, "#main.inputMethod"):
            guard let s = Substrate(rawValue: short) else { return nil }
            let methods = (Kinds.inputMethods[s] ?? []) + (s == .number ? [.timer] : [])
            return (methods.map(\.rawValue), false)
        case ("game", "#main.entryMode"): return (all(GameEntryMode.self), false)
        case (_, "#main.entryMode"), (_, "#template.entryMode"): return (all(FormEntryMode.self), true)
        case (_, "#main.sport"), (_, "#template.sport"): return (all(SportID.self), true)
        case ("dataset", "#field.visibility"): return (all(FieldVisibility.self), true)
        case ("dataset", "#routeSettings.visibility"): return (all(RouteVisibility.self), true)
        case (_, "#main.visibility"), (_, "#main.defaultVisibility"):
            return (all(TrackerVisibility.self), false)
        case (_, "#main.engagement"), (_, "#main.defaultEngagement"):
            return (all(Engagement.self), false)
        case ("preferences", "#main.units"): return (all(UnitSystem.self), true)
        case ("preferences", "#main.hand"): return (all(Hand.self), false)
        case (_, "#main.theme"): return (all(ThemePreference.self), false)
        case (_, "#main.timeFormat"): return (all(TimeFormat.self), true)
        case ("preferences", "#main.scheme"): return (all(PaletteScheme.self), false)
        case ("preferences", "#main.uiStyle"): return (all(UIStyle.self), false)
        case ("preferences", "#main.navOrder[]"): return (all(NavTab.self), false)
        case ("preferences", "#trackerItem.size"): return (all(QuickLogSize.self), false)
        case ("checkins", "#schedule.kind"): return (all(ScheduleKind.self), true)
        case ("checkins", "#schedule.period"): return (all(SchedulePeriod.self), true)
        case ("entry", "#main.result"): return (all(GameResult.self), false)
        case ("challengeParticipant", "#main.joinedVia"): return (all(JoinedVia.self), false)
        case ("game", "#main.format"): return (all(GameFormat.self), false)
        case ("game", "#main.resultMode"): return (all(GameResultMode.self), false)
        case ("game", "#scoring.aggregation"): return (all(ScoringAggregation.self), false)
        case ("game", "#scoring.direction"): return (all(ScoringDirection.self), false)
        case ("dashboard.widget", "#config.period"): return (all(WidgetPeriod.self), false)
        case ("dashboard.widget", "#config.aggregation"): return (all(WidgetAggregation.self), false)
        case ("dashboard.widget", "#config.stat"): return (all(WidgetStat.self), false)
        case ("number", "#preset.op"): return (all(PresetOp.self), false)
        case ("number", "#entry.method"): return (all(EntryControlMethod.self), false)
        case ("number", "#connection.metric"), ("challenge", "#connection.metric"): return (all(ConnectionMetric.self), false)
        case ("number", "#connectionFilter.op"), ("challenge", "#connectionFilter.op"): return (all(ConnectionFilterOp.self), false)
        case (_, "#goal.type"): return (all(GoalType.self), false)
        case (_, "#goal.basis"): return (all(GoalBasis.self), false)
        case (_, "#goal.aggregation"): return (all(GoalAggregation.self), false)
        case (_, "#goal.direction"): return (all(GoalDirection.self), false)
        case (_, "#goal.period"): return (all(GoalPeriod.self), false)
        case (_, "#goal.scope"): return (all(GoalScope.self), false)
        case (_, "#goal.countFrom"): return (all(GoalCountFrom.self), true)
        case (_, "#reached.kind"): return (all(ReachedKind.self), true)
        case (_, "#main.tile"): return (all(TilePicture.self), true)
        case ("challenge", "#main.winBy"): return (all(ChallengeWinBy.self), true)
        case (_, "#cadence.frequency"): return (all(CadenceFrequency.self), false)
        case (_, "#field.type"): return (all(FieldType.self), false)
        case (_, "#metric.basis"): return (all(MetricBasis.self), true)
        case (_, "#metric.aggregation"): return (all(MetricAggregation.self), true)
        case (_, "#metric.period"): return (all(MetricPeriod.self), true)
        default:
            if last == "dimension" { return (all(MeasureDimension.self), true) }
            if last == "unitOverride" || path == "#precision.unit" { return (all(MeasureUnit.self), true) }
            return nil
        }
    }

    /// Every enum and knownValues list in a schema, with its path.
    private func enumLists(_ schema: JSONValue?, path: String, into out: inout [(String, JSONValue)]) {
        guard let schema, schema.objectValue != nil else { return }
        if dig(schema, "enum") != nil || dig(schema, "knownValues") != nil { out.append((path, schema)) }
        for (key, prop) in dig(schema, "properties")?.objectValue ?? [:] {
            enumLists(prop, path: "\(path).\(key)", into: &out)
        }
        enumLists(dig(schema, "items"), path: path + "[]", into: &out)
        enumLists(dig(schema, "record"), path: path, into: &out)
    }

    @Test func item13EnumsEqualTheirLists() throws {
        let lex = try lexicons()
        var dimensionLists = 0
        var unitLists = 0
        for id in lex.recordIds {
            let short = String(id.dropFirst(LexiconSet.prefix.count))
            for (name, def) in dig(lex.byId[id], "defs")?.objectValue ?? [:] {
                var lists: [(String, JSONValue)] = []
                enumLists(def, path: "#\(name)", into: &lists)
                for (path, schema) in lists {
                    guard let want = expected(short, path) else {
                        Issue.record("\(short) \(path): a list the model doesn't map")
                        continue
                    }
                    let isOpen = dig(schema, "knownValues") != nil
                    let got = strings(dig(schema, isOpen ? "knownValues" : "enum"))
                    #expect(got == want.values, "\(short) \(path)")
                    #expect(isOpen == want.open, "\(short) \(path): \(isOpen ? "knownValues" : "enum")")
                    if path.hasSuffix(".dimension") { dimensionLists += 1 }
                    if path.hasSuffix(".unitOverride") { unitLists += 1 }
                }
            }
        }
        // number, dataset and challenge #field and #rollup, the template.
        #expect(dimensionLists == 6)
        // number, dataset #field, challenge #field.
        #expect(unitLists == 3)
        #expect(MeasureUnit(rawValue: "fl oz") == .flOz && MeasureUnit(rawValue: "°F") == .fahrenheit)
    }

    // MARK: 14. The route shapes are closed

    @Test func item14RouteShapesAreTheDefs() throws {
        let lex = try lexicons()
        let route = keys(dig(lex.doc("entry"), "defs", "route", "properties"))
        let settings = keys(dig(lex.doc("dataset"), "defs", "routeSettings", "properties"))
        #expect(Set(try #require(LensTables.defs["route"]).props.keys) == route)
        #expect(route == ["polyline", "trimmed"])
        #expect(Set(try #require(LensTables.defs["routeSettings"]).props.keys) == settings)
        #expect(settings == ["visibility"])
    }
}
