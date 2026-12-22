// What a tracker can post on (docs/ios/port/06-utils-social.md §5.17;
// scripts/check-social-models.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ShareTriggersTests {
    static func tracker(_ substrate: String, goal: String? = nil, trigger: JSONValue? = nil) -> TrackerRef {
        var value: JSONObject = [:]
        if let goal { value["goal"] = ["type": .string(goal)] }
        if let trigger { value["share"] = ["trigger": trigger] }
        return FriendsBench.record(substrate, "t", value)
    }

    @Test("what each tracker offers, the cadence first") func triggers() {
        func values(_ substrate: String, _ goal: String? = nil) -> [ShareTrigger] {
            ShareTriggers.triggersFor(Self.tracker(substrate, goal: goal)).map(\.value)
        }
        #expect(values("number", "reach") == [.cadence, .goal, .record])
        #expect(values("number", "streak") == [.cadence, .streak])
        #expect(values("number", "limit") == [.cadence])
        #expect(values("number") == [.cadence])
        #expect(values("game", "reach") == [.cadence, .goal, .record])
        #expect(values("time", "reach") == [.cadence, .goal])
        #expect(values("time", "streak") == [.cadence, .streak])
        #expect(values("time") == [.cadence])
        #expect(values("project", "streak") == [.cadence, .goal])
        #expect(values("list", "streak") == [.cadence])
        #expect(ShareTriggers.triggersFor(Self.tracker("dataset", goal: "reach")).map(\.label) == ["As you write"])
        #expect(ShareTriggers.triggersFor(nil).map(\.label) == ["As you log"])
    }

    @Test("the stored trigger, while the tracker still offers it") func inEffect() {
        #expect(ShareTriggers.triggerFor(Self.tracker("number", goal: "streak", trigger: "streak")) == .streak)
        #expect(ShareTriggers.triggerFor(Self.tracker("number", goal: "limit", trigger: "streak")) == .cadence)
        #expect(ShareTriggers.triggerFor(Self.tracker("time", goal: "reach", trigger: "record")) == .cadence)
        #expect(ShareTriggers.triggerFor(Self.tracker("number", goal: "reach", trigger: 5)) == .cadence)
        #expect(ShareTriggers.triggerFor(nil) == .cadence)
    }

    @Test("every how many, and what it counts") func every() {
        let given: [Double?] = [0, -5, 1.9, 12, 400, .nan, nil, 365, .infinity]
        #expect(given.map(ShareTriggers.clampEvery) == [1, 1, 1, 12, 365, 1, 1, 365, 365])
        #expect(ShareTriggers.clampEvery(jsNumber(string: "12")) == 12)
        #expect(ShareTriggers.clampEvery(jsNumber(string: "x")) == 1)
        #expect(ShareTriggers.shareUnitWords("list") == ("entry", "entries"))
        #expect(ShareTriggers.shareUnitWords("dataset") == ("log", "logs"))
        #expect(ShareTriggers.shareUnitWords("time") == ("session", "sessions"))
        #expect(ShareTriggers.shareUnitWords(nil) == ("log", "logs"))
        #expect(ShareTriggers.everyText(1, substrate: "project") == "1 milestone")
        #expect(ShareTriggers.everyText(3, substrate: "number") == "3 logs")
        #expect(ShareTriggers.streakMilestonesNote == "At 7, 30, 100 days…")
    }

    @Test("every label is sentence case") func labels() {
        let all = [ShareTriggers.streak, ShareTriggers.reach, ShareTriggers.number, ShareTriggers.list, ShareTriggers.project,
                   ShareTriggers.time, ShareTriggers.timeStreak, ShareTriggers.timeReach].joined()
        #expect(all.count == 14)
        #expect(all.allSatisfy { $0.label.wholeMatch(of: /[A-Z][a-z ]+/) != nil })
    }
}
