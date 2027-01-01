// The moderator's side of moderation (web D-65; docs/ios/port/28-moderation.md
// §2; `src/utils/moderator.js`, held to it by `Fixtures/moderator.json`): what
// a moderator may do to what, the words of every control, and the queue as
// the Moderation page lists it.
//
// A moderator is an account the backend's MODERATOR_DIDS names. The session
// says so (`AuthSession.moderator`), which only decides what is drawn: the
// server checks every action itself.
//
// Three things can be done, each undone the same way:
//
//   hide    one record (a check-in, a reply or a note, a tracker, a challenge)
//           isn't shown to anyone else
//   limit   an account is kept off the feeds (All, Following, Discover,
//           Starting soon, the leaderboard); its pages still open by a link
//   stop    nothing of an account is shown to anyone else
//
// and a report can be dismissed, which hides nothing. The person isn't told,
// by any of them: every confirm says so.
//
// A target is a report's (`ReportTarget`). An action is the backend's
// (`backend/api/moderation/review.js#actionOut`).

import Foundation

/// One thing a moderator did, as the backend holds it.
public struct ModerationAction: Sendable, Hashable, Identifiable {
    /// The row's id, as text (the backend's is a number).
    public var id: String
    /// `hide`, `limit`, `stop` or `dismiss`.
    public var action: String
    /// `account`, or a record's type.
    public var type: String
    /// Whose it is.
    public var did: String
    /// The record's address; nil for an account.
    public var uri: String?
    public var collection: String?
    /// The moderator; `deleted` once that account is gone.
    public var by: String?
    public var note: String?
    /// The reports it answered, counted by reason.
    public var reports: [String: Int]
    /// When, as the server wrote it.
    public var at: String
    /// When it was undone; nil while it stands.
    public var liftedAt: String?
    public var liftedBy: String?

    public init(id: String, action: String, type: String = "account", did: String, uri: String? = nil, collection: String? = nil,
                by: String? = nil, note: String? = nil, reports: [String: Int] = [:], at: String = "", liftedAt: String? = nil,
                liftedBy: String? = nil) {
        self.id = id
        self.action = action
        self.type = type
        self.did = did
        self.uri = uri
        self.collection = collection
        self.by = by
        self.note = note
        self.reports = reports
        self.at = at
        self.liftedAt = liftedAt
        self.liftedBy = liftedBy
    }

    /// The backend's row; nil for one with no id or no action. Read as the
    /// web reads it: a value that is falsy there is none here.
    public init?(json: JSONValue?) {
        guard let o = json?.objectValue, let id = Moderator.idText(o["id"]), let action = Moderator.text(o["action"]) else { return nil }
        var counts: [String: Int] = [:]
        for (reason, count) in o["reports"]?.objectValue ?? [:] {
            let n = jsNumber(count)
            counts[reason] = n.isNaN ? 0 : Int(max(-0x1p53, min(0x1p53, n)))
        }
        self.init(id: id, action: action, type: Moderator.text(o["type"]) ?? "", did: Moderator.text(o["did"]) ?? "",
                  uri: Moderator.text(o["uri"]), collection: Moderator.text(o["collection"]), by: Moderator.text(o["by"]),
                  note: Moderator.text(o["note"]), reports: counts, at: Moderator.text(o["at"]) ?? "",
                  liftedAt: Moderator.text(o["liftedAt"]), liftedBy: Moderator.text(o["liftedBy"]))
    }

    /// `id` as the backend is sent it: the number it gave.
    public var idJSON: JSONValue { Moderator.idJSON(id) }

    /// `subjectOf`: what it was done to, as a target: the record, or the account.
    public var subject: ReportTarget {
        if let uri, !uri.isEmpty { return ReportTarget(type: type, did: did, uri: uri) }
        return ReportTarget(type: ReportType.account.rawValue, did: did)
    }

    /// Whether it stands: not undone.
    public var isLive: Bool { liftedAt == nil }
}

/// One open report, as a moderator reads it (`reportOut`). The reporter is
/// named: a moderator weighs who reports whom.
public struct ModerationReport: Sendable, Hashable, Identifiable {
    public var id: String
    public var type: String
    public var did: String?
    public var uri: String?
    public var collection: String?
    public var reason: String
    public var details: String?
    public var reporter: String?
    public var reporterHandle: String?
    public var at: String

    public init(id: String, type: String, did: String? = nil, uri: String? = nil, collection: String? = nil, reason: String = "",
                details: String? = nil, reporter: String? = nil, reporterHandle: String? = nil, at: String = "") {
        self.id = id
        self.type = type
        self.did = did
        self.uri = uri
        self.collection = collection
        self.reason = reason
        self.details = details
        self.reporter = reporter
        self.reporterHandle = reporterHandle
        self.at = at
    }

