// The smaller objects a tracker record holds (01 §2.2, §4.6): `#source`,
// `#share`, `#reminder`, and a number tracker's `#rating`, `#preset`,
// `#entry` and `#entryOption`.
//
// The `effective…` properties give the lexicon's default for a key the
// object lacks, or holds as another kind of value (01 §3.8). They are
// readings: no writer puts a default into a record. The web's own call
// sites each coerce in their own way (`Number(sh.every) || 1`,
// `!!sh.enabled`), so the port of one of those keeps that site's coercion
// over `raw` and does not go through these.

/// `source`: the tracker a record was copied from, or the challenge it was
/// cloned for. `did` and `handle` are copies of the creator's, and the
/// handle may be stale.
public struct TrackerSource: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var uri: String? { get { read("uri") } set { write("uri", newValue) } }
    public var did: String? { get { read("did") } set { write("did", newValue) } }
    public var handle: String? { get { read("handle") } set { write("handle", newValue) } }
}

/// `share`: posting a tracker's logs to the owner's own Bluesky account.
///
/// The time, game and project lexicons declare it; the web writes it on a
/// tracker of any substrate (01 §2.10). `trigger` is in no lexicon either.
public struct ShareConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var enabled: Bool? { get { read("enabled") } set { write("enabled", newValue) } }
    /// Post once per this many new logs.
    public var every: Int? { get { read("every") } set { write("every", newValue) } }
    /// Whether the post carries the figure (a total, a streak) or the
    /// tracker's name alone.
    public var includeStreak: Bool? { get { read("includeStreak") } set { write("includeStreak", newValue) } }
    /// The owner's own line, put before the post's words.
    public var message: String? { get { read("message") } set { write("message", newValue) } }
    public var trigger: ShareTrigger? { get { read("trigger") } set { write("trigger", newValue) } }

    /// `enabled`, or the lexicon's default: off.
    public var effectiveEnabled: Bool { enabled ?? false }
    /// `every`, or the lexicon's default: every log.
    public var effectiveEvery: Int { every ?? 1 }
    /// `includeStreak`, or the lexicon's default: with the figure.
    public var effectiveIncludeStreak: Bool { includeStreak ?? true }
    /// `trigger`, or `cadence`: as it logs. The trigger in effect for a
    /// tracker also depends on what that tracker can offer
    /// (shareTriggers.js#triggerFor).
    public var effectiveTrigger: ShareTrigger { trigger ?? .cadence }
}

/// An item of a tracker's `reminders`: a time of day, `HH:MM` on a 24-hour
/// local clock, and the weekdays it applies to, where 0 is Sunday (a
/// check-in's days count from Monday as 1).
///
/// These only store an intent: nothing reads or delivers them. The
/// reminders the app sends are a check-in's, not these.
public struct Reminder: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var time: String? { get { read("time") } set { write("time", newValue) } }
    public var daysOfWeek: [Int]? { get { read("daysOfWeek") } set { write("daysOfWeek", newValue) } }
    public var enabled: Bool? { get { read("enabled") } set { write("enabled", newValue) } }

    /// `enabled`, or the lexicon's default: on.
    public var effectiveEnabled: Bool { enabled ?? true }
}

/// `rating`: the bounds of a rating tracker (or of a challenge template's),
/// and a label for each step from `min` up to `max`.
public struct RatingDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var min: Int? { get { read("min") } set { write("min", newValue) } }
    public var max: Int? { get { read("max") } set { write("max", newValue) } }
    public var labels: [String]? { get { read("labels") } set { write("labels", newValue) } }
}

/// An item of a number tracker's `presets`: a quick-log button. `value` is
/// a scaled integer at the tracker's scale.
public struct Preset: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var id: String? { get { read("id") } set { write("id", newValue) } }
    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
    public var op: PresetOp? { get { read("op") } set { write("op", newValue) } }
    public var note: String? { get { read("note") } set { write("note", newValue) } }

    /// `op`, or the lexicon's default: set the day's value.
    public var effectiveOp: PresetOp { op ?? .set }
}

/// A number tracker's `entry` (`TrackerValue.entryConfig`): how it is
/// logged. `min` and `max` are guardrails on a day's value, `options` the
/// choices of a dropdown or a cycle, and `step` the slider's increment,
/// all scaled integers. The create flow also keeps a counter's step in
/// `step` (trackerDraft.js#buildFields); a counter's scale is 0, so there
/// it is a plain count.
public struct EntryConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var method: EntryControlMethod? { get { read("method") } set { write("method", newValue) } }
    public var min: Int? { get { read("min") } set { write("min", newValue) } }
    public var max: Int? { get { read("max") } set { write("max", newValue) } }
    public var step: Int? { get { read("step") } set { write("step", newValue) } }
    public var options: [EntryOption]? { get { read("options") } set { write("options", newValue) } }

    /// `method`, or the lexicon's default: a number field.
    public var effectiveMethod: EntryControlMethod { method ?? .manual }
}

/// An item of `entry.options`. `value` is a scaled integer.
public struct EntryOption: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
}
