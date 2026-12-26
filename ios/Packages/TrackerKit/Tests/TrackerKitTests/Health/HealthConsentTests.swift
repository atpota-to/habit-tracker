// The Health consent rules (docs/ios/port/25-health-opt-in.md §9.6): what may
// be copied, saved, read and shown, the link sheet's steps, its words, the
// device file and the review rows. Every row of §9.6's tables is here under
// its number, the Flow table in `HealthLinkFlowTests`, the words in
// `HealthWordsTests` and D6 in `HealthDeviceStoreTests`. Europe/London, en_US, today
// 2026-10-20.

import Foundation
import Testing
@testable import TrackerKit

/// The tables' base cases.
enum HealthCase {
    static let cal = MetricsTests.london
    static let now = JSDate.parse("2026-10-20T09:12:04.000Z", cal: cal)!
    static let today = "2026-10-20"
    static let flags = HealthFlags(copying: true, minimumWordsVersion: 1)
    static let words = DateWords(locale: Locale(identifier: "en_US"), cal: cal)
    static let context = HealthWords.Context(device: .iPhone, dates: words, spaces: true)

    // D8's scopes.
    static let a = HealthCopyScope(entry: ["distance", "moving", "elevation"], part: [], route: .off)
    static let b = HealthCopyScope(entry: ["distance", "moving", "elevation"], part: ["calories"], route: .entry)
    static let c = HealthCopyScope(entry: ["distance", "moving", "elevation", "cadence"], part: [], route: .part)
    static let d = HealthCopyScope(entry: ["distance", "moving", "calories"], part: [], route: .off)
    static let e = HealthCopyScope(entry: ["distance", "moving"], part: ["elevation"], route: .part)

    static func link(_ metric: String, _ direction: HealthLinkDirection, publish: Bool? = nil, from: String? = nil,
                     linkedAt: String? = nil) -> HealthLink {
        var link = HealthLink(raw: ["metric": .string(metric)])
        link.direction = direction
        link.publish = publish
        link.publishFrom = from
        link.linkedAt = linkedAt
        return link
    }

    /// To copy steps, or runs when it has a scope.
    static func consent(_ metric: String? = nil, sport: String? = nil, from: String = today, copyPast: Bool = false, pastFrom: String? = nil,
                        version: Int = 1, repo: HealthRepo = .publicRepo, scope: HealthCopyScope? = nil) -> CopyConsent {
        CopyConsent(metric: metric ?? (scope == nil ? "steps" : "workout"), sport: sport ?? (scope == nil ? nil : "run"),
                    confirmedAt: "2026-10-20T09:12:01.000Z",
                    wordsVersion: version, from: from, copyPast: copyPast, pastFrom: pastFrom, repo: repo,
                    origin: .settings, scope: scope)
    }

    static func facts(_ name: String = "Steps", uri: String = "at://did:plc:abc/to.atpota.tracker.number/3l2x")
        -> HealthTrackerFacts {
        HealthTrackerFacts(uri: uri, name: name, repo: .publicRepo)
    }

    /// Everything a gate reads: base case B.
    struct Case {
        var link: HealthLink? = HealthCase.link("steps", .read, publish: true, from: today)
        var source: HealthLinkSource? = .record
        var entry: HealthDeviceEntry? = HealthDeviceEntry(
            syncHere: true, metric: "steps", receipt: HealthReceipt(wordsVersion: 1, copy: consent()))
        var tracker = HealthCase.facts()
        var flags = HealthCase.flags
        var device = HealthDeviceFacts(available: true, request: .unnecessary, save: .notApplicable, hasFigures: true,
                                       device: .iPhone)
        var offer = HealthOffer.noOffer

        var copy: CopyConsent? {
            get { entry?.receipt?.copy }
            set { entry?.receipt?.copy = newValue }
        }

        func with(_ change: (inout Case) -> Void) -> Case {
            var copy = self
            change(&copy)
            return copy
        }

        func publish(_ day: String = today, _ mode: PublishMode = .forward, rkey: String? = nil) -> PublishDecision {
            HealthGate.publish(link: link, source: source, entry: entry, tracker: tracker, day: day, mode: mode, rkey: rkey,
                               flags: flags)
        }

        func read() -> ReadDecision {
            HealthGate.read(link: link, source: source, entry: entry, tracker: tracker, available: device.available,
                            today: today, flags: flags)
        }

        func save(isAuto: Bool = false, _ status: HealthSaveStatus = .allowed) -> SaveDecision {
            HealthGate.save(link: link, source: source, entry: entry, tracker: tracker, isAuto: isAuto, status: status)
        }

        func state() -> HealthLinkState {
            HealthGate.state(link: link, source: source, entry: entry, tracker: tracker, facts: device, offer: offer,
                             flags: flags)
        }

        func scopeStart(_ request: HealthRequestStatus) -> HealthLinkFlow? {
            HealthLinkFlow.scopeStart(entry: entry, link: link, tracker: tracker, request: request, flags: flags,
                                      device: .iPhone)
        }
    }

    static let base = Case()

    /// Workout base WB.
    static let workout = Case().with {
        let uri = "at://did:plc:abc/to.atpota.tracker.dataset/3l2w"
        $0.link = link("workout", .read, publish: true, from: today)
        $0.entry?.metric = "workout"
        $0.copy = consent(scope: a)
        $0.tracker = HealthTrackerFacts(uri: uri, name: "Running", repo: .publicRepo, scope: a, sport: "run", reader: uri)
    }

    static let otherReader = "at://did:plc:abc/to.atpota.tracker.dataset/3l2a"

    static func preset(_ id: String) -> HealthPreset { HealthPresets.preset(id)! }

    static func number(_ value: JSONObject) -> TrackerRef {
        let value = ["name": "X", "createdAt": "2026-01-01T00:00:00.000Z"].merging(value) { $1 }
        return RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.number/n1", rkey: "n1",
                          collection: "to.atpota.tracker.number", value: value)
    }
}

// MARK: - Policy

