import Foundation
import Testing
@testable import TrackerKit

/// 04 §5.7: utils/reminders.js, from scripts/check-reminders.mjs, then every
/// row of `js-reminders.json` (time-setup-reminders.mjs).
@Suite struct RemindersTests {
    typealias R = Reminders
    typealias F = JSSetupFixture

    static let tz = "Europe/London"
    static let evening = CheckinDef(raw: ["id": "evening", "name": "Evening", "trackers": [], "schedule": ["kind": "times", "count": 1]])
    static let mood = CheckinDef(raw: ["id": "mood-sample", "name": "Mood sample", "trackers": [],
                                       "schedule": ["kind": "random", "count": 3, "days": [1, 2, 3, 4, 5]]])
    static let weigh = CheckinDef(raw: ["id": "weigh-in", "name": "Weigh in", "trackers": [], "schedule": ["kind": "count", "count": 2, "period": "week"]])
    static let review = CheckinDef(raw: ["id": "review", "name": "Weekend review", "trackers": [], "schedule": ["kind": "anytime"]])

    static func with(_ c: CheckinDef, _ changes: JSONObject) -> CheckinDef {
        var raw = c.raw
        raw.merge(changes) { _, new in new }
        return CheckinDef(raw: raw)
    }

    static func times(_ t: [String]) -> CheckinDevice {
        CheckinDevice(times: t)
    }

    // MARK: - Which check-ins can remind

    @Test func whichCheckinsCanRemind() {
        #expect(R.kinds == [.times, .random])
        #expect(R.eligibility(Self.evening, device: Self.times(["20:30"])) == .ok)
        #expect(R.eligibility(Self.evening, device: CheckinDevice()) == .noTime)
        #expect(R.eligibility(Self.evening, device: Self.times(["nope", "25:00"])) == .noTime)
        #expect(R.eligibility(Self.mood, device: CheckinDevice()) == .ok)
        #expect(R.eligibility(Self.weigh, device: CheckinDevice()) == .kind)
        #expect(R.eligibility(Self.review, device: CheckinDevice()) == .kind)
        #expect(R.eligibility(CheckinDef(raw: ["id": "x", "schedule": ["kind": "later-kind"]]), device: CheckinDevice()) == .kind)
    }

    // MARK: - The schedule a device sends

