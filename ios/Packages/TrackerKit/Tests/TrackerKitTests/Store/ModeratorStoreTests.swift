// 28-moderation.md §4 to §6: a moderator's queue, the page gate and a
// choice carried out, over a fake backend and index (web D-64). The words
// are `Moderator`'s, held to the web's by `ModeratorTests`.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", ben = "did:plc:ben"
private let run = "at://did:plc:mira/app.ethogram.number/run"
private let entry = "at://did:plc:mira/app.ethogram.entry/3kaaa"

/// `backend/api/moderation/review.js`, as far as these tests need it.
private final class Review: Sendable {
    struct State {
        var next = 7
        var standing: [JSONObject] = []
        var log: [JSONObject] = []
        var reports: [JSONObject] = [
            ["id": 41, "type": "entry", "did": .string(mira), "uri": .string(entry), "collection": "app.ethogram.entry", "reason": "spam",
             "details": "The same link every day.", "reporter": "did:plc:ana", "reporterHandle": "ana.test", "at": "2027-01-01T11:00:00.000Z"],
            ["id": 42, "type": "account", "did": .string(ben), "uri": .null, "collection": .null, "reason": "misleading", "details": .null,
             "reporter": "did:plc:sam", "reporterHandle": "sam.test", "at": "2027-01-01T10:00:00.000Z"],
        ]
        var posts: [JSONObject] = []
        /// Set: what stands already, which the next action is answered with.
        var already: JSONObject?
    }

    let state = Mutex(State())

    var posts: [JSONObject] { state.withLock(\.posts) }

    func answer(_ request: HTTPRequest) -> JSONValue {
        state.withLock { s in
            guard request.method == .POST, let body = request.body.flatMap({ try? TrackerJSON.decode($0).objectValue }) else {
                return ["success": true, "reports": .array(s.reports.map(JSONValue.object)), "standing": .array(s.standing.map(JSONValue.object)),
                        "log": .array(s.log.map(JSONValue.object)), "excerpts": [entry: ["title": "Run", "text": "8 km", "day": "2027-01-01", "handle": "mira.test"]]]
            }
            s.posts.append(body)
            if body["action"] == "lift" {
                let id = body["id"]
                guard let i = s.standing.firstIndex(where: { $0["id"] == id }) else { return ["success": true, "already": true, "action": .null] }
                var row = s.standing.remove(at: i)
                row["liftedAt"] = "2027-01-01T12:05:00.000Z"
                row["liftedBy"] = .string(me)
                s.log.insert(row, at: 0)
                return ["success": true, "already": false, "action": .object(row)]
            }
            if let stands = s.already {
                s.already = nil
                return ["success": true, "already": true, "action": .object(stands)]
            }
            let subject = body["subject"]?.objectValue ?? [:]
            let row: JSONObject = ["id": .int(s.next), "action": body["action"] ?? .null, "type": subject["type"] ?? .null,
                                   "did": subject["did"] ?? .null, "uri": subject["uri"] ?? .null, "collection": .null, "by": .string(me),
                                   "note": body["note"] ?? .null, "reports": [:], "at": "2027-01-01T12:00:00.000Z", "liftedAt": .null,
                                   "liftedBy": .null]
            s.next += 1
            if body["action"] != "dismiss" { s.standing.insert(row, at: 0) }
            s.log.insert(row, at: 0)
            return ["success": true, "already": false, "action": .object(row)]
        }
    }
}

/// What the fake index says now, for an answer that changes through a test.
private final class Said: Sendable {
    private let now = Mutex<(dids: [String], uris: [String])>(([], []))

    func set(dids: [String] = [], uris: [String] = []) { now.withLock { $0 = (dids, uris) } }

    var json: JSONValue {
        let said = now.withLock { $0 }
        return ["dids": .array(said.dids.map(JSONValue.string)), "uris": .array(said.uris.map(JSONValue.string))]
    }
}

@MainActor struct ModeratorStoreTests {
    private func world() async throws -> (SocialWorld, Review) {
        let social = try await SocialWorld(now: "2027-01-01T12:00:00.000Z", timeZone: "UTC"), review = Review()
        social.net.answer("review") { review.answer($0) }
        await social.world.signIn()
        return (social, review)
    }

