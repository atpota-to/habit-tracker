// Your own challenges while the store can't say what they are (docs/ios/port/
// 13-screens-social-you.md §1.4; `src/screens/groups/OwnUnknown.jsx`): never
// "No challenges yet", which would be a guess. A row's shape while the load is
// on its way; failed, that it did, with Try again; offline, that they load once
// this device is back online. While it says so, the app's own toast about the
// load stands aside.
//
//     if store.ownRecords != .known { OwnUnknown(own: store.ownRecords) }

import SwiftUI
import TrackerKit

struct OwnUnknown: View {
    private let own: OwnRecordsState
    private let label: String
    @Environment(TrackerStore.self) private var store
    @State private var again = StoreRetry()

    /// - Parameter label: What VoiceOver hears while they load.
    init(own: OwnRecordsState, label: String = "Loading your challenges") {
        self.own = own
        self.label = label
    }

    var body: some View {
        Group {
            if own == .wait || own == .known {
                LoadingRegion(label: label) { SkeletonRow() }
            } else {
                ReadFailed("Couldn’t load your challenges.", offline: "Your challenges load when you’re back online.",
                           busy: again.isBusy(store)) { again.retry(store) }
            }
        }
        .saysLoadError(own == .failed || own == .offline)
    }
}

/// Loads the whole store again (`useStoreRetry`): busy from the press until it
/// answers, and while the store is loading again on its own, when a press does
/// nothing.
@MainActor @Observable final class StoreRetry {
    private var isPressing = false

    func isBusy(_ store: TrackerStore) -> Bool { isPressing || store.retrying }

    func retry(_ store: TrackerStore) {
        guard !isBusy(store) else { return }
        isPressing = true
        Task {
            await store.refresh()
            isPressing = false
        }
    }
}

#if DEBUG
#Preview("OwnUnknown") {
    VStack(alignment: .leading, spacing: Space.s6) {
        OwnUnknown(own: .wait)
        OwnUnknown(own: .failed)
    }
    .padding()
    .appEnvironment(.preview())
}
#endif
