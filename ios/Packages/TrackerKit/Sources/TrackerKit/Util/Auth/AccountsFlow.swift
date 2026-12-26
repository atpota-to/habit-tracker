// The Accounts sheet between presses (docs/ios/port/11-screens-home-checkin.md
// §11.3; `src/screens/accounts/AccountsSheet.jsx`): which step is on show, what
// is on its way, the question it hands off to, and every sentence. Like
// `SignInFlow`, whose words and parts it shares, it asks the network and the
// session nothing: a press answers with what to do next, and what came of it is
// handed back.

import Foundation

public struct AccountsFlow: Sendable, Equatable {
    public enum Step: Sendable, Hashable, CaseIterable {
        /// The accounts this device has signed in with.
        case list
        /// The handle to add.
        case add
        /// The account a handle named.
        case found
    }

    /// A way out of the account you're in.
    public enum Departure: Sendable, Hashable {
        /// To an account still signed in on this device.
        case switching(AccountEntry)
        /// Back in to a signed-out one, at its host.
        case back(AccountEntry)
        /// To the host of the account found.
        case found(SignInIdentity)
        /// With what was typed: a host's address, or a handle nothing could look up.
        case typed(String)

        /// What was pressed, which waits.
        public var source: SignInFlow.Source {
            switch self {
            case .switching(let account), .back(let account): .account(did: account.did)
            case .found: .found
            case .typed: .typed
            }
        }

        /// What its host is asked to sign in.
        public var signInId: String {
            switch self {
            case .switching(let account), .back(let account):
                SignInIdentity.signInIdOf(SignInIdentity(did: account.did, handle: account.handle)) ?? account.did
            case .found(let identity): SignInIdentity.signInIdOf(identity) ?? identity.did
            case .typed(let value): value
            }
        }

        /// The question it asks over changes that couldn't be sent.
        public var title: String {
            switch self {
            case .switching(let account): "Switch to \(AccountList.accountLabel(account))?"
            case .back(let account): "Sign in as \(AccountList.accountLabel(account))?"
            case .found(let identity): "Sign in as \(AccountsFlow.label(identity))?"
            case .typed: "Add an account?"
            }
        }

        public var confirm: String {
            switch self {
            case .switching: "Switch"
            case .back, .typed: "Continue"
            case .found(let identity): SignInIdentity.continueWords(identity.host)
            }
        }

        fileprivate var isSwitching: Bool { if case .switching = self { true } else { false } }
        fileprivate var host: String? { if case .found(let identity) = self { identity.host } else { nil } }
    }

    /// Asked before leaving with changes still queued.
    public struct Question: Sendable, Hashable {
        /// How many couldn't be sent.
        public var pending: Int
        /// How many of those this device can't keep.
        public var unkept = 0
        public var departure: Departure
    }

    /// What the account found is to this device.
    public enum Standing: Sendable, Hashable {
        /// The one the app is in.
        case current
        /// Signed in here: a switch away.
        case here(AccountEntry)
        case elsewhere
    }

    /// What the list shows, each part newest first.
    public struct Listing: Sendable, Hashable {
        /// The account the app is in.
        public var current: AccountEntry?
        /// The others signed in here.
        public var others: [AccountEntry]
        public var signedOut: [AccountEntry]

        public init(_ accounts: [DeviceAccount]) {
            current = accounts.first(where: \.active)?.entry
            others = accounts.filter { !$0.active && $0.signedIn }.map(\.entry)
            signedOut = accounts.filter { !$0.active && !$0.signedIn }.map(\.entry)
        }

        /// There is an account to sign out of, or to forget.
        public var canEdit: Bool { !others.isEmpty || !signedOut.isEmpty }
    }

    public private(set) var step: Step
    /// What is typed in the field.
    public private(set) var handle = ""
    /// The account the last lookup found.
    public private(set) var identity: SignInIdentity?
    public private(set) var isFinding = false
    public private(set) var leaving: SignInFlow.Leaving?
    public private(set) var isEditing = false
    public private(set) var notice: SignInFlow.Notice?
    /// Counts the notices, for a screen reader to say the same one again.
    public private(set) var noticeTurn = 0
    /// What is wrong with the handle; `""` for nothing.
    public private(set) var problem = ""
    /// Counts the presses that found the same problem again.
    public private(set) var problemRepeats = 0
    /// Up in the sheet's place until it is answered.
    public private(set) var asking: Question?
    /// The last Sign out refused for a clock.
    private var clockWarning: ClockWarning?

    /// The last Forget held back for what it loses.
    private var lossWarning: ClockWarning?

    private struct ClockWarning: Sendable, Equatable {
        var did: String
        var at: Date
    }

    public init(intent: AccountsIntent? = nil) {
        step = intent == .add ? .add : .list
    }

    // MARK: Words

    /// Each step is a sheet of its own to a reader: its title.
    public var title: String {
        switch step {
        case .list: "Accounts"
        case .add: "Add an account"
        case .found: "Is this you?"
        }
    }

    /// `@handle`, else the name: how a sentence names the account found.
    public static func label(_ identity: SignInIdentity) -> String {
        AccountList.accountLabel(AccountEntry(did: identity.did, handle: identity.handle, displayName: identity.displayName))
    }

    /// What a row says while it is on its way; nil when it isn't.
    public func busyWords(did: String) -> String? {
        guard let leaving, leaving.source == .account(did: did) else { return nil }
        return leaving.isSwitching ? Self.switchingWords : SignInIdentity.openingWords(leaving.host)
    }

    public static let switchingWords = "Switching"

