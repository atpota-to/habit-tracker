// Net/Public/IdentityResolver.swift (owner 03; docs/ios/port/03-services.md
// §2.7, §3.7): `utils/didResolver.js` and `fetchFromPlcDirectory`. A handle to
// its DID, the DID to its document, the document to its PDS, and the public
// reads of one record and one page straight from that PDS.
//
// What a throw says (C-107; 05 §2.5.8 reads it): `HTTPStatusError` with a
// status, a host answered no, its message keeping the web's words (an
// `XRPCError` for one record, whose `isRecordNotFound` is that it isn't there,
// as the host says or as its list shows); `HTTPStatusError` without one, there
// is nobody to ask (an unsupported DID method, a DID with no PDS); anything else (`URLError`,
// `CancellationError`, `DecodingError` for an answer that isn't JSON or lacks
// what it is for), nothing answered, so Try again can help.

import Foundation

/// `resolvePdsEndpoint`'s answer.
public struct DidResolution: Sendable, Hashable {
    public var did: String
    /// As the document spells it: no trailing `/` is trimmed.
    public var pdsEndpoint: String
    public var didDoc: JSONObject

    public init(did: String, pdsEndpoint: String, didDoc: JSONObject) {
        self.did = did
        self.pdsEndpoint = pdsEndpoint
        self.didDoc = didDoc
    }
}

