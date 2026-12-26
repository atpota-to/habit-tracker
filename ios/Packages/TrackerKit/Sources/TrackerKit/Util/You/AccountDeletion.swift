// Deleting what the app keeps in an account (docs/design/account-deletion.md
// §3 to §9; `src/utils/accountDeletion.js`): the order the records go in, what
// follows a failure, which spaces are whose, what this device remembers of a
// deletion that has begun, and what is said once it is over. Pure.
// `AccountDeletionRunner` does it, `AccountDeletionWords` says it.
//
// Three things must never happen: something goes that isn't this account's or
// isn't this app's; it says done when it isn't; it begins without the person.

import Foundation

public enum AccountDeletion {
    // MARK: What goes, in order (§3.1)

    /// Everything the app keeps in a public repo is under this, and nothing
    /// that isn't is ever touched.
    public static let prefix = "\(trackerNS)."

    /// The 23 collections of the public repo, in the order they go. Entries go
    /// before the trackers they name, a block holds until the end, and
    /// `preferences` is last, so a stop never opens first run.
    public static let steps: [[TrackerCollection]] = [
        [.checkin, .entry],
        [.comment, .like, .challengeParticipant, .follow, .referral],
        [.dashboardWidget, .dashboard, .folder, .timer, .checkins],
        [.number, .time, .list, .dataset, .game, .project, .challenge],
        [.block, .progress, .profile, .preferences],
    ]

    /// After the challenges: a name the app doesn't know, from an early
    /// version or an agent.
    private static let unknownStep = 3

    private static let places: [String: Int] = {
        var places: [String: Int] = [:]
        for (step, collections) in steps.enumerated() {
            for (i, collection) in collections.enumerated() { places[collection.nsid] = step * 100 + i }
        }
        return places
    }()

    /// Whether a collection is one of the 23.
    public static func isKnown(_ nsid: String) -> Bool { places[nsid] != nil }

    /// Whether a collection is under the app's own name.
    public static func isOurs(_ nsid: String) -> Bool {
        let name = nsid.utf8, ours = prefix.utf8
        return name.count > ours.count && name.starts(with: ours)
    }

    /// Those of a repo's collections that are the app's, each once, in the
    /// order they go.
    public static func ours(_ collections: [String]) -> [String] {
        func place(_ nsid: String) -> Int { places[nsid] ?? unknownStep * 100 + 99 }
        return Set(collections.filter(isOurs)).sorted {
            place($0) == place($1) ? $0.utf8.lexicographicallyPrecedes($1.utf8) : place($0) < place($1)
        }
    }

    /// `habit` of `to.atpota.tracker.habit`.
    public static func shortName(_ nsid: String) -> String {
        isOurs(nsid) ? String(decoding: nsid.utf8.dropFirst(prefix.utf8.count), as: UTF8.self) : nsid
    }

    // MARK: How much (§5.2, §5.3)

    /// The most writes one `applyWrites` takes, and the most rows of a page.
    public static let batch = 200
    public static let page = 100
    /// What a host lets an app delete in an hour and in a day, less the tenth
    /// left to the person's other apps.
    static let anHour = 4500
    static let aDay = 31500

    /// How long to wait for a host that says where its limit stands: nil while
    /// there is room. A tenth is left to the person's other apps.
    static func roomWait(_ limit: RateLimit?) -> Int? {
        guard let limit, limit.limit > 0, limit.remaining * 10 < limit.limit else { return nil }
        return max(1, limit.resetIn)
    }

    /// How long to wait after the `times`th 429 in a row: as long as it asks,
    /// doubling to 15 minutes at most, and never less than it asks.
    static func limitWait(_ retryAfter: Int?, times: Int) -> Int {
        let asked = max(1, retryAfter ?? 60)
        guard asked < 900 else { return asked }
        return min(900, asked << min(max(times, 1) - 1, 10))
    }

    /// The waits before a host or a server that doesn't answer is asked again.
    static let pauses = [2, 8, 30]

    // MARK: When it can't go on (§5.4)

