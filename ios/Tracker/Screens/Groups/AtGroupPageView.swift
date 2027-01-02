// An Atmosphere Group's page (docs/ios/port/13-screens-social-you.md §6.10;
// `src/screens/groups/AtGroupPage.jsx`): what the group says about itself and
// how you stand with it, then for whoever is in it its challenges, who is
// waiting, its members and rules, and what your roles let you change. A phone
// has it all in one column; an iPad has the running of it in the rail.
//
// `AtGroupParts` and `AtGroupManage` draw the parts. The sheets that run the
// group are in files of their own; asking to join and the questions are here.

import SwiftUI
import TrackerKit

/// Where `.group(uri:)` leads: a circle's page by its space, and an
/// Atmosphere Group's by its handle, its DID or its tracker space.
struct GroupDestination: View {
    let uri: String
    /// Whose space it is. Leaving or deleting the group takes that from the
    /// store before its page has gone, so it is kept.
    @State private var owner: String?
    @Environment(\.social) private var social

    var body: some View {
        let known = social?.groups.group(ofSpace: uri)
        Group {
            if let group = owner ?? known {
                AtGroupPageView(ref: group)
            } else if SpaceURI.isSpace(uri) {
                GroupPageView(uri: uri)
            } else {
                AtGroupPageView(ref: uri)
            }
        }
        .onChange(of: known, initial: true) { _, known in if let known { owner = known } }
    }
}

struct AtGroupPageView: View {
    /// Its handle or its DID.
    let ref: String
    @Environment(\.social) private var social

    var body: some View {
        if let social { AtGroupScreen(social, ref: ref).id(ref) }
    }
}

private struct AtGroupScreen: View {
    private let social: SocialContext
    @State private var model: AtGroupPageModel
    /// Invite people's: who is picked and the message stay while the page does.
    @State private var invites: AtGroupInvitesModel?
    @Environment(\.layoutMode) private var layout
    @Environment(\.services) private var services
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    init(_ social: SocialContext, ref: String) {
        self.social = social
        _model = State(initialValue: AtGroupPageModel(social, ref: ref))
    }

    var body: some View {
        Group {
            switch model.body {
            case .off(let hostLacksSpaces): missing(AtGroupPage.off(hostLacksSpaces: hostLacksSpaces))
            case .notFound:
                missing(AtGroupPage.missing) {
                    Button(AtGroupPage.allGroups) { router.openGroups() }.buttonStyle(.concept(.secondary))
                }
            case .unreached:
                GroupsPage(title: model.title) {
                    GroupReadFailed(AtGroupPage.profileFailed, busy: model.isLooking) { model.retry() }
                }
            case .page: page
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.did, initial: true) { _, did in invites = did.map { AtGroupInvitesModel(social, group: $0) } }
        .sheet(item: $model.sheet) { sheet in
            if let group = model.did { over(sheet, group) }
        }
        #if DEBUG
        .modifier(PreviewSheet.OverGroup(model: model))
        #endif
    }

    // MARK: Where there is no group

    private func missing(_ words: (title: String, text: String), @ViewBuilder actions: () -> some View = { EmptyView() }) -> some View {
        GroupsPage(title: model.title) {
            EmptyState(title: words.title, message: words.text, live: true, actions: actions)
        }
    }

    // MARK: The page

    private var page: some View {
        GroupsPage(title: model.title, kicker: model.kicker) {
            PageColumns {
                MainColumn {
                    VStack(alignment: .leading, spacing: layout == .phone ? Space.s4 : Space.s6) {
                        head
                        challenges
                        if layout == .phone { waiting }
                        if model.isIn { AtGroupMemberList(model: model) }
                        if !model.rules.isEmpty { AtGroupRuleList(rules: model.rules) }
                        if layout == .phone {
                            running
                            SpaceNote(model.note).padding(.top, -Space.s2)
                            if model.isIn { LeaveAtGroup(model: model).padding(.top, Space.s2) }
                            beta
                        }
                    }
                }
                if layout == .desktop {
                    Rail(label: AtGroupPage.railLabel) {
                        if model.run != nil || model.requests != nil {
                            ConceptCard {
                                VStack(alignment: .leading, spacing: Space.s4) {
                                    waiting
                                    running
                                }
                            }
                        }
                        ConceptCard {
                            VStack(alignment: .leading, spacing: Space.s4) {
                                SpaceNote(model.note).padding(.top, -Space.s2)
                                beta
                                if model.isIn { LeaveAtGroup(model: model) }
                            }
                        }
                    }
                }
            }
        }
        .toolbar {
            if let report {
                ToolbarItem(placement: .topBarTrailing) { MoreMenu(label: AtGroupPage.moreLabel, items: [report]) }
            }
        }
        .pullsToRefresh {
            model.retry()
            await store.refresh()
        }
    }

    @ViewBuilder private var head: some View {
        if model.head == .loading {
            LoadingRegion(label: model.loadingLabel) { SkeletonText(lines: 3) }.padding(.horizontal, 6)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                AtGroupHead(model: model)
                if model.head == .failed { GroupReadFailed(AtGroupPage.profileFailed) { model.retry() } }
            }
        }
    }

