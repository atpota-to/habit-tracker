// Which of the owner's publications a tracker counts (00, C-339; the web's
// D-79, `src/utils/publications.js`). An article names the publication it
// belongs to, and a pick of some is an ordinary condition of the connection
// (`{ path: "site", op: "eq", equals, orEquals }`), so the counting knows
// nothing of publications (`Connections.matchesFilters`). This app has no
// picker yet (I-182): the web makes the pick, and here it is told from the
// other conditions, said in the settings, and left behind by a copy for
// someone else.

import Foundation

public enum Publications {
    /// `PUBLICATION_SOURCES`: the sources whose records name a publication,
    /// each with the path they name it at.
    private static let paths: [String: String] = [
        "site.standard.document": "site",
        "pub.leaflet.document": "publication",
    ]

    /// `publicationFilter(connection)` over a stored connection: the place of
    /// the first condition that asks for some publications, nil when every one
    /// counts. A row of a draft, which has an id, is a condition typed by hand.
    private static func pick(_ connection: JSONObject) -> Int? {
        guard !Connections.isLinked(connection), let path = paths[JSText.trim(Connections.text(connection["collection"]))] else { return nil }
        return connection["filters"]?.arrayValue?.firstIndex {
            guard let f = $0.objectValue, !jsTruthy(f["id"]), Connections.opText(f) == "eq",
                  let equals = f["equals"]?.stringValue, !JSText.trim(equals).isEmpty else { return false }
            return JSText.trim(f["path"]?.stringValue ?? "") == path
        }
    }

    /// `pickedPublications(connection)`: the publications it counts, as the
    /// articles name them; nil when it counts every one.
    public static func picked(_ connection: JSONObject?) -> [String]? {
        guard let connection, let i = pick(connection) else { return nil }
        return Connections.values(of: connection["filters"]?.arrayValue?[i].objectValue ?? [:])
    }

    /// `otherConditions(connection)`: the conditions that aren't the pick.
    static func otherConditions(_ connection: JSONObject) -> [JSONObject] {
        var filters = connection["filters"]?.arrayValue ?? []
        if let i = pick(connection) { filters.remove(at: i) }
        return filters.compactMap(\.objectValue)
    }

    /// `withoutPublications(connection)`: the connection without the pick, for
    /// someone else: a copy of a tracker counts its new owner's articles, and
    /// none of theirs is in a publication the first owner picked. (A challenge's
    /// template carries no connection in this app: I-158.)
    public static func without(_ connection: JSONObject) -> JSONObject {
        guard let i = pick(connection), var filters = connection["filters"]?.arrayValue else { return connection }
        filters.remove(at: i)
        var out = connection
        out["filters"] = filters.isEmpty ? nil : .array(filters)
        return out
    }

    /// `publicationsValue(values)` with no names read: "1 publication", "3
    /// publications".
    static func words(_ values: [String]) -> String {
        "\(values.count) \(values.count == 1 ? "publication" : "publications")"
    }
}
