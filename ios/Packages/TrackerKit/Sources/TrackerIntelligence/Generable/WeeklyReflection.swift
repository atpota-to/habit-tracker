// A look back at a week, as the model answers it
// (docs/ios/port/22-foundation-models.md §11.3). `WeekReflection.accept`
// decides which of its sentences are shown.

#if canImport(FoundationModels)
import FoundationModels

@Generable(description: "A short look back at the person's week")
public struct WeeklyReflection: Sendable {
    @Guide(description: "Two to four short sentences, each about one line of the week, with only the figures given", .count(2...4))
    public var notes: [String]
    @Guide(description: "One gentle question for the coming week, under twelve words, without figures, ending in a question mark")
    public var question: String
}
#endif
