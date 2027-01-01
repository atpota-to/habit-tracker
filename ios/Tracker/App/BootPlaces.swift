// The boot screen's shape for each place (docs/ios/port/11-screens-home-checkin.md
// §2.1; `src/app/BootPlaces.jsx`): the page's own layout with skeleton blocks
// where its data goes, so that when the account lands the words fill in and
// little moves. A title that needs no data is drawn as itself.

import SwiftUI
import TrackerKit

// Words of different lengths, so a list reads as names and readings rather
// than a column of equal bars.
private let names: [CGFloat] = [74, 92, 64, 58, 88, 104, 70]
private let readings: [CGFloat] = [96, 72, 150, 128, 140, 104, 84]
private let values: [CGFloat] = [24, 36, 108, 120, 40, 52, 44, 84]

private func pick(_ list: [CGFloat], _ i: Int) -> CGFloat { list[i % list.count] }

// MARK: The parts

/// One block, with a faint sweep across it.
struct BootBlock: View {
    /// Points; nil fills the line.
    var width: CGFloat?
    /// A share of the line, in place of a width.
    var share: CGFloat?
    var height: CGFloat
    var radius: CGFloat = Radius.skeleton
    @Environment(\.surfaceTone) private var surface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let share {
            Color.clear.frame(height: height).frame(maxWidth: .infinity)
                .overlay(alignment: .leading) {
                    GeometryReader { line in block.frame(width: line.size.width * share, height: height) }
                }
        } else {
            block.frame(width: width, height: height).frame(maxWidth: width == nil ? .infinity : nil)
        }
    }

    private var block: some View {
        RoundedRectangle.rounded(radius)
            .fill(surface == .checkin ? Palette.checkinChip : Palette.fill2)
            .overlay { if !reduceMotion { Sweep(ink: surface == .checkin ? Palette.checkinInk : Palette.ink) } }
            .clipShape(.rounded(radius))
    }

    private struct Sweep: View {
        let ink: Color

        var body: some View {
            GeometryReader { block in
                LinearGradient(colors: [ink.opacity(0), ink.opacity(0.06), ink.opacity(0)], startPoint: .leading, endPoint: .trailing)
                    .phaseAnimator([false, true]) { band, isAcross in
                        band.offset(x: isAcross ? block.size.width : -block.size.width)
                    } animation: { isAcross in
                        isAcross ? .easeInOut(duration: 1.4) : .linear(duration: 0)
                    }
            }
            .allowsHitTesting(false)
        }
    }
}

private struct BootPill: View {
    let width: CGFloat
    var height: CGFloat = Size.target

    var body: some View { BootBlock(width: width, height: height, radius: height / 2) }
}

private struct BootDot: View {
    let size: CGFloat

    var body: some View { BootBlock(width: size, height: size, radius: size / 2) }
}

/// Chips on lines, each line as full as it gets.
nonisolated struct BootWrap: Layout {
    var spacing: CGFloat

    private func places(_ subviews: Subviews, in width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
        }
        return (points, y + line)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return CGSize(width: width.isFinite ? width : 0, height: places(subviews, in: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, point) in zip(subviews, places(subviews, in: bounds.width).points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }
}

/// A section's heading, and the quieter words at its end.
private struct SectionHeadShape: View {
    var width: CGFloat = 130
    var end: CGFloat = 0
    var minHeight: CGFloat = Size.target

    var body: some View {
        HStack(spacing: Space.s3) {
            BootBlock(width: width, height: 18)
            Spacer(minLength: 0)
            if end > 0 { BootBlock(width: end, height: 13) }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: minHeight)
    }
}

/// A tracker's row: the glyph's tile, the name and its reading, the one-tap button.
private struct TrackerRowShape: View {
    let i: Int

    var body: some View {
        HStack(spacing: Space.s3) {
            BootBlock(width: 36, height: 36, radius: Radius.trackerRowIcon)
            VStack(alignment: .leading, spacing: 7) {
                BootBlock(width: pick(names, i), height: 15)
                BootBlock(width: pick(readings, i), height: 12)
            }
            Spacer(minLength: 0)
            BootPill(width: 64)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 6)
        .frame(minHeight: Size.trackerRowH)
    }
}

/// A row with its value at the end.
private struct ValueRowShape: View {
    let i: Int
    var tile: CGFloat = 0
    var pad: CGFloat = 6

    var body: some View {
        HStack(spacing: Space.s3) {
            if tile > 0 { BootBlock(width: tile, height: tile, radius: 10) }
            BootBlock(width: pick(names, i) + (tile > 0 ? 0 : 40), height: 15)
            Spacer(minLength: 0)
            BootBlock(width: pick(values, i + 2), height: 13)
        }
        .padding(.horizontal, pad)
        .frame(minHeight: Size.rowHMin)
    }
}

/// Rows with a line under each but the last.
private struct RowsShape<Row: View>: View {
    let count: Int
    @ViewBuilder let row: (Int) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                if i < count - 1 { row(i).hairline() } else { row(i) }
            }
        }
    }
}

