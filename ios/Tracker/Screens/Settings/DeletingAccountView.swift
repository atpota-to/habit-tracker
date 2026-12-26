// Deleting an account's data, and Done (docs/design/account-deletion.md §4,
// §13.3 to §13.5; `src/screens/settings/DeletingAccount.jsx`). No page of the
// app's: the gate draws it in place of everything while an account's deletion
// has begun and isn't over, and, once this device is clear, until its done
// page has been read.
//
// What goes on is `AccountDeletionModel`'s, and what each state says and
// offers is TrackerKit's. This draws them. A launch, a sign-in and a change of
// account all come to the question, and Go on deleting is the only thing here
// that begins.

import SwiftUI
import TrackerKit

struct DeletingAccountView: View {
    @Environment(AccountDeletionModel.self) private var model
    @Environment(AuthSession.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @Environment(\.openURL) private var openURL
    @State private var asksToStop = false
    /// Counts the presses that take their own button away: VoiceOver is at the
    /// title next.
    @State private var presses = 0
    @State private var isSigningIn = false
    @State private var announcer = DeletionAnnouncer()
    /// A steady clock's start, so no change of the time says a figure early.
    @State private var opened = ContinuousClock.now

    var body: some View {
        let stage = model.stage, buttons = model.buttons
        DeletionFrame(name: "deleting", title: Self.title(stage), lede: handle, step: "\(Self.title(stage))\(presses)") {
            DeletingWords(model: model, stage: stage)
            if !buttons.isEmpty {
                VStack(alignment: .leading, spacing: Space.s3) {
                    ForEach(buttons, id: \.self) { button($0) }
                }
            }
        }
        .keepsAwake(stage.keepsAwake)
        .onAppear { model.attend() }
        .onChange(of: auth.session?.did) { model.attend() }
        .onChange(of: stage) { _, next in
            // One that went wrong is said by its own box.
            guard case .halted = next else { return announce(Self.said(next, model, clock)) }
        }
        .onChange(of: model.deleted) { _, deleted in
            let now = opened.duration(to: .now)
            if stage == .records, announcer.isDue(deleted: deleted, total: model.total, now: now) { announce(figure) }
        }
        .sheet(isPresented: $asksToStop) {
            ConfirmSheet(
                title: AccountDeletionWords.stopTitle, message: AccountDeletionWords.stopLine,
                keep: ConfirmAnswer(AccountDeletionWords.button(.goOn, host: nil)) { asksToStop = false },
                confirm: ConfirmAnswer(AccountDeletionWords.button(.stop, host: nil)) { await stop() },
                busyLabel: "Stopping", busy: model.isStopping)
        }
        // Its last seconds can't be stopped any more.
        .onChange(of: buttons.contains(.stop)) { _, canStop in if !canStop, !model.isStopping { asksToStop = false } }
    }

    static func title(_ stage: DeletionStage) -> String {
        stage == .question ? AccountDeletionWords.question : AccountDeletionWords.deleting
    }

    /// What a change to a state is told as.
    static func said(_ stage: DeletionStage, _ model: AccountDeletionModel, _ clock: any StoreClock) -> String {
        AccountDeletionWords.line(stage, host: model.hostName, tries: model.tries, now: clock.now(), locale: clock.locale, cal: clock.cal)
            ?? (stage == .question ? AccountDeletionWords.question : AccountDeletionWords.deleting)
    }

    private var handle: String? {
        let named = auth.accounts.first { $0.entry.did == model.did }?.entry.handle ?? auth.session?.handle ?? ""
        return named.isEmpty ? nil : "@\(named)"
    }

    private var figure: String { AccountDeletionWords.figure(deleted: model.deleted, total: model.total, locale: clock.locale) }

    private func announce(_ words: String) { AccessibilityNotification.Announcement(words).post() }

    // MARK: The buttons

    private func button(_ button: DeletionButton) -> some View {
        Button(AccountDeletionWords.button(button, host: model.hostName)) { press(button) }
            .buttonStyle(.concept(
                button == .goOn ? .primary : .secondary, full: true, iconEnd: button == .openHost ? .external : nil,
                busy: button == .signIn && isSigningIn || button == .stop && model.isStopping && !asksToStop,
                busyLabel: button == .stop ? "Stopping" : nil))
            .disabled(model.isStopping || button == .signIn && !sync.online)
    }

    private func press(_ button: DeletionButton) {
        switch button {
        case .stop: asksToStop = true
        case .accounts: router.overlays.openAccounts()
        case .openHost: Task { if let page = await model.hostPage() { openURL(page.url) } }
        case .signIn: signIn()
        case .goOn, .tryAgain, .goOnWithoutSpaces, .leaveRest, .notNow:
            presses += 1
            model.press(button)
        }
    }

    private func signIn() {
        guard !isSigningIn else { return }
        isSigningIn = true
        Task {
            await model.signIn()
            isSigningIn = false
            let words = AuthWords.signInErrorWords(auth.authError)
            if !words.isEmpty, words != AuthWords.cancelled { toasts.push(words, .error) }
        }
    }

    /// What is gone stays gone; the account opens again with the rest of it.
    private func stop() async {
        let deleted = model.deleted
        let answer = await model.stop()
        asksToStop = false
        switch answer {
        case .stopped: toasts.push(AccountDeletionWords.stopped(deleted, locale: clock.locale))
        case .notKept: toasts.push(AccountDeletionWords.cantKeep, .error)
        // The done page says it.
        case .tooLate, nil: break
        }
    }
}

/// Where it stands: the lines, and the bar while records go.
private struct DeletingWords: View {
    let model: AccountDeletionModel
    let stage: DeletionStage
    @Environment(\.storeClock) private var clock

