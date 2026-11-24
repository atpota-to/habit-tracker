import Foundation
import Testing
@testable import TrackerKit

/// The `js-checkin-flow-*.json` rows: what checkinFlow.js answered over a
/// drawn pool of trackers and entries, the words that need no tracker, and
/// the preview account's occurrences (checkin-flow.mjs). Words that name a
/// date (a weekday, a long date, a note's title, a period) are compared
/// without what ICU versions disagree about (commas, full stops, the kind
/// of space; 04 §2.0.3); the card's meta and an answer's reading, which
/// carry numbers, are compared exactly.
extension CheckinFlowTests {
    private static func loose(_ s: String?) -> String? {
        s.map(JSCoreFixture.loose)
    }

    // MARK: - js-checkin-flow-numbers.json

    @Test func drawnTrackersAsTheJSReadsThem() throws {
        let fx = try X.load("js-checkin-flow-numbers")
        let trackers = try F.rows(fx["trackers"]).map(X.tracker)
        let pool = try F.list(fx["entries"]).map { try X.entries($0) }
        var m = Mismatches()
        for (i, s) in try F.rows(fx["statics"]).enumerated() {
            let t = trackers[i]
            let row = "t\(i)"
            m.checkText(CheckinFlow.cardKind(t).rawValue, try F.string(s["kind"]), "\(row) cardKind")
            m.checkLines(CheckinFlow.vocabulary(t), try X.strings(s["vocabulary"]), "\(row) vocabulary")
            m.checkLines(CheckinFlow.categories(t), try X.strings(s["categories"]), "\(row) categories")
            m.checkLines(CheckinFlow.ratingOptions(t).map { "\($0.value)|\($0.label)" },
                         try F.lists(s["rating"]).map { "\(try F.int($0[0]))|\(try F.string($0[1]))" }, "\(row) ratingOptions")
            for pair in try F.lists(s["ratingWords"]) {
                let x = try F.number(pair[0])
                m.checkText(flow.ratingWord(t, x), try F.string(pair[1]), "\(row) ratingWord(\(x))")
            }
            m.check(CheckinFlow.isWorkout(t), try F.bool(s["workout"]), "\(row) isWorkout")
            m.checkNumber(CheckinFlow.step(t), try F.num(s["step"]), "\(row) stepFor")
            m.checkNumber(CheckinFlow.weeklySumGoal(t), try F.num(s["weekly"]), "\(row) weeklySumGoal")
            m.checkNumber(CheckinFlow.dailyTarget(t), try F.num(s["daily"]), "\(row) dailyTarget")
            m.checkLines(flow.countPicks(t).map(X.line), try X.pickLines(s["countPicks"]), "\(row) countPicks")
            let entries = pool[i]
            m.checkLines(entries.map { F.text(CheckinFlow.realValue(t, $0)) }, try F.list(s["real"]).map { F.text(try F.num($0)) }, "\(row) realValue")
            for q in try F.lists(s["questions"]) {
                let kind = q[0].stringValue.flatMap(CardKind.init(rawValue:))
                let day = q[1].stringValue
                m.checkText(CheckinFlow.question(t, kind: kind, day: day), try F.string(q[2]), "\(row) questionFor(\(kind?.rawValue ?? "-"), \(day ?? "-"))")
            }
            for q in try F.lists(s["noLabels"]) {
                let kind = q[0].stringValue.flatMap(CardKind.init(rawValue:))
                let day = q[1].stringValue
                m.checkText(CheckinFlow.noLabel(t, kind: kind, day: day), q[2].stringValue, "\(row) noLabelFor(\(kind?.rawValue ?? "-"), \(day ?? "-"))")
            }
            for q in try F.lists(s["footHints"]) {
                let kind = try #require(CardKind(rawValue: try F.string(q[0])))
                m.checkText(CheckinFlow.footHint(kind, t, rows: try F.int(q[1])), q[2].stringValue, "\(row) footHintFor(\(kind), \(q[1]))")
            }
        }
        m.report("checkinFlow.js on drawn trackers")
        X.note("drawn trackers", m)
    }

