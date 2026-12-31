// The accounts on this device (docs/ios/port/11-screens-home-checkin.md §11.3;
// `src/screens/accounts/AccountsSheet.jsx`): the one you're in, the others
// signed in here, a press away, and the signed-out ones; a handle to add; and
// "Is this you?" before the trip to its host. The account you're in signs out
// from Settings' Sign out, never here.

import SwiftUI
import TrackerKit

struct AccountsSheet: View {
    /// `.add` opens it on Add an account.
    let intent: AccountsIntent?
    /// Its overlay's.
    let id: String
    @Environment(AppRouter.self) private var router
    @Environment(AuthSession.self) private var auth
    @Environment(SyncStatus.self) private var sync
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock
    @Environment(\.overlayHold) private var hold

    var body: some View {
        AccountsSteps(model: hold.keep {
            AccountsViewModel(intent: intent, id: id, auth: auth, router: router, sync: sync, people: services?.people, clock: clock)
        })
    }
}

private struct AccountsSteps: View {
    let model: AccountsViewModel
    @Environment(\.hardwareKeyboard) private var hasKeyboard
    @FocusState private var isTyping: Bool
    @AccessibilityFocusState private var spot: Spot?

    /// Where a step puts VoiceOver.
    private enum Spot { case add, field, face }

    var body: some View {
        let flow = model.flow
        Group {
            if let asking = flow.asking {
                ConfirmSheet(
                    title: asking.departure.title, message: AccountList.switchPendingWords(asking.pending, model.listing.current, unkept: asking.unkept),
                    keep: ConfirmAnswer("Stay") { model.stay() },
                    confirm: ConfirmAnswer(asking.departure.confirm) { model.confirm() })
                    // Swiped down, it is a Stay: the accounts are behind it.
                    .interactiveDismissDisabled()
                    .onDismissAttempt { model.stay() }
            } else {
                sheet(flow)
            }
        }
        .onAppear {
            model.opened()
            if hasKeyboard, flow.step == .add { isTyping = true }
        }
        .onDisappear { model.left() }
        .onChange(of: flow.step) { _, step in
            if hasKeyboard, step == .add { isTyping = true }
            spot = switch step {
            case .list: .add
            case .add: .field
            case .found: .face
            }
        }
        .onChange(of: model.fieldTurn) { isTyping = true }
        .onChange(of: flow.problemRepeats) { AccessibilityNotification.Announcement(flow.problem).post() }
    }

    private func sheet(_ flow: AccountsFlow) -> some View {
        SheetScaffold(title: flow.title, closeDisabled: flow.isSwitching, onClose: model.close) {
            VStack(alignment: .leading, spacing: Space.s4) {
                if let notice = flow.notice {
                    AuthAlert(notice.text, turn: flow.noticeTurn) {
                        if let value = notice.anyway {
                            Button("Continue anyway") { model.leave(by: .typed(value)) }
                                .buttonStyle(.concept(.text, size: .sm, busy: flow.isLeaving(from: .typed)))
                        }
                    }
                }
                switch flow.step {
                case .list: list(flow)
                case .add: add(flow)
                case .found: if let identity = flow.identity { found(identity, flow) }
                }
            }
        } footer: {
            switch flow.step {
            case .list: listFoot(flow)
            case .add: addFoot(flow)
            case .found: if let identity = flow.identity { foundFoot(identity, flow) }
            }
        }
    }

    // MARK: Accounts