@Suite struct HealthPolicyTests {
    @Test func whatMayLeaveTheDevice() {
        #expect(HealthPolicy.everydayMetrics.count == 14)
        // Every id it names is a type the app knows.
        #expect(HealthPolicy.everydayMetrics.allSatisfy { HealthMetric(rawValue: $0) != nil })
        let sensitive = HealthMetric.allCases.filter { HealthPolicy.tier(of: $0.rawValue) == .sensitive }
        #expect(sensitive == [.restingHeartRate, .hrvSDNN, .hrvRMSSD, .bloodPressure, .alcoholicDrinks, .stateOfMind,
                              .menstrualFlow, .menopausalState])
        // One it doesn't know is sensitive too.
        for id in ["bleedingAfterMenopause", "", "Steps"] { #expect(HealthPolicy.tier(of: id) == .sensitive) }
        for m in sensitive {
            #expect(!HealthPolicy.mayCopy(m.rawValue, flags: HealthCase.flags))
            #expect(!HealthPolicy.maySave(m.rawValue))
            #expect(!HealthPolicy.linkLivesInRecord(m.rawValue))
        }
        #expect(HealthPolicy.mayCopy("steps", flags: HealthCase.flags))
        #expect(!HealthPolicy.mayCopy("steps", flags: HealthFlags(copying: false, minimumWordsVersion: 1)))
        #expect(HealthPolicy.linkLivesInRecord("steps"))
        #expect(HealthPolicy.everydayMetrics.filter(HealthPolicy.maySave).sorted()
            == ["bodyFat", "bodyMass", "caffeine", "mindfulSession", "toothbrushing", "water", "workout"])
        #expect(HealthFlags.shipping == HealthFlags(copying: true, minimumWordsVersion: HealthWords.consentVersion))
    }

    @Test func thePresets() {
        #expect(HealthPresets.all.map(\.id) == HealthMapping.all.map(\.id))
        #expect(HealthPresets.all.filter(\.isEvent).map(\.id) == [
            "mindfulSessions", "workouts", "workout-run", "workout-ride", "workout-swim", "workout-walk",
            "workout-hike", "workout-row",
        ])
        // The headings are met in their order, each once.
        var groups: [HealthPresetGroup] = []
        for p in HealthPresets.all where groups.last != p.group { groups.append(p.group) }
        #expect(groups == HealthPresetGroup.allCases)
        #expect(HealthPresets.all.filter(\.isSensitive).allSatisfy { $0.group == .keptHere })
        #expect(HealthPresets.all.filter(\.canSave).map(\.id)
            == ["weight", "bodyFat", "mindfulSessions", "workouts", "water", "caffeine", "brushedTeeth"])
        #expect(["steps", "sleep", "meditation", "weight", "run"].map { HealthPresets.firstRun(ideaKey: $0)?.id }
            == ["steps", "sleep", "meditated", "weight", nil])
        #expect(HealthPresets.preset("nope") == nil)
    }

    @Test func aLinksPreset() {
        func id(_ metric: String, _ collection: String, _ aggregation: HealthAggregation? = nil, sport: String? = nil) -> String {
            var link = HealthCase.link(metric, .read)
            link.aggregation = aggregation
            return HealthPresets.preset(of: link, trackerURI: "at://did:plc:abc/to.atpota.tracker.\(collection)/x",
                                        sport: sport).id
        }
        #expect(id("mindfulSession", "time") == "mindfulSessions")
        #expect(id("mindfulSession", "number", .sum) == "mindfulMinutes")
        #expect(id("mindfulSession", "number", .any) == "meditated")
        #expect(id("workout", "time") == "workouts")
        #expect(id("workout", "number", .any) == "workedOut")
        #expect(id("workout", "dataset", sport: "swim") == "workout-swim")
        #expect(id("workout", "dataset", sport: "kayak") == "workout-kayak")
        #expect(id("bodyMass", "number", .latest) == "weight")
        #expect(id("menopausalState", "list") == "menopause")
        #expect(id("somethingNew", "number") == "somethingNew")
        let space = "at://did:plc:abc/space/to.atpota.tracker.personal/self/did:plc:abc/to.atpota.tracker.time/x"
        #expect(HealthPresets.preset(of: HealthCase.link("mindfulSession", .read), trackerURI: space, sport: nil).id
            == "mindfulSessions")
    }

    @Test func candidatesK1toK3() {
        var water: JSONObject = ["name": "Water", "inputMethod": "value", "unit": "ml", "scale": 1, "dimension": "volume"]
        // K1
        #expect(HealthPresets.candidates(for: HealthCase.number(water)).map(\.id) == ["water"])
        // K2: read before the unit.
        water["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        #expect(HealthPresets.candidates(for: HealthCase.number(water)).isEmpty)
        // K3: a Books tracker, connected as New tracker connects it.
        let books = HealthCase.number(["name": "Books", "inputMethod": "value", "unit": "books", "scale": 0,
                                       "connection": .object(Library.libraryConnection("books")!)])
        #expect(books.value["connection"] == ["collection": "buzz.bookhive.book", "metric": "count",
                                              "dateField": "finishedAt",
                                              "filters": [["path": "status", "op": "eq",
                                                           "equals": "buzz.bookhive.defs#finished"]]])
        #expect(HealthPresets.candidates(for: books).isEmpty)
        #expect(HealthPresets.offer(for: books) == .noOffer)
    }

    @Test func offers() {
        func offer(_ name: String, _ unit: String, _ more: JSONObject = [:]) -> HealthOffer {
            HealthPresets.offer(for: HealthCase.number(
                ["name": .string(name), "inputMethod": "counter", "unit": .string(unit)].merging(more) { $1 }))
        }
        #expect(offer("Steps", "steps") == .link(["steps"]))
        #expect(offer("Water", "glasses") == .newTrackerOnly(preset: "water", unit: "glasses"))
        #expect(offer("Morning coffee", "cups") == .newTrackerOnly(preset: "caffeine", unit: "cups"))
        #expect(offer("Wine", "glasses") == .noOffer)
        #expect(offer("Steam", "cups") == .noOffer)
        #expect(offer("Water", "glasses", ["connection": ["collection": "app.bsky.feed.post", "metric": "count"]]) == .noOffer)
        #expect(offer("Pages", "pages") == .noOffer)
        let run = HealthScopeTrackers.a
        #expect(HealthPresets.offer(for: run) == .link(["workout-run"]))
        #expect(HealthPresets.offer(for: run, readerName: "Long runs") == .otherReader(name: "Long runs"))
    }
}

/// D8's trackers.
enum HealthScopeTrackers {
    static func column(_ key: String, _ visibility: String? = nil) -> JSONValue {
        let f = Workout.fields.first { $0.key.rawValue == key }!
        var o: JSONObject = ["key": .string(key), "label": .string(f.label), "type": .string(f.type.rawValue)]
        if let unit = f.unit { o["unit"] = .string(unit) }
        if let dimension = f.dimension { o["dimension"] = .string(dimension.rawValue) }
        if let visibility { o["visibility"] = .string(visibility) }
        return .object(o)
    }

    static func workout(_ name: String, sport: String, visibility: String = "public", _ columns: [JSONValue],
                        routes: String? = nil, inSpace: Bool = false, rkey: String = "3l2w") -> TrackerRef {
        var value: JSONObject = ["name": .string(name), "entryMode": "workout", "sport": .string(sport),
                                 "visibility": .string(visibility), "inputMethod": "form", "fields": .array(columns)]
        if let routes { value["routes"] = ["visibility": .string(routes)] }
        let space = "at://did:plc:abc/space/to.atpota.tracker.personal/self"
        let collection = "to.atpota.tracker.dataset"
        return RepoRecord(uri: inSpace ? "\(space)/did:plc:abc/\(collection)/\(rkey)" : "at://did:plc:abc/\(collection)/\(rkey)",
                          rkey: rkey, collection: collection, space: inSpace ? space : nil, value: value)
    }

    static let a = workout("Running", sport: "run", ["distance", "moving", "elevation", "hr"].map { column($0) })
    static let b = workout("Running", sport: "run", ["distance", "moving", "elevation", "hr"].map { column($0) }
        + [column("calories", "private")], routes: "public")
    static let c = workout("Cycling", sport: "ride", visibility: "unlisted",
                           [column("distance"), column("moving"), column("elevation"), column("hr", "private"),
                            column("cadence")], routes: "private")
    static let d = workout("Swims", sport: "swim", visibility: "private",
                           [column("distance"), column("moving"), column("calories")], routes: "public", inSpace: true)
    static let e = workout("Running", sport: "run",
                           [column("distance", "unlisted"), column("moving"), column("elevation", "private")],
                           routes: "private")
}

// MARK: - The gates

@Suite struct HealthGateTests {
    typealias K = HealthCase

