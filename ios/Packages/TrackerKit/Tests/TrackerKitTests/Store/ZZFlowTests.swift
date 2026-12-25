// SCRATCH (fin-parity), never committed: the web harness's flows, made on the Mac through the store and the models.
import Foundation
import Testing
@testable import TrackerKit

@Suite(.serialized) @MainActor struct ZZFlowTests {
    typealias Do = @MainActor (PreviewRun, SocialContext) async throws -> Void
    struct Flow { let n: String; var fix = "default"; var social = false; var spaces = PreviewArguments.Spaces.unset; var ref: String?; let go: Do }

    static func context(_ run: PreviewRun) -> SocialContext {
        let w = run.world, db = run.db, client = run.client
        let app = PublicAppView(hosts: run.hosts, transport: w.transport), bsky = BskyService(appView: app), levels = LevelingService(db: db), cache = UserLevelCache()
        let services = SocialServices(
            feed: FeedService(db: db, bsky: bsky, levels: levels, levelCache: cache), levels: levels, levelCache: cache,
            challenges: ChallengeService(db: db), discovery: DiscoveryService(db: db), friends: FriendsService(appView: app, db: db),
            bsky: bsky, referrals: ReferralService(db: db, kv: w.kv, webAppURL: URL(string: "https://app.example")),
            supporters: SupporterService(config: w.config, transport: w.transport, db: db), spaces: run.spaceService,
            identity: run.identity, images: ImageService(agent: client.agent, identity: run.identity, clock: w.clock), agent: { client.agent(as: $0) })
        return SocialContext(store: run.store, spaces: run.spaces, sync: run.sync, toasts: run.toasts, appView: AppViewTrust(configured: db != nil),
                             caches: SocialCaches(services: services, kv: w.kv, clock: w.clock), services: services, clock: w.clock,
                             me: { ProfileSessionLite(handle: "alex.example.com", displayName: "Alex Rivera") })
    }

