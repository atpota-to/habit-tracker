// First run as the launch arguments leave it, so that each of its steps can be
// looked at without tapping through the ones before:
//
//     -fixture first-run -first-run picked    D0a's four ideas picked
//     -first-run more | typed | none          More ideas open; an idea half typed; Next with nothing picked
//     -first-run you | import | fresh         the profile step (the last two with -bsky-profile)
//     -first-run setup | mornings             the check-ins step; with the morning on as well
//     -first-run areas                        the same, with picks that make two areas
//     -first-run skip                         "Skip setting up?"

#if DEBUG
import Foundation
import TrackerKit

@MainActor enum PreviewFirstRun {
    /// What this launch asks for; nil for first run as it opens.
    static var asked: String? {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.firstIndex(of: "-first-run").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    }

    /// Answers as a person would, as far as the step asked for.
    static func answer(_ model: FirstRunViewModel) async {
        guard let asked, asked != "more" else { return }
        if asked == "none" { _ = model.state.next(); return }
        let picks = asked == "areas" ? ["Workout", "Strength log", "Sleep", "Read 20 minutes", "Bookshelf"] : ["Running", "Water", "Mood", "Journal"]
        let ideas = FirstRunIdeas.ideas + FirstRunIdeas.ideaGroups().flatMap(\.ideas)
        for label in picks {
            if let idea = ideas.first(where: { $0.label == label }) { model.state.pick(idea, true) }
        }
        switch asked {
        case "picked": break
        case "typed": model.state.type("Language practice")
        case "skip": model.skip()
        case "you": _ = model.state.next()
        case "import", "fresh":
            _ = model.state.next()
            for await isFound in Observations({ model.state.bluesky != nil }) where isFound { break }
            model.choose(asked == "import" ? .import : .fresh)
        case "setup", "mornings", "areas":
            _ = model.state.next()
            _ = model.state.next()
            if asked == "mornings" { model.state.setTime(.morning, .init(on: true, time: model.state.times.morning.time)) }
        default: fatalError("-first-run \(asked): not one of its steps")
        }
    }
}
#endif
