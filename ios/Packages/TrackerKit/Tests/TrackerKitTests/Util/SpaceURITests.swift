// Space URIs (docs/ios/port/01-model.md §3.4, §4.10, vectors §6.7;
// `src/utils/spaceUri.js`). The leak-rule rows of §6.7 (`canReference`,
// `namesSpace`, `inferSpace`) belong to K3.3's `LeakRuleTests`; `opKey` to
// 02's outbox. The rows marked Node were computed by Node 22. The public
// forms (Util/AtURI.swift: `buildAtUri`, 03 §5.5's vector, and folders.js's
// `collectionOf` regex) are at the end.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SpaceURITests {
    static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"
    static let group = "at://did:plc:me/space/to.atpota.tracker.group/3kgrp"

    struct Row {
        let uri: String?
        let isSpace: Bool
        let parsed: ParsedSpaceURI?
        let spaceOf: String?
        let rkeyOf: String?
        let label: String
    }

    static func parsed(_ authority: String, _ type: String, _ skey: String, _ spaceUri: String, _ did: String? = nil,
                       _ collection: String? = nil, _ rkey: String? = nil) -> ParsedSpaceURI {
        ParsedSpaceURI(authority: authority, type: type, skey: skey, spaceUri: spaceUri, did: did,
                       collection: collection, rkey: rkey)
    }

    static let rows: [Row] = [
        Row(uri: personal, isSpace: true,
            parsed: parsed("did:plc:me", "to.atpota.tracker.personal", "self", personal),
            spaceOf: personal, rkeyOf: nil, label: "personal"),
        Row(uri: group + "/did:plc:you/to.atpota.tracker.number/3krec", isSpace: true,
            parsed: parsed("did:plc:me", "to.atpota.tracker.group", "3kgrp", group, "did:plc:you",
                           "to.atpota.tracker.number", "3krec"),
            spaceOf: group, rkeyOf: "3krec", label: "group · 3kgrp"),
        Row(uri: "at://did:plc:me/to.atpota.tracker.number/3krec", isSpace: false, parsed: nil, spaceOf: nil,
            rkeyOf: "3krec", label: ""),
        Row(uri: "at://did:plc:me/space", isSpace: true, parsed: nil, spaceOf: nil, rkeyOf: nil, label: ""),
        Row(uri: "at://did:plc:me/space/to.atpota.tracker.group", isSpace: true, parsed: nil, spaceOf: nil,
            rkeyOf: nil, label: ""),
        Row(uri: group + "/did:plc:you", isSpace: true,
            parsed: parsed("did:plc:me", "to.atpota.tracker.group", "3kgrp", group, "did:plc:you"),
            spaceOf: group, rkeyOf: nil, label: "group · 3kgrp"),
        Row(uri: "at:/did:plc:me/space/x/y", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: "y", label: ""),
        Row(uri: "did:plc:me", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: nil, label: ""),
        Row(uri: "at://", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: nil, label: ""),
        Row(uri: "", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: nil, label: ""),
        Row(uri: nil, isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: nil, label: ""),
        Row(uri: "at://did:plc:me/space/a/b/c/d/e/f/g", isSpace: true,
            parsed: parsed("did:plc:me", "a", "b", "at://did:plc:me/space/a/b", "c", "d", "e"),
            spaceOf: "at://did:plc:me/space/a/b", rkeyOf: "e", label: "a · b"),
        Row(uri: "at://did/c/", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: "", label: ""),
        Row(uri: "at://did:plc:me/space//x", isSpace: true, parsed: nil, spaceOf: nil, rkeyOf: nil, label: ""),
        // Node
        Row(uri: "at:///space/a/b", isSpace: true, parsed: nil, spaceOf: nil, rkeyOf: nil, label: ""),
        Row(uri: "AT://x/space/a/b", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: "b", label: ""),
        Row(uri: "at://x/Space/a/b", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: "b", label: ""),
        Row(uri: "at://x/space/", isSpace: true, parsed: nil, spaceOf: nil, rkeyOf: nil, label: ""),
        Row(uri: "at://x/space/t/k////", isSpace: true, parsed: parsed("x", "t", "k", "at://x/space/t/k"),
            spaceOf: "at://x/space/t/k", rkeyOf: nil, label: "t · k"),
        Row(uri: group + "/did:plc:you/c/", isSpace: true,
            parsed: parsed("did:plc:me", "to.atpota.tracker.group", "3kgrp", group, "did:plc:you", "c"),
            spaceOf: group, rkeyOf: nil, label: "group · 3kgrp"),
        Row(uri: "at://d/space/x.y/self/did/c/r", isSpace: true,
            parsed: parsed("d", "x.y", "self", "at://d/space/x.y/self", "did", "c", "r"),
            spaceOf: "at://d/space/x.y/self", rkeyOf: "r", label: "y"),
        Row(uri: "at://did:plc:me/space/nodots/k", isSpace: true,
            parsed: parsed("did:plc:me", "nodots", "k", "at://did:plc:me/space/nodots/k"),
            spaceOf: "at://did:plc:me/space/nodots/k", rkeyOf: nil, label: "nodots · k"),
        Row(uri: "at://did:plc:me/space/a./k", isSpace: true,
            parsed: parsed("did:plc:me", "a.", "k", "at://did:plc:me/space/a./k"),
            spaceOf: "at://did:plc:me/space/a./k", rkeyOf: nil, label: " · k"),
        Row(uri: "////", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: "", label: ""),
        // Node: a combining mark after a `/` is its own code unit to JS (and here)
        Row(uri: "at:/\u{301}/x/space/a/b", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: "b", label: ""),
        Row(uri: "at://x/\u{301}space/a/b", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: "b", label: ""),
        Row(uri: "at://x/space/a\u{301}/b/\u{301}", isSpace: true,
            parsed: parsed("x", "a\u{301}", "b", "at://x/space/a\u{301}/b", "\u{301}"),
            spaceOf: "at://x/space/a\u{301}/b", rkeyOf: nil, label: "a\u{301} · b"),
        Row(uri: "at://x/c/\u{301}", isSpace: false, parsed: nil, spaceOf: nil, rkeyOf: "\u{301}", label: ""),
    ]

    @Test func table() {
        for row in Self.rows {
            let name = String(reflecting: row.uri)
            #expect(SpaceURI.isSpace(row.uri) == row.isSpace, "isSpace \(name)")
            #expect(SpaceURI.parse(row.uri) == row.parsed, "parse \(name)")
            #expect(SpaceURI.spaceOf(row.uri) == row.spaceOf, "spaceOf \(name)")
            #expect(SpaceURI.rkeyOf(row.uri) == row.rkeyOf, "rkeyOf \(name)")
            #expect(SpaceURI.shortLabel(row.uri) == row.label, "shortLabel \(name)")
        }
    }

    /// The parsed strings keep their code units: no normalization.
    @Test func noNormalization() {
        let p = SpaceURI.parse("at://x/space/a\u{301}/b")
        #expect(p?.type.unicodeScalars.map(\.value) == [0x61, 0x301])
        #expect(SpaceURI.parse("at://x/space/\u{e1}/b")?.type.unicodeScalars.map(\.value) == [0xe1])
    }

    @Test func rkeyOfPublic() {
        #expect(SpaceURI.rkeyOf("at://did/c/r") == "r")
        #expect(SpaceURI.rkeyOf("at://did/c") == nil)
        #expect(SpaceURI.rkeyOf("a/b/c/d/e") == "e")
        #expect(SpaceURI.rkeyOf("x") == nil)
    }

    @Test func build() {
        #expect(SpaceURI.build(authority: "did:plc:me", type: "to.atpota.tracker.personal", skey: "self") == Self.personal)
        #expect(SpaceURI.build(authority: "", type: "x", skey: "y") == nil)
        #expect(SpaceURI.build(authority: "a", type: nil, skey: "y") == nil)
        #expect(SpaceURI.build(authority: "a", type: "x", skey: "") == nil)
        #expect(SpaceURI.marker == "space")
    }

    @Test func buildRecord() {
        #expect(SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "did:plc:me",
                                     collection: "to.atpota.tracker.entry", rkey: "3kabc")
            == Self.personal + "/did:plc:me/to.atpota.tracker.entry/3kabc")
        #expect(SpaceURI.buildRecord(spaceUri: nil, authorDid: "a", collection: "b", rkey: "c") == nil)
        #expect(SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "a", collection: "b", rkey: "") == nil)
        #expect(SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "", collection: "b", rkey: "c") == nil)
    }

    @Test func sameRepo() {
        #expect(SpaceURI.sameRepo("a", "a"))
        #expect(SpaceURI.sameRepo(nil, nil))
        #expect(!SpaceURI.sameRepo("a", nil))
        #expect(!SpaceURI.sameRepo(nil, "a"))
        #expect(SpaceURI.sameRepo("", nil))
        #expect(SpaceURI.sameRepo(nil, ""))
        #expect(SpaceURI.sameRepo("", ""))
        #expect(!SpaceURI.sameRepo(Self.personal, Self.group))
        #expect(SpaceURI.sameRepo(Self.group, Self.group))
        // JS === compares code units: canonically equivalent text is still different.
        #expect(!SpaceURI.sameRepo("\u{e9}", "e\u{301}"))
        #expect(!SpaceURI.sameRepo("\u{212a}", "K"))
    }

    /// The private parts (ddecb23): their URIs in the personal space.
    @Test func privateParts() {
        let entryPart = SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "did:plc:me",
                                             collection: "to.atpota.tracker.entryPart", rkey: "3kabc")
        #expect(entryPart == "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.entryPart/3kabc")
        #expect(SpaceURI.rkeyOf(entryPart) == "3kabc")
        let folderPart = SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "did:plc:me",
                                              collection: "to.atpota.tracker.folderPart", rkey: "3kfol")
        #expect(SpaceURI.parse(folderPart) == Self.parsed("did:plc:me", "to.atpota.tracker.personal", "self",
                                                          Self.personal, "did:plc:me", "to.atpota.tracker.folderPart",
                                                          "3kfol"))
        #expect(SpaceURI.spaceOf(folderPart) == Self.personal)
    }

    @Test func publicURIs() {
        // 03 §5.5.
        #expect(buildAtUri(did: "did:plc:x", collection: "to.atpota.tracker.number", rkey: "3k")
            == "at://did:plc:x/to.atpota.tracker.number/3k")
        // Node: /^at:\/\/[^/]+\/([^/]+)\/[^/]+$/ (folders.js collectionOf, its public branch).
        let rows: [(String?, String?)] = [
            ("at://did:plc:x/to.atpota.tracker.number/3k", "to.atpota.tracker.number"),
            ("at://did/c/", nil), ("at://did//r", nil), ("at:///c/r", nil), ("at://did/c/r/x", nil),
            ("http://did/c/r", nil), ("at://did/c", nil), ("", nil), (nil, nil),
            (Self.personal, nil), ("at://d/c/r\n", "c"),
        ]
        for (uri, want) in rows {
            #expect(collectionOfPublicUri(uri) == want, "\(uri.debugDescription)")
        }
    }
}
