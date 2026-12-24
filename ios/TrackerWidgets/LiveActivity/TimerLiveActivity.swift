// The running clock on the Lock Screen and in the Dynamic Island (docs/ios/port/
// 21-appintents-siri.md §11.3). Which clock runs, and whose, is the app's to
// say (`TimerActivityController`).

import ActivityKit
import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            TimerActivityFace(clock: TimerGlance(context.state))
                .activityBackgroundTint(context.state.labelID.palette.tint)
                .activitySystemActionForegroundColor(context.state.labelID.palette.inkDeep)
                .widgetURL(Self.url(context.state))
        } dynamicIsland: { context in
            let clock = TimerGlance(context.state), bright = clock.label.palette.bright
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading, priority: 1) {
                    TimerGlanceName(clock: clock, onBlack: true).padding(.leading, Space.s1).dynamicTypeSize(...DynamicTypeSize.largestInWidget)
                        .dynamicIsland(verticalPlacement: .belowIfTooWide)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerGlanceElapsed(clock: clock).padding(.trailing, Space.s1).dynamicTypeSize(...DynamicTypeSize.largestInWidget)
                }
                DynamicIslandExpandedRegion(.bottom) { TimerGlanceStop(clock: clock, isWide: true).padding(.top, Space.s1).dynamicTypeSize(...DynamicTypeSize.largestInWidget) }
            } compactLeading: {
                Image(systemName: "record.circle").foregroundStyle(bright).accessibilityLabel(Text(verbatim: clock.trackerName))
            } compactTrailing: {
                CompactElapsed(start: clock.startedAt).foregroundStyle(bright)
            } minimal: {
                Image(systemName: "stopwatch").foregroundStyle(bright).accessibilityLabel(Text(verbatim: "\(clock.trackerName) is running"))
            }
            .keylineTint(bright)
            .widgetURL(Self.url(context.state))
        }
        .supplementalActivityFamilies([.small])
    }

    private static func url(_ state: TimerActivityAttributes.ContentState) -> URL? { GlanceLink.url(Paths.trackerPath(state.trackerID)) }
}

private struct TimerActivityFace: View {
    let clock: TimerGlance
    @Environment(\.activityFamily) private var family

    var body: some View { TimerGlanceView(clock: clock, isSmall: family == .small) }
}

/// The time beside the island, or a stopwatch where there is no room for it.
private struct CompactElapsed: View {
    let start: Date
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimited

    var body: some View {
        if isLimited {
            Image(systemName: "stopwatch")
        } else {
            ElapsedText(start: start, maxWidth: 58).minimumScaleFactor(0.7).lineLimit(1)
        }
    }
}

private extension TimerGlance {
    init(_ state: TimerActivityAttributes.ContentState) {
        self.init(trackerName: state.trackerName, category: state.category, startedAt: state.startedAt, label: state.labelID)
    }
}
