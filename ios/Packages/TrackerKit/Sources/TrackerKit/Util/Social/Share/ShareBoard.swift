// Sharing a board or one chart to Bluesky (docs/ios/port/06-utils-social.md
// §2.18, §3.10; vectors §5.17; `src/utils/shareBoard.js`): the payloads the
// Board's More menu and a chart's sheet hand the composer. A chart's figure is
// the one its tile shows (`Dashboard.widgetTile`), so pass the `now` the tile
// drew with: the post says what the person was looking at.
//
// PRIVATE COLUMNS (fact 18, D-26). The owner's rows are joined with their
// private parts, so a chart of a public form is held back (`chartHeldBack`)
// when its figure would read anything that isn't public, or a row that keeps
// such a column in its part (one made public after rows were written). What is
// posted is worked out from `FieldPrivacy.broadcastRows`; `chartHeldBack` alone
// reads the rows as they are held, because it needs their parts.
//
// The links are public: a chart opens its tracker's permalink, a board your
// profile, since the Board itself is yours alone.
//
// `tagline` is this file's own sentence, as on the web, not `AppInfo.tagline`:
// a board's card ends with it, a chart's with the app's (§6 item 11).

import Foundation

public enum ShareBoard {
    public static let tagline = "Track your habits and goals in the Atmosphere."

