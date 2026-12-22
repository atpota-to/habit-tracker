// The app's entry point (docs/ios/port/00-conventions.md §4.3, owner 11).
//
// `opening` is the project's first screen (docs/ios/README.md S0.2, S0.3): the
// name and the tagline on the page's colour, so the targets, the package, the
// asset catalogue and the fonts can be seen to work. A4.3 puts `AppRootView`
// and `AppContainer` in its place, and keeps the font check and the gallery's
// launch argument (`-gallery tokens`, 10 §11) ahead of them.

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
            #if DEBUG
            if let place = GalleryPlace.launch { DesignGallery(place) } else { opening }
            #else
            opening
            #endif
        }
    }

    private var opening: some View {
        VStack(spacing: Space.s2) {
            Text(AppInfo.name).type(.title).accessibilityAddTraits(.isHeader)
            Text(AppInfo.tagline).type(.body).multilineTextAlignment(.center)
        }
        .foregroundStyle(Palette.ink)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.page)
    }
}