    /// Continue is busy, on Add an account.
    public var isContinuing: Bool { isFinding || isLeaving(from: .typed) }
    public var continueBusyWords: String { isFinding ? "Looking up the account" : "Taking you to the account" }

    public func isLeaving(from source: SignInFlow.Source) -> Bool { leaving?.source == source }

    /// Nothing closes the sheet under a switch.
    public var isSwitching: Bool { leaving?.isSwitching == true }

    // MARK: Steps

    public mutating func go(_ next: Step) {
        notice = nil
        problem = ""
        isEditing = false
        step = next
    }

    // MARK: The handle

    public mutating func type(_ text: String) {
        guard text != handle else { return }
        handle = text
        problem = ""
        notice = nil
    }

    public mutating func submit(online: Bool) -> SignInFlow.Submission {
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
            sayOffline()
            return .stay
        }
        if kind == .url { return .leave(value) }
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
            show(SignInFlow.Notice(text: SignInIdentity.lookupFailedWords(value), anyway: value))
        }
        return false
    }

    private mutating func say(_ words: String) {
        if problem == words { problemRepeats += 1 }
        problem = words
    }

    // MARK: The account found

    /// What the account found is to this device. One whose switch was refused
    /// stays signed in here to the sheet while the trip to its host is on.
    public func standing(in accounts: [DeviceAccount]) -> Standing? {
        guard let identity else { return nil }
        guard let known = accounts.first(where: { $0.entry.did == identity.did }) else { return .elsewhere }
        if known.active { return .current }
        return known.signedIn || isLeaving(from: .account(did: identity.did)) ? .here(known.entry) : .elsewhere
    }

    /// The way on from it; nil for the account you're in.
    public func departure(in accounts: [DeviceAccount]) -> Departure? {
        switch standing(in: accounts) {
        case .here(let account): .switching(account)
        case .elsewhere: identity.map(Departure.found)
        case .current, nil: nil
        }
    }

    // MARK: Leaving the account you're in

    /// A way out was pressed: whether it starts. The row or the button waits
    /// from here on, while what the account queued is sent. A trip to a host
    /// can't start offline, which the sheet says.
    public mutating func leave(by departure: Departure, online: Bool) -> Bool {
        guard leaving == nil, asking == nil else { return false }
        guard online || departure.isSwitching else {
            sayOffline()
            return false
        }
        set(departure)
        return true
    }

    /// The changes in `left` couldn't be sent: whether it goes on. With some,
    /// the question comes up first.
    public mutating func sent(leaving left: ChangesLeft, by departure: Departure) -> Bool {
        guard left.pending > 0 else { return true }
        leaving = nil
        asking = Question(pending: left.pending, unkept: left.unkept, departure: departure)
        return false
    }

    /// Stay: the sheet is back as it was.
    public mutating func stay() { asking = nil }

    /// The question's other answer: the way out, on its way again.
    public mutating func confirm() -> Departure? {
        guard let asking else { return nil }
        self.asking = nil
        set(asking.departure)
        return asking.departure
    }

    private mutating func set(_ departure: Departure) {
        leaving = SignInFlow.Leaving(source: departure.source, host: departure.host, isSwitching: departure.isSwitching)
    }

    /// The host a trip is on its way to, told while it waits.
    public mutating func found(host: String, for did: String) {
        if leaving?.source == .account(did: did) { leaving?.host = host }
    }

    /// The switch was refused: that account's session is over, or its host wants
    /// the password again. Its host is next, unless this device is offline.
    public mutating func refused(online: Bool) -> Bool {
        guard online else {
            leaving = nil
            sayOffline()
            return false
        }
        leaving?.isSwitching = false
        return true
    }

    /// The trip is over and this is still the account you're in: `error` says
    /// why, `""` when there is nothing to say.
    public mutating func cameBack(error: String) {
        leaving = nil
        if !error.isEmpty { show(SignInFlow.Notice(text: error)) }
    }

    private mutating func sayOffline() { show(SignInFlow.Notice(text: SignInFlow.offlineWords)) }

    private mutating func show(_ next: SignInFlow.Notice) {
        notice = next
        noticeTurn += 1
    }

    // MARK: Editing the list

    public mutating func toggleEditing() { isEditing.toggle() }

    /// Whether this Sign out discards the clock the one before was refused for.
    public func discardsClock(of did: String, at now: Date) -> Bool {
        guard let clockWarning, clockWarning.did == did else { return false }
        return now.timeIntervalSince(clockWarning.at) < SignInFlow.clockWindow
    }

    /// Signing out would lose a clock running only on this device.
    public mutating func refusedForClock(_ account: AccountEntry, at now: Date) {
        clockWarning = ClockWarning(did: account.did, at: now)
        show(SignInFlow.Notice(text: "\(AccountList.accountLabel(account)) has a clock running only on this device. "
            + "Sign out again to discard it."))
    }

    /// Whether this Forget is the second, after what it loses was said.
    public func losesRest(of did: String, at now: Date) -> Bool {
        guard let lossWarning, lossWarning.did == did else { return false }
        return now.timeIntervalSince(lossWarning.at) < SignInFlow.clockWindow
    }

    /// Forgetting would lose changes that were never sent, or a deletion that
    /// isn't finished (docs/design/account-deletion.md §8). `words` say which.
    public mutating func refusedForLoss(_ account: AccountEntry, _ words: String, at now: Date) {
        lossWarning = ClockWarning(did: account.did, at: now)
        show(SignInFlow.Notice(text: words))
    }

    /// An account was signed out of or forgotten. Editing ends with nothing
    /// left to edit.
    public mutating func edited(_ left: Listing) {
        clockWarning = nil
        lossWarning = nil
        notice = nil
        if !left.canEdit { isEditing = false }
    }
}
