// AccountsFlow (docs/ios/port/11-screens-home-checkin.md §11.3;
// `src/screens/accounts/AccountsSheet.jsx`): the steps, the ways out of the
// account you're in, the question before one, and every sentence.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AccountsFlowTests {
    private static let alex = AccountEntry(did: "did:plc:alex", handle: "alex.test", displayName: "Alex Rivera")
    private static let mira = AccountEntry(did: "did:plc:mira", handle: "mira.test", displayName: "Mira Okafor")
    private static let jonas = AccountEntry(did: "did:plc:jonas", handle: "jonas.test", signedOut: true)
    private static let sam = SignInIdentity(did: "did:plc:sam", handle: "sam.test", displayName: "Sam Lee", host: "bsky.social")
    private static let accounts = [
        DeviceAccount(entry: alex, signedIn: true, active: true), DeviceAccount(entry: mira, signedIn: true, active: false),
        DeviceAccount(entry: jonas, signedIn: false, active: false),
    ]
    private static let pressed = ContinuousClock.now
    private static let offline = "You’re offline. Signing in needs a connection."

    private func adding(_ handle: String) -> AccountsFlow {
        var flow = AccountsFlow(intent: .add)
        flow.type(handle)
        return flow
    }

    private func found(_ identity: SignInIdentity) -> AccountsFlow {
        var flow = adding(identity.handle ?? "x.test")
        _ = flow.submit(online: true)
        _ = flow.looked(up: identity.handle ?? "x.test", .identity(identity))
        return flow
    }

    // MARK: Steps

    @Test func whereItOpens() {
        #expect(AccountsFlow().step == .list && AccountsFlow(intent: .add).step == .add)
        var flow = AccountsFlow()
        #expect(flow.title == "Accounts")
        flow.go(.add)
        #expect(flow.title == "Add an account")
        flow.go(.found)
        #expect(flow.title == "Is this you?")
    }

    @Test func aStepClearsWhatWasSaid() {
        var flow = adding("alex")
        #expect(flow.submit(online: true) == .problem && !flow.problem.isEmpty)
        flow.go(.list)
        #expect(flow.problem.isEmpty && flow.handle == "alex")
        flow.toggleEditing()
        #expect(flow.leave(by: .back(Self.jonas), online: false) == false)
        #expect(flow.isEditing && flow.notice?.text == Self.offline)
        flow.go(.add)
        #expect(!flow.isEditing && flow.notice == nil)
    }

    @Test func theListsParts() {
        let listing = AccountsFlow.Listing(Self.accounts)
        #expect(listing.current == Self.alex && listing.others == [Self.mira] && listing.signedOut == [Self.jonas] && listing.canEdit)
        #expect(AccountsFlow.Listing(Array(Self.accounts.prefix(2))).canEdit)
        #expect(AccountsFlow.Listing([Self.accounts[0], Self.accounts[2]]).canEdit)
        #expect(!AccountsFlow.Listing([Self.accounts[0]]).canEdit)
        let none = AccountsFlow.Listing([])
        #expect(none.current == nil && none.others.isEmpty && none.signedOut.isEmpty && !none.canEdit)
    }

    // MARK: Add an account

    @Test func whatCantBeAHandle() {
        for (handle, words) in [
            ("", "Type your handle, like alex.bsky.social."), ("alex bsky", "A handle has no spaces. It looks like alex.bsky.social."),
            ("alex", "Use your full handle, like alex.bsky.social."),
        ] {
            var flow = adding(handle)
            // Before the connection is asked about.
            #expect(flow.submit(online: false) == .problem)
            #expect(flow.problem == words && flow.notice == nil && flow.problemRepeats == 0 && !flow.isContinuing)
            #expect(flow.submit(online: true) == .problem && flow.problemRepeats == 1)
            flow.type(handle + "x")
            #expect(flow.problem.isEmpty)
        }
    }

    @Test func aHandleIsLookedUp() {
        var flow = adding(" @Sam.Test ")
        #expect(flow.submit(online: true) == .lookUp("sam.test"))
        #expect(flow.isFinding && flow.isContinuing && flow.continueBusyWords == "Looking up the account")
        #expect(flow.submit(online: true) == .stay)
        #expect(flow.looked(up: "sam.test", .identity(Self.sam)) == false)
        #expect(flow.step == .found && flow.identity == Self.sam && !flow.isFinding && flow.handle == " @Sam.Test ")
        // Back drops the lookup, which then answers nothing.
        flow = adding("sam.test")
        _ = flow.submit(online: true)
        flow.go(.list)
        #expect(flow.looked(up: "sam.test", .aborted) == false && flow.step == .list && !flow.isFinding && flow.notice == nil)
    }

    @Test func aLookupThatFindsNobody() {
        var flow = adding("sam.test")
        _ = flow.submit(online: true)
        #expect(flow.looked(up: "sam.test", .notFound) == true)
        #expect(flow.step == .add && flow.problem == SignInIdentity.notFoundWords("sam.test") && flow.notice == nil)
        #expect(flow.submit(online: true) == .lookUp("sam.test") && flow.problem.isEmpty)
        #expect(flow.looked(up: "sam.test", .failed) == false)
        #expect(flow.notice == SignInFlow.Notice(text: SignInIdentity.lookupFailedWords("sam.test"), anyway: "sam.test"))
        // Continue anyway, with what was typed.
        #expect(flow.leave(by: .typed("sam.test"), online: true) == true)
        #expect(flow.isLeaving(from: .typed) && flow.isContinuing && flow.continueBusyWords == "Taking you to the account")
        #expect(flow.notice?.anyway == "sam.test")
        // Typing takes it away.
        flow.cameBack(error: "")
        flow.type("sam.tes")
        #expect(flow.notice == nil)
    }

    @Test func aHostsAddressHasNothingToLookUp() {
        var flow = adding("https://pds.example")
        #expect(flow.submit(online: true) == .leave("https://pds.example") && !flow.isFinding)
        flow = adding("https://pds.example")
        #expect(flow.submit(online: false) == .stay && flow.notice?.text == Self.offline && flow.noticeTurn == 1)
        #expect(flow.submit(online: false) == .stay && flow.noticeTurn == 2)
    }

    // MARK: Is this you?

    @Test func whatTheAccountFoundIsToThisDevice() {
        #expect(AccountsFlow().standing(in: Self.accounts) == nil && AccountsFlow().departure(in: Self.accounts) == nil)
        let me = found(SignInIdentity(did: Self.alex.did, handle: Self.alex.handle))
        #expect(me.standing(in: Self.accounts) == .current && me.departure(in: Self.accounts) == nil)
        var other = found(SignInIdentity(did: Self.mira.did, handle: Self.mira.handle, host: "bsky.social"))
        #expect(other.standing(in: Self.accounts) == .here(Self.mira))
        #expect(other.departure(in: Self.accounts) == .switching(Self.mira))
        // Its switch refused, its button keeps its words while the trip is on.
        #expect(other.leave(by: .switching(Self.mira), online: true) == true)
        let ended = [Self.accounts[0], DeviceAccount(entry: Self.mira, signedIn: false, active: false)]
        #expect(other.refused(online: true) && other.standing(in: ended) == .here(Self.mira))
        other.cameBack(error: "")
        #expect(other.standing(in: ended) == .elsewhere)
        let gone = found(SignInIdentity(did: Self.jonas.did, handle: Self.jonas.handle))
        #expect(gone.standing(in: Self.accounts) == .elsewhere)
        #expect(found(Self.sam).departure(in: Self.accounts) == .found(Self.sam))
    }

    // MARK: Leaving

    /// Node's answers. An account signs in by its DID, whatever its handle is now.
    @Test func theQuestionsWords() {
        let nameless = AccountEntry(did: "did:plc:x"), host = SignInIdentity(did: "did:plc:x", handle: nil, displayName: "Sam", host: nil)
        let rows: [(AccountsFlow.Departure, String, String, String)] = [
            (.switching(Self.mira), "Switch to @mira.test?", "Switch", "did:plc:mira"),
            (.back(Self.jonas), "Sign in as @jonas.test?", "Continue", "did:plc:jonas"),
            (.back(nameless), "Sign in as did:plc:x?", "Continue", "did:plc:x"),
            (.found(Self.sam), "Sign in as @sam.test?", "Continue at bsky.social", "did:plc:sam"),
            (.found(host), "Sign in as Sam?", SignInIdentity.continueWords(nil), "did:plc:x"),
            (.typed("https://pds.example"), "Add an account?", "Continue", "https://pds.example"),
        ]
        for (departure, title, confirm, id) in rows {
            #expect(departure.title == title && departure.confirm == confirm && departure.signInId == id)
        }
    }

    @Test func aSwitch() {
        var flow = AccountsFlow()
        #expect(flow.busyWords(did: Self.mira.did) == nil && !flow.isSwitching)
        // It can start offline: a session this device holds needs no answer.
        #expect(flow.leave(by: .switching(Self.mira), online: false) == true)
        #expect(flow.busyWords(did: Self.mira.did) == "Switching" && flow.busyWords(did: Self.jonas.did) == nil && flow.isSwitching)
        #expect(flow.leave(by: .back(Self.jonas), online: true) == false)
        #expect(flow.sent(leaving: ChangesLeft(), by: .switching(Self.mira)) && flow.isSwitching)
        // Refused, its host is next, whose address nothing looked up.
        #expect(flow.refused(online: true) && !flow.isSwitching && flow.busyWords(did: Self.mira.did) == "Opening your host")
        // Refused offline, it stops there.
        flow = AccountsFlow()
        _ = flow.leave(by: .switching(Self.mira), online: false)
        #expect(flow.refused(online: false) == false && flow.leaving == nil && flow.notice?.text == Self.offline)
    }

    @Test func signingBackIn() {
        var flow = AccountsFlow()
        #expect(flow.leave(by: .back(Self.jonas), online: false) == false && flow.leaving == nil && flow.notice?.text == Self.offline)
        #expect(flow.leave(by: .back(Self.jonas), online: true) == true)
        #expect(flow.busyWords(did: Self.jonas.did) == "Opening your host" && !flow.isSwitching)
        flow.found(host: "elsewhere.example", for: Self.mira.did)
        #expect(flow.busyWords(did: Self.jonas.did) == "Opening your host")
        flow.found(host: "bsky.social", for: Self.jonas.did)
        #expect(flow.busyWords(did: Self.jonas.did) == "Opening bsky.social")
        flow.cameBack(error: AuthWords.cancelled)
        #expect(flow.leaving == nil && flow.notice?.text == AuthWords.cancelled)
        // Too late to be told of.
        flow.found(host: "bsky.social", for: Self.jonas.did)
        #expect(flow.leaving == nil)
    }

    @Test func changesThatCouldntBeSentAskFirst() {
        var flow = AccountsFlow()
        #expect(flow.confirm() == nil)
        _ = flow.leave(by: .switching(Self.mira), online: true)
        #expect(flow.sent(leaving: ChangesLeft(pending: 3, unkept: 1), by: .switching(Self.mira)) == false)
        #expect(flow.asking == AccountsFlow.Question(pending: 3, unkept: 1, departure: .switching(Self.mira)) && flow.leaving == nil)
        #expect(flow.leave(by: .back(Self.jonas), online: true) == false)
        flow.stay()
        #expect(flow.asking == nil && flow.leaving == nil && flow.step == .list)
        _ = flow.leave(by: .switching(Self.mira), online: true)
        _ = flow.sent(leaving: ChangesLeft(pending: 1), by: .switching(Self.mira))
        #expect(flow.confirm() == .switching(Self.mira))
        #expect(flow.asking == nil && flow.isSwitching)
    }

    // MARK: Editing

    @Test func aClockIsDiscardedOnTheSecondPress() {
        var flow = AccountsFlow()
        flow.toggleEditing()
        #expect(!flow.discardsClock(of: Self.mira.did, at: Self.pressed))
        flow.refusedForClock(Self.mira, at: Self.pressed)
        #expect(flow.notice?.text == "@mira.test has a clock running only on this device. Sign out again to discard it.")
        #expect(flow.discardsClock(of: Self.mira.did, at: Self.pressed + .seconds(59)))
        #expect(!flow.discardsClock(of: Self.mira.did, at: Self.pressed + .seconds(60)))
        #expect(!flow.discardsClock(of: Self.jonas.did, at: Self.pressed + .seconds(1)))
        // Signed out of, it is a signed-out account to forget: editing goes on.
        flow.edited(AccountsFlow.Listing([Self.accounts[0], Self.accounts[2]]))
        #expect(flow.isEditing && flow.notice == nil && !flow.discardsClock(of: Self.mira.did, at: Self.pressed + .seconds(1)))
        flow.edited(AccountsFlow.Listing([Self.accounts[0]]))
        #expect(!flow.isEditing)
    }

    /// What was never sent, and a deletion that isn't finished, go with the
    /// account only on the second press (docs/design/account-deletion.md §8).
    @Test func theRestIsLostOnTheSecondPress() {
        var flow = AccountsFlow()
        flow.toggleEditing()
        #expect(!flow.losesRest(of: Self.mira.did, at: Self.pressed))
        // The clock's warning is another question.
        flow.refusedForClock(Self.mira, at: Self.pressed)
        #expect(!flow.losesRest(of: Self.mira.did, at: Self.pressed + .seconds(1)))
        flow.refusedForLoss(Self.mira, "said", at: Self.pressed)
        #expect(flow.notice?.text == "said")
        #expect(flow.losesRest(of: Self.mira.did, at: Self.pressed + .seconds(59)))
        #expect(!flow.losesRest(of: Self.mira.did, at: Self.pressed + .seconds(60)))
        #expect(!flow.losesRest(of: Self.jonas.did, at: Self.pressed + .seconds(1)))
        flow.edited(AccountsFlow.Listing([Self.accounts[0], Self.accounts[2]]))
        #expect(flow.isEditing && flow.notice == nil && !flow.losesRest(of: Self.mira.did, at: Self.pressed + .seconds(1)))
    }
}
