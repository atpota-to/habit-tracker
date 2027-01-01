// One tracker, on the Home Screen and the Lock Screen (docs/ios/port/
// 21-appintents-siri.md §10.4): the one the widget was set up with, and what a
// tap on it does.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct TrackerWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.tracker, intent: TrackerWidgetConfigIntent.self, provider: TrackerProvider()) { entry in
            TrackerWidgetFace(entry: entry)
        }
        .configurationDisplayName("Tracker")
        .description("One tracker: where it stands, and a tap to log it.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct TrackerWidgetFace: View {
    let entry: GlanceEntry<TrackerGlance>
    @Environment(\.widgetFamily) private var family

    var body: some View {
        TrackerGlanceView(reading: entry.reading, family: family)
            .containerBackground(for: .widget) { entry.reading.value.map { $0.tracker.labelID.palette.tint } ?? Palette.surface }
    }
}

nonisolated struct TrackerProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry<TrackerGlance> { GlanceEntry(sample: GlanceSamples.tracker) }

    func snapshot(for configuration: TrackerWidgetConfigIntent, in context: Context) async -> GlanceEntry<TrackerGlance> {
        // In the gallery, before there is an account to show.
        guard let first = moments(configuration, now: .now, cal: .current).first, !context.isPreview || first.reading.value != nil
        else { return GlanceEntry(sample: GlanceSamples.tracker) }
        return GlanceEntry(first)
    }

    func timeline(for configuration: TrackerWidgetConfigIntent, in context: Context) async -> Timeline<GlanceEntry<TrackerGlance>> {
        let now = Date.now, cal = JSCalendar.current
        return Timeline(moments(configuration, now: now, cal: cal), now: now, cal: cal)
    }

    private func moments(_ configuration: TrackerWidgetConfigIntent, now: Date, cal: JSCalendar) -> [GlanceMoment<TrackerGlance>] {
        GlanceTimeline.tracker(GlanceFile.read(), id: configuration.tracker?.id, tap: configuration.tap.tap, now: now, cal: cal)
    }
}