    /// What was asked of the host.
    enum Ask: Sendable {
        /// `describeRepo` and `listRecords`: nothing changes by asking again.
        case read
        /// One `applyWrites`.
        case batch
        /// One `deleteRecord`.
        case single
    }

    enum AfterFailure: Sendable, Hashable {
        case waitForConnection
        /// The host's limit, in seconds.
        case wait(Int)
        /// Lists and tries again after so many seconds.
        case again(Int)
        /// That page, one record at a time.
        case oneByOne
        /// The host has said no to this one record.
        case refused
        /// It has said nothing of this one, three times.
        case unanswered
        /// The sign-in doesn't cover this collection, and no sign-in of ours
        /// can: it is left, and named at the end.
        case without
        case halt(DeletionHalt)
    }

    private static let deactivated: Set<String> = ["RepoDeactivated", "AccountDeactivated"]
    private static let barred: Set<String> = ["RepoSuspended", "RepoTakendown", "RepoNotFound", "AccountTakedown"]

    /// `afterFailure(error, tries)`: `tries` is how many times in a row it has
    /// failed so, this one among them, and `limited` the same of 429s.
    ///
    /// - Parameter online: what the device says. A host that doesn't answer a
    ///   device that is online is one that isn't answering.
    static func afterFailure(_ error: any Error, of ask: Ask, tries: Int, limited: Int, online: Bool) -> AfterFailure {
        let error = XRPCError(error), code = error.code ?? ""
        if code == "ACCOUNT_CHANGED" || error == .notAuthenticated { return .halt(.signedOut(canLeave: false)) }
        if error.status == nil, !online { return .waitForConnection }
        if error.status == 429 { return .wait(limitWait(error.retryAfter, times: limited)) }
        if error.status == 401 {
            if code == "FRONTEND_SESSION_INVALID" { return .halt(.signedOut(canLeave: false)) }
            if code == "OAUTH_SESSION_MISSING" { return .halt(.signedOut(canLeave: true)) }
        }
        if code == "SCOPE_MISSING" { return error.base ? .halt(.scope) : .without }
        if deactivated.contains(code) { return .halt(.deactivated) }
        if barred.contains(code) { return .halt(.barred) }
        let isAnswer = !isUnclear(error) && error.status.map { !isTransientStatus($0) } ?? false
        switch ask {
        case .read:
            return tries <= pauses.count ? .again(pauses[tries - 1]) : .halt(.hostSilent)
        case .batch:
            return isAnswer || tries >= 3 ? .oneByOne : .again(pauses[tries - 1])
        case .single:
            if isAnswer { return .refused }
            return tries < 3 ? .again(pauses[tries - 1]) : .unanswered
        }
    }

    /// An answer that isn't the host's word: a page, or nothing, from a server
    /// in front of it while it is away. Our server names those to a write
    /// (backend/lib/unclear-answer.js); one from in front of our server has no
    /// name. As good as no answer: nothing was refused, and nothing is known to
    /// be gone.
    static func isUnclear(_ error: XRPCError) -> Bool {
        guard let code = error.code, !code.isEmpty else { return [403, 404, 405, 410].contains(error.status) }
        return code == "HOST_UNCLEAR"
    }

    /// What a failed call to our server says of whether it did its part.
    enum ServerSaid: Sendable, Hashable {
        /// It answered that it hasn't.
        case no
        /// This call did nothing, for want of a session. One before it, whose
        /// answer was lost, may be what ended the session.
        case notThisTime
        /// It said nothing, or that it broke down on the way.
        case perhaps
    }

    static func serverSaid(_ error: any Error) -> ServerSaid {
        let error = XRPCError(error)
        if error == .notAuthenticated || error.code == "ACCOUNT_CHANGED" || error.status == 401 { return .notThisTime }
        guard let status = error.status, status < 500 else { return .perhaps }
        return .no
    }

    // MARK: Private spaces (§6)

    /// What was heard of them.
    enum SpaceHearing: Sendable, Hashable {
        case listed([String])
        /// The host said now that it has none to serve.
        case unserved
        /// Our server has them switched off.
        case off
        /// Nobody said.
        case nothing
    }

