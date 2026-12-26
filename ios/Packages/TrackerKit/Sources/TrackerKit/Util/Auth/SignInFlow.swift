// The two sign-in pages between presses (docs/ios/port/
// 11-screens-home-checkin.md §11.1, §11.2; `src/screens/auth/SignIn.jsx`,
// `CreateAccount.jsx`): which step is on show, what is on its way, and what
// the page says. Neither asks the network or the session anything: a press
// answers with what to do next, and what came of it is handed back.

import Foundation

/// What a lookup of a typed handle came to (`useIdentityLookup`).
public enum IdentityLookupResult: Sendable, Hashable {
    /// The account, with the host it signs in at when that could be told.
    case identity(SignInIdentity)
    /// Nobody has that handle.
    case notFound
    /// It couldn't be asked.
    case failed
    /// Dropped for another lookup, or for leaving the step.
    case aborted
}

/// Sign in's three steps.
public struct SignInFlow: Sendable, Equatable {
    public enum Step: Sendable, Hashable, CaseIterable {
        /// The accounts this device has signed in with.
        case accounts
        /// The handle to sign in with.
        case handle
        /// The account a handle named, before the trip to its host.
        case found
    }

    /// What a trip was started from, which waits for it.
    public enum Source: Sendable, Hashable {
        /// A saved account's row.
        case account(did: String)
        /// The button under the account found.
        case found
        /// What was typed: a host's address, or a handle nothing could look up.
        case typed
    }

    /// The trip on its way to a host, or a switch to an account still signed in here.
    public struct Leaving: Sendable, Hashable {
        public var source: Source
        public var host: String?
        public var isSwitching: Bool
    }

    /// Something to know that isn't the handle's own problem.
    public struct Notice: Sendable, Hashable {
        public var text: String
        /// What Continue anyway signs in with.
        public var anyway: String?
    }

    /// What a press of Continue leads to.
    public enum Submission: Sendable, Hashable {
        /// Nothing: it is busy, or offline, which the page says.
        case stay
        /// The handle can't be one. The words are under the field, where focus goes.
        case problem
        /// A host's address: straight there.
        case leave(String)
        /// A handle or a DID: look the account up.
        case lookUp(String)
    }

    /// How soon a second Forget discards the clock the first was refused for.
    public static let clockWindow: TimeInterval = 60
    /// The least a lookup takes, so that a fast answer doesn't flash the spinner.
    public static let findingLeast: Duration = .milliseconds(450)

    public private(set) var step: Step
    /// Whether the last change of step went back.
    public private(set) var wentBack = false
    /// What is typed in the field.
    public private(set) var handle = ""
    /// The account the last lookup found. It stays until the next, so the step
    /// that is sliding away still shows it.
    public private(set) var identity: SignInIdentity?
    public private(set) var isFinding = false
    public private(set) var leaving: Leaving?
    /// The trip begun last, counted. One given up has an earlier number, and
    /// what it comes to is no longer this page's.
    public private(set) var trip = 0
    public private(set) var isEditing = false
    /// What went wrong at the host, in the page's words.
    public private(set) var error: String?
    public private(set) var notice: Notice?
    /// What is wrong with the handle; `""` for nothing.
    public private(set) var problem = ""
    /// Counts the presses that found the same problem again, for a screen
    /// reader to say it again.
    public private(set) var problemRepeats = 0
    /// Counts the presses made offline: each says so again.
    public private(set) var offlineTries = 0
    /// The last Forget refused for a clock.
    private var clockWarning: ClockWarning?

    /// The last Forget held back for what it loses.
    private var lossWarning: ClockWarning?

    private struct ClockWarning: Sendable, Equatable {
        var did: String
        var at: Date
    }

    /// - Parameters:
    ///   - hasAccounts: Whether this device has signed in before: it opens on
    ///     them then.
    ///   - error: What the trip that led here came to (`AuthWords.signInErrorWords`).
    public init(hasAccounts: Bool, error: String = "") {
        step = hasAccounts ? .accounts : .handle
        self.error = error.isEmpty ? nil : error
    }

    // MARK: Words

    public static let offlineWords = "You’re offline. Signing in needs a connection."
    /// The switch's busy words: nothing leaves for a host.
    public static let switchingWords = "Signing in"

    /// Each step is a page of its own to a reader: its title.
    public var title: String {
        switch step {
        case .accounts: "Welcome back"
        case .handle: "Sign in"
        case .found: "Is this you?"
        }
    }

    public var lede: String? {
        step == .handle ? "Use your Bluesky account, or any Atmosphere account." : nil
    }

    /// Continue's busy words on the handle's step.
    public var continueBusyWords: String { isFinding ? "Looking up your account" : "Taking you to your account" }

    /// What a saved account's row says while it is on its way; nil when it isn't.
    public func busyWords(did: String) -> String? {
        guard let leaving, leaving.source == .account(did: did) else { return nil }
        return leaving.isSwitching ? Self.switchingWords : SignInIdentity.openingWords(leaving.host)
    }

    public func isLeaving(from source: Source) -> Bool { leaving?.source == source }

    // MARK: Steps

    /// The step before this one, if there is one.
    public func previous(hasAccounts: Bool) -> Step? {
        switch step {
        case .found: .handle
        case .handle: hasAccounts ? .accounts : nil
        case .accounts: nil
        }
    }

    /// To another step, which gives up a trip on its way: it was this step's.
    public mutating func go(_ next: Step, back: Bool = false) {
        giveUp()
        error = nil
        notice = nil
        wentBack = back
        step = next
    }

    // MARK: The handle

    public mutating func type(_ text: String) {
        guard text != handle else { return }
        handle = text
        problem = ""
        notice = nil
    }

