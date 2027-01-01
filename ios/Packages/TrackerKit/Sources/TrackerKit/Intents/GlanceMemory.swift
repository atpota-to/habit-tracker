// What the widgets' snapshot was last made from (docs/ios/port/
// 00-conventions.md §3.17). The app makes one a moment after anything of the
// account changes, and nearly always it is one tracker's entries that did:
// only that tracker is read again.

import Foundation

/// Every answer is worked out from what is passed in; what is kept only saves
/// reading the same entries or the same record twice.
final class GlanceMemory {
    private struct Days {
        var entries: [EntryRef]
        var since: String
        var last: [String: EntryRef]
    }

    private struct Named {
        var tracker: TrackerRef
        var device: HealthDeviceEntry?
        var isMood: Bool
        var viewer: UnitsViewer
        var snapshot: TrackerSnapshot
    }

    private struct Figured {
        var tracker: TrackerRef
        var entries: [EntryRef]
        var device: HealthDeviceEntry?
        var parts: PartsState
        var viewer: UnitsViewer
        var locale: Locale
        var day: String
        var moments: [GlanceFigureMoment]
    }

    /// By tracker URI.
    private var days: [String: Days] = [:]
    private var named: [String: Named] = [:]
    private var figured: [String: Figured] = [:]

    /// A tracker's last entry of each day from `since` on.
    func days(of uri: String, _ entries: [EntryRef]?, since: String) -> [String: EntryRef] {
        guard let entries, !entries.isEmpty else { return [:] }
        if let known = days[uri], known.since == since, known.entries == entries { return known.last }
        var last: [String: EntryRef] = [:]
        for entry in entries {
            guard let day = entry.value["date"]?.stringValue, day >= since else { continue }
            last[day] = entry
        }
        days[uri] = Days(entries: entries, since: since, last: last)
        return last
    }

    func snapshot(_ t: TrackerRef, device: HealthDeviceEntry?, isMood: Bool, viewer: UnitsViewer) -> TrackerSnapshot {
        if let known = named[t.uri], known.isMood == isMood, known.viewer == viewer, known.device == device, known.tracker == t {
            return known.snapshot
        }
        let made = TrackerSnapshot(t, device: device, isMood: isMood, viewer: viewer)
        named[t.uri] = Named(tracker: t, device: device, isMood: isMood, viewer: viewer, snapshot: made)
        return made
    }

    /// A tracker's figure from each turn of `day` on (`GlanceFigure.turns`),
    /// made again only when something it is read from is another.
    func figures(of t: TrackerRef, _ entries: [EntryRef], device: HealthDeviceEntry?, parts: PartsState, viewer: UnitsViewer, locale: Locale,
                 day: String, _ make: () -> [GlanceFigureMoment]) -> [GlanceFigureMoment] {
        if let known = figured[t.uri], known.day == day, known.viewer == viewer, known.locale == locale, known.parts == parts,
           known.device == device, known.tracker == t, known.entries == entries {
            return known.moments
        }
        let made = make()
        figured[t.uri] = Figured(tracker: t, entries: entries, device: device, parts: parts, viewer: viewer, locale: locale, day: day, moments: made)
        return made
    }

    /// Forgets what isn't of these trackers: one deleted, or an account left.
    func keep(_ trackers: [TrackerRef]) {
        guard days.count > trackers.count || named.count > trackers.count || figured.count > trackers.count || trackers.isEmpty else { return }
        let uris = Set(trackers.map(\.uri))
        days = days.filter { uris.contains($0.key) }
        named = named.filter { uris.contains($0.key) }
        figured = figured.filter { uris.contains($0.key) }
    }
}