    /// The backend's row; nil for one with no id.
    public init?(json: JSONValue?) {
        guard let o = json?.objectValue, let id = Moderator.idText(o["id"]) else { return nil }
        self.init(id: id, type: Moderator.text(o["type"]) ?? "", did: Moderator.text(o["did"]), uri: Moderator.text(o["uri"]),
                  collection: Moderator.text(o["collection"]), reason: Moderator.text(o["reason"]) ?? "",
                  details: Moderator.text(o["details"]), reporter: Moderator.text(o["reporter"]),
                  reporterHandle: Moderator.text(o["reporterHandle"]), at: Moderator.text(o["at"]) ?? "")
    }
}

/// A line or two of a record the queue names, read by the server.
public struct ModerationExcerpt: Sendable, Hashable {
    public var title: String
    public var text: String
    public var day: String?
    public var handle: String?

    public init(title: String = "", text: String = "", day: String? = nil, handle: String? = nil) {
        self.title = title
        self.text = text
        self.day = day
        self.handle = handle
    }

    public init?(json: JSONValue?) {
        guard let o = json?.objectValue else { return nil }
        self.init(title: Moderator.text(o["title"]) ?? "", text: Moderator.text(o["text"]) ?? "", day: Moderator.text(o["day"]),
                  handle: Moderator.text(o["handle"]))
    }
}

/// What the backend is sent: an account, or a record and whose it is.
public struct ModerationSubject: Sendable, Hashable {
    public var type: String
    public var did: String
    public var uri: String?
    public var collection: String?

    public init(type: String, did: String, uri: String? = nil, collection: String? = nil) {
        self.type = type
        self.did = did
        self.uri = uri
        self.collection = collection
    }

    /// The account alone.
    public static func account(_ did: String) -> ModerationSubject { ModerationSubject(type: ReportType.account.rawValue, did: did) }

    /// Whether it is one record (not an account).
    public var isRecord: Bool { type != ReportType.account.rawValue && uri?.isEmpty == false }
}

/// What stands, to look up.
public struct StandingIndex: Sendable, Hashable {
    /// A record's address → the hide on it.
    public var hidden: [String: ModerationAction] = [:]
    /// An account → its limit or its stop.
    public var accounts: [String: ModerationAction] = [:]

    public init() {}

    public static let empty = StandingIndex()
}

/// One item of a menu, as data.
public struct ModeratorChoice: Sendable, Hashable, Identifiable {
    /// `hide`, `show`, `limit`, `unlimit`, `stop`, `unstop` or `dismiss`.
    public var key: String
    public var label: String
    /// What it does; nil for one that undoes.
    public var action: String?
    /// A sheet asks first.
    public var confirm: Bool
    /// The id of the standing action it undoes.
    public var lift: String?

    public var id: String { key }

    public init(key: String, label: String, action: String? = nil, confirm: Bool = false, lift: String? = nil) {
        self.key = key
        self.label = label
        self.action = action
        self.confirm = confirm
        self.lift = lift
    }
}

/// Open reports about one thing.
public struct ReportGroup: Sendable, Hashable, Identifiable {
    /// A record's address, or `account:<did>`.
    public var key: String
    public var subject: ModerationSubject
    public var count: Int
    /// The most given first.
    public var reasons: [Reason]
    /// The newest first.
    public var reports: [ModerationReport]
    /// When the newest was sent.
    public var latest: String

    public var id: String { key }

    public struct Reason: Sendable, Hashable {
        public var reason: String
        public var count: Int
    }
}

/// A row's words.
public struct ModeratorRow: Sendable, Hashable {
    public var title: String
    public var subtitle: String
    public var value: String

    public init(title: String, subtitle: String = "", value: String = "") {
        self.title = title
        self.subtitle = subtitle
        self.value = value
    }
}

public enum Moderator {
    /// `MOD_ACTIONS`.
    public static let actions = ["hide", "limit", "stop", "dismiss"]
    /// `MOD_RECORD_TYPES`.
    public static let recordTypes = ["tracker", "entry", "comment", "challenge"]
    /// `MOD_ROW`: the row in Settings and the page's title.
    public static let row = "Moderation"

    private static let thisAccount = "this account"

    // MARK: Reading the backend's rows

    /// `x || null` as text: nil for a value JS reads as falsy.
    static func text(_ v: JSONValue?) -> String? {
        jsTruthy(v) ? jsString(v) : nil
    }

    /// An id as the backend is sent it: the number it gave, which is a row's;
    /// anything else as it is.
    public static func idJSON(_ id: String) -> JSONValue {
        let digits = id.utf8
        if (1 ... 15).contains(digits.count), digits.allSatisfy({ (UInt8(ascii: "0") ... UInt8(ascii: "9")).contains($0) }), let n = Int(id) {
            return .int(n)
        }
        return .string(id)
    }

