// A sheet of an Atmosphere Group's page, asked for by a launch
// (docs/ios/README.md A4.3): `-sheet group:longrun/roles`, over
// `-route group:longrun`. Those no route leads to; the app opens it.

#if DEBUG
import Foundation

public struct PreviewGroupSheet: Sendable, Hashable {
    /// What a group's page opens: running it, and leaving or asking to join.
    public enum Kind: String, Sendable, CaseIterable {
        case details, visibility, policy, rules, roles, tracking, listing, invite, sent, delete, leave, ask
    }

    public let did: String
    public let handle: String
    public let kind: Kind

    /// `-sheet`'s own words. nil: they ask for some other sheet.
    init?(_ words: String, in groups: PreviewGroups?) throws {
        guard words == "group" || words.hasPrefix("group:") else { return nil }
        let argument = "-sheet \(words)", want = "want group:<name>/\(Kind.allCases.map(\.rawValue).joined(separator: " | "))"
        guard let groups else { throw PreviewArgumentError("\(argument): group:<name> needs -groups") }
        let parts = words.dropFirst("group:".count).split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, let kind = Kind(rawValue: parts[1]) else { throw PreviewArgumentError("\(argument): \(want)") }
        let group = try groups.named(parts[0], argument)
        (did, handle, self.kind) = (group.did, group.handle, kind)
    }
}

extension PreviewWorld {
    /// The group's sheet that `-sheet`'s words ask for; nil: it is another sheet.
    public func groupSheet(_ words: String) throws -> PreviewGroupSheet? {
        try PreviewGroupSheet(words, in: groups)
    }
}
#endif
