// SignInFlow, CreateAccountFlow and HandleSuggestions
// (docs/ios/port/11-screens-home-checkin.md §11.1, §11.2; `SignIn.jsx`,
// `CreateAccount.jsx`, `HandleField.jsx`): the steps, what each press leads
// to, and every sentence.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SignInFlowTests {
    private static let mira = SignInIdentity(did: "did:plc:mira", handle: "mira.test", displayName: "Mira", host: "bsky.social")
    private static let pressed = ContinuousClock.now

    private func typed(_ handle: String, hasAccounts: Bool = false) -> SignInFlow {
        var flow = SignInFlow(hasAccounts: hasAccounts)
        flow.go(.handle)
        flow.type(handle)
        return flow
    }

    // MARK: Steps

    @Test func whereItOpens() {
        let new = SignInFlow(hasAccounts: false), again = SignInFlow(hasAccounts: true)
        #expect(new.step == .handle && new.title == "Sign in")
        #expect(new.lede == "Use your Bluesky account, or any Atmosphere account.")
        #expect(new.previous(hasAccounts: false) == nil && new.error == nil)
        #expect(again.step == .accounts && again.title == "Welcome back" && again.lede == nil)
        #expect(again.previous(hasAccounts: true) == nil)
        // The trip that led here came back with an error.
        #expect(SignInFlow(hasAccounts: false, error: AuthWords.cancelled).error == AuthWords.cancelled)
    }

    @Test func theStepBefore() {
        var flow = SignInFlow(hasAccounts: true, error: AuthWords.generic)
        flow.go(.handle)
        #expect(flow.previous(hasAccounts: true) == .accounts && !flow.wentBack)
        #expect(flow.error == nil)
        flow.type("mira.test")
        #expect(flow.submit(online: true) == .lookUp("mira.test"))
        #expect(flow.looked(up: "mira.test", .identity(Self.mira)) == false)
        #expect(flow.step == .found && flow.title == "Is this you?" && flow.lede == nil)
        #expect(flow.previous(hasAccounts: true) == .handle)
        // Not you? keeps what was typed, and the face while the step slides away.
        flow.go(.handle, back: true)
        #expect(flow.wentBack && flow.handle == "mira.test" && flow.identity == Self.mira)
    }

    // MARK: Continue

    @Test func whatCantBeAHandle() {
        let rows = [
            ("", "Type your handle, like alex.bsky.social."), ("  ", "Type your handle, like alex.bsky.social."),
            ("alex bsky", "A handle has no spaces. It looks like alex.bsky.social."),
            ("al_ex.bsky", "A handle is letters, numbers, dots and dashes, like alex.bsky.social."),
            ("alex", "Use your full handle, like alex.bsky.social."),
        ]
        for (handle, words) in rows {
            var flow = typed(handle)
            // Before anything is asked, the connection too.
            #expect(flow.submit(online: false) == .problem)
            #expect(flow.problem == words && flow.offlineTries == 0 && !flow.isFinding && flow.problemRepeats == 0)
            // Pressed again, it is said again.
            #expect(flow.submit(online: true) == .problem)
            #expect(flow.problem == words && flow.problemRepeats == 1)
            flow.type(handle + "x")
            #expect(flow.problem.isEmpty)
        }
    }

    @Test func aHandleIsLookedUp() {
        var flow = typed(" @Mira.Test ")
        #expect(flow.continueBusyWords == "Taking you to your account")
        #expect(flow.submit(online: true) == .lookUp("mira.test"))
        #expect(flow.isFinding && flow.continueBusyWords == "Looking up your account")
        // Busy, a second press does nothing.
        #expect(flow.submit(online: true) == .stay)
        #expect(typedAndSent("did:plc:x") == .lookUp("did:plc:x"))
        #expect(typedAndSent("https://bsky.app/profile/Mira.test") == .lookUp("mira.test"))
        // A host's address has nothing to look up.
        #expect(typedAndSent("https://pds.example.com") == .leave("https://pds.example.com"))
    }

    private func typedAndSent(_ handle: String) -> SignInFlow.Submission {
        var flow = typed(handle)
        return flow.submit(online: true)
    }

    @Test func whatALookupComesTo() {
        var nobody = typed("nope.test")
        _ = nobody.submit(online: true)
        let toField = nobody.looked(up: "nope.test", .notFound)
        #expect(toField && !nobody.isFinding && nobody.step == .handle)
        #expect(nobody.problem == "No account has the handle @nope.test. Check the spelling, or use your full handle, like alex.bsky.social.")

        var silent = typed("a.test")
        _ = silent.submit(online: true)
        let stays = !silent.looked(up: "a.test", .failed)
        #expect(stays && silent.problem.isEmpty)
        #expect(silent.notice == SignInFlow.Notice(text: "Couldn’t look up @a.test just now.", anyway: "a.test"))
        // Typing clears it, and so does the next press.
        silent.type("b.test")
        #expect(silent.notice == nil)

        var dropped = typed("a.test")
        _ = dropped.submit(online: true)
        let went = dropped.looked(up: "a.test", .aborted)
        #expect(!went && !dropped.isFinding && dropped.step == .handle && dropped.notice == nil && dropped.problem.isEmpty)
    }

    /// Offline nothing leaves, and each press says so again.
    @Test func offline() {
        #expect(SignInFlow.offlineWords == "You’re offline. Signing in needs a connection.")
        var flow = typed("mira.test")
        #expect(flow.submit(online: false) == .stay)
        #expect(flow.submit(online: false) == .stay)
        #expect(flow.offlineTries == 2 && !flow.isFinding && flow.problem.isEmpty)
        #expect(flow.leave(from: .typed, online: false) == false)
        #expect(flow.offlineTries == 3 && flow.leaving == nil)
        // A switch that was refused, and then the network went: the row unlocks.
        flow.switchAccount(from: .account(did: "did:plc:mira"))
        #expect(flow.leave(from: .account(did: "did:plc:mira"), online: false) == false)
        #expect(flow.leaving == nil && flow.offlineTries == 4)
    }

    // MARK: Trips

    @Test func aRowOnItsWay() {
        var flow = SignInFlow(hasAccounts: true, error: AuthWords.generic)
        let row = SignInFlow.Source.account(did: "did:plc:mira")
        flow.switchAccount(from: row)
        #expect(flow.busyWords(did: "did:plc:mira") == "Signing in")
        #expect(flow.busyWords(did: "did:plc:jonas") == nil)
        // Refused, it goes to its host, which is told while it waits.
        #expect(flow.leave(from: row, online: true) == true)
        #expect(flow.busyWords(did: "did:plc:mira") == "Opening your host" && flow.error == nil)
        flow.found(host: "elsewhere.test", for: .found)
        #expect(flow.busyWords(did: "did:plc:mira") == "Opening your host")
        flow.found(host: "bsky.social", for: row)
        #expect(flow.busyWords(did: "did:plc:mira") == "Opening bsky.social")
        #expect(flow.isLeaving(from: row) && !flow.isLeaving(from: .found))
        // Back with nobody signed in.
        flow.cameBack(from: flow.trip, error: AuthWords.cancelled)
        #expect(flow.leaving == nil && flow.error == AuthWords.cancelled)
        flow.found(host: "bsky.social", for: row)
        #expect(flow.leaving == nil)
        flow.cameBack(from: flow.trip, error: "")
        #expect(flow.error == nil)
    }

    /// A step left while its trip was still being got ready: the next step
    /// isn't held up by it, and says nothing of what it came to.
    @Test func aTripGivenUp() {
        var flow = typed("mira.test")
        _ = flow.submit(online: true)
        _ = flow.looked(up: "mira.test", .identity(SignInIdentity(did: "did:plc:mira", handle: "mira.test", host: "bsky.social")))
        let went = flow.leave(from: .found, host: "bsky.social", online: true)
        #expect(flow.step == .found && went)
        let left = flow.trip
        flow.go(.handle, back: true)
        #expect(flow.leaving == nil && flow.trip != left)
        flow.cameBack(from: left, error: AuthWords.unavailable)
        #expect(flow.error == nil)
        // Pressed again, that is another trip, which the first one's end doesn't end.
        #expect(flow.submit(online: true) == .lookUp("mira.test"))
        _ = flow.looked(up: "mira.test", .failed)
        #expect(flow.leave(from: .typed, online: true) == true)
        flow.cameBack(from: left, error: AuthWords.unavailable)
        #expect(flow.isLeaving(from: .typed) && flow.error == nil)
        flow.cameBack(from: flow.trip, error: AuthWords.unavailable)
        #expect(flow.leaving == nil && flow.error == AuthWords.unavailable)
        // With nothing on its way there is nothing to give up.
        let rests = flow
        flow.giveUp()
        #expect(flow == rests)
    }

    // MARK: Forget

    @Test func forgettingAnAccount() {
        var flow = SignInFlow(hasAccounts: true)
        flow.toggleEditing()
        #expect(flow.isEditing)
        let mira = AccountEntry(did: "did:plc:mira", handle: "mira.test")
        #expect(!flow.discardsClock(of: mira.did, at: Self.pressed))
        flow.refusedForClock(mira, at: Self.pressed)
        #expect(flow.notice?.text == "@mira.test has a clock running only on this device. Forget it again to discard the clock.")
        #expect(flow.notice?.anyway == nil)
        // The same account, within a minute, and once the words could be read.
        #expect(flow.discardsClock(of: mira.did, at: Self.pressed + .seconds(59.9)))
        #expect(!flow.discardsClock(of: mira.did, at: Self.pressed + .seconds(60)))
        #expect(!flow.discardsClock(of: "did:plc:jonas", at: Self.pressed + .seconds(1)))
        flow.forgot(hasAccounts: true)
        #expect(flow.isEditing && flow.step == .accounts && flow.notice == nil)
        #expect(!flow.discardsClock(of: mira.did, at: Self.pressed + .seconds(1)))
        // The last one.
        flow.forgot(hasAccounts: false)
        #expect(!flow.isEditing && flow.step == .handle && !flow.wentBack)
    }

    /// The same for what was never sent, and a deletion that isn't finished
    /// (docs/design/account-deletion.md §8).
    @Test func forgettingLosesTheRestOnTheSecondPress() {
        var flow = SignInFlow(hasAccounts: true)
        flow.toggleEditing()
        let mira = AccountEntry(did: "did:plc:mira", handle: "mira.test")
        #expect(!flow.losesRest(of: mira.did, at: Self.pressed))
        flow.refusedForLoss(mira, "said", at: Self.pressed)
        #expect(flow.notice?.text == "said" && flow.notice?.anyway == nil)
        #expect(flow.losesRest(of: mira.did, at: Self.pressed + .seconds(59.9)) && !flow.losesRest(of: mira.did, at: Self.pressed + .seconds(60)))
        #expect(!flow.losesRest(of: "did:plc:jonas", at: Self.pressed + .seconds(1)))
        flow.forgot(hasAccounts: true)
        #expect(!flow.losesRest(of: mira.did, at: Self.pressed + .seconds(1)))
    }

    // MARK: Create an account

    @Test func creatingAnAccount() throws {
        var flow = CreateAccountFlow()
        let bluesky = try #require(PDSHosts.all.first), blacksky = PDSHosts.all[1]
        #expect(CreateAccountFlow.offlineWords == "You’re offline. Making an account needs a connection.")
        #expect(flow.value(for: bluesky) == "Recommended" && flow.value(for: blacksky) == nil)
        #expect(flow.pick(blacksky, online: false) == false)
        #expect(flow.offlineTries == 1 && flow.leaving == nil)
        #expect(flow.pick(blacksky, online: true) == true)
        #expect(flow.value(for: blacksky) == "Redirecting" && flow.value(for: bluesky) == "Recommended")
        #expect(blacksky.label(value: flow.value(for: blacksky)) == "Create an account on Blacksky, United States, redirecting")
        #expect(flow.isLocked(bluesky) && !flow.isLocked(blacksky))
        // One at a time.
        #expect(flow.pick(bluesky, online: true) == false)
        #expect(flow.leaving == blacksky)
        flow.cameBack(from: flow.trip, "access_denied")
        #expect(flow.leaving == nil && flow.error == AuthWords.cancelled && !flow.isLocked(bluesky))
        #expect(flow.pick(bluesky, online: true) == true)
        #expect(flow.error == nil)
        flow.cameBack(from: flow.trip, nil)
        #expect(flow.error == "Couldn’t reach that host. Try again, or pick another.")
        // The page was left before the host's sheet was up.
        #expect(flow.pick(bluesky, online: true) == true)
        let left = flow.trip
        flow.giveUp()
        #expect(flow.leaving == nil && !flow.isLocked(blacksky))
        flow.cameBack(from: left, "network request failed")
        #expect(flow.error == nil)
    }
}