/// A segmented switch with the place's own choice raised.
private struct SwitchShape: View {
    let count: Int
    let at: Int
    /// A segment's width, for a switch as wide as its words.
    var segment: CGFloat?
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone
        HStack(spacing: Space.s1) {
            ForEach(0..<count, id: \.self) { i in
                Color.clear.background {
                    if i == at {
                        Color.clear.raised(in: .rounded(isPhone ? Radius.chip : Radius.segment))
                    }
                }
            }
        }
        .padding(Space.s1)
        .frame(width: segment.map { $0 * CGFloat(count) + 8 }, height: Size.fieldH)
        .background(isPhone ? Palette.fill : Palette.fill2, in: .rounded(isPhone ? Radius.pick : Radius.field))
    }
}

/// A card's head: its heading, and a link at the end.
private struct CardHeadShape: View {
    let width: CGFloat
    let end: CGFloat

    var body: some View {
        HStack(spacing: Space.s3) {
            BootBlock(width: width, height: 18)
            Spacer(minLength: 0)
            BootBlock(width: end, height: 13)
        }
        .frame(minHeight: 24)
        .padding(.bottom, 14)
    }
}

/// A tile: the label's tint stands in as the neutral fill.
private struct TileShape: View {
    let i: Int
    var isWide = false
    var figure: CGFloat = 34
    var minHeight: CGFloat?
    var pill: CGFloat?
    /// Someone else's tracker leads with its emoji on a chip.
    var chip = false
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone, least = minHeight ?? (isPhone ? (isWide ? 138 : 150) : 164)
        VStack(alignment: .leading, spacing: 10) {
            if chip { BootBlock(width: 40, height: 40, radius: Radius.segment) }
            BootBlock(width: pick(names, i), height: 15)
            BootBlock(width: pill != nil ? 84 : isWide ? 120 : 76, height: figure, radius: 10).padding(.top, Space.s1)
            BootBlock(width: pill != nil ? 72 : isWide ? 180 : 96, height: 12)
            if let pill { BootPill(width: pill) }
        }
        .padding(.vertical, Space.s4)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: least, alignment: .topLeading)
        .background(isPhone ? Palette.sunken : Palette.surface, in: .rounded(Radius.card))
        .innerRing(isPhone ? .clear : Palette.fill2, in: .rounded(Radius.card))
    }
}

/// The card an iPad's list or panel sits on.
private extension View {
    func deskCard(_ radius: CGFloat = Radius.card) -> some View {
        background(Palette.surface, in: .rounded(radius)).innerRing(Palette.fill2, in: .rounded(radius))
    }
}

// MARK: Home

struct HomeBoot: View {
    /// The week's wide columns, as `WeekLedgerCard` has them.
    @State private var isWeekWide = false
    @Environment(\.layoutMode) private var layout
    @Environment(\.keyboardHintsVisible) private var hints
    @Environment(\.storeClock) private var clock

    var body: some View {
        HomeFrame(now: clock.now()) {
            Group {
                if layout == .phone { phone } else { desk }
            }
            .loading()
        } actions: {
            BootPill(width: layout == .phone ? 73 : 150).accessibilityHidden(true)
            BootDot(size: 44).accessibilityHidden(true)
        }
    }

