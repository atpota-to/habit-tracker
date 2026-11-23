// The report records (01 §2.6, §4.7): a board (`dashboard`) and the charts
// on it (`dashboard.widget`). Personal records: the consumer ignores both.

/// `to.atpota.tracker.dashboard`: a board. `widgets` is the URIs of its
/// charts, in display order.
public struct DashboardValue: LexiconRecord {
    public static let collection = TrackerCollection.dashboard

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The title, or `""` for a record without one.
    public var title: String { get { read("title") ?? "" } set { write("title", newValue) } }
    /// The record's `description`.
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    public var widgets: [String]? { get { read("widgets") } set { write("widgets", newValue) } }
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var archivedAt: String? { get { read("archivedAt") } set { write("archivedAt", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }

    /// `visibility`, or the lexicon's default: off the profile.
    public var effectiveVisibility: TrackerVisibility { visibility ?? .unlisted }

    /// JS `!!value.archivedAt`.
    public var isArchived: Bool { jsTruthy(raw["archivedAt"]) }
}

/// `to.atpota.tracker.dashboard.widget`: one chart or figure. `dashboard`
/// is the URI of the board it is on, and `tracker` of the tracker it
/// draws. `type` reads `distribution` too, which the charts editor writes
/// and the lexicon does not list (01 §2.10).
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

/// A chart's `config` (`#config`). Which keys a chart has goes by its type
/// (charts.js#widgetConfig).
///
/// `rangeDays` is how far back it draws: 0, or no key, is all of it.
/// `period` and `aggregation` are a bar chart's bucket and how a bucket is
/// reduced, `stat` is what a figure shows, and `showGoal` draws the
/// tracker's goal on a line, area or bar chart.
///
/// `basis` and `fieldKey` are in no lexicon: for a chart of a dataset they
/// say what is drawn, its rows or one field or rollup, named by `fieldKey`
/// (01 §2.10).
public struct WidgetConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var rangeDays: Int? { get { read("rangeDays") } set { write("rangeDays", newValue) } }
    public var period: WidgetPeriod? { get { read("period") } set { write("period", newValue) } }
    public var aggregation: WidgetAggregation? { get { read("aggregation") } set { write("aggregation", newValue) } }
    public var stat: WidgetStat? { get { read("stat") } set { write("stat", newValue) } }
    public var showGoal: Bool? { get { read("showGoal") } set { write("showGoal", newValue) } }
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    public var basis: WidgetSourceBasis? { get { read("basis") } set { write("basis", newValue) } }
    public var fieldKey: String? { get { read("fieldKey") } set { write("fieldKey", newValue) } }
}
