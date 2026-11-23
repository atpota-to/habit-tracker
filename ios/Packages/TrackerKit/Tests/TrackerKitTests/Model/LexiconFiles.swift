import Foundation
import Testing
import TrackerKit

/// The repo's `lexicons/` folder, read where it is (00 C-51). The lexicon
/// files are the source of truth for every enum value and every field of
/// the model, so the tests read them and not a copy. Not a suite: the
/// suites beside it ask for what they check.
///
/// The folder is found by walking up from this file until a directory
/// holds both `lexicons/` and `ios/`: six levels, the repo's root. A test
/// that reads it carries `.lexicons`, which skips it only where no folder
/// above holds `ios/` (the package copied out of a checkout). In a
/// checkout with no `lexicons/`, `all()` throws and the test fails.
enum LexiconFiles {
    /// One file of `lexicons/`.
    struct Lexicon {
        /// The file's name, `to.atpota.tracker.number.json`.
        let fileName: String
        let json: JSONObject

        /// The NSID.
        var id: String { json["id"]?.stringValue ?? "" }

        /// What follows the namespace in the id: `number`,
        /// `dashboard.widget`. A collection's raw value.
        var name: String {
            let prefix = "\(trackerNS)."
            return id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : id
        }

        var defs: JSONObject { json["defs"]?.objectValue ?? [:] }
        var main: JSONObject { defs["main"]?.objectValue ?? [:] }
        /// `record` or `space`.
        var mainType: String { main["type"]?.stringValue ?? "" }
        /// `tid`, `any` or `literal:self`.
        var key: String { main["key"]?.stringValue ?? "" }

        /// The object a def's properties sit in: the def itself, or a
        /// record's `record`.
        func object(_ def: String) -> JSONObject? {
            guard let node = defs[def]?.objectValue else { return nil }
            return node["type"] == "record" ? node["record"]?.objectValue : node
        }

        /// A def's properties, by key. `main` is the record's own.
        func properties(of def: String) -> JSONObject {
            object(def)?["properties"]?.objectValue ?? [:]
        }

        /// A def's `required` keys.
        func required(of def: String) -> [String] {
            (object(def)?["required"]?.arrayValue ?? []).compactMap(\.stringValue)
        }

        /// The names of the defs beside `main`.
        var sharedDefs: [String] { defs.keys.filter { $0 != "main" }.sorted() }
    }

    /// An `enum` or a `knownValues` somewhere in a lexicon.
    struct EnumSite {
        /// The lexicon's `name`.
        let lexicon: String
        /// The def and the property, `goal.type` or `main.inputMethod`; a
        /// list's items are `main.navOrder.items`.
        let path: String
        let values: [String]
        /// `knownValues`: other values are allowed.
        let open: Bool
        /// The property's `default`.
        let defaultValue: String?
    }

    enum Location {
        case found(URL)
        /// No folder above this file holds `ios/`.
        case notACheckout
        /// A folder above holds `ios/`, and none holds `lexicons/` beside it.
        case noLexicons(checkout: String)
    }

    struct Missing: Error, CustomStringConvertible {
        let description: String
    }

    static let location = locate()

    /// False only outside a repo checkout.
    static var isCheckout: Bool {
        if case .notACheckout = location { return false }
        return true
    }

    static func locate(from file: String = #filePath) -> Location {
        var parts = URL(fileURLWithPath: file).standardizedFileURL.pathComponents
        parts.removeLast()
        var checkout: String?
        while !parts.isEmpty {
            let folder = NSString.path(withComponents: parts)
            if isFolder(folder + "/ios") {
                if isFolder(folder + "/lexicons") { return .found(URL(fileURLWithPath: folder + "/lexicons", isDirectory: true)) }
                checkout = checkout ?? folder
            }
            parts.removeLast()
        }
        return checkout.map { .noLexicons(checkout: $0) } ?? .notACheckout
    }

    private static func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// Every lexicon file, by file name.
    static func all() throws -> [Lexicon] {
        switch location {
        case .notACheckout:
            throw Missing(description: "Not in a repo checkout: no folder above \(#filePath) holds ios/")
        case .noLexicons(let checkout):
            throw Missing(description: "\(checkout) holds ios/ and no lexicons/: the lexicon files are missing from this checkout")
        case .found(let folder):
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            return try files.map { file in
                guard let json = try TrackerJSON.decode(Data(contentsOf: file)).objectValue else {
                    throw Missing(description: "\(file.lastPathComponent) is not a JSON object")
                }
                return Lexicon(fileName: file.lastPathComponent, json: json)
            }
        }
    }

    /// The record lexicon of a collection.
    static func lexicon(of collection: TrackerCollection, in lexicons: [Lexicon]) throws -> Lexicon {
        try #require(lexicons.first { $0.id == collection.nsid }, "lexicons/ has no \(collection.nsid).json")
    }

    /// Every `enum` and `knownValues` of a lexicon, found by following the
    /// shapes a lexicon is made of: a def's properties, a record's
    /// `record`, a list's `items`.
    static func enumSites(of lexicon: Lexicon) -> [EnumSite] {
        var sites: [EnumSite] = []
        func walk(_ node: JSONValue?, _ path: String) {
            guard let node = node?.objectValue else { return }
            for (key, open) in [("enum", false), ("knownValues", true)] {
                if let values = node[key]?.arrayValue {
                    sites.append(EnumSite(
                        lexicon: lexicon.name, path: path, values: values.compactMap(\.stringValue), open: open,
                        defaultValue: node["default"]?.stringValue))
                }
            }
            switch node["type"]?.stringValue {
            case "record": walk(node["record"], path)
            case "object":
                for (key, property) in (node["properties"]?.objectValue ?? [:]).sorted(by: { $0.key < $1.key }) {
                    walk(property, "\(path).\(key)")
                }
            case "array": walk(node["items"], "\(path).items")
            default: break
            }
        }
        for (name, def) in lexicon.defs.sorted(by: { $0.key < $1.key }) {
            walk(def, name)
        }
        return sites
    }

    /// How many objects anywhere in a lexicon have an `enum` or a
    /// `knownValues`: what `enumSites` has to have found, however the file
    /// is laid out.
    static func enumCount(in value: JSONValue) -> Int {
        switch value {
        case .object(let members):
            (members["enum"] != nil ? 1 : 0) + (members["knownValues"] != nil ? 1 : 0)
                + members.values.reduce(0) { $0 + enumCount(in: $1) }
        case .array(let items): items.reduce(0) { $0 + enumCount(in: $1) }
        default: 0
        }
    }

    /// A lexicon node without its `description`s, which differ between the
    /// copies of one def. A description is a string; a property that is
    /// itself named `description` is an object, and stays.
    static func withoutDescriptions(_ value: JSONValue) -> JSONValue {
        switch value {
        case .object(let members):
            .object(members.filter { $0.key != "description" || $0.value.stringValue == nil }.mapValues(withoutDescriptions))
        case .array(let items): .array(items.map(withoutDescriptions))
        default: value
        }
    }
}

extension Trait where Self == ConditionTrait {
    /// For a test that reads `lexicons/`: skipped only outside a checkout.
    static var lexicons: Self {
        .enabled(if: LexiconFiles.isCheckout, "No folder above the tests holds ios/, so there is no lexicons/ to read")
    }
}
