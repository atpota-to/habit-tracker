// A challenge's standings and the people it invites (docs/ios/port/
// 13-screens-social-you.md §7.2; `Challenge.jsx#StandingsBlock`, `#Invited`):
// the board, or your own figure until there is one, over what its figures are
// and what couldn't be read.

import SwiftUI
import TrackerKit

/// One of the page's sections: on the page on a phone, a card on iPad.
struct ChallengeSection<Content: View>: View {
    private let title: String
    private let pad: CardPadding
    private let content: Content
    @Environment(\.layoutMode) private var layout

    init(title: String, pad: CardPadding = .lg, @ViewBuilder content: () -> Content) {
        self.title = title
        self.pad = pad
        self.content = content()
    }

    var body: some View {
        let isPhone = layout == .phone
        // One view for both, its head apart: a note being written stays as a
        // window is made narrower.
        VStack(alignment: .leading, spacing: 0) {
            if isPhone {
                Text(verbatim: title).type(.section).foregroundStyle(Palette.ink).heading(2)
                    .padding(.leading, 6)
                    .padding(.bottom, 6)
            } else {
                ConceptCardHead(title: title)
            }
            content
        }
        .conceptCard(isShown: !isPhone, pad: pad)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }
}

struct ChallengeStandingsView: View {
    let model: ChallengePageModel
    let facts: ChallengePage.Facts
    let color: TrackerLabel?
    let now: Date
    @Environment(\.layoutMode) private var layout
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let section = ChallengePage.standings(
            facts, canNote: ChallengePage.notes(facts, now: now, cal: clock.cal).canPost, hrefFor: { $0 }, now: now, cal: clock.cal,
            locale: clock.locale, viewer: store.unitsViewer)
        ChallengeSection(title: "Standings") {
            VStack(alignment: .leading, spacing: 0) {
                if section.loading {
                    LoadingRegion(label: "Loading the standings") { SkeletonText(lines: 3) }
                } else {
                    if !section.rows.isEmpty {
                        Standings(rows: section.rows.map(row), color: color, unit: section.unit.isEmpty ? nil : section.unit, label: "Standings")
                    }
                    if let own = section.own { YourStanding(own: own).trackerLabel(color).padding(.top, 2) }
                    let isBare = section.rows.isEmpty && section.own == nil
                    if let trouble = section.trouble { failed(trouble, first: isBare) }
                    ForEach(section.notes, id: \.self) { words in
                        Text(verbatim: words).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, gap(first: isBare && section.trouble == nil && words == section.notes.first))
                            .padding(.horizontal, inset)
                    }
                    if let count = section.countFailed { failed(count) }
                }
                if let privacy = section.privacy {
                    PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: privacy) }
                        .padding(.top, Space.s3)
                        .padding(.horizontal, inset)
                }
            }
        }
    }

    private var inset: CGFloat { layout == .phone ? 6 : 0 }

    /// Over a line. The first under the heading has the heading's own gap in it,
    /// as the web's two margins are one.
    private func gap(first: Bool) -> CGFloat {
        first ? Space.s2 - (layout == .phone ? 6 : Space.s1) : Space.s2
    }

    /// The board's figures have their unit in the line under them.
    private func row(_ row: GroupBoardRow) -> Standings.Row {
        Standings.Row(
            id: row.id, rank: row.rank, name: row.name, value: row.value, fraction: row.fraction, isYou: row.you,
            target: row.href.map { did in .perform { router.openProfile(did, hint: PersonRef(did: did, name: row.name)) } })
    }

    private func failed(_ failure: ReadFailure, first: Bool = false) -> some View {
        ReadFailed(failure.online, offline: failure.offline, busy: model.board.board.loading) { model.retryReads() }
            .frame(minHeight: Size.target)
            .padding(.top, gap(first: first))
            .padding(.horizontal, inset)
    }
}

/// Your own figure, before there is a board to stand on: as the board draws
/// your row.
private struct YourStanding: View {
    let own: Groups.Standing
    @Environment(\.trackerLabel) private var label

    var body: some View {
        ConceptList(label: "Your standing") {
            ListRow(title: "You", value: ListRowValue(strong: own.strong, own.rest.isEmpty ? "" : " \(own.rest)"), size: .md) {
                Avatar(name: "You", initials: "You", size: .s32, tone: .ink)
            }
            .padding(.horizontal, 4)
            .background(label.palette.tint, in: .rounded(Radius.field))
            .accessibilityAddTraits(.isSelected)
        }
    }
}

// MARK: - Invited

/// Whom an invite-only challenge counts, with their level where it is known.
struct ChallengeInvitedView: View {
    let people: [BskyProfile]
    @Environment(\.social) private var social

    var body: some View {
        if !people.isEmpty, let social {
            ChallengeSection(title: "Invited", pad: .list) {
                ConceptList(label: "Invited") {
                    ForEach(people, id: \.did) { InvitedRow(social, person: $0).id($0.did) }
                }
            }
        }
    }
}

private struct InvitedRow: View {
    let person: BskyProfile
    @State private var level: UserLevelModel
    @Environment(AppRouter.self) private var router

    init(_ social: SocialContext, person: BskyProfile) {
        self.person = person
        let did = person.did
        _level = State(initialValue: UserLevelModel(social) { did })
    }

    var body: some View {
        let handle = person.handle.isEmpty ? nil : "@\(person.handle)", name = person.displayName.isEmpty ? handle ?? "Someone" : person.displayName
        ListRow(
            title: name, subtitle: person.displayName.isEmpty ? nil : handle, value: value,
            target: .perform {
                router.openProfile(person.did, hint: PersonRef(did: person.did, handle: person.handle, name: person.displayName, avatar: person.avatar))
            }
        ) {
            Avatar(name: name == handle ? person.handle : name, size: .s36, imageURL: URL(string: person.avatar))
        }
        .opens(.profile(actor: person.did, tab: nil))
        .onAppear { level.start() }
        .onDisappear { level.stop() }
    }

    private var value: ListRowValue? {
        guard let xp = level.level?.xp, xp > 0 else { return nil }
        return ListRowValue("Level \(Leveling.fromXp(xp).level)")
    }
}