    private let check = ReportTarget(type: "entry", did: mira, uri: entry, handle: "mira.test", name: "Mira Okafor")
    private let account = ReportTarget(type: "account", did: mira, handle: "mira.test", name: "Mira Okafor")

    // MARK: The queue

    @Test func theQueueIsReadOnceASession() async throws {
        let (social, _) = try await world(), store = social.cx.caches.moderator
        #expect(store.status == .idle && !store.holds(me) && social.cx.staff == nil)
        #expect(await store.ensure(as: me))
        #expect(store.status == .ready && store.holds(me) && social.cx.staff === store)
        #expect(store.reports.map(\.id) == ["41", "42"] && store.standing.isEmpty && store.log.isEmpty)
        #expect(store.excerpts[entry] == ModerationExcerpt(title: "Run", text: "8 km", day: "2027-01-01", handle: "mira.test"))
        #expect(store.loadedAt == social.world.clock.now())
        #expect(await store.ensure(as: me))
        #expect(social.net.asked("review").count == 1)
        // Asked to, it reads again.
        #expect(await store.refresh(as: me))
        #expect(social.net.asked("review").count == 2)
        #expect(social.net.sessions("review") == ["abc", "abc"])
    }

    @Test func aRefusalIsSaidAndNeverReadAsNone() async throws {
        let (social, _) = try await world(), store = social.cx.caches.moderator
        social.net.refuse("review", (403, ["success": false, "code": "not_moderator", "error": "Not a moderator"]))
        #expect(await store.ensure(as: me) == false)
        #expect(store.status == .error && store.error == .init(status: 403, code: "not_moderator") && store.loadedAt == nil)
        // After a failure the next call reads again.
        social.net.refuse("review", nil)
        #expect(await store.ensure(as: me))
        #expect(store.status == .ready && store.error == nil && social.net.asked("review").count == 2)
        // A later failure keeps what was read, and says so.
        social.net.fail("review")
        #expect(await store.refresh(as: me) == false)
        #expect(store.status == .ready && store.error?.status == 500 && store.reports.count == 2)
    }

    @Test func nobodyElsesQueueIsHeld() async throws {
        let (social, _) = try await world(), store = social.cx.caches.moderator
        await store.ensure(as: me)
        #expect(store.holds(me) && !store.holds("did:plc:two") && !store.holds(nil))
        // Nobody named, nothing read.
        let unnamed = await store.ensure(as: nil), blank = await store.refresh(as: "")
        #expect(!unnamed && !blank)
        // Another account on this device starts with nothing.
        await social.change(to: "did:plc:two")
        #expect(social.cx.caches.moderator !== store && social.cx.staff == nil && social.cx.staffIndex == .empty)
        #expect(social.cx.caches.moderator.reports.isEmpty)
    }

    // MARK: Acting

    @Test func anActionStandsAtOnce() async throws {
        let (social, review) = try await world(), store = social.cx.caches.moderator
        await store.ensure(as: me)
        let done = await store.act("hide", on: check, as: me)
        #expect(done.ok && !done.already && done.action?.id == "7")
        #expect(review.posts == [["action": "hide", "subject": ["type": "entry", "did": .string(mira), "uri": .string(entry)]]])
        // It stands, leads the log, and the report about it has left the queue.
        #expect(store.standing.map(\.id) == ["7"] && store.log.map(\.id) == ["7"] && store.index.hidden[entry]?.id == "7")
        #expect(store.reports.map(\.id) == ["42"])
        #expect(social.net.asked("review").count == 2)

        // Undone with its reports put back: the queue is read again.
        let undone = await store.lift("7", as: me, reopen: true)
        #expect(undone.ok && undone.action?.liftedAt == "2027-01-01T12:05:00.000Z")
        #expect(review.posts.last == ["action": "lift", "id": 7, "reopen": true])
        #expect(store.standing.isEmpty && store.index.hidden.isEmpty && store.log.first?.isLive == false)
        await social.until { social.net.asked("review").count == 4 }
        await social.settle()
        #expect(store.reports.map(\.id) == ["41", "42"])
    }

