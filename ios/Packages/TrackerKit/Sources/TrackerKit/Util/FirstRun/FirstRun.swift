// First run's plan (docs/ios/port/05-utils-trackers.md §2.27, §3.3, §3.3a;
// `src/utils/firstRun.js`; vectors §5.13.2): from what was picked and
// answered to what gets written. Which check-in asks what and the line that
// says so, the trackers to make, the check-ins and areas to make or extend
// (a replay never makes a second Evening, or a second Training), and what
// "First check-in" opens.
//
// Which areas first run makes, and the line about them, are
// `Areas.firstRunAreas` and `Areas.firstRunAreasLine`; this only turns them
// into writes.

import Foundation

/// One of first run's two check-ins (`CHECKIN_TIMES`' rows).
public struct CheckinTime: Sendable, Hashable, Identifiable {
    public let id: IdeaSlot
    /// The check-in's name.
    public let name: String
    /// Its box's words.
    public let label: String
    /// Its clock time until one is chosen, "HH:MM".
    public let time: String
}

/// The setup step's two boxes and their times.
public struct StartTimes: Sendable, Hashable {
    /// One box: whether it is ticked, and its clock time.
    public struct Slot: Sendable, Hashable {
        public var on: Bool
        /// "HH:MM"; empty reads as the check-in's own.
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

    public subscript(slot: IdeaSlot) -> Slot {
        get { slot == .evening ? evening : morning }
        set { if slot == .evening { evening = newValue } else { morning = newValue } }
    }
}

/// A check-in first run will make or extend, and the ideas it asks.
public struct PlannedCheckin: Sendable, Hashable, Identifiable {
    /// `evening` or `morning`; its raw value is a new check-in's id.
    public var id: IdeaSlot
    public var name: String
    /// "HH:MM".
    public var time: String
    public var ideas: [FirstRunIdea]

    public init(id: IdeaSlot, name: String, time: String, ideas: [FirstRunIdea]) {
        self.id = id
        self.name = name
        self.time = time
        self.ideas = ideas
    }
}

/// Which check-in asks which idea.
public struct CheckinPlan: Sendable, Hashable {
    /// The evening first; one with nothing to ask isn't here.
    public var checkins: [PlannedCheckin]
    /// The picks no check-in can ask (one that counts itself, a project).
    public var left: [FirstRunIdea]
    /// The picks a check-in can ask.
    public var askable: [FirstRunIdea]
    /// The picks kept in a private space: this app's check-ins are public
    /// records (I-148), so none asks about one.
    public var apart: [FirstRunIdea]
    /// The picks Apple Health fills in, so no check-in asks them either
    /// (Swift only: 25 §3.1; empty on the web's path).
    public var filled: [FirstRunIdea]

    public init(checkins: [PlannedCheckin], left: [FirstRunIdea], askable: [FirstRunIdea], apart: [FirstRunIdea] = [],
                filled: [FirstRunIdea] = []) {
        self.checkins = checkins
        self.left = left
        self.askable = askable
        self.apart = apart
        self.filled = filled
    }
}

/// Who can see a pick: a tracker's two words, or your own private space.
public enum IdeaVisibility: String, Sendable, Hashable, CaseIterable {
    case `public`, unlisted, space

    public init(_ visibility: TrackerVisibility) { self = visibility == .public ? .public : .unlisted }

    public var words: TrackerVisibilityWords {
        switch self {
        case .public: TrackerVisibilityWords.public
        case .unlisted: TrackerVisibilityWords.unlisted
        case .space: TrackerVisibilityWords.space
        }
    }
}

/// A tracker for `seedOnboarding` to make.
public struct SeedItem: Sendable, Hashable {
    /// The idea's, the preset's or nil: what a `FolderDef` names it by.
    /// `seedOnboarding` makes one tracker per id, and one for each item
    /// without.
    public var id: String?
    public var substrate: Substrate
    /// The record's fields; `createTracker` adds `$type` and `createdAt`.
    public var fields: JSONObject
    /// The private space it is made in; nil for the public repo.
    public var space: String?
    /// How far back one that counts another app's records starts; nil from
    /// today.
    public var past: SeedPast?

