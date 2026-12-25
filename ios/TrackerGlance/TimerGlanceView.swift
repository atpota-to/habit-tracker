// The running clock outside the app (docs/ios/port/21-appintents-siri.md §11.3):
// the Lock Screen's card, the same small on a watch or in a car, and the pieces
// of the Dynamic Island. The strip in the app (`RunningClockStrip`) is its
// look: the tracker's tint, a dot, its name, the time and Stop.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

/// What a clock's drawing needs of it.
struct TimerGlance: Hashable {
    var trackerName: String
    var category: String?
    var startedAt: Date
    var label: TrackerLabel
}

struct TimerGlanceView: View {
    let clock: TimerGlance
    /// On a watch's Smart Stack or in CarPlay, where nothing can be pressed.
    var isSmall = false

    var body: some View {
        Group {
            if isSmall {
                VStack(alignment: .leading, spacing: 2) {
                    TimerGlanceName(clock: clock)
                    elapsed(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // A name too long for one line with the rest gets a line of
                // its own.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s3) {
                        TimerGlanceName(clock: clock).frame(maxWidth: .infinity, alignment: .leading)
                        elapsed(.trailing)
                        TimerGlanceStop(clock: clock)
                    }
                    VStack(alignment: .leading, spacing: Space.s2) {
                        TimerGlanceName(clock: clock)
                        HStack(spacing: Space.s3) {
                            elapsed(.leading)
                            Spacer(minLength: 0)
                            TimerGlanceStop(clock: clock)
                        }
                    }
                }
            }
        }
        .foregroundStyle(clock.label.palette.inkDeep)
        .padding(isSmall ? Space.s2 : Space.s4)
        .dynamicTypeSize(...DynamicTypeSize.largestInWidget)
        .trackerLabel(clock.label)
    }

    private func elapsed(_ edge: TextAlignment) -> some View {
        TimerGlanceElapsed(clock: clock, alignment: edge)
    }
}

/// The time, counting on by itself, in a slot its longest fits in: "10:24:05".
struct TimerGlanceElapsed: View {
    let clock: TimerGlance
    var alignment = TextAlignment.trailing
    @ScaledMetric(relativeTo: .title3) private var slot = 92

    var body: some View {
        ElapsedText(start: clock.startedAt, width: slot, alignment: alignment).type(.button).lineLimit(1)
    }
}

/// The dot, the tracker and the category.
struct TimerGlanceName: View {
    let clock: TimerGlance
    /// On the island's black, which is dark whatever the phone's theme is.
    var onBlack = false

    var body: some View {
        HStack(spacing: Space.s2) {
            Circle().fill(onBlack ? clock.label.palette.bright : clock.label.palette.solid)
                .solidRing(in: Circle())
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: clock.trackerName).type(.row, weight: .heavy).lineLimit(1)
                if let category = clock.category, !category.isEmpty {
                    Text(verbatim: category).type(.caption, weight: .bold).lineLimit(1)
                }
            }
            .privacySensitive()
        }
        .trackerLabel(clock.label)
        .accessibilityElement(children: .combine)
    }
}

struct TimerGlanceStop: View {
    let clock: TimerGlance
    /// Across the foot of the island, whose corners are too round for a chip's.
    var isWide = false

    var body: some View {
        Button(intent: StopShownTimerIntent(startedAt: clock.startedAt)) {
            HStack(spacing: 6) {
                ConceptIconView(.stop, size: 14, relativeTo: .subheadline)
                Text(verbatim: "Stop").type(.rowSm, weight: .heavy)
            }
            .lineLimit(1)
            .foregroundStyle(clock.label.palette.onSolid)
            .padding(.horizontal, 14)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: 40)
            .background(clock.label.palette.solid, in: isWide ? AnyShape(.capsule) : AnyShape(.rounded(Radius.chip)))
            .fixedSize(horizontal: !isWide, vertical: false)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Stop \(clock.trackerName)"))
    }
}
