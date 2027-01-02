// Net/BFF/AuthSession.swift (owner 03; docs/ios/port/03-services.md §3.4,
// §2.2, §2.2a; `hooks/useAuth.js`): who is signed in, as the screens watch it,
// and the trips that change it.
//
// The web reloads its page to change account. Here the client moves and the
// stores are rebound in process (`SignOutCoordinator.switchStores`, 02 §3.10),
// always in that order: the client first, then the stores, then what this
// object says, so nothing drawn for one account reads another's.
//
// A page that reloads can't be asked for two changes at once; this object
// can. They run one after another (`oneAtATime`), each whole: a second one
// starts on the account the first ended on, and a screen that goes away
// doesn't leave a change half made.

import Foundation
import Observation

/// What a sign-out and an account change do beyond the session itself: 02's
/// `StoreSignOut`. These run inside a change, and changes run one at a time,
/// so none of them may wait for another one (`login`, `logout`,
/// `switchAccount`…).
public protocol SignOutCoordinator: Sendable {
    /// Commits a clock running only on this device. False when it can't be saved yet.
    @MainActor func settleLocalClock() -> Bool
    /// Leaves nothing of the account you were in but its queued writes.
    @MainActor func resetAfterSignOut(carryOn: Bool) async
    /// Back from an offline launch: ask again whether spaces work.
    @MainActor func spacesNeedRefresh()
    /// Sends what is queued (at most 4 s); the changes left.
    @MainActor func flushPending() async -> ChangesLeft
    /// The changes left that this phone can't keep: 0 at once when it has them all.
    @MainActor func unkeptChanges() async -> Int
    /// Rebinds every per-account store.
    @MainActor func switchStores(to did: String) async
    /// Whether that account's snapshot holds a clock running only on this device.
    @MainActor func deviceClock(of did: String) -> Bool
    /// What this device's copy of an account about to open says of it, before
    /// any store is bound; nil with none to paint.
    @MainActor func copyAhead(of did: String) async -> OnboardingFacts?
    /// Drops another account's snapshot, check-in settings and spaces cache.
    @MainActor func forgetAccountOnDevice(_ did: String) async

    // Docs/design/account-deletion.md §4.6, §8.
    /// Takes everything of an account off this device but its session; whether
    /// all of it went, read back. `inUse`: the app is in it.
    @MainActor func eraseAccountOnDevice(_ did: String, inUse: Bool) async -> Bool
    /// How many of an account's changes were never sent.
    @MainActor func unsent(of did: String) -> Int
    /// Confirm: the stores let go of the account, and hold still (§7).
    @MainActor func closeForDeletion(_ did: String) async
    /// Stop: they open on it again.
    @MainActor func reopen(_ did: String) async
    /// Someone has just signed in as `did`, before the stores hear of it.
    @MainActor func signedIn(_ did: String)
    /// Says that an account's data was deleted elsewhere, and is gone from here.
    @MainActor func sayErased(_ handle: String?, unsent: Int)
}

/// Why "Delete it all" began nothing (§13.4).
public enum DeletionRefusal: Sendable, Hashable {
    /// The backend didn't say that it can.
    case noAnswer
    /// This device couldn't keep the flag, so it couldn't go on after a stop.
    case notKept
    /// The person changed their mind, or the app is in another account.
    case dropped
}

/// What Stop did (§4.4).
public enum DeletionStop: Sendable, Hashable {
    /// The app opens on the account again, with what is left of it.
    case stopped
    /// This device didn't let go of the flag, so the question stays.
    case notKept
    /// The server had let go of everything by then: it goes on to Done.
    case tooLate
}

/// What Forget did (§8).
public enum ForgetAnswer: Sendable, Hashable {
    case forgotten
    /// It is still signed in here, or isn't on the list.
    case refused
    /// So many of its changes were never sent: asked again, they are lost.
    case unsent(Int)
    /// Its deletion isn't finished: asked again, the rest stays in the account.
    case deleting
    /// Something of it is still on this device, and it is still listed.
    case stuck
}

public struct SignOutResult: Sendable, Hashable {
    public var ok: Bool
    /// `"clock"`: a clock running only on this device can't be saved yet.
    /// `"unkept"`: changes this phone can't keep couldn't be sent.
    public var reason: String?
    /// With `"unkept"`: how many.
    public var unkept = 0
    /// The account carried on as (`logout` only).
    public var next: String? = nil

