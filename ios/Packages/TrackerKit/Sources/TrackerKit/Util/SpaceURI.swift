// utils/spaceUri.js (01 §3.4, §4.10): the addresses of atproto Spaces
// (permissioned data, proposal 0016).
//
//   public record:  at://{did}/{collection}/{rkey}
//   space:          at://{authority}/space/{spaceType}/{skey}
//   space record:   at://{authority}/space/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
//
// A permissioned URI is told from a public one by the word `space` where a
// public URI has a collection. `isSpace` is the only place that rule lives:
// parse with these functions, never by splitting a URI by hand.
//
// The JS works on UTF-16 code units, and Swift's `String` on characters: an
// accent typed after a `/` joins it, so `split(separator: "/")` would not cut
// there and `hasPrefix` would not see the slash. Everything here cuts and
// compares bytes, which gives the JS's answer for any string.
//
// The leak rule's helpers (`canReference`, `namesSpace`, `inferSpace`,
// `spaceOf(record)`) are `Store/Pure/LeakRule.swift` (00 C-28).

/// spaceUri.js#parseSpaceUri's answer: the parts of a permissioned URI.
public struct ParsedSpaceURI: Sendable, Hashable {
    /// The account that owns the space.
    public let authority: String
    /// The space type's NSID (`to.atpota.tracker.personal`, `…group`, or
    /// another app's).
    public let type: String
    /// The space's key within its type: `self`, or a TID.
    public let skey: String
    /// The bare space URI, `at://{authority}/space/{type}/{skey}`.
    public let spaceUri: String
    /// The record's author, collection and key. Each is nil for a bare space
    /// URI, or where the URI stops short of it.
    public let did: String?
    public let collection: String?
    public let rkey: String?

    public init(authority: String, type: String, skey: String, spaceUri: String,
                did: String? = nil, collection: String? = nil, rkey: String? = nil) {
        self.authority = authority
        self.type = type
        self.skey = skey
        self.spaceUri = spaceUri
        self.did = did
        self.collection = collection
        self.rkey = rkey
    }
}

/// spaceUri.js. Where the JS takes any value, these take `String?`: nil
/// stands for `null`, `undefined` and everything that is not a string, and
/// "falsy" means nil or `""`.
public enum SpaceURI {
    /// The path segment that marks a permissioned URI.
    public static let marker = "space"

    private static let scheme = Array("at://".utf8)
    private static let slash = UInt8(ascii: "/")
    private static let dot = UInt8(ascii: ".")

    /// buildSpaceUri: `at://{authority}/space/{type}/{skey}`, or nil when a
    /// part is nil or empty.
    public static func build(authority: String?, type: String?, skey: String?) -> String? {
        guard let authority = truthy(authority), let type = truthy(type), let skey = truthy(skey) else { return nil }
        return "at://\(authority)/\(marker)/\(type)/\(skey)"
    }

    /// buildSpaceRecordUri: `{spaceUri}/{authorDid}/{collection}/{rkey}`, or
    /// nil when a part is nil or empty.
    public static func buildRecord(spaceUri: String?, authorDid: String?, collection: String?, rkey: String?) -> String? {
        guard let spaceUri = truthy(spaceUri), let authorDid = truthy(authorDid),
              let collection = truthy(collection), let rkey = truthy(rkey)
        else { return nil }
        return "\(spaceUri)/\(authorDid)/\(collection)/\(rkey)"
    }

    /// isSpaceUri: true for a permissioned URI, a space's or a record's, and
    /// false for a public `at://` URI and for anything else.
    ///
    /// Only the scheme and the second segment are looked at, so
    /// `at://did:plc:me/space` is one, though `parse` finds no space in it.
    public static func isSpace(_ uri: String?) -> Bool {
        guard let uri, uri.utf8.starts(with: scheme) else { return false }
        let parts = uri.utf8.dropFirst(scheme.count).split(separator: slash, maxSplits: 2, omittingEmptySubsequences: false)
        return parts.count > 1 && parts[1].elementsEqual(marker.utf8)
    }

