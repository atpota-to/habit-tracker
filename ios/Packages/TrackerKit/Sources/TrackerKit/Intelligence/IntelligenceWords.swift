// What the app says of a suggestion
// (docs/ios/port/22-foundation-models.md §11.0, §14). A model that can't be
// used is never mentioned here: its buttons are gone, and the way without it
// is the screen's own.

import Foundation

public enum IntelligenceWords {
    /// Once on a screen, beside what was suggested.
    public static func label(_ device: DeviceWord) -> String {
        "Suggested by Apple Intelligence on this \(device.rawValue). Check it before you keep it."
    }

    public static let busy = "Try again in a moment."
    public static let tooLong = "That’s a lot at once. Try a shorter note."

    // New tracker.
    public static let shape = "Shape it"
    public static let shaping = "Shaping it"
    public static let shapeFailed = "Couldn’t shape that. Pick a kind below."

    // A check-in's question.
    public static let suggest = "Suggest"
    public static let suggesting = "Suggesting"
    public static let suggestFailed = "Couldn’t suggest a question."
    /// VoiceOver's name for its button.
    public static func suggest(for name: String) -> String { "Suggest a question for \(name)" }
}
