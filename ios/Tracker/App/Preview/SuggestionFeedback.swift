// A report on a poor suggestion, in debug builds alone
// (docs/ios/port/22-foundation-models.md §16.5): a long press where one is
// owned up to writes what was asked and answered to a file in the app's
// Documents, for Feedback Assistant. It holds what the person typed, so a
// release build has nothing of it.

import SwiftUI
import TrackerIntelligence
import TrackerKit

extension View {
    @ViewBuilder func reportsSuggestion() -> some View {
#if DEBUG
        modifier(SuggestionFeedback())
#else
        self
#endif
    }
}

#if DEBUG
private struct SuggestionFeedback: ViewModifier {
    @Environment(IntelligenceService.self) private var intelligence: IntelligenceService?
    @Environment(ToastCenter.self) private var toasts: ToastCenter?

    func body(content: Content) -> some View {
        // A finger's height, whatever the words': the system's audit takes
        // anything that can be pressed for a control.
        content.padding(.vertical, Self.reach).contentShape(.rect).onLongPressGesture(perform: write).padding(.vertical, -Self.reach)
    }

    private static let reach: CGFloat = 13

    private func write() {
        guard let report = intelligence?.feedback() else { return }
        let file = URL.documentsDirectory.appending(path: "suggestion-\(Int(Date.now.timeIntervalSince1970)).feedback")
        do {
            try report.write(to: file, options: .completeFileProtection)
            toasts?.push("Saved \(file.lastPathComponent) in Documents.")
        } catch {
            toasts?.push("The report wasn’t saved.")
        }
    }
}
#endif
