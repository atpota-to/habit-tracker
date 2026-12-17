// The package skeleton's checks (docs/ios/README.md S0.2, S0.4): both resource
// folders are built into their bundles and hold the generated JSON
// (docs/ios/port/00-conventions.md §1.2). The data's meaning is tested by the
// suites that decode it (OnboardingPresetsTests, EmojiSearchTests, ...).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PackageTests {
    static let generator = "ios/Tools/export-trackerkit-data.mjs"

    private func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func emojiResourceIsBundled() throws {
        let url = try #require(TrackerKitResources.url(named: "emojis"))
        let json = try object(try Data(contentsOf: url))
        #expect(json["generator"] as? String == Self.generator)
        let categories = try #require(json["categories"] as? [[String: Any]])
        // 05 §2.26.1: nine categories, in this order, 1914 entries in all.
        #expect(categories.compactMap { $0["id"] as? String }
            == ["smileys", "people", "nature", "food", "travel", "activity", "objects", "symbols", "flags"])
        let entries = categories.flatMap { ($0["emojis"] as? [[String]]) ?? [] }
        #expect(entries.count == 1914)
        #expect(entries.allSatisfy { $0.count == 2 && !$0[0].isEmpty })
        let suggested = try #require(json["suggested"] as? [String])
        #expect(suggested.count == 12)
    }

    @Test func presetResourceIsBundled() throws {
        let url = try #require(TrackerKitResources.url(named: "onboarding-presets"))
        let json = try object(try Data(contentsOf: url))
        #expect(json["generator"] as? String == Self.generator)
        let order = try #require(json["order"] as? [String])
        let presets = try #require(json["presets"] as? [String: [String: Any]])
        #expect(Set(order) == Set(presets.keys) && order.count == presets.count)
        #expect(order.allSatisfy { presets[$0]?["id"] as? String == $0 })
        let personas = try #require(json["personas"] as? [[String: Any]])
        #expect(personas.count == 15)
        let essentials = try #require(json["essentials"] as? [String: Any])
        for persona in personas + [essentials] {
            let ids = try #require(persona["presetIds"] as? [String])
            #expect(ids.allSatisfy { presets[$0] != nil }, "\(persona["id"] ?? "?") names a preset the catalogue lacks")
        }
        // 05 §4.2 step 0 names the key `searchOrder` (SEARCH_PRESETS' ids).
        #expect(json["search"] == nil)
        let search = try #require(json["searchOrder"] as? [String])
        #expect(search.count == 70)
        #expect(search.allSatisfy { presets[$0] != nil })
    }

    @Test func fixturesAreBundled() throws {
        let names = try Fixtures.fileNames()
        #expect(names.contains("README.md"))
        let jsonNames = names.filter { $0.hasSuffix(".json") }
        #expect(jsonNames.contains("models-fixture.json"))
        #expect(jsonNames.contains("preview-utc-2026-10-18T2020.json"))
        for name in jsonNames {
            let json = try object(try Fixtures.data(name))
            #expect(json["generator"] as? String == Self.generator, "\(name)")
        }
    }
}
