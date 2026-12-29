// Who reads and writes in a group's spaces: check 22 of
// `scripts/check-atgroups.mjs`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupPolicyTests {
    @Test func policies() {
        let meta = AtGroupPolicy(json: ["$type": "org.atgrp.policy", "grants": [["role": "member", "read": true]]]).with(publicRead: false)
        #expect(meta.json == ["$type": "org.atgrp.policy", "grants": [["role": "member", "read": true]], "publicRead": false])
        #expect(!meta.publicRead && meta.with(publicRead: true).publicRead)
        let tracker = AtGroupPolicy(json: ["$type": "org.atgrp.policy", "grants": [
            ["role": "member", "read": true, "write": true],
            ["role": "admin", "read": true, "write": true, "permissions": ["space:*?manage=update"]],
        ]])
        #expect(tracker.rolesTakingPart == ["member", "admin"])
        let next = tracker.with(rolesTakingPart: ["pacer"])
        #expect(next.json["grants"] == [
            ["role": "admin", "read": false, "write": false, "permissions": ["space:*?manage=update"]],
            ["role": "pacer", "read": true, "write": true],
        ], "member drops; admin keeps its permissions")
        #expect(next.rolesTakingPart == ["pacer"])
    }

    /// Only the roles put in or taken out are changed: the rest of the grants
    /// are as they were, in what they allow and in their order.
    @Test func onlyWhatWasPicked() {
        let reads: JSONValue = ["role": "coach", "read": true, "write": false], nobody: JSONValue = ["read": true]
        let member: JSONValue = ["role": "member", "read": true, "write": true]
        let now = AtGroupPolicy(json: ["$type": .string(AtGrp.policy), "grants": [reads, nobody, member]])
        #expect(now.with(rolesTakingPart: ["member", "admin"]).json["grants"] == [reads, nobody, member, ["role": "admin", "read": true, "write": true]])
        #expect(now.with(rolesTakingPart: ["member", "coach"]).json["grants"] == [["role": "coach", "read": true, "write": true], nobody, member])
        // Shown without `member`, which was let in since, and with `pacer`, which was taken out.
        #expect(now.with(rolesTakingPart: ["pacer", "admin"], from: ["pacer"]).json["grants"] == [reads, nobody, member, ["role": "admin", "read": true, "write": true]])
        #expect(now.with(rolesTakingPart: ["member"], from: ["member"]).json == now.json)
    }

    @Test func keepsWhatItDoesntRead() {
        let odd = AtGroupPolicy(json: ["$type": "x", "publicRead": true, "other": 1, "grants": [
            ["role": "member", "read": true, "write": true, "note": "n"], ["role": "admin", "read": false, "write": false, "permissions": []],
        ]])
        #expect(odd.with(rolesTakingPart: ["member", "admin"]).json == [
            "$type": "org.atgrp.policy", "publicRead": true, "other": 1, "grants": [
                ["role": "member", "read": true, "write": true, "note": "n"],
                ["role": "admin", "read": true, "write": true, "permissions": []],
            ],
        ])
        let half = AtGroupPolicy(json: ["grants": [["role": "a", "read": true], ["role": "b", "read": true, "write": true]]])
        #expect(half.rolesTakingPart == ["b"], "reading alone isn't taking part")
        // The web writes a role named twice twice.
        #expect(AtGroupPolicy.empty.with(rolesTakingPart: ["pacer", "pacer"]).rolesTakingPart == ["pacer"])
        #expect(AtGroupPolicy.trackerSpace.rolesTakingPart == ["member"] && !AtGroupPolicy.trackerSpace.publicRead)
    }
}