    @Test func anAccountHasOneLevel() async throws {
        let (social, review) = try await world(), store = social.cx.caches.moderator
        await store.ensure(as: me)
        // Keep off feeds and Stop showing are done to the account, whatever was pressed.
        #expect(await store.act("limit", on: check, as: me, note: "Spam, twice.").ok)
        #expect(review.posts.last == ["action": "limit", "subject": ["type": "account", "did": .string(mira)], "note": "Spam, twice."])
        #expect(store.index.accounts[mira]?.action == "limit" && store.reports.count == 2)
        #expect(await store.act("stop", on: account, as: me).ok)
        #expect(store.standing.map(\.action) == ["stop"] && store.index.accounts[mira]?.action == "stop")
        // A stop answers every report about the account.
        #expect(store.reports.map(\.id) == ["42"])
        // A dismissal hides nothing and doesn't stand.
        let ben = ReportTarget(type: "account", did: ben)
        #expect(await store.act("dismiss", on: ben, as: me).ok)
        #expect(store.standing.map(\.action) == ["stop"] && store.log.map(\.action) == ["dismiss", "stop", "limit"] && store.reports.isEmpty)
        // A menu's choice is one or the other.
        #expect(await store.apply(ModeratorChoice(key: "unstop", label: "", lift: "8"), to: account, as: me).ok)
        #expect(store.standing.isEmpty && review.posts.last == ["action": "lift", "id": 8, "reopen": false])
        #expect(await store.apply(ModeratorChoice(key: "x", label: ""), to: account, as: me).ok == false)
        #expect(await store.act("hide", on: nil, as: me).ok == false)
    }

    @Test func aRefusedActionChangesNothing() async throws {
        let (social, _) = try await world(), store = social.cx.caches.moderator
        await store.ensure(as: me)
        social.net.refuse("review", (400, ["success": false, "code": "protected", "error": "A moderator can't be moderated"]))
        let no = await store.act("stop", on: account, as: me)
        #expect(!no.ok && no.failure == .init(status: 400, code: "protected"))
        #expect(store.standing.isEmpty && store.log.isEmpty && store.reports.count == 2)
        social.net.set(offline: true)
        #expect(await store.act("hide", on: check, as: me).ok == false && store.standing.isEmpty)
    }

    // MARK: Its toast and Undo

    @Test func aChoiceIsSaidWithUndo() async throws {
        let (social, review) = try await world(), store = social.cx.caches.moderator
        await store.ensure(as: me)
        let staff = ModeratorActions(store: store, did: me, toasts: social.cx.toasts, sync: social.cx.sync)
        let hide = try #require(Moderator.moderatorChoices(check, .empty).first { $0.key == "hide" })
        #expect(await staff.run(hide, on: check))
        let said = try #require(social.cx.toasts.toasts.last)
        #expect(said.message == Moderator.doneWords("hide", check) && said.action?.label == "Undo")
        #expect(staff.index.hidden[entry] != nil)
        // An action's Undo lifts it and puts its reports back.
        said.action?.perform()
        await social.until { store.standing.isEmpty }
        #expect(review.posts.last == ["action": "lift", "id": 7, "reopen": true])

        // A lift's Undo does it again.
        #expect(await store.act("stop", on: account, as: me).ok)
        let standing = try #require(store.standing.first)
        #expect(await staff.lift(standing, person: PersonRef(did: mira, handle: "mira.test", name: "Mira Okafor")))
        let lifted = try #require(social.cx.toasts.toasts.last)
        #expect(lifted.message == Moderator.doneWords("unstop", account) && store.standing.isEmpty)
        lifted.action?.perform()
        await social.until { store.index.accounts[mira]?.action == "stop" }
        #expect(review.posts.last == ["action": "stop", "subject": ["type": "account", "did": .string(mira)]])

        // A dismissal, and a refusal in the web's words.
        #expect(await staff.dismiss(ReportTarget(type: "account", did: ben)))
        #expect(social.cx.toasts.toasts.last?.message == Moderator.doneWords("dismiss", ReportTarget(type: "account", did: ben)))
        social.net.refuse("review", (400, ["success": false, "code": "protected", "error": "no"]))
        #expect(await staff.run(hide, on: check) == false)
        #expect(social.cx.toasts.toasts.last?.message == "A moderator can’t be moderated here." && social.cx.toasts.toasts.last?.kind == .error)
    }

