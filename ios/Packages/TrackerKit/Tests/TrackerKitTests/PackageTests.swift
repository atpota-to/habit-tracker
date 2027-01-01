// The package skeleton's checks (docs/ios/README.md S0.2, S0.4, S0.8): both
// resource folders are built into their bundles and hold the generated JSON
// (docs/ios/port/00-conventions.md §1.2), and the routes part's workout files
// are bundled whole, as its JSON describes them (09 §5, C-178). The data's
// meaning is tested by the suites that decode it (OnboardingPresetsTests,
// EmojiSearchTests, WorkoutRouteTests, FitDecoderTests, ...).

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
        #expect(personas.count == 23)
        let essentials = try #require(json["essentials"] as? [String: Any])
        for persona in personas + [essentials] {
            let ids = try #require(persona["presetIds"] as? [String])
            #expect(ids.allSatisfy { presets[$0] != nil }, "\(persona["id"] ?? "?") names a preset the catalogue lacks")
        }
        // 05 §4.2 step 0 names the key `searchOrder` (SEARCH_PRESETS' ids).
        #expect(json["search"] == nil)
        let search = try #require(json["searchOrder"] as? [String])
        #expect(search.count == 152)
        #expect(search.allSatisfy { presets[$0] != nil })
    }

    @Test func fixturesAreBundled() throws {
        let names = try Fixtures.fileNames()
        #expect(names.contains("README.md"))
        let jsonNames = names.filter { $0.hasSuffix(".json") }
        #expect(jsonNames.contains("models-fixture.json"))
        #expect(jsonNames.contains("preview-utc-2026-10-18T2020.json"))
        // Read as the suites read them, never JSONSerialization (00 pitfall 43).
        // One is the token exporter's (D-37: the custom colours' sweep).
        let others = ["custom-colours.json": "ios/Tools/export-tokens.mjs"]
        for name in jsonNames {
            let generator = try TrackerJSON.decode(Fixtures.data(name)).objectValue?["generator"]?.stringValue
            #expect(generator == others[name] ?? Self.generator, "\(name)")
        }
    }

    // MARK: - The routes part (S0.8: 09 §5, C-149, C-178)

    private static let routeJSON = ["workout-files.json", "route-tracks.json", "workout-import.json"]

    /// A route fixture's top-level object, read as the suites read it (00 pitfall 43).
    private func routeObject(_ name: String) throws -> JSONObject {
        guard let object = try TrackerJSON.decode(Fixtures.data(name)).objectValue else { throw Fixtures.Missing(fileName: name) }
        return object
    }

    private func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }

    /// Every regular file under `Fixtures/WorkoutFiles/`, as its path below that folder.
    private func workoutFilePaths() throws -> Set<String> {
        let folder = try #require(Fixtures.url("WorkoutFiles"))
        let base = folder.standardizedFileURL.path + "/"
        var out: Set<String> = []
        let walker = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]))
        for case let url as URL in walker where (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true {
            let path = url.standardizedFileURL.path
            #expect(path.hasPrefix(base), "\(path)")
            out.insert(String(path.dropFirst(base.count)))
        }
        return out
    }

    /// The workout files are bundled with their folders, byte for byte as
    /// `workout-files.json` and `workout-import.json` describe them; the four
    /// samples are 09 §5's and the six layouts 09 §5.2.3's.
    @Test func workoutFilesAreBundled() throws {
        let workoutFiles = try routeObject("workout-files.json")
        let files = workoutFiles["files"]?.objectValue ?? [:]
        let order = (workoutFiles["order"]?.arrayValue ?? []).compactMap(\.stringValue)
        let imports = try routeObject("workout-import.json")["files"]?.objectValue ?? [:]
        #expect(order.count == 65 && Set(order) == Set(files.keys))
        var described: [String: (bytes: Int, sha256: String)] = [:]
        let entries = files.map { ($0.key, $0.value.objectValue) } + imports.values.map { ($0.objectValue?["path"]?.stringValue ?? "", $0.objectValue) }
        for (path, entry) in entries {
            described[path] = (entry?["bytes"]?.intValue ?? -1, entry?["sha256"]?.stringValue ?? "")
        }
        // samples/ 4, encoded/ 61, import/ 4: every file on disk is described, and only those.
        #expect(described.count == 69)
        #expect(try workoutFilePaths() == Set(described.keys))
        for (path, want) in described {
            let bytes = [UInt8](try Fixtures.data("WorkoutFiles/\(path)"))
            #expect(bytes.count == want.bytes, "\(path)")
            #expect(hex(SHA256.hash(bytes)) == want.sha256, "\(path)")
        }

        // 09 §5: the harness's samples, byte for byte.
        for (name, size, head, tail) in [
            ("run-morning.gpx", 267_517, "f207bfe0", "eabae"),
            ("run-archive.gpx", 494_431, "810ff34c", "0ba5"),
            ("rides.fit", 74_566, "c87b4e49", "e496"),
            ("broken.gpx", 53_683, "1da91bdc", "938c"),
        ] {
            let bytes = [UInt8](try Fixtures.data("WorkoutFiles/samples/\(name)"))
            let sha = hex(SHA256.hash(bytes))
            #expect(bytes.count == size && sha.hasPrefix(head) && sha.hasSuffix(tail), "\(name)")
        }
        // 09 §5.2.3: encodeFitForTest of the spec in its six layouts.
        for (name, size, sha16, crc) in [
            ("spec-plain.fit", 508, "7284a85130d8fd2f", "63c7"),
            ("spec-big-endian.fit", 508, "98d6632fae22a0e2", "1c46"),
            ("spec-compressed.fit", 506, "220668afb8d7a6bc", "86cb"),
            ("spec-developer.fit", 532, "dedb319fc85d4ebc", "59c0"),
            ("spec-header12.fit", 506, "752de67d9cc6adcd", "e4ec"),
            ("spec-all.fit", 532, "6a9c6d82eaa3407c", "0ace"),
        ] {
            let bytes = [UInt8](try Fixtures.data("WorkoutFiles/encoded/\(name)"))
            #expect(bytes.count == size, "\(name)")
            #expect(hex(SHA256.hash(bytes)).prefix(16) == sha16, "\(name)")
            #expect(hex(bytes.suffix(2)) == crc, "\(name)")
        }
        let plain = [UInt8](try Fixtures.data("WorkoutFiles/encoded/spec-plain.fit"))
        #expect(hex(plain.prefix(14)) == "0e205408ec0100002e464954a70c")
    }

    /// The route fixtures decode exactly (00 pitfall 43, C-178): both
    /// decoders give the same values, and every coordinate and path length
    /// written as `String(x)` reads back as the double the JS held (its
    /// shortest digits print it again).
    @Test func routeFixturesDecodeExactly() throws {
        var tracks: [JSONObject] = []
        for name in Self.routeJSON {
            let data = try Fixtures.data(name)
            let decoded = try TrackerJSON.decode(data)
            // `TrackerJSON.decoder` reads route-tracks.json in some 7 s under
            // `swift test` (0.6 s in a plain executable: JSONValue's probes
            // throw several times for every string, and the test runner
            // handles each throw), and that file holds no double (its
            // coordinates are strings, its times integers). The other two
            // hold the doubles JSONSerialization misreads.
            if name != "route-tracks.json" {
                let sameValues = decoded == (try TrackerJSON.decoder.decode(JSONValue.self, from: data))
                #expect(sameValues, "\(name): TrackerJSON.decode and TrackerJSON.decoder differ")
            }
            let top = decoded.objectValue ?? [:]
            let generator = top["generator"]?.stringValue, zone = top["zone"]?.stringValue
            #expect(generator == Self.generator, "\(name)")
            #expect(zone == "Europe/London", "\(name)")
            if name == "route-tracks.json" { tracks = (top["tracks"]?.arrayValue ?? []).compactMap(\.objectValue) }
        }
        let names = tracks.compactMap { $0["name"]?.stringValue }
        #expect(names.count == 45)
        #expect(Array(names.prefix(5)) == ["run-morning.gpx#0", "run-archive.gpx#0", "run-archive.gpx#1", "rides.fit#0", "rides.fit#1"])
        #expect(names.dropFirst(5) == ArraySlice((0..<40).map { "walk-\($0)" }))
        // One expectation per check, not per point (54,493 points).
        var strings = 0
        var misshapen = 0
        var inexact: [String] = []
        for track in tracks {
            for point in track["points"]?.arrayValue ?? [] {
                guard let row = point.arrayValue, row.count == 3, row[2].intValue != nil else { misshapen += 1; continue }
                for cell in row.prefix(2) {
                    guard let text = cell.stringValue else { misshapen += 1; continue }
                    strings += 1
                    if Double(text).map(jsNumberString) != text { inexact.append(text) }
                }
            }
            let path = track["pathDistance"]?.stringValue ?? ""
            if Double(path).map(jsNumberString) != path { inexact.append(path) }
        }
        #expect(misshapen == 0)
        #expect(strings == 108_986)
        #expect(inexact.isEmpty, "\(inexact.prefix(5))")
        // 09 §5.1.12: node's length of walk-11, the one Swift's libm gives one ulp under.
        let walk11 = tracks.first { $0["name"]?.stringValue == "walk-11" }?["pathDistance"]?.stringValue
        #expect(walk11 == "2528.7119720845735")
    }
}