    @Test func publishP1toP20() {
        let b = K.base
        let past = b.with { $0.copy = K.consent(copyPast: true, pastFrom: "2026-03-12") }
        let rows: [(String, PublishDecision, PublishDecision)] = [
            ("P1", b.publish(), .publish(backfill: false)),
            ("P2", b.publish("2026-10-19"), .hold(.beforeFrom)),
            ("P3", past.publish("2026-10-19", .copyPast), .publish(backfill: true)),
            ("P4", b.publish("2026-10-19", .copyPast), .hold(.beforeFrom)),
            ("P5", b.with { $0.link?.publish = false }.publish(), .hold(.deviceOnly)),
            ("P6", b.with { $0.link = K.link("stateOfMind", .read); $0.source = .device; $0.entry?.receipt = nil }.publish(),
             .hold(.sensitive)),
            ("P7", b.with { $0.link?.metric = "bleedingAfterMenopause" }.publish(), .hold(.sensitive)),
            ("P8", b.with { $0.entry = nil }.publish(), .hold(.notSyncedHere)),
            ("P9", b.with { $0.copy = nil }.publish(), .hold(.noConsentHere)),
            ("P10", b.with { $0.copy?.wordsVersion = 0 }.publish(), .hold(.staleConsent)),
            ("P11", b.with { $0.flags.copying = false }.publish(), .hold(.copyingOff)),
            ("P12", b.with { $0.tracker.archived = true }.publish(), .hold(.archived)),
            ("P13", b.with { $0.copy?.repo = .personalSpace }.publish(), .hold(.repoChanged)),
            ("P14", b.with { $0.link?.direction = .write }.publish(), .hold(.noRead)),
            ("P15", b.with { $0.link = nil; $0.source = nil }.publish(), .hold(.notLinked)),
            ("P16", b.with { $0.link?.direction = .both }.publish("2026-10-21"), .publish(backfill: false)),
            ("P17", b.with { $0.link?.publishFrom = "2026-11-01" }.publish("2026-11-02"), .hold(.staleConsent)),
            ("P18", past.publish("2026-03-11", .copyPast), .hold(.beforeFrom)),
            ("P19", past.with { $0.copy?.pastFrom = nil }.publish("2026-10-19", .copyPast), .hold(.beforeFrom)),
            ("P20", b.with { $0.copy = K.consent(copyPast: true, pastFrom: "2026-10-01") }.publish("2026-10-05", .copyPast),
             .publish(backfill: true)),
            // The first day agreed to is in; past days wait for their own job.
            ("P3, its first day", past.publish("2026-03-12", .copyPast), .publish(backfill: true)),
            ("P3, forward", past.publish("2026-10-19"), .hold(.beforeFrom)),
            ("a deleted tracker", b.with { $0.tracker.exists = false }.publish(), .hold(.notLinked)),
            ("synced off here", b.with { $0.entry?.syncHere = false }.publish(), .hold(.notSyncedHere)),
            ("a sensitive type moved into the record", b.with { $0.source = .device }.publish(), .hold(.sensitive)),
        ]
        for (name, got, want) in rows { #expect(got == want, "\(name)") }
    }

    @Test func publishP21toP29() {
        let wb = K.workout
        let rows: [(String, PublishDecision, PublishDecision)] = [
            ("P21", wb.publish(), .publish(backfill: false)),
            ("P22", wb.with { $0.tracker.scope = K.b }.publish(), .hold(.widened)),
            ("P23", wb.with { $0.copy?.scope = K.b }.publish(), .publish(backfill: false)),
            ("P24", wb.with { $0.tracker.scope = K.e }.publish(), .hold(.widened)),
            ("P25", wb.with { $0.copy?.scope = K.e }.publish(), .hold(.widened)),
            ("P26", wb.with { $0.copy?.scope = nil }.publish(), .hold(.widened)),
            ("P27", K.base.publish(), .publish(backfill: false)),
            ("P28", wb.with {
                $0.tracker.repo = .personalSpace; $0.copy?.repo = .personalSpace
                $0.tracker.scope = K.d; $0.copy?.scope = K.d
            }.publish(), .publish(backfill: false)),
            ("P29 a", wb.with { $0.tracker.scope = K.b; $0.copy?.wordsVersion = 0 }.publish(), .hold(.staleConsent)),
            ("P29 b", wb.with { $0.tracker.scope = K.b; $0.tracker.repo = .personalSpace }.publish(), .hold(.repoChanged)),
            // What it copies unsaid is what nobody agreed to.
            ("no scope said", wb.with { $0.tracker.scope = nil }.publish(), .hold(.widened)),
            ("a source unsaid", K.base.with { $0.source = nil }.publish(), .hold(.sensitive)),
            // Widened comes before the day.
            ("widened, an earlier day", wb.with { $0.tracker.scope = K.b }.publish("2026-10-01"), .hold(.widened)),
        ]
        for (name, got, want) in rows { #expect(got == want, "\(name)") }
    }

    /// 26 §4's table: `from` 2026-12-26, asked on 2020-05-01 unless said.
    @Test func thePastG1toG10() {
        let day = "2020-05-01", from = "2026-12-26"
        func steps(_ pastFrom: String?, cut: String? = nil) -> HealthCase.Case {
            HealthCase.base.with {
                $0.link?.publishFrom = from
                let agreed = HealthCase.consent(from: from, copyPast: pastFrom != nil, pastFrom: pastFrom)
                $0.copy = cut.map { HealthPast.cut(agreed, to: .days(.from($0))) } ?? agreed
            }
        }
        let picked = HealthCase.workout.with {
            $0.link?.publishFrom = from
            $0.copy?.from = from
            $0.copy?.picked = ["a"]
        }
        let g1 = steps("2019-02-03")
        #expect(g1.publish(day, .copyPast) == .publish(backfill: true)) // G1
        #expect(g1.publish(day) == .hold(.beforeFrom))
        #expect(picked.publish(day, .copyPast, rkey: "a") == .publish(backfill: true)) // G2
        #expect(picked.publish(day, .copyPast, rkey: "b") == .hold(.beforeFrom)) // G3
        #expect(picked.publish(day, rkey: "a") == .hold(.beforeFrom)) // G4
        #expect(picked.publish(day, .copyPast) == .hold(.beforeFrom)) // G5
        // A new one never needs naming, and is never backfill.
        #expect(picked.publish(from, .copyPast, rkey: "b") == .publish(backfill: false))
        let g6 = steps("2019-02-03", cut: "2024-01-01")
        #expect(g6.publish("2023-12-31", .copyPast) == .hold(.beforeFrom)) // G6
        #expect(g6.publish("2024-01-01", .copyPast) == .publish(backfill: true))
        let g7 = steps("2019-02-03", cut: from)
        #expect(g7.publish("2026-12-25", .copyPast) == .hold(.beforeFrom)) // G7
        #expect(g7.copy?.copyPast == false && g7.copy?.pastFrom == nil)
        #expect(steps("2025-12-27").with { $0.entry?.history = .all }.publish(day, .copyPast) == .hold(.beforeFrom)) // G8
        let heart = HealthCase.base.with {
            $0.link = HealthCase.link("restingHeartRate", .read, publish: true, from: from)
            $0.copy = HealthCase.consent("restingHeartRate", from: from)
            $0.copy?.picked = ["a"]
        }
        #expect(heart.publish(day, .copyPast, rkey: "a") == .hold(.sensitive)) // G9
        #expect(heart.with { $0.source = .device }.publish(day, .copyPast, rkey: "a") == .hold(.sensitive))
        #expect(picked.with { $0.tracker.scope = HealthCase.b }.publish(day, .copyPast, rkey: "a") == .hold(.widened)) // G10
        // What is chosen to be shown agrees to nothing.
        #expect(steps(nil).with { $0.entry?.history = .all; $0.entry?.picked = ["a"] }.publish(day, .copyPast, rkey: "a")
            == .hold(.beforeFrom))
    }

    @Test func saveS1toS8() {
        let water = K.base.with { $0.link = K.link("water", .both); $0.entry?.metric = "water" }
        let rows: [(String, SaveDecision, SaveDecision)] = [
            ("S1", water.save(), .save),
            ("S2", water.save(isAuto: true), .hold(.derived)),
            ("S3", water.save(.denied), .hold(.notAllowed)),
            ("S4", water.save(.notDetermined), .hold(.needsAccess)),
            ("S5", water.with { $0.link?.direction = .read }.save(), .hold(.noSave)),
            ("S6", water.with { $0.link?.metric = "stateOfMind" }.save(), .hold(.sensitive)),
            ("S7", water.with { $0.link?.metric = "steps" }.save(), .hold(.sensitive)),
            ("S8", water.with { $0.entry?.syncHere = false }.save(), .hold(.notSyncedHere)),
            ("no link", water.with { $0.link = nil }.save(), .hold(.noSave)),
            ("archived", water.with { $0.tracker.archived = true }.save(), .hold(.archived)),
            ("write only", water.with { $0.link?.direction = .write }.save(), .save),
            // A record can say to save what only ever reads (20 §4, 25 §2.5).
            ("a workout tracker", K.workout.with { $0.link?.direction = .both }.save(), .hold(.noSave)),
            ("mindful minutes", water.with { $0.link?.metric = "mindfulSession" }.save(), .hold(.noSave)),
            ("a source unsaid", water.with { $0.source = nil }.save(), .hold(.sensitive)),
        ]
        for (name, got, want) in rows { #expect(got == want, "\(name)") }
    }

    @Test func readR1toR9() {
        let b = K.base, wb = K.workout
        let rows: [(String, ReadDecision, ReadDecision)] = [
            ("R1", b.read(), .read(toOutbox: true)),
            ("R2", b.with { $0.link?.publish = false }.read(), .read(toOutbox: false)),
            ("R3", b.with { $0.link?.direction = .write }.read(), .skip(.noRead)),
            ("R4", b.with { $0.device.available = false }.read(), .skip(.unavailable)),
            ("R5", b.with { $0.entry = nil }.read(), .skip(.notSyncedHere)),
            ("R6", wb.with { $0.tracker.reader = K.otherReader }.read(), .skip(.notReader)),
            ("R7", wb.read(), .read(toOutbox: true)),
            ("R8", wb.with { $0.tracker.reader = K.otherReader; $0.tracker.archived = true }.read(), .skip(.archived)),
            ("R9", wb.with { $0.tracker.scope = K.b }.read(), .read(toOutbox: false)),
            ("no link", b.with { $0.link = nil }.read(), .skip(.noRead)),
            ("a sensitive type", b.with { $0.link = K.link("stateOfMind", .read); $0.source = .device }.read(),
             .read(toOutbox: false)),
            // A challenge that starts later: read now, copied then.
            ("copying from later", b.with { $0.link?.publishFrom = "2026-11-01"; $0.copy?.from = "2026-11-01" }.read(),
             .read(toOutbox: false)),
        ]
        for (name, got, want) in rows { #expect(got == want, "\(name)") }
    }

    @Test func stateT1toT12() {
        let b = K.base, wb = K.workout
        func steps(_ figures: FiguresWhere) -> HealthLinkSummary {
            HealthLinkSummary(preset: "steps", read: true, save: false, figures: figures)
        }
        let copied = steps(.copied(since: K.today))
        #expect(b.with { $0.link = nil; $0.offer = .link(["water"]) }.state() == .notLinked(.link(["water"])), "T1")
        #expect(b.with { $0.device.available = false }.state() == .unavailableHere(copied), "T2")
        #expect(b.with { $0.entry = nil }.state() == .elsewhere(copied), "T3")
        #expect(b.with { $0.device.request = .shouldRequest }.state() == .needsAccess(copied), "T4")
        #expect(b.with { $0.device.hasFigures = false }.state()
            == .active(HealthActiveLink(summary: copied, saving: .off, nothingYet: true)), "T5")
        #expect(b.with { $0.copy = nil }.state()
            == .active(HealthActiveLink(summary: steps(.copiedElsewhere), saving: .off, nothingYet: false)), "T6")
        let cycle = b.with {
            $0.link = K.link("menstrualFlow", .read)
            $0.source = .device
            $0.entry = HealthDeviceEntry(syncHere: true, metric: "menstrualFlow", limitedFrom: "2026-09-21")
            $0.tracker = K.facts("Cycle", uri: "at://did:plc:abc/to.atpota.tracker.list/3l2y")
        }
        #expect(cycle.state() == .active(HealthActiveLink(
            summary: HealthLinkSummary(preset: "menstrualFlow", read: true, save: false, figures: .device(locked: true)),
            saving: .locked, limitedFrom: "2026-09-21", nothingYet: false)), "T7")
        #expect(b.with { $0.tracker.archived = true }.state() == .paused(copied), "T8")
        #expect(b.with { $0.link = K.link("water", .write); $0.device.save = .denied; $0.device.hasFigures = false }.state()
            == .active(HealthActiveLink(
                summary: HealthLinkSummary(preset: "water", read: false, save: true, figures: .notApplicable),
                saving: .notAllowed, nothingYet: false)), "T9")
        let run = HealthLinkSummary(preset: "workout-run", read: true, save: false, figures: .waiting(since: K.today))
        #expect(wb.with { $0.tracker.scope = K.b }.state()
            == .active(HealthActiveLink(summary: run, saving: .off, nothingYet: false)), "T10")
        #expect(wb.with { $0.tracker.reader = K.otherReader; $0.tracker.readerName = "Long runs" }.state()
            == .otherReader(HealthLinkSummary(preset: "workout-run", read: true, save: false,
                                              figures: .copied(since: K.today)), name: "Long runs"), "T11")
        #expect(wb.with { $0.link = nil; $0.offer = .otherReader(name: "Long runs") }.state()
            == .notLinked(.otherReader(name: "Long runs")), "T12")

        // A workout tracker's record that says to save as well: it only fills in.
        #expect(wb.with { $0.link?.direction = .both; $0.device.save = .notDetermined }.state()
            == .active(HealthActiveLink(summary: HealthLinkSummary(preset: "workout-run", read: true, save: false,
                                                                   figures: .copied(since: K.today)),
                                        saving: .off, nothingYet: false)))
        // One that would only save, and can't: nothing to ask Apple Health for.
        #expect(b.with { $0.link = K.link("steps", .write); $0.device.request = .shouldRequest }.state()
            == .active(HealthActiveLink(summary: HealthLinkSummary(preset: "steps", read: false, save: false, figures: .notApplicable),
                                        saving: .off, nothingYet: false)))

        // A limited history was allowed, so nothing there isn't a refusal.
        guard case .active(let limited) = cycle.with({ $0.device.hasFigures = false }).state() else {
            Issue.record("not active"); return
        }
        #expect(!limited.nothingYet)
        // Archived comes before what this device says, and a type to save that was never asked asks.
        #expect(b.with { $0.tracker.archived = true; $0.device.available = false }.state() == .paused(copied))
        guard case .needsAccess = b.with({ $0.link = K.link("water", .both); $0.device.save = .notDetermined }).state() else {
            Issue.record("doesn't ask"); return
        }
    }

    /// A consent is for the type it names. Another device may put any other in
    /// the record's link, and this one's older agreement says nothing of it.
    @Test func aConsentNamesItsType() {
        let water = HealthLinkSummary(preset: "water", read: true, save: false, figures: .copiedElsewhere)
        let changed = K.base.with { $0.link?.metric = "water" }
        #expect(changed.publish() == .hold(.noConsentHere))
        #expect(changed.publish("2026-10-19", .copyPast) == .hold(.noConsentHere))
        // Still read here, and the section offers to copy from here too.
        #expect(changed.read() == .read(toOutbox: false))
        #expect(changed.state() == .active(HealthActiveLink(summary: water, saving: .off, nothingYet: false)))
        // Agreed again, for what it is now.
        #expect(changed.with { $0.copy?.metric = "water" }.publish() == .publish(backfill: false))
        // The reason comes before the consent's age and repo, as with none at all.
        #expect(changed.with { $0.copy?.wordsVersion = 0; $0.copy?.repo = .personalSpace }.publish() == .hold(.noConsentHere))
        // A workout tracker's link turned to another type has none either, so its settings ask for no more of it.
        let run = K.workout.with { $0.tracker.scope = K.b; $0.copy?.metric = "steps" }
        #expect(run.publish() == .hold(.noConsentHere))
        #expect(run.scopeStart(.unnecessary) == nil)
        #expect(K.workout.with { $0.tracker.scope = K.b }.scopeStart(.unnecessary) != nil)
    }

    /// And for the sport it names: another device, or the web, may make a
    /// tracker of runs one of rides, and nobody here agreed to copy those.
    @Test func aConsentNamesItsSport() {
        #expect(K.workout.publish() == .publish(backfill: false))
        for sport in ["ride", nil] {
            let changed = K.workout.with { $0.tracker.sport = sport }
            #expect(changed.publish() == .hold(.noConsentHere))
            #expect(changed.publish("2026-10-19", .copyPast) == .hold(.noConsentHere))
            #expect(changed.scopeStart(.unnecessary) == nil)
        }
        #expect(K.workout.with { $0.tracker.sport = "ride" }.with { $0.copy?.sport = "ride" }.publish() == .publish(backfill: false))
        // One that names none was given for no sport.
        #expect(K.workout.with { $0.copy?.sport = nil }.publish() == .hold(.noConsentHere))
    }

    /// A tracker nothing reads here: `read` and the section agree.
    @Test func whatNothingReadsHere() {
        // A sport this build doesn't know has no reader, not even itself.
        let kayak = K.workout.with { $0.tracker.sport = "kayak"; $0.tracker.reader = nil; $0.copy?.sport = "kayak" }
        let summary = HealthLinkSummary(preset: "workout-kayak", read: true, save: false, figures: .copied(since: K.today))
        #expect(kayak.read() == .skip(.notReader))
        #expect(kayak.state() == .notRead(summary))
        #expect(kayak.with { $0.link?.direction = .both }.state() == .notRead(summary))
        #expect(kayak.scopeStart(.shouldRequest) == nil)
        // Nor a workout tracker that names no sport, nor a type this build doesn't know.
        let none = K.workout.with { $0.tracker.sport = nil; $0.tracker.reader = nil }
        #expect(none.read() == .skip(.notReader))
        if case .notRead = none.state() {} else { Issue.record("\(none.state())") }
        let newer = K.base.with { $0.link?.metric = "someday" }
        #expect(newer.read() == .skip(.notReader))
        #expect(newer.state() == .notRead(HealthLinkSummary(preset: "someday", read: true, save: false,
                                                            figures: .device(locked: true))))
        // What comes first still does.
        #expect(kayak.with { $0.tracker.archived = true }.state() == .paused(summary))
        #expect(kayak.with { $0.device.available = false }.state() == .unavailableHere(summary))
        #expect(kayak.with { $0.entry?.syncHere = false }.state() == .elsewhere(summary))
        // Facts made from the record say the same.
        let t = HealthScopeTrackers.workout("Paddles", sport: "kayak", [HealthScopeTrackers.column("distance")])
        let made = kayak.with {
            $0.tracker = HealthTrackerFacts(tracker: t, hasManualEntries: false, copiedCount: 0, reader: nil)
        }
        #expect(made.read() == .skip(.notReader))
        if case .notRead = made.state() {} else { Issue.record("\(made.state())") }
    }

    @Test func theLinkInForce() {
        let steps = K.link("steps", .read), cycle = K.link("menstrualFlow", .read)
        let held = HealthDeviceEntry(syncHere: true, metric: "menstrualFlow", localLink: cycle.raw)
        #expect(HealthGate.effectiveLink(record: nil, device: nil) == nil)
        #expect(HealthGate.effectiveLink(record: nil, device: HealthDeviceEntry(syncHere: true)) == nil)
        #expect(HealthGate.effectiveLink(record: HealthLink(raw: [:]), device: nil) == nil)
        #expect(HealthGate.effectiveLink(record: steps, device: held).map { [$0.link.metric!, $0.source.rawValue] }
            == ["steps", "record"])
        #expect(HealthGate.effectiveLink(record: nil, device: held).map { [$0.link.metric!, $0.source.rawValue] }
            == ["menstrualFlow", "device"])
    }

    @Test func leavingTheDevice() {
        func may(_ link: HealthLink?, _ source: HealthLinkSource? = .record, _ flags: HealthFlags = K.flags) -> [Bool] {
            [HealthGate.mayLeaveDevice(link: link, source: source, flags: flags),
             HealthGate.onGlanceSurfaces(link: link, source: source)]
        }
        #expect(may(nil, nil) == [true, true])
        #expect(may(K.link("water", .write)) == [true, true])
        #expect(may(K.link("steps", .read, publish: true)) == [true, true])
        #expect(may(K.link("steps", .read, publish: false)) == [false, true])
        #expect(may(K.link("steps", .both)) == [false, true])
        // Where it came from unsaid, or a direction from a newer build: not known, so not sent.
        #expect(may(K.link("steps", .read, publish: true), nil) == [false, false])
        #expect(may(HealthLink(raw: ["metric": "steps", "direction": "mirror"])) == [false, true])
        #expect(may(K.link("stateOfMind", .read), .device) == [false, false])
        #expect(may(K.link("stateOfMind", .read, publish: true)) == [false, false])
        #expect(may(K.link("steps", .read, publish: true), .record, HealthFlags(copying: false, minimumWordsVersion: 1))
            == [false, true])
    }

    @Test func aSportsReader() {
        func tracker(_ rkey: String, _ sport: String = "run") -> TrackerRef {
            HealthScopeTrackers.workout("R", sport: sport, [HealthScopeTrackers.column("distance")], rkey: rkey)
        }
        let trackers = [tracker("c"), tracker("b"), tracker("a"), tracker("ride", "ride"), tracker("off")]
        func uri(_ rkey: String) -> String { "at://did:plc:abc/to.atpota.tracker.dataset/\(rkey)" }
        func linked(_ at: String?) -> HealthLink { K.link("workout", .read, linkedAt: at) }
        let one = "2026-10-01T08:00:00.000Z", two = "2026-10-02T08:00:00.000Z"
        func reader(_ links: [String: HealthLink]) -> String? {
            HealthWorkouts.reader(sport: .run, trackers: trackers, links: links)
        }
        #expect(reader([:]) == nil)
        #expect(reader([uri("c"): linked(one), uri("b"): linked(two)]) == uri("c"))
        #expect(reader([uri("c"): linked(two), uri("b"): linked(two)]) == uri("b"))
        #expect(reader([uri("c"): linked(nil), uri("b"): linked(two)]) == uri("b"))
        #expect(reader([uri("ride"): linked(one)]) == nil)
        #expect(reader([uri("a"): K.link("steps", .read, linkedAt: one)]) == nil)
        #expect(HealthWorkouts.reader(sport: .ride, trackers: trackers, links: [uri("ride"): linked(one)]) == uri("ride"))
    }
}