    public init(ok: Bool, reason: String? = nil, unkept: Int = 0, next: String? = nil) {
        self.ok = ok
        self.reason = reason
        self.unkept = unkept
        self.next = next
    }
}

@MainActor @Observable
public final class AuthSession {
    /// The first check is over, or the launch went on without it
    /// (`LaunchAhead`): `isAuthenticated` means something.
    public private(set) var isReady = false
    public private(set) var isAuthenticated = false
    public private(set) var session: BFFSessionInfo?
    /// What went wrong with the last sign-in, as it was said: 11's
    /// `AuthWords` turns it into words. nil after one that worked.
    public private(set) var authError: String?
    public private(set) var offline = false
    /// The session is over or out of date: prompt a sign-in; writes keep queuing.
    public private(set) var needsSignIn = false
    public private(set) var signInReason: SignInReason?
    /// The accounts this device has signed in with, newest first.
    public private(set) var accounts: [DeviceAccount] = []
    /// Whether the account is a moderator (web D-66; `useAuth().moderator`):
    /// the backend's list names it. It only decides what is drawn; the server
    /// checks every action itself.
    public private(set) var moderator = false
    /// The newest version of the terms the account had accepted when it was
    /// opened, 0 for none; nil while that isn't known. The gate reads it
    /// (`Terms.isDue`).
    public private(set) var termsAccepted: Int?
    /// What the server does with the account's email address.
    public private(set) var contact = EmailContact()

    /// Whether the last launch ended signed in, readable before the first
    /// check is over: the boot screen's shape, never a security signal.
    public var hadSession: Bool { kv.string(forKey: Self.sessionHint) == "1" }
    /// What `hadSession` said as the app launched (the web's, read once as the
    /// page loads): the boot screen keeps the chrome its first frame drew,
    /// whoever has signed in since.
    @ObservationIgnored public let hadSessionAtLaunch: Bool

    @ObservationIgnored public let client: BFFClient
    /// The deletions this device knows of.
    @ObservationIgnored public let marks: DeletionMarks
    /// Runs before the app leaves the account it is in, however it leaves: a
    /// deletion goes on only while the person is in that account, so its
    /// request under way is waited for here. Never starts a change of its own.
    @ObservationIgnored public var beforeLeaving: (@MainActor () async -> Void)?
    /// Opens the page a switch lands on (`/` unless `switchAccount` was given
    /// one), once the stores are the new account's. The app's router sets it.
    @ObservationIgnored public var openPath: (@MainActor (String) -> Void)?

    @ObservationIgnored private let web: any WebAuthenticator
    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private let coordinator: any SignOutCoordinator
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private var starting: Task<Void, Never>?
    /// The last change of who is signed in, and what a sign-out under way will answer.
    @ObservationIgnored private var changing: Task<Void, Never>?
    @ObservationIgnored private var leaving: Task<SignOutResult, Never>?
    /// Reads of the client's status begun, and the last begun of those taken in.
    @ObservationIgnored private var statusReads = 0
    @ObservationIgnored private var statusTaken = 0
    /// What the server could do for the account when that was last taken in.
    @ObservationIgnored private var capabilities: BFFCapabilities?
    /// Trips to a host begun: only the last one opens a sheet and is spoken of.
    @ObservationIgnored private var trips = 0
    /// The account the stores were last bound to. It outlives a session that
    /// ended under it, so whoever signs in next is still swapped in for it.
    @ObservationIgnored private var storesDid: String?
    @ObservationIgnored private var clockWarnedAt: Date?
    /// Accounts deleted elsewhere and gone from here, until it is said.
    @ObservationIgnored private var heard: [(handle: String?, unsent: Int)] = []
    @ObservationIgnored private var hasCheckedOthers = false
    /// The launch's look at the accounts that aren't in use; nil before it.
    @ObservationIgnored private(set) var othersCheck: Task<Void, Never>?

    private static let sessionHint = "tracker-had-session"
    /// `DISCARD_CLOCK_WINDOW_MS`: how soon a second sign-out counts as meant.
    private static let discardClockWindow: TimeInterval = 60
    private static let reading: TimeInterval = AskedAgain.reading / .seconds(1)
    /// What `AuthWords` reads as a sheet somebody closed, and as a host that didn't answer.
    private static let cancelledError = "access_denied"
    private static let noAnswerError = "network request failed"

