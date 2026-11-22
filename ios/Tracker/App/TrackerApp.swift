import SwiftUI

// The scaffold's app (S0.2): one window that holds the launch screen's
// colour. The shell replaces this body (A4, 11 §1); 00 §4.3 lists what this
// file grows into.
@main
struct TrackerApp: App {
    init() {
        // 10 §4.1: a DEBUG launch stops here when a bundled font is missing.
        #if DEBUG
        ConceptFont.assertRegistered()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Color("LaunchBackground")
                .ignoresSafeArea()
        }
    }
}
