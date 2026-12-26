// Every combination of what the Health gates read (docs/ios/port/
// 25-health-opt-in.md §9.4), against the spec's order written out again as a
// list: nothing is copied, saved or read unless every line of it holds, and
// the first line that doesn't is the reason given. Then every way through the
// link sheet (§4.1), one event at a time: no way ends in a copy nobody agreed
// to, a stop nobody confirmed or a write before the end.

import Foundation
import Testing
@testable import TrackerKit

// MARK: - The gates

@Suite struct HealthGateMatrixTests {
    typealias K = HealthCase

    /// One link as stored: whole, or with parts missing or from a newer build.
    struct Link {
        var metric: String?, direction: String?, publish: Bool?
        var link: HealthLink {
            var raw: JSONObject = ["publishFrom": "2026-10-12", "aggregation": "sum"]
            if let metric { raw["metric"] = .string(metric) }
            if let direction { raw["direction"] = .string(direction) }
            if let publish { raw["publish"] = .bool(publish) }
            return HealthLink(raw: raw)
        }
        var reads: Bool { direction == "read" || direction == "both" }
        var saves: Bool { direction == "write" || direction == "both" }
        /// A type this build knows: it reads no other.
        var isKnown: Bool { metric != nil && metric != "someday" }
        /// §2.3, for the metrics used here.
        var isEveryday: Bool { ["steps", "water", "mindfulSession", "workout"].contains(metric) }
    }

    static let links: [Link] = [String?.some("steps"), "water", "mindfulSession", "workout", "stateOfMind", "someday", nil].flatMap { metric in
        [String?.some("read"), "write", "both", "sideways", nil].flatMap { direction in
            [true, false, nil].map { Link(metric: metric, direction: direction, publish: $0) }
        }
    }

    /// What this device holds, and the first thing wrong with its consent.
    struct Consent {
        var name: String
        var entry: HealthDeviceEntry?
        var problem: HoldReason?
    }

    static func consents(_ metric: String?, _ sport: String?, _ scope: HealthCopyScope?) -> [Consent] {
        func entry(_ copy: CopyConsent?) -> HealthDeviceEntry {
            HealthDeviceEntry(syncHere: true, receipt: HealthReceipt(wordsVersion: 1, copy: copy))
        }
        func consent(to other: String? = nil, from: String = "2026-10-12", version: Int = 1,
                     repo: HealthRepo = .publicRepo, scope: HealthCopyScope?) -> CopyConsent {
            var copy = K.consent(other ?? metric ?? "", from: from, copyPast: true, pastFrom: "2026-10-01", version: version,
                                 repo: repo, scope: scope)
            copy.sport = sport
            copy.picked = ["a"]
            return copy
        }
        var otherSport = consent(scope: scope)
        otherSport.sport = sport == nil ? "run" : "ride"
        var away = entry(consent(scope: scope))
        away.syncHere = false
        return [
            Consent(name: "agreed", entry: entry(consent(scope: scope)), problem: nil),
            Consent(name: "no entry", entry: nil, problem: .notSyncedHere),
            Consent(name: "agreed, not synced here", entry: away, problem: .notSyncedHere),
            Consent(name: "no receipt", entry: HealthDeviceEntry(syncHere: true), problem: .noConsentHere),
            Consent(name: "no copy", entry: entry(nil), problem: .noConsentHere),
            Consent(name: "another type", entry: entry(consent(to: "sleep", scope: scope)), problem: .noConsentHere),
            Consent(name: "another sport", entry: entry(otherSport), problem: .noConsentHere),
            Consent(name: "older words", entry: entry(consent(version: 0, scope: scope)), problem: .staleConsent),
            Consent(name: "before copying came back", entry: entry(consent(from: "2026-10-11", scope: scope)),
                    problem: .staleConsent),
            Consent(name: "another repo", entry: entry(consent(repo: .personalSpace, scope: scope)), problem: .repoChanged),
        ]
    }

    /// A tracker, and whether the consents above cover what it copies.
    struct Tracker {
        var name: String
        var facts: HealthTrackerFacts
        var agreed: HealthCopyScope?
        var isCovered: Bool
        /// What its preset for a metric saves: a workout tracker's rows and
        /// mindful minutes are only read.
        var savesMetrics: Set<String>
    }

