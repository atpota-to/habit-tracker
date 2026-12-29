// What an Atmosphere Group's page is made of (docs/ios/port/
// 13-screens-social-you.md §6.10; `AtGroupPage.jsx`): the head and joining,
// its challenges before it can have any, its members, people waiting to join,
// its rules, and leaving. Its names, about, messages and rules are strangers'
// words, so each is drawn as it stands: no Markdown, no links.

import SwiftUI
import TrackerKit

// MARK: - The head and joining

struct AtGroupHead: View {
    let model: AtGroupPageModel
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // Its picture goes over the words at the largest text sizes.
        let side = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s3)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.s4))
        VStack(alignment: .leading, spacing: Space.s4) {
            side {
                GroupFace(did: model.did, name: model.name, cid: model.avatarCid, size: .s60)
                VStack(alignment: .leading, spacing: Space.s1) {
                    if let handle = model.handle {
                        quiet(HandleBreaks.text("@\(handle)"))
                            .accessibilityLabel(Text(verbatim: "@\(handle)"))
                            // The picture's initials are the name again.
                            .alsoCovers { [isUnder = textSize.isAccessibilitySize] words in
                                let side = AvatarSize.s60.diameter
                                return isUnder
                                    ? CGRect(x: words.minX, y: words.minY - Space.s3 - side, width: side, height: side)
                                    : CGRect(x: words.minX - Space.s4 - side, y: words.minY, width: side, height: side)
                            }
                    }
                    if !model.about.isEmpty {
                        Text(verbatim: model.about).type(.body).foregroundStyle(Palette.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    if let site = model.site { SiteLink(words: site.words, url: site.url) }
                    if !model.policyLabel.isEmpty { quiet(model.policyLabel) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if model.showsJoin { JoinGroup(model: model) }
        }
        .padding(.horizontal, 6)
    }

    private func quiet(_ words: String) -> some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
    }
}

/// Its website, in the browser. The model leaves out what isn't a web address.
private struct SiteLink: View {
    let words: String
    let url: URL
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { openURL(url) } label: {
            Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                // As high as a finger, in the lines' own height.
                .padding(.vertical, Space.s3)
                .contentShape(.rect)
                .padding(.vertical, -Space.s3)
        }
        .buttonStyle(.plain)
        .accessibilityRemoveTraits(.isButton)
        .accessibilityAddTraits(.isLink)
    }
}

/// How you stand with it: one thing to press, and the line that says how
/// joining works here.
private struct JoinGroup: View {
    let model: AtGroupPageModel
    /// Whether the page its button was pressed on is still up; nil once that is
    /// answered with this here.
    @State private var pressedHere: (() -> Bool)?
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router

    var body: some View {
        let standing = model.standing, hint = model.joinWaits ?? ""
        VStack(alignment: .leading, spacing: Space.s2) {
            if let action = standing.action {
                FlowLayout(spacing: Space.s3, lineSpacing: Space.s2) {
                    Button(action, action: press)
                        .buttonStyle(.concept(standing.isQuiet ? .secondary : .primary, busy: model.doing == .join, busyLabel: standing.busyLabel,
                                              waits: !sync.online))
                        .accessibilityHint(Text(verbatim: hint))
                    if standing.canTurnDown {
                        Button(AtGroupPage.turnDown, action: turnDown)
                            .buttonStyle(.concept(.text, busy: model.doing == .turnDown, waits: !sync.online))
                            .accessibilityHint(Text(verbatim: hint))
                    }
                }
            }
            if !model.joinLine.isEmpty { line(model.joinLine) }
            if let waits = model.joinWaits { line(waits).saysOnAppear(waits) }
        }
        // Once you're in, all of it goes, a moment after the answer, and VoiceOver
        // goes to the title. What was pressed is read here, since a view that has
        // gone has only what it began with.
        .onDisappear { [pressedHere] in if let pressedHere, pressedHere() { router.focus.focusTitle() } }
    }

    private func line(_ words: String) -> some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
    }

    // What was pressed may go while the rest stays: to the title too.

    private func press() {
        pressedHere = router.pageHere()
        Task {
            await model.press()
            guard model.showsJoin, !model.isComingIn else { return }
            pressedHere = nil
            if model.standing.action == nil { router.focus.focusTitle() }
        }
    }

    private func turnDown() {
        Task {
            await model.turnDown()
            if !model.standing.canTurnDown { router.focus.focusTitle() }
        }
    }
}

