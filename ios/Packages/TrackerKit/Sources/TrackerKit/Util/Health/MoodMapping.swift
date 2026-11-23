// A rating and Apple Health's state of mind (20 §6.4). A state of mind has a
// valence from -1 (very unpleasant) to 1 (very pleasant); a rating tracker
// has whole steps from `lo` to `hi`. The steps are spread evenly over the
// valence: 1...5 is -1, -0.5, 0, 0.5, 1.
//
// A rating read back from the valence it was written as is the same rating.
// A valence another app wrote (any value from -1 to 1) lands on the nearest
// step, which loses its finer grain: 20 accepts that.
//
// `lo` and `hi` are a record's `rating.min` and `rating.max`, so they can be
// any two whole numbers. 20's sketch subtracts them as `Int`s and converts a
// `Double` straight to an `Int`, either of which stops the app for numbers
// far enough apart or a valence that is not a number. Here those cases have
// an answer; for every other input the results are the sketch's.

public enum MoodMapping {
    /// The valence of a rating: -1 at `lo`, 1 at `hi`, evenly between. A
    /// rating outside the bounds is held to them. 0 where the bounds are no
    /// range (`hi` not above `lo`).
    public static func valence(rating: Int, lo: Int, hi: Int) -> Double {
        guard hi > lo else { return 0 }
        let clamped = Swift.min(Swift.max(rating, lo), hi)
        return span(from: lo, to: clamped) / span(from: lo, to: hi) * 2 - 1
    }

    /// The rating nearest a valence. A valence outside -1...1 is held to
    /// it, and one that is not a number reads as 0, the middle.
    ///
    /// A valence halfway between two steps goes to the higher one: on 1...5,
    /// 0.25 is 4 and -0.25 is 3.
    public static func rating(valence: Double, lo: Int, hi: Int) -> Int {
        let v = valence.isNaN ? 0 : Swift.min(Swift.max(valence, -1), 1)
        let steps = ((v + 1) / 2 * span(from: lo, to: hi)).rounded()
        guard let whole = Int(exactly: steps) else { return steps < 0 ? Swift.min(lo, hi) : Swift.max(lo, hi) }
        let (rating, overflow) = lo.addingReportingOverflow(whole)
        return overflow ? (whole < 0 ? Int.min : Int.max) : rating
    }

    /// `to - from`: the whole difference, as 20 takes it, or the nearest
    /// `Double` where the two are further apart than an `Int` holds.
    private static func span(from: Int, to: Int) -> Double {
        let (span, overflow) = to.subtractingReportingOverflow(from)
        return overflow ? Double(to) - Double(from) : Double(span)
    }
}
