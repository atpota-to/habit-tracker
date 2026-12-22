// Private spaces and groups, in words (docs/ios/port/06-utils-social.md §2.27,
// §3.8; vectors §5.16; `src/utils/spacesView.js`): which gate failed, your
// personal space and your groups as rows, a new group's draft and what a
// half-made one is missing, a group challenge's board, and why someone else's
// tracker in a space can't be shown.
//
// THE NOT-ENCRYPTED SENTENCE IS NEVER WORDED HERE: every surface offering a
// space shows `SpaceCopy.notEncrypted` verbatim (D-8). Nothing here calls a
// space encrypted, or private from your host.
//
// A SPACE THAT HOLDS SOMETHING NEVER READS EMPTY: a form outside it may keep
// its private columns in it (P8.3), and a workout its routes (P8.6), so
// `personalWords` counts them and `formsWithPrivateColumns` lists them.

import Foundation

/// `SpaceStore`'s state, as the gate reads it.
public struct SpaceGateInput: Sendable, Hashable {
    /// `idle`, `checking`, `ready` or `unsupported`.
    public var status: String?
    public var supported: Bool
    /// `backend` (this app's server hasn't asked for the grant), `pds` (the
    /// account's host doesn't serve spaces) or nil (no answer).
    public var reason: String?
    public var error: String?
    public var errorStatus: Int?
    public var groupCount: Int

    public init(status: String?, supported: Bool = false, reason: String? = nil, error: String? = nil, errorStatus: Int? = nil,
                groupCount: Int = 0) {
        self.status = status
        self.supported = supported
        self.reason = reason
        self.error = error
        self.errorStatus = errorStatus
        self.groupCount = groupCount
    }

    /// Nothing known yet, whatever it knew before.
    fileprivate var isChecking: Bool { status == "idle" || status == "checking" }
}

public enum SpaceGateState: String, Sendable { case checking, ready, off }

/// Where an account stands with spaces, in words when it is off.
public struct SpaceGate: Sendable, Hashable {
    public var state: SpaceGateState
    public var reason: String?
    public var title: String?
    public var line: String?
    /// The one thing to do beyond waiting: sign out and back in.
    public var after: String?

    public init(state: SpaceGateState, reason: String? = nil, title: String? = nil, line: String? = nil, after: String? = nil) {
        self.state = state
        self.reason = reason
        self.title = title
        self.line = line
        self.after = after
    }
}

/// What a finished "Check again" says. `quiet` words are for VoiceOver only:
/// the page itself has changed to show them.
public struct RecheckWords: Sendable, Hashable {
    public var text: String
    public var quiet: Bool

    public init(text: String, quiet: Bool = false) {
        self.text = text
        self.quiet = quiet
    }
}

/// New group's fields as typed; `members` are DIDs.
public struct GroupDraft: Sendable, Hashable {
    public var name: String
    public var description: String
    public var members: [String]

    public init(name: String = "", description: String = "", members: [String] = []) {
        self.name = name
        self.description = description
        self.members = members
    }
}

/// What making the group is called with.
public struct CleanGroupDraft: Sendable, Hashable {
    public var name: String
    public var description: String?
    public var members: [String]

    public init(name: String, description: String? = nil, members: [String] = []) {
        self.name = name
        self.description = description
        self.members = members
    }
}

/// What stops Create.
public struct NewGroupProblem: Sendable, Hashable {
    /// `name`, or nil for one no field shows.
    public var field: String?
    public var message: String

    public init(field: String? = nil, message: String) {
        self.field = field
        self.message = message
    }
}

/// What listing the spaces again found after a create that failed.
public enum FailedCreate: Sendable, Hashable {
    /// It was made after all.
    case made(String)
    /// Nothing was made.
    case none
    /// It can't tell.
    case unsure
}

/// The confirm for deleting a group.
public struct DeleteGroupWords: Sendable, Hashable {
    public var description: String
    public var button: String

    public init(description: String, button: String) {
        self.description = description
        self.button = button
    }
}

/// A member's row on a group challenge's board.
public struct GroupBoardRow: Sendable, Hashable, Identifiable {
    public var id: String
    public var rank: Int
    /// Yours is "You".
    public var name: String
    /// '' for one with nothing to read.
    public var value: String
    /// Of the leader, 0…1.
    public var fraction: Double
    public var you: Bool
    public var href: String?

    public init(id: String, rank: Int, name: String, value: String, fraction: Double, you: Bool, href: String? = nil) {
        self.id = id
        self.rank = rank
        self.name = name
        self.value = value
        self.fraction = fraction
        self.you = you
        self.href = href
    }
}