// MARK: - What it is doing together

/// Before the group has anywhere to keep its challenges.
struct NoTracking: View {
    let model: AtGroupPageModel
    let canSetUp: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        GroupsSection(title: AtGroupPage.challengesTitle) {
            GroupsLine(AtGroupPage.noTracking(canSetUp: canSetUp)).clearOfFoot(canSetUp ? .phone : layout)
            if canSetUp {
                Button(AtGroupPage.setUp.label) { Task { await model.setUp() } }
                    .buttonStyle(.concept(.secondary, size: .sm, busy: model.doing == .setUp, busyLabel: AtGroupPage.setUp.busy, waits: !sync.online))
                    .accessibilityHint(Text(verbatim: sync.online ? "" : AtGroupPage.needsConnection))
                    .padding(.top, Space.s3)
                    .padding(.bottom, Space.s2)
            }
        }
    }
}

// MARK: - Its members

struct AtGroupMemberList: View {
    let model: AtGroupPageModel
    /// Where in `removable` the person asked about stands.
    @State private var askedAt: Int?
    /// Whose Remove VoiceOver is on.
    @AccessibilityFocusState private var focused: String?
    @Environment(\.layoutMode) private var layout
    @Environment(AppRouter.self) private var router

    var body: some View {
        GroupsSection(title: AtGroupPage.membersTitle) {
            switch model.membersState {
            case .loading:
                LoadingRegion(label: GroupPage.membersLoading) { SkeletonText(lines: 2) }
                    .padding(.horizontal, 6).padding(.top, Space.s2).clearOfFoot(layout)
            case .failed: GroupReadFailed(GroupPage.membersFailed) { model.retry() }.clearOfFoot(layout)
            // A group whose members aren't yours to see has no such section.
            case .closed: EmptyView()
            case .list:
                ConceptList(label: AtGroupPage.membersTitle) {
                    ForEach(model.members) { AtGroupMemberRow(model: model, member: $0, focus: $focused) }
                }
                let notes = [model.unconfirmed, model.isPartial ? GroupPage.partial : nil].compactMap(\.self)
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 0) { ForEach(notes, id: \.self) { GroupsLine($0) } }.clearOfFoot(layout)
                }
            }
        }
        .onChange(of: model.sheet) { was, now in
            if case .confirm(.remove(let did, _)) = now { askedAt = removable.firstIndex(of: did) }
            if now == nil, case .confirm(.remove(let did, _)) = was { moveOn(from: did) }
        }
    }

    private var removable: [String] { model.members.filter(\.mayRemove).map(\.id) }

    /// As a private group's: the row takes its Remove with it, so VoiceOver goes
    /// on to the next one's, else the last one's, else the title.
    private func moveOn(from did: String) {
        let left = removable
        guard let at = askedAt, !left.contains(did) else { return }
        Task {
            // Once the sheet that asked is down: it hands focus back first.
            try? await Task.sleep(for: .milliseconds(600))
            if left.isEmpty { router.focus.focusTitle() } else { focused = left[min(at, left.count - 1)] }
        }
    }
}

