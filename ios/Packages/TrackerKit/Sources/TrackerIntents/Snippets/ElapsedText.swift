// How long a clock has run, counting on by itself
// (docs/ios/port/21-appintents-siri.md §11.3).

#if canImport(AppIntents)
import SwiftUI

public struct ElapsedText: View {
    private let start: Date

    public init(start: Date) { self.start = start }

    public var body: some View {
        // As wide as it is let be in a widget, so it is held to its figures.
        Text(timerInterval: start ... Date.distantFuture, pauseTime: nil, countsDown: false, showsHours: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 80)
    }
}
#endif
