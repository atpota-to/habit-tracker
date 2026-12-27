// An invite you haven't answered, asked the same way wherever it is asked
// (docs/ios/port/11-screens-home-checkin.md §9.2, 13-screens-social-you.md §14;
// `src/screens/settings/ReferralSheet.jsx`). `ReferralInviteModel` has the
// inviter's name, the yes, no and follow, and the answer kept for the session.
//
// `ReferralPromptCard` is first run's card. The step's own privacy sentence
// says that a yes is a public record, so the card says nothing of it.
// `ReferralSheet` is behind Settings' "You were invited", and says it itself.

import SwiftUI
import TrackerKit

struct ReferralPromptCard: View {
    @Bindable var invite: ReferralInviteModel

    var body: some View {
        let title = Referrals.inviteQuestion(invite.name)
        ConceptCard {
            VStack(alignment: .leading, spacing: Space.s3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).type(.buttonSm, line: 24).heading(2)
                    if let handle = invite.handle {
                        Text(verbatim: HandleBreaks.text(handle)).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                            .accessibilityLabel(Text(verbatim: handle))
                    }
                }
                if invite.answer == nil { question }
                if !said.isEmpty { line(said) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
        .onChange(of: said) { _, words in
            // The answer, or why a yes couldn't be saved with the question
            // still there.
            if !words.isEmpty { AccessibilityNotification.Announcement(words).post() }
        }
    }

    private var said: String { invite.words.isEmpty ? invite.error : invite.words }

    @ViewBuilder private var question: some View {
        line(Self.credit)
        FollowBox(invite: invite)
        FlowLayout(spacing: Space.s2) {
            Button("Yes, they did") { Task { await invite.yes() } }
                .buttonStyle(.concept(.secondary, size: .sm, busy: invite.isBusy, busyLabel: "Saving"))
            Button("No thanks") { invite.no() }
                .buttonStyle(.concept(.text, size: .sm))
                .disabled(invite.isBusy)
        }
    }

    static let credit = "Say yes and they get the credit for bringing you here."

    private func line(_ words: String) -> some View {
        Text(verbatim: words).type(.secondary, weight: .medium).foregroundStyle(Palette.ink2)
    }
}

/// "Also follow them", where there is someone to follow.
private struct FollowBox: View {
    @Bindable var invite: ReferralInviteModel

    var body: some View {
        if invite.canFollow {
            Toggle(isOn: $invite.follow) { CheckboxLabel("Also follow them") }
                .toggleStyle(.conceptCheckbox)
                .disabled(invite.isBusy)
        }
    }
}

/// The same question behind the Settings row. An answer closes it; a yes that
/// couldn't be saved is no answer, so it stays and says why.
struct ReferralSheet: View {
    let invite: ReferralInviteModel
    /// It was answered, so the row that opened it has gone.
    let onAnswered: () -> Void
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetScaffold(
            title: Referrals.inviteQuestion(invite.name), description: invite.handle ?? ReferralPromptCard.credit,
            closeDisabled: invite.isBusy
        ) {
            VStack(alignment: .leading, spacing: Space.s3) {
                if invite.handle != nil { line(ReferralPromptCard.credit) }
                FollowBox(invite: invite)
                PrivacyNote(kind: .public) { Text(verbatim: Referrals.invitePublic) }
                if !invite.error.isEmpty { line(invite.error).saysOnAppear(invite.error) }
            }
            .padding(.horizontal, 6)
        } footer: {
            Button("No thanks") { answered(invite.no()) }
                .buttonStyle(.concept(.secondary))
                .disabled(invite.isBusy)
            Button("Yes, they did") { Task { answered(await invite.yes()) } }
                .buttonStyle(.concept(.primary, full: true, busy: invite.isBusy, busyLabel: "Saving"))
                .accessibilityHint(Text(verbatim: Referrals.invitePublic))
        }
        .onAppear { invite.start() }
    }

    private func line(_ words: String) -> some View {
        Text(verbatim: words).type(.secondary, weight: .medium).foregroundStyle(Palette.ink2).fixedSize(horizontal: false, vertical: true)
    }

    private func answered(_ said: ReferralInviteModel.Said?) {
        guard let said, said.answer != nil else { return }
        toasts.push(said.words, ttl: .milliseconds(4000))
        dismiss()
        onAnswered()
    }
}