    @Test func whatHadBeenDoneAlreadyHasNoUndo() async throws {
        let (social, review) = try await world(), store = social.cx.caches.moderator
        await store.ensure(as: me)
        let staff = ModeratorActions(store: store, did: me, toasts: social.cx.toasts, sync: social.cx.sync)
        // Another moderator stopped the account; this one asks to keep it off feeds.
        let stands: JSONObject = ["id": 3, "action": "stop", "type": "account", "did": .string(mira), "uri": .null, "collection": .null,
                                  "by": "did:plc:other", "note": .null, "reports": [:], "at": "2027-01-01T09:00:00.000Z", "liftedAt": .null,
                                  "liftedBy": .null]
        review.state.withLock { $0.already = stands }
        let limit = try #require(Moderator.moderatorChoices(account, .empty, named: true).first { $0.key == "limit" })
        #expect(await staff.run(limit, on: account))
        let said = try #require(social.cx.toasts.toasts.last)
        // The stop is what stands, and the toast says so: an Undo would lift THEIR action.
        #expect(said.message == Moderator.alreadyWords("limit", ModerationAction(json: .object(stands)), account))
        #expect(said.message.hasSuffix("is already not shown to anyone.") && said.action == nil && said.kind != .error)
        #expect(store.index.accounts[mira]?.action == "stop" && store.index.accounts[mira]?.id == "3")
        // The same thing again: the ordinary words, still with no Undo.
        review.state.withLock { $0.already = stands }
        let stop = try #require(Moderator.moderatorChoices(account, .empty, named: true).first { $0.key == "stop" })
        #expect(await staff.run(stop, on: account))
        let again = try #require(social.cx.toasts.toasts.last)
        #expect(again.message == Moderator.doneWords("stop", account) && again.action == nil)
    }

    // MARK: The page gate

    @Test func thePageGateAsksTheIndex() async throws {
        let (social, _) = try await world(), reads = social.cx.caches.moderated
        social.net.answer(ModerationService.probe) { _ in ["dids": [.string(mira)], "uris": [.string(run)]] }
        // Your own things are never asked about, nor what is in a space
        // (`Moderator.probeKeys`, held to the web's by `ModeratorTests`).
        #expect(Moderator.probeKeys(viewerDid: me, did: me, uris: [run]) == .init())
        #expect(Moderator.probeKeys(viewerDid: me, did: mira, uris: [run, "at:space/x", ""]) == .init(keys: [mira, run]))
        #expect(reads.state(viewerDid: me, did: me, uris: [run]) == .nothing)
        #expect(await reads.ask(viewerDid: me, did: me, uris: [run]) && social.net.asked(ModerationService.probe).isEmpty)

        #expect(reads.state(viewerDid: me, did: mira, uris: [run]) == TakenDown(known: false))
        #expect(await reads.ask(viewerDid: me, did: mira, uris: [run]))
        #expect(reads.state(viewerDid: me, did: mira, uris: [run]) == TakenDown(stopped: true, hidden: true))
        #expect(reads.state(viewerDid: me, did: mira, uris: [run]).down)
        // Kept ten minutes: nothing is asked again until then.
        #expect(await reads.ask(viewerDid: me, did: mira, uris: [run]) && social.net.asked(ModerationService.probe).count == 1)
        social.world.clock.advance(seconds: Int(ModeratedReads.keepFor) + 1)
        #expect(!reads.state(viewerDid: me, did: mira, uris: [run]).known)
        // Only what isn't known is asked.
        social.net.answer(ModerationService.probe) { _ in ["dids": [], "uris": []] }
        #expect(await reads.ask(viewerDid: me, did: mira))
        #expect(reads.state(viewerDid: me, did: mira) == .nothing && !reads.state(viewerDid: me, did: mira, uris: [run]).known)
        #expect(social.net.asked(ModerationService.probe).last?.contains("p_uris={}") == true)
    }

