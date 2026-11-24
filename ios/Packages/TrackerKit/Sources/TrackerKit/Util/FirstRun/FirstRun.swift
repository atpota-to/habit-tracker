import Foundation

// utils/firstRun.js (05 §1.27, §2.27; plan P6.2, artboards D0a, D0b,
// data-map §6.13): first run's plan, from what was picked and answered to
// what gets written.
//
//   alreadyTracking   the tracker a replay already has for an idea
//   startVisibility   who sees an idea at first
//   planCheckins      which check-in asks which idea (D-11: the Morning and
//                     Evening `times` check-ins)
//   joinSentence      D0b's line under the times
//   seedItemsFor      `TrackerStore.seedOnboarding`'s items (createTracker
//                     fields, through `Drafts.buildFields`)
//   checkinWrites     create or extend each check-in, never twice
//   firstCheckin      what "First check-in" opens, and its words
//   existingCheckin   the account's Evening or Morning, if any
//   startTimes        D0b's boxes on a replay: what exists, at its time
//   deviceTimesWrite  this device's times to write for a check-in, or nil
//
// One addition to the JS (25 §3.1, §11.5): the picks first run's Apple
// Health step fills in are never asked, like `Bluesky posts`, and the line
// says so in its own words (`HealthWords.firstRunJoin`). `planCheckins`
// takes their ids as `healthFilled`; with none it is the JS's.
//
// A check-in's id and name, and an idea's id, are told apart by code unit,
// as the JS's `===`, `Set` and `Map` tell them apart. So what the JS takes as
// a `Map` or an object keyed by idea id (`uris`, `visibility`) is a list of
// pairs here: a Swift dictionary would hold two ids that differ only in
// their Unicode normal form (two typed ideas, `Évening walk` composed and
// decomposed) as one key, while first run shows, seeds and asks both.

/// One of D0b's two check-ins (CHECKIN_TIMES).
public struct CheckinTimeDef: Sendable, Hashable {
    /// `evening`, `morning`: the plan's id, and the id a new check-in takes.
    public var id: String
    /// `Evening`.
    public var name: String
    /// `Evenings`: the box's words.
    public var label: String
    /// `20:30`.
    public var time: String

    public init(id: String, name: String, label: String, time: String) {
        self.id = id
        self.name = name
        self.label = label
        self.time = time
    }
}

/// D0b's boxes: each check-in on or off, at a time (`{ evening: { on, time
/// }, morning: { on, time } }`).
public struct StartTimes: Sendable, Hashable {
    public struct Slot: Sendable, Hashable {
        public var on: Bool
        /// `HH:MM`; `""` takes the check-in's usual time.
        public var time: String

        public init(on: Bool, time: String) {
            self.on = on
            self.time = time
        }
    }

    public var evening: Slot
    public var morning: Slot

    public init(evening: Slot, morning: Slot) {
        self.evening = evening
        self.morning = morning
    }

    /// The JS's `times = {}`: neither on.
    public static let none = StartTimes(evening: Slot(on: false, time: ""), morning: Slot(on: false, time: ""))

    func slot(_ planId: String) -> Slot {
        planId == "morning" ? morning : evening
    }
}

/// One check-in a plan asks (`planCheckins`' `checkins`).
public struct PlannedCheckin: Sendable, Hashable, Identifiable {
    /// `evening` or `morning`.
    public var id: String
    /// `Evening`.
    public var name: String
    public var time: String
    public var ideas: [FirstRunIdea]

    public init(id: String, name: String, time: String, ideas: [FirstRunIdea]) {
        self.id = id
        self.name = name
        self.time = time
        self.ideas = ideas
    }
}

/// Which check-in asks which idea (`planCheckins`).
public struct CheckinPlan: Sendable, Hashable {
    /// The evening first, each with at least one idea.
    public var checkins: [PlannedCheckin]
    /// Ideas no check-in can ask (it counts itself, a project): they stay on
    /// Trackers.
    public var left: [FirstRunIdea]
    /// The ideas a check-in can ask.
    public var askable: [FirstRunIdea]
    /// Ideas Apple Health fills in (first run's Health step, 25 §3.1): never
    /// asked either, and named in their own sentence. Empty in the JS.
    public var health: [FirstRunIdea]

