// The next check-in, on the Home Screen and the Lock Screen
// (docs/ios/port/11-screens-home-checkin.md §3.9). It is drawn again at each
// time the app worked out that it changes.

import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct NextCheckinWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.nextCheckin, provider: NextCheckinProvider()) { entry in
            NextCheckinWidgetFace(entry: entry)
        }
        .configurationDisplayName("Next check-in")
        .description("When your next check-in is, and what’s left in it.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct NextCheckinWidgetFace: View {
    let entry: GlanceEntry<NextCheckinSnapshot>
    @Environment(\.widgetFamily) private var family

    var body: some View {
        CheckinGlanceView(reading: entry.reading, family: family)
            .containerBackground(for: .widget) { Palette.checkin }
    }
}

nonisolated struct NextCheckinProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry<NextCheckinSnapshot> { GlanceEntry(sample: GlanceSamples.nextCheckin) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry<NextCheckinSnapshot>) -> Void) {
        guard let first = GlanceTimeline.nextCheckin(GlanceFile.read(), now: .now).first, !context.isPreview || first.reading.value != nil
        else { return completion(GlanceEntry(sample: GlanceSamples.nextCheckin)) }
        completion(GlanceEntry(first))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry<NextCheckinSnapshot>>) -> Void) {
        let now = Date.now
        completion(Timeline(GlanceTimeline.nextCheckin(GlanceFile.read(), now: now), now: now, cal: .current))
    }
}
