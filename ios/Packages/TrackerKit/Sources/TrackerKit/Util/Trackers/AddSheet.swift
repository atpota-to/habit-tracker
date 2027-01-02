// The sheet behind the tab bar's plus (web D-76;
// docs/ios/port/11-screens-home-checkin.md §2.20; `src/utils/addSheet.js`; held
// to it by `add-sheet.json`): your trackers as tiles, what a press on each
// does, the order they come in, the words a log is confirmed with, what its
// Undo takes back, and what can be started from it.
//
// A press does what the tracker's own button does in a row (`OneTap`), so the
// same tracker never does one thing on Home and another here: a count goes up
// by its step and a yes or no is done, at once; a clock starts or stops;
// anything that needs a figure or words opens its sheet; a game opens its
// page. One difference: a yes or no already done opens its sheet. In a row the
// button shows it is done and a press takes that back; here it would undo a
// log nobody was looking at.

import Foundation

/// What a press on a tile does.
public enum AddPress: String, Sendable, Hashable, CaseIterable {
    /// A count up by its step, and a yes or no done: both log at once.
    case step, done
    /// Its clock.
    case start, stop
    /// The log sheet, and a book's or a film's own.
    case sheet, library
    /// Its page.
    case open

    /// `logsAtOnce`.
    public var logsAtOnce: Bool { self == .step || self == .done }
}

/// A tile's corner: what a press does at once, or that it is done for today.
public enum AddMark: Sendable, Hashable {
    /// "+1", "+250".
    case text(String)
    /// A yes or no to tick.
    case ring
    case play, stop
    /// Logged today, and a press only opens it.
    case check
}

public struct AddTile: Sendable, Hashable, Identifiable {
    public var uri: String
    public var name: String
    public var press: AddPress
    /// A count's step, as stored.
    public var step: Int?
    public var mark: AddMark?
    /// The button's whole name; it always holds the tracker's.
    public var label: String
    /// Logged today and not the kind you press again: it comes last.
    public var settled: Bool

    public var id: String { uri }

    public init(uri: String, name: String, press: AddPress, step: Int? = nil, mark: AddMark? = nil, label: String, settled: Bool = false) {
        self.uri = uri
        self.name = name
        self.press = press
        self.step = step
        self.mark = mark
        self.label = label
        self.settled = settled
    }
}

/// What can be started from the sheet.
public enum AddStart: String, Sendable, Hashable, CaseIterable {
    case tracker, challenge, group, invite

    /// `own`: a group can be started here besides a circle.
    public func label(own: Bool) -> String {
        switch self {
        case .tracker: "New tracker"
        case .challenge: "New challenge"
        case .group: GroupKind.newLabel(canOwn: own)
        case .invite: "Invite friends"
        }
    }
}

/// What Undo writes, so the day reads as it did.
public enum AddUndo: Sendable, Hashable {
    /// Nothing had been logged.
    case clear
    /// A yes or no that said no.
    case set(Int)
    /// A count: its own step, and whatever was added since stays.
    case step(Int)
}

public enum AddSheet {
    /// `TILE_ROOM`: two rows of four.
    public static let room = 8

    public enum Words {
        /// The button in the tab bar.
        public static let open = "Log or start something"
        public static let title = "Log something"
        public static let start = "Start something"
        /// The last tile: every tracker, and another day, through the log sheet.
        public static let more = "More"
        public static let moreLabel = "More trackers, or another day"
        public static let undo = "Undo"
    }

