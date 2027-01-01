// The trackers to log, on the Home Screen (docs/ios/port/
// 21-appintents-siri.md §10.5): the ones the widget was set up with, or what
// is still to do today.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct QuickLogWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.quickLog, intent: QuickLogWidgetConfigIntent.self, provider: QuickLogProvider()) { entry in
            QuickLogWidgetFace(entry: entry)
        }
        .configurationDisplayName("Log")
        .description("Your trackers, each one tap from logged.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct QuickLogWidgetFace: View {
    let entry: GlanceEntry<QuickLogGlance>
    @Environment(\.widgetFamily) private var family

    var body: some View {
        QuickLogGlanceView(reading: entry.reading, family: family)
            .containerBackground(for: .widget) { Palette.surface }
    }
}

nonisolated struct QuickLogProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry<QuickLogGlance> { GlanceEntry(sample: GlanceSamples.quickLog) }

    func snapshot(for configuration: QuickLogWidgetConfigIntent, in context: Context) async -> GlanceEntry<QuickLogGlance> {
        guard let first = moments(configuration, now: .now, cal: .current).first, !context.isPreview || first.reading.value != nil
        else { return GlanceEntry(sample: GlanceSamples.quickLog) }
        return GlanceEntry(first)
    }

    func timeline(for configuration: QuickLogWidgetConfigIntent, in context: Context) async -> Timeline<GlanceEntry<QuickLogGlance>> {
        let now = Date.now, cal = JSCalendar.current
        return Timeline(moments(configuration, now: now, cal: cal), now: now, cal: cal)
    }

    private func moments(_ configuration: QuickLogWidgetConfigIntent, now: Date, cal: JSCalendar) -> [GlanceMoment<QuickLogGlance>] {
        GlanceTimeline.quickLog(GlanceFile.read(), ids: (configuration.trackers ?? []).map(\.id), now: now, cal: cal)
    }
}
