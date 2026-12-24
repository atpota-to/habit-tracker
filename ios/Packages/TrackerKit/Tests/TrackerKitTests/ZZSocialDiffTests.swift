// SCRATCH (k29-social): plays the hook rig's cases through the models. Never committed.
import Foundation
import Synchronization
import Testing
@testable import TrackerKit

private func s(_ x: String?) -> JSONValue { .string(x ?? "") }
private func n(_ x: Int?) -> JSONValue { x.map(JSONValue.int) ?? .null }
private func b(_ x: Bool) -> JSONValue { .bool(x) }
private func n3(_ x: Double?) -> JSONValue { x.map { .int(Int(($0 * 1000 + 0.5).rounded(.down))) } ?? .null }
private func l(_ x: [JSONValue]) -> JSONValue { .array(x) }

@MainActor private struct Play {
    var act: (String, JSONObject) -> Void = { _, _ in }
    var say: () -> JSONObject
    var start: () -> Void
    var stop: () -> Void
}

/// Your own host behind the same weather as the rest of the network.
private final class Weather: RepoAgent {
    let repo: FakeRepoAgent, isDown = Mutex(false)
    var did: String { repo.did }
    init(_ repo: FakeRepoAgent) { self.repo = repo }
    private func check() throws { if isDown.withLock({ $0 }) { throw URLError(.notConnectedToInternet) } }
    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue { try check(); return try await repo.query(nsid, params: params, atprotoProxy: atprotoProxy) }
    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON { try check(); return try await repo.queryOrdered(nsid, params: params, atprotoProxy: atprotoProxy) }
    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue { try check(); return try await repo.procedure(nsid, input: input) }
    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue { try check(); return try await repo.uploadBlob(bytes, encoding: encoding) }
}

@MainActor struct ZZSocialDiffTests {
    static let tables = ["likes": "like", "x": ""]

    static func row(_ v: JSONValue) -> RepoRecord {
        let o = v.objectValue ?? [:]
        return RepoRecord(uri: o["uri"]?.stringValue ?? "", rkey: o["rkey"]?.stringValue ?? "", cid: "bafy", collection: o["collection"]?.stringValue ?? "",
                          space: o["space"]?.stringValue, value: o["value"]?.objectValue ?? [:])
    }
    static func rows(_ v: JSONValue?) -> [RepoRecord] { (v?.arrayValue ?? []).map(row) }

    static func patch(_ store: TrackerStore, _ key: String, _ v: JSONValue) {
        switch key {
        case "follows": store.follows = rows(v)
        case "blocks": store.blocks = rows(v)
        case "likes": store.likes = rows(v)
        case "challenges": store.challenges = rows(v)
        case "participations": store.participations = rows(v)
        case "trackers": store.trackers = rows(v)
        case "entries": store.entriesByTracker = (v.objectValue ?? [:]).mapValues { rows($0) }
        case "progress": store.progress = row(v)
        case "load":
            let now = Date(timeIntervalSince1970: 1_792_351_200)
            switch v.stringValue {
            case "wait": (store.status, store.loadedAt, store.settledAt) = (.loading, nil, nil)
            case "partial": (store.status, store.loadedAt, store.settledAt) = (.ready, nil, now)
            case "error": (store.status, store.loadedAt, store.settledAt) = (.error, nil, now)
            default: (store.status, store.loadedAt, store.settledAt) = (.ready, now, now)
            }
        default: break
        }
    }

    private func group(_ g: GroupRow) -> JSONValue {
        l([s(g.uri), s(g.name), b(g.mine), n(g.members), s(g.challenge?.uri), l(g.challenges.map { s($0.uri) }), s(g.challengesState.rawValue)])
    }

