// How the social reads take a row apart (docs/ios/port/03-services.md §2.8;
// the `||`, `Number(x)` and `new Set` of `src/services/*Service.js`). The
// AppView's rows and Bluesky's answers are read leniently: one odd value
// never loses the rest of a page.

import Foundation

enum SocialRows {
    /// `[...new Set(list.filter(Boolean))]`: the first of each, in order.
    static func unique(_ values: [String?]) -> [String] {
        var seen = Set<[UInt8]>()
        return values.compactMap { value in
            guard let value, !value.isEmpty, seen.insert(Array(value.utf8)).inserted else { return nil }
            return value
        }
    }

    /// The DIDs among `values`, each once, in order.
    static func dids(_ values: [String?]) -> [String] {
        unique(values).filter { $0.utf8.starts(with: "did:".utf8) }
    }

    /// `row[key] || null`, as text.
    static func text(_ row: JSONObject?, _ key: String) -> String? {
        row?[key].flatMap { jsTruthy($0) ? jsString($0) : nil }
    }

    /// `Number(value) || 0`, whole: the figures these views give are counts
    /// and sums of whole numbers, as numbers or as text.
    static func whole(_ value: JSONValue?) -> Int {
        let n = jsNumber(value)
        guard !n.isNaN else { return 0 }
        return Int(max(-0x1p53, min(0x1p53, n)))
    }

    /// `list` in runs of at most `size`, in order.
    static func chunks(_ list: [String], of size: Int) -> [[String]] {
        stride(from: 0, to: list.count, by: size).map { Array(list[$0 ..< min($0 + size, list.count)]) }
    }
}