    /// parseSpaceUri: the parts of either permissioned form, or nil for
    /// anything else (a well-formed public URI included), or when the
    /// authority, the type or the skey is empty. Segments past the rkey are
    /// ignored.
    public static func parse(_ uri: String?) -> ParsedSpaceURI? {
        guard let uri, isSpace(uri) else { return nil }
        // [authority, "space", type, skey, did, collection, rkey]
        let parts = segments(uri.utf8.dropFirst(scheme.count), cutAt: slash)
        func part(_ index: Int) -> String? {
            index < parts.count ? truthy(parts[index]) : nil
        }
        guard let authority = part(0), let type = part(2), let skey = part(3),
              let spaceUri = build(authority: authority, type: type, skey: skey)
        else { return nil }
        return ParsedSpaceURI(authority: authority, type: type, skey: skey, spaceUri: spaceUri,
                              did: part(4), collection: part(5), rkey: part(6))
    }

    /// spaceOfUri: the bare space URI a record's (or a space's own) URI
    /// belongs to, or nil for a public URI.
    public static func spaceOf(_ uri: String?) -> String? {
        parse(uri)?.spaceUri
    }

    /// rkeyOfUri: the record key of either form.
    ///
    /// A permissioned URI gives its parsed rkey, so a bare space URI, which
    /// ends in its skey, gives nil. Anything else is cut at every `/`, with
    /// no look at the scheme, and gives its last piece when there are five
    /// or more. That piece can be empty: `at://did/c/` gives `""`, not nil,
    /// as in the JS.
    public static func rkeyOf(_ uri: String?) -> String? {
        guard let uri else { return nil }
        if isSpace(uri) { return parse(uri)?.rkey }
        let parts = segments(uri.utf8[...], cutAt: slash)
        return parts.count >= 5 ? parts[parts.count - 1] : nil
    }

    /// shortSpaceLabel: a short, stable name for a space, for a spec line:
    /// the last part of its type's NSID, then ` · ` and its skey unless that
    /// is `self` (`personal`, `group · 3kgrp`). `""` for anything `parse`
    /// refuses.
    public static func shortLabel(_ spaceUri: String?) -> String {
        guard let parsed = parse(spaceUri) else { return "" }
        let leaf = segments(parsed.type.utf8[...], cutAt: dot).last ?? ""
        return JSText.utf8Equal(parsed.skey, "self") ? leaf : "\(leaf) \u{B7} \(parsed.skey)"
    }

    /// sameRepo: whether two records live in the same repo, given each
    /// record's `space` (nil or `""` for the public repo).
    ///
    /// The rule behind every cross-reference. A record that stores another
    /// record's URI may only point inside its own repo: a public record
    /// naming a permissioned one would publish the space's URI and the fact
    /// that the record exists.
    ///
    /// Pass the records' `space` values (`RepoRecord.spaceURI`), not their
    /// URIs: two records of one repo have two URIs, so with URIs this is
    /// false for every pair. The JS takes the records and reads `space` off
    /// them. Its one call that hands it URIs, NewChallenge.jsx
    /// (`sameRepo(tracker.uri, challenge.uri)`), finds no `space` on a
    /// string and is true whatever they are; the port of that call passes
    /// the two records' spaces (13 §8.5 step 3).
    public static func sameRepo(_ a: String?, _ b: String?) -> Bool {
        switch (truthy(a), truthy(b)) {
        case (nil, nil): true
        case let (a?, b?): JSText.utf8Equal(a, b)
        default: false
        }
    }

    /// JS `value || null` for a string: nil for nil and for `""`.
    private static func truthy(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    /// JS `text.split(separator)`: every piece, the empty ones kept. The cut
    /// is at an ASCII byte, which never falls inside a character's UTF-8.
    private static func segments(_ text: Substring.UTF8View, cutAt separator: UInt8) -> [String] {
        text.split(separator: separator, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }
}