    public init(client: BFFClient, web: any WebAuthenticator, kv: any KeyValueStore, coordinator: any SignOutCoordinator,
                clock: any StoreClock = SystemStoreClock()) {
        self.client = client
        marks = DeletionMarks(kv: kv)
        hadSessionAtLaunch = kv.string(forKey: Self.sessionHint) == "1"
        self.web = web
        self.kv = kv
        self.coordinator = coordinator
        self.clock = clock
    }

    // MARK: One change at a time

    /// Runs a change of who is signed in once the one before it is over, to
    /// its end whatever becomes of the caller. Never call it inside itself.
    private func oneAtATime<T: Sendable>(_ change: @escaping @MainActor () async -> T) async -> T {
        let before = changing
        let task = Task {
            await before?.value
            return await change()
        }
        changing = Task { _ = await task.value }
        return await task.value
    }

    // MARK: Launch

    /// `ensureInit`: checks the saved session, once, and starts following the
    /// client. Every caller waits for the same check, or for the app to open
    /// ahead of it.
    public func start() async {
        if let starting { return await starting.value }
        watch()
        let task = Task {
            await self.oneAtATime {
                await self.finishClearing()
                await self.publish(await self.open(atLaunch: true))
            }
        }
        starting = task
        await task.value
        checkOthersOnce()
    }

    /// Once a launch, as soon as the backend can be asked: the accounts here
    /// that aren't in use hear only so that they are over, or were deleted.
    private func checkOthersOnce() {
        guard !hasCheckedOthers, isReady, !offline, accounts.contains(where: { $0.signedIn && !$0.active }) else { return }
        hasCheckedOthers = true
        othersCheck = Task {
            // A launch that opened ahead has yet to hear from the backend: one
            // that turns out to be offline asks once it is back.
            if let did = session?.did { _ = await client.settled(as: did) }
            guard !(await client.offline) else { return hasCheckedOthers = false }
            await self.checkAccounts()
        }
    }

    private func watch() {
        let statuses = client.statusUpdates
        let accountLists = client.accountUpdates
        Task { [weak self] in
            for await _ in statuses {
                guard let self else { return }
                await self.follow()
                await self.letGoOfDeleted()
            }
        }
        Task { [weak self] in
            for await _ in accountLists {
                guard let self else { return }
                self.accounts = await self.client.accounts()
            }
        }
    }

    /// Takes in the client as it is now. An update only says that something
    /// changed, so one left over from the last account can't be taken for
    /// this one's; and a read never undoes one begun after it. Once this
    /// returns, this read or a later one has been taken in, so whoever asked
    /// for news (`revalidate`) finds it here.
    private func follow() async {
        statusReads += 1
        let read = statusReads
        let heard = await client.heard()
        let s = heard.status, can = heard.can
        guard read > statusTaken else { return }
        statusTaken = read
        guard isAuthenticated, let now = s.session, now.did == session?.did else { return }
        takeIn(heard)
        let wasOffline = offline, couldDo = capabilities
        capabilities = can
        if moderator != can.moderator { moderator = can.moderator }
        offline = s.offline
        needsSignIn = s.needsSignIn
        signInReason = s.signInReason
        session = now
        guard !s.offline else { return }
        // The spaces probe ran without the backend, or before it could do what
        // it can now, so ask again.
        if wasOffline || can != couldDo { coordinator.spacesNeedRefresh() }
        if wasOffline { checkOthersOnce() }
    }

    /// The state after a launch, a trip or a change of account.
    private func publish(_ result: InitializeResult) async {
        let heard = await client.heard()
        let status = heard.status, can = heard.can
        let error = await client.authError
        let list = await client.accounts()
        // Reads begun before now are about what this replaces.
        statusTaken = statusReads
        let did = result.authenticated ? result.session?.did : nil
        let isAgain = did != nil && isAuthenticated && did == session?.did && !status.offline && (offline || can != capabilities)
        capabilities = did == nil ? nil : can
        moderator = did != nil && can.moderator
        // A warning about a clock was about the account it was given for.
        if did != session?.did { clockWarnedAt = nil }
        if let did { storesDid = did }
        authError = error
        accounts = list
        remember(result.authenticated)
        session = result.session
        offline = result.authenticated && status.offline
        needsSignIn = result.authenticated && status.needsSignIn
        signInReason = result.authenticated ? status.signInReason : nil
        takeIn(result.authenticated ? heard : nil)
        isAuthenticated = result.authenticated
        isReady = true
        // Back online by signing in again, or with more in the sign-in than
        // before: what `follow` does when a check brings it.
        if isAgain { coordinator.spacesNeedRefresh() }
        // What the client said since it was read, while there was nobody here to follow it for.
        await follow()
        sayHeard()
    }

