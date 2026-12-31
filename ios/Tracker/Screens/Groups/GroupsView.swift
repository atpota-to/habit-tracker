// Groups and challenges (docs/ios/port/13-screens-social-you.md §6.1 to §6.5;
// `src/screens/groups/Groups.jsx`; D12): the challenges you're in and where you
// stand in each, your Atmosphere Groups (`AtGroupsSection`), your private groups
// and what each is doing together, public challenges starting soon, and Start
// something together. A phone has the last at its foot, in place of the tabs;
// an iPad in the rail.
//
// A private group's page and its parts are in `GroupPageView`.

import SwiftUI
import TrackerKit

struct GroupsView: View {
    @Environment(\.social) private var social

    var body: some View {
        if let social { GroupsScreen(social) }
    }
}

private struct GroupsScreen: View {
    @State private var list: ChallengeListModel
    @State private var atGroups: AtGroupsListModel
    @State private var groups: GroupRowsModel
    @State private var soon: ChallengeDiscoveryModel
    @Environment(\.layoutMode) private var layout
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    init(_ social: SocialContext) {
        _list = State(initialValue: ChallengeListModel(social))
        _atGroups = State(initialValue: AtGroupsListModel(social))
        _groups = State(initialValue: GroupRowsModel(social))
        _soon = State(initialValue: ChallengeDiscoveryModel(social, isEnabled: false))
    }

    var body: some View {
        GroupsPage(title: "Groups and challenges") {
            MinuteClock { now in
                switch layout {
                case .phone: main(now)
                case .desktop:
                    PageColumns {
                        main(now)
                        Rail(label: "Start something together") {
                            ConceptCard {
                                VStack(alignment: .leading, spacing: Space.s4) {
                                    Text(verbatim: GroupPage.startLine(spaces: groups.isSupported)).type(.body, weight: .semibold)
                                        .foregroundStyle(Palette.ink2)
                                    start(size: .md)
                                }
                            }
                            if !soon.items.isEmpty { StartingSoon(items: soon.items, now: now) }
                        }
                    }
                }
            }
        }
        .modifier(StartFoot { start(size: .lg) })
        .pullsToRefresh {
            await store.refresh()
            await atGroups.refresh()
        }
        // Until your own list is known, what is left out would leave yours in.
        .onChange(of: list.items.map(\.uri), initial: true) { _, uris in soon.exclude = uris }
        .onChange(of: store.ownRecords == .known, initial: true) { _, known in soon.isEnabled = known }
        .onAppear {
            list.start()
            atGroups.start()
            groups.start()
            soon.start()
        }
        .onDisappear {
            list.stop()
            atGroups.stop()
            groups.stop()
            soon.stop()
        }
    }

    private func main(_ now: Date) -> some View {
        let rows = groups.groups
        // A group's own challenge shows under its group, not twice.
        let listed = list.items.filter { item in
            guard let challenge = item.challenge, store.spaceOf(challenge) != nil else { return true }
            return !rows.contains { $0.challenge?.uri == item.uri }
        }
        return MainColumn {
            VStack(alignment: .leading, spacing: layout == .phone ? Space.s4 : Space.s6) {
                YourChallenges(items: listed, now: now)
                AtGroupsSection(model: atGroups)
                if groups.isSupported || !rows.isEmpty { PrivateGroups(groups: rows, now: now) }
                if layout == .phone, !soon.items.isEmpty { StartingSoon(items: soon.items, now: now) }
            }
        }
    }

    private func start(size: ButtonSize) -> some View {
        Button("Start something together") { router.openNewChallenge() }
            .buttonStyle(.concept(.primary, size: size, full: true))
    }
}

/// The phone's foot, in place of the tab bar. On iPad the button is in the rail.
private struct StartFoot<Button: View>: ViewModifier {
    @ViewBuilder let button: Button
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        let isPhone = layout == .phone
        content
            .scrollFoot(endPadding: Space.s8, isShown: isPhone) {
                button.padding(.horizontal, Space.gutter).padding(.vertical, Space.s3).footHairline()
            }
            .hidesTabBar(isPhone)
    }
}