    static func tracker(_ run: PreviewRun, _ name: String) throws -> TrackerRef { try #require(run.store.trackers.first { $0.value["name"]?.stringValue == name }) }
    static func now(_ run: PreviewRun) -> Date { run.store.clock.now() }
    static func live(_ run: PreviewRun, _ t: TrackerRef) throws -> EntryRef {
        let es = run.store.entries(for: t.uri), r = GameModel.liveMatchRkey(es)
        return try #require(es.first { $0.rkey == r })
    }
    static func entry(_ run: PreviewRun, _ t: TrackerRef, _ date: String) throws -> EntryRef { try #require(run.store.entries(for: t.uri).first { $0.value["date"]?.stringValue == date }) }
    static func board(_ run: PreviewRun) throws -> DashboardRef { try #require(run.store.dashboards.first { $0.value["title"]?.stringValue == "Weekly review" }) }
    static func widget(_ run: PreviewRun, _ name: String) throws -> WidgetRef { let t = try tracker(run, name); return try #require(run.store.widgets.first { $0.value["tracker"]?.stringValue == t.uri }) }
    static func challenge(_ run: PreviewRun, _ name: String) throws -> ChallengeRef { try #require(run.store.challenges.first { $0.value["name"]?.stringValue == name }) }
    static func area(_ run: PreviewRun, _ name: String) throws -> FolderRef { try #require(run.store.folders.first { $0.value["name"]?.stringValue == name }) }

    static func change(_ run: PreviewRun, _ name: String, _ edit: (inout TrackerSettingsDraft, TrackerSettingsStanding) throws -> Void) async throws {
        try await ZZSettings.change(run, try tracker(run, name), edit)
    }

    static func chart(_ run: PreviewRun, _ w: WidgetRef?, _ edit: (inout ChartSheetState) -> Void) throws {
        let b = try board(run), s = run.store; var state = ChartSheetState()
        state.open(w, on: b, trackers: s.trackers); edit(&state)
        switch state.save(on: b, trackers: s.trackers, viewer: s.unitsViewer, now: now(run), cal: s.clock.cal) {
        case .create(let f)?: s.createWidget(dashboardUri: b.uri, fields: f)
        case .update(let w, let p)?: s.updateWidget(w, p)
        case nil: Issue.record("nothing to save")
        }
    }

    static func opened(_ run: PreviewRun, _ cx: SocialContext, _ uri: String) async throws -> (ChallengePageModel, ChallengeRef) {
        let page = ChallengePageModel(cx, uri: uri); page.start()
        var c: ChallengeRef?
        try await run.until("the challenge opens") { if case .page(let x) = page.state { c = x }; return c != nil }
        try await Task.sleep(for: .milliseconds(400))
        return (page, try #require(c))
    }
    static let november = "at://did:plc:preview7friend7ana/to.atpota.tracker.challenge/3mxr6xjmapwk2"
    static func made(_ run: PreviewRun, _ cx: SocialContext, _ edits: [NewChallengeState.Edit]) async throws {
        let m = NewChallengeModel(cx); m.start(); let at = now(run)
        for e in edits { if case .name("") = e { continue }; m.edit(e) }
        for _ in 0 ..< 4 { if m.submit(now: at) == .create { await m.create(); return } }
        Issue.record("not made: \(m.footLine(now: at))")
    }

    static let flows: [Flow] = [
        Flow(n: "t-start") { r, _ in r.store.startClock(try tracker(r, "Reading"), category: "Fiction") },
        Flow(n: "e-round", fix: "depth") { r, _ in
            let t = try tracker(r, "Game night"), f = Scorecard.roundFields(t); var d = Scorecard.blankRound(f); d.mine["points"] = .text("12"); d.opp["points"] = .text("9")
            #expect(r.store.addGameRound(t, session: try live(r, t), round: try #require(Scorecard.roundFromDraft(f, d, versus: Scorecard.isVersus(t)))).ok)
        },
        Flow(n: "e-end", fix: "depth") { r, _ in let t = try tracker(r, "Game night"); #expect(r.store.endGameSession(t, session: try live(r, t), result: .draw).ok) },
        Flow(n: "e-endw", fix: "depth") { r, _ in let t = try tracker(r, "Darts"); #expect(r.store.endGameSession(t, session: try live(r, t), result: .win).ok) },
        Flow(n: "e-disc", fix: "depth") { r, _ in let t = try tracker(r, "Darts"); r.store.deleteGameSession(t, session: try live(r, t)) },
        Flow(n: "f-mark", fix: "depth") { r, _ in
            let t = try tracker(r, "Darts"), m = try live(r, t); var turn = CricketTurn(rkey: m.rkey); turn.bump("n19", busy: false)
            #expect(r.store.addGameRound(t, session: m, round: try #require(turn.commit(busy: false)).round).ok)
        },
        Flow(n: "e-dstop", fix: "double-stop") { r, _ in
            let t = try tracker(r, "Reading")
            let twins = Dictionary(grouping: r.store.entries(for: t.uri)) { $0.value["startedAt"]?.stringValue ?? "" }.values.first { $0.count > 1 }!.sorted { $0.value["endedAt"]!.stringValue! < $1.value["endedAt"]!.stringValue! }
            #expect(r.store.resolveTimerConflict(trackerUri: t.uri, drop: twins.dropFirst().map(\.rkey), keep: twins[0].rkey).ok)
        },
        Flow(n: "f-pause") { r, _ in
            let c = r.store.clock.cal, w = CheckinSetup(cal: c, words: DateWords(locale: Locale(identifier: "en_US"), cal: c)), key = c.dayKey(c.addingDays(7, to: c.startOfDay(now(r))))
            #expect(await r.store.pauseCheckins(until: try #require(w.pauseEnd(for: key))).ok)
        },
        Flow(n: "f-bdren", fix: "dashboards") { r, _ in r.store.updateDashboard(try board(r), ["title": .set("Weekly review two")]) },
        Flow(n: "g-bddel", fix: "dashboards") { r, _ in r.store.deleteDashboard(try board(r)) },
        Flow(n: "e-board", fix: "dashboards") { r, _ in r.store.createDashboard(["title": "Races"]) },
        Flow(n: "f-chtype", fix: "dashboards") { r, _ in try chart(r, try widget(r, "Mood")) { $0.draft.type = .bar } },
        Flow(n: "f-chadd", fix: "dashboards") { r, _ in try chart(r, nil) { $0.draft.type = .line } },
        Flow(n: "f-chrem", fix: "dashboards") { r, _ in r.store.deleteWidget(try widget(r, "Mood")) },
        Flow(n: "f-charr", fix: "dashboards") { r, _ in
            let b = try board(r); var o = b.value["widgets"]!.arrayValue!.compactMap(\.stringValue); o.swapAt(0, 1); r.store.reorderWidgets(b, orderedUris: o)
        },
        Flow(n: "equip") { r, _ in await r.store.equipBadge("dedicated") },
        Flow(n: "e-note", social: true, spaces: .on) { r, cx in #expect(ChallengeNotesModel(cx, uri: try challenge(r, "Autumn kilometres").uri).post("Still in")) },
        Flow(n: "e-ref", social: true, ref: "mira") { r, _ in
            await r.store.resolvePendingReferrer(); try await r.until("the invite is there") { r.store.pendingReferrer != nil }
            #expect(await r.store.acceptReferral().ok)
        },
        Flow(n: "ch-edit", social: true, spaces: .on) { r, cx in
            let c = try challenge(r, "Autumn kilometres"), (page, now) = (try await opened(r, cx, c.uri).0, now(r))
            let f = page.facts(c, now: now, foot: { _ in PageFoot(reason: "") })
            page.openEdit(f, now: now); page.edit(.name, "Autumn kilometres again"); #expect(page.saveEdit(f, now: now) == nil)
        },
        Flow(n: "ch-leave", social: true, spaces: .on) { r, cx in r.store.leaveChallenge(try challenge(r, "Autumn kilometres").uri) },
        Flow(n: "ch-del", social: true, spaces: .on) { r, cx in let (page, _) = try await opened(r, cx, try challenge(r, "Autumn kilometres").uri); page.delete() },
        Flow(n: "join-own", social: true, spaces: .on) { r, cx in let (page, _) = try await opened(r, cx, november); page.openJoin(); page.choose(try tracker(r, "Run").uri); await page.join() },
        Flow(n: "join-new", social: true, spaces: .on) { r, cx in let (page, _) = try await opened(r, cx, november); page.openJoin(); page.choose(ZZSettings.fresh); await page.join() },
        Flow(n: "g-chreach", social: true, spaces: .on) { r, cx in try await made(r, cx, [.source(.tracker), .tracker(try tracker(r, "Run").uri), .win("reach"), .target("60"), .name("Sixty")]) },
        Flow(n: "g-chmost", social: true, spaces: .on) { r, cx in try await made(r, cx, [.source(.scratch), .kind("count"), .win("most"), .name("Push-ups")]) },
        Flow(n: "newgroup", social: true, spaces: .on) { r, cx in _ = await r.spaces.createGroup(name: "Swim club", members: []) },
        Flow(n: "p-streak2") { r, _ in await r.store.setShowStreak(true) },
        Flow(n: "p-share2") { r, _ in await r.store.setAutoShareEnabled(true) },
        Flow(n: "e-numdel") { r, _ in r.store.clearDay(try tracker(r, "Run"), date: "2026-10-11") },
        Flow(n: "e-jourdel") { r, _ in let t = try tracker(r, "Garden log"); r.store.deleteListEntry(t, entry: try entry(r, t, "2026-10-06")) },
        Flow(n: "g-jouredit") { r, _ in let t = try tracker(r, "Garden log"), e = try entry(r, t, "2026-10-06"); r.store.editListEntry(t, entry: e, text: e.value["note"]!.stringValue! + " All of them.") },
        Flow(n: "g-timedel") { r, _ in let t = try tracker(r, "Reading"); r.store.deleteTimeEntry(t, entry: try entry(r, t, "2026-10-15")) },
        Flow(n: "g-formdel") { r, _ in let t = try tracker(r, "Strength"); r.store.deleteRow(t, entry: try entry(r, t, "2026-10-08")) },
        Flow(n: "g-gamedel", fix: "depth") { r, _ in let t = try tracker(r, "Game night"); r.store.deleteGameSession(t, session: try entry(r, t, "2026-10-16")) },
        Flow(n: "e-ardet") { r, _ in _ = r.store.updateFolder(try area(r, "Body"), ["name": .set("Body"), "description": .set("What the body did")]) },
        Flow(n: "f-ardel") { r, _ in _ = r.store.deleteFolder(try area(r, "Body")) },
        Flow(n: "f-ardelpriv", fix: "areas", spaces: .on) { r, _ in _ = r.store.deleteFolder(try area(r, "Body")) },
        Flow(n: "e-prmove") { r, _ in let t = try tracker(r, "Kitchen reno"); r.store.moveMilestone(t, id: try ZZSettings.step(t, "Demo"), by: 1) },
        Flow(n: "e-prrem") { r, _ in let t = try tracker(r, "Kitchen reno"); r.store.removeMilestone(t, id: try ZZSettings.step(t, "Worktop")) },
        Flow(n: "e-pradd") { r, _ in #expect(r.store.addMilestone(try tracker(r, "Kitchen reno"), title: "Skirting").ok) },
        Flow(n: "e-prtick") { r, _ in let t = try tracker(r, "Kitchen reno"); #expect(r.store.toggleMilestone(t, id: try ZZSettings.step(t, "Demo")).ok) },
        Flow(n: "e-eng") { r, _ in try await change(r, "Run") { d, _ in d.draft.engagement = "mutuals" } },
        Flow(n: "e-share") { r, _ in try await change(r, "Run") { d, _ in d.share.enabled = true } },
        Flow(n: "e-metmove", fix: "metrics") { r, _ in try await change(r, "Run") { d, _ in d.draft.metrics?.swapAt(0, 1) } },
    ]

    @Test func all() async throws {
        let root = URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/fin-parity/flow"), only = ProcessInfo.processInfo.environment["ZZ"]?.split(separator: " ").map(String.init)
        for f in Self.flows where only?.contains(f.n) ?? true {
            var a = PreviewArguments(f.fix); a.social = f.social; a.spaces = f.spaces; a.referral = f.ref
            let run = try PreviewRun(a, timeZone: TimeZone(identifier: "America/New_York")!), at = root.appending(path: "mac-" + f.n)
            try? FileManager.default.removeItem(at: at); try FileManager.default.createDirectory(at: at, withIntermediateDirectories: true)
            do {
                try await run.open()
                try await Task.sleep(for: .milliseconds(300))
                ZZWrites.folder = at.path()
                try await f.go(run, Self.context(run))
                try await Task.sleep(for: .milliseconds(200))
                try await run.until("\(f.n) is sent") { run.sync.pending == 0 }
                try await Task.sleep(for: .milliseconds(200))
            } catch { print("ZZ", f.n, "THREW", error) }
            ZZWrites.folder = nil
            print("ZZ", f.n, (try? String(contentsOf: at.appending(path: "writes.jsonl"), encoding: .utf8))?.split(separator: "\n").count ?? 0, run.toasts.toasts.map(\.message))
        }
    }
}

@MainActor enum ZZSettings {
    static let fresh = JoinModel.copyValue
    static func step(_ t: TrackerRef, _ title: String) throws -> String {
        try #require(t.value["milestones"]?.arrayValue?.first { $0["title"]?.stringValue == title }?["id"]?.stringValue)
    }
    static func foot(_ t: TrackerRef, _ r: PreviewRun) throws -> PageFoot { PageFoot(reason: "") }
    static func change(_ r: PreviewRun, _ t: TrackerRef, _ edit: (inout TrackerSettingsDraft, TrackerSettingsStanding) throws -> Void) async throws {
        let s = r.store, areas = TrackerForm.folderChoices(s.folders, tracker: t, partSpace: s.privatePartSpace)
        let at = TrackerSettingsStanding(t, entries: s.entries(for: t.uri), checkins: s.checkinList, areas: areas, holding: Areas.areasWith(t.uri, folders: s.folders, parts: s.folderParts), privateOffered: r.spaces.supported)
        var d = TrackerSettingsDraft(); d.load(t, viewer: s.unitsViewer, cal: s.clock.cal)
        try edit(&d, at)
        guard case .write(let writes) = d.save(at, confirmed: true, viewer: s.unitsViewer, cal: s.clock.cal) else { Issue.record("no write"); return }
        for w in writes { if case .update(let p) = w { s.updateTracker(t, p) } else { Issue.record("\(w)") } }
    }
}
