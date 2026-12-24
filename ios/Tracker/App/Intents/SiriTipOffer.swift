// What you can say to Siri instead, offered once on a device: on the first yes
// or no ticked by hand (docs/ios/port/21-appintents-siri.md §8).

import AppIntents
import Observation
import SwiftUI
import TrackerIntents
import TrackerKit

@MainActor @Observable final class SiriTipOffer {
    /// Shown until it is closed, or the app is next opened.
    var isShown = false
    @ObservationIgnored private let kv: any KeyValueStore
    static let key = "tracker-siri-tip"

    init(kv: any KeyValueStore) { self.kv = kv }

    func ticked() {
        guard kv.string(forKey: Self.key) == nil else { return }
        kv.setString("1", forKey: Self.key)
        isShown = true
    }
}

/// On Home, over what is still to log.
struct SiriTip: View {
    @Environment(SiriTipOffer.self) private var offer: SiriTipOffer?

    var body: some View {
        if let offer, offer.isShown {
            @Bindable var offer = offer
            SiriTipView(intent: MarkHabitDoneIntent(), isVisible: $offer.isShown)
        }
    }
}
