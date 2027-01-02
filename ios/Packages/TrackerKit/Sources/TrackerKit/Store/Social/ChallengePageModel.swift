// What a challenge's page does (docs/ios/port/13-screens-social-you.md §7;
// `src/screens/challenge/Challenge.jsx`): it reads the challenge, its board, who
// is in it and whom it invites, and joins, invites, edits, leaves and deletes
// it. The records go through the store, so all but adding people to a group
// works offline. `ChallengePage` and the sheets' states have the words and the
// rules.
//
//     let page = ChallengePageModel(cx, uri: uri, given: value?.raw)
//     page.start()
//     switch page.state { case .page(let challenge): … }

import Foundation
import Observation

@MainActor @Observable public final class ChallengePageModel {
    /// Which sheet is up over the page.
    public enum Sheet: String, Sendable, Identifiable {
        case join, invite, edit, leave, delete

        public var id: Self { self }
    }

    /// What stands on the page.
    public enum State: Sendable, Hashable {
        case loading
        case unavailable(ChallengePage.Unavailable)
        /// A moderator hid it, or stopped showing its maker (web D-66).
        case takenDown(stopped: Bool)
        case page(ChallengeRef)
    }

    public let uri: String
    public let board: ChallengeBoardModel
    public let people: ChallengePeopleModel
    public let notes: ChallengeNotesModel
    /// Whom Invite is picking.
    public let picker: PeoplePickerModel
    public var sheet: Sheet?

    public private(set) var joining: JoinChallengeState?
    /// What Apple Health answered about the trackers it could count with.
    private var joinFacts: [String: HealthDeviceFacts] = [:]
    public private(set) var inviting: InvitePeopleState?
    public private(set) var editing: EditChallengeState?
    /// The copy made for it goes too, once you leave.
    public var dropsCopy = false
    /// You are being taken off it, or it is being deleted.
    public private(set) var isConfirming = false
    /// Your place in one that can't be shown is being cleared.
    public private(set) var isRemoving = false
    /// Up by one each time you join: focus goes to what the page offers next.
    public private(set) var joins = 0

    /// As it was when it was deleted or cleared: the page leaves showing that,
    /// not that it is gone.
    private var last: State?
    /// The question as it was answered, while its sheet goes.
    private var asked: ChallengePage.Leave?
    /// "You left …", taken down when you join again.
    @ObservationIgnored private var leftToast: Int?

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let record: ChallengeRecordModel
    @ObservationIgnored private let maker: PeopleNamesModel
    @ObservationIgnored private let invitedPeople: PeopleNamesModel
    @ObservationIgnored private let writers: PeopleNamesModel
    /// Whether a moderator hid it, or stopped showing its maker (web D-66).
    @ObservationIgnored private let taken: TakenDownModel
    @ObservationIgnored private let watch = SocialWatch()

    /// - Parameter given: What opened the page already held of it, drawn until
    ///   it is read.
    public init(_ cx: SocialContext, uri: String, given: JSONObject? = nil) {
        self.cx = cx
        self.uri = uri
        let record = ChallengeRecordModel(cx, uri: uri, initial: given)
        let notes = ChallengeNotesModel(cx, uri: uri)
        self.record = record
        self.notes = notes
        board = ChallengeBoardModel(cx, challenge: record.challenge)
        people = ChallengePeopleModel(cx, challenge: record.challenge, isEnabled: !SpaceURI.isSpace(uri))
        // A group's add goes to its space, a public one's into a post.
        picker = PeoplePickerModel(cx, verb: SpaceURI.isSpace(uri) ? .add : .invite)
        let made = Permalinks.splitAtUri(uri)?.did
        // Named only in a report, which is never of your own.
        maker = PeopleNamesModel(cx) { [store = cx.store] in made.flatMap { store.did == nil || $0 == store.did ? nil : [$0] } ?? [] }
        invitedPeople = PeopleNamesModel(cx) { [weak record, store = cx.store] in Self.invited(record?.challenge, myDid: store.did) }
        writers = PeopleNamesModel(cx) { [weak notes, store = cx.store] in notes?.notes.compactMap(\.did).filter { $0 != store.did } ?? [] }
        // The page reads it from its maker's own server, so the index is
        // asked. Never about your own, nor one in a space.
        let asked = SpaceURI.isSpace(uri) ? TakenDownModel.Asked.nothing : TakenDownModel.Asked(did: made, uris: [uri])
        taken = TakenDownModel(cx) { asked }
    }

