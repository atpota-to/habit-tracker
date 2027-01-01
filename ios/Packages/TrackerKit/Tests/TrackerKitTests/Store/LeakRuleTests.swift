// The leak rule (docs/ios/port/02-store.md vectors §5.7; 01-model.md §6.7's
// leak rows and the private parts').

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LeakRuleTests {
    typealias V = StoreVectors
    static let run = V.uri("number", "run")
    static let sp = V.uri(in: V.personal, "number", "s1")
    static let inGroup = V.uri(in: V.group, "number", "g1")

    private func infer(_ collection: String, _ record: JSONObject?) -> String? {
        LeakRule.inferSpace(collection: "\(V.ns).\(collection)", record: record)
    }

    @Test func canReference() {
        let rows: [(String?, String?, Bool)] = [
            (nil, Self.run, true), (nil, Self.sp, false), (V.personal, Self.sp, true),
            ("at:space/did:plc:me/app.ethogram.group/x", Self.sp, false), (V.group, Self.run, true),
            (nil, Self.inGroup, false), (V.group, Self.inGroup, true), (V.group, Self.sp, false),
            // A part may name its public entry; a public folder no private tracker.
            (V.personal, V.uri("entry", "e1"), true), ("", Self.sp, false), (nil, nil, true), (nil, "", true),
        ]
        for (dest, uri, can) in rows {
            #expect(LeakRule.canReference(dest: dest, uri: uri) == can, "\(dest ?? "nil") \(uri ?? "nil")")
        }
    }

    @Test func namesSpace() {
        #expect(LeakRule.namesSpace(["a": [["b": .string(Self.sp)]]] as JSONValue))
        #expect(!LeakRule.namesSpace(["a": .string(Self.run)] as JSONValue))
        #expect(LeakRule.namesSpace("at:space/did:plc:me/x/y" as JSONValue))
        #expect(LeakRule.namesSpace(.string(Self.inGroup)))
        #expect(LeakRule.namesSpace(V.json(#"{"a":[1,{"b":"at:space/did:plc:x/t/k"}]}"#)))
        #expect(!LeakRule.namesSpace(V.json(#"{"members":["at://did/c/r"]}"#)))
        #expect(!LeakRule.namesSpace(JSONValue.null) && !LeakRule.namesSpace([] as JSONValue))
        #expect(!LeakRule.namesSpace(nil as JSONValue?))
        #expect(LeakRule.namesSpace(["x": .string(Self.sp)] as JSONObject))
        #expect(!LeakRule.namesSpace([Self.sp: 1] as JSONObject), "a key is no reference")
    }

    /// What the tests of everything shared, sent and handed over look for
    /// (`Support/SpaceLeak.swift`): it must find what it is there to find.
    @Test func whatNamesASpace() {
        let path = "/space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/r2"
        for text in [Self.sp, V.personal, path, "to=\(URIComponent.encode(path))", "group=\(URIComponent.encode(V.group))",
                     "url=\(URIComponent.encode("to=\(URIComponent.encode(path))"))", #"{"tracker":"at:space\/did:plc:me\/t\/k"}"#] {
            #expect(namesASpace("Ran 10 km. \(text) and on"), "\(text)")
        }
        for text in ["", Self.run, "app.ethogram.personal", "100% of a private space", "https://ethogram.app/profile/did%3Aplc%3Ame", "/spaces/read"] {
            #expect(!namesASpace(text), "\(text)")
        }
    }

    @Test func depth() {
        for (n, found) in [(0, true), (1, true), (16, true), (17, true), (18, false)] {
            let value = (0 ..< n).reduce("at:space/did:plc:x/t/k" as JSONValue) { v, _ in ["a": v] }
            #expect(LeakRule.namesSpace(value) == found, "\(n) objects deep")
        }
    }

    @Test func inferSpace() {
        #expect(infer("entry", ["tracker": .string(Self.sp)]) == V.personal)
        #expect(infer("dashboard.widget", ["tracker": .string(Self.sp)]) == nil, "a chart is kept where its board is")
        #expect(infer("dashboard.widget", ["dashboard": .string(V.uri(in: V.personal, "dashboard", "b"))]) == V.personal)
        #expect(infer("comment", ["subject": .string(V.uri(in: V.personal, "entry", "e1"))]) == nil)
        #expect(infer("comment", ["subject": .string(V.uri(in: V.group, "entry", "e1"))]) == V.group)
        #expect(infer("entry", ["tracker": .string(Self.run)]) == nil)
        #expect(infer("entry", nil) == nil && infer("entry", ["tracker": 5]) == nil)
        #expect(infer("entry", ["tracker": "at://did/c/r", "challenge": .string(Self.inGroup)]) == V.group,
                "a public parent is passed over")
        #expect(infer("comment", ["tracker": .string(Self.sp), "challenge": .string(Self.inGroup)]) == nil,
                "the first that names a space decides")
    }

    /// The private parts name what is public, never the reverse.
    @Test func parts() {
        let entry = V.uri("entry", "e1"), form = V.uri("dataset", "ride")
        func part(_ tracker: String) -> JSONObject {
            ["entry": .string(entry), "tracker": .string(tracker), "fields": []]
        }
        #expect(infer("entryPart", part(form)) == nil, "its writer says where it goes")
        #expect(infer("entryPart", part(V.uri(in: V.personal, "dataset", "d"))) == V.personal)
        #expect(infer("entryPart", part(V.uri(in: V.group, "dataset", "d"))) == nil)
        let folder: JSONObject = ["folder": .string(V.uri("folder", "f")), "members": [.string(Self.run), .string(Self.sp)]]
        #expect(infer("folderPart", folder) == nil)
        #expect(infer("folderPart", ["tracker": .string(Self.sp)]) == V.personal)
        #expect(LeakRule.namesSpace(folder))
        #expect(!LeakRule.namesSpace(["entry": .string(entry), "tracker": .string(form),
                                      "fields": [["key": "hr", "value": 150]]] as JSONObject))
    }

    @Test func whereARecordLives() {
        #expect(LeakRule.spaceOf(V.row("number", "s1", space: V.personal)) == V.personal)
        #expect(LeakRule.spaceOf(V.row("number", "s1", uri: Self.sp)) == V.personal, "by its URI alone too")
        #expect(LeakRule.spaceOf(V.row("number", "run")) == nil && LeakRule.spaceOf(nil) == nil)
    }
}
