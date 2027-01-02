// 13-screens-social-you.md §7: what a challenge's page does with your records:
// joining, inviting, editing, leaving and deleting. The words and the rules are
// `ChallengePageTests`' and `ChallengeSheetsTests`'.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let crew = StoreVectors.group
private let putMember = "com.atproto.memberspace.putMembers"

@MainActor struct ChallengePageModelTests {
    private var now: Date { JSDate.parse("2026-10-18T19:20:00.000Z", cal: StoreVectors.london)! }
    private let hers = "at://did:plc:mira/app.ethogram.challenge/3kc1"

    /// Reach 100 km, in km at scale 1.
    private func km(_ more: JSONObject = [:]) -> JSONObject {
        let goal: JSONValue = ["type": "reach", "aggregation": "sum", "targetValue": 1000]
        let value: JSONObject = ["name": "Autumn km", "substrate": "number", "startDate": "2026-10-01T12:00:00.000Z",
                                 "endDate": "2026-10-31T12:00:00.000Z", "visibility": "public", "goal": goal,
                                 "template": ["inputMethod": "value", "unit": "km", "scale": 1, "color": "plum"]]
        return value.merging(more) { $1 }
    }

    private func run(_ social: SocialWorld, _ more: JSONObject = [:]) -> RepoRecord {
        var run = social.world.create(.number, "run", name: "Run")
        run.value.merge(["inputMethod": "value", "unit": "km", "scale": 1, "visibility": "public"].merging(more) { $1 }) { $1 }
        social.store.trackers = [run]
        return run
    }

    /// Mira's, read from her host.
    private func open(_ more: JSONObject = [:]) async throws -> (SocialWorld, ChallengePageModel, RepoRecord) {
        let social = try await SocialWorld()
        await social.world.signIn()
        let run = run(social)
        social.net.put(mira, .challenge, "3kc1", km(more))
        social.net.answer("app.bsky.actor.getProfiles") { _ in
            ["profiles": [["did": .string(mira), "handle": "mira.test", "displayName": "Mira Okafor"],
                          ["did": .string(jonas), "handle": "jonas.test"]]]
        }
        let model = ChallengePageModel(social.cx, uri: hers)
        #expect(model.state == .loading)
        model.start()
        await social.until { self.shown(model) != nil }
        await social.settle()
        return (social, model, run)
    }

    /// Yours, public.
    private func mine(_ more: JSONObject = [:]) async throws -> (SocialWorld, ChallengePageModel, RepoRecord) {
        let social = try await SocialWorld()
        await social.world.signIn()
        let run = run(social), made = try #require(social.store.createChallenge(km(more), space: nil))
        let model = ChallengePageModel(social.cx, uri: made.uri)
        model.start()
        await social.settle()
        return (social, model, run)
    }

