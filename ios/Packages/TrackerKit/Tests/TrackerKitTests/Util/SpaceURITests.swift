import Foundation
import Testing
import TrackerKit

/// 01 §6.7's URI rows, then every row of `js-ids-space.json`. The section's
/// `canReference`, `namesSpace` and `inferSpace` rows are `LeakRuleTests`
/// (00 C-28) and its `opKey` rows the outbox's, both in the store.
@Suite struct SpaceURITests {
    private static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"
    private static let group = "at://did:plc:me/space/to.atpota.tracker.group/3kgrp"

    private struct Row {
        var uri: String?
        var isSpace: Bool
        var parse: ParsedSpaceURI?
        var spaceOf: String?
        var rkeyOf: String?
        var shortLabel: String
    }

    private static let table: [Row] = [
        Row(uri: personal, isSpace: true,
            parse: ParsedSpaceURI(authority: "did:plc:me", type: "to.atpota.tracker.personal", skey: "self", spaceUri: personal),
            spaceOf: personal, rkeyOf: nil, shortLabel: "personal"),
        Row(uri: "at://did:plc:me/space/to.atpota.tracker.group/3kgrp/did:plc:you/to.atpota.tracker.number/3krec", isSpace: true,
            parse: ParsedSpaceURI(authority: "did:plc:me", type: "to.atpota.tracker.group", skey: "3kgrp", spaceUri: group,
                                  did: "did:plc:you", collection: "to.atpota.tracker.number", rkey: "3krec"),
            spaceOf: group, rkeyOf: "3krec", shortLabel: "group \u{B7} 3kgrp"),
        Row(uri: "at://did:plc:me/to.atpota.tracker.number/3krec", isSpace: false, parse: nil, spaceOf: nil, rkeyOf: "3krec", shortLabel: ""),
        // The marker alone makes it a permissioned URI; there is no space in it to parse.
        Row(uri: "at://did:plc:me/space", isSpace: true, parse: nil, spaceOf: nil, rkeyOf: nil, shortLabel: ""),
        Row(uri: "at://did:plc:me/space/to.atpota.tracker.group", isSpace: true, parse: nil, spaceOf: nil, rkeyOf: nil, shortLabel: ""),
        Row(uri: "at://did:plc:me/space/to.atpota.tracker.group/3kgrp/did:plc:you", isSpace: true,
            parse: ParsedSpaceURI(authority: "did:plc:me", type: "to.atpota.tracker.group", skey: "3kgrp", spaceUri: group, did: "did:plc:you"),
            spaceOf: group, rkeyOf: nil, shortLabel: "group \u{B7} 3kgrp"),
        Row(uri: "at:/did:plc:me/space/x/y", isSpace: false, parse: nil, spaceOf: nil, rkeyOf: "y", shortLabel: ""),
        Row(uri: "did:plc:me", isSpace: false, parse: nil, spaceOf: nil, rkeyOf: nil, shortLabel: ""),
        Row(uri: "at://", isSpace: false, parse: nil, spaceOf: nil, rkeyOf: nil, shortLabel: ""),
        Row(uri: "", isSpace: false, parse: nil, spaceOf: nil, rkeyOf: nil, shortLabel: ""),
        Row(uri: nil, isSpace: false, parse: nil, spaceOf: nil, rkeyOf: nil, shortLabel: ""),
        // Segments past the rkey are ignored.
        Row(uri: "at://did:plc:me/space/a/b/c/d/e/f/g", isSpace: true,
            parse: ParsedSpaceURI(authority: "did:plc:me", type: "a", skey: "b", spaceUri: "at://did:plc:me/space/a/b",
                                  did: "c", collection: "d", rkey: "e"),
            spaceOf: "at://did:plc:me/space/a/b", rkeyOf: "e", shortLabel: "a \u{B7} b"),
        // An empty string, not nil.
        Row(uri: "at://did/c/", isSpace: false, parse: nil, spaceOf: nil, rkeyOf: "", shortLabel: ""),
        // An empty type: JS `split` keeps the empty segment.
        Row(uri: "at://did:plc:me/space//x", isSpace: true, parse: nil, spaceOf: nil, rkeyOf: nil, shortLabel: ""),
    ]

