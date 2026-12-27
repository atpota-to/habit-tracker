// First run as the launch arguments leave it, so that each of its steps can be
// looked at without tapping through the ones before:
//
//     -fixture first-run -first-run picked    D0a's four ideas picked
//     -first-run more | typed | none          More ideas open; an idea half typed; Next with nothing picked
//     -first-run shaped                       the same words added, with -intelligence
//     -first-run you | import | fresh         the profile step (the last two with -bsky-profile)
//     -first-run setup | mornings             the check-ins step; with the morning on as well
//     -first-run areas                        the same, with picks that make two areas
//     -first-run health | filled              Apple Health's step, with -health samples; two of its picks ticked
//     -first-run health-setup                 the check-ins step after those two
//     -first-run skip                         "Skip setting up?"
//
// An account that has been through it opens it again, as Settings does.

#if DEBUG
import Foundation
import TrackerKit

@MainActor enum PreviewFirstRun {
    /// What this launch asks for; nil for first run as it opens.
    static var asked: String? {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.firstIndex(of: "-first-run").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    }

    /// Opens it for an account that is past it. One that isn't is there already.
    static func replay(in container: AppContainer) async {
        guard asked != nil else { return }
        for await phase in Observations({ container.router.phase }) where phase == .ready || phase == .onboarding {
            if phase == .ready { container.onboarding.show() }
            return
        }
    }

    /// Answers as a person would, as far as the step asked for.
    static func answer(_ model: FirstRunViewModel) async {
        guard let asked, asked != "more" else { return }
        if asked == "none" { _ = model.state.next(); return }
        let picks = switch asked {
        case "areas": ["Workout", "Strength log", "Sleep", "Read 20 minutes", "Bookshelf"]
        case "health", "filled", "health-setup": ["Steps", "Sleep", "Meditation", "Weight", "Journal"]
        default: ["Running", "Water", "Mood", "Journal"]
        }
        let ideas = FirstRunIdeas.ideas + FirstRunIdeas.ideaGroups().flatMap(\.ideas)
        for label in picks {
            // One the account tracks can't be pressed.
            if let idea = ideas.first(where: { $0.label == label }), !model.state.isTracked(idea) { model.state.pick(idea, true) }
        }
        switch asked {
        case "picked": break
        case "typed": model.state.type("Language practice")
        case "shaped":
            model.state.type("Language practice")
            model.state.add()
        case "skip": model.skip()
        case "you", "health": _ = model.state.next()
        case "filled", "health-setup":
            _ = model.state.next()
            for one in model.state.healthIdeas.prefix(2) { model.state.fill(one.idea, true) }
            guard asked == "health-setup" else { break }
            while model.state.step != .setup, model.state.next() {}
        case "import", "fresh":
            _ = model.state.next()
            for await isFound in Observations({ model.state.bluesky != nil }) where isFound { break }
            model.choose(asked == "import" ? .import : .fresh)
        case "setup", "mornings", "areas":
            _ = model.state.next()
            _ = model.state.next()
            if asked == "mornings" { model.state.setTime(.morning, .init(on: true, time: model.state.times.morning.time)) }
        default: PreviewFixture.refuse("-first-run \(asked): not one of its steps")
        }
    }
}
#endif