    public mutating func submit(online: Bool) -> Submission {
        guard !isFinding, leaving == nil else { return .stay }
        let value = SignInIdentity.normalize(handle)
        let kind = SignInIdentity.classify(value)
        let why = kind == .empty ? AuthWords.noHandle : AuthWords.handleProblem(value)
        guard why.isEmpty else {
            say(why)
            return .problem
        }
        problem = ""
        notice = nil
        guard online else {
            offlineTries += 1
            return .stay
        }
        if kind == .url { return .leave(value) }
        error = nil
        isFinding = true
        return .lookUp(value)
    }

    /// What the lookup of `value` came to. It answers whether the handle is
    /// where focus goes.
    public mutating func looked(up value: String, _ result: IdentityLookupResult) -> Bool {
        isFinding = false
        switch result {
        case .aborted: break
        case .identity(let found):
            identity = found
            go(.found)
        case .notFound:
            say(SignInIdentity.notFoundWords(value))
            return true
        case .failed:
            notice = Notice(text: SignInIdentity.lookupFailedWords(value), anyway: value)
        }
        return false
    }

    private mutating func say(_ words: String) {
        if problem == words { problemRepeats += 1 }
        problem = words
    }

    // MARK: Trips

    /// Before a trip to a host: false when it can't start, which the page says
    /// when that is for being offline.
    public mutating func leave(from source: Source, host: String? = nil, online: Bool) -> Bool {
        guard online else {
            leaving = nil
            offlineTries += 1
            return false
        }
        error = nil
        begin(Leaving(source: source, host: host, isSwitching: false))
        return true
    }

    /// Before moving to an account still signed in on this device.
    public mutating func switchAccount(from source: Source, host: String? = nil) {
        begin(Leaving(source: source, host: host, isSwitching: true))
    }

    private mutating func begin(_ leaving: Leaving) {
        self.leaving = leaving
        trip += 1
    }

    /// The person left the step or the page before the trip was under way.
    public mutating func giveUp() {
        guard leaving != nil else { return }
        leaving = nil
        trip += 1
    }

    /// The host a trip is on its way to, told while it waits.
    public mutating func found(host: String, for source: Source) {
        if leaving?.source == source { leaving?.host = host }
    }

    /// The trip is over and nobody is signed in: `error` says why, `""` when
    /// there is nothing to say. One that was given up changes nothing.
    public mutating func cameBack(from trip: Int, error: String) {
        guard trip == self.trip else { return }
        leaving = nil
        self.error = error.isEmpty ? nil : error
    }

    // MARK: Forgetting an account

    public mutating func toggleEditing() { isEditing.toggle() }

    /// Whether this Forget discards the clock the one before was refused for.
    public func discardsClock(of did: String, at now: Date) -> Bool {
        guard let clockWarning, clockWarning.did == did else { return false }
        return now.timeIntervalSince(clockWarning.at) < Self.clockWindow
    }

    /// A clock is running only on this device, and signing out would lose it.
    public mutating func refusedForClock(_ account: AccountEntry, at now: Date) {
        clockWarning = ClockWarning(did: account.did, at: now)
        notice = Notice(text: "\(AccountList.accountLabel(account)) has a clock running only on this device. "
            + "Forget it again to discard the clock.")
    }

    /// Whether this Forget is the second, after what it loses was said.
    public func losesRest(of did: String, at now: Date) -> Bool {
        guard let lossWarning, lossWarning.did == did else { return false }
        return now.timeIntervalSince(lossWarning.at) < Self.clockWindow
    }

    /// Forgetting would lose changes that were never sent, or a deletion that
    /// isn't finished (docs/design/account-deletion.md §8). `words` say which.
    public mutating func refusedForLoss(_ account: AccountEntry, _ words: String, at now: Date) {
        lossWarning = ClockWarning(did: account.did, at: now)
        notice = Notice(text: words)
    }

    /// The account is gone from this device; with none left, the handle is next.
    public mutating func forgot(hasAccounts: Bool) {
        clockWarning = nil
        lossWarning = nil
        notice = nil
        guard !hasAccounts else { return }
        isEditing = false
        go(.handle)
    }
}

/// Create an account: a host is picked, and its own page does the rest.
public struct CreateAccountFlow: Sendable, Equatable {
    /// The host on its way, whose row says so while the rest are locked.
    public private(set) var leaving: PDSHost?
    /// The trip begun last, counted, as `SignInFlow.trip`.
    public private(set) var trip = 0
    public private(set) var error: String?
    /// Counts the presses made offline: each says so again.
    public private(set) var offlineTries = 0

    public init() {}

    public static let offlineWords = "You’re offline. Making an account needs a connection."

    /// Whether the trip to `host` starts.
    public mutating func pick(_ host: PDSHost, online: Bool) -> Bool {
        guard leaving == nil else { return false }
        guard online else {
            offlineTries += 1
            return false
        }
        error = nil
        leaving = host
        trip += 1
        return true
    }

    /// The person left the page before the trip was under way.
    public mutating func giveUp() {
        guard leaving != nil else { return }
        leaving = nil
        trip += 1
    }

    /// The trip is over and nobody is signed in. `raw` is what the session
    /// says of it, nil when it says nothing. One given up changes nothing.
    public mutating func cameBack(from trip: Int, _ raw: String?) {
        guard trip == self.trip else { return }
        leaving = nil
        error = AuthWords.createAccountErrorWords(raw)
    }

    /// What a host's row shows beside its name.
    public func value(for host: PDSHost) -> String? {
        if leaving == host { return "Redirecting" }
        return host.recommended ? "Recommended" : nil
    }

    public func isLocked(_ host: PDSHost) -> Bool { leaving != nil && leaving != host }
}
