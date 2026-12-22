// A tracker's own words on its page (docs/ios/port/05-utils-trackers.md
// §5.5, §5.5.1; check-trackers.mjs): who can see it, which check-ins ask for
// it, a list's entries, the line under a history, and a foreign copy.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPageWordsTests {
    typealias B = PageBench

    static let personal = "at://did:plc:t/space/to.atpota.tracker.personal/self"
    /// check-trackers' `ride(vis, cols)`: a form whose columns have a
    /// visibility of their own.
    static func ride(_ visibility: String = "public", _ own: [String: String] = ["hr": "private", "kcal": "unlisted"]) -> TrackerRef {
        let columns = [("km", "Distance"), ("hr", "Heart rate"), ("kcal", "Calories")].map { key, label -> JSONValue in
            var f: JSONObject = ["key": .string(key), "label": .string(label), "type": "number"]
            f["visibility"] = own[key].map(JSONValue.string)
            return .object(f)
        }
        return B.record("dataset", "ride", ["name": "Ride", "inputMethod": "form", "visibility": .string(visibility),
                                            "fields": .array(columns)], did: "did:plc:t")
    }
    static let inSpace: TrackerRef = {
        var t = ride()
        t.uri = "\(personal)/did:plc:t/to.atpota.tracker.dataset/ride"
        t.space = personal
        return t
    }()

    @Test func whoCanSeeIt() throws {
        let a = try PageAccount.load("default")
        #expect(try TrackerPage.visibilityOf(a.t("Run")) == VisibilityWords(kind: .public, word: "Public"))
        #expect(try TrackerPage.visibilityOf(a.t("Mood")) == VisibilityWords(kind: .offProfile, word: "Off your profile"))
        #expect(TrackerPage.visibilityOf(Self.inSpace) == VisibilityWords(kind: .space, word: "A private space"))
        #expect(TrackerPage.visibilityOf(B.record("number", "n", [:])).word == "Off your profile")
        #expect(TrackerPage.inSpace(Self.inSpace) && !TrackerPage.inSpace(Self.ride()) && !TrackerPage.inSpace(nil))
    }

    @Test func whichCheckinsAskForIt() throws {
        let a = try PageAccount.load("default")
        func asked(_ name: String, _ checkins: [CheckinDef]? = nil) throws -> AskedIn {
            try TrackerPage.askedIn(a.t(name), checkins: checkins ?? a.checkins, device: nil)
        }
        func checkin(_ id: String, _ name: String, _ tracker: String, paused: Bool = false) throws -> CheckinDef {
            var raw: JSONObject = try ["id": .string(id), "name": .string(name), "trackers": [.string(a.t(tracker).uri)]]
            if paused { raw["paused"] = true }
            return CheckinDef(raw: raw)
        }
        let run = try asked("Run")
        #expect(run.words == "Evening check-in" && run.href == run.list.first?.id && run.list.first?.name == "Evening" && !run.never)
        let reading = try asked("Reading")
        #expect(reading == AskedIn(list: [], words: "Not in a check-in", href: nil, never: false))
        let mood = try asked("Mood")
        #expect(mood.list.count == 2 && mood.words == "Evening check-in", "the paused one is left out of the words")
        #expect(try asked("Mood", [checkin("m", "Mood", "Mood", paused: true)]).words == "Mood check-in, paused")
        #expect(try asked("Run", [checkin("x", "Morning check-in", "Run")]).words == "Morning check-in")
        let both = try asked("Run", [checkin("x", "Morning", "Run"), checkin("y", "Evening", "Run")])
        #expect(both.words == "Morning and Evening" && both.href == nil)
        #expect(try asked("Run", [checkin("x", "", "Run")]).words == "A check-in")
        #expect(try asked("Run", [checkin("x", "A", "Run", paused: true), checkin("y", "B", "Run", paused: true)]).words
            == "2 paused check-ins")
        #expect(try asked("Run", [checkin("x", "A", "Run"), checkin("y", "B", "Run"), checkin("z", "C", "Run")]).words == "3 check-ins")
        #expect(try asked("Run", [checkin("x", "A", "Run"), checkin("y", "", "Run")]).words == "2 check-ins", "one has no name")
    }

    @Test func neverAsked() throws {
        let c = try PageAccount.load("connected")
        #expect(try TrackerPage.askedIn(c.t("Posts"), checkins: c.checkins, device: nil).never)
        #expect(TrackerPage.askedIn(Self.inSpace, checkins: [], device: nil).never)
        // One Apple Health fills in on this device (C-214): its words go too.
        let steps = Self.healthTracker
        #expect(!TrackerPage.askedIn(steps.tracker, checkins: [], device: nil).never)
        #expect(TrackerPage.askedIn(steps.tracker, checkins: [], device: steps.device)
            == AskedIn(list: [], words: "", href: nil, never: true))
    }

    /// A number tracker this device fills in from Apple Health.
    static let healthTracker = (
        tracker: B.record("number", "steps", ["name": "Steps", "inputMethod": "value", "visibility": "public"]),
        device: HealthDeviceEntry(syncHere: true, metric: "steps", localLink: ["metric": "steps", "direction": "read"]))

    @Test func aListsWords() {
        func words(_ input: JSONValue?) -> ListWords {
            TrackerPage.listWords(B.record("list", "l", input.map { ["inputMethod": $0] } ?? [:]))
        }
        #expect(words("choice") == ListWords(one: "pick", many: "picks", none: "Nothing picked yet."))
        #expect(words("composer") == ListWords(one: "entry", many: "entries", none: "No entries yet."))
        #expect(words("note") == ListWords(one: "note", many: "notes", none: "No notes yet.") && words(nil) == words("note"))
    }

    @Test func whereAPrivateHistoryIs() {
        let ride = Self.ride()
        #expect(TrackerPage.privateHistoryNote(ride, hold: .unavailable)
            == "Heart rate is kept in your private space, which isn’t available here.")
        #expect(TrackerPage.privateHistoryNote(ride, hold: .loading)
            == "Heart rate is kept in your private space, which hasn’t loaded yet.")
        #expect(TrackerPage.privateHistoryNote(Self.ride("public", ["hr": "private", "km": "private"]), hold: .loading)
            == "Distance and Heart rate are kept in your private space, which hasn’t loaded yet.")
        #expect(TrackerPage.privateHistoryNote(ride, hold: nil) == nil)
        #expect(TrackerPage.privateHistoryNote(Self.ride("public", ["kcal": "unlisted"]), hold: .loading) == nil)
        // A blank label is left out, not named by its key.
        var blank = Self.ride("public", ["hr": "private"])
        blank.value["fields"] = .array((blank.value["fields"]?.arrayValue ?? []) + [
            ["key": "x", "label": "  ", "type": "number", "visibility": "private"],
            ["key": "w", "label": "Watts", "type": "number", "visibility": "private"],
        ])
        #expect(TrackerPage.privateHistoryNote(blank, hold: .loading)
            == "Heart rate and Watts are kept in your private space, which hasn’t loaded yet.")
        #expect(TrackerPage.privateHistoryNote(blank, hold: .unavailable)
            == "Heart rate and Watts are kept in your private space, which isn’t available here.")
    }

    // MARK: Track this too

    @Test func aForeignCopyDropsWhatActsForItsOwner() throws {
        let copy = TrackerPage.foreignCopy([
            "name": "X", "share": ["enabled": true, "every": 1], "engagement": "mutuals",
            "milestones": [["id": "a", "title": "Step", "trackerUri": "at://did:plc:o/to.atpota.tracker.number/1", "done": true,
                            "doneAt": "2026-10-01T10:00:00Z"]],
        ])
        #expect(copy == ["name": "X", "milestones": [["id": "a", "title": "Step", "done": false]]])
        #expect(TrackerPage.foreignCopy(["name": "Run", "unit": "km"]) == ["name": "Run", "unit": "km"], "no columns gains none")
        let a = try PageAccount.load("default")
        var routed = try a.t("Strength").value
        routed["routes"] = ["visibility": "public"]
        #expect(try TrackerPage.foreignCopy(routed) == TrackerPage.foreignCopy(a.t("Strength").value))
    }

    @Test func aForeignCopysColumns() {
        let pinned = TrackerPage.foreignCopy(B.mRun([
            "unitOverride": "mi",
            "fields": [["key": "w", "dimension": "mass", "unitOverride": "oz", "unit": "g", "scale": 1], ["key": "n", "type": "text"]],
        ]).value)
        #expect(pinned["unitOverride"] == nil && pinned["dimension"] == "distance" && pinned["unit"] == "m" && pinned["scale"] == 3)
        #expect(pinned["fields"] == [["key": "w", "dimension": "mass", "unit": "g", "scale": 1], ["key": "n", "type": "text"]])
        #expect(TrackerPage.foreignCopy(["name": "X", "fields": [["key": "a"]]]) == ["name": "X", "fields": [["key": "a"]]])
        let distance: JSONValue = ["key": "distance", "label": "Distance", "type": "number", "unit": "km", "scale": 1]
        let ride: JSONObject = [
            "name": "Ride", "inputMethod": "form", "visibility": "public",
            "fields": [distance, ["key": "hr", "label": "Heart rate", "type": "number", "scale": 0, "visibility": "private"],
                       ["key": "cal", "label": "Calories", "type": "number", "scale": 0, "visibility": "unlisted", "unitOverride": "kcal"]],
            "rollups": [["key": "effort", "label": "Effort", "expr": "hr * 2"]],
            "metrics": [["key": "hr", "basis": "field", "field": "hr", "aggregation": "mean", "period": "week"]],
        ]
        var bare = ride
        bare["fields"] = [distance, ["key": "hr", "label": "Heart rate", "type": "number", "scale": 0],
                          ["key": "cal", "label": "Calories", "type": "number", "scale": 0]]
        #expect(TrackerPage.foreignCopy(ride) == bare, "each column less its visibility and its pin, everything else kept")
        let lifts: JSONObject = ["name": "Lifts", "fields": [["key": "reps"], ["key": "kg"]]]
        #expect(TrackerPage.foreignCopy(lifts) == lifts)
    }

    @Test func aForeignCopyOfAWorkout() {
        let run = B.workout("run", "Running", ["routes": ["visibility": "public"], "share": ["enabled": true], "engagement": "followers"])
        let copy = TrackerPage.foreignCopy(run.value)
        #expect(copy == B.workout().value, "still a run with its columns and metrics, its routes off")
        let priv = TrackerPage.foreignCopy(B.priv.value)
        #expect(priv["entryMode"] == "workout" && priv["sport"] == "run")
        #expect((priv["fields"]?.arrayValue ?? []).allSatisfy { $0.objectValue?["visibility"] == nil })
    }

    // MARK: The goal row of a cloned challenge (check-spaces.mjs)

    @Test func aClonedChallengesGoal() {
        func words(_ target: Int, _ extra: JSONObject) -> String? {
            let goal = (["type": "reach", "aggregation": "sum", "targetValue": .int(target)] as JSONObject).merging(extra) { $1 }
            let t = B.record("number", "clone", ["name": "Crew km", "inputMethod": "value", "unit": "km", "scale": 1, "goal": .object(goal)])
            return TrackerPage.goalRowWords(t, now: PageBench.metric.now, cal: B.utc, locale: B.en, viewer: PageBench.metric.viewer)
        }
        #expect(words(4000, [:]) == "400 km in all")
        #expect(words(200, ["period": "week", "scope": "current"]) == "20 km a week")
        #expect(words(80, ["cadence": ["frequency": "daily"]]) == "8 km a day")
    }
}
