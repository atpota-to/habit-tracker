// `-offline told`: the network goes when a UI test says so, once the page it
// looks at has been read (docs/ios/README.md "How to build, test and shoot it").
// From a terminal:
//
//     xcrun simctl spawn booted notifyutil -p app.ethogram.preview.offline

#if DEBUG
import notify

enum PreviewNetwork {
    /// `XCUIApplication.goOffline` says the same.
    private static let signal = "app.ethogram.preview.offline"

    /// One for each time it is told, from now on.
    static func goes() -> AsyncStream<Void> {
        AsyncStream { said in
            var token: Int32 = 0
            notify_register_dispatch(signal, &token, .main) { _ in said.yield() }
        }
    }
}
#endif
