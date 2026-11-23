// The string enums of the lexicons (01 §4.5). A case's raw value is the
// string on the wire.
//
// Each enum lists the values this app knows. A record may hold another: a
// newer client's, a hand edit, a typo. Such a value reads as nil through a
// typed getter and stays in the record until a setter writes over that key
// (`LexEnum`), which is how the JS treats a string none of its switches
// names. So a closed enum here loses nothing.
//
// The values and their order are the lexicons' own (`lexicons/*.json`), and
// `EnumsTests` reads them from those files. A few enums mirror something
// the web's code has and no lexicon declares; each says so, and is checked
// against the web's own constant.
//
// Two enums have a case named `none`: `GameResultMode` and `GoalChoice`.
// Compared with an Optional, `.none` means "no value", not that case:
// `tracker.resultMode == .none` is true for a record with no `resultMode`
// and false for one that says `"none"`. Compare a value that is not
// optional, or spell the type: `GameResultMode.none` (00 §6.4 pitfall 2).

// MARK: - Trackers

/// The six kinds of tracker, in `SUBSTRATE_ORDER` (`TRACKER_SUBSTRATES`).
/// Each has a collection of its own (`Substrate.collection`).
///
/// A tracker in memory carries it and its record does not: it is the
/// collection the record was read from. An entry names it in `trackerKind`,
/// a challenge in `substrate`, a participant in `trackerKind` (01 §3.2).
/// The entry lexicon lists five of the six (a project has no entries), and
/// the two challenge lexicons another five (no `game`, 01 §2.11).
public enum Substrate: String, LexEnum {
    case number, time, list, dataset, game, project
}

/// A tracker's `inputMethod`: how an entry is put in. The cases run in
/// substrate order, each substrate's in its lexicon's order.
///
/// Number has `toggle`, `counter`, `value`, `rating` and `timer`. `timer` is
/// retired: `INPUT_METHODS.number` leaves it out and nothing offers it, but
/// the lexicon still takes it and an old record may hold it. Time has
/// `clock`, list `note`, `composer` and `choice`, dataset `form`, game
/// `scorecard`. A project has none.
///
/// One enum for all of them: a challenge's template names any of them in
/// one field, and the web reads `inputMethod` without asking the substrate.
/// So a list tracker that says `value` (a clone of a challenge with no
/// template writes that, 01 §2.11) reads as `.value`, as it reads `'value'`
/// on the web.
public enum InputMethod: String, LexEnum {
    case toggle, counter, value, rating, timer
    case clock
    case note, composer, choice
    case form
    case scorecard
}

/// `visibility`: whether this app's broadcast surfaces (the global feed, a
/// public profile) show a record. A flag for those surfaces and no more:
/// anyone can read every record of a public repo.
///
/// Named `TrackerVisibility` because SwiftUI exports a `Visibility` (00
/// C-25).
public enum TrackerVisibility: String, LexEnum {
    case `public`, unlisted
}

/// `engagement`: who may like and reply. Advisory, like `visibility`: each
/// viewer's app applies it (docs/MODERATION.md).
public enum Engagement: String, LexEnum {
    case everyone, followers, following, mutuals, nobody
}

// MARK: - Goals

/// `goal.type` as a record holds it. A tracker with no goal has no `type`,
/// or no `goal`: `none` is never written (`GoalChoice`).
public enum GoalType: String, LexEnum {
    case streak, reach, range, limit
}

/// `GOAL_TYPES` (constants/kinds.js): the goals a form offers, where "no
/// goal" is a choice like the others. Not a wire value: a record says
/// `none` by having no goal type.
///
/// `GoalChoice.none` is a case; see the note on `none` at the top.
public enum GoalChoice: String, CaseIterable, Sendable {
    case none, streak, reach, range, limit
}

/// `goal.basis`: what the goal measures. An entry's value, the number of
/// entries, or a dataset's field or rollup (named by `goal.key`).
public enum GoalBasis: String, LexEnum {
    case value, count, field, rollup
}

/// `goal.aggregation`, for a reach goal: the latest value (a target), the
/// sum (a total) or the mean (an average).
public enum GoalAggregation: String, LexEnum {
    case latest, sum, mean
}

/// The tokens of `REACH_AGG_FOR_INPUT` (constants/kinds.js): the ways a
/// reach goal can add up for a kind of tracker. `count` is not a
/// `goal.aggregation`: a list or a game counts its entries (`basis: count`)
/// and offers no choice.
public enum ReachAggChoice: String, CaseIterable, Sendable {
    case latest, sum, mean, count
}

/// `goal.direction`, for reach and limit.
public enum GoalDirection: String, LexEnum {
    case increase, decrease
}

/// `goal.period`: the bucket a reach goal on a mean averages over.
public enum GoalPeriod: String, LexEnum {
    case day, week, month, rolling
}

/// `goal.scope`, for a reach goal on a mean: the latest bucket, or all
/// time.
public enum GoalScope: String, LexEnum {
    case current, overall
}

/// `cadence.frequency`: the period a streak or a limit counts in.
public enum CadenceFrequency: String, LexEnum {
    case daily, weekly, monthly, yearly
}

// MARK: - Number trackers