    public func start() {
        guard !watch.isRunning else { return }
        record.start()
        watch.follow({ [weak self] in self?.record.challenge }) { [weak self] challenge in
            self?.board.challenge = challenge
            self?.people.challenge = challenge
        }
        board.start()
        people.start()
        notes.start()
        taken.start()
        for names in [maker, invitedPeople, writers] { names.start() }
    }

    public func stop() {
        watch.stop()
        record.stop()
        board.stop()
        people.stop()
        notes.stop()
        taken.stop()
        for names in [maker, invitedPeople, writers] { names.stop() }
    }

    // MARK: What it shows

    public var state: State {
        if let last { return last }
        if record.isMembersOnly { return .unavailable(unavailable(missing: false, members: true)) }
        if let challenge = record.challenge {
            let taken = taken.state
            if taken.down { return .takenDown(stopped: taken.stopped) }
            // Until the index has said, nothing of it is shown; a read that failed says so.
            if !taken.known { return taken.failed ? .unavailable(Self.unread) : .loading }
            return .page(challenge)
        }
        let isFound = record.isMissing || record.isUnreachable
        // A challenge of yours may still be on its way with the rest of them.
        if record.isLoading || !isFound && cx.store.did != nil && cx.store.status != .ready { return .loading }
        return .unavailable(unavailable(missing: record.isMissing, members: false))
    }

    private func unavailable(missing: Bool, members: Bool) -> ChallengePage.Unavailable {
        ChallengePage.unavailable(missing: missing, members: members, joined: participation != nil, signedOut: cx.store.did == nil,
                                  online: cx.sync.online)
    }

    /// The index couldn't say whether it may be shown.
    static let unread = ChallengePage.Unavailable(title: "This challenge didn’t load", line: MissingRecord.failedLine, actions: [.retry],
                                                  undoes: false)

    /// Reads the challenge again, and what the index says of it.
    public func retry() {
        record.retry()
        taken.retry()
    }

    /// What the page that stands in its place is of, once it is taken down.
    public var takenTarget: ReportTarget {
        ReportTarget(type: ReportType.challenge.rawValue, did: Permalinks.splitAtUri(uri)?.did, uri: uri)
    }

    /// Your place in it.
    public var participation: ParticipantRef? { cx.store.participation(forChallenge: uri) }

    /// The tracker you count it with, if this device has it.
    public var tracker: TrackerRef? {
        participation?.value["tracker"]?.stringValue.flatMap { cx.store.tracker(byUri: $0) }
    }

    /// What the page's words are read from.
    ///
    /// - Parameter foot: The tracker's own main action, asked for only when
    ///   the page may show it.
    public func facts(_ challenge: ChallengeRef, now: Date, foot: (TrackerRef) -> PageFoot) -> ChallengePage.Facts {
        let store = cx.store, tracker = tracker
        var facts = ChallengePage.Facts(
            challenge: challenge, inAtGroup: cx.groups.group(ofSpace: challenge.spaceURI) != nil, board: board.board,
            participation: participation, tracker: tracker,
            entries: tracker.map { store.entries(for: $0.uri) }, ownRecords: store.ownRecords, myDid: store.did,
            signedOut: store.did == nil, online: cx.sync.online, appViewLive: cx.appView.live, people: people.count)
        if let tracker, ChallengePage.wantsMain(facts, now: now, cal: cx.clock.cal) {
            let act = foot(tracker)
            facts.mainReason = act.reason
            facts.mainKind = act.main?.kind.rawValue
        }
        return facts
    }

    /// Its colour, its tracker's or, before you join, one it could be counted
    /// with.
    public func color(_ challenge: ChallengeRef) -> String {
        let like = Groups.colorTrackerFor(challenge, tracker: tracker, trackers: cx.store.trackers)
        return Groups.challengeColor(challenge, tracker: like)
    }

    /// The board's read again, and the count's with it.
    public func retryReads() {
        board.retry()
        if people.count.failed { people.retry() }
    }

    /// The most a challenge may name (its lexicon's `allowlist`). Each is asked
    /// for by name, so a record that names more names nobody past them.
    nonisolated static let mostInvited = 500

