// Who someone is and where their repo lives, read from public hosts with
// no sign-in (03 §1.4, §2.7, §2.8.16, §3.7; 00 §3.6, C-107):
// didResolver.js. handle -> DID (the AppView's resolveHandle), DID -> DID
// document (did:plc from the PLC directory, did:web from its
// `.well-known/did.json`), document -> PDS, and public reads of records on
// that PDS. It replaces 05's `DidResolver` (00 §3.6).
//
// What each call throws, so `TrackerPage.remoteReadFailure` (05 §2.5.8)
// can tell "answered no" from "did not answer":
// - an answer that is not 2xx: `HTTPStatusError` with the status set and
//   the JS's message, which keeps "HTTP NNN" where the JS has it (C-107);
// - the JS's other `Error`s (an unsupported DID method, a document with no
//   PDS): `HTTPStatusError` with no status and the JS's message;
// - no answer at all: what the transport threw (a `URLError`), and
//   `URLError(.badURL)` for an address that is no URL, both the JS
//   `fetch`'s TypeError;
// - a 2xx body that is not JSON: `JSONSyntaxError`, the JS SyntaxError;
// - an answer the JS throws a TypeError reading (a resolveHandle answer of
//   `null`, one with no DID to go on with, or a DID document whose
//   `service` is no list or has a `null` before its PDS):
//   `URLError(.badServerResponse)`.
//
// A 2xx body nested deeper than `TrackerJSON.maxDepth` is a
// `JSONSyntaxError` too (00 §3.1), where `JSON.parse` reads it: the owner's
// own record or document, which reads as failed (03 §2.7).
//
// The handle cache is this resolver's own, where the JS keeps one for the
// module (00 §6.2): the app holds one resolver, so it lasts as the JS
// cache does, until the process ends.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// resolvePdsEndpoint's answer: `{ did, pdsEndpoint, didDoc }`.
public struct DidResolution: Sendable, Hashable {
    public var did: String
    /// The document's `serviceEndpoint` as it is written (no "/" taken off).
    public var pdsEndpoint: String
    public var didDoc: JSONObject

    public init(did: String, pdsEndpoint: String, didDoc: JSONObject) {
        self.did = did
        self.pdsEndpoint = pdsEndpoint
        self.didDoc = didDoc
    }
}

/// getRecordFromPds' answer: `{ did, pdsEndpoint, uri, cid, value }`.
public struct PdsRecord: Sendable, Hashable {
    public var did: String
    public var pdsEndpoint: String
    public var uri: String
    public var cid: String?
    public var value: JSONObject

    public init(did: String, pdsEndpoint: String, uri: String, cid: String?, value: JSONObject) {
        self.did = did
        self.pdsEndpoint = pdsEndpoint
        self.uri = uri
        self.cid = cid
        self.value = value
    }
}