    @Test func aHandleHoldsThePageAndAsksNothing() async throws {
        let (social, _) = try await world(), reads = social.cx.caches.moderated
        social.net.answer(ModerationService.probe) { _ in ["dids": [], "uris": []] }
        // The index knows an account by its DID: asked by a handle, its
        // answer would always be "not hidden". So nothing is known, and
        // nothing is asked, until the handle resolves.
        let held = TakenDown(known: false, stopped: false, hidden: false, failed: false, busy: true)
        #expect(reads.state(viewerDid: me, did: "mira.test") == held)
        #expect(reads.state(viewerDid: me, did: mira, uris: ["at://mira.test/app.ethogram.challenge/3kccc"]) == held)
        #expect(await reads.ask(viewerDid: me, did: "mira.test") == false)
        #expect(await reads.ask(viewerDid: me, did: mira, uris: ["at://mira.test/app.ethogram.challenge/3kccc"]) == false)
        #expect(social.net.asked(ModerationService.probe).isEmpty)
        #expect(!held.down && !held.known)
        // Resolved, it is asked by the DID and the record's own address.
        #expect(await reads.ask(viewerDid: me, did: mira, uris: ["at://did:plc:mira/app.ethogram.challenge/3kccc"]))
        #expect(social.net.asked(ModerationService.probe).count == 1)
    }

    /// A link that carries a handle (`/challenge/<handle>/<rkey>`,
    /// `/activity/<handle>/<rkey>`, a tracker's, a profile's) gives its page
    /// no address until the handle resolved (`RecordUriRule`, which every
    /// record page and the profile go through), so the page models are only
    /// ever built with a DID, and the index is asked by it.
    @Test func aLinkUnderAHandleHasNoAddressUntilItResolves() {
        let nsid = "app.ethogram.challenge"
        let route = RecordRoute.record(actor: "mira.test", nsid: nsid, rkey: "3kccc", space: nil, suffix: nil)
        for lookup in [ActorLookup.resolving, .offline, .failed, .missing] {
            #expect(RecordUriRule.facts(route, lookup: lookup).uri == nil, "\(lookup)")
        }
        let facts = RecordUriRule.facts(route, lookup: .ready(did: mira))
        #expect(facts.uri == "at://did:plc:mira/\(nsid)/3kccc" && facts.status == .ready)
        let resolved = Moderator.probeKeys(viewerDid: me, did: Permalinks.splitAtUri(facts.uri ?? "")?.did, uris: [facts.uri])
        #expect(resolved == .init(keys: [mira, "at://did:plc:mira/\(nsid)/3kccc"]))
        // What the address would have asked as it was written: nothing, held.
        #expect(Moderator.probeKeys(viewerDid: me, did: "mira.test", uris: ["at://mira.test/\(nsid)/3kccc"]) == .init(held: true))
        #expect(RecordUriRule.start(actor: "mira.test", cachedDid: nil, online: true) == .resolving)
        #expect(RecordUriRule.start(actor: "@mira.test", cachedDid: mira, online: false) == .ready(did: mira))
    }

    @Test func theChallengesYouJoined() async throws {
        let (social, _) = try await world(), reads = social.cx.caches.moderated
        let hidden = "at://did:plc:mira/app.ethogram.challenge/3khid", open = "at://did:plc:mira/app.ethogram.challenge/3kopn"
        let stopped = "at://did:plc:ben/app.ethogram.challenge/3kben", mine = "at://\(me)/app.ethogram.challenge/3kmin"
        let inSpace = "at:space/did:plc:mira/app.ethogram.group/3kgrp/did:plc:mira/app.ethogram.challenge/3kspc"
        let list = [hidden, open, stopped, mine, inSpace, hidden]
        // Other people's public records, each once; their owners are asked about too.
        #expect(ModeratedReads.listed(viewerDid: me, uris: list) == [stopped, hidden, open])
        // Not asked yet: nothing is in the set, so the list keeps everything.
        #expect(reads.takenDown(viewerDid: me, uris: list).isEmpty && !reads.knowsList(viewerDid: me, uris: list))
        // The index didn't answer: still nothing (the one place a failed answer doesn't hold what it is about).
        social.net.fail(ModerationService.probe)
        #expect(await reads.askList(viewerDid: me, uris: list) == false)
        #expect(reads.takenDown(viewerDid: me, uris: list).isEmpty && !reads.knowsList(viewerDid: me, uris: list))
        social.net.mend(ModerationService.probe)
        social.net.answer(ModerationService.probe) { _ in ["dids": [.string(ben)], "uris": [.string(hidden)]] }
        #expect(await reads.askList(viewerDid: me, uris: list))
        // Hidden, or of an account that isn't shown.
        #expect(reads.takenDown(viewerDid: me, uris: list) == [hidden, stopped] && reads.knowsList(viewerDid: me, uris: list))
        let asked = try #require(social.net.asked(ModerationService.probe).last)
        #expect(asked.contains("did:plc:mira") && asked.contains("did:plc:ben") && !asked.contains(me) && !asked.contains("at:space"))
        // Your own, and a list of nothing, ask nothing.
        let before = social.net.asked(ModerationService.probe).count
        #expect(await reads.askList(viewerDid: me, uris: [mine, inSpace]) && reads.knowsList(viewerDid: me, uris: []))
        #expect(social.net.asked(ModerationService.probe).count == before)

        // The model a list screen holds.
        var uris = [open]
        let model = TakenDownList(social.cx) { uris }
        model.start()
        #expect(model.down.isEmpty)
        uris = list
        #expect(model.down == [hidden, stopped])
        model.stop()
    }

