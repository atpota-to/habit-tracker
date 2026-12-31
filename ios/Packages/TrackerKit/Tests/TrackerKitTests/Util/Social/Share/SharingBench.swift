// The sharing suites' account (docs/ios/port/06-utils-social.md §5.0, §5.17;
// scripts/check-sharing.mjs): Alex Rivera's week with its boards, in London at
// 20:20 on Sunday 18 October 2026, en-GB. A helper, not a suite.

import Foundation
import Testing
@testable import TrackerKit

enum SharingBench {
    typealias F = FriendsBench
    static let cal = F.cal, NOW = F.NOW, NS = F.NS, ME = F.ME
    static let gb = Locale(identifier: "en_GB"), us = Locale(identifier: "en_US")
    static let metric = F.metric, imperial = F.imperial
    /// check-sharing sets no reader: the device's units, and nobody's pin.
    static let session = ShareSession(did: ME, handle: "alexrivera.bsky.social")
    /// `/s?…` and `/api/og?…`: a build that names no origin (C-35).
    static let links = AppLinks(origin: nil)
    static let MIRA = "did:plc:mira7okafor7fixturez"
    static let SPACE = F.PERSONAL
    static let tagline = "Track anything in your life, alone or with friends."
    static let yours = "Your records stay in your own account, not in the app."

    static let pulse = F.record("number", "p1", space: SPACE, ["name": "Resting pulse", "visibility": "public"])

    /// The `dashboards` variant's snapshot, read once.
    static let account: Account = try! Account()

    struct Account: Sendable {
        var trackers: [TrackerRef]
        var entries: [String: [EntryRef]]
        var dashboards: [DashboardRef]
        var widgets: [WidgetRef]
        var challenges: [ChallengeRef]

        init() throws {
            let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json"))
            let variant = file.objectValue?["variants"]?.objectValue?["dashboards"]?.objectValue
            let snapshot = try #require(variant?["snapshot"]?.objectValue)
            func list(_ key: String) throws -> [RepoRecord] { try #require(snapshot[key]?.arrayValue).map(SharingBench.read) }
            trackers = try list("trackers")
            dashboards = try list("dashboards")
            widgets = try list("widgets")
            challenges = try list("challenges")
            entries = try #require(snapshot["entriesByTracker"]?.objectValue).mapValues { try ($0.arrayValue ?? []).map(SharingBench.read) }
        }

        func tracker(_ name: String) throws -> TrackerRef { try #require(trackers.first { $0.value["name"] == .string(name) }) }
        func entries(_ name: String) throws -> [EntryRef] { entries[try tracker(name).uri] ?? [] }
        var weekly: DashboardRef { dashboards.first { $0.value["title"] == "Weekly review" }! }
        /// The weekly board's chart of a tracker.
        func chart(_ name: String) throws -> WidgetRef {
            let t = try tracker(name)
            return try #require(widgets.first { $0.value["dashboard"] == .string(weekly.uri) && $0.value["tracker"] == .string(t.uri) })
        }
    }

    static func read(_ v: JSONValue) throws -> RepoRecord {
        let o = try #require(v.objectValue), uri = try #require(o["uri"]?.stringValue)
        return RepoRecord(uri: uri, rkey: try #require(o["rkey"]?.stringValue), collection: String(uri.split(separator: "/")[2]),
                          value: try #require(o["value"]?.objectValue))
    }

    /// A link's parameters.
    static func params(_ link: String) -> [String: String] {
        let query = link.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
        return Dictionary(FormURLEncoding.decodeForm(query)) { first, _ in first }
    }

    /// Every string a payload carries into a post or its card.
    static func words(_ p: SharePayload?) -> String {
        [p?.message, p?.embed?.title, p?.embed?.description].compactMap(\.self).joined(separator: "\n")
    }

    /// The post, its card, its link and its picture's address, as people read them.
    static func everything(_ p: SharePayload?) -> String {
        let addresses = [p?.link, p?.ogImageUrl].compactMap(\.self).flatMap { params($0).map { "\($0.key)=\($0.value)" } }
        return ([words(p), p?.subject ?? "", p?.trackerUri ?? ""] + (p?.omitted ?? []) + addresses).joined(separator: "\n")
    }

    /// `withCols(tracker, visibility by key, extra)`.
    static func columns(_ t: TrackerRef, _ visibility: [String: String] = [:], _ extra: JSONObject = [:]) -> TrackerRef {
        var out = t
        out.value.merge(extra) { $1 }
        out.value["fields"] = .array((t.value["fields"]?.arrayValue ?? []).map { field in
            guard var f = field.objectValue, let own = f["key"]?.stringValue.flatMap({ visibility[$0] }) else { return field }
            f["visibility"] = .string(own)
            return .object(f)
        })
        return out
    }

    /// The owner's row once `keys` went private: their values in its part, joined.
    static func parted(_ e: EntryRef, _ t: TrackerRef, _ keys: Set<String>) throws -> EntryRef {
        let own = (e.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
        let held = own.filter { keys.contains($0["key"]?.stringValue ?? "") }
        guard !held.isEmpty else { return e }
        var entry = e
        entry.value["fields"] = F.fields(own.filter { !keys.contains($0["key"]?.stringValue ?? "") })
        return try F.joined(entry, t, fields: held)
    }

    /// A form's rows of its last day.
    static func lastDay(_ rows: [EntryRef]) -> [EntryRef] {
        let day = rows.compactMap { $0.value["date"]?.stringValue }.max()
        return rows.filter { $0.value["date"]?.stringValue == day }
    }
}