    public init(checkins: [PlannedCheckin] = [], left: [FirstRunIdea] = [], askable: [FirstRunIdea] = [], health: [FirstRunIdea] = []) {
        self.checkins = checkins
        self.left = left
        self.askable = askable
        self.health = health
    }
}

/// One tracker `TrackerStore.seedOnboarding` makes: the idea's (or preset's)
/// id, the substrate and the `createTracker` fields (no `$type` or
/// `createdAt`: createTracker stamps them). `Onboarding.seedItemsFor` makes
/// the same.
public struct SeedItem: Sendable, Hashable, Identifiable {
    public var id: String
    public var substrate: Substrate
    public var fields: JSONObject

    public init(id: String, substrate: Substrate, fields: JSONObject) {
        self.id = id
        self.substrate = substrate
        self.fields = fields
    }
}

/// What to write for one planned check-in (`checkinWrites`).
public struct CheckinWrite: Sendable, Hashable {
    public enum Op: String, Sendable, CaseIterable {
        case create, update
    }

    public var op: Op
    /// The plan's `evening` or `morning`.
    public var planId: String
    /// The check-in to create, or the account's one to extend.
    public var id: String
    /// Its name (the account's own, for an update; nil when it has none).
    public var name: String?
    /// This device's time for it (`HH:MM`).
    public var time: String
    /// Every tracker it asks after the write, in its order.
    public var trackers: [String]
    /// For an update, how many of `trackers` are new; nil for a create.
    public var added: Int?

    public init(op: Op, planId: String = "", id: String = "", name: String? = nil, time: String, trackers: [String] = [],
                added: Int? = nil) {
        self.op = op
        self.planId = planId
        self.id = id
        self.name = name
        self.time = time
        self.trackers = trackers
        self.added = added
    }
}

/// What "First check-in" opens (`firstCheckin`): `{ id, count, sub }`.
public struct FirstCheckin: Sendable, Hashable {
    /// `evening` or `morning`.
    public var id: String
    /// How many questions it will ask.
    public var count: Int
    /// `4 questions, about a minute`.
    public var sub: String

    public init(id: String, count: Int, sub: String) {
        self.id = id
        self.count = count
        self.sub = sub
    }
}

/// firstRun.js.
public enum FirstRun {
    // MARK: - Constants (verbatim)

    /// CHECKIN_TIMES.evening.
    public static let evening = CheckinTimeDef(id: "evening", name: "Evening", label: "Evenings", time: "20:30")
    /// CHECKIN_TIMES.morning.
    public static let morning = CheckinTimeDef(id: "morning", name: "Morning", label: "Mornings", time: "07:00")
    /// CHECKIN_TIMES, the evening first.
    public static let checkinTimes = [evening, morning]

    /// CHECKIN_TIMES[planId]: nil for anything but `evening` and `morning`.
    public static func checkinTime(_ planId: String) -> CheckinTimeDef? {
        checkinTimes.first { JSText.utf8Equal($0.id, planId) }
    }

    private static let numberWords = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    // MARK: - Words

    /// numberWord: `four` up to ten, then the digits.
    public static func numberWord(_ n: Int) -> String {
        numberWords.indices.contains(n) ? numberWords[n] : String(n)
    }

    /// pickedWords: `4 picked`, `Nothing picked yet`.
    public static func pickedWords(_ n: Int) -> String {
        n > 0 ? "\(n) picked" : "Nothing picked yet"
    }

    // MARK: - A replay

    /// alreadyTracking: a replay (Settings, data-map §6.13) must not seed a
    /// second Water: the live tracker with the idea's name (trimmed, any
    /// case, runs of whitespace as one) and kind, or nil.
    public static func alreadyTracking(_ idea: FirstRunIdea?, _ trackers: [TrackerRef]) -> TrackerRef? {
        guard let idea else { return nil }
        let name = norm(idea.label)
        guard !name.isEmpty else { return nil }
        // (t.substrate || null) === idea.preset.substrate: the stored kind, not substrateOf.
        return trackers.first { t in
            !jsTruthy(t.value["archivedAt"]) && JSText.utf8Equal(norm(jsTruthyText(t.value["name"])), name)
                && t.substrate == idea.preset.substrate
        }
    }

