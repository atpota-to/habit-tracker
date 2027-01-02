// Every lexicon enum and knownValues list (docs/ios/port/01-model.md §4.5;
// 00-conventions.md §3.2, §3.16). Raw values are the wire strings, and each
// `allCases` is its lexicon's list in order. An unknown wire string reads as
// nil through a typed getter but is never lost: it stays in the record's
// `raw` (Model/Lens/), so closed enums are safe even over `knownValues`.
//
// Two enums have a case named `none` (`GameResultMode.none`,
// `GoalChoice.none`). Comparing an OPTIONAL of either with `.none` means
// `Optional.none`: `mode == .none` is true for an absent key, not for
// `"none"`. Compare a non-optional, or spell `GameResultMode.none`.

import Foundation

/// The tracker "type", one collection each; order = `SUBSTRATE_ORDER`.
public enum Substrate: String, LexEnum { case number, time, list, dataset, game, project }

/// How a tracker is logged, an affordance over its substrate.
public enum InputMethod: String, LexEnum {
    case toggle, counter, value, rating, timer      // number (timer: retired, still legal)
    case clock                                      // time
    case note, composer, choice                     // list
    case form                                       // dataset
    case scorecard                                  // game
}

/// A record's `visibility` (01's `Visibility`; SwiftUI exports that name, C-25).
/// "A private space" is a destination (`TrackerDestination`), not a value here.
public enum TrackerVisibility: String, LexEnum { case `public`, unlisted }

public enum Engagement: String, LexEnum { case everyone, followers, following, mutuals, nobody }

/// `#goal.type` on the wire; "none" is the key's absence (`GoalChoice.none`).
public enum GoalType: String, LexEnum { case streak, reach, range, limit }

/// `GOAL_TYPES`, the UI's choices, "none" included. Not a lexicon enum.
public enum GoalChoice: String, CaseIterable, Sendable { case none, streak, reach, range, limit }

public enum GoalBasis: String, LexEnum { case value, count, field, rollup }
public enum GoalAggregation: String, LexEnum { case latest, sum, mean }

/// `REACH_AGG_FOR_INPUT`'s tokens. Not a lexicon enum.
public enum ReachAggChoice: String, CaseIterable, Sendable { case latest, sum, mean, count }

public enum GoalDirection: String, LexEnum { case increase, decrease }
public enum GoalPeriod: String, LexEnum { case day, week, month, rolling }
public enum GoalScope: String, LexEnum { case current, overall }

/// `#goal.countFrom` (P9.3, D-30; knownValues, open): absent or unknown is
/// `all`. The challenge's `#goal` carries none.
public enum GoalCountFrom: String, LexEnum { case all, start }
/// `#reached.kind` (web D-46; knownValues, open): an unknown one counts nowhere.
public enum ReachedKind: String, LexEnum { case goal, checkpoint, project }
/// A tracker's `tile` (knownValues, web D-58): how its owner has it drawn on
/// their board. The app keeps it and doesn't act on it yet (00 §8, I-159).
public enum TilePicture: String, LexEnum { case progress, week, calendar, year, figure }
/// A challenge's `winBy` (knownValues, open; web D-67): what wins one whose
/// goal is a streak; absent is `run`. The app keeps it and doesn't act on it
/// yet (00 §8, I-170).
public enum ChallengeWinBy: String, LexEnum { case run, periods }
public enum CadenceFrequency: String, LexEnum { case daily, weekly, monthly, yearly }
public enum PresetOp: String, LexEnum { case set, add }

/// A number tracker's `entry.method` (the `#entry` control).
public enum EntryControlMethod: String, LexEnum { case manual, slider, dropdown, cycle }

public enum ConnectionMetric: String, LexEnum { case count, distinct, sum }
public enum ConnectionFilterOp: String, LexEnum { case eq, neq, contains, exists, absent }
public enum FieldType: String, LexEnum { case number, text, choice, rating, duration, toggle }
public enum GameFormat: String, LexEnum { case solo, versus }

/// A game's `entryMode` (a closed enum). A dataset's is `FormEntryMode`.
public enum GameEntryMode: String, LexEnum { case generic, cricket }

/// Has a `none` case: see the file header.
public enum GameResultMode: String, LexEnum { case derived, manual, none }

public enum ScoringAggregation: String, LexEnum { case sum, last, count, mean }
public enum ScoringDirection: String, LexEnum { case high, low }
public enum GameResult: String, LexEnum { case win, loss, draw }
public enum JoinedVia: String, LexEnum { case clone, bind }

