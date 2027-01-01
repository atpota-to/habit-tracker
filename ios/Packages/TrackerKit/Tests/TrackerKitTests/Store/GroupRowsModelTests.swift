// 13-screens-social-you.md §2.4, §6.2, §6.8, §16.2: your private groups and
// what each is doing together, one group's page, the strip in Friends, and
// Settings' Private spaces.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let crew = StoreVectors.group
private let theirs = "at:space/did:plc:mira/app.ethogram.group/3kswim"
private let listMembers = "com.atproto.memberspace.listMembers", listSpaces = "com.atproto.space.listSpaces:\(SpaceType.group.nsid)"

private func value(_ name: String, _ start: String = "2026-10-01", _ end: String? = "2026-10-31") -> JSONObject {
    var value: JSONObject = ["name": .string(name), "substrate": "number", "startDate": .string("\(start)T12:00:00.000Z"),
                             "goal": ["type": "reach", "aggregation": "sum", "targetValue": 100], "template": ["inputMethod": "value"]]
    if let end { value["endDate"] = .string("\(end)T12:00:00.000Z") }
    return value
}

private func row(_ space: String, _ did: String, _ rkey: String, _ value: JSONObject) -> JSONValue {
    SocialWorld.Net.row(space, did, .challenge, rkey, value)
}

private func named(_ space: String, _ did: String, _ name: String) -> JSONValue {
    SocialWorld.Net.row(space, did, .folder, "self", ["name": .string(name), "members": []])
}

extension SocialWorld {
    /// Two groups: yours with Mira in it, and one of Mira's, which publishes
    /// no list of who is in it unless `rows` has one.
    static func inGroups(_ rows: [JSONValue]) async throws -> SocialWorld {
        let social = try await SocialWorld()
        social.repo.has(space: crew, members: [StoreVectors.me, mira])
        social.repo.has(space: theirs)
        social.net.spaces(rows)
        await social.world.signIn()
        await social.startSpaces()
        return social
    }
}

@MainActor struct GroupRowsModelTests {
    private func names(_ rows: [RepoRecord]) -> [String] { rows.map { $0.value["name"]?.stringValue ?? "" } }

    // MARK: The order

    /// `sortGroupChallenges`. No end is no day, which sorts before any.
    @Test func theOrder() throws {
        let rows = [("over", "2026-08-01", "2026-08-31"), ("soon", "2026-10-25", "2026-11-01"), ("open", "2026-10-01", nil), ("recent", "2026-09-01", "2026-09-30"),
                    ("later", "2026-11-01", "2026-11-02"), ("ending", "2026-10-01", "2026-10-20"), ("month", "2026-10-01", "2026-10-31")]
            .map { RepoRecord(uri: "at://\($0.0)", rkey: $0.0, collection: TrackerCollection.challenge.nsid, value: value($0.0, $0.1, $0.2)) }
        let now = try #require(JSDate.parse("2026-10-18T19:20:00.000Z", cal: StoreVectors.london))
        #expect(names(GroupRowsModel.sorted(rows, now: now, cal: StoreVectors.london)) == ["open", "ending", "month", "soon", "later", "recent", "over"])
    }

    // MARK: The rows

