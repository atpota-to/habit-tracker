// `#milestone` (docs/ios/port/01-model.md §2.2, §4.6): a project's step.
// A step carrying `trackerUri` is linked: its completion is derived from the
// linked tracker's goal, never stored (`RecordBuilders.stripLinkedDone`).

import Foundation

/// `#milestone`.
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

    /// JS `if (m.trackerUri)`: truthiness of the raw value, so `""` is not
    /// linked and a non-string truthy value is (01 §4.3).
    public var isLinked: Bool { jsTruthy(raw["trackerUri"]) }
}