    private var phone: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero.padding(.top, 6)
            SectionHeadShape(width: 128).padding(.top, 12)
            RowsShape(count: 3) { ValueRowShape(i: $0, tile: 32) }
        }
    }

    private var desk: some View {
        PageColumns {
            MainColumn {
                deskHero
                week
            }
            VStack(alignment: .leading, spacing: 0) {
                CardHeadShape(width: 112, end: 52)
                ValueRowShape(i: 0, tile: 32, pad: 0).hairline()
                ValueRowShape(i: 3, tile: 32, pad: 0)
            }
            .padding(Space.s5)
            .deskCard()
        }
    }

    /// The ink card it will be, its blocks in the chip tone.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            heroHead(118, 100)
            VStack(alignment: .leading, spacing: 2) {
                BootBlock(width: 172, height: 42, radius: 12).padding(.vertical, 4)
                BootBlock(width: 130, height: 15).padding(.vertical, 3)
            }
            BootWrap(spacing: 6) { ForEach([84, 98, 80, 92], id: \.self) { BootPill(width: $0, height: 32) } }
            BootBlock(height: Size.startButton, radius: 20)
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 22)
        .surfaceTone(.checkin)
        .background(Palette.checkin, in: .rounded(Radius.hero))
    }

    private var deskHero: some View {
        VStack(alignment: .leading, spacing: 18) {
            heroHead(132, 112)
            HStack(alignment: .bottom, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    BootBlock(width: 220, height: 52, radius: 12).padding(.vertical, 5)
                    BootBlock(height: 16).frame(maxWidth: 330).padding(.vertical, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 12) {
                    BootBlock(width: 144, height: Size.startButton, radius: 20)
                    if hints { BootBlock(width: 84, height: 12).padding(.bottom, 3) }
                }
            }
            BootWrap(spacing: 8) { ForEach([76, 84, 78, 64, 88, 100], id: \.self) { BootPill(width: $0, height: 36) } }
        }
        .padding(EdgeInsets(top: 26, leading: 32, bottom: 28, trailing: 32))
        .surfaceTone(.checkin)
        .background(Palette.checkin, in: .rounded(Radius.heroDesk))
    }

    private func heroHead(_ width: CGFloat, _ end: CGFloat) -> some View {
        HStack(spacing: Space.s3) {
            BootBlock(width: width, height: 14)
            Spacer(minLength: 0)
            BootBlock(width: end, height: 13)
        }
        .frame(minHeight: 24)
    }

    /// The week: a name column, seven days, each row's summary.
    private var week: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardHeadShape(width: 96, end: 84)
            weekRow { Color.clear.frame(height: 11) } day: { BootBlock(height: 11).frame(maxWidth: 40) } end: { BootBlock(width: 64, height: 11) }
            BootBlock(width: 112, height: 12).padding(EdgeInsets(top: 24, leading: 4, bottom: 11, trailing: 0))
            VStack(spacing: 12) {
                ForEach(0..<5, id: \.self) { r in
                    weekRow {
                        HStack(spacing: 8) {
                            BootDot(size: Size.ledgerDot)
                            BootBlock(width: min(pick(names, r), 86), height: 14)
                        }
                        .padding(.horizontal, 4)
                    } day: {
                        BootBlock(height: Size.cell, radius: Radius.cell)
                    } end: {
                        BootBlock(width: min(pick(readings, r + 1) - 24, 100), height: 12)
                    }
                }
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= WeekLedgerCard.wideFrom } action: { isWeekWide = $0 }
        .padding(Space.s6)
        .deskCard()
    }

    private func weekRow(
        @ViewBuilder name: () -> some View, @ViewBuilder day: @escaping () -> some View, @ViewBuilder end: () -> some View
    ) -> some View {
        HStack(spacing: 6) {
            name().frame(width: isWeekWide ? 132 : 112, alignment: .leading)
            ForEach(0..<7, id: \.self) { _ in day().frame(maxWidth: .infinity) }
            end().frame(width: isWeekWide ? 118 : 100, alignment: .trailing)
        }
    }
}

extension EnvironmentValues {
    /// The clock the app reads the time from: the device's, or a fixture's that stands still.
    @Entry var storeClock: any StoreClock = SystemStoreClock()
}

// MARK: Trackers and the board

private struct TrackersHeadShape: View {
    let at: Int
    @Environment(\.layoutMode) private var layout

