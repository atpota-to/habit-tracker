// Friends' rail on iPad (docs/ios/port/13-screens-social-you.md §2.4;
// `GroupsCard` and `FeaturedChallenge` in `src/screens/friends/
// GroupsStrip.jsx`; DD5): a row for each of your challenges and groups, then
// the next challenge you could join, on its colour.

import SwiftUI
import TrackerKit

struct GroupsRailCard: View {
    let model: FriendsGroupsModel
    let cx: SocialContext
    let now: Date
    @Environment(AppRouter.self) private var router

    var body: some View {
        let entries = model.entries, groups = model.groups
        ConceptCard(title: "Groups and challenges", action: SectionAction(label: "See all", target: .perform { router.openGroups() }), pad: .list) {
            VStack(alignment: .leading, spacing: 0) {
                if !entries.isEmpty || !groups.isEmpty {
                    ConceptList(label: "Groups and challenges") {
                        ForEach(entries) { entry in
                            StripChallenge(entry, cx: cx, now: now) { row(entry, $0) }
                        }
                        ForEach(groups) { row($0) }
                    }
                } else if model.own != .known {
                    OwnUnknown(own: model.own).frame(minHeight: 44)
                        .padding(EdgeInsets(top: Space.s1, leading: Space.s1, bottom: Space.s2, trailing: Space.s1))
                } else {
                    none
                }
                if let note = model.spaceNote {
                    GroupsSpaceNote(note).padding(EdgeInsets(top: Space.s2, leading: Space.s1, bottom: Space.s3, trailing: Space.s1))
                }
            }
        }
    }

    private func row(_ entry: ChallengeEntry, _ strip: ChallengeRowReading) -> some View {
        var value: ListRowValue?
        if case .standing(let s) = strip.value { value = ListRowValue(strong: s.strong, s.rest.isEmpty ? "" : " \(s.rest)") }
        return ListRow(
            title: entry.name, subtitle: entry.space == nil ? nil : "Group challenge", value: value, chevron: false,
            target: .perform { router.openChallenge(entry.uri, value: entry.challenge.challenge) }, size: .md
        ) {
            RowIcon(emoji: strip.emoji, color: strip.color, size: .s32)
        } trailing: {
            if strip.value == .loading { SkeletonBlock(width: .points(56), height: 14).padding(.trailing, 6) }
        }
        .opens(.challenge(uri: entry.uri))
    }

    private func row(_ group: FriendsGroup) -> some View {
        let members = FriendsGroups.membersText(group.members.map(Double.init))
        return ListRow(
            title: group.name, subtitle: group.kindWord, value: members.isEmpty ? nil : ListRowValue(members), chevron: false,
            target: .perform { router.openGroup(group.ref) }, size: .md
        ) {
            if let did = group.did {
                GroupFace(did: did, name: group.name, cid: group.avatarCid, size: .s32)
            } else {
                RowIcon(icon: .lock, size: .s32, tone: .neutral)
            }
        }
        .opens(.group(uri: group.ref))
    }

    private var none: some View {
        FlowLayout(spacing: Space.s1, lineSpacing: 0) {
            // Read before the button, which starts higher.
            Text(verbatim: "No groups or challenges yet.").type(.secondary).foregroundStyle(Palette.dim).accessibilitySortPriority(1)
            Button { router.openNewChallenge() } label: {
                Text(verbatim: "Start a challenge").type(.secondary, weight: .bold).underline().foregroundStyle(Palette.ink)
                    .frame(minHeight: Size.target).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .accessibilityElement(children: .contain)
        .padding(EdgeInsets(top: 0, leading: Space.s1, bottom: Space.s2, trailing: Space.s1))
    }
}

struct FeaturedChallengeCard: View {
    let entry: ChallengeEntry
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let color = entry.color(in: store), line = FriendsGroups.featuredLine(entry, locale: clock.locale)
        ConceptCard(tone: .tint(color)) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: FriendsGroups.featuredKicker(entry, locale: clock.locale, cal: clock.cal))
                    .type(.caption, weight: .bold).foregroundStyle(color.palette.inkDeep)
                Text(verbatim: entry.name).type(.ringValue, line: 28).foregroundStyle(Palette.ink)
                    .lineLimit(nil)
                    .heading(2)
                    .padding(.top, 2)
                if !line.isEmpty {
                    Text(verbatim: line).type(.secondary).foregroundStyle(color.palette.inkDeep).padding(.top, Space.s1)
                }
                Button { router.openChallenge(entry.uri, join: true, value: entry.challenge.challenge) } label: { Text(verbatim: "Join") }
                    .buttonStyle(.concept(.label, size: .sm))
                    .padding(.top, 14)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: entry.name))
    }
}
