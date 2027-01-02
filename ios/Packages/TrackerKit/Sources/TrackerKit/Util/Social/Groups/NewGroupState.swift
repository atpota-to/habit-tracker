// New group as a state machine (docs/ios/port/13-screens-social-you.md §6.7,
// §20; `src/screens/groups/NewGroup.jsx`): the name and the people, making it,
// and the pages that replace the form when making it stopped part way, when it
// can't tell whether it was made, or where private spaces don't work. The
// writes themselves are `SpacesCreate`'s, run by the store.
//
// A SECOND GROUP is what this guards against. A create whose answer was lost
// may have made one, so the spaces are listed again before it says nothing was
// made, and where the listing failed too, Check again comes before Create.

import Foundation

public struct NewGroupState: Sendable, Hashable {
    /// Made, but not finished: what to carry on from.
    public struct Half: Sendable, Hashable {
        public var uri: String
        public var failed: GroupStepFailure?
        public var pending: [String]
        public var named: Bool

        public init(uri: String, failed: GroupStepFailure?, pending: [String], named: Bool) {
            self.uri = uri
            self.failed = failed
            self.pending = pending
            self.named = named
        }
    }

    /// What a failed create found.
    public enum Outcome: String, Sendable {
        /// Nothing was made: the form, to try again.
        case nothing = "none"
        case unsure
    }

    public private(set) var name = ""
    /// The people picked, with the names the picker shows.
    public private(set) var people: [PickedPerson] = []
    public private(set) var tried = false
    public private(set) var busy = false
    public private(set) var outcome: Outcome?
    public private(set) var half: Half?
    /// Who is in it by now, you among them.
    public private(set) var inside: Set<String> = []
    /// How many people were picked when it stopped, those in it with them.
    private var picked = 0
    /// Finish it was tried and stopped again.
    public private(set) var retried = false
    /// Check again was tried and still couldn't tell.
    public private(set) var checkedAgain = false
    /// Your spaces when Create was pressed.
    private var before: [String] = []
    /// What was sent: the fields stay open while it runs, and what it says when
    /// it is made is the group that was made.
    private var sent: GroupPlan?
    /// Made and finished: nothing is left to lose.
    private var done = false

    public init() {}

    public var draft: GroupDraft { GroupDraft(name: name, members: people.map(\.did)) }

    /// Leaving loses something: it asks first.
    public var hasDraft: Bool { SpacesView.groupDraftHasContent(draft) && half == nil && !done }

    /// The group that is made but not finished: what the next press goes on with.
    public var unfinished: Half? { done ? nil : half }

    public mutating func edit(name: String) {
        self.name = name
        outcome = nil
    }

    public mutating func edit(people: [PickedPerson]) {
        self.people = people
        outcome = nil
    }

    // MARK: Making it

    public enum Press: Sendable, Hashable {
        case ignored
        /// Marked. `focusName`: the name is what it lacks.
        case fix(focusName: Bool)
        /// Make it: `landed` hears how it went.
        case create(GroupPlan)
    }

    /// `groups`: your spaces as they are now, to tell what a lost answer made.
    public mutating func create(online: Bool, supported: Bool, groups: [String], myDid: String?) -> Press {
        guard !busy else { return .ignored }
        if let problem = SpacesView.newGroupProblem(draft, online: online, supported: supported) {
            tried = true
            return .fix(focusName: problem.field == "name")
        }
        busy = true
        // Another one, where the page stays after the last: nothing of it is
        // this one's.
        (outcome, half, done, inside) = (nil, nil, false, [])
        (retried, checkedAgain) = (false, false)
        before = groups
        return .create(send(myDid))
    }

    private mutating func send(_ myDid: String?) -> GroupPlan {
        let plan = plan(myDid: myDid)
        sent = plan
        return plan
    }

    private func plan(myDid: String?) -> GroupPlan {
        let clean = SpacesView.cleanGroupDraft(draft, myDid: myDid)
        return GroupPlan(owner: myDid, members: clean.members, name: clean.name)
    }

    public enum Landing: Sendable, Hashable {
        /// Someone else is signed in now, or spaces went away: nothing to say.
        case nothing
        /// All done: the toast, and on to the group.
        case ready(uri: String, toast: String)
        /// Made, not finished: the page says what is missing.
        case half
        /// The space step failed, but its answer may only have been lost: list
        /// the spaces again and call `listed`. Still busy.
        case list
    }