    enum AfterSpaces: Sendable, Hashable {
        case delete(SpacePlan)
        case done
        /// Nothing to do, and the done page says none was looked for.
        case doneOff
        case ask
    }

    /// Whether a refusal says there is no such space: any 4xx that isn't about
    /// the sign-in, the host's limit or the account itself.
    static func saysGone(_ error: any Error) -> Bool {
        let error = XRPCError(error), code = error.code ?? ""
        guard let status = error.status, (400 ..< 500).contains(status), !isTransientStatus(status), status != 401, !isUnclear(error) else { return false }
        return code != "SCOPE_MISSING" && !deactivated.contains(code) && !barred.contains(code)
    }

    static func afterSpaces(_ hearing: SpaceHearing, known: [String], did: String) -> AfterSpaces {
        switch hearing {
        case .listed(let uris): .delete(SpacePlan(listed: uris, known: known, did: did))
        case .unserved where SpacePlan(listed: [], known: known, did: did).isEmpty: .done
        case .off where SpacePlan(listed: [], known: known, did: did).isEmpty: .doneOff
        case .unserved, .off, .nothing: .ask
        }
    }

    /// An account's spaces of this app's, in the order they go. A space of
    /// another app's, or of another kind, is nowhere in it.
    struct SpacePlan: Sendable, Hashable {
        /// Someone else's groups: what this account added to them goes.
        var joined: [String] = []
        /// This account's own: the groups, then the personal space.
        var own: [String] = []
        /// Those the host didn't list, which this device knew of.
        var unlisted: Set<String> = []

        var isEmpty: Bool { joined.isEmpty && own.isEmpty }

        init(listed: [String], known: [String], did: String) {
            var seen: Set<String> = []
            var personal: [String] = []
            for uri in listed + known where seen.insert(uri).inserted {
                guard let space = SpaceURI.parse(uri), space.isWhole else { continue }
                let isMine = JSText.utf8Equal(space.authority, did)
                if space.type == SpaceType.personal.nsid {
                    if isMine { personal.append(uri) } else { continue }
                } else if space.type == SpaceType.group.nsid {
                    if isMine { own.append(uri) } else { joined.append(uri) }
                } else {
                    continue
                }
                if !listed.contains(uri) { unlisted.insert(uri) }
            }
            own += personal
        }
    }

    /// Whether a space may be deleted by a runner made for `did`: it is that
    /// account's, and the whole space, never a record in it.
    static func mayDelete(space uri: String, did: String) -> Bool {
        guard !did.isEmpty, let space = SpaceURI.parse(uri), space.isWhole else { return false }
        return JSText.utf8Equal(space.authority, did) && SpaceType(nsid: space.type) != nil
    }

    /// What this account may have added to a group, entries first.
    static let groupCollections: [String] = {
        let all = SpaceType.group.collections.map(\.nsid)
        return ours(all)
    }()
}

private extension ParsedSpaceURI {
    /// The space itself, not a repo or a record in it.
    var isWhole: Bool { (did ?? "").isEmpty && (collection ?? "").isEmpty && (rkey ?? "").isEmpty }
}

// MARK: - Where it is

/// Why it stopped by itself and waits for the person.
public enum DeletionHalt: Sendable, Hashable {
    /// The account's host doesn't answer.
    case hostSilent
    /// The host won't let go of so many records.
    case refused(Int)
    case deactivated
    /// Suspended, taken down or gone at its host.
    case barred
    /// The sign-in is older than some of what the app saves.
    case scope
    /// The sign-in ended. `canLeave`: only the host's part of it did, and our
    /// own session is still good.
    case signedOut(canLeave: Bool)
    /// Something saves records as fast as they go.
    case busy
    /// Nobody said anything of the private spaces.
    case spaces
    /// Our server doesn't answer, with the records gone.
    case server
    /// Something is still on this device.
    case device

    /// The same row of the table, whatever its figure: what counts as another
    /// try at it.
    var row: String {
        switch self {
        case .refused: "refused"
        case .signedOut: "signedOut"
        default: "\(self)"
        }
    }

