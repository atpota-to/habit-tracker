// The reminders switch on a check-in's setup
// (docs/ios/port/11-screens-home-checkin.md §7.4;
// `src/hooks/useReminders.js#useCheckinReminder`): what a press does now, what
// waits for Save, and what Save, Discard and an undone edit do with it.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ReminderSwitchTests {
    typealias B = CheckinBench
    static let evening = B.checkin("evening", ["kind": "times", "count": 1], name: "Evening")

    /// A setup page over one check-in, as the app drives it.
    struct Page {
        var checkin: CheckinDef?
        var device: CheckinDevice
        var draft: CheckinDraft
        var isNew = false
        var permission: NotificationPermission? = .granted
        var state = ReminderSwitch()

        init(_ checkin: CheckinDef?, _ device: CheckinDevice = B.times("20:30"), permission: NotificationPermission? = .granted) {
            self.checkin = checkin
            self.device = device
            self.permission = permission
            isNew = checkin == nil
            draft = CheckinSetup.draftFrom(checkin, device: device, suggest: "20:30")
            read()
        }

        mutating func read(saving: Bool = false) {
            follow(state.update(.init(checkin: checkin, device: device, draft: draft, isNew: isNew, saving: saving,
                                      permission: permission, timezone: "Europe/London")))
        }

        /// A press, and the system's answer where it asks.
        mutating func press(_ on: Bool, answer: NotificationPermission = .granted) {
            let step = state.press(on)
            guard step == .ask else { return follow(step) }
            #expect(state.row.state == "turning-on" && state.row.checked)
            permission = answer
            follow(state.answered(answer))
            read()
        }

        private mutating func follow(_ step: ReminderSwitch.Step?) {
            guard case .set(let on)? = step else { return }
            device.remind = on
            read()
        }
    }

    @Test func onAndOff() {
        var page = Page(Self.evening)
        #expect(page.state.row.state == "off")
        page.press(true)
        #expect(page.state.row.state == "on" && page.device.remind == true && page.state.wanted == nil)
        page.press(false)
        #expect(page.state.row.state == "off" && page.device.remind == false)
    }

    @Test func theSystemAsksOnce() {
        var page = Page(Self.evening, permission: .notAsked)
        #expect(page.state.row.state == "permission")
        page.press(true)
        #expect(page.state.row.state == "on" && page.device.remind == true)

        var refused = Page(Self.evening, permission: .notAsked)
        refused.press(true, answer: .denied)
        #expect(refused.state.row.state == "blocked" && refused.device.remind != true)
        // A press does nothing then.
        #expect(refused.state.press(true) == nil)

        // Put away without an answer.
        var unanswered = Page(Self.evening, permission: .notAsked)
        unanswered.press(true, answer: .notAsked)
        #expect(unanswered.state.row.state == "permission" && unanswered.device.remind != true)
    }

    /// Edited to another time, it waits; a new name moves nothing.
    @Test func anotherTimeWaitsForSave() {
        var page = Page(Self.evening)
        page.draft.name = "Night"
        page.read()
        page.press(true)
        #expect(page.device.remind == true)
        page.press(false)

        page.draft.times = ["21:00"]
        page.read()
        page.press(true)
        #expect(page.state.row.state == "pending" && page.device.remind != true && page.state.wanted == true)
        // Changed back before saving: it is on at once.
        page.draft.times = ["20:30"]
        page.read()
        #expect(page.state.row.state == "on" && page.device.remind == true && page.state.wanted == nil)
    }

    @Test func aWaitingChoiceIsDropped() {
        var page = Page(Self.evening)
        page.draft.times = ["21:00"]
        page.read()
        page.press(true)
        page.press(false)
        #expect(page.state.row.state == "off" && page.state.wanted == nil && page.device.remind != true)
        page.press(true)
        page.draft = CheckinSetup.draftFrom(Self.evening, device: page.device, suggest: "20:30")
        page.state.discard()
        page.read()
        #expect(page.state.row.state == "off" && page.device.remind != true)
    }

    /// A new one is on, or left off, with its Save.
    @Test func aNewOne() {
        var page = Page(nil, CheckinDevice())
        #expect(page.state.row.state == "off")
        #expect(page.state.saved() == nil)
        page.press(true)
        #expect(page.state.row.state == "pending")
        page.press(false)
        #expect(page.state.row.state == "off" && page.state.wanted == false && page.state.saved() == nil)
        page.press(true)
        page.read(saving: true)
        #expect(page.state.row.state == "pending" && page.state.saved() == true)
    }

    /// While it saves nothing is turned on by itself: Save does that.
    @Test func savingDecides() {
        var page = Page(Self.evening)
        page.draft.times = ["21:00"]
        page.read()
        page.press(true)
        page.device.times = ["21:00"]
        page.read(saving: true)
        #expect(page.state.wanted == true && page.device.remind != true)
        #expect(page.state.saved() == true && page.state.wanted == nil)

        var on = Page(Self.evening, CheckinDevice(times: ["20:30"], remind: true))
        #expect(on.state.saved() == true)
        on.press(false)
        #expect(on.device.remind == false && on.state.saved() == nil)
    }

    /// Edited to a kind that can't remind, over one that does.
    @Test func savingEndsIt() {
        var page = Page(Self.evening, CheckinDevice(times: ["20:30"], remind: true))
        page.draft.kind = "count"
        page.read()
        #expect(page.state.row.state == "kind" && page.state.row.description.hasSuffix("Saving turns this check-in’s reminder off."))
        page.draft.kind = "times"
        page.draft.times = [""]
        page.read()
        #expect(page.state.row.description == "Add a time on this device first. Saving turns this check-in’s reminder off.")
        // One that wasn't on has nothing to lose.
        var off = Page(Self.evening)
        off.draft.kind = "anytime"
        off.read()
        #expect(off.state.row.description == "Only check-ins at set times or random moments can remind you.")
    }

    /// Before the page has said anything, or the system.
    @Test func nothingToPress() {
        var bare = ReminderSwitch()
        #expect(bare.press(true) == nil && bare.row.disabled)
        var page = Page(Self.evening, permission: nil)
        #expect(page.state.row.state == "checking" && page.state.press(true) == nil)
    }
}
