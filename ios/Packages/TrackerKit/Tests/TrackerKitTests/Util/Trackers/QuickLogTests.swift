import Foundation
import Testing
import TrackerKit

/// `QuickLog` against utils/quicklog.js: 05 §5.17's table, then every row
/// of `js-leaves-quicklog.json`.
@Suite struct QuickLogTests {
    /// Ids as the fixture writes the ones the JS made: `new0`, `new1`, ...
    final class Counter {
        var made = 0
        func next() -> String {
            defer { made += 1 }
            return "new\(made)"
        }
    }

    static func items(_ json: JSONValue) -> [QuickLogItem] {
        (json.arrayValue ?? []).compactMap { QuickLogItem(json: $0) }
    }

    static func json(_ items: [QuickLogItem]) -> JSONValue {
        .array(items.map(\.json))
    }

    /// A JSON value as the text it is written as, keys sorted. `JSONValue`'s
    /// `==` is Swift's, which calls two spellings of one character the same
    /// string; the JS tells them apart, and so does this.
    static func written(_ value: JSONValue) -> String {
        (try? TrackerJSON.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "not JSON: \(value)"
    }

    static func tracker(_ substrate: Substrate, _ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://did:plc:test/\(substrate.collection.nsid)/t", rkey: "t", collection: substrate.collection.nsid, value: value)
    }

    /// 05 §5.17's `n`.
    static let raw: JSONValue = [
        "items": [
            ["type": "tracker", "uri": "a", "size": "square", "presetId": "p1"],
            ["type": "folder", "id": "f", "name": "", "items": [["uri": "b"], ["uri": 5], "junk"]],
            .null,
            ["uri": "c", "size": "huge"],
        ],
        "removed": ["d", 7],
    ]
    static let n = QuickLog.normalize(raw) { "unused" }

    static let a: JSONValue = ["type": "tracker", "uri": "a", "size": "square", "tap": "p1"]
    static let b: JSONValue = ["type": "tracker", "uri": "b", "size": "full"]
    static let c: JSONValue = ["type": "tracker", "uri": "c", "size": "full"]
    static func folder(_ items: [JSONValue]) -> JSONValue {
        ["type": "folder", "id": "f", "name": "Folder", "items": .array(items)]
    }

    // MARK: 05 §5.17

    @Test func normalizing() {
        #expect(Self.json(Self.n.items) == [Self.a, Self.folder([Self.b]), Self.c])
        #expect(Self.n.removed == ["d"])
        let empty = QuickLog.normalize(nil) { "unused" }
        #expect(empty.items.isEmpty)
        #expect(empty.removed.isEmpty)
        #expect(QuickLog.normalize(.null) { "unused" } == QuickLogState())
    }

    @Test func aFolderWithNoIdIsGivenOne() {
        let counter = Counter()
        let state = QuickLog.normalize(["items": [["type": "folder"], ["type": "folder", "id": "kept"], ["type": "folder", "id": ""]]], newId: counter.next)
        #expect(Self.json(state.items) == [
            ["type": "folder", "id": "new0", "name": "Folder", "items": []],
            ["type": "folder", "id": "kept", "name": "Folder", "items": []],
            ["type": "folder", "id": "new1", "name": "Folder", "items": []],
        ])
        // The maker is asked only for a folder that has none.
        #expect(counter.made == 2)
    }

    @Test func queries() {
        #expect(QuickLog.referencedUris(Self.n.items) == ["a", "b", "c"])
        #expect(QuickLog.findItemSize(Self.n.items, "b") == .full)
        #expect(QuickLog.findItemSize(Self.n.items, "z") == nil)
        #expect(QuickLog.findTap(Self.n.items, "a") == "p1")
        #expect(QuickLog.findTap(Self.n.items, "b") == nil)
        #expect(["a", "b", "d", "z"].map { QuickLog.mode(for: Self.n, $0) } == [.square, .full, .off, .full])
        #expect(QuickLogMode.allCases.map(\.rawValue) == ["off", "full", "square"])
    }

    /// A URI is its code units, as in the JS (`===`, a `Set`): "é" typed as
    /// one code point and as "e" with a combining acute are two trackers.
    /// Run in Node: `referencedUris(items).size` is 2, and `resolveLayout`
    /// with only the second live is its one row, not that row and a second,
    /// trailing one.
    @Test func twoSpellingsOfOneCharacterAreTwoUris() {
        let (composed, decomposed) = ("at://d/c/\u{E9}", "at://d/c/e\u{301}")
        #expect(composed == decomposed)                      // Swift's ==
        let state = QuickLog.normalize(["items": [["uri": .string(composed), "size": "square"], ["uri": .string(decomposed)]]]) { "unused" }
        let live = { (uri: String) in TrackerRef(uri: uri, rkey: "r", collection: TrackerCollection.number.nsid, value: [:]) }
        func uris(_ items: [QuickLogItem]) -> [[UInt8]] { items.map { Array(($0.json.objectValue?["uri"]?.stringValue ?? "").utf8) } }

        #expect(QuickLog.referencedUris(state.items).map { Array($0.utf8) } == [Array(composed.utf8), Array(decomposed.utf8)])
        #expect(uris(QuickLog.resolveLayout(state, active: [live(decomposed)])) == [Array(decomposed.utf8)])
        #expect(uris(QuickLog.resolveLayout(state, active: [live(composed)])) == [Array(composed.utf8)])
        #expect(uris(QuickLog.resolveLayout(state, active: [live(decomposed), live(composed)])) == [Array(composed.utf8), Array(decomposed.utf8)])
        // One spelling arranged and the other not: the other follows as a row of its own.
        let one = QuickLogState(items: [state.items[0]], removed: [])
        #expect(uris(QuickLog.resolveLayout(one, active: [live(decomposed), live(composed)])) == [Array(composed.utf8), Array(decomposed.utf8)])
        // Removed in one spelling, live in the other: still shown.
        #expect(uris(QuickLog.resolveLayout(QuickLogState(removed: [composed]), active: [live(decomposed)])) == [Array(decomposed.utf8)])
        #expect(QuickLog.resolveLayout(QuickLogState(removed: [composed]), active: [live(composed)]).isEmpty)
        // The same URI twice is listed once, where it first comes.
        let twice = QuickLog.normalize(["items": [["uri": "b"], ["type": "folder", "id": "f", "items": [["uri": "a"], ["uri": "b"]]], ["uri": "a"]]]) { "unused" }
        #expect(QuickLog.referencedUris(twice.items) == ["b", "a"])

        // A move inside a folder that swaps the two spellings is a move: the JS puts the second first.
        let twins = QuickLog.normalize(["items": [["type": "folder", "id": "h", "name": "Twins", "items": [["uri": .string(composed)], ["uri": .string(decomposed)]]]]]) { "unused" }
        func children(_ items: [QuickLogItem]) -> [[UInt8]] {
            (items.first?.json.objectValue?["items"]?.arrayValue ?? []).map { Array(($0.objectValue?["uri"]?.stringValue ?? "").utf8) }
        }
        #expect(children(twins.items) == [Array(composed.utf8), Array(decomposed.utf8)])
        #expect(children(QuickLog.moveChildTo(twins.items, folderId: "h", from: 0, to: 1)) == [Array(decomposed.utf8), Array(composed.utf8)])
        #expect(children(QuickLog.moveChildTo(twins.items, folderId: "h", from: 1, to: 0)) == [Array(decomposed.utf8), Array(composed.utf8)])
        // No move: equal places, or one out of range.
        #expect(children(QuickLog.moveChildTo(twins.items, folderId: "h", from: 1, to: 1)) == [Array(composed.utf8), Array(decomposed.utf8)])
        #expect(children(QuickLog.moveChildTo(twins.items, folderId: "h", from: 0, to: 2)) == [Array(composed.utf8), Array(decomposed.utf8)])
        #expect(children(QuickLog.moveTopTo(twins.items + twins.items, from: 0, to: 1)).count == 2)
    }

    @Test func resolvingAgainstTheLiveTrackers() {
        let active = ["a", "b", "e", "d"].map { TrackerRef(uri: $0, rkey: $0, collection: TrackerCollection.number.nsid, value: [:]) }
        // `a` (square, p1), folder `f` with `b`, then `e` full: `d` is removed and `c` is not live.
        #expect(Self.json(QuickLog.resolveLayout(Self.n, active: active)) == [Self.a, Self.folder([Self.b]), ["type": "tracker", "uri": "e", "size": "full"]])
    }

    @Test func moving() {
        let (x, y, z) = (Self.items([["uri": "x"]])[0], Self.items([["uri": "y"]])[0], Self.items([["uri": "z"]])[0])
        #expect(QuickLog.moveTopTo([x, y, z], from: 0, to: 2) == [y, z, x])
        #expect(QuickLog.moveTopTo([x, y], from: 1, to: 1) == [x, y])
        #expect(QuickLog.moveTopTo([x, y], from: 0, to: 2) == [x, y])
        #expect(QuickLog.moveTopTo([x, y], from: -1, to: 0) == [x, y])
    }

    @Test func folders() {
        #expect(Self.json(QuickLog.ungroupFolder(Self.n.items, folderId: "f")) == [Self.a, Self.b, Self.c])
        // Into the folder, keeping its size and its tap.
        #expect(Self.json(QuickLog.assignFolder(Self.n.items, uri: "a", folderId: "f")) == [Self.folder([Self.b, Self.a]), Self.c])
        // Back to the top level.
        #expect(Self.json(QuickLog.assignFolder(Self.n.items, uri: "b", folderId: nil)) == [Self.a, Self.folder([]), Self.c, Self.b])

        let added = QuickLog.addFolder(Self.n.items, name: "  Lunch ") { "tid" }
        #expect(added.id == "tid")
        #expect(added.items.last?.json == ["type": "folder", "id": "tid", "name": "Lunch", "items": []])
        #expect(QuickLog.addFolder([], name: nil) { "tid" }.items.first?.json == ["type": "folder", "id": "tid", "name": "Folder", "items": []])
    }

    @Test func applyingAMode() {
        let off = QuickLog.applyMode(Self.n, uri: "a", mode: .off)
        #expect(Self.json(off.items) == [Self.folder([Self.b]), Self.c])
        #expect(off.removed == ["d", "a"])

        let square = QuickLog.applyMode(Self.n, uri: "d", mode: .square)
        #expect(Self.json(square.items) == [Self.a, Self.folder([Self.b]), Self.c, ["type": "tracker", "uri": "d", "size": "square"]])
        #expect(square.removed.isEmpty)

        let full = QuickLog.applyMode(Self.n, uri: "b", mode: .full)
        #expect(full.items == Self.n.items)
        #expect(full.removed == ["d"])
    }

    @Test func oneTapActions() {
        let counter = Self.tracker(.number, ["inputMethod": "counter", "presets": [["id": "p1", "value": 2], ["id": "p2", "label": "Big", "value": 5]]])
        let toggle = Self.tracker(.number, ["inputMethod": "toggle"])
        #expect(QuickLog.tapOptions(counter) == TapOptions(options: [TapOption(value: "p1", label: "2"), TapOption(value: "p2", label: "Big")], def: "p1"))
        #expect(QuickLog.tapOptions(toggle)
            == TapOptions(options: [TapOption(value: "done", label: "Mark done"), TapOption(value: "missed", label: "Mark missed")], def: "done"))
        #expect(QuickLog.resolveTap(counter, item: Self.items([["uri": "a", "tap": "nope"]])[0]) == "p1")
        #expect(QuickLog.resolveTap(toggle, item: Self.items([["uri": "a", "tap": "missed"]])[0]) == "missed")
        // A game has no presets: no choices and no default.
        #expect(QuickLog.tapOptions(Self.tracker(.game, ["inputMethod": "scorecard"])) == TapOptions(options: [], def: nil))
        #expect(TapOptionValue.allCases.map(\.rawValue) == ["done", "missed", "clock", "next", "write", "open"])
    }

    // MARK: The fixture, row by row

    @Test func whateverTheRecordHolds() throws {
        let fixture: JSQuickLogFixture = try JSLeavesFixture.load("js-leaves-quicklog")
        #expect(QuickLogMode.allCases.map(\.rawValue) == fixture.modes)
        var mismatches = Mismatches()
        for (index, row) in fixture.normalize.enumerated() {
            let counter = Counter()
            let got = QuickLog.normalize(row.raw, newId: counter.next)
            let what = "normalizeQuickLog row \(index): \(row.raw.map { "\($0)" } ?? "nil")"
            mismatches.checkText(Self.written(Self.json(got.items)), Self.written(.array(row.r.items)), "\(what): items")
            mismatches.checkText(Self.written(.array(got.removed.map(JSONValue.string))), Self.written(.array(row.r.removed.map(JSONValue.string))), "\(what): removed")
            // What it returns is well-formed: normalizing it again changes nothing.
            mismatches.check(QuickLog.normalize(["items": Self.json(got.items), "removed": .array(got.removed.map(JSONValue.string))]) { "again" }, got,
                             "\(what): normalized twice")
        }
        mismatches.report("normalizeQuickLog")
    }

    @Test func everyCallOnEveryArrangement() throws {
        let fixture: JSQuickLogFixture = try JSLeavesFixture.load("js-leaves-quicklog")
        let states = try fixture.states.map { try $0.quickLog() }
        var mismatches = Mismatches()
        var seen: Set<String> = []
        for (index, op) in fixture.ops.enumerated() {
            let state = states[op.on]
            let items = state.items
            let what = "\(op.op) row \(index) on state \(op.on)"
            seen.insert(op.op)
            let uri = op.uri ?? ""
            switch op.op {
            case "referenced":
                mismatches.checkText(Self.written(.array(QuickLog.referencedUris(items).map(JSONValue.string))), Self.written(op.r), what)
            case "find":
                let want = op.r.objectValue ?? [:]
                mismatches.check(QuickLog.findItemSize(items, uri)?.rawValue, want["size"]?.stringValue, "\(what): size of \(uri)")
                mismatches.checkText(QuickLog.findTap(items, uri), want["tap"]?.stringValue, "\(what): tap of \(uri)")
                mismatches.check(QuickLog.mode(for: state, uri).rawValue, want["mode"]?.stringValue ?? "", "\(what): mode of \(uri)")
            case "strip":
                mismatches.checkText(Self.written(Self.json(QuickLog.stripUri(items, uri))), Self.written(op.r), "\(what) \(uri)")
            case "setSize":
                let size = try #require(op.size.flatMap(QuickLogSize.init(rawValue:)))
                mismatches.checkText(Self.written(Self.json(QuickLog.setUriSize(items, uri, size))), Self.written(op.r), "\(what) \(uri) \(size)")
            case "setTap":
                mismatches.checkText(Self.written(Self.json(QuickLog.setTap(items, uri, op.tap))), Self.written(op.r), "\(what) \(uri) \(op.tap ?? "nil")")
            case "assign":
                mismatches.checkText(Self.written(Self.json(QuickLog.assignFolder(items, uri: uri, folderId: op.folderId))), Self.written(op.r),
                                     "\(what) \(uri) → \(op.folderId ?? "nil")")
            case "mode":
                let mode = try #require(op.mode.flatMap(QuickLogMode.init(rawValue:)))
                let got = QuickLog.applyMode(state, uri: uri, mode: mode)
                mismatches.checkText(Self.written(["items": Self.json(got.items), "removed": .array(got.removed.map(JSONValue.string))]), Self.written(op.r),
                                     "\(what) \(uri) \(mode)")
            case "resolve":
                let active = (op.active ?? []).map { TrackerRef(uri: $0, rkey: $0, collection: TrackerCollection.number.nsid, value: ["name": .string($0)]) }
                mismatches.checkText(Self.written(Self.json(QuickLog.resolveLayout(state, active: active))), Self.written(op.r), "\(what) \(op.active ?? [])")
            case "moveTop":
                mismatches.checkText(Self.written(Self.json(QuickLog.moveTopTo(items, from: try #require(op.from), to: try #require(op.to)))), Self.written(op.r), what)
            case "moveChild":
                let moved = QuickLog.moveChildTo(items, folderId: try #require(op.folderId), from: try #require(op.from), to: try #require(op.to))
                mismatches.checkText(Self.written(Self.json(moved)), Self.written(op.r), "\(what) in \(op.folderId ?? "")")
            case "ungroup":
                mismatches.checkText(Self.written(Self.json(QuickLog.ungroupFolder(items, folderId: try #require(op.folderId)))), Self.written(op.r),
                                     "\(what) \(op.folderId ?? "")")
            case "update":
                let updated = QuickLog.updateFolder(items, folderId: try #require(op.folderId), name: op.name, icon: op.icon)
                mismatches.checkText(Self.written(Self.json(updated)), Self.written(op.r), "\(what) \(op.folderId ?? "")")
            case "addFolder":
                let added = QuickLog.addFolder(items, name: op.name) { "new0" }
                mismatches.checkText(Self.written(Self.json(added.items)), Self.written(op.r), "\(what) \(op.name ?? "nil")")
                mismatches.check(added.id, "new0", "\(what): id")
            default:
                Issue.record("js-leaves-quicklog.json has an op this suite does not run: \(op.op)")
            }
        }
        mismatches.report("quicklog.js's queries and changes")
        #expect(seen == ["referenced", "find", "strip", "setSize", "setTap", "assign", "mode", "resolve", "moveTop", "moveChild", "ungroup", "update", "addFolder"])
    }

    @Test func everyOneTapAction() throws {
        let fixture: JSQuickLogFixture = try JSLeavesFixture.load("js-leaves-quicklog")
        var mismatches = Mismatches()
        for (index, row) in fixture.taps.enumerated() {
            let what = "tracker \(index) (\(row.t.substrate?.rawValue ?? "?") \(row.t.value))"
            let got = QuickLog.tapOptions(row.t)
            mismatches.check(got.options.map(\.value), row.options.map(\.value), "tapOptions values: \(what)")
            mismatches.check(got.options.map(\.label), row.options.map(\.label), "tapOptions labels: \(what)")
            mismatches.check(got.def, row.def, "tapOptions def: \(what)")
            mismatches.check(QuickLog.tapOptions(row.t) { "#" + ($0.id ?? "") }.options.map(\.label), row.labelled, "tapOptions with labelFor: \(what)")
            for resolved in row.resolved {
                let item = resolved.item.flatMap { QuickLogItem(json: $0) }
                mismatches.check(QuickLog.resolveTap(row.t, item: item), resolved.tap, "resolveTap(\(resolved.item.map { "\($0)" } ?? "nil")): \(what)")
            }
        }
        mismatches.report("tapOptions, resolveTap")
    }
}