    /// `addTiles(input)`: every tracker's tile. They come in your check-ins'
    /// order, then the order you made them, as Home lists them, and the ones
    /// that are settled for today go last. A count and a clock are never
    /// settled: you press them again, so they stay where your thumb knows them.
    ///
    /// - Parameters:
    ///   - order: the URIs as first drawn, which keeps the tiles where they are
    ///     while the sheet is up; a tracker that came since goes after them.
    ///   - device: a tracker's entry in this device's Health links, by its URI:
    ///     one Apple Health fills in takes nothing by hand here (C-8).
    public static func tiles(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], config: CheckinsValue?, running: RunningClock?,
                             order: [String] = [], now: Date, cal: JSCalendar, locale: Locale,
                             device: (_ uri: String) -> HealthDeviceEntry?) -> [AddTile] {
        let key = cal.dayKey(now)
        let tiles = HomeModel.inCheckinOrder(trackers, config).compactMap { t in
            tile(t, entriesByTracker[t.uri] ?? [], running, device(t.uri), key, now, cal, locale)
        }
        guard !order.isEmpty else { return tiles.filter { !$0.settled } + tiles.filter(\.settled) }
        let at = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        // Sorted with its own place behind it, as JavaScript's sort is stable.
        return tiles.enumerated()
            .map { (place: at[$1.uri] ?? order.count, was: $0, tile: $1) }
            .sorted { ($0.place, $0.was) < ($1.place, $1.was) }
            .map(\.tile)
    }

    /// One tracker's tile, or nil for one that takes nothing by hand here: a
    /// project (its steps are ticked on its page), one another app or Apple
    /// Health fills in, an archived one, one past the free limit.
    private static func tile(_ t: TrackerRef, _ entries: [EntryRef], _ running: RunningClock?, _ device: HealthDeviceEntry?, _ key: String,
                             _ now: Date, _ cal: JSCalendar, _ locale: Locale) -> AddTile? {
        guard t.substrate != .project,
              let tap = OneTap.action(for: t, entries: entries, running: running, device: device, now: now, cal: cal, locale: locale)
        else { return nil }
        let name = t.nameWord(or: "Untitled")
        func tile(_ press: AddPress, _ mark: AddMark? = nil, _ label: String? = nil, settled: Bool = false) -> AddTile {
            AddTile(uri: t.uri, name: name, press: press, step: tap.step, mark: mark, label: label ?? tap.ariaLabel, settled: settled)
        }
        /// One that a press only opens, and whether it is logged already.
        func opening(_ press: AddPress, _ label: String) -> AddTile {
            entries.contains { $0.value["date"]?.stringValue == key } ? tile(press, .check, "\(label), logged today", settled: true) : tile(press, nil, label)
        }
        return switch tap.kind {
        case .step: tile(.step, .text(tap.label))
        case .start: tile(.start, .play)
        case .stop: tile(.stop, .stop)
        case .toggle: tap.done ? tile(.sheet, .check, "\(name), done today", settled: true) : tile(.done, .ring, "Mark \(name) done")
        case .sheet: opening(.sheet, OneTap.sheetWord(for: t).ariaLabel)
        case .library: opening(.library, tap.ariaLabel)
        case .open: opening(.open, tap.ariaLabel)
        }
    }

    /// `shownTiles`: the tiles drawn: two rows, the last place More's where
    /// there is a More.
    public static func shown(_ tiles: [AddTile], more: Bool) -> [AddTile] { Array(tiles.prefix(more ? room - 1 : room)) }

    /// `loggedWords`: what a log at once says: "Stretch done", and for a count
    /// what it added and where the day stands, since the page behind may not
    /// show it: "Added 1 to Water, 6 glasses today". A unit is its owner's
    /// word, kept as they typed it, so beside a 1 it is left out rather than
    /// read "1 glasses". `total` is the day's figure as stored.
    public static func loggedWords(_ tile: AddTile, _ tracker: TrackerRef?, total: Int?, locale: Locale) -> String {
        guard tile.press != .done else { return "\(tile.name) done" }
        let scale = tracker?.tracker.effectiveScale ?? 0
        func words(_ stored: Int) -> String { JSFormat.formatNum(fromStored(stored, scale: scale), locale: locale) }
        let total = total ?? 0
        let unit = fromStored(total, scale: scale) == 1 ? nil : tracker.flatMap { Analytics.truthyString($0.value["unit"]) }
        return "Added \(words(step(of: tile))) to \(tile.name), \(words(total))\(unit.map { " \($0)" } ?? "") today"
    }

    /// `undoFor`: nil when there is nothing left to take back. `before` is the
    /// day's stored figure before the press (nil for none), `now` the one it
    /// has at the Undo.
    public static func undo(_ tile: AddTile, before: Int?, now: Int?) -> AddUndo? {
        guard let now else { return nil }
        if tile.press == .done { return before.map(AddUndo.set) ?? .clear }
        guard tile.press == .step else { return nil }
        let step = step(of: tile)
        return before == nil && now - step <= 0 ? .clear : .step(-step)
    }

    /// `startItems`. New group only where this account's host can hold one, as
    /// Groups offers it.
    public static func starts(groups: Bool) -> [AddStart] { AddStart.allCases.filter { $0 != .group || groups } }

    /// A count's step as stored, never 0.
    public static func step(of tile: AddTile) -> Int { tile.step.flatMap { $0 == 0 ? nil : $0 } ?? 1 }
}