    private func takeIn(_ heard: BFFHeard?) {
        termsAccepted = heard?.termsAccepted
        contact = EmailContact(isOffered: heard?.can.email == true, isHeld: heard?.isEmailHeld == true)
    }

    private func remember(_ signedIn: Bool) {
        kv.setString(signedIn ? "1" : nil, forKey: Self.sessionHint)
    }

    /// The network is back (JS `online`).
    public func connectivityRestored() {
        recheck()
    }

    /// The app is in front again (JS `visibilitychange`).
    public func didBecomeActive() {
        recheck()
    }

    private func recheck() {
        guard isAuthenticated, offline else { return }
        Task { await self.revalidate() }
    }

    /// Asks the backend about the session now.
    public func revalidate() async {
        await client.revalidate()
        await follow()
        await letGoOfDeleted()
    }

    // MARK: The terms (D-40)

    /// Keeps that the account you're in accepted the terms as shown, and lets
    /// the gate through. `news`: the newsletter's tick. Never for an account on
    /// its way out.
    ///
    /// - Returns: nil once it is kept, else why it isn't, with nothing changed.
    public func acceptTerms(news: Bool = false) async -> Terms.Refusal? {
        guard isAuthenticated, let did = session?.did, !marks.isFlagged(did) else { return .failed }
        do {
            try await client.acceptTerms(version: Terms.version, policyDate: Terms.policyDate, news: news, as: did)
            await follow()
            return nil
        } catch let error as XRPCError {
            // An answer that isn't our server's, or one it gave as a success and isn't.
            guard let status = error.status, !(200 ..< 300).contains(status) else { return .offline }
            return .failed
        } catch {
            return .offline
        }
    }

    // MARK: An account whose data was deleted (docs/design/account-deletion.md §4.6, §8)

    /// The saved session, asked about. When it is over because its account's
    /// data was deleted, this device lets go of that one first, and the next
    /// account signed in here is asked about.
    ///
    /// - Parameter atLaunch: the app may open before the answer (`LaunchAhead`).
    private func open(atLaunch: Bool = false) async -> InitializeResult {
        var ahead: (@Sendable (String, SavedSession) async -> Bool)?
        if atLaunch { ahead = { [weak self] did, saved in await self?.opensAhead(did, saved) ?? false } }
        while true {
            let result = await client.initialize(ahead: ahead)
            let gone = await client.deletedAccounts()
            guard !gone.isEmpty else { return result }
            var isOver = false
            for did in gone { isOver = await letGo(of: did) || isOver }
            if !isOver { return result }
        }
    }

    /// `opensAhead`. This device's copy is what the app is about to paint, so
    /// reading it here costs the launch nothing.
    private func opensAhead(_ did: String, _ saved: SavedSession) async -> Bool {
        let isDeleting = marks.note != nil || marks.stuck != nil || !marks.flags.dids().isEmpty
        return LaunchAhead(did: did, saved: saved, isDeleting: isDeleting, copy: await coordinator.copyAhead(of: did)).opens
    }

    /// Lets go of every account the client heard was deleted. Never inside a
    /// change: it is one.
    private func letGoOfDeleted() async {
        guard !(await client.deletedAccounts()).isEmpty else { return }
        await oneAtATime {
            var isOver = false
            for did in await self.client.deletedAccounts() { isOver = await self.letGo(of: did) || isOver }
            await self.goOn(isOver)
        }
    }

    /// Confirm, once the backend has said that it can delete (§4.3): the flag,
    /// and then this device holds still. `flag` answers nil when the person
    /// changed their mind meanwhile.
    ///
    /// - Returns: nil once it has begun; else why nothing has.
    func beginDeletion(_ did: String, _ flag: @escaping @MainActor () -> DeletionFlag?) async -> DeletionRefusal? {
        await oneAtATime {
            // A change of account before this one may have been let through.
            guard self.isAuthenticated, self.storesDid == did, let flag = flag() else { return .dropped }
            guard self.marks.begin(did, flag) else {
                self.marks.remove(did)
                return .notKept
            }
            await self.coordinator.closeForDeletion(did)
            return nil
        }
    }

