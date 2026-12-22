// The sync words (docs/ios/port/11-screens-home-checkin.md §2.6;
// `src/app/SyncStatus.jsx`): "Offline · 3 changes to sync", "Syncing", and
// nothing while everything is sent. Under a page's title or in a flow's bar on
// a phone, under the account in the sidebar on iPad. It isn't a live region:
// `AppEffects` announces a change of connection, once.

import SwiftUI
import TrackerKit

struct SyncStatusView: View {
    enum Placement { case phone, sidebar }

    let layout: Placement
    @Environment(SyncStatus.self) private var sync
    @Environment(AuthSession.self) private var auth
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.surfaceTone) private var surface
    @Environment(\.trackerLabel) private var label

    init(layout: Placement = .phone) { self.layout = layout }

    var body: some View {
        // Signed out its words would be about changes nobody has.
        if !isSignedOut, let words { pill(words) }
    }

    private var words: String? {
        let words = SyncWords.text(online: sync.online, pending: sync.pending, syncing: sync.syncing, unreachable: auth.offline)
        // On a phone it takes a line of the page, so only what lasts is drawn.
        let isDrawn = layout == .sidebar || SyncWords.shown(online: sync.online, unreachable: auth.offline, waited: sync.waited)
        return isDrawn && !words.isEmpty ? words : nil
    }

    private var isConnected: Bool { SyncWords.connection(online: sync.online, unreachable: auth.offline) == .online }

    private func pill(_ words: String) -> some View {
        HStack(spacing: 6) {
            if isConnected {
                Circle().fill(dot).frame(width: 8, height: 8).accessibilityHidden(true)
            } else {
                ConceptIconView(.offline, size: 16, relativeTo: .footnote)
            }
            Text(verbatim: words).type(.caption, weight: .bold).lineLimit(1).truncationMode(.tail)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, layout == .phone ? 10 : 8)
        .frame(minHeight: layout == .phone ? Size.chipH : nil)
        .background(layout == .phone ? fill : .clear, in: .capsule)
        .accessibilityElement(children: .combine)
    }

    private var ink: Color {
        guard layout == .phone else { return isConnected ? Palette.dim : Palette.ink3 }
        return switch surface {
        case .page: isConnected ? Palette.dim : Palette.ink3
        case .checkin: Palette.checkinDim
        case .solid: label.palette.onSolid
        }
    }

    private var fill: Color {
        switch surface {
        case .page: Palette.fill
        case .checkin: Palette.checkinChip
        case .solid: label.palette.glass
        }
    }

    private var dot: Color {
        switch surface {
        case .page: Palette.iconDim
        case .checkin: Palette.checkinFaint
        case .solid: label.palette.onSolidDim
        }
    }
}
