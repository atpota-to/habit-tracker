// A tracker's link to Apple Health (00 C-8; 20 §10; 25 §9.1, §9.3): the
// `health` object of a tracker record, and the same object as a device keeps
// it for a sensitive type (`HealthDeviceEntry.localLink`, 25 §9.2).
//
// No lexicon declares the key and the web never writes it. A web edit keeps
// it, as it keeps every key it does not know (01 §0 fact 1). The object is
// set-up only: it never holds a figure, a sample's id, a permission state or
// a date Apple Health gave (25 §9.1).
//
// Nothing here knows HealthKit (00 §6.3). The metric is a stable id of this
// app's (`HealthMetric`), and the unit names one of `HealthMapping`'s
// catalogued units (`HealthMapping.unit(for:)`); the app target builds its
// HealthKit unit from that catalogued one, never from the record's string.

/// `health.direction`: which way the link runs (20 §7.1).
///
/// `read` fills the tracker in from Apple Health and the tracker is no
/// longer logged by hand. `write` saves what the person logs into Apple
/// Health. `both` does the two: what is logged goes into Apple Health and
/// the tracker shows Apple Health's figure.
public enum HealthLinkDirection: String, LexEnum {
    case read, write, both

    /// Whether figures come from Apple Health: `read` and `both`. This is
    /// what makes a tracker log itself (C-8, `Connections.logsItself`).
    public var reads: Bool { self != .write }

    /// Whether what the person logs is saved to Apple Health: `write` and
    /// `both`.
    public var saves: Bool { self != .read }

    /// The direction of the link sheet's two choices (25 §2.1 (b) and (c)),
    /// or nil when neither is on, which is no link.
    public init?(reads: Bool, saves: Bool) {
        switch (reads, saves) {
        case (true, true): self = .both
        case (true, false): self = .read
        case (false, true): self = .write
        case (false, false): return nil
        }
    }
}

/// `health.aggregation`: how a day's samples become the day's one figure
/// (20 §9 "Daily value", §10).
///
/// `sum`, `mean`, `latest`, `min` and `max` are HealthKit's own statistics
/// (the app maps them to its options, 00 §5). `count` is the number of
/// samples that day, and `any` is 1 when there is at least one: the two a
/// counter and a yes-or-no tracker read. A link whose every sample is an
/// entry of its own (a workout, a mindful session, a blood pressure
/// reading) has no aggregation.
public enum HealthAggregation: String, LexEnum {
    case sum, mean, latest, min, max, count, any
}

/// An item of `health.categoryMap` (20 §10's `#healthCategory`): one of a
/// time tracker's categories, and the Apple Health activity its sessions
/// are (20 §9, Mindful minutes and Workouts).
///
/// 20 gives the list and what it is for, not the item's keys. They are
/// `category`, a name from the tracker's `categories` as a session carries
/// it in `choice`, and `activity`: `HealthCategoryMap.mindful` for a
/// mindful session, else the id of a workout activity. The ids are stable
/// strings of this app's, never Apple's raw values (as `HealthMetric`'s
/// are); the app target maps them to HealthKit's activity types.
public struct HealthCategoryMap: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The `activity` of a category whose sessions are mindful sessions.
    public static let mindful = "mindful"

    public var category: String? { get { read("category") } set { write("category", newValue) } }
    public var activity: String? { get { read("activity") } set { write("activity", newValue) } }

    public init(category: String, activity: String) {
        self.init(raw: ["category": .string(category), "activity": .string(activity)])
    }
}

/// A tracker's `health` object.
///
/// `metric` is a `HealthMetric` id, kept as the string the record holds: an
/// id this build does not know is still a link, and `HealthPolicy` treats
/// it as a sensitive one (25 §2.3). `unit` is the HealthKit unit string the
/// figures are read in, fixed when the link is made (`HealthUnit.healthUnit`).
/// It is record data, so it is only ever looked up in the catalogue
/// (`HealthMapping.unit(for:)`) and never handed to HealthKit as it is: a
/// link whose unit is none of its row's is one the app cannot read.
/// `linkedAt` and `backfilledAt` are datetime strings, as a connection's
/// are.
///
/// `publish` is the record's half of the consent to copy figures into the
/// account, and `publishFrom` the local day (`YYYY-MM-DD`) of the consent
/// that last turned copying on (25 §9.3). Neither copies anything alone:
/// `HealthGate.publish` also wants a receipt on the device (C-84).
///
/// Every key is optional here, as in every lens, though 20 §10 requires
/// `metric`, `direction` and `linkedAt`: a link read from a record is
/// whatever that record holds.
public struct HealthLink: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var metric: String? { get { read("metric") } set { write("metric", newValue) } }
    public var direction: HealthLinkDirection? { get { read("direction") } set { write("direction", newValue) } }
    public var aggregation: HealthAggregation? { get { read("aggregation") } set { write("aggregation", newValue) } }
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var publish: Bool? { get { read("publish") } set { write("publish", newValue) } }
    public var publishFrom: String? { get { read("publishFrom") } set { write("publishFrom", newValue) } }
    public var categoryMap: [HealthCategoryMap]? { get { read("categoryMap") } set { write("categoryMap", newValue) } }
    public var linkedAt: String? { get { read("linkedAt") } set { write("linkedAt", newValue) } }
    public var backfilledAt: String? { get { read("backfilledAt") } set { write("backfilledAt", newValue) } }

    /// A new link with 20 §10's three required keys. The rest are set
    /// through their properties.
    public init(metric: String, direction: HealthLinkDirection, linkedAt: String) {
        self.init(raw: ["metric": .string(metric), "direction": .string(direction.rawValue), "linkedAt": .string(linkedAt)])
    }

    /// `publish`, or 20 §10's default: off. Anything that is not `true`
    /// (a missing key, a string, a `null`) keeps the figures on the device.
    public var effectivePublish: Bool { publish ?? false }

    /// Whether the tracker is filled in from Apple Health. A link with no
    /// direction, or one this app does not know, reads nothing.
    public var reads: Bool { direction?.reads ?? false }

    /// Whether what the person logs is saved to Apple Health. A link with
    /// no direction, or one this app does not know, saves nothing.
    public var saves: Bool { direction?.saves ?? false }

    /// The activity the sessions of `category` are, for a time tracker
    /// (20 §9: sessions are saved "only for mapped categories"). nil for a
    /// category the map does not name, and for a session with none.
    ///
    /// A name is matched by its code units, as the web tells one category
    /// from another, and the first item that names it wins.
    public func activity(forCategory category: String?) -> String? {
        guard let category else { return nil }
        return categoryMap?.first { $0.category.map { JSText.utf8Equal($0, category) } ?? false }?.activity
    }

    /// The category a session read from Apple Health is put in: the first
    /// one matched to `activity`, or nil when no category is.
    public func category(forActivity activity: String) -> String? {
        categoryMap?.first { $0.activity.map { JSText.utf8Equal($0, activity) } ?? false }?.category
    }
}

public extension TrackerValue {
    /// The record's `health` object through its lens: the tracker's link to
    /// Apple Health, or nil for a tracker with none in its record (00 C-8).
    /// The same key as `healthRaw`, which hands over the object as it is.
    ///
    /// Only an object is a link. Setting nil removes the key, which is how
    /// a link is taken off (25 §9.3). A sensitive link is never written
    /// here: it lives on the device (25 §9.2), so ask
    /// `HealthGate.effectiveLink` for the link in effect.
    var health: HealthLink? {
        get { healthRaw.map(HealthLink.init(raw:)) }
        set { healthRaw = newValue?.raw }
    }
}
