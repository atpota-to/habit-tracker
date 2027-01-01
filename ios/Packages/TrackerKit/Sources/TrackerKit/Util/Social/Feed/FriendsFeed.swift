// The Friends feed as cards (docs/ios/port/06-utils-social.md §2.3, §3.4;
// `src/utils/friendsFeed.js`): feed items become one card per person per
// check-in session. An entry a check-in asked for is on that check-in's card,
// yours from the store and a friend's from their own records
// (`FriendsOccurrences`). The rest are grouped by time, one card per sitting
// (D-59): entries on one day, each within 15 minutes of the one before it.
//
// A card prints only what was logged: a chip per tracker ("Run 8.4 km"), each
// note on its tracker, never a score, and never a recorded miss on a yes/no. A
// tracker logged more than once in a sitting has a line for each log, with its
// time; a yes or no said twice shows once, at its first time (D-59).
// Its likes and replies hang off one entry, its lead: the earliest, unless the
// caller showed another as the lead before.

import Foundation

/// The check-in occurrence an entry answered.
public struct FeedOccurrence: Sendable, Hashable {
    /// The occurrence's rkey.
    public var key: String
    /// "Evening check-in".
    public var name: String
    /// When it finished, else started.
    public var at: String?
    public var date: String
    /// The check-in's id.
    public var checkin: String

    public init(key: String, name: String, at: String? = nil, date: String, checkin: String) {
        self.key = key
        self.name = name
        self.at = at
        self.date = date
        self.checkin = checkin
    }
}

/// One card: a person's items from one check-in, or from one stretch of
/// logging. Times are epoch milliseconds.
public struct FeedCardModel: Sendable, Hashable, Identifiable {
    public var id: String
    public var actorDid: String?
    public var actorHandle: String?
    public var actorName: String?
    public var actorAvatar: String
    /// true when any item says the person supports the app; false when the
    /// AppView's rows say not, which is also what they say when that read
    /// failed; nil when no item came with it.
    public var actorSupporter: Bool?
    public var occ: FeedOccurrence?
    /// Oldest first.
    public var items: [FeedItem]
    /// The entry the likes and replies hang off.
    public var lead: FeedItem
    public var newest: Double
    public var oldest: Double
    /// The moment the card prints, and the order cards come in.
    public var at: Double

    public init(id: String, actorDid: String? = nil, actorHandle: String? = nil, actorName: String? = nil,
                actorAvatar: String = "", actorSupporter: Bool? = nil, occ: FeedOccurrence? = nil, items: [FeedItem],
                lead: FeedItem, newest: Double, oldest: Double, at: Double) {
        self.id = id
        self.actorDid = actorDid
        self.actorHandle = actorHandle
        self.actorName = actorName
        self.actorAvatar = actorAvatar
        self.actorSupporter = actorSupporter
        self.occ = occ
        self.items = items
        self.lead = lead
        self.newest = newest
        self.oldest = oldest
        self.at = at
    }
}

/// The like a card shows, over every entry on it.
public struct CardLikes: Sendable, Hashable {
    /// You like any of them.
    public var liked: Bool
    public var count: Int
    /// The entries you like, which Unlike clears.
    public var likedUris: [String]

    public init(liked: Bool, count: Int, likedUris: [String]) {
        self.liked = liked
        self.count = count
        self.likedUris = likedUris
    }
}

/// The figures beside a card's like and reply buttons; nil where the app
/// doesn't know one, so the button shows none.
public struct CardFigures: Sendable, Hashable {
    public var liked: Bool
    public var likedUris: [String]
    public var likes: Int?
    public var replies: Int?

    public init(liked: Bool, likedUris: [String], likes: Int?, replies: Int?) {
        self.liked = liked
        self.likedUris = likedUris
        self.likes = likes
        self.replies = replies
    }
}

/// What an open thread read about the lead.
public struct ThreadReading: Sendable, Hashable {
    public var loaded: Bool
    public var likeCount: Int
    public var replies: Int
    /// The thread's own word on your like of the lead.
    public var liked: Bool

    public init(loaded: Bool, likeCount: Int, replies: Int, liked: Bool = false) {
        self.loaded = loaded
        self.likeCount = likeCount
        self.replies = replies
        self.liked = liked
    }
}

/// An entry's counts, read on their own.
public struct ItemCounts: Sendable, Hashable {
    public var likeCount: Int
    public var likedByMe: Bool
    public var commentCount: Int

    public init(likeCount: Int = 0, likedByMe: Bool = false, commentCount: Int = 0) {
        self.likeCount = likeCount
        self.likedByMe = likedByMe
        self.commentCount = commentCount
    }
}

/// What a menu calls one entry of a card.
public struct EntryName: Sendable, Hashable {
    /// "Run", longer where two read the same.
    public var short: String
    /// "Run 8.4 km".
    public var long: String

    public init(short: String, long: String) {
        self.short = short
        self.long = long
    }
}

/// One tracker's chip.
public struct CardChip: Sendable, Hashable, Identifiable {
    public var id: String
    public var text: String
    /// A label id, or "grey".
    public var color: String

    public init(id: String, text: String, color: String) {
        self.id = id
        self.text = text
        self.color = color
    }
}

/// One note, on its tracker.
public struct CardNote: Sendable, Hashable, Identifiable {
    public var id: String
    public var tracker: String
    /// A label id, or "grey".
    public var color: String
    public var text: String

    public init(id: String, tracker: String, color: String, text: String) {
        self.id = id
        self.tracker = tracker
        self.color = color
        self.text = text
    }
}

/// The one route a card draws.
public struct CardRoute: Sendable, Hashable {
    public var polyline: String
    /// A label id, or "grey".
    public var color: String
    /// "Route of the run on Saturday, 10.2 km".
    public var label: String

    public init(polyline: String, color: String, label: String) {
        self.polyline = polyline
        self.color = color
        self.label = label
    }
}

