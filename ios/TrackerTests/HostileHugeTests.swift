// SCRATCH (fin-hostile), never committed: one huge field of a stranger's record at a time, on the pages that show it.
import Foundation
import SwiftUI
import Synchronization
import Testing
@testable import TrackerKit
import UIKit
@testable import Tracker

nonisolated struct HugeCase: Sendable {
    let name: String, did: String, nsid: String, rkey: String?, key: String, value: JSONValue, routes: [String]
}

nonisolated enum Huge {
    static let words = JSONValue.string(String(repeating: "lorem ipsum ", count: 75_000))
    static let wide = JSONValue.string(String(repeating: "W", count: 900_000))
    static let lines = JSONValue.string(String(repeating: "\n", count: 900_000))
    static let marks = JSONValue.string("a" + String(repeating: "\u{0301}", count: 400_000))
    static func many(_ v: JSONValue, _ n: Int = 20_000) -> JSONValue { .array(Array(repeating: v, count: n)) }
    static func each(_ n: Int = 20_000, _ v: (Int) -> JSONValue) -> JSONValue { .array((0..<n).map(v)) }
    static let mira = "did:plc:preview7friend7mira", me = "did:plc:preview7harness7fixturez", ana = "did:plc:preview7friend7ana", priya = "did:plc:preview7friend7priya"
    static let run = "/profile/\(mira)/to.atpota.tracker.number/3mqbokdhc22k2", garden = "/profile/\(mira)/to.atpota.tracker.list/3mpv47q5k23k2", sleep = "/profile/\(mira)/to.atpota.tracker.time/3mpijv4ts24k2"
    static let climb = "/profile/\(priya)/to.atpota.tracker.dataset/3mr2t7k2s22k2", project = "/profile/\(mira)/to.atpota.tracker.project/p", game = "/profile/\(mira)/to.atpota.tracker.game/g"
    static let activity = "/activity/\(mira)/5q7elqaim4kic", mine = "/activity/\(me)/5ty7b6uzhdq4q", challenge = "/challenge/\(ana)/3mxqo73htpwk2"
    static let texts: [(String, JSONValue)] = [("words", words), ("wide", wide), ("lines", lines), ("marks", marks)]

    static let cases: [HugeCase] = {
        var out: [HugeCase] = [HugeCase(name: "nothing", did: mira, nsid: "none", rkey: nil, key: "", value: .null,
                                        routes: ["/friends", "/profile/\(mira)", run, run + "/history", activity, mine, "/notifications", challenge, "/friends/groups", climb])]
        for (t, v) in texts {
            out += [
                HugeCase(name: "tracker name \(t)", did: mira, nsid: "number", rkey: nil, key: "name", value: v, routes: ["/friends", "/profile/\(mira)", run, run + "/history", activity]),
                HugeCase(name: "tracker description \(t)", did: mira, nsid: "number", rkey: nil, key: "description", value: v, routes: ["/profile/\(mira)", run]),
                HugeCase(name: "tracker unit \(t)", did: mira, nsid: "number", rkey: nil, key: "unit", value: v, routes: ["/friends", "/profile/\(mira)", run, activity]),
                HugeCase(name: "note \(t)", did: mira, nsid: "entry", rkey: nil, key: "note", value: v, routes: ["/friends", run + "/history", activity, garden]),
                HugeCase(name: "display name \(t)", did: mira, nsid: "profile", rkey: nil, key: "displayName", value: v, routes: ["/profile/\(mira)", "/friends", mine]),
                HugeCase(name: "bio \(t)", did: mira, nsid: "profile", rkey: nil, key: "description", value: v, routes: ["/profile/\(mira)"]),
                HugeCase(name: "reply \(t)", did: mira, nsid: "comment", rkey: nil, key: "text", value: v, routes: [mine, "/notifications", "/friends"]),
                HugeCase(name: "challenge name \(t)", did: ana, nsid: "challenge", rkey: nil, key: "name", value: v, routes: [challenge, "/friends/groups", "/notifications"]),
                HugeCase(name: "challenge description \(t)", did: ana, nsid: "challenge", rkey: nil, key: "description", value: v, routes: [challenge]),
            ]
        }
        let metric: (Int) -> JSONValue = { ["key": .string("m\($0)"), "label": .string("Metric \($0)"), "basis": "value", "aggregation": "sum", "period": "all"] }
        let field: (Int) -> JSONValue = { ["key": .string("f\($0)"), "label": .string("Field \($0)"), "type": "number"] }
        let cell: (Int) -> JSONValue = { ["key": .string("f\($0)"), "value": .int($0)] }
        let photo: JSONValue = ["alt": "A photo", "image": ["$type": "blob", "ref": ["$link": "bafkreib2rxk3rybk3aobmv5cjuql3bm2twh4jo5uxgf5kpqcsgz7soitae"], "mimeType": "image/jpeg", "size": 1000]]
        out += [
            HugeCase(name: "metrics", did: mira, nsid: "number", rkey: nil, key: "metrics", value: each(20_000, metric), routes: ["/profile/\(mira)", run]),
            HugeCase(name: "checkpoints", did: mira, nsid: "number", rkey: nil, key: "goal", value: ["type": "reach", "aggregation": "sum", "targetValue": 100_000, "startDate": "2026-01-01T12:00:00.000Z", "deadline": "2026-12-31T12:00:00.000Z", "checkpoints": each(20_000) { ["value": .int($0), "date": "2026-06-01T12:00:00.000Z", "label": "x"] }], routes: ["/profile/\(mira)", run]),
            HugeCase(name: "vocabulary", did: mira, nsid: "list", rkey: nil, key: "vocabulary", value: each { .string("Word \($0)") }, routes: [garden]),
            HugeCase(name: "categories", did: mira, nsid: "time", rkey: nil, key: "categories", value: each { .string("Word \($0)") }, routes: [sleep]),
            HugeCase(name: "columns", did: priya, nsid: "dataset", rkey: nil, key: "fields", value: each(20_000, field), routes: ["/profile/\(priya)", climb, climb + "/history", "/friends"]),
            HugeCase(name: "totals", did: priya, nsid: "dataset", rkey: nil, key: "rollups", value: each { ["key": .string("r\($0)"), "label": "Total", "expr": "a * b"] }, routes: ["/profile/\(priya)", climb, climb + "/history", "/friends"]),
            HugeCase(name: "cells", did: priya, nsid: "entry", rkey: nil, key: "fields", value: each(5_000, cell), routes: ["/profile/\(priya)", climb, climb + "/history", "/friends"]),
            HugeCase(name: "photos", did: mira, nsid: "entry", rkey: "5q7elqaim4kic", key: "images", value: many(photo), routes: ["/friends", run + "/history", activity]),
            HugeCase(name: "rounds", did: mira, nsid: "entry", rkey: "5q7elqaim4kic", key: "rounds", value: each { ["index": .int($0), "fields": [["key": "n20", "value": 1]]] }, routes: ["/friends", activity]),
            HugeCase(name: "answered", did: mira, nsid: "checkin", rkey: nil, key: "answered", value: each { .string("at://\(mira)/to.atpota.tracker.number/a\($0)") }, routes: ["/friends", "/profile/\(mira)/checkins"]),
            HugeCase(name: "check-ins", did: mira, nsid: "checkins", rkey: nil, key: "checkins", value: each { ["id": .string("c\($0)"), "name": "Evening", "trackers": .array([.string("at://\(mira)/to.atpota.tracker.number/3mqbokdhc22k2")]), "schedule": ["kind": "anytime"]] }, routes: ["/friends", "/profile/\(mira)/checkins", "/profile/\(mira)"]),
            HugeCase(name: "template columns", did: ana, nsid: "challenge", rkey: nil, key: "template", value: ["inputMethod": "form", "fields": each(20_000, field)], routes: [challenge]),
            HugeCase(name: "allowlist", did: ana, nsid: "challenge", rkey: nil, key: "allowlist", value: each { .string("did:plc:p\($0)") }, routes: [challenge, "/friends/groups"]),
            HugeCase(name: "steps", did: mira, nsid: "project", rkey: "p", key: "", value: ["$type": "to.atpota.tracker.project", "name": "Shed", "visibility": "public", "createdAt": "2026-09-01T08:00:00.000Z", "milestones": each { ["id": .string("s\($0)"), "title": .string("Step \($0)"), "done": .bool($0 % 2 == 0)] }], routes: ["/profile/\(mira)", project]),
            HugeCase(name: "round columns", did: mira, nsid: "game", rkey: "g", key: "", value: ["$type": "to.atpota.tracker.game", "name": "Darts", "visibility": "public", "inputMethod": "scorecard", "format": "versus", "resultMode": "derived", "createdAt": "2026-09-01T08:00:00.000Z", "roundFields": each(20_000, field)], routes: ["/profile/\(mira)", game]),
        ]
        return out
    }()

    static func change(_ data: Data, _ c: HugeCase) throws -> Data {
        guard case .object(var file) = try TrackerJSON.decode(data), case .array(var repos)? = file["repos"] else { return data }
        for i in repos.indices where repos[i].objectValue?["did"]?.stringValue == c.did {
            guard case .object(var repo) = repos[i], case .array(var cols)? = repo["collections"] else { continue }
            if c.key.isEmpty, c.nsid != "none" {
                cols.append(["nsid": .string("to.atpota.tracker.\(c.nsid)"), "rows": [[.string(c.rkey ?? "a"), c.value]]])
            }
            for k in cols.indices where !c.key.isEmpty && cols[k].objectValue?["nsid"]?.stringValue == "to.atpota.tracker.\(c.nsid)" {
                guard case .object(var col) = cols[k], case .array(var rows)? = col["rows"] else { continue }
                // A text on every row but only forty of the longest lists.
                for j in rows.indices.prefix(c.nsid == "entry" ? 40 : 4) {
                    guard case .array(var row) = rows[j], case .object(var value)? = row.dropFirst().first, c.rkey == nil || row[0].stringValue == c.rkey else { continue }
                    value[c.key] = c.value
                    row[1] = .object(value)
                    rows[j] = .array(row)
                }
                col["rows"] = .array(rows)
                cols[k] = .object(col)
            }
            repo["collections"] = .array(cols)
            repos[i] = .object(repo)
        }
        file["repos"] = .array(repos)
        return try TrackerJSON.encode(.object(file))
    }
}

