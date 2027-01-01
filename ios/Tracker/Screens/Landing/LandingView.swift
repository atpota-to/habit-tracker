// The landing: what a stranger sees first (docs/ios/port/
// 11-screens-home-checkin.md §10; `src/screens/landing/Landing.jsx`). The app
// explains itself by showing itself: one board, its headline the first cell,
// then a sample week's tiles drawn as the app draws a real one, and a
// challenge's standings. Under it, what else it does (`FeaturesView`), then how
// your data works. Nothing on the board opens; the way in is at the foot of a
// phone, and on iPad at the top and in the headline's cell.
//
// Six of the tiles take a press (`LandingPlayRules`, 00 C-310): tonight's
// check-in is still to come in the sample, so a press answers it, and
// Reading's clock is running when the page opens. The presses are this
// view's state and nothing else: nothing is saved or sent, and the next
// launch starts the evening again.

import SwiftUI
import TrackerKit

struct LandingView: View {
    /// Where a sign-in started here returns to.
    let from: String
    /// False over a page a link opened: the system's Back goes to that page.
    let isRoot: Bool
    @State private var weeks = LandingWeeks()
    /// What the visitor has pressed. The reading clock goes by the real
    /// clock, whatever moment the sample is drawn at.
    @State private var play = LandingPlayRules.start(Date())
    @State private var opened = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AuthSession.self) private var auth
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                top
                PageBody {
                    VStack(alignment: .leading, spacing: layout == .phone ? Space.s10 : Space.s14) {
                        let error = AuthWords.signInErrorWords(auth.authError)
                        if !error.isEmpty { AuthAlert(error) }
                        sampleWeek
                        featuresSection
                        dataSection
                        if let config = services?.config { LegalLinks(config: config).landingInset() }
                    }
                }
                .padding(.top, layout == .phone ? Space.s5 : Space.s6)
                .padding(.bottom, layout == .phone ? Space.s10 : Space.s16)
            }
            .foregroundStyle(Palette.ink)
        }
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .sceneTitle("Track anything in your life")
        .scrollFoot(isShown: layout == .phone) { PublicBar() }
        .modifier(LandingBar(isRoot: isRoot))
    }

    // MARK: The top

    @ViewBuilder private var top: some View {
        if layout == .phone {
            BrandMark().frame(minHeight: Size.target).padding(.top, Space.s4).padding(.horizontal, Space.gutterTitle)
        } else {
            PageBody {
                HStack(spacing: Space.s4) {
                    BrandMark().frame(minHeight: Size.target)
                    Spacer(minLength: 0)
                    WayIn(place: .header)
                }
            }
            .padding(.top, Space.s6)
        }
    }

    // MARK: The board

    private var columns: Int {
        switch (layout, textSize.isAccessibilitySize) {
        case (.phone, true): 1
        case (.phone, false), (.desktop, true): 2
        case (.desktop, false): 4
        }
    }

    private var sampleWeek: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            // Each second while the clock runs; else each minute, for the week's turn.
            TimelineView(.periodic(from: opened, by: play.clock.since == nil ? 60 : 1)) { tick in
                let week = weeks.week(clock)
                board(week, LandingPlayRules.played(week, play, now: tick.date, cal: clock.cal, locale: clock.locale,
                                                    viewer: LandingSampleTile.viewer(clock.locale)))
            }
            sampleLine.landingInset()
        }
    }

    /// One press: the sample logs it and the board draws it again. What
    /// changed is said for a reader who can't see the tile move.
    private func press(_ key: String, in week: LandingScreen) {
        let pressed = LandingPlayRules.pressed(week, play, key, now: Date(), cal: clock.cal, locale: clock.locale,
                                               viewer: LandingSampleTile.viewer(clock.locale))
        guard pressed.play != play else { return }
        withAnimation(Motion.step.unless(reduceMotion)) { play = pressed.play }
        if !pressed.said.isEmpty { AccessibilityNotification.Announcement(pressed.said).post() }
    }

    private func board(_ week: LandingScreen, _ played: LandingPlayed) -> some View {
        // On iPad the challenge stands beside the last two; a phone stops at six.
        let tiles = layout == .phone ? Array(played.tiles.prefix(6)) : played.tiles
        let last = layout == .phone ? 0 : 2
        return LandingBoardLayout(columns: columns, leastColumn: layout == .phone ? 0 : 145, gap: layout == .phone ? 10 : 14,
                                  minRow: layout == .phone ? 0 : 164) {
            Headline().landingSpan(columns: 2, rows: layout == .phone ? 1 : 2)
            ForEach(tiles.dropLast(last)) { tile in LandingSampleTile(tile: tile) { press($0, in: week) } }
            LandingChallengeCard(challenge: played.challenge).landingSpan(columns: 2, rows: layout == .phone ? 1 : 2)
            ForEach(tiles.suffix(last)) { tile in LandingSampleTile(tile: tile) { press($0, in: week) } }
        }
    }

    private var sampleLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            LandingTag("Sample")
            Text(verbatim: "Someone’s week, on a Sunday evening. Press a tile to try it: nothing is saved.")
                .type(.caption, weight: .semibold)
                .foregroundStyle(Palette.dim)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Under the board

    private func sectionTitle(_ words: String) -> some View {
        Text(verbatim: words)
            .type(layout == .phone ? .sheetTitleWithIcon : .subtitle)
            .heading(2)
            .landingInset()
    }

    private var featuresSection: some View {
        VStack(alignment: .leading, spacing: layout == .phone ? Space.s4 : Space.s6) {
            sectionTitle(LandingFeatures.title)
            FeaturesView()
        }
    }

    /// On iPad the rows stand beside their heading.
    @ViewBuilder private var dataSection: some View {
        if layout == .desktop, !textSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: 14) {
                dataHead.padding(.top, Space.s5).padding(.trailing, Space.s8)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                DataLevelsView().frame(maxWidth: .infinity)
            }
        } else {
            VStack(alignment: .leading, spacing: Space.s4) {
                dataHead
                DataLevelsView()
            }
        }
    }

    private var dataHead: some View {
        VStack(alignment: .leading, spacing: layout == .phone ? Space.s3 : Space.s4) {
            sectionTitle("How your data works")
            Text(verbatim: "Your account lives on a host you choose: Bluesky runs one, so do others, and you can run your own. "
                + "Every tracker and every entry is a record in that account, readable by any app in the Atmosphere, "
                + "and it moves with you if you change hosts.")
                .type(.body, weight: .medium)
                .foregroundStyle(Palette.ink2)
                .frame(maxWidth: 531, alignment: .leading)
                .landingInset()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The week on show, made again only when another begins.
@MainActor private final class LandingWeeks {
    private var shown: LandingScreen?

    func week(_ clock: any StoreClock) -> LandingScreen {
        let now = clock.now(), cal = clock.cal
        if let shown, shown.moment == LandingSample.moment(now, cal: cal) { return shown }
        let week = LandingModel.model(now: now, cal: cal, locale: clock.locale, viewer: LandingSampleTile.viewer(clock.locale))
        shown = week
        return week
    }
}

// MARK: - Its parts

/// The headline, the board's first cell, on the check-in's ink.
private struct Headline: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.s3) {
                BalancedLines {
                    Text(verbatim: AppInfo.tagline).type(layout == .phone ? .title : .hero)
                        .foregroundStyle(Palette.checkinInk)
                        .heading(1)
                        .pageTitle()
                    Text(verbatim: BalancedLines.stacked(AppInfo.tagline)).type(layout == .phone ? .title : .hero).hidden()
                }
                secondLine
            }
            Spacer(minLength: layout == .phone ? Space.s6 : Space.s8)
            VStack(alignment: .leading, spacing: layout == .phone ? Space.s3 : Space.s4) {
                if layout == .desktop { WayIn(place: .headline) }
                Text(verbatim: "Sign in with Bluesky, or any Atmosphere account.").type(.caption, weight: .semibold)
                    .foregroundStyle(Palette.checkinDim)
            }
        }
        .fixedSize(horizontal: false, vertical: layout == .phone)
        .padding(.horizontal, layout == .phone ? 22 : Space.s8)
        .padding(.top, layout == .phone ? Space.s6 : Space.s8)
        .padding(.bottom, layout == .phone ? Space.s6 : 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.checkin, in: .rounded(layout == .phone ? Radius.hero : Radius.heroDesk))
        .surfaceTone(.checkin)
        // What the cells after this one are, for a screen reader.
        .overlay(alignment: .bottom) {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: "A sample week"))
                .heading(2)
        }
        // Read whole before the cells beside it, whose tops are level with its own.
        .accessibilityElement(children: .contain)
    }

    /// Whose the data is: on one line, or a sentence on each.
    private var secondLine: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: LandingFeatures.heroLines.joined(separator: " ")).lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(LandingFeatures.heroLines, id: \.self) { Text(verbatim: $0) }
            }
        }
        .type(layout == .phone ? .row : .section, weight: .bold, face: .display)
        .foregroundStyle(Palette.checkinDim)
        .accessibilityElement(children: .combine)
    }
}