    @Test func drawnDaysAsTheJSReadsThem() throws {
        let fx = try X.load("js-checkin-flow-numbers")
        let trackers = try F.rows(fx["trackers"]).map(X.tracker)
        let pool = try F.list(fx["entries"]).map { try X.entries($0) }
        var m = Mismatches()
        for d in try F.rows(fx["days"]) {
            let ti = try F.int(d["t"])
            let t = trackers[ti], es = pool[ti]
            let date = try F.string(d["date"])
            let row = "t\(ti) \(date)"
            let index = { (e: EntryRef?) -> String in e.flatMap { e in es.firstIndex { $0 == e } }.map(String.init) ?? "-" }
            m.checkLines(flow.amountPicks(t, es, date: date).map(X.line), try X.pickLines(d["amountPicks"]), "\(row) amountPicks")
            m.checkNumber(flow.amountStart(t, es, date: date), try F.num(d["amountStart"]), "\(row) amountStart")
            m.checkNumber(flow.weekSum(t, es, date: date), try F.num(d["weekSum"]), "\(row) weekSum")
            m.checkNumber(flow.weekSum(t, es, date: date, excludeDate: date), try F.num(d["weekSumEx"]), "\(row) weekSum excluding the day")
            m.checkNumber(flow.weekSum(t, es, date: date, excludeDate: "2026-10-17"), try F.num(d["weekSumEx17"]), "\(row) weekSum excluding the 17th")
            for meta in try F.lists(d["meta"]) {
                let kind = try #require(CardKind(rawValue: try F.string(meta[0])))
                m.checkText(flow.cardMeta(t, kind: kind, entries: es, date: date), meta[1].stringValue, "\(row) cardMeta(\(kind))")
            }
            m.check(flow.runOfDays(es, date: date), try F.int(d["run"]), "\(row) runOfDays")
            for s in try F.lists(d["series"]) {
                let today = s[0].stringValue
                let want = try F.object(s[1])
                let got = flow.weekSeries(t, es, date: date, today: today)
                let what = "\(row) weekSeries(today \(today ?? "-"))"
                m.checkLines(got.labels, try X.strings(want["labels"]), "\(what) labels")
                m.checkLines(got.longLabels.map(JSCoreFixture.loose), try X.strings(want["longLabels"]).map(JSCoreFixture.loose), "\(what) longLabels")
                m.checkLines(got.values.map(F.text), try F.list(want["values"]).map { F.text(try F.num($0)) }, "\(what) values")
                m.check("\(got.todayIndex) \(got.todayEmpty)", "\(try F.int(want["todayIndex"])) \(try F.bool(want["todayEmpty"]))", "\(what) today")
                m.checkText(JSCoreFixture.loose(got.beforeWord), JSCoreFixture.loose(try F.string(want["beforeWord"])), "\(what) beforeWord")
                m.checkText(flow.ratingWeekNote(t, got), s[2].stringValue, "\(what) ratingWeekNote")
            }
            let note = CheckinFlow.lastNoteBefore(es, date: date)
            let wantNote = d["lastNote"]?.arrayValue
            m.checkText(note.map { "\($0.text)|\($0.date)" }, try wantNote.map { "\(try F.string($0[0]))|\(try F.string($0[1]))" }, "\(row) lastNoteBefore")
            m.checkText(note.map { flow.noteTitle($0.date, date: date) }.map(JSCoreFixture.loose), Self.loose(d["noteTitle"]?.stringValue),
                        "\(row) noteTitle")
            let last = CheckinFlow.lastSessionBefore(es, date: date)
            let wantLast = d["lastSession"]?.arrayValue
            m.checkText(last.map { "\($0.date)|\($0.rows.map(index).joined(separator: ","))" },
                        try wantLast.map { "\(try F.string($0[0]))|\(try F.list($0[1]).map { String(try F.int($0)) }.joined(separator: ","))" },
                        "\(row) lastSessionBefore")
            let ex = try F.list(d["lastSessionEx"])
            let exclude = try X.strings(ex[0])
            let lastEx = CheckinFlow.lastSessionBefore(es, date: date, exclude: exclude)
            m.checkText(lastEx.map { "\($0.date)|\($0.rows.map(index).joined(separator: ","))" },
                        ex[1].isNull ? nil : "\(try F.string(ex[1]))|\(try F.list(ex[2]).map { String(try F.int($0)) }.joined(separator: ","))",
                        "\(row) lastSessionBefore excluding \(exclude)")
            m.checkText(index(CheckinFlow.dayEntry(es, date: date)), d["dayEntry"]?.intValue.map(String.init) ?? "-", "\(row) dayEntry")
            m.checkText(index(CheckinFlow.gameSessionOn(es, date: date)), d["game"]?.intValue.map(String.init) ?? "-", "\(row) gameSessionOn")
            let gameEx = try F.list(d["gameEx"])
            m.checkText(index(CheckinFlow.gameSessionOn(es, date: date, exclude: try X.strings(gameEx[0]))), gameEx[1].intValue.map(String.init) ?? "-",
                        "\(row) gameSessionOn excluding")
            let onDay = es.filter { $0.value["date"]?.stringValue == date }
            m.checkLines(flow.sessionRows(t, onDay).map { "\($0.id)|\($0.name)|\($0.detail)" },
                         try F.lists(d["rows"]).map { "\(try F.string($0[0]))|\(try F.string($0[1]))|\(try F.string($0[2]))" }, "\(row) sessionRows")
        }
        m.report("checkinFlow.js on drawn days")
        X.note("drawn days", m)
    }

