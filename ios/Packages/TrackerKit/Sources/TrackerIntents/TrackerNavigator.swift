// Where an intent that opens the app goes (docs/ios/port/
// 21-appintents-siri.md §7.6, §7.10). The app registers one beside its
// `TrackerBackend`; no other process runs such an intent.
//
// The intents move the app in `perform()` rather than `.onAppIntentExecution`:
// under App Intents Testing, with the app already in front, that is never
// called and nothing opens.

#if canImport(AppIntents)
import AppIntents

@MainActor public final class TrackerNavigator {
    private let toAddress: (String) -> Void
    private let toSearch: (String) -> Void

    public init(open: @escaping (String) -> Void, search: @escaping (String) -> Void) {
        toAddress = open
        toSearch = search
    }

    /// Opens the page at an address of the app's (`Paths`).
    public func open(_ address: String) { toAddress(address) }

    /// Opens the Trackers list with these words in its search.
    public func search(_ words: String) { toSearch(words) }
}
#endif