/// `preset.op`: whether a quick-log button sets the day's value or adds to
/// it.
public enum PresetOp: String, LexEnum {
    case set, add
}

/// `entry.method`: the control a number tracker is logged with.
public enum EntryControlMethod: String, LexEnum {
    case manual, slider, dropdown, cycle
}

/// `connection.metric`: how another collection's records become a day's
/// number. One per record, the values of a field not seen before, or the
/// sum of a field.
public enum ConnectionMetric: String, LexEnum {
    case count, distinct, sum
}

/// `connectionFilter.op`.
public enum ConnectionFilterOp: String, LexEnum {
    case eq, neq, contains, exists, absent
}

// MARK: - Datasets and games

/// `field.type`: the type of a dataset's column, of a game's round column,
/// or of a challenge template's.
public enum FieldType: String, LexEnum {
    case number, text, choice, rating, duration, toggle
}

/// A game's `format`.
public enum GameFormat: String, LexEnum {
    case solo, versus
}

/// A game's `entryMode`: a plain scorecard, or darts Cricket.
public enum GameEntryMode: String, LexEnum {
    case generic, cricket
}

/// A game's `resultMode`: where a match's result comes from.
///
/// `GameResultMode.none` is a case; see the note on `none` at the top.
public enum GameResultMode: String, LexEnum {
    case derived, manual, none
}

/// `scoring.aggregation`: how a match's rounds become its total.
public enum ScoringAggregation: String, LexEnum {
    case sum, last, count, mean
}

/// `scoring.direction`: whether the higher total wins or the lower.
public enum ScoringDirection: String, LexEnum {
    case high, low
}

/// A match's `result`, on its entry. A match still in play has none.
public enum GameResult: String, LexEnum {
    case win, loss, draw
}

// MARK: - Challenges

/// A participant's `joinedVia`: with a tracker cloned from the challenge's
/// template, or with one they already had.
public enum JoinedVia: String, LexEnum {
    case clone, bind
}

// MARK: - Boards

/// A chart's `type`. `distribution` is in no lexicon: the charts editor
/// writes it for the split of a list or a time tracker (01 §2.10).
public enum WidgetType: String, LexEnum {
    case heatmap, line, area, bar, stat, distribution
}

/// `config.period`: a bar chart's bucket.
public enum WidgetPeriod: String, LexEnum {
    case day, week, month, year
}

/// `config.aggregation`: how a bar chart reduces a bucket.
public enum WidgetAggregation: String, LexEnum {
    case sum, mean, max, min, last, count
}

/// `config.stat`: what a figure shows.
public enum WidgetStat: String, LexEnum {
    case total, average, current, streak, best, days, rate
}

/// `config.basis`, which no lexicon declares: what a chart of a dataset
/// draws (utils/charts.js#widgetConfig). `count` is its rows; `field` and
/// `rollup` name one in `config.fieldKey`.
public enum WidgetSourceBasis: String, LexEnum {
    case count, field, rollup
}

// MARK: - Preferences

/// `preferences.hand`. Kept for the lexicon: nothing in the UI reads it
/// (D-12).
public enum Hand: String, LexEnum {
    case right, left
}

/// `preferences.theme`.
public enum ThemePreference: String, LexEnum {
    case system, light, dark
}

/// `preferences.scheme`. Kept for the lexicon: nothing in the UI reads it
/// (D-12). Not named `ColorScheme`, which is SwiftUI's.
public enum PaletteScheme: String, LexEnum {
    case sky, indigo, violet, ocean, emerald, rose, amber, slate, sunset, nebula, aurora, gold
}

/// `preferences.uiStyle`. Kept for the lexicon: nothing in the UI reads it
/// (D-12).
public enum UIStyle: String, LexEnum {
    case `default`, anisota
}

/// An item of `preferences.navOrder`. Kept for the lexicon: nothing in the
/// UI reads it (D-12).
public enum NavTab: String, LexEnum {
    case trackers, feed, insights, challenges, profile
}

/// The `size` of a tracker in `preferences.quickLog`.
public enum QuickLogSize: String, LexEnum {
    case full, square
}

// MARK: - Check-ins

/// A check-in's `schedule.kind`. The lexicon's list is open
/// (`knownValues`): a kind this app does not know stays in the record and
/// reads as `anytime` (01 §2.7).
public enum ScheduleKind: String, LexEnum {
    case anytime, times, random, count
}

/// `schedule.period`, for a `count` schedule. Open like `ScheduleKind`: one
/// this app does not know reads as `day`.
public enum SchedulePeriod: String, LexEnum {
    case day, week
}

// MARK: - Sharing and spaces

/// `share.trigger`, which no lexicon declares: what makes a tracker post to
/// Bluesky (utils/shareTriggers.js, 01 §2.10). A share config with none
/// posts on `cadence`.
public enum ShareTrigger: String, LexEnum {
    case cadence, goal, record, streak
}

/// `DESTINATION` (constants/spaces.js): where a new tracker goes. The
/// public repo, the account's own private space, or a group's space. Not a
/// wire value. `Codable` because a route carries one (00 §3.14).
public enum TrackerDestination: String, CaseIterable, Sendable, Codable {
    case `public`, personal, group
}