    /// Stop: what is left stays in the account, and the app opens on it again.
    func stopDeletion(_ did: String) async -> DeletionStop {
        let answer = await oneAtATime { () async -> DeletionStop in
            // Its data may have been let go of while the person was asked.
            guard self.marks.isFlagged(did), self.marks.flags.read(did).flag?.device == nil else { return .tooLate }
            guard self.marks.remove(did) else { return .notKept }
            if self.storesDid == did { await self.coordinator.reopen(did) }
            return .stopped
        }
        // The call may have worked with only its answer lost: heard of here.
        if answer == .stopped { await revalidate() }
        return answer
    }

    /// After an account went: opens the next one as at a launch, when it was
    /// the one in use.
    private func goOn(_ wasInUse: Bool) async {
        if wasInUse {
            let result = await open()
            if let did = result.session?.did { await coordinator.switchStores(to: did) }
            await publish(result)
        } else {
            accounts = await client.accounts()
            sayHeard()
        }
    }

    /// Once the app is where it goes on from: a change of account clears the toasts.
    private func sayHeard() {
        let heard = heard
        self.heard = []
        for one in heard { coordinator.sayErased(one.handle, unsent: one.unsent) }
    }

    /// This device heard that an account's data was deleted. When it had made
    /// the call for it, only the answer was lost: the Device state, and then
    /// Done. Otherwise another device did it, whatever had begun here, and what
    /// is left at the account's host isn't known: this one is cleared, and says
    /// so.
    ///
    /// - Returns: whether the app was in it.
    private func letGo(of did: String) async -> Bool {
        if marks.isFlagged(did) {
            // Its own request may still be out, and says more than this does.
            await beforeLeaving?()
            marks.flags.update(did) { flag in
                if flag.device == nil, let plan = flag.plan { flag.device = DeletionNote(flag, plan: plan, answer: nil) }
            }
            if marks.flags.read(did).flag?.device != nil { return await clear(did).wasInUse }
        }
        let handle = await client.accounts().first { $0.entry.did == did }?.entry.handle
        let unsent = coordinator.unsent(of: did)
        let (isGone, wasInUse) = await erase(did)
        if isGone {
            marks.remove(did)
            heard.append((handle, unsent))
        }
        return wasInUse
    }

    /// Before the gate is asked anything (§4.2): an account the server has let
    /// go of, whose copies here weren't all cleared when the app last closed.
    /// It needs no network.
    private func finishClearing() async {
        for did in marks.flags.dids() where marks.flags.read(did).flag?.device != nil { _ = await clear(did) }
    }

    /// The Device state (§4.3): this device lets go of the account its flag is
    /// about, once the server has. False when something is still here, which
    /// `marks.stuck` then says; the app goes on as the next account behind it.
    func clearDevice(of did: String) async -> Bool {
        await oneAtATime {
            let (isClear, wasInUse) = await self.clear(did)
            await self.goOn(wasInUse)
            return isClear
        }
    }

    /// Everything here goes, then the session and the place on the list, then
    /// what the done page says is kept, and the flag last.
    private func clear(_ did: String) async -> (isClear: Bool, wasInUse: Bool) {
        guard let note = marks.flags.read(did).flag?.device else { return (true, false) }
        marks.isClearing(did)
        defer { marks.isClearing(nil) }
        let (isGone, wasInUse) = await erase(did)
        guard isGone, marks.finish(did, note) else {
            marks.isStuck(did)
            return (false, wasInUse)
        }
        return (true, wasInUse)
    }

    /// Takes an account off this device, its session after all the rest. One
    /// that isn't all gone keeps its session, so the next launch hears of it
    /// again, and the app goes on without it.
    private func erase(_ did: String) async -> (isGone: Bool, wasInUse: Bool) {
        let isActive = await client.isActive(did)
        let inUse = storesDid == did || isActive
        let isGone = await coordinator.eraseAccountOnDevice(did, inUse: inUse)
        if storesDid == did { storesDid = nil }
        guard isGone else {
            await client.setAside(did)
            return (false, inUse)
        }
        return (await client.eraseAccount(did), inUse)
    }

    // MARK: The trips

