// The people and the challenge beside Home's day
// (docs/ios/port/05-utils-trackers.md §2.10.9; `src/utils/homeModel.js`;
// vectors §5.8): who you follow that logged something today, and the
// challenge you are in that ends soonest, in ranks and never in scores.
//
// A friend's measured amount prints in your units, whatever theirs (D-25),
// and a friend's workout only the distance its public columns carry.

import Foundation

/// Someone you follow, and what they logged today.
public struct FriendToday: Sendable, Hashable, Identifiable {
    public var did: String
    /// Their name, else "@handle", else "Someone".
    public var name: String
    public var handle: String
    public var avatar: String
    /// "Run 8.4 km, Water, Meditate".
    public var what: String
    /// "20:12", their last; "" when the record has no time.
    public var time: String
    public var count: Int
    /// The last one's time, in epoch ms; 0 for none.
    public var latest: Double

    public var id: String { did }

    public init(did: String, name: String, handle: String = "", avatar: String = "", what: String = "", time: String = "", count: Int = 0,
                latest: Double = 0) {
        self.did = did
        self.name = name
        self.handle = handle
        self.avatar = avatar
        self.what = what
        self.time = time
        self.count = count
        self.latest = latest
    }
}

/// The challenge Home shows, and your part in it.
public struct ChallengePick: Sendable, Hashable {
    public var participation: ParticipantRef
    public var challenge: ChallengeRef

    public init(participation: ParticipantRef, challenge: ChallengeRef) {
        self.participation = participation
        self.challenge = challenge
    }
}

public extension HomeModel {
    /// `friendsToday(items, now, myDid)`: the people who logged something
    /// today, the latest first. Each tracker is named once, in the order it
    /// happened, with its figure for an amount or a time. `time` is the latest
    /// one's, an automatic figure's when it was counted (`Dates.countedAt`);
    /// "" when none can be told, and they come last.
    static func friendsToday(_ items: [FeedItem], now: Date, myDid: String? = nil, cal: JSCalendar, locale: Locale,
                             viewer: UnitsViewer) -> [FriendToday] {
        let today = cal.dayKey(now)
        var people: [String: Int] = [:]
        var lists: [[FeedItem]] = []
        for item in items {
            guard let did = item.actorDid, !did.isEmpty, did != myDid, day(of: item, cal) == today else { continue }
            if let i = people[did] {
                lists[i].append(item)
            } else {
                people[did] = lists.count
                lists.append([item])
            }
        }
        return lists.map { list in
            let first = list[0]
            let timed = list.map { (item: $0, at: at($0, cal) ?? 0) }.stableSorted { $0.at < $1.at }
            let sorted = timed.map(\.item), latest = timed[timed.count - 1].at
            var tracks: [String: Int] = [:]
            var logged: [[FeedItem]] = []
            for item in sorted {
                let key = filled(item.trackerUri) ?? item.name
                if let i = tracks[key] {
                    logged[i].append(item)
                } else {
                    tracks[key] = logged.count
                    logged.append([item])
                }
            }
            return FriendToday(
                did: first.actorDid ?? "",
                name: filled(first.actorName) ?? filled(first.actorHandle).map { "@\($0)" } ?? "Someone",
                handle: first.actorHandle ?? "", avatar: first.actorAvatar,
                what: logged.map { said($0, locale, viewer) }.joined(separator: ", "),
                time: latest == 0 ? "" : CheckinModel(cal: cal).hhmm(Date(timeIntervalSince1970: latest / 1000)) ?? "",
                count: sorted.count, latest: latest)
        }
        .stableSorted { $0.latest > $1.latest }
    }

    /// `FRIENDS_FAILED`.
    static let friendsFailed = "Friends’ check-ins didn’t load just now."

    /// `friendsQuiet(input)`: what is said where there are no rows: "" when
    /// there are rows to show, nil while loading. People already read stay
    /// shown, so they come before the network's state. An empty answer means
    /// "no one checked in" only once the AppView is known to answer (`live`).
    ///
    /// - Parameters:
    ///   - following: how many people you follow.
    ///   - people: how many of them logged something today.
    static func friendsQuiet(configured: Bool, following: Int, loading: Bool, people: Int, online: Bool = true, live: Bool = false,
                             failed: Bool = false) -> String? {
        let coming = "Friends’ check-ins are coming online."
        if !configured { return coming }
        if following == 0 { return "Follow people to see their check-ins here." }
        if people > 0 { return "" }
        if !online { return "Friends’ check-ins load when you’re online." }
        if loading { return nil }
        return failed ? friendsFailed : live ? "No one you follow has checked in today." : coming
    }

    /// `friendsCountText(n)`: "3 people checked in today".
    static func friendsCountText(_ n: Int) -> String { "\(pageCount(n, "person", "people")) checked in today" }

    // MARK: The challenge