    var body: some View {
        TabRootHeader("Trackers", measure: at == 0 ? TrackersListView.measure : nil, wrapsActions: true) {
            Group {
                if layout == .phone {
                    BootDot(size: 44)
                    BootPill(width: 96)
                } else {
                    BootBlock(height: 44, radius: Radius.field).modifier(TrackersSearchWidth())
                    SwitchShape(count: 2, at: at, segment: 68)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

struct TrackersBoot: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone
        VStack(spacing: 0) {
            TrackersHeadShape(at: 0)
            PageBody {
                VStack(alignment: .leading, spacing: 0) {
                    if isPhone { SwitchShape(count: 2, at: 0) }
                    HStack(spacing: Space.s2) {
                        BootBlock(width: 78, height: 13)
                        Spacer(minLength: 0)
                        if isPhone { BootBlock(width: 150, height: 14) } else { BootBlock(width: 166, height: 40, radius: Radius.field) }
                    }
                    .frame(minHeight: Size.target)
                    .padding(isPhone ? EdgeInsets(top: 6, leading: 6, bottom: 0, trailing: 0) : EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                    let groups = VStack(alignment: .leading, spacing: 10) {
                        group(head: 150, meta: 92, rows: 0..<5)
                        group(head: 132, meta: 0, rows: 5..<7)
                    }
                    if isPhone {
                        groups.padding(.top, 2)
                    } else {
                        groups.padding(.vertical, Space.s3).padding(.horizontal, Space.s5).deskCard().padding(.top, Space.s2)
                    }
                }
                .loading()
                .frame(maxWidth: isPhone ? nil : 760, alignment: .leading)
            }
            .padding(.top, isPhone ? Space.s4 : Space.s5)
            .padding(.bottom, Space.s10)
        }
        .placePage("Trackers")
    }

    private func group(head: CGFloat, meta: CGFloat, rows: Range<Int>) -> some View {
        VStack(spacing: 0) {
            SectionHeadShape(width: head, end: meta, minHeight: 36)
            RowsShape(count: rows.count) { TrackerRowShape(i: rows.lowerBound + $0) }
        }
    }
}

struct BoardBoot: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone, spans = isPhone ? [1, 1, 2, 2, 1, 1] : [1, 1, 1, 1, 1, 1]
        VStack(spacing: 0) {
            TrackersHeadShape(at: 1)
            PageBody {
                VStack(alignment: .leading, spacing: 0) {
                    if isPhone { SwitchShape(count: 2, at: 1) }
                    HStack(spacing: isPhone ? Space.s2 : Space.s3) {
                        if isPhone {
                            BootBlock(width: 96, height: 16)
                            Spacer(minLength: 0)
                            BootBlock(width: 150, height: 14)
                        } else {
                            BootBlock(width: 166, height: 40, radius: Radius.field)
                            BootBlock(width: 146, height: 40, radius: Radius.field)
                            BootBlock(width: 96, height: 16)
                        }
                    }
                    .frame(minHeight: Size.target)
                    .padding(isPhone ? EdgeInsets(top: 6, leading: 6, bottom: 0, trailing: 0) : EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                    HStack(spacing: Space.s3) {
                        BootBlock(width: 150, height: 18)
                        BootBlock(width: 92, height: 13)
                    }
                    .frame(minHeight: 24)
                    .padding(EdgeInsets(top: Space.s3, leading: isPhone ? 6 : 10, bottom: 10, trailing: 0))
                    Board(label: "") {
                        ForEach(spans.indices, id: \.self) { i in TileShape(i: i, isWide: spans[i] == 2).boardSpan(spans[i]) }
                    }
                }
                .loading()
            }
            .padding(.top, isPhone ? Space.s4 : Space.s5)
            .padding(.bottom, Space.s10)
        }
        .placePage("Trackers", sceneTitle: "Board")
    }
}

// MARK: Friends

struct FriendsBoot: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        if layout == .phone {
            VStack(spacing: 0) {
                TabRootHeader("Friends") {
                    BootDot(size: 44).accessibilityHidden(true)
                    BootDot(size: 44).accessibilityHidden(true)
                }
                PageBody {
                    VStack(alignment: .leading, spacing: 0) {
                        SwitchShape(count: 3, at: 0)
                        SectionHeadShape(width: 200, end: 52).padding(.top, Space.s4)
                        HStack(spacing: 10) {
                            groupCard(120, 124, 78)
                            groupCard(110, 96, 92)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(EdgeInsets(top: 7, leading: 0, bottom: 5, trailing: 0))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        feed(10).padding(.top, Space.s6)
                    }
                    .loading()
                }
                .padding(.top, Space.s4)
            }
            .placePage("Friends")
        } else {
            PageBody {
                PageColumns {
                    MainColumn {
                        HStack(spacing: Space.s3) {
                            Text(verbatim: "Friends").type(.titleXL).heading(1).pageTitle()
                            Spacer(minLength: Space.s3)
                            BootBlock(height: 44, radius: Radius.field).frame(maxWidth: 328).accessibilityHidden(true)
                            BootDot(size: 44).accessibilityHidden(true)
                        }
                        SwitchShape(count: 3, at: 0, segment: 84).loading()
                        feed(14).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        CardHeadShape(width: 170, end: 52)
                        ValueRowShape(i: 1, tile: 32, pad: 0).hairline()
                        ValueRowShape(i: 4, tile: 32, pad: 0)
                    }
                    .padding(Space.s5)
                    .deskCard()
                    .accessibilityHidden(true)
                }
            }
            .padding(.top, Space.s8)
            .padding(.bottom, Space.s12)
            .placePage("Friends")
        }
    }

    private func groupCard(_ kicker: CGFloat, _ name: CGFloat, _ figure: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BootBlock(width: kicker, height: 10)
            BootBlock(width: name, height: 15)
            Spacer(minLength: 0)
            BootBlock(width: figure, height: 26, radius: 8)
        }
        .padding(.vertical, Space.s3)
        .padding(.horizontal, 14)
        .frame(width: 169, height: 108, alignment: .leading)
        .background(Palette.sunken, in: .rounded(Radius.choice))
    }

    private func feed(_ gap: CGFloat) -> some View {
        VStack(spacing: gap) {
            ForEach(0..<2, id: \.self) { i in
                VStack(alignment: .leading, spacing: Space.s3) {
                    HStack(spacing: 10) {
                        BootDot(size: 40)
                        VStack(alignment: .leading, spacing: 7) {
                            BootBlock(width: pick(names, i) + 40, height: 14)
                            BootBlock(width: pick(readings, i + 1), height: 12)
                        }
                    }
                    HStack(spacing: 6) { ForEach([96, 80, 72], id: \.self) { BootBlock(width: $0, height: 32, radius: 12) } }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(layout == .phone ? .clear : Palette.surface, in: .rounded(Radius.card))
                .innerRing(layout == .phone ? Palette.line : Palette.fill2, width: layout == .phone ? 1.5 : 1, in: .rounded(Radius.card))
            }
        }
    }
}

// MARK: You and someone's profile

struct YouBoot: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        if layout == .phone {
            VStack(alignment: .leading, spacing: 0) {
                head
                    .padding(EdgeInsets(top: Space.s3, leading: Space.gutterTitle, bottom: 0, trailing: Space.gutter))
                    .loading()
                SyncStatusView().padding(.leading, Space.gutterTitle).padding(.top, Space.s3)
                YouColumns(isPhone: true) {
                    progress
                    settings
                }
                .padding(EdgeInsets(top: 18, leading: Space.gutter, bottom: Space.s10, trailing: Space.gutter))
                .accessibilityHidden(true)
            }
            .placePage("You")
        } else {
            PageBody {
                VStack(alignment: .leading, spacing: Space.s8) {
                    head.loading()
                    YouColumns(isPhone: false) {
                        progress
                        settings
                            .padding(EdgeInsets(top: Space.s3, leading: Space.s5, bottom: Space.s5, trailing: Space.s5))
                            .deskCard(Radius.cardLarge)
                    }
                    .accessibilityHidden(true)
                }
            }
            .padding(.vertical, Space.s10)
            .placePage("You")
        }
    }

