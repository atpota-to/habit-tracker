// New group's own-group form, against `NewAtGroupForm.jsx` and `NewGroup.jsx`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct NewAtGroupStateTests {
    private static let domain = "canopy.test"

    private func filled(_ name: String = "Morning Run Crew") -> NewAtGroupState {
        var s = NewAtGroupState()
        s.edit(name: name)
        return s
    }

    @Test func address() {
        var s = filled("Morning Run")
        #expect(s.address == "morning-run")
        s.edit(name: "Morning Run Crew")
        #expect(s.address == "morning-run-crew", "it follows the name")
        #expect(s.addressHint(domain: Self.domain) == "Its handle: morning-run-crew.canopy.test")
        s.edit(address: "Crew")
        s.edit(name: "Evening Run")
        #expect(s.address == "crew", "until it is changed, and in small letters")
        s.edit(address: "")
        s.edit(name: "Evening Runs")
        #expect(s.address == "" && s.addressHint(domain: Self.domain) == "Its handle: name.canopy.test")
        #expect(s.addressHint(domain: "") == nil)
        #expect(NewAtGroupState.domain(of: [".canopy.test", "other.test"]) == "canopy.test")
        #expect(NewAtGroupState.domain(of: ["canopy.test"]) == "canopy.test" && NewAtGroupState.domain(of: []) == "")
    }

    @Test func making() {
        var s = filled("  " + String(repeating: "n", count: 70))
        s.edit(address: " crew ")
        s.edit(description: " Early miles. ")
        s.pick(.open)
        s.setPublic(false)
        let plan = NewAtGroupState.Plan(address: "crew", domain: Self.domain, name: String(repeating: "n", count: 64), description: "Early miles.",
                                        joinPolicy: .open, isPublic: false)
        #expect(s.create(domain: Self.domain, online: true) == .create(plan))
        #expect(plan.handle == "crew.canopy.test" && s.busy)
        #expect(s.create(domain: Self.domain, online: true) == .ignored, "once at a time")
        s.edit(name: "Changed meanwhile")
        #expect(s.landed(.made(did: "did:plc:new")) == .made(did: "did:plc:new", handle: "crew.canopy.test", toast: "\(plan.name) is made."),
                "what was sent, not what is typed now")
        #expect(!s.busy && !s.hasDraft)
    }

    @Test func starts() {
        let s = NewAtGroupState()
        #expect(s.joinPolicy == .approval && s.isPublic && !s.hasDraft && s.why(online: true) == "")
        #expect(s.buttonLabel == "Make the group" && filled(" Crew ").buttonLabel == "Make Crew")
        #expect(s.publicNote == "Even people who aren’t in it, in any app.")
        var closed = s
        closed.setPublic(false)
        #expect(closed.publicNote == "Only its members see them." && !closed.hasDraft)
    }

    @Test func problems() {
        var s = NewAtGroupState()
        #expect(s.nameError == nil && s.addressError == nil, "not before Make was pressed")
        #expect(s.create(domain: Self.domain, online: true) == .fix(.name) && !s.busy)
        #expect(s.nameError == "Give the circle a name." && s.addressError == "Give the group an address.")
        #expect(s.why(online: true) == "Give the circle a name.")
        s.edit(name: "日本")
        #expect(s.create(domain: Self.domain, online: true) == .fix(.address), "a name that makes no address")
        #expect(s.why(online: true) == "Give the group an address.")
        s.edit(address: "ab")
        #expect(s.why(online: true) == "At least 3 letters or numbers.")
        s.edit(address: "abc")
        #expect(s.why(online: true) == "" && s.addressError == nil)
        #expect(s.why(online: false) == "You’re offline. Making a circle needs a connection.")
        #expect(s.create(domain: Self.domain, online: false) == .ignored && !s.busy)
    }

    @Test func refusals() {
        for (code, field) in [("HandleTaken", .address), ("InvalidHandle", .address), ("NameNotAllowed", .name),
                              ("RateLimitExceeded", nil), ("NotAllowed", nil), (nil, nil)] as [(String?, NewAtGroupState.Field?)] {
            var s = filled()
            _ = s.create(domain: Self.domain, online: true)
            #expect(s.landed(.refused("Why.", code: code)) == .refused(field))
            #expect(s.why(online: true) == "Why." && !s.busy && s.hasDraft)
            #expect(s.why(online: false) == "You’re offline. Making a circle needs a connection.")
            s.pick(.invite)
            #expect(s.why(online: true) == "", "an edit answers it")
        }
        var s = filled()
        _ = s.create(domain: Self.domain, online: true)
        #expect(s.landed(.refused("", code: nil)) == .refused(nil) && s.refusal == "Couldn’t start the group.")
        _ = s.create(domain: Self.domain, online: true)
        #expect(s.landed(.stale) == .nothing && !s.busy)
    }

    @Test func leaving() {
        var s = NewAtGroupState()
        s.edit(description: "  ")
        #expect(!s.hasDraft)
        s.edit(description: "Early miles.")
        #expect(s.hasDraft && filled().hasDraft)
        #expect(filled("Crew").leaveTitle == NewChallengeState.leaveTitle("Crew"))
        #expect(NewAtGroupState.note(host: "canopy.test") == "It lives on canopy.test. What’s in it is for its members.")
        #expect(NewAtGroupState.note(host: nil) == "What’s in it is for its members." && NewAtGroupState.note(host: "") == NewAtGroupState.note(host: nil))
    }
}
