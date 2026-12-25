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
            try yes(r.store.addGameRound(t, session: try live(r, t), round: try #require(Scorecard.roundFromDraft(f, d, versus: Scorecard.isVersus(t)))).ok)
        },
        Flow(n: "e-end", fix: "depth") { r, _ in let t = try tracker(r, "Game night"); try yes(r.store.endGameSession(t, session: try live(r, t), result: .draw).ok) },
        Flow(n: "e-endw", fix: "depth") { r, _ in let t = try tracker(r, "Darts"); try yes(r.store.endGameSession(t, session: try live(r, t), result: .win).ok) },
        Flow(n: "e-disc", fix: "depth") { r, _ in let t = try tracker(r, "Darts"); r.store.deleteGameSession(t, session: try live(r, t)) },
        Flow(n: "f-mark", fix: "depth") { r, _ in
            let t = try tracker(r, "Darts"), m = try live(r, t); var turn = CricketTurn(rkey: m.rkey); turn.bump("n19", busy: false)
            try yes(r.store.addGameRound(t, session: m, round: try #require(turn.commit(busy: false)).round).ok)
        },
        Flow(n: "e-dstop", fix: "double-stop") { r, _ in
            let t = try tracker(r, "Reading")
            let twins = Dictionary(grouping: r.store.entries(for: t.uri)) { $0.value["startedAt"]?.stringValue ?? "" }.values.first { $0.count > 1 }!.sorted { $0.value["endedAt"]!.stringValue! < $1.value["endedAt"]!.stringValue! }
            try yes(r.store.resolveTimerConflict(trackerUri: t.uri, drop: twins.dropFirst().map(\.rkey), keep: twins[0].rkey).ok)
        },
        Flow(n: "f-pause") { r, _ in
            let c = r.store.clock.cal, w = CheckinSetup(cal: c, words: DateWords(locale: Locale(identifier: "en_US"), cal: c)), key = c.dayKey(c.addingDays(7, to: c.startOfDay(now(r))))
            try yes(await r.store.pauseCheckins(until: try #require(w.pauseEnd(for: key))).ok)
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
        Flow(n: "e-note", social: true, spaces: .on) { r, cx in try yes(ChallengeNotesModel(cx, uri: try challenge(r, "Autumn kilometres").uri).post("Still in")) },
        Flow(n: "e-ref", social: true, ref: "mira") { r, _ in
            await r.store.resolvePendingReferrer(); try await r.until("the invite is there") { r.store.pendingReferrer != nil }
            try yes(await r.store.acceptReferral().ok)
        },
        Flow(n: "ch-edit", social: true, spaces: .on) { r, cx in
            let c = try challenge(r, "Autumn kilometres"), (page, now) = (try await opened(r, cx, c.uri).0, now(r))
            let f = page.facts(c, now: now, foot: { _ in PageFoot(reason: "") })
            page.openEdit(f, now: now); page.edit(.name, "Autumn kilometres again"); try yes(page.saveEdit(f, now: now) == nil)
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
        Flow(n: "e-pradd") { r, _ in try yes(r.store.addMilestone(try tracker(r, "Kitchen reno"), title: "Skirting").ok) },
        Flow(n: "e-prtick") { r, _ in let t = try tracker(r, "Kitchen reno"); try yes(r.store.toggleMilestone(t, id: try ZZSettings.step(t, "Demo")).ok) },
        Flow(n: "e-eng") { r, _ in try await change(r, "Run") { d, _ in d.draft.engagement = "mutuals" } },
        Flow(n: "e-share") { r, _ in try await change(r, "Run") { d, _ in d.share.enabled = true } },
        Flow(n: "e-metmove", fix: "metrics") { r, _ in try await change(r, "Run") { d, _ in d.draft.metrics?.swapAt(0, 1) } },
    ]

    static func log(_ r: PreviewRun, _ name: String, _ day: DayChoice = .today, _ edit: (inout LogSheetState) -> Void) throws {
        let s = r.store, t = try tracker(r, name)
        func reading() -> LogSheetState.Reading {
            LogSheetState.Reading(context: ProjectContext(trackers: s.trackers, entriesByTracker: s.typedEntriesByTracker, partsState: s.partsState),
                                  load: s.loadFacts, checkinsKnown: s.checkinsKnown, online: true, writable: s.privatePartSpace != nil,
                                  now: s.clock.now(), cal: s.clock.cal, locale: s.clock.locale, viewer: s.unitsViewer)
        }
        var state = LogSheetState(.init(tracker: t.uri), reading())
        if day != .today { state.choose(day); state.update(reading()) }
        edit(&state); state.update(reading())
        guard case .write(let w) = state.save() else { Issue.record("\(name): no write"); return }
        switch w {
        case .number(let w):
            if w.call == .editDay { try yes(s.editDay(t, date: w.date ?? "", value: w.value, note: w.note).ok) } else { try yes(s.logNumber(t, value: w.value, op: w.op == .add ? .add : .set, date: w.optsDate, note: w.note ?? nil).ok) }
        case .addEntry(let text, let title, let choice, let date): try yes(s.addListEntry(t, text: text, title: title, choice: choice, date: date, images: nil).ok)
        case .addRow(let fields, let date, let note): try yes(s.addRow(t, fields: fields, date: date, note: note, images: nil).ok)
        case .addSession(let times, let c, let note): try yes(s.addTimeEntry(t, startedAt: times.startedAt, endedAt: times.endedAt, category: c, note: note, durationSeconds: Double(times.durationSeconds)).ok)
        case .addMatch(let rounds, let opponent, let result, let date): try yes(s.logGameSession(t, rounds: rounds, opponent: opponent, result: result, date: date).ok)
        default: Issue.record("\(w)")
        }
    }
    static func setup(_ r: PreviewRun, _ id: String, _ edit: (inout CheckinDraft) -> Void) async throws {
        let s = r.store
        let reading = CheckinSetupState.Reading(checkins: s.checkins.map { CheckinsValue(raw: $0.value) }, known: s.checkinsKnown, trackers: s.trackers, health: [:], settledAt: s.settledAt, online: true)
        var state = CheckinSetupState(id: id); state.update(reading); state.edit(edit)
        guard case .write(let w) = state.save() else { Issue.record("no write"); return }
        if let id = w.id {
            _ = await s.updateCheckin(id, ["name": .set(.string(w.name)), "trackers": .set(.array(w.trackers.map(JSONValue.string))), "schedule": .set(.object(w.schedule.raw)), "paused": .set(.bool(w.paused ?? false))])
        } else { _ = await s.createCheckin(name: w.name, trackers: w.trackers, schedule: w.schedule) }
    }

    static let second: [Flow] = [
        Flow(n: "log-run") { r, _ in try log(r, "Run") { $0.amount = 10; $0.note = "Canal and back" } },
        Flow(n: "log-run-y") { r, _ in try log(r, "Run", .yesterday) { $0.amount = 5 } },
        Flow(n: "log-mood") { r, _ in try log(r, "Mood") { $0.rating = 2; $0.note = "Slept badly" } },
        Flow(n: "log-water") { r, _ in try log(r, "Water") { $0.amount += 1 } },
        Flow(n: "log-weight") { r, _ in try log(r, "Weight") { $0.amount = 71.3 } },
        Flow(n: "log-med") { r, _ in try log(r, "Meditate") { $0.yes = false } },
        Flow(n: "log-journal") { r, _ in try log(r, "Garden log") { $0.entryTitle = "Frost"; $0.text = "First frost. #garden" } },
        Flow(n: "log-journal-y") { r, _ in try log(r, "Garden log", .yesterday) { $0.text = "Late note" } },
        Flow(n: "log-form") { r, _ in try log(r, "Strength") { $0.draft = ["exercise": .text("Row"), "sets": .text("3"), "reps": .text("10"), "weight": .text("42.5")]; $0.note = "Easy" } },
        Flow(n: "log-same") { r, _ in try log(r, "Strength") { $0.repeatLast() } },
        Flow(n: "log-time") { r, _ in try log(r, "Reading") { $0.tapCategory("Non-fiction"); $0.note = "Chapter two" } },
        Flow(n: "log-match", fix: "depth") { r, _ in try log(r, "Game night") { $0.match.result = .win; $0.match.opponent = "Mira"; $0.match.mine = "42"; $0.match.theirs = "31" } },
        Flow(n: "log-darts", fix: "depth") { r, _ in try log(r, "Darts") { $0.match.result = .loss } },
        Flow(n: "log-workout", fix: "workouts") { r, _ in try log(r, "Running") { $0.draft["distance"] = .text("8.2"); $0.draft["moving"] = .text("42:10"); $0.draft["hr"] = .text("148") } },
        Flow(n: "ci-new") { r, _ in let u = try tracker(r, "Meditate").uri; try await setup(r, "new") { $0.name = "Noon"; $0.trackers.append(u) } },
        Flow(n: "ci-edit") { r, _ in let u = try tracker(r, "Weight").uri; try await setup(r, "evening") { $0.trackers.swapAt(0, 1); $0.trackers.append(u) } },
        Flow(n: "ci-pause") { r, _ in try await setup(r, "evening") { $0.paused = true } },
        Flow(n: "ci-count") { r, _ in try await setup(r, "evening") { $0.kind = "count" } },
        Flow(n: "ci-del2") { r, _ in await r.store.deleteCheckin("evening") },
        Flow(n: "p-engall2") { r, _ in _ = r.store.applyEngagementToAll("following") { r.store.spaceOf($0) == nil } },
        Flow(n: "p-theme") { r, _ in await r.store.savePreferences(["theme": .set("dark")]) },
        Flow(n: "p-units") { r, _ in await r.store.setUnits(.imperial) },
        Flow(n: "p-vis") { r, _ in await r.store.setDefaultVisibility("public") },
        Flow(n: "p-eng") { r, _ in await r.store.setDefaultEngagement("mutuals") },
        Flow(n: "p-haptics") { r, _ in await r.store.setHaptics(true) },
        Flow(n: "unfollow", social: true, spaces: .on) { r, _ in r.store.unfollowUser("did:plc:preview7friend7jonas") },
        Flow(n: "unblock", social: true, spaces: .on) { r, _ in r.store.unblockUser(try ZZSettings.blocked(r)) },
        Flow(n: "block", social: true, spaces: .on) { r, _ in r.store.blockUser("did:plc:preview7friend7mira") },
        Flow(n: "edit", social: true, spaces: .on) { r, cx in let m = ProfileDraftModel(cx); m.start(); try await Task.sleep(for: .milliseconds(300)); m.displayName += " II"; try yes(await m.save()) },
        Flow(n: "ar-remove") { r, _ in
            let f = try area(r, "Body"); var o = Areas.joinedOrder(f); let run = o.firstIndex(of: try tracker(r, "Run").uri)!; o.swapAt(run, run + 1)
            try yes(r.store.setAreaMembers(f, o).ok); let water = try tracker(r, "Water").uri; try yes(r.store.setAreaMembers(f, o.filter { $0 != water }).ok)
        },
        Flow(n: "s-details") { r, _ in try await change(r, "Run") { d, _ in d.draft.name += " club"; d.draft.prompt = (d.draft.prompt ?? "") + " Really?"; d.draft.color = "slate" } },
        Flow(n: "e-metdel", fix: "metrics") { r, _ in try await change(r, "Run") { d, _ in d.draft.metrics?.removeAll { $0.raw["label"]?.stringValue == "This month" } } },
    ]

    @Test func all() async throws {
        let root = URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/fin-parity/flow"), only = ProcessInfo.processInfo.environment["ZZ"]?.split(separator: " ").map(String.init)
        for f in (ProcessInfo.processInfo.environment["ZZ2"] == nil ? Self.flows : Self.second) where only?.contains(f.n) ?? true {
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
    static func blocked(_ r: PreviewRun) throws -> String { try #require(r.store.blocks.first { $0.value["subject"]?.stringValue?.contains("one") == true } ?? r.store.blocks.first).value["subject"]!.stringValue! }
    static let fresh = JoinModel.copyValue
    static func step(_ t: TrackerRef, _ title: String) throws -> String {
        let steps = (t.value["milestones"]?.arrayValue ?? []).compactMap { $0.objectValue }
        return try #require(steps.first { $0["title"]?.stringValue == title }?["id"]?.stringValue)
    }
    static func foot(_ t: TrackerRef, _ r: PreviewRun) throws -> PageFoot { PageFoot(reason: "") }
    static func change(_ r: PreviewRun, _ t: TrackerRef, _ edit: (inout TrackerSettingsDraft, TrackerSettingsStanding) throws -> Void) async throws {
        let s = r.store, areas = TrackerForm.folderChoices(s.folders, tracker: t, partSpace: s.privatePartSpace)
        let at = TrackerSettingsStanding(t, entries: s.entries(for: t.uri), checkins: s.checkinList, areas: areas, holding: Areas.areasWith(t.uri, folders: s.folders, parts: s.folderParts), privateOffered: r.spaces.supported)
        var d = TrackerSettingsDraft(t, viewer: s.unitsViewer, cal: s.clock.cal)
        try edit(&d, at)
        guard case .write(let writes) = d.save(at, confirmed: true, viewer: s.unitsViewer, cal: s.clock.cal) else { Issue.record("no write"); return }
        for w in writes { if case .update(let p) = w { s.updateTracker(t, p) } else { Issue.record("\(w)") } }
    }
}

func yes(_ ok: Bool) throws { if !ok { throw CancellationError() } }
