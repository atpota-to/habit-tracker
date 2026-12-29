// Addressing for atproto Spaces (docs/ios/port/01-model.md §3.4, §4.10;
// `src/utils/spaceUri.js`): the URI functions only. The leak-rule helpers
// (`canReference`, `namesSpace`, `inferSpace`, `spaceOf(record)`) are
// `Store/Pure/LeakRule.swift` (C-28).
//
//   space:  at:space/{authority}/{spaceType}/{skey}
//   record: at:space/{authority}/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
//
// No other length is valid, and the authority and the author are DIDs, never
// handles. A space address has no `at://` form, so the prefix alone tells the
// two apart, and `isSpace` is the only place that asks. A test for `at://`
// says no to every space address: ask `isAtURI` for "either kind".
//
// (The alpha wrote `at://{authority}/space/{type}/{skey}/…`. Nothing here
// reads it: it is an ordinary `at://` string that names no space.)
//
// Everything works on the UTF-8 bytes, as the JS works on code units: JS
// `split('/')` keeps empty segments and cuts at every `/` (a Swift
// `Character` split would not cut a `/` followed by a combining mark), and JS
// `===` compares code units where Swift's `==` on `String` compares
// canonically equivalent text as equal.

import Foundation

/// `parseSpaceUri`'s result. `did`, `collection` and `rkey` are all nil for a
/// bare space URI and all there for a record's.
public struct ParsedSpaceURI: Sendable, Hashable {
    public let authority: String
    public let type: String
    public let skey: String
    /// `at:space/{authority}/{type}/{skey}`.
    public let spaceUri: String
    public let did: String?
    public let collection: String?
    public let rkey: String?

    public init(authority: String, type: String, skey: String, spaceUri: String, did: String?,
                collection: String?, rkey: String?) {
        self.authority = authority
        self.type = type
        self.skey = skey
        self.spaceUri = spaceUri
        self.did = did
        self.collection = collection
        self.rkey = rkey
    }
}

public enum SpaceURI {
    /// `SPACE_PREFIX`: what a space address begins with in place of `at://`.
    /// The app's own paths begin `/space/` instead (`Permalinks`).
    public static let prefix = "at:space/"

    /// `buildSpaceUri`: `at:space/{authority}/{type}/{skey}`; nil if any part
    /// is nil or empty.
    public static func build(authority: String?, type: String?, skey: String?) -> String? {
        guard let authority, let type, let skey, !authority.isEmpty, !type.isEmpty, !skey.isEmpty else { return nil }
        return "\(prefix)\(authority)/\(type)/\(skey)"
    }

    /// `buildSpaceRecordUri`: `{spaceUri}/{authorDid}/{collection}/{rkey}`; nil
    /// if any part is nil or empty.
    public static func buildRecord(spaceUri: String?, authorDid: String?, collection: String?,
                                   rkey: String?) -> String? {
        guard let spaceUri, let authorDid, let collection, let rkey,
              !spaceUri.isEmpty, !authorDid.isEmpty, !collection.isEmpty, !rkey.isEmpty else { return nil }
        return "\(spaceUri)/\(authorDid)/\(collection)/\(rkey)"
    }

    /// `isSpaceUri`: starts with `at:space/`, whatever follows. True for
    /// `at:space/did:plc:me` too, which `parse` rejects.
    public static func isSpace(_ uri: String?) -> Bool {
        afterPrefix(uri) != nil
    }

    /// `isAtUri`: an address of either kind, public (`at://`) or in a space.
    public static func isAtURI(_ uri: String?) -> Bool {
        guard let uri else { return false }
        return Substring(uri).utf8.starts(with: "at://".utf8) || isSpace(uri)
    }