    @Test func drawnAnswersAsTheJSReadsThem() throws {
        let fx = try X.load("js-checkin-flow-numbers")
        let trackers = try F.rows(fx["trackers"]).map(X.tracker)
        let pool = try F.list(fx["entries"]).map { try X.entries($0) }
        var m = Mismatches()
        for (i, a) in try F.rows(fx["answers"]).enumerated() {
            let ti = try F.int(a["t"])
            let t = trackers[ti], es = pool[ti]
            let kind = try #require(CardKind(rawValue: try F.string(a["kind"])))
            let status = try #require(AnswerStatus(rawValue: try F.string(a["status"])))
            var previous: (date: String, rows: [EntryRef])?
            if let p = a["previous"]?.arrayValue { previous = (try F.string(p[0]), try X.picked(p[1], from: es)) }
            let answer = AnswerInput(status: status, entries: try X.picked(a["entries"], from: es), allEntries: es, previous: previous,
                                     running: try F.bool(a["running"]), date: a["date"]?.stringValue, today: a["today"]?.stringValue)
            let got = flow.answerReading(t, kind: kind, answer: answer)
            let want = try F.list(a["r"])
            m.checkLines([got.strip, got.value, got.extra ?? "-"],
                         [try F.string(want[0]), try F.string(want[1]), want[2].stringValue ?? "-"],
                         "answer \(i): t\(ti) \(kind) \(status)")
        }
        m.report("answerReading on drawn answers")
        X.note("drawn answers", m)
    }

    // MARK: - js-checkin-flow-words.json

