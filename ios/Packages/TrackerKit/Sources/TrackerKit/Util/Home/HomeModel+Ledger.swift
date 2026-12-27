// Home's week as a table (docs/ios/port/05-utils-trackers.md §2.10.8;
// `src/utils/homeModel.js#weekLedger`; vectors §5.8): Monday to Sunday, a row
// for each tracker, grouped by the check-in that asks for it, with its week
// in one figure and a sentence on who can see what. `Kept.ledgerRows` works
// out the cells and the week's figure; this decides how each reads here.
//
// Trackers in a space are left out: a space has a sentence of its own.

import Foundation

public enum HomeCellKind: String, Sendable, Hashable, CaseIterable {
    /// The day's figure on the tint.
    case value
    /// Today's figure, while a check-in will still ask.
    case partial
    case done, nothing, note
    /// Today, still to come.
    case pending
    /// Blank: a day ahead, or today with nothing asking.
    case future
}

/// One day of a row.
public struct LedgerCellModel: Sendable, Hashable {
    public var kind: HomeCellKind
    /// What prints: "8.0"; nil for a mark.
    public var text: String?
    /// The words a mark is read as; nil where the table's own do.
    public var sr: String?

    public init(kind: HomeCellKind, text: String? = nil, sr: String? = nil) {
        self.kind = kind
        self.text = text
        self.sr = sr
    }
}

/// A column's head.
public struct LedgerDayModel: Sendable, Hashable {
    /// "Mon 12", "Today".
    public var short: String
    /// "Monday 12", "Today".
    public var long: String
    public var today: Bool

    public init(short: String, long: String, today: Bool = false) {
        self.short = short
        self.long = long
        self.today = today
    }
}

public struct LedgerRowModel: Sendable, Hashable, Identifiable {
    /// The tracker's URI, whose page the name opens.
    public var id: String
    public var name: String
    public var color: TrackerLabel
    public var offProfile: Bool
    public var cells: [LedgerCellModel]
    /// The "This week" column: "14.1 of 20 km".
    public var summary: String

    public init(id: String, name: String, color: TrackerLabel, offProfile: Bool, cells: [LedgerCellModel], summary: String) {
        self.id = id
        self.name = name
        self.color = color
        self.offProfile = offProfile
        self.cells = cells
        self.summary = summary
    }
}

public struct LedgerGroup: Sendable, Hashable, Identifiable {
    /// The check-in's id, or "none".
    public var id: String
    /// nil for the only group.
    public var title: String?
    public var rows: [LedgerRowModel]

    public init(id: String, title: String?, rows: [LedgerRowModel]) {
        self.id = id
        self.title = title
        self.rows = rows
    }
}

/// The mark before the footnote.
public enum LedgerFootnoteKind: String, Sendable, Hashable {
    case `public`
    case offProfile = "off-profile"
}

public struct WeekLedger: Sendable, Hashable {
    /// Read, not drawn.
    public var caption: String
    public var days: [LedgerDayModel]
    public var groups: [LedgerGroup]
    public var footnote: String
    public var footnoteKind: LedgerFootnoteKind
    /// What a day still to come is read as: "Still to come tonight".
    public var pendingWords: String

    /// No tracker to draw.
    public var isEmpty: Bool { groups.isEmpty }

    public init(caption: String, days: [LedgerDayModel], groups: [LedgerGroup], footnote: String, footnoteKind: LedgerFootnoteKind,
                pendingWords: String) {
        self.caption = caption
        self.days = days
        self.groups = groups
        self.footnote = footnote
        self.footnoteKind = footnoteKind
        self.pendingWords = pendingWords
    }
}