// MARK: - The page and its sections

/// The frame of Groups and of a group's page: 14 under the title on a phone,
/// where D12 has it.
struct GroupsPage<Content: View>: View {
    private let title: String
    private let kicker: String?
    private let content: Content
    @Environment(\.layoutMode) private var layout

    init(title: String, kicker: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.kicker = kicker
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SubPageHeader(title, kicker: kicker)
                PageBody { content }
                    .padding(.top, layout == .phone ? 14 : Space.s6)
                    .padding(.bottom, layout == .phone ? Space.s8 : Space.s12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // A member's `.swipeActions`.
        .swipeActionsContainer()
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .subPage(title)
    }
}

/// One of their sections: on the page on a phone, in a card on iPad.
struct GroupsSection<Content: View>: View {
    private let title: String
    private let action: SectionAction?
    private let carded: Bool
    private let content: Content
    @Environment(\.layoutMode) private var layout

    /// - Parameter carded: Whether iPad draws a card for it: not in the rail's,
    ///   which is one.
    init(title: String, action: SectionAction? = nil, carded: Bool = true, @ViewBuilder content: () -> Content) {
        self.title = title
        self.action = action
        self.carded = carded
        self.content = content()
    }

    var body: some View {
        if layout == .phone || !carded {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let action {
                        SectionHead(title: title, action: action)
                    } else {
                        Text(verbatim: title).type(.section).foregroundStyle(Palette.ink).heading(2)
                    }
                }
                .padding(.leading, 6)
                .padding(.bottom, 2)
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: title))
        } else {
            // A row swiped aside stays in it.
            ConceptCard(title: title, action: action, pad: .list) { content }.clipShape(.rounded(Radius.cardLarge))
        }
    }
}

/// A line in place of a section's rows, or under them.
struct GroupsLine: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Space.s2)
            .padding(.horizontal, 6)
    }
}

// MARK: - Your challenges