    @ViewBuilder private var challenges: some View {
        switch model.challenges {
        case nil: EmptyView()
        case .noTracking(let canSetUp): NoTracking(model: model, canSetUp: canSetUp)
        case .list(let space, let challenges, let state):
            GroupChallengeList(kind: .group, challenges: challenges, state: state, spaceUri: space, canStart: true) { model.retry() }
        }
    }

    @ViewBuilder private var waiting: some View {
        if let requests = model.requests { AtGroupRequestList(model: model, requests: requests) }
    }

    @ViewBuilder private var running: some View {
        if let run = model.run { RunAtGroup(model: model, run: run) }
    }

    private var beta: some View { AtGroupSmall(AtGroupCopy.beta) }

    /// What strangers wrote here can be reported (C-298), by whoever doesn't
    /// run it. While your place in it is still read, nobody can say who that is.
    private var report: MenuItem? {
        guard model.did != nil, model.head != .loading, model.standing != .reading, model.run == nil else { return nil }
        return ReportItems.item(
            target: ReportTarget(type: ReportType.account.rawValue, did: model.did, handle: model.handle, name: model.name),
            viewerDid: store.did, label: AtGroupPage.reportLabel, services: services, router: router)
    }

    // MARK: What is over it

    @ViewBuilder private func over(_ sheet: AtGroupPageModel.Sheet, _ group: String) -> some View {
        switch sheet {
        case .ask: AskToJoinSheet(model: model)
        case .confirm(let confirm): AtGroupConfirm(model: model, confirm: confirm)
        case .memberRoles(let did, let name): MemberRolesSheet(social, group: group, did: did, name: name)
        case .run(let row):
            switch row {
            case .details: GroupDetailsSheet(social, group: group)
            case .joinPolicy: JoinPolicySheet(social, group: group)
            case .visibility: GroupVisibilitySheet(social, group: group)
            case .listing: GroupListingSheet(social, group: group)
            case .roles: GroupRolesSheet(social, group: group)
            case .rules: GroupRulesSheet(social, group: group)
            case .tracking: GroupTrackingSheet(social, group: group)
            case .invite: if let invites { InvitePeopleSheet(model: invites) }
            case .invitesOut: InvitesOutSheet(social, group: group)
            // It opens nothing: `AtGroupPageModel.open` does it.
            case .setUp: EmptyView()
            }
        }
    }
}

// MARK: - Asking to join, and the questions

/// Ask to join, with a message its admins see.
private struct AskToJoinSheet: View {
    @Bindable var model: AtGroupPageModel
    @Environment(SyncStatus.self) private var sync
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        let words = AtGroupPage.ask(model.name)
        SheetScaffold(title: words.title, description: words.line) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ConceptTextArea(label: AtGroupPage.messageLabel, text: $model.message, minLines: 3, maxLength: AtGrp.messageMax, startsTyping: hasKeyboard)
                if !sync.online { SheetLine(AtGroupPage.needsConnection) }
            }
        } footer: {
            Button("Cancel") { model.sheet = nil }.buttonStyle(.concept(.secondary))
            Button(words.go) { Task { await model.sendRequest() } }
                .buttonStyle(.concept(.primary, full: true, busy: model.doing == .join, busyLabel: words.busy, waits: !sync.online))
                .accessibilityHint(Text(verbatim: sync.online ? "" : AtGroupPage.needsConnection))
        }
    }
}

/// Leaving the group, taking someone out of it, or deleting it.
private struct AtGroupConfirm: View {
    let model: AtGroupPageModel
    let confirm: AtGroupPage.Confirm
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    /// What it is called as the question was put: leaving and deleting can take
    /// the name away before the sheet.
    @State private var group: String

    init(model: AtGroupPageModel, confirm: AtGroupPage.Confirm) {
        self.model = model
        self.confirm = confirm
        _group = State(initialValue: model.name)
    }

    var body: some View {
        let ask = confirm.ask(group)
        ConfirmSheet(
            title: ask.title, message: ask.message, keep: ConfirmAnswer(ask.keep) { model.sheet = nil },
            confirm: ConfirmAnswer(ask.go, waits: !sync.online) {
                let here = router.pageHere()
                guard await model.carryOut(confirm) else { return }
                if here() { router.goBack(fallback: Paths.groupsPath) } else { model.stay(after: confirm) }
            }, busyLabel: ask.busy,
            body: { if !sync.online { SheetLine(confirm.offline) } })
    }
}