    /// A row's id as text; nil for none.
    static func idText(_ v: JSONValue?) -> String? {
        switch v {
        case .int(let n): String(n)
        case .string(let s): s.isEmpty ? nil : s
        case .double: jsString(v)
        default: nil
        }
    }

    private static func person(_ t: ReportTarget?) -> PersonRef? {
        t.map { PersonRef(did: $0.did, handle: $0.handle, name: $0.name) }
    }

    // MARK: A public record's address

    /// A public record's address taken apart.
    public struct RecordAddress: Sendable, Hashable {
        public var did: String
        public var collection: String
        public var rkey: String
    }

    private static func isLower(_ b: UInt8) -> Bool { (UInt8(ascii: "a") ... UInt8(ascii: "z")).contains(b) }
    private static func isLetter(_ b: UInt8) -> Bool { isLower(b) || (UInt8(ascii: "A") ... UInt8(ascii: "Z")).contains(b) }
    private static func isAlnum(_ b: UInt8) -> Bool { isLetter(b) || (UInt8(ascii: "0") ... UInt8(ascii: "9")).contains(b) }
    private static func among(_ b: UInt8, _ marks: String) -> Bool { marks.utf8.contains(b) }

    /// `recordOf`: `at://<did>/<collection>/<rkey>`, a public record. Nothing
    /// in a space is in the index, so nothing in a space can be hidden there.
    public static func recordOf(_ uri: String?) -> RecordAddress? {
        guard let uri else { return nil }
        let head = Array("at://".utf8), bytes = Array(uri.utf8)
        guard bytes.starts(with: head) else { return nil }
        let parts = bytes[head.count...].split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false).map(Array.init)
        guard parts.count == 3 else { return nil }
        let did = parts[0], collection = parts[1], rkey = parts[2]

        // did:[a-z]+:[a-zA-Z0-9._:%-]+
        let lead = Array("did:".utf8)
        guard did.starts(with: lead) else { return nil }
        let method = did[lead.count...].prefix(while: isLower)
        let rest = did[(lead.count + method.count)...]
        guard !method.isEmpty, rest.first == UInt8(ascii: ":"), rest.count > 1,
              rest.dropFirst().allSatisfy({ isAlnum($0) || among($0, "._:%-") }) else { return nil }

        // [a-zA-Z][a-zA-Z0-9-]*(\.[a-zA-Z][a-zA-Z0-9-]*)+
        let names = collection.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        guard names.count >= 2, names.allSatisfy({ name in
            guard let first = name.first, isLetter(first) else { return false }
            return name.dropFirst().allSatisfy { isAlnum($0) || $0 == UInt8(ascii: "-") }
        }) else { return nil }

        // [A-Za-z0-9._:~-]{1,512}
        guard (1 ... 512).contains(rkey.count), rkey.allSatisfy({ isAlnum($0) || among($0, "._:~-") }) else { return nil }

