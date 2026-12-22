// Where the system looks for what the package declares
// (docs/ios/port/21-appintents-siri.md §3.1).

import AppIntents
import TrackerIntents

nonisolated struct TrackerAppIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [TrackerIntentsPackage.self] }
}