    @Test func aFailedReadIsNeverReadAsNone() async throws {
        let (social, _) = try await world(), reads = social.cx.caches.moderated
        social.net.fail(ModerationService.probe)
        #expect(await reads.ask(viewerDid: me, did: mira, uris: [run]) == false)
        #expect(reads.state(viewerDid: me, did: mira, uris: [run]) == TakenDown(known: false, failed: true))
        social.net.mend(ModerationService.probe)
        #expect(await reads.ask(viewerDid: me, did: mira, uris: [run]))
        #expect(reads.state(viewerDid: me, did: mira, uris: [run]) == .nothing)
        // An index from before sql/038 takes nothing down, and isn't asked
        // again at once (five minutes on, it is: `ModerationProbeTests`).
        let older = try await world().0
        older.net.refuse(ModerationService.probe, (404, ["code": "PGRST202", "message": "Could not find the function"]))
        #expect(await older.cx.caches.moderated.ask(viewerDid: me, did: mira))
        #expect(older.cx.caches.moderated.state(viewerDid: me, did: mira) == .nothing)
        #expect(await older.cx.caches.moderated.ask(viewerDid: me, did: ben) && older.net.asked(ModerationService.probe).count == 1)
    }

    @Test func aModeratorsOwnActionsAreLaidOverAtOnce() async throws {
        let (social, _) = try await world(), reads = social.cx.caches.moderated, store = social.cx.caches.moderator
        await store.ensure(as: me)
        let said = Said()
        social.net.answer(ModerationService.probe) { _ in said.json }
        func state() -> TakenDown { reads.state(viewerDid: me, did: mira, uris: [entry], moderator: social.cx.staff) }
        func ask() async -> Bool { await reads.ask(viewerDid: me, did: mira, uris: [entry], moderator: social.cx.staff) }
        func asked() -> Int { social.net.asked(ModerationService.probe).count }
        #expect(await ask() && state() == .nothing && asked() == 1)
        #expect(store.touched.isEmpty)

        // Hidden: what stands in their own list is down without asking. What
        // the index said of the account before is from before they acted on
        // it, so that is asked again: what they did may reach further than
        // the one record.
        social.world.clock.advance(seconds: 1)
        #expect(await store.act("hide", on: check, as: me).ok)
        #expect(store.touched[mira] == social.world.clock.now() && store.index.hidden[entry] != nil)
        #expect(!state().known && !state().down)
        said.set(uris: [entry])
        #expect(await ask() && asked() == 2)
        #expect(state() == TakenDown(hidden: true))
        // Only the account was asked about: the record stands in the list.
        #expect(social.net.asked(ModerationService.probe).last?.contains("p_uris={}") == true)

        // Shown again: both answers are from before, and both are asked again.
        social.world.clock.advance(seconds: 1)
        #expect(await store.lift("7", as: me).ok)
        #expect(!state().known)
        said.set()
        #expect(await ask() && asked() == 3 && state() == .nothing)
        // Nothing done since: nothing asked again.
        #expect(await ask() && asked() == 3)

        // An account only kept off feeds reads as nothing; stopped, it is down.
        social.world.clock.advance(seconds: 1)
        #expect(await store.act("limit", on: account, as: me).ok)
        #expect(await ask() && state() == .nothing)
        social.world.clock.advance(seconds: 1)
        #expect(await store.act("stop", on: account, as: me).ok)
        said.set(dids: [mira])
        #expect(await ask() && state() == TakenDown(stopped: true))
        // A limit in a stop's place opens its pages again, once the index says so.
        social.world.clock.advance(seconds: 1)
        #expect(await store.act("limit", on: account, as: me).ok)
        #expect(!state().known)
        said.set()
        #expect(await ask() && state() == .nothing)

        // An answer asked in the same moment as the action isn't older than it.
        let before = asked()
        #expect(await store.act("dismiss", on: account, as: me).ok)
        #expect(state().known && asked() == before)

        // For anyone else the index's answer is all there is, for ten minutes.
        #expect(reads.state(viewerDid: me, did: mira, uris: [entry]) == .nothing)
        // A sign-out forgets when they acted.
        store.reset()
        #expect(store.touched.isEmpty)
    }

