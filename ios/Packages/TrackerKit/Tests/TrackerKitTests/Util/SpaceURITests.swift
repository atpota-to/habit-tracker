// Space URIs (docs/ios/port/01-model.md §3.4, §4.10, vectors §6.7;
// `src/utils/spaceUri.js`). The leak-rule rows of §6.7 (`canReference`,
// `namesSpace`, `inferSpace`) belong to K3.3's `LeakRuleTests`; `opKey` to
// 02's outbox. Every row was computed by Node 22 from the web's own module.
// The public forms (Util/AtURI.swift: `buildAtUri`, 03 §5.5's vector, and folders.js's
// `collectionOf` regex) are at the end.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SpaceURITests {
    static let personal = "at:space/did:plc:me/app.ethogram.personal/self"
    static let group = "at:space/did:plc:me/app.ethogram.group/3kgrp"

    struct Row {
        let uri: String?
        let isSpace: Bool
        let isAtURI: Bool
        let parsed: ParsedSpaceURI?
        let rkeyOf: String?
        let label: String
    }

    static func parsed(_ authority: String, _ type: String, _ skey: String, _ spaceUri: String, _ did: String? = nil,
                       _ collection: String? = nil, _ rkey: String? = nil) -> ParsedSpaceURI {
        ParsedSpaceURI(authority: authority, type: type, skey: skey, spaceUri: spaceUri, did: did,
                       collection: collection, rkey: rkey)
    }

    /// An address that names a space, or a record in one.
    static func space(_ uri: String, _ parsed: ParsedSpaceURI, _ label: String) -> Row {
        Row(uri: uri, isSpace: true, isAtURI: true, parsed: parsed, rkeyOf: parsed.rkey, label: label)
    }

    /// One that begins as a space's does and names nothing.
    static func broken(_ uri: String) -> Row {
        Row(uri: uri, isSpace: true, isAtURI: true, parsed: nil, rkeyOf: nil, label: "")
    }

    /// Anything else.
    static func other(_ uri: String?, at isAtURI: Bool, rkey: String? = nil) -> Row {
        Row(uri: uri, isSpace: false, isAtURI: isAtURI, parsed: nil, rkeyOf: rkey, label: "")
    }

    static let rows: [Row] = [
        space(personal, parsed("did:plc:me", "app.ethogram.personal", "self", personal), "personal"),
        space(group + "/did:plc:you/app.ethogram.number/3krec",
              parsed("did:plc:me", "app.ethogram.group", "3kgrp", group, "did:plc:you", "app.ethogram.number", "3krec"),
              "group · 3kgrp"),
        // Three parts or six, and nothing between or beyond.
        broken("at:space/"),
        broken("at:space/did:plc:me"),
        broken("at:space/did:plc:me/app.ethogram.group"),
        broken(group + "/"),
        broken(group + "/did:plc:you"),
        broken(group + "/did:plc:you/c"),
        broken(group + "/did:plc:you/c/r/"),
        broken(group + "/did:plc:you/c/r/x"),
        // No part empty.
        broken(group + "/did:plc:you/c/"),
        broken(group + "/did:plc:you//r"),
        broken(group + "//c/r"),
        broken("at:space/did:plc:me//x"),
        broken("at:space/did:plc:me/x/"),
        broken("at:space//t/k"),
        // The authority and the author are DIDs, never handles.
        broken("at:space/alex.test/app.ethogram.group/3k"),
        broken(group + "/mira.test/c/r"),
        broken("at:space/did:PLC:me/t/k"),
        broken("at:space/did:pl1:x/t/k"),
        broken("at:space/did:plc:/t/k"),
        broken("at:space/did:plc/t/k"),
        broken("at:space/did::x/t/k"),
        broken("at:space/did:/t/k"),
        broken("at:space/did:plc:me#a/t/k"),
        broken("at:space/did:plc:m\u{e9}/t/k"),
        broken("at:space/did:plc:me\n/t/k"),
        broken(group + "/did:plc:you\n/c/r"),
        space("at:space/did:web:x.test%3A3000/t/k",
              parsed("did:web:x.test%3A3000", "t", "k", "at:space/did:web:x.test%3A3000/t/k"), "t · k"),
        space("at:space/did:web:x_y-z.test:u/t/k",
              parsed("did:web:x_y-z.test:u", "t", "k", "at:space/did:web:x_y-z.test:u/t/k"), "t · k"),
        // The label: the type's last dotted part.
        space("at:space/did:plc:me/x.y/self/did:plc:you/c/r",
              parsed("did:plc:me", "x.y", "self", "at:space/did:plc:me/x.y/self", "did:plc:you", "c", "r"), "y"),
        space("at:space/did:plc:me/nodots/k",
              parsed("did:plc:me", "nodots", "k", "at:space/did:plc:me/nodots/k"), "nodots · k"),
        space("at:space/did:plc:me/a./k", parsed("did:plc:me", "a.", "k", "at:space/did:plc:me/a./k"), " · k"),
        // The prefix, letter for letter.
        other("AT:space/did:plc:me/a/b", at: false),
        other("at:Space/did:plc:me/a/b", at: false),
        other("at:spaces/did:plc:me/a/b", at: false),
        other(" at:space/did:plc:me/a/b", at: false),
        other("at:space", at: false),
        other("at:/space/did:plc:me/x/y", at: false, rkey: "y"),
        other("at://space/did:plc:me/x/y", at: true, rkey: "y"),
        // The alpha's form names no space: it is an ordinary at:// string.
        other("at://did:plc:me/space/app.ethogram.group/3kgrp", at: true, rkey: "3kgrp"),
        other("at://did:plc:me/space/app.ethogram.group/3kgrp/did:plc:you/app.ethogram.number/3krec", at: true,
              rkey: "3krec"),
        other("at://did:plc:me/space", at: true),
        // Public, and not an address at all.
        other("at://did:plc:me/app.ethogram.number/3krec", at: true, rkey: "3krec"),
        other("at://did/c/", at: true, rkey: ""),
        other("at://", at: true),
        other("at:/", at: false),
        other("at:/did:plc:me/space/x/y", at: false, rkey: "y"),
        other("did:plc:me", at: false),
        other("https://x.test/a/b", at: false, rkey: "b"),
        other("////", at: false, rkey: ""),
        other("", at: false),
        other(nil, at: false),
        // A combining mark after a `/` is its own code unit to JS (and here).
        broken("at:space/\u{301}did:plc:me/a/b"),
        other("at:space\u{301}/did:plc:me/a/b", at: false),
        space("at:space/did:plc:me/a\u{301}/b",
              parsed("did:plc:me", "a\u{301}", "b", "at:space/did:plc:me/a\u{301}/b"), "a\u{301} · b"),
        space("at:space/did:plc:me/\u{301}a/b",
              parsed("did:plc:me", "\u{301}a", "b", "at:space/did:plc:me/\u{301}a/b"), "\u{301}a · b"),
        other("at://x/c/\u{301}", at: true, rkey: "\u{301}"),
    ]

    @Test func table() {
        for row in Self.rows {
            let name = String(reflecting: row.uri)
            #expect(SpaceURI.isSpace(row.uri) == row.isSpace, "isSpace \(name)")
            #expect(SpaceURI.isAtURI(row.uri) == row.isAtURI, "isAtURI \(name)")
            #expect(SpaceURI.parse(row.uri) == row.parsed, "parse \(name)")
            #expect(SpaceURI.spaceOf(row.uri) == row.parsed?.spaceUri, "spaceOf \(name)")
            #expect(SpaceURI.rkeyOf(row.uri) == row.rkeyOf, "rkeyOf \(name)")
            #expect(SpaceURI.shortLabel(row.uri) == row.label, "shortLabel \(name)")
        }
    }

    /// The parsed strings keep their code units: no normalization.
    @Test func noNormalization() {
        let p = SpaceURI.parse("at:space/did:plc:me/a\u{301}/b")
        #expect(p?.type.unicodeScalars.map(\.value) == [0x61, 0x301])
        #expect(SpaceURI.parse("at:space/did:plc:me/\u{e1}/b")?.type.unicodeScalars.map(\.value) == [0xe1])
    }

    @Test func rkeyOfPublic() {
        #expect(SpaceURI.rkeyOf("at://did/c/r") == "r")
        #expect(SpaceURI.rkeyOf("at://did/c") == nil)
        #expect(SpaceURI.rkeyOf("a/b/c/d/e") == "e")
        #expect(SpaceURI.rkeyOf("x") == nil)
    }

    @Test func build() {
        #expect(SpaceURI.build(authority: "did:plc:me", type: "app.ethogram.personal", skey: "self") == Self.personal)
        #expect(SpaceURI.build(authority: "", type: "x", skey: "y") == nil)
        #expect(SpaceURI.build(authority: "a", type: nil, skey: "y") == nil)
        #expect(SpaceURI.build(authority: "a", type: "x", skey: "") == nil)
        // It joins what it is given: only `parse` says whether that is an address.
        #expect(SpaceURI.build(authority: "alex.test", type: "x", skey: "y") == "at:space/alex.test/x/y")
    }

    @Test func buildRecord() {
        #expect(SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "did:plc:me",
                                     collection: "app.ethogram.entry", rkey: "3kabc")
            == Self.personal + "/did:plc:me/app.ethogram.entry/3kabc")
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
                                             collection: "app.ethogram.entryPart", rkey: "3kabc")
        #expect(entryPart == "at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.entryPart/3kabc")
        #expect(SpaceURI.rkeyOf(entryPart) == "3kabc")
        let folderPart = SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "did:plc:me",
                                              collection: "app.ethogram.folderPart", rkey: "3kfol")
        #expect(SpaceURI.parse(folderPart) == Self.parsed("did:plc:me", "app.ethogram.personal", "self",
                                                          Self.personal, "did:plc:me", "app.ethogram.folderPart",
                                                          "3kfol"))
        #expect(SpaceURI.spaceOf(folderPart) == Self.personal)
    }

    @Test func publicURIs() {
        // 03 §5.5.
        #expect(buildAtUri(did: "did:plc:x", collection: "app.ethogram.number", rkey: "3k")
            == "at://did:plc:x/app.ethogram.number/3k")
        // Node: /^at:\/\/[^/]+\/([^/]+)\/[^/]+$/ (folders.js collectionOf, its public branch).
        let rows: [(String?, String?)] = [
            ("at://did:plc:x/app.ethogram.number/3k", "app.ethogram.number"),
            ("at://did/c/", nil), ("at://did//r", nil), ("at:///c/r", nil), ("at://did/c/r/x", nil),
            ("http://did/c/r", nil), ("at://did/c", nil), ("", nil), (nil, nil),
            (Self.personal, nil), ("at://d/c/r\n", "c"),
        ]
        for (uri, want) in rows {
            #expect(collectionOfPublicUri(uri) == want, "\(uri.debugDescription)")
        }
    }
}
