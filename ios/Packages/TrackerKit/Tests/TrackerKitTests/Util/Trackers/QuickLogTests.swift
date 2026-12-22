// The quick-log layout: `src/utils/quicklog.js`
// (docs/ios/port/05-utils-trackers.md §5.17, generated with Node 22).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct QuickLogTests {
    static let raw: JSONValue = [
        "items": [
            ["type": "tracker", "uri": "a", "size": "square", "presetId": "p1"],
            ["type": "folder", "id": "f", "name": "", "items": [["uri": "b"], ["uri": 5], "junk"]],
            .null,
            ["uri": "c", "size": "huge"],
        ],
        "removed": ["d", 7],
    ]
    static let n = QuickLog.normalize(raw)

    static func tracker(_ uri: String, _ size: String = "full", tap: String? = nil) -> JSONObject {
        var o: JSONObject = ["type": "tracker", "uri": .string(uri), "size": .string(size)]
        if let tap { o["tap"] = .string(tap) }
        return o
    }
    static func t(_ uri: String, _ size: String = "full", tap: String? = nil) -> QuickLogItem {
        .tracker(QuickLogTrackerItem(raw: tracker(uri, size, tap: tap)))
    }
    static func folder(_ id: String, _ name: String, _ items: [JSONObject]) -> QuickLogItem {
        .folder(QuickLogFolderItem(raw: ["type": "folder", "id": .string(id), "name": .string(name), "items": .array(items.map(JSONValue.object))]))
    }
    static func ref(_ uri: String, _ value: JSONObject = [:]) -> TrackerRef {
        RepoRecord(uri: uri, rkey: uri, collection: "to.atpota.tracker.number", value: value)
    }

    @Test func aStoredLayoutIsRead() {
        #expect(Self.n == QuickLogState(
            items: [Self.t("a", "square", tap: "p1"), Self.folder("f", "Folder", [Self.tracker("b")]), Self.t("c")], removed: ["d"]))
        #expect(QuickLog.normalize(nil) == QuickLogState())
        #expect(QuickLog.normalize(.null) == QuickLogState())
        #expect(QuickLog.normalize("junk") == QuickLogState())
        // A folder's id is made when it has none, and its icon is kept.
        guard case .folder(let made) = QuickLog.normalize(["items": [["type": "folder", "icon": "🏃"]]]).items.first else {
            Issue.record("no folder"); return
        }
        #expect(made.id?.isEmpty == false && made.name == "Folder" && made.icon == "🏃" && made.items == [])
    }

    @Test func lookingUp() {
        #expect(QuickLog.referencedUris(Self.n.items) == ["a", "b", "c"])
        #expect(QuickLog.findItemSize(Self.n.items, "b") == .full)
        #expect(QuickLog.findItemSize(Self.n.items, "z") == nil)
        #expect(QuickLog.findTap(Self.n.items, "a") == "p1")
        #expect(QuickLog.findTap(Self.n.items, "b") == nil)
        #expect(["a", "b", "d", "z"].map { QuickLog.mode(for: Self.n, $0) } == [.square, .full, .off, .full])
    }

    @Test func whatIsDrawn() {
        let layout = QuickLog.resolveLayout(Self.n, active: ["a", "b", "e", "d"].map { Self.ref($0) })
        #expect(layout == [Self.t("a", "square", tap: "p1"), Self.folder("f", "Folder", [Self.tracker("b")]), Self.t("e")])
        #expect(QuickLog.resolveLayout(QuickLogState(), active: [Self.ref("x")]) == [Self.t("x")])
    }

    @Test func moving() {
        let xyz = ["x", "y", "z"].map { Self.t($0) }
        #expect(QuickLog.moveTopTo(xyz, from: 0, to: 2) == ["y", "z", "x"].map { Self.t($0) })
        #expect(QuickLog.moveTopTo(Array(xyz.prefix(2)), from: 1, to: 1) == Array(xyz.prefix(2)))
        let one = [Self.folder("f", "F", ["x", "y", "z"].map { Self.tracker($0) })]
        #expect(QuickLog.moveChildTo(one, folderId: "f", from: 2, to: 0) == [Self.folder("f", "F", ["z", "x", "y"].map { Self.tracker($0) })])
        #expect(QuickLog.moveChildTo(one, folderId: "g", from: 2, to: 0) == one)
    }

    @Test func folders() {
        let a = Self.t("a", "square", tap: "p1"), b = Self.t("b"), c = Self.t("c")
        #expect(QuickLog.ungroupFolder(Self.n.items, folderId: "f") == [a, b, c])
        #expect(QuickLog.assignFolder(Self.n.items, uri: "a", folderId: "f")
            == [Self.folder("f", "Folder", [Self.tracker("b"), Self.tracker("a", "square", tap: "p1")]), c])
        #expect(QuickLog.assignFolder(Self.n.items, uri: "b", folderId: nil) == [a, Self.folder("f", "Folder", []), c, b])
        let made = QuickLog.addFolder(Self.n.items, name: "")
        #expect(made.items == Self.n.items + [Self.folder(made.id, "Folder", [])] && !made.id.isEmpty)
        guard case .folder(let named) = QuickLog.updateFolder(Self.n.items, folderId: "f", name: "Training", icon: "🏃")[1] else {
            Issue.record("no folder"); return
        }
        #expect(named.name == "Training" && named.icon == "🏃" && named.items?.count == 1)
    }

    @Test func sizesAndTaps() {
        #expect(QuickLog.stripUri(Self.n.items, "b") == [Self.t("a", "square", tap: "p1"), Self.folder("f", "Folder", []), Self.t("c")])
        #expect(QuickLog.setUriSize(Self.n.items, "b", .square)[1] == Self.folder("f", "Folder", [Self.tracker("b", "square")]))
        #expect(QuickLog.setTap(Self.n.items, "c", "p2")[2] == Self.t("c", tap: "p2"))
        #expect(QuickLog.setTap(Self.n.items, "a", nil)[0] == Self.t("a", "square"))
    }

    @Test func turningATrackerOnAndOff() {
        #expect(QuickLog.applyMode(Self.n, uri: "a", mode: .off)
            == QuickLogState(items: Array(Self.n.items.dropFirst()), removed: ["d", "a"]))
        #expect(QuickLog.applyMode(Self.n, uri: "d", mode: .square)
            == QuickLogState(items: Self.n.items + [Self.t("d", "square")], removed: []))
        #expect(QuickLog.applyMode(Self.n, uri: "b", mode: .full) == Self.n)
    }

    @Test func whatATapDoes() {
        let counter = Self.ref("k", ["inputMethod": "counter", "scale": 0, "presets": [
            ["id": "p1", "value": 2, "op": "add"], ["id": "p2", "value": 5, "label": "Big", "op": "add"],
        ]])
        let toggle = Self.ref("t", ["inputMethod": "toggle"])
        #expect(QuickLog.tapOptions(counter) == TapOptions(
            options: [TapOption(value: "p1", label: "2"), TapOption(value: "p2", label: "Big")], def: "p1"))
        #expect(QuickLog.tapOptions(toggle) == TapOptions(
            options: [TapOption(value: "done", label: "Mark done"), TapOption(value: "missed", label: "Mark missed")], def: "done"))
        #expect(QuickLog.resolveTap(counter, item: QuickLogTrackerItem(raw: ["tap": "nope"]).asItem) == "p1")
        #expect(QuickLog.resolveTap(toggle, item: QuickLogTrackerItem(raw: ["tap": "missed"]).asItem) == "missed")
        #expect(QuickLog.resolveTap(toggle, item: nil) == "done")
        #expect(QuickLog.tapOptions(counter, labelFor: { "+\($0.value ?? 0)" }).options.map(\.label) == ["+2", "+5"])
    }
}

private extension QuickLogTrackerItem {
    var asItem: QuickLogItem { .tracker(self) }
}