    public init(id: String?, substrate: Substrate, fields: JSONObject, space: String? = nil, past: SeedPast? = nil) {
        self.id = id
        self.substrate = substrate
        self.fields = fields
        self.space = space
        self.past = past
    }
}

/// A check-in to make, or one the account has to extend.
public struct CheckinWrite: Sendable, Hashable {
    public enum Op: String, Sendable, Hashable {
        case create, update
    }

    public var op: Op
    /// The plan's check-in.
    public var planId: IdeaSlot
    /// The check-in to make or extend: a replay's may have an id of its own.
    public var id: String
    public var name: String
    /// "HH:MM", for this device.
    public var time: String
    /// Every tracker it is to ask, in order: what it had, then what is new.
    public var trackers: [String]
    /// How many an update adds, which may be none; nil for one being made.
    public var added: Int?

    public init(op: Op, planId: IdeaSlot, id: String, name: String, time: String, trackers: [String], added: Int? = nil) {
        self.op = op
        self.planId = planId
        self.id = id
        self.name = name
        self.time = time
        self.trackers = trackers
        self.added = added
    }
}

/// What "First check-in" opens.
public struct FirstCheckin: Sendable, Hashable {
    /// The plan's check-in.
    public var id: IdeaSlot
    /// How many questions it will ask.
    public var count: Int
    /// "4 questions, about a minute".
    public var sub: String

    public init(id: IdeaSlot, count: Int, sub: String) {
        self.id = id
        self.count = count
        self.sub = sub
    }
}

/// An area to make, or one the account has to extend.
public struct AreaWrite: Sendable, Hashable {
    public var templateId: String
    public var name: String
    /// Tracker AT-URIs in the template's order, at least two.
    public var members: [String]
    /// The area of the same name a replay extends; nil for a new one.
    public var into: FolderRef?

    public init(templateId: String, name: String, members: [String], into: FolderRef?) {
        self.templateId = templateId
        self.name = name
        self.members = members
        self.into = into
    }
}

public enum FirstRun {
    /// `CHECKIN_TIMES`, the evening first.
    public static let checkinTimes: [CheckinTime] = [
        CheckinTime(id: .evening, name: "Evening", label: "Evenings", time: "20:30"),
        CheckinTime(id: .morning, name: "Morning", label: "Mornings", time: "07:00"),
    ]

    /// `CHECKIN_TIMES[id]`.
    public static func checkinTime(_ slot: IdeaSlot) -> CheckinTime { checkinTimes[slot == .evening ? 0 : 1] }

    // MARK: Words

    private static let numberWords = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    /// `numberWord(n)`: "four" up to ten, then the digits.
    public static func numberWord(_ n: Int) -> String {
        numberWords.indices.contains(n) ? numberWords[n] : String(n)
    }

    /// `pickedWords(n)`: "4 picked", "Nothing picked yet".
    public static func pickedWords(_ n: Int) -> String { n > 0 ? "\(n) picked" : "Nothing picked yet" }

    /// `norm(s)`: a name's words whatever their case and spacing, as its
    /// UTF-8, so two names compare as JS strings do.
    private static func norm(_ s: String?) -> [UInt8] {
        Array(JSText.collapseWS(GoalText.jsLowerCase(JSText.trim(s ?? ""))).utf8)
    }

    // MARK: One idea

    /// `alreadyTracking(idea, trackers)`: the live tracker a replay already
    /// has under the idea's name and of its kind, so it never makes a second
    /// Water; nil for none. One suggested from another app is tracked by
    /// whatever counts the same records, under any name.
    public static func alreadyTracking(_ idea: FirstRunIdea?, _ trackers: [TrackerRef]) -> TrackerRef? {
        if let counting = AppSuggestions.tracked(idea, trackers) { return counting }
        let name = norm(idea?.label)
        guard let idea, !name.isEmpty else { return nil }
        return trackers.first {
            $0.substrate == idea.preset.substrate && !jsTruthy($0.value["archivedAt"])
                && norm(Analytics.truthyString($0.value["name"])) == name
        }
    }

