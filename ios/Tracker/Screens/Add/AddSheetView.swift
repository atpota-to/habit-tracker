// The sheet behind the tab bar's plus (docs/ios/port/11-screens-home-checkin.md
// §2.20; `src/screens/add/AddSheet.jsx`, web D-76): your trackers as tiles, a
// press on one logging it there and then where it needs nothing typed, and what
// can be started under them. What a tile does, its order and its words are
// TrackerKit's `AddSheet`.
//
// A press closes the sheet first and then does its work: what it opens comes
// over the page and not over this, and a log is confirmed by a toast with Undo
// (`TrackerStore.logNow`). Invite friends alone opens over it: the system's
// share sheet.

import SwiftUI
import TrackerKit

struct AddSheetView: View {
    let close: () -> Void
    /// The order the tiles were first drawn in, held while the sheet is up and
    /// as it goes.
    @State private var order: [String] = []
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(ClockActions.self) private var clocks
    @Environment(SpaceStore.self) private var spaces
    @Environment(AtGroupStore.self) private var groups
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(\.storeClock) private var clock

    var body: some View {
        MinuteClock { now in
            let tiles = AddSheet.tiles(
                trackers: store.trackers, entriesByTracker: store.effectiveEntriesByTracker, config: store.checkins.map { CheckinsValue(raw: $0.value) },
                running: store.runningTimer, order: order, now: now, cal: clock.cal, locale: clock.locale, device: { health?.entry($0) })
            SheetScaffold(title: tiles.isEmpty ? AddSheet.Words.start : AddSheet.Words.title, onClose: close) {
                VStack(alignment: .leading, spacing: 0) {
                    if !tiles.isEmpty {
                        AddTileGrid(tiles: tiles, hasMore: hasMore, press: press) {
                            close()
                            router.openLogSheet()
                        }
                        Text(verbatim: AddSheet.Words.start).type(.section).heading(3)
                            .padding(EdgeInsets(top: Space.s6, leading: 6, bottom: Space.s3, trailing: 0))
                    }
                    AddStarts(starts: AddSheet.starts(groups: spaces.supported), canOwn: groups.canStart, press: start)
                }
            }
            .onChange(of: tiles.isEmpty, initial: true) { if order.isEmpty { order = tiles.map(\.uri) } }
        }
    }

    /// The log sheet's own list has somebody to show.
    private var hasMore: Bool {
        !TrackerPageLog.loggableTrackers(store.trackers) { health?.entry($0) }.isEmpty
    }

    private func press(_ tile: AddTile) {
        close()
        switch tile.press {
        case .step, .done: store.logNow(tile)
        // One running elsewhere is stopped and logged first.
        case .start: if let tracker = store.tracker(byUri: tile.uri) { clocks.start(tracker) }
        case .stop: clocks.stop()
        case .sheet: router.openLogSheet(trackerUri: tile.uri)
        case .library: router.overlays.openLibrarySheet(tile.uri)
        case .open: router.openTracker(tile.uri)
        }
    }

    private func start(_ what: AddStart) {
        close()
        switch what {
        case .tracker: router.openCreate()
        case .challenge: router.openNewChallenge()
        case .group: router.openNewGroup()
        // Only where the build names no web app to link to; its page says so.
        case .invite: router.openInvites()
        }
    }
}

// MARK: - The trackers

/// Four to a row, and two where the words are at their largest.
private struct AddTileGrid: View {
    let tiles: [AddTile]
    let hasMore: Bool
    let press: (AddTile) -> Void
    let more: () -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: Space.s2, alignment: .top), count: textSize.isAccessibilitySize ? 2 : 4)
        LazyVGrid(columns: columns, spacing: Space.s4) {
            ForEach(AddSheet.shown(tiles, more: hasMore)) { tile in
                let tracker = store.tracker(byUri: tile.uri)
                AddTileButton(
                    lead: .emoji(TrackerGlyph.emoji(for: tracker, kind: nil)), color: TrackerLabels.colorIdOf(tracker), mark: tile.mark,
                    name: tile.name, label: tile.label
                ) { press(tile) }
            }
            if hasMore {
                AddTileButton(lead: .icon(.dots), color: nil, mark: nil, name: AddSheet.Words.more, label: AddSheet.Words.moreLabel, press: more)
            }
        }
        .padding(.top, Space.s1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Your trackers"))
    }
}

/// A tile with its name under it, all of it the target.
private struct AddTileButton: View {
    let lead: LeadMark
    /// nil for More, which is no tracker's.
    let color: TrackerLabel?
    let mark: AddMark?
    let name: String
    let label: String
    let press: () -> Void

