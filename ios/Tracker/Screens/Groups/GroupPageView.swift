// A circle's page (the code's private group, C-336; docs/ios/port/
// 13-screens-social-you.md §6.6; `src/screens/groups/GroupPage.jsx`; in D12's
// rows): its challenges, each with its standings read across its members (`GroupChallengeList`), and who is in it. Its owner adds and
// removes people, names it and deletes it, each over the network at once:
// offline those stay in reach and say why.

import SwiftUI
import TrackerKit

struct GroupPageView: View {
    /// The space's URI.
    let uri: String
    @Environment(\.social) private var social

    var body: some View {
        if let social { GroupScreen(social, uri: uri).id(uri) }
    }
}

private struct GroupScreen: View {
    @State private var model: GroupPageModel
    @Environment(\.layoutMode) private var layout
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router

    init(_ social: SocialContext, uri: String) {
        _model = State(initialValue: GroupPageModel(social, uri: uri))
    }

    var body: some View {
        Group {
            if let group = model.row { page(group) } else { missing }
        }
        .onAppear {
            model.start()
            if let handoff = router.hints.takeHandoff(model.uri) { model.take(waiting: handoff.people, name: handoff.name) }
        }
        .onDisappear { model.stop() }
    }

    // MARK: It isn't one of yours

    private var missing: some View {
        GroupsPage(title: GroupPage.missingTitle(waiting: model.isWaiting)) {
            if model.isWaiting {
                LoadingRegion(label: GroupPage.loading) { SkeletonText(lines: 3) }
            } else {
                EmptyState(title: GroupPage.missing.title, message: GroupPage.missing.text, live: true) {
                    Button("Groups and challenges") { router.openGroups() }.buttonStyle(.concept(.secondary))
                }
            }
        }
    }

    // MARK: The page

    private func page(_ group: GroupRow) -> some View {
        GroupsPage(title: model.title, kicker: GroupPage.kicker(members: group.members)) {
            PageColumns {
                MainColumn {
                    VStack(alignment: .leading, spacing: layout == .phone ? Space.s4 : Space.s6) {
                        GroupChallengeList(kind: .circle, challenges: group.challenges, state: group.challengesState, spaceUri: group.uri,
                                           canStart: model.isOwner) { model.group.retry() }
                        GroupMembers(model: model, group: group)
                        if layout == .phone {
                            SpaceNote(GroupPage.note).padding(.top, -Space.s2)
                            if model.isOwner { DeleteGroup(model: model).padding(.top, Space.s2) }
                        }
                    }
                }
                if layout == .desktop {
                    Rail(label: "About this circle") {
                        ConceptCard {
                            SpaceNote(GroupPage.note).padding(.top, -Space.s2)
                            if model.isOwner { DeleteGroup(model: model).padding(.top, Space.s4) }
                        }
                    }
                }
            }
        }
        .toolbar {
            if model.isUnnamed {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Name it") { model.openName() }
                        .buttonStyle(.concept(.secondary, size: .sm, waits: !sync.online))
                        .accessibilityLabel(Text(verbatim: sync.online ? "Name it" : "Name it (needs a connection)"))
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .pullsToRefresh { await store.refresh() }
        .onChange(of: group.memberList, initial: true) { model.membersChanged() }
        .sheet(item: $model.sheet, onDismiss: model.forgetPeople) { sheet in
            switch sheet {
            case .add: AddPeopleSheet(model: model)
            case .name: NameGroupSheet(model: model)
            case .confirm(let confirm): GroupConfirm(model: model, confirm: confirm)
            }
        }
    }
}

// MARK: - Its members

private struct GroupMembers: View {
    let model: GroupPageModel
    let group: GroupRow
    /// Where in `removable` the person asked about stands.
    @State private var askedAt: Int?
    /// Whose three dots VoiceOver is on.
    @AccessibilityFocusState private var focused: String?
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router

    var body: some View {
        GroupsSection(title: "Members") {
            switch GroupPage.members(known: group.memberList != nil, loaded: model.group.hasReadMembers,
                                      failed: model.group.didMembersFail, owner: model.isOwner) {
            case .loading: LoadingRegion(label: GroupPage.membersLoading) { SkeletonText(lines: 2) }.padding(.horizontal, 6).padding(.top, Space.s2)
            case .failed: GroupReadFailed(GroupPage.membersFailed) { model.group.retry() }
            case .closed: GroupsLine(GroupPage.membersClosed)
            case .list:
                ConceptList(label: "Members") {
                    ForEach(model.people.rows, id: \.did) { MemberRow(model: model, person: $0, focus: $focused) }
                }
            }
            if model.isOwner {
                FlowLayout(spacing: Space.s3, lineSpacing: Space.s2) {
                    Button("Add people") { model.openAdd() }
                        .buttonStyle(.concept(.secondary, size: .sm, icon: .invite, waits: !sync.online))
                        .accessibilityHint(Text(verbatim: sync.online ? "" : GroupPage.changeOffline))
                    if !sync.online { GroupsLine(GroupPage.changeOffline).saysOnAppear(GroupPage.changeOffline) }
                }
                .padding(.top, Space.s3)
                .padding(.bottom, Space.s2)
            } else {
                GroupsLine(GroupPage.notOwner)
            }
        }
        .onChange(of: model.sheet) { was, now in
            if case .confirm(.remove(let did, _)) = now { askedAt = removable.firstIndex(of: did) }
            if now == nil, case .confirm(.remove(let did, _)) = was { moveOn(from: did) }
        }
    }

    private var removable: [String] { model.people.rows.map(\.did).filter { $0 != store.did } }

    /// The row takes its three dots with it: VoiceOver goes on to the next one's,
    /// else the last one's, else the title.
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

private struct MemberRow: View {
    let model: GroupPageModel
    let person: BskyProfile
    let focus: AccessibilityFocusState<String?>.Binding
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router

    var body: some View {
        let you = person.did == store.did, words = GroupPage.memberRow(displayName: person.displayName, handle: person.handle, you: you)
        let value = person.did == model.authority ? ListRowValue(GroupPage.ownerWord) : nil
        if you {
            ListRow(title: words.title, value: value) { Avatar(name: words.title, initials: "You", size: .s36, tone: .ink) }
        } else if model.isOwner {
            ListRow(title: words.title, subtitle: words.subtitle, value: value, target: target) { avatar } trailing: {
                MoreMenu(label: GroupPage.moreFor(words.title), items: menu(words.title))
                    .accessibilityHint(Text(verbatim: sync.online ? "" : GroupPage.changeOffline))
                    .accessibilityFocused(focus, equals: person.did)
            }
            .opens(.profile(actor: person.did, tab: nil))
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Remove", role: .destructive) { remove(words.title) }
            }
        } else {
            ListRow(title: words.title, subtitle: words.subtitle, value: value, target: target) { avatar }.opens(.profile(actor: person.did, tab: nil))
        }
    }

    private var target: ActionTarget { .perform { router.openProfile(person.did, hint: hint) } }

    private func menu(_ name: String) -> [MenuItem] {
        [MenuItem(title: GroupPage.removeFrom(.circle), icon: .close, role: .destructive) { remove(name) }]
    }

    private var hint: PersonRef {
        PersonRef(did: person.did, handle: person.handle, name: person.displayName, avatar: person.avatar)
    }

    private var avatar: some View {
        Avatar(name: person.displayName.isEmpty ? person.handle.isEmpty ? "?" : person.handle : person.displayName, size: .s36,
               imageURL: URL(string: person.avatar))
    }

    private func remove(_ name: String) { model.openRemove(person.did, name: name) }
}

// MARK: - Deleting it

private struct DeleteGroup: View {
    let model: GroupPageModel
    @Environment(\.layoutMode) private var layout
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Button("Delete the circle") { model.openDelete() }
                .buttonStyle(.concept(.secondary, size: layout == .phone ? .lg : .md, full: true, icon: .close, waits: !sync.online))
                .accessibilityHint(Text(verbatim: sync.online ? "" : GroupPage.deleteOffline))
            if !sync.online {
                Text(verbatim: GroupPage.deleteOffline).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .saysOnAppear(GroupPage.deleteOffline)
            }
        }
    }
}

