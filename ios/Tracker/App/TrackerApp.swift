// The app's entry point (docs/ios/port/00-conventions.md §4.3, owner 11).
//
// This is the project's first screen (docs/ios/README.md S0.2, S0.3): the
// page's colour, the name and the tagline in the app's two fonts, so the
// targets, the package, the asset catalogue and the fonts can be seen to work.
// A4.3 puts `AppRootView` and `AppContainer` here in its place and keeps the
// font check.

import SwiftUI
import TrackerKit

@main
struct TrackerApp: App {
    init() {
        #if DEBUG
        FontCheck.run()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 8) {
                Text(AppInfo.name)
                    .font(.custom("Gabarito-ExtraBold", size: 34, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
                Text(AppInfo.tagline)
                    .font(.custom("RethinkSans-Regular", size: 16, relativeTo: .body))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Color.accentColor)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.launchBackground))
        }
    }
}
