// The screen while the session or the first load resolves
// (docs/ios/port/11-screens-home-checkin.md §2.1; `src/app/BootScreen.jsx`):
// skeleton blocks in the layout of the page that is coming, inside the shell's
// chrome once someone is known to be in the app, or alone. A flow boots as the
// flow, and its way out works already.
//
// Signed in, offline and with nothing on this device, the first load can't
// run: it says so rather than drawing blocks that never fill.

import SwiftUI
import TrackerKit

struct BootView: View {
    var shape: BootShape = .neutral
    var offline = false
    @Environment(SyncStatus.self) private var sync

    static let label = "Loading your trackers"
    static let offlineTitle = "You’re offline"
    static let offlineText = "Your trackers load as soon as you’re back online."

    var body: some View {
        if offline {
            // The title says offline already, so the sync words come only for
            // changes still to send.
            ScreenScaffold(Self.offlineTitle, description: Self.offlineText, saysSync: sync.pending > 0) { EmptyView() }
        } else {
            switch shape {
            case .home: BootScroll { HomeBoot() }
            case .trackers: BootScroll { TrackersBoot() }
            case .board: BootScroll { BoardBoot() }
            case .friends: BootScroll { FriendsBoot() }
            case .you: BootScroll { YouBoot() }
            case .profile: BootScroll { ProfileBoot() }
            case .record: BootScroll { RecordBoot() }
            case .area: BootScroll { AreaBoot() }
            case .sub: BootScroll { SubBoot() }
            case .checkin: CheckinBoot()
            case .form: FormBoot()
            case .summary: SummaryBoot()
            case .firstRun: FirstRunBoot()
            case .neutral: Palette.page.ignoresSafeArea().loading()
            }
        }
    }
}

extension View {
    /// Stands for a page that is loading: VoiceOver hears the one line, and
    /// none of the blocks.
    func loading(_ words: String = BootView.label) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: words))
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// A place's shape, where its page scrolls.
private struct BootScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.layoutMode) private var layout

    var body: some View {
        ScrollView { content.frame(maxWidth: .infinity, alignment: .leading) }
            .scrollDisabled(true)
            .background(layout == .phone ? Palette.page : Palette.canvas)
            .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: The flows

/// A check-in: its dark page, the bar, and the card's place.
private struct CheckinBoot: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        FocusScreen("Check-in", surface: .checkin,
                    exit: FocusExit("Leave", accessibilityLabel: "Leave the check-in") { router.leaveBoot(to: Paths.homePath) }) {
            Group {
                if layout == .phone {
                    // The card's own size, so it doesn't grow when it lands: the
                    // next one's edge shows 16 points under it.
                    card.padding(EdgeInsets(top: 10, leading: 12, bottom: 28, trailing: 12))
                } else {
                    card.frame(maxWidth: 640, maxHeight: 560).padding(.top, 60).padding(.bottom, 36)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .loading()
        }
    }

    private var card: some View { RoundedRectangle.rounded(Radius.checkinCard).fill(Palette.checkinRaised) }
}

/// New tracker, a new challenge, a new group: a title over rows.
private struct FormBoot: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        FocusScreen("Loading", exit: FocusExit("Cancel") { router.leaveBoot(to: nil) }) {
            FocusColumn {
                VStack(alignment: .leading, spacing: Space.s4) {
                    BootBlock(share: 0.55, height: 34, radius: 10)
                    ForEach(0..<4, id: \.self) { _ in SkeletonRow() }
                }
                .loading()
            }
        }
    }
}

/// A check-in's summary: its light page, and Done where Done is.
private struct SummaryBoot: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        FocusScreen("Check-in summary", exit: nil) {
            VStack(alignment: .leading, spacing: Space.s3) {
                BootBlock(width: 150, height: 14)
                BootBlock(width: 240, height: 38)
                ForEach(0..<3, id: \.self) { _ in SkeletonRow(subtitle: false) }
                Spacer(minLength: 0)
            }
            .loading()
            .padding(.horizontal, 6 + Space.gutter)
            .padding(.top, layout == .phone ? Space.s8 : Space.s8 + Space.s10)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button("Done") { router.leaveBoot(to: Paths.homePath) }
                    .buttonStyle(.concept(.primary, full: true))
                    .keyboardShortcut(.cancelAction)
                    .frame(maxWidth: 560 - 2 * Space.gutter)
                    .padding(EdgeInsets(top: 12, leading: Space.gutter, bottom: Space.s6, trailing: Space.gutter))
            }
        }
    }
}

/// First run's first step: its title, its line and the ideas.
private struct FirstRunBoot: View {
    @Environment(\.layoutMode) private var layout
    private static let chips: [CGFloat] = [82, 68, 62, 80, 62, 106, 92, 64, 74, 74, 92]

    var body: some View {
        let blocks = VStack(alignment: .leading, spacing: layout == .phone ? 18 : Space.s5) {
            VStack(alignment: .leading, spacing: Space.s2) {
                BootBlock(share: 0.8, height: 32, radius: 10)
                BootBlock(share: 0.55, height: 32, radius: 10)
                BootBlock(share: 0.85, height: 14)
            }
            BootWrap(spacing: Space.s2) {
                ForEach(Array(Self.chips.enumerated()), id: \.offset) { BootBlock(width: $1, height: 44, radius: Radius.chip) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .loading()
        ScrollView {
            if layout == .phone {
                blocks.padding(EdgeInsets(top: 10 + Size.target + 18, leading: Space.gutter, bottom: Space.s8, trailing: Space.gutter))
            } else {
                blocks
                    .padding(EdgeInsets(top: Space.s10, leading: Space.s10, bottom: Space.s8, trailing: Space.s10))
                    .background(Palette.surface, in: .rounded(Radius.cardLarge))
                    .innerRing(Palette.fill2, in: .rounded(Radius.cardLarge))
                    .frame(maxWidth: 640 + 2 * Space.s10)
                    .padding(.horizontal, Space.s8)
                    .padding(.top, Size.target + Space.s5 + Space.s12)
                    .frame(maxWidth: .infinity)
            }
        }
        .scrollDisabled(true)
        .background(layout == .phone ? Palette.page : Palette.canvas)
    }
}
