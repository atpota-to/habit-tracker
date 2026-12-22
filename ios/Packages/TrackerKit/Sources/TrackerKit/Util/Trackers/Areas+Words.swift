// What an area says (docs/ios/port/08-utils-privacy-areas.md §2.4.1, §2.4.7,
// §2.4.8, vectors §5.4.1, §5.4.11; `src/utils/areas.js`): the nouns, the
// head's count, and the lines about the trackers kept in the private space.
// The reasons are 08's `PartsHold`; the screen follows the lock line with
// `SpaceCopy.notEncrypted`.

import Foundation

/// `AREA_WORDS`: the words for a folder in the UI (D-27).
public enum AreaWords {
    /// A heading, a legend's single, a name's fallback.
    public static let one = "Area"
    /// A legend, a section, the XP line's title.
    public static let many = "Areas"
    /// In a sentence ("Put it in an area").
    public static let an = "an area"
    /// "the Training area".
    public static let noun = "area"
    /// "two areas".
    public static let nouns = "areas"
    /// The trackers no area holds, on Trackers grouped by area.
    public static let none = "In no area"
    /// The button that makes one.
    public static let newArea = "New area"
}

public extension Areas {
    /// `AREA_PRIVATE_WORDS`: why an area's private trackers aren't drawn,
    /// uncounted. Where the count is known, `areaPrivateWords` says how many.
    static let privateWords: [PartsHold: String] = [
        .unavailable: "Its private trackers aren’t available here.",
        .loading: "Its private trackers haven’t loaded yet.",
    ]

    /// `areaReading(model)`: the head's reading: what the area draws, counted
    /// ("5 trackers and 1 challenge"; a project is a tracker). "No trackers
    /// yet" for an empty area; "" when nothing is drawn but private trackers
    /// are set aside (the lock line says so).
    static func areaReading(_ model: AreaMembers?) -> String {
        let members = model?.members ?? []
        let challenges = members.count { $0.kind == .challenge }
        let trackers = members.count - challenges
        var parts: [String] = []
        if trackers > 0 { parts.append(JSFormat.pluralize(trackers, "tracker")) }
        if challenges > 0 { parts.append(JSFormat.pluralize(challenges, "challenge")) }
        if !parts.isEmpty { return parts.joined(separator: " and ") }
        return model?.partUnavailable == true ? "" : "No trackers yet"
    }

    /// `areaPrivateWords(count, reason)`: how many of an area's private
    /// trackers this device can't draw, so the head's count and the line under
    /// it add up to what the area holds. "" for none.
    static func areaPrivateWords(_ count: Int, _ hold: PartsHold = .unavailable) -> String {
        guard count > 0 else { return "" }
        let one = count == 1, what = JSFormat.pluralize(count, "private tracker")
        switch hold {
        case .loading: return "\(what) \(one ? "hasn’t" : "haven’t") loaded yet."
        case .unavailable: return "\(what) \(one ? "isn’t" : "aren’t") available here."
        }
    }

    /// `privateMembersLine(names, { description })`: the lock line under an
    /// area's members when it holds trackers kept in the personal space; ""
    /// for none. `description`: the area has one, public with its name.
    static func privateMembersLine(_ names: [String?], description: Bool = false) -> String {
        let list = trimmedNames(names)
        guard !list.isEmpty else { return "" }
        let what = description ? "name and description are" : "name is"
        return "\(JSFormat.namesWords(list)) \(list.count == 1 ? "is" : "are") kept in your private space. "
            + "The area’s \(what) in the public record."
    }

    /// `privateUnsavedWords(names, reason)`: private members an edit couldn't
    /// save.
    static func privateUnsavedWords(_ names: [String?], _ hold: PartsHold = .unavailable) -> String {
        let list = trimmedNames(names)
        let one = list.count <= 1
        let who = list.isEmpty ? "A private tracker" : JSFormat.namesWords(list)
        let why = hold == .loading ? "hasn’t loaded yet" : "isn’t available here"
        return "\(who) \(one ? "wasn’t" : "weren’t") saved in the area: "
            + "\(one ? "it’s" : "they’re") kept in your private space, which \(why)."
    }

    private static func trimmedNames(_ names: [String?]) -> [String] {
        names.compactMap { $0.map(JSText.trim) }.filter { !$0.isEmpty }
    }
}
