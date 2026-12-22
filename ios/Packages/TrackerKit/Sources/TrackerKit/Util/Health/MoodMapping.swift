// A mood rating and Apple Health's valence (docs/ios/port/20-healthkit.md
// §6.4): a rating from `lo` to `hi` maps in even steps onto -1...1, so 1 to 5
// is -1, -0.5, 0, 0.5, 1 and back.

import Foundation

public enum MoodMapping {
    /// The valence of a rating, held to its range; 0 for a range of nothing.
    public static func valence(rating: Int, lo: Int, hi: Int) -> Double {
        guard let steps = steps(lo, hi) else { return 0 }
        let clamped = Swift.min(Swift.max(rating, lo), hi)
        return Double(clamped - lo) / Double(steps) * 2 - 1
    }

    /// The nearest rating to a valence, held to -1...1 (another app may write
    /// any value in it); halfway rounds up. `lo` for a range of nothing or a
    /// valence that isn't a number.
    public static func rating(valence: Double, lo: Int, hi: Int) -> Int {
        guard let steps = steps(lo, hi), !valence.isNaN else { return lo }
        let v = Swift.min(Swift.max(valence, -1), 1)
        return lo + Int(((v + 1) / 2 * Double(steps)).rounded())
    }

    /// The steps from `lo` to `hi`, which come from a record: nil for a range
    /// of nothing, and for one too wide to count exactly.
    private static func steps(_ lo: Int, _ hi: Int) -> Int? {
        let (steps, overflow) = hi.subtractingReportingOverflow(lo)
        return !overflow && steps > 0 && steps <= 1 << 53 ? steps : nil
    }
}
