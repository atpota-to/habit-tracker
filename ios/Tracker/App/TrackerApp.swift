import SwiftUI

// The scaffold's app (S0.2): one window that holds the launch screen's
// colour. The shell replaces this body (A4, 11 §1); 00 §4.3 lists what this
// file grows into.
@main
struct TrackerApp: App {
    var body: some Scene {
        WindowGroup {
            Color("LaunchBackground")
                .ignoresSafeArea()
        }
    }
}
