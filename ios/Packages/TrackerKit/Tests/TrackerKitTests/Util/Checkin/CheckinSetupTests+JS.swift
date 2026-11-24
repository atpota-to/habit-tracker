import Foundation
import Testing
@testable import TrackerKit

/// Every row of `js-checkin-setup.json`, `js-checkin-setup-trackers.json`
/// and the two `js-checkin-setup-pause*.json`, against the port.
extension CheckinSetupTests {
    static func ints(_ value: JSONValue?) throws -> [Int] {
        try F.F.list(value).map { try F.F.int($0) }
    }

    @Test func theWordsMatchTheJS() throws {
        let root = try F.load("js-checkin-setup")
        var rows = Mismatches()
        for row in try F.F.lists(root["howMany"]) {
            rows.checkText(S.howMany(row[0]), row[1].stringValue, "howMany \(row[0])")
        }
        for row in try F.F.lists(root["joins"]) {
            let list = (row[0].arrayValue ?? []).map(\.stringValue)
            rows.checkText(S.joinWords(list), row[1].stringValue, "joinWords \(row[0])")
        }
        for row in try F.F.lists(root["clocks"]) {
            rows.checkText(S.cleanClock(row[0].stringValue), row[1].stringValue, "cleanClock \(row[0])")
        }
        for row in try F.F.lists(root["cleanTimes"]) {
            rows.checkLines(S.cleanTimes(try F.strings(row[0])), try F.strings(row[1]), "cleanTimes \(row[0])")
        }
        for row in try F.F.lists(root["days"]) {
            let list = row[0].arrayValue ?? []
            rows.check(S.cleanDays(list), try Self.ints(row[1]), "cleanDays \(row[0])")
            rows.checkJSON(F.json(S.daysPhrase(list)), row[2], "daysPhrase \(row[0])")
        }
        for row in try F.F.lists(root["trackerCounts"]) {
            rows.checkText(S.trackerCount(try F.F.int(row[0])), row[1].stringValue, "trackerCount \(row[0])")
        }
        for row in try F.F.lists(root["windows"]) {
            rows.checkJSON(F.json(S.windowOf(F.device(row[0]))), row[1], "windowOf \(row[0])")
        }
        for (i, o) in try F.F.rows(root["schedules"]).enumerated() {
            let c = F.checkin(o["checkin"])
            rows.checkText(S.scheduleWords(c, device: F.device(o["device"])), o["words"]?.stringValue, "scheduleWords \(i) \(o["checkin"] ?? .null)")
            rows.checkText(S.checkinName(c), o["name"]?.stringValue, "checkinName \(i)")
        }
        for row in try F.F.lists(root["suggestTime"]) {
            rows.checkText(S.suggestTime(try F.strings(row[0])), row[1].stringValue, "suggestTime \(row[0])")
        }
        for row in try F.F.lists(root["suggestName"]) {
            rows.checkText(S.suggestName(try F.strings(row[0]), time: try F.F.string(row[1])), row[2].stringValue, "suggestName \(row[0]) \(row[1])")
        }
        for row in try F.F.lists(root["moves"]) {
            let list = try F.strings(row[0])
            let uri = try F.F.string(row[1])
            let delta = try F.F.int(row[2])
            let got = try F.F.bool(row[3])
                ? S.moveIn(list, uri: uri, delta: delta, isShown: { $0 != "gone" })
                : S.moveIn(list, uri: uri, delta: delta)
            let json: JSONValue = got.map { .object(["list": .array($0.list.map(JSONValue.string)), "index": .int($0.index), "total": .int($0.total)]) } ?? .null
            rows.checkJSON(json, row[4], "moveIn \(row)")
        }
        for row in try F.F.lists(root["moved"]) {
            rows.checkText(S.movedWords(try F.F.string(row[0]), delta: try F.F.int(row[1]), index: try F.F.int(row[2]), total: try F.F.int(row[3])),
                           row[4].stringValue, "movedWords \(row)")
        }
        for row in try F.F.lists(root["saved"]) {
            rows.checkLines(S.savedTrackerUris(try F.strings(row[0])), try F.strings(row[1]), "savedTrackerUris \(row[0])")
        }
        for row in try F.F.lists(root["crosses"]) {
            rows.check(S.windowCrossesMidnight(CheckinWindow(from: row[0].stringValue, to: row[1].stringValue)), try F.F.bool(row[2]),
                       "windowCrossesMidnight \(row)")
        }
        F.note("setup words", rows)
        rows.report("checkinSetup words")
    }

