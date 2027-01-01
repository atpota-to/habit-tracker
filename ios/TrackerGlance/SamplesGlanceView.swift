// What a widget shows in the gallery before there is an account, and while it
// is first drawn: the landing page's kind of week, and nobody's own.

import TrackerKit

nonisolated enum GlanceSamples {
    static let today = TodayGlance(done: 2, total: 5, rows: [
        row("Stretch", .moss, .stretch, "🤸", isDone: true), row("Read", .plum, .book, "📖"),
        row("Water the plants", .moss, .garden, "🌱"), row("Vitamins", .slate, .yesNo, "💊"),
    ])
    static let tracker = TrackerGlance(
        tracker: TrackerSnapshot(id: "Run", name: "Run", substrate: .number, inputMethod: "value", labelID: .brick, glyph: .run, emoji: "🏃"),
        figure: GlanceFigure(label: "This week", value: "14.1", unit: "of 20 km", note: "5.9 km to go this week.", progress: 0.705),
        week: zip(["M", "T", "W", "T", "F", "S", "S"], [true, false, false, true, false, true, false]).map(GlanceDay.init))
    static let quickLog = QuickLogGlance(items: today.rows.map { QuickLogGlance.Item(tracker: $0.tracker, isDone: $0.isDone) } + [
        QuickLogGlance.Item(tracker: tracker.tracker),
    ])
    static let nextCheckin = NextCheckinSnapshot(id: "evening", name: "Evening check-in", line: "6 to go", toGo: 6, total: 6)
    static let challenge = ChallengeGlance(id: "", name: "Autumn kilometres", place: "3rd of 6", figure: "47.6 km", line: "4.4 km to 2nd", labelID: .brick)

    private static func row(_ name: String, _ label: TrackerLabel, _ glyph: GlyphName, _ emoji: String, isDone: Bool = false) -> TodayGlance.Row {
        TodayGlance.Row(
            tracker: TrackerSnapshot(
                id: name, name: name, substrate: .number, inputMethod: "toggle", labelID: label, glyph: glyph, emoji: emoji),
            isDone: isDone)
    }
}