/// `distribution` is off-lexicon (the web writes it; the lexicon lists five).
public enum WidgetType: String, LexEnum { case heatmap, line, area, bar, stat, distribution }
public enum WidgetPeriod: String, LexEnum { case day, week, month, year }
public enum WidgetAggregation: String, LexEnum { case sum, mean, max, min, last, count }
public enum WidgetStat: String, LexEnum { case total, average, current, streak, best, days, rate }
/// A widget's off-lexicon `config.basis`.
public enum WidgetSourceBasis: String, LexEnum { case count, field, rollup }

public enum Hand: String, LexEnum { case right, left }
public enum ThemePreference: String, LexEnum { case system, light, dark }

/// `preferences.scheme` (not "ColorScheme": SwiftUI). Kept for the lexicon;
/// nothing shows it.
public enum PaletteScheme: String, LexEnum {
    case sky, indigo, violet, ocean, emerald, rose, amber, slate, sunset, nebula, aurora, gold
}

public enum UIStyle: String, LexEnum { case `default`, anisota }
public enum NavTab: String, LexEnum { case trackers, feed, insights, challenges, profile }
public enum QuickLogSize: String, LexEnum { case full, square }

/// A check-in schedule's `kind` (knownValues, open).
public enum ScheduleKind: String, LexEnum { case anytime, times, random, count }
/// A `count` schedule's `period` (knownValues, open).
public enum SchedulePeriod: String, LexEnum { case day, week }

/// The off-lexicon `share.trigger`.
public enum ShareTrigger: String, LexEnum { case cadence, goal, record, streak }

/// Where a new tracker goes: the public repo, the personal space or a group's
/// space. Not a lexicon value. `Codable` because it rides a route payload
/// (00 §3.14).
public enum TrackerDestination: String, CaseIterable, Sendable, Codable { case `public`, personal, group }

// MARK: - Phase 8 (ddecb23): every one a lexicon knownValues list (open)

/// `number.dimension`, a dataset or challenge `#field.dimension`,
/// `#rollup.dimension`, `#template.dimension` (not "Dimension": Foundation).
/// 07 adds its members in `Util/Measure/Units.swift`.
public enum MeasureDimension: String, LexEnum {
    case distance, elevation, length, mass, volume, temperature, speed
}

/// `preferences.units`. 07 adds its members.
public enum UnitSystem: String, LexEnum { case metric, imperial }
/// `preferences.timeFormat` (knownValues, web D-64): how clock times read. The
/// app keeps it and doesn't act on it yet (00 §8, I-163).
public enum TimeFormat: String, LexEnum { case twelveHour = "12h", twentyFourHour = "24h" }

/// A dataset `#field.visibility`: absent or unknown is public (08).
public enum FieldVisibility: String, LexEnum { case `public`, unlisted, `private` }

/// `#routeSettings.visibility`: an absent `routes` is off (09).
public enum RouteVisibility: String, LexEnum { case `public`, `private` }

/// A dataset's `entryMode` and `#template.entryMode` (knownValues). A game's
/// is `GameEntryMode`: never read one substrate's key with the other's enum.
public enum FormEntryMode: String, LexEnum { case generic, workout }

/// A dataset's `sport` and `#template.sport` (not "Sport": 09's model).
public enum SportID: String, LexEnum { case run, ride, swim, walk, hike, row }

/// `#metric.basis`.
public enum MetricBasis: String, LexEnum { case value, field, rollup, count, ratio }
/// `#metric.aggregation`.
public enum MetricAggregation: String, LexEnum { case sum, mean, max, min, latest, count }
/// `#metric.period` (not "Period": 22).
public enum MetricPeriod: String, LexEnum { case day, week, month, year, all }

/// `unitOverride`'s knownValues (number, dataset and challenge `#field`), in
/// order; 07's `UNITS` keys and case names (C-157); `°` is U+00B0. The
/// lenses keep `unitOverride` a `String?` so an unknown pin survives: read it
/// typed with `MeasureUnit(rawValue:)`. Not "Unit" (Foundation). 07 adds its
/// members.
public enum MeasureUnit: String, LexEnum {
    case km, m, cm, mm, mi, yd, ft
    case inch = "in"
    case kg, g, lb, oz, ml
    case litre = "L"
    case flOz = "fl oz"
    case celsius = "°C", fahrenheit = "°F"
    case kmh = "km/h", mph
}
