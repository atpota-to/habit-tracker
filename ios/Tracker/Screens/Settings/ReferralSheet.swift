// An invite you haven't answered (docs/ios/port/13-screens-social-you.md
// §14.3; `src/screens/settings/ReferralSheet.jsx`), asked the same way
// wherever it is asked: first run's card, and the sheet behind "You were
// invited". `ReferralInviteModel` has the inviter's name and the answer.

import SwiftUI
import TrackerKit

private enum ReferralCopy {
    static let credit = "Say yes and they get the credit for bringing you here."
    static let yes = "Yes, they did"
    static let no = "No thanks"
    static let saving = "Saving"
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

private struct ReferralText: View {
    let words: String

    var body: some View {
        Text(verbatim: words).type(.secondary, weight: .medium).foregroundStyle(Palette.ink2).fixedSize(horizontal: false, vertical: true)
    }
}

/// First run's card: the question, then only the answer, where the question
/// was.
struct ReferralPromptCard: View {
    let invite: ReferralInviteModel
    /// What Yes writes, which the step says under the card: VoiceOver hears it
    /// as the button's hint.
    var publicNote: String?

    var body: some View {
        if invite.referrer != nil {
            ConceptCard {
                VStack(alignment: .leading, spacing: Space.s3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: Referrals.inviteQuestion(invite.name)).type(.buttonSm).foregroundStyle(Palette.ink).heading(2)
                        if let handle = invite.handle {
                            Text(verbatim: HandleBreaks.text(handle)).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                                .accessibilityLabel(Text(verbatim: handle))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if invite.answer == nil {
                        ReferralText(words: ReferralCopy.credit)
                        FollowBox(invite: invite)
                        FlowLayout {
                            Button(ReferralCopy.yes) { Task { await invite.yes() } }
                                .buttonStyle(.concept(.secondary, size: .sm, busy: invite.isBusy, busyLabel: ReferralCopy.saving))
                                .accessibilityHint(Text(verbatim: publicNote ?? ""))
                            Button(ReferralCopy.no) { invite.no() }
                                .buttonStyle(.concept(.text, size: .sm))
                                .disabled(invite.isBusy)
                        }
                    }
                    let said = invite.words.isEmpty ? invite.error : invite.words
                    if !said.isEmpty { ReferralText(words: said).saysOnAppear(said) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: Referrals.inviteQuestion(invite.name)))
            .onAppear { invite.start() }
            .onDisappear { invite.stop() }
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
            title: Referrals.inviteQuestion(invite.name), description: invite.handle ?? ReferralCopy.credit, closeDisabled: invite.isBusy
        ) {
            VStack(alignment: .leading, spacing: Space.s3) {
                if invite.handle != nil { ReferralText(words: ReferralCopy.credit) }
                FollowBox(invite: invite)
                PrivacyNote(kind: .public) { Text(verbatim: Referrals.invitePublic) }
                if !invite.error.isEmpty { ReferralText(words: invite.error).saysOnAppear(invite.error) }
            }
            .padding(.horizontal, 6)
        } footer: {
            Button(ReferralCopy.no) { answered(invite.no()) }
                .buttonStyle(.concept(.secondary))
                .disabled(invite.isBusy)
            Button(ReferralCopy.yes) { Task { answered(await invite.yes()) } }
                .buttonStyle(.concept(.primary, full: true, busy: invite.isBusy, busyLabel: ReferralCopy.saving))
                .accessibilityHint(Text(verbatim: Referrals.invitePublic))
        }
        .onAppear { invite.start() }
    }

    private func answered(_ said: ReferralInviteModel.Said?) {
        guard let said, said.answer != nil else { return }
        toasts.push(said.words, ttl: .milliseconds(4000))
        dismiss()
        onAnswered()
    }
}