/// A form outside a space that keeps private columns, or a workout's routes,
/// in your personal space.
public struct PrivateFormRow: Sendable, Hashable, Identifiable {
    public var uri: String
    public var name: String
    /// The private columns' names; one without a label reads by its key.
    public var columns: [String]
    public var routes: Bool
    /// "Heart rate and routes".
    public var subtitle: String
    public var tracker: TrackerRef
    public var id: String { uri }

    public init(uri: String, name: String, columns: [String], routes: Bool, subtitle: String, tracker: TrackerRef) {
        self.uri = uri
        self.name = name
        self.columns = columns
        self.routes = routes
        self.subtitle = subtitle
        self.tracker = tracker
    }
}

/// Why a tracker in a space can't be shown.
public enum RemoteSpaceReason: String, Sendable, CaseIterable {
    /// Spaces don't work on this account.
    case unsupported
    /// It is in someone's own space, which only they can open.
    case personal
    case offline
    /// This account isn't let in.
    case refused
    /// This app's session with you lapsed.
    case signin
    /// A visitor: nobody is signed in.
    case signedOut = "signedout"
    /// Read, and not there.
    case missing
    /// A member's server didn't answer.
    case partial
    case error
}

public enum SpacesView {
    public static let groupNameMax = 100
    public static let groupAboutMax = 300

    // MARK: The two gates (docs/SPACES.md "Turning it on")

    /// Where this account stands with spaces: nothing known yet, both gates
    /// pass, or one failed and which.
    public static func spaceGate(_ sp: SpaceGateInput, online: Bool = true) -> SpaceGate {
        if sp.supported { return SpaceGate(state: .ready) }
        if sp.isChecking { return SpaceGate(state: .checking) }
        if sp.reason == "backend" {
            return SpaceGate(state: .off, reason: "backend", title: "Not switched on for this app yet",
                             line: "This app’s server hasn’t turned private spaces on, so everything you track stays on the public network for now.",
                             after: "Once it does, sign out and back in to use them.")
        }
        if sp.reason == "pds" {
            return SpaceGate(state: .off, reason: "pds", title: "Your account’s server doesn’t offer them yet",
                             line: "A private space is kept by the server that hosts your account, and most don’t offer one yet. Everything still works on the public network, and this turns on by itself once yours does.")
        }
        let refused = sp.errorStatus == 401 || sp.errorStatus == 403 || contains(sp.error, "scope")
        return SpaceGate(state: .off, title: "Couldn’t check just now",
                         line: online ? "The check didn’t get an answer. Check again in a moment." : "You’re offline. Checking needs a connection.",
                         after: online && refused ? "If it keeps happening, sign out and back in." : nil)
    }

    /// `/word/i.test(text)`, for an ASCII word in lowercase.
    private static func contains(_ text: String?, _ word: String) -> Bool {
        guard let text else { return false }
        return JSText.includes(String(decoding: text.utf8.map { (0x41...0x5A).contains($0) ? $0 | 0x20 : $0 }, as: UTF8.self), word)
    }

    /// What a finished "Check again" says: only what changed, never what the
    /// page already shows. `before` is the gate when the check started;
    /// `answered` whether it got an answer.
    public static func recheckWords(before: SpaceGate?, _ sp: SpaceGateInput, online: Bool = true, answered: Bool = true) -> RecheckWords {
        let gate = spaceGate(sp, online: online)
        if gate.state == .checking { return RecheckWords(text: "") }
        if !answered {
            let said = gate.state == .off && gate.reason == nil ? "Still no answer." : "Couldn’t check just now."
            return RecheckWords(text: "\(said) Try again in a moment.")
        }
        if before?.state == gate.state, before?.reason == gate.reason { return RecheckWords(text: "Checked. Nothing has changed.") }
        return RecheckWords(text: gate.state == .ready ? "Checked. Private spaces work here now." : "Checked. \(gate.title ?? "").",
                            quiet: true)
    }

    /// The Settings row's value: '' while nothing is known (a check with no
    /// answer isn't a no), "Not available", "Just you", "3 groups".
    public static func spacesRowValue(_ sp: SpaceGateInput) -> String {
        guard sp.supported else { return sp.isChecking || sp.reason == nil ? "" : "Not available" }
        return sp.groupCount == 0 ? "Just you" : JSFormat.pluralize(sp.groupCount, "group")
    }

    // MARK: Your personal space and your groups