    @ViewBuilder private func list(_ flow: AccountsFlow) -> some View {
        let listing = model.listing
        if let current = listing.current, model.isBeingDeleted(current) { note(AccountDeletionWords.waits) }
        ConceptList(label: "Signed in here") {
            if let current = listing.current { AccountRow(current, subtitle: AccountList.accountHandle(current), isCurrent: true) }
            ForEach(listing.others, id: \.did) { account in
                row(account, flow, edit: "Sign out", editLabel: "Sign out of \(AccountList.accountLabel(account))",
                    press: { model.leave(by: .switching(account)) }, change: { model.signOut(of: account) })
            }
        }
        if !listing.signedOut.isEmpty {
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(verbatim: "Signed out").type(.caption, weight: .bold, face: .display).foregroundStyle(Palette.dim)
                    .heading(3)
                    .padding(.horizontal, 6)
                ConceptList(label: "Signed out") {
                    ForEach(listing.signedOut, id: \.did) { account in
                        row(account, flow, edit: "Forget", editLabel: "Forget \(AccountList.accountLabel(account)) on this device",
                            press: { model.leave(by: .back(account)) }, change: { model.forget(account) })
                    }
                }
            }
        }
    }

    @ViewBuilder private func row(
        _ account: AccountEntry, _ flow: AccountsFlow, edit: String, editLabel: String,
        press: @escaping () -> Void, change: @escaping () -> Void
    ) -> some View {
        let unfinished = model.isBeingDeleted(account) ? AccountDeletionWords.accountsRow : nil
        if flow.isEditing {
            AccountRow(account, subtitle: unfinished ?? AccountList.accountHandle(account), trailing: {
                Button(edit, action: change)
                    .buttonStyle(.concept(.secondary, size: .sm))
                    .accessibilityLabel(Text(verbatim: editLabel))
            })
        } else {
            AccountRow(account, subtitle: unfinished, busy: flow.busyWords(did: account.did), action: press)
        }
    }

    @ViewBuilder private func listFoot(_ flow: AccountsFlow) -> some View {
        if model.listing.canEdit {
            Button(flow.isEditing ? "Done" : "Edit", action: model.toggleEditing)
                .buttonStyle(.concept(.secondary))
                .accessibilityAddTraits(flow.isEditing ? [.isToggle, .isSelected] : .isToggle)
                .disabled(flow.leaving != nil)
        }
        Button("Add an account") { model.go(.add) }
            .buttonStyle(.concept(.primary, full: true))
            .disabled(flow.isEditing || flow.leaving != nil)
            .accessibilityFocused($spot, equals: .add)
    }

    // MARK: Add an account

    private func add(_ flow: AccountsFlow) -> some View {
        HandleField(text: Binding(get: { model.flow.handle }, set: { model.type($0) }),
                    error: flow.problem.isEmpty ? nil : flow.problem, focus: $isTyping, onSubmit: model.submit)
            .accessibilityFocused($spot, equals: .field)
    }

    @ViewBuilder private func addFoot(_ flow: AccountsFlow) -> some View {
        Button("Back") { model.go(.list) }
            .buttonStyle(.concept(.secondary))
            .disabled(flow.leaving != nil)
        Button("Continue", action: model.submit)
            .buttonStyle(.concept(.primary, full: true, busy: flow.isContinuing, busyLabel: flow.continueBusyWords))
    }

    // MARK: Is this you?

    @ViewBuilder private func found(_ identity: SignInIdentity, _ flow: AccountsFlow) -> some View {
        let label = AccountsFlow.label(identity), standing = model.standing
        AccountFace(account: identity)
            .accessibilityLabel(Text(verbatim: "Is this you? \(label)"))
            .accessibilityFocused($spot, equals: .face)
        switch standing {
        case .current: note("You’re signed in as \(label) now.")
        case .elsewhere: note(SignInIdentity.hostPageWords(identity.host))
        case .here, nil: EmptyView()
        }
        if standing != .current {
            Button("Not you?") { model.go(.add) }
                .buttonStyle(.concept(.text, size: .sm))
                .disabled(flow.leaving != nil)
                .padding(.top, -Space.s3)
                .padding(.leading, -Space.s2)
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).type(.secondary, weight: .regular).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func foundFoot(_ identity: SignInIdentity, _ flow: AccountsFlow) -> some View {
        switch model.standing {
        case .current:
            Button("Back") { model.go(.add) }.buttonStyle(.concept(.secondary, full: true))
        case .here(let account):
            Button("Switch to \(AccountList.accountLabel(account))", action: model.goOn)
                .buttonStyle(.concept(.primary, full: true, busy: flow.isLeaving(from: .account(did: account.did)),
                                      busyLabel: AccountsFlow.switchingWords))
        case .elsewhere, nil:
            Button(SignInIdentity.continueWords(identity.host), action: model.goOn)
                .buttonStyle(.concept(.primary, full: true, iconEnd: .arrowRight, busy: flow.isLeaving(from: .found),
                                      busyLabel: SignInIdentity.openingWords(identity.host)))
        }
    }
}