// MARK: - The device file

@Suite struct HealthDeviceStateTests {
    /// §9.2's example, with real times for its "…".
    static let example = """
    {"version":1,"trackers":{
      "at://did:plc:abc/to.atpota.tracker.number/3l2x":{"syncHere":true,"metric":"steps","localLink":null,
        "limitedFrom":"2026-09-21","receipt":{"explainedAt":"2026-10-20T09:12:04.000Z","wordsVersion":1,
          "requestedRead":["steps"],"requestedSave":[],"requestedAt":"2026-10-20T09:12:09.000Z",
          "copy":{"metric":"steps","confirmedAt":"2026-10-20T09:12:01.000Z","wordsVersion":1,"from":"2026-10-20","copyPast":false,
            "pastFrom":null,"repo":"publicRepo","origin":"settings","scope":null}}},
      "at://did:plc:abc/to.atpota.tracker.dataset/3l2z":{"syncHere":true,"metric":"workout","localLink":null,
        "limitedFrom":null,"receipt":{"explainedAt":"2026-12-16T08:30:02.000Z","wordsVersion":1,
          "requestedRead":["workout"],"requestedSave":[],"requestedAt":"2026-12-16T08:30:06.000Z",
          "copy":{"metric":"workout","sport":"run","confirmedAt":"2026-12-16T08:30:00.000Z","wordsVersion":1,"from":"2026-12-16","copyPast":false,
            "pastFrom":null,"repo":"publicRepo","origin":"settings",
            "scope":{"entry":["distance","moving","elevation"],"part":["calories"],"route":"entry"}}}},
      "at://did:plc:abc/to.atpota.tracker.list/3l2y":{"syncHere":true,"metric":"menstrualFlow",
        "localLink":{"metric":"menstrualFlow","direction":"read","linkedAt":"2026-10-20T09:20:00.000Z"},
        "limitedFrom":null,"receipt":{"explainedAt":"2026-10-20T09:19:50.000Z","wordsVersion":1,
          "requestedRead":["menstrualFlow"],"requestedSave":[],"requestedAt":"2026-10-20T09:19:58.000Z","copy":null}}
    }}
    """
    static let steps = "at://did:plc:abc/to.atpota.tracker.number/3l2x"
    static let run = "at://did:plc:abc/to.atpota.tracker.dataset/3l2z"
    static let cycle = "at://did:plc:abc/to.atpota.tracker.list/3l2y"
    static let inGroup =
        "at://did:plc:abc/space/to.atpota.tracker.group/3k1/did:plc:bob/to.atpota.tracker.number/3l2z"
    static var d1: HealthDeviceState { .decode(Data(example.utf8)) }

