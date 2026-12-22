// The app's entry point (docs/ios/port/00-conventions.md §4.3, owner 11).
//
// This is the project's first screen (docs/ios/README.md S0.2): the page's
// colour, the name and the tagline, so the targets, the package and the asset
// catalogue can be seen to work. A4.3 puts `AppRootView` and `AppContainer`
// here in its place.

import SwiftUI
import TrackerKit

@main
struct TrackerApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 8) {
                Text(AppInfo.name)
                    .font(.largeTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(AppInfo.tagline)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Color.accentColor)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.launchBackground))
        }
    }
}