    /// `startVisibility(idea, accountDefault)`: who sees an idea at first: the
    /// account's default (`TrackerStore.defaultVisibility`), and for a health
    /// one (Sleep, Mood, Weight, a typed "Migraines") nobody has said yet, nil
    /// (D-35).
    public static func startVisibility(_ idea: FirstRunIdea?, accountDefault: TrackerVisibility) -> TrackerVisibility? {
        if let idea {
            var record = idea.preset.raw
            record["name"] = .string(idea.label)
            if HealthData.isHealth(record) { return nil }
        }
        return accountDefault
    }

    /// `spaceOffered(idea)`: it may be kept in a private space. Books and Films
    /// may not (D-31): their records are Bookhive's and Popfeed's, public there
    /// whatever the tracker says.
    public static func spaceOffered(_ idea: FirstRunIdea?) -> Bool {
        guard let idea else { return false }
        return Library.libraryOfConnection(idea.preset.raw["connection"]) == nil
    }

    /// `SPACE_MEANS`: the third choice, said once over the list beside
    /// `TrackerVisibilityWords.means`, which says the other two.
    /// `SpaceCopy.notEncrypted` follows it.
    public static let spaceMeans = "A private space keeps it to only you, and it can’t be moved out later."

    /// `whoChoices(idea, { spaces })`: an idea's menu, in order: a private
    /// space where spaces work here and it may go in one.
    public static func whoChoices(_ idea: FirstRunIdea?, spaces: Bool) -> [IdeaVisibility] {
        spaces && spaceOffered(idea) ? [.public, .unlisted, .space] : [.public, .unlisted]
    }

    /// `visibilityFor(idea, choice, accountDefault, { spaces })`: what was
    /// chosen, else where it starts; nil for a health one nobody has answered.
    /// A private space chosen where it isn't offered any more is nil too, for
    /// any idea: it is asked again, never made public because that is where it
    /// would have started.
    public static func visibility(for idea: FirstRunIdea?, choice: IdeaVisibility?, accountDefault: TrackerVisibility,
                                  spaces: Bool) -> IdeaVisibility? {
        switch choice {
        case .space?: whoChoices(idea, spaces: spaces).contains(.space) ? .space : nil
        case let chosen?: chosen
        case nil: startVisibility(idea, accountDefault: accountDefault).map { IdeaVisibility($0) }
        }
    }

    // MARK: Which check-in asks what

    /// `planCheckins(ideas, times, { inSpace })`: with both check-ins on, an
    /// idea goes to its own slot (Sleep, Meditation and Weight in the morning),
    /// and if that leaves one empty the other asks everything; with one on, it
    /// asks everything; with none, nothing (D-15: Trackers logs every one). An
    /// idea no check-in can ask is `left`; one `inSpace` names, by its id, is
    /// `apart`.
    ///
    /// `healthFilled` (Swift only: 25 §3.1) holds the ids of the picks Apple
    /// Health fills in: they go to `filled`, never asked, `left` or `apart`.
    public static func planCheckins(_ ideas: [FirstRunIdea?], times: StartTimes, healthFilled: Set<String> = [],
                                    inSpace: Set<String> = []) -> CheckinPlan {
        let picks = ideas.compactMap { $0 }
        let filled = picks.filter { healthFilled.contains($0.id) }
        let apart = picks.filter { inSpace.contains($0.id) && !healthFilled.contains($0.id) }
        let rest = picks.filter { !healthFilled.contains($0.id) && !inSpace.contains($0.id) }
        let askable = rest.filter(\.asked)
        let on = checkinTimes.filter { times[$0.id].on }

        let checkins = on.map { def in
            // With both on and every idea in one slot, the other is empty and
            // goes below.
            let ideas = on.count == 2 ? askable.filter { ($0.slot == .morning) == (def.id == .morning) } : askable
            let time = times[def.id].time
            return PlannedCheckin(id: def.id, name: def.name, time: time.isEmpty ? def.time : time, ideas: ideas)
        }
        return CheckinPlan(checkins: checkins.filter { !$0.ideas.isEmpty }, left: rest.filter { !$0.asked },
                           askable: askable, apart: apart, filled: filled)
    }

