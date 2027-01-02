// How a tracker stands with Apple Health, for the screens (docs/ios/port/
// 25-health-opt-in.md §3.3, §4.4, §5.2, §6), and Stop everything.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthStandingTests {
    typealias V = StoreVectors

    let w = HealthWorld()
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    private func plain(_ rkey: String, _ more: JSONObject = [:]) -> RepoRecord {
        var value: JSONObject = ["$type": "app.ethogram.number", "name": .string(rkey.capitalized), "scale": 0, "inputMethod": "value",
                                 "visibility": "public", "createdAt": "2026-10-01T08:00:00.000Z"]
        value.merge(more) { _, given in given }
        let tracker = V.row("number", rkey, value)
        store.trackers.append(tracker)
        return tracker
    }

    // MARK: A tracker with none

    @Test func offersWhatItCouldUse() async {
        await world.signInThenOffline()
        let steps = plain("steps", ["unit": "steps"])
        let at = store.healthStanding(steps)
        guard case .link(let ids) = at.offer else { return #expect(Bool(false), "\(at.offer)") }
        #expect(ids.contains("steps") && at.hasSection && at.choice == nil && !at.isUsedHere)
        let glasses = store.healthStanding(plain("water", ["unit": "glasses"]))
        #expect(glasses.offer == .newTrackerOnly(preset: "water", unit: "glasses") && glasses.hasSection)

        w.health.setAvailable(false)
        #expect(!store.healthIsAvailable && !store.healthStanding(steps).hasSection)
        // One linked still says why it doesn't fill in here.
        let linked = store.healthStanding(w.link("linked", "steps"))
        #expect(linked.hasSection)
        #expect(await linked.state(store.healthDeviceFacts(for: linked.tracker)) == .unavailableHere(
            HealthLinkSummary(preset: "steps", read: true, save: false, figures: .device(locked: false))))
    }

    // MARK: One that has one

    @Test func countsForTheWords() async throws {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-16")
        w.entry(steps, "2026-10-16", 900, auto: true)
        w.entry(steps, "2026-10-12", 40)
        w.health.set("steps", ["2026-10-18": 300, "2026-10-16": 900, "2026-10-14": 5, "2026-10-13": 6, "2026-10-12": 7])
        await store.reconcileRecentDays()
        let at = store.healthStanding(steps)
        // Today's is copied by now, as well as the 16th's.
        #expect(at.facts.copiedCount == 2 && at.facts.hasManualEntries && at.hasFigures && at.isUsedHere)
        // The 12th was logged by hand, and what is an entry already isn't copied again.
        #expect(at.earlier == .init(count: 2, firstDay: "2026-10-13", isFar: false))
        #expect(at.choice == HealthChoice(preset: "steps", read: true, save: false, destination: .tracker, copyPast: false))
        #expect(at.otherCopies == 0 && store.healthTrackers.map(\.uri) == [steps.uri])

        // Nothing from before the history it shares.
        w.device.update(steps.uri) { $0.limitedFrom = "2026-10-14" }
        #expect(store.healthStanding(steps).earlier == .init(count: 1, firstDay: "2026-10-14", isFar: false))
    }

    @Test func whatAppleHealthSays() async {
        await world.signInThenOffline()
        let water = w.link("water", "water", .both)
        #expect(await store.healthDeviceFacts(for: water)
            == HealthDeviceFacts(available: true, request: .unnecessary, save: .allowed, hasFigures: false, device: .iPhone))
        w.health.setSaveStatus(.denied)
        w.health.setRequestStatus(.shouldRequest)
        w.health.setLimit("water", "2026-10-02")
        #expect(await store.askHealth(read: ["water"], save: ["water"])
            == HealthAnswer(request: .shouldRequest, save: .denied, limitedFrom: "2026-10-02"))
        #expect(await store.healthStanding(water).state(store.healthDeviceFacts(for: water)) == .needsAccess(
            HealthLinkSummary(preset: "water", read: true, save: true, figures: .device(locked: false))))
        // Not used here: Apple Health isn't asked.
        let other = w.link("other", "steps", here: false)
        #expect(await store.healthDeviceFacts(for: other).request == .unknown)
    }

    @Test func readsBeforeItSaysNothingYet() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps")
        w.health.set("steps", "2026-10-18", 300)
        await store.readHealth(steps.uri)
        #expect(w.shown(steps) == ["18 = 300 auto"])
    }

    @Test func countsWhatItSaved() async throws {
        await world.signInThenOffline()
        let water = w.link("water", "water", .write)
        let row = w.entry(water, "2026-10-18", 250)
        try await w.health.save(row, of: water, link: #require(store.healthStanding(water).link), editedAt: .now)
        #expect(await store.savedToHealth(water.uri) == 1)
        w.health.setLocked(true)
        #expect(await store.savedToHealth(water.uri) == nil)
        #expect(await store.savedToHealth(w.link("steps", "steps").uri) == 0)
    }

    /// What a delete or a stop may offer to take out.
    @Test func whatItCouldTakeOut() async throws {
        await world.signInThenOffline()
        let water = w.link("water", "water", .both), row = w.entry(water, "2026-10-18", 250)
        #expect(await store.healthSaved(water.uri) == HealthSaved(count: 0, canRemove: true))
        try await w.health.save(row, of: water, link: #require(store.healthStanding(water).link), editedAt: .now)
        #expect(await store.healthSaved(water.uri) == HealthSaved(count: 1, canRemove: true))
        w.health.setSaveStatus(.denied)
        #expect(await store.healthSaved(water.uri) == HealthSaved(count: 1, canRemove: false))
        w.health.setLocked(true)
        #expect(await store.healthSaved(water.uri).count == nil)
        #expect(await store.healthSaved(plain("steps").uri) == HealthSaved(count: 0, canRemove: false))
    }

    /// Its posts and its files while its figures may not leave this device.
    @Test func whatStaysHere() async {
        await world.signInThenOffline()
        let none = SettingsWords.Export(csv: false, json: false, note: "Nothing logged yet."), some = SettingsWords.Export(csv: true, json: true, note: "A file.")
        let left = HealthWords.notInExport(.iPhone)
        let steps = store.healthStanding(w.link("steps", "steps"))
        #expect(steps.staysHere && steps.noPosts == HealthWords.noPosts(copies: false, .iPhone))
        #expect(steps.exportNote(none) == left && steps.exportNote(some) == "A file. \(left)")
        let copied = store.healthStanding(w.link("copied", "steps", copiesFrom: "2026-10-16"))
        #expect(!copied.staysHere && copied.noPosts == HealthWords.noPosts(copies: true, .iPhone) && copied.exportNote(some) == some.note)
        // Logged by hand and only saved, linked on another device, or not at all.
        let saved = store.healthStanding(w.link("water", "water", .write))
        #expect(saved.noPosts == nil)
        #expect(!store.healthStanding(w.link("other", "steps", here: false)).staysHere)
        let byHand = store.healthStanding(plain("plain"))
        #expect(!byHand.staysHere && byHand.noPosts == nil && byHand.exportNote(none) == none.note)
    }

    /// What a tracker's page says of it (§7).
    @Test func whatItsPageSays() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps"), at = store.healthStanding(steps)
        #expect(at.counts == "Apple Health · Steps" && at.figures == "On this iPhone only")
        #expect(at.nothingYet == HealthPresets.preset("steps").map(HealthWords.nothingYet))
        w.health.set("steps", "2026-10-18", 300)
        await store.readHealth(steps.uri)
        #expect(store.healthStanding(steps).nothingYet == nil)
        let copied = w.link("copied", "steps", copiesFrom: "2026-10-16")
        #expect(store.healthStanding(copied).figures == "Copied in")
        // A type shared from a day on has earlier days it can say are blank.
        w.device.update(copied.uri) { $0.limitedFrom = "2026-10-14" }
        #expect(store.healthStanding(copied).nothingYet == nil)
        let elsewhere = store.healthStanding(w.link("other", "steps", here: false))
        #expect(elsewhere.counts == "Apple Health · Steps" && elsewhere.figures == "On another device" && elsewhere.nothingYet == nil)
        let saved = store.healthStanding(w.link("water", "water", .write))
        #expect(saved.counts == nil && saved.figures == nil && saved.nothingYet == nil)
        let byHand = store.healthStanding(plain("plain"))
        #expect(byHand.counts == nil && byHand.figures == nil)
    }

    /// New tracker's way in: one write, with its link in it.
    @Test func linkedAsItIsMade() async throws {
        await world.signInThenOffline()
        let made = try #require(store.createTracker(.number, fields: ["name": "Steps", "inputMethod": "value", "unit": "steps", "scale": 0]))
        let choice = HealthChoice(preset: "steps", read: true, save: false, destination: .device, copyPast: false)
        #expect(store.applyHealth(HealthApply(choice: choice, linkIn: .record), to: made.uri))
        let puts = store.outbox.ops(for: V.me).filter { $0.rkey == made.rkey }
        #expect(puts.count == 1 && puts.first?.record?["health"]?.objectValue?["metric"] == "steps")
        #expect(store.healthStanding(try #require(store.tracker(byUri: made.uri))).isUsedHere)
    }

    // MARK: Joining a challenge

    private func challenge(_ start: String?, in space: String? = nil) -> ChallengeRef {
        V.row("challenge", "c1", space: space, ["name": "Step up", "substrate": "number", "startDate": start.map(JSONValue.string) ?? .null])
    }

    /// The tracker as the store has it now.
    private func now(_ tracker: TrackerRef) -> TrackerRef { store.tracker(byUri: tracker.uri) ?? tracker }

    @Test func countsOnlyOnceItIsCopiedIn() async throws {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps"), water = w.link("water", "water", copiesFrom: "2026-10-16"), byHand = plain("plain")
        w.health.set("steps", ["2026-10-18": 300, "2026-10-17": 80, "2026-10-14": 5, "2026-10-13": 6])
        let begun = challenge("2026-10-14T00:00:00.000Z"), all = [steps, water, byHand]
        let cards = store.healthJoinCards(begun, all)
        #expect(cards.keys.sorted() == [steps.uri] && cards[steps.uri]?.checkbox?.description
            == "Each day’s steps from 14 October becomes public data, like an unlisted link.")
        #expect(await store.healthJoinCards(begun, all, facts: store.healthJoinFacts(all)) == cards)

        #expect(store.copyHealth(of: steps.uri, into: begun))
        await world.settle()
        let link = try #require(store.healthStanding(now(steps)).link), copy = try #require(w.device.entry(steps.uri)?.receipt?.copy)
        #expect(link.publish == true && link.publishFrom == "2026-10-18" && link.direction == .read)
        #expect(copy.origin == .challengeJoin && copy.copyPast && copy.pastFrom == "2026-10-14" && copy.from == "2026-10-18")
        // From its first day, and not before.
        #expect(w.stored(steps).filter { $0.contains("auto") } == ["14 = 5 auto past", "17 = 80 auto past", "18 = 300 auto"])
        #expect(store.healthJoinCards(begun, all.map(now)).isEmpty)
        // One that couldn't be read any more isn't agreed to.
        #expect(!store.copyHealth(of: byHand.uri, into: begun) && !store.copyHealth(of: "at://gone", into: begun))
    }

    @Test func aLaterStartCopiesFromThen() async throws {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps")
        w.health.set("steps", "2026-10-18", 300)
        #expect(store.copyHealth(of: steps.uri, into: challenge("2026-11-01")))
        await world.settle()
        #expect(store.healthStanding(now(steps)).link?.publishFrom == "2026-11-01" && w.stored(steps).isEmpty)
    }

    @Test func whatCantCountAsThingsAre() async {
        await world.signInThenOffline()
        let other = w.link("other", "steps", here: false), steps = w.link("steps", "steps")
        let cards = store.healthJoinCards(challenge(nil), [other, steps])
        #expect(cards[other.uri]?.disabledReason == HealthWords.joinElsewhere && cards[steps.uri]?.checkbox != nil)
        // Apple Health is asked before it says that it would ask again.
        w.health.setRequestStatus(.shouldRequest)
        let facts = await store.healthJoinFacts([other, steps])
        #expect(facts.keys.sorted() == [steps.uri])
        #expect(store.healthJoinCards(challenge(nil), [steps], facts: facts)[steps.uri]?.disabledReason
            == HealthWords.joinNeedsAccess(tracker: "Steps", .iPhone))
        // A group's board reads what is in the group's space.
        let group = store.healthJoinCards(challenge(nil, in: V.group), [steps])
        #expect(group[steps.uri]?.checkbox?.description.hasSuffix("goes into the challenge’s private space.") == true)
    }

    @Test func beforeItIsMade() async {
        await world.signInThenOffline()
        let run = HealthDraftTests.pick("workout-run"), fields = FormsFixture.built(run)
        for (place, repo) in [(CreateTrackerState.Plan.Destination.repo, HealthRepo.publicRepo), (.newPersonalSpace, .personalSpace),
                              (.space(V.group), .groupSpace)] {
            let facts = store.healthStanding(store.healthDraft(.dataset, fields: fields, in: place)).facts
            #expect(facts.repo == repo && facts.sport == "run" && facts.scope != nil && !facts.hasOtherReader && facts.name == run.name)
        }
        #expect(store.trackers.isEmpty)
        w.link("long", "workout", value: ["name": "Long runs", "entryMode": "workout", "sport": "run"], collection: "dataset")
        #expect(store.healthReaderName(.run) == "Long runs" && store.healthReaderName(.ride) == nil)
        #expect(store.healthStanding(store.healthDraft(.dataset, fields: fields, in: .repo)).facts.hasOtherReader)
    }

    @Test func namesOnlyWhatIsNew() async {
        await world.signInThenOffline()
        w.health.setUnasked(["calories", "route"])
        let reads = HealthWorkoutReads(sport: "run", columns: ["distance", "hr", "calories"], route: true)
        #expect(await store.healthReadsUnasked(reads) == HealthWorkoutReads(sport: "run", columns: ["calories"], route: true))
    }

    // MARK: Stop everything

    @Test(arguments: [false, true]) func stopsEverything(_ deletes: Bool) async throws {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-16"), water = w.link("water", "water", .both)
        let elsewhere = w.link("elsewhere", "caffeine", .write, here: false), pulse = plain("pulse")
        store.applyHealth(HealthApply(choice: HealthChoice(preset: "restingHeartRate", read: true, save: false, destination: .device, copyPast: false),
                                      linkIn: .device), to: pulse.uri)
        await world.settle()
        w.entry(steps, "2026-10-16", 900, auto: true)
        w.entry(steps, "2026-10-12", 40)
        for (tracker, value) in [(water, 250), (elsewhere, 80)] {
            let row = w.entry(tracker, "2026-10-17", value)
            try await w.health.save(row, of: tracker, link: #require(store.healthStanding(tracker).link), editedAt: .now)
        }
        #expect(store.healthTrackers.count == 4)
        // One in a space that didn't load, and another account's.
        let away = V.uri(in: V.group, "number", "away"), theirs = "at://did:plc:mira/app.ethogram.number/steps"
        for uri in [away, theirs] { w.device.update(uri) { $0.syncHere = true; $0.metric = "steps" } }

        store.stopHealthEverywhere(deleteCopied: deletes, removeSaved: deletes)
        await world.settle()
        #expect(store.healthTrackers.isEmpty && Array(w.device.state.trackers.keys) == [theirs])
        #expect(store.trackers.allSatisfy { $0.value["health"] == nil })
        #expect(w.stored(steps) == (deletes ? ["12 = 40"] : ["12 = 40", "16 = 900 auto"]))
        #expect(w.health.saved(for: water.uri).isEmpty == deletes && w.health.saved(for: elsewhere.uri).isEmpty == deletes)
        // Said once, for both.
        #expect(world.messages == (deletes ? ["Removed 2 from Apple Health."] : []))
    }

    /// One went and one couldn't: one toast says both, beside what the sheet
    /// said as it closed.
    @Test func saysWhatWentAndWhatDidnt() async throws {
        await world.signInThenOffline()
        let water = w.link("water", "water", .write), caffeine = w.link("coffee", "caffeine", .write)
        for tracker in [water, caffeine] {
            try await w.health.save(w.entry(tracker, "2026-10-17", 80), of: tracker, link: #require(store.healthStanding(tracker).link), editedAt: .now)
        }
        w.health.setRefused("delete all coffee")
        store.stopHealthEverywhere(deleteCopied: false, removeSaved: true)
        world.toasts.push(HealthWords.stoppedEverything)
        await world.settle()
        #expect(world.messages == [HealthWords.stoppedEverything,
                                   "Removed 1 from Apple Health, but couldn’t remove the rest. You can remove it in Apple Health."])
        #expect(world.toasts.toasts.allSatisfy { !$0.leaving })
    }

    @Test func removesWhatADeletedTrackerSaved() async throws {
        await world.signInThenOffline()
        let water = w.link("water", "water", .write)
        try await w.health.save(w.entry(water, "2026-10-18", 250), of: water, link: #require(store.healthStanding(water).link), editedAt: .now)
        store.removeSavedToHealth(from: water.uri)
        await store.deleteTracker(water)
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty && world.messages.contains("Removed 1 from Apple Health."))
    }
}