/// Everything a card prints.
public struct CardWords: Sendable, Hashable {
    /// "Evening check-in · 20:12", "Run · 20:12" (one tracker), or "20:12".
    public var meta: String
    /// One per tracker, in the order things were logged.
    public var chips: [CardChip]
    public var notes: [CardNote]
    /// false when the card holds only recorded misses.
    public var shown: Bool
    /// nil when no item on the card carries a public route.
    public var route: CardRoute?

    public init(meta: String, chips: [CardChip], notes: [CardNote], shown: Bool, route: CardRoute? = nil) {
        self.meta = meta
        self.chips = chips
        self.notes = notes
        self.shown = shown
        self.route = route
    }
}

/// Whether you may like and reply to a card.
public struct CardGate: Sendable, Hashable {
    public var allowed: Bool
    /// Why not; "" when there is nothing to say.
    public var reason: String
    /// The answer turns on whether the owner follows you, which the AppView
    /// has to say.
    public var needsEdge: Bool

    public init(allowed: Bool, reason: String, needsEdge: Bool) {
        self.allowed = allowed
        self.reason = reason
        self.needsEdge = needsEdge
    }
}

public enum FriendsFeed {
    /// A sitting ends once a person has logged nothing for this long (minutes).
    public static let sessionGapMin = 15.0
    /// A rating of 1 to 5 with no words of its own.
    public static let ratingWords = ["Awful", "Low", "Okay", "Good", "Great"]
    /// By `getDay()`: 0 is Sunday.
    public static let weekday = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    public static let month = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    public static let spaceReason = "Likes and replies aren’t available in a private space yet."
    public static let limitedReason = "Responses are limited here."

    private static let minute = 60_000.0
    private static let day = 86_400_000.0

    // MARK: Times

    /// When an item was logged, in epoch milliseconds: its `createdAt` (a
    /// session's is its stop), else its end or start, else noon on its day;
    /// nil when nothing parses. One stamped with its day alone is when it was
    /// counted (`Dates.countedAt`), or the end of its day where the index only
    /// heard of it after that.
    public static func itemTime(_ item: FeedItem?, cal: JSCalendar) -> Double? {
        guard let item else { return nil }
        if Dates.isDayOnly(item, cal: cal), JSDate.parseMs(item.indexedAt, cal: cal) != nil {
            return Dates.countedAt(item, cal: cal) ?? Dates.dayEnd(item.date, cal: cal)
        }
        return JSDate.parseMs(item.createdAt, cal: cal) ?? JSDate.parseMs(item.endedAt, cal: cal)
            ?? JSDate.parseMs(item.startedAt, cal: cal)
            ?? text(item.date).flatMap { JSDate.parseMs("\($0)T12:00:00", cal: cal) }
    }

    /// "20:12" today, "Yesterday 20:12", "Sat 20:12" within the week, else
    /// "12 Oct 20:12", with the year when it isn't this one.
    public static func whenWords(_ ms: Double?, now: Date, cal: JSCalendar) -> String {
        guard let ms, ms.isFinite, ms.magnitude <= JSEpoch.maxMs else { return "" }
        let time = FeedWords.time(cal.parts(of: JSEpoch.date(ms: Int(ms))))
        return dayBefore(ms, now: now, cal: cal).map { "\($0) \(time)" } ?? time
    }

    /// The day of `ms` as `whenWords` says it: nil today, "Yesterday", "Sat",
    /// "12 Oct".
    private static func dayBefore(_ ms: Double, now: Date, cal: JSCalendar) -> String? {
        let date = JSEpoch.date(ms: Int(ms))
        let parts = cal.parts(of: date)
        let today = JSEpoch.ms(cal.startOfDay(now)), start = JSEpoch.ms(cal.startOfDay(date))
        if today == start { return nil }
        // Whole days back, rounded: a clock change makes a day of 23 or 25 hours.
        let back = jsRound(Double(today - start) / day)
        if back == 1 { return "Yesterday" }
        if back > 1, back < 7 { return weekday[parts.weekday0] }
        let year = parts.year == cal.parts(of: now).year ? "" : " \(parts.year)"
        return "\(parts.day) \(month[parts.month0])\(year)"
    }

    /// "Evening" is "Evening check-in"; a name that already says so is kept.
    public static func checkinWords(_ name: String?) -> String {
        let name = JSText.trim(name ?? "")
        if name.isEmpty { return "Check-in" }
        let bytes = name.utf8.map { (UInt8(ascii: "A") ... UInt8(ascii: "Z")).contains($0) ? $0 + 32 : $0 }
        let says = ["checkin", "check-in"].contains { word in
            bytes.count >= word.utf8.count
                && (0 ... bytes.count - word.utf8.count).contains { bytes[$0...].starts(with: word.utf8) }
        }
        return says ? name : "\(name) check-in"
    }

    // MARK: Readings

    /// A stored amount with its unit, at its tracker's precision: "8.4 km",
    /// "12.0 km", "8 glasses". At most two decimals.
    public static func amountText(_ stored: Double?, scale: Double? = 0, unit: String = "", locale: Locale) -> String {
        let scale = Int(max(0, min(6, jsRound(Analytics.numberOr0(scale)))))
        let real = fromStored(Analytics.numberOr0(stored), scale: scale)
        let figure = JSLocaleNumber.fixed(real, digits: min(scale, 2), locale: locale)
        return unit.isEmpty ? figure : "\(figure) \(unit)"
    }