    /// `who(ideas)`: "Sleep and Weight", or "Four" past three names.
    private static func who(_ ideas: [FirstRunIdea]) -> String {
        ideas.count <= 3 ? FriendsFeed.listWords(ideas.map(\.label)) : GoalPace.cap(numberWord(ideas.count))
    }

    private static func joins(_ n: Int) -> String { n == 1 ? "joins" : "join" }

    /// `joinSentence(plan)`: the line under the times: who joins which
    /// check-in, then what stays on Trackers. "All four join the evening
    /// check-in. You can move any of them later." With only what no check-in
    /// can ask, that they stay there; one in a private space last, with its
    /// reason. Empty with nothing picked.
    public static func joinSentence(_ plan: CheckinPlan?) -> String {
        guard let plan else { return "" }
        let checkins = plan.checkins
        var parts: [String] = []
        if checkins.count == 1 {
            let c = checkins[0]
            let n = c.ideas.count
            let subject = n == 1 ? c.ideas[0].label : n == 2 ? "Both" : "All \(numberWord(n))"
            parts.append("\(subject) \(joins(n)) the \(c.name.lowercased()) check-in.")
        } else if checkins.count == 2 {
            let m = checkins.firstIndex { $0.id == .morning } ?? 1
            let morning = checkins[m]
            let evening = checkins[1 - m]
            let e = evening.ideas
            parts.append("\(who(morning.ideas)) \(joins(morning.ideas.count)) the \(morning.name.lowercased()) check-in.")
            parts.append("\(e.count <= 3 ? who(e) : "The other \(numberWord(e.count))") \(joins(e.count)) the \(evening.name.lowercased()) one.")
        } else if !plan.askable.isEmpty {
            parts.append("No check-in for now. Each one logs in one tap from Trackers.")
        } else if !plan.left.isEmpty {
            // Only what no check-in can ask: the times above make none, and
            // the line says so.
            let n = plan.left.count
            parts.append("\(n <= 3 ? who(plan.left) : "All \(numberWord(n))") \(stays(n)) on Trackers, with nothing for a check-in to ask.")
        }
        if !checkins.isEmpty {
            if !plan.left.isEmpty { parts.append("\(who(plan.left)) \(stays(plan.left.count)) on Trackers.") }
            if !plan.filled.isEmpty {
                parts.append("\(who(plan.filled)) " + (plan.filled.count == 1
                        ? "fills in from Apple Health, so it stays on Trackers."
                        : "fill in from Apple Health, so they stay on Trackers."))
            }
            parts.append(checkins.reduce(0) { $0 + $1.ideas.count } == 1 ? "You can move it later." : "You can move any of them later.")
        }
        // Last: "You can move it later" is about the check-ins, and one in a
        // private space can't be moved out of it. Not after "No check-in for
        // now", which already says where each is logged.
        if !plan.apart.isEmpty, !checkins.isEmpty || plan.askable.isEmpty {
            let n = plan.apart.count
            parts.append("\(n <= 3 ? who(plan.apart) : "\(GoalPace.cap(numberWord(n))) of them") \(stays(n)) on Trackers: "
                + "a public check-in can’t ask about a private tracker.")
        }
        return parts.joined(separator: " ")
    }

    private static func stays(_ n: Int) -> String { n == 1 ? "stays" : "stay" }

    /// `checkinsLine(plan)`: what others see of the check-ins this step makes
    /// or adds to, and nothing when it makes none: with Books alone no
    /// check-in is made, and a line about check-ins would be about nothing.
    /// This app's check-ins are all public (I-148), so it is the one line.
    public static func checkinsLine(_ plan: CheckinPlan?) -> String {
        (plan?.checkins ?? []).isEmpty ? "" : CheckinSetup.privacyLine
    }