    private var head: some View {
        let isPhone = layout == .phone, gap: CGFloat = isPhone ? 14 : Space.s5
        return VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: gap) {
                BootDot(size: 60)
                VStack(alignment: .leading, spacing: 8) {
                    BootBlock(width: isPhone ? 170 : 240, height: isPhone ? 26 : 38, radius: 10)
                    BootBlock(width: isPhone ? 150 : 180, height: 14)
                }
                Spacer(minLength: 0)
                BootPill(width: 64)
            }
            BootBlock(width: 150, height: 14).padding(.leading, 60 + gap)
        }
    }

    private var progress: some View {
        let isPhone = layout == .phone
        return YouCards(isPhone: isPhone) {
            VStack(alignment: .leading, spacing: 10) {
                BootBlock(share: 0.55, height: 26)
                BootBlock(height: 8, radius: 4)
                BootBlock(share: 0.4, height: 13)
            }
            .padding(.vertical, Space.s4)
            .padding(.horizontal, isPhone ? 20 : 18)
            .frame(maxHeight: .infinity)
            .background(isPhone ? Palette.sunken : Palette.surface, in: .rounded(Radius.card))
            .innerRing(isPhone ? .clear : Palette.fill2, in: .rounded(Radius.card))
            HStack(spacing: Space.s3) {
                BootDot(size: 34)
                BootBlock(share: 0.3, height: 16)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 60, maxHeight: .infinity)
            .background(isPhone ? .clear : Palette.surface, in: .rounded(Radius.button))
            .innerRing(Palette.line, width: 1.5, in: .rounded(Radius.button))
        }
    }

    private var settings: some View {
        VStack(spacing: 0) {
            SectionHeadShape(width: 92, end: 84)
            RowsShape(count: layout == .phone ? 7 : 9) { ValueRowShape(i: $0 + 2) }
        }
    }
}