@Suite struct HandleSuggestionsTests {
    private static let people = ["mira.test", "miro.test", "mirth.test"].map { ActorSummary(did: "did:plc:\($0)", handle: $0) }

    private func search(_ text: String, in list: inout HandleSuggestions) throws -> ActorSearch.Search {
        let next = list.type(text)
        return try #require(next)
    }

    /// The list for `mir`, up.
    private func shown(_ people: [ActorSummary] = people) throws -> HandleSuggestions {
        var list = HandleSuggestions()
        list.focus(true)
        #expect(list.type("m") == nil, "from two characters")
        let search = try search("mir", in: &list)
        #expect(search.limit == 6 && search.query == "mir" && !list.isShown)
        list.answered(search, people)
        return list
    }

    @Test func whenItShows() throws {
        var list = try shown()
        #expect(list.isShown && list.active == nil)
        #expect(list.announcement == "3 suggestions. Use the arrow keys to pick one.")
        list.focus(false)
        #expect(!list.isShown && list.announcement == nil)
        list.focus(true)
        #expect(list.isShown)
        // The last answer stays while the next is on its way.
        let next = try search("mira", in: &list)
        #expect(list.isShown && list.announcement == nil)
        // One that is late never lands.
        let after = try search("mirt", in: &list)
        list.answered(next, [])
        #expect(list.results.count == 3)
        list.answered(after, [Self.people[2]])
        #expect(list.announcement == "1 suggestion. Use the arrow keys to pick one.")
        #expect(list.type("m") == nil && !list.isShown)
        let none = try shown([])
        #expect(!none.isShown && none.announcement == "")
    }

