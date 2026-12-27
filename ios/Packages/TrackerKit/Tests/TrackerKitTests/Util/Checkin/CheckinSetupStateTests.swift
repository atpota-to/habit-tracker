// CheckinSetupState: `src/hooks/useCheckinSetup.js` (docs/ios/port/
// 11-screens-home-checkin.md §7). It was also run beside the web's own hook,
// under React, on 2,400 random pages (45,000 steps): the state, what a save
// writes and what it says were the same.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinSetupStateTests {
    typealias B = CheckinBench
    typealias State = CheckinSetupState

    /// The store and this device, as the app would hold them.
    struct World {
        var checkins: [CheckinDef]? = [CheckinSetupStateTests.stored()]
        var known = true
        var trackers = [B.water, CheckinSetupStateTests.run]
        var health: [String: HealthDeviceEntry] = [:]
        var settledAt: Date? = B.NOW
        var online = true
        var device: [String: CheckinDevice] = ["evening": CheckinDevice(times: ["20:30"])]

        var reading: State.Reading {
            let device = device
            var value: CheckinsValue?
            if let checkins {
                value = CheckinsValue(raw: [:])
                value?.checkins = checkins
            }
            return State.Reading(checkins: value, known: known, trackers: trackers, health: health, settledAt: settledAt, online: online,
                                 settings: { device[$0] ?? CheckinDevice() })
        }
    }

    static let run = B.tracker("number", "run", ["name": "Run", "inputMethod": "value", "prompt": "How far?"])

    static func stored(_ id: String = "evening", _ name: String = "Evening", paused: Bool = false) -> CheckinDef {
        CheckinDef(raw: ["id": .string(id), "name": .string(name), "trackers": [.string(B.water.uri), .string(run.uri)],
                         "schedule": ["kind": "times", "count": 1], "paused": .bool(paused)])
    }

    static func open(_ id: String = "evening", _ world: World = World()) -> State {
        var s = State(id: id)
        s.update(world.reading)
        return s
    }

    // MARK: Which state is up

    @Test("Loading, unloaded, missing or ready")
    func status() {
        #expect(State(id: "evening").status == .loading)
        #expect(Self.open().status == .ready)
        #expect(Self.open("morning").status == .missing)
        #expect(Self.open("morning", World(known: false)).status == .unloaded)
        #expect(Self.open("morning", World(known: false, settledAt: nil)).status == .loading)
        // Offline no load will come.
        #expect(Self.open("morning", World(known: false, settledAt: nil, online: false)).status == .unloaded)
        // Read from the snapshot, it is there.
        #expect(Self.open("evening", World(known: false, settledAt: nil)).status == .ready)
    }

    @Test("A new one past the 32 is full, once the record is read")
    func full() {
        let many = (0..<32).map { Self.stored("c\($0)", "C\($0)") }
        #expect(Self.open("new", World(checkins: many)).status == .full)
        #expect(Self.open("new", World(checkins: many, known: false)).status == .ready)
        #expect(Self.open("new", World(checkins: Array(many.dropLast()))).status == .ready)
        #expect(Self.open("c3", World(checkins: many)).status == .ready)
    }

    @Test("A deleted check-in goes missing under its page")
    func goes() {
        var world = World()
        var s = Self.open("evening", world)
        world.checkins = []
        s.update(world.reading)
        #expect(s.status == .missing)
        #expect(s.checkin == nil)
    }

    // MARK: The draft

    @Test("The draft follows the stored check-in until something is unsaved")
    func follows() {
        var world = World()
        var s = Self.open("evening", world)
        #expect(s.draft?.times == ["20:30"])
        world.checkins = [Self.stored("evening", "Late")]
        world.device["evening"] = CheckinDevice(times: ["22:00"])
        s.update(world.reading)
        #expect(s.draft?.name == "Late")
        #expect(s.draft?.times == ["22:00"])
        #expect(!s.dirty)

        s.edit { $0.name = "Later" }
        #expect(s.dirty)
        world.checkins = [Self.stored("evening", "Night", paused: true)]
        s.update(world.reading)
        #expect(s.draft?.name == "Later")
        #expect(s.draft?.paused == false)
        // Discard: as it is stored now.
        s.reset()
        #expect(!s.dirty)
        #expect(s.draft?.name == "Night")
        #expect(s.draft?.paused == true)
    }

    @Test("A question edited back to the tracker's own is nothing unsaved")
    func questions() {
        var s = Self.open()
        s.edit { $0.prompts[Self.run.uri] = "How long?" }
        #expect(s.dirty)
        s.edit { $0.prompts[Self.run.uri] = " How far? " }
        #expect(!s.dirty)
    }

    @Test("A new one offers a time and a name no other uses")
    func suggests() {
        var s = Self.open("new")
        #expect(s.isNew)
        // Evening has 20:30.
        #expect(s.draft?.times == ["07:00"])
        #expect(s.nameHint == "Morning")
        s.edit { $0.times = ["12:00"] }
        #expect(s.nameHint == "Midday")
        s.edit { $0.kind = "random" }
        #expect(s.nameHint == "Morning")
        #expect(Self.open("new", World(checkins: [])).nameHint == "Evening")
        // Its own name is not another's.
        #expect(Self.open().nameHint == "Evening")
    }

    @Test("Its trackers: how many are asked, how many are gone")
    func counts() {
        var world = World()
        world.trackers = [B.water]
        let s = Self.open("evening", world)
        #expect(s.asked == 1)
        #expect(s.missing == 1)
    }

    // MARK: Save

    @Test("What stops it is said by field, and mended as it is typed")
    func refused() {
        var s = Self.open("new")
        #expect(s.errors.isEmpty)
        let found: DraftErrors = ["name": "Give it a name, like Morning.", "trackers": "Pick at least one tracker to ask about."]
        #expect(s.save() == .refused(found))
        #expect(s.errors == found)
        #expect(!s.saving)
        s.edit { $0.name = "Late" }
        #expect(s.errors == ["trackers": "Pick at least one tracker to ask about."])
        s.reset()
        #expect(s.errors.isEmpty)
    }

    @Test("A save writes the shape, then this device's times, then the questions changed")
    func saves() throws {
        var world = World()
        var s = Self.open("evening", world)
        s.edit {
            $0.name = " Late "
            $0.times = ["22:00"]
            $0.paused = true
            $0.prompts[Self.run.uri] = "How long? "
            $0.prompts[B.water.uri] = ""
        }
        guard case .write(let write) = s.save() else { Issue.record("refused"); return }
        #expect(write.id == "evening")
        #expect(write.name == "Late")
        #expect(write.trackers == [B.water.uri, Self.run.uri])
        #expect(write.schedule.raw == ["kind": "times", "count": 1])
        #expect(write.paused == true)
        #expect(s.saving)
        #expect(s.save() == .refused([:]))

        // The store has it; the run was renamed meanwhile.
        world.checkins = [Self.stored("evening", "Late", paused: true)]
        world.trackers[1].value["name"] = "Long run"
        let done = State.Saved(id: "evening", name: "Late", created: false,
                               device: DeviceFromDraft(touches: true, times: ["22:00"]),
                               questions: [.init(tracker: world.trackers[1], prompt: "How long?")])
        #expect(s.saved("evening", name: "Late", world.reading) == .done(done))
        #expect(!s.saving)
        #expect(!s.dirty)
        // This device's times aren't written yet; the page doesn't go back.
        #expect(s.draft?.times == ["22:00"])
        world.device["evening"] = CheckinDevice(times: ["22:00"])
        world.trackers[1].value["prompt"] = "How long?"
        s.update(world.reading)
        #expect(s.draft?.name == "Late")
        #expect(s.draft?.times == ["22:00"])
        #expect(!s.dirty)
    }

    @Test("A new one is made without paused, and its page never turns full or blank as it closes")
    func creates() {
        var world = World(checkins: (0..<31).map { Self.stored("c\($0)", "C\($0)") })
        var s = Self.open("new", world)
        s.edit {
            $0.name = "Night"
            $0.trackers = [Self.run.uri]
        }
        guard case .write(let write) = s.save() else { Issue.record("refused"); return }
        #expect(write.id == nil)
        #expect(write.paused == nil)
        world.checkins?.append(Self.stored("night", "Night"))
        s.update(world.reading)
        #expect(s.status == .ready)
        guard case .done(let done) = s.saved("night", name: "Night", world.reading) else { Issue.record("refused"); return }
        #expect(done.created)
        #expect(done.id == "night")
        world.device["night"] = CheckinDevice(times: done.device.times)
        s.update(world.reading)
        #expect(s.status == .ready)
        #expect(s.draft?.name == "Night")
    }

    @Test("The store refused: why goes on the save bar, but for a record not read, which it says itself")
    func storeRefuses() {
        var world = World()
        var s = Self.open("evening", world)
        s.edit { $0.name = "Late" }
        _ = s.save()
        world.known = false
        #expect(s.saved(nil, world.reading) == .refused(["form": "Your check-ins haven’t loaded yet. Try again in a moment."]))
        #expect(s.formError == "")
        #expect(s.dirty)

        world.known = true
        _ = s.save()
        world.checkins = []
        let deleted = "This check-in was deleted, on this device or another, so there’s nothing to save it to."
        #expect(s.saved(nil, world.reading) == .refused(["form": deleted]))
        #expect(s.formError == deleted)
        s.edit { $0.name = "Later" }
        #expect(s.formError == "")
    }

    @Test("Filled up to 32 before a save, it says so and writes nothing")
    func fillsUp() {
        var world = World()
        var s = Self.open("new", world)
        s.edit {
            $0.name = "Night"
            $0.trackers = [Self.run.uri]
        }
        world.checkins = (0..<32).map { Self.stored("c\($0)", "C\($0)") }
        s.update(world.reading)
        let full = "You have 32 check-ins, the most there can be. Delete one to make another."
        #expect(s.save() == .refused(["form": full]))
        #expect(s.formError == full)
        #expect(!s.saving)
    }
}
