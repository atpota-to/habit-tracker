// What a challenge says in a row (docs/ios/port/13-screens-social-you.md §6.4,
// §6.9; `src/screens/groups/Groups.jsx#ChallengeRow`, `ChallengeIcon.jsx`): in
// Groups and challenges, on a group's page and among an area's trackers. Its
// name, its rule and how long is left, its glyph on its colour, and where you
// stand in it.

import Foundation

public struct ChallengeRowReading: Sendable, Equatable {
    /// The row's end.
    public enum Value: Sendable, Equatable {
        /// Its board is still being read: no figure yet, rather than your own
        /// that turns into a rank a moment later.
        case loading
        case standing(Groups.Standing)
        /// You're in it, with nothing to read: the row shows a chevron.
        case nothing
        case notJoined
    }

    public var title: String
    public var line: Groups.RowLine
    public var color: TrackerLabel
    public var glyph: GlyphName
    public var value: Value

    /// - Parameters:
    ///   - tracker: The one you count it with.
    ///   - joined: You're in it.
    ///   - board: The challenge page's own, so that the row and the page agree.
    ///   - entries: What `tracker` holds; nil without one.
    ///   - trackers: All of yours: one that could count it lends its colour.
    public init(_ challenge: ChallengeRef, tracker: TrackerRef? = nil, joined: Bool, board: ChallengeBoard,
                entries: [EntryRef]? = nil, trackers: [TrackerRef] = [], now: Date, words: DateWords,
                cal: JSCalendar, viewer: UnitsViewer) {
        let v = challenge.challenge
        title = Self.name(challenge)
        line = Groups.rowLine(v, now: now, words: words, cal: cal, viewer: viewer)
        color = Self.color(challenge, tracker: tracker, trackers: trackers)
        glyph = Self.glyph(v, tracker: tracker)
        if !joined {
            value = .notJoined
        } else if board.loading {
            value = .loading
        } else {
            value = Groups.standingFor(v: v, status: board.status, board: board.ranked.count > 1 ? board.ranked : nil, entries: entries,
                                       now: now, cal: cal, locale: words.locale, viewer: viewer).map(Value.standing) ?? .nothing
        }
    }

    /// What it is called; `unnamed` for one without a name.
    public static func name(_ challenge: ChallengeRef, unnamed: String = "Challenge") -> String {
        Analytics.truthyString(challenge.value["name"]) ?? unnamed
    }

    /// The label it paints with, `tracker` or one of yours that could count it
    /// lending its own.
    public static func color(_ challenge: ChallengeRef, tracker: TrackerRef? = nil, trackers: [TrackerRef]) -> TrackerLabel {
        let lender = Groups.colorTrackerFor(challenge, tracker: tracker, trackers: trackers)
        return TrackerLabel(rawValue: Groups.challengeColor(challenge, tracker: lender)) ?? .grey
    }

    /// A trophy for a race, the counted tracker's own glyph for a streak. With
    /// no tracker yet, a streak wears the glyph its own setup would make.
    public static func glyph(_ v: ChallengeValue?, tracker: TrackerRef? = nil) -> GlyphName {
        let own = tracker.map { TrackerGlyph.name(for: $0) } ?? TrackerGlyph.challengeAsTracker(v).map { TrackerGlyph.name(for: $0) }
        return GlyphName(rawValue: Groups.challengeGlyph(v, trackerGlyph: own?.rawValue)) ?? .trophy
    }

    /// The row's end, as it is read aloud: "3rd of 6", "Not joined".
    public var spokenValue: String {
        switch value {
        case .standing(let standing): "\(standing.strong) \(standing.rest)"
        case .notJoined: Self.notJoined
        case .loading, .nothing: ""
        }
    }

    public static let notJoined = "Not joined"
}