    /// The person has to sign in again: said, and nothing went wrong.
    public var isSignIn: Bool {
        switch self {
        case .scope, .signedOut: true
        default: false
        }
    }

    /// What is left of the records when the person leaves the rest here.
    var leftRecords: DeletionNote.Records? {
        switch self {
        case .hostSilent: .silent
        case .refused: .refused
        case .deactivated: .deactivated
        case .barred: .barred
        case .signedOut: .signin
        case .busy: .busy
        case .scope, .spaces, .server, .device: nil
        }
    }

    /// Leave the rest is offered.
    public var canLeave: Bool {
        switch self {
        case .hostSilent, .refused, .deactivated, .barred, .busy: true
        case .signedOut(let canLeave): canLeave
        case .scope, .spaces, .server, .device: false
        }
    }
}

/// Where a deletion stands (§4.3).
public enum DeletionStage: Sendable, Hashable {
    /// Every launch, and every sign-in, of an account whose deletion has begun.
    case question
    case records
    case spaces
    case server
    case device
    /// It goes on by itself once there is a connection.
    case offline
    /// It goes on by itself at about then: the host's limit.
    case limit(until: Date)
    case halted(DeletionHalt)

    /// Something is being sent, so the screen stays on.
    public var keepsAwake: Bool {
        switch self {
        case .records, .spaces, .server, .device: true
        case .question, .offline, .limit, .halted: false
        }
    }

    /// It waits, and will go on by itself.
    public var isWaiting: Bool {
        switch self {
        case .offline, .limit: true
        default: false
        }
    }
}

public enum DeletionButton: Sendable, Hashable, CaseIterable {
    case goOn, signIn, openHost, tryAgain, goOnWithoutSpaces, leaveRest, notNow, stop, accounts
}

extension AccountDeletion {
    /// After this many tries at the same thing, the spaces can be gone on
    /// without, and the contact page is named.
    static let manyTries = 3

    /// What can be pressed (§13.3, §13.4), in the order it is drawn.
    public static func buttons(_ stage: DeletionStage, tries: Int) -> [DeletionButton] {
        switch stage {
        case .question: [.goOn, .stop, .accounts]
        case .records, .spaces, .offline, .limit: [.stop, .accounts]
        case .server, .device: []
        case .halted(.device): [.tryAgain, .notNow]
        case .halted(let halt): offered(halt, tries: tries) + [.stop, .accounts]
        }
    }

    private static func offered(_ halt: DeletionHalt, tries: Int) -> [DeletionButton] {
        switch halt {
        case .hostSilent, .refused, .busy: [.tryAgain, .leaveRest]
        case .deactivated, .barred: [.openHost, .tryAgain, .leaveRest]
        case .scope: [.signIn]
        case .signedOut(let canLeave): canLeave ? [.signIn, .leaveRest] : [.signIn]
        case .spaces: tries >= manyTries ? [.tryAgain, .goOnWithoutSpaces] : [.tryAgain]
        case .server, .device: [.tryAgain]
        }
    }
}

/// When a screen reader is told how far it has come (§13.3): at most every 30
/// seconds or every tenth, whichever is later.
public struct DeletionAnnouncer: Sendable {
    private var at: Duration?
    private var deleted = 0

    public init() {}

    /// - Parameter now: a steady reading; only differences mean anything.
    public mutating func isDue(deleted: Int, total: Int?, now: Duration) -> Bool {
        guard let at else {
            self.at = now
            self.deleted = deleted
            return false
        }
        let tenth = max(1, (total ?? 0) / 10)
        guard now - at >= .seconds(30), deleted - self.deleted >= tenth else { return false }
        self.at = now
        self.deleted = deleted
        return true
    }
}

// MARK: - What a repo's limit says

/// Where an account stands with its host's limit (§9.2), from the backend's
/// `limit` beside every write's answer.
public struct RateLimit: Sendable, Hashable {
    public var limit: Int
    public var remaining: Int
    /// Seconds.
    public var resetIn: Int