    /// startVisibility: who sees an idea at first (D0b): a personal one
    /// (mood, weight) starts off your profile whatever the default; the rest
    /// take the account's default (D-6: none means off your profile).
    public static func startVisibility(_ idea: FirstRunIdea?, _ accountDefault: TrackerVisibility?) -> TrackerVisibility {
        if let sensitive = idea?.sensitive, !sensitive.isEmpty { return .unlisted }
        return accountDefault == .public ? .public : .unlisted
    }

    // MARK: - The plan

    /// planCheckins: which check-in asks which idea. With both on, an idea
    /// goes to its own `slot` (Sleep, Meditation, Weight in the morning),
    /// and if that leaves one empty everything goes to the other; with one
    /// on, it asks everything; with none, nothing (D-15: Trackers logs every
    /// one directly). Ideas no check-in can ask are `left`; the ones Apple
    /// Health fills in (`healthFilled`, by idea id) are `health`. The
    /// evening comes first.
    public static func planCheckins(_ ideas: [FirstRunIdea], times: StartTimes, healthFilled: [String] = []) -> CheckinPlan {
        let filled = ideas.filter { idea in healthFilled.contains { JSText.utf8Equal($0, idea.id) } }
        let list = ideas.filter { idea in !filled.contains { JSText.utf8Equal($0.id, idea.id) } }
        let askable = list.filter(\.asked)
        let left = list.filter { !$0.asked }
        let on = ["evening", "morning"].filter { times.slot($0).on }
        var groups: [String: [FirstRunIdea]] = ["evening": [], "morning": []]
        if on.count == 2 {
            for i in askable { groups[i.slot == .morning ? "morning" : "evening", default: []].append(i) }
            if groups["morning"]?.isEmpty ?? true {
                groups["evening"] = askable
            } else if groups["evening"]?.isEmpty ?? true {
                groups["morning"] = askable
            }
        } else if on.count == 1 {
            groups[on[0]] = askable
        }
        let checkins = on.compactMap { k -> PlannedCheckin? in
            guard let def = checkinTime(k), let ideas = groups[k], !ideas.isEmpty else { return nil }
            let time = times.slot(k).time
            return PlannedCheckin(id: def.id, name: def.name, time: time.isEmpty ? def.time : time, ideas: ideas)
        }
        return CheckinPlan(checkins: checkins, left: left, askable: askable, health: filled)
    }

    /// `who`: `Sleep and Weight`, or `Four` past three names.
    private static func who(_ ideas: [FirstRunIdea]) -> String {
        ideas.count <= 3 ? HomeModel.listWords(ideas.map(\.label)) : capitalized(numberWord(ideas.count))
    }

    private static func joins(_ n: Int) -> String {
        n == 1 ? "joins" : "join"
    }

    /// joinSentence: D0b's line under the times: who joins which check-in,
    /// then what stays on Trackers. `All four join the evening check-in. You
    /// can move any of them later.` `""` with nothing picked. Picks Apple
    /// Health fills in stay on Trackers in their own words (25 §3.1:
    /// `Steps and Sleep fill in from Apple Health, so they stay on
    /// Trackers.`).
    public static func joinSentence(_ plan: CheckinPlan?) -> String {
        let cs = plan?.checkins ?? []
        let left = plan?.left ?? []
        let health = plan?.health ?? []
        var parts: [String] = []
        if cs.count == 1 {
            let c = cs[0]
            let n = c.ideas.count
            let subject = n == 1 ? c.ideas[0].label : n == 2 ? "Both" : "All \(numberWord(n))"
            parts.append("\(subject) \(joins(n)) the \(lowercased(c.name)) check-in.")
        } else if cs.count == 2 {
            // cs.find((c) => c.id === 'morning') || cs[1], and the other one.
            let m = cs.firstIndex { JSText.utf8Equal($0.id, "morning") } ?? 1
            let morning = cs[m]
            let evening = cs[m == 0 ? 1 : 0]
            let mi = morning.ideas
            let ei = evening.ideas
            parts.append("\(who(mi)) \(joins(mi.count)) the \(lowercased(morning.name)) check-in.")
            parts.append("\(ei.count <= 3 ? who(ei) : "The other \(numberWord(ei.count))") \(joins(ei.count)) the \(lowercased(evening.name)) one.")
        } else if !(plan?.askable ?? []).isEmpty {
            parts.append("No check-in for now. Each one logs in one tap from Trackers.")
        }
        if !left.isEmpty, !cs.isEmpty { parts.append("\(who(left)) \(left.count == 1 ? "stays" : "stay") on Trackers.") }
        if !health.isEmpty, !cs.isEmpty { parts.append(HealthWords.firstRunJoin(health.map(\.label))) }
        if !cs.isEmpty {
            parts.append(cs.reduce(0) { $0 + $1.ideas.count } == 1 ? "You can move it later." : "You can move any of them later.")
        }
        return parts.joined(separator: " ")
    }

