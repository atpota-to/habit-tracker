// Who can see a health tracker you are about to copy (D-35;
// `src/app/overlays.js#askWhoCanSee`, `src/screens/shared/WhoCanSeeSheet.jsx`).
// Track this too and Duplicate make the copy in one press; for a health
// tracker, or a workout whose heart rate would be Public with it, this asks
// first, and nothing is chosen until you choose it.

import Foundation

public struct WhoCanSeeAsk: Sendable, Hashable {
    /// `copyTracker`'s answers.
    public struct Answer: Sendable, Hashable {
        public var visibility: TrackerVisibility
        /// Who can see its heart rate, when that was asked.
        public var heart: TrackerVisibility?

        public init(visibility: TrackerVisibility, heart: TrackerVisibility? = nil) {
            self.visibility = visibility
            self.heart = heart
        }
    }

    /// What the copy will be called.
    public let name: String
    public let asks: HealthData.Asks
    /// What the copy would start as, unasked.
    public let starts: TrackerVisibility
    /// The button's words, "Duplicate".
    public let action: String
    public var visibility: TrackerVisibility?
    public var heart: TrackerVisibility?

    /// nil when there is nothing to ask.
    ///
    /// - Parameter linked: Apple Health fills the original in on this device.
    public init?(_ record: JSONObject, name: String, starts: TrackerVisibility, linked: Bool = false, action: String) {
        let asks = HealthData.asks(record, starts: starts, linked: linked)
        guard asks.isAsking else { return nil }
        self.name = name.isEmpty ? "this tracker" : name
        self.asks = asks
        self.starts = starts
        self.action = action
    }

    public var title: String { asks.tracker ? "Who can see \(name)?" : "Who can see \(name)’s heart rate?" }

    private var shown: TrackerVisibility? { asks.tracker ? visibility : starts }

    /// Asked only while the copy is Public: a column is never more visible than
    /// its tracker.
    public var asksHeart: Bool { asks.heart && shown == .public }
    public static let heartTitle = "Who can see its heart rate"

    /// nil until every question has one.
    public var answer: Answer? {
        guard let shown, !asksHeart || heart != nil else { return nil }
        return Answer(visibility: shown, heart: asksHeart ? heart : nil)
    }
}
