// When, and who sees it (docs/ios/port/12-screens-trackers.md §10.7, §10.8,
// §11.5; `src/screens/tracker/settings/WhoFields.jsx` and
// `SharingSection.jsx`): the words and small rules of Ask me in, Who can see
// it, Who can like and reply, Areas and posting as you log, shared by New
// tracker's last step and a tracker's settings.

import Foundation

public enum WhoWords {
    // MARK: - Ask me in

    public static let checkins = "Ask me in"
    public static let noCheckins = "You have no check-ins yet, so you log it yourself from Trackers. You can add it to one later."
    public static let notInOne = "Not in a check-in"
    public static let logItYourself = "Log it yourself from Trackers"

    // MARK: - Who can see it

    public static let visibility = "Who can see it"
    /// `SPACE_ONLY_YOU`: a private space's words when your own is the only one.
    public static let onlyYou = "Only you. It can't be moved out later."

    /// A private space's description: which space is asked only with more than
    /// one, and it always says it isn't encrypted.
    public static func space(choices: Int) -> String {
        "\(choices == 1 ? onlyYou : TrackerVisibilityWords.space.description) \(SpaceCopy.notEncrypted)"
    }

    /// Settings' row for a tracker in a space, which stays where it was made.
    public static func inSpace(label: String?) -> String {
        label.flatMap { $0.isEmpty ? nil : "A private space: \($0)" } ?? "A private space"
    }

    /// Beside the row, with `SpaceCopy.notEncrypted`.
    public static let inSpaceNote = "Only members can ask for it, and it can't be moved out."

    /// Under a column's cards: its values can't be logged here, and where the
    /// rows already logged keep theirs. `moved` is `TrackerForm.columnMovedNote`.
    public static func columnNote(unavailable: Bool, moved: String?) -> String {
        joined([unavailable ? TrackerForm.columnUnavailableNote : "", moved ?? ""])
    }

    /// Under a workout's Routes. `moved` is `TrackerForm.routesMovedNote`.
    public static func routesNote(unavailable: Bool, moved: String?) -> String {
        joined([unavailable ? TrackerForm.routesUnavailableNote : "", moved ?? ""])
    }

    private static func joined(_ notes: [String]) -> String { notes.filter { !$0.isEmpty }.joined(separator: " ") }

    // MARK: - Who can like and reply

    public static let engagement = "Who can like and reply"
    /// `ENGAGEMENT_SPACE_REASON`: in place of the choice.
    public static let engagementInSpace = "A tracker in a space can't be liked or replied to."

    /// The mode shown: the draft's own, else what stands for none (in New
    /// tracker the account's default; in settings Everyone, what its viewers
    /// apply to a tracker without one).
    public static func engagementShown(_ value: String, unset: String?, fallback: String) -> Engagement {
        Engagement.effective(raw: [value, unset ?? "", fallback].first { !$0.isEmpty })
    }

    /// Narrower than it is now: what the select can't show; nil otherwise.
    public static func narrowerNote(shown: Engagement, saved: Engagement?) -> String? {
        guard let saved, shown != saved, shown != .everyone else { return nil }
        return "Likes and replies it already has stay."
    }

    // MARK: - Areas

    public static let areas = "Areas"
    public static let newArea = "New area"
    public static let areaExample = "Body"
    public static let areaNameMax = 100
    /// `AREA_NAME_PUBLIC_NOTE`: for a tracker in your private space.
    public static let areaNamePublic = "An area’s name is in the public record. Which areas this tracker is in stays in your private space."

    /// Why it can't be in an area, in place of the choices; nil when it can.
    public static func areasBlocked(_ space: AreaSpaceKind?, partWritable: Bool) -> String? {
        switch space {
        case .group?: TrackerForm.areaChoiceNotes[.group]
        case .personal?: partWritable ? nil : TrackerForm.areaChoiceNotes[.personal]
        case nil: nil
        }
    }

    public static func areaName(_ name: String?) -> String { name.flatMap { $0.isEmpty ? nil : $0 } ?? "An area" }

    // MARK: - Posting as you log

    /// `SHARE_MESSAGE_MAX`, in UTF-16 units.
    public static let shareMessageMax = 200
    public static let shareEveryMax = 365
    /// A tracker in a space: in place of the whole section.
    public static let spaceNeverPosts = "A tracker in a space never posts to Bluesky, and it can't be liked or replied to, so nothing here leaves the space."
    public static let loggedBefore = "Off your profile also hides what you logged before. Public doesn’t share what you logged while it was off your profile."
    public static let connectedNeverPosts = "It logs itself from another app, so there is nothing to post to Bluesky as you log."
    public static let post = "Post to Bluesky as you log"
    public static let postingPaused = "Posting to Bluesky is paused for your account. Turn it back on in Settings."
    public static let whenItPosts = "When it posts"
    public static let postEvery = "Post every"
    public static let includeFigure = "Include the figure"
    public static let includeFigureNote = "Your total or your streak, with the post."
    public static let messageExample = "Keeping myself honest."
    public static let preview = "Preview a post"
    public static let previewOffline = "You're offline. The preview opens, but posting needs a connection."

    /// The trigger shown: the stored one while the tracker, with the goal as
    /// drafted, still offers it.
    public static func trigger(_ stored: String?, offered: [TriggerOption]) -> ShareTrigger {
        offered.first { JSText.utf8Equal($0.value.rawValue, stored ?? "") }?.value ?? .cadence
    }
}

/// Ask me in, or Areas: a checkbox each, one ticked going last. The last
/// choice comes back when "Not in a check-in" is unticked.
public struct PickedIDs: Sendable, Hashable {
    public private(set) var ids: [String]
    private var last: [String]

    public init(_ ids: [String] = []) {
        self.ids = ids
        last = ids
    }

    public func contains(_ id: String) -> Bool { ids.contains { JSText.utf8Equal($0, id) } }

    public mutating func set(_ id: String, _ on: Bool) {
        ids.removeAll { JSText.utf8Equal($0, id) }
        if on { ids.append(id) }
        if !ids.isEmpty { last = ids }
    }

    /// "Not in a check-in": unticked with no choice to bring back, it stays
    /// ticked until a check-in is (never one it picks itself).
    public mutating func setNone(_ on: Bool) { ids = on ? [] : last }
}
