// What the model is told (docs/ios/port/22-foundation-models.md §3.1, §11.2,
// §11.3, §11.4). English only (I-17), so these are constants and not a string
// catalogue. What a person typed, and a tracker's name, go in the prompt and
// never in the instructions, which the model puts first.
//
// A change here is a change to what people are offered: raise `version` and run
// the evals (`TrackerTests/IntelligenceEvals`).

#if canImport(FoundationModels)
import Foundation
import FoundationModels
import TrackerKit

public enum Prompts {
    public static let version = 2

    // MARK: A tracker from a sentence

    static let ideaKinds = """
    You set up one tracker from what a person says they want to track. Pick the kind by how one entry is written down:
    yesNo is done or not done; count is a whole number of things, like glasses or pages, and anything eaten, drunk, smoked or repeated, even named alone; amount is a measured number with a unit, like km, kg, degrees, beats a minute or money; rating is how something felt on a scale.
    timer is time spent, with hours or minutes as its unit; notes is free writing; pickOne is one word from a short list; form is several values at once, a column for each the person names; project is steps to a finish line.
    Add a goal only when the person states a figure or how often, and use only their figures. A figure to reach is a total; average is only for when they say average. With no period named, it is per day.
    Here is how others were set up. Take their form, not their content:
    """

    @InstructionsBuilder static func ideaInstructions(_ locale: Locale) -> Instructions {
        withLocale(ideaKinds, locale)
        for example in IdeaExample.all {
            idea(example.said)
            example.idea
        }
    }

    static let ideaPrefix = "Set up a tracker for: "
    static func idea(_ text: String) -> String { ideaPrefix + text }

    // MARK: A check-in's question

    static let questionRules = """
    You word the question a daily check-in asks about one tracker. One short plain question a friend might ask, about today, that its way of logging answers.
    Sentence case. No exclamation marks, no praise, no advice and no figures. Say it differently from how it is already asked.
    """

    static func questionInstructions(_ locale: Locale) -> Instructions { Instructions(withLocale(questionRules, locale)) }
    static func question(_ facts: QuestionFacts) -> String { facts.lines }

    // MARK: A note about the day

    static let logRules = """
    You turn a short note about a person's day into logs for their trackers.
    Only log what the note says. Never guess a value the note does not give.
    Use only the trackers listed. Put words that fit none of them in unmatched, copied exactly.
    For notes and text, copy the person's own words. How well something went is a rating: badly is near the bottom, well is near the top.
    """

    static func logInstructions(_ locale: Locale) -> Instructions { Instructions(withLocale(logRules, locale)) }
    static let logPrefix = "Trackers:\n"
    static func log(_ note: String, _ catalog: LogCatalog) -> String {
        logPrefix + catalog.items.map(\.line).joined(separator: "\n") + "\n\nNote: \(note)"
    }

    // MARK: The week

    static let weekRules = """
    You write a short look back at a person's week for their own tracker app.
    Use only the week's lines. Never write a figure that is not in them, and never work one out. What they wrote is there so you know what the week was like.
    Plain sentences in sentence case, said to them as you. No exclamation marks and no dashes. Units after their figures.
    Do not praise or scold, and give no advice, medical or other.
    """

    static func weekInstructions(_ locale: Locale) -> Instructions { Instructions(withLocale(weekRules, locale)) }
    static let weekPrefix = "The week:\n"
    /// - Parameter notes: How many of what the person wrote go with it, the
    ///   newest first.
    static func week(_ facts: WeekFacts, notes: Int) -> String {
        let wrote = facts.notes.prefix(notes).map(\.line)
        return weekPrefix + facts.facts.map(\.line).joined(separator: "\n")
            + (wrote.isEmpty ? "" : "\n\nWhat they wrote:\n" + wrote.joined(separator: "\n"))
    }

    // MARK: Whose words

    /// The line Apple has a prompt carry for any locale but American English,
    /// which is the model's own.
    static func localeLine(_ locale: Locale) -> String {
        locale.identifier(.bcp47) == "en-US" ? "" : "The person's locale is \(locale.identifier)."
    }

    private static func withLocale(_ words: String, _ locale: Locale) -> String {
        [localeLine(locale), words].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}
#endif