    /// Signs in at the account's own host. Never throws: what went wrong is in
    /// `authError` once it returns. `redirectPath` is where the caller will
    /// go after it, which nothing here needs: the sheet comes back to the app
    /// as it was. Coming back as another account than the one you're in adds
    /// it and moves the app to it.
    ///
    /// Cancel the task that calls it to give the trip up: no sheet opens then,
    /// and nothing is said. Once the sheet is up it is the person's to close,
    /// whatever becomes of the page under it. A trip begun over another takes
    /// its place.
    public func login(_ handle: String, redirectPath: String? = nil) async {
        let trip = beginTrip()
        authError = nil
        do {
            let url = try await client.resolveAuthURL(handle: handle)
            try stillWanted(trip)
            let back = try await Task { try await self.authenticate(url) }.value
            await arrive(back)
        } catch {
            guard trip == trips, !Task.isCancelled else { return }
            switch error {
            case WebAuthError.cancelled, is CancellationError: authError = Self.cancelledError
            default: authError = Self.words(error)
            }
        }
    }

    private func beginTrip() -> Int {
        trips += 1
        return trips
    }

    /// Before a sheet opens: throws for a trip given up, or overtaken by
    /// another, while its address was being asked for.
    private func stillWanted(_ trip: Int) throws {
        if trip != trips || Task.isCancelled { throw CancellationError() }
    }

    private func authenticate(_ url: URL) async throws -> URL {
        guard let callback = client.config.nativeCallback else { throw WebAuthError.failed("The sign-in has no address to return to.") }
        let back = try await web.authenticate(url: url, callback: callback)
        guard client.config.isOAuthCallback(back) else { throw WebAuthError.failed("The sign-in came back to another address.") }
        return back
    }

    /// Takes the address a sheet came back to, and moves the stores when it
    /// came back as another account than the one they are on.
    private func arrive(_ callbackURL: URL) async {
        await oneAtATime {
            let result = await self.client.completeSignIn(callbackURL: callbackURL)
            let did = result.session?.did
            if let did, did == CallbackQuery.read(url: callbackURL).did { self.coordinator.signedIn(did) }
            if let left = self.storesDid, let did, did != left {
                await self.beforeLeaving?()
                await self.coordinator.switchStores(to: did)
            }
            await self.publish(result)
        }
        await letGoOfDeleted()
    }

    /// An error as the raw text `authError` holds. Of one from the system only
    /// its own words: printed whole it names the address it was about, and
    /// the address a sheet comes back to carries a session.
    private static func words(_ error: any Error) -> String {
        let text = switch error {
        case let e as XRPCError: e.message
        case WebAuthError.failed(let text): text
        case is URLError: noAnswerError
        default: error.localizedDescription
        }
        return text.isEmpty ? "error" : text
    }

    /// Asks to write more kinds of record, in one trip through the account's
    /// server. What comes back is always taken in: a new session with the
    /// wider grant, or an error, after which the old one is checked again.
    public func requestAccess(_ collections: [String]) async -> RequestAccessOutcome {
        let trip = beginTrip()
        do {
            guard case .authURL(let url) = try await client.requestAccess(collections: collections) else { return .already }
            try stillWanted(trip)
            let back = try await authenticate(url)
            let answer = CallbackQuery.read(url: back)
            await arrive(back)
            if !answer.session.isEmpty, !answer.did.isEmpty { return .granted }
            return answer.error.isEmpty ? .failed(XRPCError(status: nil, code: nil, message: "")) : .refused(answer.error)
        } catch WebAuthError.cancelled {
            return .cancelled
        } catch is CancellationError {
            return .cancelled
        } catch let error as XRPCError {
            return .failed(error)
        } catch {
            return .failed(XRPCError(status: nil, code: nil, message: Self.words(error)))
        }
    }

    /// Signs this app in as `group` at its host, for `did`, the account you're
    /// in (C-291). The session is made and kept by our server, so nothing of
    /// it comes back here: the address the sheet returns with is a hint, and
    /// `/groups/session` says how it ended. It never goes near `arrive`, which
    /// would take a `session` and a `did` some page had put on it.
    ///
    /// Offer it only while the session is known to be signed out: a no while
    /// one stands reads as signed in, which it is.
    ///
    /// Give it up as `login` is; once the sheet is up, the trip is seen to its
    /// end.
    public func signInAsGroup(_ group: String, as did: String) async -> AtGroupSignIn {
        let trip = beginTrip()
        do {
            let start = try await client.groupSignIn(group, as: did)
            // The client moves before what this object says does.
            let isIn = await client.userDid == did
            try stillWanted(trip)
            guard isIn, session?.did == did else { return .cancelled }
            return await Task { await self.visit(start, as: did) }.value
        } catch is CancellationError {
            return .cancelled
        } catch {
            guard trip == trips, !Task.isCancelled, session?.did == did else { return .cancelled }
            return .failed(XRPCError(error))
        }
    }

