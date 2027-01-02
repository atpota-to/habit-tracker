// "Groups and challenges" on Friends (docs/ios/port/06-utils-social.md §2.6,
// §3.5; vectors §5.11; `src/utils/friendsGroups.js`): the challenges you can
// see in order, the featured one, and each card's words. Rank words name
// ranks, never people (spec §2.5, §7).
//
// A card's phase and its days are `Groups`' own, by the reader's days, so a
// card, its page and Groups' list say the same.
//
// Two names are used twice on purpose: `ordinal` rounds and says nothing for a
// rank below 1 (`Groups.ordinal` truncates), and `challengeFigure` is a card's
// figure (`Groups.challengeFigure` formats the pace's).

import Foundation

/// Your place in a ranked field.
public struct Rank: Sendable, Hashable {
    public var at: Int
    public var of: Int

    public init(at: Int, of: Int) {
        self.at = at
        self.of = of
    }
}

/// One challenge as Friends lists it.
public struct ChallengeEntry: Sendable, Hashable, Identifiable {
    public var uri: String
    public var challenge: ChallengeRef
    public var joined: Bool
    public var participation: ParticipantRef?
    /// The group's space, or nil.
    public var space: String?
    public var lifecycle: ChallengeLifecycle
    /// "13 days left", "Ended", or ''.
    public var when: String
    /// "Group challenge", "Circle challenge" or "Challenge".
    public var kind: String
    /// Which shared space it is in; nil for none.
    public var spaceKind: GroupKind?
    public var name: String
    /// How many are in: a discovered one's.
    public var people: Int?
    /// The first name of someone you follow who is in.
    public var including: String?
    public var id: String { uri }

    public init(uri: String, challenge: ChallengeRef, joined: Bool, participation: ParticipantRef? = nil, space: String? = nil,
                lifecycle: ChallengeLifecycle, when: String, kind: String, spaceKind: GroupKind? = nil, name: String, people: Int? = nil,
                including: String? = nil) {
        self.uri = uri
        self.challenge = challenge
        self.joined = joined
        self.participation = participation
        self.space = space
        self.lifecycle = lifecycle
        self.when = when
        self.kind = kind
        self.spaceKind = spaceKind
        self.name = name
        self.people = people
        self.including = including
    }
}

/// A card's figure: "3rd" "of 6", "47.6" "km", "2" "days in a row".
public struct ChallengeFigure: Sendable, Hashable {
    public var big: String
    public var small: String
    /// For a row whose title already names the challenge ("in a row").
    public var compact: String?

    public init(big: String, small: String, compact: String? = nil) {
        self.big = big
        self.small = small
        self.compact = compact
    }
}

public enum FriendsGroups {
    /// How long an ended challenge stays in the list.
    public static let endedKeepDays = 7

    /// 1st, 2nd, 3rd, 4th, 11th, 22nd; rounded, and '' below 1.
    public static func ordinal(_ n: Double?) -> String {
        guard let n, n.isFinite, case let k = jsRound(n), k > 0 else { return "" }
        return Groups.ordinal(k)
    }

    /// The challenges to show: running ones ending soonest first, then upcoming
    /// ones starting soonest, then ones that ended in the last week. Each once,
    /// by URI. `kindOf`: which of the two a space is.
    public static func challengeEntries(challenges: [ChallengeRef], participations: [ParticipantRef], now: Date,
                                        cal: JSCalendar, kindOf: (String) -> GroupKind? = { _ in .circle }) -> [ChallengeEntry] {
        let joinedBy = Dictionary(participations.lazy.compactMap { p in Analytics.truthyString(p.value["challenge"]).map { ($0, p) } },
                                  uniquingKeysWith: { $1 })
        var seen: Set<String> = []
        var out: [(entry: ChallengeEntry, key: Double)] = []
        for c in challenges where !c.uri.isEmpty && seen.insert(c.uri).inserted {
            if let e = entry(c, participation: joinedBy[c.uri], now: now, cal: cal, kindOf: kindOf) { out.append((e, sortKey(e, cal))) }
        }
        return out.stableSorted { a, b in
            if a.entry.lifecycle != b.entry.lifecycle { return order(a.entry.lifecycle) < order(b.entry.lifecycle) }
            // Two with no date tie (∞ - ∞ is no order in JS either).
            if a.key != b.key { return a.key < b.key }
            return jsLocaleCompare(a.entry.name, b.entry.name) < 0
        }.map(\.entry)
    }

