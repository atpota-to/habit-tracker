// The group suites' fixtures (docs/ios/port/06-utils-social.md §5.0;
// scripts/check-groups.mjs, at 20:20 on Sunday 18 October 2026 in London,
// en-GB): D12's two challenges, D14's November one, and their measured
// twins. A helper, not a suite.

import Foundation
import Testing
@testable import TrackerKit

enum GroupsBench {
    static let cal = FriendsBench.cal
    static let gb = Locale(identifier: "en_GB")
    static let words = DateWords(locale: gb, cal: cal)
    static let NOW = FriendsBench.NOW
    static let NS = FriendsBench.NS
    static let ME = FriendsBench.ME
    static let metric = FriendsBench.metric
    static let imperial = FriendsBench.imperial
    static let engine = GoalEngine(cal: cal, viewer: metric)
    static let GROUP = "at://\(ME)/space/\(NS).group/3grp"

    static func json(_ text: String) -> JSONObject { SocialBench.json(text) }
    static func value(_ text: String) -> ChallengeValue { ChallengeValue(raw: json(text)) }

    static func challenge(_ value: JSONObject, uri: String) -> ChallengeRef {
        RepoRecord(uri: uri, rkey: String(uri.split(separator: "/").last ?? ""), collection: "\(NS).challenge",
                   space: SpaceURI.spaceOf(uri), value: value)
    }

    static let autumn = challenge(json("""
        {"name":"Autumn kilometres","description":"Most km in October.","substrate":"number",
         "goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase"},
         "template":{"inputMethod":"value","unit":"km","scale":1},
         "startDate":"2026-10-01T11:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z","visibility":"public"}
        """), uri: "at://\(ME)/\(NS).challenge/3mwkx7bkl22k2")
    static let reading = challenge(json("""
        {"name":"Read every day","description":"20 minutes a day in October.","substrate":"time",
         "goal":{"type":"streak","cadence":{"frequency":"daily"}},
         "template":{"inputMethod":"clock","categories":["Fiction","Non-fiction"]},
         "startDate":"2026-10-01T11:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z","visibility":"public"}
        """), uri: "at://\(ME)/\(NS).challenge/3mwigqe3t22k2")
    static let november = with(autumn, ["name": "100 km in November", "startDate": "2026-11-01T12:00:00.000Z",
                                        "endDate": "2026-11-30T12:00:00.000Z",
                                        "goal": ["type": "reach", "basis": "value", "aggregation": "sum",
                                                 "direction": "increase", "targetValue": 1000]],
                               uri: "at://did:plc:someone/\(NS).challenge/3nov")

    /// `BASE_KM`: a measured distance as a template stores it.
    static let baseKm: JSONObject = ["inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance"]
    static let measuredAutumn = with(autumn, ["template": .object(baseKm)])
    static let measuredNov = with(november, ["template": .object(baseKm), "goal": [
        "type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 100_000_000,
    ]])

    static func with(_ c: RepoRecord, _ patch: JSONObject, uri: String? = nil) -> RepoRecord {
        var out = SocialBench.with(c, patch)
        if let uri { out.uri = uri }
        return out
    }

    /// The preview's Run, measured and pinned to miles.
    static func measuredRun() throws -> TrackerRef {
        with(try FriendsBench.preview.tracker("Run"),
             ["unit": "m", "scale": 3, "dimension": "distance", "unitOverride": "mi"],
             uri: "at://\(ME)/\(NS).number/mrun")
    }

    /// `workoutOf(rkey, sport)`, some columns changed.
    static func workout(_ rkey: String, _ sport: String, _ columns: [String: JSONObject] = [:],
                        _ extra: JSONObject = [:]) -> TrackerRef {
        var t = SocialBench.workout(rkey, sport, extra.merging(["fields": SocialBench.columns(sport, columns)]) { $1 })
        t.uri = "at://\(ME)/\(NS).dataset/\(rkey)"
        return t
    }
    static let mineRunning = workout("wrun", "run", ["hr": ["visibility": "private"], "distance": ["unitOverride": "mi"]],
                                     ["icon": "🏃"])

    /// Date words without the comma some ICUs put after a weekday.
    static func plain(_ s: String) -> String { s.replacingOccurrences(of: ",", with: "") }
}
