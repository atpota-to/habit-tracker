// Sign in (docs/ios/port/11-screens-home-checkin.md §11.1; `src/screens/auth/
// SignIn.jsx`), in up to three steps: the accounts this device knows, the
// handle, and "Is this you?" before the trip to the host. TrackerKit's
// `SignInFlow` keeps the steps and the words; here is what each looks like,
// and the asking: `AuthSession` signs in, `IdentityLookup` finds the account.
//
// Signing in ends in the app itself, whose gate takes this page away and opens
// the page `from` named.

import SwiftUI
import TrackerKit

struct SignInView: View {
    /// Where a sign-in started here returns to.
    let from: String
    /// Over nothing: a link opened it, and there is no page to go back to.
    let isRoot: Bool
    @Environment(AuthSession.self) private var auth

    var body: some View {
        // An error from before this page is the page's under it to say.
        SignInSteps(from: from, isRoot: isRoot, hasAccounts: !auth.accounts.isEmpty,
                    error: isRoot ? AuthWords.signInErrorWords(auth.authError) : "")
    }
}

private struct SignInSteps: View {
    let from: String
    let isRoot: Bool
    @State private var flow: SignInFlow
    @State private var lookup = IdentityLookup()
    /// The trip to a host, until its sheet is up.
    @State private var trip: Task<Void, Never>?
    /// When an account was forgotten last.
    @State private var forgotten: ContinuousClock.Instant?
    @FocusState private var isTyping: Bool
    @Environment(AuthSession.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(from: String, isRoot: Bool, hasAccounts: Bool, error: String) {
        self.from = from
        self.isRoot = isRoot
        _flow = State(initialValue: SignInFlow(hasAccounts: hasAccounts, error: error))
    }

    var body: some View {
        AuthFrame(title: flow.title, lede: flow.lede, step: flow.step, wentBack: flow.wentBack, wayBack: wayBack) {
            alerts
            switch flow.step {
            case .accounts: accounts
            case .handle: handle
            case .found: if let identity = flow.identity { found(identity) }
            }
            if flow.step != .found {
                VStack(alignment: .leading, spacing: Space.s3) {
                    AuthNote("New to the Atmosphere?")
                    Button("Create an account") { router.openCreateAccount() }
                        .buttonStyle(.concept(.secondary, full: true))
                }
            }
            if flow.step == .handle {
                PrivacyNote(kind: .public) {
                    Text(verbatim: "What you log is saved to your own account, where anyone can look it up. "
                        + "New trackers start Public, except health ones, which ask you first.")
                }
                .authInset()
            }
        }
        .onDisappear(perform: giveUp)
        .onChange(of: flow.problemRepeats) { AccessibilityNotification.Announcement(flow.problem).post() }
    }

    private var wayBack: AuthWayBack {
        if let previous = flow.previous(hasAccounts: !auth.accounts.isEmpty) {
            return .step { go(previous, back: true) }
        }
        return isRoot ? .landing { router.openLanding() } : .system
    }

    @ViewBuilder private var alerts: some View {
        if let error = flow.error { AuthAlert(error) }
        if !sync.online { AuthAlert(SignInFlow.offlineWords, turn: flow.offlineTries) }
        if let notice = flow.notice {
            AuthAlert(notice.text) {
                if let value = notice.anyway {
                    Button("Continue anyway") { leave(value, from: .typed) }
                        .buttonStyle(.concept(.text, size: .sm, busy: flow.isLeaving(from: .typed)))
                }
            }
        }
    }

    // MARK: Welcome back

    @ViewBuilder private var accounts: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            HStack(spacing: Space.s3) {
                Text(verbatim: "On this device").type(.caption, weight: .bold, face: .display).foregroundStyle(Palette.dim)
                    .heading(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .authInset()
                Button(flow.isEditing ? "Done" : "Edit") { flow.toggleEditing() }
                    .buttonStyle(.concept(.text, size: .sm))
                    .accessibilityAddTraits(flow.isEditing ? [.isToggle, .isSelected] : .isToggle)
                    .padding(.trailing, -Space.s2)
            }
            ConceptList(label: "On this device") {
                ForEach(auth.accounts, id: \.entry.did) { row($0) }
            }
        }
        Button("Use another account") { go(.handle) }
            .buttonStyle(.concept(.secondary, full: true))
            .disabled(flow.isEditing)
    }

    @ViewBuilder private func row(_ account: DeviceAccount) -> some View {
        let entry = account.entry
        let unfinished = !auth.marks.isFlagged(entry.did) ? nil
            : account.signedIn ? AccountDeletionWords.accountsRow : AccountDeletionWords.welcomeRow
        if flow.isEditing {
            // Its handle alone, so the row keeps one line beside the button.
            AccountRow(entry, subtitle: unfinished ?? AccountList.accountHandle(entry), trailing: {
                Button("Forget") { forget(account) }
                    .buttonStyle(.concept(.secondary, size: .sm))
                    .accessibilityLabel(Text(verbatim: "Forget \(AccountList.accountLabel(entry)) on this device"))
            })
        } else {
            AccountRow(entry, subtitle: unfinished, busy: flow.busyWords(did: entry.did), action: { goOn(as: account, from: .account(did: entry.did)) })
        }
    }