    @Test func theScheduleADeviceSends() throws {
        let device = CheckinDevice(times: ["20:30", "7:00", "20:30"], window: CheckinWindow(from: "10:00", to: "20:00"), remind: true)
        let s = try #require(R.schedule(Self.evening, device: device, timezone: Self.tz))
        #expect(s == ReminderSchedule(checkinId: "evening", name: "Evening", kind: "times", count: 1, days: [], times: ["07:00", "20:30"],
                                      window: nil, timezone: Self.tz, paused: false, pausedUntil: nil))
        let r = try #require(R.schedule(Self.mood, device: CheckinDevice(json: ["window": .null]), timezone: Self.tz))
        #expect(r.window == CheckinWindow(from: "10:00", to: "20:00") && r.times.isEmpty)
        #expect(R.schedule(Self.mood, device: CheckinDevice(json: ["window": ["start": "22:00", "end": "02:00"]]), timezone: Self.tz)?.window
            == CheckinWindow(from: "22:00", to: "02:00"))
        #expect(r.days == [1, 2, 3, 4, 5])
        let paused = try #require(R.schedule(Self.with(Self.evening, ["paused": true]), device: Self.times(["20:30"]), timezone: Self.tz,
                                             pausedUntil: "2026-10-20T00:00:00.000Z"))
        #expect(paused.paused && paused.pausedUntil == "2026-10-20T00:00:00.000Z")
        #expect(R.schedule(Self.evening, device: Self.times(["20:30"]), timezone: Self.tz, pausedUntil: "soon")?.pausedUntil == nil)
        let long = R.schedule(Self.with(Self.evening, ["name": .string(String(repeating: "é", count: 100))]), device: Self.times(["20:30"]),
                              timezone: Self.tz)
        #expect(long?.name.unicodeScalars.count == 64)
        #expect(R.schedule(Self.evening, device: CheckinDevice(), timezone: Self.tz) == nil)
        #expect(R.schedule(Self.weigh, device: CheckinDevice(), timezone: Self.tz) == nil)
        #expect(R.schedule(Self.with(Self.evening, ["id": "Not OK"]), device: Self.times(["20:30"]), timezone: Self.tz) == nil)
        #expect(R.schedule(Self.evening, device: Self.times(["20:30"]), timezone: nil) == nil)
        #expect(R.schedule(nil, device: CheckinDevice(), timezone: Self.tz) == nil)
    }

    @Test func fingerprints() {
        let a = R.schedule(Self.evening, device: Self.times(["20:30"]), timezone: Self.tz)
        let b = R.schedule(Self.evening, device: Self.times(["20:30"]), timezone: Self.tz)
        #expect(R.fingerprint(a) == R.fingerprint(b) && !R.fingerprint(a).isEmpty)
        #expect(R.fingerprint(a) != R.fingerprint(R.schedule(Self.evening, device: Self.times(["21:00"]), timezone: Self.tz)))
        #expect(R.fingerprint(a) != R.fingerprint(R.schedule(Self.evening, device: Self.times(["20:30"]), timezone: "Europe/Paris")))
        #expect(R.fingerprint(a) != R.fingerprint(R.schedule(Self.with(Self.evening, ["name": "Night"]), device: Self.times(["20:30"]), timezone: Self.tz)))
        #expect(R.fingerprint(nil) == "")
        #expect(R.fingerprint(a) == #"["evening","Evening","times",1,[],["20:30"],null,"Europe/London",false,null]"#)
        #expect(R.sameMoments(a, R.schedule(Self.with(Self.evening, ["name": "Night", "paused": true]), device: Self.times(["20:30"]), timezone: Self.tz)))
        #expect(!R.sameMoments(a, R.schedule(Self.evening, device: Self.times(["21:00"]), timezone: Self.tz)))
        #expect(!R.sameMoments(a, nil) && R.sameMoments(nil, nil))
    }

    // MARK: - The row

    static let ready = ReminderRowInput(support: "ok", eligibility: .ok, config: "configured", permission: "granted", online: true)

    static func row(_ patch: (inout ReminderRowInput) -> Void) -> ReminderRow {
        var input = ready
        patch(&input)
        return R.row(input)
    }

    @Test func theRowStateByState() {
        func expect(_ patch: (inout ReminderRowInput) -> Void, _ state: String, _ checked: Bool, _ disabled: Bool, _ privacy: Bool,
                    sourceLocation: SourceLocation = #_sourceLocation) {
            let r = Self.row(patch)
            #expect(r.state == state, sourceLocation: sourceLocation)
            #expect(r.checked == checked && r.disabled == disabled && r.showPrivacy == privacy, "\(r)", sourceLocation: sourceLocation)
        }
        expect({ $0.on = true }, "on", true, false, true)
        expect({ $0.on = false }, "off", false, false, true)
        expect({ $0.on = false; $0.permission = "default" }, "permission", false, false, true)
        expect({ $0.on = true; $0.permission = "default" }, "permission", false, false, true)
        expect({ $0.support = "unsupported"; $0.on = true }, "unsupported", false, true, false)
        expect({ $0.permission = "unsupported" }, "unsupported", false, true, false)
        expect({ $0.support = "ios-home-screen" }, "ios", false, true, false)
        expect({ $0.support = "ios-home-screen"; $0.permission = "unsupported" }, "ios", false, true, false)
        expect({ $0.eligibility = .kind }, "kind", false, true, false)
        expect({ $0.eligibility = .noTime }, "no-time", false, true, false)
        expect({ $0.config = "unconfigured"; $0.on = true }, "unconfigured", false, true, false)
        expect({ $0.config = "loading"; $0.on = true }, "checking", true, true, false)
        expect({ $0.config = "unknown"; $0.online = false; $0.on = true }, "offline", true, true, false)
        expect({ $0.config = "unknown"; $0.online = true }, "unreachable", false, true, false)
        expect({ $0.permission = "denied"; $0.on = true }, "blocked", false, true, false)
        expect({ $0.busy = "on" }, "turning-on", true, true, true)
        expect({ $0.busy = "off"; $0.on = true }, "turning-off", false, true, true)
        expect({ $0.online = false; $0.on = true }, "offline", true, true, false)
        expect({ $0.on = true; $0.pending = true }, "pending", true, false, true)
        // An unsaved edit that cannot remind, over a check-in that does: Save ends it.
        expect({ $0.eligibility = .kind; $0.on = true; $0.endsOnSave = true }, "kind", false, true, false)
        #expect(Self.row { $0.eligibility = .kind; $0.on = true; $0.endsOnSave = true }.description
            == "Only check-ins at set times or random moments can remind you. Saving turns this check-in’s reminder off.")
        #expect(Self.row { $0.eligibility = .noTime; $0.on = true; $0.endsOnSave = true }.description
            == "Add a time on this device first. Saving turns this check-in’s reminder off.")
        #expect(Self.row { $0.eligibility = .kind }.description == R.copy["kind"])
        let ends = Self.row { $0.endsOnSave = true }
        #expect(ends.state == "off" || ends.description.isEmpty)
        #expect(Self.row { $0.support = "unsupported"; $0.config = "unconfigured"; $0.permission = "denied" }.state == "unsupported")
        #expect(Self.row { $0.support = "ios-home-screen"; $0.eligibility = .kind }.state == "ios")
        #expect(Self.row { $0.eligibility = .kind; $0.config = "unconfigured" }.state == "kind")
        #expect(Self.row { $0.config = "unconfigured"; $0.permission = "denied" }.state == "unconfigured")
        #expect(Self.row { $0.permission = "denied"; $0.online = false }.state == "blocked")
        let nothing = R.row(ReminderRowInput())
        #expect(nothing.state == "unreachable" || nothing.disabled)
        #expect(Self.row { $0.config = "unconfigured" }.description.contains("open the app"))
        #expect(Self.row { $0.permission = "default" }.description == R.copy["permission"])
        #expect(Self.row { $0.on = true }.description.isEmpty && Self.row { _ in }.description.isEmpty)
        // `unreachable` keeps the switch's own value (04 §2.5).
        #expect(Self.row { $0.config = "unknown"; $0.on = true }.checked)
    }

    @Test func deviceReminds() {
        #expect(R.deviceReminds(["evening": CheckinDevice(times: ["20:30"], remind: true)]))
        #expect(!R.deviceReminds(["evening": CheckinDevice(times: ["20:30"]), "mood": CheckinDevice(remind: false)]))
        #expect(!R.deviceReminds([:]))
    }

    // MARK: - The words

    @Test func theWords() {
        let lines = [R.label, R.privacyLineReminding, R.privacy(kind: .times), R.privacy(kind: .random)] + R.copy.values
        for l in lines {
            #expect(!l.contains("—") && !l.contains("!"), "\(l)")
            let midCaps = l.components(separatedBy: ". ").flatMap { $0.split(separator: " ").dropFirst() }.filter { $0.first?.isUppercase == true }
            #expect(l.first?.isUppercase == true && midCaps.isEmpty, "sentence case: \(l)")
            for jargon in ["PDS", "substrate", "VAPID", "endpoint", "push service"] {
                #expect(!l.lowercased().contains(jargon.lowercased()), "\(l)")
            }
        }
        #expect(R.label == "Remind me on this device")
        #expect(R.privacy(kind: .times).contains("times") && R.privacy(kind: .random).contains("window"))
        for p in [R.privacy(kind: .times), R.privacy(kind: .random), R.privacyLineReminding] {
            #expect(p.count { $0 == "." } == 1 && p.hasSuffix("."), "\(p)")
        }
        #expect(R.privacy(kind: .times).contains("server") && R.privacy(kind: .times).contains("not to your public records"))
        #expect(!R.privacy(kind: .times).lowercased().contains("encrypt") && !R.privacy(kind: .times).lowercased().contains("private"))
        #expect(R.privacyLineReminding.contains("not the times"))
        #expect(R.copy.count == 14)
        #expect(R.copy["ios"]?.hasPrefix("Add the app to your home screen first") == true)
        #expect(R.privacy(kind: .times).hasPrefix("Reminders send"))
    }

    // MARK: - Every row of js-reminders.json

    @Test func everyRowMatchesTheJS() throws {
        let root = try F.load("js-reminders")
        let cal = try F.calendar(root)
        var rows = Mismatches()
        for (i, o) in try F.F.rows(root["schedules"]).enumerated() {
            let c = F.checkin(o["checkin"])
            let device = F.device(o["device"])
            let eligibility = R.eligibility(c, device: device)
            rows.check(eligibility.rawValue, try F.F.string(o["eligibility"]), "eligibility \(i)")
            let s = R.schedule(c, device: device, timezone: F.text(o["timezone"]), pausedUntil: F.text(o["pausedUntil"]))
            rows.checkJSON(F.json(s), o["schedule"], "schedule \(i)")
            rows.checkText(R.fingerprint(s), o["print"]?.stringValue, "fingerprint \(i)")
        }
        // sameMoments against the row `against` names (none when it is null).
        let all = try F.F.rows(root["schedules"])
        let schedules = all.map { o in
            R.schedule(F.checkin(o["checkin"]), device: F.device(o["device"]), timezone: F.text(o["timezone"]), pausedUntil: F.text(o["pausedUntil"]))
        }
        for (i, o) in all.enumerated() {
            let before = o["against"]?.intValue.flatMap { schedules.indices.contains($0) ? schedules[$0] : nil }
            rows.check(R.sameMoments(schedules[i], before), try F.F.bool(o["same"]), "sameMoments \(i)")
        }
        for row in try F.F.lists(root["rows"]) {
            let o = row[0].objectValue ?? [:]
            guard let eligibility = ReminderEligibility(rawValue: o["eligibility"]?.stringValue ?? "ok") else { continue }
            let input = ReminderRowInput(support: o["support"]?.stringValue, eligibility: eligibility, config: o["config"]?.stringValue,
                                         permission: o["permission"]?.stringValue, online: o["online"]?.boolValue, on: o["on"]?.boolValue ?? false,
                                         pending: o["pending"]?.boolValue ?? false, busy: o["busy"]?.stringValue,
                                         endsOnSave: o["endsOnSave"]?.boolValue ?? false)
            rows.checkJSON(F.json(R.row(input)), row[1], "row \(row[0])")
        }
        for row in try F.F.lists(root["privacy"]) {
            rows.checkText(R.privacy(kind: row[0].stringValue.flatMap(ScheduleKind.init(rawValue:))), row[1].stringValue, "privacy \(row[0])")
        }
        for row in try F.F.lists(root["reminds"]) {
            var settings: [String: CheckinDevice] = [:]
            for (id, value) in row[0].objectValue?["checkins"]?.objectValue ?? [:] { settings[id] = CheckinDevice(json: value) }
            rows.check(R.deviceReminds(settings), try F.F.bool(row[1]), "deviceReminds \(row[0])")
        }
        for row in try F.F.lists(root["texts"]) {
            let text = try F.F.object(row[1])
            rows.checkText(R.notificationTitle(row[0].stringValue), text["title"]?.stringValue, "reminderText \(row[0])")
            rows.checkText("", text["body"]?.stringValue, "reminderText body \(row[0])")
        }
        for row in try F.F.lists(root["payloads"]) {
            let id = try F.F.string(row[0])
            let payload = try F.F.object(row[1])
            rows.checkText(R.deepLink(id), payload["url"]?.stringValue, "url \(id)")
            rows.checkText(R.notificationThread(id), payload["tag"]?.stringValue, "tag \(id)")
        }
        for row in try F.F.lists(root["paused"]) {
            let got = R.isPausedAt(paused: row[0] == .bool(true), pausedUntil: row[1].stringValue, at: try F.date(ms: row[2]), cal: cal)
            rows.check(got, try F.F.bool(row[3]), "isPausedAt \(row)")
        }
        F.note("reminders", rows)
        rows.report("reminders")
    }

}