    /// `ordinal(n)`: "2nd".
    static func ordinal(_ n: Int) -> String { Groups.ordinal(Double(n)) }

    /// `pickChallenge(participations, challengeOf, lifecycleOf)`: of the
    /// active challenges you joined, the one ending soonest, then the one
    /// joined first. `lifecycleOf` is `Groups.phaseOf`'s, by local days, so a
    /// challenge runs all of its last day.
    static func pickChallenge(_ participations: [ParticipantRef], cal: JSCalendar, challengeOf: (_ uri: String) -> ChallengeRef?,
                              lifecycleOf: (ChallengeValue) -> Groups.Phase) -> ChallengePick? {
        var best: (pick: ChallengePick, end: Double, joined: String)?
        for p in participations {
            guard let uri = Analytics.truthyString(p.value["challenge"]), let c = challengeOf(uri), lifecycleOf(c.challenge) == .active else {
                continue
            }
            let end = JSDate.parseMs(Analytics.truthyString(c.value["endDate"]), cal: cal) ?? .infinity
            let joined = Analytics.truthyString(p.value["createdAt"]) ?? p.rkey
            if let best, !(end < best.end || end == best.end && jsLocaleCompare(joined, best.joined) < 0) { continue }
            best = (ChallengePick(participation: p, challenge: c), end, joined)
        }
        return best?.pick
    }

    /// `daysFmt(n)`: a figure counted in days: "1 day", "5 days".
    static func daysFmt(_ n: Double?) -> String {
        let days = jsRound(n.flatMap { $0.isNaN ? nil : $0 } ?? 0)
        return "\(jsNumberString(days)) \(days == 1 ? "day" : "days")"
    }

    /// `rankLine(ranked, v, fmt, unit)`: the gap to the place above, or your
    /// lead: "4.4 km to 2nd.", "Level with 1st."; "" when you aren't on the
    /// board, or alone. The words are the challenge page's
    /// (`Groups.gapWords`), so the two never disagree.
    static func rankLine(_ ranked: [RankedRow], _ v: ChallengeValue?, fmt: @escaping (Double?) -> String, unit: String = "",
                         locale: Locale, viewer: UnitsViewer) -> String {
        let words = Groups.gapWords(ranked, v, fmt: fmt, unit: unit, locale: locale, viewer: viewer)
        return words.isEmpty ? "" : "\(words)."
    }
}

private extension HomeModel {
    static func filled(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }

    /// `itemAt(it)`: when an item was logged, or counted where it is stamped
    /// with its day alone; nil when that can't be told.
    static func at(_ item: FeedItem, _ cal: JSCalendar) -> Double? {
        if Dates.isDayOnly(item, cal: cal) { return Dates.countedAt(item, cal: cal) }
        return JSDate.parseMs(filled(item.createdAt) ?? filled(item.startedAt), cal: cal)
    }

    /// `itemDay(it)`: the local day it was written, else the day it is for.
    static func day(of item: FeedItem, _ cal: JSCalendar) -> String? {
        if let ms = at(item, cal) {
            return cal.dayKey(Date(timeIntervalSince1970: ms / 1000))
        }
        return item.date
    }

    /// One tracker's items as "Run 8.4 km".
    static func said(_ items: [FeedItem], _ locale: Locale, _ viewer: UnitsViewer) -> String {
        let first = items[0], last = items[items.count - 1], name = first.name.isEmpty ? "a tracker" : first.name
        switch first.substrate {
        case "time":
            return "\(name) \(DurationText.formatDurationPadded(items.reduce(0) { $0 + ($1.value.flatMap { $0.isNaN ? nil : $0 } ?? 0) }))"
        case "dataset" where Workout.isWorkout(first.holderRecord):
            let far = distance(items.map { FieldPrivacy.broadcastFields($0.holderRecord, $0.fields?.map(\.json)) }).flatMap {
                Figures.measuredFigureStored(FigureHelpers.itemTracker(last.figureFields), $0, FigureOpts(field: .column("distance")),
                                             viewer: viewer)
            }
            return filled(far).map { "\(name) \($0)" } ?? name
        case "number" where filled(first.inputMethod) ?? "value" == "value" && first.value != nil:
            // A measured amount in your units, whatever theirs.
            let holder = FigureHelpers.itemTracker(last.figureFields)
            if let measured = last.value.flatMap({ Figures.measuredFigureStored(holder, $0, viewer: viewer) }),
               !measured.isEmpty { return "\(name) \(measured)" }
            let real = fromStored(last.value.flatMap { $0.isNaN ? nil : $0 } ?? 0, scale: last.scale)
            let unit = Connections.unitFor(value: holder.value, real)
            return "\(name) \(figure(real, scale: Double(last.scale), locale))\(unit.isEmpty ? "" : " \(unit)")"
        default: return name
        }
    }
}
