// Where a figure may break over two lines (docs/ios/port/
// 12-screens-trackers.md §7.5, §7.11, §13; 00 C-201): the two module-private
// helpers of `src/screens/tracker/`, `MetricTiles.jsx#keepUnit` and
// `History.jsx#keepParts`. Both only swap plain spaces for U+00A0.

import Foundation

public enum LineBreaks {
    private static let noBreak: Unicode.Scalar = "\u{A0}"

    /// The last space before the last word becomes a no-break space, so a
    /// unit never starts a line alone: "All time · at least 10 km" keeps
    /// "10 km" together. The web's `/ (\S+)$/`: only a plain space directly
    /// before the final run of non-whitespace. nil and "" pass through.
    public static func keepUnit(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return text }
        let units = Array(text.unicodeScalars)
        var i = units.count
        while i > 0, !JSText.isWhitespace(units[i - 1]) { i -= 1 }
        guard i < units.count, i > 0, units[i - 1] == " " else { return text }
        var out = String.UnicodeScalarView()
        out.append(contentsOf: units[..<(i - 1)])
        out.append(noBreak)
        out.append(contentsOf: units[i...])
        return String(out)
    }

    /// A row's figure breaks only between its parts: every space inside each
    /// " · "-separated part becomes a no-break space ("10.2 km · 52:10 ·
    /// 5:07 /km" never splits "10.2 km").
    public static func keepParts(_ text: String) -> String {
        let units = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView()
        var i = 0
        while i < units.count {
            if units[i] == " ", i + 2 < units.count, units[i + 1] == "\u{B7}", units[i + 2] == " " {
                out.append(contentsOf: units[i ... i + 2])
                i += 3
            } else {
                out.append(units[i] == " " ? noBreak : units[i])
                i += 1
            }
        }
        return String(out)
    }
}
