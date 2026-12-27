// The deletion of the account the app is in, between the presses
// (docs/design/account-deletion.md §4.3, §4.4; `src/hooks/useAccountDeletion.js`).
// The page behind Settings asks it to begin; the screen that takes the app's
// place reads where it stands and says what was pressed.
//
// Nothing here begins or goes on by itself but a wait that is over while the
// app is still open (R6): a launch, a sign-in and a change of account all come
// to the question. The runner does the deleting, for one DID; `AuthSession`
// makes the flag, and lets go of what this device keeps.

import Foundation
import Observation

@MainActor @Observable public final class AccountDeletionModel {
    /// The account the screen is about; nil before it is first drawn.
    public private(set) var did: String?
    /// Records gone so far, over every launch.
    public private(set) var deleted = 0
    /// Records there were; nil when nobody counted them.
    public private(set) var total: Int?
    /// The account's host, as the words name it; "" while nobody has said.
    public private(set) var host = ""
    /// How many times in a row it has halted for the same reason.
    public private(set) var tries = 0
    /// "Delete it all" was pressed, and the backend is being asked.
    public private(set) var isChecking = false
    /// Stop was pressed, and the request under way is being waited for.
    public private(set) var isStopping = false
    private var own: DeletionStage = .question

    @ObservationIgnored private let auth: AuthSession
    @ObservationIgnored private let parts: @MainActor (_ did: String) -> AccountDeletionRunner.Needs
    @ObservationIgnored private var runner: AccountDeletionRunner?
    @ObservationIgnored private var lastRow: String?
    @ObservationIgnored private var checks = 0
    /// The account whose deletion is beginning: its flag may be there, and
    /// this device isn't still yet.
    @ObservationIgnored private var beginning: String?
    @ObservationIgnored private var stops = 0

    /// - Parameter parts: what a runner made for that account works with.
    public init(auth: AuthSession, parts: @escaping @MainActor (_ did: String) -> AccountDeletionRunner.Needs) {
        self.auth = auth
        self.parts = parts
        auth.beforeLeaving = { [weak self] in await self?.suspend() }
    }

    /// What the screen draws. Letting go of this device's copies is the
    /// session's, whichever answer brought it there.
    public var stage: DeletionStage {
        if auth.marks.clearing != nil { return .device }
        if auth.marks.stuck != nil { return .halted(.device) }
        return own
    }

    /// The account's host for a sentence; nil while nobody has said.
    public var hostName: String? { host.isEmpty ? nil : host }

    public var buttons: [DeletionButton] { AccountDeletion.buttons(stage, tries: tries) }

    // MARK: Confirm

    /// "Delete it all". The backend is asked afresh whether it can delete, not
    /// from what it said at launch, and nothing has begun until it says so.
    ///
    /// - Parameter did: the account the person was asked about. When the app
    ///   has gone on as another one since, theirs isn't touched.
    /// - Returns: nil once it has begun: the app then draws the screen for it.
    public func begin(_ did: String, _ flag: DeletionFlag) async -> DeletionRefusal? {
        guard !isChecking, auth.session?.did == did else { return .dropped }
        isChecking = true
        checks += 1
        let check = checks
        defer { if check == checks { isChecking = false } }
        guard await auth.client.canDelete(did) else { return check == checks ? .noAnswer : .dropped }
        let stops = stops
        beginning = did
        defer { beginning = nil }
        let refusal = await auth.beginDeletion(did) { check == self.checks ? flag : nil }
        guard refusal == nil else { return refusal }
        // The screen for it is up from the moment the flag is there, and Stop with it.
        guard stops == self.stops, auth.session?.did == did else { return nil }
        attend(did, asking: false)
        go(.everything)
        return nil
    }

    /// Keep it, while the backend was still being asked: nothing begins.
    public func keep() {
        checks += 1
        isChecking = false
    }

    // MARK: The screen

    /// The screen is up for the account the app is in. One it wasn't up for
    /// begins at the question, unless it is being begun this moment.
    public func attend() {
        guard let now = auth.session?.did, auth.marks.isFlagged(now), now != did else { return }
        attend(now, asking: now != beginning)
    }

    private func attend(_ did: String, asking: Bool) {
        let flag = auth.marks.flags.read(did).flag
        self.did = did
        runner = nil
        own = asking ? .question : .records
        (deleted, total) = (flag?.deleted ?? 0, flag?.total)
        (host, tries, lastRow) = ("", 0, nil)
        let asked = parts(did)
        Task {
            let host = await asked.host()
            if self.did == did { self.host = host }
        }
    }

    public func press(_ button: DeletionButton) {
        switch (button, own) {
        case (.goOn, .question): go(.everything)
        case (.tryAgain, _) where auth.marks.stuck != nil: clearAgain()
        case (.notNow, _): auth.marks.leaveStuck()
        case (.tryAgain, .halted(.server)): go(.serverAgain)
        case (.tryAgain, .halted): go(.everything)
        case (.goOnWithoutSpaces, .halted(.spaces)): go(.withoutSpaces)
        case (.leaveRest, .halted(let halt)) where halt.canLeave: go(.leaving(halt))
        // The rest are the screen's: a sheet, a question or a page of the host's.
        default: break
        }
    }