    /// What someone else keeps in the group shows without being yours, and
    /// the row names the one you are in.
    @Test func eachGroupAndWhatItDoes() async throws {
        let social = try await SocialWorld.inGroups([
            named(crew, me, "Crew"), row(crew, mira, "km", value("October km", "2026-10-01", "2026-10-31")),
            row(crew, mira, "early", value("Early swims", "2026-10-01", "2026-10-20")),
            row(theirs, mira, "swim", value("Winter swims", "2026-11-01", "2026-12-01")),
        ])
        let gate = social.net.hold("read")
        let model = GroupRowsModel(social.cx)
        model.start()
        await social.until { social.net.asked("read").count >= 4 }
        #expect(model.isSupported && model.status == .ready && !model.isBusy)
        #expect(model.groups.map(\.challengesState) == [.loading, .loading] && model.groups.allSatisfy { $0.challenge == nil && $0.name.isEmpty })
        gate.open()
        await social.until { model.groups.allSatisfy { $0.challengesState == .ready && !$0.name.isEmpty } }
        await social.settle()
        let mine = try #require(model.groups.first { $0.uri == crew }), hers = try #require(model.groups.first { $0.uri == theirs })
        #expect(mine.mine && mine.name == "Crew" && mine.members == 2 && Set(mine.memberList?.map(\.did) ?? []) == [me, mira])
        #expect(names(mine.challenges) == ["Early swims", "October km"] && mine.challenge?.rkey == "early")
        // Its host won't say who is in it: that is no count, not none. With no
        // name written, its challenge's stands in.
        #expect(!hers.mine && hers.members == nil && hers.memberList == nil && hers.name == "Winter swims" && hers.challenge?.rkey == "swim")

        // Joined, so named; and one just made shows before any read.
        social.store.participations = [StoreVectors.row("challengeParticipant", "p", space: crew, ["challenge": .string("\(crew)/\(mira)/\(TrackerCollection.challenge.nsid)/km")])]
        social.store.challenges = [StoreVectors.row("challenge", "new", space: crew, value("New", "2026-10-10", "2026-10-25"))]
        let now = try #require(model.groups.first { $0.uri == crew })
        #expect(now.challenge?.rkey == "km" && names(now.challenges) == ["Early swims", "New", "October km"])
        // One you joined that is over isn't what the group is doing.
        social.store.participations = [StoreVectors.row("challengeParticipant", "p", space: theirs, ["challenge": .string(hers.challenge!.uri)])]
        #expect(model.groups.first { $0.uri == crew }?.challenge?.rkey == "early")
        model.stop()
    }

    @Test func aNameAndItsMembersAreAskedForOnceASession() async throws {
        let social = try await SocialWorld.inGroups([named(crew, me, "Crew")])
        let (one, two) = (GroupRowsModel(social.cx), GroupRowsModel(social.cx))
        one.start()
        two.start()
        await social.until { one.groups.contains { $0.name == "Crew" } && one.groups.allSatisfy { $0.challengesState == .ready } }
        await social.settle()
        one.stop()
        one.start()
        await social.settle()
        // Its own group's members, of the host.
        #expect(social.repo.calls.filter { $0.nsid == listMembers }.map { $0.input["space"] } == [.string(crew)])
        // Each group's name and its challenges, and who the other one says is in it.
        #expect(social.net.asked("read").count == 5)
        one.stop()
        two.stop()
    }

    @Test func aReadThatFailedIsAskedAgain() async throws {
        let social = try await SocialWorld.inGroups([row(crew, mira, "km", value("October km"))])
        social.store.challenges = [StoreVectors.row("challenge", "own", space: crew, value("Yours", "2026-10-01", "2026-10-20"))]
        social.net.fail("read")
        let model = GroupRowsModel(social.cx)
        model.start()
        await social.until { model.groups.allSatisfy { $0.challengesState == .error } }
        // Yours still shows.
        #expect(names(model.groups.first { $0.uri == crew }?.challenges ?? []) == ["Yours"])
        await social.set(online: false)
        social.net.mend("read")
        await social.set(online: true)
        await social.until { model.groups.allSatisfy { $0.challengesState == .ready } }
        #expect(names(model.groups.first { $0.uri == crew }?.challenges ?? []) == ["Yours", "October km"])
        model.stop()
    }