    /// The sheet, and then the question.
    private func visit(_ start: AtGroupTrip, as did: String) async -> AtGroupSignIn {
        var problem: String?
        do {
            problem = AtGroupTrip.problem(of: try await authenticate(start.url))
        } catch WebAuthError.cancelled {
            // Asked all the same: they may have approved, and closed the page after.
        } catch {
            return session?.did == did ? .failed(XRPCError(status: nil, code: nil, message: Self.words(error))) : .cancelled
        }
        let answer: Result<AtGroupSession, any Error>
        do { answer = .success(try await client.groupSession(start.group, as: did)) } catch { answer = .failure(error) }
        // The session is that account's, wherever the app is by now: not a word of it in another.
        guard session?.did == did else { return .cancelled }
        switch answer {
        case .success(let session) where session.isSignedIn: return .signedIn
        case .success: return problem.map(AtGroupSignIn.refused) ?? .cancelled
        case .failure(let error): return problem == nil ? .cancelled : .failed(XRPCError(error))
        }
    }

    /// Whether every one of these may be written; nil when that isn't known.
    /// False signed out, or when none is named.
    public func hasWriteAccess(_ collections: [String]) async -> Bool? {
        let asked = collections.filter { !$0.isEmpty }
        guard isAuthenticated, !asked.isEmpty else { return false }
        let grants = await client.grants
        return allowedFor(asked) { grantAllowsWrite(grants, $0) }
    }

    // MARK: Signing out

    /// Signs out of the account you're in. With another signed in on this
    /// device the app carries on as it (`next`).
    ///
    /// A clock running only on this device is saved first. When it can't be,
    /// the first call refuses (`"clock"`), and a second within a minute, or
    /// `discardClock`, signs out and loses it. One that comes before the
    /// refusal can be read does nothing (`ok` false, no reason).
    ///
    /// Changes this phone's storage wouldn't take are sent first, since the
    /// account's queue is only in memory; when they can't be, it refuses
    /// (`"unkept"`) unless as many were accepted, `losing`.
    ///
    /// Asked again while it is under way, it is the same sign-out, never the
    /// next account's too; and when the app has moved to another account by
    /// the time it runs, it does nothing (`ok` false, no reason).
    public func logout(discardClock: Bool = false, losing: Int = 0) async -> SignOutResult {
        while let leaving {
            let result = await leaving.value
            // Only a refusal over what this call is ready to lose goes on.
            let isReady = result.reason == "unkept" ? result.unkept <= losing : discardClock
            if result.ok || !isReady { return result }
        }
        let did = session?.did
        let task = Task {
            let result = await self.oneAtATime {
                self.session?.did == did ? await self.leave(discardClock: discardClock, losing: losing) : SignOutResult(ok: false)
            }
            self.leaving = nil
            return result
        }
        leaving = task
        return await task.value
    }

    private func leave(discardClock: Bool, losing: Int) async -> SignOutResult {
        if !coordinator.settleLocalClock() {
            let now = clock.now(), warned = clockWarnedAt.map { now.timeIntervalSince($0) }
            // The end of a double press, with the warning still unread.
            if let warned, !discardClock, (0 ..< Self.reading).contains(warned) { return SignOutResult(ok: false) }
            let again = warned.map { $0 < Self.discardClockWindow } ?? false
            guard discardClock || again else {
                clockWarnedAt = now
                return SignOutResult(ok: false, reason: "clock")
            }
        }
        clockWarnedAt = nil
        let unkept = await coordinator.unkeptChanges()
        guard unkept <= losing else { return SignOutResult(ok: false, reason: "unkept", unkept: unkept) }
        await beforeLeaving?()
        let carryOn = await client.nextAccount() != nil
        let next = await client.signOut()
        await coordinator.resetAfterSignOut(carryOn: carryOn)
        storesDid = nil
        // The next account opens as at a launch; its session may turn out to be over too.
        let result = next == nil ? InitializeResult(authenticated: false) : await open()
        let did = result.session?.did
        if let did { await coordinator.switchStores(to: did) }
        await publish(result)
        return SignOutResult(ok: true, next: did)
    }