/// Create an account and Sign in, on iPad. A phone's are at its foot. In a
/// narrow window's headline each has a line of its own.
private struct WayIn: View {
    enum Place { case header, headline }
    let place: Place
    @Environment(AppRouter.self) private var router

    var body: some View {
        FlowLayout(spacing: Space.s2) {
            Button("Create an account") { router.openCreateAccount() }
                .buttonStyle(.concept(place == .header ? .text : .secondary, size: place == .header ? .sm : .lg))
            Button("Sign in") { router.openSignIn() }
                .buttonStyle(.concept(place == .header ? .outline : .onDark, size: place == .header ? .sm : .lg))
        }
    }
}

private struct LandingChallengeCard: View {
    let challenge: LandingChallenge

    var body: some View {
        ConceptCard(title: challenge.name, headingLevel: 3, meta: challenge.meta) {
            Standings(rows: rows, color: challenge.color, unit: challenge.unit,
                      label: "\(challenge.name) standings")
            Spacer(minLength: Space.s3)
            Text(verbatim: challenge.line).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                .contentTransition(.opacity)
                .padding(.horizontal, 6)
        }
    }

    private var rows: [Standings.Row] {
        challenge.rows.map {
            .init(id: $0.id, rank: $0.rank, name: $0.name, initials: $0.initials, value: $0.value, fraction: $0.fraction, isYou: $0.you)
        }
    }
}

/// The landing has no bar of its own; over a page a link opened it has the
/// system's, whose Back goes there.
private struct LandingBar: ViewModifier {
    let isRoot: Bool

    func body(content: Content) -> some View {
        if isRoot {
            content.toolbar(.hidden, for: .navigationBar).startsUnderWindowControls(Space.s4)
        } else {
            content.navigationBarTitleDisplayMode(.inline).toolbar {
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
            }
        }
    }
}