    var body: some View {
        Button(action: press) {
            VStack(spacing: 6) {
                AddTileFace(lead: lead, isTracker: lead.isEmoji).trackerLabel(color)
                    .overlay(alignment: .bottomTrailing) { if let mark { AddTileMark(mark: mark).offset(x: 5, y: 5) } }
                Text(verbatim: name).type(.caption, weight: .bold).lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(AddPressStyle(radius: Radius.field))
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityInputLabels([Text(verbatim: name)])
    }
}

private struct AddTileFace: View {
    let lead: LeadMark
    let isTracker: Bool
    @Environment(\.trackerLabel) private var label

    var body: some View {
        LeadMarkView(lead, size: isTracker ? 28 : 24, scales: false)
            .frame(width: 60, height: 60)
            .background(isTracker ? label.palette.tint : Palette.fill, in: .rounded(20))
    }
}

/// The corner: what a press does at once ("+1", a ring to tick, play), or,
/// filled, that it is done for today or its clock is running. The button's name
/// says it in words.
private struct AddTileMark: View {
    let mark: AddMark

    var body: some View {
        let face = drawn.frame(minWidth: 24, minHeight: 24).foregroundStyle(isSolid ? Palette.onInk : Palette.ink)
        Group {
            if isSolid {
                face.background(Palette.ink, in: .capsule).outerRing(Palette.surface, width: 2.5, in: .capsule)
            } else {
                face.raised(Palette.surface, in: .capsule)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
    }

    private var isSolid: Bool { mark == .check || mark == .stop }

    @ViewBuilder private var drawn: some View {
        switch mark {
        case .text(let words): Text(verbatim: words).type(.micro, weight: .heavy).fixedSize().padding(.horizontal, 6)
        case .ring: Circle().strokeBorder(lineWidth: 2).frame(width: 12, height: 12)
        case .play: LeadMarkView(.icon(.play), size: 11, scales: false)
        case .stop: LeadMarkView(.icon(.stop), size: 11, scales: false)
        case .check: LeadMarkView(.icon(.check), size: 12, scales: false)
        }
    }
}

// MARK: - What can be started

/// Two to a row, an odd one out taking the whole of its own; one to a row where
/// the words are at their largest.
private struct AddStarts: View {
    let starts: [AddStart]
    /// A group can be started here besides a circle.
    let canOwn: Bool
    let press: (AddStart) -> Void
    @Environment(\.services) private var services
    @Environment(AuthSession.self) private var auth
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let across = textSize.isAccessibilitySize ? 1 : 2
        VStack(spacing: Space.s2) {
            ForEach(Array(stride(from: 0, to: starts.count, by: across)), id: \.self) { first in
                HStack(spacing: Space.s2) {
                    ForEach(starts[first..<min(first + across, starts.count)], id: \.self) { row($0) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: AddSheet.Words.start))
    }

    @ViewBuilder private func row(_ start: AddStart) -> some View {
        Group {
            if start == .invite, let link = inviteLink {
                ShareLink(item: link, subject: Text(verbatim: "Track with me"), message: Text(verbatim: "Track habits and goals with me.")) { face(start) }
            } else {
                Button { press(start) } label: { face(start) }
            }
        }
        .buttonStyle(AddPressStyle(radius: Radius.field))
    }

    private var inviteLink: URL? {
        services.flatMap { ShareActions(config: $0.config, toasts: toasts).inviteLink(auth.session) }
    }

    private func face(_ start: AddStart) -> some View {
        HStack(spacing: Space.s3) {
            ConceptIconView(icon(start), size: 20, relativeTo: .subheadline)
            Text(verbatim: start.label(own: canOwn)).type(.rowSm).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, Space.s2)
        .padding(.horizontal, Space.s4)
        .frame(maxWidth: .infinity, minHeight: 60, maxHeight: .infinity)
        .background(Palette.fill, in: .rounded(Radius.field))
    }

    private func icon(_ start: AddStart) -> ConceptIcon {
        switch start {
        case .tracker: .plus
        case .challenge: .flag
        case .group: .people
        case .invite: .invite
        }
    }
}

/// A tile, or a start: its words in ink, and the press over the whole of it.
private struct AddPressStyle: ButtonStyle {
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(radius)
        configuration.label.contentShape(shape).pressState(configuration.isPressed, in: shape).foregroundStyle(Palette.ink)
    }
}

#if DEBUG
#Preview("The plus") {
    @Previewable @State var container = AppContainer.preview()
    AddSheetView {}.appEnvironment(container)
}
#endif