    private func make(_ kind: String, _ social: SocialWorld, _ weather: Weather, _ args: JSONObject) -> Play {
        let x = social.services
        let services = SocialServices(feed: x.feed, levels: x.levels, levelCache: x.levelCache, challenges: x.challenges, discovery: x.discovery, friends: x.friends,
                                      bsky: x.bsky, referrals: x.referrals, supporters: x.supporters, spaces: x.spaces, identity: x.identity, images: x.images, agent: { _ in weather })
        let was = social.cx
        let cx = SocialContext(store: was.store, spaces: was.spaces, sync: was.sync, toasts: was.toasts, appView: was.appView, caches: was.caches, services: services, clock: was.clock, me: was.me, timers: was.timers)
        switch kind {
        case "thread":
            let it = args["item"]!.objectValue!
            var item = FeedItem(id: it["id"]!.stringValue!, type: .entry, actorDid: it["actorDid"]!.stringValue!)
            item.uri = it["uri"]!.stringValue
            item.engagement = it["engagement"]?.stringValue
            item.live = it["live"] == .bool(true)
            let m = ThreadModel(cx, uri: item.uri!, item: item)
            return Play(act: { op, _ in if op == "like" { m.toggleLike() } else if op == "retry" { m.retry() } }, say: {
                let g = m.gate
                return ["al": b(g.allowed), "rd": b(g.ready), "rs": s(g.reason), "md": s(g.mode), "me": b(g.isMine), "lk": b(m.isLiked), "n": .int(m.likeCount),
                        "cs": l(m.replies.map { l([s($0.uri), s($0.did), s($0.handle), s($0.text)]) }), "ld": b(m.isLoaded), "fd": b(m.hasFound), "fl": b(m.hasFailed), "on": b(m.wasReadOnline)]
            }, start: { m.start() }, stop: { m.stop() })
        case "discover":
            let m = DiscoverModel(cx)
            return Play(act: { op, step in
                if op == "retry" { m.retry() } else if op == "more" { m.loadMore() } else if op == "args" {
                    let a = step["args"]!.objectValue!
                    if let v = a["kind"]?.stringValue { m.kind = v }
                    if let v = a["search"]?.stringValue { m.search = v }
                    if let v = a["sort"]?.stringValue { m.sort = DiscoverySort(rawValue: v)! }
                }
            }, say: {
                let st = switch m.status { case .dark: "dark"; case .offline: "offline"; case .loading: "loading"; case .ready: "ready"; case .failed: "error" }
                return ["st": s(st), "it": l(m.items.map { s($0.uri) }), "hm": b(m.hasMore), "lm": b(m.isLoadingMore), "se": b(m.isSearching)]
            }, start: { m.start() }, stop: { m.stop() })
        case "board":
            let m = ChallengeBoardModel(cx, challenge: Self.row(args["challenge"]!))
            return Play(act: { op, step in
                if op == "retry" { m.retry() } else if op == "args" { m.isActive = step["args"]!.objectValue!["active"] == .bool(true) }
            }, say: {
                let x = m.board
                return ["k": s(x.kind.rawValue), "r": l(x.ranked.map { l([s($0.did), s($0.name), .int($0.rank), n3($0.current), b($0.you)]) }), "ld": b(x.loading), "fl": b(x.failed),
                        "ms": x.measure.map { s($0.rawValue) } ?? .null, "an": b(x.answered), "st": n3(x.status?.current), "mt": x.status?.met.map(b) ?? .null]
            }, start: { m.start() }, stop: { m.stop() })
        case "leaderboard":
            let m = LeaderboardModel(cx)
            return Play(act: { op, _ in if op == "retry" { Task { await m.refresh() } } else if op == "more", m.hasMore { m.showMore() } }, say: {
                ["r": l(m.rows.map { l([.int($0.rank), s($0.did), .int($0.xp), .int($0.level), s($0.title), s($0.flair), s($0.name), s($0.handle), s($0.avatar), b($0.you)]) }),
                 "ld": b(m.isLoading), "se": b(m.isSettled), "fl": b(m.hasFailed), "hm": b(m.hasMore)]
            }, start: { m.start() }, stop: { m.stop() })
        case "leveling":
            let m = LevelingModel(cx)
            return Play(say: {
                let x = m.summary
                return ["xp": .int(x.xp), "lv": .int(x.level), "ti": s(x.title), "so": s(m.source == .local ? "local" : "appview"), "rf": .int(m.referrals), "ea": l(x.earnedIds.map(s)),
                        "eq": s(m.equippedBadge), "cl": n(m.claimedLevel), "hp": b(m.hasProgressRecord), "src": l(x.sources.map { l([s($0.key), .int($0.count), .int($0.xp)]) })]
            }, start: { m.start() }, stop: { m.stop() })
        case "you":
            let m = YouFollowsModel(cx)
            return Play(say: { ["a": l([s(m.followers.figure), s(m.followers.noun)]), "b": l([s(m.following.figure), s(m.following.noun)])] }, start: { m.start() }, stop: { m.stop() })
        case "list":
            let m = ChallengeListModel(cx)
            return Play(say: {
                ["it": l(m.items.map { i in
                    let st = switch i.state { case .ready: "ready"; case .loading: "loading"; case .missing: "missing"; case .unreachable: "unreachable" }
                    return l([s(i.uri), s(st), b(i.mine), s(i.participation?.uri), s(i.tracker?.uri), s(i.challenge?.value["name"]?.stringValue)])
                }), "ld": b(m.isLoading)]
            }, start: { m.start() }, stop: { m.stop() })
        case "profile":
            let m = ProfileModel(cx, did: args["did"]!.stringValue!, tab: ProfileTab(rawValue: args["tab"]!.stringValue!)!)
            return Play(act: { op, _ in if op == "retry" { m.retry() } else if op == "more" { m.loadOlder() } }, say: {
                let x = m.blocks, f = m.failed
                var week: JSONObject = [:]
                for kind in ["number", "time", "list", "dataset"] { for i in 0 ..< 3 {
                    let uri = "at://\(m.did)/to.atpota.tracker.\(kind)/t\(i)"
                    let es = m.entries(for: DiscoveryRow(row: ["uri": .string(uri), "did": .string(m.did), "kind": .string(kind)])!)
                    if !es.isEmpty { week[uri] = l(es.map { s($0.value["date"]?.stringValue) }) }
                } }
                return ["nm": s(m.profile.displayName), "h": s(m.handle), "ds": s(m.profile.description), "b": l([b(x.iBlocked), b(x.theyBlocked), b(x.open), b(x.held), b(x.failed)]),
                        "ld": b(m.isLoading), "fc": .int(m.followerCount), "gc": .int(m.followingCount), "kn": l([b(m.knowsFollowers), b(m.knowsFollowing)]), "sp": b(m.isSupporter),
                        "fd": l(m.feed.map { s($0.id) }), "mo": b(m.hasOlder), "of": b(m.hasOlderFailed), "tr": l(m.publicTrackers.map { s($0.uri) }),
                        "fl": l([b(f.counts), b(f.feed), b(f.trackers), b(f.people)]), "lv": n(m.level?.xp), "ll": b(m.isLevelLoading), "lf": b(m.hasLevelFailed),
                        "wk": .object(week), "wp": b(m.isWeekPartial)]
            }, start: { m.start() }, stop: { m.stop() })
        case "feed":
            let m = FriendsFeedModel(cx, scope: .init(rawValue: args["scope"]!.stringValue!)!)
            return Play(act: { op, step in
                if op == "retry" { Task { await m.refresh() } } else if op == "more", m.hasMore { m.loadMore() } else if op == "args" {
                    m.scope = .init(rawValue: step["args"]!.objectValue!["scope"]!.stringValue!)!
                }
            }, say: {
                ["c": l(m.cards.map { c in l([s(c.id), b(c.gate.allowed), s(c.gate.reason), b(c.gate.needsEdge), l(c.card.items.map { s($0.id) }), n(c.card.lead.likeCount), s(c.card.actorName)]) }),
                 "st": b(m.isSettled), "rf": b(m.isRefreshing), "lm": b(m.isLoadingMore), "mf": b(m.hasOlderFailed), "hm": b(m.hasMore), "nn": b(m.isSettled && m.moreNeedsNet), "fc": .int(m.scope == .following ? m.followingCount : 0),
                 "ow": b(m.isOwnOnly), "fl": b(m.hasFailed), "lv": b(m.isLive)]
            }, start: { m.start() }, stop: { m.stop() })
        case "notes":
            let m = ChallengeNotesModel(cx, uri: args["challenge"]!.objectValue!["uri"]!.stringValue!)
            return Play(act: { op, step in if op == "retry" { m.retry() } else if op == "post" { m.post(step["text"]!.stringValue!) } }, say: {
                ["ns": l(m.notes.map { l([s($0.did), s($0.text), b($0.mine), s($0.createdAt)]) }), "ld": b(m.isLoading), "pa": b(m.isPartial), "fl": b(m.hasFailed)]
            }, start: { m.start() }, stop: { m.stop() })
        case "home":
            let m = HomeFriendsModel(cx)
            return Play(act: { op, _ in if op == "retry" { Task { await m.retry() } } }, say: {
                return ["fo": .int(m.followingCount), "ld": b(m.isLoading), "lv": b(m.isLive), "fl": b(m.hasFailed)]
            }, start: { m.start() }, stop: { m.stop() })
        case "item":
            let m = ActivityItemModel(cx, did: args["did"]!.stringValue!, rkey: "one")
            return Play(act: { op, _ in if op == "retry" { m.retry() } }, say: {
                let i = m.item.map { i in l([s(i.name), s(i.actorName), s(i.actorHandle), i.value.map { .int(Int($0)) } ?? .null, s(i.engagement), s(i.trackerUri), s(i.date)]) }
                return ["u": s(m.uri), "i": i ?? .null, "ld": b(m.isLoading), "fl": b(m.hasFailed)]
            }, start: { m.start() }, stop: { m.stop() })
        case "groups":
            let m = GroupRowsModel(cx)
            return Play(say: { ["gs": l(m.groups.sorted { $0.uri < $1.uri }.map(group)), "su": b(m.isSupported)] }, start: { m.start() }, stop: { m.stop() })
        case "group":
            let m = GroupModel(cx, uri: args["uri"]!.stringValue!)
            return Play(act: { op, _ in if op == "retry" { m.retry() } }, say: { ["g": m.group.map(group) ?? .null, "ml": b(m.hasReadMembers)] },
                        start: { m.start() }, stop: { m.stop() })
        case "strip":
            let m = FriendsGroupsModel(cx)
            return Play(say: {
                let own = switch m.own { case .known: "known"; case .wait: "wait"; case .offline: "offline"; case .failed: "failed" }
                return ["es": l(m.entries.map { l([s($0.uri), s($0.name), b($0.joined), s($0.when), s($0.kind)]) }),
                        "gs": l(m.groups.sorted { $0.uri < $1.uri }.map { l([s($0.uri), s($0.name), b($0.mine), n($0.members)]) }),
                        "ft": m.featured.map { l([s($0.uri), n($0.people), s($0.including)]) } ?? .null, "ow": s(own)]
            }, start: { m.start() }, stop: { m.stop() })
        case "open":
            let m = ChallengeDiscoveryModel(cx, exclude: (args["exclude"]?.arrayValue ?? []).compactMap(\.stringValue))
            return Play(act: { op, step in if op == "args" { m.exclude = (step["args"]!.objectValue!["exclude"]?.arrayValue ?? []).compactMap(\.stringValue) } }, say: {
                ["it": l(m.items.map { l([s($0.uri), s($0.value["name"]?.stringValue), .int($0.joined)]) }), "ld": b(m.isLoading), "an": b(m.hasAnswered), "fl": b(m.hasFailed)]
            }, start: { m.start() }, stop: { m.stop() })
        case "actor":
            let m = ActorSearchModel(cx, limit: args["limit"]!.intValue!, minLength: args["min"]!.intValue!)
            var exclude = Set((args["exclude"]?.arrayValue ?? []).compactMap(\.stringValue))
            return Play(act: { op, step in
                if op == "retry" { m.retry() } else if op == "args" {
                    let a = step["args"]!.objectValue!
                    if let q = a["q"]?.stringValue { m.type(q) }
                    if let e = a["exclude"]?.arrayValue { exclude = Set(e.compactMap(\.stringValue)) }
                }
            }, say: {
                ["r": l(m.search.results(excluding: exclude).map { l([s($0.did), s($0.handle), s($0.displayName), s($0.avatar)]) }), "ld": b(m.search.loading), "se": b(m.search.settled), "fl": b(m.search.failed)]
            }, start: { m.type(args["q"]!.stringValue!) }, stop: {})
        case "streak":
            var did = args["did"]!.stringValue!, active = args["active"] == .bool(true)
            let streaks = cx.caches.peopleStreaks
            func read() { if active { let did = did; Task { await streaks.read(did) } } }
            return Play(act: { op, step in
                guard op == "args" else { return }
                let a = step["args"]!.objectValue!, was = (did, active)
                if let v = a["did"]?.stringValue { did = v }
                if let v = a["active"] { active = v == .bool(true) }
                if was != (did, active) { read() }
            }, say: { ["s": (active ? streaks.streak(of: did) : nil).map { l([.int($0.length), s($0.unit.rawValue)]) } ?? .null] }, start: { read() }, stop: {})
        default: fatalError(kind)
        }
    }

