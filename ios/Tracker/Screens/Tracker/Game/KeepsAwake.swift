// The screen stays on while a match is being scored (docs/ios/port/
// 12-screens-trackers.md §8.4; `src/hooks/useWakeLock.js`): a scorecard is read
// from a table with nobody touching it. Off again when it leaves the screen or
// the app goes to the background.

import SwiftUI
import UIKit

extension View {
    func keepsAwake(_ isOn: Bool = true) -> some View { modifier(KeepsAwake(isOn: isOn)) }
}

private struct KeepsAwake: ViewModifier {
    let isOn: Bool
    @State private var isShown = false
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        let holds = isOn && isShown && phase == .active
        content
            .onAppear { isShown = true }
            .onDisappear {
                isShown = false
                // The view is gone before a change to it would be seen.
                if isOn { UIApplication.shared.isIdleTimerDisabled = false }
            }
            .onChange(of: holds) { UIApplication.shared.isIdleTimerDisabled = holds }
    }
}