    /// `libraryLockLine(ideas, { spaces })`: why Books and Films have two
    /// words in their menu where the others have three: "Books can’t go in a
    /// private space: it’s kept in Bookhive, where anyone can see it." Empty
    /// where spaces don't work (no menu has the third word), or with neither
    /// picked.
    public static func libraryLockLine(_ ideas: [FirstRunIdea?], spaces: Bool) -> String {
        guard spaces else { return "" }
        let list = ideas.compactMap { $0 }.filter { !spaceOffered($0) }
        guard !list.isEmpty else { return "" }
        var apps: [String] = []
        for idea in list {
            guard let app = Library.libraryOfConnection(idea.preset.raw["connection"]).map({ Library.info($0).app }),
                  !apps.contains(where: { JSText.utf8Equal($0, app) }) else { continue }
            apps.append(app)
        }
        let one = list.count == 1
        return "\(FriendsFeed.listWords(list.map(\.label))) can’t go in a private space: \(one ? "it’s" : "they’re") kept in "
            + "\(FriendsFeed.listWords(apps)), where anyone can see \(one ? "it" : "them")."
    }

    // MARK: The trackers

    /// `ideaMark(idea)`: the emoji and colour an idea's tracker is made with:
    /// its own, else the ones its name asks for (`TrackerMark.word`), else its
    /// kind's emoji and the colour that goes with it. `seedItems` writes the
    /// same.
    public static func ideaMark(_ idea: FirstRunIdea) -> TrackerMark.Mark {
        let own = idea.preset.icon ?? ""
        let emoji = !own.isEmpty ? own : TrackerMark.word(idea.label)?.emoji
            ?? TrackerGlyph.emoji(for: GlyphSubject(substrate: idea.preset.substrate.rawValue, value: TrackerValue(raw: idea.preset.raw)))
        let color = idea.preset.color ?? ""
        return TrackerMark.Mark(emoji: emoji, color: color.isEmpty ? TrackerMark.color(for: emoji) : color)
    }

    /// `seedItemsFor(ideas, visibility, { now, skip, space })`: a tracker for every
    /// idea, for `seedOnboarding`, each once and in the order picked, each
    /// with an emoji (the idea's own, else the one its name points at).
    /// `skip` holds the ideas already tracked. An idea with no visibility chosen has
    /// none, so `createTracker` gives it the account's default.
    ///
    /// One chosen for a private space goes to `space`, the account's own. With
    /// none to go to, or for an idea that can't be in one, it is left out:
    /// chosen private, it is never made in the public repo. The screen makes
    /// the space first and doesn't get here without it.
    public static func seedItems(_ ideas: [FirstRunIdea?], visibility: [String: IdeaVisibility] = [:], skip: Set<String> = [],
                                 space: String? = nil, now: Date, system: UnitSystem, cal: JSCalendar) -> [SeedItem] {
        var seen = Set<CodeUnits>()
        return ideas.compactMap { idea -> SeedItem? in
            guard let idea, !skip.contains(idea.id), seen.insert(CodeUnits(idea.id)).inserted,
                  var draft = Drafts.draftFromPreset(idea.preset, now: now, system: system, cal: cal) else { return nil }
            draft.name = idea.label
            if let prompt = idea.prompt, !prompt.isEmpty { draft.prompt = prompt }
            var home: String?
            switch visibility[idea.id] {
            case .public?: draft.visibility = .public
            case .unlisted?: draft.visibility = .unlisted
            case .space?:
                guard let space, FieldPrivacy.isPersonalSpaceURI(space), spaceOffered(idea) else { return nil }
                home = space
                draft.space = space
                // `createTracker` says this of anything in a space; said here
                // too, so fields that lost their space are never public.
                draft.visibility = .unlisted
            case nil: break
            }
            // Every tracker starts with an emoji and a colour. Nobody picks
            // them here, so an idea without its own takes the ones its words
            // ask for (web D-74).
            let mark = ideaMark(idea)
            draft.icon = mark.emoji
            draft.color = mark.color
            let fields = Drafts.buildFields(draft, now: now, system: system, cal: cal)
            return SeedItem(id: idea.id, substrate: idea.preset.substrate, fields: fields, space: home,
                            past: jsTruthy(fields["connection"]) ? AppSuggestions.past(of: idea, now: now, cal: cal) : nil)
        }
    }

