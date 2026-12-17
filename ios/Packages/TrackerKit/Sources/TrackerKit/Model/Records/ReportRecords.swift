// Boards and their charts (docs/ios/port/01-model.md §2.6, §4.7): personal
// report records the consumer ignores. A widget's `type: distribution` and
// its config's `basis` and `fieldKey` are off-lexicon (§2.10).

import Foundation

/// `to.atpota.tracker.dashboard`: a title and an ordered list of widget
/// AT-URIs.
public struct DashboardValue: LexiconRecord {
    public static let collection = TrackerCollection.dashboard
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var title: String { get { read("title") ?? "" } set { write("title", newValue) } }
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    public var widgets: [String]? { get { read("widgets") } set { write("widgets", newValue) } }
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var archivedAt: String? { get { read("archivedAt") } set { write("archivedAt", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `to.atpota.tracker.dashboard.widget`: one chart, backlinking its board
/// and the tracker it charts.
public struct DashboardWidgetValue: LexiconRecord {
    public static let collection = TrackerCollection.dashboardWidget
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var dashboard: String? { get { read("dashboard") } set { write("dashboard", newValue) } }
    public var tracker: String? { get { read("tracker") } set { write("tracker", newValue) } }
    public var type: WidgetType? { get { read("type") } set { write("type", newValue) } }
    public var title: String? { get { read("title") } set { write("title", newValue) } }
    public var config: WidgetConfig? { get { read("config") } set { write("config", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// A widget's `#config`, plus the off-lexicon `basis` and `fieldKey`
/// (`utils/charts.js#widgetConfig`, a dataset's chart).
public struct WidgetConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var rangeDays: Int? { get { read("rangeDays") } set { write("rangeDays", newValue) } }
    public var period: WidgetPeriod? { get { read("period") } set { write("period", newValue) } }
    public var aggregation: WidgetAggregation? { get { read("aggregation") } set { write("aggregation", newValue) } }
    public var stat: WidgetStat? { get { read("stat") } set { write("stat", newValue) } }
    public var showGoal: Bool? { get { read("showGoal") } set { write("showGoal", newValue) } }
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    /// Off-lexicon (§2.10).
    public var basis: WidgetSourceBasis? { get { read("basis") } set { write("basis", newValue) } }
    /// Off-lexicon (§2.10): the column's or total's key.
    public var fieldKey: String? { get { read("fieldKey") } set { write("fieldKey", newValue) } }
}
