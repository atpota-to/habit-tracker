// The path text every route rule reads (docs/ios/port/11-screens-home-checkin.md
// §2.2, §2.15; the regular expressions `src/app/nav.js`, `gate.js`,
// `pageTransition.js` and `src/utils/permalinks.js` share).
//
// Everything works on the UTF-8 bytes, as the JS works on code units: a `/`
// followed by a combining mark is still a slash, and two texts Unicode calls
// equivalent are still two paths (a Swift `Character` split, `hasPrefix` and
// `==` would say otherwise).

import Foundation

enum PathText {
    private static let slash = UInt8(ascii: "/")

    /// `path.split(/[?#]/)[0]`: the path without its query or hash.
    static func beforeQuery(_ path: String) -> String {
        let bytes = path.utf8
        guard let end = bytes.firstIndex(where: { $0 == UInt8(ascii: "?") || $0 == UInt8(ascii: "#") }) else { return path }
        return String(path[..<end])
    }

    /// `path.replace(/^\/+|\/+$/g, '')`: no slashes at either end.
    static func trimmed(_ path: String) -> String {
        var bytes = path.utf8[...]
        while bytes.first == slash { bytes.removeFirst() }
        while bytes.last == slash { bytes.removeLast() }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// `/${path without slashes at either end}`: the form the rules compare.
    static func rooted(_ path: String) -> String { "/" + trimmed(path) }

    /// `path.replace(/^\//, '').replace(/\/+$/, '')`: one leading slash and
    /// every trailing one, as the router reads an address.
    static func routed(_ path: String) -> String {
        var bytes = path.utf8[...]
        if bytes.first == slash { bytes.removeFirst() }
        while bytes.last == slash { bytes.removeLast() }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// `path.split('/')`: empty segments kept, so never an empty list.
    static func segments(_ path: String) -> [String] {
        path.utf8.split(separator: slash, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }

    /// `a.startsWith(b)`.
    static func hasPrefix(_ path: String, _ prefix: String) -> Bool { path.utf8.starts(with: prefix.utf8) }

    /// `a === b`.
    static func same(_ a: String, _ b: String) -> Bool { JSText.utf8Equal(a, b) }
}
