// The records the app writes, as a person and as a group: check 12 of
// `scripts/check-atgroups.mjs`, and the cuts node makes.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupRecordsTests {
    private typealias B = AtGroupsBench
    private static let now = B.at("2026-12-01T00:00:00Z")

    @Test func records() {
        #expect(AtGroups.confirmationRecord(now: Self.now) == ["$type": "org.atgrp.confirmation", "createdAt": "2026-12-01T00:00:00.000Z"])
        #expect(AtGroups.membershipRecord(roles: ["admin", "Bad Role"], createdAt: "2026-12-01T00:00:00Z")
            == ["$type": "org.atgrp.membership", "roles": ["member", "admin"], "createdAt": "2026-12-01T00:00:00Z"])
        #expect(AtGroups.inviteRecord(message: "  ", now: Self.now) == ["$type": "org.atgrp.invite", "createdAt": "2026-12-01T00:00:00.000Z"])
        let prev = AtGroupProfile.About(displayName: "Crew", website: "https://x.test", avatar: ["ref": ["$link": "bafy"]])
        #expect(AtGroups.aboutRecord(prev, AtGroupAboutPatch(description: "", website: ""))
            == ["$type": "org.atgrp.about", "displayName": "Crew", "avatar": ["ref": ["$link": "bafy"]]])
        #expect(AtGroups.configRecord(.open) == ["$type": "org.atgrp.config", "joinPolicy": "open"])
        #expect(AtGroupPolicy.trackerSpace.json
            == ["$type": "org.atgrp.policy", "grants": [["role": "member", "read": true, "write": true]]])
    }

    @Test func oddRecords() {
        #expect(AtGroups.membershipRecord(roles: ["pacer", "member", "pacer", "ab"], createdAt: "c")["roles"] == ["member", "pacer"])
        let long = AtGroups.inviteRecord(message: " " + String(repeating: "m", count: 2100), expiresAt: "2027-01-01T00:00:00Z", now: Self.now)
        #expect(long["message"]?.stringValue?.count == 2000 && long["expiresAt"] == "2027-01-01T00:00:00Z")
        let prev = AtGroupProfile.About(displayName: "Crew", description: "D", website: "https://x.test", avatar: ["a": 1])
        #expect(AtGroups.aboutRecord(prev, AtGroupAboutPatch(displayName: " New ", avatar: ["b": 2]))
            == ["$type": "org.atgrp.about", "displayName": "New", "description": "D", "website": "https://x.test", "avatar": ["b": 2]])
        #expect(AtGroups.aboutRecord(nil, AtGroupAboutPatch()) == ["$type": "org.atgrp.about", "displayName": ""])
    }

    /// What another app put beside the fields this one knows (C-299). A field
    /// it does know is its own to change or clear, whatever is among them.
    @Test func whatItDoesntKnow() {
        let others: JSONObject = ["later": ["a": 1], "$type": "x", "title": "Old", "displayName": "Old", "roles": ["x"], "joinPolicy": "open"]
        #expect(AtGroups.ruleRecord(AtGroupRuleDraft(title: "New"), others: ["later": 1]) == ["$type": "org.atgrp.rule", "title": "New", "text": "", "later": 1])
        #expect(AtGroups.roleRecord(AtGroupRoleDraft(displayName: "New"), others: others)["displayName"] == "New")
        #expect(AtGroups.membershipRecord(roles: [], createdAt: "c", others: others)["roles"] == ["member"])
        #expect(AtGroups.configRecord(.invite, others: others)["joinPolicy"] == "invite" && AtGroups.configRecord(.invite, others: others)["$type"] == "org.atgrp.config")
        var about = AtGroupProfile.About(read: ["$type": "org.atgrp.about", "displayName": "Crew", "description": "D", "avatar": ["a": 1], "later": ["a": 1]])
        #expect(about.others == ["later": ["a": 1]])
        #expect(AtGroups.aboutRecord(about, AtGroupAboutPatch(description: ""))
            == ["$type": "org.atgrp.about", "displayName": "Crew", "avatar": ["a": 1], "later": ["a": 1]])
        about.others = [:]
        #expect(about == AtGroupProfile.About(displayName: "Crew", description: "D", avatar: ["a": 1]))
    }

    @Test func roleRecord() {
        let r = AtGroups.roleRecord(AtGroupRoleDraft(
            displayName: String(repeating: "n", count: 70), description: String(repeating: "d", count: 2100), isDefault: true,
            capabilities: [.spaces, .admin], other: (0..<120).map { "p:\($0)" }, canAssign: ["pacer", "pacer", "No"]))
        #expect(r["displayName"]?.stringValue?.count == 64 && r["description"]?.stringValue?.count == 2000 && r["default"] == true)
        #expect(r["permissions"]?.arrayValue?.count == 100)
        #expect(r["permissions"]?.arrayValue?.prefix(3) == ["include:org.atgrp.authManageAdmin", "space:*?manage=create&manage=delete", "p:0"])
        #expect(r["canAssign"] == ["pacer"])
        #expect(AtGroups.roleRecord(AtGroupRoleDraft()) == ["$type": "org.atgrp.role", "permissions": [], "canAssign": []])
        #expect(AtGroups.roleRecord(AtGroupRoleDraft(canAssign: ["member", "*"]))["canAssign"] == ["*"])
    }

    @Test func ruleRecord() {
        #expect(AtGroups.ruleRecord(AtGroupRuleDraft(title: "Be kind", text: "", order: 2))
            == ["$type": "org.atgrp.rule", "title": "Be kind", "text": "", "order": 2])
        #expect(AtGroups.ruleRecord(AtGroupRuleDraft(title: "x", order: -1)) == ["$type": "org.atgrp.rule", "title": "x", "text": ""])
        let long = AtGroups.ruleRecord(AtGroupRuleDraft(title: String(repeating: "t", count: 70), text: String(repeating: "t", count: 2100)))
        #expect(long["title"]?.stringValue?.count == 64 && long["text"]?.stringValue?.count == 2000)
    }
}