    // MARK: - What gets written

    /// seedItemsFor: `seedOnboarding`'s items, in pick order, each idea
    /// once. The fields come from the producer New tracker uses
    /// (`Drafts.draftFromPreset`, then `Drafts.buildFields`), named for the
    /// idea, with the check-in question as `prompt` and the visibility
    /// chosen on D0b (`visibility`, idea id and choice; a later pair for
    /// the same id wins; none leaves it to createTracker, the account's
    /// default). `skip` (idea ids) leaves out what a replay already has.
    /// `now` dates goal deadlines and connections; `newId` names each quick
    /// pick and step.
    public static func seedItemsFor(_ ideas: [FirstRunIdea], visibility: [(id: String, visibility: TrackerVisibility)] = [],
                                    skip: [String] = [], now: Date, cal: JSCalendar, newId: () -> String) -> [SeedItem] {
        var visOf = JSStringMap<TrackerVisibility>()
        for pair in visibility { visOf.set(pair.id, pair.visibility) }
        var out: [SeedItem] = []
        for idea in ideas {
            if skip.contains(where: { JSText.utf8Equal($0, idea.id) }) || out.contains(where: { JSText.utf8Equal($0.id, idea.id) }) {
                continue
            }
            guard var draft = Drafts.draftFromPreset(idea.preset, now: now, newId: newId) else { continue }
            draft.name = idea.label
            if let prompt = idea.prompt, !prompt.isEmpty { draft.prompt = prompt }
            if let v = visOf[idea.id] { draft.visibility = v }
            out.append(SeedItem(id: idea.id, substrate: draft.substrate ?? idea.preset.substrate,
                                fields: Drafts.buildFields(draft, now: now, cal: cal, newId: newId)))
        }
        return out
    }

    /// `checkinList`: the config's check-ins with a string id.
    private static func checkinList(_ config: CheckinsValue?) -> [CheckinDef] {
        (config?.raw["checkins"]?.arrayValue ?? []).compactMap { item -> CheckinDef? in
            guard let raw = item.objectValue, raw["id"]?.stringValue != nil else { return nil }
            return CheckinDef(raw: raw)
        }
    }

    /// `findExisting`: the same id, else the same name (trimmed, any case,
    /// runs of whitespace as one).
    private static func findExisting(_ list: [CheckinDef], _ id: String, _ name: String) -> CheckinDef? {
        if let same = list.first(where: { $0.id.map { JSText.utf8Equal($0, id) } ?? false }) { return same }
        let want = norm(name)
        return list.first { JSText.utf8Equal(norm(jsTruthyText($0.raw["name"])), want) }
    }

    /// existingCheckin: the check-in the account already has for D0b's
    /// `evening` or `morning` (the same id, else the same name, as
    /// `checkinWrites` matches), or nil.
    public static func existingCheckin(_ config: CheckinsValue?, _ planId: String) -> CheckinDef? {
        guard let def = checkinTime(planId) else { return nil }
        return findExisting(checkinList(config), def.id, def.name)
    }