@MainActor @Suite(.serialized) struct HostileHugeTests {
    @Test(.enabled(if: HostileFuzzTests.env["FUZZ_FROM"] != nil)) func huge() async throws {
        let env = HostileFuzzTests.env, from = Int(env["FUZZ_FROM"] ?? "") ?? 0
        let watch = Watch(env["FUZZ_LOG"] ?? "")
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let end = Date().addingTimeInterval(Double(env["FUZZ_SECONDS"] ?? "") ?? 300)
        UIView.setAnimationsEnabled(false)
        for (i, c) in Huge.cases.enumerated() where i >= from && Date() < end {
            watch.enter("\(i) world \(c.name)")
            let world = try PreviewWorld(PreviewArguments("default", social: true, unread: true), timeZone: TimeZone(identifier: "Europe/London")!) { name in
                let data = try Data(contentsOf: Bundle.main.url(forResource: name, withExtension: nil)!)
                return name == "fixture-people.json" ? try Huge.change(data, c) : data
            }
            let container = AppContainer.preview(world)
            container.kv.setString("all", forKey: FriendsScope.key)
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
            window.isHidden = false
            Task { await container.start() }
            for _ in 0..<200 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(25)) }
            var said = ["\(i) \(c.name):"]
            for route in c.routes {
                watch.enter("\(i) \(route)")
                container.router.open(address: route)
                try await Task.sleep(for: .milliseconds(1500))
                for scroll in HostileFuzzTests.scrolls(window) {
                    let bottom = scroll.contentSize.height - scroll.bounds.height
                    guard bottom > 0, bottom.isFinite else { continue }
                    scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: min(bottom, 600)), animated: false)
                    try await Task.sleep(for: .milliseconds(100))
                }
                let tall = HostileFuzzTests.scrolls(window).map(\.contentSize.height).max() ?? 0
                if let dir = env["FUZZ_PICS"], i == 0 || i % 9 == 1 || i > 36 {
                    let picture = UIGraphicsImageRenderer(bounds: window.bounds).jpegData(withCompressionQuality: 0.5) { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
                    try? picture.write(to: URL(filePath: "\(dir)/\(i)-\(c.routes.firstIndex(of: route)!).jpg"))
                }
                said.append("h\(Int(tall)) \(route.split(separator: "/").suffix(2).joined(separator: "/")) \(String(format: "%.2f", watch.state.withLock { $0.worst }))")
            }
            watch.say("TOOK " + said.joined(separator: " | "))
            window.isHidden = true
            window.rootViewController = nil
            try await Task.sleep(for: .milliseconds(30))
        }
        watch.say("DONE")
    }
}
