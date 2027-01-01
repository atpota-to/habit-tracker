// Services/ModerationService.swift (docs/ios/port/28-moderation.md §3;
// `src/services/moderationService.js`): moderation's two reads and its one
// write (web D-64).
//
// `loadModerated` is for everyone: which of these accounts are not shown at
// all, and which of these records are hidden, asked of the index's probe
// (sql/038, `trackerapp_moderated`). The index already leaves hidden things
// out of every list it answers; the probe is for a page read straight from
// someone's host (a tracker, a profile's head), which would otherwise show
// what was hidden. It answers only about what is asked, never the whole
// list, and never says that an account is only kept off feeds.
//
// `loadQueue` and `moderate` are a moderator's, through the backend
// (`/moderation/review`), which checks the session on every call: the app
// only decides what to draw. Nothing here is kept on the device.

import Foundation

public struct ModerationService: Sendable {
    /// The index's probe.
    public static let probe = "trackerapp_moderated"
    /// The most accounts, and the most records, one question names.
    public static let most = 200
    /// `GET_MOST`: a question about this many things or fewer goes in the
    /// address; a longer list wouldn't fit one, and goes in a body.
    public static let getMost = 20

    /// Which of the accounts asked about are not shown at all, and which of
    /// the records are hidden.
    public struct Moderated: Sendable, Hashable {
        public var dids: Set<String>
        public var uris: Set<String>

        public init(dids: Set<String> = [], uris: Set<String> = []) {
            self.dids = dids
            self.uris = uris
        }

        public static let none = Moderated()
    }

    /// The queue as the server gives it (`backend/api/moderation/review.js`).
    public struct Queue: Sendable, Hashable {
        /// The open reports.
        public var reports: [ModerationReport]
        /// What stands: not undone.
        public var standing: [ModerationAction]
        /// What moderators did, newest first.
        public var log: [ModerationAction]
        /// A line or two of each record named, by its address.
        public var excerpts: [String: ModerationExcerpt]

        public init(reports: [ModerationReport] = [], standing: [ModerationAction] = [], log: [ModerationAction] = [],
                    excerpts: [String: ModerationExcerpt] = [:]) {
            self.reports = reports
            self.standing = standing
            self.log = log
            self.excerpts = excerpts
        }
    }

    /// What is asked of the backend.
    public enum Ask: Sendable, Hashable {
        /// `hide`, `limit`, `stop` or `dismiss`, on an account or a record.
        case act(action: String, subject: ModerationSubject, note: String? = nil)
        /// Undo the action of that id; `reopen` puts the reports it closed
        /// back in the queue.
        case lift(id: JSONValue, reopen: Bool = false)

        var body: OrderedJSON {
            switch self {
            case let .act(action, subject, note):
                var who = [OrderedJSON.Member("type", .string(subject.type)), .init("did", .string(subject.did))]
                if subject.isRecord, let uri = subject.uri { who.append(.init("uri", .string(uri))) }
                var body = [OrderedJSON.Member("action", .string(action)), .init("subject", .object(who))]
                if let note, !note.isEmpty { body.append(.init("note", .string(note))) }
                return .object(body)
            case let .lift(id, reopen):
                return .object([.init("action", .string("lift")), .init("id", OrderedJSON(id)), .init("reopen", .bool(reopen))])
            }
        }
    }

    /// The action as the server now holds it; `already` when it stood, or was
    /// undone, before this was asked.
    public struct Done: Sendable, Hashable {
        public var action: ModerationAction?
        public var already: Bool

        public init(action: ModerationAction? = nil, already: Bool = false) {
            self.action = action
            self.already = already
        }
    }

    private let config: AppConfig
    private let transport: any HTTPTransport
    private let db: AppViewClient?
    private let token: @Sendable (_ did: String) async -> String?

    /// - Parameter token: the session token of an account signed in here, or
    ///   nil for one that isn't.
    public init(config: AppConfig, transport: any HTTPTransport, db: AppViewClient?,
                token: @escaping @Sendable (_ did: String) async -> String?) {
        self.config = config
        self.transport = transport
        self.db = db
        self.token = token
    }

    /// Every call goes as the account named, whoever is signed in by the time
    /// it leaves (00 C-128).
    public init(config: AppConfig, transport: any HTTPTransport, db: AppViewClient?, client: BFFClient) {
        self.init(config: config, transport: transport, db: db) { did in try? await client.token(for: did) }
    }

    /// `moderationEnabled`: there is a backend to ask (a moderator's controls
    /// need one).
    public var isEnabled: Bool { config.backendURL != nil }

    // MARK: The probe

