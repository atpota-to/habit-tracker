// This device's reminders (docs/ios/port/11-screens-home-checkin.md §7.4;
// 03-services.md §2.9): the switch's native words, and what the plan is made
// from. `src/hooks/useReminders.js#syncOnce` is the behaviour the facts keep.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct DeviceRemindersTests {
    typealias B = CheckinBench

    // MARK: The switch

    /// Every row of §7.4's table.
    @Test func theSwitchSaysWhy() {
        func row(_ e: ReminderEligibility = .ok, _ p: NotificationPermission? = .granted, on: Bool = false, pending: Bool = false,
                 asking: Bool = false, ends: Bool = false) -> ReminderRow {
            Reminders.deviceRow(eligibility: e, permission: p, on: on, pending: pending, asking: asking, endsOnSave: ends)
        }
        let kind = "Only check-ins at set times or random moments can remind you."
        let noTime = "Add a time on this device first."
        let ending = " Saving turns this check-in’s reminder off."
        #expect(row(.kind) == ReminderRow(state: "kind", description: kind))
        #expect(row(.kind, on: true, ends: true) == ReminderRow(state: "kind", description: kind + ending))
        #expect(row(.noTime, .denied) == ReminderRow(state: "no-time", description: noTime))
        #expect(row(.noTime, ends: true).description == noTime + ending)
        #expect(row(.ok, .denied, on: true) == ReminderRow(
            state: "blocked", description: "Notifications are off for this app. Allow them in Settings, then turn this on."))
        #expect(row(.ok, .notAsked) == ReminderRow(state: "permission", disabled: false,
                                                   description: "iOS will ask to allow notifications.", showPrivacy: true))
        // On, and the phone hasn't been asked: another phone's settings.
        #expect(!row(.ok, .notAsked, on: true).checked)
        #expect(row(.ok, .notAsked, asking: true) == ReminderRow(state: "turning-on", checked: true,
                                                                 description: "iOS will ask to allow notifications.", showPrivacy: true))
        #expect(row(on: true, pending: true) == ReminderRow(state: "pending", checked: true, disabled: false,
                                                            description: "Turns on when you save.", showPrivacy: true))
        #expect(row(on: true) == ReminderRow(state: "on", checked: true, disabled: false, description: "", showPrivacy: true))
        #expect(row() == ReminderRow(state: "off", disabled: false, description: "", showPrivacy: true))
        // Until the system has said, the switch holds and says nothing.
        #expect(row(.ok, nil, on: true) == ReminderRow(state: "checking", checked: true, description: "", showPrivacy: true))
    }

    @Test func whatAPressLedTo() {
        func said(_ e: ReminderEligibility = .ok, _ p: NotificationPermission, on: Bool = false, pending: Bool = false) -> String {
            Reminders.said(Reminders.deviceRow(eligibility: e, permission: p, on: on, pending: pending))
        }
        #expect(said(.ok, .granted, on: true) == "Reminders are on for this device.")
        #expect(said(.ok, .granted) == "Reminders are off for this device.")
        #expect(said(.ok, .notAsked) == "Reminders are off for this device.")
        #expect(said(.ok, .granted, on: true, pending: true) == "Turns on when you save.")
        #expect(said(.ok, .denied) == "Notifications are off for this app. Allow them in Settings, then turn this on.")
        #expect(Reminders.devicePrivacy == "Reminders are set on this device. Their times stay here.")
    }

    // MARK: What the plan is made from

    static let morning = B.checkin("morning", ["kind": "times", "count": 1], name: "Morning")
    static let evening = B.checkin("evening", ["kind": "times", "count": 1], name: "Evening")
    static let mood = B.checkin("mood", ["kind": "random", "count": 3], name: "Mood")
    static let review = B.checkin("review", ["kind": "anytime"], name: "Review")

    static func value(_ list: [CheckinDef], until: String? = nil) -> CheckinsValue {
        var value = CheckinsValue(raw: [:])
        value.checkins = list
        value.pausedUntil = until
        return value
    }

    static func reminds(_ times: String...) -> CheckinDevice { CheckinDevice(times: times, remind: true) }

    static func occurrence(_ rkey: String, finished: String? = "2026-10-18T19:40:00.000Z") -> RepoRecord {
        RepoRecord(uri: "at://did:plc:test/to.atpota.tracker.checkin/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.checkin",
                   value: finished.map { ["finishedAt": .string($0)] } ?? [:])
    }

    static func facts(_ value: CheckinsValue?, _ device: [String: CheckinDevice], loaded: Bool = true,
                      _ occurrences: [RepoRecord] = []) -> ReminderFacts? {
        ReminderFacts(checkins: value, known: true, loaded: loaded, device: device, occurrences: occurrences, timezone: "Europe/London")
    }

    @Test func onlyTheSwitchedOn() throws {
        let f = try #require(Self.facts(Self.value([Self.morning, Self.evening, Self.mood], until: "2026-10-20T00:00:00.000Z"),
                                        ["morning": B.times("07:00"), "evening": Self.reminds("20:30"), "mood": CheckinDevice(remind: true)]))
        #expect(f.schedules.map(\.checkinId) == ["evening", "mood"] && f.ended.isEmpty)
        #expect(f.schedules.allSatisfy { $0.pausedUntil == "2026-10-20T00:00:00.000Z" && $0.timezone == "Europe/London" })
    }

    /// Nothing planned is touched before the check-ins are known.
    @Test func notKnownYet() {
        #expect(ReminderFacts(checkins: nil, known: false, loaded: false, device: ["evening": Self.reminds("20:30")], occurrences: [],
                              timezone: "Europe/London") == nil)
        #expect(Self.facts(nil, [:]) == ReminderFacts())
    }

    /// Gone only once this session has read the record; one that can't remind
    /// any more is off at once.
    @Test func whatEnds() {
        let device = ["evening": Self.reminds("20:30"), "gone": Self.reminds("08:00"), "review": Self.reminds("09:00"),
                      "morning": CheckinDevice(remind: true)]
        let value = Self.value([Self.evening, Self.review, Self.morning])
        #expect(Self.facts(value, device)?.ended == ["gone", "morning", "review"])
        #expect(Self.facts(value, device, loaded: false)?.ended == ["morning", "review"])
        #expect(Self.facts(nil, device)?.ended == ["evening", "gone", "morning", "review"])
    }

    @Test func aFinishedOneIsLeftOut() throws {
        let done = [Self.occurrence("evening-2026-10-18-1"), Self.occurrence("evening-2026-10-19-1", finished: nil),
                    Self.occurrence("morning-2026-10-19-1")]
        let f = try #require(Self.facts(Self.value([Self.evening, Self.morning]), ["evening": Self.reminds("20:30")], done))
        #expect(f.finished == ["evening-2026-10-18-1"])
        let now = B.NOW
        let plan = f.plan(now: now, cal: B.london)
        #expect(plan.map(\.identifier) == (19 ... 24).map { "checkin.evening.2026-10-\($0).1" })
        #expect(plan.first?.title == "Time for your evening check-in")
        // Undone: the same evening is back.
        let open = try #require(Self.facts(Self.value([Self.evening]), ["evening": Self.reminds("20:30")]))
        #expect(open != f && open.plan(now: now, cal: B.london).first?.identifier == "checkin.evening.2026-10-18.1")
    }

    /// The facts change with whatever moves a reminder, and with nothing else.
    @Test func equalFactsMakeOnePlan() {
        let device = ["evening": Self.reminds("20:30"), "morning": B.times("07:00")]
        let before = Self.facts(Self.value([Self.evening, Self.morning]), device)
        #expect(before == Self.facts(Self.value([Self.evening, Self.mood]), device, [Self.occurrence("morning-2026-10-19-1")]))
        #expect(before != Self.facts(Self.value([B.checkin("evening", ["kind": "times", "count": 1], name: "Night")]), device))
        #expect(before != Self.facts(Self.value([B.checkin("evening", ["kind": "times", "count": 1], name: "Evening", paused: true)]), device))
        #expect(before != Self.facts(Self.value([Self.evening]), ["evening": Self.reminds("21:00")]))
    }
}