    private func shown(_ model: ChallengePageModel) -> ChallengeRef? { if case .page(let challenge) = model.state { challenge } else { nil } }
    private func facts(_ model: ChallengePageModel, _ foot: PageFoot = PageFoot(main: FootAction(kind: .sheet, label: "Log Run"))) throws
        -> ChallengePage.Facts {
        model.facts(try #require(shown(model)), now: now) { _ in foot }
    }
    private func said(_ social: SocialWorld) -> [String] { social.cx.toasts.toasts.filter { !$0.leaving }.map(\.message) }
    private func foot(_ facts: ChallengePage.Facts) -> ChallengePage.Foot { ChallengePage.foot(facts, now: now, cal: StoreVectors.london) }

    // MARK: Joining

    @Test func joiningWithOneOfYours() async throws {
        let (social, model, run) = try await open()
        let before = try facts(model)
        #expect(!before.joined && !before.owner && before.mainKind == nil && foot(before).join == .join && !foot(before).invite)
        #expect(model.reportTarget(before.challenge)?.name == "Mira Okafor" && model.reportTarget(before.challenge)?.label == "Autumn km")
        model.joinFromLink(before, now: now)
        #expect(model.sheet == .join && model.joining?.choice == run.uri)
        await model.join()
        #expect(model.sheet == nil && model.joins == 1 && said(social) == ["You joined Autumn km. Run counts for it."])
        #expect(model.participation?.value["joinedVia"] == "bind" && model.participation?.value["displayName"] == "Sam Reed")
        let after = try facts(model)
        #expect(after.mainKind == "sheet" && foot(after).main && foot(after).invite && foot(after).join == nil && after.tracker?.uri == run.uri)
        // Asking to join one you are in opens nothing.
        model.joinFromLink(after, now: now)
        #expect(model.sheet == nil && model.copy(after.challenge) == nil)
        model.stop()
    }

    @Test func joiningWithACopy() async throws {
        let (social, model, _) = try await open()
        await social.store.createCheckin(name: "Evening")
        model.openJoin()
        model.choose(JoinModel.copyValue)
        let asked = model.joinModel(try #require(shown(model)))
        #expect(model.joining?.offersCheckin(asked, inSpace: false) == true)
        await model.join()
        let copy = try #require(model.tracker)
        #expect(copy.value["color"] == "plum" && said(social).last == "You joined Autumn km with a new tracker.")
        #expect(social.store.checkinList.first?.trackers == [copy.uri] && model.participation?.value["joinedVia"] == "clone")
        #expect(model.copy(try #require(shown(model)))?.uri == copy.uri)

        // Leaving takes the copy only when asked to.
        model.openLeave()
        model.dropsCopy = true
        let question = model.leaveQuestion(try facts(model))
        #expect(question.offersCopy && question.deletesCopy && question.ask.go == "Leave and delete")
        await model.leave(try facts(model))
        #expect(model.sheet == nil && model.participation == nil && social.store.tracker(byUri: copy.uri) == nil)
        #expect(said(social).last == "You left Autumn km. Your copy is deleted.")
        // Its words stay while the sheet goes, and joining again takes them down.
        #expect(model.leaveQuestion(try facts(model)) == question)
        model.openJoin()
        #expect(!said(social).contains("You left Autumn km. Your copy is deleted."))
        model.stop()
    }

    /// Leaving with the copy reads the check-ins, never read so far, to take it
    /// out of them. Another account is in by the time they answer: it isn't told
    /// that it left anything.
    @Test func leavingAsTheAccountChanges() async throws {
        let (social, model, _) = try await open()
        model.openJoin()
        model.choose(JoinModel.copyValue)
        await model.join()
        model.openLeave()
        model.dropsCopy = true
        social.store.known.remove(.checkins)
        #expect(!social.store.isKnown(.checkins) && said(social).count == 1)
        let gate = social.world.services.hold { $0.reads(.checkins) }, facts = try facts(model)
        let leaving = Task { await model.leave(facts) }
        await social.until { gate.isWaiting }
        await social.change(to: "did:plc:other")
        gate.open()
        await leaving.value
        #expect(!said(social).contains { $0.hasPrefix("You left") })
        model.stop()
    }

    /// 25 §3.5: figures that stay on this device can't count until they are
    /// copied in, which only the box says yes to.
    @Test func joiningWithOneAppleHealthFillsIn() async throws {
        let apple = FakeHealth(), social = try await SocialWorld(health: { _ in StoreHealth(source: apple, access: apple, flags: HealthCase.flags) })
        await social.world.signIn()
        let store = social.store
        var steps = social.world.create(.number, "steps", name: "Steps")
        steps.value.merge(["inputMethod": "value", "unit": "steps", "scale": 0, "visibility": "public"]) { $1 }
        store.trackers = [steps]
        #expect(store.applyHealth(HealthApply(choice: HealthChoice(preset: "steps", read: true, save: false, destination: .device, copyPast: false),
                                              linkIn: .record), to: steps.uri))
        apple.set("steps", ["2026-10-18": 300, "2026-10-14": 900])
        let made = km(["name": "Step up", "startDate": "2026-10-14T12:00:00.000Z", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 90000],
                       "template": ["inputMethod": "value", "unit": "steps", "scale": 0]])
        social.net.put(mira, .challenge, "3kc1", made)
        let model = ChallengePageModel(social.cx, uri: hers)
        model.start()
        await social.until { self.shown(model) != nil }
        await social.settle()

        // Apple Health would ask again: it can't be picked, and the copy is.
        apple.setRequestStatus(.shouldRequest)
        model.openJoin()
        await social.settle()
        let challenge = try #require(shown(model))
        #expect(model.joinCards(challenge)[steps.uri]?.disabledReason != nil && model.joining?.choice == JoinModel.copyValue)
        model.choose(steps.uri)
        #expect(model.joining?.choice == JoinModel.copyValue)

        apple.setRequestStatus(.unnecessary)
        model.sheet = nil
        model.openJoin()
        await social.settle()
        let cards = model.joinCards(challenge)
        #expect(model.joining?.choice == steps.uri && model.joining?.blocker(cards) == cards[steps.uri]?.blocker && cards[steps.uri]?.checkbox != nil)
        // It waits for the box.
        await model.join()
        #expect(model.participation == nil && model.sheet == .join && store.healthStanding(steps).link?.publish != true)
        model.copiesHealth(steps.uri, true)
        await model.join()
        await social.settle()
        #expect(model.sheet == nil && model.tracker?.uri == steps.uri && model.joining?.busy != true)
        let now = try #require(store.tracker(byUri: steps.uri))
        #expect(store.healthStanding(now).link?.publish == true && store.healthStanding(now).entry?.receipt?.copy?.origin == .challengeJoin)
        #expect(store.entries(for: steps.uri).compactMap(\.entry.date).sorted() == ["2026-10-14", "2026-10-18"])
        model.stop()
    }

    @Test func leavingKeepsYourTracker() async throws {
        let (social, model, run) = try await open()
        model.openJoin()
        await model.join()
        model.openLeave()
        #expect(!model.leaving(try #require(shown(model))).copy)
        await model.leave(try facts(model))
        #expect(social.store.tracker(byUri: run.uri) != nil && model.participation == nil && !model.isConfirming)
        #expect(said(social).last == "You left Autumn km. Run and everything in it stay yours.")
        model.stop()
    }

    // MARK: Inviting

    @Test func inviting() async throws {
        let (social, model, _) = try await mine(["allowlist": [.string(me), .string(jonas)]])
        await social.until { model.invited.first?.handle == "" || !model.invited.isEmpty }
        let mine = try #require(shown(model))
        #expect(model.invited.map(\.did) == [jonas] && model.reportTarget(mine) == nil && model.isOwner)
        model.openInvite()
        #expect(model.sheet == .invite && model.picker.state.verb == .invite)
        #expect(await model.invite() == .search && model.sheet == .invite)
        model.picker.hold([PickedPerson(did: mira, handle: "mira.test", displayName: "Mira Okafor")])
        #expect(await model.invite() == .post([Mention(did: mira, handle: "mira.test")]))
        // It counts her before the post says so.
        #expect(model.sheet == nil && shown(model)?.value["allowlist"] == [.string(me), .string(jonas), .string(mira)])
        await social.set(online: false)
        model.openInvite()
        #expect(model.picker.state.chosen.isEmpty)
        #expect(await model.invite() == .stay && said(social).last == "Sharing to Bluesky needs a connection." && model.sheet == .invite)
        model.stop()
    }

    /// Each is asked for by name, 25 at a time: a record naming ten thousand
    /// would ask four hundred times each time its page opens.
    @Test func aChallengeThatNamesEveryone() async throws {
        let everyone = (0 ..< 10_000).map { JSONValue.string("did:plc:p\($0)") }
        let (social, model, _) = try await mine(["allowlist": .array(everyone)])
        #expect(model.invited.count == 500 && model.invited.last?.did == "did:plc:p499")
        await social.until { social.net.asked("app.bsky.actor.getProfiles").count == 20 }
        await social.settle()
        #expect(social.net.asked("app.bsky.actor.getProfiles").count == 20)
        model.stop()
    }

    @Test func addingPeopleToItsGroup() async throws {
        let social = try await SocialWorld.inGroups([SocialWorld.Net.row(crew, me, .folder, "self", ["name": "Crew", "members": []])])
        let made = try #require(social.store.createChallenge(km(), space: crew))
        let model = ChallengePageModel(social.cx, uri: made.uri)
        model.start()
        await social.settle()
        let inSpace = try facts(model).inSpace
        #expect(model.picker.state.verb == .add && inSpace && model.invited.isEmpty)
        model.openInvite()
        model.picker.hold([PickedPerson(did: jonas, handle: "jonas.test", displayName: "Jonas")])
        #expect(await model.invite() == .stay && model.sheet == nil)
        #expect(said(social).last == "Jonas is in the circle now." && social.repo.calls.last { $0.nsid == putMember }?.people == [jonas])
        model.stop()
    }

    /// Another account is in while the first is still on its way: the rest
    /// aren't asked for in its name, and nobody is said to be in.
    @Test func whoIsLeftIsNotAddedAsSomeoneElse() async throws {
        let social = try await SocialWorld.inGroups([SocialWorld.Net.row(crew, me, .folder, "self", ["name": "Crew", "members": []])])
        let made = try #require(social.store.createChallenge(km(), space: crew))
        let model = ChallengePageModel(social.cx, uri: made.uri)
        model.start()
        await social.settle()
        model.openInvite()
        model.picker.hold([PickedPerson(did: jonas), PickedPerson(did: mira)])
        let gate = social.repo.hold(putMember)
        let inviting = Task { await model.invite() }
        await social.until { gate.isWaiting }
        await social.change(to: "did:plc:other")
        await social.world.spaces.initialize(did: "did:plc:other")
        gate.open()
        #expect(await inviting.value == .stay)
        #expect(social.repo.calls.filter { $0.nsid == putMember }.map(\.people) == [[jonas]] && said(social).isEmpty)
        model.stop()
    }

    // MARK: Editing and deleting

    @Test func editing() async throws {
        let (social, model, _) = try await mine()
        model.openJoin()
        model.choose(JoinModel.copyValue)
        await model.join()
        model.openEdit(try facts(model), now: now)
        model.edit(.name, " ")
        let nameless = model.saveEdit(try facts(model), now: now)
        #expect(nameless == .name && model.editing?.error(.name) == "Give it a name." && model.sheet == .edit)
        model.edit(.name, "October km")
        model.edit(.about, "Any pace.")
        model.edit(.end, "2026-11-08")
        let named = model.saveEdit(try facts(model), now: now)
        #expect(named == nil && model.sheet == nil && said(social).last == "October km is saved.")
        let saved = try #require(shown(model)).value
        #expect(saved["name"] == "October km" && saved["description"] == "Any pace." && saved["endDate"]?.stringValue?.hasPrefix("2026-11-08") == true)
        #expect(saved["goal"] == km()["goal"] && saved["startDate"] == km()["startDate"])
        // Emptied, what it is about goes.
        model.openEdit(try facts(model), now: now)
        model.edit(.about, "")
        let plain = model.saveEdit(try facts(model), now: now)
        #expect(plain == nil && shown(model)?.value["description"] == nil)
        model.stop()
    }

    /// The copy made for it moves with its target.
    @Test func aNewTarget() async throws {
        let start: JSONValue = "2026-10-25T12:00:00.000Z"
        let (_, model, _) = try await mine(["startDate": start])
        model.openJoin()
        model.choose(JoinModel.copyValue)
        await model.join()
        let facts = try facts(model), shown = ChallengePage.Facts(
            challenge: facts.challenge, board: facts.board, participation: facts.participation, tracker: facts.tracker, ownRecords: .known,
            myDid: me, appViewLive: true, people: .init(count: 1, answered: true))
        #expect(shown.others == 0)
        model.openEdit(shown, now: now)
        model.edit(.target, "120")
        #expect(model.saveEdit(shown, now: now) == nil)
        #expect(self.shown(model)?.value["goal"]?.objectValue?["targetValue"] == 1200)
        #expect(model.tracker?.value["goal"]?.objectValue?["targetValue"] == 1200)
        model.stop()
    }

    @Test func deletingIt() async throws {
        let (social, model, run) = try await mine()
        model.openJoin()
        await model.join()
        model.openDelete()
        model.delete()
        #expect(model.sheet == nil && social.store.challenges.isEmpty && social.store.participations.isEmpty)
        #expect(social.store.tracker(byUri: run.uri) != nil && said(social).last == "Autumn km is deleted.")
        // The page goes as it was, not saying it is gone.
        #expect(shown(model)?.value["name"] == "Autumn km")
        model.stop()
    }

    // MARK: One that can't be shown

    @Test func oneThatIsGone() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let run = run(social)
        social.store.joinChallenge(challengeUri: hers, trackerUri: run.uri, substrate: "number", joinedVia: "bind", displayName: "Sam")
        let model = ChallengePageModel(social.cx, uri: hers)
        model.start()
        await social.until { model.state != .loading }
        guard case .unavailable(let why) = model.state else {
            Issue.record("it shows it")
            return
        }
        #expect(why.title == "This challenge is gone" && why.actions == [.remove] && !why.undoes)
        #expect(model.remove(why) && model.participation == nil && said(social) == [ChallengePage.removedToast])
        #expect(social.cx.toasts.toasts.last?.action == nil && model.state == .unavailable(why) && !model.remove(why))
        model.stop()
    }

    /// It may come back, so clearing your place in it can be undone.
    @Test func oneThatCantBeReached() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let run = run(social)
        social.store.joinChallenge(challengeUri: hers, trackerUri: run.uri, substrate: "number", joinedVia: "bind", displayName: "Sam")
        let place = try #require(social.store.participations.first?.value)
        social.net.fail("com.atproto.repo.getRecord")
        let model = ChallengePageModel(social.cx, uri: hers)
        model.start()
        await social.until { model.state != .loading }
        guard case .unavailable(let why) = model.state else {
            Issue.record("it shows it")
            return
        }
        #expect(why.actions == [.retry, .remove] && why.undoes && model.remove(why) && social.store.participations.isEmpty)
        social.cx.toasts.toasts.last?.action?.perform()
        var back = try #require(social.store.participations.first?.value)
        back["createdAt"] = place["createdAt"]
        #expect(back == place)

        // Tried again, it is there.
        let again = ChallengePageModel(social.cx, uri: hers)
        again.start()
        await social.until { again.state != .loading }
        social.net.mend("com.atproto.repo.getRecord")
        social.net.put(mira, .challenge, "3kc1", km())
        again.retry()
        await social.until { self.shown(again) != nil }
        again.stop()
        model.stop()
    }

    /// One a moderator took down (web D-66): the page says so, and whoever
    /// joined it can take it off their list, with Undo, since it may be
    /// shown again (`Challenge.jsx#OffYourList`).
    @Test func oneAModeratorTookDown() async throws {
        let social = try await SocialWorld(), hers = hers
        await social.world.signIn()
        let run = run(social)
        social.net.put(mira, .challenge, "3kc1", km())
        social.net.answer(ModerationService.probe) { _ in ["dids": [], "uris": [.string(hers)]] }
        social.store.joinChallenge(challengeUri: hers, trackerUri: run.uri, substrate: "number", joinedVia: "bind", displayName: "Sam")
        let place = try #require(social.store.participations.first?.value)
        let model = ChallengePageModel(social.cx, uri: hers)
        model.start()
        await social.until { model.state == .takenDown(stopped: false) }
        #expect(model.hasPlace)
        #expect(model.removeTakenDown() && social.store.participations.isEmpty && said(social) == [ChallengePage.removedToast])
        // Nothing left to clear, and the page still says it was taken down.
        #expect(!model.hasPlace && !model.removeTakenDown() && model.state == .takenDown(stopped: false))
        social.cx.toasts.toasts.last?.action?.perform()
        var back = try #require(social.store.participations.first?.value)
        back["createdAt"] = place["createdAt"]
        #expect(back == place && model.hasPlace)
        model.stop()

        // Someone who never joined it has nothing to take off.
        let other = try await SocialWorld()
        await other.world.signIn()
        other.net.put(mira, .challenge, "3kc1", km())
        other.net.answer(ModerationService.probe) { _ in ["dids": [.string(mira)], "uris": []] }
        let page = ChallengePageModel(other.cx, uri: hers)
        page.start()
        await other.until { page.state == .takenDown(stopped: true) }
        #expect(!page.hasPlace && !page.removeTakenDown() && other.cx.toasts.toasts.isEmpty)
        page.stop()
    }

    @Test func aVisitorsPage() async throws {
        let social = try await SocialWorld()
        social.net.put(mira, .challenge, "3kc1", km())
        let model = ChallengePageModel(social.cx, uri: hers)
        model.start()
        await social.until { self.shown(model) != nil }
        let facts = try facts(model)
        #expect(facts.signedOut && !facts.owner && foot(facts).isEmpty && !model.isOwner)
        model.openJoin()
        #expect(model.sheet == nil)
        model.stop()
        let group = ChallengePageModel(social.cx, uri: "\(crew)/\(me)/app.ethogram.challenge/3kc2")
        guard case .unavailable(let why) = group.state else {
            Issue.record("a group's opened to a visitor")
            return
        }
        #expect(why.title == "This challenge can’t be shown" && why.actions == [.home])
    }
}