    @Test func theArrows() throws {
        var list = try shown()
        #expect(list.press(.enter) == .ignored, "with no row chosen, Return is the field's")
        for want in [0, 1, 2, 0] {
            #expect(list.press(.down) == .handled)
            #expect(list.active == want)
        }
        for want in [2, 1, 0, 2] {
            #expect(list.press(.up) == .handled)
            #expect(list.active == want)
        }
        #expect(list.press(.enter) == .pick(Self.people[2]))
        // Esc closes it, and the next is the field's own; an arrow opens it again.
        #expect(list.press(.escape) == .handled)
        #expect(!list.isShown && list.press(.escape) == .ignored && list.press(.enter) == .ignored)
        #expect(list.press(.up) == .handled && list.isShown && list.active == 2)
        #expect(list.press(.tab) == .ignored && !list.isShown)
        // A new answer lets go of the row.
        let search = try search("miro", in: &list)
        #expect(list.active == 2)
        list.answered(search, [Self.people[1]])
        #expect(list.active == nil)
        var empty = HandleSuggestions()
        #expect(empty.press(.down) == .ignored && empty.press(.up) == .ignored)
    }

    @Test func pickingOne() throws {
        var list = try shown()
        #expect(list.pick(Self.people[0]) == "mira.test")
        #expect(HandleSuggestions.pickedWords("mira.test") == "mira.test picked")
        #expect(!list.isShown)
        // The field takes the words, which search nothing, and neither does coming back to it.
        #expect(list.type("mira.test") == nil)
        list.focus(false)
        list.focus(true)
        #expect(!list.isShown && list.announcement == nil)
        // The next keystroke does.
        let search = try search("mira.tes", in: &list)
        list.answered(search, Self.people)
        #expect(list.isShown)
        #expect(list.pick(ActorSummary(did: "did:plc:x")) == nil && list.isShown)
    }
}
