// New tracker with some of it filled in, for a screenshot or a test, which
// can't get to its later steps without pressing through the first ones:
//
//     -route /trackers/new/details -new-tracker "amount:Run"
//
// A kind, its sport after a slash, its name after a colon, then what to do on
// the step the route asks for:
//
//     -new-tracker "workout/run"              a workout, its sport chosen
//     -new-tracker "amount:Run;unit=km;color=brick;goal"
//     -new-tracker "count:;press"             Next, stopped for want of a name
//     -new-tracker ";search=run"              ideas found on the first step
//     -new-tracker ";search=drink water;shape"    Shape it pressed, with -intelligence
//     -new-tracker "count:Meals;space"        A private space chosen
//     -new-tracker "health/steps;copy"        From Apple Health, copied in
//     -new-tracker "count:Naps;who=unlisted"  Who can see it answered, which a
//                                             health one waits for (D-35)
//     -new-tracker "workout/run;heart=public" its heart rate's answered
//     -new-tracker "amount:Run;leave"         "Leave without making Run?"
//     -new-tracker "count:Glasses;emoji=🥛"   its emoji picked
//     -new-tracker "count:Glasses;emoji="     named, and no emoji yet: Next
//                                             reads "Pick an emoji" (D-36)
//
// A named one with no `emoji` part takes the emoji its name or its kind stands
// in as, so the later steps can be opened as they could before D-36.

#if DEBUG
import Foundation
import TrackerKit

@MainActor enum PreviewNewTracker {
    /// What this launch asks for; nil for New tracker as it opens.
    static var asked: String? {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.firstIndex(of: "-new-tracker").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    }

    /// Fills in the draft, then opens the step.
    static func answer(_ model: NewTrackerViewModel, opening step: NewTrackerStep) {
        guard let asked else { return }
        let parts = asked.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        let head = parts[0].split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let kind = head[0].split(separator: "/").map(String.init)
        if let id = kind.first.flatMap(KindID.init(rawValue:)) { model.pickKind(id) }
        if kind.count > 1, model.draft.health != nil {
            model.draft = TrackerForm.pickHealth(model.draft, kind[1], viewer: model.tools.store.unitsViewer)
        } else if kind.count > 1 {
            model.pickSport(kind[1])
        }
        if head.count > 1 { model.draft.name = head[1] }
        for part in parts.dropFirst() {
            let pair = part.split(separator: "=", maxSplits: 1).map(String.init), value = pair.count > 1 ? pair[1] : ""
            switch pair.first {
            case "unit": model.draft.config.unit = value
            case "color": model.draft.color = value
            case "goal": model.draft = Drafts.withDefaultGoal(model.draft)
            case "search": model.query = value
            case "space": model.choose(.space)
            case "who": model.choose(value == "public" ? .public : .unlisted)
            case "heart":
                model.draft.config.fields = model.draft.config.fields?.map { row in
                    row.undecided ? TrackerForm.withColumnVisibility(row, FieldVisibility(rawValue: value) ?? .unlisted) : row
                }
            case "copy": model.draft.health?.destination = .tracker
            case "emoji": model.draft.icon = value
            default: break
            }
        }
        let isAsked = parts.dropFirst().contains { $0 == "emoji" || $0.hasPrefix("emoji=") }
        if !isAsked, !JSText.trim(model.draft.name).isEmpty, TrackerGlyph.emoji(of: model.draft.icon).isEmpty {
            model.draft.icon = DetailsMark.sampleEmoji(model.draft, isSettings: false)
        }
        model.make(.open(step))
        if parts.contains("press") { model.press() }
        if parts.contains("shape") { model.shape { model.make($0) } }
    }

    /// Asks the question on the way out, once the page is up.
    static func leave(_ router: AppRouter) async {
        guard asked?.hasSuffix(";leave") == true, (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
        router.goBack()
    }
}
#endif
