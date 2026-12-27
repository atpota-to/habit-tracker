// Reminders: `src/utils/reminders.js` (docs/ios/port/04-utils-core.md §2.3,
// §3.11; vectors §5.7, from `scripts/check-reminders.mjs`). The bench's group
// "this browser" (`isIosLike`, `pushSupportFrom`) has no twin here; its group
// on the server's moments is `ReminderPlannerTests`' five cases. Zone names
// only: no test here reads a clock.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RemindersTests {
    typealias B = CheckinBench
    static let EVENING = B.checkin("evening", ["kind": "times", "count": 1], name: "Evening")
    static let MOOD = B.checkin("mood-sample", ["kind": "random", "count": 3, "days": [1, 2, 3, 4, 5]], name: "Mood sample")
    static let WEIGH = B.checkin("weigh-in", ["kind": "count", "count": 2, "period": "week"], name: "Weigh in")
    static let REVIEW = B.checkin("review", ["kind": "anytime"], name: "Weekend review")

    static func schedule(_ c: CheckinDef?, _ d: CheckinDevice? = B.times("20:30"), _ zone: String? = "Europe/London",
                         until: String? = nil) -> ReminderSchedule? {
        Reminders.schedule(c, device: d, timezone: zone, pausedUntil: until)
    }

    static func named(_ name: String, paused: Bool = false) -> CheckinDef {
        B.checkin("evening", ["kind": "times", "count": 1], name: name, paused: paused)
    }

    // MARK: Which check-ins can remind

    @Test func eligibility() {
        #expect(Reminders.kinds == [.times, .random])
        #expect(Reminders.eligibility(Self.EVENING, device: B.times("20:30")) == .ok)
        #expect(Reminders.eligibility(Self.EVENING, device: CheckinDevice()) == .noTime)
        #expect(Reminders.eligibility(Self.EVENING, device: B.times("nope", "25:00")) == .noTime)
        #expect(Reminders.eligibility(Self.MOOD, device: CheckinDevice()) == .ok)
        for c in [Self.WEIGH, Self.REVIEW, B.checkin("x", ["kind": "later-kind"])] {
            #expect(Reminders.eligibility(c, device: nil) == .kind)
        }
    }

    // MARK: The schedule

    @Test func setTimes() throws {
        let device = CheckinDevice(times: ["20:30", "7:00", "20:30"], window: CheckinWindow(from: "10:00", to: "20:00"), remind: true)
        let s = Self.schedule(Self.EVENING, device)
        #expect(s == ReminderSchedule(checkinId: "evening", name: "Evening", kind: "times", count: 1, times: ["07:00", "20:30"],
                                      timezone: "Europe/London"))
        let stored = try #require(TrackerJSON.decode(JSONEncoder().encode(s)).objectValue)
        #expect(stored["remind"] == nil && stored["later"] == nil && stored["checkinId"] == "evening")
        #expect(try JSONDecoder().decode(ReminderSchedule.self, from: JSONEncoder().encode(s)) == s)
    }

    @Test func randomMoments() {
        let s = Self.schedule(Self.MOOD, CheckinDevice())
        #expect(s?.window == CheckinWindow(from: "10:00", to: "20:00") && s?.times == [] && s?.days == [1, 2, 3, 4, 5])
        #expect(Self.schedule(Self.MOOD, B.window("22:00", "02:00"))?.window == CheckinWindow(from: "22:00", to: "02:00"))
    }

    @Test func pausedAndNamed() {
        let until = "2026-10-20T00:00:00.000Z"
        let s = Self.schedule(Self.named("Evening", paused: true), until: until)
        #expect(s?.paused == true && s?.pausedUntil == until)
        #expect(Self.schedule(Self.EVENING, until: "soon")?.pausedUntil == nil)
        #expect(Self.schedule(Self.named(String(repeating: "é", count: 100)))?.name.unicodeScalars.count == 64)
    }

    @Test func nothingToSchedule() {
        #expect(Self.schedule(Self.EVENING, CheckinDevice()) == nil && Self.schedule(Self.WEIGH) == nil)
        #expect(Self.schedule(B.checkin("Not OK", ["kind": "times"])) == nil)
        #expect(Self.schedule(Self.EVENING, B.times("20:30"), nil) == nil && Self.schedule(Self.EVENING, B.times("20:30"), "") == nil)
        #expect(Self.schedule(nil) == nil)
    }

    // MARK: Fingerprints

    @Test func fingerprints() {
        let a = Self.schedule(Self.EVENING)
        // Node's string.
        #expect(Reminders.fingerprint(a) == #"["evening","Evening","times",1,[],["20:30"],null,"Europe/London",false,null]"#)
        #expect(Reminders.fingerprint(a) == Reminders.fingerprint(Self.schedule(Self.EVENING)))
        for other in [Self.schedule(Self.EVENING, B.times("21:00")), Self.schedule(Self.EVENING, B.times("20:30"), "Europe/Paris"),
                      Self.schedule(Self.named("Night"))] {
            #expect(Reminders.fingerprint(a) != Reminders.fingerprint(other))
        }
        #expect(Reminders.fingerprint(nil).isEmpty)
        #expect(Reminders.sameMoments(a, Self.schedule(Self.named("Night", paused: true))))
        #expect(!Reminders.sameMoments(a, Self.schedule(Self.EVENING, B.times("21:00"))))
        #expect(!Reminders.sameMoments(a, nil) && Reminders.sameMoments(nil, nil))
    }

    // MARK: The row

    /// Everything ready, then one thing changed.
    static func row(_ change: (inout ReminderRowInput) -> Void) -> ReminderRow {
        var i = ReminderRowInput(support: "ok", eligibility: .ok, config: "configured", permission: "granted", online: true)
        change(&i)
        return Reminders.row(i)
    }

    static func expect(_ r: ReminderRow, _ state: String, checked: Bool, disabled: Bool, privacy: Bool,
                       _ at: SourceLocation = #_sourceLocation) {
        #expect(r.state == state && r.checked == checked && r.disabled == disabled && r.showPrivacy == privacy, "\(r)",
                sourceLocation: at)
    }

    @Test func everyState() {
        Self.expect(Self.row { $0.on = true }, "on", checked: true, disabled: false, privacy: true)
        Self.expect(Self.row { _ in }, "off", checked: false, disabled: false, privacy: true)
        Self.expect(Self.row { $0.permission = "default" }, "permission", checked: false, disabled: false, privacy: true)
        Self.expect(Self.row { ($0.on, $0.permission) = (true, "default") }, "permission", checked: false, disabled: false, privacy: true)
        Self.expect(Self.row { ($0.on, $0.support) = (true, "unsupported") }, "unsupported", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { $0.permission = "unsupported" }, "unsupported", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { $0.support = "ios-home-screen" }, "ios", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { ($0.support, $0.permission) = ("ios-home-screen", "unsupported") }, "ios", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { $0.eligibility = .kind }, "kind", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { $0.eligibility = .noTime }, "no-time", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { ($0.on, $0.config) = (true, "unconfigured") }, "unconfigured", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { ($0.on, $0.config) = (true, "loading") }, "checking", checked: true, disabled: true, privacy: false)
        Self.expect(Self.row { ($0.on, $0.config, $0.online) = (true, "unknown", false) }, "offline", checked: true, disabled: true, privacy: false)
        Self.expect(Self.row { $0.config = "unknown" }, "unreachable", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { ($0.on, $0.permission) = (true, "denied") }, "blocked", checked: false, disabled: true, privacy: false)
        Self.expect(Self.row { $0.busy = "on" }, "turning-on", checked: true, disabled: true, privacy: true)
        Self.expect(Self.row { ($0.on, $0.busy) = (true, "off") }, "turning-off", checked: false, disabled: true, privacy: true)
        Self.expect(Self.row { ($0.on, $0.online) = (true, false) }, "offline", checked: true, disabled: true, privacy: false)
        Self.expect(Self.row { ($0.on, $0.pending) = (true, true) }, "pending", checked: true, disabled: false, privacy: true)
    }

    @Test func theFirstReasonWins() {
        #expect(Self.row { ($0.support, $0.config, $0.permission) = ("unsupported", "unconfigured", "denied") }.state == "unsupported")
        #expect(Self.row { ($0.support, $0.eligibility) = ("ios-home-screen", .kind) }.state == "ios")
        #expect(Self.row { ($0.eligibility, $0.config) = (.kind, "unconfigured") }.state == "kind")
        #expect(Self.row { ($0.config, $0.permission) = ("unconfigured", "denied") }.state == "unconfigured")
        #expect(Self.row { ($0.permission, $0.online) = ("denied", false) }.state == "blocked")
        #expect(Reminders.row(ReminderRowInput()).disabled)
    }

    @Test func whatTheRowSays() {
        #expect(Self.row { ($0.on, $0.eligibility, $0.endsOnSave) = (true, .kind, true) }.description
            == "Only check-ins at set times or random moments can remind you. Saving turns this check-in’s reminder off.")
        #expect(Self.row { ($0.on, $0.eligibility, $0.endsOnSave) = (true, .noTime, true) }.description
            == "Add a time on this device first. Saving turns this check-in’s reminder off.")
        #expect(Self.row { $0.eligibility = .kind }.description == Reminders.copy["kind"])
        #expect(Self.row { $0.endsOnSave = true }.description.isEmpty)
        #expect(Self.row { $0.config = "unconfigured" }.description.contains("open the app"))
        #expect(Self.row { $0.permission = "default" }.description == Reminders.copy["permission"])
        #expect(Self.row { $0.on = true }.description.isEmpty && Self.row { _ in }.description.isEmpty)
    }

    // MARK: The words

    @Test func copy() throws {
        let privacy = [Reminders.privacy(kind: .times), Reminders.privacy(kind: .random), Reminders.privacyLineReminding]
        #expect(Reminders.copy.count == 14 && Reminders.label == "Remind me on this device")
        for line in [Reminders.label] + privacy + Reminders.copy.values {
            #expect(!line.contains("—") && !line.contains("!"), "\(line)")
            for sentence in line.components(separatedBy: ". ") {
                let words = sentence.split(separator: " ")
                #expect(words.first?.first?.isUppercase == true && !words.dropFirst().contains { $0.first?.isUppercase == true }, "\(line)")
            }
            for jargon in ["PDS", "substrate", "VAPID", "endpoint", "push service"] {
                #expect(line.range(of: jargon, options: .caseInsensitive) == nil, "\(line)")
            }
        }
        for line in privacy { #expect(line.filter { $0 == "." }.count == 1 && line.hasSuffix("."), "\(line)") }
        #expect(privacy[0] == "Reminders send this check-in’s times and time zone to this app’s server, not to your public records.")
        #expect(privacy[1].contains("window") && privacy[2].contains("not the times"))
        #expect(try #require(Reminders.copy["ios"]).hasPrefix("Add the app to your home screen first"))
    }

    @Test func theLinkOpensTheCheckin() {
        #expect(Reminders.deepLink("evening") == "/check-in/evening" && Reminders.notificationThread("evening") == "checkin-evening")
    }

    // MARK: The device

    @Test func deviceReminds() {
        #expect(Reminders.deviceReminds(["evening": CheckinDevice(times: ["20:30"], remind: true)]))
        #expect(!Reminders.deviceReminds(["evening": B.times("20:30"), "mood": CheckinDevice(remind: false)]))
        #expect(!Reminders.deviceReminds([:]))
    }
}
