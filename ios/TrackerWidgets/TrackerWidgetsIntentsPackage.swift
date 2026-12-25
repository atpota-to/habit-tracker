// Names the package whose intents the widgets run (docs/ios/port/
// 21-appintents-siri.md §3), as `TrackerAppIntentsPackage` does for the app.

import AppIntents
import TrackerIntents

nonisolated struct TrackerWidgetsIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [TrackerIntentsPackage.self] }
}