    // MARK: The check-ins

    /// `checkinList(config)`: the account's check-ins, one without an id
    /// aside.
    private static func checkinList(_ config: CheckinsValue?) -> [CheckinDef] {
        (config?.checkins ?? []).filter { $0.id != nil }
    }

    /// `findExisting(list, id, name)`: the same id, else the same name.
    private static func findExisting(_ list: [CheckinDef], _ def: CheckinTime) -> CheckinDef? {
        let name = norm(def.name)
        return list.first { JSText.utf8Equal($0.id ?? "", def.id.rawValue) }
            ?? list.first { norm(Analytics.truthyString($0.raw["name"])) == name }
    }

    /// `existingCheckin(config, planId)`: the check-in the account already
    /// has for this one, matched as `checkinWrites` matches it.
    public static func existingCheckin(_ config: CheckinsValue?, _ planId: IdeaSlot) -> CheckinDef? {
        findExisting(checkinList(config), checkinTime(planId))
    }

    /// `startTimes(config, deviceFor)`: the boxes when first run opens. A
    /// first run has Evenings on at 20:30 and Mornings off at 07:00. A replay
    /// ticks each check-in the account has, at this device's first time for
    /// it, so morning ideas go to the Morning it has; with neither, it starts
    /// as a first run does. A check-in whose schedule isn't `times` lends no
    /// time.
    public static func startTimes(_ config: CheckinsValue?, deviceFor: CheckinDeviceLookup = .map([:])) -> StartTimes {
        func slot(_ def: CheckinTime) -> StartTimes.Slot {
            let have = existingCheckin(config, def.id)
            // A record's id may be "", which the JS reads as the default's.
            let id = have?.id.flatMap { $0.isEmpty ? nil : $0 } ?? def.id.rawValue
            let times = have.map { $0.schedule?.kind == .times } == false ? nil : deviceFor[id]?.times
            let time = times?.first ?? ""
            return .init(on: have != nil, time: time.isEmpty ? def.time : time)
        }
        var evening = slot(checkinTime(.evening))
        let morning = slot(checkinTime(.morning))
        if !morning.on { evening.on = true }
        return StartTimes(evening: evening, morning: morning)
    }

    /// `deviceTimesWrite(write, existing, current)`: this device's times to
    /// keep for a check-in just written, or nil to leave them. A new one gets
    /// its time. An existing one keeps what it has unless the time was
    /// changed, and then only its first is replaced (one asked twice a day
    /// keeps its second). One whose schedule isn't `times` never gets times it
    /// can't use. `current` is this device's times for it.
    public static func deviceTimesWrite(_ write: CheckinWrite?, existing: CheckinDef?, current: [String]?) -> [String]? {
        guard let write, !write.time.isEmpty else { return nil }
        if write.op == .create { return [write.time] }
        guard let existing, existing.schedule?.kind == .times, current?.first != write.time else { return nil }
        return [write.time] + (current ?? []).dropFirst()
    }

