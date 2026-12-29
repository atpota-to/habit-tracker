// Delete account (docs/design/account-deletion.md §13.1, §13.2;
// `src/screens/settings/DeleteAccount.jsx`): what goes and what stays, by both
// ways: this app's data alone, or the whole account, which only its host can
// delete. Nothing begins here before the confirmation's "Delete it all".

import SwiftUI
import TrackerKit

struct DeleteAccountView: View {
    @Environment(TrackerStore.self) private var store
    @Environment(SpaceStore.self) private var spaces
    @Environment(AtGroupStore.self) private var groups
    @Environment(SupportModel.self) private var support
    @Environment(AuthSession.self) private var auth
    @Environment(SyncStatus.self) private var sync
    @Environment(AccountDeletionModel.self) private var deletion
    @Environment(LoadErrorCenter.self) private var loadErrors
    @Environment(\.healthEngine) private var health
    @Environment(\.storeClock) private var clock

    var body: some View {
        ScreenScaffold(AccountDeletionWords.title, isRoot: false) {
            DeleteAccountPage(
                model: DeleteAccountViewModel(DeleteAccountViewModel.Parts(
                    store: store, spaces: spaces, groups: groups, support: support, auth: auth, sync: sync, deletion: deletion,
                    health: health?.sync, clock: clock)),
                again: LoadRetry(center: loadErrors, store: store))
        }
        .environment(\.pageColumn, SettingsMeasure.column)
    }
}

private struct DeleteAccountPage: View {
    @State private var model: DeleteAccountViewModel
    @State private var again: LoadRetry

    init(model: DeleteAccountViewModel, again: LoadRetry) {
        _model = State(initialValue: model)
        _again = State(initialValue: again)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s6) {
            let billing = model.billing
            if !billing.isEmpty { BillingLines(lines: billing) }
            MyData(model: model, again: again)
            WholeAccount(model: model)
        }
        .task { await model.start() }
        .sheet(isPresented: Binding(get: { model.isAsking }, set: { if !$0 { model.keep() } })) { DeleteConfirmSheet(model: model) }
    }
}

/// "Delete my data": what goes, what stays, a copy first, and the button.
private struct MyData: View {
    let model: DeleteAccountViewModel
    let again: LoadRetry
    @Environment(AppRouter.self) private var router
    @Environment(\.services) private var services

    var body: some View {
        SectionBlock(title: AccountDeletionWords.dataTitle) {
            VStack(alignment: .leading, spacing: 0) {
                SectionLine(AccountDeletionWords.dataLede)
                PlainLines(lines: model.goes, label: "What goes")
                SectionLine(AccountDeletionWords.dataFoot)
                if let howLong = model.howLong { SectionLine(howLong) }
                Text(verbatim: AccountDeletionWords.staysTitle).type(.rowSm, weight: .bold).foregroundStyle(Palette.ink)
                    .heading(3)
                    .padding(EdgeInsets(top: Space.s5, leading: 6, bottom: 0, trailing: 6))
                PlainLines(lines: model.stays, label: AccountDeletionWords.staysTitle)
                if let config = services?.config, LegalPage.privacy.url(config) != nil {
                    Button(AccountDeletionWords.privacy) { router.openLegal(.privacy) }
                        .buttonStyle(.concept(.text, size: .sm))
                        .padding(.top, Space.s1)
                }
                DownloadData(again: again).padding(.top, Space.s3)
                SectionActions {
                    Button(AccountDeletionWords.deleteData) { model.ask() }
                        .buttonStyle(.concept(.secondary))
                        .disabled(!model.isOnline)
                }
                if !model.isOnline { SectionLine(AccountDeletionWords.offline) }
            }
        }
        .settingsPanel(foot: Space.s4)
    }
}

/// The whole account as a file, as Your data makes it, but for the words that
/// say the account keeps it all.
private struct DownloadData: View {
    let again: LoadRetry
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @State private var file: ExportFile?

    var body: some View {
        let isReady = store.status == .ready
        let held = isReady ? ExportData.accountPartsHold(store.snapshot, partsState: store.partsState) : nil
        VStack(alignment: .leading, spacing: 0) {
            if !isReady { NotLoadedNote(what: "the file", again: again) }
            SectionActions {
                Button(AccountDeletionWords.download) { file = ExportData.exportAllFile(store.snapshot, now: clock.now()) }
                    .buttonStyle(.concept(.secondary))
                    .disabled(!isReady || held?.hold == .loading)
            }
            if let held { SectionLine(ExportData.accountExportNote(held)) }
            SectionLine(AccountDeletionWords.downloadNote)
        }
        .savesFile($file) {
            toasts.push("Saved \($0) to this device.")
        } onFailure: {
            toasts.push("Couldn’t make the file. Try again.", .error)
        }
    }
}