    // MARK: Sign in

    private var handle: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            HandleField(text: Binding(get: { flow.handle }, set: { flow.type($0) }),
                        error: flow.problem.isEmpty ? nil : flow.problem, focus: $isTyping, onSubmit: submit)
            Button("Continue", action: submit)
                .buttonStyle(.concept(.primary, full: true, busy: flow.isFinding || flow.isLeaving(from: .typed),
                                      busyLabel: flow.continueBusyWords))
        }
    }

    // MARK: Is this you?

    @ViewBuilder private func found(_ identity: SignInIdentity) -> some View {
        AccountFace(account: identity)
        if let here = auth.accounts.first(where: { $0.entry.did == identity.did }), here.signedIn {
            Button("Continue") { goOn(as: here, from: .found, host: identity.host) }
                .buttonStyle(.concept(.primary, full: true, busy: flow.leaving != nil, busyLabel: SignInFlow.switchingWords))
        } else {
            Button(SignInIdentity.continueWords(identity.host)) {
                if flow.leaving == nil { leave(SignInIdentity.signInIdOf(identity), from: .found, host: identity.host) }
            }
            .buttonStyle(.concept(.primary, full: true, iconEnd: .arrowRight, busy: flow.isLeaving(from: .found),
                                  busyLabel: SignInIdentity.openingWords(identity.host)))
            AuthNote(SignInIdentity.hostPageWords(identity.host))
        }
        Button("Not you?") { go(.handle, back: true) }
            .buttonStyle(.concept(.text, size: .sm))
            .padding(.leading, -Space.s2)
            .authInset()
            .padding(.top, -Space.s3)
    }

    // MARK: Presses

    private func step(_ change: (inout SignInFlow) -> Void) {
        withAnimation(Motion.step.unless(reduceMotion)) { change(&flow) }
    }

    private func go(_ next: SignInFlow.Step, back: Bool = false) {
        giveUp()
        step { $0.go(next, back: back) }
    }

    /// Drops what the step on show was waiting for, so that no page turns and
    /// no host's sheet opens for one that was left.
    private func giveUp() {
        lookup.cancel()
        trip?.cancel()
        flow.giveUp()
    }

    private func submit() {
        switch flow.submit(online: sync.online) {
        case .stay: break
        case .problem: isTyping = true
        case .leave(let host): leave(host, from: .typed)
        case .lookUp(let value):
            guard let people = services?.people else { return }
            Task {
                let result = await lookup.lookup(value, in: people)
                var toField = false
                step { toField = $0.looked(up: value, result) }
                if toField { isTyping = true }
            }
        }
    }

    /// To an account's host, whose own page signs in.
    private func leave(_ id: String?, from source: SignInFlow.Source, host: String? = nil) {
        guard let id, flow.leave(from: source, host: host, online: sync.online) else { return }
        let number = flow.trip
        trip = Task {
            await auth.login(id, redirectPath: from)
            guard !auth.isAuthenticated else { return }
            flow.cameBack(from: number, error: AuthWords.signInErrorWords(auth.authError))
        }
    }

    /// Goes on as a saved account: in place when it is still signed in here,
    /// and at its host when it isn't, or when the host wants the password again.
    private func goOn(as account: DeviceAccount, from source: SignInFlow.Source, host: String? = nil) {
        guard flow.leaving == nil else { return }
        let entry = account.entry
        Task {
            if account.signedIn {
                flow.switchAccount(from: source, host: host)
                let number = flow.trip
                if await auth.switchAccount(entry.did, to: from).ok { return }
                // Refused, but the page or the step was left meanwhile.
                guard number == flow.trip else { return }
            }
            leave(SignInIdentity.signInIdOf(SignInIdentity(did: entry.did, handle: entry.handle)), from: source, host: host)
            // Its host, for the busy words, while the browser is on its way.
            if host == nil, flow.leaving != nil, let found = try? await services?.people.resolveSignInHost(entry.did) {
                flow.found(host: found, for: source)
            }
        }
    }

    private func forget(_ account: DeviceAccount) {
        let entry = account.entry, now = ContinuousClock.now
        // The next row comes up under the finger: the end of a double press is
        // no Forget of that one.
        if let forgotten, !AskedAgain.wasRead(since: forgotten, at: now) { return }
        Task {
            if account.signedIn {
                let result = await auth.signOutAccount(entry.did, discardClock: flow.discardsClock(of: entry.did, at: now))
                if !result.ok, result.reason == "clock" { return flow.refusedForClock(entry, at: .now) }
            }
            if auth.accounts.contains(where: { $0.entry.did == entry.did }) {
                let answer = await auth.forgetAccount(entry.did, losing: flow.losesRest(of: entry.did, at: now))
                if let words = AccountDeletionWords.forget(answer, entry, locale: clock.locale) {
                    return flow.refusedForLoss(entry, words, at: .now)
                }
            }
            forgotten = .now
            step { $0.forgot(hasAccounts: !auth.accounts.isEmpty) }
        }
    }
}
