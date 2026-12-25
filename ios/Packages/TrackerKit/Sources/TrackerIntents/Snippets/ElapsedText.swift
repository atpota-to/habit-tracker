// How long a clock has run, counting on by itself
// (docs/ios/port/21-appintents-siri.md §11.3).

#if canImport(AppIntents)
import SwiftUI

public struct ElapsedText: View {
    private let start: Date
    private let width: CGFloat
    private let alignment: TextAlignment

    /// - Parameter width: the room its figures get. "10:24:05" is eight of
    ///   them. Left to itself it takes all there is.
    public init(start: Date, width: CGFloat = 80, alignment: TextAlignment = .trailing) {
        self.start = start
        self.width = width
        self.alignment = alignment
    }

    public var body: some View {
        Text(timerInterval: start ... Date.distantFuture, pauseTime: nil, countsDown: false, showsHours: true)
            .monospacedDigit()
            .multilineTextAlignment(alignment)
            .frame(width: width, alignment: alignment == .leading ? .leading : .trailing)
    }
}
#endif