    // MARK: The pages

    @Test func someoneElsesTrackerTakenDown() async throws {
        let (social, _) = try await world()
        social.net.put(mira, .number, "run", ["$type": "app.ethogram.number", "name": "Run", "inputMethod": "value", "unit": "km",
                                             "createdAt": "2026-10-01T10:00:00.000Z"])
        social.net.answer(ModerationService.probe) { _ in ["dids": [], "uris": [.string(run)]] }
        let page = RemoteTrackerModel(social.cx, uri: run)
        page.start()
        await social.until { page.state == .takenDown(stopped: false) }
        await social.settle()
        // Nothing of it is read: no entries.
        #expect(page.tilesHold == nil && social.net.asked("com.atproto.repo.listRecords").allSatisfy { !$0.contains(mira) })
        #expect(page.takenTarget.type == "tracker" && page.takenTarget.did == mira && page.takenTarget.uri == run)
        page.stop()

        // The index didn't answer: nothing is shown, and Try again reads it.
        let dark = try await world().0
        dark.net.put(mira, .number, "run", ["$type": "app.ethogram.number", "name": "Run", "inputMethod": "value", "createdAt": "2026-10-01T10:00:00.000Z"])
        dark.net.fail(ModerationService.probe)
        let held = RemoteTrackerModel(dark.cx, uri: run)
        held.start()
        await dark.until { held.state == .missing(.someoneElses(.blocksUnread(online: true)), .blocks) }
        dark.net.mend(ModerationService.probe)
        held.retry(.blocks)
        await dark.until { if case .page = held.state { true } else { false } }
        held.stop()
    }

    @Test func aStoppedProfileHasNoNameForAnyoneButAModerator() async throws {
        let (social, _) = try await world()
        social.net.answer("app.bsky.actor.getProfiles") { _ in ["profiles": [["did": .string(mira), "handle": "mira.test", "displayName": "Mira Okafor"]]] }
        social.net.answer(ModerationService.probe) { _ in ["dids": [.string(mira)], "uris": []] }
        let page = ProfileModel(social.cx, did: mira)
        page.start()
        await social.until { page.blocks.down }
        await social.settle()
        #expect(page.blocks.hidden && !page.blocks.open && page.isNameless)
        #expect(page.handle.isEmpty && page.profile.displayName.isEmpty && page.person == PersonRef(did: mira, handle: ""))
        #expect(ProfilePage.handleLine(did: mira, handle: page.handle, loading: false, nameless: page.isNameless) == ProfilePage.HandleLine.none)
        // A moderator has to know whose it is to undo it.
        await social.cx.caches.moderator.ensure(as: me)
        #expect(!page.isNameless && page.blocks.down)
        await social.until { page.handle == "mira.test" }
        #expect(page.takenTarget == ReportTarget(type: "account", did: mira, handle: "mira.test", name: "Mira Okafor"))
        page.stop()
    }
}