/// The account itself, at its host: in Safari, since a password is typed there.
private struct WholeAccount: View {
    let model: DeleteAccountViewModel

    var body: some View {
        SectionBlock(title: AccountDeletionWords.accountTitle) {
            VStack(alignment: .leading, spacing: 0) {
                SectionLine(model.accountLede)
                if let stripe = model.accountStripe { SectionLine(stripe) }
                SectionActions { OpenHostButton(page: model.hostPage) { Task { await model.findHost() } } }
                if model.hostPage != .asking {
                    SectionLine(model.hostPage == .unknown ? AccountDeletionWords.noHost : AccountDeletionWords.noPage(model.hostPage.name))
                }
            }
        }
        .settingsPanel(foot: Space.s4)
    }
}

/// "Open bsky.social". Off while nobody can say which server that is, with a
/// way to ask again.
struct OpenHostButton: View {
    let page: DeleteAccountViewModel.HostPage
    let again: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(AccountDeletionWords.open(page.name)) {
            if case .found(let page) = page { openURL(page.url) }
        }
        .buttonStyle(.concept(.secondary, iconEnd: .external, busy: page == .asking, busyLabel: "Looking for your host"))
        .disabled(page == .unknown)
        .accessibilityAddTraits(.isLink)
        if page == .unknown {
            Button(AccountDeletionWords.button(.tryAgain, host: nil), action: again).buttonStyle(.concept(.secondary))
        }
    }
}

/// What goes on billing, each with the way to end it where there is one.
private struct BillingLines: View {
    let lines: [DeletionBillingLine]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines) { line in
                SectionLine(line.text)
                if line.manages {
                    SectionActions { ManageSubscription() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The App Store's own sheet of this Apple Account's subscriptions.
struct ManageSubscription: View {
    @Environment(AppStoreSupport.self) private var appStore

    var body: some View {
        Button(AccountDeletionWords.manage) { Task { await appStore.manage() } }.buttonStyle(.concept(.secondary, size: .sm))
    }
}

/// Lines of a list that only say something, each with a dot before it.
struct PlainLines: View {
    let lines: [String]
    let label: String
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 5

    var body: some View {
        // Half a small letter's height above the line the words stand on.
        let raise = dot * 0.7
        VStack(alignment: .leading, spacing: Space.s2) {
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                    Circle().fill(Palette.dim).frame(width: dot, height: dot).alignmentGuide(.firstTextBaseline) { $0[.bottom] + raise }
                        .accessibilityHidden(true)
                    Text(verbatim: line).type(.secondary, weight: .semibold).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(EdgeInsets(top: Space.s2, leading: 6, bottom: Space.s1, trailing: 6))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
    }
}

/// One question, nothing to type. Nothing has begun while it is up.
private struct DeleteConfirmSheet: View {
    let model: DeleteAccountViewModel

    var body: some View {
        let lines = model.confirmLines
        ConfirmSheet(
            title: AccountDeletionWords.confirmTitle, message: lines.first, keep: ConfirmAnswer(AccountDeletionWords.keep) { model.keep() },
            confirm: ConfirmAnswer(model.confirmLabel, isDisabled: !model.isOnline) { await model.confirm() },
            busyLabel: AccountDeletionWords.checking, busy: model.isChecking, body: { details(lines.dropFirst()) })
    }

    @ViewBuilder private func details(_ lines: ArraySlice<String>) -> some View {
        if !lines.isEmpty || model.problem != nil || !model.isOnline {
            VStack(alignment: .leading, spacing: Space.s2) {
                ForEach(lines, id: \.self) { SheetNote($0) }
                if let problem = model.problem {
                    HStack(alignment: .top, spacing: Space.s2) {
                        ConceptIconView(.alert, size: 18, relativeTo: .subheadline).padding(.top, 1)
                        Text(verbatim: problem).type(.secondary, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 6)
                    .accessibilityElement(children: .combine)
                    .saysOnAppear(problem)
                    // A second refusal is said again.
                    .id(model.problemTurn)
                } else if !model.isOnline {
                    SheetNote(AccountDeletionWords.offline)
                }
            }
        }
    }
}
