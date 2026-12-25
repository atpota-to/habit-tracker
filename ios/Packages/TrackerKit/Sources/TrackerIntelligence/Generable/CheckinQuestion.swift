// A check-in's question about one tracker, as the model answers it
// (docs/ios/port/11-screens-home-checkin.md §7.1, 22 §11.4).
// `QuestionFacts.accept` decides whether it is one to offer.

#if canImport(FoundationModels)
import FoundationModels

@Generable(description: "The question a daily check-in asks about one tracker")
public struct CheckinQuestion: Sendable {
    @Guide(description: "One short plain question in sentence case, under twelve words, ending in a question mark")
    public var text: String
}
#endif