private struct YourChallenges: View {
    let items: [ChallengeListItem]
    let now: Date
    @Environment(\.layoutMode) private var layout
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        let own = store.ownRecords
        GroupsSection(title: "Your challenges") {
            if items.isEmpty, own != .known {
                OwnUnknown(own: own).padding(.horizontal, 6).padding(.vertical, Space.s2).frame(minHeight: 56, alignment: .topLeading)
            } else if items.isEmpty {
                EmptyState(title: GroupPage.noneYet.title, message: GroupPage.noneYet.text, headingLevel: 3)
                    .padding(.top, Space.s2)
                    .padding(.bottom, layout == .phone ? 0 : Space.s3)
            } else {
                ConceptList(label: "Your challenges") {
                    ForEach(items) { item in
                        if item.challenge != nil {
                            ChallengeRow(item: item, now: now)
                        } else if item.state == .loading {
                            SkeletonRow().padding(6)
                        } else {
                            UnreadRow(item: item, online: sync.online)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Private groups

private struct PrivateGroups: View {
    let groups: [GroupRow]
    let now: Date
    @Environment(\.layoutMode) private var layout
    @Environment(\.social) private var social
    @Environment(AppRouter.self) private var router

    var body: some View {
        // A group without a challenge has a short flow of its own.
        GroupsSection(title: "Private groups", action: SectionAction(label: "New group", target: .perform { router.openNewGroup() })) {
            if groups.isEmpty {
                GroupsLine(GroupPage.noGroups)
            } else if let social {
                ConceptList(label: "Private groups") {
                    ForEach(groups) { PrivateGroupRow(social, group: $0, now: now) }
                }
            }
            SpaceNote(GroupPage.note)
                .padding(.bottom, layout == .phone ? 0 : Space.s3)
        }
    }
}

/// What only members can do, and that a space isn't encrypted (D-8).
struct SpaceNote: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: words) }
            .padding(.top, Space.s2)
            .padding(.horizontal, 6)
    }
}

/// A group, its members, and what its challenge adds up to.
private struct PrivateGroupRow: View {
    let group: GroupRow
    let now: Date
    @State private var board: GroupBoardModel
    @State private var asked: Asked
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    /// The challenge whose board is read: the row's own, as it changes.
    @Observable final class Asked { var challenge: RepoRecord? }

    init(_ social: SocialContext, group: GroupRow, now: Date) {
        self.group = group
        self.now = now
        let asked = Asked()
        asked.challenge = group.challenge
        _asked = State(initialValue: asked)
        _board = State(initialValue: GroupBoardModel(social) { asked.challenge })
    }

    var body: some View {
        let line = GroupPage.rowLine(
            members: group.members, challenge: group.challenge?.challenge, rows: board.ranked,
            challengesLoading: group.challengesState == .loading, now: now, cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer)
        ListRow(title: GroupPage.name(group.name), subtitle: line, target: .perform { router.openGroup(group.uri) }) {
            RowIcon(icon: .lock, tone: .neutral)
        }
        .opens(.group(uri: group.uri))
        .onChange(of: group.challenge) { _, challenge in asked.challenge = challenge }
        .onAppear {
            // It may have been read while the list was under another page.
            asked.challenge = group.challenge
            board.start()
        }
        .onDisappear { board.stop() }
    }
}

// MARK: - Starting soon

/// Public challenges you could join: two to a line on a phone, one under
/// another in the rail.
private struct StartingSoon: View {
    let items: [OpenChallenge]
    let now: Date
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let columns = layout == .phone && !textSize.isAccessibilitySize ? 2 : 1
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Starting soon").type(.section).foregroundStyle(Palette.ink).heading(2)
                .padding(.horizontal, 6)
                .padding(.bottom, Space.s2)
            VStack(spacing: 10) {
                ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { i in
                    HStack(spacing: 10) {
                        ForEach(i ..< i + columns, id: \.self) { j in
                            if items.indices.contains(j) {
                                SoonCard(item: items[j], now: now)
                            } else {
                                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Starting soon"))
    }
}

private struct SoonCard: View {
    let item: OpenChallenge
    let now: Date
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let challenge = RepoRecord(uri: item.uri, rkey: "", collection: TrackerCollection.challenge.nsid, value: item.value)
        let name = ChallengeRowReading.name(challenge, unnamed: "A challenge")
        let meta = GroupPage.soonMeta(challenge.challenge, joined: item.joined, now: now, words: DateWords(locale: clock.locale, cal: clock.cal))
        // Joining is asked for as the page opens.
        Button { router.openChallenge(item.uri, join: true, value: challenge.challenge) } label: { SoonWords(name: name, meta: meta) }
            .buttonStyle(SoonStyle())
            .trackerLabel(ChallengeRowReading.color(challenge, trackers: store.trackers))
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityValue(Text(verbatim: meta))
            .opens(.challenge(uri: item.uri))
    }
}

private struct SoonWords: View {
    let name: String
    let meta: String
    @Environment(\.trackerLabel) private var label

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: name).type(.row, weight: .heavy).foregroundStyle(Palette.ink)
            Spacer(minLength: Space.s2)
            if !meta.isEmpty { Text(verbatim: meta).type(.caption, weight: .semibold).foregroundStyle(label.palette.inkDeep) }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14)
        .padding(.vertical, Space.s3)
        .frame(maxWidth: .infinity, minHeight: 96, maxHeight: .infinity, alignment: .topLeading)
        .background(label.palette.tint, in: .rounded(20))
    }
}

private struct SoonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rounded(20)).pressState(configuration.isPressed, in: .rounded(20))
    }
}
