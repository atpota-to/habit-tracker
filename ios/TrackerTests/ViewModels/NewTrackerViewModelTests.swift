// New tracker's work over the real stores (docs/ios/port/
// 12-screens-trackers.md §11.6 and §11.7; `useCreateTracker.js`): what Create
// writes, beside what the web wrote for the same presses; where it goes after;
// offline; and leaving with something set up. The steps and their words are
// TrackerKit's `CreateTrackerState`, tested there.

import Foundation
import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct NewTrackerViewModelTests {
    /// The app past its gate, over the sample account.
    @MainActor private final class Rig {
        let app: AppContainer
        var store: TrackerStore { app.store }
        var toasts: [ToastCenter.Toast] { app.toasts.toasts.filter { !$0.leaving } }

        init(_ words: String = "-fixture default", zone: String = "Europe/London", now: String = "2026-12-17T12:00") async throws {
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + "\(words) -now \(now)".split(separator: " ").map(String.init)))
            let app = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: zone))))
            self.app = app
            await app.start()
            app.sync.set(online: true)
            app.router.gate(.ready)
            try await wait { app.store.loadedAt != nil }
            if words.contains("-spaces") { try await wait { app.store.folderPartsAt != nil } }
        }

        func wait(_ isDone: () -> Bool) async throws {
            for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(isDone())
        }

        func model(_ step: NewTrackerStep = .kind, kind: KindID? = nil, startIn: TrackerDestination? = nil) -> NewTrackerViewModel {
            app.router.openCreate(step: step, kind: kind, startIn: startIn)
            return NewTrackerViewModel(
                step: step, kind: kind, startIn: startIn,
                tools: TrackerSettingsTools(
                    store: store, spaces: app.spaces, groups: app.groups, sync: app.sync, toasts: app.toasts, router: app.router, clock: app.clock))
        }

        func area(_ name: String) throws -> FolderRef { try #require(store.folders.first { $0.folder.name == name }) }
        func made(_ name: String) throws -> TrackerRef { try #require(store.trackers.first { $0.tracker.name == name }) }
    }

    // MARK: Against the web

    nonisolated private final class BundleMark {}

    /// One of `Fixtures/new-tracker-writes.json`'s: what was pressed in the
    /// web's New tracker, and every record it wrote.
    nonisolated struct WebRun: Sendable, CustomTestStringConvertible {
        let zone: String
        let now: String
        let says: JSONObject

        var testDescription: String { text("title") ?? "" }
        func text(_ key: String) -> String? { says[key]?.stringValue }
        func labels(_ key: String) -> [String] { (says[key]?.arrayValue ?? []).compactMap(\.stringValue) }

        static let all: [WebRun] = {
            guard let url = Bundle(for: BundleMark.self).url(forResource: "new-tracker-writes", withExtension: "json"),
                  let file = try? TrackerJSON.decode(Data(contentsOf: url)).objectValue else { return [] }
            return (file["runs"]?.arrayValue ?? []).compactMap(\.objectValue).map {
                WebRun(zone: file["zone"]?.stringValue ?? "", now: file["now"]?.stringValue ?? "", says: $0)
            }
        }()
    }

    @Test func theWebsRunsAreHere() { #expect(WebRun.all.count == 9) }

    /// The same presses, a step at a time, write the same records.
    @Test(arguments: WebRun.all)
    func itWritesWhatTheWebWrites(_ web: WebRun) async throws {
        let rig = try await Rig("-fixture \(try #require(web.text("fixture")))", zone: web.zone, now: web.now)
        let model = rig.model(), before = Set(rig.store.trackers.map(\.uri))
        if let words = web.text("search") {
            model.query = words
            let first = try #require(model.search.ideas.first), idea = try #require(model.idea(first))
            model.make(.idea(idea.draft))
        } else {
            model.pickKind(try #require(web.text("kind").flatMap(KindID.init(rawValue:))))
            if let sport = web.text("sport") { model.pickSport(sport) }
            #expect(model.canMoveOn)
            model.make(.next)
        }
        #expect(model.state.step == .details)
        if let name = web.text("name") { model.draft.name = name }
        // The emoji picked on the web (D-37); a workout's and Books' come with them.
        if let emoji = web.text("emoji") {
            #expect(!model.canMoveOn && model.primaryWords == CreateTrackerState.pickEmojiWords)
            model.draft.icon = emoji
        }
        if let color = web.text("color") { model.draft.color = color }
        // Who can see a workout's heart rate, which Next waits for.
        if let heart = web.text("heart").flatMap(FieldVisibility.init(rawValue:)) {
            #expect(!model.canMoveOn)
            model.draft.config.fields = model.draft.config.fields?.map { $0.undecided ? TrackerForm.withColumnVisibility($0, heart) : $0 }
        }
        #expect(model.canMoveOn)
        model.make(.next)
        #expect(model.state.step == .goal)
        if web.text("goal") == "reach" { model.draft.goal = TrackerForm.defaultGoal(
                .reach, shape: TrackerForm.shapeOf(model.draft, system: rig.store.unitsViewer.system), viewer: rig.store.unitsViewer) }
        // Its form writes the goal it opens on in its own words.
        _ = try Painted.inWindow(
            NewTrackerStepView(model: model, step: .goal) { _ in }.appEnvironment(rig.app), size: CGSize(width: 393, height: 852), scale: 1)
        model.make(.next)
        #expect(model.state.step == .who && model.state.isLast)
        for id in web.labels("checkins") { model.checkins.set(id, true) }
        if let audience = web.text("audience").flatMap(CreateTrackerState.Audience.init(rawValue:)) { model.choose(audience) }
        for name in web.labels("areas") { model.pickedAreas.set(try rig.area(name).uri, true) }
        await model.create()

        let store = rig.store, tracker = try #require(store.trackers.first { !before.contains($0.uri) })
        #expect(store.trackers.count == before.count + 1)
        func named(_ value: JSONValue) -> JSONValue {
            switch value {
            case .string(let text): .string(text == tracker.uri ? "made:\(tracker.tracker.name)" : text)
            case .array(let list): .array(list.map(named))
            case .object(let object): .object(object.mapValues(named))
            default: value
            }
        }
        for write in try #require(web.says["writes"]?.arrayValue).compactMap(\.objectValue) {
            let collection = try #require(write["collection"]?.stringValue), theirs = try #require(write["record"]?.objectValue)
            var ours: JSONValue? {
                let record: RepoRecord? = switch collection {
                case TrackerCollection.checkins.nsid: store.checkins
                case TrackerCollection.folder.nsid: store.folders.first { $0.value["name"] == theirs["name"] }
                case TrackerCollection.folderPart.nsid: store.folderParts.first { $0.value["folder"] == theirs["folder"] }
                default: store.trackers.first { $0.uri == tracker.uri }
                }
                return record.map { named(.object($0.value)) }
            }
            // The check-ins, and the day an import ran, follow in their own time.
            for _ in 0..<300 where ours != .object(theirs) { try await Task.sleep(for: .milliseconds(10)) }
            #expect(ours == .object(theirs), "\(collection)")
            if collection == tracker.collection { #expect((tracker.space != nil) == (write["space"] == true)) }
        }
    }

    // MARK: Create

    @Test func itOpensTheNewTrackersPage() async throws {
        let rig = try await Rig(), model = rig.model(.kind)
        model.pickKind(.amount)
        model.make(.next)
        model.draft.name = "Run far"
        model.draft.icon = "🏃"
        model.make(.open(.who))
        #expect(model.state.isLast && model.state.primary == "Create Run far")
        await model.create()
        let made = try rig.made("Run far")
        #expect(rig.app.router.flow == nil && rig.app.router.selectedTab == .trackers)
        #expect(rig.app.router.path(of: .trackers) == [.tracker(uri: made.uri, suffix: nil)])
        #expect(rig.toasts.last?.message == "Run far is ready.")
        // Back is Trackers, never New tracker.
        rig.app.router.goBack()
        #expect(rig.app.router.currentPath == "/trackers/board")
        // Pressed again, there is only the one.
        await model.create()
        #expect(rig.store.trackers.count { $0.tracker.name == "Run far" } == 1)
    }

    /// Offline it is made here, and sent once there is a network.
    @Test func offlineItIsMadeHere() async throws {
        let rig = try await Rig()
        rig.app.sync.set(online: false)
        let model = rig.model()
        model.pickKind(.count)
        model.make(.next)
        model.draft.name = "Glasses"
        model.draft.icon = "🥛"
        model.make(.open(.who))
        model.newArea = "Kitchen"
        await model.create()
        let made = try rig.made("Glasses")
        #expect(try rig.area("Kitchen").value["members"] == .array([.string(made.uri)]))
        #expect(rig.app.router.flow == nil)
        try await rig.wait { rig.app.sync.pending == 2 }
        rig.app.sync.set(online: true)
        await rig.store.flush()
        try await rig.wait { rig.app.sync.pending == 0 }
        let did = try #require(rig.store.did)
        let held = try await rig.app.services.client.agent(as: did).listRecords(repo: did, collection: made.collection).records
        #expect(held.contains { $0.uri == made.uri })
    }

    /// Social posts, past ones too: the import is said, and counts for its
    /// first refresh.
    @Test func oneThatCountsFromAnotherApp() async throws {
        let rig = try await Rig("-fixture connected"), model = rig.model(.details, kind: .auto)
        #expect(TrackerForm.kindOf(model.draft) == .auto)
        model.draft = ConnectionForm.withSource(model.draft, "app.bsky.feed.post")
        model.draft.name = "My posts"
        model.draft.icon = "🦋"
        model.draft.connectionBackfill = true
        model.make(.open(.who))
        #expect(model.state.isLast)
        await model.create()
        let made = try rig.made("My posts")
        #expect(Connections.hasConnection(made))
        #expect(rig.app.toasts.toasts.contains { $0.message == CreateTrackerState.Plan.importing })
        try await rig.wait { !(rig.store.entriesByTracker[made.uri] ?? []).isEmpty }
        #expect(rig.store.entriesByTracker[made.uri]?.allSatisfy { $0.value["auto"] == true } == true)
    }

    // MARK: What stops it

    @Test func nextSaysWhatIsMissing() async throws {
        let rig = try await Rig(), model = rig.model()
        #expect(!model.canMoveOn && model.reason.isEmpty)
        model.press()
        #expect(model.stop == .init(count: 1, missing: .kind) && !model.reason.isEmpty)
        model.press()
        #expect(model.stop.count == 2)
        model.pickKind(.workout)
        #expect(!model.canMoveOn)
        model.press()
        #expect(model.stop == .init(count: 3, missing: .sport))
        model.pickSport("run")
        #expect(model.canMoveOn && model.reason.isEmpty)
        model.make(.next)
        model.draft.name = " "
        model.press()
        #expect(model.stop.missing == .name && model.state.step == .details)
    }

    /// A named tracker with no emoji (D-37): the button asks for one, a press
    /// opens the picker from the Details' button, and one picked lets it on.
    /// A workout brings its sport's.
    @Test func itAsksForAnEmoji() async throws {
        let rig = try await Rig(), model = rig.model()
        model.pickKind(.count)
        model.make(.next)
        #expect(model.primaryWords == "Next: goal")
        model.draft.name = "Glasses"
        #expect(!model.canMoveOn && model.primaryWords == "Pick an emoji")
        #expect(model.form(model.standing).askedEmoji == 0)
        model.press()
        #expect(model.stop.missing == .emoji && model.state.step == .details)
        #expect(model.form(model.standing).askedEmoji == model.stop.count)
        // The other steps can't be opened past it.
        model.make(.open(.who))
        #expect(model.state.step == .details)
        model.draft.icon = "🥛"
        #expect(model.canMoveOn && model.primaryWords == "Next: goal")
        model.make(.open(.who))
        await model.create()
        #expect(try rig.made("Glasses").value["icon"] == "🥛")

        let run = rig.model()
        run.pickKind(.workout)
        run.pickSport("ride")
        #expect(run.draft.icon == "🚴")
        run.pickSport("swim")
        #expect(run.draft.icon == "🏊")
        run.draft.icon = "🌊"
        run.pickSport("row")
        #expect(run.draft.icon == "🌊")
    }

    /// Who can see a workout's heart rate, and a health tracker: neither has a
    /// default, and the press goes to each (D-35).
    @Test func healthHasNoDefault() async throws {
        let rig = try await Rig(), run = rig.model()
        run.pickKind(.workout)
        run.pickSport("run")
        run.make(.next)
        run.press()
        #expect(run.stop == .init(count: 1, missing: .heart("hr")) && run.state.step == .details)
        #expect(run.form(run.standing).askedColumn == .init(key: "hr", press: 1))
        run.draft.config.fields = run.draft.config.fields?.map { $0.undecided ? TrackerForm.withColumnVisibility($0, .public) : $0 }
        run.make(.open(.who))
        // The run itself is an ordinary one.
        #expect(run.state.audience(run.standing) == (rig.store.defaultVisibility == .public ? .public : .unlisted))

        let sleep = rig.model()
        sleep.pickKind(.count)
        sleep.make(.next)
        sleep.draft.name = "Hours slept"
        sleep.draft.icon = "😴"
        sleep.make(.open(.who))
        #expect(sleep.state.audience(sleep.standing) == nil)
        sleep.press()
        #expect(sleep.stop.missing == .audience && sleep.reason == HealthData.pickWho)
        sleep.choose(.public)
        await sleep.create()
        #expect(try rig.made("Hours slept").value["visibility"] == "public")
    }

    // MARK: Moving

    @Test func theWayAStepGoes() async throws {
        let rig = try await Rig(), model = rig.model()
        model.pickKind(.count)
        model.make(.next)
        #expect(model.goesBack(.back) && model.goesBack(.open(.kind)))
        #expect(!model.goesBack(.next) && !model.goesBack(.open(.all)) && !model.goesBack(.open(.who)))
        model.make(.open(.all))
        #expect(model.goesBack(.open(.kind)))
    }

    /// The one page asks for the goal beside the kind, so one is there as soon
    /// as the kind is.
    @Test func theOnePageStartsOnTheKindsGoal() async throws {
        let rig = try await Rig(), model = rig.model(.all)
        #expect(model.state.isOnePage && model.draft.goal == nil)
        model.pickKind(.yesno)
        #expect(model.draft.goal != nil)
        let goal = model.draft.goal
        model.make(.open(.kind))
        #expect(model.state.step == .kind && model.draft.goal == goal)
    }

    /// A link into your private space starts there, once spaces are known.
    @Test func startedInYourPrivateSpace() async throws {
        let rig = try await Rig("-fixture areas -spaces"), model = rig.model(startIn: .personal)
        #expect(model.state.audience(model.standing) == .space)
        model.pickKind(.count)
        model.make(.next)
        model.draft.name = "Private one"
        model.draft.icon = "🔒"
        model.make(.open(.who))
        await model.create()
        #expect(try rig.made("Private one").space == rig.app.spaces.personal)
    }

    /// A private column is only kept where a part can be written: the space is
    /// made with it.
    @Test func aPrivateColumn() async throws {
        let rig = try await Rig("-fixture default -spaces"), model = rig.model()
        model.pickKind(.workout)
        model.pickSport("run")
        model.make(.next)
        var fields = try #require(model.draft.config.fields)
        let heart = try #require(fields.firstIndex { $0.key == "hr" })
        fields[heart] = TrackerForm.withColumnVisibility(fields[heart], .private)
        model.draft.config.fields = fields
        model.make(.open(.who))
        await model.create()
        let made = try rig.made("Running")
        #expect(made.space == nil && rig.app.spaces.personal != nil)
        let columns = (made.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
        let kept = columns.first { $0["key"] == "hr" }
        #expect(kept?["visibility"] == "private")
    }

    // MARK: Leaving

    @Test func leavingAsksOnlyWithSomethingSetUp() async throws {
        let rig = try await Rig(), model = rig.model()
        #expect(!model.state.asksToLeave)
        model.pickKind(.count)
        #expect(model.state.asksToLeave)
        model.make(.next)
        model.draft.name = "Glasses"
        #expect(model.state.leaving.title == "Leave without making Glasses?")
        model.draft.icon = "🥛"
        model.make(.open(.who))
        await model.create()
        #expect(!model.state.asksToLeave)
    }
}