public extension HomeModel {
    /// `weekLedger(input)`.
    ///
    /// - Parameters:
    ///   - order: check-in ids, the soonest first; a tracker sits in the first
    ///     group that asks for it.
    ///   - pending: the trackers still to come today (`HomeCheckins.pending`).
    ///   - ofArea: `trackers` are only those of the area a Focus shows.
    static func weekLedger(trackers: [TrackerRef] = [], ofArea: Bool = false, entriesByTracker: [String: [EntryRef]] = [:], config: CheckinsValue? = nil,
                           order: [String] = [], pending: Set<String> = [], pendingWord: String = "tonight", now: Date, cal: JSCalendar,
                           partsState: PartsState? = nil, locale: Locale, viewer: UnitsViewer) -> WeekLedger {
        let dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal)), window = dates.weekWindow(anchor: now, now: now)
        let days = window.cols.map { c in
            c.today ? LedgerDayModel(short: "Today", long: "Today", today: true)
                : LedgerDayModel(short: c.long, long: "\(dates.weekdayName(c.key)) \(c.long.split(separator: " ").last ?? "")")
        }
        let shown = trackers.filter { isLive($0) && $0.substrate != .project }
        let usable = shown.filter { !TrackerPage.inSpace($0) }
        let byUri = CheckinModel.byUri(usable)
        let list = list(config), ids = Set(list.compactMap(\.id)), asked = Set(order)
        let pendingWords = "Still to come \(pendingWord)"
        let ctx = ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker, partsState: partsState ?? PartsState())

        func rows(_ ts: [TrackerRef]) -> [LedgerRowModel] {
            let weeks = Kept.ledgerRows(ts, entriesByTracker: entriesByTracker, window: window, now: now, cal: cal, locale: locale,
                                        viewer: viewer, ctx: ctx)
            return zip(ts, weeks).map { t, week in
                LedgerRowModel(id: t.uri, name: week.name, color: TrackerLabels.colorIdOf(t), offProfile: isOffProfile(t),
                               cells: week.cells.map { cell($0, pending.contains(t.uri), pendingWords) },
                               summary: weekFigure(t, entriesByTracker[t.uri] ?? [], week.week, window: window, now: now, cal: cal,
                                                   viewer: viewer))
            }
        }

        var used: Set<String> = []
        var groups: [LedgerGroup] = []
        for id in order.filter(ids.contains) + list.compactMap(\.id).filter({ !asked.contains($0) }) {
            guard let c = list.first(where: { $0.id == id }) else { continue }
            let ts = (c.trackers ?? []).compactMap { uri in byUri[uri].flatMap { used.insert(uri).inserted ? $0 : nil } }
            if !ts.isEmpty { groups.append(LedgerGroup(id: id, title: checkinTitle(c), rows: rows(ts))) }
        }
        let rest = usable.filter { !used.contains($0.uri) }
        if !rest.isEmpty { groups.append(LedgerGroup(id: "none", title: groups.isEmpty ? nil : "Not in a check-in", rows: rows(rest))) }

        let all = groups.flatMap(\.rows)
        let dashed = all.contains { $0.cells.contains { $0.kind == .pending || $0.kind == .partial } }
        let isPart = usable.count < shown.count, whose = ofArea ? "This area’s trackers" : isPart ? "Your trackers" : "Every tracker"
        return WeekLedger(
            caption: "\(whose)\(isPart ? " outside spaces" : ""), Monday to Sunday"
                + (groups.count > 1 || !list.isEmpty ? ", grouped by check-in" : ""),
            days: days, groups: groups,
            footnote: [visibilitySentence(all), dashed ? "Dashed days are still to come \(pendingWord)." : ""].filter { !$0.isEmpty }
                .joined(separator: " "),
            footnoteKind: all.contains(where: \.offProfile) ? .offProfile : .public, pendingWords: pendingWords)
    }

    /// `ledgerCell(c, pending, pendingWords)`: today with nothing yet is
    /// dashed when a check-in still asks for it, else blank like the days
    /// ahead: an outline would read as missed.
    private static func cell(_ c: LedgerCell, _ pending: Bool, _ pendingWords: String) -> LedgerCellModel {
        func said(_ fallback: String) -> String { c.text.isEmpty ? fallback : c.text }
        return switch c.mark {
        case .figure: LedgerCellModel(kind: c.today && pending ? .partial : .value, text: c.figure)
        case .done: LedgerCellModel(kind: .done, sr: said("Done"))
        case .notDone: LedgerCellModel(kind: .nothing, sr: said("Not done"))
        case .note: LedgerCellModel(kind: .note, sr: said("A note"))
        case .pending: pending ? LedgerCellModel(kind: .pending, sr: pendingWords) : LedgerCellModel(kind: .future, sr: "Nothing yet")
        case .future: LedgerCellModel(kind: .future, sr: "Not yet")
        case .nothing: LedgerCellModel(kind: .nothing)
        }
    }

    /// `weekFigure(tracker, entries, summary, win, now)`: `Kept.weekSummary`'s
    /// figure, with a weekly streak counted against its times a week ("2 of
    /// 3"; a workout's rows, as its page counts them) and a daily target less
    /// its unit ("4 days at 8": the column is narrow).
    static func weekFigure(_ t: TrackerRef, _ entries: [EntryRef], _ summary: String, window: WeekWindow, now: Date, cal: JSCalendar,
                           viewer: UnitsViewer) -> String {
        let g = t.hasActiveGoal ? t.goal?.raw : nil, cadence = g?["cadence"]?.objectValue
        let per = jsNumber(cadence?["timesPerPeriod"])
        if Units.isString(g?["type"], "streak"), Units.isString(cadence?["frequency"], "weekly"), per > 0 {
            let today = cal.dayKey(now), keys = Set(window.cols.map(\.key).filter { !Analytics.precedes(today, $0) })
            let kept = entries.filter { e in e.pageDay.map(keys.contains) ?? false && (t.substrate != .number || e.pageNumber > 0) }
            let count = Workout.isWorkout(t) ? kept.count : Set(kept.compactMap(\.pageDay)).count
            return "\(count) of \(jsNumberString(per))"
        }
        // Nothing reads as the phone's "A new week" does: "0 days at 8".
        let none = "No days at "
        var out = zeroOf(summary.hasPrefix(none) ? "0 days at \(summary.dropFirst(none.count))" : summary, viewer.locale)
        let unit = " \(Figures.figureUnit(FigureHolder(t), viewer: viewer))"
        let digits = out.prefix { $0.isASCII && $0.isNumber }, tail = out[digits.endIndex...]
        if unit.count > 1, !digits.isEmpty, tail.hasPrefix(" day at ") || tail.hasPrefix(" days at "), out.hasSuffix(unit) {
            out.removeLast(unit.count)
        }
        return out
    }

    // MARK: Who can see them

    /// `spaceSentence(names)`: "Resting pulse is in a private space."
    static func spaceSentence(_ names: [String]) -> String {
        let names = names.filter { !$0.isEmpty }
        switch names.count {
        case 0: return ""
        case 1: return "\(names[0]) is in a private space."
        default: return "\(names.count <= 3 ? listWords(names) : "\(names.count) of these") are in private spaces."
        }
    }

    /// `visibilitySentence(rows)`: "Mood is off your profile. The rest is
    /// public."
    static func visibilitySentence(_ rows: [LedgerRowModel]) -> String {
        visibilitySentence(rows.map { ($0.name, $0.offProfile) })
    }

    static func visibilitySentence(_ rows: [(name: String, offProfile: Bool)]) -> String {
        let off = rows.filter(\.offProfile).map(\.name)
        if rows.isEmpty { return "" }
        if off.isEmpty { return "All of these are public." }
        if off.count == rows.count { return off.count == 1 ? "\(off[0]) is off your profile." : "All of these are off your profile." }
        return "\(off.count <= 3 ? listWords(off) : "\(off.count) of these") \(off.count == 1 ? "is" : "are") off your profile. The rest is public."
    }
}