    /// The words after a tracker's name on its chip ("8.4 km", "8 of 8",
    /// "Good"). "" when the name alone says it: a yes/no done, or an entry
    /// whose words are its note. nil when the item isn't shown at all: a
    /// recorded miss on a yes/no. A measured amount reads in the viewer's
    /// units, and one of what a source counts in the singular ("1 post").
    public static func itemReading(_ item: FeedItem?, locale: Locale, viewer: UnitsViewer) -> String? {
        guard let item else { return nil }
        if item.type == .milestone { return item.title.isEmpty ? "A step" : item.title }
        switch item.substrate {
        case "time": return DurationText.formatDurationPadded(Analytics.numberOr0(item.value))
        case "list": return item.choice
        case "dataset": return ""
        case "game": return FeedWords.resultWord(item.result) ?? ""
        case "project": return item.title
        default: break
        }
        let value = item.value ?? .nan
        if item.inputMethod == InputMethod.toggle.rawValue { return value >= 1 ? "" : nil }
        guard value.isFinite else { return "" }
        if item.inputMethod == InputMethod.rating.rawValue {
            if let labels = item.ratingLabels {
                let at = value - Double(item.ratingMin ?? 1)
                if at >= 0, at < Double(labels.count), at == at.rounded(), !labels[Int(at)].isEmpty {
                    return labels[Int(at)]
                }
            } else if value >= 1, value <= 5, item.scale == 0 {
                return value == value.rounded() ? ratingWords[Int(value) - 1] : ""
            }
            return amountText(value, scale: Double(item.scale), locale: locale)
        }
        if item.inputMethod == InputMethod.counter.rawValue, let target = item.target, target.isFinite, target > 0 {
            let done = amountText(value, scale: Double(item.scale), locale: locale)
            return "\(done) of \(JSFormat.formatNum(target, locale: locale))"
        }
        let holder = FigureHelpers.itemTracker(item.figureFields)
        return Figures.measuredFigureStored(holder, value, viewer: viewer)
            ?? amountText(value, scale: Double(item.scale),
                          unit: Connections.unitFor(value: holder.value, fromStored(value, scale: item.scale)),
                          locale: locale)
    }

    /// The note an item puts on its card: a list entry's title and text, a
    /// form's row and its note, a workout's row in its sport's words.
    public static func itemNote(_ item: FeedItem?, locale: Locale, viewer: UnitsViewer) -> String {
        guard let item else { return "" }
        let note = JSText.trim(item.note)
        switch item.substrate {
        case "list":
            return FeedWords.dotted([JSText.trim(item.title), note])
        case "dataset":
            let holder = item.holderRecord
            if Workout.isWorkout(holder) {
                let fields = FieldPrivacy.broadcastFields(holder, item.fields?.map(\.json))
                return FeedWords.dotted([Workout.rowFigure(holder, fields: fields, locale: locale, viewer: viewer) ?? "", note])
            }
            let row = rowWords(item.fieldSchema ?? [], item.fields ?? [], holder: holder, locale: locale, viewer: viewer)
            return FeedWords.dotted([row, note])
        default:
            return note
        }
    }