    @Test func whereSpacesDontWork() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let model = GroupRowsModel(social.cx)
        model.start()
        await social.settle()
        #expect(!model.isSupported && model.groups.isEmpty && social.net.asked("read").isEmpty)
        model.stop()
    }

    /// Another account may not be in any of them: nothing read as you is said
    /// to it, a read still out for you included.
    @Test func anotherAccountHasItsOwn() async throws {
        let social = try await SocialWorld.inGroups([named(crew, me, "Crew"), row(crew, mira, "km", value("October km"))])
        let rows = GroupRowsModel(social.cx), page = GroupModel(social.cx, uri: crew)
        rows.start()
        page.start()
        await social.until { page.group?.name == "Crew" && page.hasReadMembers && page.group?.challengesState == .ready }
        let gate = social.net.hold("read")
        page.retry()
        await social.until { social.net.asked("read").count > 4 }
        social.world.spaces.reset(forgetCache: true)
        await social.change(to: "did:plc:two")
        #expect(rows.groups.isEmpty && page.group == nil && !page.hasReadMembers)
        gate.open()
        await social.settle()
        #expect(social.cx.caches.groupChallenges.of(crew, did: "did:plc:two") == nil)
        // The next account is in the same group: its rows start from nothing.
        social.world.openSpaces()
        await social.settle()
        #expect(rows.groups.map(\.uri) == [crew] && rows.groups[0].name.isEmpty)
        rows.stop()
        page.stop()
    }

    // MARK: One group's page

    @Test func theGroupsPageReadsAgain() async throws {
        let social = try await SocialWorld.inGroups([named(crew, me, "Crew"), row(crew, mira, "km", value("October km"))])
        let rows = GroupRowsModel(social.cx)
        rows.start()
        await social.until { rows.groups.allSatisfy { $0.challengesState == .ready } }
        await social.settle()
        // Someone was let in, and something new started, elsewhere.
        social.repo.has(space: crew, members: [me, mira, jonas])
        social.net.spaces([named(crew, me, "Crew"), row(crew, mira, "km", value("October km")), row(crew, jonas, "row", value("Rowing", "2026-10-01", "2026-10-19"))])
        let page = GroupModel(social.cx, uri: crew)
        #expect(page.group?.members == 2 && !page.hasReadMembers)
        page.start()
        await social.until { page.hasReadMembers && page.group?.challenges.count == 2 }
        #expect(page.group?.members == 3 && names(page.group?.challenges ?? []) == ["Rowing", "October km"] && page.isSupported && page.status == .ready)

        social.net.fail("read")
        page.retry()
        await social.until { page.group?.challengesState == .error }
        // What it showed stays.
        #expect(page.group?.challenges.count == 2)
        social.net.mend("read")
        page.retry()
        await social.until { page.group?.challengesState == .ready }
        #expect(page.group?.challenges.count == 2)
        page.stop()
        rows.stop()

        let gone = GroupModel(social.cx, uri: "\(crew)x")
        gone.start()
        await social.until { gone.hasReadMembers }
        #expect(gone.group == nil)
        gone.stop()
    }

    // MARK: Friends' strip

    @Test func theStripInFriends() async throws {
        let social = try await SocialWorld.inGroups([])
        let hers = "at://\(mira)/\(TrackerCollection.challenge.nsid)/km"
        social.net.put(mira, .challenge, "km", value("October km", "2026-10-01", "2026-10-31"))
        let inside = "\(theirs)/\(mira)/\(TrackerCollection.challenge.nsid)/swim"
        social.store.participations = [hers, inside].enumerated().map { StoreVectors.row("challengeParticipant", "p\($0.offset)", ["challenge": .string($0.element)]) }
        social.store.challenges = [StoreVectors.row("challenge", "own", value("Yours", "2026-10-01", "2026-10-20")),
                                   StoreVectors.row("challenge", "next", value("Next", "2026-10-25", "2026-11-20")),
                                   StoreVectors.row("challenge", "over", value("Over", "2026-08-01", "2026-08-20"))]
        let strip = FriendsGroupsModel(social.cx)
        #expect(strip.own == .known && strip.entries.map(\.name) == ["Yours", "Next"])
        strip.start()
        await social.until { strip.entries.count == 3 && strip.groups.contains { $0.members == 2 } }
        #expect(strip.entries.map(\.name) == ["Yours", "October km", "Next"] && strip.entries.map(\.joined) == [false, true, false])
        // Nobody named them yet; only a group you own is asked who is in it.
        #expect(Set(strip.groups) == [FriendsGroup(uri: crew, mine: true, name: "A private group", members: 2),
                                      FriendsGroup(uri: theirs, mine: false, name: "A private group", members: nil)])
        await social.settle()
        #expect(social.repo.calls.filter { $0.nsid == listMembers }.map { $0.input["space"] } == [.string(crew)])
        #expect(social.net.asked("com.atproto.repo.getRecord").count == 1)
        // Yours to come, which you haven't joined.
        await social.until { strip.featured != nil }
        #expect(strip.featured?.name == "Next")
        strip.stop()
    }

    /// A challenge you joined that a moderator took down isn't in the strip
    /// (web D-61, `useFriendsGroups`).
    @Test func theStripLeavesOutOneAModeratorTookDown() async throws {
        let social = try await SocialWorld()
        let hers = "at://\(mira)/\(TrackerCollection.challenge.nsid)/km", hidden = "at://\(mira)/\(TrackerCollection.challenge.nsid)/hid"
        social.net.put(mira, .challenge, "km", value("October km", "2026-10-01", "2026-10-31"))
        social.net.put(mira, .challenge, "hid", value("Hidden", "2026-10-01", "2026-10-30"))
        social.net.answer(ModerationService.probe) { _ in ["dids": [], "uris": [.string(hidden)]] }
        await social.world.signIn()
        social.store.participations = [hers, hidden].enumerated().map { StoreVectors.row("challengeParticipant", "p\($0.offset)", ["challenge": .string($0.element)]) }
        let strip = FriendsGroupsModel(social.cx)
        strip.start()
        await social.until { strip.entries.map(\.name) == ["October km"] }
        await social.settle()
        #expect(strip.entries.map(\.name) == ["October km"])
        strip.stop()
    }

    /// Before your own list is known nothing is offered, and none isn't none.
    @Test func theStripWaitsForYourList() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        social.store.challenges = [StoreVectors.row("challenge", "next", value("Next", "2026-10-25", "2026-11-20"))]
        social.store.loadedAt = nil
        let strip = FriendsGroupsModel(social.cx)
        strip.start()
        await social.settle()
        #expect(strip.own == .failed && strip.featured == nil && strip.groups.isEmpty)
        strip.stop()
    }

    // MARK: Settings, Private spaces

    private func form(_ rkey: String, _ name: String, _ more: JSONObject) -> RepoRecord {
        StoreVectors.row("dataset", rkey, (["name": .string(name), "inputMethod": "form"] as JSONObject).merging(more) { $1 })
    }

    @Test func yourOwnSpaceAndYourGroups() async throws {
        let social = try await SocialWorld()
        social.repo.has(space: theirs)
        social.repo.has(space: crew, members: [me])
        social.net.spaces([named(crew, me, "Crew"), named(theirs, mira, "Swims")])
        await social.world.signIn()
        let model = SpaceSettingsModel(social.cx)
        model.start()
        // The app starts the spaces with the account; the gate says so meanwhile.
        #expect(model.gate.state == .off)
        await social.startSpaces()
        #expect(model.gate.state == .ready && model.isOnline)
        await social.until { model.groups.map(\.name) == ["Crew", "Swims"] }
        #expect(model.groups.map(\.mine) == [true, false])

        #expect(!model.personal.exists && model.personal.words == "Not made yet" && model.personal.trackers.isEmpty)
        let gate = Task { await model.makePersonal() }
        let made = await gate.value
        #expect(made == StoreVectors.personal && !model.isMaking && model.personal.uri == made && model.personal.words == "Nothing in it yet")
        let inside = StoreVectors.personal
        social.store.trackers = [StoreVectors.row("number", "b", space: inside, ["name": "Weight"]), StoreVectors.row("number", "a", space: inside, ["name": "pulse"]),
                                 StoreVectors.row("number", "c", ["name": "Run"]),
                                 form("d", "Sleep", ["fields": [["key": "hrv", "label": "HRV", "type": "number", "visibility": "private"],
                                                               ["key": "hours", "label": "Hours", "type": "number"]]]),
                                 form("e", "Rides", ["entryMode": "workout", "sport": "ride", "routes": ["visibility": "private"]])]
        #expect(model.personal.trackers.map(\.rkey) == ["a", "b"])
        #expect(model.personal.forms.map(\.name) == ["Rides", "Sleep"] && model.personal.forms.map(\.columns) == [[], ["HRV"]])
        #expect(model.personal.words == "2 trackers, 1 column and routes of 1 workout")
        model.stop()
    }

    @Test func checkingAgainSaysWhatChanged() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        social.repo.fail(listSpaces, with: StoreWorld.error(502, "Bad gateway"))
        await social.startSpaces()
        let model = SpaceSettingsModel(social.cx)
        model.start()
        #expect(model.gate.title == "Couldn’t check just now" && model.said.text.isEmpty)
        social.repo.fail(listSpaces, with: StoreWorld.error(502, "Bad gateway"))
        await model.recheck()
        #expect(model.said == RecheckWords(text: "Still no answer. Try again in a moment.") && !model.isChecking)
        await model.recheck()
        #expect(model.said == RecheckWords(text: "Checked. Private spaces work here now.", quiet: true) && model.gate.state == .ready)
        await model.recheck()
        #expect(model.said == RecheckWords(text: "Checked. Nothing has changed."))
        // The answer is out while the account leaves: the next isn't told.
        let check = Task { await model.recheck() }
        while !model.isChecking { await Task.yield() }
        #expect(model.said.text.isEmpty)
        social.world.spaces.reset(forgetCache: true)
        await social.change(to: "did:plc:two")
        await check.value
        #expect(model.said.text.isEmpty && !model.isChecking)
        model.stop()
    }
}
