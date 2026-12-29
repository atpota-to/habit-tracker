// A new challenge part way, for screenshots (docs/ios/port/
// 13-screens-social-you.md §8): the launch argument fills in the draft and
// opens a step, which no link can.
//
//     -new-challenge "rules;tracker=Run;win=most;name=Autumn kilometres;press"
//
// The step, or `made`; then what is picked on the way. `press` presses the
// button once there, to show what is missing. `group` names a new group, and
// `among` picks one you're in by its name, once it has been read.

#if DEBUG
import Foundation
import TrackerKit

@MainActor enum PreviewNewChallenge {
    static func answer(_ model: NewChallengeModel, now: Date) {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-new-challenge"), arguments.indices.contains(at + 1), model.draft.source == nil else { return }
        let parts = arguments[at + 1].split(separator: ";").map(String.init)
        guard let among = parts.first(where: { $0.hasPrefix("among=") })?.dropFirst(6) else { return fill(model, parts, now) }
        Task {
            for _ in 0 ..< 100 where !model.groups.contains(where: { $0.label == among }) { try? await Task.sleep(for: .milliseconds(100)) }
            fill(model, parts, now)
        }
    }

    private static func fill(_ model: NewChallengeModel, _ parts: [String], _ now: Date) {
        let step = parts.first ?? ""
        for part in parts.dropFirst() {
            let pair = part.split(separator: "=", maxSplits: 1).map(String.init), value = pair.count > 1 ? pair[1] : ""
            switch pair[0] {
            case "tracker":
                model.edit(.source(.tracker))
                if let tracker = model.sources.first(where: { $0.value["name"]?.stringValue == value }) { model.edit(.tracker(tracker.uri)) }
            case "kind":
                model.edit(.source(.scratch))
                model.edit(.kind(value))
            case "unit": model.edit(.unit(value))
            case "win": model.edit(.win(value))
            case "target": model.edit(.target(value))
            case "name": model.edit(.name(value))
            case "group":
                model.edit(.where(.group))
                model.edit(.groupName(value))
            case "among":
                model.edit(.where(.group))
                if let group = model.groups.first(where: { $0.label == value }) { model.edit(.group(group.value)) }
            default: break
            }
        }
        let steps = DraftStep.allCases, last = steps.firstIndex { $0.rawValue == step } ?? (step == "made" ? steps.count : 0)
        for _ in 0 ..< last { if model.submit(now: now) == .create { Task { await model.create() } } }
        if parts.contains("press") { _ = model.submit(now: now) }
    }
}
#endif