    /// `parseSpaceUri`: a space's address (three parts after the prefix) or a
    /// record's in one (six), its DIDs DIDs and no part empty. nil for anything
    /// else, a public URI included.
    public static func parse(_ uri: String?) -> ParsedSpaceURI? {
        guard let rest = afterPrefix(uri) else { return nil }
        let parts = segments(rest)
        guard parts.count == 3 || parts.count == 6, isDID(parts[0]),
              let spaceUri = build(authority: parts[0], type: parts[1], skey: parts[2]) else { return nil }
        let record = parts.count == 6
        if record, !isDID(parts[3]) || parts[4].isEmpty || parts[5].isEmpty { return nil }
        return ParsedSpaceURI(authority: parts[0], type: parts[1], skey: parts[2], spaceUri: spaceUri,
                              did: record ? parts[3] : nil, collection: record ? parts[4] : nil,
                              rkey: record ? parts[5] : nil)
    }

    /// `spaceOfUri`: the bare space URI a space or space-record URI belongs to.
    public static func spaceOf(_ uri: String?) -> String? {
        parse(uri)?.spaceUri
    }

    /// `rkeyOfUri`: a space-form URI's rkey (nil for a bare space URI); any
    /// other string's last `/` segment when it has at least five (no `at://`
    /// check), which is `""` exactly where the JS returns `""`
    /// (`at://did/c/`); else nil.
    public static func rkeyOf(_ uri: String?) -> String? {
        if isSpace(uri) { return parse(uri)?.rkey }
        guard let uri else { return nil }
        let parts = segments(Substring(uri).utf8)
        return parts.count >= 5 ? parts[parts.count - 1] : nil
    }

    /// `shortSpaceLabel`: the type's last dotted part, then ` · {skey}` unless
    /// the skey is `self` (`personal`, `group · 3kgrp`); `""` when not parseable.
    public static func shortLabel(_ spaceUri: String?) -> String {
        guard let p = parse(spaceUri) else { return "" }
        let leaf = segments(Substring(p.type).utf8, separator: UInt8(ascii: ".")).last ?? ""
        return same(p.skey, "self") ? leaf : "\(leaf) · \(p.skey)"
    }

    /// `sameRepo(a, b)` over the two records' `space` values: equal, with `""`
    /// read as nil. The JS takes the records; pass their `space`.
    public static func sameRepo(_ a: String?, _ b: String?) -> Bool {
        let x = a?.isEmpty == false ? a : nil
        let y = b?.isEmpty == false ? b : nil
        switch (x, y) {
        case (nil, nil): return true
        case let (x?, y?): return same(x, y)
        default: return false
        }
    }

    // MARK: Bytes

    /// What follows `at:space/`, or nil when `uri` doesn't start with it.
    private static func afterPrefix(_ uri: String?) -> Substring.UTF8View? {
        guard let uri else { return nil }
        let bytes = Substring(uri).utf8
        guard bytes.starts(with: prefix.utf8) else { return nil }
        return bytes.dropFirst(prefix.utf8.count)
    }

    /// `/^did:[a-z]+:[A-Za-z0-9._:%-]+$/`, by hand: a regex's `$` may take a
    /// line break at the end, which JS's doesn't.
    private static func isDID(_ text: String) -> Bool {
        var rest = Substring(text).utf8
        guard rest.starts(with: "did:".utf8) else { return false }
        rest = rest.dropFirst(4)
        let method = rest.prefix { (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0) }
        rest = rest.dropFirst(method.count)
        guard !method.isEmpty, rest.first == UInt8(ascii: ":") else { return false }
        rest = rest.dropFirst()
        return !rest.isEmpty && rest.allSatisfy { byte in
            switch byte {
            case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
                 UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "."), UInt8(ascii: "_"),
                 UInt8(ascii: ":"), UInt8(ascii: "%"), UInt8(ascii: "-"): true
            default: false
            }
        }
    }

    /// JS `split(separator)` on one ASCII byte: empty segments kept, so `n`
    /// separators always give `n + 1` segments. Cutting valid UTF-8 at an ASCII
    /// byte leaves valid UTF-8, so each segment decodes losslessly.
    private static func segments(_ bytes: Substring.UTF8View, separator: UInt8 = UInt8(ascii: "/")) -> [String] {
        bytes.split(separator: separator, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }

    /// JS `===` on strings: the same code units (here, the same UTF-8 bytes).
    private static func same(_ a: String, _ b: String) -> Bool {
        a.utf8.elementsEqual(b.utf8)
    }
}