    /// The trackers kept in one space, archived ones too: they are still in it.
    public static func trackersInSpace(_ trackers: [TrackerRef], space: String?, spaceOf: (TrackerRef) -> String?) -> [TrackerRef] {
        guard let space, !space.isEmpty else { return [] }
        return trackers.filter { !$0.uri.isEmpty && spaceOf($0) == space }
    }

    /// The "Just you" section's reading: "Not made yet", "Nothing in it yet",
    /// "2 trackers and 3 columns", "1 tracker and routes of 1 workout".
    ///
    /// `columns` counts the private columns the section lists under their
    /// forms, nil when the caller lists none: `forms` then counts the forms
    /// ("Private columns of 1 form").
    public static func personalWords(exists: Bool, count: Int, forms: Int = 0, columns: Int? = nil, routes: Int = 0) -> String {
        if !exists { return "Not made yet" }
        var parts: [String] = []
        if count > 0 { parts.append(JSFormat.pluralize(count, "tracker")) }
        if let columns {
            if columns > 0 { parts.append(JSFormat.pluralize(columns, "column")) }
        } else if forms > 0 {
            parts.append("private columns of \(JSFormat.pluralize(forms, "form"))")
        }
        if routes > 0 { parts.append("routes of \(JSFormat.pluralize(routes, "workout"))") }
        guard let last = parts.last, let first = parts.first?.first else { return "Nothing in it yet" }
        let words = parts.count > 1 ? parts.dropLast().joined(separator: ", ") + " and " + last : last
        return first.uppercased() + words.dropFirst()
    }

    /// "Routes", "Heart rate and routes", "Heart rate, Calories, 2 more and routes".
    private static func columnsAndRoutes(_ columns: [String]) -> String {
        if columns.isEmpty { return "Routes" }
        if columns.count <= 2 { return namesWords(columns + ["routes"]) }
        return "\(columns[0]), \(columns[1]), \(columns.count - 2) more and routes"
    }

    /// The forms outside a space that keep columns in your personal space
    /// (D-26), or a workout's routes (D-28), by name. Archived ones too: their
    /// values are still there. A tracker in a space keeps every column there
    /// already, so it is never one of these.
    public static func formsWithPrivateColumns(_ trackers: [TrackerRef], spaceOf: (TrackerRef) -> String?) -> [PrivateFormRow] {
        trackers.compactMap { t -> PrivateFormRow? in
            guard !t.uri.isEmpty, (spaceOf(t) ?? "").isEmpty else { return nil }
            let keys = FieldPrivacy.privateFieldKeys(t), routes = FieldPrivacy.hasPrivateRoutes(t)
            guard !keys.isEmpty || routes else { return nil }
            // The last column with a key names it, as a JS Map keeps it.
            var labels: [String: String] = [:]
            for case .object(let f) in t.value["fields"]?.arrayValue ?? [] {
                if let key = Analytics.truthyString(f["key"]) { labels[key] = trimmed(f["label"]) }
            }
            let columns = keys.map { key in labels[key].flatMap { $0.isEmpty ? nil : $0 } ?? key }
            let name = trimmed(t.value["name"])
            return PrivateFormRow(uri: t.uri, name: name.isEmpty ? "Untitled" : name, columns: columns, routes: routes,
                                  subtitle: routes ? columnsAndRoutes(columns) : namesWords(columns), tracker: t)
        }.stableSorted { jsLocaleCompare($0.name, $1.name) < 0 }
    }

    /// `String(v || '').trim()`.
    private static func trimmed(_ v: JSONValue?) -> String { jsTruthy(v) ? JSText.trim(jsString(v)) : "" }

    /// Names in a list: "A, B, C and 2 more".
    public static func namesWords(_ names: [String?]) -> String { JSFormat.namesWords(names) }

    /// A group row's subtitle: "Yours · 3 members", "You’re a member".
    public static func groupRowWords(mine: Bool, members: Int?) -> String {
        let who = mine ? "Yours" : "You’re a member"
        guard let members, members > 0 else { return who }
        return "\(who) · \(JSFormat.pluralize(members, "member"))"
    }

    // MARK: A new group

    /// Does the draft hold anything leaving would lose?
    public static func groupDraftHasContent(_ d: GroupDraft) -> Bool {
        !JSText.trim(d.name).isEmpty || !JSText.trim(d.description).isEmpty || !d.members.isEmpty
    }

    private static let offline = "You’re offline. Making a group needs a connection."