/// `getRecordFromPds`' answer.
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
    private let transport: any HTTPTransport
    /// `_handleCache`: did → handle, nil when it has none that resolves.
    private var handles: [String: String?] = [:]

    public init(hosts: HostSettings, transport: any HTTPTransport) {
        self.hosts = hosts
        self.transport = transport
    }

    /// The handle to show for a DID, or nil: the caller falls back to the DID.
    /// Kept for the life of the resolver, a failure too (as the web's), except
    /// when the asking task was cancelled: that says nothing about the account.
    public func resolveDidToHandle(_ did: String?) async -> String? {
        guard let did, !did.isEmpty else { return nil }
        if let known = handles[did] { return known }
        var handle: String?
        do {
            let response = try await get(hosts.xrpcURL("app.bsky.actor.getProfile", [("actor", .string(did))]))
            if response.ok, let found = try response.json().objectValue?["handle"]?.stringValue,
               !found.isEmpty, found != "handle.invalid" {
                handle = found
            }
        } catch is CancellationError {
            return nil
        } catch {
            handle = nil
        }
        handles.updateValue(handle, forKey: did)
        return handle
    }

    /// Always through the public AppView. nil when the answer names no DID.
    public func resolveHandleToDid(_ handle: String) async throws -> String? {
        let response = try await get(hosts.xrpcURL("com.atproto.identity.resolveHandle", [("handle", .string(handle))]))
        guard response.ok else {
            throw HTTPStatusError(status: response.status, message: "Failed to resolve handle \(handle): HTTP \(response.status)")
        }
        return try Self.answer(response)["did"]?.stringValue
    }

    /// `plcDirectoryService.js#fetchFromPlcDirectory`: a did:plc's document, or a `subPath` of it (`/log`).
    public func fetchFromPlcDirectory(_ did: String, subPath: String = "") async throws -> JSONObject {
        let response = try await get(hosts.plcURL(did: did, subPath: subPath))
        guard response.ok else {
            throw HTTPStatusError(status: response.status, message: "PLC directory lookup failed: HTTP \(response.status)")
        }
        return try response.json().objectValue ?? [:]
    }

    /// did:plc through the directory, did:web from its own host (everything
    /// after `did:web:`, as it is: atproto allows only a hostname there).
    public func fetchDidDocument(_ did: String) async throws -> JSONObject {
        if did.hasPrefix("did:plc:") { return try await fetchFromPlcDirectory(did) }
        guard did.hasPrefix("did:web:") else {
            throw HTTPStatusError(status: nil, message: "Unsupported DID method: \(did)")
        }
        let response = try await get(Self.url("https://\(did.dropFirst("did:web:".count))/.well-known/did.json"))
        guard response.ok else {
            throw HTTPStatusError(status: response.status, message: "did:web document fetch failed: HTTP \(response.status)")
        }
        return try response.json().objectValue ?? [:]
    }

    /// The first service that is `#atproto_pds` or an
    /// `AtprotoPersonalDataServer` (which a full-form id is found by); nil
    /// when there is none or it names no endpoint.
    public nonisolated static func extractPdsEndpoint(_ doc: JSONObject?) -> String? {
        let service = doc?["service"]?.arrayValue?.first { entry in
            let s = entry.objectValue
            return s?["id"]?.stringValue == "#atproto_pds" || s?["type"]?.stringValue == "AtprotoPersonalDataServer"
        }
        guard let endpoint = service?.objectValue?["serviceEndpoint"]?.stringValue, !endpoint.isEmpty else { return nil }
        return endpoint
    }

    /// A handle or a DID to its PDS. Read on every call: an account can move.
    public func resolvePdsEndpoint(_ handleOrDid: String) async throws -> DidResolution {
        var did = handleOrDid
        if !handleOrDid.hasPrefix("did:") {
            guard let found = try await resolveHandleToDid(handleOrDid) else {
                throw Self.unreadable("The handle's answer names no DID")
            }
            did = found
        }
        let doc = try await fetchDidDocument(did)
        guard let endpoint = Self.extractPdsEndpoint(doc) else {
            throw HTTPStatusError(status: nil, message: "No PDS endpoint found for \(handleOrDid) (\(did))")
        }
        return DidResolution(did: did, pdsEndpoint: endpoint, didDoc: doc)
    }

    /// One record, read signed out from its owner's PDS.
    public func getRecordFromPds(_ handleOrDid: String, collection: String, rkey: String) async throws -> PdsRecord {
        let owner = try await resolvePdsEndpoint(handleOrDid)
        let did = owner.did
        let query = "repo=\(URIComponent.encode(did))&collection=\(URIComponent.encode(collection))&rkey=\(URIComponent.encode(rkey))"
        let response = try await get(Self.url("\(owner.pdsEndpoint)/xrpc/com.atproto.repo.getRecord?\(query)"))
        guard response.ok else {
            var refusal = XRPCError(status: response.status, code: Self.saysNoRecord(response) ? "RecordNotFound" : nil,
                                    message: "getRecord \(response.status) for \(did)/\(collection)/\(rkey)")
            if await isRecordMissing(refusal, rkey: rkey, {
                try ListRecordsOutput(json: .object(await listRecordsFromPds(pdsEndpoint: owner.pdsEndpoint, did: did, collection: collection)))
            }) { refusal.code = "RecordNotFound" }
            throw refusal
        }
        let data = try response.json().objectValue
        func text(_ key: String) -> String? {
            guard let s = data?[key]?.stringValue, !s.isEmpty else { return nil }
            return s
        }
        return PdsRecord(did: did, pdsEndpoint: owner.pdsEndpoint, uri: text("uri") ?? "at://\(did)/\(collection)/\(rkey)",
                         cid: text("cid"), value: data?["value"]?.foreign.objectValue ?? [:])
    }

    /// A refusal's body, an XRPC error or some hosts' plain text, saying there
    /// is no such record. A web page is never the host's word.
    private static func saysNoRecord(_ response: HTTPResponse) -> Bool {
        if let said = (try? response.json())?.objectValue {
            return XRPCError(status: nil, code: said["error"]?.stringValue, message: said["message"]?.stringValue ?? "").isRecordNotFound
        }
        let text = String(decoding: response.body, as: UTF8.self)
        return JSText.trim(text).first != "<" && XRPCError.saysNoRecord(text)
    }

    /// One page of a collection, read signed out: the PDS's `{ records, cursor? }`
    /// with its records held to what a record can say (`foreign`). An answer
    /// with no list in it throws, where the web's callers read it as an empty
    /// page; `null` is some hosts' empty one. So does a page of more than was
    /// asked for: how much is held is the asker's to say.
    public func listRecordsFromPds(pdsEndpoint: String, did: String, collection: String,
                                   cursor: String? = nil, limit: Int = 100) async throws -> JSONObject {
        try await recordsPage(pdsEndpoint: pdsEndpoint, did: did, collection: collection, cursor: cursor, limit: limit).page
    }

    /// `listRecordsFromPds`, and how many bytes the page was.
    func recordsPage(pdsEndpoint: String, did: String, collection: String, cursor: String?, limit: Int) async throws
        -> (page: JSONObject, bytes: Int) {
        let page = cursor.flatMap { $0.isEmpty ? nil : $0 }
        let query = FormURLEncoding.query(items: [
            ("repo", .string(did)), ("collection", .string(collection)), ("limit", .int(limit)),
            ("cursor", page.map(QueryValue.string)),
        ])
        let response = try await get(Self.url("\(pdsEndpoint)/xrpc/com.atproto.repo.listRecords?\(query)"))
        guard response.ok else {
            throw HTTPStatusError(status: response.status, message: "listRecords \(response.status) for \(did)/\(collection)")
        }
        var answer = try Self.answer(response)
        guard let records = answer["records"], records.isNull || records.arrayValue != nil else {
            throw Self.unreadable("The page has no records")
        }
        guard records.arrayValue?.count ?? 0 <= limit else { throw Self.unreadable("The page has more records than it may") }
        answer["records"] = records.foreign
        return (answer, response.body.count)
    }

    // MARK: Pieces

    private func get(_ url: URL) async throws -> HTTPResponse {
        try await transport.send(HTTPRequest(method: .GET, url: url))
    }

    /// A 2xx answer's object. `null` throws, as reading a member of it does in
    /// the JS; any other JSON value has no members, so it reads as empty.
    private static func answer(_ response: HTTPResponse) throws -> JSONObject {
        let json = try response.json()
        if json.isNull { throw unreadable("The answer is null") }
        return json.objectValue ?? [:]
    }

    /// An address a DID document or a DID spelled; one that isn't an address
    /// fails as `fetch` fails it, before anything is sent.
    private static func url(_ text: String) throws -> URL {
        guard let url = URL(string: text) else { throw URLError(.badURL) }
        return url
    }

    private static func unreadable(_ why: String) -> DecodingError {
        .dataCorrupted(.init(codingPath: [], debugDescription: why))
    }
}