    /// Is a chart of a PUBLIC tracker held back because its figure would read
    /// something that isn't public: its column or a total over one, the rate a
    /// goal reading one was met or that goal's line, or a row keeping a column
    /// it reads in its private part? Anything but a form reads no column.
    public static func chartHeldBack(_ w: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef]) -> Bool {
        guard let w, let tracker else { return false }
        let type = Dashboard.storedType(w.value)
        let cfg = WidgetConfig(raw: w.value["config"]?.objectValue ?? [:])
        var reads: [FieldDef] = [], keys: [String] = []
        if let key = cfg.raw["fieldKey"]?.stringValue, !key.isEmpty {
            if Units.isString(cfg.raw["basis"], "field") {
                guard FieldPrivacy.fieldOnBroadcast(tracker, .key(key)) else { return true }
                keys.append(key)
            } else if Units.isString(cfg.raw["basis"], "rollup") {
                let inputs = FieldPrivacy.rollupInputs(tracker, .key(key))
                guard FieldPrivacy.rollupVisibility(tracker, .key(key)).visibility == .public,
                      inputs.allSatisfy({ FieldPrivacy.fieldOnBroadcast(tracker, .column($0)) }) else { return true }
                reads += inputs
            }
        }
        let drawsGoal = jsTruthy(cfg.raw["showGoal"]) && type != .stat && type != .distribution && type != .heatmap
        if drawsGoal || Dashboard.leadStat(tracker, type: type, config: cfg) == .rate {
            guard FieldPrivacy.goalOnBroadcast(tracker) else { return true }
            reads += FieldPrivacy.goalInputs(tracker)
        }
        let read = Set((keys + reads.compactMap { $0.raw["key"]?.stringValue }).map(CodeUnits.init))
        guard !read.isEmpty else { return false }
        return entries.contains { e in FieldPrivacy.partKeys(of: e).contains { read.contains(CodeUnits($0)) } }
    }

    /// The tile a post reads: its figure from the rows' public values.
    private static func tile(_ w: WidgetRef, _ tracker: TrackerRef, _ entries: [EntryRef], now: Date, cal: JSCalendar,
                             locale: Locale, viewer: UnitsViewer) -> WidgetTile {
        Dashboard.widgetTile(w, tracker: tracker, entries: FieldPrivacy.broadcastRows(tracker, entries), viewer: viewer, now: now,
                             cal: cal, locale: locale)
    }

    /// The tile, when its chart may be posted.
    private static func shareableTile(_ w: WidgetRef?, _ tracker: TrackerRef?, _ entries: [EntryRef], now: Date, cal: JSCalendar,
                                      locale: Locale, viewer: UnitsViewer) -> WidgetTile? {
        guard let w, let tracker, ShareText.shareableTracker(tracker), !chartHeldBack(w, tracker: tracker, entries: entries) else { return nil }
        let m = tile(w, tracker, entries, now: now, cal: cal, locale: locale, viewer: viewer)
        return m.missing || JSText.trim(m.value).isEmpty ? nil : m
    }

    private static func line(_ m: WidgetTile) -> String {
        let value = JSText.trim(m.unit.isEmpty ? m.value : "\(m.value) \(m.unit)")
        return "\(ShareText.clip(m.heading, 40)): \(ShareText.clip(value, 30))\(m.note.isEmpty ? "" : " (\(ShareText.clip(m.note, 40)))")"
    }

    /// May this chart be posted: its tracker is still there and shareable, its
    /// figure reads nothing that isn't public, and its tile has a figure?
    public static func chartShareable(_ w: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef],
                                      now: Date, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> Bool {
        shareableTile(w, tracker, entries, now: now, cal: cal, locale: locale, viewer: viewer) != nil
    }

    /// A chart's figure as one line: "Run: 14.1 km (total, this week)".
    public static func chartLine(_ w: WidgetRef, tracker: TrackerRef, entries: [EntryRef],
                                 now: Date, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> String {
        line(tile(w, tracker, entries, now: now, cal: cal, locale: locale, viewer: viewer))
    }

    /// One chart's post. nil when it may not be posted.
    public static func chartSharePayload(widget: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef], session: ShareSession?,
                                         links: AppLinks, now: Date, cal: JSCalendar, locale: Locale,
                                         viewer: UnitsViewer) -> SharePayload? {
        guard let m = shareableTile(widget, tracker, entries, now: now, cal: cal, locale: locale, viewer: viewer) else { return nil }
        return ShareText.widgetSharePayload(heading: m.heading, headline: (m.value, m.unit, m.note), session: session, tracker: tracker,
                                            links: links)
    }

    /// A whole board's post: its name, then each chart's figure that may be
    /// posted, as many as fit. The rest of its trackers are named in
    /// `omitted`; one that is gone is not. nil without a board, for one in a
    /// space, and when no chart on it may be posted.
    public static func boardSharePayload(board: DashboardRef?, widgets: [WidgetRef], trackers: [TrackerRef],
                                         entriesByTracker: [String: [EntryRef]], session: ShareSession?,
                                         links: AppLinks, now: Date, cal: JSCalendar, locale: Locale,
                                         viewer: UnitsViewer) -> SharePayload? {
        guard let board, !ShareText.inSpace(space: board.space, uri: board.uri) else { return nil }
        let name = Dashboard.boardName(board)
        let byUri = Dictionary(trackers.map { (CodeUnits($0.uri), $0) }) { first, _ in first }
        var tiles: [WidgetTile] = [], omitted: [String] = [], headings: [String] = []
        var left: Set<CodeUnits> = [], named: Set<CodeUnits> = []
        for w in Dashboard.boardCharts(board, widgets: widgets) {
            guard let tracker = w.value["tracker"]?.stringValue.flatMap({ byUri[CodeUnits($0)] }) else { continue }
            let entries = entriesByTracker[tracker.uri] ?? []
            if let m = shareableTile(w, tracker, entries, now: now, cal: cal, locale: locale, viewer: viewer) {
                tiles.append(m)
                if named.insert(CodeUnits(m.heading)).inserted { headings.append(m.heading) }
            } else if !ShareText.shareableTracker(tracker) || chartHeldBack(w, tracker: tracker, entries: entries) {
                let own = JSText.trim(Analytics.truthyString(tracker.value["name"]) ?? "")
                let words = own.isEmpty ? "A tracker" : own
                if left.insert(CodeUnits(words)).inserted { omitted.append(words) }
            }
        }
        guard !tiles.isEmpty else { return nil }
        let og: [(String, String?)] = [("kind", OGKind.log.rawValue), ("title", name),
                                       ("subtitle", ShareText.clip(headings.joined(separator: " · "), 120)), ("handle", session?.handle)]
        let ref = session?.handle.flatMap { $0.isEmpty ? nil : $0 } ?? session?.did
        let link = links.shareURL(og + [("to", ShareText.profileSharePath(session))], ref: ref)
        let description = "\(ShareText.clip(headings.joined(separator: ", "), 200)). \(tagline)"
        return SharePayload(kind: .log, message: ShareText.fitPostLines(head: "\(name):", lines: tiles.map(line)),
                            embed: RichText.externalEmbed(uri: link, title: "\(name) · \(ShareText.appName)", description: description),
                            link: link, ogImageUrl: links.ogImageURL(og), subject: board.uri.isEmpty ? nil : board.uri,
                            omitted: omitted.isEmpty ? nil : omitted)
    }
}
