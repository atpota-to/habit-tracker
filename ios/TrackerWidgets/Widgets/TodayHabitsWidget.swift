// Today, on the Home Screen (docs/ios/port/21-appintents-siri.md §10.1): every
// tracker, or one area's.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct TodayHabitsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.today, intent: TodayWidgetConfigIntent.self, provider: TodayProvider()) { entry in
            TodayWidgetFace(entry: entry)
        }
        .configurationDisplayName("Today")
        .description("What’s done today, and a tap to do the rest.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct TodayWidgetFace: View {
    let entry: GlanceEntry<TodayGlance>
    @Environment(\.widgetFamily) private var family

    var body: some View {
        TodayGlanceView(reading: entry.reading, family: family)
            .containerBackground(for: .widget) { Palette.surface }
    }
}

nonisolated struct TodayProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry<TodayGlance> { GlanceEntry(sample: GlanceSamples.today) }

    func snapshot(for configuration: TodayWidgetConfigIntent, in context: Context) async -> GlanceEntry<TodayGlance> {
        // In the gallery, before there is an account to show.
        guard let first = moments(configuration, now: .now, cal: .current).first, !context.isPreview || first.reading.value != nil
        else { return GlanceEntry(sample: GlanceSamples.today) }
        return GlanceEntry(first)
    }

    func timeline(for configuration: TodayWidgetConfigIntent, in context: Context) async -> Timeline<GlanceEntry<TodayGlance>> {
        let now = Date.now, cal = JSCalendar.current
        return Timeline(moments(configuration, now: now, cal: cal), now: now, cal: cal)
    }

    /// The widget's own area, or else the one the Focus that is on asks for.
    private func moments(_ configuration: TodayWidgetConfigIntent, now: Date, cal: JSCalendar) -> [GlanceMoment<TodayGlance>] {
        GlanceTimeline.today(GlanceFile.read(), areas: [configuration.folder?.id, FocusMirror.read()?.folderURI], now: now, cal: cal)
    }
}