    /// Whom a public one names, but you, in its order.
    private static func invited(_ challenge: ChallengeRef?, myDid: String?) -> [String] {
        guard let challenge, challenge.spaceURI == nil else { return [] }
        return (challenge.value["allowlist"]?.arrayValue ?? []).prefix(mostInvited).compactMap(\.stringValue).filter { !$0.isEmpty && $0 != myDid }
    }

    public var invited: [BskyProfile] { invitedPeople.rows }

    /// Who wrote a note, for its line.
    public func author(_ note: ChallengeNote) -> BskyProfile {
        note.mine ? BskyProfile(did: note.did ?? "", handle: cx.me()?.handle ?? "", displayName: cx.me()?.displayName ?? "", avatar: "")
            : writers.person(note.did ?? "")
    }

    /// What a report of it says it is about; nil for your own.
    public func reportTarget(_ challenge: ChallengeRef) -> ReportTarget? {
        guard let did = Permalinks.splitAtUri(uri)?.did, did != cx.store.did else { return nil }
        let person = maker.person(did)
        return ReportTarget(type: "challenge", did: did, uri: uri, collection: TrackerCollection.challenge.nsid,
                            handle: person.handle.isEmpty ? nil : person.handle, name: person.displayName.isEmpty ? nil : person.displayName,
                            label: Analytics.truthyString(challenge.value["name"]))
    }

    private var challenge: ChallengeRef? { if case .page(let challenge) = state { challenge } else { nil } }
    private var viewer: UnitsViewer { cx.store.unitsViewer }

    // MARK: Joining

    /// What can count it: your trackers that measure the same, and a new one.
    public func joinModel(_ challenge: ChallengeRef) -> JoinModel {
        let words = DateWords(locale: cx.clock.locale, cal: cx.clock.cal)
        var model = Groups.joinModel(challenge, trackers: cx.store.trackers, checkins: cx.store.checkinList,
                                     kind: cx.groups.kind(ofSpace: challenge.spaceURI), words: words, cal: cx.clock.cal)
        let room = cx.store.room
        if room.isFull, Limits.challengeOwner(challenge.uri) == cx.store.did { model.copyRefusal = LimitsWords.trackersFull(room) }
        return model
    }

    public func openJoin() {
        guard let challenge, cx.store.did != nil else { return }
        if let leftToast { cx.toasts.dismiss(leftToast) }
        leftToast = nil
        joinFacts = [:]
        joining = JoinChallengeState(joinModel(challenge), cards: joinCards(challenge))
        sheet = .join
        Task { await askHealth(challenge) }
    }

    /// What Apple Health adds to the cards (25 §3.5).
    public func joinCards(_ challenge: ChallengeRef) -> JoinChallengeState.Cards {
        cx.store.healthJoinCards(challenge, joinModel(challenge).options.map(\.tracker), facts: joinFacts)
    }

    /// One Apple Health would ask about again can't be picked, and only it
    /// knows which that is.
    private func askHealth(_ challenge: ChallengeRef) async {
        let model = joinModel(challenge)
        joinFacts = await cx.store.healthJoinFacts(model.options.map(\.tracker))
        let cards = joinCards(challenge)
        if let now = joining, !now.busy, cards[now.choice]?.disabledReason != nil { joining = JoinChallengeState(model, cards: cards) }
    }

    /// From a link that asks to: only one that Join would be offered for.
    public func joinFromLink(_ facts: ChallengePage.Facts, now: Date) {
        if ChallengePage.foot(facts, now: now, cal: cx.clock.cal).join == .join { openJoin() }
    }

    public func choose(_ value: String) { joining?.choose(value, cards: challenge.map(joinCards) ?? [:]) }
    /// Its figures are to be copied in from Apple Health, so that they count.
    public func copiesHealth(_ tracker: String, _ on: Bool) { joining?.consent(tracker, on) }
    public func addsToCheckin(_ on: Bool) { joining?.ask(on) }