    static let trackers: [Tracker] = {
        func facts(_ collection: String, sport: String? = nil, scope: HealthCopyScope? = nil) -> HealthTrackerFacts {
            let uri = "at://did:plc:abc/to.atpota.tracker.\(collection)/x"
            return HealthTrackerFacts(uri: uri, name: "X", repo: .publicRepo, scope: scope, sport: sport,
                                      reader: sport.map { _ in uri })
        }
        let run = facts("dataset", sport: "run", scope: K.a)
        return [
            Tracker(name: "number", facts: facts("number"), agreed: nil, isCovered: true, savesMetrics: ["water"]),
            Tracker(name: "time", facts: facts("time"), agreed: nil, isCovered: true,
                    savesMetrics: ["water", "mindfulSession", "workout"]),
            Tracker(name: "workout", facts: run, agreed: K.a, isCovered: true, savesMetrics: ["water"]),
            Tracker(name: "workout, more since", facts: facts("dataset", sport: "run", scope: K.b), agreed: K.a,
                    isCovered: false, savesMetrics: ["water"]),
            Tracker(name: "workout, none agreed", facts: run, agreed: nil, isCovered: false, savesMetrics: ["water"]),
            // Facts that leave out what a workout tracker copies.
            Tracker(name: "workout, none said", facts: facts("dataset", sport: "run"), agreed: K.a, isCovered: false,
                    savesMetrics: ["water"]),
        ]
    }()

    static let sources: [HealthLinkSource?] = [.record, .device, nil]

    /// The first line that holds; nil when none does.
    static func first(_ lines: [(HoldReason, Bool)]) -> HoldReason? { lines.first { $0.1 }?.0 }

    static func hold(_ l: Link, _ source: HealthLinkSource?, _ c: Consent, _ t: Tracker, exists: Bool, archived: Bool,
                     copying: Bool) -> HoldReason? {
        let scoped = t.isCovered ? nil : HoldReason.widened
        return first([(.noRead, !l.reads), (.notLinked, !exists), (.archived, archived),
                      (.sensitive, !l.isEveryday || source != .record), (.copyingOff, !copying),
                      (.deviceOnly, l.publish != true)]) ?? c.problem ?? scoped
    }

