// Groups and challenges' "Groups" (docs/ios/port/13-screens-social-you.md
// §6.10; `src/screens/groups/AtGroupsSection.jsx`,
// `src/hooks/useAtGroups.js#useAtGroups`, `#useFindGroups`): your Atmosphere
// Groups, the invites waiting, groups to find, and Join a group by its handle.
// The groups are `AtGroupStore`'s and the words `AtGroupsList`'s.

import Foundation
import Observation

@MainActor @Observable public final class AtGroupsListModel {
    /// A group, one that invited you, or one to find.
    public struct Row: Sendable, Hashable, Identifiable {
        public var did: String
        /// What opens its page: its handle, else its DID.
        public var ref: String
        public var name: String
        /// Its picture (`AtGroupPictures`); nil for none.
        public var avatarCid: String?
        /// "" for none.
        public var line: String
        public var id: String { did }
    }

    /// What stands under the invites.
    public enum Body: Sendable, Hashable {
        case loading, failed
        /// Read, and there are none.
        case none
        case rows([Row])
    }

    /// Join a group is up.
    public var isJoining = false
    /// Its field, kept while it is closed.
    public var typed = ""
    private var hasTried = false

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()

    public init(_ cx: SocialContext) { self.cx = cx }

    private struct Ask: Equatable { var did: String?, isShown: Bool }

    public func start() {
        guard !watch.isRunning else { return }
        // They were read at sign-in: again as the page opens, so an invite or a
        // join from another app shows.
        if cx.groups.status == .ready { Task { [groups = cx.groups] in await groups.refresh() } }
        watch.follow({ [weak self] in self.map { Ask(did: $0.cx.store.did, isShown: $0.isShown) } }) { [weak self] ask in
            guard let self, ask?.isShown == true else { return }
            Task { [groups = cx.groups] in await groups.loadDiscover() }
        }
        watch.followMemberCounts(cx)
    }

    public func stop() { watch.stop() }

    /// Reads the groups, the invites and Find a group again.
    public func refresh() async {
        await cx.groups.refresh()
        await cx.groups.loadMemberCounts()
        await cx.groups.loadDiscover()
    }

    // MARK: The section

    /// Whether this account can have any; nothing is drawn until that is known.
    public var isShown: Bool { ![.idle, .off].contains(cx.groups.status) }

    public var body: Body {
        let rows = cx.groups.mine.filter { !isOut(of: $0) }.map(row)
        guard rows.isEmpty else { return .rows(rows) }
        return switch cx.groups.status {
        // The web waits here for as long as there is no signal (C-294).
        case .waiting where !cx.sync.online: .failed
        case .idle, .off, .waiting, .loading: .loading
        case .error: .failed
        case .ready: .none
        }
    }

    public var invites: [Row] { cx.groups.invites.map { row($0.group, line: AtGroupsList.inviteLine($0.message)) } }

    /// The sign-in is from before groups.
    public var needsGrant: Bool { !cx.groups.hasGrant }

    /// Groups to join; empty until a read has come back with some. They stay
    /// up while they are read again.
    public var found: [Row] {
        let groups = cx.groups
        let sources = groups.groups.mapValues { AtGroupFindSource(handle: $0.handle, profile: $0.profile, isReadable: $0.profileState == .ready) }
        return AtGroups.findRows(list: groups.discover.list, groups: sources, mine: groups.mine, invites: groups.invites.map(\.group),
                                 blocked: Set(cx.store.blockedDids))
            .prefix(AtGroupsList.findMax)
            .map { Row(did: $0.did, ref: $0.handle ?? $0.did, name: $0.name, avatarCid: AtGroupProfile.cid(of: $0.avatar), line: $0.line) }
    }

    /// Your host may go on listing the space of a group you left, with nothing
    /// of yours in it, and one that put you out: the group's own list has the
    /// say, once it was read. The web lists them still (web-faults.md AQ).
    private func isOut(of did: String) -> Bool {
        guard let entry = cx.groups.groups[did] else { return false }
        return switch entry.rosterState {
        case .closed: true
        case .ready: entry.roster?.member(cx.store.did) == nil
        case .idle, .loading, .refused, .error: false
        }
    }

    private func row(_ did: String) -> Row {
        let entry = cx.groups.groups[did], roster = entry?.roster, me = roster?.member(cx.store.did)
        return row(did, line: AtGroups.rowLine(roles: roster?.rolesWords(me) ?? "", count: entry?.memberCount,
                                               state: me?.isConfirmed == false ? .confirm : .member))
    }

    private func row(_ did: String, line: String) -> Row {
        let entry = cx.groups.groups[did]
        return Row(did: did, ref: entry?.handle ?? did, name: AtGroups.name(entry?.profile, handle: entry?.handle),
                   avatarCid: entry?.profile?.avatarCid, line: line)
    }

    // MARK: Join a group

    /// What is wrong with the handle, once it was tried.
    public var problem: String? { hasTried ? AtGroupsList.handleProblem(typed) : nil }

    /// What to open the group's page by; nil where the handle has to be put
    /// right first, and focus goes back to it.
    public func openTyped() -> String? {
        guard AtGroupsList.handleProblem(typed) == nil else {
            hasTried = true
            return nil
        }
        let ref = AtGroups.cleanRef(typed)
        isJoining = false
        typed = ""
        hasTried = false
        return ref
    }
}