    public func join() async {
        guard let challenge, var state = joining else { return }
        let store = cx.store, v = challenge.challenge, name = cx.me()?.displayName
        guard let how = state.join(joinModel(challenge), inSpace: challenge.spaceURI != nil, cards: joinCards(challenge)) else { return }
        // As the page has it now, before the copy is there to lend its own.
        let color = color(challenge)
        joining = state
        defer { joining?.done() }
        switch how {
        case .copy(let checkin):
            guard let copy = store.joinChallengeByClone(challenge, displayName: name) else {
                cx.toasts.push(JoinChallengeState.copyRefused, .error)
                return
            }
            if let color = JoinChallengeState.copyColor(color, copy: copy) { store.updateTracker(copy, ["color": .set(.string(color))]) }
            let ticket = cx.ticket
            if let checkin { await store.toggleCheckinTracker(checkin, trackerUri: copy.uri) }
            guard cx.holds(ticket) else { return }
            cx.toasts.push(JoinChallengeState.joinedToast(v, with: nil))
        case .bind(let uri, let copiesHealth):
            // It says why when it can't.
            if copiesHealth, !store.copyHealth(of: uri, into: challenge) { return }
            guard let tracker = store.tracker(byUri: uri),
                  store.joinChallenge(challengeUri: challenge.uri, trackerUri: uri, substrate: v.raw["substrate"]?.stringValue ?? "",
                                      joinedVia: "bind", displayName: name) != nil else { return }
            cx.toasts.push(JoinChallengeState.joinedToast(v, with: tracker))
        }
        joins += 1
        if sheet == .join { sheet = nil }
    }

    // MARK: Inviting

    public func openInvite() {
        guard let challenge else { return }
        picker.hold([])
        picker.type("")
        inviting = InvitePeopleState(challenge, mine: isOwner)
        sheet = .invite
    }

    public var isOwner: Bool { cx.store.did != nil && Permalinks.splitAtUri(uri)?.did == cx.store.did }

    public enum Invited: Sendable, Hashable {
        case stay
        /// Nobody is picked: focus goes to the search.
        case search
        /// The sheet is going, and the invite's post opens after it.
        case post([Mention])
    }

    public func invite() async -> Invited {
        guard let challenge, var state = inviting else { return .stay }
        state.pick(picker.state.chosen)
        let press = state.send(online: cx.sync.online)
        inviting = state
        defer { inviting?.done() }
        switch press {
        case .ignored: return .stay
        case .search: return .search
        case .toast(let words):
            cx.toasts.push(words)
            return .stay
        case .add(let space, let dids):
            let ticket = cx.ticket
            var added: [String] = []
            for did in dids {
                if await cx.spaces.addMember(space, did: did) { added.append(did) }
                // The rest aren't another account's to add.
                guard cx.holds(ticket) else { return .stay }
            }
            let words = state.addedToast(added)
            guard !words.isEmpty else { return .stay }
            cx.toasts.push(words)
            if sheet == .invite { sheet = nil }
            return .stay
        case .post(let allowlist, let mentions):
            // Counted before the post says they are in it.
            if let allowlist { cx.store.updateChallenge(challenge, ["allowlist": .set(.array(allowlist.map(JSONValue.string)))]) }
            sheet = nil
            return .post(mentions)
        }
    }

    // MARK: Editing

    /// What can still be changed; it follows who is in it as they are read.
    public func editModel(_ facts: ChallengePage.Facts, now: Date) -> EditModel {
        ChallengeEdit.editModel(facts.challenge, now: now, others: facts.others, cal: cx.clock.cal, viewer: viewer)
    }

    public func openEdit(_ facts: ChallengePage.Facts, now: Date) {
        editing = EditChallengeState(facts.challenge, model: editModel(facts, now: now))
        sheet = .edit
    }

    public func edit(_ input: EditChallengeState.Input, _ text: String) { editing?.edit(input, text) }

    /// The field in the way, for focus; nil once it is saved.
    public func saveEdit(_ facts: ChallengePage.Facts, now: Date) -> EditField? {
        guard var state = editing else { return nil }
        let press = state.save(facts.challenge, model: editModel(facts, now: now), viewer: viewer, locale: cx.clock.locale)
        editing = state
        switch press {
        case .ignored: return nil
        case .fix(let field): return field
        case .save(let fields):
            cx.store.updateChallenge(facts.challenge, fields.patch)
            // The copy made for it keeps the same target.
            if let goal = fields.goal, let copy = copy(facts.challenge) { cx.store.updateTracker(copy, ["goal": .set(.object(goal.raw))]) }
            cx.toasts.push(EditChallengeState.savedToast(fields))
            editing?.done()
            sheet = nil
            return nil
        }
    }

