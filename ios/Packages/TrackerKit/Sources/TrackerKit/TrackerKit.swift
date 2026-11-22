import Foundation

/// The JSON files that ship inside TrackerKit (00 §1.2).
///
/// `ios/Tools/export-trackerkit-data.mjs` writes each one into `Resources/`
/// from the web app's own module, so none is typed by hand (05 §4.2 step 0,
/// C-57). The manifest declares that folder with `.process("Resources")`, and
/// this is the one place that looks a file up in the module's bundle.
public enum TrackerKitResource: String, CaseIterable, Sendable {
    /// `src/constants/emojis.js`: `{ categories, suggested }`.
    case emojis = "emojis"
    /// `src/constants/onboardingPresets.js`: `{ order, presets, personas, essentials }`.
    case onboardingPresets = "onboarding-presets"

    /// Where the file sits in this module's resource bundle, or nil when the
    /// bundle does not hold it (the generator was not run before the build).
    public var url: URL? {
        Bundle.module.url(forResource: rawValue, withExtension: "json")
    }
}