private struct AtGroupMemberRow: View {
    let model: AtGroupPageModel
    let member: AtGroupPageModel.Member
    let focus: AccessibilityFocusState<String?>.Binding
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let subtitle = member.subtitle.isEmpty ? nil : member.subtitle
        if member.isYou {
            ListRow(title: member.title, subtitle: subtitle) { Avatar(name: member.title, initials: DesignStrings.you, size: .s36, tone: .ink) }
        } else if member.mayRoles || member.mayRemove {
            ListRow(title: member.title, subtitle: subtitle, target: target) { PersonFace(person: member.person) } trailing: { controls }
                .opens(.profile(actor: member.id, tab: nil))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if member.mayRemove { Button(AtGroupPage.remove, role: .destructive) { model.openRemove(member) } }
                }
        } else {
            ListRow(title: member.title, subtitle: subtitle, target: target) { PersonFace(person: member.person) }
                .opens(.profile(actor: member.id, tab: nil))
        }
    }

    private var controls: some View {
        let side = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let style = ConceptButtonStyle.concept(.text, size: .sm, waits: !sync.online)
        let hint = Text(verbatim: sync.online ? "" : AtGroupPage.needsConnection)
        return side {
            if member.mayRoles {
                Button(AtGroupPage.roles) { model.openRoles(member) }
                    .buttonStyle(style)
                    .accessibilityLabel(Text(verbatim: AtGroupPage.rolesSpoken(member.title)))
                    .accessibilityHint(hint)
            }
            if member.mayRemove {
                Button(AtGroupPage.remove) { model.openRemove(member) }
                    .buttonStyle(style)
                    .accessibilityLabel(Text(verbatim: GroupPage.removeSpoken(member.title)))
                    .accessibilityHint(hint)
                    .accessibilityFocused(focus, equals: member.id)
            }
        }
    }

    private var target: ActionTarget { .perform { router.openProfile(member.id, hint: member.person.asHint) } }
}

extension View {
    /// A line that ends a section: iPad's card leaves room for a row at its
    /// foot, which is too little for one.
    func clearOfFoot(_ layout: LayoutMode) -> some View { padding(.bottom, layout == .phone ? 0 : Space.s3) }
}

/// Someone's face in one of the group's rows.
struct PersonFace: View {
    let person: BskyProfile

    var body: some View {
        Avatar(name: person.displayName.isEmpty ? person.handle.isEmpty ? "?" : person.handle : person.displayName, size: .s36,
               imageURL: URL(string: person.avatar))
    }
}

private extension BskyProfile {
    var asHint: PersonRef { PersonRef(did: did, handle: handle, name: displayName, avatar: avatar) }
}

// MARK: - Waiting to join

struct AtGroupRequestList: View {
    let model: AtGroupPageModel
    let requests: AtGroupPageModel.Requests
    /// Whose Let in VoiceOver is on; "" is the line that nobody is waiting.
    @AccessibilityFocusState private var focused: String?

    var body: some View {
        GroupsSection(title: AtGroupPage.requestsTitle, carded: false) {
            switch requests {
            case .loading: LoadingRegion(label: AtGroupPage.requestsLoading) { SkeletonText(lines: 1) }.padding(.horizontal, 6).padding(.top, Space.s2)
            case .failed: GroupReadFailed(AtGroupPage.requestsFailed) { model.retry() }
            case .list([]): GroupsLine(AtGroupPage.noRequests).accessibilityFocused($focused, equals: "")
            case .list(let waiting):
                VStack(spacing: 0) {
                    ForEach(waiting) { request in
                        AtGroupRequestRow(model: model, request: request, focus: $focused) { answer(request, $0) }
                            .padding(.top, request.id == waiting.first?.id ? 0 : Space.s1)
                            .padding(.bottom, Space.s3)
                            .hairline(.bottom, request.id == waiting.last?.id ? .clear : Palette.rule)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: AtGroupPage.requestsTitle))
            }
        }
    }

    /// The row goes with its answer: VoiceOver goes on to the next one's Let in,
    /// else to the line that nobody is left.
    private func answer(_ request: AtGroupPageModel.Request, _ lettingIn: Bool) {
        let at = waiting.firstIndex { $0.id == request.id } ?? 0
        Task {
            if lettingIn { await model.letIn(request) } else { await model.turnAway(request) }
            let left = waiting
            guard !left.contains(where: { $0.id == request.id }) else { return }
            // Once the rows have closed up.
            try? await Task.sleep(for: .milliseconds(50))
            focused = left.isEmpty ? "" : left[min(at, left.count - 1)].id
        }
    }

