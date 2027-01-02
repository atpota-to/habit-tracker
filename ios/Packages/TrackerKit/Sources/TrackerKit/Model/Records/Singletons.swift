// The singletons under rkey "self" (docs/ios/port/01-model.md §2.7, §4.7):
// preferences (with the quick-log layout), progress, referral, profile and
// the running clock.

import Foundation

/// `app.ethogram.preferences`. `autoShareEnabled` is off-lexicon
/// (§2.10). The read defaults are the JS reads of §2.7, which are not all
/// plain "absent → default".
public struct PreferencesValue: LexiconRecord {
    public static let collection = TrackerCollection.preferences
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var hand: Hand? { get { read("hand") } set { write("hand", newValue) } }
    public var theme: ThemePreference? { get { read("theme") } set { write("theme", newValue) } }
    /// No default here: absent (or unknown) means the device's region (07
    /// `units.systemFromPreference`, 05 `youSettings.unitsOf`).
    public var units: UnitSystem? { get { read("units") } set { write("units", newValue) } }
    /// How clock times read (web D-64).
    public var timeFormat: TimeFormat? { get { read("timeFormat") } set { write("timeFormat", newValue) } }
    /// The Bluesky app things open in, by its id, or "ask" (web D-72).
    public var bskyApp: String? { get { read("bskyApp") } set { write("bskyApp", newValue) } }
    public var scheme: PaletteScheme? { get { read("scheme") } set { write("scheme", newValue) } }
    public var uiStyle: UIStyle? { get { read("uiStyle") } set { write("uiStyle", newValue) } }
    public var quickLog: QuickLogLayout? { get { read("quickLog") } set { write("quickLog", newValue) } }
    public var navOrder: [NavTab]? { get { read("navOrder") } set { write("navOrder", newValue) } }
    public var onboardedAt: String? { get { read("onboardedAt") } set { write("onboardedAt", newValue) } }
    public var defaultEngagement: Engagement? { get { read("defaultEngagement") } set { write("defaultEngagement", newValue) } }
    public var defaultVisibility: TrackerVisibility? { get { read("defaultVisibility") } set { write("defaultVisibility", newValue) } }
    public var showStreak: Bool? { get { read("showStreak") } set { write("showStreak", newValue) } }
    /// Whether your Bluesky follows and blocks count here (D-36). Its rules
    /// are `BskyGraph.Settings`', which reads the record itself.
    public var bskyGraph: BskyGraphChoice? { get { read("bskyGraph") } set { write("bskyGraph", newValue) } }
    public var haptics: Bool? { get { read("haptics") } set { write("haptics", newValue) } }
    /// Off-lexicon (§2.10): the Post to Bluesky as you log switch.
    public var autoShareEnabled: Bool? { get { read("autoShareEnabled") } set { write("autoShareEnabled", newValue) } }
    /// The theme, the defaults and the posting switch are kept in the private
    /// space (D-50): absent here, they aren't what the account chose.
    public var inPrivateSpace: Bool? { get { read("inPrivateSpace") } set { write("inPrivateSpace", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }

    public var unitsRaw: String? { read("units") }

    // Read defaults (never written; nothing in the UI reads hand, scheme or
    // uiStyle, D-12, but the lexicon defaults are kept).
    public var effectiveHand: Hand { hand ?? .right }
    public var effectiveTheme: ThemePreference { theme ?? .system }
    public var effectiveScheme: PaletteScheme { scheme ?? .sky }
    public var effectiveUIStyle: UIStyle { uiStyle ?? .default }
    /// JS `defaultEngagement || 'everyone'` (an unknown string, which the JS
    /// passes on, reads everyone here; 05's engagement rules decide it).
    public var effectiveDefaultEngagement: Engagement { defaultEngagement ?? .everyone }
    /// JS `startsAs(preferences)` (D-35): Public until the account says otherwise.
    public var effectiveDefaultVisibility: TrackerVisibility { HealthData.startsAs(raw) }
    /// JS `showStreak === true`.
    public var effectiveShowStreak: Bool { raw["showStreak"] == .bool(true) }
    /// JS `haptics !== false`.
    public var effectiveHaptics: Bool { raw["haptics"] != .bool(false) }
    /// JS `autoShareEnabled !== false` (absent is on, unless it is kept in
    /// the private space, which this app doesn't read: then nothing posts).
    public var effectiveAutoShareEnabled: Bool {
        raw["autoShareEnabled"] == nil && raw["inPrivateSpace"] == .bool(true) ? false : raw["autoShareEnabled"] != .bool(false)
    }
}

/// `app.ethogram.privateSettings` (rkey "self", the personal space only):
/// what the web moved out of the public preferences (D-50), and the times set
/// for each check-in. The model knows it; the app doesn't read it yet.
public struct PrivateSettingsValue: LexiconRecord {
    public static let collection = TrackerCollection.privateSettings
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var checkinTimes: [CheckinTimes]? { get { read("checkinTimes") } set { write("checkinTimes", newValue) } }
    public var theme: ThemePreference? { get { read("theme") } set { write("theme", newValue) } }
    public var timeFormat: TimeFormat? { get { read("timeFormat") } set { write("timeFormat", newValue) } }
    public var haptics: Bool? { get { read("haptics") } set { write("haptics", newValue) } }
    public var bskyApp: String? { get { read("bskyApp") } set { write("bskyApp", newValue) } }
    public var defaultVisibility: TrackerVisibility? { get { read("defaultVisibility") } set { write("defaultVisibility", newValue) } }
    public var defaultEngagement: Engagement? { get { read("defaultEngagement") } set { write("defaultEngagement", newValue) } }
    public var autoShareEnabled: Bool? { get { read("autoShareEnabled") } set { write("autoShareEnabled", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `#checkinTimes`: when one check-in asks, "HH:MM"; `from` and `to` are a
/// random schedule's window.
public struct CheckinTimes: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var checkin: String? { get { read("checkin") } set { write("checkin", newValue) } }
    public var times: [String]? { get { read("times") } set { write("times", newValue) } }
    public var from: String? { get { read("from") } set { write("from", newValue) } }
    public var to: String? { get { read("to") } set { write("to", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `#bskyGraph`: which of the account's Bluesky lists count here, and whom of
/// them it undid here (27 §1).
public struct BskyGraphChoice: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var follows: Bool? { get { read("follows") } set { write("follows", newValue) } }
    public var blocks: Bool? { get { read("blocks") } set { write("blocks", newValue) } }
    public var unfollowed: [String]? { get { read("unfollowed") } set { write("unfollowed", newValue) } }
    public var unblocked: [String]? { get { read("unblocked") } set { write("unblocked", newValue) } }
}

/// `#quickLog`: the quick-log arrangement (`utils/quicklog.js`). Kept for
/// the lexicon; nothing in the UI reads or sets it (D-12).
public struct QuickLogLayout: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// Items that are neither a folder nor a tracker with a string `uri` are
    /// dropped by the typed getter (and by a typed write), as
    /// `normalizeQuickLog` drops them; `raw` keeps them until then.
    public var items: [QuickLogItem]? { get { read("items") } set { write("items", newValue) } }
    /// Tracker URIs the person unpinned.
    public var removed: [String]? { get { read("removed") } set { write("removed", newValue) } }
}

/// One `quickLog.items` element. The wire discriminates by a plain `type`
/// key (`'tracker'` | `'folder'`), not `$type` (§2.11 item 5).
public enum QuickLogItem: JSONConvertible, Hashable, Sendable {
    case tracker(QuickLogTrackerItem)
    case folder(QuickLogFolderItem)

    /// An object with `type == "folder"` is a folder; else an object whose
    /// `uri` is a string is a tracker (`type` absent included); else nil.
    public init?(json: JSONValue) {
        guard let o = json.objectValue else { return nil }
        if o["type"] == .string("folder") {
            self = .folder(QuickLogFolderItem(raw: o))
        } else if o["uri"]?.stringValue != nil {
            self = .tracker(QuickLogTrackerItem(raw: o))
        } else {
            return nil
        }
    }

    /// The wrapped raw object, its `type` key included.
    public var json: JSONValue {
        switch self {
        case .tracker(let t): t.json
        case .folder(let f): f.json
        }
    }
}

/// `#trackerItem`. Written with `type: "tracker"`; `presetId` is the legacy
/// key for `tap`.
public struct QuickLogTrackerItem: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var type: String? { get { read("type") } set { write("type", newValue) } }
    public var uri: String? { get { read("uri") } set { write("uri", newValue) } }
    public var size: QuickLogSize? { get { read("size") } set { write("size", newValue) } }
    /// A preset id, or `done`/`missed`.
    public var tap: String? { get { read("tap") } set { write("tap", newValue) } }
    /// The legacy `presetId` key, read as `tap`.
    public var legacyPresetId: String? { get { read("presetId") } set { write("presetId", newValue) } }

    /// JS `const tap = it.tap ?? it.presetId; if (tap) …`.
    public var effectiveTap: String? { (tap ?? legacyPresetId).flatMap { $0.isEmpty ? nil : $0 } }
}

/// `#folderItem`. Written with `type: "folder"`.
public struct QuickLogFolderItem: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var type: String? { get { read("type") } set { write("type", newValue) } }
    public var id: String? { get { read("id") } set { write("id", newValue) } }
    public var name: String? { get { read("name") } set { write("name", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var items: [QuickLogTrackerItem]? { get { read("items") } set { write("items", newValue) } }
}

/// `app.ethogram.progress`: the equipped badge and the claimed level
/// (XP itself is derived, never stored).
public struct ProgressValue: LexiconRecord {
    public static let collection = TrackerCollection.progress
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// `""` is none.
    public var equippedBadge: String? { get { read("equippedBadge") } set { write("equippedBadge", newValue) } }
    public var claimedLevel: Int? { get { read("claimedLevel") } set { write("claimedLevel", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `app.ethogram.referral`: written once, on accept; never overwritten.
public struct ReferralValue: LexiconRecord {
    public static let collection = TrackerCollection.referral
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The referrer's DID.
    public var referrer: String? { get { read("referrer") } set { write("referrer", newValue) } }
    /// The app writes `"link"`.
    public var via: String? { get { read("via") } set { write("via", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}

/// `app.ethogram.profile`: the custom profile, mirroring
/// `app.bsky.actor.profile` (a `null` in a `saveProfile` patch removes the
/// key).
public struct ProfileValue: LexiconRecord {
    public static let collection = TrackerCollection.profile
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var displayName: String? { get { read("displayName") } set { write("displayName", newValue) } }
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    public var avatar: BlobRef? { get { read("avatar") } set { write("avatar", newValue) } }
    public var banner: BlobRef? { get { read("banner") } set { write("banner", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `app.ethogram.timer` (the running clock): exists only while a clock
/// runs; `startedAt` is preserved verbatim across devices (the double-stop
/// key), and the app writes `createdAt = startedAt`.
public struct TimerValue: LexiconRecord {
    public static let collection = TrackerCollection.timer
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var tracker: String? { get { read("tracker") } set { write("tracker", newValue) } }
    public var startedAt: String? { get { read("startedAt") } set { write("startedAt", newValue) } }
    public var category: String? { get { read("category") } set { write("category", newValue) } }
    public var note: String? { get { read("note") } set { write("note", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}