    /// startTimes: D0b's boxes when first run opens. A first run has
    /// Evenings on at 20:30 and Mornings off at 07:00. A replay starts each
    /// box ticked when the account already has that check-in, at this
    /// device's first time for it, so morning ideas go to the Morning it
    /// has; with neither, it starts as a first run does. A check-in that is
    /// not a `times` one lends no time.
    public static func startTimes(_ config: CheckinsValue?, deviceFor: CheckinDeviceLookup?) -> StartTimes {
        func slot(_ def: CheckinTimeDef) -> (have: Bool, time: String) {
            let have = existingCheckin(config, def.id)
            var times: [String] = []
            if have == nil || have?.raw["schedule"]?.objectValue?["kind"] == .string("times") {
                // deviceFor(have?.id || CHECKIN_TIMES[k].id)?.times || []
                let id = have?.id.flatMap { $0.isEmpty ? nil : $0 } ?? def.id
                times = deviceFor?.device(for: id)?.times ?? []
            }
            let first = times.first ?? ""
            return (have != nil, first.isEmpty ? def.time : first)
        }
        let e = slot(evening)
        let m = slot(morning)
        let any = e.have || m.have
        return StartTimes(evening: .init(on: any ? e.have : true, time: e.time), morning: .init(on: m.have, time: m.time))
    }

    /// deviceTimesWrite: this device's times to write for one of
    /// `checkinWrites`' writes, or nil for none. A new check-in gets its
    /// time. An existing one keeps what it has unless the time was changed:
    /// then only its first time is replaced (a twice-a-day check-in keeps
    /// its second). A check-in whose schedule isn't `times` never gets times
    /// it can't use. `existing` is the account's check-in
    /// (`existingCheckin`), `current` this device's times for it.
    public static func deviceTimesWrite(_ write: CheckinWrite?, existing: CheckinDef?, current: [String] = []) -> [String]? {
        guard let write, !write.time.isEmpty else { return nil }
        if write.op == .create { return [write.time] }
        guard let existing, existing.raw["schedule"]?.objectValue?["kind"] == .string("times") else { return nil }
        if let first = current.first, JSText.utf8Equal(first, write.time) { return nil }
        return [write.time] + current.dropFirst()
    }

    /// checkinWrites: what to write for each planned check-in. `uris` pairs
    /// an idea id with its tracker's URI (the new one, or what a replay
    /// already had; a later pair for the same id wins). A check-in the
    /// account already has (the same id, or the same name) is extended with
    /// the trackers it doesn't ask yet, so a replay never makes a second
    /// Evening; one with nothing new is still written (`added: 0`, 05 open
    /// question 12). A planned check-in none of whose ideas has a tracker is
    /// left out.
    public static func checkinWrites(_ plan: CheckinPlan?, uris: [(id: String, uri: String)], config: CheckinsValue?) -> [CheckinWrite] {
        checkinWrites(plan, uriOf: table(uris), config: config)
    }

    /// `checkinWrites` over `uriOf`, the JS's `uris` as a `Map`.
    private static func checkinWrites(_ plan: CheckinPlan?, uriOf: JSStringMap<String>, config: CheckinsValue?) -> [CheckinWrite] {
        let existing = checkinList(config)
        var out: [CheckinWrite] = []
        for c in plan?.checkins ?? [] {
            // [...new Set(ideas' URIs that start at://)]
            var trackers: [String] = []
            for idea in c.ideas {
                guard let u = uriOf[idea.id], u.utf8.starts(with: "at://".utf8),
                      !trackers.contains(where: { JSText.utf8Equal($0, u) })
                else { continue }
                trackers.append(u)
            }
            if trackers.isEmpty { continue }
            if let have = findExisting(existing, c.id, c.name) {
                // A list that holds anything but strings keeps its strings (the header's narrowing).
                let cur = (have.raw["trackers"]?.arrayValue ?? []).compactMap(\.stringValue)
                let add = trackers.filter { u in !cur.contains { JSText.utf8Equal($0, u) } }
                out.append(CheckinWrite(op: .update, planId: c.id, id: have.id ?? "", name: have.raw["name"]?.stringValue, time: c.time,
                                        trackers: cur + add, added: add.count))
            } else {
                out.append(CheckinWrite(op: .create, planId: c.id, id: c.id, name: c.name, time: c.time, trackers: trackers))
            }
        }
        return out
    }

