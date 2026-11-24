import Foundation
import Testing
import TrackerKit

/// 06 §5.14's suite (check-groups, NOW_FRIENDS): the owner's edit of a
/// challenge with its locks, and leaving with your copy
/// (`Util/Social/Challenges/ChallengeEdit.swift`), then every row of
/// `js-groups-edit.json`.
@Suite struct ChallengeEditTests {
    private typealias G = JSGroupsFixture
    private typealias F = JSAnalyticsFixture

    private static var cal: JSCalendar { G.london }
    private static var now: Date { G.nowFriends }
    private static var november: ChallengeRef { G.november }

    private static func model(_ c: ChallengeRef = november, others: Int?, now: Date = now) -> EditModel {
        ChallengeEdit.editModel(c, now: now, others: others, cal: cal)
    }

    private static func state(_ editable: Bool, _ lock: EditLock?, _ min: String? = nil) -> EditFieldState {
        EditFieldState(editable: editable, reason: lock?.rawValue ?? "", min: min)
    }

    // MARK: - 06 §5.14

    @Test func whoElseIsInIt() {
        #expect(ChallengeEdit.othersJoined(6, ownerIn: true) == 5)
        #expect(ChallengeEdit.othersJoined(1, ownerIn: true) == 0)
        #expect(ChallengeEdit.othersJoined(0, ownerIn: false) == 0)
        #expect(ChallengeEdit.othersJoined(nil, ownerIn: true) == nil)
    }

    @Test func beforeItStartsAndNobodyElseIsInEverythingMoves() {
        let m = Self.model(others: 0)
        #expect(m.start.editable && m.end.editable && m.target?.editable == true)
        #expect(m.start.min == "2026-10-18", "never in the past")
        #expect(m.target == TargetField(kind: .amount, value: 100, unit: "km", step: 0.1, editable: true, reason: ""))
    }

    @Test func someoneElseJoinedSoTheStartAndTargetStay() {
        let m = Self.model(others: 213)
        #expect(m.start == Self.state(false, .joined))
        #expect(m.target?.editable == false && m.target?.reason == EditLock.joined.rawValue)
        #expect(m.end == Self.state(true, .laterOnly, "2026-11-30"))
        let unknown = Self.model(others: nil)
        #expect(unknown.start.reason == EditLock.unknown.rawValue && unknown.target?.reason == EditLock.unknown.rawValue)
        #expect(unknown.end == Self.state(true, .laterUnknown, "2026-11-30"))
        #expect(EditLock.laterUnknown.rawValue == "It can only move later until who has joined can be read.")
        let draft = ChallengeEditDraft(name: "x", about: "", start: "2026-11-01", end: "2026-11-20", target: "")
        let (fields, problem) = ChallengeEdit.editFields(Self.november, draft: draft, model: unknown)
        #expect(fields == nil && problem == EditProblem(field: .end, message: EditLock.laterUnknown.rawValue), "an earlier end says the same words")
        let open = ChallengeEdit.editFields(Self.november, draft: draft, model: Self.model(others: 0))
        #expect(open.problem == nil)
        // november carries autumn's description, so the empty about takes it
        // off (JS `description: undefined`, which the vector's JSON drops).
        #expect(open.fields == ChallengeEditFields(name: "x", description: .remove, endDate: .set(Groups.dayIso("2026-11-20") ?? "")))
    }

    @Test func runningTheStartIsFixedAndTheEndNeverGoesIntoThePast() {
        let m = Self.model(G.autumn, others: 0)
        #expect(m.start == Self.state(false, .started))
        #expect(m.end == Self.state(true, nil, "2026-10-18"))
        #expect(m.target == nil, "a race to the most has no target to edit")
        let done = Self.model(G.autumn, others: 0, now: G.at(2026, 11, 3, 10))
        #expect(!done.start.editable && !done.end.editable)
        // Computed.
        #expect(Self.model(G.autumn, others: nil).end == Self.state(true, .laterUnknown, "2026-10-31"))
    }

    @Test func onlyWhatChangedTheTargetAtTheTemplateScale() throws {
        let m = Self.model(others: 0)
        let draft = ChallengeEditDraft(name: "  120 km in November ", about: "Canal loop counts.", start: "2026-11-01", end: "2026-11-30", target: "120")
        let (fields, problem) = ChallengeEdit.editFields(Self.november, draft: draft, model: m)
        #expect(problem == nil)
        let f = try #require(fields)
        #expect(f.name == "120 km in November")
        #expect(f.description == .set("Canal loop counts."))
        #expect(f.startDate == nil, "unchanged dates are not written")
        #expect(f.goal?.raw["targetValue"] == .int(1200), "km at scale 1")
        #expect(f.goal?.raw["type"] == Self.november.value["goal"]?.objectValue?["type"], "the kind of goal stays")
        var moved = draft
        moved.start = "2026-11-02"
        moved.end = "2026-12-02"
        let m2 = try #require(ChallengeEdit.editFields(Self.november, draft: moved, model: m).fields)
        #expect(m2.startDate == .set("2026-11-02T12:00:00.000Z") && m2.endDate == .set("2026-12-02T12:00:00.000Z"))
    }

