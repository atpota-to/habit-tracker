// Inviting people to a group, and the invites it has out (docs/ios/port/
// 13-screens-social-you.md §6.10; `AtGroupPage.jsx#InviteSheet`,
// `GroupAdminSheets.jsx#InvitesSentSheet`).

import Observation

/// Invite people. Who is picked and the message are kept while the page lives,
/// so its page holds one of these.
@MainActor @Observable public final class AtGroupInvitesModel: AtGroupSheetModel {
    public let desk: AtGroupDesk
    public let picker: PeoplePickerModel
    public var message = ""
    @ObservationIgnored private let watch = SocialWatch()

    public init(_ cx: SocialContext, group: String) {
        desk = AtGroupDesk(cx, group, offers: { $1.invite })
        picker = PeoplePickerModel(cx, verb: .invite)
    }

    public func start() {
        desk.start()
        picker.start()
        guard !watch.isRunning else { return }
        // Nobody it let in already is offered, or stays picked.
        watch.follow({ [weak self] in Set(self?.desk.roster?.members.map(\.did) ?? []) }) { [picker] inside in
            picker.exclude = inside
            picker.hold(picker.state.chosen.filter { !inside.contains($0.did) })
        }
    }

    public func stop() {
        desk.stop()
        picker.stop()
        watch.stop()
    }

    public var words: AtGroupSheet { AtGroupAdmin.invite(desk.name, people: picker.state.chosen.count) }
    public var canSend: Bool { !picker.state.chosen.isEmpty }

    /// Invites them one at a time. It stops at one that couldn't be, and stays
    /// with whoever wasn't sent theirs, as it does with someone picked meanwhile.
    public func send() async -> AtGroupSheetNext {
        let people = picker.state.chosen
        guard !people.isEmpty,
              let sent = await desk.send({ await desk.cx.groups.invite(desk.group, people.map(\.did), message: message) }) else { return .stay }
        if let words = AtGroupAdmin.invited(sent, of: people) { desk.say(words, .success) }
        let gone = Set(people.prefix(sent).map(\.did))
        picker.hold(picker.state.chosen.filter { !gone.contains($0.did) })
        guard sent == people.count, picker.state.chosen.isEmpty else { return .stay }
        message = ""
        return .close
    }
}

/// Invites waiting: the ones it has out, each to take back.
@MainActor @Observable public final class AtGroupInvitesOutModel: AtGroupSheetModel {
    public enum Body: Sendable, Equatable {
        case reading
        /// `busy`: Try again is running.
        case failed(busy: Bool)
        /// Its host doesn't list them, or not to this account.
        case refused
        case none
        case rows([Row])
    }

    public struct Row: Sendable, Equatable, Identifiable {
        /// The invite's own address, which is what taking it back deletes.
        public var id: String
        public var did: String?
        public var name: String
        public var subtitle: String
        /// For their face; blank until it is read.
        public var person: BskyProfile

        public init(id: String, did: String?, name: String, subtitle: String, person: BskyProfile) {
            self.id = id
            self.did = did
            self.name = name
            self.subtitle = subtitle
            self.person = person
        }
    }

    public let desk: AtGroupDesk
    /// The one being taken back.
    public private(set) var takingBack: String?
    private let people: PeopleNamesModel

    public init(_ cx: SocialContext, group: String) {
        desk = AtGroupDesk(cx, group, offers: { $1.invite }, holds: { $0.sentState == .refused || $0.sent != nil }, ask: {
            _ = await cx.groups.loadInvitesSent(group)
            // A refusal is an answer.
            return [.ready, .refused].contains(cx.groups.groups[group]?.sentState)
        })
        people = PeopleNamesModel(cx) { cx.groups.groups[group]?.sent?.compactMap(\.invitee) ?? [] }
    }

    /// They are read again each time it opens.
    public func start() {
        desk.start()
        desk.read()
        people.start()
    }

    public func stop() {
        desk.stop()
        people.stop()
    }

    public var words: AtGroupSheet { AtGroupSheet(AtGroupAdmin.invitesOutTitle, go: AtGroupAdmin.done) }

    /// None is said only by an answer of now: not by what an earlier read left,
    /// where this one is still out or failed.
    public var body: Body {
        let sent = desk.entry?.sent ?? []
        if !sent.isEmpty { return .rows(sent.map(row)) }
        if desk.hasFailed { return .failed(busy: desk.isReading) }
        guard !desk.isReading else { return .reading }
        return switch desk.entry?.sentState {
        case .refused: .refused
        case .ready: .none
        default: .reading
        }
    }

    private func row(_ invite: AtGroupSentInvite) -> Row {
        let person = invite.invitee.map(people.person) ?? BskyProfile(did: "", handle: "", displayName: "", avatar: "")
        let words = AtGroupAdmin.inviteOutRow(message: invite.message, displayName: person.displayName, handle: person.handle)
        return Row(id: invite.uri, did: invite.invitee, name: words.title, subtitle: words.subtitle, person: person)
    }

    /// One at a time.
    public func takeBack(_ row: Row) async {
        guard !isSaving else { return }
        takingBack = row.id
        defer { takingBack = nil }
        _ = await desk.save(AtGroupAdmin.takenBack(row.name)) { await desk.cx.groups.revokeInvite(desk.group, uri: row.id) }
    }
}
