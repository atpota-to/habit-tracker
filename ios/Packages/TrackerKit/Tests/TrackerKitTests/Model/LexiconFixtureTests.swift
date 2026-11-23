import Foundation
import Testing
import TrackerKit

/// 01 §6.14: the lexicon files themselves, read where they are in the repo
/// (`<repo>/lexicons/`, 00 C-51; `LexiconFiles` finds the folder and fails a
/// checkout that has none).
///
/// `scripts/validate-lexicons.js` is ported rule for rule. Then the files
/// are held against the model: every property a lexicon declares, in a
/// record or in a def, has an accessor on the lens that reads it. The
/// tables that say which accessor reads which key are `RecordLensTests`'s
/// and `DefLensTests`'s, so a property added to a lexicon fails here until
/// its lens and its table have it.
@Suite struct LexiconFixtureTests {
    // MARK: scripts/validate-lexicons.js

    /// The problems the script prints for one file, in its words and its
    /// order. `doc` is the file's JSON, which the script fails apart from
    /// these when it does not parse.
    static func problems(of fileName: String, _ doc: JSONObject) -> [String] {
        var problems: [String] = []
        if doc["lexicon"] != 1 { problems.append("lexicon must be 1") }
        let id = doc["id"]?.stringValue ?? ""
        if id.isEmpty || !id.utf8.starts(with: "to.atpota.tracker.".utf8) { problems.append("id must start with to.atpota.tracker.") }
        if "\(id).json" != fileName { problems.append("filename should match id (\(id).json)") }

        // Two shapes live in the folder: record lexicons, and the `space`
        // declarations of atproto Spaces. They are checked differently.
        let main = doc["defs"]?.objectValue?["main"]?.objectValue
        switch main?["type"]?.stringValue {
        case "space":
            if !jsTruthy(main?["key"]) { problems.append("defs.main.key is required") }
            if JSText.trim(main?["name"]?.stringValue ?? "").isEmpty {
                problems.append("space declarations need a human-readable `name` (shown on the OAuth consent screen)")
            }
            guard let collections = main?["collections"]?.arrayValue, !collections.isEmpty else {
                problems.append("space declarations need a non-empty `collections` array")
                break
            }
            if collections.contains("*") {
                problems.append("`collections` may not contain a wildcard")
            } else {
                // An NSID has at least three parts. JS `split` keeps empty ones.
                let bad = collections.filter { ($0.stringValue?.split(separator: ".", omittingEmptySubsequences: false).count ?? 0) < 3 }
                if !bad.isEmpty { problems.append("collections must be NSIDs (bad: \(bad.map { jsString($0) }.joined(separator: ", ")))") }
            }
        case "record":
            if !jsTruthy(main?["key"]) { problems.append("defs.main.key is required") }
            let required = main?["record"]?.objectValue?["required"]?.arrayValue ?? []
            if !required.contains("createdAt") { problems.append("record.required must include createdAt") }
        default:
            problems.append("defs.main.type must be \"record\" or \"space\"")
        }
        return problems
    }

    /// The script passes: 25 files, none with a problem.
    @Test(.lexicons) func theLexiconsAreWellFormed() throws {
        let lexicons = try LexiconFiles.all()
        #expect(lexicons.count == 25)
        for lexicon in lexicons {
            #expect(Self.problems(of: lexicon.fileName, lexicon.json) == [], "\(lexicon.fileName)")
            // What the rules come to, said directly.
            #expect(lexicon.json["lexicon"] == 1)
            #expect(lexicon.id.hasPrefix("\(trackerNS)."))
            #expect(lexicon.fileName == "\(lexicon.id).json")
            #expect(["record", "space"].contains(lexicon.mainType))
            #expect(!lexicon.key.isEmpty)
        }
        let records = lexicons.filter { $0.mainType == "record" }
        let spaces = lexicons.filter { $0.mainType == "space" }
        #expect(records.count == 23 && spaces.count == 2)
        for record in records {
            #expect(record.required(of: "main").contains("createdAt"), "\(record.name)")
        }
        for space in spaces {
            let collections = (space.main["collections"]?.arrayValue ?? []).compactMap(\.stringValue)
            let name = JSText.trim(space.main["name"]?.stringValue ?? "")
            #expect(!name.isEmpty, "\(space.name)")
            #expect(!collections.isEmpty && !collections.contains("*"), "\(space.name)")
            #expect(collections.allSatisfy { $0.split(separator: ".", omittingEmptySubsequences: false).count >= 3 }, "\(space.name)")
        }
    }