    public init(limit: Int, remaining: Int, resetIn: Int) {
        self.limit = limit
        self.remaining = remaining
        self.resetIn = resetIn
    }

    init?(json: JSONValue?) {
        guard let o = json?.objectValue, let limit = o["limit"]?.wholeNumber, let remaining = o["remaining"]?.wholeNumber,
              let resetIn = o["resetIn"]?.wholeNumber else { return nil }
        self.init(limit: limit, remaining: remaining, resetIn: resetIn)
    }
}

extension JSONValue {
    /// A whole number of a size that can be counted with; nil for anything else.
    var wholeNumber: Int? {
        guard let value = doubleValue, value.isFinite, value.magnitude < 1e12 else { return nil }
        return Int(value.rounded(.up))
    }
}

// MARK: - Support that goes on billing

/// One way an account's support is paid for (§9.2 `billing`).
public struct SupportBill: Sendable, Hashable {
    /// "stripe", "apple" or "patreon".
    public var provider: String
    /// nil: it isn't known.
    public var renews: Bool?
    /// ISO 8601.
    public var until: String?

    public init(provider: String, renews: Bool? = nil, until: String? = nil) {
        self.provider = provider
        self.renews = renews
        self.until = until
    }

    init?(json: JSONValue) {
        guard let o = json.objectValue, let provider = o["provider"]?.stringValue, !provider.isEmpty else { return nil }
        self.init(provider: provider, renews: o["renews"]?.boolValue, until: o["until"]?.stringValue)
    }

    /// nil for anything but a list: not said is not none.
    static func list(json: JSONValue?) -> [SupportBill]? {
        json?.arrayValue.map { $0.compactMap(SupportBill.init(json:)) }
    }

    var json: OrderedJSON {
        .object([.init("provider", .string(provider)), .init("renews", renews.map(OrderedJSON.bool) ?? .null),
                 .init("until", until.map(OrderedJSON.string) ?? .null)])
    }
}

/// `POST /account/delete`'s answer (§9.1).
public struct DeletionAnswer: Sendable, Hashable {
    public struct Support: Sendable, Hashable {
        public var stripe: DeletionNote.Stripe?
        public var billing: [SupportBill]

        public init(stripe: DeletionNote.Stripe? = nil, billing: [SupportBill] = []) {
            self.stripe = stripe
            self.billing = billing
        }
    }

    /// This session's call had already worked.
    public var again: Bool
    /// What the host still listed at the end.
    public var recordsLeft: [String]
    /// nil: not known.
    public var support: Support?

    public init(again: Bool = false, recordsLeft: [String] = [], support: Support? = nil) {
        self.again = again
        self.recordsLeft = recordsLeft
        self.support = support
    }

    init(json: JSONObject) {
        again = json["again"] == .bool(true)
        recordsLeft = json["recordsLeft"]?.arrayValue?.compactMap(\.stringValue) ?? []
        support = again ? nil : json["support"]?.objectValue.map {
            Support(stripe: $0["stripe"]?.stringValue.flatMap(DeletionNote.Stripe.init(rawValue:)),
                    billing: SupportBill.list(json: $0["billing"]) ?? [])
        }
    }
}

// MARK: - The done page's note

/// What the done page says, kept in `tracker-deleted` so that it outlives the
/// account it is about (§4.1).
public struct DeletionNote: Sendable, Hashable {
    public enum Stripe: String, Sendable, Hashable {
        case cancelled, pending
    }

    /// Why records are left.
    public enum Records: String, Sendable, Hashable, CaseIterable {
        case refused, deactivated, barred, silent, signin, busy
    }

    public enum Spaces: String, Sendable, Hashable {
        /// This device knew of some.
        case known
        /// It knew of none.
        case perhaps
    }

    public struct Left: Sendable, Hashable {
        public var records: Records?
        /// How many the host refused.
        public var count: Int
        public var spaces: Spaces?
        /// Collections no sign-in of ours may delete, by their short names.
        public var other: [String]

