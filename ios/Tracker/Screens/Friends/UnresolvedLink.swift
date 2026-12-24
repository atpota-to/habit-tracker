// A link whose handle isn't looked up (docs/ios/port/13-screens-social-you.md
// §1.4; `src/screens/friends/UnresolvedLink.jsx`): no account has it, it needs
// a connection, or the lookup didn't answer. For the challenge page and the
// activity page; `RecordUriState` has the answer.

import SwiftUI
import TrackerKit

struct UnresolvedLink<Action: View>: View {
    private let record: MissingRecord
    private let retry: () -> Void
    private let action: Action

    /// nil while the handle is still being looked up, and once it is found.
    ///
    /// - Parameters:
    ///   - what: What the link opens: "challenge", "check-in".
    ///   - action: A way on, where no account has the handle.
    init?(_ link: RecordUriState, what: String, @ViewBuilder action: () -> Action = { EmptyView() }) {
        let lookup: MissingRecord.Lookup
        switch link.status {
        case .missing: lookup = .missing
        case .offline: lookup = .offline
        case .failed: lookup = .failed
        case .resolving, .ready: return nil
        }
        record = .unresolved(lookup, what: what)
        retry = link.retry
        self.action = action()
    }

    var body: some View {
        if record.why == .gone {
            MissingRecordView(record, action: { action })
        } else {
            MissingRecordView(record, onRetry: retry)
        }
    }
}

#if DEBUG
#Preview("UnresolvedLink") {
    VStack(spacing: Space.s4) {
        UnresolvedLink(RecordUriState(status: .missing) {}, what: "challenge")
        UnresolvedLink(RecordUriState(status: .failed) {}, what: "check-in")
    }
    .padding()
    .appEnvironment(.preview())
}
#endif
