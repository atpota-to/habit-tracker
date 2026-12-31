// Making a private group step by step (docs/ios/port/06-utils-social.md §5.16;
// scripts/check-spaces.mjs), with fakes that log and fail on cue.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SpacesCreateTests {
    struct Refused: Error {}

    /// Logs each step, and throws at the one `fail` names (`space`, a DID or
    /// `name`).
    actor Steps: GroupStepOps {
        let fail: String?
        let made: String?
        private(set) var log: [String] = []

        init(fail: String? = nil, made: String? = "at:space/did:plc:me/g/1") {
            self.fail = fail
            self.made = made
        }

        private func step(_ name: String) throws {
            log.append(name)
            if fail == name { throw Refused() }
        }
        func createSpace() async throws -> String? {
            try step("space")
            return made
        }
        func putMember(_ uri: String, _ did: String) async throws { try step(did) }
        func writeName(_ uri: String) async throws { try step("name") }
    }

    let plan = GroupPlan(owner: "me", members: ["a", "b", "me", "a"], name: "Crew")

    func run(_ fail: String?, from: GroupStepsResult? = nil) async -> (GroupStepsResult, [String]) {
        let ops = Steps(fail: fail)
        let result = await SpacesCreate.runGroupSteps(plan, resume: from, ops: ops)
        return (result, await ops.log)
    }

    @Test("everyone once, you first") func members() {
        #expect(SpacesCreate.groupMembersToAdd(owner: "me", members: ["a", "b", "me", "a", nil]) == ["me", "a", "b"])
        #expect(SpacesCreate.groupMembersToAdd(owner: nil, members: ["", "a"]) == ["a"])
    }

    @Test("each step, and where it stopped") func steps() async {
        let (done, doneLog) = await run(nil)
        #expect(done.failed == nil)
        #expect(done.uri == "at:space/did:plc:me/g/1")
        #expect(done.named)
        #expect(done.pending.isEmpty)
        #expect(done.error == nil)
        #expect(doneLog == ["space", "me", "a", "b", "name"])

        let (space, spaceLog) = await run("space")
        #expect(space.failed == .space)
        #expect(space.uri == nil)
        #expect(space.pending == ["me", "a", "b"])
        #expect(space.error is Refused)
        #expect(spaceLog == ["space"])

        let (member, _) = await run("b")
        #expect(member.failed == .members)
        #expect(member.uri == "at:space/did:plc:me/g/1")
        #expect(member.pending == ["b"])
        #expect(!member.named)

        let (name, _) = await run("name")
        #expect(name.failed == .name)
        #expect(name.pending.isEmpty)
        #expect(!name.named)
    }

    @Test("carrying on does only what is left: no second space, nobody twice") func resuming() async {
        let (member, _) = await run("b")
        let (resumed, log) = await run(nil, from: member)
        #expect(log == ["b", "name"])
        #expect(resumed.failed == nil)
        #expect(resumed.named)
        #expect(resumed.error == nil)

        let (name, _) = await run("name")
        #expect(await run(nil, from: name).1 == ["name"])

        let (again, _) = await run("b", from: member)
        #expect(again.failed == .members)
        #expect(again.uri == "at:space/did:plc:me/g/1")
        #expect(again.pending == ["b"])
    }

    @Test("an answer with no address isn't made, and no name writes none") func edges() async {
        for made in [nil, ""] {
            let ops = Steps(made: made)
            let out = await SpacesCreate.runGroupSteps(plan, resume: nil, ops: ops)
            #expect(out.failed == .space)
            #expect(out.uri == nil)
            #expect(out.error == nil)
            #expect(await ops.log == ["space"])
        }
        let ops = Steps()
        let out = await SpacesCreate.runGroupSteps(GroupPlan(owner: "me", name: "  "), resume: nil, ops: ops)
        #expect(out.failed == nil)
        #expect(!out.named)
        #expect(await ops.log == ["space", "me"])
    }
}