    @Test func wordsAsTheJSSaysThem() throws {
        let fx = try X.load("js-checkin-flow-words")
        var m = Mismatches()
        for r in try F.lists(fx["dayWords"]) {
            let day = r[0].stringValue, today = r[1].stringValue
            let f = X.flow(try F.string(r[2]))
            let what = "\(day ?? "null") beside \(today ?? "null") in \(r[2])"
            m.checkText(JSCoreFixture.loose(f.dayWord(day, today: today)), JSCoreFixture.loose(try F.string(r[3])), "dayWord \(what)")
            m.checkText(JSCoreFixture.loose(f.sameAsTitle(day, today: today)), JSCoreFixture.loose(try F.string(r[4])), "sameAsTitle \(what)")
            // The JS's `noteTitle` takes a date it hands to `dayWord`; ours a day key.
            if let today {
                m.checkText(JSCoreFixture.loose(f.noteTitle(day, date: today)), JSCoreFixture.loose(try F.string(r[5])), "noteTitle \(what)")
            }
        }
        for r in try F.lists(fx["dates"]) {
            let f = X.flow(try F.string(r[1]))
            guard let day = r[0].stringValue else { continue }
            m.checkText(JSCoreFixture.loose(f.weekdayName(day)), JSCoreFixture.loose(try F.string(r[2])), "weekdayName \(day) in \(r[1])")
            m.checkText(JSCoreFixture.loose(f.longDate(day)), JSCoreFixture.loose(try F.string(r[3])), "longDate \(day) in \(r[1])")
        }
        for r in try F.lists(fx["queueTitles"]) {
            let now = r[2].intValue.map(JSCoreFixture.date(ms:))
            m.checkText(flow.queueTitle(r[0].stringValue, today: r[1].stringValue, now: now), try F.string(r[3]), "queueTitle \(r)")
        }
        for r in try F.lists(fx["hints"]) {
            let kind = try #require(CardKind(rawValue: try F.string(r[0])))
            m.checkText(CheckinFlow.hint(kind, desktop: try F.bool(r[1]), dayLabel: r[2].stringValue), r[3].stringValue, "hintFor \(r)")
        }
        for r in try F.lists(fx["keys"]) {
            m.checkText(CheckinFlow.keysLine(rating: try F.int(r[0]), note: try F.bool(r[1]), reviewing: try F.bool(r[2]), later: try F.bool(r[3])),
                        try F.string(r[4]), "keysLine \(r)")
        }
        for r in try F.lists(fx["numberWords"]) {
            m.checkText(CheckinFlow.numberWord(try F.number(r[0])), try F.string(r[1]), "numberWord \(r[0])")
        }
        for r in try F.lists(fx["summaryLines"]) {
            m.checkText(CheckinFlow.summaryLine(answered: try F.int(r[0]), skipped: try F.int(r[1]), later: try F.int(r[2]), open: try F.int(r[3]),
                                                desktop: try F.bool(r[4])), try F.string(r[5]), "summaryLine \(r)")
        }
        for r in try F.lists(fx["periods"]) {
            let f = X.flow(try F.string(r[2]))
            m.checkText(JSCoreFixture.loose(f.challengePeriodWords(start: r[0].stringValue, end: r[1].stringValue)), JSCoreFixture.loose(try F.string(r[3])),
                        "challengePeriodWords \(r)")
        }
        for r in try F.lists(fx["races"]) {
            let board = try F.lists(r[0]).map { (rank: $0[0].intValue, you: try F.bool($0[1])) }
            m.check(CheckinFlow.raceRank(board), r[1].intValue, "raceRank \(r[0])")
        }
        for r in try F.lists(fx["raceTitles"]) {
            m.checkText(CheckinFlow.raceTitle(r[0].stringValue, rank: r[1].intValue), try F.string(r[2]), "raceTitle \(r)")
        }
        for r in try F.lists(fx["laterWords"]) {
            let c = r[0].objectValue.map { CheckinDef(raw: ["schedule": .object($0)]) }
            m.checkText(CheckinFlow.laterWords(c), try F.string(r[1]), "laterWords \(r[0])")
        }
        for r in try F.lists(fx["streaks"]) {
            let c = r[0].objectValue.map { CheckinDef(raw: ["schedule": .object($0)]) }
            let unit = try #require(SchedulePeriod(rawValue: try F.string(r[2])))
            let got = CheckinFlow.streakWords(c, StreakResult(length: try F.int(r[1]), unit: unit))
            let want = r[3].objectValue
            m.checkText(got.map { "\($0.value)|\($0.rule)" }, try want.map { "\(try F.string($0["value"]))|\(try F.string($0["rule"]))" }, "streakWords \(r)")
        }
        for r in try F.lists(fx["privacy"]) {
            let trackers = try F.lists(r[0]).map { pair -> TrackerRef in
                var value: JSONObject = [:]
                if let name = pair[0].stringValue { value["name"] = .string(name) }
                if let visibility = pair[1].stringValue { value["visibility"] = .string(visibility) }
                return X.trackerRef(.number, value)
            }
            let got = CheckinFlow.privacySentence(trackers)
            let want = r[1].objectValue
            m.checkText(got.map { "\($0.kind)|\($0.text)" }, try want.map { "\(try F.string($0["kind"]))|\(try F.string($0["text"]))" }, "privacySentence \(r[0])")
        }
        for r in try F.lists(fx["takesNote"]) {
            let kind = try #require(CardKind(rawValue: try F.string(r[0])))
            m.check(CheckinFlow.takesNote(kind), try F.bool(r[1]), "takesNote \(kind)")
        }
        m.checkLines(CardKind.allCases.map(\.rawValue), try X.strings(fx["cardKinds"]), "CARD_KINDS")
        m.checkLines(CheckinFlow.appendingKinds.map(\.rawValue), try X.strings(fx["appending"]), "APPENDING_KINDS")
        m.report("checkinFlow.js's words")
        X.note("words", m)
    }