    /// `checkinWrites(plan, uris, config)`: a check-in per planned one with a
    /// tracker to ask. One the account already has (the same id, or the same
    /// name) is extended with the trackers it doesn't ask yet, so a replay
    /// never makes a second Evening. An update may add none: it still says
    /// which check-in stands for the plan's.
    ///
    /// `uris` maps an idea's id to its tracker's URI: the new one, or the one
    /// a replay already had.
    public static func checkinWrites(_ plan: CheckinPlan?, uris: [String: String], config: CheckinsValue?) -> [CheckinWrite] {
        let existing = checkinList(config)
        return (plan?.checkins ?? []).compactMap { c in
            let trackers = CheckinModel.unique(c.ideas.compactMap { uris[$0.id] }.filter { $0.utf8.starts(with: "at://".utf8) })
            guard !trackers.isEmpty else { return nil }
            guard let have = findExisting(existing, checkinTime(c.id)) else {
                return CheckinWrite(op: .create, planId: c.id, id: c.id.rawValue, name: c.name, time: c.time, trackers: trackers)
            }
            let asked = have.trackers ?? []
            let held = Set(asked)
            let add = trackers.filter { !held.contains($0) }
            return CheckinWrite(op: .update, planId: c.id, id: have.id ?? "", name: have.name ?? "", time: c.time,
                                trackers: asked + add, added: add.count)
        }
    }

    /// `plannedCounts(plan, uris, config)`: how many each check-in will ask,
    /// before anything exists: an idea without a tracker yet stands in for
    /// its own.
    public static func plannedCounts(_ plan: CheckinPlan?, uris: [String: String], config: CheckinsValue?) -> [IdeaSlot: Int] {
        var stand = uris
        for idea in (plan?.checkins ?? []).flatMap(\.ideas) where (uris[idea.id] ?? "").isEmpty {
            stand[idea.id] = "at://planned/\(URIComponent.encode(idea.id))"
        }
        return Dictionary(checkinWrites(plan, uris: stand, config: config).map { ($0.planId, $0.trackers.count) }) { $1 }
    }

    /// `firstCheckin(plan, now, { counts })`: what "First check-in" opens:
    /// with both check-ins the morning one before noon and the evening one
    /// after, else the one there is; nil with none. `counts` is
    /// `plannedCounts`', for a replay adding to a check-in the account has.
    public static func firstCheckin(_ plan: CheckinPlan?, now: Date, cal: JSCalendar, counts: [IdeaSlot: Int] = [:]) -> FirstCheckin? {
        guard let checkins = plan?.checkins, let first = checkins.first else { return nil }
        let wanted: IdeaSlot = cal.parts(of: now).hour < 12 ? .morning : .evening
        let pick = checkins.first { $0.id == wanted } ?? first
        let n = max(pick.ideas.count, counts[pick.id] ?? 0)
        let time = HomeModel.timeWords(n * CheckinModel.secondsPerCard)
        let sub = "\(n == 1 ? "One question" : "\(n) questions"), \(time.prefix(1).lowercased())\(time.dropFirst())"
        return FirstCheckin(id: pick.id, count: n, sub: sub)
    }

    // MARK: The areas

    /// `areaWrites(areas, uris, { folders, partSpace })`: what to write for
    /// each of `Areas.firstRunAreas`' areas (D-27). Its members are its
    /// ideas' trackers in the template's order; one missing, one in a group's
    /// space, and one in the personal space unless `partSpace`
    /// (`privatePartSpace()`) is that space, are left out, and an area left
    /// with fewer than two isn't made. `into` is the area `folders` already
    /// has under the name, whatever its case and spacing, which a replay
    /// extends rather than making a second Training.
    public static func areaWrites(_ areas: [FirstRunArea]?, uris: [String: String], folders: [FolderRef] = [],
                                  partSpace: String? = nil) -> [AreaWrite] {
        let have = Areas.areaFolders(folders).map { (name: norm(Analytics.truthyString($0.value["name"])), folder: $0) }
        return (areas ?? []).compactMap { area in
            let name = norm(area.name)
            guard !name.isEmpty else { return nil }
            let members = CheckinModel.unique(area.ideaIds.compactMap { uris[$0] })
                .filter { SpaceURI.isAtURI($0) && Areas.canJoinArea(uri: $0, partSpace: partSpace) }
            guard members.count >= 2 else { return nil }
            return AreaWrite(templateId: area.templateId, name: area.name, members: members,
                             into: have.first { $0.name == name }?.folder)
        }
    }
}
