import Foundation

// utils/levelText.js (04 §2.14.6): the words a level card and a profile
// head print. The level, the title and the progress come from `Leveling`
// (`derive` or `fromXp`); nothing here works out XP.

/// What `levelWords` answers.
public struct LevelWords: Sendable, Hashable {
    /// `7 · Committed`, or `7` without a title.
    public var head: String
    /// `240 of 700 XP to level 8`, or `""` when the level has no span.
    public var xp: String
    /// `460 XP to 8`, or `""` when the level has no span.
    public var toNext: String
    /// 0...100, rounded, for a progress bar.
    public var pct: Int
    public var into: Int
    public var span: Int
    /// `span - into`, never below 0; 0 when the level has no span.
    public var left: Int

    public init(head: String, xp: String, toNext: String, pct: Int, into: Int, span: Int, left: Int) {
        self.head = head
        self.xp = xp
        self.toNext = toNext
        self.pct = pct
        self.into = into
        self.span = span
        self.left = left
    }

    /// `levelWords({ level, title, progress: { into, span } })`.
    ///
    /// A nil or empty `title` leaves the head as the level alone, and a nil
    /// `into` or `span` reads 0 (the JS's `progress?.into ?? 0`). The
    /// figures are grouped as `locale` groups them (`toLocaleString()`).
    public static func make(level: Int, title: String?, into: Int?, span: Int?, locale: Locale) -> LevelWords {
        let into = into ?? 0
        let span = span ?? 0
        let hasSpan = span > 0
        // Math.max(0, span - into). Only an `into` far below zero can take the
        // difference past an `Int`, and then it is the largest one.
        let (difference, overflow) = span.subtractingReportingOverflow(into)
        let left = hasSpan ? (overflow ? Int.max : max(0, difference)) : 0
        let next = level == .max ? level : level + 1
        func figure(_ n: Int) -> String { JSFormat.formatNum(Double(n), locale: locale) }
        let head = if let title, !title.isEmpty { "\(level) \u{B7} \(title)" } else { String(level) }
        // Math.round((into / span) * 100), held to 0...100.
        let pct = hasSpan ? max(0, min(100, jsInt(saturating: jsRound(Double(into) / Double(span) * 100)))) : 0
        return LevelWords(
            head: head,
            xp: hasSpan ? "\(figure(into)) of \(figure(span)) XP to level \(next)" : "",
            toNext: hasSpan ? "\(figure(left)) XP to \(next)" : "",
            pct: pct, into: into, span: span, left: left)
    }

    /// `levelWords` of a summary, as the JS takes one (`deriveLeveling`'s
    /// or `levelingFromXp`'s).
    public static func make(_ leveling: LevelingSummary, locale: Locale) -> LevelWords {
        make(level: leveling.level, title: leveling.title, into: leveling.progress.into, span: leveling.progress.span, locale: locale)
    }
}