    @Test func clocksAndRowsAsTheJSReadsThem() throws {
        let fx = try X.load("js-checkin-flow-words")
        var m = Mismatches()
        for r in try F.lists(fx["sessionTimes"]) {
            let got = flow.sessionTimes(date: try F.string(r[0]), seconds: try F.number(r[1]), now: JSCoreFixture.date(ms: try F.int(r[2])),
                                        startedAt: r[3].stringValue)
            let want = try r[4].arrayValue.map { "\(try F.int($0[0]))-\(try F.int($0[1]))" }
            m.checkText(got.map { "\(JSCoreFixture.ms($0.startedAt))-\(JSCoreFixture.ms($0.endedAt))" }, want, "sessionTimesFor \(r)")
        }
        for r in try F.lists(fx["clockOnCard"]) {
            let running = r[0].stringValue.map { RunningClock(trackerUri: "at://did:plc:test/to.atpota.tracker.time/reading", startedAt: $0, category: "Fiction") }
            m.check(flow.clockOnCard(running, uri: r[1].stringValue, date: r[2].stringValue), try F.bool(r[3]), "clockOnCard \(r)")
        }
        for (i, r) in try F.lists(fx["clockSessions"]).enumerated() {
            let record = try #require(OccurrenceRecord(json: r[0]))
            let occ = try #require(flow.model.readOccurrence(record), "row \(i): no occurrence")
            let pool = try X.entries(r[1])
            let got = flow.clockSession(occ, entries: pool).flatMap { e in pool.firstIndex { $0 == e } }
            m.check(got, r[2].intValue, "clockSessionFor row \(i)")
        }
        for (i, r) in try F.lists(fx["details"]).enumerated() {
            let fields = try F.rows(r[0]).map(FieldDef.init(raw:))
            let entry = X.entryRef(rkey: "d", value: ["fields": r[1]])
            m.checkText(flow.rowDetail(fields, entry, skipKey: r[2].stringValue), try F.string(r[3]), "rowDetail row \(i)")
        }
        let rowsOf = { (value: JSONValue) throws -> [EntryRef] in
            try F.list(value).enumerated().map { k, fields in X.entryRef(rkey: "r\(k)", value: ["fields": fields]) }
        }
        for (i, r) in try F.lists(fx["sameRows"]).enumerated() {
            m.check(CheckinFlow.sameRows(try rowsOf(r[0]), try rowsOf(r[1])), try F.bool(r[2]), "sameRows row \(i)")
        }
        for (i, r) in try F.lists(fx["rowChanges"]).enumerated() {
            let entries = try rowsOf(r[0])
            let rows = try F.list(r[1]).map { try F.rows($0).map(FieldValue.init(raw:)) }
            let c = CheckinFlow.rowChanges(entries, rows: rows)
            let want = try F.object(r[2])
            let at = { (e: EntryRef) in entries.firstIndex(of: e) ?? -1 }
            m.check(c.keep.map(at), try F.list(want["keep"]).map { try F.int($0) }, "rowChanges row \(i) keep")
            m.check(c.edit.map(\.entry).map(at), try F.lists(want["edit"]).map { try F.int($0[0]) }, "rowChanges row \(i) edit")
            m.check(c.edit.map(\.fields), try F.lists(want["edit"]).map { rows[try F.int($0[1])] }, "rowChanges row \(i) edit fields")
            m.check(c.add.count, try F.int(want["add"]), "rowChanges row \(i) add")
            m.check(c.remove.map(at), try F.list(want["remove"]).map { try F.int($0) }, "rowChanges row \(i) remove")
        }
        m.report("checkinFlow.js's clocks and rows")
        X.note("clocks and rows", m)
    }

    // MARK: - js-checkin-flow-occurrences.json and js-checkin-flow-sequences.json

    private static func accounts(_ fx: JSONObject, extra: JSONObject, extraOn: [String]) throws -> [X.Account] {
        try F.rows(fx["sources"]).map { try X.account(source: $0, extra: extra, extraOn: extraOn) }
    }

