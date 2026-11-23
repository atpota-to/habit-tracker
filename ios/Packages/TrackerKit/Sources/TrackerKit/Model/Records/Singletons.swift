// The singletons (01 §2.7, §4.7): `preferences` with its Quick Log layout,
// `progress`, `referral`, `profile` and `timer`. Each is one record at the
// key `self`. (The sixth singleton, the check-in setup, is in
// `Checkins.swift`.)

// MARK: - Preferences

/// `to.atpota.tracker.preferences`: the account's settings, synced between
/// its devices.
///
/// `hand`, `scheme`, `uiStyle`, `navOrder` and `quickLog` are kept for the
/// lexicon; no setting reads or sets them (D-12). `autoShareEnabled` is in
/// no lexicon: the web writes it for Settings' Post to Bluesky as you log
/// (01 §2.10).
///
/// The `effective…` properties are the web's own readings of a key that
/// is missing or holds something else (01 §2.7), and nothing writes them
/// back.
public struct PreferencesValue: LexiconRecord {
    public static let collection = TrackerCollection.preferences

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var hand: Hand? { get { read("hand") } set { write("hand", newValue) } }
    public var theme: ThemePreference? { get { read("theme") } set { write("theme", newValue) } }
    public var scheme: PaletteScheme? { get { read("scheme") } set { write("scheme", newValue) } }
    public var uiStyle: UIStyle? { get { read("uiStyle") } set { write("uiStyle", newValue) } }
    public var quickLog: QuickLogLayout? { get { read("quickLog") } set { write("quickLog", newValue) } }
    public var navOrder: [NavTab]? { get { read("navOrder") } set { write("navOrder", newValue) } }
    /// When first run was finished or skipped, on any device.
    public var onboardedAt: String? { get { read("onboardedAt") } set { write("onboardedAt", newValue) } }
    /// Who can like and reply, for new trackers. It reaches a viewer only
    /// by being stamped onto a tracker (docs/MODERATION.md).
    public var defaultEngagement: Engagement? { get { read("defaultEngagement") } set { write("defaultEngagement", newValue) } }
    /// What new trackers start as.
    public var defaultVisibility: TrackerVisibility? { get { read("defaultVisibility") } set { write("defaultVisibility", newValue) } }
    public var showStreak: Bool? { get { read("showStreak") } set { write("showStreak", newValue) } }
    public var haptics: Bool? { get { read("haptics") } set { write("haptics", newValue) } }
    public var autoShareEnabled: Bool? { get { read("autoShareEnabled") } set { write("autoShareEnabled", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }

    /// `hand`, or the lexicon's default.
    public var effectiveHand: Hand { hand ?? .right }

    /// PreferencesSync.jsx: the theme when it is one of the three, else
    /// System.
    public var effectiveTheme: ThemePreference { theme ?? .system }

    /// `scheme`, or the lexicon's default.
    public var effectiveScheme: PaletteScheme { scheme ?? .sky }

    /// `uiStyle`, or the lexicon's default.
    public var effectiveUIStyle: UIStyle { uiStyle ?? .default }

    /// youSettings.js#engagementOf: the mode when it is one of the five,
    /// else everyone.
    ///
    /// The store's own read is `defaultEngagement || 'everyone'`, which
    /// hands on any string that is there. What it stamps onto a new
    /// tracker goes by that (01 §3.11), so that path reads `raw`.
    public var effectiveDefaultEngagement: Engagement { defaultEngagement ?? .everyone }

    /// JS `defaultVisibility === 'public' ? 'public' : 'unlisted'` (D-6).
    public var effectiveDefaultVisibility: TrackerVisibility { defaultVisibility ?? .unlisted }

    /// JS `showStreak === true`: off unless the record says `true`.
    public var effectiveShowStreak: Bool { showStreak ?? false }

    /// JS `haptics !== false`: on unless the record says `false`. So a
    /// value that is not a boolean is on, and `0` is too.
    public var effectiveHaptics: Bool { raw["haptics"] != .bool(false) }

    /// JS `autoShareEnabled !== false`: posting is on unless the record
    /// says `false`.
    public var effectiveAutoShareEnabled: Bool { raw["autoShareEnabled"] != .bool(false) }
}

// MARK: - Quick Log

/// `preferences.quickLog` (`#quickLog`): the arrangement of the Quick Log.
/// `items` are trackers and folders of trackers, in order, and `removed`
/// the URIs of trackers taken off it.
///
/// `items` reads what utils/quicklog.js#normalizeQuickLog keeps: an item
/// that is neither a folder nor a tracker with a `uri` is left out, and
/// stays in `raw` until a setter writes the list.
public struct QuickLogLayout: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var items: [QuickLogItem]? { get { read("items") } set { write("items", newValue) } }
    public var removed: [String]? { get { read("removed") } set { write("removed", newValue) } }
}

/// An item of `quickLog.items`: a tracker, or a folder of trackers.
///
/// The lexicon declares a union of `#trackerItem` and `#folderItem`, which
/// would be told apart by `$type`. On the wire they are told apart by a
/// plain `type` key, `tracker` or `folder` (01 §2.11), and that is what
/// this reads, as quicklog.js#normItem does: an object whose `type` is
/// `folder` is a folder, any other object with a string `uri` is a
/// tracker, and anything else is no item.
public enum QuickLogItem: JSONConvertible, Hashable, Sendable {
    case tracker(QuickLogTrackerItem)
    case folder(QuickLogFolderItem)

