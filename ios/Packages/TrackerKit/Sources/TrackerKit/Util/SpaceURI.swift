// Addressing for atproto Spaces (docs/ios/port/01-model.md §3.4, §4.10;
// `src/utils/spaceUri.js`): the URI functions only. The leak-rule helpers
// (`canReference`, `namesSpace`, `inferSpace`, `spaceOf(record)`) are
// `Store/Pure/LeakRule.swift` (C-28).
//
//   space:  at://{authority}/space/{spaceType}/{skey}
//   record: at://{authority}/space/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
//
// Everything works on the UTF-8 bytes, as the JS works on code units: JS
// `split('/')` keeps empty segments and cuts at every `/` (a Swift
// `Character` split would not cut a `/` followed by a combining mark), and JS
// `===` compares code units where Swift's `==` on `String` compares
// canonically equivalent text as equal.

import Foundation

/// `parseSpaceUri`'s result. `did`, `collection` and `rkey` are nil for a bare
/// space URI (and each is nil when its segment is empty).
public struct ParsedSpaceURI: Sendable, Hashable {
    public let authority: String
    public let type: String
    public let skey: String
    /// `at://{authority}/space/{type}/{skey}`.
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
    /// The literal segment where a public URI carries a collection NSID.
    public static let marker = "space"

    /// `buildSpaceUri`: `at://{authority}/space/{type}/{skey}`; nil if any part
    /// is nil or empty.
    public static func build(authority: String?, type: String?, skey: String?) -> String? {
        guard let authority, let type, let skey, !authority.isEmpty, !type.isEmpty, !skey.isEmpty else { return nil }
        return "at://\(authority)/\(marker)/\(type)/\(skey)"
    }

    /// `buildSpaceRecordUri`: `{spaceUri}/{authorDid}/{collection}/{rkey}`; nil
    /// if any part is nil or empty.
    public static func buildRecord(spaceUri: String?, authorDid: String?, collection: String?,
                                   rkey: String?) -> String? {
        guard let spaceUri, let authorDid, let collection, let rkey,
              !spaceUri.isEmpty, !authorDid.isEmpty, !collection.isEmpty, !rkey.isEmpty else { return nil }
        return "\(spaceUri)/\(authorDid)/\(collection)/\(rkey)"
    }

    /// `isSpaceUri`: starts with `at://` and the segment after the authority is
    /// `space`. True for `at://did:plc:me/space` too, which `parse` rejects.
    public static func isSpace(_ uri: String?) -> Bool {
        guard let parts = afterScheme(uri) else { return false }
        return parts.count > 1 && same(parts[1], marker)
    }

    /// `parseSpaceUri`: either form, or nil for anything else (a public URI, a
    /// space URI missing its authority, type or skey). Segments past the
    /// seventh are ignored.
    public static func parse(_ uri: String?) -> ParsedSpaceURI? {
        guard let parts = afterScheme(uri), parts.count > 1, same(parts[1], marker) else { return nil }
        func part(_ i: Int) -> String? {
            i < parts.count && !parts[i].isEmpty ? parts[i] : nil
        }
        guard let authority = part(0), let type = part(2), let skey = part(3),
              let spaceUri = build(authority: authority, type: type, skey: skey) else { return nil }
        return ParsedSpaceURI(authority: authority, type: type, skey: skey, spaceUri: spaceUri,
                              did: part(4), collection: part(5), rkey: part(6))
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

    /// `uri.slice(5).split('/')` when `uri` starts with `at://`, else nil.
    private static func afterScheme(_ uri: String?) -> [String]? {
        guard let uri else { return nil }
        let bytes = Substring(uri).utf8
        guard bytes.starts(with: "at://".utf8) else { return nil }
        return segments(bytes.dropFirst(5))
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