    /// How a create went; nil when its answer no longer counts (stale), or
    /// spaces aren't supported after all.
    public mutating func landed(_ result: GroupStepsResult?) -> Landing {
        guard let result else {
            busy = false
            return .nothing
        }
        guard result.failed != nil else { return ready(result) }
        guard let uri = nonEmpty(result.uri) else { return .list }
        busy = false
        stop(at: uri, result, owner: sent?.owner)
        return .half
    }

    /// Made, and where that stopped. The fields stay open while it is made, so
    /// who isn't in it is read from the people picked by now.
    private mutating func stop(at uri: String, _ result: GroupStepsResult, owner: String?) {
        inside.formUnion(added(pending: result.pending))
        let waiting = waiting(owner: owner)
        picked = inside.union(waiting).subtracting([owner ?? ""]).count
        // Someone picked since is still to add, whichever step it stopped at.
        half = Half(uri: uri, failed: waiting.isEmpty ? result.failed : .members, pending: waiting, named: result.named)
    }

    /// Everyone sent but those who wait.
    private func added(pending: [String]) -> Set<String> {
        Set(SpacesCreate.groupMembersToAdd(owner: sent?.owner, members: sent?.members ?? [])).subtracting(pending)
    }

    /// Whom it still has to add, in order: you first.
    private func waiting(owner: String?) -> [String] {
        SpacesCreate.groupMembersToAdd(owner: owner, members: plan(myDid: owner).members).filter { !inside.contains($0) }
    }

    private mutating func ready(_ result: GroupStepsResult) -> Landing {
        busy = false
        done = true
        inside.formUnion(added(pending: []))
        return .ready(uri: result.uri ?? "", toast: "\(sent?.name ?? "") is ready.")
    }

    /// The spaces listed again after the space step failed: was it made?
    /// `answered` false when the listing failed too.
    public mutating func listed(_ groups: [(uri: String, mine: Bool)], answered: Bool, myDid: String?) {
        busy = false
        tell(groups, answered, myDid)
    }

    private mutating func tell(_ groups: [(uri: String, mine: Bool)], _ answered: Bool, _ myDid: String?) {
        switch SpacesView.afterFailedCreate(before: before, after: groups, listed: answered) {
        case .made(let uri):
            outcome = nil
            // Whether anyone was added isn't known: everyone is, you too.
            stop(at: uri, GroupStepsResult(failed: .members, pending: [myDid ?? ""] + (sent?.members ?? [])), owner: myDid)
        case FailedCreate.none: outcome = .nothing
        case .unsure: outcome = .unsure
        }
    }

    // MARK: Finishing it, and looking again

    /// Finish it: the plan again, with whoever is picked now and isn't in it,
    /// and where to carry on from. nil when there is nothing to finish, or it is
    /// already on its way.
    public mutating func finish(myDid: String?) -> (plan: GroupPlan, resume: GroupStepsResult)? {
        guard !busy, let half = unfinished else { return nil }
        busy = true
        return (send(myDid), GroupStepsResult(uri: half.uri, failed: half.failed, pending: waiting(owner: myDid), named: half.named))
    }

    /// How finishing it went; nil as `landed`'s.
    public mutating func finished(_ result: GroupStepsResult?) -> Landing {
        guard let result else {
            busy = false
            return .nothing
        }
        guard result.failed != nil else { return ready(result) }
        busy = false
        stop(at: nonEmpty(result.uri) ?? half?.uri ?? "", result, owner: sent?.owner)
        retried = true
        return .half
    }

    /// Check again, of the spaces or of whether they work here at all; false
    /// when something is already on its way.
    public mutating func check() -> Bool {
        guard !busy else { return false }
        busy = true
        return true
    }

    /// Check again's listing, after it couldn't tell.
    public mutating func checked(_ groups: [(uri: String, mine: Bool)], answered: Bool, myDid: String?) {
        busy = false
        tell(groups, answered, myDid)
        checkedAgain = outcome == .unsure
    }

    /// Check again's answer about spaces themselves.
    public mutating func rechecked(answered: Bool) {
        busy = false
        checkedAgain = !answered
    }

    /// Open it as it is: the group, the people still to add waiting in its Add
    /// people sheet, and the name it didn't get.
    public func asIs(myDid: String?) -> (uri: String, add: [PickedPerson], name: String?)? {
        guard let half else { return nil }
        return (half.uri, people.filter { half.pending.contains($0.did) }, half.named ? nil : plan(myDid: myDid).name)
    }

    /// Whoever was picked while it was made, and isn't in it.
    public func late(myDid: String?) -> [PickedPerson] {
        let waiting = Set(waiting(owner: myDid))
        return people.filter { waiting.contains($0.did) }
    }

    // MARK: The page

