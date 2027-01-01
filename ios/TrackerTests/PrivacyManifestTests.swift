// The privacy manifests of the app and the widget (docs/ios/port/
// 00-conventions.md §2, C-80; 25-health-opt-in.md §10.4; 24-supporters-
// storekit.md §9.5), as built, against the code. App Store Connect turns back a
// build that calls an API with a required reason and doesn't say why
// (ITMS-91053). What each collected type is: docs/ios/app-review.md.

import Foundation
import Testing

@testable import Tracker

@Suite struct PrivacyManifestTests {
    struct Manifest: Decodable {
        struct API: Decodable {
            var type: String, reasons: [String]
            enum CodingKeys: String, CodingKey {
                case type = "NSPrivacyAccessedAPIType", reasons = "NSPrivacyAccessedAPITypeReasons"
            }
        }
        struct Collected: Decodable {
            var type: String, linked: Bool, tracking: Bool, purposes: [String]
            enum CodingKeys: String, CodingKey {
                case type = "NSPrivacyCollectedDataType", linked = "NSPrivacyCollectedDataTypeLinked"
                case tracking = "NSPrivacyCollectedDataTypeTracking", purposes = "NSPrivacyCollectedDataTypePurposes"
            }
        }
        var tracking: Bool, domains: [String]?, apis: [API], collected: [Collected]
        enum CodingKeys: String, CodingKey {
            case tracking = "NSPrivacyTracking", domains = "NSPrivacyTrackingDomains"
            case apis = "NSPrivacyAccessedAPITypes", collected = "NSPrivacyCollectedDataTypes"
        }
    }

    enum Product: CaseIterable {
        case app, widget

        func manifest() throws -> Manifest {
            var bundle = Bundle.main
            if self == .widget {
                let plugIns = try #require(Bundle.main.builtInPlugInsURL)
                bundle = try #require(Bundle(url: plugIns.appending(path: "TrackerWidgets.appex")))
            }
            let file = try #require(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
            return try PropertyListDecoder().decode(Manifest.self, from: Data(contentsOf: file))
        }

        /// The folders of `ios/` it is compiled from.
        var sources: [String] {
            let own = self == .app ? ["Tracker"] : ["TrackerWidgets", "TrackerGlance", "Tracker/DesignSystem/Tokens", "Tracker/DesignSystem/Icons"]
            return own + ["Packages/TrackerKit/Sources"]
        }
    }

    // MARK: Required reasons

    /// Apple's list (Describing use of required reason API), and the ways
    /// Foundation has to the same answers. A file with none of a category's
    /// `words` has no call of it, which is far quicker to tell.
    private static let required: [(category: String, words: [String], call: Regex<Substring>)] = [
        ("FileTimestamp", ["creationDate", "odificationDate", "attributesOfItem", "getattrlist", "stat(", "statat("], /\b(?:creationDate|modificationDate|fileModificationDate|(?:creation|contentModification)DateKey|contentModificationDate|attributesOfItem|f?getattrlist(?:bulk|at)?)\b|(?:^|[^\w.])[fl]?stat(?:at)?\(/),
        ("SystemBootTime", ["systemUptime", "mach_absolute_time"], /\b(?:systemUptime|mach_absolute_time)\b/),
        ("DiskSpace", ["Capacity", "systemFreeSize", "systemSize", "attributesOfFileSystem", "statfs", "statvfs"], /\b(?:volume(?:Available|Total)Capacity\w*|systemFreeSize|systemSize|attributesOfFileSystem|f?stat(?:v)?fs)\b/),
        ("ActiveKeyboards", ["activeInputModes"], /\bactiveInputModes\b/),
        ("UserDefaults", ["UserDefaults", "@AppStorage"], /\b(?:NS)?UserDefaults\b|@AppStorage\b/),
    ]

    /// Every category the code calls is in the manifest, and no other.
    @Test(.enabled(if: SourceFiles.isHere), arguments: Product.allCases)
    func everyRequiredReasonIsTheCodes(_ product: Product) throws {
        var called: [String: String] = [:]
        for folder in product.sources {
            for (path, lines) in Dictionary(grouping: try SourceFiles.lines(under: folder, inRelease: true), by: \.path) {
                let text = lines.map(\.code).joined(separator: "\n")
                for (category, words, call) in Self.required where called[category] == nil && words.contains(where: text.contains) {
                    guard let first = lines.first(where: { $0.code.firstMatch(of: call.wordBoundaryKind(.simple)) != nil }) else { continue }
                    called[category] = "\(path):\(first.line): \(first.code)"
                }
            }
        }
        let declared = try product.manifest().apis.map { $0.type.replacing("NSPrivacyAccessedAPICategory", with: "") }
        #expect(Set(declared) == Set(called.keys), "\(called)")
        #expect(declared.count == Set(declared).count)
    }

    /// The App Group's values (1C8F.1), and the app's own (CA92.1) where the
    /// group can't be had.
    @Test(arguments: Product.allCases) func reasons(_ product: Product) throws {
        let reasons = Dictionary(uniqueKeysWithValues: try product.manifest().apis.map { ($0.type, $0.reasons) })
        #expect(reasons == ["NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1", "1C8F.1"]])
    }

    // MARK: What is collected

    /// The App Privacy answers in App Store Connect are this list. Every type
    /// is Linked but the searches, which go with no account, and every one is
    /// for App Functionality alone but the account's email address, which the
    /// server also sends the newsletter to for someone who turned it on (web
    /// D-41; Apple's "Developer's Advertising or Marketing").
    @Test func whatTheAppCollects() throws {
        let manifest = try Product.app.manifest()
        let linked = ["Health", "Fitness", "PurchaseHistory", "UserID", "Name", "EmailAddress", "PhotosorVideos", "OtherUserContent", "Contacts", "PreciseLocation"]
        #expect(manifest.collected.map(\.type) == (linked + ["SearchHistory"]).map { "NSPrivacyCollectedDataType\($0)" })
        let functionality = "NSPrivacyCollectedDataTypePurposeAppFunctionality"
        for one in manifest.collected {
            #expect(one.linked == (one.type != "NSPrivacyCollectedDataTypeSearchHistory"), "\(one.type)")
            let marketing = one.type == "NSPrivacyCollectedDataTypeEmailAddress"
            #expect(one.purposes == (marketing ? [functionality, "NSPrivacyCollectedDataTypePurposeDeveloperAdvertising"] : [functionality]), "\(one.type)")
        }
    }

    @Test func theWidgetCollectsNothing() throws {
        #expect(try Product.widget.manifest().collected.isEmpty)
    }

    @Test(arguments: Product.allCases) func nothingTracks(_ product: Product) throws {
        let manifest = try product.manifest()
        #expect(!manifest.tracking && manifest.domains?.isEmpty != false && manifest.collected.allSatisfy { !$0.tracking })
    }
}