    @Test func problemsNameTheirField() {
        let m = Self.model(others: 0)
        let base = ChallengeEditDraft(name: "x", about: "", start: "2026-11-01", end: "2026-11-30", target: "100")
        func field(_ change: (inout ChallengeEditDraft) -> Void, _ model: EditModel? = nil) -> EditProblem? {
            var d = base
            change(&d)
            return ChallengeEdit.editFields(Self.november, draft: d, model: model ?? m).problem
        }
        #expect(field { $0.name = "  " }?.field == .name)
        #expect(field { $0.end = "2026-10-30" }?.field == .end)
        #expect(field { $0.start = "2026-10-01" }?.field == .start)
        #expect(field { $0.target = "0" }?.field == .target)
        let joined = Self.model(others: 3)
        #expect(field({ $0.end = "2026-11-20" }, joined)?.message == EditLock.laterOnly.rawValue, "only later once people joined")
        var locked = base
        locked.target = "500"
        locked.start = "2026-11-05"
        let result = ChallengeEdit.editFields(Self.november, draft: locked, model: joined)
        #expect(result.problem == nil && result.fields?.goal == nil && result.fields?.startDate == nil, "locked fields are never written")
        // The target's text is read as `Number(x)` reads it.
        #expect(field { $0.target = "abc" } == EditProblem(field: .target, message: "Give it a target above 0."))
        #expect(ChallengeEdit.editFields(Self.november, draft: { var d = base; d.target = " 12 "; return d }(), model: m).fields?.goal?.raw["targetValue"] == .int(120))
    }

    @Test func targetsHoursForTimeWholeEntriesForAList() {
        let t = ChallengeValue(raw: ["substrate": "time", "goal": ["type": "reach", "targetValue": 36000]])
        #expect(ChallengeEdit.targetField(t)?.value == 10)
        #expect(ChallengeEdit.targetToStored(t, 12.5) == 45000)
        let l = ChallengeValue(raw: ["substrate": "list", "goal": ["type": "reach", "basis": "count", "targetValue": 30]])
        #expect(ChallengeEdit.targetField(l)?.kind == .count && ChallengeEdit.targetField(l)?.unit == "entries")
        #expect(ChallengeEdit.targetToStored(l, 31.7) == 31)
    }

