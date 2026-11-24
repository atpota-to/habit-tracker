import Foundation
import Testing
import TrackerKit

/// Every row of the `js-groups-*.json` fixtures (`groups.mjs`) but the
/// edit's, which `ChallengeEditTests` reads: what the web's groups.js
/// answered, against the port.
extension GroupsTests {
    private typealias G = JSGroupsFixture
    private typealias F = JSAnalyticsFixture

    private static let viewers: [String?] = [nil, "did:plc:alex", "did:plc:mira", "did:plc:sam", ""]

    /// 05's `HomeModel.daysFmt`.
    private static func daysFmt(_ n: Double?) -> String {
        let k = jsRound(n.map { $0.isNaN ? 0 : $0 } ?? 0)
        return "\(jsNumberString(k)) \(k == 1 ? "day" : "days")"
    }

    private static func challenge(uri: String, value: JSONObject) -> ChallengeRef {
        RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: TrackerCollection.challenge.nsid, value: value)
    }

    // MARK: - js-groups-words.json

    @Test func everySmallWordAsTheJSAnswers() throws {
        let fixture = try G.load("js-groups-words")
        var rows = Mismatches()
        rows.check(Groups.nameMax, try F.int(fixture["nameMax"]), "NAME_MAX")
        for row in try F.rows(fixture["numbers"]) {
            let n: Double? = try row["s"].map { jsNumber($0) } ?? F.num(row["n"])
            rows.checkText(Groups.ordinal(n), row["ordinal"]?.stringValue, "ordinal \(row)")
            rows.checkText(Groups.joinedCount(n), row["joined"]?.stringValue, "joinedCount \(row)")
        }
        for row in try F.rows(fixture["counts"]) {
            let n = try F.int(row["n"])
            rows.checkText(Groups.peopleWords(n), row["people"]?.stringValue, "peopleWords \(n)")
            rows.checkText(Groups.memberWords(n), row["members"]?.stringValue, "memberWords \(n)")
        }
        for row in try F.rows(fixture["days"]) {
            let s = row["s"]?.stringValue
            rows.checkText(Groups.dayOf(s), row["dayOf"]?.stringValue, "dayOf \(s ?? "undefined")")
            rows.checkText(Groups.dayIso(s), row["dayIso"]?.stringValue, "dayIso \(s ?? "undefined")")
        }
        for row in try F.rows(fixture["tids"]) {
            rows.check(Groups.tidTime(row["k"]?.stringValue), try F.num(row["t"]), "tidTime \(row)")
        }
        for row in try F.rows(fixture["hashes"]) {
            if row["none"] != nil {
                rows.check(Groups.challengeColor(nil).rawValue, row["none"]?.stringValue, "challengeColor(null)")
                rows.check(Groups.challengeColor(Self.challenge(uri: "", value: [:])).rawValue, row["noName"]?.stringValue, "no uri, no name")
                continue
            }
            let k = try F.string(row["k"])
            rows.check(Groups.challengeColor(Self.challenge(uri: k, value: [:])).rawValue, row["uri"]?.stringValue, "hash of uri \(k)")
            rows.check(Groups.hashLabel(k).rawValue, row["uri"]?.stringValue, "hashLabel \(k)")
            rows.check(Groups.challengeColor(Self.challenge(uri: "", value: ["name": .string(k)])).rawValue, row["name"]?.stringValue, "hash of name \(k)")
        }
        for row in try F.rows(fixture["eyebrows"]) {
            let got = row["empty"] != nil
                ? Groups.eyebrowFor(visibility: nil)
                : Groups.eyebrowFor(space: row["space"]?.boolValue ?? false, visibility: row["visibility"]?.stringValue, count: row["count"]?.intValue)
            rows.checkText(got, row["r"]?.stringValue, "eyebrowFor \(row)")
        }
        for row in try F.rows(fixture["lines"]) {
            let got = row["empty"] != nil
                ? Groups.groupLine()
                : Groups.groupLine(members: row["members"]?.intValue, together: row["together"]?.stringValue ?? "",
                                   running: row["running"]?.stringValue ?? "")
            rows.checkText(got, row["r"]?.stringValue, "groupLine \(row)")
        }
        for row in try F.rows(fixture["copies"]) {
            rows.checkText(Groups.copyWords(alsoAsks: row["alsoAsks"]?.stringValue ?? ""), row["r"]?.stringValue, "copyWords \(row)")
        }
        for row in try F.rows(fixture["checkins"]) {
            let c = row["c"]?.objectValue.map { JoinCheckin(id: $0["id"]?.stringValue ?? "", name: $0["name"]?.stringValue ?? "") }
            rows.checkText(Groups.checkinWords(c), row["r"]?.stringValue, "checkinWords \(row)")
        }
        for row in try F.rows(fixture["actions"]) {
            let main = row["main"]?.objectValue.map { ActionMain(kind: $0["kind"]?.stringValue, label: $0["label"]?.stringValue) }
            rows.checkText(Groups.actionWords(main, name: row["name"]?.stringValue), row["r"]?.stringValue, "actionWords \(row)")
        }
        rows.report("js-groups-words")
        G.note("words", rows)
    }

    // MARK: - js-groups-window.json, js-groups-window-auckland.json

    @Test(arguments: ["js-groups-window", "js-groups-window-auckland"])
    func everyWindowAsTheJSAnswers(_ name: String) throws {
        let fixture = try G.load(name)
        let cal = name.hasSuffix("auckland") ? G.auckland : G.london
        var rows = Mismatches()
        for row in try F.rows(fixture["windows"]) {
            let v = row["none"] != nil ? nil : G.challengeValue(row["v"])
            let now = try G.instant(row["now"])
            let label = "\(row["v"] ?? .null) at \(row["now"] ?? .null)"
            rows.check(Groups.phaseOf(v, now: now, cal: cal).rawValue, row["phase"]?.stringValue, "phaseOf \(label)")
            rows.checkText(Groups.whenWords(v, now: now, cal: cal), row["when"]?.stringValue, "whenWords \(label)")
            rows.check(Groups.wholeMonth(v, cal: cal), row["whole"]?.boolValue, "wholeMonth \(label)")
            rows.check(Groups.joinable(v, now: now, cal: cal), row["joinable"]?.boolValue, "joinable \(label)")
            if let w = row["w"]?.arrayValue {
                let got = Groups.windowDays(v, now: now, cal: cal)
                rows.check([got.total, got.elapsed, got.left, got.startsIn], w.map(\.intValue), "windowDays \(label)")
            }
        }
        for row in try F.rows(fixture["days"]) {
            let v = G.challengeValue(row["v"])
            let entries = G.entries(row["entries"])
            let now = try G.instant(row["now"])
            let plain = Groups.daysLogged(entries, v, now: now, cal: cal)
            let misses = Groups.daysLogged(entries, v, now: now, misses: true, cal: cal)
            rows.check([plain.done, plain.of], try F.list(row["r"]).map { try F.int($0) }, "daysLogged \(row)")
            rows.check([misses.done, misses.of], try F.list(row["misses"]).map { try F.int($0) }, "daysLogged misses \(row)")
        }
        rows.report(name)
        G.note(name, rows)
    }

    // MARK: - js-groups-rules.json, js-groups-rules-gb.json

    @Test(arguments: ["js-groups-rules", "js-groups-rules-gb"])
    func everyRuleAsTheJSAnswers(_ name: String) throws {
        let fixture = try G.load(name)
        let locale = name.hasSuffix("-gb") ? G.enGB : G.enUS
        let words = DateWords(locale: locale, cal: G.london)
        var rows = Mismatches()
        /// Words that hold a date: exact but for what ICU versions write differently in one.
        func dated(_ got: String, _ want: JSONValue?, _ label: @autoclosure () -> String) {
            rows.checkText(G.dateWords(got), want?.stringValue.map(G.dateWords), label())
        }
        for row in try F.rows(fixture["rows"]) {
            let none = row["none"] != nil
            let uri = row["uri"]?.stringValue ?? ""
            let c: ChallengeRef? = none ? nil : Self.challenge(uri: uri, value: row["v"]?.objectValue ?? [:])
            let v = c?.challenge
            let now = try row["now"].map { try G.instant($0) } ?? G.nowFriends
            let label = none ? "null" : "\(uri) \(row["v"] ?? .null)"
            rows.checkText(Groups.whatWords(v, locale: locale), row["what"]?.stringValue, "whatWords \(label)")
            dated(Groups.ruleLine(v, words: words), row["rule"], "ruleLine \(label)")
            dated(Groups.ruleSentence(v, now: now, words: words), row["sentence"], "ruleSentence \(label)")
            let line = Groups.rowLine(v, now: now, words: words)
            let want = row["row"]?.objectValue
            dated(line.rule, want?["rule"], "rowLine.rule \(label)")
            rows.checkText(line.when, want?["when"]?.stringValue, "rowLine.when \(label)")
            dated(line.words, want?["words"], "rowLine.words \(label)")
            let notes = try F.list(row["note"])
            rows.checkText(Groups.boardNote(v), notes[0].stringValue, "boardNote \(label)")
            rows.checkText(Groups.boardNote(v, days: true), notes[1].stringValue, "boardNote days \(label)")
            if let target = row["target"] { rows.check(Groups.hasTarget(v), target.boolValue, "hasTarget \(label)") }
            rows.check(Groups.rankOrder(v).rawValue, row["order"]?.stringValue, "rankOrder \(label)")
            rows.check(Groups.boardMeasure(v)?.rawValue, row["measure"]?.stringValue, "boardMeasure \(label)")
            dated(Groups.joinSentence(c, words: words), row["join"], "joinSentence \(label)")
            let tracker = row["tracker"]?.objectValue.map { o in
                RepoRecord(uri: o["uri"]?.stringValue ?? "", rkey: "t", collection: TrackerCollection.number.nsid, value: o["value"]?.objectValue ?? [:])
            }
            dated(Groups.qualifyWords(c, tracker: tracker, words: words), row["qualify"], "qualifyWords \(label)")
            if let color = row["color"] { rows.check(Groups.challengeColor(c, tracker: tracker).rawValue, color.stringValue, "challengeColor \(label)") }
            let glyph = row["glyph"]?.stringValue.flatMap(GlyphName.init(rawValue:))
            rows.check(Groups.challengeGlyph(v, trackerGlyph: glyph).rawValue, row["glyphs"]?.stringValue, "challengeGlyph \(label)")
            let invited = try F.list(row["invited"]).map { try F.bool($0) }
            rows.check(Self.viewers.map { Groups.notInvited(c, viewerDid: $0) }, invited, "notInvited \(label)")
        }
        let figures = try F.list(fixture["figures"]).map { try F.num($0) }
        let kinds = try F.list(fixture["kinds"]).map { try F.string($0) }
        for row in try F.rows(fixture["fmts"]) {
            let v = row["none"] != nil ? nil : G.challengeValue(row["v"])
            let want = try F.object(row["r"])
            for kind in kinds {
                let fmt = Groups.fmtFor(v, kind: kind == "none" ? nil : kind, locale: locale)
                let expected = try F.list(want[kind]).map { try F.string($0) }
                rows.checkLines(figures.map(fmt), expected, "fmtFor \(row["v"] ?? .null) \(kind)")
            }
        }
        rows.report(name)
        G.note(name, rows)
    }

    // MARK: - js-groups-boards.json

    @Test func everyBoardAsTheJSAnswers() throws {
        let fixture = try G.load("js-groups-boards")
        let locale = G.enUS
        let cal = G.london
        var rows = Mismatches()
        for row in try F.rows(fixture["boards"]) {
            let v = G.challengeValue(row["v"])
            let board = try F.list(row["rows"]).map { try G.rankedRow($0) }
            let label = "board \(row["i"] ?? .null)"
            let ranked = Groups.rankRows(board, v)
            let want = try F.lists(row["ranked"]).map { "\(try F.string($0[0]))#\(try F.int($0[1]))" }
            rows.checkLines(ranked.map { "\($0.id)#\($0.rank)" }, want, "rankRows \(label)")
            rows.checkText(Groups.gapWords(ranked, v, locale: locale), row["gap"]?.stringValue, "gapWords \(label)")
            let unit = try F.string(row["unit"])
            rows.checkText(Groups.gapWords(ranked, v, fmt: Groups.fmtFor(v, kind: "reach", locale: locale), unit: unit), row["gapFmt"]?.stringValue,
                           "gapWords fmt \(label)")
            rows.checkText(Groups.gapWords(ranked, v, fmt: Self.daysFmt, unit: ""), row["gapDays"]?.stringValue, "gapWords days \(label)")
            let now = try G.instant(row["now"])
            let standingBoard = Groups.standingFor(v: v, board: ranked, now: now, cal: cal, locale: locale)
            rows.check(standingBoard.map { [$0.strong, $0.rest, $0.kind] }, row["standingBoard"]?.arrayValue?.compactMap(\.stringValue),
                       "standingFor board \(label)")
            let status = try G.status(row["status"])
            let entries = row["entries"].flatMap { $0.isNull ? nil : G.entries($0) }
            let standing = Groups.standingFor(v: v, status: status, entries: entries, now: now, cal: cal, locale: locale)
            rows.check(standing.map { [$0.strong, $0.rest, $0.kind] }, row["standing"]?.arrayValue?.compactMap(\.stringValue), "standingFor \(label)")
            rows.checkText(Groups.boardValue(v, status: status, locale: locale), row["value"]?.stringValue, "boardValue \(label)")
            rows.check(Groups.boardSelfValue(v, status: status, entries: entries, now: now, cal: cal), try F.num(row["self"]), "boardSelfValue \(label)")
            rows.checkText(Groups.togetherWords(board, v, locale: locale), row["together"]?.stringValue, "togetherWords \(label)")
        }
        rows.report("js-groups-boards")
        G.note("boards", rows)
    }

    // MARK: - js-groups-join.json

    @Test func everyJoinAsTheJSAnswers() throws {
        let fixture = try G.load("js-groups-join")
        let words = DateWords(locale: G.enGB, cal: G.london)
        var pool: [String: TrackerRef] = [:]
        for record in try F.list(fixture["pool"]) {
            let t = try G.record(record)
            pool[t.rkey] = t
        }
        var rows = Mismatches()
        for (i, row) in try F.rows(fixture["rows"]).enumerated() {
            let c = try G.challenge(row["c"])
            let trackers = try F.list(row["trackers"]).map { try #require(pool[try F.string($0)]) }
            let checkins = (row["checkins"]?.arrayValue ?? []).map { CheckinDef(raw: $0.objectValue ?? [:]) }
            let m = Groups.joinModel(c, trackers: trackers, checkins: checkins, words: words)
            let want = try F.lists(row["options"])
            rows.checkLines(m.options.map { "\($0.value) | \($0.title) | \(G.dateWords($0.description))" },
                            try want.map { "\(try F.string($0[0])) | \(try F.string($0[1])) | \(G.dateWords(try F.string($0[2])))" }, "joinModel options \(i)")
            rows.checkText(m.defaultValue, row["defaultValue"]?.stringValue, "joinModel default \(i)")
            let copy = try F.list(row["copy"])
            rows.checkText(m.copyTitle, copy[0].stringValue, "copy title \(i)")
            rows.checkText(m.copyDescription, copy[1].stringValue, "copy description \(i)")
            let checkin = row["checkin"]?.objectValue.map { JoinCheckin(id: $0["id"]?.stringValue ?? "?", name: $0["name"]?.stringValue ?? "?") }
            rows.check(m.checkin, checkin, "joinModel checkin \(i)")
            let tracker = try row["tracker"].map { try #require(pool[try F.string($0)]) }
            rows.checkText(Groups.colorTrackerFor(c, tracker: tracker, trackers: trackers)?.uri, row["colorTracker"]?.stringValue, "colorTrackerFor \(i)")
            rows.check(Groups.challengeColor(c, tracker: tracker).rawValue, row["color"]?.stringValue, "challengeColor \(i)")
        }
        rows.report("js-groups-join")
        G.note("join", rows)
    }

    // MARK: - js-groups-draft.json

    @Test func everyDraftAsTheJSAnswers() throws {
        let fixture = try G.load("js-groups-draft")
        let words = DateWords(locale: G.enGB, cal: G.london)
        let pool = try F.list(fixture["pool"]).map { try G.record($0) }
        var rows = Mismatches()
        for (i, row) in try F.rows(fixture["drafts"]).enumerated() {
            let none = row["none"] != nil
            let d = none ? nil : try G.draft(row["d"])
            let now = try G.instant(row["now"])
            let label = "draft \(i) \(row["d"] ?? .null)"
            for (k, step) in [nil, DraftStep.what, .rules, .who].enumerated() {
                let p = Groups.draftProblem(d, trackers: pool, now: now, step: step, cal: G.london)
                let want = row["problems"]?.arrayValue?[k].arrayValue?.compactMap(\.stringValue)
                rows.check(p.map { [$0.step.rawValue, $0.field.rawValue, $0.message] }, want, "draftProblem \(step?.rawValue ?? "all") \(label)")
            }
            let fields = Groups.challengeFields(d, trackers: pool, myDid: row["myDid"]?.stringValue)
            rows.check(G.written(fields.map { .object($0.asValue.raw) }), G.written(row["fields"].flatMap { $0.isNull ? nil : $0 }),
                       "challengeFields \(label)")
            rows.checkText(G.dateWords(Groups.draftRule(d, trackers: pool, words: words)), row["rule"]?.stringValue.map(G.dateWords), "draftRule \(label)")
            if none { continue }
            let m = Groups.metricOf(d, trackers: pool)
            if let want = row["metric"]?.arrayValue {
                rows.check(m?.substrate.rawValue, want[0].stringValue, "metric substrate \(label)")
                rows.check(m?.inputMethod, want[1].stringValue, "metric input \(label)")
                rows.checkText(m?.unit, want[2].stringValue, "metric unit \(label)")
                rows.check(m?.scale, want[3].intValue, "metric scale \(label)")
                rows.check(G.written(m?.rating.map { .object($0.raw) } ?? .null), G.written(want[4]), "metric rating \(label)")
            } else {
                rows.check(m == nil, true, "metricOf \(label) is none")
            }
            let wins = try F.lists(row["wins"]).map { try $0.map { try F.string($0) }.joined(separator: " | ") }
            rows.checkLines(Groups.winOptions(m).map { "\($0.id) | \($0.title) | \($0.description)" }, wins, "winOptions \(label)")
            rows.check(Groups.targetKind(m).rawValue, row["targetKind"]?.stringValue, "targetKind \(label)")
            rows.check(G.written(Groups.goalForWin(d?.win, m, target: d?.target).map(JSONValue.object) ?? .null), G.written(row["goal"] ?? .null),
                       "goalForWin \(label)")
            rows.check(G.written(.object(Groups.scratchTemplate(m))), G.written(row["template"]), "scratchTemplate \(label)")
            rows.checkText(Groups.draftBlocker(d, trackers: pool, now: now, cal: G.london), row["blocker"]?.stringValue, "draftBlocker \(label)")
        }
        rows.report("js-groups-draft")
        G.note("draft", rows)
    }

    // MARK: - js-groups-start.json

    @Test func everyStartingRowAsTheJSAnswers() throws {
        let fixture = try G.load("js-groups-start")
        let words = DateWords(locale: G.enGB, cal: G.london)
        let pool = try F.list(fixture["pool"]).map { try G.record($0) }
        var rows = Mismatches()
        rows.check(Groups.nameMax, try F.int(fixture["nameMax"]), "NAME_MAX")
        let kinds = try F.rows(fixture["scratchKinds"]).map { o in
            [o["id"], o["title"], o["sub"], o["icon"], o["substrate"], o["inputMethod"]].map { $0?.stringValue ?? "?" }.joined(separator: " | ")
        }
        rows.checkLines(Groups.scratchKinds.map { [$0.id, $0.title, $0.sub, $0.icon.rawValue, $0.substrate.rawValue, $0.inputMethod.rawValue].joined(separator: " | ") },
                        kinds, "SCRATCH_KINDS")
        rows.checkLines(Groups.sourceTrackers(pool).map(\.rkey), try F.list(fixture["sources"]).map { try F.string($0) }, "sourceTrackers")

        var metrics: [DraftMetric] = []
        for row in try F.rows(fixture["metrics"]) {
            let m = row["none"] != nil ? nil : try G.metric(row["m"])
            if let m { metrics.append(m) }
            let wins = try F.list(row["wins"]).map { w -> String in
                guard let list = w.arrayValue else { return try F.string(w) }
                return try list.map { try F.string($0) }.joined(separator: " | ")
            }
            rows.checkLines(Groups.winOptions(m).map { "\($0.id) | \($0.title) | \($0.description)" }, wins, "winOptions \(row["m"] ?? .null)")
            rows.check(Groups.targetKind(m).rawValue, row["kind"]?.stringValue, "targetKind \(row["m"] ?? .null)")
            rows.check(G.written(.object(Groups.scratchTemplate(m))), G.written(row["template"]), "scratchTemplate \(row["m"] ?? .null)")
            if row["none"] != nil {
                rows.check(Groups.goalForWin("most", nil) == nil, row["goal"]?.isNull ?? true, "goalForWin of no metric")
            }
        }
        for row in try F.rows(fixture["goals"]) {
            let m = metrics[try F.int(row["mi"])]
            let win = row["win"]?.stringValue
            let target = row["target"]?.stringValue
            rows.check(G.written(Groups.goalForWin(win, m, target: target).map(JSONValue.object) ?? .null), G.written(row["goal"] ?? .null),
                       "goalForWin \(win ?? "null") \(target ?? "undefined") \(m)")
        }
        var byRkey: [String: TrackerRef] = [:]
        for t in pool { byRkey[t.rkey] = t }
        let spaceOf = { (t: TrackerRef) in t.space }
        for row in try F.rows(fixture["parts"]) {
            let t = try row["t"]?.stringValue.map { try #require(byRkey[$0]) }
            let d = row["d"]?.objectValue.map { o in
                ChallengeDraft(start: "", end: "", where: o["where"]?.stringValue.flatMap(DraftWhere.init(rawValue:)) ?? .public, group: o["group"]?.stringValue)
            }
            let label = "\(row["t"] ?? .null) \(row["d"] ?? .null)"
            rows.check(Groups.bindsAsIs(t, d, spaceOf: spaceOf), row["binds"]?.boolValue, "bindsAsIs \(label)")
            rows.check(Groups.setupLeaves(t, d, spaceOf: spaceOf), row["leaves"]?.boolValue, "setupLeaves \(label)")
            let w = Groups.takePartWords(t, d, spaceOf: spaceOf)
            rows.checkLines([w.label, w.description], try F.list(row["words"]).map { try F.string($0) }, "takePartWords \(label)")
        }
        for row in try F.rows(fixture["dates"]) {
            let now = try G.instant(row["now"])
            let dates = Groups.defaultDates(now: now, cal: G.london)
            rows.check([dates.start, dates.end], try F.list(row["dates"]).map { try F.string($0) }, "defaultDates \(row["now"] ?? .null)")
            rows.check(Groups.emptyDraft(now: now, cal: G.london), try G.draft(row["empty"]), "emptyDraft \(row["now"] ?? .null)")
            let empty = try F.object(row["empty"])
            rows.check(Set(empty.keys), ["source", "trackerUri", "kind", "unit", "scale", "win", "target", "name", "start", "end", "where", "group",
                                         "groupName", "invitees", "takePart"], "emptyDraft's keys are the draft's fields")
        }
        for row in try F.rows(fixture["choices"]) {
            let groups = try F.list(row["groups"]).map { g -> (uri: String, name: String?, skey: String?) in
                let o = try F.object(g)
                return (uri: try F.string(o["uri"]), name: o["name"]?.stringValue, skey: o["skey"]?.stringValue)
            }
            let got = Groups.groupChoices(groups, words: words).map { "\($0.value) | \(G.dateWords($0.label))" }
            let want = try F.lists(row["r"]).map { "\(try F.string($0[0])) | \(G.dateWords(try F.string($0[1])))" }
            rows.checkLines(got, want, "groupChoices \(row["groups"] ?? .null)")
        }
        rows.report("js-groups-start")
        G.note("start", rows)
    }
}
