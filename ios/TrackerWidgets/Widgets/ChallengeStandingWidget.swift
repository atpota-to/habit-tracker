// Where you stand in the challenge that ends soonest
// (docs/ios/port/13-screens-social-you.md §18). The app reads the board, and
// only while one of these is placed; the days go on here without it.

import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct ChallengeStandingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.challenge, provider: ChallengeStandingProvider()) { entry in
            ChallengeWidgetFace(entry: entry)
        }
        .configurationDisplayName("Challenge")
        .description("Where you stand in the challenge that ends soonest.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct ChallengeWidgetFace: View {
    let entry: GlanceEntry<ChallengeGlance>
    @Environment(\.widgetFamily) private var family

    var body: some View {
        ChallengeGlanceView(reading: entry.reading, family: family)
            .containerBackground(for: .widget) {
                if let glance = entry.reading.value { glance.labelID.palette.tint } else { Palette.surface }
            }
    }
}

nonisolated struct ChallengeStandingProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry<ChallengeGlance> { GlanceEntry(sample: GlanceSamples.challenge) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry<ChallengeGlance>) -> Void) {
        guard let first = moments(.now, .current).first, !context.isPreview || first.reading.value != nil
        else { return completion(GlanceEntry(sample: GlanceSamples.challenge)) }
        completion(GlanceEntry(first))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry<ChallengeGlance>>) -> Void) {
        let now = Date.now, cal = JSCalendar.current
        completion(Timeline(moments(now, cal), now: now, cal: cal))
    }

    private func moments(_ now: Date, _ cal: JSCalendar) -> [GlanceMoment<ChallengeGlance>] {
        GlanceTimeline.challenge(GlanceFile.read(), now: now, cal: cal)
    }
}
