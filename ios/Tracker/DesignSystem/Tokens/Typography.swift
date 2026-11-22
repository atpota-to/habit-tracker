import CoreText
import UIKit

// The app's two families (10 §4.1): Gabarito for display and Rethink Sans
// for text, as the seven static files in Resources/Fonts that UIAppFonts
// lists (00 §2). `TypeRole`, the face and weight mapping and `.type(_:)`
// join this file with A4.1 (10 §4.2).
enum ConceptFont {
    /// PostScript names, lightest first: what `Font.custom` and
    /// `UIFont(name:size:)` take.
    static let display = ["Gabarito-Bold", "Gabarito-ExtraBold"]
    static let text = [
        "RethinkSans-Regular", "RethinkSans-Medium", "RethinkSans-SemiBold",
        "RethinkSans-Bold", "RethinkSans-ExtraBold",
    ]

    #if DEBUG
    /// Stops a DEBUG launch when a bundled face is not there (10 §4.1,
    /// 00 C-62). A face that did not register falls back to San Francisco
    /// without a word, which looks almost right.
    ///
    /// Gabarito must also offer tabular figures (`tnum`): its default digits
    /// are proportional, so `.monospacedDigit()` needs the feature to hold a
    /// changing number still. Rethink Sans is not asked. It has no `tnum`,
    /// and its digits are one width already.
    static func assertRegistered() {
        let missing = (display + text).filter { UIFont(name: $0, size: 17) == nil }
        guard missing.isEmpty else {
            fatalError("Fonts not registered: \(missing.joined(separator: ", ")). Each needs its file in Tracker/Resources/Fonts and its name under UIAppFonts in ios/project.yml.")
        }
        let proportional = display.filter { !hasTabularFigures($0) }
        guard proportional.isEmpty else {
            fatalError("No tabular figures (tnum) in \(proportional.joined(separator: ", ")). Numbers set in it will shift as they change (10 §4.1).")
        }
    }

    /// Whether the face offers Monospaced Numbers, which is how CoreText
    /// lists an OpenType `tnum` and what `.monospacedDigit()` turns on.
    private static func hasTabularFigures(_ name: String) -> Bool {
        let font = CTFontCreateWithName(name as CFString, 17, nil)
        let features = (CTFontCopyFeatures(font) as? [[String: Any]]) ?? []
        return features.contains { feature in
            guard (feature[kCTFontFeatureTypeIdentifierKey as String] as? Int) == kNumberSpacingType else { return false }
            let selectors = (feature[kCTFontFeatureTypeSelectorsKey as String] as? [[String: Any]]) ?? []
            return selectors.contains { ($0[kCTFontFeatureSelectorIdentifierKey as String] as? Int) == kMonospacedNumbersSelector }
        }
    }
    #endif
}