    @Test func cases() async throws {
        guard let path = ProcessInfo.processInfo.environment["SOCIAL_DIFF"] else { return }
        var ran: [String: (Int, Int)] = [:], bad = 0
        for line in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") {
            let c = try JSONDecoder().decode(JSONValue.self, from: Data(line.utf8)).objectValue!
            let kind = c["kind"]!.stringValue!, id = c["id"]!.stringValue!
            let social = try await SocialWorld()
            for (table, rows) in c["tables"]!.objectValue! { social.net.rows(table, rows.arrayValue!) }
            let people = c["profiles"]!.objectValue!
            social.net.answer("app.bsky.actor.getProfiles") { r in
                let items = URLComponents(url: r.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                return ["profiles": .array(items.filter { $0.name == "actors" }.compactMap { people[$0.value ?? ""] })]
            }
            social.net.answer("app.bsky.actor.searchActorsTypeahead") { r in
                let q = SocialWorld.Net.query(r), w = (q["q"] ?? "").lowercased()
                let found = people.keys.sorted().compactMap { people[$0]?.objectValue }.filter { p in
                    [p["handle"], p["displayName"]].contains { ($0?.stringValue ?? "").lowercased().contains(w) }
                }
                return ["actors": .array(found.prefix(Int(q["limit"] ?? "") ?? 8).map(JSONValue.object))]
            }
            for (key, value) in c["records"]!.objectValue! {
                let at = key.split(separator: "/").map(String.init)
                social.net.put(at[0], TrackerCollection(nsid: at[1])!, at[2], value.objectValue)
            }
            await social.world.signIn()
            let weather = Weather(social.repo)
            for (key, value) in c["records"]!.objectValue! where key.hasPrefix(StoreVectors.me) {
                let at = key.split(separator: "/").map(String.init)
                social.repo.put(at[1], at[2], value.objectValue!)
            }
            for (key, v) in c["store"]!.objectValue! where key != "load" { Self.patch(social.store, key, v) }
            if let groups = c["groups"]?.arrayValue {
                for g in groups.compactMap(\.objectValue) { social.repo.has(space: g["uri"]!.stringValue!, members: g["members"]!.arrayValue!.compactMap(\.stringValue)) }
                social.net.spaces(c["spaces"]!.arrayValue!)
                await social.startSpaces()
                // The store read the account again: what the case holds stands.
                for (key, v) in c["store"]!.objectValue! where key != "load" { Self.patch(social.store, key, v) }
            }
            Self.patch(social.store, "load", c["store"]!.objectValue!["load"]!)
            let play = make(kind, social, weather, c["args"]!.objectValue!)
            var failing: [String] = [], weekLost = false, steps = 0, isOffline = false
            for (i, step) in c["steps"]!.arrayValue!.enumerated() {
                let step = step.objectValue!, op = step["op"]!.stringValue!
                if let v = step["v"], op == "online" { isOffline = v == .bool(false) }
                let listing = "com.atproto.repo.listRecords"
                let fails = op == "fail" ? step["names"]!.arrayValue!.contains(.string(listing)) : false
                weather.isDown.withLock { $0 = isOffline || fails || op != "mend" && failing.contains(listing) }
                switch op {
                case "start": play.start()
                case "online":
                    if step["v"] == .bool(false) { weekLost = true }
                    await social.set(online: step["v"] == .bool(true))
                case "fail": for name in step["names"]!.arrayValue! { failing.append(name.stringValue!); social.net.fail(name.stringValue!); weekLost = true }
                case "mend": for name in failing { social.net.mend(name) }; failing = []
                case "store": Self.patch(social.store, step["key"]!.stringValue!, step["list"]!)
                case "levels": social.net.rows("trackerapp_levels", [["did": .string(StoreVectors.me), "handle": .null, "xp": step["xp"]!, "equipped_badge": ""]])
                case "load": Self.patch(social.store, "load", step["v"]!)
                case "tick":
                    let ms = step["ms"]!.intValue!
                    social.world.timers.advance(ms: ms)
                default: play.act(op, step)
                }
                await social.settle()
                steps += 1
                let got = play.say(), want = c["out"]!.arrayValue![i].objectValue!
                let keys = got.keys.filter { got[$0] != want[$0] && !(weekLost && ($0 == "wk" || $0 == "wp")) }.sorted()
                if !keys.isEmpty, step["loose"] == nil {
                    bad += 1
                    let ops = c["steps"]!.arrayValue!.prefix(i + 1).map { o in
                        let o = o.objectValue!
                        return (o["op"]?.stringValue ?? "") + (o["v"].map { "=\($0 == .bool(true))" } ?? "") + (o["names"]?.arrayValue.map { "=" + $0.compactMap(\.stringValue).joined() } ?? "") + (o["key"]?.stringValue.map { "=" + $0 } ?? "") + (o["args"]?.objectValue.map { "=\($0.keys.sorted())\($0.values.compactMap(\.stringValue))" } ?? "")
                    }
                    if bad < 60 { print("DIFF \(id) step \(i) \(ops)") }
                    for k in keys where bad < 60 { print("  \(k) got  \(Self.text(got[k]))"); print("  \(k) want \(Self.text(want[k]))") }
                    break
                }
            }
            play.stop()
            ran[kind, default: (0, 0)].0 += 1
            ran[kind, default: (0, 0)].1 += steps
        }
        for (kind, n) in ran.sorted(by: { $0.key < $1.key }) { print("RAN \(kind) \(n.0) cases \(n.1) steps") }
        print("BAD \(bad)")
    }

    static func text(_ v: JSONValue?) -> String {
        guard let v, let d = try? JSONEncoder().encode(v) else { return "-" }
        return String(String(decoding: d, as: UTF8.self).prefix(700))
    }
}