    /// What stops Create: spaces at all, then a name, then a connection (a
    /// group is made now, on the server that hosts your account, not queued).
    public static func newGroupProblem(_ d: GroupDraft, online: Bool = true, supported: Bool = true) -> NewGroupProblem? {
        if !supported { return NewGroupProblem(message: "Groups need private spaces, which aren’t available on this account.") }
        if JSText.trim(d.name).isEmpty { return NewGroupProblem(field: "name", message: "Give the group a name.") }
        return online ? nil : NewGroupProblem(message: offline)
    }

    /// The draft as it is made: its words trimmed and held to their limits,
    /// each person once, you left out.
    public static func cleanGroupDraft(_ d: GroupDraft, myDid: String?) -> CleanGroupDraft {
        func clean(_ s: String, _ max: Int) -> String {
            JSText.trim(JSText.clampText(JSText.trim(s), graphemes: max, bytes: max * 2))
        }
        var seen: Set<String> = myDid.map { [$0] } ?? []
        let description = clean(d.description, groupAboutMax)
        return CleanGroupDraft(name: clean(d.name, groupNameMax), description: description.isEmpty ? nil : description,
                               members: d.members.filter { $0.utf8.starts(with: "did:".utf8) && seen.insert($0).inserted })
    }

    /// The line over Create: only what no field shows (a missing name is the
    /// field's own error). `outcome` is what a failed create found: `none`,
    /// nothing was made.
    public static func newGroupWhy(_ d: GroupDraft, online: Bool = true, supported: Bool = true, tried: Bool = false,
                                   outcome: String? = nil) -> String {
        let problem = newGroupProblem(d, online: online, supported: supported)
        if !supported { return problem?.message ?? "" }
        if !online { return offline }
        if outcome == "none" { return "Nothing was made. Try again." }
        guard tried, let problem, problem.field != "name" else { return "" }
        return problem.message
    }

    /// Was a group made by a create that failed at its first step (the answer
    /// was lost on the way back)? The spaces are listed again, and this reads
    /// what appeared: one new group of yours is it; more than one, or a listing
    /// that failed, can't tell.
    public static func afterFailedCreate(before: [String], after: [(uri: String, mine: Bool)], listed: Bool = true) -> FailedCreate {
        if !listed { return .unsure }
        let before = Set(before)
        let fresh = after.filter { !$0.uri.isEmpty && $0.mine && !before.contains($0.uri) }
        if fresh.count == 1 { return .made(fresh[0].uri) }
        return fresh.isEmpty ? .none : .unsure
    }

    /// The half-made group, or nil when it can't be told.
    public static func halfMadeGroup(before: [String], after: [(uri: String, mine: Bool)]) -> String? {
        if case .made(let uri) = afterFailedCreate(before: before, after: after) { return uri }
        return nil
    }

    /// What a group that was made but not finished is missing, in one sentence.
    /// The people are added before the name, so a stop while adding them means
    /// it has no name yet either. `picked` is how many people you chose.
    public static func halfMadeWords(failed: GroupStepFailure?, pending: [String], owner: String?, picked: Int) -> String {
        if failed == .name {
            return picked > 0
                ? "Everyone you picked is in it, but its name didn’t save, so it shows as “A private group” for now."
                : "It’s made, but its name didn’t save, so it shows as “A private group” for now."
        }
        let left = pending.count { !$0.isEmpty && $0 != owner }
        if left == 0 { return "Setting it up stopped part way, so it has no name yet." }
        let who = left < picked ? "\(left) of the \(picked) people you picked \(left == 1 ? "isn’t" : "aren’t")"
            : picked == 1 ? "the person you picked isn’t" : "the \(picked) people you picked aren’t"
        return "Adding people stopped part way, so \(who) in it yet, and it has no name yet."
    }

    /// What deleting a group takes with it: every record kept in it, so your
    /// trackers there (named, with their entries) and everything the others
    /// keep. It can't be undone.
    public static func deleteGroupWords(trackers: [(name: String?, entries: Int)]) -> DeleteGroupWords {
        let rest = "access to the group, its challenges and what they keep in it. What their apps have already synced can’t be recalled."
        let n = trackers.count
        if n == 0 { return DeleteGroupWords(description: "Everyone loses \(rest)", button: "Delete") }
        let named = namesWords(trackers.map { t in t.name.flatMap { JSText.trim($0).isEmpty ? nil : $0 } ?? "Untitled" })
        let entries = trackers.reduce(0) { $0 + $1.entries }
        let with = entries == 0 ? "" : ", with \(n == 1 ? "its" : "their") \(JSFormat.pluralize(entries, "entry", "entries"))"
        let yours = n == 1 ? "Your tracker in it, \(named), goes too\(with)." : "Your \(n) trackers in it (\(named)) go too\(with)."
        return DeleteGroupWords(description: "\(yours) Everyone else loses \(rest)", button: "Delete it and \(JSFormat.pluralize(n, "tracker"))")
    }