struct ProfileBoot: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone, out = isPhone ? Space.gutter - Space.gutterTitle : 0
        let page = VStack(alignment: .leading, spacing: 10) {
            BootDot(size: 76)
            BootBlock(width: isPhone ? 190 : 220, height: isPhone ? 30 : 36, radius: 10).padding(.top, 6)
            BootBlock(width: 160, height: 14)
            BootBlock(width: isPhone ? 250 : 280, height: 14)
            HStack(spacing: 14) {
                BootPill(width: 134, height: 28)
                BootBlock(width: 84, height: 14)
                BootBlock(width: 84, height: 14)
            }
            .padding(.top, 8)
            HStack(spacing: Space.s2) {
                BootBlock(height: Size.buttonHPanel, radius: Radius.button)
                BootDot(size: 48)
            }
            .frame(maxWidth: isPhone ? nil : 420)
            .padding(EdgeInsets(top: 6, leading: out, bottom: 0, trailing: 0))
            SwitchShape(count: 3, at: 0)
                .frame(maxWidth: isPhone ? nil : 420)
                .padding(EdgeInsets(top: Space.s2, leading: out, bottom: 0, trailing: 0))
            Board(label: "", minColumn: PublicTilesGrid.minColumn) {
                ForEach(0..<(isPhone ? 4 : 6), id: \.self) { TileShape(i: $0, figure: 30, minHeight: 212, pill: 130, chip: true) }
            }
            .padding(EdgeInsets(top: Space.s3, leading: out, bottom: 0, trailing: 0))
        }
        .loading()
        VStack(alignment: .leading, spacing: 0) {
            BackShape(width: 96).overlay(alignment: .trailing) {
                HStack(spacing: Space.s2) {
                    if isPhone { SyncStatusView() }
                    BootBlock(width: 28, height: 8, radius: 4)
                }
                .padding(.trailing, isPhone ? 20 : 0)
            }
            if isPhone {
                page.padding(EdgeInsets(top: Space.s3, leading: Space.gutterTitle, bottom: Space.s10, trailing: Space.gutter))
            } else {
                page.padding(.top, Space.s3)
            }
        }
        .modifier(DeskColumn(width: 800))
        .placePage("Profile")
    }
}

/// The back row of a page further in.
private struct BackShape: View {
    let width: CGFloat
    @Environment(\.layoutMode) private var layout

    var body: some View {
        BootBlock(width: width, height: 20)
            .padding(.leading, layout == .phone ? Space.s5 : 0)
            .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
            .accessibilityHidden(true)
    }
}

