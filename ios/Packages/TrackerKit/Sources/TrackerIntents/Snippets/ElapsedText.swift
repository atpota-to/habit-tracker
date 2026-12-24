// How long a clock has run, counting on by itself
// (docs/ios/port/21-appintents-siri.md §11.3).

#if canImport(AppIntents)
import SwiftUI

public struct ElapsedText: View {
    private let start: Date
    private let maxWidth: CGFloat
    private let alignment: TextAlignment

    /// - Parameter maxWidth: the room its figures get. "10:24:05" is eight of
    ///   them.
    public init(start: Date, maxWidth: CGFloat = 80, alignment: TextAlignment = .trailing) {
        self.start = start
        self.maxWidth = maxWidth
        self.alignment = alignment
    }

    public var body: some View {
        // As wide as it is let be in a widget, so it is held to its figures.
        Text(timerInterval: start ... Date.distantFuture, pauseTime: nil, countsDown: false, showsHours: true)
            .monospacedDigit()
            .multilineTextAlignment(alignment)
            .frame(maxWidth: maxWidth, alignment: alignment == .leading ? .leading : .trailing)
    }
}
#endif