    /// A form's row in words: its words first, then the plain figures joined
    /// with ×, then the figures with a unit: "Squat · 5 × 5 · 80 kg". Only the
    /// columns a broadcast surface may print: this is the one place every row
    /// on a card is read. `holder` is the row's tracker, so a measured column
    /// reads in the viewer's units.
    public static func rowWords(_ schema: [FieldDef], _ fields: [FieldValue], holder: TrackerRef? = nil,
                                locale: Locale, viewer: UnitsViewer) -> String {
        if schema.isEmpty { return "" }
        var byKey: [CodeUnits: FieldValue] = [:]
        for field in fields where !field.key.isEmpty { byKey[CodeUnits(field.key)] = field }
        // A row's figures hold no day, so any zone reads them alike.
        let cal = JSCalendar(timeZone: .gmt)
        let dataset = DatasetSchema(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal), viewer: viewer)
        var words: [String] = [], plain: [String] = [], rest: [String] = []
        for column in schema where FieldPrivacy.fieldOnBroadcast(holder, .column(column)) {
            let text = dataset.fieldDisplay(column, column.key.flatMap { byKey[CodeUnits($0)] }, tracker: holder)
            if text.isEmpty { continue }
            switch column.raw["type"]?.stringValue {
            case "text", "choice": words.append(text)
            case "number" where !jsTruthy(column.raw["unit"]): plain.append(text)
            default: rest.append(text)
            }
        }
        return FeedWords.dotted(words + [plain.joined(separator: " × ")] + rest)
    }

    // MARK: Your own check-ins

    /// A lookup from a feed item to the check-in occurrence that asked for it.
    /// `records` are the occurrences, `config` the check-ins that name them.
    ///
    /// An entry an occurrence lists by URI belongs to it (D-19). Any other
    /// entry of a tracker it answered belongs when it was logged between the
    /// occurrence's start and finish, five minutes either side. A number's one
    /// entry a day is rewritten in place, so a later re-log is not the
    /// morning's answer; one with no `createdAt` at all falls back to the
    /// occurrence that answered its tracker that day.
    public static func occurrenceIndex(records: [OccurrenceRecord], config: CheckinsValue?, model: CheckinModel)
        -> @Sendable (FeedItem?) -> FeedOccurrence? {
        struct Span: Sendable {
            var from: Double, to: Double
            /// Its place among them all: the first that covers an entry has it.
            var order: Int
            var occ: FeedOccurrence
            /// The latest `to` of those up to here, once in order of `from`.
            var latest = -Double.infinity
        }
        struct TrackerDay: Hashable, Sendable {
            var tracker: String, day: String
        }
        var names: [String: String] = [:]
        for checkin in config?.checkins ?? [] {
            if let id = text(checkin.id) { names[id] = checkin.name ?? "" }
        }
        var byEntry: [String: FeedOccurrence] = [:]
        var byTrackerDay: [TrackerDay: FeedOccurrence] = [:]
        var spans: [String: [Span]] = [:]
        let occurrences = records.compactMap { model.readOccurrence($0) }.stableSorted { a, b in
            a.date == b.date ? a.n < b.n : Analytics.precedes(a.date, b.date)
        }
        for o in occurrences {
            let occ = FeedOccurrence(key: o.rkey, name: checkinWords(text(names[o.checkin]) ?? o.checkin),
                                     at: text(o.finishedAt) ?? text(o.startedAt), date: o.date, checkin: o.checkin)
            for uri in o.entries { byEntry[uri] = occ }
            let from = JSDate.parseMs(o.startedAt, cal: model.cal)
            let to = JSDate.parseMs(o.finishedAt, cal: model.cal)
            for tracker in o.answered {
                byTrackerDay[TrackerDay(tracker: tracker, day: o.date)] = occ
                guard let from else { continue }
                spans[tracker, default: []].append(
                    Span(from: from - 5 * minute, to: (to ?? from + 30 * minute) + 5 * minute,
                         order: spans[tracker]?.count ?? 0, occ: occ))
            }
        }
        spans = spans.mapValues { list in
            var latest = -Double.infinity
            return list.sorted { ($0.from, $0.order) < ($1.from, $1.order) }.map { span in
                var span = span
                latest = max(latest, span.to)
                span.latest = latest
                return span
            }
        }
        return { [byEntry, byTrackerDay, spans] item in
            guard let item else { return nil }
            if let uri = text(item.uri), let occ = byEntry[uri] { return occ }
            guard let tracker = text(item.trackerUri) else { return nil }
            let number = text(item.substrate).map { $0 == Substrate.number.rawValue } ?? true
            let stamped = JSDate.parseMs(item.createdAt, cal: model.cal)
            if number, stamped == nil {
                return item.date.flatMap { byTrackerDay[TrackerDay(tracker: tracker, day: $0)] }
            }
            guard let at = number ? stamped : itemTime(item, cal: model.cal) else { return nil }
            // Back from the last to start by then, while one before it may reach that far.
            let list = spans[tracker] ?? []
            var low = 0, high = list.count
            while low < high {
                let mid = (low + high) / 2
                if list[mid].from <= at { low = mid + 1 } else { high = mid }
            }
            var hit: Span?
            for span in list[..<low].reversed() {
                if span.latest < at { break }
                if at <= span.to, !number || span.occ.date == item.date, span.order < hit?.order ?? .max { hit = span }
            }
            return hit?.occ
        }
    }

    // MARK: Cards

    private struct Row {
        var item: FeedItem, at: Double, occ: FeedOccurrence?
    }

    /// What makes a tick the same one said again: whose, which tracker, which
    /// day and the same note.
    private struct Tick: Hashable {
        var actor: CodeUnits, tracker: CodeUnits, day: CodeUnits, note: CodeUnits

        /// nil for anything but a yes, a recorded miss included.
        init?(_ item: FeedItem) {
            guard text(item.substrate).map({ $0 == Substrate.number.rawValue }) ?? true,
                  item.inputMethod == InputMethod.toggle.rawValue, item.value ?? .nan >= 1,
                  let tracker = text(item.trackerUri), let day = text(item.date) else { return nil }
            self.actor = CodeUnits(item.actorDid ?? "")
            self.tracker = CodeUnits(tracker)
            self.day = CodeUnits(day)
            note = CodeUnits(JSText.trim(item.note))
        }
    }

    /// The rows with each yes or no shown once. The one a check-in asked for
    /// stands, so its card keeps its answer; then one already shown as a lead,
    /// so a card stays put for the visit; then the earliest.
    private static func foldRepeats(_ rows: [Row], leads: Set<String>?) -> [Row] {
        func shown(_ row: Row) -> Bool { text(row.item.uri).map { leads?.contains($0) ?? false } ?? false }
        func over(_ a: Row, _ b: Row) -> Bool {
            if (a.occ != nil) != (b.occ != nil) { return a.occ != nil }
            return shown(a) != shown(b) ? shown(a) : a.at < b.at
        }
        let ticks = rows.map { Tick($0.item) }
        var kept: [Tick: Int] = [:]
        for (i, tick) in ticks.enumerated() {
            guard let tick else { continue }
            if let held = kept[tick], !over(rows[i], rows[held]) { continue }
            kept[tick] = i
        }
        return rows.indices.filter { i in ticks[i].map { kept[$0] == i } ?? true }.map { rows[$0] }
    }

    /// Feed items as cards, newest first: one per person per check-in
    /// occurrence, for the items that have one, else per person per sitting:
    /// entries on one day, each within `gapMin` minutes of the one before it.
    /// It is measured from a card's earliest entry back, so something newer
    /// never splits a card already shown. `gapMin: .infinity` keeps a person's
    /// entries on one card whenever they were logged (a card's own entries,
    /// handed to its page). What was counted for them in a day
    /// (`Dates.isDayOnly`) is one card, apart from the rest: such an entry is
    /// written again at every new count, so beside what was logged by hand it
    /// would move that card, or split it, and take its thread along. A yes or
    /// no said twice shows once. The lead is an item the caller showed as a
    /// lead before (`leads`, entry URIs), else `firstLead`'s. An item with no
    /// time is left out.
    public static func clusterItems(_ items: [FeedItem], occurrenceOf: (FeedItem) -> FeedOccurrence? = { _ in nil },
                                    gapMin: Double = sessionGapMin, leads: Set<String>? = nil, cal: JSCalendar) -> [FeedCardModel] {
        struct ActorOccurrence: Hashable {
            var actor: String, key: String
        }
        let gap = gapMin * minute
        let rows = foldRepeats(items.compactMap { item in
            itemTime(item, cal: cal).map { Row(item: item, at: $0, occ: occurrenceOf(item)) }
        }, leads: leads).stableSorted { $0.at > $1.at }
        func dayKey(_ ms: Double) -> String { cal.dayKey(JSEpoch.date(ms: Int(ms))) }

        // Newest first while they fill, so an item goes at the end of its card.
        var cards: [FeedCardModel] = []
        var lastFree: [String: (card: Int, day: String)] = [:]
        var byOccurrence: [ActorOccurrence: Int] = [:]
        var byCountedDay: [ActorOccurrence: Int] = [:]
        for row in rows {
            let item = row.item, at = row.at, occ = row.occ
            let actor = item.actorDid ?? ""
            let counted = occ == nil && gap != .infinity && Dates.isDayOnly(item, cal: cal)
                ? ActorOccurrence(actor: actor, key: item.date ?? "") : nil
            var found: Int?
            if let occ {
                found = byOccurrence[ActorOccurrence(actor: actor, key: occ.key)]
            } else if let counted {
                found = byCountedDay[counted]
            } else if let free = lastFree[actor], gap == .infinity || (cards[free.card].oldest - at <= gap && free.day == dayKey(at)) {
                found = free.card
            }
            guard let i = found else {
                if let occ {
                    byOccurrence[ActorOccurrence(actor: actor, key: occ.key)] = cards.count
                } else if let counted {
                    byCountedDay[counted] = cards.count
                } else {
                    lastFree[actor] = (cards.count, dayKey(at))
                }
                cards.append(FeedCardModel(id: "", actorDid: text(item.actorDid), actorHandle: text(item.actorHandle),
                                           actorName: text(item.actorName), actorAvatar: item.actorAvatar,
                                           actorSupporter: item.actorSupporter, occ: occ, items: [item], lead: item,
                                           newest: at, oldest: at, at: at))
                continue
            }
            cards[i].items.append(item)
            cards[i].oldest = min(cards[i].oldest, at)
            if cards[i].actorName == nil { cards[i].actorName = text(item.actorName) }
            if cards[i].actorHandle == nil { cards[i].actorHandle = text(item.actorHandle) }
            if cards[i].actorAvatar.isEmpty { cards[i].actorAvatar = item.actorAvatar }
            if item.actorSupporter == true || cards[i].actorSupporter == nil {
                cards[i].actorSupporter = item.actorSupporter
            }
        }
        for i in cards.indices {
            cards[i].items.reverse()
            let shown = leads.flatMap { leads in
                cards[i].items.first { text($0.uri).map(leads.contains) ?? false }
            }
            let lead = shown ?? firstLead(cards[i].items, cal: cal)
            cards[i].lead = lead
            cards[i].id = "\(cards[i].actorDid ?? "")|\(cards[i].occ?.key ?? text(lead.id) ?? lead.uri ?? "undefined")"
            cards[i].at = cardTime(cards[i], cal: cal)
        }
        return cards.stableSorted { $0.at == $1.at ? $0.newest > $1.newest : $0.at > $1.at }
    }

    /// The item a card's likes and replies hang off where none was shown as it
    /// yet: the earliest, or, on a card of automatic figures, the same one
    /// whichever was counted again since (the first by address), so a reply
    /// never leaves the card. `items` is never empty.
    private static func firstLead(_ items: [FeedItem], cal: JSCalendar) -> FeedItem {
        func address(_ item: FeedItem) -> String.UTF16View { (text(item.uri) ?? item.id).utf16 }
        guard Dates.isDayOnly(items[0], cal: cal) else { return items[0] }
        return items.dropFirst().reduce(items[0]) { address($1).lexicographicallyPrecedes(address($0)) ? $1 : $0 }
    }

    /// The moment a card prints: its check-in's finish (else start), else its
    /// newest item's.
    private static func cardTime(_ card: FeedCardModel?, cal: JSCalendar) -> Double {
        JSDate.parseMs(card?.occ?.at, cal: cal) ?? card?.newest ?? 0
    }

    /// When a card was, in words: `whenWords`, or the day alone ("Today",
    /// "Sat") for automatic figures nobody can say the time of
    /// (`Dates.countedAt`).
    private static func cardWhen(_ card: FeedCardModel?, now: Date, cal: JSCalendar) -> String {
        guard (card?.occ?.at ?? "").isEmpty, let last = card?.items.last, Dates.isDayOnly(last, cal: cal),
              Dates.countedAt(last, cal: cal) == nil, let day = JSDate.parseMs("\(last.date ?? "")T12:00:00", cal: cal)
        else { return whenWords(cardTime(card, cal: cal), now: now, cal: cal) }
        return dayBefore(day, now: now, cal: cal) ?? "Today"
    }

    // MARK: Likes, replies and counts

    /// The like a card shows, over every entry on it: your own fresh tap folded
    /// in, so liking any of them reads as liked and Unlike clears each. An
    /// entry with no URI, a project step and the running clock count nothing.
    /// `known`: the store has read your likes; until it has, the AppView's word
    /// on them stands, less the entries you took your like off this session
    /// (`unliked`).
    public static func cardLikes(_ card: FeedCardModel?, likes: [LikeRef], known: Bool = true,
                                 unliked: Set<String>? = nil) -> CardLikes {
        cardLikes(card, mine: about(card, likes), known: known, unliked: unliked)
    }

    private static func cardLikes(_ card: FeedCardModel?, mine: Set<CodeUnits>, known: Bool,
                                  unliked: Set<String>?) -> CardLikes {
        var out = CardLikes(liked: false, count: 0, likedUris: [])
        for item in card?.items ?? [] where answerableItem(item) {
            let like = likeCount(item, mine, known, unliked)
            out.count += like.count
            if like.liked, let uri = item.uri { out.likedUris.append(uri) }
        }
        out.liked = !out.likedUris.isEmpty
        return out
    }

    /// Which of a card's own entries you like, by URI: all your likes are
    /// walked once a card, not once an entry.
    private static func about(_ card: FeedCardModel?, _ likes: [LikeRef]) -> Set<CodeUnits> {
        let uris = Set((card?.items ?? []).compactMap { $0.uri.map(CodeUnits.init) })
        return uris.isEmpty ? [] : uris.intersection(likes.lazy.compactMap { $0.like.subject.map(CodeUnits.init) })
    }

    private static func likeCount(_ item: FeedItem, _ mine: Set<CodeUnits>, _ known: Bool,
                                  _ unliked: Set<String>?) -> LikeCount {
        Engagement.likeCountWithLocal(likeCount: item.likeCount, likedByMe: item.likedByMe, uri: item.uri,
                                      liked: { mine.contains(CodeUnits($0)) }, known: known, unliked: unliked)
    }

    /// Can an item take likes and replies at all: an entry with a URI, not the
    /// running clock or a project's step?
    public static func answerableItem(_ it: FeedItem?) -> Bool {
        guard let it else { return false }
        return text(it.uri) != nil && !it.live && it.type != .milestone
    }

    /// Has the AppView given this item its counts? A feed row has them; one
    /// read from the store or a PDS doesn't.
    public static func hasCounts(_ it: FeedItem?) -> Bool { it?.likeCount != nil }

    /// Items with the counts read for them since (by entry URI) filled in, for
    /// the ones that came without any.
    public static func withCounts(_ items: [FeedItem], counts: [String: ItemCounts]?) -> [FeedItem] {
        guard let counts, !counts.isEmpty else { return items }
        return items.map { item in
            guard !hasCounts(item), let uri = text(item.uri), let read = counts[uri] else { return item }
            var item = item
            item.likeCount = read.likeCount
            item.likedByMe = read.likedByMe
            item.commentCount = read.commentCount
            return item
        }
    }

    /// The figures a card prints beside its like and reply buttons.
    ///
    /// - `known`: the AppView has answered this session. Until it has, an empty
    ///   answer reads as one that isn't indexing yet, so both are nil.
    /// - `likesKnown` and `unliked`: `cardLikes`' `known` and `unliked`.
    /// - `thread`: the open thread's reading, trusted once loaded: the lead's
    ///   likes and the replies are then its own.
    /// - `needThread`: the lead came without counts, so they wait for a thread.
    /// - `countsReady`: false while the other entries' counts are being read.
    /// - `threadCount`: the replies a thread showed before it closed.
    public static func cardFigures(_ card: FeedCardModel?, likes: [LikeRef], known: Bool = true,
                                   likesKnown: Bool = true, unliked: Set<String>? = nil, thread: ThreadReading? = nil,
                                   needThread: Bool = false, countsReady: Bool = true,
                                   threadCount: Int = 0) -> CardFigures {
        let mine = about(card, likes)
        let all = cardLikes(card, mine: mine, known: likesKnown, unliked: unliked)
        var out = CardFigures(liked: all.liked, likedUris: all.likedUris, likes: nil, replies: nil)
        if !known { return out }
        let lead = card?.lead
        if let thread, thread.loaded {
            var leadLikes = 0
            if let lead, answerableItem(lead) {
                leadLikes = likeCount(lead, mine, likesKnown, unliked).count
                if thread.liked {
                    out.liked = true
                    if let uri = lead.uri, !out.likedUris.contains(uri) { out.likedUris.append(uri) }
                }
            }
            if countsReady { out.likes = max(0, all.count - leadLikes + thread.likeCount) }
            out.replies = max(0, thread.replies)
            return out
        }
        if needThread { return out }
        if countsReady { out.likes = all.count }
        out.replies = max(lead?.commentCount ?? 0, threadCount)
        return out
    }

    // MARK: Names

    /// "Run", "Run and Water", "Run, Water and Stretch".
    public static func listWords(_ names: [String]) -> String {
        let names = names.filter { !$0.isEmpty }
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }

    /// Names for a card's entries that tell them apart in a menu, one per item.
    /// Where two would read the same, the short name takes the long one, then
    /// the note's first words ("Strength: Squat"), then a count
    /// ("Garden log (2)").
    public static func entryNames(_ items: [FeedItem], locale: Locale, viewer: UnitsViewer) -> [EntryName] {
        // Names compare as JS strings do, by their code units.
        func tally(_ names: [String]) -> [[UInt8]: Int] {
            names.reduce(into: [:]) { $0[Array($1.utf8), default: 0] += 1 }
        }
        let read = items.map { item -> (name: String, long: String, note: String) in
            let name = item.name.isEmpty ? "A tracker" : item.name
            let reading = itemReading(item, locale: locale, viewer: viewer) ?? ""
            let note = itemNote(item, locale: locale, viewer: viewer)
            let first = note.range(of: " · ", options: .literal).map { String(note[..<$0.lowerBound]) } ?? note
            return (name, reading.isEmpty ? name : "\(name) \(reading)", JSText.trim(first))
        }
        let names = tally(read.map(\.name)), longs = tally(read.map(\.long))
        var out = read.map { row -> EntryName in
            if longs[Array(row.long.utf8), default: 0] > 1, !row.note.isEmpty {
                let long = "\(row.long): \(row.note)"
                return EntryName(short: long, long: long)
            }
            return EntryName(short: names[Array(row.name.utf8), default: 0] > 1 ? row.long : row.name, long: row.long)
        }
        let still = tally(out.map(\.long))
        var seen: [[UInt8]: Int] = [:]
        for i in out.indices {
            let key = Array(out[i].long.utf8)
            guard still[key, default: 0] > 1 else { continue }
            let nth = seen[key, default: 0] + 1
            seen[key] = nth
            out[i] = EntryName(short: "\(out[i].short) (\(nth))", long: "\(out[i].long) (\(nth))")
        }
        return out
    }

    /// The one privacy sentence on your own card, from the names of its entries
    /// that are off your profile, out of `total`; nil when none is.
    public static func offProfileWords(_ off: [String], total: Int) -> String? {
        let names = off.filter { !$0.isEmpty }
        if names.isEmpty { return nil }
        if names.count >= total { return "This check-in is off your profile. Replies are public." }
        let verb = names.count == 1 ? "is" : "are"
        return "\(listWords(names)) \(verb) off your profile. The rest, and replies, are public."
    }

    // MARK: What a card prints

    /// A route's day in its name ("today", "on Thursday" without its "on").
    public static func routeDayWords(_ day: String?, now: Date, dates: Dates) -> String {
        dates.routeDayWords(day, now: now)
    }

    /// The route a card draws: the lead's, else the newest item's that carries
    /// one; nil with none. Never one in a space. Its label reads the distance
    /// only off a public column.
    public static func cardRoute(_ card: FeedCardModel?, now: Date, dates: Dates, viewer: UnitsViewer) -> CardRoute? {
        guard let card else { return nil }
        // The lead comes up again among the others: a second look finds nothing new.
        for item in [card.lead] + card.items.reversed() {
            guard let route = text(item.route), !SpaceURI.isSpace(item.uri), !SpaceURI.isSpace(item.trackerUri) else {
                continue
            }
            let holder = item.holderRecord
            let fields = FieldPrivacy.broadcastFields(holder, item.fields?.map(\.json))
            let distance = Workout.rowReading(holder, fields: fields, viewer: viewer)?.distanceText
            let label = Workout.routeLabel(Workout.sportEntry(of: holder),
                                           day: routeDayWords(item.date, now: now, dates: dates), distance: distance)
            return CardRoute(polyline: route, color: color(of: item), label: label)
        }
        return nil
    }

    /// What a card prints: a chip per tracker, in the order things were logged,
    /// and what was written, each on its tracker. A tracker logged more than
    /// once has a line for every log, written on or not: when it was, its
    /// reading, its note ("14:01 · 25m · Light Bringer"), and its chip then says
    /// their total (time) or only its name. The times are left out where they
    /// would all read the same (a workout's rows, answered together).
    /// Automatic figures have no time, so theirs says its day: "Songs · Today".
    public static func cardWords(_ card: FeedCardModel?, now: Date, cal: JSCalendar, locale: Locale,
                                 viewer: UnitsViewer) -> CardWords {
        struct Chip {
            var id: String, name: String, color: String, isTime: Bool
            var seconds = 0.0
            var logs = 0
            /// The times its logs print; empty where a day is all one says.
            var times: Set<String> = []
        }
        struct Log {
            var item: FeedItem, chip: Int, reading: String, time: String
        }
        var chips: [Chip] = []
        var place: [String: Int] = [:]
        var logs: [Log] = []
        for item in card?.items ?? [] {
            guard let reading = itemReading(item, locale: locale, viewer: viewer) else { continue }
            let own = text(item.trackerUri) ?? text(item.uri)
            let key = item.type == .milestone ? "\(own ?? "")|\(item.id)" : own ?? item.id
            let at = place[key] ?? chips.count
            if at == chips.count {
                place[key] = at
                chips.append(Chip(id: text(item.id) ?? text(item.uri) ?? key, name: item.name.isEmpty ? "A tracker" : item.name,
                                  color: color(of: item), isTime: item.substrate == Substrate.time.rawValue))
            }
            let time = Dates.isDayOnly(item, cal: cal) ? "" : itemTime(item, cal: cal).map {
                FeedWords.time(cal.parts(of: JSEpoch.date(ms: Int($0))))
            } ?? ""
            chips[at].seconds += Analytics.numberOr0(item.value)
            chips[at].logs += 1
            if !time.isEmpty { chips[at].times.insert(time) }
            logs.append(Log(item: item, chip: at, reading: reading, time: time))
        }
        let out = chips.enumerated().map { at, chip in
            let reading = chip.isTime ? DurationText.formatDurationPadded(chip.seconds)
                : chip.logs > 1 ? "" : logs.first { $0.chip == at }?.reading ?? ""
            return CardChip(id: chip.id, text: reading.isEmpty ? chip.name : "\(chip.name) \(reading)", color: chip.color)
        }
        let notes = logs.compactMap { log -> CardNote? in
            let item = log.item, chip = chips[log.chip]
            let note = itemNote(item, locale: locale, viewer: viewer)
            let words = chip.logs > 1 ? FeedWords.dotted([chip.times.count > 1 ? log.time : "", log.reading, note]) : note
            if words.isEmpty { return nil }
            return CardNote(id: "\(text(item.id) ?? text(item.uri) ?? "undefined")-note", tracker: item.name.isEmpty ? "A tracker" : item.name,
                            color: color(of: item), text: words)
        }
        let when = cardWhen(card, now: now, cal: cal)
        let meta = if let occ = card?.occ {
            "\(occ.name) · \(when)"
        } else if chips.count == 1 {
            "\(chips[0].name) · \(when)"
        } else {
            when
        }
        let dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
        return CardWords(meta: meta, chips: out, notes: notes, shown: !out.isEmpty || !notes.isEmpty,
                         route: cardRoute(card, now: now, dates: dates, viewer: viewer))
    }

    private static func color(of item: FeedItem) -> String {
        TrackerLabels.labelOf(item.color)?.rawValue ?? "grey"
    }

    // MARK: Who may answer

    /// May the viewer like and reply to a card? Its lead's tracker sets the
    /// mode. Nothing to answer on an item in a space, the running clock or a
    /// project's step. `edge`: the owner follows the viewer, nil for unknown,
    /// which refuses the modes that need it. `own`: whether the store has read
    /// your follows; until it has, a gate that needs yours says why it waits.
    /// With no viewer nothing is allowed and nothing is said.
    public static func cardGate(_ card: FeedCardModel?, viewerDid: String?, follows: (String?) -> Bool = { _ in false },
                                edge: Bool? = nil, own: OwnRecordsState = .known) -> CardGate {
        let closed = CardGate(allowed: false, reason: "", needsEdge: false)
        guard let card, let viewerDid = text(viewerDid), answerableItem(card.lead) else { return closed }
        if SpaceURI.isSpace(card.lead.uri) { return CardGate(allowed: false, reason: spaceReason, needsEdge: false) }
        let owner = card.actorDid
        let mode = text(card.lead.engagement)
        let mine = owner.map { JSText.utf8Equal($0, viewerDid) } ?? false
        let needsEdge = !mine && Engagement.needsOwnerEdge(mode)
        let following = follows(owner)
        if Engagement.canEngage(ownerDid: owner, viewerDid: viewerDid, mode: mode,
                                rel: Relationship(viewerFollowsOwner: following, ownerFollowsViewer: edge)) {
            return CardGate(allowed: true, reason: "", needsEdge: needsEdge)
        }
        let waits = !mine && own != .known && Engagement.needsViewerEdge(mode) && !following
            && !(Engagement.normalized(mode) == .mutuals && edge == false)
        if waits { return CardGate(allowed: false, reason: Engagement.followsUnknown[own] ?? "", needsEdge: needsEdge) }
        return CardGate(allowed: false, reason: text(Engagement.blockedReason(mode)) ?? limitedReason,
                        needsEdge: needsEdge)
    }

    // MARK: Your own items in the feed

    /// The AppView's items with your own merged in, so what you just logged
    /// shows at once, offline too. An item both have keeps your store's words
    /// and takes the AppView's counts.
    public static func mergeOwnItems(_ appItems: [FeedItem], _ ownItems: [FeedItem]) -> [FeedItem] {
        var own: [String: FeedItem] = [:]
        for item in ownItems { if let uri = text(item.uri) { own[uri] = item } }
        var seen: Set<String> = []
        var out = appItems.map { app -> FeedItem in
            guard let uri = text(app.uri), var item = own[uri] else { return app }
            seen.insert(uri)
            item.likeCount = app.likeCount
            item.likedByMe = app.likedByMe
            item.commentCount = app.commentCount
            item.indexedAt = app.indexedAt
            item.engagement = app.engagement ?? item.engagement
            item.actorName = text(item.actorName) ?? app.actorName
            item.actorHandle = text(item.actorHandle) ?? app.actorHandle
            if item.actorAvatar.isEmpty { item.actorAvatar = app.actorAvatar }
            // Only the AppView's row knows who supports the app.
            item.actorSupporter = app.actorSupporter ?? item.actorSupporter
            return item
        }
        for item in ownItems { if let uri = text(item.uri), !seen.contains(uri) { out.append(item) } }
        return out
    }

    /// A counter's daily target, real: a reach goal on the day's latest value,
    /// or on a sum per day. nil for any other goal.
    public static func dailyTarget(_ tracker: TrackerValue?) -> Double? {
        guard let goal = tracker?.raw["goal"]?.objectValue, goal["type"]?.stringValue == "reach",
              goal["direction"]?.stringValue != "decrease" else { return nil }
        let period = goal["period"]
        let onDay = period?.stringValue == "day"
        let daily = switch Analytics.truthyString(goal["aggregation"]) ?? "latest" {
        case "latest": onDay || !jsTruthy(period)
        case "sum": onDay
        default: false
        }
        let target = jsNumber(goal["targetValue"])
        guard daily, target.isFinite, target > 0 else { return nil }
        return fromStored(target, scale: tracker?.scale)
    }

    /// Your item with what the store knows and the AppView's row doesn't carry:
    /// its tracker's colour and gate, a counter's daily target, the rating's
    /// words, a form's columns, a workout's mode and sport, what an amount
    /// measures.
    public static func decorateOwnItem(_ item: FeedItem, tracker: TrackerValue?,
                                       defaultEngagement: String? = nil) -> FeedItem {
        var out = item
        let v = tracker ?? TrackerValue()
        if text(out.color) == nil, let color = text(v.raw["color"]?.stringValue) { out.color = color }
        if out.engagement == nil { out.engagement = text(v.raw["engagement"]?.stringValue) ?? text(defaultEngagement) }
        if let target = dailyTarget(tracker) { out.target = target }
        let rating = v.raw["rating"]?.objectValue
        if let labels = rating?["labels"]?.arrayValue, labels.contains(where: { jsTruthy($0) }) {
            out.ratingLabels = labels.map { jsTruthy($0) ? jsString($0) : "" }
            out.ratingMin = rating?["min"]?.intValue ?? 1
        }
        if out.fieldSchema == nil { out.fieldSchema = v.read("fields") }
        if v.raw["entryMode"]?.stringValue == FormEntryMode.workout.rawValue, text(out.entryMode) == nil {
            out.entryMode = FormEntryMode.workout.rawValue
            if text(out.sport) == nil, let sport = text(v.raw["sport"]?.stringValue) { out.sport = sport }
        }
        if !jsTruthy(v.raw["connection"]) {
            if text(out.dimension) == nil, let dimension = text(v.raw["dimension"]?.stringValue) {
                out.dimension = dimension
            }
            if text(out.unitOverride) == nil, let pin = text(v.raw["unitOverride"]?.stringValue) {
                out.unitOverride = pin
            }
        }
        return out
    }

    /// Someone else's item with the words its tracker's public record gives: a
    /// counter's daily target ("Water 8 of 8") and the rating's own words.
    public static func decorateAppItem(_ item: FeedItem) -> FeedItem {
        guard item.goal != nil || item.rating != nil, item.target == nil, item.ratingLabels == nil else { return item }
        var value: JSONObject = ["scale": .int(item.scale)]
        if let goal = item.goal { value["goal"] = goal.json }
        if let rating = item.rating { value["rating"] = rating.json }
        return decorateOwnItem(item, tracker: TrackerValue(raw: value))
    }

    /// `x || null` for a string.
    private static func text(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }
}