    @Test func leavingOnlyACopyMadeForItMayGoToo() throws {
        let p = try G.preview()
        let l = G.enUS
        let clone = RepoRecord(uri: "at://me/to.atpota.tracker.challengeParticipant/p", rkey: "p", collection: TrackerCollection.challengeParticipant.nsid,
                               value: ["challenge": .string(Self.november.uri), "joinedVia": "clone"])
        let copy = RepoRecord(uri: "at://me/to.atpota.tracker.number/c", rkey: "c", collection: TrackerCollection.number.nsid,
                              value: ["name": "100 km in November", "source": ["uri": .string(Self.november.uri)]])
        let leave = { (entries: Int, participations: [ParticipantRef], nameOf: ((String) -> String?)?) in
            ChallengeEdit.leaveModel(challenge: Self.november, participation: clone, tracker: copy, entries: entries, participations: participations,
                                     nameOf: nameOf, locale: l)
        }
        #expect(leave(12, [], nil) == LeaveModel(copy: true, entries: 12, label: "Also delete my copy (12 entries)", also: 0, note: ""))
        #expect(leave(1, [], nil).label == "Also delete my copy (1 entry)")
        #expect(leave(0, [], nil).label == "Also delete my copy (nothing logged yet)")
        let bind = RepoRecord(uri: "at://me/to.atpota.tracker.challengeParticipant/b", rkey: "b", collection: TrackerCollection.challengeParticipant.nsid,
                              value: ["joinedVia": "bind"])
        #expect(!ChallengeEdit.leaveModel(challenge: G.autumn, participation: bind, tracker: try p.tracker("Run"), entries: 0, locale: l).copy,
                "your own tracker is never offered")
        let elsewhere = RepoRecord(uri: "", rkey: "x", collection: TrackerCollection.number.nsid, value: ["source": ["uri": "at://else"]])
        #expect(!ChallengeEdit.leaveModel(challenge: Self.november, participation: clone, tracker: elsewhere, entries: 0, locale: l).copy,
                "a copy of something else stays")
        #expect(leave(1500, [], nil).label == "Also delete my copy (1,500 entries)")

        // The copy counting elsewhere (D-3).
        let part = { (challenge: String, tracker: String?, via: String?) -> ParticipantRef in
            var value: JSONObject = ["challenge": .string(challenge)]
            if let tracker { value["tracker"] = .string(tracker) }
            if let via { value["joinedVia"] = .string(via) }
            return RepoRecord(uri: "at://me/to.atpota.tracker.challengeParticipant/\(challenge.count)", rkey: "x",
                              collection: TrackerCollection.challengeParticipant.nsid, value: value)
        }
        let dec = "at://ana/to.atpota.tracker.challenge/dec"
        let mine = [part(Self.november.uri, copy.uri, "clone"), part(dec, copy.uri, nil), part("at://x/c/y", "at://me/to.atpota.tracker.number/else", nil)]
        let named = leave(0, mine) { $0 == dec ? "December climb" : "" }
        #expect(named.label == "Also delete my copy (nothing logged yet)" && named.also == 1 && named.note == "It also counts for December climb.")
        #expect(leave(0, mine, nil).note == "It also counts for another challenge.")
        #expect(leave(0, mine) { _ in "   " }.note == "It also counts for another challenge.")
        let two = mine + [part("at://b/c/z", copy.uri, nil)]
        #expect(leave(0, two, nil).also == 2 && leave(0, two, nil).note == "It also counts for 2 other challenges.")
        #expect(leave(0, mine + [part(dec, copy.uri, nil)], nil).also == 1, "listed twice")
        #expect(leave(0, [part(Self.november.uri, copy.uri, "clone")], nil) == LeaveModel(copy: true, entries: 0, label: "Also delete my copy (nothing logged yet)", also: 0, note: ""))
        let notCopy = ChallengeEdit.leaveModel(challenge: G.autumn, participation: bind, tracker: try p.tracker("Run"), entries: 0, participations: two, locale: l)
        #expect(!notCopy.copy && notCopy.also == 0 && notCopy.note == "")
    }

    // MARK: - js-groups-edit.json

    @Test func everyEditRowAsTheJSAnswers() throws {
        let fixture = try G.load("js-groups-edit")
        var rows = Mismatches()
        let lock = try F.object(fixture["lock"])
        for l in EditLock.allCases { rows.checkText(l.rawValue, lock["\(l)"]?.stringValue, "LOCK.\(l)") }
        rows.check(lock.count, EditLock.allCases.count, "LOCK's size")

        for row in try F.rows(fixture["joined"]) {
            let count: Double? = row["string"]?.boolValue == true ? jsNumber(row["count"]) : try F.num(row["count"])
            // JS answers a number; past `Int` the port holds `Int.max` (or 0 below).
            let want = try F.num(row["r"]).map { jsInt(saturating: $0) }
            rows.check(ChallengeEdit.othersJoined(count, ownerIn: try F.bool(row["ownerIn"])), want, "othersJoined \(row)")
        }

        let values = try F.list(fixture["values"]).map { ChallengeValue(raw: try F.object($0)) }
        let reals: [Double] = [12.5, 31.7, 100, 0.05, 1.005, 0, -1, .nan, .infinity, 1e19, 1e300]
        for (i, row) in try F.rows(fixture["targets"]).enumerated() {
            let v = values[i]
            let f = ChallengeEdit.targetField(v)
            let want = row["field"].flatMap(\.arrayValue)
            if let want {
                rows.check(f?.kind.rawValue, want[0].stringValue, "targetField kind \(i)")
                rows.check(f?.value, try F.num(want[1]), "targetField value \(i)")
                rows.checkText(f?.unit, want[2].stringValue, "targetField unit \(i)")
                rows.check(f?.step, try F.num(want[3]), "targetField step \(i)")
            } else {
                rows.check(f == nil, true, "targetField \(i) is none")
            }
            for (j, stored) in try F.list(row["stored"]).enumerated() {
                rows.check(ChallengeEdit.targetToStored(v, reals[j]), try F.num(stored), "targetToStored \(i) of \(reals[j])")
            }
        }

        for row in try F.rows(fixture["models"]) {
            let i = try F.int(row["vi"])
            let c = RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.challenge/e\(i)", rkey: "e\(i)", collection: TrackerCollection.challenge.nsid,
                               value: values[i].raw)
            let now = try G.instant(row["now"])
            let m = ChallengeEdit.editModel(c, now: now, others: row["others"]?.intValue, cal: Self.cal)
            let want = try F.object(row["model"])
            let label = "editModel \(i) at \(row["now"] ?? .null) others \(row["others"] ?? .null)"
            rows.check(m.phase.rawValue, want["phase"]?.stringValue, "\(label) phase")
            for (name, got) in [("start", m.start), ("end", m.end)] {
                let w = try F.list(want[name])
                rows.check(got.editable, try F.bool(w[0]), "\(label) \(name).editable")
                rows.checkText(got.reason, w[1].stringValue, "\(label) \(name).reason")
                rows.checkText(got.min, w[2].stringValue, "\(label) \(name).min")
            }
            if let t = want["target"]?.arrayValue {
                rows.check(m.target?.kind.rawValue, t[0].stringValue, "\(label) target.kind")
                rows.check(m.target?.value, try F.num(t[1]), "\(label) target.value")
                rows.checkText(m.target?.unit, t[2].stringValue, "\(label) target.unit")
                rows.check(m.target?.step, try F.num(t[3]), "\(label) target.step")
                rows.check(m.target?.editable, t[4].boolValue, "\(label) target.editable")
                rows.checkText(m.target?.reason, t[5].stringValue, "\(label) target.reason")
            } else {
                rows.check(m.target == nil, true, "\(label) target is none")
            }

            let d = try F.object(row["draft"])
            let draft = ChallengeEditDraft(name: d["name"]?.stringValue, about: d["about"]?.stringValue, start: d["start"]?.stringValue,
                                           end: d["end"]?.stringValue, target: d["target"]?.stringValue)
            let (fields, problem) = ChallengeEdit.editFields(c, draft: draft, model: m)
            if let p = row["problem"]?.arrayValue {
                rows.check(problem?.field.rawValue, p[0].stringValue, "\(label) problem.field \(d)")
                rows.checkText(problem?.message, p[1].stringValue, "\(label) problem.message")
                rows.check(fields == nil, true, "\(label) no fields with a problem")
            } else {
                rows.check(problem == nil, true, "\(label) no problem \(problem.map(\.message) ?? "")")
                let f = try F.object(row["fields"])
                rows.checkText(fields?.name, f["name"]?.stringValue, "\(label) name")
                rows.check(Self.change(fields?.description), Self.change(f["description"]), "\(label) description")
                rows.check(Self.change(fields?.startDate), Self.change(f["startDate"]), "\(label) startDate")
                rows.check(Self.change(fields?.endDate), Self.change(f["endDate"]), "\(label) endDate")
                rows.check(G.written(fields?.goal.map { .object($0.raw) }), G.written(f["goal"]), "\(label) goal")
            }
        }

        for (i, row) in try F.rows(fixture["leaves"]).enumerated() {
            let challenge = row["challenge"]?.objectValue.map { o in
                RepoRecord(uri: o["uri"]?.stringValue ?? "", rkey: "c", collection: TrackerCollection.challenge.nsid, value: [:])
            }
            let participation = row["participation"]?.objectValue.map { o in
                RepoRecord(uri: "at://me/p/x", rkey: "x", collection: TrackerCollection.challengeParticipant.nsid, value: o["value"]?.objectValue ?? [:])
            }
            let tracker = row["tracker"]?.objectValue.map { o in
                RepoRecord(uri: o["uri"]?.stringValue ?? "", rkey: "t", collection: TrackerCollection.number.nsid, value: o["value"]?.objectValue ?? [:])
            }
            let participations = (row["participations"]?.arrayValue ?? []).map { p in
                RepoRecord(uri: "at://me/p/y", rkey: "y", collection: TrackerCollection.challengeParticipant.nsid, value: p.objectValue?["value"]?.objectValue ?? [:])
            }
            let names = ["at://ana/to.atpota.tracker.challenge/dec": "December climb", "at://x/c/y": "   ", "at://b/c/z": ""]
            let nameOf: ((String) -> String?)? = row["named"]?.boolValue == true ? { names[$0] ?? "" } : nil
            let m = ChallengeEdit.leaveModel(challenge: challenge, participation: participation, tracker: tracker, entries: try F.int(row["entries"]),
                                             participations: participations, nameOf: nameOf, locale: G.enUS)
            let want = try F.list(row["r"])
            rows.check(m.copy, try F.bool(want[0]), "leaveModel \(i) copy")
            rows.check(m.entries, try F.int(want[1]), "leaveModel \(i) entries")
            rows.checkText(m.label, want[2].stringValue, "leaveModel \(i) label")
            rows.check(m.also, try F.int(want[3]), "leaveModel \(i) also")
            rows.checkText(m.note, want[4].stringValue, "leaveModel \(i) note")
        }
        rows.report("js-groups-edit")
        G.note("edit", rows)
    }

    /// A field change as text: nil left out, `remove`, or `set <value>`.
    private static func change(_ c: FieldChange<String>?) -> String {
        switch c {
        case nil: "unchanged"
        case .remove?: "remove"
        case .set(let value)?: "set \(value.utf8.map(String.init).joined(separator: ","))"
        }
    }

    private static func change(_ json: JSONValue?) -> String {
        guard let o = json?.objectValue else { return "unchanged" }
        if o["remove"]?.boolValue == true { return "remove" }
        return "set \((o["set"]?.stringValue ?? "").utf8.map(String.init).joined(separator: ","))"
    }
}