    @Test func nothingIsCopiedUnlessEveryLineHolds() {
        var wrong: [String] = []
        var published = 0
        let days: [(String, PublishMode, String?, PublishDecision)] = [
            ("2026-10-12", .forward, nil, .publish(backfill: false)), ("2026-10-20", .copyPast, "x", .publish(backfill: false)),
            ("2026-10-11", .forward, nil, .hold(.beforeFrom)), ("2026-10-11", .copyPast, nil, .publish(backfill: true)),
            ("2026-10-01", .copyPast, nil, .publish(backfill: true)), ("2026-09-30", .copyPast, nil, .hold(.beforeFrom)),
            // A picked workout's entry (26 §4), however old, and only as a past copy.
            ("2019-02-03", .copyPast, "a", .publish(backfill: true)), ("2019-02-03", .copyPast, "x", .hold(.beforeFrom)),
            ("2019-02-03", .forward, "a", .hold(.beforeFrom)),
        ]
        for l in Self.links {
            let link = l.link
            for t in Self.trackers {
                for c in Self.consents(l.metric, t.facts.sport, t.agreed) {
                    for source in Self.sources {
                        for bits in 0..<8 {
                            let (exists, archived, copying) = (bits & 1 == 0, bits & 2 != 0, bits & 4 == 0)
                            var facts = t.facts
                            facts.exists = exists
                            facts.archived = archived
                            let flags = HealthFlags(copying: copying, minimumWordsVersion: 1)
                            let hold = Self.hold(l, source, c, t, exists: exists, archived: archived, copying: copying)
                            // A day only matters once nothing else holds.
                            for (day, mode, rkey, open) in hold == nil ? days : [days[bits % days.count], days[6]] {
                                let got = HealthGate.publish(link: link, source: source, entry: c.entry, tracker: facts,
                                                             day: day, mode: mode, rkey: rkey, flags: flags)
                                let want = hold.map(PublishDecision.hold) ?? open
                                if case .publish = got { published += 1 }
                                if got != want {
                                    wrong.append("\(l) \(String(describing: source)) \(c.name) \(t.name) \(bits) \(day): \(got), not \(want)")
                                }
                            }
                        }
                    }
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(6))")
        // Four everyday metrics, read or both, on three trackers whose scope is covered, on five of the days.
        #expect(published == 4 * 2 * 3 * 5)
    }

    @Test func nothingIsSavedUnlessEveryLineHolds() {
        var wrong: [String] = []
        for l in Self.links {
            for t in Self.trackers {
                for source in Self.sources {
                    for syncHere in [true, false, nil] {
                        for status in [HealthSaveStatus.allowed, .notApplicable, .denied, .notDetermined] {
                            for bits in 0..<4 {
                                var facts = t.facts
                                facts.archived = bits & 1 != 0
                                let isAuto = bits & 2 != 0
                                let entry = syncHere.map { HealthDeviceEntry(syncHere: $0) }
                                let maySave = ["water", "mindfulSession", "workout"].contains(l.metric)
                                let hold = Self.first([
                                    (.noSave, !l.saves), (.sensitive, !maySave || source != .record),
                                    (.noSave, !t.savesMetrics.contains(l.metric ?? "")), (.derived, isAuto),
                                    (.archived, facts.archived), (.notSyncedHere, syncHere != true),
                                    (.needsAccess, status == .notDetermined), (.notAllowed, status == .denied),
                                ])
                                let got = HealthGate.save(link: l.link, source: source, entry: entry, tracker: facts,
                                                          isAuto: isAuto, status: status)
                                let want = hold.map(SaveDecision.hold) ?? .save
                                if got != want {
                                    wrong.append("\(l) \(String(describing: source)) \(t.name) \(String(describing: syncHere)) \(status) \(bits): \(got), not \(want)")
                                }
                            }
                        }
                    }
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(6))")
    }

    /// What is read, what the section says and what may leave the device agree
    /// with what would be copied and saved.
    @Test func theRestAgreesWithIt() {
        var wrong: [String] = []
        for l in Self.links {
            let link = l.link
            for t in Self.trackers {
                for c in Self.consents(l.metric, t.facts.sport, t.agreed) {
                    for source in Self.sources {
                        for bits in 0..<8 {
                            let (copying, available) = (bits & 1 == 0, bits & 2 == 0)
                            var facts = t.facts
                            let hasOther = facts.sport != nil && bits & 4 != 0
                            if hasOther { facts.reader = K.otherReader }
                            let flags = HealthFlags(copying: copying, minimumWordsVersion: 1)
                            let hold = Self.hold(l, source, c, t, exists: true, archived: false, copying: copying)
                            let here = c.entry?.syncHere == true
                            func check(_ what: String, _ ok: Bool) {
                                if !ok { wrong.append("\(what): \(l) \(String(describing: source)) \(c.name) \(t.name) \(bits)") }
                            }

                            let read = HealthGate.read(link: link, source: source, entry: c.entry, tracker: facts,
                                                       available: available, today: K.today, flags: flags)
                            let skip = Self.first([(.noRead, !l.reads), (.unavailable, !available), (.notSyncedHere, !here),
                                                   (.notReader, hasOther || !l.isKnown)])
                            check("read", read == (skip.map(ReadDecision.skip) ?? .read(toOutbox: hold == nil)))

                            let leaves = HealthGate.mayLeaveDevice(link: link, source: source, flags: flags)
                            check("leaves", leaves == (l.direction == "write"
                                || l.isEveryday && source == .record && copying && l.publish == true))
                            check("glance", HealthGate.onGlanceSurfaces(link: link, source: source)
                                == (l.isEveryday && source == .record))

                            let device = HealthDeviceFacts(available: true, request: .unnecessary, save: .allowed,
                                                           hasFigures: true, device: .iPhone)
                            facts.reader = t.facts.reader
                            let state = HealthGate.state(link: link, source: source, entry: c.entry, tracker: facts,
                                                         facts: device, offer: .noOffer, flags: flags)
                            guard here else {
                                if case .elsewhere = state {} else { check("elsewhere", false) }
                                continue
                            }
                            if l.reads, !l.isKnown {
                                if case .notRead = state {} else { check("not read", false) }
                                continue
                            }
                            guard case .active(let active) = state else { check("active", false); continue }
                            let save = HealthGate.save(link: link, source: source, entry: c.entry, tracker: facts,
                                                       isAuto: false, status: .allowed)
                            check("says it saves", (active.saving == .on) == (save == .save))
                            check("summary saves", active.summary.save == (save == .save))
                            if case .copied = active.summary.figures {
                                check("says it copies", hold == nil)
                            } else {
                                check("copies unsaid", hold != nil)
                            }
                        }
                    }
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(6))")
    }
}

// MARK: - The link sheet

@Suite struct HealthFlowWalkTests {
    typealias K = HealthCase

    /// Where a walk is, and what the person has done on the way.
    struct Place: Hashable {
        var flow: HealthLinkFlow
        var agreed = false, stopped = false, asked = false, applied = false
        /// How far back was answered, and with its box on.
        var answered = false, boxed = false
    }

    struct Start {
        var name: String
        var flow: HealthLinkFlow
        var tracker: HealthTrackerFacts
        var flags = K.flags
        /// What Apple Health says of the past, when the flow wants it.
        var past: HealthPastStep?
    }

    static func past(_ sport: String?, was: HealthPastStep.Was? = nil) -> HealthPastStep {
        HealthPastStep(start: K.today, first: "2025-01-01", limitedFrom: nil, sport: sport, was: was, today: K.today, cal: K.cal)
    }

    /// The event, with that where the sheet would ask for it (26 §6.1).
    static func given(_ event: HealthFlowEvent, _ flow: HealthLinkFlow, _ s: Start) -> HealthFlowEvent {
        guard let past = s.past, flow.wantsPast else { return event }
        return switch event {
        case .next(let request, let save, let limited, _) where request == .unnecessary:
            .next(request: request, save: save, limitedFrom: limited, past: past)
        case .systemFinished(.completed(let save, let limited, _)):
            .systemFinished(.completed(save: save, limitedFrom: limited, past: past))
        default: event
        }
    }

    static let off = HealthFlags(copying: false, minimumWordsVersion: 1)

    static let events: [HealthFlowEvent] = {
        var out: [HealthFlowEvent] = [.cancelStop, .confirmCopy, .keepOnDevice, .notNow, .continueToSystem, .retry, .done, .cancel]
        for on in [true, false] { out += [.setRead(on), .setSave(on), .setCopyPast(on)] }
        out += [.setDestination(.device), .setDestination(.tracker)]
        out += ["water", "steps", "stateOfMind", "workout-run"].map(HealthFlowEvent.setPreset)
        out += [HealthRequestStatus.shouldRequest, .unnecessary].map { .next(request: $0, save: .allowed) }
        out += [.setRange(.start), .setRange(.all), .tick("a", false), .tickAll(true), .choosePast]
        out += [.pastRead(nil), .pastRead([HealthPastCase.workout("a", "2026-05-01"), HealthPastCase.workout("b", "2025-01-01")])]
        out += [.confirmStop(keepCopied: true, removeSaved: true), .confirmStop(keepCopied: false, removeSaved: false)]
        out += [HealthSystemResult.completed(save: .allowed, limitedFrom: nil), .restricted, .failed].map(HealthFlowEvent.systemFinished)
        return out
    }()

    static let starts: [Start] = {
        let number = K.facts("Water", uri: "at://did:plc:abc/to.atpota.tracker.number/w")
        let run = K.workout.tracker
        var out: [Start] = []
        func choice(_ preset: String, _ read: Bool, _ save: Bool, _ to: HealthWhere) -> HealthChoice {
            HealthChoice(preset: preset, read: read, save: save, destination: to, copyPast: false)
        }
        // Another tracker reads runs here: only the ways the sheet can open on it.
        let taken = K.workout.with { $0.tracker.reader = K.otherReader; $0.tracker.readerName = "Long runs" }.tracker
        for to in [HealthWhere.device, .tracker] {
            let stored = choice("workout-run", true, false, to)
            for origin in [HealthLinkFlow.Origin.newTracker, .settings, .takeOver] {
                out.append(Start(name: "taken \(origin) \(to)", flow: HealthLinkFlow(
                    origin: origin, original: nil, choice: stored, device: .iPhone), tracker: taken))
            }
            out.append(Start(name: "taken here too \(to)", flow: .copyingHere(stored, device: .iPhone), tracker: taken))
            out.append(Start(name: "taken stopping \(to)", flow: .stopping(stored, device: .iPhone), tracker: taken))
        }
        for (preset, tracker) in [("water", number), ("steps", number), ("stateOfMind", number), ("workout-run", run)] {
            // As the sheet opens on a tracker with no link, and on every link a record can hold.
            for flags in [K.flags, off] {
                for origin in [HealthLinkFlow.Origin.newTracker, .settings, .takeOver] {
                    for to in [HealthWhere.device, .tracker] {
                        let c = choice(preset, true, false, to)
                        out.append(Start(name: "\(origin) \(preset) \(to)", flow: HealthLinkFlow(
                            origin: origin, original: nil, choice: c, device: .iPhone), tracker: tracker, flags: flags))
                        // Again with a past to choose from, and nothing else to choose.
                        guard flags.copying, to == .tracker, preset != "water" else { continue }
                        out.append(Start(name: "\(origin) \(preset) with a past", flow: HealthLinkFlow(
                            origin: origin, original: nil, choice: c, device: .iPhone), tracker: tracker, past: past(tracker.sport)))
                    }
                }
                for direction in HealthLinkDirection.allCases {
                    for publish in [true, false] {
                        let metric = K.preset(preset).metric
                        let link = K.link(metric, direction, publish: publish, from: K.today)
                        let stored = HealthChoice(link: link, preset: preset)
                        let name = "\(preset) \(direction) \(publish) \(flags.copying)"
                        out.append(Start(name: "settings \(name)", flow: HealthLinkFlow(
                            origin: .settings, original: stored, choice: stored, device: .iPhone), tracker: tracker, flags: flags))
                        out.append(Start(name: "take-over \(name)", flow: HealthLinkFlow(
                            origin: .takeOver, original: nil, choice: stored, device: .iPhone), tracker: tracker, flags: flags))
                        out.append(Start(name: "stopping \(name)", flow: .stopping(stored, device: .iPhone), tracker: tracker,
                                         flags: flags))
                        out.append(Start(name: "again \(name)", flow: .askingAgain(stored, device: .iPhone), tracker: tracker,
                                         flags: flags))
                        out.append(Start(name: "here too \(name)", flow: .copyingHere(stored, device: .iPhone), tracker: tracker,
                                         flags: flags))
                        // Change how far back: with this device's consent, where it copies.
                        let copies = publish && stored.copies && flags.copying
                        let held = copies ? K.consent(metric, sport: tracker.sport, scope: tracker.scope) : nil
                        let was = HealthPastStep.Was(firstDay: "2026-01-01", picked: ["a"])
                        if direction == .read {
                            out.append(Start(name: "history \(name)", flow: .history(
                                stored, past: past(tracker.sport, was: was), held: held, device: .iPhone), tracker: tracker, flags: flags))
                        }
                        guard preset == "workout-run" else { continue }
                        let more = K.workout.with { $0.link = link; $0.tracker.scope = K.b; $0.flags = flags }
                        if let flow = more.scopeStart(.shouldRequest) {
                            out.append(Start(name: "scope \(name)", flow: flow, tracker: more.tracker, flags: flags))
                        }
                    }
                }
            }
        }
        return out
    }()

    /// What is wrong with a write, given how it was reached.
    static func problems(_ a: HealthApply, _ p: Place, _ s: Start) -> [String] {
        var out: [String] = []
        let was = p.flow.original
        let preset = p.flow.choice.preset
        let metric = K.preset(preset).metric
        let copies = a.choice?.copies == true
        if p.applied { out.append("written twice") }
        if copies, !["steps", "water", "workout"].contains(metric) { out.append("copies a sensitive type") }
        if a.consent != nil {
            // The copy step, or the box of How far back.
            if !p.agreed, !p.boxed { out.append("a consent nobody gave") }
            if a.consent?.copyPast == true || a.consent?.picked != nil, !p.boxed { out.append("a past nobody agreed to") }
            if !copies { out.append("a consent to nothing") }
            if !s.flags.copying { out.append("a consent with copying off") }
            if a.consent?.repo != s.tracker.repo || a.consent?.scope != s.tracker.scope || a.consent?.metric != metric {
                out.append("a consent to something else")
            }
        } else if copies, was?.copies != true || was?.preset != preset {
            out.append("copying with no consent")
        }
        if a.past != nil, !p.answered { out.append("a past nobody chose") }
        if a.choice?.read == true, s.tracker.hasOtherReader { out.append("reads a sport another tracker reads") }
        if a.choice?.save == true, !["water"].contains(preset) { out.append("saves what is only read") }
        if (a.linkIn == .record) != ["steps", "water", "workout"].contains(metric) { out.append("the link in the wrong place") }
        if a.deleteCopied || a.removeSaved, !p.stopped { out.append("deletes unasked") }
        if a.receiptRequest != nil, !p.asked { out.append("a request nobody saw") }
        if a.stopCopying, copies { out.append("stops and copies") }
        return out
    }

    @Test func everyWayThroughTheSheet() {
        var wrong: Set<String> = []
        var writes = 0, places = 0, pasts = 0, boxes = 0
        for start in Self.starts {
            var seen: Set<Place> = [Place(flow: start.flow)]
            var queue = Array(seen)
            while let place = queue.popLast() {
                places += 1
                for event in Self.events {
                    switch event {
                    // One kind and one way, or there are too many of them to walk.
                    case .setPreset, .setSave, .setRead: if start.past != nil { continue }
                    default: break
                    }
                    var next = place
                    let effects = next.flow.send(Self.given(event, place.flow, start), now: K.now, cal: K.cal, locale: Units.enUS, tracker: start.tracker,
                                                 flags: start.flags)
                    let from = place.flow.step
                    if from == .closed, !effects.isEmpty || next != place { wrong.insert("\(start.name): alive after it closed") }
                    if from == .confirmCopy, event == .confirmCopy { next.agreed = true }
                    if from == .confirmStop, case .confirmStop = event { next.stopped = true }
                    if from == .history, event == .choosePast {
                        next.answered = true
                        next.boxed = place.flow.past?.copyPast == true
                    }
                    if from == .choose { (next.agreed, next.stopped) = (false, false) }
                    for effect in effects {
                        switch effect {
                        case .apply(let a):
                            writes += 1
                            if a.past != nil { pasts += 1 }
                            if a.consent?.copyPast == true || a.consent?.picked != nil { boxes += 1 }
                            for problem in Self.problems(a, next, start) { wrong.insert("\(start.name), \(from) \(event): \(problem)") }
                            next.applied = true
                        case .requestAccess(let read, let save, _):
                            next.asked = true
                            if read.isEmpty, save.isEmpty { wrong.insert("\(start.name): asks for nothing") }
                            if !save.isSubset(of: ["water"]) { wrong.insert("\(start.name): asks to save \(save)") }
                        case .close:
                            if next.flow.step != .closed { wrong.insert("\(start.name): closed at \(next.flow.step)") }
                        default: break
                        }
                    }
                    if next.flow.step == .history {
                        let isKept = !start.flags.copying || !next.flow.choice.copies || K.preset(next.flow.choice.preset).isSensitive
                        if isKept, next.flow.pastBox != nil { wrong.insert("\(start.name): a box for what isn’t copied") }
                        if next.flow.pastBox == nil, next.flow.past?.copyPast == true { wrong.insert("\(start.name): a box ticked unseen") }
                        if next.flow.past?.first == nil { wrong.insert("\(start.name): asks with nothing to choose") }
                    } else if next.flow.past != nil, next.flow.step != .outcome {
                        wrong.insert("\(start.name): How far back at \(next.flow.step)")
                    }
                    // "Copy from this iPhone too" opens on it, and the section offers that only where it can be.
                    if next.flow.step == .confirmCopy, from != .confirmCopy,
                       !start.flags.copying || K.preset(next.flow.choice.preset).isSensitive {
                        wrong.insert("\(start.name): offers a copy that can’t be made")
                    }
                    if seen.insert(next).inserted { queue.append(next) }
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.sorted().prefix(12))")
        #expect(writes > 1000 && places > 1000 && pasts > 100 && boxes > 100)
    }
}