    @Test func theDraftsMatchTheJS() throws {
        let root = try F.load("js-checkin-setup")
        var rows = Mismatches()
        let run = TrackerRef(uri: "at://did:plc:test/to.atpota.tracker.number/run", rkey: "run", collection: "to.atpota.tracker.number",
                             value: ["name": "Run", "prompt": "How far did you run? "])
        let water = TrackerRef(uri: "at://did:plc:test/to.atpota.tracker.number/water", rkey: "water", collection: "to.atpota.tracker.number",
                               value: ["name": "Water"])
        let byUri = F.byUri([run, water])
        for (i, o) in try F.F.rows(root["drafts"]).enumerated() {
            let c = F.checkin(o["checkin"])
            let device = F.device(o["device"])
            // A suggestion of `null` is the JS's `undefined`: the default.
            let initial = o["suggest"]?.stringValue.map { S.draftFrom(c, device: device, suggest: $0) } ?? S.draftFrom(c, device: device)
            let wantInitial = try F.draft(o["initial"])
            rows.checkJSON(F.json(initial), F.json(wantInitial), "draftFrom \(i)")
            let d = try F.draft(o["draft"])
            rows.checkJSON(.object(S.scheduleFromDraft(d).raw), o["schedule"], "scheduleFromDraft \(i)")
            rows.checkJSON(F.json(S.deviceFromDraft(d)), o["saves"], "deviceFromDraft \(i)")
            let key = S.draftKey(d)
            if CheckinSchedule(raw: ["kind": .string(d.kind)]).kind != nil {
                // A kind this app knows: the JS's own text.
                rows.checkText(key, o["key"]?.stringValue, "draftKey \(i)")
            } else {
                // A kind it does not: the same value, its stored keys in another order.
                rows.checkJSON(try TrackerJSON.decode(Data(key.utf8)), try TrackerJSON.decode(Data((o["key"]?.stringValue ?? "").utf8)), "draftKey \(i)")
            }
            rows.checkText(S.timesNote(d), o["note"]?.stringValue, "timesNote \(i)")
            let opts = try F.F.object(o["opts"])
            let errors = S.validateDraft(d, asked: opts["asked"]?.intValue, missing: opts["missing"]?.intValue ?? 0,
                                         nameHint: opts["nameHint"]?.stringValue ?? "Evening")
            rows.checkJSON(.object(errors.mapValues(JSONValue.string)), o["errors"], "validateDraft \(i)")
            rows.checkJSON(F.json(S.addTimeSlot(d)), o["add"], "addTimeSlot \(i)")
            for remove in try F.F.lists(o["removes"]) {
                let at = try F.F.int(remove[0])
                rows.checkJSON(F.json(S.removeTimeSlot(d, at: at)), remove[1], "removeTimeSlot \(i) at \(at)")
            }
            rows.check(S.isDirty(d, initial: wantInitial, byUri), try F.F.bool(o["dirty"]), "isDirty \(i)")
            let prompts = S.promptChanges(d, byUri).map { [$0.tracker.uri, $0.prompt] }
            rows.check(prompts, try F.F.lists(o["prompts"]).map { try F.strings(.array($0)) }, "promptChanges \(i)")
        }
        for (w, walk) in try F.F.rows(root["walks"]).enumerated() {
            var d = try F.draft(walk["start"])
            for (n, step) in try F.F.rows(walk["steps"]).enumerated() {
                let i = try F.F.int(step["i"])
                switch try F.F.int(step["op"]) {
                case 0: if let p = S.addTimeSlot(d) { d = d.with(p) }
                case 1: if let p = S.removeTimeSlot(d, at: i) { d = d.with(p) }
                default: if d.times.indices.contains(i) { d.times[i] = try F.F.string(step["t"]) }
                }
                rows.checkLines(d.times, try F.strings(step["times"]), "walk \(w) step \(n) times")
                rows.check(d.spare, try F.F.list(step["spare"]).map { try F.F.bool($0) }, "walk \(w) step \(n) spare")
                rows.check(d.timesCount, step["count"]?.intValue, "walk \(w) step \(n) count")
                rows.checkText(S.draftKey(d), step["key"]?.stringValue, "walk \(w) step \(n) key")
            }
        }
        F.note("setup drafts", rows)
        rows.report("checkinSetup drafts")
    }

