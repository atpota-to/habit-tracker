// Invite friends (docs/ios/port/13-screens-social-you.md §14.2;
// `src/screens/settings/Invites.jsx`): the link that carries your handle, how
// many joined through it, and what each step earns.

import SwiftUI
import TrackerKit

struct InvitesView: View {
    @Environment(\.social) private var social
    @Environment(\.locale) private var locale
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        ScreenScaffold("Invite friends", isRoot: false) {
            if let social { Invites(model: InvitesViewModel(social, sync: sync, locale: locale)) }
        }
        .environment(\.pageColumn, SettingsMeasure.column)
    }
}

private struct Invites: View {
    @State private var model: InvitesViewModel

    init(model: InvitesViewModel) { _model = State(initialValue: model) }

    var body: some View {
        let ladder = model.ladder
        VStack(alignment: .leading, spacing: Space.s6) {
            YourLink()
            Joined(model: model, reading: model.reading(ladder))
            Ladder(ladder: ladder)
            PrivacyNote(kind: .public) { Text(verbatim: Referrals.invitesPublic) }.padding(.horizontal, 6)
        }
        .onAppear { model.stats.start() }
        .onDisappear { model.stats.stop() }
    }
}

/// Nothing in a build with no web app for the link to open (C-35).
private struct YourLink: View {
    @Environment(AuthSession.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.services) private var services

    var body: some View {
        if let config = services?.config, let session = auth.session {
            let share = ShareActions(config: config, toasts: toasts)
            if share.isAvailable, let link = share.inviteLink(session) {
                let payload = ShareText.referralInvitePayload(
                    session: ShareSession(did: session.did, handle: session.handle), links: AppLinks(origin: config.webAppURL?.absoluteString))
                let handle = (session.handle ?? "").trimmingPrefix("@")
                SectionBlock(title: "Your link") {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionLine(
                            (handle.isEmpty ? "It carries your account, " : "It carries your handle, @\(handle), ")
                                + "so anyone who signs up through it can say you invited them.")
                        SectionActions {
                            ShareLink(item: link, subject: Text("Track with me"), message: (payload?.message).map { Text(verbatim: $0) }) {
                                Text("Share your link")
                            }
                            .buttonStyle(.concept(.primary, size: .sm, icon: .share))
                            Button("Post the invite on Bluesky") {
                                if let payload { router.overlays.openCompose(payload) }
                            }
                            .buttonStyle(.concept(.secondary, size: .sm))
                            .disabled(payload == nil)
                        }
                    }
                }
                .settingsPanel(foot: Space.s4)
            }
        }
    }
}

private struct Joined: View {
    let model: InvitesViewModel
    let reading: InvitesViewModel.Reading
    /// The figure, or the line said in its place: where VoiceOver goes when a
    /// Count again has taken its button away.
    @AccessibilityFocusState private var isAtReading: Bool

    var body: some View {
        let offersCount = model.offersCount(reading)
        SectionBlock(title: "Joined through your link") {
            VStack(alignment: .leading, spacing: 0) {
                switch reading {
                case .counting:
                    LoadingRegion(label: "Counting who joined through your link") {
                        SkeletonBlock(width: .share(0.6), height: 14).frame(minHeight: 20)
                    }
                    .padding(EdgeInsets(top: Space.s1, leading: 6, bottom: 0, trailing: 6))
                case .failed(let words):
                    // Ink with the alert icon, never red (spec §10.5).
                    HStack(alignment: .top, spacing: Space.s2) {
                        ConceptIconView(.alert, size: 18, relativeTo: .subheadline).padding(.top, 1)
                        Text(verbatim: words).type(.secondary, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(Palette.ink)
                    .padding(EdgeInsets(top: Space.s1, leading: 6, bottom: 0, trailing: 6))
                    .accessibilityElement(children: .combine)
                    .saysOnAppear(words)
                    // A second failure is said again.
                    .id(model.stats.settled)
                case .figure(let figure, let noun, let xp):
                    HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                        Text(verbatim: figure).type(.title).foregroundStyle(Palette.ink)
                        Text(verbatim: noun).type(.row).foregroundStyle(Palette.ink2)
                    }
                    .padding(EdgeInsets(top: Space.s1, leading: 6, bottom: 0, trailing: 6))
                    .accessibilityElement(children: .combine)
                    .accessibilityFocused($isAtReading)
                    SectionLine(xp)
                case .line(let words): SectionLine(words).accessibilityFocused($isAtReading)
                }
                // One button in one place, so a failed count that comes back
                // hedged keeps it, and VoiceOver on it.
                if offersCount {
                    SectionActions {
                        Button("Count again") { model.countAgain() }
                            .buttonStyle(.concept(.secondary, size: .sm, busy: model.isCounting, busyLabel: "Counting"))
                    }
                }
            }
        }
        .settingsPanel(foot: Space.s4)
        .onChange(of: model.isCounting) { was, isCounting in
            if was, !isCounting, !offersCount { isAtReading = true }
        }
    }
}

private struct Ladder: View {
    let ladder: InvitesModel

    var body: some View {
        SectionBlock(title: "What it earns") {
            VStack(alignment: .leading, spacing: 0) {
                if let next = ladder.next, let progress = ladder.progress {
                    ConceptCard(tone: .sunken) {
                        VStack(alignment: .leading, spacing: Space.s2) {
                            Text(verbatim: next.words).type(.row, weight: .heavy).foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            ProgressBar(value: Double(progress.value), max: Double(progress.max), tone: .ink, label: next.words, valueText: progress.words)
                        }
                        // The bar is named by the words over it, so the two are
                        // one thing, and they are said once.
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: next.words))
                        .accessibilityValue(Text(verbatim: progress.words))
                    }
                    .padding(.top, Space.s2)
                }
                ConceptList(label: "What invites earn") {
                    ForEach(ladder.steps) { step in
                        // A step's title is no heavier for its subtitle, as a
                        // setting's isn't.
                        ListRow(
                            title: step.people, subtitle: step.words, value: step.reached ? "Reached" : nil, size: .lg,
                            current: step.current, density: .setting
                        ) {
                            if let badge = step.badge {
                                BadgeIcon(badge.id, locked: !step.reached)
                            } else {
                                RankMark(isReached: step.reached)
                            }
                        }
                    }
                }
                .padding(.top, Space.s2)
                SectionLine(ladder.xpWords)
            }
        }
        .settingsPanel(foot: Space.s4)
    }
}

/// A step that earns a rank alone (Champion): a badge's circle with a trophy.
private struct RankMark: View {
    let isReached: Bool

    var body: some View {
        ConceptIconView(.trophy, size: 17, scales: false)
            .foregroundStyle(isReached ? Palette.ink : Palette.dim)
            .frame(width: 34, height: 34)
            .background(isReached ? Palette.fillOn : Palette.avatar, in: .circle)
            .accessibilityHidden(true)
    }
}
