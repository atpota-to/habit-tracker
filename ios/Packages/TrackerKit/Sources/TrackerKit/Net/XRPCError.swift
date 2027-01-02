// Net/XRPCError.swift (owner 03; docs/ios/port/00-conventions.md §3.5,
// 03-services.md §2.3, §3.3): the errors the network layer throws, and the
// readings every caller shares.
//
// `XRPCError` is the JS `Error` the BFF agent throws, with its `status`,
// `code` and the #166 scope tags, and a public host's refusal of a record;
// `HTTPStatusError` the one the rest of `didResolver.js` and the catalogue
// throw (`err.status`); `PostgRESTError` the AppView's
// `error` value. The words of a message are the web's, verbatim: some are
// matched on (`isRecordNotFound`), none is shown to people as it is.

import Foundation

public struct XRPCError: Error, Sendable, Hashable, CustomStringConvertible {
    /// nil: no HTTP response came, or nobody is signed in.
    public var status: Int?
    /// The backend's or the XRPC error's name, verbatim.
    public var code: String?
    public var message: String
    /// `SCOPE_MISSING`: the collection the grant doesn't cover; a step-up failure's when it names one.
    public var collection: String?
    /// `SCOPE_MISSING`: `create`, `update`, `delete`.
    public var actions: [String]
    /// `SCOPE_MISSING`: one of the app's own collections (signing in again grants it).
    public var base: Bool
    /// Seconds: `SCOPE_PENDING`'s, and what a host that limits this account asks for with its 429.
    public var retryAfter: Int?
    /// Where the account's limit at its host stands, on a refused write.
    public var limit: RateLimit?
    /// `RECORDS_LEFT`: the collections the host still lists.
    public var collections: [String] = []
    /// `HOST_REFUSES`: `deactivated` or `barred`.
    public var reason: String?

    public init(status: Int?, code: String?, message: String,
                collection: String? = nil, actions: [String] = [], base: Bool = false, retryAfter: Int? = nil) {
        self.status = status
        self.code = code
        self.message = message
        self.collection = collection
        self.actions = actions
        self.base = base
        self.retryAfter = retryAfter
    }

    /// Any error a call threw, as this one: a public host's answer keeps its
    /// status, and one that isn't an answer (offline, given up on) has none.
    public init(_ error: any Error) {
        switch error {
        case let e as XRPCError: self = e
        case let e as HTTPStatusError: self.init(status: e.status, code: nil, message: e.message)
        default: self.init(status: nil, code: nil, message: error.localizedDescription)
        }
    }

    public static let notAuthenticated = XRPCError(status: nil, code: nil, message: "Not authenticated")
    /// What a call is refused with, and never sent, once the check a launch
    /// didn't wait for has said the session is over: as the server would.
    public static let sessionEnded = XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "This session has ended")

    /// The host said the record isn't there: `RecordNotFound`, or a message
    /// matching `/could not locate record|record not found/i` (older PDS
    /// builds answer 400 `InvalidRequest` with the first, others a 404 with
    /// the second). Never the status alone: a server in front of the host says
    /// 404 too, while the host is away.
    public var isRecordNotFound: Bool {
        code == "RecordNotFound" || Self.saysNoRecord(message)
    }

    /// The PDS refused a write because the record isn't the version it named
    /// (`swapRecord`): `InvalidSwap`, or its 400 "Record was at …".
    public var isSwapRefused: Bool {
        code == "InvalidSwap" || (status == 400 && Self.says(["record was at"], message))
    }

    public var description: String { message }

    /// `/could not locate record|record not found/i`.
    static func saysNoRecord(_ message: String) -> Bool {
        says(["could not locate record", "record not found"], message)
    }

    /// `/one|another/i`. Without the `u` flag JS folds no non-ASCII letter onto
    /// these, so only A to Z are folded.
    private static func says(_ any: [String], _ message: String) -> Bool {
        let folded = message.utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }
        return any.contains { folded.firstRange(of: Array($0.utf8)) != nil }
    }
}

/// `utils/recordNotFound.js` over any error: an `XRPCError` that says so.
public func isRecordNotFound(_ error: any Error) -> Bool {
    (error as? XRPCError)?.isRecordNotFound == true
}

/// `utils/recordNotFound.js#isRecordMissing`: whether the record `rkey` isn't
/// there, after the read of it threw `error`. `list` reads a page of its
/// collection off the same host, and is asked only after a 404 that doesn't
/// say: the whole collection without the record in it says so. False is a read
/// that failed, the list's included.
func isRecordMissing(_ error: any Error, rkey: String, _ list: () async throws -> ListRecordsOutput) async -> Bool {
    if isRecordNotFound(error) { return true }
    guard XRPCError(error).status == 404, let page = try? await list() else { return false }
    return page.cursor == nil && !page.records.contains { $0.uri.split(separator: "/").last.map(String.init) == rkey }
}

/// `trackerStore.js#isSwapRefused` over any error.
public func isSwapRefused(_ error: any Error) -> Bool {
    (error as? XRPCError)?.isSwapRefused == true
}

/// A status that may pass on its own: 5xx, 408 or 429. Every other one is an answer.
public func isTransientStatus(_ status: Int) -> Bool {
    status >= 500 || status == 408 || status == 429
}

/// A public host's answer of no (`err.status` in the JS). A nil status: no
/// request was refused, the input can't lead to an answer (an unsupported DID
/// method, a DID with no PDS).
public struct HTTPStatusError: Error, Sendable, Hashable, CustomStringConvertible {
    public var status: Int?
    public var message: String

    public init(status: Int?, message: String) {
        self.status = status
        self.message = message
    }

    public var description: String { message }
}

/// PostgREST's `{ code, message, details, hint }`. `code` is `""` when the
/// answer had none (a body that isn't JSON, a request that never got one).
public struct PostgRESTError: Error, Sendable, Hashable, CustomStringConvertible {
    public var code: String
    public var message: String
    public var details: String?
    public var hint: String?

    public init(code: String, message: String, details: String? = nil, hint: String? = nil) {
        self.code = code
        self.message = message
        self.details = details
        self.hint = hint
    }

    public var description: String { message }
}

/// How a sign-in sheet ended without an address to return to.
public enum WebAuthError: Error, Sendable, Hashable {
    /// The person closed it: nothing to say.
    case cancelled
    case failed(String)
}

/// A read's `onError` (the JS `{ onError }` option): called at most once,
/// before the read returns its empty answer, so a caller can tell "didn't
/// load" from "none".
public typealias ReadErrorHandler = @Sendable (any Error) -> Void
