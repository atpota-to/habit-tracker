// The bundled fonts (docs/ios/port/10-design-system.md §4.1, 00 C-62, C-79):
// every file in the Info.plist is in the app and registered under the
// PostScript name the type scale asks for, and big numbers keep their width as
// they change.

import SwiftUI
import Testing
import UIKit

@testable import Tracker

@Suite struct FontTests {
    @Test func launchCheckFindsNothing() {
        #expect(FontCheck.problems() == [])
    }

    /// The check covers exactly the files `UIAppFonts` lists, and each is in
    /// the bundle's root, where the system looks for it.
    @Test func everyFileIsCheckedAndBundled() throws {
        let files = try #require(Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String])
        #expect(Set(files) == Set(FontCheck.families.flatMap(\.names).map { "\($0).ttf" }))
        for file in files {
            #expect(Bundle.main.url(forResource: file, withExtension: nil) != nil, "\(file)")
        }
    }

    /// Gabarito's own digits differ in width, so a number set in it needs
    /// `monospacedDigit()`; Rethink Sans's never do.
    @Test func whichDigitsNeedTheFeature() {
        for name in FontCheck.families.flatMap(\.names) {
            let widths = FontCheck.digitWidths(name, tabular: false)
            #expect((Set(widths).count > 1) == name.hasPrefix("Gabarito"), "\(name): \(widths)")
        }
    }

    /// The same through SwiftUI, which is how screens set a number.
    @Test(arguments: ["Gabarito-Bold", "Gabarito-ExtraBold"])
    func monospacedDigitWorksOnACustomFont(_ name: String) {
        func width(_ text: String, _ font: Font) -> CGFloat {
            UIHostingController(rootView: Text(verbatim: text).font(font).fixedSize())
                .sizeThatFits(in: CGSize(width: 10_000, height: 10_000)).width
        }
        let plain = Font.custom(name, fixedSize: 100)
        #expect(width("0000", plain) - width("1111", plain) > 50)
        // Every tabular digit is the same advance; layout rounds a text's width
        // up to a whole pixel, so two equal sums can land a pixel apart.
        let difference = width("0000", plain.monospacedDigit()) - width("1111", plain.monospacedDigit())
        #expect(abs(difference) <= 1 / UITraitCollection.current.displayScale + 0.001)
    }

    @Test(arguments: ["OFL-Gabarito", "OFL-RethinkSans"])
    func licence(_ name: String) throws {
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "txt"))
        #expect(try String(contentsOf: url, encoding: .utf8).contains("SIL OPEN FONT LICENSE Version 1.1"))
    }
}