        public init(records: Records? = nil, count: Int = 0, spaces: Spaces? = nil, other: [String] = []) {
            self.records = records
            self.count = count
            self.spaces = spaces
            self.other = other
        }

        public var isNothing: Bool { records == nil && spaces == nil && other.isEmpty }

        init(json: JSONValue?) {
            let o = json?.objectValue ?? [:]
            self.init(records: o["records"]?.stringValue.map { Records(rawValue: $0) ?? .busy }, count: o["count"]?.wholeNumber ?? 0,
                      spaces: o["spaces"]?.stringValue.map { Spaces(rawValue: $0) ?? .perhaps },
                      other: o["other"]?.arrayValue?.compactMap(\.stringValue) ?? [])
        }

        var json: OrderedJSON {
            .object([
                .init("records", records.map { .string($0.rawValue) } ?? .null), .init("count", .int(count)),
                .init("spaces", spaces.map { .string($0.rawValue) } ?? .null), .init("other", .array(other.map(OrderedJSON.string))),
            ])
        }
    }

    public var handle: String?
    /// The account's host, as the words name it.
    public var host: String
    /// nil: it isn't known.
    public var billing: [SupportBill]?
    public var stripe: Stripe?
    /// Our server has private spaces switched off, so none was looked for.
    public var spacesOff: Bool
    public var left: Left

    public init(handle: String? = nil, host: String = "", billing: [SupportBill]? = nil, stripe: Stripe? = nil,
                spacesOff: Bool = false, left: Left = Left()) {
        self.handle = handle
        self.host = host
        self.billing = billing
        self.stripe = stripe
        self.spacesOff = spacesOff
        self.left = left
    }

    /// Once the server has done its part. An answer that says nothing of the
    /// support (it had already worked, or was lost) leaves what was known when
    /// the person confirmed, and a Stripe plan then isn't known to be over.
    public init(_ flag: DeletionFlag, plan: DeletionPlan, answer: DeletionAnswer?) {
        var left = plan.left
        if let answer, !answer.recordsLeft.isEmpty, left.records == nil { left.records = .busy }
        let support = answer?.support
        let hadStripe = flag.billing?.contains { $0.provider == "stripe" } == true
        self.init(handle: flag.handle, host: plan.host, billing: support?.billing ?? flag.billing,
                  stripe: support == nil ? (hadStripe ? .pending : nil) : support?.stripe, spacesOff: plan.spacesOff, left: left)
    }

    /// nil for anything but a note. What a later version wrote and this one
    /// can't read is still a note: something was left, or the page says so.
    init?(json: JSONValue?) {
        guard let o = json?.objectValue else { return nil }
        self.init(handle: o["handle"]?.stringValue, host: o["host"]?.stringValue ?? "", billing: SupportBill.list(json: o["billing"]),
                  stripe: o["stripe"]?.stringValue.flatMap(Stripe.init(rawValue:)), spacesOff: o["spacesOff"] == .bool(true),
                  left: Left(json: o["left"]))
    }

    var json: OrderedJSON {
        func text(_ value: String?) -> OrderedJSON { value.map(OrderedJSON.string) ?? .null }
        return .object([
            .init("v", .int(1)), .init("handle", text(handle)), .init("host", .string(host)),
            .init("billing", billing.map { .array($0.map(\.json)) } ?? .null), .init("stripe", text(stripe?.rawValue)),
            .init("spacesOff", .bool(spacesOff)), .init("left", left.json),
        ])
    }
}

/// What the one call to our server is made with: the parts of the done page
/// only this device knows (§4.1). Kept before the call goes out, so an answer
/// that is lost still has its page, and a call that never went out can be told
/// from one that worked.
public struct DeletionPlan: Sendable, Hashable {
    /// The account's host, as the words name it; "" when nobody says.
    public var host: String
    public var spacesOff: Bool
    public var left: DeletionNote.Left

    public init(host: String = "", spacesOff: Bool = false, left: DeletionNote.Left = .init()) {
        self.host = host
        self.spacesOff = spacesOff
        self.left = left
    }

