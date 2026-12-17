// src/constants/features.js (docs/ios/port/01-model.md §4.1) and the native
// app's own switches (00-conventions.md §4.1; 25 §10.2).

import Foundation

public enum FeatureFlags {
    /// `SHOW_PROFILE_BANNER`: the profile banner is drawn nowhere yet.
    public static let showProfileBanner = false
    /// Copying Health data into records (25 §10.2): the App Review fallback
    /// turns this off.
    public static let healthCopying = true
}
