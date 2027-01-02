// First run's work over the real stores (docs/ios/port/11-screens-home-checkin.md
// §9.3, §9.4; `src/screens/onboarding/FirstRun.jsx`): what Finish writes and in
// what order, each thing once; where it leaves; skipping; a replay; the
// Bluesky profile and the invite; and an account that changes under it.

import Foundation
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor struct FirstRunViewModelTests {
    private static let london = TimeZone(identifier: "Europe/London") ?? .gmt

    /// The app at first run's first step, with its model followed as the
    /// screen follows it.
    @MainActor private final class Rig {
        let app: AppContainer
        let model: FirstRunViewModel
        private let following: Task<Void, Never>

        init(_ words: String, zone: TimeZone = FirstRunViewModelTests.london) async throws {
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
            let app = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: zone))
            await app.start()
            for _ in 0..<1000 where app.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
            // As the gate has it: up, and for as long as it says so.
            app.router.gate(.onboarding)
            let model = FirstRunViewModel(app.social, device: app.device, onboarding: app.onboarding, router: app.router)
            self.app = app
            self.model = model
            following = Task { await model.keepUp() }
            try await wait { app.onboarding.open }
        }

        deinit { following.cancel() }

        var store: TrackerStore { app.store }

        func wait(_ isDone: () -> Bool) async throws {
            for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(isDone())
        }

        func idea(_ label: String) throws -> FirstRunIdea {
            try #require((FirstRunIdeas.ideas + FirstRunIdeas.ideaGroups().flatMap(\.ideas)).first { $0.label == label })
        }

        func pick(_ labels: String...) throws {
            for label in labels { model.state.pick(try idea(label), true) }
        }

        /// Says who can see each health one, which has no default (D-35).
        func answer() { for idea in model.state.stillToPick { model.state.setVisibility(idea, .unlisted) } }

        func names(_ uris: [String]?) -> [String] {
            (uris ?? []).map { uri in store.trackers.first { $0.uri == uri }?.tracker.name ?? uri }
        }

        /// What the account's host holds, once everything queued is sent.
        func sent(_ collection: TrackerCollection) async throws -> [JSONObject] {
            try await wait { app.sync.pending == 0 }
            let did = try #require(store.did)
            return try await app.services.client.agent(as: did).listRecords(repo: did, collection: collection.nsid).records.compactMap(\.value)
        }
    }

    // MARK: Finishing

    @Test func finishingMakesWhatWasPicked() async throws {
        let rig = try await Rig("-fixture first-run -now 2026-10-14T19:10"), model = rig.model
        try rig.pick("Running", "Water", "Mood", "Journal")
        model.state.setTime(.evening, .init(on: true, time: "21:15"))
        let first = try #require(model.first)
        #expect(first.id == .evening && first.count == 4)
        // Mood is a health one: neither way to finish goes on without it.
        model.finish(opening: first)
        model.finish()
        #expect(model.state.busy == nil && model.ending == nil && model.state.stops == 2)
        #expect(model.state.stillToPick.map(\.label) == ["Mood"] && !model.state.whoNote.isEmpty)
        rig.answer()
        model.finish(opening: first)
        #expect(model.state.busy == .checkin)
        await model.ending?.value

        let trackers = rig.store.trackers
        #expect(Set(trackers.compactMap(\.tracker.name)) == ["Running", "Water", "Mood", "Journal"])
        #expect(trackers.first { $0.tracker.name == "Mood" }?.tracker.visibility == .unlisted)
        #expect(trackers.first { $0.tracker.name == "Water" }?.tracker.visibility == .public)
        let checkins = rig.store.checkins?.checkins.checkins ?? []
        #expect(checkins.map(\.id) == ["evening"] && checkins.first?.name == "Evening")
        #expect(rig.names(checkins.first?.trackers) == ["Running", "Water", "Mood", "Journal"])
        #expect(checkins.first?.schedule?.kind == .times && checkins.first?.schedule?.count == 1)
        #expect(rig.app.device.settings(for: "evening").times == ["21:15"])
        #expect(rig.store.preferences?.preferences.onboardedAt != nil)
        #expect(!rig.app.onboarding.open)
        // The check-in opens over Home.
        rig.app.router.gate(.ready)
        #expect(rig.app.router.flow == .checkin(id: "evening") && rig.app.router.currentPath == "/check-in/evening")
        rig.app.router.goBack()
        #expect(rig.app.router.currentPath == "/")
        // And it reached the host.
        #expect(try await rig.sent(.number).count == trackers.count { $0.substrate == .number })
        #expect(try await rig.sent(.checkins).count == 1)
    }

    // MARK: What the web had first (2027-01-01)

    /// A pick kept in a private space is made there, and no check-in asks
    /// about it (C-315).
    @Test func aPickInAPrivateSpace() async throws {
        let rig = try await Rig("-fixture first-run -spaces -now 2026-10-14T19:10"), model = rig.model
        let journal = try rig.idea("Journal")
        try await rig.wait { model.state.whoChoices(journal).contains(.space) }
        try rig.pick("Water", "Journal")
        #expect(!model.state.needsPrivateSpace)
        model.state.setVisibility(journal, .space)
        #expect(model.state.needsPrivateSpace && model.first?.count == 1)
        model.finish()
        await model.ending?.value

        let space = try #require(rig.app.spaces.personal)
        func made(_ name: String) throws -> String { try #require(rig.store.trackers.first { $0.tracker.name == name }?.uri) }
        #expect(try made("Journal").hasPrefix("\(space)/"))
        #expect(try !SpaceURI.isSpace(made("Water")))
        #expect(rig.names(rig.store.checkins?.checkins.checkins?.first?.trackers) == ["Water"])
        #expect(!rig.app.onboarding.open)
    }

    /// The other apps' records suggest trackers, and one picked starts with
    /// some of its past (C-314).
    @Test func otherAppsSuggest() async throws {
        let rig = try await Rig("-fixture first-run,other-apps -now 2026-10-18T20:20"), model = rig.model
        try await rig.wait { !model.state.suggestions.isEmpty }
        #expect(model.state.picked.isEmpty)
        let songs = try #require(model.state.suggestions.first { $0.label == "Songs played" })
        model.state.pick(songs, true)
        model.finish()
        await model.ending?.value
        let tracker = try #require(rig.store.trackers.first)
        #expect(rig.store.trackers.count == 1 && tracker.tracker.connection?.raw["collection"] == "fm.teal.feed.play")
        try await rig.wait { rig.store.entries(for: tracker.uri).contains { $0.value["backfill"] == true } }
        #expect(tracker.tracker.connection?.raw["backfilledAt"] == nil)
    }

    // MARK: Against the web

    nonisolated private final class BundleMark {}

    /// One of `Fixtures/first-run-writes.json`'s: what was pressed in the
    /// web's own first run, and every record it wrote.
    nonisolated struct WebRun: Sendable, CustomTestStringConvertible {
        let zone: String
        let says: JSONObject

        var testDescription: String { text("name") ?? "" }
        func text(_ key: String) -> String? { says[key]?.stringValue }
        func labels(_ key: String) -> [String] { (says[key]?.arrayValue ?? []).compactMap(\.stringValue) }

        static let all: [WebRun] = {
            guard let url = Bundle(for: BundleMark.self).url(forResource: "first-run-writes", withExtension: "json"),
                  let file = try? TrackerJSON.decode(Data(contentsOf: url)).objectValue else { return [] }
            return (file["runs"]?.arrayValue ?? []).compactMap(\.objectValue).map { WebRun(zone: file["zone"]?.stringValue ?? "", says: $0) }
        }()
    }

    @Test func theWebsRunsAreHere() { #expect(WebRun.all.count == 4) }

    /// The same presses write the same records, but for the keys the clock
    /// makes.
    @Test(arguments: WebRun.all)
    func itWritesWhatTheWebWrites(_ web: WebRun) async throws {
        let fixture = try #require(web.text("fixture")), now = try #require(web.text("now"))
        let rig = try await Rig("-fixture \(fixture) -now \(now)" + (web.says["bskyProfile"] == true ? " -bsky-profile" : ""),
                                zone: try #require(TimeZone(identifier: web.zone)))
        let model = rig.model, before = Set(rig.store.trackers.map(\.uri)), folders = Set(rig.store.folders.map(\.uri))
        for label in web.labels("picks") { try rig.pick(label) }
        if let typed = web.text("typed") {
            model.state.type(typed)
            model.state.add()
        }
        if let start = web.text("start").flatMap(ProfileStart.init(rawValue:)) {
            try await rig.wait { model.state.bluesky != nil }
            model.choose(start)
        }
        if web.says["mornings"] == true { model.state.setTime(.morning, .init(on: true, time: model.state.times[.morning].time)) }
        for label in web.labels("unlisted") { model.state.setVisibility(try rig.idea(label), .unlisted) }
        model.finish(opening: web.says["opens"] == true ? model.first : nil)
        await model.ending?.value

        let store = rig.store, made = store.trackers.filter { !before.contains($0.uri) }
        let names = Dictionary(uniqueKeysWithValues: made.map { ($0.uri, "made:\($0.tracker.name)") })
        func named(_ value: JSONValue) -> JSONValue {
            switch value {
            case .string(let text): .string(names[text] ?? text)
            case .array(let list): .array(list.map(named))
            case .object(let object): .object(object.mapValues(named))
            default: value
            }
        }
        let written = try #require(web.says["writes"]?.arrayValue).compactMap(\.objectValue).map {
            (collection: $0["collection"]?.stringValue ?? "", record: $0["record"]?.objectValue ?? [:])
        }
        #expect(made.count == written.count { $0.record["name"] != nil && $0.record["members"] == nil })
        #expect(store.folders.count { !folders.contains($0.uri) } == written.count { $0.record["members"] != nil })
        for (collection, theirs) in written {
            let ours: RepoRecord? = switch collection {
            case TrackerCollection.checkins.nsid: store.checkins
            case TrackerCollection.preferences.nsid: store.preferences
            case TrackerCollection.profile.nsid: store.profile
            case TrackerCollection.folder.nsid: store.folders.first { $0.value["name"] == theirs["name"] }
            default: made.first { $0.collection == collection && $0.value["name"] == theirs["name"] }
            }
            #expect(ours.map { named(.object($0.value)) } == .object(theirs), "\(collection)")
        }
    }

    /// Two check-ins: the morning's ideas go there, and before noon it is the
    /// one that opens.
    @Test func theMorningsOwn() async throws {
        let rig = try await Rig("-fixture first-run -now 2026-10-14T08:10"), model = rig.model
        try rig.pick("Weight", "Reading", "Sleep")
        rig.answer()
        model.state.setTime(.morning, .init(on: true, time: "06:45"))
        let planned = model.state.plan.checkins
        let first = try #require(model.first)
        #expect(first.id == .morning)
        model.finish(opening: first)
        await model.ending?.value
        let checkins = rig.store.checkins?.checkins.checkins ?? []
        #expect(checkins.count == 2)
        for plan in planned {
            #expect(rig.names(checkins.first { $0.id == plan.id.rawValue }?.trackers) == plan.ideas.map(\.label))
        }
        #expect(rig.app.device.settings(for: "morning").times == ["06:45"])
        #expect(rig.app.device.settings(for: "evening").times == ["20:30"])
        rig.app.router.gate(.ready)
        #expect(rig.app.router.flow == .checkin(id: "morning"))
    }

    /// Neither check-in is on: Done, and Home.
    @Test func withoutCheckins() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        try rig.pick("Water")
        model.state.setTime(.evening, .init(on: false, time: "20:30"))
        #expect(model.first == nil)
        model.finish()
        #expect(model.state.busy == .home)
        await model.ending?.value
        #expect(rig.store.trackers.count == 1 && rig.store.checkins == nil && !rig.app.onboarding.open)
        rig.app.router.gate(.ready)
        #expect(rig.app.router.flow == nil && rig.app.router.currentPath == "/")
    }

    /// Two of an area's trackers make the area, with no toast to say so.
    @Test func anAreaIsMadeQuietly() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        try rig.pick("Strength training", "Garden log", "Workout")
        #expect(model.areasLine == "Two of them go in one area: Training.")
        model.finish()
        await model.ending?.value
        #expect(rig.store.folders.map(\.folder.name) == ["Training"])
        // In the template's order.
        #expect(rig.names(rig.store.folders.first?.folder.members) == ["Strength training", "Workout"])
        #expect(rig.app.toasts.toasts.isEmpty)
    }

    /// A tracker made by a finish that then failed isn't made again.
    @Test func aRetryMakesOnlyWhatIsLeft() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        try rig.pick("Water", "Mood")
        rig.answer()
        let made = try #require(rig.store.createTracker(.number, fields: ["name": "Something else", "inputMethod": "toggle"]))
        // As a Finish leaves it that made one of the two and stopped.
        let began = model.state.begin(.home)
        #expect(began)
        model.state.made(try rig.idea("Water"), uri: made.uri)
        model.state.failed()
        model.finish(opening: model.first)
        await model.ending?.value
        #expect(rig.store.trackers.count == 2)
        #expect(rig.names(rig.store.checkins?.checkins.checkins?.first?.trackers) == ["Something else", "Mood"])
    }

    /// Pressed twice, it is done once.
    @Test func oneFinishAtATime() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        try rig.pick("Water")
        model.finish(opening: model.first)
        model.finish()
        model.skip()
        #expect(model.state.busy == .checkin && !model.state.asksToSkip)
        await model.ending?.value
        #expect(rig.store.trackers.count == 1)
    }

    @Test func itFinishesOffline() async throws {
        let rig = try await Rig("-fixture first-run -offline"), model = rig.model
        try await rig.wait { !rig.app.sync.online }
        try rig.pick("Water", "Mood")
        rig.answer()
        model.finish(opening: model.first)
        await model.ending?.value
        #expect(rig.store.trackers.count == 2 && rig.store.checkins?.checkins.checkins?.first?.trackers?.count == 2)
        #expect(!rig.app.onboarding.open && rig.app.sync.pending > 0)
    }

    // MARK: A replay

    /// What the account has stays as it is: the check-in gets what is new, a
    /// tracker it has isn't made again, and a time nobody changed isn't
    /// written.
    @Test func aReplayAddsToWhatThereIs() async throws {
        let rig = try await Rig("-fixture default"), model = rig.model
        let had = rig.store.trackers.count
        let before = rig.store.checkins?.checkins.checkins ?? [], evening = try #require(before.first { $0.name == "Evening" })
        let id = try #require(evening.id), times = rig.app.device.settings(for: id).times
        #expect(model.state.isTracked(try rig.idea("Water")))
        try rig.pick("Guitar practice", "Coffee")
        model.finish(opening: model.first)
        await model.ending?.value
        #expect(rig.store.trackers.count == had + 2)
        let after = rig.store.checkins?.checkins.checkins ?? []
        #expect(after.map(\.id) == before.map(\.id))
        let asked = after.first { $0.id == id }?.trackers
        #expect(Array((asked ?? []).prefix(evening.trackers?.count ?? 0)) == evening.trackers)
        #expect(rig.names(Array((asked ?? []).dropFirst(evening.trackers?.count ?? 0))) == ["Guitar practice", "Coffee"])
        #expect(rig.app.device.settings(for: id).times == times)
    }

    /// Skipping a replay goes back to where it was opened.
    @Test func skippingAReplayStaysOnSettings() async throws {
        let rig = try await Rig("-fixture default"), router = rig.app.router
        rig.app.onboarding.close()
        router.gate(.ready)
        router.openSettings()
        rig.app.onboarding.show()
        router.gate(.onboarding)
        let model = FirstRunViewModel(rig.app.social, device: rig.app.device, onboarding: rig.app.onboarding, router: router)
        model.skip()
        await model.ending?.value
        router.gate(.ready)
        #expect(!rig.app.onboarding.open && router.currentPath == "/settings")
    }

    // MARK: Skipping

    @Test func skippingWithNothingToLose() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        model.skip()
        #expect(model.state.busy == .skip && !model.state.asksToSkip)
        await model.ending?.value
        #expect(!rig.app.onboarding.open && rig.store.trackers.isEmpty && rig.store.checkins == nil)
        #expect(rig.store.preferences?.preferences.onboardedAt != nil)
    }

    @Test func skippingAsksFirst() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        try rig.pick("Water")
        model.skip()
        #expect(model.state.asksToSkip && model.state.busy == nil && model.ending == nil)
        model.state.answerSkip()
        #expect(!model.state.asksToSkip && rig.app.onboarding.open)
        model.skip()
        model.skipAnyway()
        await model.ending?.value
        #expect(!rig.app.onboarding.open && rig.store.trackers.isEmpty)
    }

    /// Opened at a shared page, that page is where it ends.
    @Test func aSharedPageWaits() async throws {
        let rig = try await Rig("-fixture first-run -social -route person:Mira"), router = rig.app.router
        let page = router.gatePath
        #expect(page.hasPrefix("/profile/"))
        rig.model.skip()
        await rig.model.ending?.value
        router.gate(.ready)
        #expect(router.currentPath.removingPercentEncoding == page)
    }

    // MARK: The profile

    @Test func aBlueskyProfileIsUsedAsItIs() async throws {
        let rig = try await Rig("-fixture first-run -bsky-profile"), model = rig.model
        try await rig.wait { model.state.bluesky != nil }
        #expect(!model.state.isEditing)
        try rig.pick("Water")
        model.finish()
        await model.ending?.value
        #expect(rig.store.profile == nil)
    }

    @Test func importedAndEdited() async throws {
        let rig = try await Rig("-fixture first-run -bsky-profile"), model = rig.model
        try await rig.wait { model.state.bluesky != nil }
        model.choose(.import)
        #expect(model.state.profile.description == "Runner, lifter, slow gardener.")
        model.state.type(name: "Al")
        try rig.pick("Water")
        model.finish()
        await model.ending?.value
        #expect(rig.store.profile?.profile.displayName == "Al")
        #expect(rig.store.profile?.profile.descriptionText == "Runner, lifter, slow gardener.")
    }

    @Test func withoutOneItIsTyped() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        try await rig.wait { !model.state.isLooking }
        #expect(model.state.bluesky == nil && model.state.isEditing && model.state.lookupFailure(online: true) == nil)
        model.state.type(bio: "Slow gardener.")
        try rig.pick("Water")
        model.finish()
        await model.ending?.value
        #expect(rig.store.profile?.profile.descriptionText == "Slow gardener.")
    }

    /// A picture is made small, sent and named by the profile; another way in
    /// lets it go.
    @Test func aPictureIsSent() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        try await rig.wait { !model.state.isLooking }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let data = try #require(image.pngData())
        await model.pick { try await ImagePrep.prepare(data) }
        #expect(model.picture?.shown != nil && model.state.hasPicture)
        model.choose(.fresh)
        #expect(model.picture == nil && !model.state.hasPicture)
        await model.pick { try await ImagePrep.prepare(data) }
        try rig.pick("Water")
        model.finish()
        await model.ending?.value
        #expect(rig.store.profile?.value["avatar"]?.objectValue?["$type"] == "blob")
    }

    @Test func aPictureThatCantBeReadIsSaid() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        await model.pick { try await ImagePrep.prepare(Data("not a picture".utf8)) }
        #expect(model.picture == nil && !model.state.hasPicture)
        #expect(rig.app.toasts.toasts.map(\.kind) == [.error])
    }

    // MARK: Your Bluesky follows and blocks

    /// Offered on the profile step, and written on Finish only when that step
    /// showed the switches (D-36).
    @Test(arguments: [true, false]) func blueskyFollowsAndBlocks(isShown: Bool) async throws {
        let rig = try await Rig("-fixture first-run,bluesky -social -now 2026-10-14T19:10"), model = rig.model
        try await rig.wait { !model.graph.isChecking }
        #expect(model.graph.offers.map(\.kind) == [.follow, .block] && model.graph.isOn(.follow) && model.graph.isOn(.block))
        if isShown { model.graph.shown() }
        model.graph.pick(.block, false)
        try rig.pick("Water")
        model.finish()
        await model.ending?.value
        let kept = try #require(try await rig.sent(.preferences).first)
        let written: JSONValue? = isShown ? ["follows": true, "blocks": false] : nil
        #expect(kept["bskyGraph"] == written)
        #expect(rig.store.graph.follows.isEmpty == !isShown && rig.store.follows.isEmpty)
    }

    // MARK: The invite

    @Test func anInviteIsAskedOnce() async throws {
        let rig = try await Rig("-fixture first-run -referral Mira"), model = rig.model
        try await rig.wait { model.invite?.name != nil && model.state.steps == [.ideas, .you, .setup] }
        let invite = try #require(model.invite)
        #expect(model.inviteIsOpen && model.privacyLine?.contains("a yes to the invite") == true)
        await invite.yes()
        // The store let go of it; the answer stays where the question was.
        #expect(rig.store.pendingReferrer == nil && model.invite === invite && invite.answer == .yes)
        #expect(model.inviteIsOpen && rig.store.referral?.value["referrer"]?.stringValue == invite.referrer?.did)
        try rig.pick("Water")
        model.finish()
        await model.ending?.value
        #expect(!rig.app.onboarding.open)
    }

    @Test func sayingNoLeavesNoRecord() async throws {
        let rig = try await Rig("-fixture first-run -referral Mira"), model = rig.model
        try await rig.wait { model.invite != nil }
        model.invite?.no()
        #expect(!model.inviteIsOpen && model.privacyLine == "Your profile is public, like a Bluesky profile.")
        #expect(rig.store.referral == nil)
    }

    // MARK: Another account

    /// Signed out while it finishes: nothing more is written, and nothing is
    /// said on the page of whoever is next.
    @Test func anAccountThatLeaves() async throws {
        let rig = try await Rig("-fixture first-run"), model = rig.model
        try rig.pick("Water", "Mood")
        rig.answer()
        model.finish(opening: model.first)
        await rig.app.signOut.sessionEnded()
        await model.ending?.value
        #expect(rig.store.did == nil && rig.store.trackers.isEmpty && rig.store.checkins == nil)
        #expect(rig.app.toasts.toasts.isEmpty)
    }
}