    init?(json: JSONValue?) {
        guard let o = json?.objectValue else { return nil }
        self.init(host: o["host"]?.stringValue ?? "", spacesOff: o["spacesOff"] == .bool(true), left: DeletionNote.Left(json: o["left"]))
    }

    var json: OrderedJSON { .object([.init("host", .string(host)), .init("spacesOff", .bool(spacesOff)), .init("left", left.json)]) }
}

// MARK: - The flag

/// What this device keeps of a deletion that has begun (§4.1). Only the
/// person's own Confirm makes one (`DeletionFlags.begin`).
public struct DeletionFlag: Sendable, Hashable {
    public var handle: String?
    /// Records gone so far, over every launch.
    public var deleted: Int
    /// Records there were; nil when no whole load had come back.
    public var total: Int?
    /// Every space of this app's the device knew of then.
    public var spaces: [String]
    /// What was said of their support then; nil when it couldn't be read.
    public var billing: [SupportBill]?
    /// The call to our server went out with this, and wasn't refused.
    public var plan: DeletionPlan?
    /// Set once the server has done its part: only this device is left.
    public var device: DeletionNote?

    public init(handle: String? = nil, deleted: Int = 0, total: Int? = nil, spaces: [String] = [], billing: [SupportBill]? = nil,
                plan: DeletionPlan? = nil, device: DeletionNote? = nil) {
        self.handle = handle
        self.deleted = deleted
        self.total = total
        self.spaces = spaces
        self.billing = billing
        self.plan = plan
        self.device = device
    }

    /// nil for text that isn't one: it still counts as a flag, and is asked
    /// about (`DeletionFlags.isFlagged`).
    init?(json: JSONValue?) {
        guard let o = json?.objectValue else { return nil }
        self.init(handle: o["handle"]?.stringValue, deleted: max(0, o["deleted"]?.wholeNumber ?? 0), total: o["total"]?.wholeNumber,
                  spaces: o["spaces"]?.arrayValue?.compactMap(\.stringValue) ?? [], billing: SupportBill.list(json: o["billing"]),
                  plan: DeletionPlan(json: o["plan"]), device: DeletionNote(json: o["device"]))
    }

    var json: OrderedJSON {
        .object([
            .init("v", .int(1)), .init("handle", handle.map(OrderedJSON.string) ?? .null), .init("deleted", .int(deleted)),
            .init("total", total.map(OrderedJSON.int) ?? .null), .init("spaces", .array(spaces.map(OrderedJSON.string))),
            .init("billing", billing.map { .array($0.map(\.json)) } ?? .null), .init("plan", plan?.json ?? .null),
            .init("device", device?.json ?? .null),
        ])
    }
}

// MARK: - What the page counts

/// `accountCounts(state)`: what a whole load found (§5.3).
public struct DeletionCounts: Sendable, Hashable {
    /// The trackers and entries the page names, private ones too.
    public var trackers: Int
    public var entries: Int
    /// Every record of §3.1 the store holds: what the bar is out of.
    public var total: Int

    public init(trackers: Int, entries: Int, total: Int) {
        self.trackers = trackers
        self.entries = entries
        self.total = total
    }

    /// - Parameters:
    ///   - isClockRunning: the clock is a record of its own, unless it runs on
    ///     a tracker in a space.
    public init(_ held: RecordSlices, isClockRunning: Bool) {
        func inRepo(_ records: [RepoRecord]) -> Int { records.count { $0.space == nil && !SpaceURI.isSpace($0.uri) } }
        var entries = 0, total = 0
        for list in held.entriesByTracker.values {
            entries += list.count
            total += inRepo(list)
        }
        self.entries = entries
        trackers = held.trackers.count
        total += inRepo(held.trackers)
        for list in [held.folders, held.challenges, held.participations, held.follows, held.likes, held.blocks, held.dashboards,
                     held.widgets, held.checkinRecords] { total += inRepo(list) }
        for one in [held.preferences, held.progress, held.referral, held.profile, held.checkins] where one != nil { total += 1 }
        self.total = total + (isClockRunning ? 1 : 0)
    }
}
