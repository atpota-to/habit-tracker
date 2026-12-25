// What the app last wrote for its widgets (docs/ios/port/00-conventions.md
// §3.17, C-16), read afresh for each drawing, and when to read it again.

import TrackerKit
import WidgetKit

nonisolated enum GlanceFile {
    /// nil before the app has ever been opened, or outside the App Group.
    static func read() -> WidgetSnapshot? {
        WidgetSnapshotReader(url: SharedContainer.url().map { StoreFiles(container: $0).widgetSnapshot }).read()
    }
}

nonisolated struct GlanceEntry<Value: Sendable & Hashable>: TimelineEntry {
    let date: Date
    let reading: GlanceReading<Value>

    init(_ moment: GlanceMoment<Value>) {
        date = moment.date
        reading = moment.reading
    }

    init(sample: Value, date: Date = .now) {
        self.date = date
        reading = .ready(sample)
    }
}

nonisolated extension Timeline {
    /// The app asks for another whenever the file changes. Until it does only
    /// the day can: midnight's drawings are planned, and then the next day's.
    init<Value>(_ moments: [GlanceMoment<Value>], now: Date, cal: JSCalendar) where EntryType == GlanceEntry<Value> {
        self.init(entries: moments.map(GlanceEntry.init), policy: .after(GlanceTimeline.nextDay(after: now, cal: cal)))
    }
}