    // MARK: A group challenge's board

    /// A ranked board as rows: rank, name (yours is "You"), the figure, and the
    /// bar's fraction of the leader. `hrefFor` links a member's row; yours has
    /// no link.
    ///
    /// A member with nothing read counts as 0 for the leader, as on the web, so
    /// where the least wins their row takes everyone's bar to 0.
    public static func groupBoardRows(_ ranked: [RankedRow], _ v: ChallengeValue?, hrefFor: ((String, RankedRow) -> String?)? = nil,
                                      locale: Locale, viewer: UnitsViewer) -> [GroupBoardRow] {
        let leastWins = Groups.rankOrder(v) == .asc
        let values = ranked.map { $0.current ?? 0 }.filter(\.isFinite)
        let top = (leastWins ? values.min() : values.max()) ?? 0
        let fmt = Groups.fmtFor(v, kind: isStreak(v) ? "streak" : "reach", locale: locale, viewer: viewer)
        return ranked.map { r in
            let current = r.current.flatMap { $0.isFinite ? $0 : nil }
            var fraction = 0.0
            if let current { fraction = leastWins ? (current > 0 ? top / current : 1) : top > 0 ? current / top : 0 }
            let did = r.did ?? ""
            return GroupBoardRow(id: r.id.isEmpty ? did : r.id, rank: r.rank,
                                 name: r.you ? "You" : r.name.flatMap { $0.isEmpty ? nil : $0 } ?? "A member",
                                 value: current.map(fmt) ?? "", fraction: max(0, min(1, fraction)), you: r.you,
                                 href: r.you || did.isEmpty ? nil : hrefFor?(did, r))
        }
    }

    private static func isStreak(_ v: ChallengeValue?) -> Bool { Units.isString(v?.raw["goal"]?.objectValue?["type"], "streak") }

    /// Your place on a group's board, "2nd" "of 3"; nil off it, alone on it, or
    /// with nothing to read.
    public static func groupPlace(_ ranked: [RankedRow]) -> Groups.Standing? {
        guard ranked.count > 1, let you = ranked.first(where: \.you), you.current != nil else { return nil }
        return Groups.Standing(strong: Groups.ordinal(Double(you.rank)), rest: "of \(ranked.count)", kind: "")
    }

    /// The line under a group's standings: the combined total where the figures
    /// add up (D-9), then what they are.
    public static func boardLine(_ ranked: [RankedRow], _ v: ChallengeValue?, locale: Locale, viewer: UnitsViewer) -> String {
        let together = Groups.togetherWords(ranked, v, locale: locale, viewer: viewer)
        let what = Groups.boardNote(v, days: isStreak(v), viewer: viewer)
        return together.isEmpty ? what : "\(together). \(what)"
    }

    // MARK: Someone else's tracker in a space

    /// Why a tracker in a space can't be shown, in one line.
    public static func remoteSpaceWhy(_ reason: RemoteSpaceReason?) -> String {
        guard let reason else { return remoteSpaceWhy(.error) }
        return switch reason {
        case .unsupported: "It’s kept in a private space, and private spaces aren’t available on this account."
        case .personal: "It’s kept in someone’s own private space, which only they can open."
        case .offline: "It’s kept in a private space. Opening it needs a connection."
        case .refused: "It’s kept in a private space, and only its members can open it. This account isn’t one of them."
        case .signin: "It’s kept in a private space. Sign in again to open it."
        case .signedOut: "It’s kept in a private space, which only its members can open once signed in."
        case .missing: "It isn’t in the private space any more. Its owner may have deleted it."
        case .partial: "It’s kept in a private space, and its owner’s server didn’t answer. Try again later."
        case .error: "It’s kept in a private space, and it couldn’t be read just now. Try again later."
        }
    }

    /// Why a read of a member's records failed. A lapsed session with this
    /// app's server is `signin`, never "you aren't a member": only a refusal
    /// from the space itself is `refused`.
    public static func spaceReadReason(status: Int?, code: String?, message: String?) -> RemoteSpaceReason {
        if code == "FRONTEND_SESSION_INVALID" || code == "OAUTH_SESSION_MISSING" || message == "Not authenticated" { return .signin }
        if status == 401 || status == 403 || contains(message, "not a member") || contains(message, "forbidden") { return .refused }
        return .error
    }
}
