// FirstRunState: `src/screens/onboarding/FirstRun.jsx` and `ProfileStep.jsx`
// (docs/ios/port/11-screens-home-checkin.md §9; Apple Health's step, 25 §3.1,
// is native). It was also run beside the web's own screens, under React, on
// 1,600 random walks through them in four time zones (24,500 steps): what they
// showed, wrote and said was the same.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FirstRunStateTests {
    typealias Reading = FirstRunState.Reading

    static let new = OnboardingFacts(load: LoadFacts(status: .ready, loadedAt: nil, settledAt: nil), onboardedAt: nil,
                                     hasTrackers: false, hasFolders: false)
    static let replay = OnboardingFacts(load: LoadFacts(status: .ready, loadedAt: nil, settledAt: nil),
                                        onboardedAt: "2026-10-01T08:00:00Z", hasTrackers: true, hasFolders: false)
    static let mira = PendingReferrer(did: "did:plc:mira", ref: "mira.bsky.social")

    static func idea(_ key: String) -> FirstRunIdea { FirstRunIdeas.ideas.first { $0.id == "idea:\(key)" }! }
    static func tracker(_ name: String, _ rkey: String, _ substrate: String = "number") -> TrackerRef {
        PageBench.record(substrate, rkey, ["name": .string(name)], did: PageBench.me)
    }
    static func begin(_ r: Reading = Reading(sessionName: "Alex Rivera", sessionHandle: "alex.bsky.social"), path: String? = nil,
                      _ store: OnboardingFacts = new, picks: String...) -> FirstRunState {
        var s = FirstRunState(r, path: path, store: store)
        for key in picks { s.pick(idea(key), true) }
        return s
    }
    /// On the profile step, with Bluesky's answer in.
    static func you(_ probe: ProfileProbe?, _ r: Reading = Reading(sessionName: "Alex Rivera", sessionHandle: "alex.bsky.social")) -> FirstRunState {
        var s = begin(r, picks: "water")
        let run = s.startLookup(ready: true, online: true)
        _ = s.next()
        if let run, let probe { s.looked(run, probe) }
        return s
    }
    static let found = ProfileProbe.found(["displayName": "Alex on Bluesky", "description": "Runs on Sundays"])

    // MARK: The steps

    @Test func threeSteps() {
        var s = Self.begin(picks: "running")
        #expect(s.steps == [.ideas, .you, .setup] && s.count == "1 of 3" && !s.canGoBack)
        #expect(s.next() && s.step == .you && s.count == "2 of 3" && s.canGoBack)
        #expect(s.next() && s.step == .setup && s.count == "3 of 3")
        _ = s.next()
        #expect(s.step == .setup)
        s.back()
        s.back()
        s.back()
        #expect(s.step == .ideas && s.picked == ["idea:running"], "and nothing is lost")
    }

    @Test("Who is asked about the profile, and the invite")
    func whichSteps() {
        let has = Reading(hasProfile: true)
        #expect(Self.begin(has).steps == [.ideas, .setup])
        var s = Self.begin(Reading(hasProfile: true, referrer: Self.mira), picks: "water")
        #expect(s.steps == [.ideas, .you, .setup] && !s.asksProfile && s.youTitle == "An invite")
        #expect(s.youPrivacy(invite: true) == Referrals.invitePublic && s.youPrivacy(invite: false) == nil)
        // Answered, the invite stays.
        s.update(has)
        #expect(s.referrer == Self.mira && s.count == "1 of 3")
        // Its resolver may come back with nobody.
        #expect(Self.begin(Reading(hasProfile: true, referrer: PendingReferrer(did: "", ref: "x"))).steps == [.ideas, .setup])

        // Finish itself writes a profile: the page once seen keeps its place.
        s = Self.begin(picks: "water")
        _ = s.next()
        _ = s.next()
        s.update(has)
        #expect(s.count == "3 of 3")
    }

    @Test func whereItEnds() {
        #expect(Self.begin(path: "/challenge/did:plc:x/3k?ref=mira&tab=notes").landing == "/challenge/did:plc:x/3k?tab=notes", "the invite was taken off it")
        #expect(Self.begin().landing == "/" && Self.begin(path: "/sign-in").landing == "/")
        #expect(Self.begin(path: "/challenge/did:plc:x/3k", Self.replay).landing == "/")
    }

    // MARK: Ideas

    @Test func nothingPicked() {
        var s = Self.begin()
        #expect(s.pickNote == "" && s.pickedWords == "Nothing picked yet")
        #expect(!s.next() && s.step == .ideas && s.pickNote == "Pick one or more to go on, or skip for now.")
        s.pick(Self.idea("water"), true)
        #expect(s.pickNote == "" && s.pickedWords == "1 picked")
        s.pick(Self.idea("water"), false)
        #expect(s.pickNote == "" && s.picked.isEmpty, "said again only when Next is")
        for key in ["running", "water", "mood", "reading"] { s.pick(Self.idea(key), true) }
        s.pick(Self.idea("mood"), true)
        #expect(s.pickedWords == "4 picked" && s.ideas.map(\.label) == ["Running", "Water", "Mood", "Reading"])
    }

    @Test func typedIdeas() {
        var s = Self.begin()
        s.add()
        s.type("  ")
        s.add()
        #expect(s.picked.isEmpty)
        // Words naming an idea press its chip.
        s.type("water")
        s.add()
        #expect(s.picked == ["idea:water"] && s.typed == "" && s.custom.isEmpty)
        s.type("feed the cat")
        s.add()
        #expect(s.custom.map(\.label) == ["Feed the cat"] && s.picked == ["idea:water", "custom:feed the cat"])
        // Taken back, its chip stays; typed again, it is the same one.
        s.pick(s.custom[0], false)
        s.type("Feed The Cat")
        s.add()
        #expect(s.custom.count == 1 && s.picked.last == "custom:feed the cat")
        // Next adds what is still in the field.
        s = Self.begin()
        s.type("knit")
        #expect(s.next() && s.ideas.map(\.label) == ["Knit"] && s.step == .you)
    }

    @Test func aTypedOnesShape() {
        var s = Self.begin()
        s.type("feed the cat")
        s.add()
        var idea = s.custom[0]
        idea.note = "a count"
        s.shape(idea)
        #expect(s.custom == [idea] && s.ideas == [idea] && s.isPicked(idea))
        // One that was never typed has no chip to change.
        s.shape(Self.idea("water"))
        #expect(s.custom == [idea])
    }

    @Test func aReplayHoldsWhatItHas() {
        var s = Self.begin(Reading(trackers: [Self.tracker("Water", "w")]), Self.replay)
        #expect(s.isTracked(Self.idea("water")) && !s.isTracked(Self.idea("mood")))
        s.type("water")
        s.add()
        #expect(s.notice == "You already track Water." && s.picked.isEmpty && s.typed == "water")
        s.type("wat")
        #expect(s.notice == "")
    }

    // MARK: Apple Health

    @Test func theHealthStep() {
        var s = Self.begin(Reading(hasHealth: true), picks: "running", "water")
        #expect(s.steps == [.ideas, .you, .setup] && s.healthIdeas.isEmpty, "neither can be filled in")
        for key in ["steps", "sleep", "meditation", "weight"] { s.pick(Self.idea(key), true) }
        #expect(s.steps == [.ideas, .health, .you, .setup] && s.count == "1 of 4")
        #expect(s.healthIdeas.map(\.idea.label) == ["Steps", "Sleep", "Meditation", "Weight"] && s.filled.isEmpty)
        #expect(s.next() && s.step == .health)
        s.fill(Self.idea("steps"), true)
        #expect(s.joinSentence
            == "All five join the evening check-in. Steps fills in from Apple Health, so it stays on Trackers. You can move any of them later.")
        s.fill(Self.idea("sleep"), true)
        #expect(s.filled.map(\.idea.label) == ["Steps", "Sleep"])
        #expect(s.joinSentence
            == "All four join the evening check-in. Steps and Sleep fill in from Apple Health, so they stay on Trackers. You can move any of them later.")
        #expect(s.plan.filled.map(\.label) == ["Steps", "Sleep"])
        s.fill(Self.idea("sleep"), false)
        #expect(s.next() && s.step == .you && s.count == "3 of 4")
        // A pick taken back takes its tick with it.
        s.back()
        s.back()
        s.pick(Self.idea("steps"), false)
        s.pick(Self.idea("steps"), true)
        #expect(s.filled.isEmpty)
        // No Apple Health here, or a tracker already.
        #expect(Self.begin(picks: "steps").steps == [.ideas, .you, .setup])
        let had = Self.begin(Reading(trackers: [Self.tracker("Steps", "s")], hasHealth: true), picks: "steps", "sleep")
        #expect(had.healthIdeas.map(\.idea.label) == ["Sleep"])
    }

    // MARK: How friends see you

    @Test func askingBluesky() throws {
        var s = Self.begin(picks: "water")
        #expect(s.startLookup(ready: false, online: true) == nil && s.isLooking && !s.isEditing)
        let first = s.startLookup(ready: true, online: true), second = s.startLookup(ready: true, online: true)
        try s.looked(#require(first), .absent)
        #expect(s.isLooking, "asked again since")
        try s.looked(#require(second), .failed)
        #expect(!s.isLooking && s.isEditing && s.lookupFailure(online: true)
            == "Couldn’t check for your Bluesky profile. What you type here is saved, and anything you leave blank still comes from Bluesky.")
        #expect(s.lookupFailure(online: false)
            == "You’re offline, so your Bluesky profile can’t be checked. What you type here is saved, and anything you leave blank still comes from Bluesky.")
        let offline = s.startLookup(ready: true, online: false), again = s.startLookup(ready: true, online: true)
        #expect(offline == nil)
        #expect(s.lookup == .checking && s.isLooking && s.isEditing, "the editor stays")
        try s.looked(#require(again), Self.found)
        #expect(s.bluesky != nil && !s.isEditing && s.startLookup(ready: true, online: true) == nil)
        #expect(Self.you(.absent).isEditing && Self.you(.absent).lookupFailure(online: true) == nil)
    }

    @Test func theThreeWays() {
        var s = Self.you(Self.found)
        #expect(s.youTitle == "How friends see you" && s.start == .sync && s.blueskyName == "Alex on Bluesky" && s.profileWrite == nil)
        s.choose(.import)
        #expect(s.isEditing && s.profile == ProfileWords(displayName: "Alex on Bluesky", description: "Runs on Sundays") && s.namePlaceholder == "")
        #expect(s.profileWrite?.start == .import && s.profileWrite?.words == s.profile)
        s.setPicture(true)
        s.choose(.fresh)
        #expect(s.profile == ProfileWords() && s.namePlaceholder == "Alex on Bluesky" && !s.hasPicture)
        s.type(bio: "Mostly tomatoes")
        #expect(s.profileWrite?.start == .fresh && s.profileWrite?.words == ProfileWords(description: "Mostly tomatoes"))
        s.choose(.sync)
        #expect(!s.isEditing && s.profileWrite == nil)
        // A nameless Bluesky profile goes by the session's.
        s = Self.you(.found([:]))
        #expect(s.blueskyName == "Alex Rivera")
        s.choose(.import)
        #expect(s.profile.displayName == "Alex Rivera")
        #expect(Self.you(.found([:]), Reading(sessionHandle: "alex.bsky.social")).blueskyName == "alex.bsky.social")
    }

    @Test("With no Bluesky profile, only what was typed is written")
    func startsFresh() {
        var s = Self.you(.absent)
        #expect(s.profile.displayName == "Alex Rivera")
        #expect(s.profileWrite?.words == ProfileWords(), "the name filled in is the session's")
        s.update(Reading(sessionName: "Alex"))
        #expect(s.profile.displayName == "Alex")
        s.type(name: "Lex")
        s.update(Reading(sessionName: "Alex R"))
        #expect(s.profile.displayName == "Lex" && s.profileWrite?.words == ProfileWords(displayName: "Lex"))
        s.update(Reading(hasProfile: true))
        #expect(s.profileWrite == nil)
    }

    @Test func whoSeesTheProfile() {
        let s = Self.begin()
        #expect(s.youPrivacy(invite: false) == "Your profile is public, like a Bluesky profile.")
        #expect(s.youPrivacy(invite: true)
            == "Your profile is public, like a Bluesky profile, and a yes to the invite is a public record that names who invited you.")
    }

    // MARK: When, and who can see it

    @Test func theTimes() {
        var s = Self.begin(picks: "running", "water", "mood", "reading")
        #expect(s.times.evening == .init(on: true, time: "20:30") && s.times.morning.time == "07:00")
        s.setTime(.morning, .init(on: false, time: "07:00"))
        #expect(s.joinSentence == "All four join the evening check-in. You can move any of them later." && s.counts == [.evening: 4])
        s.pick(Self.idea("sleep"), true)
        s.pick(Self.idea("weight"), true)
        s.setTime(.morning, .init(on: true, time: "06:45"))
        #expect(s.joinSentence == "Sleep and Weight join the morning check-in. The other four join the evening one. You can move any of them later.")
        #expect(s.plan.checkins.map(\.time) == ["20:30", "06:45"] && s.counts == [.evening: 4, .morning: 2])
        s.setTime(.morning, .init(on: false, time: "06:45"))
        s.setTime(.evening, .init(on: false, time: "20:30"))
        #expect(s.joinSentence == "No check-in for now. Each one logs in one tap from Trackers." && s.plan.checkins.isEmpty && s.counts.isEmpty)
    }

    @Test("A replay starts from the account's own check-ins, until one is touched")
    func aReplaysTimes() {
        func checkins(_ trackers: [JSONValue]) -> CheckinsValue {
            CheckinsValue(raw: ["checkins": [["id": "evening", "name": "Evening", "trackers": .array(trackers), "schedule": ["kind": "times", "count": 1]]]])
        }
        let water = Self.tracker("Water", "w")
        var r = Reading(trackers: [water], checkins: checkins([.string(water.uri), "at://x/y/z"]), devices: .map(["evening": CheckinDevice(times: ["21:15"])]))
        var s = Self.begin(r, Self.replay, picks: "mood")
        #expect(s.times.evening == .init(on: true, time: "21:15") && !s.times.morning.on)
        #expect(s.counts == [.evening: 3], "it asks what it did already too")
        r.devices = .map(["evening": CheckinDevice(times: ["22:00"])])
        s.update(r)
        #expect(s.times.evening.time == "22:00")
        s.setTime(.morning, .init(on: true, time: "07:00"))
        r.devices = .map([:])
        s.update(r)
        #expect(s.times.evening.time == "22:00")
    }

    @Test func whoCanSeeEach() {
        var s = Self.begin(Reading(defaultVisibility: .public), picks: "running", "mood", "weight")
        #expect(s.ideas.map(s.visibility(of:)) == [.public, nil, nil])
        s.setVisibility(Self.idea("mood"), .public)
        #expect(s.visibility(of: Self.idea("mood")) == .public && s.stillToPick.map(\.label) == ["Weight"])
        #expect(Self.begin(Reading(defaultVisibility: .unlisted)).visibility(of: Self.idea("running")) == .unlisted)
        #expect(Self.begin().visibility(of: Self.idea("running")) == .public, "no default is Public")
    }

    /// Finishing waits for the health ones nobody has answered (D-35).
    @Test func stillToPick() {
        var s = Self.begin(picks: "sleep", "running", "mood")
        #expect(s.whoNote.isEmpty && s.stops == 0)
        #expect(!s.begin(.home) && s.busy == nil && s.stops == 1 && s.whoNote == "Pick who can see Sleep and Mood to go on.")
        s.setVisibility(Self.idea("mood"), .unlisted)
        #expect(!s.begin(.checkin) && s.stops == 2 && s.whoNote == "Pick who can see Sleep to go on.")
        // Skipping makes nothing, so it asks nothing.
        var skipped = s
        #expect(skipped.begin(.skip) && skipped.busy == .skip)
        s.setVisibility(Self.idea("sleep"), .public)
        #expect(s.whoNote.isEmpty && s.begin(.home) && s.busy == .home)
        // Never for one a replay already tracks.
        var again = Self.begin(Reading(trackers: [Self.tracker("Sleep", "s")]), Self.replay, picks: "sleep", "running")
        #expect(again.stillToPick.isEmpty && again.begin(.home))
    }

    // MARK: Ending it

    @Test func skipping() {
        var s = Self.begin()
        #expect(s.skip() && !s.asksToSkip)
        s.type("knit")
        #expect(!s.skip() && s.asksToSkip)
        s.answerSkip()
        s.type("")
        #expect(!s.asksToSkip && s.skip())
        s.pick(Self.idea("water"), true)
        #expect(!s.skip() && s.asksToSkip)
        var typed = Self.you(.absent)
        typed.pick(Self.idea("water"), false)
        #expect(typed.skip() && !typed.asksToSkip)
        typed.type(bio: "Hi")
        #expect(!typed.skip() && typed.asksToSkip)
        typed = Self.begin()
        typed.setPicture(true)
        #expect(!typed.skip() && typed.asksToSkip)
        // Not while another button is at it.
        s = Self.begin()
        #expect(s.begin(.home) && !s.skip() && !s.begin(.skip) && s.busy == .home)
    }

    @Test("What a Finish made, a retry never makes again")
    func finishing() {
        let water = Self.tracker("Water", "w")
        var s = Self.begin(Reading(trackers: [water]), Self.replay, picks: "water", "mood", "running")
        #expect(s.toMake.map(\.label) == ["Mood", "Running"] && s.uris == ["idea:water": water.uri])
        s.setVisibility(Self.idea("mood"), .unlisted)
        #expect(s.begin(.checkin) && !s.begin(.checkin))
        s.made(Self.idea("mood"), uri: "at://m")
        s.madeArea("body", uri: "at://a")
        s.failed()
        #expect(s.busy == nil && s.toMake.map(\.label) == ["Running"] && s.madeAreas == ["body": "at://a"])
        #expect(s.uris == ["idea:water": water.uri, "idea:mood": "at://m"])
        #expect(FirstRunState.failedWords == "Couldn’t finish setting up. Your picks are still here, so try again.")
        #expect(FirstRunState.skipTitle == "Skip setting up?" && FirstRunState.skipDetail == "Your picks won’t be saved. You can set up later from Settings.")
        // The steps hold still while it writes.
        #expect(s.next() && s.begin(.home))
        let at = s.step
        s.back()
        #expect(s.step == at)
    }
}