    @Test func roundTripD1() throws {
        let state = Self.d1
        #expect(state.trackers.count == 3)
        #expect(state.trackers[Self.steps]?.receipt?.copy == CopyConsent(
            metric: "steps", confirmedAt: "2026-10-20T09:12:01.000Z", wordsVersion: 1, from: "2026-10-20",
            copyPast: false, repo: .publicRepo, origin: .settings))
        #expect(state.trackers[Self.steps]?.limitedFrom == "2026-09-21")
        #expect(state.trackers[Self.cycle]?.link?.direction == .read)
        let bytes = state.encoded()
        #expect(HealthDeviceState.decode(bytes) == state)
        #expect(HealthDeviceState.decode(bytes).encoded() == bytes)
        // What was read, sorted and whole: the nulls too.
        #expect(try TrackerJSON.decode(bytes) == TrackerJSON.decode(Data(Self.example.utf8)))
        #expect(String(decoding: bytes, as: UTF8.self).hasPrefix(#"{"trackers":{"at://did:plc:abc/to.atpota.tracker.dataset/3l2z":{"limitedFrom":null,"#))
        // `Codable` writes the same.
        #expect(try JSONDecoder().decode(HealthDeviceState.self, from: JSONEncoder().encode(state)) == state)
    }

    @Test func unreadableD2() {
        for text in [nil, "{", #"{"version": 2}"#, "[]", "null", #"{"trackers":{}}"#] as [String?] {
            let state = HealthDeviceState.decode(text.map { Data($0.utf8) })
            #expect(state == HealthDeviceState(version: 1, trackers: [:]), "\(text ?? "nil")")
        }
    }

    /// A damaged part only ever holds copying.
    @Test func damagedParts() {
        func consent(_ change: (inout JSONObject) -> Void) -> CopyConsent? {
            var o = HealthCase.consent(scope: HealthCase.b).json.objectValue!
            change(&o)
            return CopyConsent(json: .object(o))
        }
        #expect(consent { _ in } == HealthCase.consent(scope: HealthCase.b))
        for key in ["metric", "confirmedAt", "wordsVersion", "from", "repo", "origin"] {
            #expect(consent { $0[key] = nil } == nil, "\(key)")
        }
        #expect(consent { $0["from"] = "soon" } == nil)
        #expect(consent { $0["repo"] = "everywhere" } == nil)
        #expect(consent { $0["scope"] = ["entry": ["distance"], "part": [], "route": "everywhere"] }?.scope
            == HealthCopyScope(entry: ["distance"], part: [], route: .off))
        #expect(consent { $0["copyPast"] = "yes" }?.copyPast == false)

        // An entry that isn't one is left out, and the file isn't whole.
        let mixed = Data(#"{"version":1,"trackers":{"a":{"syncHere":true,"metric":"steps"},"b":7}}"#.utf8)
        let read = HealthDeviceState.read(mixed)
        #expect(read.state.trackers == ["a": HealthDeviceEntry(syncHere: true, metric: "steps")])
        #expect(!read.whole)
        #expect(HealthDeviceState.read(Data(Self.example.utf8)).whole)
        #expect(HealthDeviceState.read(nil).whole)
        // Nor when only a part of one entry is: the file is kept before it is written over.
        for (good, bad) in [(#""origin":"settings""#, #""origin":"widget""#), (#""limitedFrom":"2026-09-21""#, #""limitedFrom":"soon""#),
                            (#""route":"entry""#, #""route":"friends""#), (#""syncHere":true"#, #""syncHere":true,"since":"2027""#)] {
            let text = Self.example.replacingOccurrences(of: good, with: bad)
            #expect(text != Self.example, "\(good)")
            #expect(!HealthDeviceState.read(Data(text.utf8)).whole, "\(bad)")
        }
        // A file from before `scope` was kept is whole.
        let before = Self.example.replacingOccurrences(of: #","scope":null"#, with: "")
        #expect(before != Self.example && HealthDeviceState.read(Data(before.utf8)).whole)
    }

    /// How far back, and what of it is copied (26 §2.1).
    @Test func thePastsKeys() throws {
        // Nothing new is said of a tracker that has none.
        let before = Self.d1
        #expect(before.trackers.values.allSatisfy { $0.history == nil && $0.picked == nil && $0.receipt?.copy?.picked == nil })
        #expect(try before.encoded() == TrackerJSON.encode(TrackerJSON.decode(Data(Self.example.utf8))))
        var none = before
        none.trackers[Self.run]?.picked = []
        none.trackers[Self.run]?.receipt?.copy?.picked = []
        none.trackers[Self.steps]?.receipt?.copy?.pastDeleted = []
        #expect(none.encoded() == before.encoded())

        var state = before
        state.trackers[Self.steps]?.history = .all
        state.trackers[Self.steps]?.receipt?.copy?.pastDone = "2024-03-01"
        state.trackers[Self.steps]?.receipt?.copy?.pastDeleted = ["2kb", "2ka"]
        state.trackers[Self.cycle]?.history = .from("2025-12-27")
        state.trackers[Self.run]?.picked = ["3kc", "3ka", "3kb"]
        state.trackers[Self.run]?.receipt?.copy?.picked = ["3kc", "3ka"]
        let bytes = state.encoded(), text = String(decoding: bytes, as: UTF8.self)
        for part in [#""history":"all""#, #""history":"2025-12-27""#, #""picked":["3ka","3kb","3kc"]"#, #""picked":["3ka","3kc"]"#,
                     #""pastDone":"2024-03-01""#, #""pastDeleted":["2ka","2kb"]"#] {
            #expect(text.contains(part), "\(part)")
        }
        let read = HealthDeviceState.read(bytes)
        #expect(read.state == state && read.whole)
        #expect(read.state.encoded() == bytes)
        #expect(try JSONDecoder().decode(HealthDeviceState.self, from: JSONEncoder().encode(state)) == state)

        // A range that is neither reads as none, a tick that is no key as not
        // ticked, and the file is kept.
        for (good, bad) in [(#""history":"all""#, #""history":"2025-13-01""#), (#""history":"all""#, #""history":"year""#),
                            (#""history":"all""#, #""history":365"#), (#"["3ka","3kb","3kc"]"#, #"["3ka",7,"3kc"]"#)] {
            let damaged = HealthDeviceState.read(Data(text.replacingOccurrences(of: good, with: bad).utf8))
            #expect(!damaged.whole, "\(bad)")
            #expect(damaged.state.trackers[Self.steps]?.history == (bad.contains("history") ? nil : .all))
            #expect(damaged.state.trackers[Self.run]?.picked == (bad.contains("7") ? ["3ka", "3kc"] : ["3ka", "3kb", "3kc"]))
            #expect(damaged.state.trackers[Self.steps]?.receipt?.copy != nil)
        }
        // Without the day it had come to, what was deleted since would be copied again.
        let lost = HealthDeviceState.read(Data(text.replacingOccurrences(of: #""pastDone":"2024-03-01""#, with: #""pastDone":"soon""#).utf8))
        #expect(lost.state.trackers[Self.steps]?.receipt?.copy == nil && lost.state.trackers[Self.steps]?.history == .all)
    }

    @Test func linkedMetricsD3() {
        // The vector's list, with the workout tracker §9.2's example gained since.
        #expect(Self.d1.linkedMetrics() == ["menstrualFlow", "steps", "workout"])
        var off = Self.d1
        off.trackers[Self.steps]?.syncHere = false
        #expect(off.linkedMetrics() == ["menstrualFlow", "workout"])
    }

    @Test func removingAnAccountD4D5() {
        var state = Self.d1
        state.removeAll(did: "did:plc:abc")
        #expect(state.trackers.isEmpty)

        // A tracker in a group's space is its author's, not the space owner's.
        var both = Self.d1
        both.trackers[Self.inGroup] = HealthDeviceEntry(syncHere: true, metric: "steps")
        var bobGone = both
        bobGone.removeAll(did: "did:plc:bob")
        #expect(bobGone == Self.d1)
        both.removeAll(did: "did:plc:abc")
        #expect(Array(both.trackers.keys) == [Self.inGroup])
    }

    @Test func aWorkoutsReceiptD7() throws {
        let entry = try #require(Self.d1.trackers[Self.run])
        #expect(HealthDeviceEntry(json: entry.json) == entry)
        #expect(entry.receipt?.copy?.scope == HealthCase.b)
        // In `Workout.keys` order.
        let keys = Workout.keys.map(\.rawValue)
        #expect(entry.receipt?.copy?.scope?.entry == keys.filter { ["distance", "moving", "elevation"].contains($0) })
        var old = entry.json.objectValue!
        var receipt = old["receipt"]!.objectValue!, copy = receipt["copy"]!.objectValue!
        copy["scope"] = nil
        receipt["copy"] = .object(copy)
        old["receipt"] = .object(receipt)
        let read = try #require(HealthDeviceEntry(json: .object(old))?.receipt?.copy)
        #expect(read.scope == nil && read.from == "2026-12-16")
    }

    @Test func aTrackersScopeD8() {
        typealias T = HealthScopeTrackers
        #expect(HealthCopyScope.of(tracker: T.a) == HealthCase.a)
        #expect(HealthCopyScope.of(tracker: T.b) == HealthCase.b)
        #expect(HealthCopyScope.of(tracker: T.c) == HealthCase.c)
        #expect(HealthCopyScope.of(tracker: T.d) == HealthCase.d)
        #expect(HealthCopyScope.of(tracker: T.e) == HealthCase.e)
        let steps = HealthCase.number(["inputMethod": "counter", "unit": "steps"])
        #expect(HealthCopyScope.of(tracker: steps) == nil)
        #expect(HealthCopyScope.reads(tracker: steps) == nil)

        // What it reads has the heart rate, and a route wherever it goes.
        #expect(HealthCopyScope.reads(tracker: T.a) == HealthWorkoutReads(
            sport: "run", columns: ["distance", "moving", "elevation", "hr"], route: false))
        #expect(HealthCopyScope.reads(tracker: T.c) == HealthWorkoutReads(
            sport: "ride", columns: ["distance", "moving", "elevation", "hr", "cadence"], route: true))
        #expect(HealthCopyScope.reads(tracker: T.d)?.route == false)
        #expect(HealthCopyScope.reads(tracker: T.a)?.readsHeartRate == true)
        #expect(HealthCopyScope.reads(tracker: T.e)?.readsHeartRate == false)

        #expect(HealthCopyScope.copied(sport: "ride") == ["distance", "moving", "elevation", "cadence", "calories"])
        #expect(HealthCopyScope.copied(sport: "run") == ["distance", "moving", "elevation", "calories"])
        // A run's cadence is steps, which Apple Health's workouts don't give; the record's order never matters.
        let odd = T.workout("R", sport: "run", ["cadence", "calories", "distance"].map { T.column($0) })
        #expect(HealthCopyScope.of(tracker: odd) == HealthCopyScope(entry: ["distance", "calories"], part: [], route: .off))
    }

    @Test func coveredD9() {
        typealias K = HealthCase
        let pairs = [(K.a, K.b), (K.b, K.a), (K.a, K.e), (K.e, K.a), (K.e, K.b), (K.b, K.e), (K.a, K.a), (K.c, K.c)]
        #expect(pairs.map { $0.covers($1) } == [false, true, false, false, false, true, true, true])
    }

    @Test func hasLinksD10() {
        let state = Self.d1
        #expect(state.hasLinks(did: "did:plc:abc"))
        #expect(!state.hasLinks(did: "did:plc:bob"))
        var off = state
        for uri in off.trackers.keys { off.trackers[uri]?.syncHere = false }
        #expect(off.hasLinks(did: "did:plc:abc"))
        off.trackers[Self.cycle]?.localLink = nil
        #expect(!off.hasLinks(did: "did:plc:abc"))
        let group = HealthDeviceState(trackers: [Self.inGroup: HealthDeviceEntry(syncHere: true, metric: "steps")])
        #expect(group.hasLinks(did: "did:plc:bob"))
        #expect(!group.hasLinks(did: "did:plc:abc"))
    }

    @Test func whereARepoIs() {
        #expect(HealthRepo(tracker: HealthScopeTrackers.a) == .publicRepo)
        #expect(HealthRepo(tracker: HealthScopeTrackers.d) == .personalSpace)
        let space = "at://did:plc:abc/space/to.atpota.tracker.group/3k1"
        let t = RepoRecord(uri: Self.inGroup, rkey: "3l2z", collection: "to.atpota.tracker.number", space: space, value: [:])
        #expect(HealthRepo(tracker: t) == .groupSpace)
    }
}

// MARK: - The Apple Health screen

@Suite struct HealthReviewTests {
    typealias K = HealthCase

    static func tracker(_ rkey: String, _ name: String, _ health: JSONObject?) -> TrackerRef {
        var value: JSONObject = ["name": .string(name), "inputMethod": "counter", "unit": "steps", "color": "moss"]
        if let health { value["health"] = .object(health) }
        return RepoRecord(uri: "at://did:plc:abc/to.atpota.tracker.number/\(rkey)", rkey: rkey,
                          collection: "to.atpota.tracker.number", value: value)
    }

    static func entry(_ metric: String = "steps") -> HealthDeviceEntry { HealthDeviceEntry(syncHere: true, metric: metric) }

    static func rows(_ trackers: [TrackerRef], _ device: [String: HealthDeviceEntry],
                     _ facts: [String: HealthDeviceFacts] = [:]) -> (here: [HealthReview.Row], elsewhere: [HealthReview.Row]) {
        HealthReview.rows(trackers: trackers, device: HealthDeviceState(trackers: device), facts: facts, flags: K.flags,
                          words: K.context)
    }

    @Test func byNameQ1() {
        let steps: JSONObject = ["metric": "steps", "direction": "read"]
        let trackers = [Self.tracker("1", "Water", steps), Self.tracker("2", "steps", steps), Self.tracker("3", "Äpfel", steps)]
        let rows = Self.rows(trackers, Dictionary(uniqueKeysWithValues: trackers.map { ($0.uri, Self.entry()) }))
        #expect(rows.here.map(\.name) == ["Äpfel", "steps", "Water"])
        #expect(rows.elsewhere.isEmpty)
        #expect(rows.here.allSatisfy { $0.here && $0.line == "Reads steps · Only on this iPhone" && $0.label == .moss })
    }

    @Test func onAnotherDeviceQ2() {
        let copied: JSONObject = ["metric": "steps", "direction": "read", "publish": true, "publishFrom": "2026-10-12"]
        let trackers = [Self.tracker("1", "Steps", copied), Self.tracker("2", "Walks", ["metric": "steps", "direction": "read"]),
                        Self.tracker("3", "Plain", nil)]
        // Another account's entry matches none of these.
        let rows = Self.rows(trackers, [HealthDeviceStateTests.inGroup: Self.entry()])
        #expect(rows.here.isEmpty)
        #expect(rows.elsewhere.map(\.line) == ["Reads steps · Copied into the tracker", "Reads steps · Only on that device"])
    }

    @Test func statuses() {
        let copied: JSONObject = ["metric": "steps", "direction": "read", "publish": true, "publishFrom": "2026-10-20"]
        var archived = Self.tracker("4", "Old", copied)
        archived.value["archivedAt"] = "2026-10-01T00:00:00.000Z"
        let trackers = [
            Self.tracker("1", "A", copied), Self.tracker("2", "B", ["metric": "water", "direction": "write"]),
            Self.tracker("3", "C", copied), archived, Self.tracker("5", "Cycle", nil),
        ]
        var held = Self.entry("menstrualFlow")
        held.localLink = ["metric": "menstrualFlow", "direction": "read"]
        let ok = HealthDeviceFacts(available: true, request: .unnecessary, save: .notApplicable, hasFigures: true, device: .iPhone)
        var asks = ok, refused = ok
        asks.request = .shouldRequest
        refused.save = .denied
        var agreed = Self.entry()
        agreed.receipt = HealthReceipt(wordsVersion: 1, copy: K.consent())
        let rows = Self.rows(trackers, [trackers[0].uri: agreed, trackers[1].uri: Self.entry("water"),
                                        trackers[2].uri: Self.entry(), archived.uri: agreed, trackers[4].uri: held],
                             [trackers[0].uri: asks, trackers[1].uri: refused])
        #expect(rows.here.map(\.line) == [
            "Reads steps · Copied into the tracker · Needs to ask again",
            "Saves what you log · Saving not allowed",
            "Reads steps · Copied in from another device",
            "Reads menstrual flow · Only on this iPhone",
            "Reads steps · Copied into the tracker · Paused while archived",
        ])
    }

    @Test func workouts() {
        func run(_ name: String, _ rkey: String, _ at: String) -> TrackerRef {
            var t = HealthScopeTrackers.b
            t.uri = "at://did:plc:abc/to.atpota.tracker.dataset/\(rkey)"
            t.value["name"] = .string(name)
            t.value["health"] = ["metric": "workout", "direction": "read", "publish": true, "publishFrom": "2026-10-20",
                                 "linkedAt": .string(at)]
            return t
        }
        var agreed = Self.entry("workout")
        agreed.receipt = HealthReceipt(wordsVersion: 1, copy: K.consent(scope: K.a))
        let trackers = [run("Running", "r1", "2026-10-02T00:00:00.000Z"), run("Long runs", "r2", "2026-10-01T00:00:00.000Z")]
        let rows = Self.rows(trackers, [trackers[0].uri: agreed, trackers[1].uri: agreed])
        #expect(rows.here.map(\.line) == ["Reads runs · Copied into the tracker · Copying waits",
                                          "Reads runs · Copied into the tracker · Read by Long runs"])
        // A sport this build doesn't know: nothing reads it here, and the line says so.
        var kayak = run("Paddles", "r3", "2026-10-01T00:00:00.000Z")
        kayak.value["sport"] = "kayak"
        var paddled = agreed
        paddled.receipt?.copy?.sport = "kayak"
        #expect(Self.rows([kayak], [kayak.uri: paddled]).here.map(\.line)
            == ["Reads workouts · Copied into the tracker · Not read here"])
        // One that isn't synced here reads nothing here.
        let alone = Self.rows(trackers, [trackers[0].uri: agreed])
        #expect(alone.here.map(\.line) == ["Reads runs · Copied into the tracker · Copying waits"])
        #expect(alone.elsewhere.map(\.line) == ["Reads runs · Copied into the tracker"])
    }
}
