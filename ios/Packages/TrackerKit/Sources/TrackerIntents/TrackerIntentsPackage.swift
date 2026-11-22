#if canImport(AppIntents)
import AppIntents

/// Tells the App Intents runtime that this package holds intent types
/// (21 §3.1). The app and the widget extension each declare their own
/// `AppIntentsPackage` and list this one in `includedPackages`.
public struct TrackerIntentsPackage: AppIntentsPackage {}
#endif