    // MARK: Several accounts

    /// What the account you're in still has queued, after trying to send it:
    /// what leaving it would hold back until it is back, or lose.
    public func changesLeft() async -> ChangesLeft {
        guard await client.userDid != nil else { return ChangesLeft() }
        return await coordinator.flushPending()
    }

    /// How many of them would be lost, at once when this phone has them all.
    public func unkeptChanges() async -> Int { await coordinator.unkeptChanges() }

    /// Moves to another account signed in on this device. What the account
    /// you're in has queued is sent first; when some of it can't be, it
    /// answers `.pending` and nothing moves, unless `leavePending` (the
    /// changes wait on this device for that account). `path` is where the
    /// app lands, else Home.
    public func switchAccount(_ did: String, leavePending: Bool = false, to path: String? = nil) async -> AccountSwitch {
        await oneAtATime { await self.move(to: did, leavePending: leavePending, path: path) }
    }

    private func move(to did: String, leavePending: Bool, path: String?) async -> AccountSwitch {
        let from = await client.userDid
        guard !did.isEmpty, did != from else { return AccountSwitch(ok: true, same: true) }
        if from != nil, !leavePending {
            let left = await changesLeft()
            if left.pending > 0 { return AccountSwitch(ok: false, reason: .pending, pending: left.pending, unkept: left.unkept) }
        }
        let answer = await client.switchTo(did)
        guard answer.ok else {
            // Its data was deleted from another device: gone from here too.
            if answer.reason == .deleted { _ = await letGo(of: did) }
            await goOn(false)
            return answer
        }
        await beforeLeaving?()
        let result = await client.open(did)
        guard result.session?.did == did else {
            // Its token went while it was being asked about.
            await publish(result)
            return AccountSwitch(ok: false, reason: .signedOut)
        }
        await coordinator.switchStores(to: did)
        await publish(result)
        openPath?(path.flatMap { Self.isLocal($0) ? $0 : nil } ?? "/")
        return answer
    }

    /// `/^\/(?!\/)/`: a path on this app, never another host.
    private static func isLocal(_ path: String) -> Bool {
        path.utf8.starts(with: "/".utf8) && !path.utf8.starts(with: "//".utf8)
    }

    /// Signs out of another account on this device, with what it left here
    /// but its queued writes. `"clock"`: its snapshot holds a clock running
    /// only on this device; `discardClock` loses it.
    public func signOutAccount(_ did: String, discardClock: Bool = false) async -> SignOutResult {
        await oneAtATime {
            guard !did.isEmpty, did != (await self.client.userDid) else { return SignOutResult(ok: false) }
            if !discardClock, self.coordinator.deviceClock(of: did) { return SignOutResult(ok: false, reason: "clock") }
            await self.client.signOutAccount(did)
            await self.coordinator.forgetAccountOnDevice(did)
            self.accounts = await self.client.accounts()
            return SignOutResult(ok: true)
        }
    }

    /// Takes a signed-out account off this device, with everything it left
    /// here: the changes it never sent too, and a deletion that isn't
    /// finished. Those are said first, and `losing` is the second press.
    public func forgetAccount(_ did: String, losing: Bool = false) async -> ForgetAnswer {
        await oneAtATime {
            guard await self.client.mayForget(did) else { return .refused }
            if !losing {
                if self.marks.isFlagged(did) { return .deleting }
                let unsent = self.coordinator.unsent(of: did)
                if unsent > 0 { return .unsent(unsent) }
            }
            guard await self.coordinator.eraseAccountOnDevice(did, inUse: self.storesDid == did), await self.client.forgetAccount(did),
                  self.marks.remove(did) else { return .stuck }
            self.accounts = await self.client.accounts()
            return .forgotten
        }
    }

    /// Asks the backend which saved sessions still stand.
    public func checkAccounts() async {
        hasCheckedOthers = true
        await client.checkAccounts()
        await letGoOfDeleted()
        accounts = await client.accounts()
    }

    /// Fresher names and faces for saved accounts, by DID.
    public func updateProfiles(_ profiles: [String: AccountProfile]) async {
        await client.updateProfiles(profiles)
        accounts = await client.accounts()
    }
}