    private var waiting: [AtGroupPageModel.Request] {
        if case .list(let waiting) = model.requests { waiting } else { [] }
    }
}

/// Who asks and what they wrote; the two answers go under it, so the message
/// keeps the row's width.
private struct AtGroupRequestRow: View {
    let model: AtGroupPageModel
    let request: AtGroupPageModel.Request
    let focus: AccessibilityFocusState<String?>.Binding
    let answer: (_ lettingIn: Bool) -> Void
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let answering = model.answering?.did == request.id ? model.answering : nil
        let hint = Text(verbatim: sync.online ? "" : AtGroupPage.needsConnection)
        VStack(alignment: .leading, spacing: 0) {
            ListRow(title: request.title, subtitle: request.subtitle.isEmpty ? nil : request.subtitle,
                    target: .perform { router.openProfile(request.id, hint: request.person.asHint) }) {
                PersonFace(person: request.person)
            }
            .opens(.profile(actor: request.id, tab: nil))
            FlowLayout(spacing: Space.s2) {
                Button(AtGroupPage.letIn.label) { answer(true) }
                    .buttonStyle(.concept(.primary, size: .sm, busy: answering?.isLettingIn == true, busyLabel: AtGroupPage.letIn.busy, waits: !sync.online))
                    .accessibilityLabel(Text(verbatim: AtGroupPage.letInSpoken(request.title)))
                    .accessibilityHint(hint)
                    .accessibilityFocused(focus, equals: request.id)
                Button(AtGroupPage.turnDown) { answer(false) }
                    .buttonStyle(.concept(.text, size: .sm, busy: answering?.isLettingIn == false, waits: !sync.online))
                    .accessibilityLabel(Text(verbatim: AtGroupPage.turnDownSpoken(request.title)))
                    .accessibilityHint(hint)
            }
            // In line with the words, where they stand beside a face.
            .padding(.leading, 6 + (textSize.isAccessibilitySize ? 0 : AvatarSize.s36.diameter + Space.s3))
            .padding(.trailing, 6)
        }
    }
}

// MARK: - Its rules

struct AtGroupRuleList: View {
    let rules: [AtGroupRule]

    var body: some View {
        GroupsSection(title: AtGroupPage.rulesTitle, carded: false) {
            VStack(alignment: .leading, spacing: Space.s2) {
                ForEach(Array(rules.enumerated()), id: \.element.id) { i, rule in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: "\(i + 1).")
                        Text("\(Text(verbatim: rule.title).font(TypeRole.secondary.font(weight: .bold)).foregroundStyle(Palette.ink))\(Text(verbatim: AtGroupPage.ruleText(rule)))")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .type(.secondary)
                    .foregroundStyle(Palette.ink2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(i + 1). \(rule.title)\(AtGroupPage.ruleText(rule))"))
                }
            }
            .padding(.top, Space.s1)
            .padding(.horizontal, 6)
        }
    }
}

// MARK: - The foot

/// A small line that is only for information.
struct AtGroupSmall: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
    }
}

struct LeaveAtGroup: View {
    let model: AtGroupPageModel
    @Environment(\.layoutMode) private var layout
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Button(AtGroupPage.leaveLabel) { model.openLeave() }
                .buttonStyle(.concept(.secondary, size: layout == .phone ? .lg : .md, full: layout == .phone, icon: .leave, waits: !sync.online))
                .accessibilityHint(Text(verbatim: sync.online ? "" : AtGroupPage.leaveOffline))
            if !sync.online {
                Text(verbatim: AtGroupPage.leaveOffline).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                    .saysOnAppear(AtGroupPage.leaveOffline)
            }
        }
    }
}
