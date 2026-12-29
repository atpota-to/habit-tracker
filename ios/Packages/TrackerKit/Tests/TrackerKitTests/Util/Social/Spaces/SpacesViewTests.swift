// Private spaces and groups in words (docs/ios/port/06-utils-social.md §5.16;
// scripts/check-spaces.mjs, en-GB in London at 20:20 on 18 October 2026).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SpacesViewTests {
    typealias V = SpacesView
    typealias B = GroupsBench

    static let PERSONAL = "at:space/did:plc:x/app.ethogram.personal/self"
    static let ROWAN = "did:plc:preview7member7rowan"
    static let IMANI = "did:plc:preview7member7imani"
    static let ME = "did:plc:preview7harness7fixturez"

    func gate(_ status: String?, supported: Bool = false, reason: String? = nil, error: String? = nil, code: Int? = nil,
              online: Bool = true) -> SpaceGate {
        V.spaceGate(SpaceGateInput(status: status, supported: supported, reason: reason, error: error, errorStatus: code), online: online)
    }

    // MARK: The two gates

    @Test("checking while nothing is known; ready once both pass, even mid re-check") func gateStates() {
        #expect(gate("idle").state == .checking)
        #expect(gate("checking").state == .checking)
        #expect(gate("ready", supported: true).state == .ready)
        #expect(gate("checking", supported: true).state == .ready)
    }

    @Test("which gate failed, in plain words") func gateWords() throws {
        let backend = gate("unsupported", reason: "backend")
        #expect(backend.state == .off)
        #expect(backend.reason == "backend")
        #expect(backend.title == "Not switched on for this app yet")
        #expect(backend.line == "This app’s server hasn’t turned private spaces on, so everything you track stays on the public network for now.")
        #expect(backend.after == "Once it does, sign out and back in to use them.")
        let pds = gate("unsupported", reason: "pds")
        #expect(pds.reason == "pds")
        #expect(pds.title == "Your account’s server doesn’t offer them yet")
        #expect(pds.line == "A private space is kept by the server that hosts your account, and most don’t offer one yet. Everything still works on the public network, and this turns on by itself once yours does.")
        #expect(pds.after == nil)
        let on = gate("unsupported"), off = gate("unsupported", online: false)
        #expect(on.reason == nil)
        #expect(on.line == "The check didn’t get an answer. Check again in a moment.")
        #expect(on.after == nil)
        #expect(off.line == "You’re offline. Checking needs a connection.")
        #expect(gate(nil).state == .off)
        #expect(gate(nil).title == "Couldn’t check just now")
    }

    @Test("a refused check says sign out and back in") func refused() {
        let line = "If it keeps happening, sign out and back in."
        #expect(gate("unsupported", code: 401).after == line)
        #expect(gate("unsupported", code: 403).after == line)
        #expect(gate("unsupported", error: "InsufficientScope: missing space scope").after == line)
        #expect(gate("unsupported", code: 503).after == nil)
        #expect(gate("unsupported", code: 401, online: false).after == nil)
    }

    @Test("a re-check says only what changed") func recheck() {
        let offPds = gate("unsupported", reason: "pds"), ready = gate("ready", supported: true)
        let isReady = SpaceGateInput(status: "ready", supported: true), isPds = SpaceGateInput(status: "unsupported", reason: "pds")
        #expect(V.recheckWords(before: offPds, isPds) == RecheckWords(text: "Checked. Nothing has changed."))
        #expect(V.recheckWords(before: ready, isReady) == RecheckWords(text: "Checked. Nothing has changed."))
        #expect(V.recheckWords(before: offPds, isReady) == RecheckWords(text: "Checked. Private spaces work here now.", quiet: true))
        #expect(V.recheckWords(before: ready, isPds)
            == RecheckWords(text: "Checked. Your account’s server doesn’t offer them yet.", quiet: true))
        #expect(V.recheckWords(before: ready, isReady, answered: false)
            == RecheckWords(text: "Couldn’t check just now. Try again in a moment."))
        #expect(V.recheckWords(before: gate("unsupported"), SpaceGateInput(status: "unsupported"), answered: false)
            == RecheckWords(text: "Still no answer. Try again in a moment."))
        #expect(V.recheckWords(before: nil, SpaceGateInput(status: "checking")) == RecheckWords(text: ""))
    }

    @Test("the Settings row") func rowValue() {
        func value(_ status: String?, supported: Bool = false, reason: String? = nil, groups: Int = 0) -> String {
            V.spacesRowValue(SpaceGateInput(status: status, supported: supported, reason: reason, groupCount: groups))
        }
        #expect(value("checking") == "")
        #expect(value("unsupported", reason: "pds") == "Not available")
        #expect(value("unsupported", reason: "backend") == "Not available")
        #expect(value("unsupported") == "")
        #expect(value("ready", supported: true) == "Just you")
        #expect(value("ready", supported: true, groups: 1) == "1 group")
        #expect(value("ready", supported: true, groups: 3) == "3 groups")
        #expect(value(nil) == "")
        #expect(value(nil, supported: true) == "Just you")
    }

    // MARK: Your space and your groups

    static func tracker(_ uri: String, space: String? = nil, _ value: JSONObject = [:]) -> TrackerRef {
        RepoRecord(uri: uri, rkey: uri, collection: TrackerCollection.dataset.nsid, space: space, value: value)
    }

    @Test("the trackers in a space, archived ones too") func inSpace() {
        let ts = [Self.tracker("a", space: Self.PERSONAL), Self.tracker("b"),
                  Self.tracker("c", space: Self.PERSONAL, ["archivedAt": "x"]), Self.tracker("d", space: "other")]
        #expect(V.trackersInSpace(ts, space: Self.PERSONAL, spaceOf: \.space).map(\.uri) == ["a", "c"])
        #expect(V.trackersInSpace(ts, space: nil, spaceOf: \.space).isEmpty)
        #expect(V.trackersInSpace(ts, space: "", spaceOf: { $0.space ?? "" }).isEmpty)
    }

    @Test("what your own space holds") func personalWords() {
        func words(_ count: Int, forms: Int = 0, columns: Int? = nil, routes: Int = 0, exists: Bool = true) -> String {
            V.personalWords(exists: exists, count: count, forms: forms, columns: columns, routes: routes)
        }
        #expect(words(0, exists: false) == "Not made yet")
        #expect(words(0) == "Nothing in it yet")
        #expect(words(1) == "1 tracker")
        #expect(words(4) == "4 trackers")
        #expect(words(0, forms: 1) == "Private columns of 1 form")
        #expect(words(0, forms: 3) == "Private columns of 3 forms")
        #expect(words(2, forms: 1) == "2 trackers and private columns of 1 form")
        #expect(words(1, forms: 0) == "1 tracker")
        #expect(words(0, forms: 2, exists: false) == "Not made yet")
        #expect(words(0, columns: 1) == "1 column")
        #expect(words(2, columns: 3) == "2 trackers and 3 columns")
        #expect(words(1, columns: 0) == "1 tracker")
        #expect(words(0, forms: 2, columns: 0) == "Nothing in it yet")
        #expect(words(0, columns: 2, exists: false) == "Not made yet")
        #expect(words(0, columns: 0, routes: 1) == "Routes of 1 workout")
        #expect(words(1, columns: 0, routes: 1) == "1 tracker and routes of 1 workout")
        #expect(words(1, columns: 1, routes: 1) == "1 tracker, 1 column and routes of 1 workout")
        #expect(words(4, columns: 0, routes: 0) == "4 trackers")
        #expect(words(0, columns: 2, routes: 1) == "2 columns and routes of 1 workout")
        #expect(words(1, columns: 2, routes: 3) == "1 tracker, 2 columns and routes of 3 workouts")
        #expect(words(0, columns: 0, routes: 0) == "Nothing in it yet")
        #expect(words(0, routes: 1, exists: false) == "Not made yet")
        #expect(words(0, forms: 2, routes: 2) == "Private columns of 2 forms and routes of 2 workouts")
    }

    @Test("a group's row, and names in a list") func rows() {
        #expect(V.groupRowWords(mine: true, members: 3) == "Yours · 3 members")
        #expect(V.groupRowWords(mine: false, members: 1) == "You’re a member · 1 member")
        #expect(V.groupRowWords(mine: true, members: nil) == "Yours")
        #expect(V.groupRowWords(mine: true, members: 0) == "Yours")
        #expect(V.namesWords(["A"]) == "A")
        #expect(V.namesWords(["A", "B"]) == "A and B")
        #expect(V.namesWords(["A", "B", "C"]) == "A, B and C")
        #expect(V.namesWords(["A", "B", "C", "D", "E"]) == "A, B, C and 2 more")
        #expect(V.namesWords([]) == "")
        #expect(V.namesWords([" A ", "", nil, "B"]) == "A and B")
    }

    static func form(_ uri: String, _ name: String, _ fields: String, space: String? = nil) -> TrackerRef {
        tracker(uri, space: space, ["name": .string(name), "inputMethod": "form", "visibility": "public",
                                    "fields": .array(SocialBench.list(fields))])
    }

    @Test("the forms whose private columns it keeps") func forms() throws {
        let ts = [
            Self.form("z", "Zen", #"[{"key":"calm","label":"Calm","type":"number","visibility":"private"}]"#),
            Self.form("s", "Space form", #"[{"key":"hr","label":"Heart rate","type":"number","visibility":"private"}]"#, space: Self.PERSONAL),
            Self.form("p", "Plain", #"[{"key":"km","label":"Distance","type":"number"}]"#),
            Self.form("u", "Unlisted", #"[{"key":"kcal","label":"Calories","type":"number","visibility":"unlisted"}]"#),
            Self.form("a", "Arm", #"[{"key":"w","label":"Weight","type":"number","visibility":"private"},{"key":"pw","label":"","type":"number","visibility":"private"}]"#),
        ]
        let got = V.formsWithPrivateColumns(ts, spaceOf: \.space)
        #expect(got.map(\.uri) == ["a", "z"])
        #expect(got.map(\.name) == ["Arm", "Zen"])
        #expect(got.map(\.columns) == [["Weight", "pw"], ["Calm"]])
        #expect(got.map(\.subtitle) == ["Weight and pw", "Calm"])
        #expect(got.allSatisfy { !$0.routes })
        #expect(got.first?.tracker == ts[4])
        let ride = Self.form("r", "Ride", """
            [{"key":"distance","label":"Distance","type":"number","dimension":"distance","unit":"m","scale":3},
             {"key":"moving","label":"Moving time","type":"duration","unit":"min","scale":0},
             {"key":"hr","label":"Heart rate","type":"number","unit":"bpm","scale":0,"visibility":"private"},
             {"key":"calories","label":"Calories","type":"number","unit":"kcal","scale":0,"visibility":"unlisted"}]
            """)
        let row = try #require(V.formsWithPrivateColumns([ride], spaceOf: { _ in nil }).first)
        #expect(row.name == "Ride")
        #expect(row.columns == ["Heart rate"])
        #expect(row.subtitle == "Heart rate")
    }

    static func workout(_ uri: String, _ name: String, routes: String?, fields: JSONValue = SocialBench.columns("ride"),
                        space: String? = nil) -> TrackerRef {
        var value: JSONObject = ["name": .string(name), "inputMethod": "form", "entryMode": "workout", "sport": "ride",
                                 "visibility": "public", "fields": fields]
        if let routes { value["routes"] = ["visibility": .string(routes)] }
        return tracker(uri, space: space, value)
    }

    @Test("a workout's private routes are listed, even with no private column") func routes() throws {
        let ts = [
            Self.workout("c", "Cycling", routes: "private"),
            Self.workout("b", "Both", routes: "private", fields: SocialBench.columns("ride", ["hr": ["visibility": "private"]])),
            Self.workout("p", "Public routes", routes: "public"),
            Self.workout("o", "Routes off", routes: nil),
            Self.workout("s", "In a space", routes: "private", space: Self.PERSONAL),
            Self.tracker("f", ["name": "Plain form", "inputMethod": "form", "visibility": "public",
                               "routes": ["visibility": "private"],
                               "fields": .array(SocialBench.list(#"[{"key":"km","label":"Distance","type":"number"}]"#))]),
        ]
        let got = V.formsWithPrivateColumns(ts, spaceOf: \.space)
        #expect(got.map(\.uri) == ["b", "c"])
        #expect(got.map(\.columns) == [["Average heart rate"], []])
        #expect(got.map(\.routes) == [true, true])
        #expect(got.map(\.subtitle) == ["Average heart rate and routes", "Routes"])
        let all = SocialBench.columns("ride").arrayValue ?? []
        let many = Self.workout("m", "Many", routes: "private", fields: .array(all.map { column in
            .object((column.objectValue ?? [:]).merging(["visibility": "private"]) { $1 })
        }))
        let m = try #require(V.formsWithPrivateColumns([many], spaceOf: { _ in nil }).first)
        #expect(m.routes)
        #expect(m.subtitle == "Distance, Moving time, \(all.count - 2) more and routes")
    }

    /// 13 §20.2 A's six forms: columns and routes named together, by name.
    @Test("columns and routes are named together") func columnsAndRoutes() {
        func column(_ key: String, _ label: String?, _ visibility: String? = "private") -> JSONValue {
            var field: JSONObject = ["key": .string(key), "type": "number"]
            field["label"] = label.map(JSONValue.string)
            field["visibility"] = visibility.map(JSONValue.string)
            return .object(field)
        }
        let hr = column("hr", "Heart rate"), calories = column("kcal", "Calories")
        let ts = [
            Self.workout("t", "Three", routes: "private", fields: [hr, calories]),
            Self.workout("sw", "Swims", routes: "private", fields: [hr, calories, column("a", "A"), column("b", nil)]),
            Self.form("sp", "Kept", #"[{"key":"hr","label":"Heart rate","type":"number","visibility":"private"}]"#, space: Self.PERSONAL),
            Self.workout("ru", "Running", routes: "private", fields: [column("km", "Distance", nil), hr]),
            Self.workout("ri", "Ride", routes: nil, fields: [hr, column("kcal", "Calories", "unlisted")]),
            Self.workout("l", "Lifts", routes: nil, fields: [hr, column("w", "Power")]),
            Self.workout("c", "Cycling", routes: "private", fields: [column("km", "Distance", nil)]),
        ]
        let got = V.formsWithPrivateColumns(ts, spaceOf: \.space)
        #expect(got.map(\.name) == ["Cycling", "Lifts", "Ride", "Running", "Swims", "Three"])
        #expect(got.map(\.subtitle) == [
            "Routes", "Heart rate and Power", "Heart rate", "Heart rate and routes", "Heart rate, Calories, 2 more and routes",
            "Heart rate, Calories and routes",
        ])
        #expect(got.first?.columns == [] && got[4].columns == ["Heart rate", "Calories", "A", "b"])
    }

    // MARK: A new group

    @Test("a draft with anything in it asks before leaving") func draftContent() {
        #expect(!V.groupDraftHasContent(GroupDraft()))
        #expect(!V.groupDraftHasContent(GroupDraft(name: "  ")))
        #expect(V.groupDraftHasContent(GroupDraft(name: "Crew")))
        #expect(V.groupDraftHasContent(GroupDraft(description: "x")))
        #expect(V.groupDraftHasContent(GroupDraft(members: ["did:a"])))
    }

    @Test("spaces at all, then the name, then the connection") func problems() throws {
        let crew = GroupDraft(name: "Crew")
        #expect(V.newGroupProblem(GroupDraft()) == NewGroupProblem(field: "name", message: "Give the group a name."))
        #expect(V.newGroupProblem(crew, online: false) == NewGroupProblem(message: "You’re offline. Making a group needs a connection."))
        #expect(V.newGroupProblem(crew, supported: false)
            == NewGroupProblem(message: "Groups need private spaces, which aren’t available on this account."))
        #expect(V.newGroupProblem(crew) == nil)
    }

    @Test("what a group is made with: trimmed, held to its limits, each person once, never you") func clean() {
        let d = V.cleanGroupDraft(GroupDraft(name: "  \(String(repeating: "x", count: 150))  ", description: "  ",
                                             members: ["did:a", "did:b", "did:a", "did:me", "nope"]), myDid: "did:me")
        #expect(d == CleanGroupDraft(name: String(repeating: "x", count: V.groupNameMax), members: ["did:a", "did:b"]))
        #expect(V.cleanGroupDraft(GroupDraft(name: "Crew", description: " For runs "), myDid: nil).description == "For runs")
        let family = V.cleanGroupDraft(GroupDraft(name: String(repeating: "👨‍👩‍👧", count: 60)), myDid: nil).name
        #expect(family == String(repeating: "👨‍👩‍👧", count: 11))
        #expect(V.cleanGroupDraft(GroupDraft(name: String(repeating: "é", count: 150)), myDid: nil).name == String(repeating: "é", count: 100))
    }

    @Test("the foot says only what no field shows") func why() {
        let none = GroupDraft(), crew = GroupDraft(name: "Crew")
        let offline = "You’re offline. Making a group needs a connection."
        #expect(V.newGroupWhy(none, tried: true) == "")
        #expect(V.newGroupWhy(none) == "")
        #expect(V.newGroupWhy(none, online: false) == offline)
        #expect(V.newGroupWhy(crew, online: false, tried: true) == offline)
        #expect(V.newGroupWhy(crew, outcome: "none") == "Nothing was made. Try again.")
        #expect(V.newGroupWhy(crew, tried: true) == "")
        #expect(V.newGroupWhy(crew, supported: false).contains("private spaces"))
    }

    @Test("after a failed create: made, none, or can't tell") func failedCreate() {
        let before = ["g1"], g1 = (uri: "g1", mine: true), g2 = (uri: "g2", mine: true)
        #expect(V.afterFailedCreate(before: before, after: [g1, g2]) == .made("g2"))
        #expect(V.afterFailedCreate(before: before, after: [g1]) == FailedCreate.none)
        #expect(V.afterFailedCreate(before: before, after: [g1], listed: false) == .unsure)
        #expect(V.afterFailedCreate(before: before, after: [g1, (uri: "g3", mine: false)]) == FailedCreate.none)
        #expect(V.afterFailedCreate(before: [], after: [(uri: "a", mine: true), (uri: "b", mine: true)]) == .unsure)
        #expect(V.halfMadeGroup(before: before, after: [g1, g2]) == "g2")
        #expect(V.halfMadeGroup(before: before, after: [g1]) == nil)
    }

    @Test("what a half-made group is missing, by where it stopped") func halfMade() {
        func words(_ failed: GroupStepFailure, _ pending: [String], _ picked: Int) -> String {
            V.halfMadeWords(failed: failed, pending: pending, owner: "me", picked: picked)
        }
        func adding(_ who: String) -> String { "Adding people stopped part way, so \(who) in it yet, and it has no name yet." }
        #expect(words(.name, [], 2) == "Everyone you picked is in it, but its name didn’t save, so it shows as “A private group” for now.")
        #expect(words(.name, [], 0) == "It’s made, but its name didn’t save, so it shows as “A private group” for now.")
        #expect(words(.members, ["b"], 2) == adding("1 of the 2 people you picked isn’t"))
        #expect(words(.members, ["a"], 1) == adding("the person you picked isn’t"))
        #expect(words(.members, ["a", "b", "c"], 3) == adding("the 3 people you picked aren’t"))
        #expect(words(.members, ["me"], 0) == "Setting it up stopped part way, so it has no name yet.")
        #expect(words(.members, ["me", "a"], 3) == adding("1 of the 3 people you picked isn’t"))
        #expect(words(.members, ["a", "b"], 2) == adding("the 2 people you picked aren’t"))
    }

    @Test("what deleting a group takes with it") func deleting() {
        let rest = "access to the group, its challenges and what they keep in it. What their apps have already synced can’t be recalled."
        #expect(V.deleteGroupWords(trackers: []) == DeleteGroupWords(description: "Everyone loses \(rest)", button: "Delete"))
        #expect(V.deleteGroupWords(trackers: [("Crew km", 12)]) == DeleteGroupWords(
            description: "Your tracker in it, Crew km, goes too, with its 12 entries. Everyone else loses \(rest)", button: "Delete it and 1 tracker"))
        #expect(V.deleteGroupWords(trackers: [("A", 1), ("B", 0), ("C", 2), ("D", 0)]) == DeleteGroupWords(
            description: "Your 4 trackers in it (A, B, C and 1 more) go too, with their 3 entries. Everyone else loses \(rest)",
            button: "Delete it and 4 trackers"))
        #expect(V.deleteGroupWords(trackers: [("A", 0)]).description == "Your tracker in it, A, goes too. Everyone else loses \(rest)")
        #expect(V.deleteGroupWords(trackers: [("A", 1), ("", 0)]).description
            == "Your 2 trackers in it (A and Untitled) go too, with their 1 entry. Everyone else loses \(rest)")
    }

    // MARK: A group's board

    /// The fixture's Crew 400 km: three members' own trackers in one group,
    /// scored by the challenge's goal and ranked.
    static func crew(measured: Bool) -> (ranked: [RankedRow], v: ChallengeValue) {
        let group = "at:space/\(ME)/\(B.NS).group/3mvrp6rps22k2"
        let k = measured ? 100_000 : 1
        let template: JSONObject = measured
            ? ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3, "color": "moss"]
            : ["inputMethod": "value", "unit": "km", "scale": 1, "color": "moss"]
        let goal: JSONValue = ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase",
                               "targetValue": .int(4000 * k)]
        let v = ChallengeValue(raw: ["name": "Crew 400 km", "substrate": "number", "startDate": "2026-09-20T06:00:00.000Z",
                                     "endDate": "2026-10-20T06:00:00.000Z", "visibility": "unlisted", "goal": goal,
                                     "template": .object(template)])
        let members: [(did: String, name: String?, days: [(Int, Int)])] = [
            (ME, nil, [(9, 121), (12, 96), (14, 88), (16, 74)]),
            (ROWAN, "Rowan", [(10, 140), (13, 132), (15, 118), (17, 96)]),
            (IMANI, "Imani", [(11, 64), (14, 52), (16, 47)]),
        ]
        let rows = members.map { m -> RankedRow in
            let t = SocialBench.T("number", "t1", ["name": "Crew km", "goal": goal].merging(template) { $1 }, did: m.did, space: group)
            let entries = m.days.map { day, value in
                SocialBench.E(t, "e\(day)", ["date": .string("2026-10-\(day < 10 ? "0" : "")\(day)"), "value": .int(value * k)])
            }
            let status = Challenge.progress(v, tracker: t, entries: entries, now: B.NOW, engine: B.engine)
            return RankedRow(id: m.did, did: m.did, name: m.name, current: status?.current, progress: status?.progress,
                             you: m.did == ME, trackerUri: m.did == ME ? nil : t.uri)
        }
        return (Groups.rankRows(rows, v), v)
    }

    @Test("the board: yours named You and never linked") func board() throws {
        let (ranked, v) = Self.crew(measured: false)
        let rows = Groups.boardRows(ranked, v, hrefFor: { did, _ in "/profile/\(did)" }, locale: B.gb, viewer: B.metric)
        #expect(rows.map(\.rank) == [1, 2, 3])
        #expect(rows.map(\.name) == ["Rowan", "You", "Imani"])
        #expect(rows.map(\.value) == ["48.6", "37.9", "16.3"])
        #expect(rows.map(\.you) == [false, true, false])
        #expect(rows.map(\.href) == ["/profile/\(Self.ROWAN)", nil, "/profile/\(Self.IMANI)"])
        let linked = Groups.boardRows(ranked, v, hrefFor: { did, r in
            r.trackerUri.map { "/space/\($0.dropFirst(SpaceURI.prefix.count))" } ?? "/profile/\(did)"
        }, locale: B.gb, viewer: B.metric)
        let href = try #require(linked[0].href)
        #expect(href.hasPrefix("/space/"))
        #expect(href.hasSuffix("/\(Self.ROWAN)/app.ethogram.number/t1"))
        #expect(linked[1].href == nil)
        // What a press opens, in the app: the member's tracker, or the member.
        let opens = Groups.boardRows(ranked, v, hrefFor: { did, r in r.trackerUri ?? did }, locale: B.gb, viewer: B.metric)
        #expect(opens.map(\.trackerURI) == [ranked[0].trackerUri, nil, ranked[2].trackerUri])
        #expect(opens[0].trackerURI?.hasPrefix("at:space/") == true && opens[1].href == nil)
        let people = Groups.boardRows(ranked, v, hrefFor: { did, _ in did }, locale: B.gb, viewer: B.metric)
        #expect(people.map(\.trackerURI) == [nil, nil, nil] && people[0].href == Self.ROWAN)
        #expect(rows[0].fraction == 1)
        let last = try #require(rows[2].fraction)
        #expect(last > 0.33 && last < 0.35)
        #expect(V.groupPlace(ranked) == Groups.Standing(strong: "2nd", rest: "of 3", kind: ""))
        #expect(V.groupPlace(ranked.filter(\.you)) == nil)
    }

    @Test("the line under it, and each reader's units") func boardLine() {
        let (ranked, v) = Self.crew(measured: false)
        let km = "103 km together. Totals in km, from each person’s tracker for this challenge."
        #expect(V.boardLine(ranked, v, locale: B.gb, viewer: B.metric) == km)
        var streak = v.raw
        streak["goal"] = ["type": "streak", "cadence": ["frequency": "daily"]]
        #expect(!V.boardLine(ranked, ChallengeValue(raw: streak), locale: B.gb, viewer: B.metric).contains("together"))

        let (measured, mv) = Self.crew(measured: true)
        #expect(measured.first?.current == 48600)
        func values(_ viewer: UnitsViewer) -> [String] { Groups.boardRows(measured, mv, locale: B.gb, viewer: viewer).map(\.value) }
        #expect(values(B.metric) == ["48.60", "37.90", "16.30"])
        #expect(V.boardLine(measured, mv, locale: B.gb, viewer: B.metric) == km)
        #expect(values(B.imperial) == ["30.20", "23.55", "10.13"])
        #expect(V.boardLine(measured, mv, locale: B.gb, viewer: B.imperial)
            == "64 mi together. Totals in mi, from each person’s tracker for this challenge.")
    }

    @Test("a board the least wins, and a streak's") func boardOrder() {
        let limit = B.value(#"{"substrate":"number","goal":{"type":"limit","targetValue":50},"template":{"inputMethod":"value","unit":"km","scale":1}}"#)
        let ranked = [RankedRow(id: "a", current: 1, rank: 1), RankedRow(id: "b", did: "did:b", current: 4, you: true, rank: 2),
                      RankedRow(id: "c", did: "did:c", current: nil, rank: 3), RankedRow(id: "d", did: "did:d", name: "Dee", current: 0, rank: 4)]
        let rows = Groups.boardRows(ranked, limit, hrefFor: { did, _ in "/p/\(did)" }, locale: B.gb, viewer: B.metric)
        #expect(rows.map(\.value) == ["1.0", "4.0", "", "0.0"])
        #expect(rows.map(\.fraction) == [0, 0, nil, 1])
        #expect(rows.map(\.name) == ["A member", "You", "A member", "Dee"])
        #expect(rows.map(\.href) == [nil, nil, "/p/did:c", "/p/did:d"])
        // One that couldn't be read moves nobody's bar.
        let read = Groups.boardRows(Array(ranked.prefix(3)), limit, locale: B.gb, viewer: B.metric)
        #expect(read.map(\.fraction) == [1, 0.25, nil])
        let streak = B.value(#"{"substrate":"number","goal":{"type":"streak"}}"#)
        let days = Groups.boardRows([RankedRow(id: "a", current: 3, rank: 1), RankedRow(id: "b", current: 1, rank: 2)], streak,
                                    locale: B.gb, viewer: B.metric)
        #expect(days.map(\.value) == ["3", "1"])
        #expect(days.map(\.fraction) == [1, 1.0 / 3])
    }

    // MARK: Someone else's tracker in a space

    @Test("one line per reason, each different") func remote() {
        #expect(Set(RemoteSpaceReason.allCases.map { V.remoteSpaceWhy($0) }).count == 9)
        #expect(V.remoteSpaceWhy(.signedOut) == "It’s kept in a private space, which only its members can open once signed in.")
        let unread = "It’s kept in a private space, and it couldn’t be read just now. Try again later."
        #expect(V.remoteSpaceWhy(.error) == unread)
        #expect(V.remoteSpaceWhy(nil) == unread)
        #expect(V.remoteSpaceWhy(RemoteSpaceReason(rawValue: "?")) == unread)
        #expect(V.remoteSpaceWhy(.signin).contains("Sign in again"))
    }

    @Test("a lapsed sign-in is not a refusal") func readReason() {
        func reason(_ status: Int? = nil, _ code: String? = nil, _ message: String? = nil) -> RemoteSpaceReason {
            V.spaceReadReason(status: status, code: code, message: message)
        }
        #expect(reason(401, "FRONTEND_SESSION_INVALID") == .signin)
        #expect(reason(401, "OAUTH_SESSION_MISSING") == .signin)
        #expect(reason(nil, nil, "Not authenticated") == .signin)
        #expect(reason(403, "Forbidden") == .refused)
        #expect(reason(401, "InvalidToken") == .refused)
        #expect(reason(500, nil, "Could not access the member’s host") == .error)
        #expect(reason(502) == .error)
        #expect(reason() == .error)
        #expect(reason(500, nil, "You are Not A Member of it") == .refused)
        #expect(reason(nil, nil, "FORBIDDEN") == .refused)
    }

    @Test("no dash, no jargon, and private only of a space or a group") func copy() {
        let crew = GroupDraft(name: "Crew")
        var said = [gate("unsupported", reason: "backend"), gate("unsupported", reason: "pds"), gate("unsupported", code: 401),
                    gate("unsupported", online: false)].flatMap { [$0.title, $0.line, $0.after] }.compactMap { $0 }
        said += RemoteSpaceReason.allCases.map { V.remoteSpaceWhy($0) }
        said += [V.newGroupProblem(GroupDraft()), V.newGroupProblem(crew, online: false), V.newGroupProblem(crew, supported: false)]
            .compactMap { $0?.message }
        said += [GroupStepFailure.name, .members].flatMap { step in
            [0, 1, 2].map { V.halfMadeWords(failed: step, pending: ["a"], owner: "me", picked: $0) }
        }
        said += [0, 1, 2].map { n in V.deleteGroupWords(trackers: (0..<n).map { ("T\($0)", 0) }).description }
        said += [V.recheckWords(before: nil, SpaceGateInput(status: "ready", supported: true)).text,
                 V.groupRowWords(mine: true, members: 3), V.personalWords(exists: true, count: 0)]
        #expect(said.count > 25)
        for line in said {
            #expect(!line.contains("\u{2014}") && !line.contains("PDS") && !line.lowercased().contains("encrypt"), "\(line)")
            let rest = line.replacing(/private (space|group)s?/.ignoresCase(), with: "")
            #expect(!rest.lowercased().contains("private"), "\(line)")
        }
    }
}