    @Test func theTrackerRowsMatchTheJS() throws {
        let root = try F.load("js-checkin-setup-trackers")
        let pool = try F.F.list(root["pool"]).map(F.tracker)
        var rows = Mismatches()
        for (k, o) in try F.F.rows(root["cases"]).enumerated() {
            let set = try Self.ints(o["set"]).map { pool[$0] }
            let byUri = F.byUri(set)
            for (j, ask) in try F.F.lists(o["ask"]).enumerated() {
                rows.check(S.canAsk(set[j], healthDevice: nil), try F.F.bool(ask[0]), "canAsk \(k).\(j) \(set[j].uri)")
                rows.checkText(S.notAskedWhy(set[j], healthDevice: nil), ask[1].stringValue, "notAskedWhy \(k).\(j) \(set[j].uri)")
            }
            let included = try F.strings(o["included"])
            let choices = S.trackerChoices(set, included: included, healthDevice: nil).map(F.json)
            rows.checkJSON(.array(choices), o["choices"], "trackerChoices \(k)")
            let list = try F.strings(o["list"])
            let order = S.orderRows(list, byUri, healthDevice: nil).map { row -> JSONValue in
                // The JS's row holds the tracker itself; the fixture its index in the set.
                let index = set.lastIndex { $0.uri == row.uri && $0 == row.tracker }.map(JSONValue.int) ?? .null
                return .object(["uri": .string(row.uri), "tracker": index, "name": .string(row.name), "color": .string(row.color),
                                "archived": .bool(row.archived), "connected": .bool(row.connected), "asked": .bool(row.asked), "why": .string(row.why)])
            }
            rows.checkJSON(.array(order), o["order"], "orderRows \(k)")
            let counts = S.trackerCounts(list, byUri, healthDevice: nil)
            rows.checkJSON(.object(["asked": .int(counts.asked), "missing": .int(counts.missing)]), o["counts"], "trackerCounts \(k)")
            let checkin = try #require(F.checkin(o["checkin"]))
            let asked = S.askedTrackers(checkin, byUri, healthDevice: nil).map { t in set.lastIndex { $0 == t } ?? -1 }
            rows.check(asked, try Self.ints(o["asked"]), "askedTrackers \(k)")
            let device = F.device(o["device"])
            rows.checkJSON(F.json(S.checkinRow(checkin, device: device, byUri: byUri, healthDevice: nil)), o["row"], "checkinRow \(k)")
            rows.checkJSON(F.json(S.checkinRow(checkin, device: device, byUri: nil, healthDevice: nil)), o["bare"], "checkinRow \(k) with no table")
            for toggle in try F.F.lists(o["toggles"]) {
                let got = S.toggleIn(list, uri: try F.F.string(toggle[0]), on: try F.F.bool(toggle[1]), byUri, healthDevice: nil)
                rows.checkLines(got, try F.strings(toggle[2]), "toggleIn \(k) \(toggle[0]) \(toggle[1])")
            }
        }
        F.note("setup trackers", rows)
        rows.report("checkinSetup trackers")
    }

    @Test(arguments: ["js-checkin-setup-pause", "js-checkin-setup-pause-santiago"])
    func thePauseWordsMatchTheJS(_ file: String) throws {
        let root = try F.load(file)
        let cal = try F.calendar(root)
        let setups = ["en-GB": CheckinSetup(cal: cal, locale: Locale(identifier: "en_GB")),
                      "en-US": CheckinSetup(cal: cal, locale: Locale(identifier: "en_US"))]
        let s = try #require(setups["en-GB"])
        var rows = Mismatches()
        for row in try F.F.lists(root["after"]) {
            let now = try F.date(ms: row[0])
            rows.checkText(s.dayAfter(now, try F.F.int(row[1])), row[2].stringValue, "dayAfter \(row)")
        }
        for row in try F.F.lists(root["ends"]) {
            rows.check(s.pauseEnd(for: row[0].stringValue).map(JSTime.ms), row[1].doubleValue, "pauseEndFor \(row[0])")
        }
        for row in try F.F.lists(root["states"]) {
            let config = CheckinsValue(raw: row[1].isNull ? [:] : ["pausedUntil": row[1]])
            let state = s.pauseState(config, now: try F.date(ms: row[0]))
            rows.check(state.paused, try F.F.bool(row[2]), "pauseState \(row) paused")
            rows.check(state.until.map(JSTime.ms), row[3].doubleValue, "pauseState \(row) until")
        }
        for row in try F.F.lists(root["words"]) {
            let setup = try #require(setups[try F.F.string(row[2])])
            let now = row[1].isNull ? nil : try F.date(ms: row[1])
            let got = setup.untilWords(try F.date(ms: row[0]), now: now)
            rows.checkWords(got, try F.F.string(row[3]), "untilWords \(row)")
        }
        F.note(file, rows)
        rows.report(file)
    }
}
