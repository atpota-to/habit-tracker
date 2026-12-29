// The Atmosphere Groups of a preview (docs/ios/README.md A4.3, `-groups`;
// `scripts/preview/groups.mjs`): a group host, what it keeps of each group,
// and their spaces' records. `PreviewGroupHost` answers from them. Written to
// `fixture-groups.json` from the web's own, and moved to another moment as
// every other record is.

#if DEBUG
import Foundation

struct PreviewGroups: Sendable {
    /// What a host keeps of a group beside its records.
    struct Group: Sendable {
        var did: String
        var handle: String
        var name: String
        /// How it lets people in, as its config says.
        var policy: String
        /// Whether it is listed for finding.
        var isDeclared = false
        /// Who asked to join, as `listJoinRequests` answers them.
        var requests: [JSONObject] = []
        /// Its meta space's policy, where that isn't the usual public one.
        var metaPolicy: JSONObject?

        /// `group:<key>`: the end of its DID.
        var key: String { did.split(separator: "7").last.map(String.init) ?? did }
    }

    /// What `/groups/host` answers.
    let host: JSONObject
    private(set) var groups: [Group]
    /// `ADMIN_GRANTABLE`: the permissions an admin may put on a role.
    let grantable: [String]
    /// The people only the groups bring.
    let people: [PreviewPerson]
    /// Every group's picture, but one a preview has uploaded.
    let picture: PreviewHost.Blob
    /// Those of their spaces the account has a repo in, and its inbox.
    private(set) var spaces: [PreviewHost.Space]
    private(set) var repos: PreviewRepos
    /// Who asked to be found: the rows of `trackerapp_group_declarations`, but
    /// for when each was indexed.
    private(set) var declarations: [JSONObject]

    init(json: JSONObject) throws {
        func objects(_ name: String) -> [JSONObject] { (json[name]?.arrayValue ?? []).compactMap(\.objectValue) }
        func text(_ o: JSONObject, _ name: String) -> String { o[name]?.stringValue ?? "" }
        host = json["host"]?.objectValue ?? [:]
        groups = objects("groups").map {
            Group(did: text($0, "did"), handle: text($0, "handle"), name: text($0, "name"), policy: text($0, "policy"),
                  isDeclared: $0["declared"] == .bool(true), requests: ($0["requests"]?.arrayValue ?? []).compactMap(\.objectValue),
                  metaPolicy: $0["metaPolicy"]?.objectValue)
        }
        grantable = (json["grantable"]?.arrayValue ?? []).compactMap(\.stringValue)
        people = objects("people").map {
            PreviewPerson(key: "", did: text($0, "did"), handle: text($0, "handle"), displayName: text($0, "displayName"))
        }
        let picture = json["picture"]?.objectValue ?? [:]
        self.picture = PreviewHost.Blob(type: text(picture, "type"), data: Data(base64Encoded: text(picture, "base64")) ?? Data())
        spaces = objects("spaces").map { PreviewHost.Space(uri: text($0, "uri"), type: text($0, "type"), skey: text($0, "skey")) }
        repos = try PreviewRepos(json: json["repos"])
        declarations = objects("declarations").map { d in
            let value = d["value"]?.objectValue ?? [:]
            return ["did": .string(text(d, "did")), "handle": .string(text(d, "handle")), "collection": .string(text(d, "collection")),
                    "type": .string(text(value, "$type")), "cid": .string(PreviewHost.cid(text(d, "uri"))), "uri": .string(text(d, "uri")),
                    "created_at": .string(text(value, "createdAt"))]
        }
        guard !groups.isEmpty, !self.picture.data.isEmpty else { throw PreviewArgumentError("fixture-groups.json holds no groups") }
    }

    /// One of them by its key, name, handle or DID, for the argument that
    /// says so.
    func named(_ label: String, _ argument: String) throws -> Group {
        let name = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let group = groups.first(where: { [$0.key, $0.did, $0.handle, $0.name.lowercased()].contains(name) }) else {
            throw PreviewArgumentError("\(argument): no group \(label). Have: \(groups.map(\.key).joined(separator: ", "))")
        }
        return group
    }

    /// The same around another moment. A request is as many hours old at any,
    /// so it moves by `since`, how much later that one is; the rest keep their
    /// time on the clock.
    mutating func move(by shift: inout PreviewShift, since: TimeInterval) {
        repos = repos.mapRows { shift.moved($0) }
        for at in spaces.indices {
            guard let moved = SpaceURI.parse(shift.address(spaces[at].uri)) else { continue }
            spaces[at] = PreviewHost.Space(uri: moved.spaceUri, type: moved.type, skey: moved.skey)
        }
        for at in groups.indices {
            for (i, request) in groups[at].requests.enumerated() {
                guard let asked = request["createdAt"]?.stringValue.flatMap({ JSDate.parse($0, cal: shift.from) }) else { continue }
                groups[at].requests[i]["createdAt"] = .string(ISOTime.string(asked.addingTimeInterval(since)))
            }
        }
        declarations = declarations.map { shift.moved($0) }
    }
}
#endif
