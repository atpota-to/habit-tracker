// First run, which the gate draws in place of the places (docs/ios/port/11-screens-home-checkin.md §9). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct FirstRunView: View {
    @Environment(TrackerStore.self) private var store
    @Environment(OnboardingState.self) private var onboarding

    var body: some View {
        FocusScreen("Welcome", exit: FocusExit("Skip") {
            Task {
                await store.completeOnboarding()
                onboarding.close()
            }
        }, title: "Welcome") {
            FocusColumn {
                Text(verbatim: "Welcome").type(.title).accessibilityAddTraits(.isHeader).accessibilityHeading(.h1)
            }
        }
    }
}