    /// firstCheckin: what "First check-in" opens (D0b): with both
    /// check-ins, the morning one before noon and the evening one after;
    /// else the one there is. `counts` (`["evening": 7]`) is how many a
    /// check-in will ask when a replay adds to one the account already has
    /// (`plannedCounts`). nil with no check-in.
    public static func firstCheckin(_ plan: CheckinPlan?, now: Date, cal: JSCalendar, counts: [String: Int] = [:]) -> FirstCheckin? {
        let cs = plan?.checkins ?? []
        guard let first = cs.first else { return nil }
        let morning = cs.first { JSText.utf8Equal($0.id, "morning") }
        let evening = cs.first { JSText.utf8Equal($0.id, "evening") }
        let pick = (cal.parts(of: now).hour < 12 ? morning ?? evening : evening ?? morning) ?? first
        let n = Swift.max(pick.ideas.count, lookup(counts, pick.id) ?? 0)
        let time = HomeModel.timeWords(Double(n * CheckinModel.secondsPerCard))
        return FirstCheckin(id: pick.id, count: n, sub: "\(n == 1 ? "One question" : "\(n) questions"), \(lowerFirst(time))")
    }

    /// plannedCounts: `checkinWrites`' sizes before anything exists
    /// (`["evening": 7]`): each idea stands in for its tracker, its URI or
    /// `at://planned/<idea id>`.
    public static func plannedCounts(_ plan: CheckinPlan?, uris: [(id: String, uri: String)], config: CheckinsValue?) -> [String: Int] {
        let uriOf = table(uris)
        var stand = JSStringMap<String>()
        for c in plan?.checkins ?? [] {
            for i in c.ideas {
                let uri = uriOf[i.id].flatMap { $0.isEmpty ? nil : $0 } ?? "at://planned/\(URIComponent.encode(i.id))"
                stand.set(i.id, uri)
            }
        }
        var out: [String: Int] = [:]
        for w in checkinWrites(plan, uriOf: stand, config: config) { out[w.planId] = w.trackers.count }
        return out
    }

    // MARK: - Pieces

    /// `norm`: trimmed, lower case, each run of whitespace one space.
    private static func norm(_ s: String?) -> String {
        JSText.collapseWS(JSText.lowercased(JSText.trim(s ?? "")))
    }

    /// `s.toLowerCase()`.
    private static func lowercased(_ s: String) -> String {
        JSText.lowercased(s)
    }

    /// `cap`: the first UTF-16 unit's capital (`Four`).
    private static func capitalized(_ s: String) -> String {
        guard let first = s.unicodeScalars.first, first.value <= 0xFFFF else { return s }
        var out = String.UnicodeScalarView()
        out.append(contentsOf: first.properties.uppercaseMapping.unicodeScalars)
        out.append(contentsOf: s.unicodeScalars.dropFirst())
        return String(out)
    }

    /// `time[0].toLowerCase() + time.slice(1)` of the time words, which start
    /// with an ASCII capital.
    private static func lowerFirst(_ s: String) -> String {
        guard let first = s.unicodeScalars.first, first.isASCII else { return s }
        return String(first).lowercased() + String(s.unicodeScalars.dropFirst())
    }

    /// Idea ids and URIs as the JS's `Map`: set in order, so a later pair
    /// for the same id (by code unit) wins.
    private static func table(_ pairs: [(id: String, uri: String)]) -> JSStringMap<String> {
        var out = JSStringMap<String>()
        for pair in pairs { out.set(pair.id, pair.uri) }
        return out
    }

    /// A JS `Map`'s or object's `get(key)`: the value under exactly that key
    /// (a dictionary finds a key by its text, so the key found is checked to
    /// be the same code units).
    private static func lookup<V>(_ table: [String: V], _ key: String) -> V? {
        guard let index = table.index(forKey: key), JSText.utf8Equal(table[index].key, key) else { return nil }
        return table[index].value
    }
}
