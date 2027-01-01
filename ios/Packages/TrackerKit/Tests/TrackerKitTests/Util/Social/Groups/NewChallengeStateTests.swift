// Start something together: `src/screens/groups/NewChallenge.jsx`
// (docs/ios/port/13-screens-social-you.md §8, §20.1).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct NewChallengeStateTests {
    static let me = "did:plc:me"
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let locale = Locale(identifier: "en_US")
    static let words = DateWords(locale: locale, cal: cal)
    /// 18 October 2026, 20:20.
    static let now = Date(timeIntervalSince1970: 1_792_351_200)
    static let metric = UnitsViewer(system: .metric, did: me)
    static let imperial = UnitsViewer(system: .imperial, did: me)
    static let group = "at:space/did:plc:me/app.ethogram.group/3kcrew"
    static let mira = PickedPerson(did: "did:plc:mira", handle: "mira.test", displayName: "Mira Okafor")

    static func tracker(_ rkey: String, _ substrate: Substrate, _ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://\(me)/\(substrate.collection.nsid)/\(rkey)", rkey: rkey, collection: substrate.collection.nsid, value: value)
    }

    static let run = tracker("run", .number, ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance", "visibility": "public", "color": "moss"])
    static let read = tracker("read", .number, ["name": "Reading", "inputMethod": "value", "unit": "pages", "visibility": "unlisted"])
    static let pulse = TrackerRef(uri: "\(group)/\(me)/app.ethogram.number/pulse", rkey: "pulse", collection: Substrate.number.collection.nsid, space: group,
                                  value: ["name": "Resting pulse", "inputMethod": "value", "unit": "bpm", "visibility": "unlisted"])
    static let trackers = [run, read, pulse]

    static func fresh(_ invitees: [PersonRef] = [], group: String? = nil) -> NewChallengeState {
        NewChallengeState(invitees: invitees, group: group, myDid: me, now: now, cal: cal)
    }

    /// On the last step, with a run to 100 km.
    static func atWho(_ t: TrackerRef = run) -> NewChallengeState {
        var s = fresh()
        s.edit(.source(.tracker))
        s.edit(.tracker(t.uri))
        _ = submit(&s)
        s.edit(.win("reach"))
        s.edit(.target("100"))
        s.edit(.name("October 100"))
        _ = submit(&s)
        return s
    }

    static func submit(_ s: inout NewChallengeState) -> NewChallengeState.Press { s.submit(trackers: trackers, now: now, cal: cal, viewer: UnitsViewer(system: .metric, did: nil), locale: Self.locale) }

    /// The people a profile sent along: real DIDs with a name to show, not
    /// you, once each (`seedInvitees`).
    @Test func seededInvitees() {
        let people = NewChallengeState.seedInvitees([
            PersonRef(did: "did:plc:mira", handle: "mira.bsky.social", name: "Mira Okafor"), PersonRef(did: "did:plc:mira", handle: "again.test"),
            PersonRef(did: Self.me, handle: "alex.test"), PersonRef(did: "not-a-did", handle: "x.test"), PersonRef(did: "did:web:sam.example", name: "Sam"),
            PersonRef(did: "did:plc:anon"), PersonRef(),
        ], myDid: Self.me)
        #expect(people == [PickedPerson(did: "did:plc:mira", handle: "mira.bsky.social", displayName: "Mira Okafor"), PickedPerson(did: "did:web:sam.example", displayName: "Sam")])
        #expect(NewChallengeState.seedInvitees([], myDid: Self.me).isEmpty)
        for bad in ["did:", "did:plc:", "did:PLC:x", "did:plc:a b", "did:plc:é", "Did:plc:x"] {
            #expect(NewChallengeState.seedInvitees([PersonRef(did: bad, handle: "x.test")], myDid: nil).isEmpty, "\(bad)")
        }
        #expect(NewChallengeState.seedInvitees([PersonRef(did: "did:web:x.test:u%3A-1", handle: "x.test")], myDid: nil).count == 1)
    }

    @Test func itStartsWhereItWasOpened() {
        let plain = Self.fresh()
        #expect(plain.step == .what && plain.heading == "What will it count?" && plain.position == 1 && !plain.hasDraft && plain.draft.where == .public)
        let inGroup = Self.fresh(group: Self.group)
        #expect(inGroup.draft.where == .group && inGroup.draft.group == Self.group)
        let withMira = Self.fresh([PersonRef(did: "did:plc:mira", handle: "mira.test", name: "Mira Okafor")])
        #expect(withMira.people == [Self.mira] && withMira.draft.invitees == [Mention(did: "did:plc:mira", handle: "mira.test")])
        #expect(!withMira.hasDraft, "nothing was set up yet")
    }

    /// A step starts unmarked: a problem shows only once the button is pressed.
    @Test func aStepIsMarkedByThePress() {
        var s = Self.fresh()
        func foot() -> String { s.footLine(trackers: Self.trackers, now: Self.now, cal: Self.cal, viewer: UnitsViewer(system: .metric, did: nil), locale: Self.locale) }
        #expect(foot() == "" && s.buttonLabel == "Next: the rules")
        let press = Self.submit(&s)
        #expect(press == .fix(.source) && foot() == "Pick what it counts.")
        s.edit(.source(.tracker))
        let pick = Self.submit(&s)
        #expect(pick == .fix(.tracker) && s.tried)
        s.edit(.tracker(Self.run.uri))
        let next = Self.submit(&s)
        #expect(next == .next(.rules) && !s.tried && foot() == "")
        #expect(s.heading == "How does it work?" && s.buttonLabel == "Next: who it’s for")
    }

    /// How it is won belongs to what it counts, and a target to its unit.
    @Test func whatAChoiceClears() {
        var s = Self.atWho()
        s.back(to: .what)
        s.edit(.tracker(Self.read.uri))
        #expect(s.draft.win == nil && s.draft.target == "" && s.draft.name == "October 100")
        s.edit(.source(.scratch))
        s.edit(.kind("amount"))
        s.edit(.win("reach"))
        s.edit(.target("5"))
        s.edit(.measure("distance"))
        #expect(s.draft.dimension == "distance" && s.draft.target == "" && s.draft.win == "reach")
        s.edit(.measure(""))
        #expect(s.draft.dimension == nil)
    }

    /// The last step checks every step, and goes back to the first problem.
    @Test func createGoesBackToAProblem() {
        var s = Self.atWho()
        #expect(s.step == .who && s.buttonLabel == "Create October 100")
        s.edit(.name(" "))
        #expect(s.buttonLabel == "Create it")
        let press = Self.submit(&s)
        #expect(press == .back(to: .rules, .name) && s.step == .rules && s.tried)
        s.edit(.name("October 100"))
        _ = Self.submit(&s)
        let create = Self.submit(&s)
        #expect(create == .create && s.busy)
        let twice = Self.submit(&s)
        #expect(twice == .ignored, "one challenge a press")
        s.stopped()
        #expect(!s.busy && s.step == .who && s.hasDraft, "the draft stays to try again")
    }

    @Test func movingBack() {
        var s = Self.atWho()
        s.back()
        #expect(s.step == .rules)
        s.back(to: .who)
        #expect(s.step == .rules, "only an earlier one")
        s.back(to: .what)
        #expect(s.step == .what)
        s.back()
        #expect(s.step == .what)
        #expect(s.leaveTitle == "Leave without making October 100?")
        s.edit(.name(""))
        #expect(s.leaveTitle == "Leave without making it?" && NewChallengeState.leaveLine == "What you’ve set up so far isn’t kept.")
    }

    @Test func theStepsSayWhatWasPicked() {
        let s = Self.atWho()
        func values(_ s: NewChallengeState, _ viewer: UnitsViewer = Self.metric) -> [String?] {
            s.steps(trackers: Self.trackers, words: Self.words, cal: Self.cal, viewer: viewer).map(\.value)
        }
        let rows = s.steps(trackers: Self.trackers, words: Self.words, cal: Self.cal, viewer: Self.metric)
        #expect(rows.map(\.title) == ["What it counts", "The rules", "Who it’s for"])
        #expect(rows.map(\.state) == [.done, .done, .current] && rows.map(\.opens) == [true, true, false])
        #expect(values(s)[0] == "Run" && values(s)[1]?.hasPrefix("Reach 100 km") == true && values(s)[2] == nil)
        var new = Self.fresh()
        new.edit(.source(.scratch))
        new.edit(.kind("yesno"))
        _ = Self.submit(&new)
        #expect(values(new)[0] == "Yes or no" && values(new)[1] == nil)
    }

    /// Something new: only an amount measures, and a unit the app knows offers to.
    @Test func measures() {
        var s = Self.fresh()
        #expect(s.measure == NewChallengeState.Measure(measures: false, dimension: nil, unit: false, placeholder: "glasses, push-ups", precision: false, offer: nil))
        s.edit(.source(.scratch))
        s.edit(.kind("amount"))
        #expect(s.measure.measures && s.measure.unit && s.measure.precision && s.measure.placeholder == "km, pages, kg" && s.measure.offer == nil)
        s.edit(.unit("km"))
        #expect(s.measure.offer == .distance)
        s.edit(.measure("distance"))
        #expect(s.measure == NewChallengeState.Measure(measures: true, dimension: .distance, unit: false, placeholder: "km, pages, kg", precision: false, offer: nil))
        s.edit(.kind("count"))
        #expect(!s.measure.measures && s.measure.dimension == nil && s.measure.unit && !s.measure.precision && s.measure.offer == nil)
        s.edit(.kind("yesno"))
        #expect(!s.measure.unit)
    }

    @Test func targetFields() {
        func field(_ t: TrackerRef, _ viewer: UnitsViewer = Self.metric) -> (label: String, unit: String) {
            var s = Self.fresh()
            s.edit(.source(.tracker))
            s.edit(.tracker(t.uri))
            return NewChallengeState.targetField(Groups.metricOf(s.draft, trackers: [t]), viewer: viewer)
        }
        #expect(field(Self.run) == ("Target", "km") && field(Self.run, Self.imperial) == ("Target", "mi"))
        #expect(field(Self.tracker("focus", .time, ["name": "Focus", "inputMethod": "clock"])) == ("Target, in hours", "h"))
        #expect(field(Self.tracker("notes", .list, ["name": "Notes", "inputMethod": "note"])) == ("Target", "entries"))
        #expect(field(Self.tracker("lift", .dataset, ["name": "Strength", "fields": [["key": "reps", "label": "Reps", "type": "number"]]])) == ("Target", "rows"))
        #expect(field(Self.tracker("running", .dataset, ["name": "Running", "entryMode": "workout", "sport": "run", "fields": []])) == ("Target", "runs"))
    }

    @Test func whoItIsFor() {
        var s = Self.atWho()
        let open = s.who(trackers: Self.trackers)
        #expect(open.privacy == "The challenge, its board and who joined are public.")
        #expect(open.pickerLabel == "Invite people" && open.pickerVerb == "Invite")
        #expect(open.pickerHint == "Only the people you invite, and you, count on the board. Leave it empty to let anyone join.")
        s.edit(.where(.group))
        let group = s.who(trackers: Self.trackers)
        #expect(group.pickerLabel == "Add people" && group.pickerVerb == "Add" && group.pickerHint == "They become members of the group.")
        #expect(group.privacy == "Only members can open a group.")
        // Built from a tracker in a space, how that one is set up leaves it.
        var pulse = Self.atWho(Self.pulse)
        #expect(pulse.who(trackers: Self.trackers).privacy == "The challenge, its board and who joined are public, and so is how Resting pulse is set up.")
        #expect(!pulse.who(trackers: Self.trackers).takePartLine.isEmpty)
        pulse.edit(.where(.group))
        #expect(pulse.who(trackers: Self.trackers).privacy == "Only members can open a group, and they see how Resting pulse is set up.")
        pulse.edit(.group(Self.group))
        #expect(pulse.who(trackers: Self.trackers).privacy == "Only members can open a group.", "it is that group's already")
        // An Atmosphere Group's members are its own to change.
        #expect(pulse.who(trackers: Self.trackers).everyone == nil)
        #expect(pulse.who(trackers: Self.trackers, inAtGroup: true).everyone == "Everyone in the group can open it and join.")
        pulse.edit(.where(.public))
        #expect(open.everyone == nil && pulse.who(trackers: Self.trackers, inAtGroup: true).everyone == nil, "in public it invites")
        s.edit(.takePart(false))
        #expect(s.who(trackers: Self.trackers).takePartLine == "", "said while it is ticked")
    }

    @Test func whereItGoes() {
        var s = Self.atWho()
        s.edit(.invitees([Self.mira]))
        #expect(s.space(online: false) == .yours, "a public one rides the outbox")
        s.edit(.where(.group))
        s.edit(.groupName(" Crew "))
        #expect(s.space(online: false) == .offline)
        #expect(s.space(online: true) == .newGroup(name: "Crew", members: ["did:plc:mira"]))
        s.edit(.group(Self.group))
        #expect(s.space(online: true) == .group(Self.group, adding: ["did:plc:mira"]))
        s.edit(.group(""))
        #expect(s.draft.group == nil)
    }

    /// Your tracker counts it as it is, or a new one set up for it does, in the
    /// challenge's colour.
    @Test func takingPart() throws {
        func made(_ s: NewChallengeState, in space: String? = nil) throws -> ChallengeRef {
            let fields = try #require(Groups.challengeFields(s.draft, trackers: Self.trackers, myDid: Self.me, viewer: Self.metric, locale: Self.locale))
            return ChallengeRef(uri: "\(space.map { $0 + "/" } ?? "at://")\(Self.me)/app.ethogram.challenge/new", rkey: "new",
                                collection: TrackerCollection.challenge.nsid, space: space, value: fields.json)
        }
        var s = Self.atWho()
        #expect(try s.part(in: made(s), trackers: Self.trackers) == .bind(tracker: Self.run.uri))
        // In a group it can't: it isn't in the group, so a new one takes the
        // challenge's own colour, picked from its address.
        #expect(try s.part(in: made(s, in: Self.group), trackers: [Self.run]) == .copy(color: "plum"))
        s.edit(.takePart(false))
        #expect(try s.part(in: made(s), trackers: Self.trackers) == nil)
        let reading = Self.atWho(Self.read)
        guard case .copy = try reading.part(in: made(reading), trackers: Self.trackers) else { Issue.record("a tracker off your profile can't count in public"); return }
    }

    @Test func preview() throws {
        var s = Self.fresh()
        func preview(_ viewer: UnitsViewer = Self.metric) -> NewChallengeState.Preview? { s.preview(trackers: Self.trackers, words: Self.words, cal: Self.cal, viewer: viewer) }
        #expect(preview() == nil)
        s = Self.atWho()
        let shown = try #require(preview())
        #expect(shown.title == "October 100" && shown.color == "moss" && shown.counted == Self.run)
        #expect(shown.rule.hasPrefix("Reach 100 km"))
        #expect(preview(Self.imperial)?.rule.hasPrefix("Reach 100 mi") == true, "typed in the reader's unit")
        s.edit(.takePart(false))
        #expect(preview()?.counted == nil)
        s.edit(.name(" "))
        #expect(preview() == nil)
    }

    @Test func made() {
        var s = Self.atWho()
        #expect(s.end == nil)
        let challenge = ChallengeRef(uri: "at://\(Self.me)/app.ethogram.challenge/new", rkey: "new", collection: TrackerCollection.challenge.nsid, value: ["name": "October 100"])
        var open = s
        open.finished(challenge)
        #expect(open.heading == "October 100 is ready" && !open.hasDraft && !open.busy)
        #expect(open.end == NewChallengeState.End(line: "Share it to Bluesky so people can find it.", main: "Share to Bluesky", shares: true))
        #expect(open.steps(trackers: Self.trackers, words: Self.words, cal: Self.cal, viewer: Self.metric).allSatisfy { $0.state == .done && !$0.opens })
        open.back(to: .what)
        #expect(open.step == .who, "it is made")
        s.edit(.invitees([Self.mira]))
        s.finished(challenge)
        #expect(s.end == NewChallengeState.End(line: "Post the invite so they hear about it. It mentions them on Bluesky.", main: "Write the invite post", shares: true))
        var private1 = Self.atWho()
        private1.finished(ChallengeRef(uri: "\(Self.group)/\(Self.me)/app.ethogram.challenge/new", rkey: "new", collection: TrackerCollection.challenge.nsid, space: Self.group, value: [:]))
        #expect(private1.heading == "It is ready")
        #expect(private1.end == NewChallengeState.End(line: "The group’s members can open it now.", main: "Open the challenge", shares: false))
    }

    // MARK: What one of your trackers is

    /// `sourceWords`, in New tracker's words and the unit you read it in.
    @Test func aTrackersWords() {
        func words(_ substrate: Substrate, _ value: JSONObject, _ viewer: UnitsViewer = Self.metric) -> String? {
            NewChallengeState.sourceWords(Self.tracker("t", substrate, value), viewer: viewer)
        }
        func distance(_ extra: JSONObject = [:]) -> JSONValue {
            let column: JSONObject = ["key": "distance", "label": "Distance", "type": "number", "unit": "m", "scale": 3, "dimension": "distance"]
            return [.object(column.merging(extra) { $1 })]
        }
        let run: JSONObject = ["name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": "run", "fields": distance()]
        #expect(words(.dataset, run) == "A workout · km" && words(.dataset, run, Self.imperial) == "A workout · mi")
        let swim = run.merging(["sport": "swim"]) { $1 }
        #expect(words(.dataset, swim) == "A workout · m" && words(.dataset, swim, Self.imperial) == "A workout · yd")
        #expect(words(.dataset, ["inputMethod": "form", "entryMode": "workout", "sport": "row", "fields": []]) == "A workout")
        #expect(words(.dataset, ["inputMethod": "form"]) == "A form")
        let amount: JSONObject = ["inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance"]
        #expect(words(.number, amount) == "An amount · km" && words(.number, amount, Self.imperial) == "An amount · mi")
        // Your own pin wins.
        let pinned = amount.merging(["unitOverride": "mi"]) { $1 }
        #expect(words(.number, pinned) == "An amount · mi" && words(.number, pinned, Self.imperial) == "An amount · mi")
        #expect(NewChallengeState.sourceWords(Self.read, viewer: Self.metric) == "An amount · pages")
        let kept = TrackerRef(uri: "\(Self.group)/\(Self.me)/app.ethogram.number/m", rkey: "m", collection: Substrate.number.collection.nsid, space: Self.group,
                              value: ["name": "Meditate", "inputMethod": "toggle"])
        #expect(NewChallengeState.sourceWords(kept, viewer: Self.metric) == "Yes or no · A private space")
        // One that fills itself in, and Books and Films where they are kept (D-31).
        #expect(words(.number, ["inputMethod": "value", "unit": "plays", "connection": ["collection": "fm.teal.feed.play", "metric": "count"]])
            == "From another app · plays")
        func library(_ id: LibraryID) -> JSONObject { ["inputMethod": "value", "unit": "x", "connection": .object(Library.info(id).connection)] }
        #expect(words(.number, library(.books)) == "Kept in Bookhive" && words(.number, library(.films)) == "Kept in Popfeed")
    }
}