    /// The port's rules bite: each of the script's problems, for a file
    /// that has it.
    @Test func whatTheValidatorCatches() {
        let record: JSONObject = [
            "lexicon": 1, "id": "to.atpota.tracker.thing",
            "defs": ["main": ["type": "record", "key": "tid", "record": ["type": "object", "required": ["createdAt"], "properties": [:]]]],
        ]
        let space: JSONObject = [
            "lexicon": 1, "id": "to.atpota.tracker.room",
            "defs": ["main": ["type": "space", "key": "tid", "name": "A room", "collections": ["to.atpota.tracker.entry"]]],
        ]
        func with(_ doc: JSONObject, _ change: (inout JSONObject) -> Void) -> JSONObject {
            var copy = doc
            change(&copy)
            return copy
        }
        func main(_ doc: JSONObject, _ change: (inout JSONObject) -> Void) -> JSONObject {
            with(doc) { doc in
                var defs = doc["defs"]?.objectValue ?? [:]
                var main = defs["main"]?.objectValue ?? [:]
                change(&main)
                defs["main"] = .object(main)
                doc["defs"] = .object(defs)
            }
        }
        #expect(Self.problems(of: "to.atpota.tracker.thing.json", record) == [])
        #expect(Self.problems(of: "to.atpota.tracker.room.json", space) == [])

        #expect(Self.problems(of: "to.atpota.tracker.thing.json", with(record) { $0["lexicon"] = 2 }) == ["lexicon must be 1"])
        #expect(Self.problems(of: "to.atpota.tracker.thing.json", with(record) { $0["lexicon"] = "1" }) == ["lexicon must be 1"])
        #expect(Self.problems(of: "app.bsky.thing.json", with(record) { $0["id"] = "app.bsky.thing" }) == ["id must start with to.atpota.tracker."])
        #expect(Self.problems(of: "thing.json", record) == ["filename should match id (to.atpota.tracker.thing.json)"])
        #expect(Self.problems(of: "to.atpota.tracker.thing.json", main(record) { $0["type"] = "query" }) == ["defs.main.type must be \"record\" or \"space\""])
        #expect(Self.problems(of: "to.atpota.tracker.thing.json", with(record) { $0["defs"] = [:] }) == ["defs.main.type must be \"record\" or \"space\""])
        #expect(Self.problems(of: "to.atpota.tracker.thing.json", main(record) { $0["key"] = nil }) == ["defs.main.key is required"])
        #expect(Self.problems(of: "to.atpota.tracker.thing.json", main(record) { $0["record"] = ["required": ["name"]] }) == ["record.required must include createdAt"])
        #expect(Self.problems(of: "to.atpota.tracker.thing.json", main(record) { $0["record"] = nil }) == ["record.required must include createdAt"])

        let room = "to.atpota.tracker.room.json"
        let noName = "space declarations need a human-readable `name` (shown on the OAuth consent screen)"
        #expect(Self.problems(of: room, main(space) { $0["key"] = "" }) == ["defs.main.key is required"])
        #expect(Self.problems(of: room, main(space) { $0["name"] = "  " }) == [noName])
        #expect(Self.problems(of: room, main(space) { $0["name"] = 5 }) == [noName])
        #expect(Self.problems(of: room, main(space) { $0["collections"] = [] }) == ["space declarations need a non-empty `collections` array"])
        #expect(Self.problems(of: room, main(space) { $0["collections"] = nil }) == ["space declarations need a non-empty `collections` array"])
        #expect(Self.problems(of: room, main(space) { $0["collections"] = ["to.atpota.tracker.entry", "*"] }) == ["`collections` may not contain a wildcard"])
        #expect(Self.problems(of: room, main(space) { $0["collections"] = ["to.atpota.tracker.entry", "entry", "a.b", 5] }) == ["collections must be NSIDs (bad: entry, a.b, 5)"])
        // Several at once, in the script's order.
        #expect(Self.problems(of: "x.json", ["lexicon": 3, "id": "x.y"]) == [
            "lexicon must be 1", "id must start with to.atpota.tracker.", "filename should match id (x.y.json)",
            "defs.main.type must be \"record\" or \"space\"",
        ])
    }

    // MARK: The lexicons against the model

    /// 01 §1.1's Required column, for each record lexicon. (Its Key column
    /// is checked with the registry, in `CollectionsTests`.)
    @Test(.lexicons) func whatEachRecordRequires() throws {
        let required: [TrackerCollection: [String]] = [
            .number: ["name", "inputMethod", "visibility", "createdAt"],
            .time: ["name", "visibility", "createdAt"],
            .list: ["name", "inputMethod", "visibility", "createdAt"],
            .dataset: ["name", "fields", "visibility", "createdAt"],
            .game: ["name", "roundFields", "visibility", "createdAt"],
            .project: ["name", "milestones", "visibility", "createdAt"],
            .entry: ["tracker", "date", "visibility", "createdAt"],
            .folder: ["name", "members", "visibility", "createdAt"],
            .challenge: ["name", "substrate", "startDate", "endDate", "createdAt"],
            .challengeParticipant: ["challenge", "tracker", "createdAt"],
            .comment: ["subject", "text", "createdAt"],
            .follow: ["subject", "createdAt"],
            .like: ["subject", "createdAt"],
            .block: ["subject", "createdAt"],
            .dashboard: ["title", "widgets", "createdAt"],
            .dashboardWidget: ["dashboard", "type", "createdAt"],
            .preferences: ["createdAt"],
            .progress: ["createdAt"],
            .referral: ["referrer", "createdAt"],
            .profile: ["createdAt"],
            .timer: ["tracker", "startedAt", "createdAt"],
            .checkins: ["checkins", "createdAt"],
            .checkin: ["checkin", "date", "n", "startedAt", "createdAt"],
        ]
        #expect(Set(required.keys) == Set(TrackerCollection.allCases))
        let lexicons = try LexiconFiles.all()
        for collection in TrackerCollection.allCases {
            let lexicon = try LexiconFiles.lexicon(of: collection, in: lexicons)
            #expect(lexicon.required(of: "main") == required[collection], "\(collection.rawValue)")
            // Every required key is a declared one.
            #expect(Set(lexicon.required(of: "main")).isSubset(of: Set(lexicon.properties(of: "main").keys)), "\(collection.rawValue)")
        }
    }

    /// Every property every lexicon declares, in its record and in each of
    /// its defs, has an accessor on the lens that reads it: a row in that
    /// lens's table. And no table lists a key that is neither declared nor
    /// known as one the web writes beyond the lexicons.
    ///
    /// A row holds the accessor's key path and a sample of its type, so a
    /// table cannot list a key its lens does not read. That each sample
    /// is of the kind the lexicon declares is checked where the tables
    /// are: `RecordLensTests.everyRecordLensIsItsLexicon` and
    /// `DefLensTests.everyLensIsItsLexiconDef`.
    @Test(.lexicons) func everyDeclaredPropertyHasALensAccessor() throws {
        let lexicons = try LexiconFiles.all().filter { $0.mainType == "record" }
        var walked = 0
        var defsSeen = Set<String>()
        for lexicon in lexicons {
            let collection = try #require(TrackerCollection(nsid: lexicon.id), "\(lexicon.id) is no collection")
            for def in ["main"] + lexicon.sharedDefs {
                let table = try (def == "main" ? RecordLensTests.table(of: collection) : RecordLensTests.table(ofDef: def))
                #expect(table.collections.contains(collection), "\(table.label) is not listed as reading \(lexicon.name)#\(def)")
                let properties = lexicon.properties(of: def)
                #expect(!properties.isEmpty, "\(lexicon.name)#\(def) declares nothing")
                for key in properties.keys.sorted() {
                    #expect(table.keys.contains(key), "\(lexicon.name)#\(def).\(key) has no accessor on \(table.label)")
                    walked += 1
                }
                if def != "main" { defsSeen.insert(def) }
            }
        }
        // 23 records and 26 defs, some declared by several lexicons.
        #expect(walked >= 500, "\(walked)")
        #expect(defsSeen.count == 26)

        // The other way: a key a table lists is declared by a lexicon the
        // lens reads, or is `$type`, or is listed as beyond the lexicons.
        let tables = RecordLensTests.records() + RecordLensTests.defs() + DefLensTests.all().compactMap { $0 as? any LensTable }
        #expect(tables.count == 18 + 8 + 19)
        for table in tables {
            guard let def = table.name else { continue }               // a blob: a type of the lexicon language
            var declared = Set<String>()
            for collection in table.collections {
                declared.formUnion(try LexiconFiles.lexicon(of: collection, in: lexicons).properties(of: def).keys)
            }
            let beyond = table.keys.subtracting(declared).subtracting(def == "main" ? ["$type"] : [])
            #expect(beyond == table.offLexicon, "\(table.label)")
        }
        #expect(Set(tables.compactMap { $0.name == "main" ? nil : $0.name }) == defsSeen)
    }

    /// `#goal` and `#cadence` are one shape in the six lexicons that
    /// declare them, descriptions aside (01 §1.2): a parity contract, so
    /// one lens serves all six.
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

    /// 01 §2.9: the two space declarations, with the collections each
    /// takes, in the files' order.
    @Test(.lexicons) func theSpaceDeclarations() throws {
        let lexicons = try LexiconFiles.all()
        let trackers = Substrate.order.map(\.collection)
        let declared: [(name: String, key: String, title: String, collections: [TrackerCollection])] = [
            ("personal", "literal:self", "Private tracking", trackers + [.entry, .folder]),
            ("group", "tid", "Tracker group", [.challenge, .challengeParticipant] + trackers + [.entry, .folder, .comment]),
        ]
        #expect(Set(lexicons.filter { $0.mainType == "space" }.map(\.name)) == Set(declared.map(\.name)))
        for space in declared {
            let lexicon = try #require(lexicons.first { $0.id == "\(trackerNS).\(space.name)" }, "lexicons/ has no \(space.name) declaration")
            #expect(lexicon.mainType == "space")
            #expect(lexicon.key == space.key)
            #expect(lexicon.main["name"] == .string(space.title))
            #expect(lexicon.main["collections"] == .array(space.collections.map { .string($0.nsid) }), "\(space.name)")
        }
        // `SpaceType` is these two declarations (01 §6.14's last row).
        // `SpacesTests` holds it against the files themselves.
        #expect(SpaceType.allCases.map(\.rawValue) == declared.map(\.name))
        for (type, space) in zip(SpaceType.allCases, declared) {
            #expect(type.keyRule == space.key && type.displayName == space.title, "\(space.name)")
            #expect(type.collections == space.collections, "\(space.name)")
        }
        // Neither takes a singleton, a like, a follow, a block, a board or
        // a check-in: those stay in the public repo.
        let never: [TrackerCollection] = [
            .timer, .preferences, .like, .dashboard, .dashboardWidget, .follow, .block, .checkins, .checkin, .progress, .referral, .profile,
        ]
        for space in declared {
            #expect(Set(space.collections).isDisjoint(with: never), "\(space.name)")
        }
        #expect(Set(declared.flatMap(\.collections)).union(never) == Set(TrackerCollection.allCases))
    }
}
