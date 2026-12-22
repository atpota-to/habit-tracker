// The launch check on the bundled fonts (docs/ios/port/10-design-system.md
// §4.1, 00 C-62), in DEBUG builds only. A font that isn't registered falls back
// to San Francisco without an error, which looks almost right and slips past
// review, so a development build stops instead.

#if DEBUG
import CoreText
import UIKit

enum FontCheck {
    /// Each family's PostScript names, one per file in `UIAppFonts`.
    static let families: [(family: String, names: [String])] = [
        ("Gabarito", ["Gabarito-Bold", "Gabarito-ExtraBold"]),
        ("Rethink Sans", [
            "RethinkSans-Regular", "RethinkSans-Medium", "RethinkSans-SemiBold", "RethinkSans-Bold",
            "RethinkSans-ExtraBold",
        ]),
    ]

    /// Stops the app, naming every problem, when a font is missing or its
    /// digits can't be set at one width.
    static func run() {
        let problems = problems()
        precondition(problems.isEmpty, "Fonts: " + problems.joined(separator: " "))
    }

    /// What is wrong with the bundled fonts, a sentence each; empty when
    /// nothing is.
    static func problems() -> [String] {
        families.flatMap { family, names in
            let registered = UIFont.fontNames(forFamilyName: family)
            return names.compactMap { name in
                guard registered.contains(name) else {
                    return "\(name) isn’t registered (\(family) has \(registered))."
                }
                let widths = digitWidths(name)
                guard let first = widths.first, widths.allSatisfy({ abs($0 - first) < 0.01 }) else {
                    return "\(name)’s digits differ in width with tnum on (\(widths))."
                }
                return nil
            }
        }
    }

    /// The width of each digit, 0 to 9, at 100 points, set as
    /// `monospacedDigit()` sets it: the font's own `tnum` feature on, or, as in
    /// Rethink Sans, digits that are one width already.
    static func digitWidths(_ name: String, tabular: Bool = true) -> [Double] {
        var attributes: [UIFontDescriptor.AttributeName: Any] = [.name: name]
        if tabular {
            attributes[.featureSettings] = [[
                UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector,
            ]]
        }
        let font = UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: 100)
        return "0123456789".map { digit in
            let line = CTLineCreateWithAttributedString(
                NSAttributedString(string: String(digit), attributes: [.font: font]))
            return CTLineGetTypographicBounds(line, nil, nil, nil)
        }
    }
}
#endif
