// Where an intent that opens the app goes (docs/ios/port/
// 21-appintents-siri.md §7.6, §7.10): through the router, as a link does, so
// one that launches the app waits for the gate.

import TrackerIntents
import TrackerKit

extension TrackerNavigator {
    convenience init(_ router: AppRouter) {
        self.init(open: { router.open(address: $0) }, search: { words in
            router.open(address: Paths.trackersPath)
            router.trackersView.query = words
        })
    }
}