        return RecordAddress(did: String(decoding: did, as: UTF8.self), collection: String(decoding: collection, as: UTF8.self),
                             rkey: String(decoding: rkey, as: UTF8.self))
    }

    // MARK: What may be done to what

    /// `INDEXED_PREFIX`: the index holds this app's own records and no other
    /// app's, so only those can be hidden in it. A report may be about
    /// another app's record: feedback (web D-61) is userinput.app's.
    public static let indexedPrefix = "app.ethogram."

    /// `indexedRecordOf`: the address of a public record the index holds,
    /// under this account.
    private static func isIndexedRecord(_ uri: String?, of did: String) -> Bool {
        guard let address = recordOf(uri) else { return false }
        return JSText.utf8Equal(address.did, did) && address.collection.utf8.starts(with: indexedPrefix.utf8)
    }

    /// `canModerateTarget`: only a moderator, never their own, an account by
    /// its DID, a record by a public address that is its owner's and that
    /// the index holds.
    public static func canModerateTarget(_ t: ReportTarget?, viewerDid: String?, moderator: Bool) -> Bool {
        guard moderator, let viewerDid, !viewerDid.isEmpty, let t, let did = t.did, !did.isEmpty else { return false }
        if JSText.utf8Equal(did, viewerDid) { return false }
        if t.type == ReportType.account.rawValue { return true }
        guard recordTypes.contains(t.type) else { return false }
        return isIndexedRecord(t.uri, of: did)
    }

    /// `canHide`: only a public record of its owner's that the index holds
    /// can be hidden. A report may be about more (a record in a space, or
    /// another app's, as feedback is: the index never holds either): its
    /// reports can still be dismissed, and its account acted on.
    public static func canHide(type: String?, did: String?, uri: String?) -> Bool {
        guard let type, recordTypes.contains(type), let did, !did.isEmpty else { return false }
        return isIndexedRecord(uri, of: did)
    }

    /// `FEEDBACK_NOUNS`: the feedback board's two records, and what the queue
    /// calls each.
    private static let feedbackDiscussion = "app.userinput.discussion"
    private static let feedbackNouns = [feedbackDiscussion: "Feedback", "app.userinput.reply": "Feedback reply"]

    /// `feedbackSubject`'s answer: a report's subject on the feedback board.
    /// A reply doesn't say which feedback it is under.
    public struct FeedbackSubject: Sendable, Equatable {
        public var did: String
        public var rkey: String
        public var reply: Bool
    }

    /// `feedbackSubject`: nil for anything that isn't on the feedback board.
    public static func feedbackSubject(type: String?, uri: String?) -> FeedbackSubject? {
        guard type != ReportType.account.rawValue, let address = recordOf(uri), feedbackNouns[address.collection] != nil else { return nil }
        return FeedbackSubject(did: address.did, rkey: address.rkey, reply: address.collection != feedbackDiscussion)
    }

    public static func feedbackSubject(_ subject: ModerationSubject?) -> FeedbackSubject? {
        feedbackSubject(type: subject?.type, uri: subject?.uri)
    }

    /// `FEEDBACK_ELSEWHERE`: under a feedback report's choices, why there is
    /// no Hide among them.
    public static let feedbackElsewhere = "To hide it, use the feedback board’s own Hide."

    public static func canHide(_ subject: ModerationSubject?) -> Bool {
        guard let subject else { return false }
        return canHide(type: subject.type, did: subject.did, uri: subject.uri)
    }

    public static func canHide(_ t: ReportTarget?) -> Bool {
        guard let t else { return false }
        return canHide(type: t.type, did: t.did, uri: t.uri)
    }

    /// `probeOwner`: whose a key is: an account's DID itself, or the account
    /// a public record's address is under.
    public static func probeOwner(_ key: String) -> String {
        if key.hasPrefix("did:") { return key }
        let rest = String(decoding: Array(key.utf16.dropFirst("at://".utf16.count)), as: UTF16.self)
        return rest.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
    }

    /// What `probeKeys` answers.
    public struct ProbeKeys: Sendable, Hashable {
        /// The account's DID and the public records' addresses, each once.
        public var keys: [String]
        /// A handle, or an address under one, was given: the page waits for
        /// it to resolve and asks nothing (`keys` is then empty).
        public var held: Bool

        public init(keys: [String] = [], held: Bool = false) {
            self.keys = keys
            self.held = held
        }
    }

    /// `probeKeys`: what a page may ask the index about, before it shows
    /// something it read from someone's own host. Never the viewer's own
    /// account nor a record of theirs (the person isn't told), never a record
    /// in a space (the index doesn't hold one). The index knows an account by
    /// its DID and a record by `at://<did>/…`, so a handle, or an address
    /// under one, can't be asked: its answer would always be "not hidden".
    public static func probeKeys(viewerDid: String?, did: String?, uris: [String?] = []) -> ProbeKeys {
        let viewer = viewerDid.flatMap { $0.isEmpty ? nil : $0 }
        if let did, !did.isEmpty, let viewer, JSText.utf8Equal(did, viewer) { return ProbeKeys() }
        let given = ([did] + uris).compactMap { $0 }.filter { !$0.isEmpty && !$0.hasPrefix("at:space/") }
        if given.contains(where: { !($0.hasPrefix("did:") || $0.hasPrefix("at://did:")) }) { return ProbeKeys(held: true) }
        var seen = Set<[UInt8]>()
        return ProbeKeys(keys: given.filter { key in
            if let viewer, JSText.utf8Equal(probeOwner(key), viewer) { return false }
            return seen.insert(Array(key.utf8)).inserted
        })
    }

    /// `moderationSubject`: what the backend is sent; nil with nobody to name.
    public static func moderationSubject(_ t: ReportTarget?) -> ModerationSubject? {
        guard let t, let did = t.did, !did.isEmpty else { return nil }
        guard t.type != ReportType.account.rawValue, let uri = t.uri, !uri.isEmpty else { return .account(did) }
        return ModerationSubject(type: t.type, did: did, uri: uri)
    }

    /// `standingIndex`: what stands, to look up. Of two on one thing, the last
    /// listed counts.
    public static func standingIndex(_ standing: [ModerationAction]) -> StandingIndex {
        var index = StandingIndex()
        for a in standing where a.isLive {
            if a.action == "hide", let uri = a.uri, !uri.isEmpty {
                index.hidden[uri] = a
            } else if a.action == "limit" || a.action == "stop", !a.did.isEmpty {
                index.accounts[a.did] = a
            }
        }
        return index
    }

    /// `targetState`: the standing hide on a record, the standing limit or
    /// stop on its account.
    public static func targetState(_ index: StandingIndex, _ t: ReportTarget?) -> (hidden: ModerationAction?, level: ModerationAction?) {
        (t?.uri.flatMap { $0.isEmpty ? nil : index.hidden[$0] }, t?.did.flatMap { $0.isEmpty ? nil : index.accounts[$0] })
    }

    // MARK: The controls' words

    /// `MOD_WORDS`.
    public enum Words {
        public static let hide = "Hide for everyone"
        public static let show = "Show again"
        public static let limit = "Keep off feeds"
        public static let unlimit = "Put back in feeds"
        public static let stop = "Stop showing this account"
        public static let unstop = "Show this account again"
        public static let dismiss = "Dismiss"
        public static let open = "Open"
    }

    /// `moderatorChoices`: a menu's moderator items, as data.
    ///
    /// A record's menu hides it, or shows it again (`label`, the record in
    /// words, where a menu holds several: "Hide Run 8.4 km for everyone"),
    /// and (with `account`, while the account has no standing level) offers
    /// to keep its owner off feeds, named. An account's menu has the two
    /// levels: what stands is undone, and a limit can still be raised to a
    /// stop; `named` says whose, for a menu that isn't on their own page.
    public static func moderatorChoices(_ t: ReportTarget?, _ index: StandingIndex = .empty, account: Bool = true,
                                        named: Bool = false, label: String = "") -> [ModeratorChoice] {
        let (hidden, level) = targetState(index, t)
        let who = Moderation.personWords(person(t))
        if t?.type != ReportType.account.rawValue {
            var out = [
                hidden.map { ModeratorChoice(key: "show", label: label.isEmpty ? Words.show : "Show \(label) again", lift: $0.id) }
                    ?? ModeratorChoice(key: "hide", label: label.isEmpty ? Words.hide : "Hide \(label) for everyone", action: "hide"),
            ]
            if account, level == nil {
                out.append(ModeratorChoice(key: "limit", label: "Keep \(who) off feeds", action: "limit", confirm: true))
            }
            return out
        }
        let limit = named ? "Keep \(who) off feeds" : Words.limit
        let unlimit = named ? "Put \(who) back in feeds" : Words.unlimit
        let stopWords = named ? "Stop showing \(who)" : Words.stop
        let unstop = named ? "Show \(who) again" : Words.unstop
        if let level, level.action == "stop" { return [ModeratorChoice(key: "unstop", label: unstop, lift: level.id)] }
        let stop = ModeratorChoice(key: "stop", label: stopWords, action: "stop", confirm: true)
        if let level, level.action == "limit" { return [ModeratorChoice(key: "unlimit", label: unlimit, lift: level.id), stop] }
        return [ModeratorChoice(key: "limit", label: limit, action: "limit", confirm: true), stop]
    }

    /// What a confirm sheet says.
    public struct Confirm: Sendable, Hashable {
        public var title: String
        public var description: String
        public var confirm: String
    }

    /// `confirmWords`: the sheet that asks before an account is limited or
    /// stopped: what it does, what it leaves, and that they aren't told.
    public static func confirmWords(_ action: String?, _ p: PersonRef?) -> Confirm {
        let who = Moderation.personWords(p)
        if action == "stop" {
            return Confirm(
                title: "Stop showing \(who)?",
                description: "Nothing of theirs is shown to anyone else here, and their pages say they aren’t available. They can still use the app. They aren’t told.",
                confirm: "Stop showing")
        }
        return Confirm(
            title: "Keep \(who) off feeds?",
            description: "Their check-ins, trackers and challenges leave All, Following, Discover, Starting soon and the leaderboard. Their profile and links to it still open. They aren’t told.",
            confirm: Words.limit)
    }

    /// `confirmWords` for a menu's target.
    public static func confirmWords(_ action: String?, _ t: ReportTarget?) -> Confirm { confirmWords(action, person(t)) }

    /// `doneWords`: the toast after a choice went through, by its key.
    public static func doneWords(_ key: String?, _ p: PersonRef?) -> String {
        let who = Moderation.personWords(p)
        let name = who == thisAccount ? "This account" : who
        switch key {
        case "hide": return "Hidden for everyone."
        case "show": return "Showing again."
        case "limit": return "\(name) is kept off feeds."
        case "unlimit": return "\(name) is back in feeds."
        case "stop": return "\(name) is no longer shown."
        case "unstop": return "\(name) is shown again."
        case "dismiss": return "Dismissed."
        default: return "Done."
        }
    }

    /// `doneWords` for a menu's target.
    public static func doneWords(_ key: String?, _ t: ReportTarget?) -> String { doneWords(key, person(t)) }

    /// `alreadyWords`: the toast when the server says it had been done
    /// already (another moderator, another device). This press did nothing,
    /// so there is nothing of it to undo: the toast carries no Undo. A limit
    /// asked for where a stop stands says the stop, which is what stands
    /// (sql/038 never lowers one).
    public static func alreadyWords(_ key: String?, _ action: ModerationAction?, _ p: PersonRef?) -> String {
        if key == "limit", action?.action == "stop" {
            let who = Moderation.personWords(p)
            return "\(who == thisAccount ? "This account" : who) is already not shown to anyone."
        }
        return doneWords(key, p)
    }

    /// `alreadyWords` for a menu's target.
    public static func alreadyWords(_ key: String?, _ action: ModerationAction?, _ t: ReportTarget?) -> String {
        alreadyWords(key, action, person(t))
    }

    /// `UNDO_OF`: the key that undoes a key, for a toast's Undo.
    public static let undoOf = ["hide": "show", "limit": "unlimit", "stop": "unstop", "dismiss": "reopen"]

    /// `standingWords`: what a moderator sees where something stands.
    public static func standingWords(_ action: String?) -> String {
        switch action {
        case "hide": "Hidden for everyone"
        case "limit": "Kept off feeds"
        case "stop": "Not shown to anyone"
        default: ""
        }
    }

    /// `moderationFailure`: why it didn't go through, from the answer's
    /// status and code (both nil when there was no answer).
    public static func moderationFailure(status: Int?, code: String?, online: Bool = true) -> String {
        if !online { return "You’re offline. Try again when you’re back online." }
        if code == "not_configured" { return "Moderation isn’t set up on this server yet." }
        if code == "protected" { return "A moderator can’t be moderated here." }
        if code == "not_indexed" { return "That can’t be hidden here: it isn’t one of this app’s records." }
        if code == "not_moderator" || status == 403 { return "This account isn’t a moderator." }
        if status == 401 { return "Sign in again to do that." }
        if code == "not_found" { return "That was already undone." }
        return "That didn’t go through. Try again."
    }

    // MARK: A moderator's own actions, laid over a list

    /// Whether one row of a list is still shown, as the index will answer
    /// from its next read: not a hidden record, nor one on a hidden tracker,
    /// nor a stopped account's; in a feed (`feed`), not an account kept off
    /// feeds either. The viewer's own is always shown.
    public static func isShown(_ index: StandingIndex, uri: String?, trackerUri: String? = nil, did: String?, feed: Bool = true,
                               viewerDid: String? = nil) -> Bool {
        if let viewerDid, !viewerDid.isEmpty, let did, JSText.utf8Equal(did, viewerDid) { return true }
        if let uri, index.hidden[uri] != nil { return false }
        if let trackerUri, index.hidden[trackerUri] != nil { return false }
        let level = did.flatMap { index.accounts[$0] }?.action
        return !(level == "stop" || (feed && level == "limit"))
    }

    /// `itemsShown`: a list of check-ins without what a moderator's own
    /// actions took down. So a hide leaves the list as it is done, and its
    /// Undo puts it back, with no read in between. `feed` is All or
    /// Following, which an account kept off feeds leaves too; a profile's own
    /// tab keeps it. The viewer's own are never left out (theirs come from
    /// their own store, and nobody is shown what stands against them).
    public static func itemsShown<T>(_ items: [T], _ index: StandingIndex, feed: Bool = true, viewerDid: String? = nil,
                                     uri: (T) -> String?, trackerUri: (T) -> String?, did: (T) -> String?) -> [T] {
        guard !index.hidden.isEmpty || !index.accounts.isEmpty else { return items }
        return items.filter { isShown(index, uri: uri($0), trackerUri: trackerUri($0), did: did($0), feed: feed, viewerDid: viewerDid) }
    }

    /// `trackersShown`: the same for a list of trackers: Discover (`feed`), a
    /// profile's tiles.
    public static func trackersShown<T>(_ rows: [T], _ index: StandingIndex, feed: Bool = true, uri: (T) -> String?,
                                        did: (T) -> String?) -> [T] {
        guard !index.hidden.isEmpty || !index.accounts.isEmpty else { return rows }
        return rows.filter { isShown(index, uri: uri($0), did: did($0), feed: feed) }
    }

    /// `moderationFailure` of what a call threw: the backend's refusal, or
    /// anything else (nothing answered).
    public static func moderationFailure(_ error: (any Error)?, online: Bool = true) -> String {
        let refusal = error as? XRPCError
        return moderationFailure(status: refusal?.status, code: refusal?.code, online: online)
    }

    // MARK: The Moderation page

    /// One of the page's three views.
    public struct View: Sendable, Hashable, Identifiable {
        public var value: String
        public var label: String
        public var id: String { value }
    }

    /// `MOD_VIEWS`.
    public static let views = [View(value: "reports", label: "Reports"), View(value: "hidden", label: "Hidden"), View(value: "log", label: "Log")]

    /// `REASON_WORDS`, in step with `ReportService.reasons`.
    public static let reasonWords = [
        "spam": "Spam", "harassment": "Harassment", "inappropriate": "Inappropriate", "misleading": "Misleading", "other": "Something else",
    ]

    static func reasonWord(_ reason: String?) -> String { reason.flatMap { reasonWords[$0] } ?? "Something else" }

    private static func noun(_ type: String?) -> String {
        switch type {
        case "entry": "Check-in"
        case "comment": "Reply"
        case "tracker": "Tracker"
        case "challenge": "Challenge"
        default: "Record"
        }
    }

    /// `reportsCount`: "1 report", "3 reports".
    public static func reportsCount(_ n: Int) -> String { "\(n) \(n == 1 ? "report" : "reports")" }

    /// JS `a > b` on strings.
    private static func follows(_ a: String, _ b: String) -> Bool { b.utf16.lexicographicallyPrecedes(a.utf16) }

    /// `reportGroups`: open reports grouped by what they are about, the
    /// newest group first: a record by its address, an account by its DID.
    /// A group's reports are newest first, its reasons the most given first.
    public static func reportGroups(_ reports: [ModerationReport]) -> [ReportGroup] {
        var order: [String] = []
        var groups: [String: ReportGroup] = [:]
        for r in reports {
            let address = recordOf(r.uri)
            guard let did = r.did.flatMap({ $0.isEmpty ? nil : $0 }) ?? address?.did else { continue }
            let uri = r.uri.flatMap { $0.isEmpty ? nil : $0 }
            let isRecord = uri != nil && r.type != ReportType.account.rawValue
            let key = isRecord ? uri! : "account:\(did)"
            if groups[key] == nil {
                let subject = isRecord
                    ? ModerationSubject(type: r.type, did: did, uri: uri, collection: r.collection.flatMap { $0.isEmpty ? nil : $0 } ?? address?.collection)
                    : ModerationSubject.account(did)
                groups[key] = ReportGroup(key: key, subject: subject, count: 0, reasons: [], reports: [], latest: "")
                order.append(key)
            }
            groups[key]!.reports.append(r)
            if follows(r.at, groups[key]!.latest) { groups[key]!.latest = r.at }
        }
        let out = order.compactMap { groups[$0] }.map { g -> ReportGroup in
            var reasons: [ReportGroup.Reason] = []
            for r in g.reports {
                if let i = reasons.firstIndex(where: { JSText.utf8Equal($0.reason, r.reason) }) {
                    reasons[i].count += 1
                } else {
                    reasons.append(ReportGroup.Reason(reason: r.reason, count: 1))
                }
            }
            var g = g
            g.reasons = reasons.stableSorted {
                $0.count != $1.count ? $0.count > $1.count : jsLocaleCompare(reasonWord($0.reason), reasonWord($1.reason)) < 0
            }
            g.reports = g.reports.stableSorted { jsLocaleCompare($1.at, $0.at) < 0 }
            g.count = g.reports.count
            return g
        }
        return out.stableSorted {
            let newest = jsLocaleCompare($1.latest, $0.latest)
            return newest != 0 ? newest < 0 : jsLocaleCompare($0.key, $1.key) < 0
        }
    }

    /// `reasonsLine`: "Spam, Harassment": a group's reasons, each once.
    public static func reasonsLine(_ group: ReportGroup?) -> String {
        (group?.reasons ?? []).map { reasonWord($0.reason) }.joined(separator: ", ")
    }

    /// `subjectTitle`: what a row is about, in words: "Ben Okafor" for an
    /// account, else "Check-in by Ben Okafor", "Reply by …", "Tracker by …",
    /// "Challenge by …", and "Feedback by …" or "Feedback reply by …" for the
    /// feedback board's, by the address's own collection.
    public static func subjectTitle(type: String?, uri: String?, _ p: PersonRef?) -> String {
        let who = Moderation.personWords(p)
        guard type != ReportType.account.rawValue, uri?.isEmpty == false else { return who == thisAccount ? "An account" : who }
        let what = recordOf(uri).flatMap { feedbackNouns[$0.collection] } ?? noun(type)
        return "\(what) by \(who)"
    }

    /// `subjectTitle` of a subject; nil reads as an account.
    public static func subjectTitle(_ subject: ModerationSubject?, _ p: PersonRef?) -> String {
        subjectTitle(type: subject?.type, uri: subject?.uri, p)
    }

    /// `excerptLine`: a line of the record itself, from the queue's excerpt:
    /// "Run: Deal", "Run", "well run".
    public static func excerptLine(_ excerpt: ModerationExcerpt?, max: Int = 120) -> String {
        guard let excerpt else { return "" }
        let title = JSText.trim(excerpt.title), text = JSText.trim(excerpt.text)
        return Moderation.snippet(!title.isEmpty && !text.isEmpty ? "\(title): \(text)" : title.isEmpty ? text : title, max: max)
    }

    private static func joined(_ parts: [String], _ separator: String) -> String {
        parts.filter { !$0.isEmpty }.joined(separator: separator)
    }

    /// `groupRow`: a report group's row.
    public static func groupRow(_ group: ReportGroup, person: PersonRef? = nil, excerpt: ModerationExcerpt? = nil) -> ModeratorRow {
        ModeratorRow(title: subjectTitle(group.subject, person), subtitle: joined([excerptLine(excerpt), reasonsLine(group)], " · "),
                     value: reportsCount(group.count))
    }

    /// `reportLine`: one report inside a group's sheet: its reason and when,
    /// then who sent it and their note.
    public static func reportLine(_ report: ModerationReport, reporter: PersonRef? = nil, day: String = "") -> ModeratorRow {
        let who = Moderation.personWords(reporter)
        return ModeratorRow(title: joined([reasonWord(report.reason), day], " · "),
                            subtitle: joined(["From \(who == thisAccount ? "an account" : who)", JSText.trim(report.details ?? "")], ": "))
    }

    /// `standingLists`: what stands, as the Hidden view's two lists:
    /// accounts, then records, each newest first.
    public static func standingLists(_ standing: [ModerationAction]) -> (accounts: [ModerationAction], records: [ModerationAction]) {
        let live = standing.filter(\.isLive)
        func newest(_ list: [ModerationAction]) -> [ModerationAction] { list.stableSorted { jsLocaleCompare($1.at, $0.at) < 0 } }
        return (newest(live.filter { $0.action == "limit" || $0.action == "stop" }), newest(live.filter { $0.action == "hide" }))
    }

    /// `liftWords`: the button that undoes a standing action, in the Hidden view.
    public static func liftWords(_ action: String?) -> String {
        action == "limit" ? "Put back" : Words.show
    }

    private static func didWords(_ action: String) -> String {
        switch action {
        case "hide": "Hidden"
        case "limit": "Kept off feeds"
        case "stop": "Stopped showing"
        case "dismiss": "Dismissed"
        default: "Changed"
        }
    }

    /// `s.charAt(0).toLowerCase() + s.slice(1)`.
    private static func lowerFirst(_ s: String) -> String {
        s.isEmpty ? s : GoalText.jsLowerCase(String(s.prefix(1))) + s.dropFirst()
    }

    /// `logRow`: the log's row for one action. "Hidden: check-in by Ben",
    /// "Kept off feeds: Ben", "Dismissed: 2 reports about Ben"; then who did
    /// it and when, what it answered, and that it was undone.
    public static func logRow(_ action: ModerationAction, person: PersonRef? = nil, by: PersonRef? = nil, day: String = "",
                              liftedDay: String = "") -> ModeratorRow {
        let hasURI = action.uri?.isEmpty == false
        let subject = subjectTitle(type: action.type, uri: action.uri, person)
        let lower = hasURI ? lowerFirst(subject) : subject
        let answered = action.reports.values.reduce(0, +)
        let isDismiss = action.action == "dismiss"
        let title = isDismiss ? "Dismissed: \(reportsCount(answered)) about \(lower)" : "\(didWords(action.action)): \(lower)"
        let whoDid = by.map(Moderation.personWords) ?? ""
        var parts = [!whoDid.isEmpty && whoDid != thisAccount ? "By \(whoDid)" : "", day]
        if !isDismiss, answered != 0 { parts.append(reportsCount(answered)) }
        if action.liftedAt != nil { parts.append(liftedDay.isEmpty ? "undone" : "undone \(liftedDay)") }
        return ModeratorRow(title: title, subtitle: joined([joined(parts, " · "), JSText.trim(action.note ?? "")], ": "))
    }

    /// One of the page's empty states.
    public struct Empty: Sendable, Hashable {
        public var title: String
        public var line: String
    }

    /// `MOD_EMPTY`: the page's empty states, by view.
    public static let empty = [
        "reports": Empty(title: "No open reports", line: "A report shows here when someone sends one."),
        "hidden": Empty(title: "Nothing is hidden", line: "What you hide, and accounts you keep off feeds, are listed here to undo."),
        "log": Empty(title: "Nothing yet", line: "Every moderator’s actions are listed here."),
    ]

    /// `MOD_NOTE`: the one line under the page: who sees it, and that nobody is told.
    public static let note = "Only moderators see this page. Nobody is told they were reported, hidden or kept off feeds."
}