/// On iPad, a page in one column of its own width.
private struct DeskColumn: ViewModifier {
    let width: CGFloat
    var alignment = Alignment.center
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        if layout == .phone {
            content
        } else {
            PageBody { content.frame(maxWidth: width).frame(maxWidth: .infinity, alignment: alignment) }.padding(.top, Space.s10).padding(.bottom, Space.s12)
        }
    }
}

// MARK: A record's page, and any other

/// A tracker's or a challenge's page: its band in the skeleton's neutrals over
/// the panel.
struct RecordBoot: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    BootBlock(width: 96, height: 20)
                    Spacer(minLength: Space.s2)
                    if isPhone { SyncStatusView() }
                }
                .frame(minHeight: Size.target)
                .padding(EdgeInsets(top: 0, leading: -6, bottom: 0, trailing: -8))
                HStack(spacing: Space.s3) {
                    Circle().fill(Palette.ink.opacity(0.16)).frame(width: Size.target, height: Size.target)
                    BootBlock(share: 0.5, height: 24)
                }
                .padding(.top, 10)
                BootBlock(width: 72, height: 12).padding(.top, 22)
                BootBlock(width: 120, height: 48, radius: 12).padding(.top, 10)
                BootBlock(width: 180, height: 13).padding(.top, 14)
            }
            .padding(isPhone ? EdgeInsets(top: Space.s2, leading: 22, bottom: 48, trailing: 20)
                             : EdgeInsets(top: 22, leading: Space.s8, bottom: Space.s8, trailing: Space.s8))
            .background {
                // Up under the status bar, which the page scrolls beneath.
                if isPhone { Palette.sunken.padding(.top, -400) } else { RoundedRectangle.rounded(Radius.heroDesk).fill(Palette.sunken) }
            }
            RowsShape(count: 3) { ValueRowShape(i: $0 + 4) }
                .padding(EdgeInsets(top: isPhone ? 22 : Space.s6, leading: isPhone ? Space.gutter : 0, bottom: Space.s6,
                                    trailing: isPhone ? Space.gutter : 0))
                .background(isPhone ? Palette.page : .clear,
                            in: .rect(topLeadingRadius: Radius.sheet, topTrailingRadius: Radius.sheet, style: .continuous))
                .padding(.top, isPhone ? -Space.s6 : 0)
        }
        .loading()
        .modifier(DeskColumn(width: Space.contentMax))
        .placePage("Loading")
    }
}

/// An area's page: the back row, its name, the count and Trackers' rows, at the
/// list's measure from the leading edge.
struct AreaBoot: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone
        VStack(alignment: .leading, spacing: 0) {
            BackShape(width: 72)
            BootBlock(width: 200, height: 26, radius: 10)
                .padding(.top, 8)
                .padding(.leading, isPhone ? Space.gutterTitle : 0)
            VStack(alignment: .leading, spacing: 0) {
                BootBlock(width: 70, height: 13)
                    .frame(minHeight: 24)
                    .padding(.leading, isPhone ? 6 : 0)
                    .padding(.bottom, Space.s2)
                RowsShape(count: 5) { TrackerRowShape(i: $0) }.listCard()
            }
            .padding(.horizontal, isPhone ? Space.gutter : 0)
            .padding(.top, isPhone ? Space.s2 : Space.s4)
        }
        .loading()
        .modifier(DeskColumn(width: TrackersListView.measure, alignment: .leading))
        .placePage("Loading")
    }
}

/// Any other page: the back row, the title and a panel of rows.
struct SubBoot: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone
        VStack(alignment: .leading, spacing: 0) {
            BackShape(width: 72)
            BootBlock(width: 200, height: 26, radius: 10)
                .padding(.top, 8)
                .padding(.leading, isPhone ? Space.gutterTitle : 0)
            VStack(spacing: 0) {
                SectionHeadShape(width: 150)
                RowsShape(count: 6) { ValueRowShape(i: $0 + 2) }
            }
            .padding(.horizontal, isPhone ? Space.gutter : Space.s5)
            .padding(.vertical, isPhone ? 0 : Space.s3)
            .background(isPhone ? .clear : Palette.surface, in: .rounded(Radius.cardLarge))
            .innerRing(isPhone ? .clear : Palette.fill2, in: .rounded(Radius.cardLarge))
            .padding(.top, Space.s6)
        }
        .loading()
        .modifier(DeskColumn(width: 680))
        .placePage("Loading")
    }
}
