// A private group's page (docs/ios/port/13-screens-social-you.md §6.6;
// `src/screens/groups/GroupPage.jsx`; in D12's rows): its challenges, each with
// its standings read across its members, and who is in it. Its owner adds and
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
                        GroupChallengeList(model: model, group: group)
                        GroupMembers(model: model, group: group)
                        if layout == .phone {
                            SpaceNote(GroupPage.note).padding(.top, -Space.s2)
                            if model.isOwner { DeleteGroup(model: model).padding(.top, Space.s2) }
                        }
                    }
                }
                if layout == .desktop {
                    Rail(label: "About this group") {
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

// MARK: - Its challenges

private struct GroupChallengeList: View {
    let model: GroupPageModel
    let group: GroupRow
    @Environment(\.layoutMode) private var layout
    @Environment(\.social) private var social
    @Environment(AppRouter.self) private var router

    var body: some View {
        GroupsSection(title: "Challenges") {
            if group.challenges.isEmpty {
                switch group.challengesState {
                case .loading: LoadingRegion(label: GroupPage.challengesLoading) { SkeletonText(lines: 2) }.padding(.horizontal, 6).padding(.top, Space.s2)
                case .error: GroupReadFailed(GroupPage.challengesFailed) { model.group.retry() }
                case .ready: GroupsLine(GroupPage.noChallenges)
                }
            } else if let social {
                VStack(spacing: 0) {
                    ForEach(Array(group.challenges.enumerated()), id: \.element.uri) { i, challenge in
                        GroupChallenge(social, challenge: challenge)
                            .padding(.top, i == 0 ? 0 : Space.s1)
                            .padding(.bottom, Space.s3)
                            .hairline(.bottom, i == group.challenges.count - 1 ? .clear : Palette.rule)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: GroupPage.challengesLabel))
            }
            if model.isOwner {
                Button(GroupPage.startOne) { router.openNewChallenge(group: group.uri) }
                    .buttonStyle(.concept(.secondary, size: .sm, icon: .plus))
                    .padding(.top, Space.s3)
                    .padding(.bottom, Space.s2)
            }
        }
    }
}

/// What couldn't be read, on the section's inset.
private struct GroupReadFailed: View {
    let failure: ReadFailure
    var busy = false
    let onRetry: () -> Void

    init(_ failure: ReadFailure, busy: Bool = false, onRetry: @escaping () -> Void) {
        self.failure = failure
        self.busy = busy
        self.onRetry = onRetry
    }

    var body: some View {
        ReadFailed(failure.online, offline: failure.offline, busy: busy, onRetry: onRetry)
            .padding(.horizontal, 6)
            .padding(.top, Space.s2)
    }
}

/// One of its challenges: the row, which opens its page, and under it the
/// standings as the members' repos have them.
private struct GroupChallenge: View {
    let challenge: RepoRecord
    @State private var asked: Asked
    @State private var board: GroupBoardModel
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.storeClock) private var clock

    /// What the board reads: the challenge as it changes, and, once it has
    /// ended, only when asked, so a group of long standing doesn't read every
    /// old league each time.
    @Observable final class Asked {
        var challenge: RepoRecord
        var isAsked = false
        @ObservationIgnored let clock: any StoreClock

        init(_ challenge: RepoRecord, clock: any StoreClock) {
            self.challenge = challenge
            self.clock = clock
        }

        var read: RepoRecord? {
            isAsked || Groups.phaseOf(challenge.challenge, now: clock.now(), cal: clock.cal) != .ended ? challenge : nil
        }
    }

    init(_ social: SocialContext, challenge: RepoRecord) {
        self.challenge = challenge
        let asked = Asked(challenge, clock: social.clock)
        _asked = State(initialValue: asked)
        _board = State(initialValue: GroupBoardModel(social) { asked.read })
    }

    var body: some View {
        MinuteClock { now in drawing(now) }
            .onChange(of: challenge) { _, challenge in asked.challenge = challenge }
            .onAppear { board.start() }
            .onDisappear { board.stop() }
    }

    private func drawing(_ now: Date) -> some View {
        let v = challenge.challenge
        let tracker = store.participation(forChallenge: challenge.uri)
            .flatMap { $0.value["tracker"]?.stringValue }.flatMap { store.tracker(byUri: $0) }
        let name = ChallengeRowReading.name(challenge)
        let color = ChallengeRowReading.color(challenge, tracker: tracker, trackers: store.trackers)
        let line = Groups.rowLine(v, now: now, words: DateWords(locale: clock.locale, cal: clock.cal), cal: clock.cal, viewer: store.unitsViewer)
        let ranked = board.ranked, place = SpacesView.groupPlace(ranked), reading = board.reading
        return VStack(alignment: .leading, spacing: 2) {
            ListRow(
                title: name,
                a11yValue: [line.words, place.map { "\($0.strong) \($0.rest)" } ?? ""].filter { !$0.isEmpty }.joined(separator: ", "),
                chevron: place == nil, target: .perform { router.openChallenge(challenge.uri, value: v) }
            ) {
                RowIcon(icon: ConceptIcon(ChallengeRowReading.glyph(v, tracker: tracker)), color: color)
            } subtitle: {
                ChallengeLine(line: line)
            } value: {
                if let place { ListRowValueText(value: ListRowValue(strong: place.strong, " \(place.rest)")) }
            }
            .opens(.challenge(uri: challenge.uri))
            foot(GroupPage.foot(
                v, ranked: ranked, loading: reading.loading, failed: reading.failed, partial: reading.partial, asked: asked.isAsked,
                hrefFor: { did, row in row.trackerUri ?? did }, now: now, cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer),
                 name: name, color: color)
                .padding(.horizontal, 6)
        }
    }

    @ViewBuilder private func foot(_ foot: GroupPage.Foot, name: String, color: TrackerLabel) -> some View {
        switch foot {
        case .ask:
            Button(GroupPage.askLabel) { asked.isAsked = true }
                .buttonStyle(.concept(.text, size: .sm))
                .accessibilityLabel(Text(verbatim: GroupPage.askSpoken(name)))
        case .loading:
            LoadingRegion(label: GroupPage.standingsLoading(name)) { SkeletonText(lines: 2) }
        case .failed:
            ReadFailed(GroupPage.standingsFailed.online, offline: GroupPage.standingsFailed.offline, busy: board.reading.loading) { board.retry() }
        case .line(let words): BoardLine(words)
        case .few(let words, let partial): BoardLine(words, partial: partial)
        case .board(let rows, let unit, let line, let partial):
            VStack(alignment: .leading, spacing: Space.s2) {
                Standings(rows: rows.map(standing), color: color, unit: unit.isEmpty ? nil : unit, compact: true, label: "Standings, \(name)")
                BoardLine(line, partial: partial)
            }
        }
    }

    /// A member's row opens their tracker in the group, else their profile.
    private func standing(_ row: GroupBoardRow) -> Standings.Row {
        Standings.Row(
            id: row.id, rank: row.rank, name: row.name, value: row.value, fraction: row.fraction, isYou: row.you,
            target: row.href.map { to in
                .perform { if to.hasPrefix("at://") { router.openTracker(to) } else { router.openProfile(to) } }
            })
    }
}

/// The line under a challenge's standings, and whether someone may be missing.
private struct BoardLine: View {
    let words: String
    let partial: Bool

    init(_ words: String, partial: Bool = false) {
        self.words = words
        self.partial = partial
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: words)
            if partial { Text(verbatim: GroupPage.partial) }
        }
        .type(.caption, weight: .semibold)
        .foregroundStyle(Palette.dim)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Its members

private struct GroupMembers: View {
    let model: GroupPageModel
    let group: GroupRow
    /// Where in `removable` the person asked about stands.
    @State private var askedAt: Int?
    /// Whose Remove VoiceOver is on.
    @AccessibilityFocusState private var focused: String?
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router

    var body: some View {
        GroupsSection(title: "Members") {
            switch GroupPage.members(known: group.memberList != nil, loaded: model.group.hasReadMembers, owner: model.isOwner) {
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

    /// The row takes its Remove with it: VoiceOver goes on to the next one's,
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
                Button("Remove") { remove(words.title) }
                    .buttonStyle(.concept(.text, size: .sm, waits: !sync.online))
                    .accessibilityLabel(Text(verbatim: GroupPage.removeSpoken(words.title)))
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
            Button("Delete the group") { model.openDelete() }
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

/// Why a sheet's button waits.
private struct SheetLine: View {
    let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .saysOnAppear(words)
    }
}
