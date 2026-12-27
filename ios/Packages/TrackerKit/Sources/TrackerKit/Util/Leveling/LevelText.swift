// `src/utils/levelText.js` (docs/ios/port/04-utils-core.md §2.14.6, §3.7): the
// words a level card and a profile head print. The level, title and progress
// come from `Leveling`; nothing here derives XP.

import Foundation

/// `levelWords`' reading of one level.
public struct LevelWords: Sendable, Hashable {
    /// `9 · Committed`, or `9` without a title.
    public var head: String
    /// `240 of 700 XP to level 8`; empty when there is no next level.
    public var xp: String
    /// `460 XP to 8`; empty when there is no next level.
    public var toNext: String
    /// 0…100, whole percents, for a progress bar.
    public var pct: Int
    public var into: Int
    public var span: Int
    public var left: Int

    /// `levelWords({ level, title, progress: { into, span } })`. A nil `into`
    /// or `span` (no progress) reads 0, and a `span` of 0 has no next level.
    public static func make(level: Int, title: String?, into: Int?, span: Int?, locale: Locale) -> LevelWords {
        let into = into ?? 0, span = span ?? 0
        let next = level == .max ? level : level + 1
        var head = String(level)
        if let title, !title.isEmpty { head += " · \(title)" }
        guard span > 0 else {
            return LevelWords(head: head, xp: "", toNext: "", pct: 0, into: into, span: span, left: 0)
        }
        let (gap, overflow) = span.subtractingReportingOverflow(into)
        let left = overflow ? .max : max(0, gap)
        func num(_ n: Int) -> String { JSFormat.formatNum(Double(n), locale: locale) }
        return LevelWords(
            head: head,
            xp: "\(num(into)) of \(num(span)) XP to level \(next)",
            toNext: "\(num(left)) XP to \(next)",
            pct: Int(max(0, min(100, jsRound(Double(into) / Double(span) * 100)))),
            into: into, span: span, left: left)
    }
}