    public init?(json: JSONValue) {
        guard let object = json.objectValue else { return nil }
        if object["type"]?.stringValue == QuickLogFolderItem.wireType {
            self = .folder(QuickLogFolderItem(raw: object))
        } else if let tracker = QuickLogTrackerItem(json: json) {
            self = .tracker(tracker)
        } else {
            return nil
        }
    }

    /// The item's own object, its `type` key included.
    public var json: JSONValue {
        switch self {
        case .tracker(let item): item.json
        case .folder(let item): item.json
        }
    }
}

/// A tracker on the Quick Log (`#trackerItem`). `tap` is what one tap
/// does: a preset's id for a number tracker, or `done` or `missed` for a
/// toggle.
public struct QuickLogTrackerItem: LexiconObject {
    /// What `type` holds for a tracker item.
    public static let wireType = "tracker"

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// quicklog.js#normTracker: an object is a tracker item only with a
    /// `uri` that is a string. So a list of these keeps the ones the web
    /// keeps, at the top of the layout and inside a folder alike.
    /// `init(raw:)` takes any object.
    public init?(json: JSONValue) {
        guard let object = json.objectValue, object["uri"]?.stringValue != nil else { return nil }
        self.init(raw: object)
    }

    /// `tracker`. The web writes it on every item; an older one may lack
    /// it.
    public var type: String? { get { read("type") } set { write("type", newValue) } }
    /// The tracker's URI.
    public var uri: String? { get { read("uri") } set { write("uri", newValue) } }
    public var size: QuickLogSize? { get { read("size") } set { write("size", newValue) } }
    public var tap: String? { get { read("tap") } set { write("tap", newValue) } }
    /// `presetId`, where older clients kept what `tap` holds now. Read
    /// only as `effectiveTap`'s fallback; nothing writes it.
    public var legacyPresetId: String? { get { read("presetId") } set { write("presetId", newValue) } }

    /// JS `size === 'square' ? 'square' : 'full'`.
    public var effectiveSize: QuickLogSize { size ?? .full }

    /// JS `it.tap ?? it.presetId`, kept only when truthy: the tap action,
    /// or nil when there is none.
    ///
    /// `??` falls back for a missing `tap` and for `null`, and for nothing
    /// else: an empty `tap` is no action, with or without a `presetId`.
    /// Where the JS would keep a value that is not a string (a number), no
    /// action is named by it, and this is nil.
    public var effectiveTap: String? {
        let held: JSONValue?
        if let tap = raw["tap"], !tap.isNull { held = tap } else { held = raw["presetId"] }
        guard let text = held?.stringValue, !text.isEmpty else { return nil }
        return text
    }
}

/// A folder on the Quick Log (`#folderItem`): a named group of tracker
/// items, one level deep. `id` is a client-made id.
public struct QuickLogFolderItem: LexiconObject {
    /// What `type` holds for a folder item.
    public static let wireType = "folder"

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// `folder`: what makes the item a folder.
    public var type: String? { get { read("type") } set { write("type", newValue) } }
    public var id: String? { get { read("id") } set { write("id", newValue) } }
    public var name: String? { get { read("name") } set { write("name", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var items: [QuickLogTrackerItem]? { get { read("items") } set { write("items", newValue) } }
}

// MARK: - Progress, referral, profile, timer

/// `to.atpota.tracker.progress`: the two things about leveling that are
/// stored. XP and the level are worked out from the account's records and
/// never stored. `equippedBadge` is a badge's id, `""` for none;
/// `claimedLevel` is the highest level the owner has been shown reaching.
public struct ProgressValue: LexiconRecord {
    public static let collection = TrackerCollection.progress

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var equippedBadge: String? { get { read("equippedBadge") } set { write("equippedBadge", newValue) } }
    public var claimedLevel: Int? { get { read("claimedLevel") } set { write("claimedLevel", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `to.atpota.tracker.referral`: who invited this account. `referrer` is
/// their DID, and `via` how (the app writes `link`). Written once, on
/// accepting the invite, and never written over.
public struct ReferralValue: LexiconRecord {
    public static let collection = TrackerCollection.referral

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var referrer: String? { get { read("referrer") } set { write("referrer", newValue) } }
    public var via: String? { get { read("via") } set { write("via", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}

/// `to.atpota.tracker.profile`: the account's profile in this app. Each
/// key that is there wins over the Bluesky profile's, key by key
/// (utils/profile.js#effectiveProfile).
public struct ProfileValue: LexiconRecord {
    public static let collection = TrackerCollection.profile

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var displayName: String? { get { read("displayName") } set { write("displayName", newValue) } }
    /// The record's `description`: the bio.
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    public var avatar: BlobRef? { get { read("avatar") } set { write("avatar", newValue) } }
    public var banner: BlobRef? { get { read("banner") } set { write("banner", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `to.atpota.tracker.timer`: the one running clock. The record exists
/// only while a clock runs, and stopping or cancelling deletes it.
///
/// `tracker` is the time tracker's URI. `startedAt` is taken once and kept
/// byte for byte on every device, because two stops of one clock are
/// matched by it; the app writes `createdAt` equal to it. A clock on a
/// tracker in a space is never written here: it stays on its device.
///
/// This is the record. The store's running clock, `RunningClock`, names
/// the tracker `trackerUri`.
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
