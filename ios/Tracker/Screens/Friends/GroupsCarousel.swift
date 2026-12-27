// "Groups and challenges" on a phone (docs/ios/port/13-screens-social-you.md
// §2.4; `GroupsCarousel` in `src/screens/friends/GroupsStrip.jsx`; D11): a row
// of cards to swipe through, a challenge in its colour with your standing in
// it, then your private groups. With none to show it offers to start one only
// once your own have loaded.

import SwiftUI
import TrackerKit

struct GroupsCarousel: View {
    let model: FriendsGroupsModel
    let cx: SocialContext
    let now: Date
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let entries = model.entries, groups = model.groups
        VStack(alignment: .leading, spacing: 0) {
            head
            if !entries.isEmpty || !groups.isEmpty {
                row(entries, groups)
            } else if model.own != .known {
                OwnUnknown(own: model.own).padding(.horizontal, 6).frame(minHeight: 56).padding(.top, 2)
            } else {
                ListRow(title: "Start a challenge", subtitle: "Run it with friends, in public or in a private group",
                        target: .perform { router.openNewChallenge() }, variant: .card)
                    .padding(.top, 2)
            }
            GroupsSpaceNote(entries: entries, groups: groups).padding(.horizontal, 6).padding(.top, Space.s2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Groups and challenges"))
    }

    private var head: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s2))
        return layout {
            SectionHead(title: "Groups and challenges").accessibilitySortPriority(1)
            Button { router.openGroups() } label: { SectionActionWords("See all") }
                .buttonStyle(.concept(.text, size: .sm))
                .accessibilityLabel(Text(verbatim: "See all groups and challenges"))
                .modifier(SectionActionInset())
        }
        .accessibilityElement(children: .contain)
        .padding(.leading, 6)
    }

    /// Full bleed: the cards run to the screen's edges, each side fading while
    /// more are hidden there. The room above and below keeps a card's ring
    /// inside the fade.
    private func row(_ entries: [ChallengeEntry], _ groups: [FriendsGroup]) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(entries) { entry in
                    StripChallenge(entry, cx: cx, now: now) { ChallengeCard(entry: entry, strip: $0) }
                }
                ForEach(groups) { GroupCard(group: $0) }
            }
            .scrollTargetLayout()
            .padding(.vertical, 5)
        }
        .contentMargins(.horizontal, Space.gutter, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .scrollEdges(.horizontal)
        .padding(.horizontal, -Space.gutter)
        .padding(.top, 2)
    }
}

/// The one sentence about a space, when a private group or its standings show.
struct GroupsSpaceNote: View {
    let entries: [ChallengeEntry]
    let groups: [FriendsGroup]

    var body: some View {
        if !groups.isEmpty || entries.contains(where: { $0.space != nil }) {
            PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) {
                Text(verbatim: "Private groups and their standings are in a private space.")
            }
        }
    }
}

private struct ChallengeCard: View {
    let entry: ChallengeEntry
    let strip: ChallengeRowReading
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let kicker = [entry.space == nil ? entry.kind : "Group", entry.when].filter { !$0.isEmpty }.joined(separator: " · ")
        let palette = strip.color.palette
        StripCard(label: [kicker, entry.name, strip.value == .notJoined ? "" : strip.spokenValue], fill: palette.solid, ink: palette.onSolid, isSolid: true) {
            router.openChallenge(entry.uri, value: entry.challenge.challenge)
        } words: {
            Text(verbatim: kicker).type(.micro).lineLimit(textSize.isAccessibilitySize ? 2 : 1).multilineTextAlignment(.leading)
            CardName(entry.name)
        } foot: {
            switch strip.value {
            case .loading: SkeletonBlock(width: .points(72), height: 28, radius: 8)
            case .standing(let s):
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(verbatim: s.strong).type(.sheet, line: 28)
                    Text(verbatim: s.rest).type(.secondary, weight: .bold).layoutPriority(-1)
                }
                .lineLimit(1)
            case .nothing, .notJoined: EmptyView()
            }
        }
        .trackerLabel(strip.color)
        .opens(.challenge(uri: entry.uri))
    }
}

private struct GroupCard: View {
    let group: FriendsGroup
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let members = FriendsGroups.membersText(group.members.map(Double.init))
        StripCard(label: ["Private group", group.name, members], fill: Palette.fill, ink: Palette.ink, isSolid: false) {
            router.openGroup(group.uri)
        } words: {
            HStack(spacing: 5) {
                ConceptIconView(.lock, size: 12, relativeTo: .caption)
                Text(verbatim: "Private group").type(.micro).lineLimit(textSize.isAccessibilitySize ? 2 : 1).multilineTextAlignment(.leading)
            }
            .foregroundStyle(Palette.ink3)
            CardName(group.name)
        } foot: {
            if !members.isEmpty { Text(verbatim: members).type(.caption, weight: .semibold).lineLimit(1).foregroundStyle(Palette.ink3) }
        }
        .opens(.group(uri: group.uri))
    }
}

private struct CardName: View {
    let name: String

    init(_ name: String) { self.name = name }

    var body: some View {
        Text(verbatim: name).type(.rowSm, weight: .heavy).lineLimit(2).multilineTextAlignment(.leading).padding(.top, 2)
    }
}

/// 169 by 108, and larger with the text: a link, its figure at the foot.
private struct StripCard<Words: View, Foot: View>: View {
    let label: [String]
    let fill: Color
    let ink: Color
    let isSolid: Bool
    let open: () -> Void
    @ViewBuilder let words: Words
    @ViewBuilder let foot: Foot
    @ScaledMetric(relativeTo: .subheadline) private var width: CGFloat = 169
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 108

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                words
                Spacer(minLength: 0)
                foot
            }
            .padding(.vertical, Space.s3)
            .padding(.horizontal, 14)
            .frame(width: min(width, 300), alignment: .leading)
            .frame(minHeight: height, alignment: .topLeading)
        }
        .buttonStyle(CardStyle(fill: fill, ink: ink, isSolid: isSolid))
        .accessibilityLabel(Text(verbatim: label.filter { !$0.isEmpty }.joined(separator: ", ")))
    }

    private struct CardStyle: ButtonStyle {
        let fill: Color
        let ink: Color
        let isSolid: Bool

        func makeBody(configuration: Configuration) -> some View {
            let shape: RoundedRectangle = .rounded(Radius.choice)
            let card = configuration.label.background(fill, in: shape).pressState(configuration.isPressed, in: shape).foregroundStyle(ink)
            if isSolid { card.solidRing(in: shape) } else { card }
        }
    }
}