public actor IdentityResolver {
    private let hosts: HostSettings
    private let appView: PublicAppView
    private let transport: any HTTPTransport
    /// `_handleCache`: DID -> handle, nil cached for a DID that has none
    /// (or whose read failed). Keyed by the DID's UTF-8 bytes, so two
    /// spellings JS tells apart are two keys here too.
    private var handles: [[UInt8]: String?] = [:]

    public init(hosts: HostSettings, transport: any HTTPTransport) {
        self.hosts = hosts
        self.transport = transport
        appView = PublicAppView(hosts: hosts, transport: transport)
    }

    // MARK: Handles and DIDs

    /// resolveDidToHandle: the handle Bluesky's AppView gives the DID
    /// (`app.bsky.actor.getProfile?actor=`), for a label; nil when it has
    /// none, `handle.invalid` included, so the caller shows the DID.
    ///
    /// Never throws. Every answer is kept for the resolver's life,
    /// failures included: a status that is not 2xx, a body that is not
    /// JSON and no answer at all are each kept as nil, and the DID is not
    /// asked about again. nil or "" answers nil with no request and keeps
    /// nothing. Two calls about one DID at once each ask, as on the web.
    ///
    /// A `handle` that is not text reads as none (the JS would hand on
    /// whatever truthy value was there).
    public func resolveDidToHandle(_ did: String?) async -> String? {
        guard let did, !did.isEmpty else { return nil }
        let key = Array(did.utf8)
        if let held = handles[key] { return held }
        let handle: String?
        do {
            // `data?.handle && data.handle !== 'handle.invalid' ? data.handle : null`;
            // a status that is not 2xx has no `json`.
            let answer = try await appView.get("app.bsky.actor.getProfile", [("actor", .string(did))])
            let text = answer.json?.objectValue?["handle"]?.stringValue ?? ""
            handle = text.isEmpty || JSText.utf8Equal(text, "handle.invalid") ? nil : text
        } catch {
            handle = nil
        }
        // Kept as `.some(nil)` for no handle: a literal nil would remove the key.
        handles[key] = .some(handle)
        return handle
    }

    /// resolveHandleToDid: the AppView's `com.atproto.identity.resolveHandle?handle=`,
    /// its `did`. nil when the answer has no `did` that is text (the JS
    /// answers `undefined`, or whatever was there).
    ///
    /// - Throws: `HTTPStatusError(status:, message: "Failed to resolve handle <handle>: HTTP <status>")`
    ///   for a status that is not 2xx (400 for a handle no one has);
    ///   `URLError(.badServerResponse)` for a body of JSON `null`; and as
    ///   the file's header says for no answer and a body that is not JSON.
    public func resolveHandleToDid(_ handle: String) async throws -> String? {
        let answer = try await appView.get("com.atproto.identity.resolveHandle", [("handle", .string(handle))])
        guard let json = answer.json else {
            throw HTTPStatusError(status: answer.status, message: "Failed to resolve handle \(handle): HTTP \(answer.status)")
        }
        // `data.did` of null throws a TypeError; of anything else that is no
        // object (a list, a string) it is undefined.
        if json.isNull { throw URLError(.badServerResponse) }
        return json.objectValue?["did"]?.stringValue
    }

    // MARK: DID documents

    /// plcDirectoryService.js#fetchFromPlcDirectory: GET `plcURL(did:subPath:)`,
    /// the answer as it came (`res.json()`): a DID document with no
    /// sub-path, a list of operations for `/log` and `/log/audit`.
    /// `fetchDidDocument` reads it as an object.
    ///
    /// - Throws: `HTTPStatusError(status:, message: "PLC directory lookup failed: HTTP <status>")`
    ///   for a status that is not 2xx (404 for a DID the directory does not
    ///   have, 410 for a tombstone); as the file's header says otherwise.
    public func fetchFromPlcDirectory(_ did: String, subPath: String = "") async throws -> JSONValue {
        let response = try await PublicFetch.send(hosts.plcURL(did: did, subPath: subPath), on: transport)
        guard response.ok else {
            throw HTTPStatusError(status: response.status, message: "PLC directory lookup failed: HTTP \(response.status)")
        }
        return try await PublicFetch.json(response.body)
    }

    /// fetchDidDocument: a `did:plc:` from the PLC directory, a `did:web:`
    /// from `https://<everything after "did:web:">/.well-known/did.json`
    /// (no `%3A` decoded, as the JS; atproto allows only a hostname there).
    /// The prefixes are matched by code unit, as `startsWith` does. The
    /// document as a JSON object, `[:]` for JSON that is not one.
    ///
    /// - Throws: `HTTPStatusError(status: nil, message: "Unsupported DID method: <did>")`
    ///   for any other DID; `HTTPStatusError(status:, message: "did:web document fetch failed: HTTP <status>")`
    ///   for a did:web document's status that is not 2xx; the PLC's errors.
    public func fetchDidDocument(_ did: String) async throws -> JSONObject {
        if did.utf8.starts(with: "did:plc:".utf8) {
            return try await fetchFromPlcDirectory(did).objectValue ?? [:]
        }
        let web = "did:web:".utf8
        if did.utf8.starts(with: web) {
            // `did.replace('did:web:', '')` takes off the first one, which is the prefix.
            let domain = String(decoding: did.utf8.dropFirst(web.count), as: UTF8.self)
            let response = try await PublicFetch.send(HostSettings.address("https://\(domain)/.well-known/did.json"), on: transport)
            guard response.ok else {
                throw HTTPStatusError(status: response.status, message: "did:web document fetch failed: HTTP \(response.status)")
            }
            return try await PublicFetch.object(response.body)
        }
        throw HTTPStatusError(status: nil, message: "Unsupported DID method: \(did)")
    }

    /// extractPdsEndpoint: the first entry of the document's `service`
    /// whose `id` is `#atproto_pds` or whose `type` is
    /// `AtprotoPersonalDataServer` (so a full-form id such as
    /// `did:plc:x#atproto_pds` is found by its type), and its
    /// `serviceEndpoint` as it is written. nil when no entry is one, or
    /// the first that is has no endpoint that is non-empty text.
    ///
    /// Where the JS throws a TypeError reading the document (a `service`
    /// that is there and is not a list, or a `null` in it before the
    /// entry), this answers nil; `resolvePdsEndpoint` throws there, as the
    /// JS does.
    public nonisolated static func extractPdsEndpoint(_ doc: JSONObject?) -> String? {
        if case .endpoint(let endpoint) = lookUpPds(doc) { return endpoint }
        return nil
    }

    /// How `didDoc?.service?.find((s) => s.id === '#atproto_pds' || s.type === 'AtprotoPersonalDataServer')?.serviceEndpoint || null`
    /// ends: an endpoint, none, or the TypeError the JS throws on the way.
    private enum PdsLookup {
        case endpoint(String)
        case noEndpoint
        /// `service` is there and is no list (`"x".find`, `({}).find` and
        /// `false.find` are no function), or `find` reached a `null`
        /// entry (`null.id`) before an entry that is a PDS's.
        case unreadable
    }

    private static func lookUpPds(_ doc: JSONObject?) -> PdsLookup {
        // `?.` stops at null and undefined, and only there.
        guard let service = doc?["service"], !service.isNull else { return .noEndpoint }
        guard let entries = service.arrayValue else { return .unreadable }
        for entry in entries {
            if entry.isNull { return .unreadable }
            guard let fields = entry.objectValue else { continue }   // `5.id` and `"x".id` are undefined
            let byID = fields["id"]?.stringValue.map { JSText.utf8Equal($0, "#atproto_pds") } ?? false
            let byType = fields["type"]?.stringValue.map { JSText.utf8Equal($0, "AtprotoPersonalDataServer") } ?? false
            guard byID || byType else { continue }
            guard let endpoint = fields["serviceEndpoint"]?.stringValue, !endpoint.isEmpty else { return .noEndpoint }
            return .endpoint(endpoint)
        }
        return .noEndpoint
    }

    /// resolvePdsEndpoint: anything that does not start with `did:` is a
    /// handle and is resolved first; then the DID's document and its PDS.
    ///
    /// - Throws: `HTTPStatusError(status: nil, message: "No PDS endpoint found for <input> (<did>)")`
    ///   when the document names none; `URLError(.badServerResponse)` when
    ///   the handle resolved to no DID (the JS throws a TypeError on
    ///   `undefined.startsWith`) and when the JS throws one reading the
    ///   document (see `extractPdsEndpoint`), so the second reads as a
    ///   document that did not load, not as one that names no PDS; and
    ///   what the steps throw.
    public func resolvePdsEndpoint(_ handleOrDid: String) async throws -> DidResolution {
        var did = handleOrDid
        if !handleOrDid.utf8.starts(with: "did:".utf8) {
            guard let resolved = try await resolveHandleToDid(handleOrDid) else { throw URLError(.badServerResponse) }
            did = resolved
        }
        let didDoc = try await fetchDidDocument(did)
        switch IdentityResolver.lookUpPds(didDoc) {
        case .endpoint(let pdsEndpoint):
            return DidResolution(did: did, pdsEndpoint: pdsEndpoint, didDoc: didDoc)
        case .noEndpoint:
            throw HTTPStatusError(status: nil, message: "No PDS endpoint found for \(handleOrDid) (\(did))")
        case .unreadable:
            throw URLError(.badServerResponse)
        }
    }

    // MARK: Records on the owner's PDS

    /// getRecordFromPds: one record, read with no sign-in from its owner's
    /// PDS (`com.atproto.repo.getRecord`, each parameter
    /// `encodeURIComponent`'d). The PDS is resolved again at every call.
    ///
    /// An answer without a `uri` that is non-empty text gets
    /// `at://<did>/<collection>/<rkey>`; without a `cid` that is non-empty
    /// text, nil; without a `value` that is an object, `[:]`. (The JS
    /// keeps any truthy value it finds there; a PDS sends text and an
    /// object.)
    ///
    /// - Throws: `HTTPStatusError(status:, message: "getRecord <status> for <did>/<collection>/<rkey>")`
    ///   for a status that is not 2xx (a PDS answers 400 `RecordNotFound`
    ///   for a record that is not there); and what resolving throws.
    public func getRecordFromPds(_ handleOrDid: String, collection: String, rkey: String) async throws -> PdsRecord {
        let resolution = try await resolvePdsEndpoint(handleOrDid)
        let did = resolution.did
        let text = resolution.pdsEndpoint + "/xrpc/com.atproto.repo.getRecord?repo=" + URIComponent.encode(did)
            + "&collection=" + URIComponent.encode(collection) + "&rkey=" + URIComponent.encode(rkey)
        let response = try await PublicFetch.send(HostSettings.address(text), on: transport)
        guard response.ok else {
            throw HTTPStatusError(status: response.status, message: "getRecord \(response.status) for \(did)/\(collection)/\(rkey)")
        }
        let data = try await PublicFetch.object(response.body)
        let uri = data["uri"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? "at://\(did)/\(collection)/\(rkey)"
        let cid = data["cid"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        return PdsRecord(did: did, pdsEndpoint: resolution.pdsEndpoint, uri: uri, cid: cid,
                         value: data["value"]?.objectValue ?? [:])
    }

    /// listRecordsFromPds: one page of a collection, read with no sign-in
    /// from `pdsEndpoint` (`com.atproto.repo.listRecords?repo=&collection=&limit=`,
    /// then `&cursor=` when there is a non-empty cursor, form-encoded). The
    /// answer as it came, `{ records, cursor }` (`[:]` for JSON that is not
    /// an object).
    ///
    /// - Throws: `HTTPStatusError(status:, message: "listRecords <status> for <did>/<collection>")`
    ///   for a status that is not 2xx; as the file's header says otherwise.
    public func listRecordsFromPds(pdsEndpoint: String, did: String, collection: String,
                                   cursor: String? = nil, limit: Int = 100) async throws -> JSONObject {
        var params: QueryItems = [("repo", .string(did)), ("collection", .string(collection)), ("limit", .int(limit))]
        if let cursor, !cursor.isEmpty { params.append(("cursor", .string(cursor))) }
        let text = pdsEndpoint + "/xrpc/com.atproto.repo.listRecords?" + FormURLEncoding.query(items: params)
        let response = try await PublicFetch.send(HostSettings.address(text), on: transport)
        guard response.ok else {
            throw HTTPStatusError(status: response.status, message: "listRecords \(response.status) for \(did)/\(collection)")
        }
        return try await PublicFetch.object(response.body)
    }
}
