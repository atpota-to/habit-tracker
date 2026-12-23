// What the App Intents extractor reads this package's intents through
// (docs/ios/port/21-appintents-siri.md §3.1; 00-conventions.md §4.2). The app
// and the widget extension each name it in an `AppIntentsPackage` of their own.
//
// Every file here is whole inside `#if canImport(AppIntents)`, so on Linux the
// target is an empty module.

#if canImport(AppIntents)
import AppIntents

public struct TrackerIntentsPackage: AppIntentsPackage {}
#endif