    /// One challenge as an entry; nil for one that ended over a week ago, or
    /// has ended with no day to say when.
    private static func entry(_ c: ChallengeRef, participation: ParticipantRef?, now: Date, cal: JSCalendar,
                              kindOf: (String) -> GroupKind?) -> ChallengeEntry? {
        let v = c.challenge
        let lifecycle = ChallengeLifecycle(Groups.phaseOf(v, now: now, cal: cal))
        if lifecycle == .ended {
            guard let iso = v.endDate, !iso.isEmpty,
                  let end = JSDate.parseMs(JSText.utf16Prefix(iso, 10) + "T23:59:59", cal: cal),
                  Double(JSEpoch.ms(now)) - end <= Double(endedKeepDays) * 86_400_000 else { return nil }
        }
        let space = c.space.flatMap { $0.isEmpty ? nil : $0 } ?? SpaceURI.spaceOf(c.uri)
        let spaceKind = space.map { kindOf($0) ?? .circle }
        return ChallengeEntry(uri: c.uri, challenge: c, joined: participation != nil, participation: participation, space: space,
                              lifecycle: lifecycle, when: Groups.whenWords(v, now: now, cal: cal),
                              kind: spaceKind?.challenge ?? "Challenge", spaceKind: spaceKind,
                              name: Analytics.truthyString(v.raw["name"]) ?? "Challenge")
    }

    private static func order(_ l: ChallengeLifecycle) -> Int {
        switch l {
        case .active: 0
        case .upcoming: 1
        case .ended: 2
        }
    }

    /// A date's milliseconds, or nil for none, one JS can't read, and 0 (which
    /// `Date.parse(x) || …` reads as none).
    private static func moment(_ iso: String?, _ cal: JSCalendar) -> Double? {
        JSDate.parseMs(iso ?? "", cal: cal).flatMap { $0 == 0 || $0.isNaN ? nil : $0 }
    }

    private static func sortKey(_ e: ChallengeEntry, _ cal: JSCalendar) -> Double {
        let v = e.challenge.challenge
        switch e.lifecycle {
        case .active: return moment(v.endDate, cal) ?? .infinity
        case .upcoming: return moment(v.startDate, cal) ?? .infinity
        case .ended: return -(moment(v.endDate, cal) ?? 0)
        }
    }

    /// The challenge the rail features: the next upcoming one you haven't
    /// joined, so Join means something.
    public static func featuredChallenge(_ entries: [ChallengeEntry]) -> ChallengeEntry? {
        entries.first { $0.lifecycle == .upcoming && !$0.joined }
    }

    /// The public challenge to feature when none of yours is upcoming: of the
    /// AppView's open ones (which already leave out yours, the ones you're in
    /// and the invite-only ones you aren't on), the first still to start, with
    /// how many are in.
    public static func featuredFromDiscovery(_ items: [OpenChallenge], now: Date, cal: JSCalendar) -> ChallengeEntry? {
        for item in items where !item.uri.isEmpty {
            let c = RepoRecord(uri: item.uri, rkey: SpaceURI.rkeyOf(item.uri) ?? "", collection: TrackerCollection.challenge.nsid,
                               space: SpaceURI.spaceOf(item.uri), value: item.value)
            if var e = entry(c, participation: nil, now: now, cal: cal, kindOf: { _ in .circle }), e.lifecycle == .upcoming {
                e.people = max(0, item.joined)
                return e
            }
        }
        return nil
    }

    /// The featured card's line: "214 people in, including Jonas", else the
    /// challenge's description, else ''.
    public static func featuredLine(_ entry: ChallengeEntry?, locale: Locale) -> String {
        guard let entry else { return "" }
        if let n = entry.people, n > 0 {
            let count = "\(JSFormat.formatNum(Double(n), locale: locale)) \(n == 1 ? "person" : "people") in"
            return entry.including.flatMap { $0.isEmpty ? nil : "\(count), including \($0)" } ?? count
        }
        let about = entry.challenge.value["description"]
        return jsTruthy(about) ? JSText.trim(jsString(about)) : ""
    }

    /// A first name for "including Jonas": the display name's first word, else
    /// the @handle, else ''.
    public static func firstName(displayName: String?, handle: String?) -> String {
        if let word = JSText.words(displayName ?? "").first { return word }
        return handle.flatMap { $0.isEmpty ? nil : "@\($0)" } ?? ""
    }

