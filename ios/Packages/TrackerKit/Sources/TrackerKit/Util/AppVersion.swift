// Which build this is (docs/ios/port/03-services.md §3.10): the version line
// at the foot of Settings. The app reads it from its Info.plist.

import Foundation

public struct AppVersion: Sendable, Equatable {
    public var version: String
    public var commit: String
    public var buildTime: Date?

    public init(version: String, commit: String, buildTime: Date? = nil) {
        self.version = version
        self.commit = commit
        self.buildTime = buildTime
    }

    /// From the Info.plist's own strings: `0.0.0` and `dev` for a missing one,
    /// and no time for a stamp that is absent, 0 or no number.
    public init(version: String?, commit: String?, buildTimestamp: String?) {
        func text(_ s: String?) -> String? { s.map(JSText.trim).flatMap { $0.isEmpty ? nil : $0 } }
        self.init(version: text(version) ?? "0.0.0", commit: text(commit) ?? "dev",
                  buildTime: text(buildTimestamp).flatMap(Int.init).flatMap { $0 > 0 ? Date(timeIntervalSince1970: Double($0)) : nil })
    }
}
