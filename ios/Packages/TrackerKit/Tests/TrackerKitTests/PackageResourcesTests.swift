import Foundation
import Testing
import TrackerKit

/// The scaffold's own check (00 §1.2): both resource folders the manifest
/// declares reach their bundles. `Resources/` is processed into TrackerKit's
/// bundle; `Fixtures/` is copied whole into this test bundle.
@Suite struct PackageResourcesTests {
    /// The top-level keys `ios/Tools/export-trackerkit-data.mjs` writes
    /// (ios/Tools/README.md).
    static let topLevelKeys: [TrackerKitResource: Set<String>] = [
        .emojis: ["categories", "suggested"],
        .onboardingPresets: ["order", "presets", "personas", "essentials"],
    ]

    @Test(arguments: TrackerKitResource.allCases)
    func resourceIsInTrackerKitsBundle(_ resource: TrackerKitResource) throws {
        let url = try #require(resource.url, "\(resource.rawValue).json is not in TrackerKit's bundle")
        let top = try #require(try Self.jsonObject(at: url))
        #expect(Set(top.keys) == Self.topLevelKeys[resource])
    }

    @Test func fixturesAreInTheTestBundle() throws {
        // The lookup Fixtures/README.md gives every suite.
        let models = try #require(
            Bundle.module.url(forResource: "models-fixture", withExtension: "json", subdirectory: "Fixtures"))
        #expect(try Self.jsonObject(at: models)?["trackers"] != nil)

        // Each generated file in the bundle is a JSON object. Listed with
        // FileManager: `Bundle.urls(forResourcesWithExtension:subdirectory:)`
        // gives `[NSURL]` on Linux and `[URL]` on Apple platforms.
        let copied = try Self.files(in: models.deletingLastPathComponent())
        let json = copied.filter { $0.pathExtension == "json" }
        #expect(!json.isEmpty)
        for url in json {
            #expect(try Self.jsonObject(at: url) != nil, "\(url.lastPathComponent) is not a JSON object")
        }

        // The whole folder came across: the bundle holds what the checkout
        // holds beside this file. Skipped where the sources are out of reach
        // (a device).
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
        if FileManager.default.fileExists(atPath: source.path) {
            #expect(copied.map(\.lastPathComponent) == (try Self.files(in: source)).map(\.lastPathComponent))
        }
    }

    /// The folder's files, sorted by name. Hidden files are left out: Finder
    /// drops a `.DS_Store` into a folder it has shown.
    private static func files(in folder: URL) throws -> [URL] {
        try FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private static func jsonObject(at url: URL) throws -> [String: Any]? {
        try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    }
}