    var body: some View {
        let line = AccountDeletionWords.line(stage, host: model.hostName, tries: model.tries, now: clock.now(), locale: clock.locale, cal: clock.cal)
        if case .halted(let halt) = stage, !halt.isSignIn {
            AuthAlert(line ?? "", turn: model.tries)
        } else {
            VStack(alignment: .leading, spacing: Space.s3) {
                switch stage {
                case .question:
                    ForEach(AccountDeletionWords.questionLines(deleted: model.deleted, locale: clock.locale), id: \.self) { DeletionLine($0) }
                case .records: progress
                case .offline, .limit:
                    DeletionLine(line ?? "")
                    if model.deleted > 0 { DeletionLine(figure) }
                default: DeletionLine(line ?? "")
                }
                if stage == .records || stage == .spaces { AuthNote(AccountDeletionWords.keepOpen) }
            }
        }
    }

    private var figure: String { AccountDeletionWords.figure(deleted: model.deleted, total: model.total, locale: clock.locale) }

    @ViewBuilder private var progress: some View {
        DeletionLine(figure)
        // More than were counted: how far along nobody can say.
        if let total = model.total, model.deleted <= total {
            ProgressBar(value: Double(model.deleted), max: Double(max(total, 1)), tone: .ink).authInset()
        }
    }
}

/// The done page (§13.5): what is gone, what is left, and what goes on being
/// billed. It is there whoever is signed in, until Done.
struct AccountDeletedView: View {
    @Environment(AccountDeletionModel.self) private var model
    @Environment(AuthSession.self) private var auth
    @Environment(SupportModel.self) private var support
    @Environment(\.storeClock) private var clock

    var body: some View {
        if let note = auth.marks.note {
            let page = AccountDeletionWords.donePage(
                note, store: support.store, next: auth.accounts.first(where: \.active)?.entry, now: clock.now(), locale: clock.locale, cal: clock.cal)
            DeletionFrame(name: "deleted", title: page.title, lede: nil, step: page.title) {
                VStack(alignment: .leading, spacing: Space.s3) {
                    DeletionLine(page.lede)
                    if !page.left.isEmpty { PlainLines(lines: page.left, label: page.lede) }
                    ForEach(page.notes) { note in
                        DeletionLine(note.text)
                        if note.manages { ManageSubscription().authInset() }
                    }
                }
                Button(AccountDeletionWords.done) { model.finish() }.buttonStyle(.concept(.primary, full: true))
            }
        }
    }
}

/// One column under nothing: no tabs, no sidebar and no way back.
private struct DeletionFrame<Content: View>: View {
    let name: String
    let title: String
    let lede: String?
    let step: String
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            AuthFrame(title: title, lede: lede, step: step, takesFocus: true) { content }
                .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .accessibilityIdentifier(name)
    }
}

private struct DeletionLine: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: HandleBreaks.within(words)).type(.body).foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(Text(verbatim: words))
            .authInset()
    }
}
