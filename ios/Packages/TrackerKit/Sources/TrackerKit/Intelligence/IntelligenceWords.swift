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
    public static let shapeFailed = "Couldn’t shape that."

    // A check-in's question.
    public static let suggest = "Suggest"
    public static let suggesting = "Suggesting"
    public static let suggestFailed = "Couldn’t suggest a question."
    /// VoiceOver's name for its button.
    public static func suggest(for name: String) -> String { "Suggest a question for \(name)" }

    // Log in your own words.
    public static let logWords = "Log in your own words"
    public static let logWordsExample = "Ran 5k, slept badly"
    public static let logThese = "Log these?"
    public static let logWordsField = "What did you do?"
    /// The button that reads what was typed, and while it does.
    public static let findTrackers = "Find the trackers"
    public static let reading = "Reading it"
    public static let changeWords = "Change the words"
    public static let tickOne = "Tick one to log it."
    public static let nothingFound = "Nothing here matches a tracker."
    public static let noteCantBeRead = "This note can’t be read here. Log it from the tracker instead."
    public static let sayHowLong = "Say how long, like 45 min or 1h 30m."
    public static let longerThanADay = "A session can’t be a whole day or more."

    /// "Log 3"; "Log" with none ticked.
    public static func log(_ n: Int) -> String { n == 0 ? "Log" : "Log \(n)" }
    /// The toast.
    public static func logged(_ n: Int) -> String { n == 1 ? "Logged 1 entry" : "Logged \(n) entries" }
    public static func change(_ name: String) -> String { "Change \(name)" }

    public static func notLogged(_ words: String, tracker: String?) -> String {
        "Not logged: “\(words)”. " + (tracker.map { "It doesn’t say what to log for \($0)." } ?? "No tracker matches.")
    }
    public static func checkUnit(said: String, _ name: String, takes units: [String]) -> String {
        "Check the unit: you said \(said), \(name) takes \(JSFormat.orWords(units))."
    }
    public static func checkUnit(said: String, _ name: String, counts own: String) -> String {
        "Check the unit: you said \(said), \(own.isEmpty ? "\(name) has no unit" : "\(name) counts \(own)")."
    }
    public static func fillIn(_ noun: String) -> String { "Fill in something to log this \(noun)." }

    /// Why notes are read by the rules alone here, where turning something on
    /// or waiting changes it. nil where nothing does.
    /// - Parameter language: The device's, in its own words for itself.
    public static func withoutTheModel(_ state: IntelligenceState, language: String, _ device: DeviceWord) -> String? {
        switch state {
        case .turnedOff: "Turn on Apple Intelligence in Settings for longer notes than these."
        case .preparing: "Apple Intelligence is still getting ready on this \(device.rawValue)."
        case .languageUnsupported: language.isEmpty ? nil : "Apple Intelligence doesn’t read notes in \(language) yet."
        case .ready, .notThisDevice, .unknown: nil
        }
    }

    // The week, looked back on.
    public static let week = "Your week"
    /// Under what was written of it, which nothing keeps but this device.
    public static func written(_ device: DeviceWord) -> String { "Written by Apple Intelligence on this \(device.rawValue)." }
}
