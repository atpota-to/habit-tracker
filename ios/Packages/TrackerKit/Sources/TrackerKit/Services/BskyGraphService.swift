// Services/BskyGraphService.swift (docs/ios/port/27-bluesky-graph.md §2;
// `src/services/bskyGraphService.js`): the reads behind counting your Bluesky
// follows and blocks here (D-36, `BskyGraph`).
//
// The lists are records in your own repo, public like any other, so they are
// read straight off your PDS with no scope and nothing of ours in between. Who
// of them uses this app is the AppView's to say (`trackerapp_accounts_here`,
// sql/032).

import Foundation

public struct BskyGraphService: Sendable {
    /// Records a page, and the most pages: 10,000 follows. The oldest past that
    /// are left out.
    static let page = 100
    static let maxPages = 100
    /// DIDs in one question to the AppView.
    static let ask = 1000

    private let identity: IdentityResolver
    private let db: AppViewClient?

    public init(identity: IdentityResolver, db: AppViewClient?) {
        self.identity = identity
        self.db = db
    }

    /// `readBskyList`: whom `did` follows, or blocks, on Bluesky, the latest
    /// first. Throws when any page didn't come back: part of a list is no list.
    @concurrent public func readList(_ did: String, _ kind: BskyGraph.Kind) async throws -> [String] {
        let host = try await identity.resolvePdsEndpoint(did).pdsEndpoint
        var found: [String] = [], seen: Set<String> = [], cursor: String?
        for _ in 0 ..< Self.maxPages {
            let page = try await identity.listRecordsFromPds(pdsEndpoint: host, did: did, collection: kind.nsid, cursor: cursor, limit: Self.page)
            // `null` is some hosts' empty page elsewhere; here it is no answer.
            guard let records = page["records"]?.arrayValue else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "No list of \(kind.nsid)"))
            }
            found += BskyGraph.subjects(of: records.compactMap { $0.objectValue?["value"]?.objectValue })
            // A cursor seen before would ask for the same pages for ever.
            guard let next = SocialRows.text(page, "cursor"), !records.isEmpty, seen.insert(next).inserted else { break }
            cursor = next
        }
        return SocialRows.unique(found).filter { $0 != did }
    }

    /// `accountsHere`: those of `dids` who use this app; nil when the AppView
    /// can't say. It can't without sql/032, nor until the consumer that indexes
    /// other people's Bluesky follows and blocks runs, and counting yours with
    /// nobody else's counted would hide you from no one who blocks you. So nil
    /// also means "don't offer it". With nobody to ask about, one empty
    /// question still says which.
    public func accountsHere(_ dids: [String]) async -> [String]? {
        guard let db else { return nil }
        let all = SocialRows.unique(dids)
        var here: [String] = []
        for asked in all.isEmpty ? [[]] : SocialRows.chunks(all, of: Self.ask) {
            let answer = await db.rpc("trackerapp_accounts_here", ["p_dids": .array(asked.map(JSONValue.string))])
            guard answer.error == nil, let found = answer.data?.arrayValue else { return nil }
            here += found.compactMap(\.stringValue)
        }
        return here
    }
}