    /// `strings`: each once, in order, none empty, at most `most`.
    static func strings(_ list: [String]) -> [String] {
        var seen = Set<[UInt8]>()
        return Array(list.filter { !$0.isEmpty && seen.insert(Array($0.utf8)).inserted }.prefix(most))
    }

    /// `loadModerated`: which of `dids` are not shown at all and which of
    /// `uris` are hidden. Throws when the read fails: a failed read is never
    /// read as "nothing is hidden". With no index configured, or one without
    /// the probe (from before sql/038), nothing is; a probe found missing is
    /// asked for again five minutes on (`AppViewClient.missingFor`), so an
    /// app left open starts honouring what moderators hid soon after the
    /// migration goes in. A refusal is a failed read, never "nothing".
    public func loadModerated(dids: [String] = [], uris: [String] = []) async throws -> Moderated {
        let askDids = Self.strings(dids)
        let askURIs = Self.strings(uris).filter { $0.hasPrefix("at://") }
        guard let db, !db.lacks(function: Self.probe), !askDids.isEmpty || !askURIs.isEmpty else { return .none }
        // A read, so asked as one: a page a visitor opens signed out sends the
        // index nothing but GETs.
        let answer = if askDids.count + askURIs.count <= Self.getMost {
            await db.rpc(Self.probe, get: [("p_dids", askDids), ("p_uris", askURIs)])
        } else {
            await db.rpc(Self.probe, ["p_dids": .array(askDids.map(JSONValue.string)), "p_uris": .array(askURIs.map(JSONValue.string))])
        }
        if let error = answer.error {
            guard AppViewClient.noSuchFunction.contains(error.code) else { throw error }
            db.note(missingFunction: Self.probe)
            return .none
        }
        db.note(foundFunction: Self.probe)
        func named(_ key: String, among asked: [String]) -> Set<String> {
            let said = (answer.data?.objectValue?[key]?.arrayValue ?? []).compactMap(\.stringValue)
            return Set(Self.strings(said)).intersection(asked)
        }
        return Moderated(dids: named("dids", among: askDids), uris: named("uris", among: askURIs))
    }

    // MARK: The backend

    /// One call to `/moderation/review`. Throws an `XRPCError` that
    /// `Moderator.moderationFailure` reads: `code` `not_configured` with no
    /// backend, or from one with nowhere to keep it; 401 signed out; 403
    /// `not_moderator`; `protected`, `not_found`, `invalid`; or the
    /// transport's own error when nothing answered.
    private func review(as did: String, _ method: HTTPMethod, body: OrderedJSON? = nil) async throws -> JSONObject {
        guard let backend = config.backendURL else {
            throw XRPCError(status: nil, code: "not_configured", message: "Moderation is not configured.")
        }
        guard let token = await token(did), !token.isEmpty else {
            throw XRPCError(status: 401, code: nil, message: "Not signed in.")
        }
        guard let url = URL(string: backend.absoluteString + "/moderation/review") else { throw URLError(.badURL) }
        var headers = ["Authorization": "Bearer \(token)"]
        if body != nil { headers["Content-Type"] = "application/json" }
        let response = try await transport.send(HTTPRequest(method: method, url: url, headers: headers,
                                                            body: body.map { Data($0.stringify().utf8) }))
        let data = (try? response.json())?.objectValue
        guard response.ok, let data, jsTruthy(data["success"]) else {
            // A page with a good status (a network's sign-in) is no answer.
            throw XRPCError(status: response.ok && data == nil ? nil : response.status, code: SocialRows.text(data, "code"),
                            message: SocialRows.text(data, "error") ?? "That didn’t go through.")
        }
        return data
    }

    /// `loadQueue`: the open reports, what stands, the log and the excerpts.
    public func loadQueue(as did: String) async throws -> Queue {
        let data = try await review(as: did, .GET)
        func list(_ key: String) -> [JSONValue] { data[key]?.arrayValue ?? [] }
        return Queue(
            reports: list("reports").compactMap(ModerationReport.init(json:)),
            standing: list("standing").compactMap(ModerationAction.init(json:)),
            log: list("log").compactMap(ModerationAction.init(json:)),
            excerpts: (data["excerpts"]?.objectValue ?? [:]).compactMapValues(ModerationExcerpt.init(json:)))
    }

    /// `moderate`: do it, or undo it.
    public func moderate(as did: String, _ ask: Ask) async throws -> Done {
        let data = try await review(as: did, .POST, body: ask.body)
        return Done(action: ModerationAction(json: data["action"]), already: data["already"] == .bool(true))
    }
}
