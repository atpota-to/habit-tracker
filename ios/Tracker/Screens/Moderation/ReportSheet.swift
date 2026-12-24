// The report sheet (docs/ios/port/13-screens-social-you.md §3.2;
// `src/screens/moderation/ReportSheet.jsx`): the one place a report is written,
// for a person, a tracker, a check-in, a reply or a challenge. It goes to the
// app's server and never to a public record. `ReportFormModel` holds what was
// chosen and what a send ran into.

import SwiftUI
import TrackerKit

struct ReportSheet: View {
    let target: ReportTarget
    let close: () -> Void
    @Environment(\.services) private var services
    @Environment(\.social) private var social
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        if let services, let social, Moderation.canReportTarget(target, viewerDid: store.did) {
            ReportForm(
                form: ReportFormModel(
                    target, service: services.reports, drafts: social.caches.reportDrafts, sync: sync,
                    token: { [client = services.client] in await client.sessionToken }), close: close)
        } else {
            // Nothing this viewer may report: closed at once, so it never holds
            // the next sheet back.
            Color.clear.onAppear(perform: close)
        }
    }
}

private struct ReportForm: View {
    @State private var form: ReportFormModel
    private let closeSheet: () -> Void
    @Environment(AuthSession.self) private var auth
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @AccessibilityFocusState private var focus: Part?

    private enum Part: Hashable { case reasons, done }
    private static let problemID = "problem"

    init(form: ReportFormModel, close: @escaping () -> Void) {
        _form = State(initialValue: form)
        closeSheet = close
    }

    var body: some View {
        ScrollViewReader { scroll in
            sheet
                .onChange(of: form.isSending) { _, sending in
                    if !sending, form.problem != nil { scroll.scrollTo(Self.problemID) }
                }
        }
        .interactiveDismissDisabled(form.isHolding)
        // The form is gone, and the button that sent it: to the one there is.
        .onChange(of: form.phase) { focus = .done }
        .onChange(of: form.asksReason) { _, asks in if asks { focus = .reasons } }
    }

    @ViewBuilder private var sheet: some View {
        let title = Moderation.reportTitle(form.target), detail = Moderation.reportDetail(form.target)
        let which = detail.isEmpty ? nil : detail
        switch form.phase {
        case .form:
            SheetScaffold(title: title, description: which, privacy: Self.privacy, onClose: close) { fields } footer: { answers }
        case .sent:
            SheetScaffold(title: "Report sent", onClose: close) {
                VStack(alignment: .leading, spacing: Space.s3) {
                    Text(verbatim: Self.thanks).type(.body, weight: .medium).foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .saysOnAppear(Self.thanks)
                    blockOffer
                }
            } footer: {
                Button("Done", action: close).buttonStyle(.concept(.primary, full: true)).accessibilityFocused($focus, equals: .done)
            }
        case .unavailable:
            SheetScaffold(title: title, description: which, escapeCloses: false, onClose: close) {
                VStack(alignment: .leading, spacing: Space.s3) {
                    ReportProblem(words: ReportFailure.unavailable.words, isState: true)
                    blockOffer
                }
            } footer: {
                Button("Close", action: close).buttonStyle(.concept(.secondary, full: true))
                    .keyboardShortcut(.cancelAction).accessibilityFocused($focus, equals: .done)
            }
        }
    }

    // MARK: The form

    private var fields: some View {
        @Bindable var form = form
        return VStack(alignment: .leading, spacing: Space.s3) {
            if let problem = form.problem {
                ReportProblem(words: problem.words, icon: problem == .offline ? .offline : .alert).id(Self.problemID)
            }
            VStack(alignment: .leading, spacing: Space.s2) {
                ChoiceGroup(legend: "What’s wrong?", selection: $form.reason) {
                    ForEach(Array(ReportService.reasons.enumerated()), id: \.element.value) { index, reason in
                        let card = ChoiceCard(value: reason.value, title: reason.label, description: reason.help)
                        if index == 0 { card.accessibilityFocused($focus, equals: .reasons) } else { card }
                    }
                }
                if form.asksReason { ReportProblem(words: "Choose what’s wrong first.") }
            }
            ConceptTextArea(
                label: "Anything else", note: "optional", text: $form.details, minLines: 2, maxLength: ReportService.detailsMax)
        }
    }

    @ViewBuilder private var answers: some View {
        Button("Cancel", action: close).buttonStyle(.concept(.secondary))
        Button(form.needsSignIn ? "Sign in" : "Send report") { Task { await answer() } }
            .buttonStyle(.concept(.primary, full: true, busy: form.isSending, busyLabel: "Sending the report",
                                  waits: form.problem == .offline))
            .accessibilityHint(Text(verbatim: form.problem?.words ?? ""))
    }

    private func answer() async {
        guard form.needsSignIn else { return await form.send() }
        // What was chosen is kept for this report, should the app go away
        // while the sign-in is over it.
        form.keep()
        let session = auth.session
        let handle = session?.handle ?? ""
        await auth.login(handle.isEmpty ? session?.did ?? "" : handle)
        let words = AuthWords.signInErrorWords(auth.authError)
        if words.isEmpty { form.signedInAgain() } else if words != AuthWords.cancelled { toasts.push(words, .error) }
    }

    private func close() {
        form.discard()
        closeSheet()
    }

    // MARK: Block

    /// Whoever it was, unless they are blocked already.
    @ViewBuilder private var blockOffer: some View {
        let target = form.target, person = PersonRef(did: target.did, handle: target.handle, name: target.name)
        if let did = target.did, !store.isBlocked(did) {
            VStack(alignment: .leading, spacing: Space.s2) {
                Button("Block \(Moderation.personWords(person))") {
                    close()
                    BlockWithUndo.block(person, store: store, toasts: toasts)
                }
                .buttonStyle(.concept(.secondary, size: .sm))
                Text(verbatim: BlockWithUndo.line(person, store: store))
                    .type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Space.s1)
        }
    }

    private static let privacy = "Reports go to the app’s moderators, not to a public record. Nobody is told who reported them."
    private static let thanks = "Thank you. The app’s moderators will look at it, and nobody is told it was you."
}

/// What went wrong, or why it can't be sent: ink with its icon, never red, and
/// said as it comes up.
private struct ReportProblem: View {
    let words: String
    var icon = ConceptIcon.alert
    /// It stands in the form's place, in the body's own size.
    var isState = false

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ConceptIconView(icon, size: 16, relativeTo: isState ? .body : .footnote).padding(.top, isState ? 2 : 1)
            Text(verbatim: words).type(isState ? .body : .caption, weight: isState ? .semibold : .bold)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, Space.s1)
        .accessibilityElement(children: .combine)
        .saysOnAppear(words)
    }
}

#if DEBUG
#Preview("ReportSheet") {
    Color.clear.sheet(isPresented: .constant(true)) {
        ReportSheet(
            target: ReportTarget(type: "account", did: "did:plc:mira", handle: "miraokafor.bsky.social", name: "Mira Okafor")) {}
    }
    .appEnvironment(.preview())
}
#endif