    /// The page the person deletes the account itself on (§12).
    public struct HostPage: Sendable, Hashable {
        /// The server, as the words name it: "bsky.social".
        public var name: String
        public var url: URL

        public init(name: String, url: URL) {
            self.name = name
            self.url = url
        }
    }

    /// nil when neither the backend nor the network says where the account's
    /// server is.
    public func hostPage() async -> HostPage? {
        guard let did = auth.session?.did ?? did else { return nil }
        let server = await parts(did).host()
        return PDSHosts.accountPage(server: server, did: did).map { HostPage(name: server, url: $0) }
    }

    /// The app is in front again, or the connection is back.
    public func wake() {
        guard let runner else { return }
        Task { await runner.wake() }
    }

    // MARK: The runner

    /// What was pressed is gone from the screen at once, so nothing starts twice.
    private func go(_ start: DeletionStart) {
        guard let did, !isStopping else { return }
        own = start == .serverAgain ? .server : .records
        let runner = runner ?? AccountDeletionRunner(parts(did)) { [weak self] stage, deleted in
            await self?.heard(stage, deleted, for: did)
        }
        self.runner = runner
        Task {
            let outcome = await runner.run(start)
            await ended(outcome, by: runner, for: did)
        }
    }

    private func heard(_ stage: DeletionStage, _ deleted: Int, for did: String) {
        guard did == self.did, runner != nil else { return }
        own = stage
        self.deleted = deleted
    }

    private func ended(_ outcome: DeletionOutcome, by runner: AccountDeletionRunner, for did: String) async {
        // The server has let go of the account, wherever the app is by now.
        if case .serverDone = outcome {
            if did == self.did { own = .device }
            if await auth.clearDevice(of: did), self.did == did { self.did = nil }
            return
        }
        guard self.runner === runner, did == self.did else { return }
        switch outcome {
        case .halted(let halt):
            tries = halt.row == lastRow ? tries + 1 : 1
            lastRow = halt.row
            own = .halted(halt)
        case .wrongAccount:
            self.runner = nil
            own = .question
        case .stopped, .serverDone: break
        }
    }

    // MARK: Leaving it

    /// Stop, once it was asked about. The request under way is waited for,
    /// and what is left stays in the account.
    ///
    /// - Returns: nil when it is being stopped already.
    @discardableResult
    public func stop() async -> DeletionStop? {
        guard let did, !isStopping else { return nil }
        isStopping = true
        stops += 1
        await suspend()
        let answer = await auth.stopDeletion(did)
        isStopping = false
        if answer == .stopped { self.did = nil }
        return answer
    }

    /// The app leaves this account: what is under way is waited for, and
    /// coming back to it asks.
    private func suspend() async {
        guard let runner else { return }
        self.runner = nil
        await runner.stop()
        if own != .device { own = .question }
    }

    /// Signs in again as the same account, by its DID: its handle may have
    /// changed hands since. Whoever comes back is asked.
    public func signIn() async {
        guard let did else { return }
        await auth.login(did)
        guard auth.session?.did == did, !auth.needsSignIn, self.did == did else { return }
        await suspend()
        own = .question
        (tries, lastRow) = (0, nil)
    }

    // MARK: This device

    private func clearAgain() {
        guard let stuck = auth.marks.stuck else { return }
        Task { _ = await auth.clearDevice(of: stuck) }
    }

    /// Done: the note goes, and the app goes on as whoever is signed in.
    public func finish() { auth.marks.removeNote() }
}

extension AccountDeletionRunner.Needs {
    /// What a runner made for `did` works with in the app: every request goes
    /// as that account, whoever is signed in by the time it leaves.
    ///
    /// - Parameters:
    ///   - knownSpaces: the spaces this device's own copies name, for a flag
    ///     that can't be read.
    ///   - held: gives a request time of its own when the app leaves the screen.
    ///   - now: the clock the screen prints by.
    ///   - sleep: a preview's is short, so that it needn't be waited for.
    public static func live(
        did: String, client: BFFClient, people: IdentityService, spaces: SpaceService, flags: DeletionFlags,
        isOnline: @escaping @Sendable () async -> Bool, knownSpaces: @escaping @Sendable () async -> [String],
        held: @escaping @Sendable (_ request: @Sendable () async -> Void) async -> Void, now: @escaping @Sendable () -> Date,
        sleep: (@Sendable (Duration) async throws -> Void)? = nil
    ) -> AccountDeletionRunner.Needs {
        AccountDeletionRunner.Needs(
            did: did, agent: client.agent(as: did), spaces: spaces, session: { await client.deletionSession(did) },
            knownSpaces: {
                if case .flag(let flag) = flags.read(did) { flag.spaces } else { await knownSpaces() }
            },
            server: { try await client.deleteAccount(did, recordsKept: $0) },
            host: {
                if let server = await client.signInHost(of: did) { return server }
                return (try? await people.resolveSignInHost(did)) ?? ""
            },
            flags: flags, isOnline: isOnline, held: held,
            sleep: sleep ?? { try await Task.sleep(for: $0, clock: .continuous) }, now: now)
    }
}
