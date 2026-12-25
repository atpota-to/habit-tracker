// What must be true of the project before a build goes to App Review
// (docs/ios/port/00-conventions.md §1.4, §2; README F7.3), read from the files
// next to this one. The review itself is docs/ios/app-review.md.

import Foundation
import Testing

@Suite(.enabled(if: SourceFiles.isHere)) struct ReleaseSourceTests {
    /// The arguments that open the gallery, a sample account or a state are a
    /// Debug build's: a Release build reads none.
    @Test func noLaunchArgumentIsReadInRelease() throws {
        let sample = /\b(?:DesignGallery|GalleryPlace|Preview(?:Fixture|World|Arguments|StoreServices|Transport))\b/.wordBoundaryKind(.simple)
        for folder in ["Tracker", "TrackerWidgets", "TrackerGlance", "Packages/TrackerKit/Sources"] where SourceFiles.has(folder) {
            for (path, line, code) in try SourceFiles.lines(under: folder, inRelease: true) {
                #expect(!code.contains("ProcessInfo.processInfo.") && !code.contains("CommandLine."), "\(path):\(line): \(code)")
                #expect(code.firstMatch(of: sample) == nil, "\(path):\(line): \(code)")
            }
        }
    }

    /// 00 §2: nothing more is asked for. Xcode's Signing & Capabilities editor
    /// adds keys of its own, so the files are held to the letter.
    @Test func entitlements() throws {
        func file(_ name: String) throws -> NSDictionary {
            try NSDictionary(contentsOf: SourceFiles.root.appending(path: "Config/\(name).entitlements"), error: ())
        }
        let group: [String: Any] = ["com.apple.security.application-groups": ["group.to.atpota.tracker"]]
        let health: [String: Any] = [
            "com.apple.developer.healthkit": true, "com.apple.developer.healthkit.access": [String](),
            "com.apple.developer.healthkit.background-delivery": true,
        ]
        #expect(try file("Tracker") == group.merging(health) { $1 } as NSDictionary)
        #expect(try file("TrackerWidgets") == group as NSDictionary)
    }

    /// 00 §1.4: a team, an address or a key is `Local.xcconfig`'s, which git
    /// ignores.
    @Test func noValueOfTheOwnersIsInTheProject() throws {
        let base = try String(contentsOf: SourceFiles.root.appending(path: "Config/Base.xcconfig"), encoding: .utf8)
        let values = Dictionary(uniqueKeysWithValues: base.split(separator: "\n").compactMap { line -> (String, String)? in
            guard !line.hasPrefix("//"), let equals = line.firstIndex(of: "=") else { return nil }
            return (line[..<equals].trimmingCharacters(in: .whitespaces), line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces))
        })
        for key in ["TRACKER_BACKEND_URL", "TRACKER_SUPABASE_URL", "TRACKER_SUPABASE_ANON_KEY", "TRACKER_WEB_APP_URL", "TRACKER_WEB_HOST",
                    "TRACKER_PRIVACY_POLICY_URL", "DEVELOPMENT_TEAM"] {
            #expect(values[key] == "", "\(key)")
        }
        let project = try String(contentsOf: SourceFiles.root.appending(path: "Tracker.xcodeproj/project.pbxproj"), encoding: .utf8)
        #expect(!project.contains("DEVELOPMENT_TEAM") && project.matches(of: /DevelopmentTeam = (.*);/).allSatisfy { $0.1 == "\"\"" })
        for name in ["Debug", "Release"] {
            let config = try String(contentsOf: SourceFiles.root.appending(path: "Config/\(name).xcconfig"), encoding: .utf8)
            #expect(config.split(separator: "\n").allSatisfy { $0.hasPrefix("//") || $0.hasPrefix("#include") }, "\(name)")
        }
    }
}
