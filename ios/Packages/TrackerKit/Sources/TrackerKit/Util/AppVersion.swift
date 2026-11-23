import Foundation

// utils/versionService.js#getVersionInfo (03 §2.10, §3.10): which build
// this is. The rest of that module reloads a PWA when a new build is
// deployed and has no port: the App Store updates the app.
//
// This file holds only the value type (unit 2w), and TrackerKit has nothing
// to add to it. The app fills one in from its bundle, in
// `App/AppVersion+Bundle.swift` (A4.3): `CFBundleShortVersionString`
// ("0.0.0" when missing), `TrackerCommit` ("dev" when missing) and
// `TrackerBuildTimestamp` (Unix seconds; missing or 0 is no build time).

/// The app's version, the short commit it was built from, and when it was
/// built, nil when the build did not say.
public struct AppVersion: Sendable, Equatable {
    public var version: String
    public var commit: String
    public var buildTime: Date?

    public init(version: String, commit: String, buildTime: Date?) {
        self.version = version
        self.commit = commit
        self.buildTime = buildTime
    }
}