// MARK: - Its sheets

private struct AddPeopleSheet: View {
    let model: GroupPageModel
    @FocusState private var isSearching: Bool
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        let nobody = model.picker.state.chosen.isEmpty
        SheetScaffold(title: model.addTitle, description: AddMembersState.line) {
            VStack(alignment: .leading, spacing: Space.s4) {
                PeoplePicker(label: "Who to add", model: model.picker, focus: $isSearching)
                if model.addWaits { SheetLine(AddMembersState.offline) }
                PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: NewGroupState.membersNote) }
            }
        } footer: {
            Button("Cancel") { model.sheet = nil }.buttonStyle(.concept(.secondary))
            Button(AddMembersState.button) { Task { await model.sendPeople() } }
                .buttonStyle(.concept(.primary, full: true, busy: model.add.busy, busyLabel: AddMembersState.busyLabel, waits: model.addWaits))
                .accessibilityHint(Text(verbatim: model.addWaits ? AddMembersState.offline : ""))
                .disabled(nobody)
        }
        .onAppear { if hasKeyboard { isSearching = true } }
    }
}

private struct NameGroupSheet: View {
    @Bindable var model: GroupPageModel
    @FocusState private var isNaming: Bool
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        SheetScaffold(title: NameGroupState.title) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ConceptField(label: "Name", text: $model.typedName, prompt: "", error: model.name.error, maxLength: SpacesView.groupNameMax, focus: $isNaming)
                    .submitLabel(.done)
                    .onSubmit(save)
                if model.nameWaits { SheetLine(NameGroupState.offline) }
            }
        } footer: {
            Button("Cancel") { model.sheet = nil }.buttonStyle(.concept(.secondary))
            Button(NameGroupState.button, action: save)
                .buttonStyle(.concept(.primary, full: true, busy: model.name.busy, busyLabel: NameGroupState.busyLabel, waits: model.nameWaits))
                .accessibilityHint(Text(verbatim: model.nameWaits ? NameGroupState.offline : ""))
        }
        .onAppear { if hasKeyboard { isNaming = true } }
    }

    private func save() {
        Task { if await !model.saveName() { isNaming = true } }
    }
}

/// Removing someone, or deleting the group.
private struct GroupConfirm: View {
    let model: GroupPageModel
    let confirm: GroupPage.Confirm
    @Environment(AppRouter.self) private var router
    /// What it is called as the question was put: deleting takes the name away
    /// before the sheet.
    @State private var group: String

    init(model: GroupPageModel, confirm: GroupPage.Confirm) {
        self.model = model
        self.confirm = confirm
        _group = State(initialValue: model.title)
    }

    var body: some View {
        let ask = confirm.ask(group)
        ConfirmSheet(
            title: ask.title, message: ask.message, keep: ConfirmAnswer(ask.keep) { model.sheet = nil },
            confirm: ConfirmAnswer(ask.go, waits: model.confirmWaits) {
                let here = router.pageHere()
                if await model.carryOut(confirm), here() { router.goBack(fallback: Paths.groupsPath) }
            }, busyLabel: ask.busy,
            body: { if model.confirmWaits { SheetLine(confirm.offline) } })
    }
}
