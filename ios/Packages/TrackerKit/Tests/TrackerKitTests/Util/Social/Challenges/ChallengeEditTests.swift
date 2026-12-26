// The owner's edit of a challenge, and leaving one (docs/ios/port/
// 06-utils-social.md §5.14; scripts/check-groups.mjs), at 20:20 on Sunday 18
// October 2026 in London, en-GB. Rows marked Node were printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChallengeEditTests {
    typealias E = ChallengeEdit
    typealias B = GroupsBench

    static func model(_ c: ChallengeRef, others: Int?, _ now: Date = B.NOW, _ viewer: UnitsViewer = B.metric) -> EditModel {
        E.editModel(c, now: now, others: others, cal: B.cal, viewer: viewer)
    }

    static func locked(_ lock: EditLock) -> EditFieldState { EditFieldState(editable: false, reason: lock.rawValue) }

    static func draft(name: String = "x", about: String? = "", _ start: String? = "2026-11-01", _ end: String? = "2026-11-30",
                      target: String? = "") -> ChallengeEditDraft {
        ChallengeEditDraft(name: name, about: about, start: start, end: end, target: target)
    }

    static func save(_ d: ChallengeEditDraft, _ c: ChallengeRef = B.november, others: Int? = 0, _ now: Date = B.NOW,
                     _ viewer: UnitsViewer = B.metric, locale: Locale = B.gb) -> (fields: ChallengeEditFields?, problem: EditProblem?) {
        E.editFields(c, draft: d, model: model(c, others: others, now, viewer), viewer: viewer, locale: locale)
    }

    // MARK: What may change

    @Test func whoIsIn() {
        #expect(E.othersJoined(6, ownerIn: true) == 5 && E.othersJoined(1, ownerIn: true) == 0 && E.othersJoined(0) == 0)
        #expect(E.othersJoined(nil, ownerIn: true) == nil && E.othersJoined(.nan) == nil && E.othersJoined(2.9) == 2)
    }

    @Test func locks() {
        let open = Self.model(B.november, others: 0)
        #expect(open.phase == .upcoming && open.start == EditFieldState(editable: true, min: "2026-10-18"))
        #expect(open.end == EditFieldState(editable: true, min: "2026-11-01"))
        #expect(open.target == TargetField(kind: .amount, value: 100, unit: "km", step: 0.1, editable: true))

        let joined = Self.model(B.november, others: 213)
        #expect(joined.start == Self.locked(.joined) && joined.target?.editable == false && joined.target?.reason == EditLock.joined.rawValue)
        #expect(joined.end == EditFieldState(editable: true, reason: "Someone else has joined, so it can only move later.", min: "2026-11-30"))
        let unknown = Self.model(B.november, others: nil)
        #expect(unknown.start == Self.locked(.unknown) && unknown.target?.reason == "Fixed until who has joined can be read.")
        #expect(unknown.end == EditFieldState(editable: true, reason: "It can only move later until who has joined can be read.", min: "2026-11-30"))

        let running = Self.model(B.autumn, others: 0)
        #expect(running.start == Self.locked(.started) && running.end == EditFieldState(editable: true, min: "2026-10-18") && running.target == nil)
        #expect(Self.model(B.autumn, others: nil).end == EditFieldState(editable: true, reason: EditLock.laterUnknown.rawValue, min: "2026-10-31"))
        let over = Self.model(B.autumn, others: 0, B.cal.make(2026, 10, 3, 10))
        #expect(over.start == Self.locked(.ended) && over.end == Self.locked(.ended) && over.phase == .ended)
        #expect(EditLock.started.rawValue == "Fixed once it starts." && EditLock.ended.rawValue == "Fixed: it has ended.")
        #expect(EditLock.joined.rawValue == "Fixed once someone else has joined.")
        // A target is locked, never hidden, once it ends.
        let ended = Self.model(B.november, others: 0, B.cal.make(2026, 11, 3, 10))
        #expect(ended.target?.editable == false && ended.target?.reason == EditLock.ended.rawValue)
        // No window: nothing to be before but today.
        let bare = B.challenge(["name": "x"], uri: "at://a/b/c")
        #expect(Self.model(bare, others: 0).end == EditFieldState(editable: true, min: "2026-10-18"))
    }

    // MARK: What to save

    @Test func saving() {
        let changed = Self.save(Self.draft(name: "  120 km in November ", about: "Canal loop counts.", target: "120"))
        #expect(changed.problem == nil && changed.fields?.name == "120 km in November" && changed.fields?.description == .set("Canal loop counts."))
        #expect(changed.fields?.startDate == nil && changed.fields?.endDate == nil)
        #expect(changed.fields?.goal?.raw["targetValue"] == 1200 && changed.fields?.goal?.raw["type"] == "reach")
        #expect(changed.fields?.goal?.raw["aggregation"] == "sum")
        let moved = Self.save(Self.draft("2026-11-02", "2026-12-02")).fields
        #expect(moved?.startDate == Groups.dayIso("2026-11-02") && moved?.endDate == Groups.dayIso("2026-12-02") && moved?.goal == nil)
        // The autumn challenge has a description: clearing it takes it off the record.
        let same = B.with(B.november, ["description": "  Canal loop. "])
        #expect(Self.save(Self.draft(about: ""), same).fields?.description == .remove)
        #expect(Self.save(Self.draft(about: " Canal loop."), same).fields?.description == nil)
        #expect(Self.save(ChallengeEditDraft(name: "x")).fields == ChallengeEditFields(name: "x", description: .remove))
        let long = Self.save(Self.draft(name: String(repeating: "🏃", count: 120), about: String(repeating: "🏃", count: 1600))).fields
        #expect(long?.name.unicodeScalars.count == 100)
        #expect(long?.description == .set(String(repeating: "🏃", count: 1500)))
    }

    @Test func problems() {
        #expect(Self.save(Self.draft(name: "  ")).problem == EditProblem(field: .name, message: "Give it a name."))
        #expect(Self.save(Self.draft("2026-11-01", "2026-10-30")).problem == EditProblem(field: .end, message: "The end is before the start."))
        #expect(Self.save(Self.draft("2026-10-01")).problem == EditProblem(field: .start, message: "It can’t start in the past."))
        #expect(Self.save(Self.draft("soon")).problem == EditProblem(field: .start, message: "Pick a start."))
        #expect(Self.save(Self.draft("2026-11-01", "later")).problem == EditProblem(field: .end, message: "Pick an end."))
        #expect(Self.save(Self.draft("2026-12-05")).problem == EditProblem(field: .start, message: "The start is after the end."))
        for bad in ["0", "abc", "-4"] {
            #expect(Self.save(Self.draft(target: bad)).problem == EditProblem(field: .target, message: "Give it a target above 0."))
        }
        // Too small to be stored as anything but 0, and a count that isn't whole.
        #expect(Self.save(Self.draft(target: "0.04")).problem == EditProblem(field: .target, message: "Give it a target above 0."))
        let runs = B.with(B.november, ["substrate": "list", "goal": ["type": "reach", "basis": "count", "targetValue": 30], "template": ["inputMethod": "note"]])
        for part in ["0.5", "12.5"] {
            #expect(Self.save(Self.draft(target: part), runs).problem == EditProblem(field: .target, message: "The target is a whole number, 1 or more."))
        }
        #expect(Self.save(Self.draft(target: "12"), runs).fields?.goal?.raw["targetValue"] == 12)
        let glasses = B.with(B.november, ["template": ["inputMethod": "counter", "unit": "glasses", "scale": 0]])
        for part in ["0.4", "0.5", "12.5"] {
            #expect(Self.save(Self.draft(target: part), glasses).problem == EditProblem(field: .target, message: "The target is a whole number, 1 or more."))
        }
        #expect(Self.save(Self.draft(target: "12"), glasses).fields?.goal?.raw["targetValue"] == 12)
        #expect(Self.save(Self.draft(target: " 12 ")).fields?.goal?.raw["targetValue"] == 120)
        #expect(Self.save(Self.draft(target: "62,5")).fields?.goal?.raw["targetValue"] == 625, "a decimal comma")
        #expect(Self.save(Self.draft(target: "12,5"), glasses).problem?.message == "The target is a whole number, 1 or more.")
        func target(_ typed: String, _ c: ChallengeRef = B.november, locale: Locale = B.gb) -> JSONValue? {
            Self.save(Self.draft(target: typed), c, locale: locale).fields?.goal?.raw["targetValue"]
        }
        let de = Locale(identifier: "de_DE")
        #expect([target("1,500"), target("1,500", locale: de), target("1.500", locale: de)] == [15000, 15, 15000], "thousands, as English and German write them")
        #expect(target("1,500", glasses) == 1500)
        #expect(Self.save(Self.draft("2026-11-01", "2026-11-20"), others: 3).problem == EditProblem(field: .end, message: EditLock.laterOnly.rawValue))
        #expect(Self.save(Self.draft("2026-11-01", "2026-11-20"), others: nil).problem == EditProblem(field: .end, message: EditLock.laterUnknown.rawValue))
        let shorter = Self.save(Self.draft("2026-11-01", "2026-11-20"))
        #expect(shorter.problem == nil && shorter.fields?.endDate == Groups.dayIso("2026-11-20") && shorter.fields?.startDate == nil)
        // Locked fields are left alone, whatever the draft says.
        let locked = Self.save(Self.draft("2026-11-05", target: "500"), others: 3)
        #expect(locked.problem == nil && locked.fields?.goal == nil && locked.fields?.startDate == nil)
        // Running: the end can't go into the past.
        #expect(Self.save(Self.draft(nil, "2026-10-10"), B.autumn).problem == EditProblem(field: .end, message: "It can’t end in the past."))
    }

    // MARK: The target

    static func form(_ goal: String, _ template: JSONObject) -> ChallengeValue {
        ChallengeValue(raw: ["substrate": "dataset", "goal": .object(B.json(goal)), "template": .object(template)])
    }

    @Test func targets() {
        func field(_ v: ChallengeValue, _ viewer: UnitsViewer = B.metric) -> TargetField? { E.targetField(v, viewer: viewer) }
        func stored(_ v: ChallengeValue, _ real: Double?, _ viewer: UnitsViewer = B.metric) -> Int? { E.targetToStored(v, real, viewer: viewer) }
        let time = B.value(#"{"substrate":"time","goal":{"type":"reach","targetValue":36000}}"#)
        #expect(field(time) == TargetField(kind: .hours, value: 10, unit: "hours", step: 0.5) && stored(time, 12.5) == 45000)
        let list = B.value(#"{"substrate":"list","goal":{"type":"reach","basis":"count","targetValue":30}}"#)
        #expect(field(list) == TargetField(kind: .count, value: 30, unit: "entries", step: 1) && stored(list, 31.7) == 31)
        #expect(field(B.november.challenge) == TargetField(kind: .amount, value: 100, unit: "km", step: 0.1))
        #expect(field(B.autumn.challenge) == nil && stored(list, 0) == nil && stored(list, nil) == nil && stored(list, .infinity) == nil)

        let nov = B.measuredNov.challenge
        #expect(field(nov, B.imperial) == TargetField(kind: .amount, value: 62.14, unit: "mi", step: 0.1) && stored(nov, 50, B.imperial) == 80_467_200)
        #expect(field(nov)?.value == 100 && field(nov)?.kind == .amount)
        func typed(_ target: String) -> JSONValue? {
            Self.save(Self.draft(target: target), B.measuredNov, others: 0, B.NOW, B.imperial).fields?.goal?.raw["targetValue"]
        }
        #expect(typed("62.14") == nil && typed(" 62.14 ") == nil && typed("50") == 80_467_200)

        // Workouts (D-28).
        let runs = Self.form(#"{"type":"reach","basis":"count","targetValue":12}"#, GroupsTests.sportTemplate("run"))
        #expect(field(runs) == TargetField(kind: .count, value: 12, unit: "runs", step: 1))
        #expect(field(Self.form(#"{"type":"reach","basis":"count","targetValue":12}"#, ["inputMethod": "form"]))?.unit == "rows")
        let moving = Self.form(#"{"type":"reach","basis":"field","key":"moving","aggregation":"sum","targetValue":18000}"#, GroupsTests.sportTemplate("run"))
        #expect(field(moving) == TargetField(kind: .hours, value: 5, unit: "hours", step: 0.5) && stored(moving, 2.5) == 9000)
        let distance = Self.form(#"{"type":"reach","basis":"field","key":"distance","aggregation":"sum","targetValue":100000000}"#, GroupsTests.sportTemplate("run"))
        #expect(field(distance)?.unit == "km" && field(distance)?.value == 100)
    }

    /// Node 22: a form's goal on a column.
    @Test func columnTargets() {
        let mass = Self.form(#"{"type":"reach","basis":"field","key":"w","aggregation":"sum","targetValue":1000000}"#, B.json("""
            {"inputMethod":"form","fields":[{"key":"w","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1}]}
            """))
        #expect(E.targetField(mass, viewer: B.metric) == TargetField(kind: .amount, value: 100, unit: "kg", step: 0.1))
        #expect(E.targetToStored(mass, 50, viewer: B.metric) == 500_000 && E.targetToStored(mass, 50, viewer: B.imperial) == 226_796)
        #expect(E.targetField(mass, viewer: B.imperial) == TargetField(kind: .amount, value: 220.5, unit: "lb", step: 0.1))
        // A free-text column edits as a count, though the rule reads its unit (06 §6 item 12).
        let kcal = Self.form(#"{"type":"reach","basis":"field","key":"kcal","aggregation":"sum","targetValue":50005}"#, B.json("""
            {"inputMethod":"form","fields":[{"key":"kcal","label":"Calories","type":"number","unit":"kcal","scale":1}]}
            """))
        #expect(E.targetField(kcal, viewer: B.metric) == TargetField(kind: .count, value: 50005, unit: "rows", step: 1))
        #expect(E.targetToStored(kcal, 12.5, viewer: B.metric) == 12)
        #expect(Groups.whatWords(kcal, locale: B.gb, viewer: B.metric) == "Reach 5,000.5 kcal")
    }

    // MARK: Leaving

    static let copy = FriendsBench.record("number", "c", did: "me", ["source": ["uri": .string(B.november.uri)]])

    static func part(_ challenge: String, _ tracker: String, via: String? = nil) -> ParticipantRef {
        var value: JSONObject = ["challenge": .string(challenge), "tracker": .string(tracker)]
        value["joinedVia"] = via.map(JSONValue.string)
        return FriendsBench.record("challengeParticipant", "p", value)
    }

    static func leave(_ c: ChallengeRef? = B.november, _ p: ParticipantRef? = part(B.november.uri, copy.uri, via: "clone"),
                      _ t: TrackerRef? = copy, entries: Int = 0, _ all: [ParticipantRef] = [], nameOf: ((String) -> String?)? = nil) -> LeaveModel {
        E.leaveModel(challenge: c, participation: p, tracker: t, entries: entries, participations: all, nameOf: nameOf, locale: B.gb)
    }

    @Test func leaving() throws {
        #expect(Self.leave(entries: 12) == LeaveModel(copy: true, entries: 12, label: "Also delete my copy (12 entries)"))
        #expect(Self.leave(entries: 1).label == "Also delete my copy (1 entry)" && Self.leave().label == "Also delete my copy (nothing logged yet)")
        #expect(Self.leave(entries: 1500).label == "Also delete my copy (1,500 entries)")
        let run = try FriendsBench.preview.tracker("Run"), mine = Self.part(B.autumn.uri, run.uri, via: "bind")
        #expect(Self.leave(B.autumn, mine, run, entries: 3) == LeaveModel(copy: false, entries: 3))
        #expect(!Self.leave(B.autumn, Self.part(B.autumn.uri, Self.copy.uri, via: "clone")).copy && !Self.leave(nil).copy && !Self.leave(B.november, nil).copy)

        let other = "at://ana/to.atpota.tracker.challenge/dec"
        var all = [Self.part(B.november.uri, Self.copy.uri, via: "clone"), Self.part(other, Self.copy.uri),
                   Self.part("at://x/c/y", "at://me/to.atpota.tracker.number/else")]
        let named = Self.leave(B.november, all[0], Self.copy, all) { $0 == other ? "December climb" : "" }
        #expect(named == LeaveModel(copy: true, entries: 0, label: "Also delete my copy (nothing logged yet)", also: 1,
                                    note: "It also counts for December climb."))
        #expect(Self.leave(B.november, all[0], Self.copy, all).note == "It also counts for another challenge.")
        #expect(Self.leave(B.november, all[0], Self.copy, all) { _ in "   " }.note == "It also counts for another challenge.")
        #expect(Self.leave(B.november, all[0], Self.copy, all + [all[1]]).also == 1)
        #expect(Self.leave(B.november, all[0], Self.copy, [all[0]]).note == "")
        all.append(Self.part("at://b/c/z", Self.copy.uri))
        let two = Self.leave(B.november, all[0], Self.copy, all)
        #expect(two.also == 2 && two.note == "It also counts for 2 other challenges.")
        #expect(Self.leave(B.autumn, mine, run, all) == LeaveModel(copy: false, entries: 0))
    }
}
