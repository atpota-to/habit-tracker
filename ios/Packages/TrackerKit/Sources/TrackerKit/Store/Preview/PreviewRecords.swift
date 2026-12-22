// The records a preview runs on, as the fixture files hold them
// (docs/ios/README.md A4.3): repos in the web harness's order, each its
// collections in order, each its rows in order. The order is kept because the
// fake AppView indexes in it, as `appview.mjs` does. The files are written by
// `ios/Tools/preview-fixtures.mjs`, whose header has their shapes.

#if DEBUG
import Foundation

/// One record of the fixtures.
struct PreviewRow: Sendable {
    var did: String
    /// The bare space it is in; nil in a public repo.
    var space: String?
    var collection: String
    var rkey: String
    var value: JSONObject

    var uri: String {
        "\(space ?? "at:/")/\(did)/\(collection)/\(rkey)"
    }

    /// One of the app's own collections: any other's keys can't be followed.
    var isOurs: Bool { collection.hasPrefix(trackerNS + ".") }
}

/// Repos in order. A collection with nothing in it keeps its place.
struct PreviewRepos: Sendable {
    struct Collection: Sendable {
        var nsid: String
        var rows: [PreviewRow]
    }

    struct Repo: Sendable {
        var did: String
        var space: String?
        var collections: [Collection]

        subscript(nsid: String) -> [PreviewRow] {
            collections.first { $0.nsid == nsid }?.rows ?? []
        }
    }

    private struct Key: Hashable {
        var did: String
        var space: String?
    }

    private(set) var repos: [Repo] = []
    private var places: [Key: Int] = [:]

    init() {}

    /// `[{ did, space?, collections: [{ nsid, rows: [[rkey, value]] }] }]`; a
    /// row of three is its own fields and the place in `shapes` of the rest.
    init(json: JSONValue?, shapes: [JSONObject] = []) throws {
        for repo in (json?.arrayValue ?? []).compactMap(\.objectValue) {
            guard let did = repo["did"]?.stringValue else { throw PreviewArgumentError("A fixture's repo names nobody") }
            let space = repo["space"]?.stringValue
            for collection in (repo["collections"]?.arrayValue ?? []).compactMap(\.objectValue) {
                let nsid = collection["nsid"]?.stringValue ?? ""
                append(try (collection["rows"]?.arrayValue ?? []).map { row in
                    guard let parts = row.arrayValue, let rkey = parts.first?.stringValue, parts.count > 1,
                          var value = parts[1].objectValue else { throw PreviewArgumentError("A fixture's \(nsid) row can't be read") }
                    if parts.count > 2, let shape = parts[2].intValue, shapes.indices.contains(shape) {
                        value.merge(shapes[shape]) { own, _ in own }
                    }
                    return PreviewRow(did: did, space: space, collection: nsid, rkey: rkey, value: value)
                }, to: nsid, did: did, space: space)
            }
        }
    }

    var rows: [PreviewRow] { repos.flatMap { $0.collections.flatMap(\.rows) } }

    func repo(_ did: String, space: String? = nil) -> Repo? {
        places[Key(did: did, space: space)].map { repos[$0] }
    }

    private mutating func append(_ rows: [PreviewRow], to nsid: String, did: String, space: String?) {
        let key = Key(did: did, space: space)
        let at = places[key] ?? repos.count
        if at == repos.count {
            repos.append(Repo(did: did, space: space, collections: []))
            places[key] = at
        }
        if let held = repos[at].collections.firstIndex(where: { $0.nsid == nsid }) {
            repos[at].collections[held].rows += rows
        } else {
            repos[at].collections.append(Collection(nsid: nsid, rows: rows))
        }
    }

    /// Every row changed, dropped (nil), or moved to the repo it names now.
    func mapRows(_ change: (PreviewRow) -> PreviewRow?) -> PreviewRepos {
        var out = PreviewRepos()
        for repo in repos {
            for collection in repo.collections {
                let rows = collection.rows.compactMap(change)
                // Moved whole: a collection's rows share their repo.
                if let first = rows.first {
                    out.append(rows, to: collection.nsid, did: first.did, space: first.space)
                } else if repo.space == nil {
                    out.append([], to: collection.nsid, did: repo.did, space: nil)
                }
            }
        }
        return out
    }

    /// Takes away the rows a patch drops, then puts the others in place of the
    /// ones they replace, or after the rest of their collection.
    mutating func apply(drop: Set<String>, put: PreviewRepos) {
        if !drop.isEmpty {
            for at in repos.indices {
                for c in repos[at].collections.indices {
                    repos[at].collections[c].rows.removeAll { drop.contains($0.uri) }
                }
            }
        }
        for repo in put.repos {
            for collection in repo.collections {
                guard let at = places[Key(did: repo.did, space: repo.space)],
                      let c = repos[at].collections.firstIndex(where: { $0.nsid == collection.nsid }) else {
                    append(collection.rows, to: collection.nsid, did: repo.did, space: repo.space)
                    continue
                }
                var held: [String: Int] = [:]
                for (i, row) in repos[at].collections[c].rows.enumerated() { held[row.rkey] = i }
                for row in collection.rows {
                    if let i = held[row.rkey] {
                        repos[at].collections[c].rows[i] = row
                    } else {
                        repos[at].collections[c].rows.append(row)
                    }
                }
            }
        }
    }

    /// `{ drop?: [uri], put?: repos }`.
    mutating func apply(json patch: JSONObject?) throws {
        guard let patch else { return }
        apply(drop: Set((patch["drop"]?.arrayValue ?? []).compactMap(\.stringValue)), put: try PreviewRepos(json: patch["put"]))
    }

    /// One collection of a repo in the order of its keys' URIs, as
    /// `fixture.mjs` leaves the account's entries.
    mutating func sortByKey(_ nsid: String, did: String) {
        guard let at = places[Key(did: did)], let c = repos[at].collections.firstIndex(where: { $0.nsid == nsid }) else { return }
        repos[at].collections[c].rows.sort { $0.rkey.utf8.lexicographicallyPrecedes($1.rkey.utf8) }
    }
}
#endif
