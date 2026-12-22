// The link a choice in the sheet makes (docs/ios/port/25-health-opt-in.md §9.3,
// §9.5 step 7; 20-healthkit.md §10).

import Foundation

extension HealthLink {
    /// What a tracker's link says once `change` is settled; nil when it uses
    /// Apple Health no more.
    ///
    /// A link of the same type goes on from the one there: when it was made,
    /// what its past was brought in by, its categories, and whatever a newer
    /// build wrote in it.
    init?(settling change: HealthApply, on tracker: TrackerRef, over held: HealthLink?, now: String) {
        guard let choice = change.choice, let direction = choice.direction else { return nil }
        let preset = HealthPresets.known(choice.preset), isSame = held?.metric == preset.metric
        self.init(raw: isSame ? held?.raw ?? [:] : [:])
        metric = preset.metric
        self.direction = direction
        if linkedAt == nil { linkedAt = now }
        if !isSame || aggregation == nil { aggregation = preset.mapping?.aggregation(for: tracker.tracker.inputMethod) }
        guard change.linkIn == .record else {
            publish = nil
            publishFrom = nil
            return
        }
        if choice.copies {
            // Turned on now, from the day agreed to; one already on keeps its own.
            if let consent = change.consent, publish != true || !isSame { publishFrom = consent.from }
            publish = true
        } else if publish != nil {
            publish = false
            publishFrom = nil
        }
    }
}
