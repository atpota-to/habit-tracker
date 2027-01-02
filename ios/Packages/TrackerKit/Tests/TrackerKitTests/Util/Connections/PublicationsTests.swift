// A condition with more than one value, and which publications a tracker
// counts (00, C-337): every row is `scripts/check-connection.mjs`'s, over
// `src/utils/connection.js` and `src/utils/publications.js`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PublicationsTests {
    private typealias C = ConnectionForm
    private static let doc = "site.standard.document"
    private static let shared = "at://did:plc:jonas/site.standard.publication/allot"
    private static let zine = "https://zine.example.org"
    private static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    private static let locale = Locale(identifier: "en-US")

    private static func pub(_ key: String) -> String { "at://did:plc:me/site.standard.publication/\(key)" }
    private static func site(_ equals: String, or more: [String] = []) -> JSONValue {
        var f: JSONObject = ["path": "site", "op": "eq", "equals": .string(equals)]
        if !more.isEmpty { f["orEquals"] = .array(more.map(JSONValue.string)) }
        return .object(f)
    }
    private static func config(_ filters: [JSONValue], collection: String = doc) -> JSONObject {
        ["collection": .string(collection), "metric": "count", "dateField": "publishedAt", "filters": .array(filters)]
    }

    // MARK: More than one value

    @Test(arguments: [
        (#"{"op":"eq","equals":"en"}"#, "1000"), (#"{"op":"eq","equals":"en","orEquals":["de","es"]}"#, "1100"),
        (#"{"op":"neq","equals":"en"}"#, "0111"), (#"{"op":"neq","equals":"en","orEquals":["de"]}"#, "0011"),
        (#"{"op":"contains","equals":"e"}"#, "1100"), (#"{"op":"contains","equals":"x","orEquals":["r"]}"#, "0010"),
        (#"{"op":"exists","orEquals":["x"]}"#, "1110"), (#"{"op":"absent","orEquals":["en"]}"#, "0001"),
        (#"{"op":"eq","equals":"en","orEquals":["",null]}"#, "1000"), (#"{"op":"contains","equals":"x","orEquals":[""]}"#, "0000"),
        (#"{"op":"eq","equals":"en","orEquals":"nl"}"#, "1000"),
    ]) func whatPasses(_ condition: String, _ hits: String) {
        let posts: [JSONValue] = [["langs": ["en"]], ["langs": ["nl", "de"]], ["langs": ["fr"]], [:]]
        var f = StoreVectors.object(condition)
        f["path"] = "langs"
        #expect(posts.map { Connections.matchesFilters($0, [.object(f)]) ? "1" : "0" }.joined() == hits)
    }

    @Test(arguments: [
        (#"{"op":"eq","equals":"en","orEquals":["nl","en","","nl",7]}"#, #"{"path":"langs","op":"eq","equals":"en","orEquals":["nl","7"]}"#),
        (#"{"op":"eq","equals":"en","orEquals":[]}"#, #"{"path":"langs","op":"eq","equals":"en"}"#),
        (#"{"op":"exists","equals":"en","orEquals":["nl"]}"#, #"{"path":"langs","op":"exists"}"#),
        (#"{"op":"eq","equals":"","orEquals":["nl"]}"#, nil),
    ] as [(String, String?)]) func whatIsStored(_ condition: String, _ stored: String?) {
        var f = StoreVectors.object(condition)
        f["path"] = "langs"
        let clean = Connections.cleanConnection(ConnectionConfig(raw: Self.config([.object(f)], collection: "app.bsky.feed.post")))
        #expect(clean?.raw["filters"] == stored.map { [StoreVectors.json($0)] })
    }

    @Test func asManyAsTheLexiconTakes() {
        let many = Self.site("a", or: (0 ..< 300).map { "v\($0)" })
        #expect(Connections.cleanConnection(ConnectionConfig(raw: Self.config([many])))?.filters?.first?.orEquals?.count == 100)
    }

    /// An edit of the first value keeps the others, and the form says so.
    @Test func inTheForm() throws {
        let stored = ConnectionConfig(raw: Self.config([["path": "langs", "op": "eq", "equals": "en", "orEquals": ["nl"]]], collection: "app.bsky.feed.post"))
        let ed = C.editableConnection(stored)
        let row = try #require(ed.filters.first)
        #expect(row.orEquals == ["nl"] && !C.definitionChanged(stored, ed) && C.editableConnection(ed) == ed)
        let moved = C.updateCondition(ed, id: row.id, equals: "de")
        #expect(Connections.cleanConnection(moved)?.raw["filters"] == [["path": "langs", "op": "eq", "equals": "de", "orEquals": ["nl"]]])
        #expect(C.conditionWords(row) == "langs is en or nl" && C.moreValuesWords(row) == "Or nl.")
        #expect(C.moreValuesWords(ConnectionFilter(raw: ["op": "exists", "orEquals": ["nl"]])) == "")
        #expect(C.moreValuesWords(ConnectionFilter(raw: ["op": "eq", "equals": "en"])) == "" && C.moreValuesWords(nil) == "")
    }

    // MARK: Which publications

    @Test func onlyThoseAreCounted() {
        let docs: [JSONValue] = [Self.pub("a"), Self.pub("b"), Self.shared, Self.zine, Self.pub("a")].enumerated().map { i, site in
            ["site": .string(site), "publishedAt": .string("2026-10-0\(i + 1)T09:00:00Z")]
        }
        let days = { (filters: [JSONValue]) in
            Connections.deriveEntries(docs, connection: ConnectionConfig(raw: Self.config(filters)), cal: Self.london).map { String($0.date.suffix(2)) }
        }
        #expect(days([]) == ["01", "02", "03", "04", "05"] && days([Self.site(Self.pub("a"))]) == ["01", "05"])
        #expect(days([Self.site(Self.shared, or: [Self.pub("a")])]) == ["01", "03", "05"])
    }

    @Test func thePickAndTheOtherConditions() {
        let title: JSONValue = ["path": "title", "op": "exists"]
        let two = Self.site(Self.shared, or: [Self.pub("a")])
        #expect(Publications.picked(Self.config([title, two])) == [Self.shared, Self.pub("a")])
        #expect(Publications.picked(Self.config([["path": "publication", "equals": .string(Self.zine)]], collection: "pub.leaflet.document")) == [Self.zine])
        for none in [Self.config([]), Self.config([title, ["path": "site", "op": "neq", "equals": "x"]]), Self.config([two], collection: "app.bsky.feed.post"),
                     Self.config([two]).merging(["linkPath": ".site"]) { $1 }, Self.config([.object(two.objectValue!.merging(["id": "c1"]) { $1 })])] {
            #expect(Publications.picked(none) == nil && Publications.without(none) == none)
        }
        #expect(Publications.picked(nil) == nil)
        #expect(Publications.without(Self.config([title, two])) == Self.config([title]))
        #expect(Publications.without(Self.config([two]))["filters"] == nil)
    }

    @Test func inTheSettings() {
        let rows = { (filters: [JSONValue]) in
            C.summaryRows(ConnectionConfig(raw: Self.config(filters)), cal: Self.london, locale: Self.locale).filter { ["publications", "filters"].contains($0.id) }
        }
        let title: JSONValue = ["path": "title", "op": "exists"]
        #expect(rows([Self.site(Self.shared, or: [Self.pub("a")]), title]) == [
            SummaryRow(id: "publications", title: "Only in", value: "2 publications"), SummaryRow(id: "filters", title: "Only when", value: "title exists"),
        ])
        #expect(rows([Self.site(Self.pub("a"))]).map(\.value) == ["1 publication"] && rows([]).isEmpty)
    }

    /// A challenge built from a tracker leaves the owner's publications out.
    @Test func inAChallenge() {
        let title: JSONValue = ["path": "title", "op": "exists"]
        let tracker = TrackerRef(uri: "at://did:plc:me/app.ethogram.number/t", rkey: "t", collection: "app.ethogram.number", value: [
            "inputMethod": "value", "unit": "articles", "connection": .object(Self.config([Self.site(Self.pub("a")), title])),
        ])
        #expect(Challenge.templateFromTracker(tracker)["connection"]?.objectValue?["filters"] == [title])
    }
}