    /// "Public challenge · starts Sunday 1 November": the featured card's
    /// kicker. An absent visibility says neither.
    public static func featuredKicker(_ entry: ChallengeEntry?, locale: Locale, cal: JSCalendar) -> String {
        guard let entry else { return "" }
        let v = entry.challenge.challenge
        let kind = entry.space != nil ? entry.kind
            : Units.isString(v.raw["visibility"], "public") ? "Public challenge" : "Challenge"
        guard let iso = v.startDate, !iso.isEmpty, let start = JSDate.parse(JSText.utf16Prefix(iso, 10) + "T12:00:00", cal: cal) else {
            return kind
        }
        return "\(kind) · starts \(DateWords(locale: locale, cal: cal).string(start, .weekdayDayMonth))"
    }

    /// A card's figure: your rank in a group ("3rd" "of 6"), your own figure
    /// ("47.6" "km", "17" "of 18 days"), a streak's run of periods, or nil when
    /// there is nothing to read yet: not joined, no entries, or a tracker that
    /// stopped counting (its column went private, P8.3).
    ///
    /// A measured amount reads in the viewer's units through the challenge's
    /// template, which has no owner, so never a pin (D-25).
    public static func challengeFigure(_ entry: ChallengeEntry?, status: GoalStatus?, rank: Rank? = nil, locale: Locale,
                                       viewer: UnitsViewer) -> ChallengeFigure? {
        if let rank, rank.at > 0, rank.of > 0 { return ChallengeFigure(big: ordinal(Double(rank.at)), small: "of \(rank.of)") }
        guard let status, !status.indeterminate else { return nil }
        // The JS reads a status's null figure as 0.
        let current = status.current ?? 0, target = status.target ?? 0
        guard current.isFinite else { return nil }
        let v = entry?.challenge.value
        let asTime = Units.isString(v?["substrate"], "time") && status.unit.isEmpty && (status.type == "reach" || status.type == "limit")
        func fmt(_ n: Double) -> String { asTime ? DurationText.formatDurationPadded(n) : JSFormat.formatNum(n, locale: locale) }
        let goal = v?["goal"]?.objectValue

        if status.type == "streak", status.unit.isEmpty {
            let period = switch goal?["cadence"]?.objectValue?["frequency"]?.stringValue {
            case "weekly": "week"
            case "monthly": "month"
            case "yearly": "year"
            default: "day"
            }
            return ChallengeFigure(big: fmt(current), small: "\(current == 1 ? period : period + "s") in a row", compact: "in a row")
        }
        let hasTarget = target.isFinite && target > 0
        if let template = v?["template"]?.objectValue {
            let holder = FigureHolder(jsObject: template)
            // JS defaults an absent goal to the template's own.
            let opts = v?["goal"] == nil ? FigureHelpers.statusFigureOpts(holder, status: status)
                : FigureHelpers.statusFigureOpts(holder, status: status, goal: goal)
            if var opts {
                let unit = Figures.figureUnit(holder, opts, viewer: viewer)
                opts.trim = true
                let aim = hasTarget ? Figures.measuredFigure(holder, target, opts, viewer: viewer) ?? "" : ""
                opts.trim = nil  // a workout's distance trims on its own
                opts.bare = true
                return ChallengeFigure(big: Figures.measuredFigure(holder, current, opts, viewer: viewer) ?? "",
                                       small: hasTarget ? "of \(aim)" : unit)
            }
        }
        guard hasTarget else { return ChallengeFigure(big: fmt(current), small: status.unit) }
        return ChallengeFigure(big: fmt(current), small: "of \(fmt(target))" + (status.unit.isEmpty ? "" : " \(status.unit)"))
    }

    /// The figure as one string for a row's value ("3rd of 6", "47.6 km"), or ''.
    public static func figureText(_ fig: ChallengeFigure?) -> String {
        guard let fig else { return "" }
        return [fig.big, fig.small].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "5 members", "1 member", or '' when the count isn't known.
    public static func membersText(_ n: Double?) -> String {
        guard let n, n.isFinite, n > 0 else { return "" }
        return Groups.plural(n, "member")
    }

    /// Your rank in a ranked field, yours flagged `you`, or nil.
    public static func rankOf(_ rows: [RankedRow]) -> Rank? {
        rows.firstIndex(where: \.you).map { Rank(at: $0 + 1, of: rows.count) }
    }
}
