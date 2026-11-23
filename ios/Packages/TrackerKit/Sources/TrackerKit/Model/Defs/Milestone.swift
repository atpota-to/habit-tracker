// `#milestone` (01 §2.2, §4.6): one step of a project, or of a challenge
// template's project.

/// An item of a project's `milestones`.
///
/// A step is manual or linked. A manual one keeps its completion in `done`
/// and `doneAt`. A linked one names a tracker in `trackerUri` and stores
/// neither: it is done when that tracker's goal is met, worked out at
/// each reading and never stored (01 §0 fact 9). Every project update
/// takes `done` and `doneAt` off a linked step (`stripLinkedDone`).
///
/// `id` is a client-made id that survives a reorder. `dueDate` and
/// `doneAt` are datetime strings.
public struct Milestone: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var id: String? { get { read("id") } set { write("id", newValue) } }
    public var title: String? { get { read("title") } set { write("title", newValue) } }
    public var done: Bool? { get { read("done") } set { write("done", newValue) } }
    public var trackerUri: String? { get { read("trackerUri") } set { write("trackerUri", newValue) } }
    public var weight: Int? { get { read("weight") } set { write("weight", newValue) } }
    public var dueDate: String? { get { read("dueDate") } set { write("dueDate", newValue) } }
    public var doneAt: String? { get { read("doneAt") } set { write("doneAt", newValue) } }
    public var order: Int? { get { read("order") } set { write("order", newValue) } }

    /// JS `if (m.trackerUri)`: whether the step is a linked one. It goes
    /// by truthiness, so an empty `trackerUri` is a manual step, and one
    /// that is not a string but is truthy is a linked one.
    public var isLinked: Bool { jsTruthy(raw["trackerUri"]) }

    /// `weight`, or the lexicon's default, 1. The two `projectPercent`s
    /// weigh a step in their own ways (a weight of 0 counts as 1 in both,
    /// 01 §3.9), so they read `raw` and not this.
    public var effectiveWeight: Int { weight ?? 1 }
}
