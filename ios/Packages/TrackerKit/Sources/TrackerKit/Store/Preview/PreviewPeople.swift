// Everyone a preview can name (docs/ios/README.md A4.3;
// `scripts/preview/socialFixture.mjs#buildDirectory`): the sample account, the
// artboards' friends, the group's members, the crowd behind the big counts
// and the two accounts it blocked.

#if DEBUG
import Foundation

struct PreviewPerson: Sendable, Hashable {
    /// `mira`, `crowd12`; the account's own is `you`.
    var key: String
    var did: String
    var handle: String
    var displayName: String
    /// Their Bluesky bio.
    var bio = ""
    /// Their level in the AppView: a history longer than the fixture's.
    var xp: Int?
    var isCrowd = false
    var isBlocked = false

    var isYou: Bool { key == "you" }
}

struct PreviewPeople: Sendable {
    /// The named ones first, then the crowd.
    let all: [PreviewPerson]
    private let places: [String: Int]
    private let handles: [String: Int]

    init(_ people: [PreviewPerson]) {
        all = people
        places = Dictionary(people.enumerated().map { ($0.element.did, $0.offset) }, uniquingKeysWith: { first, _ in first })
        handles = Dictionary(people.enumerated().map { (Self.lower($0.element.handle), $0.offset) }, uniquingKeysWith: { _, last in last })
    }

    /// `fixture-people.json`'s `named` and `crowd`.
    init(json: JSONObject) {
        func text(_ value: JSONObject, _ key: String) -> String { value[key]?.stringValue ?? "" }
        let named = (json["named"]?.arrayValue ?? []).compactMap(\.objectValue).map { p in
            PreviewPerson(key: text(p, "key"), did: text(p, "did"), handle: text(p, "handle"), displayName: text(p, "displayName"),
                          bio: text(p, "description"), xp: p["xp"]?.intValue, isBlocked: p["blocked"] == .bool(true))
        }
        let crowd = (json["crowd"]?.arrayValue ?? []).enumerated().map { i, row in
            let parts = (row.arrayValue ?? []).map { $0.stringValue ?? "" }
            return PreviewPerson(key: "crowd\(i)", did: parts.first ?? "", handle: parts.count > 1 ? parts[1] : "",
                                 displayName: parts.count > 2 ? parts[2] : "", isCrowd: true)
        }
        self.init(named + crowd)
    }

    subscript(did: String) -> PreviewPerson? { places[did].map { all[$0] } }

    /// By DID or handle (`socialNet.mjs#find`).
    func find(_ actor: String) -> PreviewPerson? {
        self[actor] ?? byHandle(actor)
    }

    func byHandle(_ handle: String) -> PreviewPerson? {
        handles[Self.lower(handle)].map { all[$0] }
    }

    /// A named person by key, first name, name, handle or DID, never the
    /// account itself (`socialFixture.mjs#findPerson`).
    func named(_ label: String) -> PreviewPerson? {
        let l = Self.lower(label)
        guard !l.isEmpty else { return nil }
        return all.first { p in
            guard !p.isCrowd, !p.isYou else { return false }
            let name = Self.lower(p.displayName)
            return [p.key, p.did, Self.lower(p.handle), name].contains(l) || name.split(separator: " ").first.map(String.init) == l
        }
    }

    /// Bluesky's typeahead: handles that start with the words, then names,
    /// then either holding them; the crowd last.
    func search(_ words: String, limit: Int) -> [PreviewPerson] {
        let term = Self.lower(words)
        guard !term.isEmpty else { return [] }
        func score(_ p: PreviewPerson) -> Int? {
            let handle = Self.lower(p.handle), name = Self.lower(p.displayName)
            if handle.hasPrefix(term) { return 0 }
            if name.hasPrefix(term) || name.split(whereSeparator: \.isWhitespace).contains(where: { $0.hasPrefix(term) }) { return 1 }
            return JSText.includes(handle, term) || JSText.includes(name, term) ? 2 : nil
        }
        let hits = all.enumerated().compactMap { i, p in score(p).map { (score: $0 + (p.isCrowd ? 10 : 0), i: i) } }
        return hits.sorted { ($0.score, $0.i) < ($1.score, $1.i) }.prefix(limit).map { all[$0.i] }
    }

    /// Trimmed, in lower case, without a leading `@`.
    static func lower(_ s: String) -> String {
        let text = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return text.hasPrefix("@") ? String(text.dropFirst()) : text
    }
}
#endif