    /// One source a test, so the sources run side by side: a call reads
    /// every record of the account several times over, which takes some
    /// milliseconds in a debug build.
    @Test(arguments: 0..<7) func whichOccurrenceOpensAsTheJSDecides(source: Int) throws {
        let fx = try X.load("js-checkin-flow-occurrences")
        let extra = try F.object(fx["extra"])
        let sources = try F.rows(fx["sources"])
        try #require(sources.count == 7, "the fixture has \(sources.count) sources")
        let a = try X.account(source: sources[source], extra: extra, extraOn: try X.strings(fx["extraOn"]))
        var m = Mismatches()
        for r in try F.lists(fx["resolves"]) where try F.int(r[0]) == source {
            let c = a.checkins[try F.int(r[1])]
            let now = JSCoreFixture.date(ms: try F.int(r[2]))
            var ctx = a.ctx(c.id ?? "")
            let paused = try F.bool(r[3])
            if paused { ctx.pausedUntil = "2026-10-19T08:00:00.000Z" }
            m.checkText(X.line(flow.resolveOccurrence(c, now: now, ctx: ctx, healthDevice: nil)), try X.actionLine(r[4...]),
                        "resolveOccurrence \(c.id ?? "-") of source \(r[0]) at \(ISOTime.string(now))\(paused ? " paused" : "")")
        }
        for r in try F.lists(fx["summaries"]) where try F.int(r[0]) == source {
            m.checkText(flow.summaryOccurrence(checkinId: try F.string(r[1]), records: a.records, today: try F.string(r[2]))?.rkey, r[3].stringValue,
                        "summaryOccurrence \(r)")
        }
        for r in try F.lists(fx["claims"]) where try F.int(r[0]) == source {
            m.checkLines(flow.claimedOn(a.records, checkinId: try F.string(r[1]), date: try F.string(r[2]), except: r[3].stringValue),
                         try X.strings(r[4]), "claimedOn \(r[0...3])")
        }
        m.report("resolveOccurrence, summaryOccurrence and claimedOn on \(sources[source]["variant"]?.stringValue ?? "?")")
        // `no-checkins` has none to open: its rows are the summary's.
        let least = sources[source]["variant"]?.stringValue == "no-checkins" ? 1 : 100
        #expect(m.checked >= least, "the occurrence fixture has lost rows (\(m.checked) checked)")
        X.note("occurrences of source \(source)", m)
    }

    @Test func theSequenceAndItsAnswersAsTheJSReadsThem() throws {
        let occ = try X.load("js-checkin-flow-occurrences")
        let fx = try X.load("js-checkin-flow-sequences")
        let accounts = try Self.accounts(fx, extra: try F.object(occ["extra"]), extraOn: try X.strings(occ["extraOn"]))
        var m = Mismatches()
        for r in try F.lists(fx["sequences"]) {
            let a = accounts[try F.int(r[0])]
            let c = a.checkins[try F.int(r[1])]
            let record = try r[2].stringValue.map { try a.record($0) }
            let later = try F.list(r[3]).map { value -> String in
                let ref = try X.Account.ref(value)
                return Int(ref).map { a.trackers[$0].uri } ?? ref
            }
            let seq = flow.sequenceFor(c, occurrence: record, trackers: a.trackers, entriesByTracker: a.entriesByTracker, later: later,
                                       day: r[4].stringValue, checkinOrder: try F.bool(r[5]), healthDevice: nil)
            m.checkLines(seq.map { "\(a.ref($0.uri))|\($0.status.rawValue)|\($0.later)" },
                         try F.lists(r[6]).map { "\(try X.Account.ref($0[0]))|\(try F.string($0[1]))|\(try F.bool($0[2]))" },
                         "sequenceFor \(c.id ?? "-") of source \(r[0]), \(r[2]), day \(r[4])")
        }
        for r in try F.lists(fx["occEntries"]) {
            let a = accounts[try F.int(r[0])]
            let record = try a.record(try F.string(r[1]))
            let t = a.trackers[try F.int(r[2])]
            let es = a.entries(t)
            let got = flow.occurrenceEntries(record, tracker: t, entries: es).compactMap { e in es.firstIndex(of: e) }
            m.check(got, try F.list(r[3]).map { try F.int($0) }, "occurrenceEntries \(r[1]) \(t.tracker.name)")
        }
        for r in try F.lists(fx["answers"]) {
            let a = accounts[try F.int(r[0])]
            let record = try a.record(try F.string(r[1]))
            let t = a.trackers[try F.int(r[2])]
            let es = a.entries(t)
            let mine = flow.occurrenceEntries(record, tracker: t, entries: es)
            let kind = CheckinFlow.cardKind(t)
            let date = record.value["date"]?.stringValue
            let previous = kind == .workout ? CheckinFlow.lastSessionBefore(es, date: date ?? "", exclude: mine.map(\.rkey)) : nil
            let status = try #require(AnswerStatus(rawValue: try F.string(r[3])))
            let got = flow.answerReading(t, kind: kind, answer: AnswerInput(status: status, entries: mine, allEntries: es, previous: previous,
                                                                            running: try F.bool(r[4]), date: date, today: r[5].stringValue))
            m.checkLines([got.strip, got.value, got.extra ?? "-"],
                         [try F.string(r[6]), try F.string(r[7]), r[8].stringValue ?? "-"],
                         "answerReading \(r[1]) \(t.tracker.name) \(status)")
        }
        m.report("sequenceFor, occurrenceEntries and answerReading on the preview account")
        #expect(m.checked > 800, "the sequence fixture has lost rows (\(m.checked) checked)")
        X.note("sequences", m)
    }
}
