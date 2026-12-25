import Foundation
import Testing
@testable import TrackerKit

@Suite struct ZZProbeChallenges {
    @Test func says() throws {
        let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json"))
        let now = PreviewAccount.now, cal = PreviewAccount.cal, locale = PreviewAccount.locale
        let words = DateWords(locale: locale, cal: cal)
        func num(_ x: Double?) -> JSONValue { x.map { JSONValue.double($0) } ?? .null }
        func str(_ x: String?) -> JSONValue { x.map(JSONValue.string) ?? .null }
        var out: [JSONValue] = []
        for variant in file.objectValue!["variants"]!.objectValue!.keys {
            let a = try PreviewAccount(variant), trackers = a.trackers
            for system in [UnitSystem.metric, .imperial] {
                let viewer = UnitsViewer(system: system, did: a.did)
                for t in trackers {
                    for (start, end) in [("2026-10-01", "2026-10-31"), ("2026-11-01", "2026-11-30"), ("2026-09-07", "2026-10-10")] {
                        var d0 = Groups.emptyDraft(now: now, cal: cal)
                        (d0.source, d0.trackerUri, d0.start, d0.end, d0.name) = (.tracker, t.uri, start, end, "  A challenge  ")
                        let options = Groups.winOptions(Groups.metricOf(d0, trackers: trackers), viewer: viewer)
                        for w in options.isEmpty ? [WinOption(id: "", title: "", description: "")] : options {
                            for target in w.id == "reach" ? ["50", "2.5"] : [""] {
                                var d = d0
                                (d.win, d.target) = (w.id.isEmpty ? nil : w.id, target)
                                let f = Groups.challengeFields(d, trackers: trackers, myDid: a.did, viewer: viewer)
                                var value = f?.json ?? [:]
                                value["visibility"] = "public"
                                let c = RepoRecord(uri: "at://\(a.did)/to.atpota.tracker.challenge/x", rkey: "x", collection: "to.atpota.tracker.challenge", value: value)
                                let v = c.challenge, e = a.entries(t)
                                let s = Challenge.progress(v, tracker: t, entries: e, now: now, engine: GoalEngine(cal: cal, viewer: viewer))
                                let stand = Groups.standingFor(v: v, status: s, entries: e, now: now, cal: cal, locale: locale, viewer: viewer)
                                let p = Groups.takePartWords(t, d) { $0.space }
                                var o: JSONObject = [:]
                                o["fields"] = f.map { JSONValue.object($0.json) } ?? JSONValue.null
                                o["title"] = .string(w.title)
                                o["desc"] = .string(w.description)
                                o["met"] = s?.met.map(JSONValue.bool) ?? JSONValue.null
                                o["progress"] = num(s?.progress)
                                o["current"] = num(s?.current)
                                o["target"] = num(s?.target)
                                o["stopped"] = .string(Challenge.stoppedWords(s, trackerName: t.value["name"]?.stringValue))
                                o["strong"] = str(stand?.strong)
                                o["rest"] = str(stand?.rest)
                                o["self"] = num(Groups.boardSelfValue(v, status: s, entries: e, now: now, cal: cal))
                                o["note"] = .string(Groups.boardNote(v, viewer: viewer))
                                o["qual"] = .string(Groups.qualifyWords(c, tracker: t, words: words, cal: cal))
                                o["compat"] = .array(Challenge.compatibleTrackers(c, trackers: trackers).map { .string($0.uri) })
                                o["line"] = .string(Groups.ruleLine(v, words: words, cal: cal, viewer: viewer))
                                o["sentence"] = .string(Groups.ruleSentence(v, now: now, words: words, cal: cal, viewer: viewer))
                                o["unit"] = .string(Groups.challengeUnit(v, viewer: viewer))
                                o["part"] = [.string(p.label), .string(p.description)]
                                o["join"] = .string(Groups.joinSentence(c, words: words, cal: cal, viewer: viewer))
                                o["leaves"] = .bool(Groups.setupLeaves(t, d) { $0.space })
                                out.append([.string([variant, system.rawValue, t.rkey, start, w.id.isEmpty ? "" : w.id, target].joined(separator: "|")), .object(o)])
                            }
                        }
                    }
                }
            }
        }
        try TrackerJSON.encode(.array(out)).write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-groups/ch-swift.json"))
    }
}