    public enum Page: Sendable, Hashable {
        case half(StatePage), unsure(StatePage)
        /// Spaces aren't known yet: `heading` over a loading region.
        case checking
        /// The check had no answer, which isn't a no.
        case noAnswer(StatePage)
        /// They don't work here: See why.
        case off(StatePage)
        case form
    }

    /// A page with a title, one line and the foot's actions.
    public struct StatePage: Sendable, Hashable {
        public var title: String
        public var line: String
        /// The foot's line, announced; "" for none.
        public var status: String
        public var action: String
        public var busyLabel: String
        /// Offline the main action can't run. See why always can.
        public var needsConnection: Bool
        /// Cancel leaves a draft; Close only shuts the page.
        public var exit: String

        public init(title: String, line: String, status: String = "", action: String, busyLabel: String = "", needsConnection: Bool = true,
                    exit: String = "Close") {
            self.title = title
            self.line = line
            self.status = status
            self.action = action
            self.busyLabel = busyLabel
            self.needsConnection = needsConnection
            self.exit = exit
        }

        public func exitLabel(own: Bool) -> String { exit == NewGroupState.cancel ? NewGroupState.cancelLabel(own: own) : exit }

        /// All of it, read aloud where it comes up on a page that stays.
        public var heard: String { ["\(title).", line, status].filter { !$0.isEmpty }.joined(separator: " ") }
    }

    public func page(_ gate: SpaceGate, online: Bool, myDid: String?) -> Page {
        if let half {
            return .half(StatePage(
                title: "The circle is made, but not finished",
                line: SpacesView.halfMadeWords(failed: half.failed, pending: half.pending, owner: myDid, picked: picked),
                status: !online ? "You’re offline. Finishing it needs a connection." : retried ? "It still didn’t finish. Try again in a moment." : "",
                action: "Finish it", busyLabel: "Finishing"))
        }
        if outcome == .unsure {
            return .unsure(StatePage(
                title: "Couldn’t tell whether it was made",
                line: "The answer didn’t come back. Check again before trying once more, so you don’t end up with two circles.",
                status: !online ? "You’re offline. Checking needs a connection." : checkedAgain ? "Still couldn’t tell. Try again in a moment." : "",
                action: "Check again", busyLabel: "Checking", exit: Self.cancel))
        }
        switch gate.state {
        case .checking: return .checking
        case .ready: return .form
        case .off:
            guard gate.reason == nil else {
                return .off(StatePage(title: "Circles aren’t available here",
                                      line: "A circle is a private space, and private spaces don’t work on this account yet.",
                                      action: "See why", needsConnection: false))
            }
            return .noAnswer(StatePage(
                title: "Couldn’t check whether circles work here", line: [gate.line, gate.after].compactMap(\.self).joined(separator: " "),
                status: online && checkedAgain ? "Still no answer. Try again in a moment." : "", action: "Check again", busyLabel: "Checking"))
        }
    }

    // MARK: Words

    /// `own`: a group can be started here too.
    public static func title(own: Bool) -> String { GroupKind.newLabel(canOwn: own) }
    public static let heading = "Make a circle"
    public static let checking = "Checking whether private spaces work on this account"
    public static let asIsLabel = "Open it as it is"
    public static let cancel = "Cancel"
    public static func cancelLabel(own: Bool) -> String { own ? "Cancel the new group or circle" : "Cancel the new circle" }
    public static let membersNote = "Members can open the circle and everything in it."
    public static let peopleHint = "You’re in it. You can add people later too."
    public static let busyLabel = "Creating"
    public static let previewEmpty = "Give it a name to see it here."

    private var trimmedName: String { JSText.trim(name) }

    public var buttonLabel: String { trimmedName.isEmpty ? "Create the circle" : "Create \(trimmedName)" }
    public var leaveTitle: String { NewChallengeState.leaveTitle(trimmedName) }

    /// The name field's error, once Create was pressed.
    public func nameError(online: Bool, supported: Bool) -> String? {
        guard tried, let problem = SpacesView.newGroupProblem(draft, online: online, supported: supported), problem.field == "name" else {
            return nil
        }
        return problem.message
    }

    /// The line over Create.
    public func why(online: Bool, supported: Bool) -> String {
        SpacesView.newGroupWhy(draft, online: online, supported: supported, tried: tried, outcome: outcome?.rawValue)
    }

    /// Its row as Groups will show it; nil until it has a name.
    public var preview: (title: String, line: String)? {
        trimmedName.isEmpty ? nil : (trimmedName, SpacesView.groupRowWords(mine: true, members: 1 + people.count))
    }
}

private func nonEmpty(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