    /// The tracker made for it when you joined.
    public func copy(_ challenge: ChallengeRef) -> TrackerRef? { leaving(challenge).copy ? tracker : nil }

    // MARK: Leaving and deleting

    public func leaving(_ challenge: ChallengeRef) -> LeaveModel {
        let store = cx.store, reads = cx.caches.remoteChallenges, tracker = tracker
        return ChallengeEdit.leaveModel(
            challenge: challenge, participation: participation, tracker: tracker, entries: tracker.map { store.entries(for: $0.uri).count } ?? 0,
            participations: store.participations,
            nameOf: { uri in
                let known = store.challenges.first { $0.uri == uri } ?? reads.cachedChallenge(uri, did: store.did)
                return Analytics.truthyString(known?.value["name"])
            },
            locale: cx.clock.locale)
    }

    /// The question, which keeps its words while its sheet goes.
    public func leaveQuestion(_ facts: ChallengePage.Facts) -> ChallengePage.Leave {
        asked ?? ChallengePage.leave(facts, leaving(facts.challenge), dropCopy: dropsCopy)
    }

    public func openLeave() {
        asked = nil
        dropsCopy = false
        sheet = .leave
    }

    public func openDelete() { sheet = .delete }

    public func leave(_ facts: ChallengePage.Facts) async {
        guard !isConfirming else { return }
        isConfirming = true
        defer { isConfirming = false }
        let question = leaveQuestion(facts)
        asked = question
        cx.store.leaveChallenge(uri)
        let ticket = cx.ticket
        if question.deletesCopy, let copy = facts.tracker { await cx.store.deleteTracker(copy) }
        guard cx.holds(ticket) else { return }
        leftToast = cx.toasts.push(question.toast)
        if sheet == .leave { sheet = nil }
    }

    /// It is gone after this, and its page with it.
    public func delete() {
        guard let challenge, !isConfirming else { return }
        last = .page(challenge)
        if participation != nil { cx.store.leaveChallenge(uri) }
        cx.store.deleteChallenge(challenge)
        cx.caches.groupChallenges.forget(uri)
        cx.toasts.push(ChallengePage.delete(challenge.challenge).toast)
        sheet = nil
    }

    /// Clears your place in one that can't be shown. False when there is none.
    public func remove(_ why: ChallengePage.Unavailable) -> Bool {
        guard !isRemoving, participation != nil else { return false }
        last = .unavailable(why)
        return clearPlace(undoes: why.undoes)
    }

    /// You joined it: there is a place of yours to clear.
    public var hasPlace: Bool { cx.store.did != nil && participation != nil }

    /// `OffYourList`: clears your place in one a moderator took down, with
    /// Undo, as one that is gone has. False when there is none.
    public func removeTakenDown() -> Bool {
        guard !isRemoving, hasPlace else { return false }
        return clearPlace(undoes: true)
    }

    private func clearPlace(undoes: Bool) -> Bool {
        guard let place = participation else { return false }
        isRemoving = true
        defer { isRemoving = false }
        let store = cx.store, uri = uri, p = place.value
        store.leaveChallenge(uri)
        guard undoes else {
            cx.toasts.push(ChallengePage.removedToast)
            return true
        }
        let undo = ToastAction(label: "Undo") {
            store.joinChallenge(challengeUri: uri, trackerUri: p["tracker"]?.stringValue ?? "", substrate: p["trackerKind"]?.stringValue ?? "",
                                joinedVia: p["joinedVia"]?.stringValue, displayName: p["displayName"]?.stringValue)
        }
        cx.toasts.push(ChallengePage.removedToast, ttl: .seconds(6), action: undo)
        return true
    }
}

extension ChallengeEditFields {
    /// What the store writes.
    public var patch: RecordPatch {
        var patch: RecordPatch = ["name": .set(.string(name))]
        switch description {
        case .set(let words): patch["description"] = .set(.string(words))
        case .remove: patch.remove("description")
        case nil: break
        }
        if let startDate { patch["startDate"] = .set(.string(startDate)) }
        if let endDate { patch["endDate"] = .set(.string(endDate)) }
        if let goal { patch["goal"] = .set(.object(goal.raw)) }
        return patch
    }
}