    @Test func tableRows() {
        for row in Self.table {
            let name = row.uri.map { "\"\($0)\"" } ?? "nil"
            #expect(SpaceURI.isSpace(row.uri) == row.isSpace, "isSpace(\(name))")
            #expect(SpaceURI.parse(row.uri) == row.parse, "parse(\(name))")
            #expect(SpaceURI.spaceOf(row.uri) == row.spaceOf, "spaceOf(\(name))")
            #expect(SpaceURI.rkeyOf(row.uri) == row.rkeyOf, "rkeyOf(\(name))")
            #expect(SpaceURI.shortLabel(row.uri) == row.shortLabel, "shortLabel(\(name))")
        }
        #expect(SpaceURI.marker == "space")
    }

    @Test func rkeyOfAPublicForm() {
        #expect(SpaceURI.rkeyOf("at://did/c/r") == "r")
        #expect(SpaceURI.rkeyOf("at://did/c") == nil)
        #expect(SpaceURI.rkeyOf("a/b/c/d/e") == "e")               // no look at the scheme
        #expect(SpaceURI.rkeyOf("x") == nil)
    }

    @Test func buildVectors() {
        #expect(SpaceURI.build(authority: "did:plc:me", type: "to.atpota.tracker.personal", skey: "self") == Self.personal)
        #expect(SpaceURI.build(authority: "", type: "x", skey: "y") == nil)
        #expect(SpaceURI.build(authority: "x", type: nil, skey: "y") == nil)
        #expect(SpaceURI.build(authority: "x", type: "y", skey: "") == nil)

        #expect(SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "did:plc:me", collection: "to.atpota.tracker.entry", rkey: "3kabc")
            == "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.entry/3kabc")
        #expect(SpaceURI.buildRecord(spaceUri: nil, authorDid: "a", collection: "b", rkey: "c") == nil)
        #expect(SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: "a", collection: "b", rkey: "") == nil)
    }

    /// What is built parses back to its parts.
    @Test func buildThenParse() throws {
        let space = try #require(SpaceURI.build(authority: "did:plc:me", type: "to.atpota.tracker.group", skey: "3kgrp"))
        let record = try #require(SpaceURI.buildRecord(spaceUri: space, authorDid: "did:plc:you", collection: "to.atpota.tracker.entry", rkey: "3kabc"))
        let parsed = try #require(SpaceURI.parse(record))
        #expect(parsed == ParsedSpaceURI(authority: "did:plc:me", type: "to.atpota.tracker.group", skey: "3kgrp", spaceUri: space,
                                         did: "did:plc:you", collection: "to.atpota.tracker.entry", rkey: "3kabc"))
        #expect(SpaceURI.spaceOf(record) == space)
        #expect(SpaceURI.spaceOf(space) == space)
        #expect(SpaceURI.rkeyOf(record) == "3kabc")
        #expect(SpaceURI.rkeyOf(space) == nil)                     // a space URI ends in its skey, which is no rkey
    }

    @Test func sameRepoVectors() {
        #expect(SpaceURI.sameRepo("a", "a"))
        #expect(SpaceURI.sameRepo(nil, nil))
        #expect(!SpaceURI.sameRepo("a", nil))
        #expect(!SpaceURI.sameRepo(nil, "a"))
        #expect(SpaceURI.sameRepo("", nil))                        // "" counts as no space
        #expect(SpaceURI.sameRepo("", ""))
        #expect(!SpaceURI.sameRepo("a", "b"))
        #expect(!SpaceURI.sameRepo(Self.personal, Self.group))
        #expect(SpaceURI.sameRepo(Self.group, Self.group))
    }

    /// `sameRepo` compares two `space` values. NewChallenge.jsx hands the
    /// JS two URIs, where it is true whatever they are (a string has no
    /// `space`); a port that copied the call would get false for a tracker
    /// and a challenge that do share a repo, and never bind the tracker.
    /// With each record's space the answer is the web's (13 §8.5 step 3).
    @Test func sameRepoTakesSpacesNotURIs() {
        let tracker = "at://did:plc:me/to.atpota.tracker.number/3kaaa"
        let challenge = "at://did:plc:me/to.atpota.tracker.challenge/3kbbb"
        let groupTracker = "\(Self.group)/did:plc:me/to.atpota.tracker.number/3kaaa"
        let groupChallenge = "\(Self.group)/did:plc:me/to.atpota.tracker.challenge/3kbbb"

        // The URIs themselves: two strings that differ.
        #expect(!SpaceURI.sameRepo(tracker, challenge))
        #expect(!SpaceURI.sameRepo(groupTracker, groupChallenge))

        // Each record's space: both public, or both in the group.
        #expect(SpaceURI.sameRepo(SpaceURI.spaceOf(tracker), SpaceURI.spaceOf(challenge)))
        #expect(SpaceURI.sameRepo(SpaceURI.spaceOf(groupTracker), SpaceURI.spaceOf(groupChallenge)))
        #expect(SpaceURI.spaceOf(groupChallenge) == Self.group)
        // And a public tracker is not in a group's repo.
        #expect(!SpaceURI.sameRepo(SpaceURI.spaceOf(tracker), SpaceURI.spaceOf(groupChallenge)))
        #expect(!SpaceURI.sameRepo(SpaceURI.spaceOf(groupTracker), SpaceURI.spaceOf(challenge)))
    }

    /// JS cuts and compares code units. A character-wise `split` would not
    /// cut at a slash that an accent follows, and `==` would call two
    /// spellings of one letter the same space.
    @Test func codeUnitsNotCharacters() {
        let accentAfterSlash = "at://did:plc:me/space/\u{301}to.atpota.tracker.group/3kgrp"
        #expect(SpaceURI.isSpace(accentAfterSlash))
        #expect(SpaceURI.parse(accentAfterSlash)?.type.utf8.elementsEqual("\u{301}to.atpota.tracker.group".utf8) == true)
        #expect(SpaceURI.isSpace("at://\u{301}did:plc:me/space/t/k"))
        #expect(!SpaceURI.isSpace("at://did:plc:me/space\u{301}/t/k"))
        #expect(SpaceURI.rkeyOf("at://did:plc:me/to.atpota.tracker.number/\u{301}")?.utf8.elementsEqual("\u{301}".utf8) == true)
        #expect("\u{E9}" == "e\u{301}")
        #expect(!SpaceURI.sameRepo("\u{E9}", "e\u{301}"))
        #expect("\u{212A}" == "K")                                  // the Kelvin sign is K to Swift
        #expect(!SpaceURI.sameRepo("\u{212A}", "K"))
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var uris: [URIRow]
        var build: [Build]
        var buildRecord: [Build]
        var sameRepo: [Same]
        var absent: [Same]
        var uriPairs: [URIPair]

        struct URIRow: Decodable {
            var uri: String?
            var isSpace: Bool
            var parse: Parsed?
            var spaceOf: String?
            var rkeyOf: String?
            var shortLabel: String
        }
        struct Parsed: Decodable {
            var authority: String
            var type: String
            var skey: String
            var spaceUri: String
            var did: String?
            var collection: String?
            var rkey: String?
        }
        struct Build: Decodable { var a: [String?]; var uri: String? }
        struct Same: Decodable { var a: String?; var b: String?; var same: Bool }
        struct URIPair: Decodable { var a: String; var b: String; var uris: Bool; var records: Bool }
    }

    /// The parts as text that shows a difference in code units, which
    /// `ParsedSpaceURI ==` would not.
    private static func parts(_ p: ParsedSpaceURI?) -> [[UInt8]?]? {
        guard let p else { return nil }
        return [p.authority, p.type, p.skey, p.spaceUri, p.did, p.collection, p.rkey].map { $0.map { Array($0.utf8) } }
    }

    private static func parts(_ p: Fixture.Parsed?) -> [[UInt8]?]? {
        guard let p else { return nil }
        return [p.authority, p.type, p.skey, p.spaceUri, p.did, p.collection, p.rkey].map { $0.map { Array($0.utf8) } }
    }

    @Test func everyFunctionMatchesSpaceUriJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("space")
        var rows = Mismatches()
        var parsed = 0
        for row in fixture.uris {
            let name = row.uri.map { $0.debugDescription } ?? "null"
            if row.parse != nil { parsed += 1 }
            rows.check(SpaceURI.isSpace(row.uri), row.isSpace, "isSpaceUri(\(name))")
            let got = SpaceURI.parse(row.uri)
            rows.check(Self.parts(got) == Self.parts(row.parse) ? "same" : "\(String(describing: got))", "same", "parseSpaceUri(\(name))")
            rows.checkText(SpaceURI.spaceOf(row.uri), row.spaceOf, "spaceOfUri(\(name))")
            rows.checkText(SpaceURI.rkeyOf(row.uri), row.rkeyOf, "rkeyOfUri(\(name))")
            rows.checkText(SpaceURI.shortLabel(row.uri), row.shortLabel, "shortSpaceLabel(\(name))")
        }
        rows.report("SpaceURI over \(fixture.uris.count) URIs")
        #expect(parsed > 100)
        #expect(fixture.uris.count - parsed > 100)
    }

    @Test func buildMatchesSpaceUriJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("space")
        var rows = Mismatches()
        for row in fixture.build {
            try #require(row.a.count == 3)
            rows.checkText(SpaceURI.build(authority: row.a[0], type: row.a[1], skey: row.a[2]), row.uri, "buildSpaceUri(\(row.a))")
        }
        for row in fixture.buildRecord {
            try #require(row.a.count == 4)
            rows.checkText(SpaceURI.buildRecord(spaceUri: row.a[0], authorDid: row.a[1], collection: row.a[2], rkey: row.a[3]), row.uri,
                           "buildSpaceRecordUri(\(row.a))")
        }
        rows.report("SpaceURI.build and buildRecord")
    }

    @Test func sameRepoMatchesSpaceUriJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("space")
        var rows = Mismatches()
        for row in fixture.sameRepo + fixture.absent {
            rows.check(SpaceURI.sameRepo(row.a, row.b), row.same,
                       "sameRepo(\(row.a?.debugDescription ?? "null"), \(row.b?.debugDescription ?? "null"))")
        }
        rows.report("SpaceURI.sameRepo")
    }

    /// The one JS call that hands `sameRepo` two URIs (NewChallenge.jsx,
    /// `uris`) against the two records' answer (`records`), which is what
    /// the port of that call gives.
    @Test func sameRepoOfTwoRecordsMatchesSpaceUriJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("space")
        var rows = Mismatches()
        var shared = 0
        for row in fixture.uriPairs {
            rows.check(SpaceURI.sameRepo(SpaceURI.spaceOf(row.a), SpaceURI.spaceOf(row.b)), row.records, "the records of \(row.a) and \(row.b)")
            // The JS call as written is true for every pair, so it never
            // differs from the records' answer where they share a repo.
            rows.check(row.uris, true, "sameRepo(\(row.a.debugDescription), \(row.b.debugDescription)) in JS")
            // The same call in Swift would compare the two URIs.
            rows.check(SpaceURI.sameRepo(row.a, row.b), false, "the URIs \(row.a) and \(row.b)")
            if row.records { shared += 1 }
        }
        rows.report("SpaceURI.sameRepo over two records' spaces")
        #expect(shared >= 4)                                       // public with public, and each space with itself
        #expect(shared < fixture.uriPairs.count)
    }
}
