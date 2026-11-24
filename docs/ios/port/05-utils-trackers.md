# iOS port spec 05: utils-trackers (trackers, home, board, forms, connections, first run)

Scope of this file, every one read in full:

- `src/utils/`: `trackers.js`, `trackerDraft.js`, `trackerForm.js`,
  `trackerSettings.js`, `trackerPage.js`, `trackerPageLog.js`,
  `ownRecords.js` (new since 80b1978, section 2.36),
  `trackerGlyph.js`, `spec.js`, `presetShape.js`, `homeModel.js`,
  `homeLetGo.js`, `boardGroups.js`, `boardTiles.js`, `charts.js`,
  `dashboard.js`, `kept.js`, `oneTap.js`, `quicklog.js`, `entryActions.js`,
  `guardrails.js`, `connection.js`, `connectionForm.js`, `exportData.js`,
  `folders.js`, `images.js`, `emojiSearch.js`, `firstRun.js`,
  `firstRunIdeas.js`, `firstRunProfile.js`, `onboarding.js`,
  `landingModel.js`, `landingSample.js`, `youSettings.js`,
  `youNotifications.js`, `agentInstructions.js`, `device.js`, `geom.js`,
  `haptics.js`, `mobileAutofocus.js`.
- `src/constants/onboardingPresets.js` (the full preset catalogue, section 2.33)
  and `src/constants/emojis.js` (summarised, section 2.26).
- The benches that assert them: `scripts/check-tracker-form.mjs`,
  `scripts/check-trackers.mjs`, `scripts/check-connection.mjs`,
  `scripts/check-welcome.mjs`, `scripts/check-you.mjs`,
  `scripts/check-glyphs.mjs`, `scripts/check-home.mjs`, and the in-scope groups
  of `check-tracker-models.mjs` (project and kept, trackers and folders,
  tracker settings, spec, tracker draft, entry actions, charts),
  `check-social-models.mjs` (connection preview, onboarding, presetShape,
  ownRecordsState),
  `check-journalboard.mjs` (dashboards, delete with photos),
  `check-timeprojgame.mjs` (project CSV), `check-friends.mjs`
  (notificationTitle), `check-preview-social.mjs` (rankLine,
  remoteReadFailure),
  `check-sharing.mjs` (widgetTile figure), `check-spaces.mjs` (goalRowWords).

Target: `ios/Packages/TrackerKit` (SwiftPM, Swift 6 language mode, strict
concurrency, builds and tests on Linux with Foundation / FoundationNetworking /
Observation only). **Everything in this file belongs in TrackerKit except**:
the image downscale of `images.js#prepareImage` (ImageIO/UIKit, app target),
the haptics engine (`haptics.js`, UIKit `UIFeedbackGenerator`, app target),
`device.js`/`geom.js` (UIKit trait queries and `UIAccessibility`, app target)
and `mobileAutofocus.js` (a DOM workaround with no iOS counterpart; dropped,
its behaviour rules kept as a view convention, section 2.35).
The browser download half of `exportData.js` (`downloadFile`) becomes a
`ShareLink`/`fileExporter` in the app; the document builders stay in
TrackerKit.

This spec builds on:

- `01-model.md`: `JSONValue`, `JSONObject`, the lenses (`TrackerValue`,
  `EntryValue`, `Goal`, `Cadence`, `ConnectionConfig`, `ConnectionFilter`,
  `FieldDef`, `RollupDef`, `Milestone`, `ScoringRule`, `RatingDef`,
  `Preset`, `EntryConfig`, `FolderValue`, `DashboardValue`,
  `DashboardWidgetValue`, `WidgetConfig`, `QuickLogLayout`,
  `QuickLogItem`, `QuickLogTrackerItem`, `QuickLogFolderItem`,
  `CheckinsValue`, `CheckinDef`, `CheckinOccurrenceValue`), the envelopes
  (`TrackerRef`, `RecordRef<V>`, `EntryRef`, `FolderRef`, ...), `RecordPatch`,
  the enums (`Substrate`, `InputMethod`, `GoalType`, ...), `Kinds`
  (`SUBSTRATE_META`, `INPUT_METHODS`, `INPUT_METHOD_META`, `PRESET_CATALOG`,
  `substrateOf`, `isConnectable`, ...), `Scale` (`toStored`, `fromStored`,
  `formatStored`), `jsRound`, `jsNumberString`, `jsToFixed`,
  `jsLocaleCompare`, `stableSorted(by:)`, `SpaceURI` (`isSpaceUri`,
  `sameRepo`, `parseSpaceUri`, `shortSpaceLabel`), `TID`/`generateRkey`,
  `TRACKER_COLLECTIONS`, `NS`.
- `04-utils-core.md`: `JSCalendar` (JS local time, section 2.0.1 there),
  `Dates` (`dayKey`, `parseDayKey`, `weekWindow`, `dayName`, `weekdayName`,
  `shortDate`, `hhmm`, `isoToDate`, `dateToIso`, `plusDays`), `Format`
  (`formatNum`, `formatReading`), `Duration` (`formatDurationPadded`,
  `formatDuration`), `Readings` (`fmtReal`, `fmtShort`, `figureFor`,
  `trackerReading`, `weekNumberFigures`), `Metrics` (`valuesByDate`,
  `todayValueScaled`, `habitStreak`, `habitPeriod`, `habitTarget`,
  `successCount`, `loggedPeriodCount`, `PERIOD_LABEL`), `Goals`
  (`deriveGoalStatus`), `GoalText` (`goalLine`, `goalClause`), `Analytics`
  (`series`, `buckets`, `calendarCells`, `dailyItemCounts`,
  `dailyDurationTotals`, `durationByCategory`, `distributionByChoice`,
  `fieldSeries`, `rollupSeries`, `localKey`, `maxValue`, `withinRange`,
  `gameSessionTotal`), `Dataset` (`serializeFields`, `serializeRollups`,
  `fieldsToRows`, `rollupsToRows`, `numericFieldKeys`, `isValidExpr`,
  `slug`, `NUMERIC_FIELD_TYPES`, `lastSession`, `namingField`,
  `fieldDisplay`), `Project` (`resolveMilestones`, `stepsInOrder`,
  `projectSteps`), `Game` (`liveMatchRkey`, `matchReading`, `matchWho`,
  `matchRecord`, `recordLine`), `Cricket` (`cricketState`), `Checkin`
  (all of `checkin.js`), `CheckinFlow` (`questionFor`, `cardKindFor`),
  `Reminders` (`reminderEligibility`), `Labels` (`LABEL_IDS`, `labelOf`,
  `labelName`), `Leveling` (`BADGES`, `TITLES`, `XP`), `LevelText`
  (`levelWords`), `GamePresets` (`toDraftRoundFields`).
- `03-services.md`: `RichText.utf8Len`, `DidResolver.resolvePdsEndpoint`,
  `ConnectionService` (the reads behind the previews),
  `Engagement` (`ENGAGEMENT_OPTIONS`, `engagementLabel`) and
  `Notifications.clockFor`.
- `11-screens-home-checkin.md`, `12-screens-trackers.md`,
  `13-screens-social-you.md`: they already name the TrackerKit types this file
  defines (`HomeModel`, `TrackerPageLog`, `BoardTiles`, `TrackerForm`,
  `YouSettings`, ...). The file table in section 3.1 keeps those names.

Every expected value quoted in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22 (default locale `en-US`), unless a row says
`TZ=UTC` (the `check-trackers.mjs` fixture) or `en-GB` (the check-welcome and
check-you child processes).

---

## 0. The twenty-one facts a builder must not get wrong

1. **`buildFields(draft)` is the one producer of tracker record fields.** New
   tracker, the first run (`firstRun.seedItemsFor`, `onboarding.seedItemsFor`
   via `presetFields`) and the settings patch (`settingsPatch` diffs two
   `buildFields` outputs) all go through it. Its output is a raw JSON object
   whose **key presence** matters (an absent `visibility` lets
   `createTracker` stamp the account default, D-6). Port it as a function
   returning `JSONObject`, never a synthesized `Codable` struct.
2. **A draft is not a record.** `TrackerDraft.config` holds the editors'
   shapes: real-valued *strings* for quick picks (`'5'`), editor rows with
   `id`s for fields/rollups/milestones, an unscaled `step`, `polarity` (never
   stored). Figures become scaled integers only inside `buildFields`; the
   goal is the exception (it is held already scaled, in its stored shape).
3. **Two different `clamp6`.** `trackerDraft.js`:
   `Math.max(0, Math.min(6, Number(n) || 0))` (no truncation: `'1.5'` → `1.5`).
   `trackerForm.js` and `onboardingPresets.js`:
   `Math.max(0, Math.min(6, Math.trunc(Number(n) || 0)))`. Swift keeps scale an
   `Int` everywhere and truncates; note the one divergence (a fractional
   string scale reaching `trackerDraft.buildFields`, which no editor produces;
   open question 1).
4. **The sum-goal rule.** For a number tracker whose goal is
   `reach` + `aggregation: 'sum'`, a typed amount and a quick pick **add** to
   the day (`op: 'add'`); anything else **sets** the day. History's Edit always
   sets. `amountPlan`, `numberWrite`, `presetWrite` and `mainAction`'s aria
   words all apply it. A check-in's amount card writes the day's total
   instead (04 section 2.2.4; the owner's call of 2026-10-20, recorded in
   `trackerPageLog.js`'s header at HEAD).
5. **`goalScopeOf(goal)`** is the single answer to "over which period does a
   reach figure count": a `latest` reach (or no aggregation) is `'day'` only
   when `latestPerDay` (it climbs, `direction !== 'decrease'`, and
   `cadence.frequency === 'daily'` or `period === 'day'`), else `null`; a
   `sum`/`mean` reach is its `period` only when `scope === 'current'` and the
   period is `day|week|month`, else `null` (all time). The head, tile, row
   and log sheet all read it, so they never disagree with
   `deriveGoalStatus`.
6. **A decreasing latest target is a reading, never per day.** "Weight down
   to 70 kg" with a daily cadence still reads the last weigh-in (71.8), never
   today's 0 (check-trackers "one figure everywhere").
7. **Glyph order is fixed:** emoji → a word in the name (ten regexes in a fixed
   order) → the plug (number + connection) → input method → the caller's card
   kind → substrate → `'amount'`. Lookups use own properties only
   (`'toString'` as an input method is not an answer). The two name regexes
   use **lookbehind** and JS **ASCII** `\b`/`\w`; match all ten by hand,
   with `NamePattern` (in `TrackerGlyph.swift`), which reads a pattern's own
   source and has nothing of ICU or Foundation in it, so one platform's
   tests vouch for the others (do not use `NSRegularExpression`, whose
   `\b`, `\w`, `\s` and `(?i)` are not the JS's, nor Swift `Regex`
   lookbehind, which varies by toolchain), against the name lowered in
   ASCII (section 2.7.1), and test the name and emoji vectors of
   section 5.7.
8. **Emoji parts:** iterate Unicode **scalars** (JS `Array.from` = code
   points, not grapheme clusters), drop U+FE0E, U+FE0F, U+1F3FB...U+1F3FF,
   U+20E3 and U+E0020...U+E007F, treat U+200D as a joiner; a second
   un-joined emoji ends the first.
9. **Graphemes vs code points vs UTF-16.** `trackerDraft.clampText` counts
   **grapheme clusters** (`Intl.Segmenter`) and **UTF-8 bytes**; Swift
   `JSText.graphemes` (00 §3.10; not `Character` iteration, which splits stacked consonants in Khmer, Burmese and twelve more scripts) and `String.utf8.count` match. `firstRunIdeas.customName`
   and `dashboard.boardNameError` count **code points** (`Array.from`, `[...n]`):
   use `unicodeScalars.count`. `String#slice` (`tileModel`'s 140-char quote,
   `connection.previewValue`'s 40, `fieldChoices`' 24, `youSettings.shortDid`,
   `actorInitials`) counts **UTF-16 code units**: use `jsSlice` from 01.
10. **Local days.** Every `new Date('YYYY-MM-DDT00:00:00')` /
    `T12:00:00` (no zone) is **local** time; every `new Date(y, m, d)` is
    local; `.toISOString()` is UTC. Use `JSCalendar` (04, section 2.0.1). A
    raw string date compare (`d < from`) is plain ASCII on `YYYY-MM-DD`.
11. **`buildFields` holds every list to the lexicon limits** (categories and
    choices: trimmed, unique, at most 64, each at most 40 graphemes and 80
    UTF-8 bytes; rating labels at most 16, each at most 20 graphemes and 40
    bytes; milestone titles at most 200 graphemes and 400 bytes, blank →
    `'Milestone'`). A record the PDS refuses is dropped from the outbox for
    good, so these are not cosmetic.
12. **A linked milestone never carries `done`.** `serializeMilestones`,
    `mergeMilestones` and `foreignCopy` all enforce it.
13. **Settings never rewrite what the user did not change.** `settingsPatch`
    diffs `buildFields(initial)` against `buildFields(draft)` with
    `stable()` (sorted keys, `undefined` keys dropped), skips `goal`,
    `visibility`, `engagement`, `connection`, `milestones`, `startDate`, holds
    locked keys to the stored record, never clears a name, and merges the
    counter `step` into the stored `entry` so the guardrails beside it
    survive. A removed key is JS `undefined` (Swift `RecordPatch` removal).
14. **`withLetGo` is for ranking only.** It marks let-go occurrences finished
    (stand-in records for never-started ones); streaks always read the real
    records (`homeCheckins` passes the raw `records` to `checkinStreak`).
15. **`homeCheckins` ranks with `checkin.rankCheckins`, then `describe`
    filters:** the hero is the first *actionable* described check-in; with
    none, `upcoming` is the first in state `'upcoming'`.
16. **Comparators that subtract `Infinity`.** `checkinGroups` sorts active
    groups by `next.rank ?? 9`, then `next.at.getTime() ?? Infinity`; two
    `Infinity` keys give `NaN`, which JS `||` treats as falsy, so the sort
    falls through to the index. Swift must treat nil == nil as equal and fall
    through. Same for `pickChallenge` (`endOf` = `Infinity` when no end date).
17. **`deriveEntries` (connections) buckets by the device's local day**
    (`recordLocalDate` builds `YYYY-MM-DD` from local fields), `distinct`
    computes first-seen over **every** record read before cutting to the
    `since` window, values are keyed by their **text** (`String(v)`, objects
    by `JSON.stringify`), arrays count element-wise, and `toStored` scales the
    per-day figure.
18. **`parseSpec` runs the duration rewrite on every goal**, whatever the
    substrate: `reach 5 m` on a number tracker reads 300, `reach 2.5 h` reads
    `2.18000` → the real 2.18, stored `toStored(2.18, scale)` (2 at scale 0,
    22 at scale 1, 218 at scale 2), `range 7-9 h` reads max 32400. Reproduce the three
    regexes exactly (section 2.8.4); do not "fix" them.
19. **Words are part of the contract.** Every string in this scope is spec
    §7 copy (no em dashes, sentence case, "Off your profile", "A private
    space", `’` U+2019 in "can’t"/"there’s"/"Friends’" where the JS has it
    and ASCII `'` where the JS has it). Copy them byte for byte from the JS;
    section 5 pins most of them.
20. **Nothing here reads the clock except where JS defaults `now = new Date()`
    or calls a helper that does (`metrics.todayValueScaled`,
    `exportTrackerJson`, `onboardingPresets.buildPresetFields`,
    `analytics.buckets` inside `trackerSettings.goalPeriods`, and
    `connectionForm`'s private `rowId()`, which stamps condition-row ids
    with `Date.now()`; `landingMoment` falls back to the real clock only for
    an invalid `now`).** Swift takes
    `now: Date` (and the calendar/time zone through `JSCalendar`) everywhere,
    with a `Date()` default where the JS has one.
21. **A failed load is never read as none or gone** (architecture rule 9).
    One of your own records the store does not hold is `wait`, `offline`,
    `failed` or `gone` by `trackerPage.missingState` (section 2.5.8), and
    only `gone` (a whole load this session came back without it) may say
    it is not there; your own social lists (challenges joined, follows,
    blocks) are `known` only by `ownRecords.ownRecordsState` (section 2.36).
    Someone else's record whose read threw is `missing` only when something
    answered no (`remoteReadFailure`); a read nothing answered is `failed`
    (Try again).

---

## 1. Inventory

One line each: name, signature, purpose. "pure" unless noted. `t` = a store
tracker `{ substrate, uri, rkey, space?, value }`; `e` = an entry
`{ uri?, rkey, value }`; `d` = a `trackerDraft` draft; `now` a Date.

### 1.1 `trackers.js` (the Trackers list's folder grouping)

| Export | Signature | Purpose |
|---|---|---|
| `isSpaceDescriptor` | `(folder) → bool` | a folder with `space` or a space-form `uri` is a group space's name record, not a folder |
| `trackerFolders` | `(folders) → folder[]` | descriptors and empty folders dropped |
| `groupTracks` | `(trackers, folders, folderUri = null) → [{ key, name, tracks }]` | live trackers cut into folder groups, the rest as `ungrouped` |
| `archivedTracks` | `(trackers) → tracker[]` | archived ones, newest `archivedAt` first |
| `matchesQuery` | `(tracker, query) → bool` | every whitespace word of the query is in `name + ' ' + description`, lower-cased |
| `folderWords` | `(folders) → [{ id, label }]` | the folder filter's words: `All`, then each folder; `[]` with none |

### 1.2 `trackerDraft.js` (the draft and THE field producer)

| Export | Signature | Purpose |
|---|---|---|
| `EMPTY_DRAFT` | const | the blank draft (section 2.2.1) |
| `emptyPreset` | `(id = generateRkey()) → { id, label: '', value: '', op: 'set' }` | a blank quick-pick row |
| `deserializePresets` | `(presets, scale = 0) → row[]` | stored scaled presets → editor rows of real strings |
| `serializePresets` | `(rows, scale = 0) → preset[] \| undefined` | rows → stored presets; rows without a finite figure dropped |
| `graphemesOf` | `(s) → string[]` | grapheme clusters |
| `clampText` | `(s, maxGraphemes, maxBytes = Infinity) → string` | cut on a grapheme boundary by count AND UTF-8 bytes |
| `MAX_RATING_LABELS`, `RATING_LABEL_MAX_GRAPHEMES`, `RATING_LABEL_MAX_BYTES` | `16`, `20`, `40` | rating label limits |
| `cleanRating` | `(rating) → { min, max, labels? } \| undefined` | floor min/max, `max >= min`, labels kept when any is set |
| `serializeMilestones` | `(rows) → milestone[]` | draft steps → `#milestone[]` (`done: false` manual, never on linked) |
| `MAX_CATEGORIES`, `CATEGORY_MAX_CHARS`, `CATEGORY_MAX_BYTES` | `64`, `40`, `80` | category/choice limits |
| `clampCategory` | `(s) → string` | `clampText(s, 40, 80)` |
| `addCategory` | `(list, text) → string[] \| null` | the next list, or null (blank, duplicate, full) |
| `cleanCategories` | `(list) → string[]` | trimmed, clamped, unique, non-blank, at most 64 |
| `cleanChoices` | `= cleanCategories` | same function object |
| `buildFields` | `(draft, { now = new Date() }) → JSONObject` | THE producer of `createTracker` fields |
| `blockerFor` | `(d) → string` | what stops Create ('' when nothing) |
| `withDefaultGoal` | `(d) → d` | a yes/no with no goal gets a daily streak (or a daily limit of 0 for `polarity: 'bad'`) |
| `NOTE_PRESET` | const | `list · note` catalogue tile New tracker carries itself |
| `OPTION_GROUPS` | const `[{ name, options: [{ id, name, sub, preset }] }]` | the kinds grouped by substrate |
| `optionForPreset` | `(presetId) → option \| null` | the option whose preset is chosen |
| `presetFor` | `(substrate, inputMethod) → preset \| null` | the preset for a pair, else the substrate's first |
| `applyPreset` | `(d, p) → d` | re-seed config from `p.defaults`, drop goal/connection, keep typed fields |
| `pickPreset` | `(d, p) → d` | same preset keeps the draft (identity) |
| `withConnection` | `(d) → d` | become a number amount with a default connection |
| `draftFromSpec` | `(parseSpecResult) → d \| null` | a parsed spec → a draft |
| `specReadBack` | `(d) → [key, value][]` | the pasted spec read back |
| `draftFromPreset` | `(p, { now }) → d \| null` | an onboarding preset (real figures) → a draft |
| `presetFields` | `(p, { now }) → JSONObject \| null` | `buildFields(draftFromPreset(p))` |
| `draftGoalPeriod` | `(goal) → string \| null` | the period a draft goal counts over |
| `previewPace` | `(goal, scale = 0, unit = '', substrate = '') → { pace, label } \| null` | the per-day figure a reach/limit asks for |
| `summaryLine` | `(draft, { substrateLabel = '' }) → string` | "Run · km · Brick · reach 20 a week" |
| `previewReading` | `(draft) → string` | "20 km a week", "Every day", "No goal yet" |
| `namePlaceholder` | `(substrate, inputMethod) → string` | the Name field's example |

### 1.3 `trackerForm.js` (what New tracker and Settings share)

| Export | Signature | Purpose |
|---|---|---|
| `KINDS` | const (9) | the kinds in words with their preset ids |
| `AUTO_KIND` | const | "From another app" |
| `kindById` | `(id) → kind \| null` | |
| `kindOf` | `(draft) → kindId \| 'auto' \| null` | which kind a draft is |
| `pickKind` | `(draft, kindId) → draft` | pick a kind (same kind keeps the draft, identity) |
| `NOTE_STYLES` | const | `note` A line, `composer` A page, `choice` Pick a word |
| `setNoteStyle` | `(draft, method) → draft` | switch a list's input |
| `NUMBER_INPUTS` | const | the four number inputs in words |
| `inputWords` | `(draft) → string` | "How it's logged" for a read-only row |
| `precisionOptions` | `(current = 0) → [{ value, label }]` | `5`, `5.2`, `5.25` (+ the stored one past 2) |
| `setPrecision` | `(draft, scale) → draft` | change the scale, rescaling the goal |
| `rescaleGoal` | `(goal, from, to) → goal` | `targetValue`, `min`, `max`, `startValue` re-read at another scale |
| `createBlocker` | `(d) → string` | `blockerFor` + rating range, rollup validity, goal binding, connection |
| `settingsBlocker` | `(d, { storedKeys }) → string` | the Save rules |
| `removedParts` | `(tracker, draft) → { columns, totals }` | stored columns/totals a Save would remove (their names) |
| `setColumns` | `(draft, rows) → draft` | new form columns; renamed keys followed by rollups and a field goal |
| `setTotals` | `(draft, rows) → draft` | new totals; a rollup goal follows a renamed key |
| `setPolarity` | `(draft, polarity) → draft` | yes/no direction; moves a default habit goal with it |
| `copyName` | `(name) → string` | "Run copy" within 100 graphemes / 200 bytes |
| `folderChoices` | `(folders, { tracker, inSpace }) → folder[]` | folders a tracker can be filed in |
| `STEPS`, `ONE_PAGE` | const | the four steps, `'all'` |
| `stepForPath` | `(rest) → stepId \| 'all' \| null` | `/trackers/new/<rest>` → step |
| `pathForStep` | `(id) → string` | step → path segment |
| `stepBlocker` | `(stepId, d) → string` | what stops a step's Next |
| `reachableStep` | `(stepId, d) → stepId` | the furthest step a draft may open |
| `stepValue` | `(stepId, d, { visibility, space }) → string` | the words under a done step |
| `searchIdeas` | `(query, presets, limit = 6) → preset[]` | the onboarding presets matching typed words, best first |
| `draftFromIdea` | `(preset, { now }) → draft \| null` | `seedConfig(draftFromPreset(...))` |
| `ideaWords` | `(preset) → string` | "A count · glasses" |
| `shapeOf` | `(d) → shape` | the serialized view of a draft the editors and the preview read |
| `questionFor` | `(shape) → string` | the stand-in check-in question (`checkinFlow.questionFor`) |
| `previewModel` | `(d, { subtitle = 'No goal yet' }) → { name, color, question, card, row, tile }` | "How it will look" |
| `autoPreviewTile` | `(facts, { connection, unit, importPast }) → tile \| null` | the tile/row of a draft that logs itself |
| `projectStepsWords` | `(d) → string` | "9 steps", "5 of 9 steps done", "No steps yet" |
| `goalLineFor` | `(goal, shape = {}) → string` | a goal in one line ("20 km a week, in total") |
| `defaultGoal` | `(type, shape = {}) → goal \| null` | the goal a kind starts on |
| `VISIBILITY` | const | the three visibility words and lines |
| `checkinsWith` | `(checkins, uri) → id[]` | check-ins asking a tracker |
| `membershipToggles` | `(before = [], after = []) → id[]` | ids to flip |
| `checkinTitle` | `(c) → string` | "Evening check-in" / "Check-in" |
| `draftFromTracker` | `(tracker) → draft` | a stored tracker → a draft |
| `keepRowIds` | `(prev, next) → draft` | a draft read again keeps the column row ids `prev` showed (new since 80b1978) |
| `locksFor` | `(tracker, count = 0) → locks` | what is fixed once logged |
| `sameValue` | `(a, b) → bool` | stable JSON equality (undefined keys and key order ignored) |
| `settingsPatch` | `(initial, draft, tracker, locks) → patch` | the `updateTracker` patch |
| `previewTracker` | `(tracker, draft, fields = {}) → tracker` | the tracker Save would leave |
| `draftChanged` | `(initial, draft) → bool` | anything to save (goal included) |
| `checkinWhen` | `(checkin, device = {}) → string` | "20:30", "Twice a week", "Paused" |
| `mergeMilestones` | `(stored = [], rows = []) → milestone[]` | edited project steps → stored steps |

### 1.4 `trackerSettings.js` (settings readers)

| Export | Signature | Purpose |
|---|---|---|
| `plural` | `(n, one, many) → string` | `${formatNum(n)} ${one\|many}` (grouped) |
| `firstEntryDay` | `(entries) → string \| null` | the oldest entry day as "Jun 2" (locale) |
| `visibilityWords` | `(tracker) → string` | 'public' / 'off your profile' / 'a private space' |
| `settingsSummary` | `(tracker, entries = []) → string` | "Number · km · 71 entries since Jun 2 · public" |
| `lockNote` | `(count) → string` | "Fixed once you log: ..." |
| `goalScaleOf` | `(v, goal) → Int` | the scale a goal's figures are written in |
| `goalMeasure` | `(tracker, entries, goal) → { points, scale, unit, fmt }` | the real per-day series a goal reads |
| `goalPeriod` | `(goal) → 'day'\|'week'\|'month'\|'year'` | the bucket a goal is read in |
| `goalPeriods` | `(tracker, entries, goal, n = 4, { now }) → summary` | the last n periods against a goal |
| `fieldTypeWord` | `(f) → string` | "Number", "Yes or no" |
| `fieldDetail` | `(f) → string` | "kg · step 0.5 · required" |
| `rollupDetail` | `(r, fields = []) → string` | "Reps × Weight" |
| `categoryRows` | `(tracker, entries = [], now) → { rows, weekTotal, uncategorised, uncategorisedSeconds }` | per-category sessions and the week's seconds |
| `goalEquals` | `(a, b) → bool` | same goal, ignoring what the engine ignores |
| `configLine` | `(tracker, entries, substrate, method, ctx) → { config, status }` | what a tracker is, in up to three clauses |

### 1.5 `trackerPage.js` (a tracker's page)

| Export | Signature | Purpose |
|---|---|---|
| `sourceName` | `(collection) → string` | "your Bluesky posts" / "another app" |
| `inSpace` | `(tracker) → bool` | `space` or a space URI |
| `visibilityOf` | `(tracker) → { kind: 'public'\|'off-profile'\|'space', word }` | the three words |
| `goalRowWords` | `(tracker) → string \| null` | the Goal row ("20 km a week"); null for a project |
| `askedIn` | `(tracker, checkins = []) → { list, words, href, never }` | the check-ins that ask for it |
| `foreignCopy` | `(record) → record` | someone else's tracker record ready to copy |
| `listWords` | `(tracker) → { one, many, none }` | note/entry/pick words for a list |
| `latestPerDay` | `(goal) → bool` | a latest target that is a per-day benchmark |
| `goalScopeOf` | `(goal) → 'day'\|'week'\|'month'\|null` | the period a reach figure counts over |
| `scopeWords` | `(scope) → string` | 'today' / 'this week' / 'this month' / '' |
| `heroModel` | `(tracker, entries, { now, ctx, liveSeconds }) → { label, value, unit, progress, note }` | the page head |
| `monthModel` | `(tracker, entries, anchor, now) → month` | one month for MonthGrid with its total |
| `shiftMonth` | `(key, delta) → Date` | the first day of the month before/after |
| `weekStats` | `(tracker, entries, now) → [{ label, value }]` | a number tracker's week in figures |
| `rowWords` | `(fields = [], entry) → string` | one dataset row in words ("Squat 5×5 · 80 kg") |
| `historyItems` | `(tracker, entries, { now, limit }) → item[]` | every entry as a line, newest first (each with `at`, the time that names it) |
| `mainAction` | `(tracker, entries, running, { ctx, now }) → { main, quick, reason }` | the foot |
| `missingState` | `({ status, loadedAt, settledAt } = {}, online = true) → 'wait'\|'offline'\|'failed'\|'gone'` | why one of your records isn't in the store yet (new) |
| `remoteReadFailure` | `(e) → 'missing'\|'failed'` | someone else's record whose public read threw: an answer of no, or no answer (new) |

### 1.6 `trackerPageLog.js` (the log sheet)

| Export | Signature | Purpose |
|---|---|---|
| `logKindOf` | `(tracker) → kind \| null` | which input the sheet shows |
| `refusalFor` | `(tracker) → string` | why it takes no hand-logged entry ('' when it does) |
| `loggableTrackers` | `(trackers) → tracker[]` | the picker's list |
| `logDateFor` | `(day, picked, now) → 'YYYY-MM-DD' \| null` | today / yesterday / a picked past day |
| `dayChoiceFor` | `(date, now) → 'today'\|'yesterday'\|'pick'` | a date back to its chip |
| `amountPlan` | `(tracker, entries, date, { now, edit }) → plan` | the amount/count picker |
| `numberWrite` | `(tracker, plan, date, real, note = '', { seededNote }) → { call, value, date?, opts }` | the store call a save makes |
| `presetWrite` | `(tracker, preset) → { value, opts: { op, note } }` | a quick pick's write |
| `logLabel` | `(kind, { value, unit, scale, plan, word, yes, seconds, edit }) → string` | the primary button |
| `sheetHeading` | `(tracker, entries, { now, edit, ctx }) → { title, description }` | title and the line under it |
| `privacyFor` | `(tracker, what = 'entry and its note') → { kind, text }` | the one privacy sentence |
| `longDay` | `(date, locale) → string` | "Saturday 17 October" |

### 1.7 `trackerGlyph.js`

| Export | Signature | Purpose |
|---|---|---|
| `TRACKER_GLYPHS` | const (20) | every glyph name answered |
| `FALLBACK_GLYPH` | `'amount'` | |
| `EMOJI_GLYPH` | const (frozen map emoji → glyph) | from `EMOJI_GROUPS` |
| `NAME_GLYPH` | const (frozen `[RegExp, glyph][]`, 10) | words in a name |
| `INPUT_GLYPH` | const (frozen, 18 keys) | input methods and card kinds |
| `SUBSTRATE_GLYPH` | const (frozen, 6) | |
| `emojiParts` | `(icon) → string[]` | the first emoji's parts, modifiers dropped |
| `glyphForEmoji` | `(icon) → glyph \| null` | |
| `glyphForName` | `(name) → glyph \| null` | |
| `glyphNameFor` | `(tracker, { kind }) → glyph` | the one glyph rule |
| `draftAsTracker` | `(draft) → { substrate, value } \| null` | the tracker a draft would save as |
| `challengeAsTracker` | `(challengeValue) → { substrate, value } \| null` | what a challenge's clone would be |
| `colorIdOf` | `(trackerOrColor) → labelId` | `labelOf(x) \|\| 'grey'` |

### 1.8 `spec.js` (spec text)

| Export | Signature | Purpose |
|---|---|---|
| `goalLine` | re-export of `goalText.goalLine` | |
| `serializeSpec` | `(tracker, substrateHint) → string` | a tracker as `key: value` lines |
| `specItems` | `(tracker, substrateHint) → [{ key, label, value }]` | the same lines as items |
| `parseSpec` | `(text) → { ok, errors, value }` | spec text → a create-flow value; never throws |
| `specVerdict` | `(text, errors = []) → { total, understood, text }` | "9 of 10 lines understood" |

### 1.9 `presetShape.js`

| Export | Signature | Purpose |
|---|---|---|
| `shapeOf` | `(preset) → 'bars'\|'ticks'\|'yesno'\|'steps'\|'clips'\|'notes'\|'choice'\|'rows'\|'game'\|'project'` | the mark a preset draws |
| `personaShape` | `(persona, lookup = getPreset) → shape` | the first non-yes/no shape of a persona |

### 1.10 `homeModel.js` (Home)

| Export | Signature | Purpose |
|---|---|---|
| `SOON_MINUTES` | `60` | |
| `EVENING_FROM` | `'17:00'` | |
| `dueSoon` | `(checkin, next, now) → bool` | an upcoming set time today within `SOON_MINUTES` (new; Home's hero and the sidebar's chip both ask it) |
| `partOfDay` | `(now) → 'morning'\|'afternoon'\|'evening'` | |
| `remindsHere` | `(checkin, device, live = true) → bool` | `live === true && device.remind === true && reminderEligibility(...) === 'ok'` |
| `greetingFor` | `(now) → string` | "Good morning" |
| `dateLine` | `(now, locale) → string` | "Sunday 18 October" |
| `checkinTitle` | `(checkin) → string` | "Evening check-in" / "Your check-in" |
| `timeWords` | `(seconds) → string` | "Under a minute", "About a minute", "About N minutes" |
| `streakText` | `(st) → string` | "23-day streak" / "6-week streak" / '' |
| `weekdayOf` | `(day) → string` | English weekday of a day key |
| `listWords` | `(names) → string` | "Water, Run and Mood" |
| `randomStretch` | `(window, count, k) → { from, to }` | the k-th equal part of a random window |
| `laterWithLetGo`, `letGoKey`, `withLetGo` | re-exports of `homeLetGo.js` | |
| `hasCheckins` | `(config) → bool` | |
| `homeCheckins` | `({ config, deviceFor, records, trackers, entriesByTracker, laterFor, letGo, remindersLive = true, now }) → summary` | everything Home says about check-ins |
| `lastFinishedRkey` | `(records, checkinId) → string \| null` | newest finished occurrence |
| `whenAsked` | `(pendingAt, uri) → 'Tonight'\|'Today'\|''` | |
| `dayWords` | `(tracker, entries, key) → { text, clock } \| null` | one tracker's day in words |
| `soFarToday` | `({ trackers, entriesByTracker, config, pending, now }) → row[]` | "So far today" |
| `todayTrackers` | `({ trackers, entriesByTracker, config, now }) → { todo, done, all }` | Home without a check-in due |
| `steadySplit` | `(today, pins) → { todo, done }` | rows pressed stay put |
| `rowReading` | `(tracker, entries, now, ctx) → string` | a Home row's reading |
| `trackerSubtitle` | `(tracker, entries, now, ctx, { offProfile = true }) → string` | the line under a Home row |
| `newWeekReadings` | `({ trackers, entriesByTracker, config, now }) → row[]` | Monday's "A new week" |
| `weekFigure` | `(tracker, entries, summary, win, now) → string` | the ledger's "This week" |
| `spaceSentence` | `(names) → string` | |
| `visibilitySentence` | `(rows) → string` | |
| `weekLedger` | `({ trackers, entriesByTracker, config, order, pending, pendingWord, now, hrefFor }) → ledger` | the desktop week |
| `friendsToday` | `(items, now, myDid = null) → person[]` | people you follow who logged today |
| `FRIENDS_FAILED` | `'Friends’ check-ins didn’t load just now.'` | the strip's words when the AppView read failed (new) |
| `friendsQuiet` | `({ configured, following, loading, people, online, live, failed }) → string \| null` | the empty-state words |
| `friendsCountText` | `(n) → string` | "3 people checked in today" |
| `ordinal` | `(n) → string` | "1st", "11th", "22nd" |
| `pickChallenge` | `(participations, challengeOf, lifecycleOf) → { participation, challenge } \| null` | the rail's challenge |
| `daysFmt` | `(n) → string` | "1 day", "5 days" (a board counted in days; new) |
| `rankLine` | `(ranked, v, fmt, unit = '') → string` | "4.4 km to 2nd.": 06's `gapWords` with a full stop |

### 1.11 `homeLetGo.js`

| Export | Signature | Purpose |
|---|---|---|
| `letGoKey` | `(id, date, n) → '<id>\|<date>\|<n>'` | |
| `withLetGo` | `(records, letGo, now) → records` | let-go occurrences read as finished (ranking only) |
| `laterWithLetGo` | `(laterFor, letGo) → (id, date) → uri[]` | a let-go day's Later reads empty |
| `letGoContext` | `({ records, laterFor, letGo, now }) → { records, laterFor }` | for `resolveOccurrence` |

### 1.12 `boardGroups.js`

| Export | Signature | Purpose |
|---|---|---|
| `checkinGroups` | `({ trackers, checkins, records, entriesByTracker, now, device, later }) → group[]` | live trackers grouped by check-in |
| `folderGroups` | `(trackers, folders, { withEmpty = false }) → group[]` | by folder |
| `folderPickList` | `(trackers) → tracker[]` | live, public-repo trackers |
| `folderMembersToSave` | `(before = [], chosen = [], listed = []) → uri[]` | chosen first, then unlisted old members |
| `moveMember` | `(list = [], uri, dir) → list` | swap one place (same array at an end) |
| `filterGroups` | `(groups, query) → groups` | search, empty groups dropped |
| `countTrackers` | `(groups) → Int` | distinct trackers |

### 1.13 `boardTiles.js`

| Export | Signature | Purpose |
|---|---|---|
| `boardWeek` | `(now, weekOffset = 0) → window` | `weekWindow(now + 7·offset days, now)` |
| `tileModel` | `(tracker, entries, { now, weekOffset, ctx, liveSeconds }) → tile` | one board tile |
| `rowReading` | `(tracker, entries, { now, ctx, running, liveSeconds }) → string` | the Trackers list row's line |

### 1.14 `charts.js` (widget models)

| Export | Signature | Purpose |
|---|---|---|
| `NO_ENTRIES`, `NO_CONFIG` | `[]`, `{}` | stable empties |
| `CHARTABLE` | `['number', 'time', 'list', 'dataset']` | |
| `TYPE_WORD`, `PERIOD_WORD`, `STAT_WORD` | const maps | |
| `splitWord` | `(substrate) → 'Categories'\|'Choices'` | |
| `TYPE_WORDS` | `(substrate, current) → [{ id, label }]` | chart kinds offered |
| `WIDGET_OPTIONS` | const | range/period/aggregation/stat options |
| `datasetSources` | `(tracker) → [{ id, label }]` | `count`, `field:<key>`, `rollup:<key>` |
| `chartableTrackers` | `(trackers) → tracker[]` | live, chartable, not in a space |
| `widgetConfig` | `(choices) → config` | the editor choices → a stored config |
| `sourceOf` | `(config) → id` | a stored config's dataset source |
| `rangeWord` | `(rangeDays) → string` | "30 days", "6 months", "1 year", "all time" |
| `emptyDayValue` | `(tracker) → 0 \| null` | counter/toggle 0, else a gap |
| `hasReading` | `(points) → bool` | any non-empty point |
| `projectSeries` | `(substrate, rawEntries, tracker, cfg) → { entries, scale, unit }` | the numeric series a chart reads |
| `computeStat` | `(stat, entries, scale, unit, tracker, fmt, streakEntries, now) → { value, unit, sublabel }` | a figure |
| `capBars` | `(bars, cap = 12) → { rows, of }` | |
| `CELL_ROLES` | `['solid', 'mark', 'mid', 'soft']` | |
| `cellTint` | `(value, top) → role \| null` | quarters of the busiest day |
| `goalLineOf` | `(status) → Double \| null` | a widget's goal line |
| `widgetModel` | `(widget, tracker, entries, now) → model` | everything to draw one widget |

### 1.15 `dashboard.js` (boards)

| Export | Signature | Purpose |
|---|---|---|
| `DEFAULT_BOARD`, `DEFAULT_BOARD_NAME`, `BOARD_NAME_MAX`, `CHART_TITLE_MAX`, `BOARD_MAX_CHARTS` | `''`, `'Your trackers'`, `200`, `200`, `100` | |
| `liveBoards` | `(dashboards = []) → board[]` | not archived, oldest first |
| `boardName` | `(dashboard) → string` | trimmed title or "Untitled board" |
| `boardOptions` | `(dashboards = []) → [{ value, label }]` | the Board Select |
| `boardForKey` | `(dashboards, key) → board \| null` | by rkey or uri |
| `boardNameError` | `(name, dashboards = [], selfUri = null) → string` | |
| `boardCharts` | `(dashboard, widgets = []) → widget[]` | a board's charts in order |
| `deleteBoardWords` | `(dashboard, count) → { title, text }` | |
| `moveChart` | `(order = [], uri, dir) → uri[]` | |
| `phoneSpans` | `(wides = []) → Int[]` | phone grid spans |
| `placeChart` | `(order = [], uri, index) → uri[]` | Undo after Remove |
| `chartPickList` | `(trackers = []) → tracker[]` | live chartable trackers by name |
| `archivedChartable` | `(trackers = []) → Int` | archived trackers that could be charted once unarchived (new) |
| `chartRefusal` | `(tracker, dashboard) → string` | why it can't be charted here |
| `chartKinds` | `(current) → [{ value, label }]` | |
| `RANGES`, `PERIODS`, `AGGREGATIONS`, `STATS` | const | the chart sheet options |
| `ratePeriod` | `(tracker) → period \| null` | when "how often met" has an answer |
| `statOptions` | `(tracker) → option[]` | the rate option named for its period |
| `goalRate` | `(tracker, entries, now) → { met, of, period } \| null` | how often the goal was met |
| `rateFigure` | `(tracker, entries, now) → { value, unit, sublabel }` | the rate as a figure |
| `hasGoalLine` | `(tracker, entries, now) → bool` | a target a chart can draw |
| `defaultDraft` | `(tracker) → chartDraft` | |
| `draftFromWidget` | `(widget, tracker) → chartDraft` | |
| `draftFields` | `(draft, tracker) → { tracker, type, title?, config }` | the widget record fields |
| `sourceOptions` | `(tracker) → [{ value, label }]` | |
| `leadStat` | `(tracker, type, cfg = {}) → stat` | the figure a chart leads with |
| `lineGoalTop` | `(goal, lo, hi) → Double \| null` | |
| `barGoalTop` | `(goal, top) → Double \| null` | |
| `heatmapColumns` | `(cells = []) → { cols, top }` | calendar cells into week columns with steps 1 to 4 |
| `widgetTile` | `(widget, tracker, entries, now) → tile` | one chart as a board tile |

### 1.16 `kept.js`

| Export | Signature | Purpose |
|---|---|---|
| `paceFor` | `(tracker) → Double \| null` | the per-day benchmark a goal sets (real units) |
| `keptOnDate` | `(tracker, entries, date, now, ctx) → Bool \| null` | was the goal met on that day |
| `keptOn` | `(trackers, entriesByTracker, date, now) → { kept, total }` | |
| `weekSummary` | `(tracker, entries, { window, now, ctx }) → string` | the row's "This week" |
| `ledgerDays` | `(trackers, entriesByTracker, { window, now }) → day[]` | per-day kept counts |
| `ledgerRows` | `(trackers, entriesByTracker, { window, now, ctx }) → row[]` | one row per tracker, a cell per day |

### 1.17 `oneTap.js`

| Export | Signature | Purpose |
|---|---|---|
| `oneTapFor` | `(tracker, entries = [], running = null) → action \| null` | the row's one-tap action (reads the real clock for today) |

### 1.18 `quicklog.js` (the preferences `quickLog` layout)

| Export | Signature | Purpose |
|---|---|---|
| `QL_MODES` | `['off', 'full', 'square']` | |
| `normalizeQuickLog` | `(ql) → { items, removed }` | coerce whatever is stored |
| `referencedUris` | `(items) → Set` | |
| `findItemSize` | `(items, uri) → 'full'\|'square'\|null` | |
| `findTap` | `(items, uri) → string \| undefined` | |
| `modeFor` | `({ items, removed }, uri) → mode` | |
| `resolveLayout` | `({ items, removed }, activeTrackers) → item[]` | the display list |
| `stripUri` | `(items, uri) → items` | |
| `setUriSize` | `(items, uri, size) → items` | |
| `setTap` | `(items, uri, tap) → items` | |
| `moveTopTo` | `(items, from, to) → items` | splice move (not swap) |
| `moveChildTo` | `(items, folderId, from, to) → items` | |
| `addFolder` | `(items, name) → { items, id }` | |
| `updateFolder` | `(items, folderId, patch) → items` | |
| `ungroupFolder` | `(items, folderId) → items` | |
| `assignFolder` | `(items, uri, folderId) → items` | |
| `tapOptions` | `(tracker, labelFor) → { options, def }` | a square button's choices |
| `resolveTap` | `(tracker, item) → string \| undefined` | the effective one-tap |
| `applyMode` | `({ items, removed }, uri, mode) → { items, removed }` | |

### 1.19 `entryActions.js`

| Export | Signature | Purpose |
|---|---|---|
| `editTargetFor` | `(tracker, entry = null, { milestoneId, item }) → target` | where editing happens |
| `deleteActionFor` | `(tracker) → actionName \| null` | the store delete action by substrate |
| `photoCount` | `(entry) → Int` | images with a blob |
| `deletedWords` | `(photos = 0) → string` | the toast |
| `deleteEntry` | `async (tracker, entry, { actions, toast, milestoneId, confirm }) → Bool` | delete with Undo; an entry with photos only after `confirm` says yes |
| `liveEntryFor` | `(tracker, entries, { rkey, date }) → entry \| null` | the live record behind a line |
| `readingOf` | `(tracker, entry, { milestone }) → string` | the figure read up close |

### 1.20 `guardrails.js`

| Export | Signature | Purpose |
|---|---|---|
| `checkGuardrail` | `(entry, finalScaled, scale = 0, unit = '') → { ok, message? }` | a day's final datapoint against `entry.min/max` |
| `hasGuardrail` | `(entry) → bool` | |

### 1.21 `connection.js`

| Export | Signature | Purpose |
|---|---|---|
| `hasConnection` | `(tracker) → bool` | `value.connection.collection` truthy |
| `KNOWN_SOURCES` | const (5) | apps by name |
| `knownSource` | `(collection) → source \| null` | trimmed lookup |
| `usualDateField` | `(collection) → string` | `playedTime` for teal.fm, else `createdAt` |
| `countsRecords` | `(tracker) → bool` | connected with metric count/distinct |
| `unitFor` | `(tracker, n) → string` | singular unit for one record |
| `getByPath` | `(obj, path) → any` | dot path |
| `recordLocalDate` | `(rec, dateField = 'createdAt') → day \| null` | local day of a record |
| `localDateOf` | `(iso) → day \| null` | local day of an ISO |
| `FILTER_OPS` | const (5) | condition operators |
| `matchesFilters` | `(rec, filters) → bool` | AND of conditions |
| `flattenPaths` | `(obj, prefix = '', out = [], seen = 0) → [{ path, preview, array? }]` | sample fields |
| `deriveEntries` | `(records, connection, scale = 0, { since }) → syntheticEntry[]` | records → per-day entries |
| `cleanConnection` | `(draft) → connection \| null` | a storable connection |
| `summarizeEntries` | `(entries, metric = 'count') → { days, total, metric }` | |
| `looksLikeNsid` | `(s) → bool` | three or more segments |
| `previewWindowStart` | `(connection, now) → day` | |
| `summarizePreview` | `(res, connection, scale = 0, now) → summary \| null` | |

### 1.22 `connectionForm.js`

| Export | Signature | Purpose |
|---|---|---|
| `KNOWN_SOURCES` | re-export | |
| `isHiddenSource`, `hiddenWhy` | `(collection) → bool / string` | this app's own and one-per-account records |
| `authorityOf` | `(nsid) → string` | reversed authority domain |
| `sourceOf` | `(collection) → source` | a collection in words |
| `recordsWords` | `(n, source) → string` | "1 post", "1,200 posts" |
| `namePlaceholderFor` | `(connection) → string` | |
| `sourceChoices` | `(collections, { query }) → choice[]` | the picker list |
| `typedError` | `(text) → string` | |
| `METRICS`, `needsField` | const, `(metric) → bool` | |
| `metricOptions` | `(source) → option[]` | the three ways to count |
| `metricTitle` | `(connection) → string` | |
| `isDateLike` | `(preview) → bool` | |
| `fieldChoices` | `(fields, metric, max = 10) → choice[]` | |
| `dateChoices` | `(fields, max = 6) → choice[]` | |
| `editableConnection` | `(connection) → draft` | condition rows get ids |
| `chooseSource` | `(connection, collection) → draft` | |
| `chooseMetric` | `(connection, metric) → draft` | |
| `addCondition`, `updateCondition`, `removeCondition` | condition row edits | |
| `conditionError` | `(f) → string` | |
| `connectionBlocker` | `(connection) → string` | |
| `readyConnection` | `(connection) → connection \| null` | |
| `conditionWords` | `(f) → string` | |
| `refineMeta` | `(connection, source) → string` | |
| `followUnit` | `(unit, before, after) → string` | |
| `withSource` | `(draft, collection) → draft` | |
| `withMetric` | `(draft, metric) → draft` | |
| `previewFacts` | `(res, { scale, connectedAt, now }) → facts \| null` | |
| `previewWords` | `(facts, { connection, unit, connectedAt, backfilledAt, changed, counted }) → words` | |
| `last7Label` | `(facts, { dayName, connection, unit }) → string` | |
| `connectOffer` | `(tracker, entryCount = 0, handCount = entryCount) → { can, why }` | |
| `keptDays` | `(entries, connection, now) → Int` | |
| `metricChanged` | `(stored, draft) → bool` | |
| `shapeScale` | `(metric, chosen, { storedScale, kept }) → Int` | |
| `sourceLocked` | `(entryCount = 0) → bool` | |
| `definitionChanged` | `(stored, draft) → bool` | |
| `changesSource` | `(stored, draft) → bool` | |
| `recountWords` | `(stored, draft) → string` | |
| `checkinStopWords` | `(names = []) → string` | |
| `summaryRows` | `(connection) → [{ id, title, value }]` | |
| `connectedDay` | `(connection) → day \| ''` | |

### 1.23 `exportData.js`

| Export | Signature | Purpose |
|---|---|---|
| `downloadFile` | `(filename, mime, content)` | browser download (DOM; app target replaces) |
| `trackerCsv` | `(tracker, entries, ctx = null) → string` | one tracker as CSV |
| `exportTrackerCsv` | `(tracker, entries, ctx)` | download `<slug>.csv` |
| `exportTrackerJson` | `(tracker, entries)` | download `<slug>.json` (reads the clock) |
| `exportDocument` | `(state = {}, now) → doc` | the whole account as one document |
| `exportAllJson` | `(state)` | download `tracker-data.json` |

### 1.24 `folders.js` (the folder sheet's members)

| Export | Signature | Purpose |
|---|---|---|
| `isChallengeUri` | `(uri) → bool` | |
| `seedMembers` | `(folder, trackers) → uri[]` | known trackers (archived too) and challenges |
| `folderCandidates` | `(trackers, folder = null) → tracker[]` | live, same repo |
| `shownMembers` | `(members, candidates) → tracker[]` | |
| `outsideMembers` | `(members, candidates) → tracker[]` | |
| `setMember` | `(members, uri, into) → uri[]` | identity when unchanged |
| `moveMember` | `(members, from, to, isShown) → uri[]` | moves drawn members, hidden keep slots |

### 1.25 `images.js`

| Export | Signature | Purpose |
|---|---|---|
| `MAX_ENTRY_IMAGES` | `4` | |
| `prepareImage` | `async (file) → Blob` | downscale/re-encode to fit 950,000 bytes (DOM canvas; app target) |
| `uploadEntryImages` | `async (oauthClient, drafts) → [{ image, alt? }]` | upload and build `#image[]` (network) |
| `uploadBlobImage` | `async (oauthClient, file) → blobRef` | one blob ref (network) |
| `imageCid` | `(img) → string \| null` | the CID inside a blob ref |
| `resolveImageUrl` | `async (did, img) → url \| null` | public getBlob URL, PDS cached per DID (network) |

### 1.26 `emojiSearch.js` and `constants/emojis.js`

| Export | Signature | Purpose |
|---|---|---|
| `SEARCH_LIMIT` | `300` | |
| `searchEmojis` | `(query, limit = 300, minScore = 0) → { emojis, total }` | word-prefix AND search |
| `suggestEmojis` | `(text, limit = 12) → emoji[]` | suggestions from a tracker's words |
| `EMOJI_CATEGORIES` | const (9 categories, 1914 entries) | generated data |
| `ALL_EMOJIS` | const (deduped, 1914) | |
| `SUGGESTED_EMOJIS` | const (12) | |
| `isEmojiGlyph` | `(str) → bool` | not a plain ASCII icon name |

### 1.27 `firstRun.js`

| Export | Signature | Purpose |
|---|---|---|
| `CHECKIN_TIMES` | const | evening 20:30, morning 07:00 |
| `numberWord` | `(n) → string` | "no".."ten", then digits |
| `pickedWords` | `(n) → string` | "4 picked" |
| `alreadyTracking` | `(idea, trackers) → tracker \| null` | |
| `startVisibility` | `(idea, accountDefault) → 'public'\|'unlisted'` | |
| `planCheckins` | `(ideas, times = {}) → { checkins, left, askable }` | |
| `joinSentence` | `(plan) → string` | |
| `seedItemsFor` | `(ideas, visibility = {}, { now, skip }) → [{ id, substrate, fields }]` | |
| `existingCheckin` | `(config, planId) → checkin \| null` | |
| `startTimes` | `(config, deviceFor) → { evening, morning }` | |
| `deviceTimesWrite` | `(write, existing, current = []) → string[] \| null` | |
| `checkinWrites` | `(plan, uris, config) → write[]` | |
| `firstCheckin` | `(plan, now, { counts }) → { id, count, sub } \| null` | |
| `plannedCounts` | `(plan, uris, config) → { [planId]: Int }` | |

### 1.28 `firstRunIdeas.js`

| Export | Signature | Purpose |
|---|---|---|
| `IDEAS` | const (15) | D0a's chips |
| `ideaGroups` | `() → [{ id, label, ideas }]` | "More ideas" from the personas |
| `customName` | `(text) → string` | typed words → a name (64 code points) |
| `customIdea` | `(text) → idea \| null` | a yes/no named for the words |
| `findIdea` | `(text, index) → idea \| null` | the chip typed words name |
| `ideaIndex` | `(extra = []) → Map<id, idea>` | |

### 1.29 `firstRunProfile.js`

| Export | Signature | Purpose |
|---|---|---|
| `isRecordNotFound` | `(e) → bool` | |
| `probeBskyProfile` | `async (agent, did) → { status, record }` | found/absent/failed (network; never throws) |
| `inviterName` | `(ref, profile) → string \| null` | |
| `inviterHandle` | `(ref, profile) → string \| null` | |
| `profileWrite` | `(mode, draft = {}, typed = {}) → { displayName, description }` | |

### 1.30 `onboarding.js`

| Export | Signature | Purpose |
|---|---|---|
| `needsOnboarding` | `(state, sync) → bool` | open the wizard on its own? |
| `looksFirstRun` | `(state) → bool` | |
| `buildGroups` | `(selectedIds, essentials) → [{ persona, presets }]` | deduped suggestions |
| `groupPresetIds` | `(groups) → id[]` | |
| `defaultFolderIds` | `(groups) → Set<personaId>` | groups of two or more |
| `folderDefsFor` | `(groups, folders, enabled) → [{ name, ids }]` | |
| `seedItemsFor` | `(groups, enabled, { now }) → { items, picked }` | |

### 1.31 `landingModel.js`, `landingSample.js`

| Export | Signature | Purpose |
|---|---|---|
| `LANDING_TILES` | const | `['Run', 'Water', 'Stretch', 'Mood', 'Reading', 'Kitchen reno', 'Weight', 'Garden log']` |
| `LANDING_CHALLENGE` | const | the sample standings |
| `landingModel` (also default) | `(now) → { moment, sample, tiles, challenge }` | the landing's board (P7.5; the hero, Mood card and week ledger are gone) |
| `LANDING_WEEK_DID` | `'did:plc:samplelanding'` | |
| `LANDING_TIME` | `[20, 20]` | |
| `landingMoment` | `(now) → Date` | the Sunday on or before, at 20:20 |
| `buildLandingWeek` | `(now) → { did, trackers, entriesByTracker, checkins, checkinRecords, device, today }` | the sample account |

### 1.32 `youSettings.js`, `youNotifications.js`

See section 2.31 for the full list (55 exports in `youSettings.js`, 4 in
`youNotifications.js`: `notificationTitle(n, name = '')`,
`notificationQuote(n)`, `notificationMeta(n, isNew)`, `actorInitials(n)`).

### 1.33 `agentInstructions.js`

| Export | Signature | Purpose |
|---|---|---|
| `loggableTrackers` | `(trackers = []) → tracker[]` | number/time/list/dataset, live, not connected, not in a space (NB: same name as `trackerPageLog.loggableTrackers`, different rule) |
| `spaceTrackersLeftOut` | `(trackers = []) → tracker[]` | the ones `loggableTrackers` leaves out only for being in a space (new) |
| `buildAgentInstructions` | `(ctx = { handle, did, pdsEndpoint, trackers }) → string` | the Markdown skill body |
| `buildSkillFile` | `(ctx) → string` | YAML front matter + body |

### 1.34 `device.js`, `geom.js`, `haptics.js`, `mobileAutofocus.js`

| Export | Signature | Purpose |
|---|---|---|
| `isTouchDevice` | `() → bool` | `(pointer: coarse)` |
| `isWakeLockSupported` | `() → bool` | |
| `prefersReducedMotion` | `() → bool` | |
| `setHapticsEnabled`, `isHapticsSupported`, `haptic` | haptic intents | |
| `initMobileAutofocusGuard` | `()` | DOM workaround |
| `opensKeyboard` | `(el) → bool` | does focusing this element open the on-screen keyboard (DOM-shaped; new) |
| `autoFocusedField` | `(node, active) → element \| null` | the field to blur after `node` mounted (DOM-shaped; new) |

### 1.35 `constants/onboardingPresets.js`

| Export | Signature | Purpose |
|---|---|---|
| `buildPresetFields` | `(p) → fields` | the legacy builder (reads the clock); kept for parity checks only |
| `PERSONAS` | const (15) | |
| `getPersona` | `(id) → persona \| null` | |
| `ESSENTIALS` | const | |
| `PRESETS` | const (70) | id → preset (with `id` and `color`) |
| `getPreset` | `(id) → preset \| null` | |

### 1.36 `ownRecords.js` (new since 80b1978)

| Export | Signature | Purpose |
|---|---|---|
| `ownRecordsState` | `(store = {}, online = true) → 'known'\|'wait'\|'offline'\|'failed'` | whether the store's lists of your own social records (challenges made and joined, follows, blocks) can be read as the whole of them |

---

## 2. Semantics and gotchas the port must preserve

### 2.0 Cross-cutting rules

#### 2.0.1 The small helpers that recur, and they are NOT the same everywhere

| Helper | Where | Exact JS | Note |
|---|---|---|---|
| `plural(n, one, many)` | `trackerSettings.js` | `` `${formatNum(n)} ${n === 1 ? one : many}` `` | grouped ("1,200 entries") |
| `plural(n, one, many)` | `trackerPage.js`, `boardTiles.js`, `homeModel.js`, `kept.js`, `boardGroups.js` | `` `${n} ${n === 1 ? one : many}` `` | raw `String(n)` (JS number to string; use `jsNumberString`) |
| `plural(n, one, many = one + 's')` | `youSettings.js` | raw `${n}` | default plural adds `s` |
| `withUnit(s, unit)` | page, log, tiles, kept | `` `${s}${unit ? ` ${unit}` : ''}` `` | |
| `cap(s)` / `capWord` | page, tiles, firstRun, dashboard | first UTF-16 unit upper-cased | `s[0].toUpperCase()`; empty string stays empty |
| `realOf(e, scale)` | page, tiles, kept | `Number(e.value.value)` finite → `fromStored(v, scale)`, else `null` | `Number(undefined)` is NaN → null; `Number(null)` is 0 → 0 |
| `round(n, d)` | `trackerPageLog` (d = 6 default), `boardTiles` (d = 3) | `Math.round(n * 10 ** d) / 10 ** d` | `Math.round` is half toward +inf (use `jsRound`) |
| `scaleOf(t)` | page, tiles, kept | `t?.value?.scale \|\| 0` | NOT clamped; a stored `"2"` string would be used as `"2"` in JS arithmetic. Swift: `TrackerValue.effectiveScale` (01) and note it (open question 2) |
| `live(t)` | homeModel | `t && !t.value?.archivedAt` | |
| `live(trackers)` | boardGroups | `t?.uri && !t.value?.archivedAt` | also needs a uri |
| `norm(s)` | trackerForm (ideas) | lower → `NFKD` → strip U+0300...U+036F | accent fold |
| `norm(s)` | firstRun | trim, lower, collapse `\s+` to one space | |

`String(n)` for a number in JS prints the shortest round-trip form
(`71.4`, `8`, `1e21`); always `jsNumberString` (01). `n.toFixed(k)` →
`jsToFixed` (01). `formatNum` → `Format.formatNum` (04: `toLocaleString(undefined,
{ maximumFractionDigits: 3 })`, grouping on, half away from zero on the
shortest decimal). `Number(x).toLocaleString()` with no options (youSettings
`xpRows`, `levelCardProps`, `levelNote`) is `formatNum` with the default 3
fraction digits: identical for the integers it is used on.

#### 2.0.2 Stable JSON equality (`stable`, `sameValue`, `goalEquals`)

Two near-identical `stable` functions exist:

```js
// trackerForm.js (sameValue)
const stable = (o) => {
  if (o === undefined) return 'undefined'
  if (o == null) return 'null'
  if (typeof o !== 'object') return JSON.stringify(o)
  if (Array.isArray(o)) return `[${o.map(stable).join(',')}]`
  return `{${Object.keys(o).sort().filter((k) => o[k] !== undefined).map((k) => `${k}:${stable(o[k])}`).join(',')}}`
}
// trackerSettings.js (goalEquals): identical except `o == null` (undefined too) → 'null'
```

Swift: one `stableKey(_ v: JSONValue?) -> String` where nil (absent) prints
`"undefined"` for `sameValue` and `"null"` for `goalEquals` (parameterize).
Object keys sorted by JS default sort (UTF-16 code unit order; for ASCII keys
plain `<`), absent keys skipped; strings with `JSON.stringify` quoting
(`"` + escapes); numbers with `jsNumberString`; booleans `true`/`false`.
Since the Swift JSON model has no `undefined`, "a key set to undefined" in
JS is "the key is absent" in Swift: both skip it. An explicit JSON `null`
value prints `null` and is a real difference from absence.

#### 2.0.3 Regular expressions

JS regexes here are non-Unicode (`u` flag absent) except in `emojiSearch.js`
(`/[^\p{L}\p{N}]+/u`, `/[^\p{L}\p{N}\s'-]/u`). In non-Unicode JS, `\b`, `\w`,
`\d`, `\s` mean ASCII word chars `[A-Za-z0-9_]`, ASCII digits, and the JS
whitespace set; `i` folds ASCII only. Match them by hand, never with
`NSRegularExpression` (whose `(?i)`, `\s`, `\b` and `\w` are not the JS's), with these
classes: write `[A-Za-z0-9_]` for `\w`, `[0-9]` for `\d`, and a
custom word boundary `(?<![A-Za-z0-9_])` / `(?![A-Za-z0-9_])` for `\b` when
the text can contain non-ASCII letters (tracker names can). ICU's own `\b`
and `\w` are Unicode-aware and differ: in JS `é` is a non-word character, so
`/\bwalk/.test('Caféwalk')` is `true`; ICU's `\bwalk` does not match there.
Tests pin the ASCII behaviour. (The ten name patterns of 2.7.1 are not
handed to ICU at all: `NamePattern` matches them by hand; spec.js's are `CodeUnitPattern` nodes in `Spec.swift`, matched over UTF-16 code units.) `String.prototype.replace` with a global regex
and a function replacer = enumerate matches left to right, non-overlapping.

#### 2.0.4 Text units

- Grapheme clusters: `Intl.Segmenter(undefined, { granularity: 'grapheme' })`
  → Swift `JSText.graphemes(_:)` (00 §3.10). Both follow UAX #29 extended clusters (a ZWJ family is
  one). A bare `Character` is the same cluster except where consonants stack: the standard library
  knows Unicode's conjunct rule for six Indic scripts, the JS engines (Unicode 17) for twenty.
- Code points: `Array.from(s)`, `[...s]`, `for (const ch of s)` → Swift
  `unicodeScalars`.
- UTF-16: `.length`, `.slice`, `s[0]`, `indexOf` → `utf16` views (01's
  `jsSlice`, `jsLength`).
- UTF-8 bytes: `new TextEncoder().encode(s).length` (`richtext.utf8Len`) →
  `s.utf8.count`.

#### 2.0.5 Locale-dependent output

`toLocaleDateString(locale, opts)` and `toLocaleString()` with `undefined`
locale use the device locale. The benches pin `en-GB` (check-welcome,
check-you) or Node's default `en-US`. Swift: `DateFormatter` with
`setLocalizedDateFormatFromTemplate` and these templates (ICU skeletons give
the same patterns as `Intl.DateTimeFormat` for the same options):

| JS options | Template | en-GB example |
|---|---|---|
| `{ month: 'short', day: 'numeric' }` (`firstEntryDay`) | `MMMd` | `2 Jun` (en-US `Jun 2`) |
| `{ weekday: 'long', day: 'numeric', month: 'long' }` (`dateLine`, `longDay`) | `EEEEdMMMM` | `Sunday 18 October` |
| `+ year: 'numeric'` | `yEEEEdMMMM` (`DateTemplate.weekdayDayMonthYear`) | `Monday, 4 January 2027` (the locale adds the comma once a year is in) |
| `{ weekday: 'short', day: 'numeric', month: 'short' }` (`shortDay`) | `EEEdMMM` | `Mon 26 Oct` |
| `+ year: 'numeric'` | `yEEEdMMM` (`DateTemplate.weekdayMonthDayYearShort`) | `Mon, 4 Jan 2027` (the locale adds the comma) |

`Date#toTimeString().slice(0, 8)` (`exportData.localTime`) is always
`HH:mm:ss` in local time, locale-independent; an invalid date gives
`"Invalid "` (the first 8 chars of "Invalid Date"). Swift: a fixed
`en_US_POSIX` formatter `HH:mm:ss` in the local zone; reproduce `"Invalid "`
for an unparseable string (or open question 3).

#### 2.0.6 Dates

- `new Date('YYYY-MM-DDT00:00:00')` (no `Z`) is LOCAL midnight. V8 is
  lenient about the day: any day 01...31 is accepted and rolls over
  (`2026-02-30T00:00:00` is local 2 March, `2026-04-31T12:00:00` is 1 May);
  day 32 or month 13 is Invalid Date. 01's `JSDate.parse` returns nil for an
  impossible day (a recorded Swift choice); it only matters for malformed
  stored data, never for keys this app writes. `youSettings.startOfDayKey`
  validates by round trip and so already rejects `2026-02-30`.
- `new Date(y, m, d, ...)` normalizes overflow (`d = 0` is the last day of the
  previous month, `m + 1, 0` gives the month's length). `JSCalendar.make`
  (04).
- `d.setDate(d.getDate() + n)` and `setMonth`/`setFullYear` are local
  calendar arithmetic (DST-safe). `setMonth` on the 31st overflows (Jan 31 +1
  month → Mar 3): `trackerSettings.nextPeriod` only calls it on period starts
  (the 1st), so it never overflows.
- `Date.parse(s)` and `new Date(s)` on ISO strings with `Z` are UTC instants.
- `connection.recordLocalDate` hands `new Date(raw)` the date field of **other
  apps' records**, which are not all `toISOString()`. `JSDate.parse` therefore
  also reads, as V8 does, an offset with no colon (`2024-05-01T10:00:00+0000`,
  strftime's `%z`) and one space where the `T` is (`2024-05-01 10:00:00`, local;
  `2024-05-01 10:00:00.123456+00`, what Python and Postgres print). The rest
  of V8's fallback forms stay nil (01 §3.6).

#### 2.0.7 Sorting

`Array#sort` is stable; port every sort with `stableSorted(by:)` (01).
`localeCompare` with no locale: for the ASCII date keys, rkeys and ISO
stamps compared here, use plain code-unit `<`; for names (`chartPickList`,
`searchIdeas`, `sourceChoices`' `value`, `dateChoices`, `xpRows` titles,
`liveBoards` uses ISO strings) use `jsLocaleCompare` (01) which approximates
ICU root collation. `[...].sort()` with no comparator (`Object.keys(perDay).sort()`,
`lastFinish = ...sort().pop()`, `soFarToday` stamps) is UTF-16 code unit order.

---

### 2.1 `trackers.js`

- `isSpaceDescriptor(folder) = !!folder?.space || isSpaceUri(folder?.uri)`.
- `trackerFolders(folders)`: keep folders that are not descriptors AND have
  `(f.value?.members || []).length > 0`.
- `groupTracks(trackers, folders, folderUri = null)`:
  1. `live = trackers.filter(t => !t.value?.archivedAt)` (no uri check).
  2. `list = trackerFolders(folders)`.
  3. With `folderUri`: `f = list.find(x => x.uri === folderUri)`; return
     exactly one group `{ key: 'folder', name: null, tracks: live in store order whose uri ∈ f.members }`
     (store order, NOT member order; an unknown folder gives `tracks: []`).
  4. Else for each folder in `list` order: `tracks = members.map(u => live.find(uri === u)).filter(Boolean)`
     (MEMBER order; a duplicate member uri appears twice); skip when empty;
     add each to `claimed`; push `{ key: f.uri, name: f.value?.name || 'Folder', tracks }`.
     A tracker in two folders is drawn in both, and `countTrackers` dedupes
     (the doc comment at HEAD says so too; at 80b1978 it said "under the
     first").
  5. `rest = live.filter(t => !claimed.has(t.uri))`; when non-empty push
     `{ key: 'ungrouped', name: groups.length ? 'Everything else' : null, tracks: rest }`.
- `archivedTracks`: filter `archivedAt` truthy, sort by
  `String(b.archivedAt || '').localeCompare(String(a.archivedAt || ''))`
  (descending ISO string; code-unit compare is fine).
- `matchesQuery(tracker, query)`: `q = String(query || '').trim().toLowerCase()`;
  empty → `true`; `hay = (name || '') + ' ' + (description || '')` lower-cased;
  `q.split(/\s+/).every(w => hay.includes(w))`. JS `toLowerCase` is
  locale-independent full Unicode lowercasing (Swift `lowercased()` without a
  locale matches for practical input).
- `folderWords(folders)`: `list = trackerFolders(folders)`; empty → `[]`;
  else `[{ id: 'all', label: 'All' }, ...list.map(f => ({ id: f.uri, label: f.value?.name || 'Folder' }))]`.

### 2.2 `trackerDraft.js`

#### 2.2.1 The draft (verbatim)

```js
export const EMPTY_DRAFT = {
  substrate: null, inputMethod: null, presetId: null,
  name: '', description: '', prompt: '', icon: '', color: '',
  visibility: undefined,      // absent: createTracker stamps the account default (D-6)
  engagement: '', space: null, config: {}, connection: null,
  connectionBackfill: false,  // UI intent, never written
  goal: null,                 // a stored-shape #goal (scaled), or null
}
```

`config` keys any editor may set (all optional): `unit` (string), `scale`
(number or numeric string), `step` (real, counter), `presets` (rows
`{ id, label, value: string, op, note? }`), `rating` (`{ min, max, labels }`,
numbers or numeric strings), `polarity` (`'good'|'bad'`, yes/no only, never
stored), `categories` (string[]), `vocabulary` (string[]), `fields`
(dataset editor rows), `rollups` (rollup rows `{ id, key, label, expr, unit?, scale? }`),
`format`, `entryMode`, `roundFields` (game editor rows), `scoring`
(`{ key, aggregation?, direction? }`), `resultMode`, `milestones` (rows
`{ id, title, trackerUri?, done? }`), `targetDate` (`'YYYY-MM-DD'`).

#### 2.2.2 Quick picks

- `emptyPreset(id = generateRkey())` → `{ id, label: '', value: '', op: 'set' }`
  (key order `id, label, value, op`, asserted by the bench).
- `deserializePresets(presets, scale = 0)`: each `p` →
  `{ id: p.id || generateRkey(), label: p.label || '', value: p.value == null ? '' : String(fromStored(p.value, scale)), op: p.op === 'add' ? 'add' : 'set', note: p.note }`
  (`note` may be undefined: absent in Swift). `String(fromStored(25, 1))` is
  `"2.5"` (jsNumberString).
- `serializePresets(rows, scale = 0)`: keep rows where
  `String(r.value).trim() !== '' && Number.isFinite(Number(r.value))`; each →
  `{ id: r.id || generateRkey(), value: toStored(Number(r.value), scale), op: r.op === 'add' ? 'add' : 'set' }`,
  then `label` (trimmed) when non-blank, then `note` (trimmed) when non-blank.
  Result `undefined` (absent) when empty. `Number(' 3 ')` is 3; `Number('')`
  is 0 but blanks are filtered first; `Number('0x10')` is 16 (JS `Number`
  accepts hex, `Infinity`; use `jsNumber` from 01).

#### 2.2.3 Text clamps

```js
clampText(s, maxGraphemes, maxBytes = Infinity):
  out = []; bytes = 0
  for g of graphemesOf(s):              // String(s ?? '')
    if out.length >= maxGraphemes: break
    b = utf8Len(g); if bytes + b > maxBytes: break
    out.push(g); bytes += b
  return out.join('')
```

`graphemesOf(s)` uses `String(s ?? '')` (`null`/`undefined` → `''`). Vectors:
`clampCategory('読'.repeat(40))` keeps 26 (78 bytes); 45 grinning faces keep
20; the ZWJ family `👨‍👩‍👧` (18 bytes) ×6 keeps 4; `clampText('abcdef', 3)` =
`'abc'`; `clampText('abcdef', 10, 4)` = `'abcd'`.

#### 2.2.4 `cleanRating(rating)`

```
if !rating → undefined
min = Math.floor(Number(rating.min)); max = Math.floor(Number(rating.max))
if !isFinite(min) || !isFinite(max) || max < min → undefined
labels = (rating.labels || []).slice(0, 16).map(l => clampText((l || '').trim(), 20, 40).trim())
out = { min, max }; if labels.some(l => l) → out.labels = labels   // blanks kept in place
```

`cleanRating({ min: '1.7', max: 5, labels: ['', ''] })` = `{ min: 1, max: 5 }`.
`{ min: '1', max: '5', labels: ['', ' low ', ''] }` →
`{ min: 1, max: 5, labels: ['', 'low', ''] }`. 21 labels keep 16.

#### 2.2.5 Milestones, categories

- `serializeMilestones(rows)`: keep rows with a non-blank title OR a
  `trackerUri`; map with index `i` over the KEPT rows:
  `base = { id: m.id || generateRkey(), title: clampText(title.trim(), 200, 400).trim() || 'Milestone', order: i }`;
  linked → `{ ...base, trackerUri }`; manual → `{ ...base, done: false }`.
  Key order `id, title, order, trackerUri|done`.
- `addCategory(list, text)`: `t = clampCategory(String(text || '').trim()).trim()`;
  null when `!t`, `items.includes(t)` (exact, case-sensitive) or
  `items.length >= 64`; else `[...items, t]`.
- `cleanCategories(list)`: for each `c`: `t = clampCategory(String(c ?? '').trim()).trim()`;
  push when non-blank and not already in `out`; stop once `out.length >= 64`
  (checked after each item, so exactly 64 max). `cleanChoices` is the same
  function (`===` asserted; Swift: a typealias or the same static func).

#### 2.2.6 `buildFields(draft, { now = new Date() })` (exact)

```
substrate, inputMethod = draft
config = draft.config || {}
scale = clamp6(config.scale)                      // max(0, min(6, Number(n) || 0)), NOT truncated
base = { name: (draft.name || '').trim() }
if draft.visibility ∈ {'public','unlisted'} → base.visibility
if description.trim() → base.description = trimmed
if prompt.trim()      → base.prompt = trimmed      // the store clamps to 120
if draft.icon         → base.icon (untrimmed)
if draft.color && draft.color !== 'grey' → base.color (raw, not normalized)
if draft.engagement   → base.engagement
if substrate === 'project':
   base.milestones = serializeMilestones(config.milestones || [])
   base.startDate = now.toISOString()
   if config.targetDate → base.targetDate = new Date(`${targetDate}T00:00:00`).toISOString()   // local midnight (Swift: only a real day, Build corrections)
   return base                                     // no inputMethod, NO goal, no connection
base.inputMethod = substrate === 'dataset' ? 'form' : inputMethod     // may be null (written as null!)
if isConnectable({ substrate }) (number) && draft.connection:
   conn = cleanConnection(draft.connection); if conn → base.connection = { ...conn, connectedAt: now.toISOString() }
number:
  toggle  → scale = 0
  counter → scale = 0; unit (trimmed) if any; step = max(1, floor(Number(config.step) || 1)); if step > 1 → entry = { step }
            presets = serializePresets(config.presets, 0) → base.presets if any
  value   → unit; scale = scale (the clamp6 above); presets = serializePresets(config.presets, scale)
  rating  → scale = 0; r = cleanRating(config.rating) → base.rating if any
  (any other inputMethod, e.g. retired 'timer' or null: nothing else)
time    → categories = cleanCategories(config.categories)            // always written, maybe []
list    → choice only: vocab = cleanChoices(config.vocabulary); if vocab.length → vocabulary
dataset → fields = serializeFields(config.fields || []) (always written, maybe [])
          numericKeys = fields with type ∈ NUMERIC_FIELD_TYPES → key
          rollups = serializeRollups(config.rollups || [], numericKeys); if rollups → base.rollups
game    → format = config.format === 'solo' ? 'solo' : 'versus'
          if entryMode && entryMode !== 'generic' → entryMode
          roundFields = serializeFields(config.roundFields || []) (always written)
          rollups as dataset over roundFields' numeric keys
          if config.scoring?.key → scoring = { key, aggregation: agg || 'sum', direction: dir || 'high' }
          if config.resultMode → resultMode
if draft.goal && draft.goal.type → base.goal = draft.goal (as is)
return base
```

Key order of the result (it shows in JSON equality tests but not on the
wire): `name, visibility, description, prompt, icon, color, engagement,
inputMethod, connection, scale|unit..., goal`. Swift compares with sorted keys.

Gotchas:

- `base.inputMethod` is written even when `inputMethod` is `null`
  (`{ inputMethod: null }`): JSON `null`, not absent. A draft can only reach
  `buildFields` with a null input method through `draftFromSpec` with an
  unknown substrate (blocked earlier) or `EMPTY_DRAFT` (no substrate). Keep it
  as `.null` to match `sameValue` tests; the store never creates such a
  tracker (`blockerFor` blocks a nameless draft, `stepBlocker` a kindless one).
- A **project** never gets `goal` (even if the draft carries one) and never
  `connection`.
- Counter: `Number('2.7') || 1` → 2.7 → floor 2 → `entry: { step: 2 }`.
  `config.scale: 3` on a counter is ignored (scale 0).
- Value: the presets are scaled at the value's `scale`; the bench writes
  `scale: '1'` as a string, giving 1.
- `connectionBackfill` is never written.
- Time categories go through `cleanCategories` (bench: 70 dirty items →
  64 unique, first `'Papers'`).

Bench `buildFields` vectors are in section 5.2 (twelve cases).

#### 2.2.7 `blockerFor(d)`

```
if !d?.name?.trim() → 'Name it to continue'
c = d.config || {}
dataset && serializeFields(c.fields || []).length === 0 → (c.fields||[]).length ? 'Name your column to continue' : 'Add a column to continue'
game && serializeFields(c.roundFields || []).length === 0 → (c.roundFields||[]).length ? 'Name your score column to continue' : 'Add a score column to continue'
→ ''
```

#### 2.2.8 `withDefaultGoal(d)`

Returns `d` unchanged (identity) when `d.goal` is truthy or the draft is not
`number`/`toggle`. Else `{ ...d, goal }` with
`(config.polarity || 'good') === 'bad'`:
`{ type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }`,
else `{ type: 'streak', cadence: { frequency: 'daily' } }`.

#### 2.2.9 Kinds (verbatim)

```js
export const NOTE_PRESET = { id: 'note', label: 'Note', blurb: 'Quick lines', icon: 'PenLine', substrate: 'list', inputMethod: 'note', defaults: {} }
const PRESET_FOR = { counter, measurement, yesno, rating, stopwatch, note: NOTE_PRESET, choice, multifield, game, project }  // PRESET_CATALOG by id
export const OPTION_GROUPS = [
  { name: 'Number', options: [
      { id: 'yesno', name: 'Yes or no', sub: 'Meditated, vitamins' },
      { id: 'counter', name: 'A count', sub: 'Glasses of water, pages' },
      { id: 'measurement', name: 'An amount', sub: 'Km run, kg, money' },
      { id: 'rating', name: 'A rating', sub: 'Mood, energy, pain' } ] },
  { name: 'Time', options: [{ id: 'stopwatch', name: 'Time spent', sub: 'Sleep, practice, a clock' }] },
  { name: 'List', options: [
      { id: 'note', name: 'Notes', sub: 'A garden log, a journal' },
      { id: 'choice', name: 'Pick from a list', sub: 'One of your own words, like what you cooked' } ] },
  { name: 'Dataset', options: [{ id: 'multifield', name: 'A form', sub: 'Workouts, meals' }] },
  { name: 'Games', options: [{ id: 'game', name: 'Scores', sub: 'A match at a time: darts, tennis, golf' }] },
  { name: 'Project', options: [{ id: 'project', name: 'A project', sub: 'Steps to a finish line' }] },
].map(g => ({ ...g, options: g.options.map(o => ({ ...o, preset: PRESET_FOR[o.id] })).filter(o => o.preset) })).filter(g => g.options.length)
```

(`textlog`, the composer tile, is in `PRESET_CATALOG` but not offered;
`presetFor('list', 'composer')` therefore falls back to the first list
preset, `note`.)

- `optionForPreset(presetId)`: first option whose `preset.id === presetId`,
  else null.
- `presetFor(substrate, inputMethod)`: first option with
  `preset.substrate === substrate && (preset.inputMethod || null) === (inputMethod || null)`;
  else the first option with that substrate; else null.
  `presetFor('number','value').id === 'measurement'`,
  `presetFor('list','composer').id === 'note'`,
  `presetFor('project', null).id === 'project'`, `presetFor('x','y') === null`.
- `applyPreset(d, p)` → `{ ...d, substrate: p.substrate, inputMethod: p.inputMethod, presetId: p.id, config: { ...(p.defaults || {}) }, connection: null, connectionBackfill: false, goal: null }`.
  The defaults are SHALLOW copies: `defaults.rating`, `defaults.roundFields`
  are shared objects in JS (never mutated). Swift value types copy anyway.
  Defaults per preset are in 01's `PRESET_CATALOG` (`yesno: { polarity: 'good' }`,
  `counter: { step: 1, scale: 0 }`, `measurement: { scale: 0 }`,
  `rating: { rating: { min: 1, max: 5 } }`, `stopwatch: { categories: [] }`,
  `choice: { vocabulary: [] }`, `textlog: {}`, `multifield: { fields: [], rollups: [] }`,
  `game: { format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }], scoring: { key: 'score', aggregation: 'sum', direction: 'high' }, resultMode: 'derived', rollups: [] }`,
  `project: { milestones: [] }`).
- `pickPreset(d, p)`: `d.presetId === p.id ? d : applyPreset(d, p)` (identity
  matters to the UI: re-picking does not re-render).
- `withConnection(d)`: `base = d.substrate === 'number' ? d : applyPreset(d, presetFor('number','value'))`;
  return `{ ...base, connection: d.connection || { metric: 'count', dateField: 'createdAt' } }`.
  A number draft (any input) keeps its input and config.

#### 2.2.10 `draftFromSpec(res)`

```
v = res?.value; if !v?.substrate → null
methods = INPUT_METHODS[substrate] || []
inputMethod = v.inputMethod && methods.includes(v.inputMethod) ? v.inputMethod : methods[0] || null
c = v.config || {}; scale = clamp6(c.scale)
config = {}
if c.unit → config.unit; if scale → config.scale
if c.rating → config.rating = { ...c.rating, labels: c.rating.labels || [] }
if c.categories → config.categories; if c.vocabulary → config.vocabulary
if c.presets → config.presets = deserializePresets(c.presets, scale)
if c.entry?.step != null → config.step = max(1, Math.round(fromStored(c.entry.step, scale)))
dataset → config.fields = toDraftRoundFields(c.fields || []); config.rollups = (c.rollups || []).map(r => ({ id: generateRkey(), key: r.key || '', label: r.label || '', expr: r.expr || '' }))
game    → Object.assign(config, presetFor('game','scorecard')?.defaults || {})        // format, roundFields, scoring, resultMode, rollups
          config.roundFields = c.fields?.length ? toDraftRoundFields(c.fields) : toDraftRoundFields(config.roundFields || [])
project → config.milestones = []
return { ...EMPTY_DRAFT, substrate, inputMethod, presetId: presetFor(substrate, inputMethod)?.id || null,
  name: v.name || '', description: v.description || '', color: v.color || '',
  visibility: v.visibility ∈ {public, unlisted} ? v.visibility : undefined,
  engagement: v.engagement || '', config, connection: c.connection || null, goal: v.goal || null }
```

Note: `c.entry` min/max are NOT carried (spec bounds other than step are
lost through a paste; data-map §7.1 "known lossy"). `config.color` from the
parser is ignored (only `v.color`). Prompt and icon are not in a spec.

#### 2.2.11 `specReadBack(d)` → `[key, value][]`

```
scale = clamp6(d.config?.scale); unit = (d.config?.unit || '').trim()
method = INPUT_METHOD_META[d.inputMethod]?.label
out = [['name', d.name || 'Unnamed'], ['kind', `${d.substrate}${method ? ` · ${method.toLowerCase()}` : ''}`]]
if unit || scale → ['unit', `${unit || 'none'}${scale ? ` · step ${1 / 10 ** scale}` : ''}`]     // 1/10**1 = 0.1 (jsNumberString)
presets = serializePresets(d.config?.presets, scale) → ['quick picks', presets.map(p => formatNum(fromStored(p.value, scale))).join(' · ')]
categories non-empty → ['categories', join ' · ']; vocabulary → ['choices', ...]
columns = serializeFields(d.config?.fields || []) non-empty → ['columns', labels join ' · ']
d.goal → ['goal', goalLine(d.goal, scale, d.substrate)]
d.connection?.collection → ['connection', `${collection} · ${metric || 'count'}`]
['colour', labelOf(d.color) ? labelName(lab) : 'None']
['who sees it', public → 'Public', unlisted → 'Off your profile', else 'Your default']
```

`1 / 10 ** 3` = `0.001`; `1 / 10 ** 6` = `0.000001` (jsNumberString gives
`0.000001`, not `1e-6`; JS switches to exponent only below `1e-6`).

#### 2.2.12 `presetGoal` (private) and `draftFromPreset(p, { now })`

```
presetGoal(g, scale, now):
  !g || !g.type → undefined
  streak → cadence = { frequency: g.frequency || 'daily' }; if g.timesPerPeriod > 1 → timesPerPeriod; if g.rate != null → rate
           return { type: 'streak', cadence }
  reach  → basis = g.basis || 'value'
           goal = { type: 'reach', basis, aggregation: g.aggregation || 'sum', direction: g.direction || 'increase' }
           if g.key → key
           if g.targetValue != null → targetValue = basis === 'count' ? Math.round(g.targetValue) : toStored(g.targetValue, scale)
           if g.dueInDays → deadline = new Date(now.getTime() + dueInDays * 86400000).toISOString()   // raw ms, not calendar days
  other  → undefined
```

```
draftFromPreset(p, { now = new Date() }):
  if !p?.substrate → null
  scale = number && inputMethod !== 'rating' ? clamp6(Math.trunc(Number(p.scale) || 0)) : 0
  number  → unit; scale (if non-zero); rating → config.rating = { min: r.min ?? 1, max: r.max ?? 5, labels: r.labels || [] }
            presets (array, non-empty) → deserializePresets(p.presets, scale)
  time    → inputMethod = 'clock'; categories = p.categories || []
  list    → inputMethod = p.inputMethod || 'composer'; vocabulary (array, non-empty)
  dataset → inputMethod = 'form'; fields = toDraftRoundFields(p.fields || []); rollups → rows with fresh ids
  game    → inputMethod = 'scorecard'; format = solo ? 'solo' : 'versus'; entryMode if any;
            roundFields = toDraftRoundFields(p.roundFields || []); rollups rows; scoring = { ...p.scoring } if key;
            resultMode = p.resultMode || 'derived'
  project → inputMethod = null; milestones = (p.milestones || []).map(title => ({ id: generateRkey(), title }))
  goalScale = number ? scale : dataset ? clamp6(trunc(Number(p.goal?.scale) || 0)) : 0
  goal = project ? undefined : presetGoal(p.goal, goalScale, now)
  if goal.type === 'reach' && (list || game) → goal = { ...goal, basis: 'count' }
  return { ...EMPTY_DRAFT, substrate, inputMethod, presetId: presetFor(substrate, inputMethod)?.id || null,
           name: p.name || '', description: list ? p.description || '' : '', icon: p.icon || '', color: p.color || '',
           config, connection: number && p.connection ? p.connection : null, goal: goal || null }
```

Gotchas: a number preset with no `inputMethod` keeps `inputMethod = null`
(none in the catalogue); a rating's goal target is scaled at 0 (ratings are
whole numbers); only list presets carry `description`; the raw
`p.connection` is passed to `buildFields`, which `cleanConnection`s it and
stamps `connectedAt = now`.

`presetFields(p, { now })` = `d ? buildFields(d, { now }) : null`. The full
catalogue's outputs are in section 2.33.3.

#### 2.2.13 Read-backs (exact)

```js
const PERIOD_DAYS = { day: 1, daily: 1, week: 7, weekly: 7, month: 30, monthly: 30, year: 365, yearly: 365 }
const PERIOD_WORD = { day: 'a day', daily: 'a day', week: 'a week', weekly: 'a week', month: 'a month', monthly: 'a month', year: 'a year', yearly: 'a year' }
```

- `draftGoalPeriod(goal)`: null for no goal; `goal.period` when set (any
  string, incl. `'rolling'`); streak/limit → `cadence?.frequency || 'daily'`;
  reach + `mean` → `'week'`; else null (all time).
- `previewPace(goal, scale = 0, unit = '', substrate = '')`: null unless
  reach/limit with `targetValue != null`; `target = fromStored(targetValue, scale)`;
  null unless finite and `> 0`; `period = draftGoalPeriod(goal)`, null when
  none; `days = aggregation === 'mean' ? 1 : PERIOD_DAYS[period] || 7`
  (`'rolling'` → 7); `per = target / days`; label: time →
  `${formatDurationPadded(Math.round(per))} a day`, else
  `${formatNum(Math.round(per * 10) / 10)}${unit ? ` ${unit}` : ''} a day`.
  Returns `{ pace: per, label }`.
- `goalFigure(draft, value)` (private): time → `formatDurationPadded(value)`;
  else `formatNum(fromStored(value, number ? clamp6(config.scale) : 0))`.
- `realTarget(goal)` (private): `Number(targetValue)` finite and `> 0`, else null.
- `summaryLine(draft, { substrateLabel })`: parts = trimmed name (or
  `substrateLabel` when non-empty), trimmed unit, `labelName(labelOf(color))`
  when a label, then the goal words: streak →
  `streak ${PERIOD_WORD[cadence.frequency || 'daily'] || 'a day'}`; reach with
  a real target → mean: `average ${fig} a day`, else
  `reach ${fig}${per ? ` ${per}` : ''}` where `per = PERIOD_WORD[draftGoalPeriod(g)]`;
  limit with a real target → `under ${fig}`; range → `a range`. Joined by
  `' · '`.
- `previewReading(draft)`: no `goal?.type` → `'No goal yet'`; streak:
  `every = PERIOD_WORD[freq || 'daily'] || 'a day'`; `times = Number(timesPerPeriod) || 1`;
  `times > 1 ? `${times} times ${every}` : `Every ${every.replace(/^an? /, '')}``
  ("Every day", "Every week"); reach/limit with a real target:
  `u = time || !unit ? '' : ` ${unit}``; mean reach → `${fig}${u} a day on average`;
  else `${limit ? 'Under ' : ''}${fig}${u}${per ? ` ${per}` : ''}`; range →
  `unit ? `Inside a range · ${unit}` : 'Inside a range'`; else `'No goal yet'`.
- `namePlaceholder(substrate, inputMethod)`:
  `{ toggle: 'Floss', counter: 'Water', value: 'Run', rating: 'Mood', clock: 'Reading', note: 'Garden log', composer: 'Journal', choice: 'Workout', form: 'Strength', scorecard: 'Darts' }[inputMethod] || (substrate === 'project' ? 'Kitchen reno' : 'Tracker')`.

### 2.3 `trackerForm.js`

#### 2.3.1 Kinds (verbatim)

```js
export const KINDS = [
  { id: 'yesno', title: 'Yes or no', sub: 'Meditated, vitamins', icon: 'yesNo', presetId: 'yesno' },
  { id: 'count', title: 'A count', sub: 'Glasses of water, pages', icon: 'count', presetId: 'counter' },
  { id: 'amount', title: 'An amount', sub: 'Km run, kg, money', icon: 'amount', presetId: 'measurement' },
  { id: 'rating', title: 'A rating', sub: 'Mood, energy, pain', icon: 'rating', presetId: 'rating' },
  { id: 'time', title: 'Time spent', sub: 'Sleep, practice, a clock', icon: 'time', presetId: 'stopwatch' },
  { id: 'notes', title: 'Notes', sub: 'A garden log, a journal', icon: 'notes', presetId: 'note' },
  { id: 'form', title: 'A form', sub: 'Workouts, meals', icon: 'form', presetId: 'multifield' },
  { id: 'project', title: 'A project', sub: 'Steps to a finish line', icon: 'project', presetId: 'project' },
  { id: 'game', title: 'A game', sub: 'Darts, tennis, golf', icon: 'trophy', presetId: 'game' },
]
export const AUTO_KIND = { id: 'auto', title: 'From another app', sub: 'Logs itself from Bluesky posts or teal.fm plays', icon: 'plug' }
export const NOTE_STYLES = [ { value: 'note', label: 'A line' }, { value: 'composer', label: 'A page' }, { value: 'choice', label: 'Pick a word' } ]
export const NUMBER_INPUTS = [ { value: 'toggle', label: 'Yes or no' }, { value: 'counter', label: 'A count' }, { value: 'value', label: 'An amount' }, { value: 'rating', label: 'A rating' } ]
```

`icon` values are DesignSystem icon names (10-design-system.md).

- `kindOf(draft)`: no substrate → null. number: `draft.connection` truthy →
  `'auto'`; toggle → `'yesno'`; counter → `'count'`; rating → `'rating'`;
  anything else (value, timer, null) → `'amount'`. time → `'time'`, list →
  `'notes'`, dataset → `'form'`, project → `'project'`, game → `'game'`,
  else null.
- `seedConfig(d)` (private): copy config; dataset with no fields →
  `fields = [blankField()]`; game → `roundFields = toDraftRoundFields(roundFields || [])`
  (always, so catalogue stored shapes become rows); project with no
  milestones → `[{ id: generateRkey(), title: '' }]`.
- `blankField()` = `{ id: generateRkey(), key: '', label: '', type: 'number', unit: '', scale: 0, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: false }`.
- `pickKind(draft, kindId)`: `d = draft || EMPTY_DRAFT`; `kindOf(d) === kindId`
  → `d` (identity); `'auto'` → `base = (number && value) ? d : applyPreset(d, presetFor('number','value'))`,
  return `withConnection(base)` (a number toggle draft becomes an amount);
  unknown id → `d`; else `preset = presetById(kind.presetId)`
  (`{ yesno: number/toggle, counter: number/counter, measurement: number/value, rating: number/rating, stopwatch: time/clock, note: list/note, multifield: dataset/form, project: project/null, game: game/scorecard }`
  through `presetFor`) → `seedConfig(applyPreset(d, preset))`.
- `setNoteStyle(draft, method)`: unchanged (identity) unless list and
  `method ∈ INPUT_METHODS.list`; config copy, choice with no vocabulary →
  `vocabulary = []`; returns `{ ...draft, inputMethod: method, presetId: presetFor('list', method)?.id || draft.presetId, config }`.
- `inputWords(draft)`: notes → the `NOTE_STYLES` label for its input, else
  `'A line'`; auto → `'Counted from another app'`; else `KIND_BY_ID[k]?.title || 'A tracker'`.

#### 2.3.2 Precision

- `precisionOptions(current = 0)`: `[{0,'5'},{1,'5.2'},{2,'5.25'}]`, plus
  `{ value: s, label: (5.25).toFixed(s) }` when `clamp6(current) > 2`
  (`'5.250'`, ...). `toFixed` here is exact (5.25 is representable).
- `setPrecision(draft, scale)`: `from = clamp6(draft?.config?.scale)`,
  `to = clamp6(scale)`; equal → identity; else goal rescaled, `config.scale = to`.
- `rescaleGoal(goal, from, to)`: identity when `!goal || from === to`; copy;
  for `targetValue`, `min`, `max`, `startValue` when `!= null` and
  `Number.isFinite(Number(v))`: `toStored(fromStored(Number(v), from), to)`.
  `{ min: 70, max: 90 }` from 1 to 0 → `{ min: 7, max: 9 }`; 20 at 0 → 200 at 1.

#### 2.3.3 Blockers

```
createBlocker(d):
  if kindOf(d) === 'auto': why = connectionBlocker(d.connection || {}); if why → `${why} to continue`
  base = blockerFor(d); if base → base
  number + rating: r = d.config?.rating; if r && !cleanRating(r) → 'Make the top of the range higher than the bottom'
  dataset:
    rows = config.fields || []; keys = numericFieldKeys(rows)
    for r of config.rollups || []: label = String(r.label||'').trim(); expr = String(r.expr||'').trim()
       if !label && !expr: continue
       if !expr || !isValidExpr(expr, keys) → `Fix how ${label || 'the total'} is worked out, or remove it`
    g = d.goal; if g?.type && basis ∈ {field, rollup}:
       live = field ? keys : (serializeRollups(config.rollups || [], keys) || []).map(r => r.key)
       if !live.includes(g.key) → 'Choose what the goal measures'
  → ''
settingsBlocker(d, { storedKeys = new Set() }):
  !String(d?.name || '').trim() → 'Name it to save'
  rows = dataset ? config.fields : game ? config.roundFields : []
  rows.some(r => r.key && storedKeys.has(r.key) && !String(r.label||'').trim()) → 'Name every column that holds data'
  return createBlocker(d).replace(/ to continue$/, ' to save')
```

Note `connectionBlocker({})` with no collection is `'Pick where it counts from'`
(the connection object exists in an auto draft), and the create flow appends
`' to continue'`.

#### 2.3.4 `removedParts(tracker, draft)`

game: `keys = Set(serializeFields(draft.config.roundFields).map(key))`;
`columns = (v.roundFields || []).filter(f => f?.key && !keys.has(f.key)).map(f => f.label || f.key)`,
`totals: []`. Not dataset → `{ columns: [], totals: [] }`. Dataset:
`keys` from `serializeFields(rows)`; `totals` = keys of
`serializeRollups(draft rollups, numericFieldKeys(rows)) || []`;
`columns = v.fields.filter(f => !keys.has(f.key)).map(label || key)`;
`totals = v.rollups.filter(r => !totals.has(r.key)).map(label || key)`.

#### 2.3.5 `setColumns`, `setTotals` (key following)

```
IDENT = /[A-Za-z_][A-Za-z0-9_]*/g
setColumns(draft, rows):
  before = Map(draft.config.fields.filter(r => r.id).map(r => [r.id, (r.key||'').trim() || slug(r.label)]))
  moved = Map; for r of rows: was = before.get(r.id); now = (r.key||'').trim() || slug(r.label); if was && now && was !== now → moved.set(was, now)
  config = { ...config, fields: rows }; goal = draft.goal || null
  if moved.size:
    rollups (array) → each expr = String(expr||'').replace(IDENT, w => moved.get(w) || w)
    goal.basis === 'field' && moved.has(goal.key) → goal = { ...goal, key: moved.get(goal.key) }
  return { ...draft, config, goal }
setTotals(draft, rows):
  before = same over config.rollups
  goal: basis === 'rollup' → for r of rows: was = before.get(r.id); now = key||slug(label); if was && was === goal.key && now && now !== was → goal.key = now
  return { ...draft, config: { ...config, rollups: rows }, goal }
```

Gotcha: the renamed key rides on `r.key` when the editor keeps it in sync;
a stored column keeps its key (the editor sets `key`), a new one follows
`slug(label)` because its `key` is `''`. The `IDENT` replace rewrites every
identifier in the expression, including identifiers that only look like
keys (fine: `moved` only maps real old keys). Swift: a manual scanner of
`[A-Za-z_][A-Za-z0-9_]*` runs, replacing via the map.

#### 2.3.6 `setPolarity`, `copyName`, `folderChoices`

```
setPolarity(draft, polarity):
  p = polarity === 'bad' ? 'bad' : 'good'
  d = { ...draft, config: { ...config, polarity: p } }
  defaults = ['good','bad'].map(x => withDefaultGoal({ ...draft, goal: null, config: { ...config, polarity: x } }).goal)
  if !draft?.goal || defaults.some(g => g && sameValue(g, draft.goal)) → withDefaultGoal({ ...d, goal: null })
  → d
copyName(name): base = String(name || '').trim() || 'Tracker'; `${clampText(base, 95, 195).trimEnd()} copy`
folderChoices(folders, { tracker = null, inSpace = false }):
  if inSpace || tracker?.space → []
  folders.filter(f => f?.uri && !f.space && sameRepo(f, tracker || { space: null }))
```

`defaults` for a non-toggle draft are `null` (withDefaultGoal leaves `goal:
null`), so a counter with no goal still ends up `withDefaultGoal` (which
leaves it null): harmless. `trimEnd` = JS whitespace set at the end.
`copyName('x'.repeat(100))` is 100 graphemes ending `' copy'`.

#### 2.3.7 Steps (verbatim)

```js
export const STEPS = [
  { id: 'kind', path: '', title: 'What kind', hint: '' },
  { id: 'details', path: 'details', title: 'Details', hint: '' },
  { id: 'goal', path: 'goal', title: 'Goal', hint: 'Optional' },
  { id: 'who', path: 'who', title: 'When and who', hint: 'Check-in and sharing' },
]
export const ONE_PAGE = 'all'
```

- `stepForPath(rest)`: strip leading/trailing slashes; `'all'` → `'all'`;
  the step with that `path` → its id; else null (`''` → `'kind'`).
- `pathForStep(id)`: `'all'` → `'all'`; the step's path ?? `''`.
- `stepBlocker(stepId, d)`: kind → `d?.substrate ? '' : 'Pick a kind to continue'`;
  details → `createBlocker(d)`; else `''`.
- `reachableStep(stepId, d)`: unknown → `'kind'`; the first earlier step with
  a blocker; else `stepId`.
- `stepValue(stepId, d, { visibility, space })`: kind → the kind's title;
  details → trimmed name; goal → `d.goal.type ? goalLineFor(d.goal, shapeOf(d)) : 'No goal'`;
  who → `space ? 'A private space' : VISIBILITY[visibility || d.visibility || 'unlisted']?.title || ''`.

#### 2.3.8 Ideas search

```
norm(s) = String(s || '').toLowerCase().normalize('NFKD').replace(/[̀-ͯ]/g, '')
searchIdeas(query, presets, limit = 6):
  q = norm(query).trim(); if q.length < 2 → []                 // UTF-16 length
  list = Array.isArray(presets) ? presets : Object.values(presets || {})    // PRESETS insertion order
  for p of list: if !p?.name || !p.substrate: continue
    name = norm(p.name); if seen.has(name): continue
    words = name.split(/[^a-z0-9]+/)
    score = name.startsWith(q) ? 4 : words.some(w => w.startsWith(q)) ? 3 : name.includes(q) ? 2
          : norm([p.unit, p.blurb, p.description, ...(p.categories||[]), ...(p.vocabulary||[])].filter(Boolean).join(' ')).includes(q) ? 1 : 0
    if !score: continue
    seen.add(name); scored.push({ p, score })
  sort: b.score - a.score || a.p.name.length - b.p.name.length || a.p.name.localeCompare(b.p.name)
  return first `limit` presets
```

Only matched names enter `seen`, so a later preset with the same normalized
name is skipped only when an earlier one matched. Name length is UTF-16.
`searchIdeas('water', PRESETS)[0].name === 'Water'`.

- `draftFromIdea(preset, { now })` = `seedConfig(draftFromPreset(preset))` or null.
- `ideaWords(preset)`: `d = draftFromPreset(preset)` (clock read: only for a
  deadline it ignores); kind title; `unit ? `${kind} · ${unit}` : kind`.

#### 2.3.9 `shapeOf(d)` and `questionFor(shape)`

```
shapeOf(d): if !d?.substrate → { substrate: null }
  v = buildFields(d)                       // NB: reads the real clock for project startDate/connectedAt (ignored here)
  { substrate, inputMethod: dataset ? 'form' : d.inputMethod || null, name: v.name || '', unit: v.unit || '', scale: v.scale || 0,
    rating: v.rating || (d.inputMethod === 'rating' ? { min: 1, max: 5 } : null),
    fields: v.fields || v.roundFields || [], rollups: v.rollups || [], presets: v.presets || [],
    categories: v.categories || [], vocabulary: v.vocabulary || [], milestones: v.milestones || [],
    connection: v.connection || null, step: v.entry?.step || 1 }
questionFor(shape) = checkinFlow.questionFor({ substrate: shape?.substrate,
    value: { name: (shape?.name || '').trim() || 'It', unit: shape?.unit || '', inputMethod: shape?.inputMethod || undefined, vocabulary: shape?.vocabulary || [] } })
```

`questionFor` vectors (04's `checkinFlow.questionFor`): amount `Run`/`km` →
`'How many km today?'`; yes/no `Meditate` → `'Meditate today?'`.

#### 2.3.10 `previewModel(d, { subtitle = 'No goal yet' })` (exact)

```
s = shapeOf(d); name = s.name || 'Your tracker'; color = labelOf(d?.color) || 'grey'
question = (d?.prompt || '').trim() || questionFor({ ...s, name })
unit = s.unit
pickWords = s.presets.slice(0, 2).map(p => `${formatNum(fromStored(p.value, s.scale))}${unit ? ` ${unit}` : ''}`)
defaults: card = { kind: 'yesno' }, action = 'Log', tile = { value: '0', unit: 'this week', chart: 'bars' }
k = kindOf(d)
yesno  → card { kind: 'yesno' }; action 'Done'; tile { value: '0', unit: 'days in a row', chart: 'boxes' }
count  → card { kind: 'count', value: '0', unit, picks: pickWords }; action `+${s.step || 1}`
         target = paceFor({ substrate: 'number', value: { inputMethod: 'counter', scale: s.scale, goal: d.goal?.type ? d.goal : undefined } })
         tile = target ? { value: '0', unit: unit ? `${unit} today` : 'today', chart: 'ring', max: Math.round(target * 10) / 10 }
                       : { value: '0', unit: unit ? `${unit} today` : 'today', chart: 'bars' }
amount → card { kind: 'amount', value: (0).toFixed(clamp6(s.scale)), unit, picks: pickWords }; action 'Log'
         tile { value: zero, unit: unit ? `${unit} this week` : 'this week', chart: 'bars' }
auto   → card { kind: 'auto', source: s.connection?.collection ? sourceOf(collection).name : '' }; action ''
         tile { value: '', unit: '', note: 'Fills in once it’s made', chart: 'bars' }        // U+2019
rating → min = Number(s.rating?.min ?? 1); max = Number(s.rating?.max ?? 5); labels = s.rating?.labels || []
         words = []; for n = min..max while words.length < 10: words.push(labels[n - min] || String(n))
         card { kind: 'rating', words }; action 'Rate'; tile { value: '–', unit: 'this week', chart: 'line' }   // U+2013
time   → card { kind: 'time', value: '0:00', picks: s.categories.slice(0, 2) }; action 'Start'; tile { value: '0m', unit: 'this week', chart: 'bars' }
notes  → card = choice ? { kind: 'choice', picks: s.vocabulary.slice(0, 3) } : { kind: 'note' }; action 'Log'
         tile { value: '', unit: 'Nothing written yet', chart: 'quote' }
form   → card { kind: 'form', rows: s.fields.slice(0, 4).map(f => f.label) }; action 'Log'; tile { value: '0', unit: 'this week', chart: 'session' }
game   → card { kind: 'game', rows: s.fields.slice(0, 3).map(f => f.label) }; action 'Open'; tile { value: '0', unit: 'played', chart: 'none' }
project→ steps = draftSteps(d); done = steps.filter(m => m.done).length
         card { kind: 'project', rows: steps.filter(m => !m.done).slice(0, 3).map(m => m.title) }; action 'Open'
         tile = steps.length ? { value: String(done), unit: `of ${steps.length} steps`, chart: 'steps', steps: steps.length, done }
                             : { value: '', unit: '', note: 'No steps yet', chart: 'none' }   // the board's own empty tile, never "0 of 0"
return { name, color, question, card, row: { subtitle, action }, tile }
```

`draftSteps(d)` = `config.milestones.map(m => ({ ...m, title: String(title||'').trim() })).filter(m => m.title)`
(the DRAFT rows, so a `done: true` from `draftFromTracker` counts).

#### 2.3.11 `autoPreviewTile(facts, { connection, unit, importPast })`

```
if !facts || !facts.records || !facts.days → null
metric = connection?.metric || 'count'; source = sourceOf(connection?.collection)
words(n) = metric === 'count' ? recordsWords(n, source) : `${formatNum(n)}${unit ? ` ${unit}` : ''}`
today = Number(facts.today) || 0
last = (facts.last7 || []).length - 1
values = facts.last7.map((v, i) => importPast || i === last ? (v == null ? null : Number(v) || 0) : null)
week = values.reduce((n, v) => n + (v || 0), 0)
todayWords = words(today); unitWord = todayWords.replace(/^[\d,.\s]+/, '')
return { value: formatNum(today), unit: unitWord,
  note: importPast ? `Today. ${words(week)} in the last 7 days` : 'Today, its first day',
  values, subtitle: `${todayWords} today · automatic`,
  summary: importPast ? `${todayWords} today, ${words(week)} in the last 7 days` : `${todayWords} today` }
```

The unit is cut off the formatted words with `[\d,.\s]`: ASCII digits,
but JS `\s` is Unicode whitespace even without the `u` flag, so a group
separator of U+00A0 or U+202F (fr-FR) is cut too (see Build corrections).

#### 2.3.12 `goalLineFor(goal, shape = {})` (exact)

```
if !goal?.type → ''
time = shape.substrate === 'time'
scale = dataset ? goalScaleOf({ fields: shape.fields }, goal) : goal.basis === 'count' ? 0 : shape.scale || 0
unit = time ? '' : shape.unit || ''
if dataset && basis === 'field' → unit = (shape.fields || []).find(f => f.key === goal.key)?.unit || ''
bare(raw) = time ? formatDurationPadded(Math.max(0, Math.round(Number(raw) || 0)))
                 : formatNum(Math.round(fromStored(Number(raw) || 0, scale) * 1000) / 1000)
fig(raw) = unit ? `${bare(raw)} ${unit}` : bare(raw)
PERIOD_A = { day: 'a day', week: 'a week', month: 'a month', year: 'a year', daily: 'a day', weekly: 'a week', monthly: 'a month', yearly: 'a year' }
streak → times = Number(cadence?.timesPerPeriod) || 1; per = PERIOD_A[freq || 'daily'] || 'a day'
         times > 1 ? `${times} times ${per}` : `Every ${per.replace(/^an? /, '')}`
range  → `${bare(goal.min ?? 0)} to ${fig(goal.max ?? 0)}`
limit  → per = PERIOD_A[cadence?.frequency || 'daily'] || 'a day'
         !Number(targetValue) ? `Not once ${per}` : `Under ${fig(targetValue ?? 0)} ${per}`
reach:
  basis === 'count' || list || game → n = max(0, floor(Number(targetValue) || 0))
     noun = game ? (1 ? 'game' : 'games') : dataset ? ('row'|'rows') : ('entry'|'entries')
     `${formatNum(n)} ${noun} in all`
  t = fig(targetValue ?? 0)
  mean   → `${t} a day on average`
  latest → per = PERIOD_A[goal.period] || PERIOD_A[cadence?.frequency] || (shape.inputMethod === 'counter' ? 'a day' : '')
           per ? `${t} ${per}` : `${t}, the latest one`
  else (sum or absent aggregation) → goal.period && PERIOD_A[period] ? `${t} ${PERIOD_A[period]}, in total` : `${t} in all`
```

Note an absent aggregation falls into the sum branch here (the goal engine
treats absent as `latest`; this line says "in all"). Keep.

#### 2.3.13 `defaultGoal(type, shape = {})` (exact)

```
sub = shape.substrate; scale = number ? shape.scale || 0 : 0; isRating = number && inputMethod === 'rating'
real(n) = toStored(n, scale)
streak → { type: 'streak', cadence: { frequency: dataset || game ? 'weekly' : 'daily' } }
reach  → list|game → { type: 'reach', basis: 'count', targetValue: 10 }
         time      → { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 5 * 3600, period: 'week', scope: 'current' }
         rating    → null
         toggle    → { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 5, period: 'week', scope: 'current' }
         dataset   → null
         else      → { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: real(counter ? 8 : 10), period: counter ? 'day' : 'week', scope: 'current' }
range  → rating || dataset → null; else { type: 'range', min: real(1), max: real(10) }
limit  → time → { type: 'limit', targetValue: 3600, direction: 'decrease', cadence: { frequency: 'daily' } }
         rating || dataset → null
         else { type: 'limit', targetValue: real(toggle ? 0 : 2), direction: 'decrease', cadence: { frequency: 'daily' } }
else null
```

#### 2.3.14 `VISIBILITY` (verbatim)

```js
export const VISIBILITY = {
  public: { title: 'Public', description: 'On your profile and in the feed. Like a Bluesky post, anyone can read it.' },
  unlisted: { title: 'Off your profile', description: 'Kept out of the feed and off your profile. Still public data, like an unlisted link.' },
  space: { title: 'A private space', description: "Only you, or a group you pick. It can't be moved out later." },   // ASCII apostrophe
}
```

#### 2.3.15 Check-ins

- `checkinsWith(checkins, uri)`: `!uri` → `[]`; ids of check-ins whose
  `trackers` include `uri`, in the given order.
- `membershipToggles(before = [], after = [])`: `[...after not in before, ...before not in after]`.
- `checkinTitle(c)` (trackerForm): trimmed name → `${name} check-in`, else
  `'Check-in'`. (homeModel's `checkinTitle` falls back to `'Your check-in'`;
  boardGroups builds `${name || 'Your'} check-in` without trimming.)
- `checkinWhen(checkin, device = {})`:

```
sc = checkin?.schedule || {}
kind = sc.kind ∈ {anytime, times, random, count} ? sc.kind : 'anytime'
count = max(1, trunc(Number(sc.count) || 1)); howMany = { 1: 'Once', 2: 'Twice' }[count] || `${count} times`
paused (checkin.paused truthy) → 'Paused'           // checked AFTER computing, before kinds
times  → device.times non-empty ? device.times.join(' · ') : 'Times not set here'
random → w = device.window; w?.from && w?.to ? `${howMany} between ${w.from} and ${w.to}` : `${howMany} a day`
count  → `${howMany} a ${sc.period === 'week' ? 'week' : 'day'}`
anytime→ 'When you start it'
```

#### 2.3.16 `draftFromTracker(tracker)` (exact)

```
v = tracker?.value || {}; substrate = substrateOf(tracker); if !substrate → { ...EMPTY_DRAFT }
methods = INPUT_METHODS[substrate] || []
inputMethod = dataset ? 'form' : project ? null : methods.includes(v.inputMethod) ? v.inputMethod : methods[0] || null   // 'timer' → 'toggle'!
scale = clamp6(v.scale)            // trackerForm's clamp6 (truncating)
number  → if v.unit → unit; config.scale = scale (always); if v.entry?.step != null → step = max(1, round(Number(step) || 1))
          config.presets = deserializePresets(v.presets, scale) (always, maybe [])
          rating → config.rating = { min: r?.min ?? 1, max: r?.max ?? 5, labels: [...(r?.labels || [])] }
time    → categories = [...(v.categories || [])]
list    → vocabulary = [...(v.vocabulary || [])]
dataset → fields = fieldsToRows(v.fields); rollups = rollupsToRows(v.rollups)
game    → format = solo ? 'solo' : 'versus'; entryMode if any; roundFields = fieldsToRows(v.roundFields); rollups; scoring copy if key; resultMode if any
project → milestones = (v.milestones || []).map(m => ({ id: m.id, title: m.title || '', trackerUri: m.trackerUri, done: m.trackerUri ? undefined : !!m.done }))
          targetDate = isoToDate(v.targetDate)            // local day or ''
return { ...EMPTY_DRAFT, substrate, inputMethod, presetId: presetFor(substrate, inputMethod)?.id || null,
  name: v.name || '', description: v.description || '', prompt: v.prompt || '', icon: v.icon || '',
  color: labelOf(v.color) || '',                      // normalized (a legacy hex becomes its label)
  visibility: v.visibility === 'public' ? 'public' : 'unlisted',   // ALWAYS set (never undefined)
  engagement: v.engagement || '', space: tracker.space || null, config,
  connection: v.connection || null, goal: v.goal || null }
```

Gotcha: a retired number input `'timer'` reads back as `methods[0]`
(`'toggle'`), not `'value'`; `settingsPatch` then holds `inputMethod` to the
stored value only when locked (entries exist). Keep (open question 4).

#### 2.3.17 `locksFor(tracker, count = 0)`

```
n = max(0, Number(count) || 0); on = n > 0
{ count: n, inputMethod: on, scale: on && number, ratingRange: on && number && v.inputMethod === 'rating',
  fieldKeys: on && (dataset || game) ? Set(((game ? v.roundFields : v.fields) || []).map(f => f.key)) : Set(),
  game: on && game }
```

#### 2.3.18 `settingsPatch(initial, draft, tracker, locks = locksFor(tracker, 0))` (exact)

```
now = new Date(0)                       // so project startDate/connectedAt compare equal
a = buildFields(initial, { now }); b = buildFields(draft, { now }); cur = tracker?.value || {}
NOT_IN_PATCH = { goal, visibility, engagement, connection, milestones, startDate }
GAME_KEYS = { format, entryMode }
for k of union(keys(a), keys(b)) (a's keys first, then b's new ones):
  skip NOT_IN_PATCH; skip GAME_KEYS when locks.game; skip when sameValue(a[k], b[k])
  skip inputMethod when locks.inputMethod; skip scale when locks.scale
  patch[k] = b[k]                        // absent in b → JS undefined → REMOVE
if 'name' in patch && !String(patch.name || '').trim() → delete patch.name
if 'entry' in patch:
  keep = { ...(cur.entry || {}) }; delete keep.step
  next = { ...keep, ...(patch.entry || {}) }
  patch.entry = keys(next).length ? next : undefined          // undefined = remove
if 'rating' in patch && locks.ratingRange && cur.rating:
  patch.rating = { ...(patch.rating || {}), min: cur.rating.min, max: cur.rating.max }
for k of ['fields', 'roundFields']: if k in patch && locks.fieldKeys.size:
  stored = Map(cur[k].map(f => [f.key, f]))
  patch[k] = patch[k].map(f => { old = locks.fieldKeys.has(f.key) ? stored.get(f.key) : null
     if !old → f; out = { ...f, type: old.type }; old.scale != null ? out.scale = old.scale : delete out.scale; return out })
if 'scoring' in patch && locks.game && cur.scoring?.key:
  next = { ...(patch.scoring || cur.scoring), key: cur.scoring.key }
  cur.scoring.aggregation !== undefined ? next.aggregation = cur.scoring.aggregation : delete next.aggregation
  sameValue(next, cur.scoring) ? delete patch.scoring : patch.scoring = next
return patch
```

Gotchas:

- "a key the edit removes is `undefined`": with `b[k]` absent, `patch[k] =
  undefined`, and the test asserts `'prompt' in locked && locked.prompt ===
  undefined`. Swift: `RecordPatch.set(k, nil)` (removal), and
  `patch.touches("prompt") == true`.
- `delete patch.name` makes it untouched (not removed).
- `patch.entry = undefined` when the merged `entry` is empty: a removal.
  Counter step 2 with stored `{ step: 1, max: 30 }` → `{ max: 30, step: 2 }`.
  A counter whose step goes back to 1: `b.entry` absent → `patch.entry =
  undefined` → merged `{ ...keep }` (the stored guardrails without `step`).
- Field locks look at `old.type`/`old.scale` from the STORED record; a stored
  field with no `scale` deletes `scale` from the patched field.

#### 2.3.19 `previewTracker(tracker, draft, fields = {})`

```
if !tracker || !draft → tracker || null
stored = tracker.value || {}; value = { ...stored, ...(fields || {}) }     // a patch removal (undefined) removes the key
value.goal = draft.goal?.type ? draft.goal : undefined
if !tracker.space && (draft.visibility || 'unlisted') !== (stored.visibility || 'unlisted') → value.visibility = public ? 'public' : 'unlisted'
if tracker.substrate === 'project' → value.milestones = mergeMilestones(stored.milestones, draft.config?.milestones)
return { ...tracker, value }
```

`{ ...stored, ...fields }` with a `fields` key whose value is `undefined`
yields a key with value `undefined`, which every reader treats as absent:
Swift applies the patch's removals. Note `tracker.substrate` (not
`substrateOf`).

#### 2.3.20 `draftChanged(initial, draft)`

Over the union of `buildFields(initial, { now: epoch })` and
`buildFields(draft, ...)` keys, skipping `startDate`, `milestones`,
`connection`: any `!sameValue` → true. The goal, visibility and engagement
ARE compared here (unlike `settingsPatch`).

#### 2.3.21 `mergeMilestones(stored = [], rows = [])` (exact)

```
byId = Map(stored.filter(m => m?.id).map(m => [m.id, m]))
rows.filter(r => byId.has(r.id) || String(r.title || '').trim() || r.trackerUri)
    .map((r, i) => {
      old = byId.get(r.id)
      title = clampText(String(r.title || '').trim(), 200, 400).trim()
      if old && 'trackerUri' in r && (r.trackerUri || null) !== (old.trackerUri || null):
         { done, doneAt, trackerUri, ...keep } = old
         base = { ...keep, title: title || old.title || 'Milestone', order: i }
         return r.trackerUri ? { ...base, trackerUri: r.trackerUri } : { ...base, done: false }
      if old → { ...old, title: title || old.title || 'Milestone', order: i }
      m = { id: r.id || generateRkey(), title: title || 'Milestone', order: i }
      return r.trackerUri ? { ...m, trackerUri } : { ...m, done: false }
    })
```

`'trackerUri' in r` means the KEY is present (even `trackerUri: undefined`
counts as present in JS). Swift row type: `MilestoneRow.trackerUri: String?`
(§3.3), nil read as the key present with no link (see Build corrections). A row
built by `draftFromTracker` always has the `trackerUri` key (maybe
`undefined`): for an unlinked stored step `(undefined || null) === (undefined || null)`
so nothing changes. Keep this exact.

#### 2.3.22 `keepRowIds(prev, next)` (new since 80b1978; exact)

`draftFromTracker` gives every column row a fresh `id` (`fieldsToRows`,
`rollupsToRows` mint one per read; the stored record has none). When the
settings screen reads the same tracker again (another device's edit, a
reverted write), `next` keeps the id each row had in `prev`, matched by its
stored `key`, so rows the change did not touch are not remounted and the
focus stays where it was:

```
COLUMN_ROWS = ['fields', 'roundFields', 'rollups']
!prev?.config || !next?.config → next                          // the same object
config = null
for k of COLUMN_ROWS:
   was = prev.config[k]; now = next.config[k]
   either not an array → continue
   ids = Map(was.filter(r => r?.key && r.id).map(r => [r.key, r.id])); ids empty → continue
   config = config || { ...next.config }
   config[k] = now.map(r => r?.key && ids.has(r.key) ? { ...r, id: ids.get(r.key) } : r)
→ config ? { ...next, config } : next                          // nothing kept: `next` itself
```

Only the ids change: every other field of `next` (a renamed label, a new
column) is the stored one, so `buildFields(keepRowIds(prev, next))` equals
`buildFields(next)`. A row `prev` did not have keeps `next`'s new id; a
`prev` row with no `key` is ignored. Swift: `TrackerForm.keepRowIds(_ prev:
TrackerDraft?, _ next: TrackerDraft) -> TrackerDraft` (value semantics, so
"the same object" is "an equal value"). 12's settings view model calls it
where `hooks/useTrackerSettings.js#load` does: a stored change to the same
tracker that arrives while nothing in the form is unsaved is read again
through it (an edit in progress is left alone, and a resync with the same
stored content only moves the baseline).

### 2.4 `trackerSettings.js`

- `plural(n, one, many)` = `${formatNum(n)} ...` (grouped).
- `firstEntryDay(entries)`: min `e.value.date` by string compare; none →
  null; `new Date(`${first}T00:00:00`)` invalid → null; else
  `toLocaleDateString(undefined, { month: 'short', day: 'numeric' })`
  (en-US "Jun 2").
- `visibilityWords(tracker)`: `tracker.space` → `'a private space'`
  (only `space`, not a space URI); `value.visibility === 'public'` →
  `'public'`; else `'off your profile'`.
- `settingsSummary(tracker, entries = [])`: `SUBSTRATE_META[substrateOf].label`;
  then the first of: `unit`; `${plural(categories.length, 'category', 'categories')}`;
  `${plural(fields.length, 'field', 'fields')}`;
  `${plural(milestones.length, 'step', 'steps')}`; then `n` entries:
  `since ? `${plural(n, 'entry', 'entries')} since ${since}` : plural(...)`, or
  `'nothing logged yet'`; then `visibilityWords`. Joined `' · '`.
- `lockNote(count)` = `` `Fixed once you log: ${plural(count, 'entry', 'entries')} already use it. Duplicate the tracker to start fresh.` ``
- `goalScaleOf(v, goal)`: field + key → that field's `scale || 0`; count or
  rollup → 0; else `v?.scale || 0`.
- `goalMeasure(tracker, entries = [], goal = null)`:
  `num = n => formatNum(Math.round(n * 100) / 100)`.
  time → `{ points: dailyDurationTotals(entries), scale: 0, unit: '', fmt: s => formatDurationPadded(Math.round(s)) }`;
  list/game → `{ points: dailyItemCounts(entries), scale: 0, unit: game ? 'games' : 'items', fmt: num }`;
  dataset field → found: `{ points: fieldSeries(entries, key, f.scale || 0), scale: 0, unit: f.unit || '', fmt: num }`,
  missing: `{ points: [], scale: 0, unit: '', fmt: num }`; rollup → found:
  `{ points: rollupSeries(entries, r, scales), ... unit: '' }` with
  `scales = { [f.key]: f.scale || 0 }`; else (dataset count) `{ points: dailyItemCounts(entries), unit: 'rows' }`;
  number → `{ points: entries, scale: v.scale || 0, unit: v.unit || '', fmt: n => formatStored(Math.round(n * 10 ** s), s) }`.
  A stored `scale` that is not a whole number 0...6 (`'2'`, `7`; no writer
  stores one) is used raw for `10 ** s` and clamped by `formatStored`, so
  the JS writes 1 at `'2'` as `100`; Swift reads the clamped scale for both
  (§2.0.1's open question 2), and `goalScaleOf` and `scale` are the clamped
  scale where the JS hands on `'2'` as it is.
- `goalPeriod(goal)`: none → `'week'`; streak/limit →
  `{ daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }[freq || 'daily'] || 'day'`;
  `period === 'rolling'` → `'week'`; `period` → it; else
  `PERIOD_OF[cadence?.frequency] || 'week'`.
- `goalPeriods(tracker, entries, goal, n = 4, { now })` (exact):

```
period = goalPeriod(goal); { points, scale, unit, fmt } = goalMeasure(tracker, entries, goal)
agg = streak ? 'count' : mean ? 'mean' : latest ? 'last' : 'sum'
PERIOD_DAYS = { day: 1, week: 7, month: 31, year: 366 }
all = buckets(points, { period, aggregation: agg, scale, fill: true, rangeDays: PERIOD_DAYS[period] * (n + 1) })   // NB no `now` passed: buckets reads the real clock
gScale = goalScaleOf(v, goal)
target = reach|limit → fromStored(Number(targetValue) || 0, gScale); range → fromStored(Number(max) || 0, gScale); streak → max(1, Number(timesPerPeriod) || 1); else null
hit(val) = limit → val <= (target ?? 0); range → val >= fromStored(Number(min)||0, gScale) && val <= (target ?? 0)
           target == null → false; direction === 'decrease' ? val <= target : val >= target
born = bornAt(tracker, entries)    // createdAt, or the earliest entry day (local midnight) if earlier
marked = all.filter(b => !(b.date instanceof Date) || !born || nextPeriod(b.date, period) > born)
            .filter(b => !(b.date instanceof Date) || b.date <= now)
            .map(b => ({ key: b.key, label: b.label, value: b.value, met: goal ? hit(b.value) : false, date: b.date }))
last = marked.at(-1)
underWay = !!last && last.date instanceof Date && now < nextPeriod(last.date, period)
settled = streak || (reach && direction !== 'decrease' && aggregation !== 'mean')
if underWay && !(last.met && settled) → marked = marked.slice(0, -1)
bars = marked.slice(-n).map(({ date, ...b }) => b)
return { bars, target, unit, fmt, met: bars.filter(b => b.met).length, of: bars.length, period,
         periodWord: { day: 'days', week: 'weeks', month: 'months', year: 'years' }[period] || 'weeks',
         current: underWay && marked.length > 0 && marked.at(-1) === last }
```

`nextPeriod(d, period)`: week +7 days, month `setMonth(+1)`, year
`setFullYear(+1)`, else +1 day (local). **`buckets` is called without `now`**
(04's `analytics.buckets` defaults to the real clock), so `goalPeriods`'
window is anchored on the real today while its filters use `now`. The bench
(`check-tracker-form`) builds its entries from the real clock for that
reason. Swift: pass `now` to `buckets` too (identical when `now` is the real
clock) and note the divergence for a pinned `now` (open question 5).

- `FIELD_TYPE_WORD` = `{ number: 'Number', text: 'Text', choice: 'Choice', rating: 'Rating', duration: 'Duration', toggle: 'Yes or no' }`;
  `fieldTypeWord(f) = FIELD_TYPE_WORD[f?.type] || 'Number'`.
- `fieldDetail(f)`: bits: unit; number/duration with `scale` →
  `step ${1 / 10 ** scale}`; rating → `${f.min ?? 1} to ${f.max ?? 5}`;
  choice → `vocabulary.join(' · ') || 'no choices yet'`; `required` →
  `'required'`; no bits and a key → the key. Joined `' · '`.
- `rollupDetail(r, fields = [])`: `expr.replace(/[a-z0-9_]+/gi, k => names.get(k) || k)`
  (`names` = key → `label || key`), then `*` → `×` (U+00D7), `/` → `÷`
  (U+00F7), trimmed. `'reps * weight'` → `'Reps × Weight'`. Note the regex
  includes digits, so a literal `100` is looked up as a key (no match, kept).
- `categoryRows(tracker, entries = [], now)`: `from = dayKey(local midnight of now - 6 days)`;
  for each entry: `label = e.value?.choice || ''`, `secs = Number(value) || 0`;
  `all[label] += 1`; when `date >= from`: `week[label] += secs`, `weekTotal += secs`.
  Rows in the tracker's category order:
  `{ label, sessions: all[label] || 0, seconds: week[label] || 0, pct: weekTotal ? secs / weekTotal : 0 }`.
  Return `{ rows, weekTotal, uncategorised: all[''] || 0, uncategorisedSeconds: week[''] || 0 }`.
  Sessions of a removed category are in `weekTotal` but in no row.
- `goalEquals(a, b)`: canonical form: null for no `type`; copy;
  delete `direction` when `'increase'`; delete `scope` when no `period`;
  delete `basis` when `'value'`; delete `cadence` for reach/range; drop
  undefined keys; compare `stable` (goalEquals flavour, 2.0.2).
- `configLine(tracker, entries, substrate, method, ctx)`: `config` starts with
  `SUBSTRATE_META[substrate].label`; `mm = INPUT_METHOD_META[method]` and
  its label pushed when it differs from the substrate label; project:
  milestones non-empty → `status = [`${done} of ${ms.length} done`]` with
  `done` from `projectSteps(tracker, ctx, 'trackerSettings.configLine')`
  (04; warns without ctx), return `{ config, status }` (no slice);
  else push `unit`, else `plural(categories.length, 'category', 'categories')`;
  return `{ config: config.slice(0, 3), status }`. Vectors:
  run → `['Number', 'Value', 'km']`; reading clock with 3 categories →
  `['Time', 'Clock', '3 categories']`.

### 2.5 `trackerPage.js`

Local helpers: `plural` raw, `withUnit`, `cap`, `scaleOf = t?.value?.scale || 0`,
`unitOf = t?.value?.unit || ''`, `nameOf = t?.value?.name || 'This tracker'`,
`realOf`.

#### 2.5.1 Words

- `sourceName(collection)`: `k = knownSource(collection)` → `` `your ${k.name}` ``
  (`'your Bluesky posts'`), else `'another app'` (never an NSID).
- `inSpace(tracker) = !!tracker?.space || isSpaceUri(tracker?.uri)`.
- `visibilityOf(tracker)`: in a space → `{ kind: 'space', word: 'A private space' }`;
  `visibility === 'public'` → `{ kind: 'public', word: 'Public' }`; else
  `{ kind: 'off-profile', word: 'Off your profile' }` (absent reads off).
- `goalRowWords(tracker)`: project → `null`; `clause = goalClause(tracker)` (04)
  falsy → `'No goal'`; `words = clause.replace(/^goal /, '')`; reach +
  `latestPerDay(g)` → `${words} a day`; `cap(words)`. Vectors: Run (weekly
  sum 200 at scale 1) → `'20 km a week'`; Water (latest 8, daily cadence) →
  `'8 glasses a day'`; Mood (no goal) → `'No goal'`; a decreasing latest 70 kg
  with a daily cadence → `'70 kg'`.
- `askedIn(tracker, checkins = [])`:

```
list = checkins.filter(c => c?.id && Array.isArray(c.trackers) && c.trackers.includes(tracker?.uri))
               .map(c => ({ id: c.id, name: bareCheckinName(c.name), paused: c.paused === true }))
active = list.filter(!paused); asking = active.length ? active : list; paused = !active.length && list.length > 0
if hasConnection(tracker) || inSpace(tracker) → { list, words: '', href: null, never: true }
words = 'Not in a check-in'
asking.length === 1 → `${name ? `${name} check-in` : 'A check-in'}${paused ? ', paused' : ''}`
asking.length === 2 && !paused && both named → `${a} and ${b}`
asking.length > 1 → `${n} ${paused ? 'paused check-ins' : 'check-ins'}`
return { list, words, href: asking.length === 1 ? asking[0].id : null, never: false }
bareCheckinName(name) = String(name || '').trim().replace(/\s*check-?in$/i, '').trim()
```

`hasConnection` applies to ANY substrate here (a stray connection on a list
also makes it `never`); `glyphNameFor` only honours it on a number tracker.

- `foreignCopy(record)`: drop `share` and `engagement`; each milestone loses
  `trackerUri`, `done`, `doneAt` and gets `done: false`. Everything else is
  copied (timestamps and visibility are dropped later by `copyTracker`).
- `listWords(tracker)`: input `inputMethodOf(t) || 'note'`; choice →
  `{ one: 'pick', many: 'picks', none: 'Nothing picked yet.' }`; composer →
  `{ one: 'entry', many: 'entries', none: 'No entries yet.' }`; else
  `{ one: 'note', many: 'notes', none: 'No notes yet.' }`.
- `latestPerDay(g)`: false unless `(g.aggregation || 'latest') === 'latest'`;
  false when `direction === 'decrease'`; true when
  `cadence?.frequency === 'daily' || period === 'day'`.
- `goalScopeOf(g)`: null for no goal; latest → `latestPerDay ? 'day' : null`;
  `scope === 'current'` and `period ∈ {day, week, month}` → period; else null.
- `scopeWords(scope)`: `{ day: 'today', week: 'this week', month: 'this month', year: 'this year' }[scope] || ''`.
- `lastDayWord(key, now)` (private): `''` for none; today → `'today'`;
  yesterday (`setDate(-1)` local) → `'yesterday'`;
  `days = Math.round((parseDayKey(today) - parseDayKey(key)) / 864e5)`
  (ms difference of local midnights, rounded: DST-safe); `days < 7` →
  `weekdayName(key)` (English long weekday, "Thursday"), else `shortDate(key)`
  ("Oct 2" style, 04). A future key gives a negative `days` → weekday.

#### 2.5.2 `heroModel(tracker, entries = [], { now, ctx, liveSeconds = 0 })` (exact)

`today = dayKey(now)`; `week = inWeek(entries, now)` (entries whose `date`
is within `weekWindow(now, now).cols[0].key ... cols[6].key`, string
compare); `empty = { label: '', value: null, unit: '', progress: null, note: '' }`.

```
project:
  rows = resolveMilestones(tracker, ctx?.trackers || [], ctx?.entriesByTracker || {}, now)
  !rows.length → { ...empty, label: 'Steps', note: 'No steps yet.' }
  done = rows.filter(done).length; next = stepsInOrder(rows).find(!done)
  due = next?.dueDate ? `, due ${shortDate(isoToDate(next.dueDate))}` : ''
  → { label: 'Steps', value: `${done} of ${rows.length}`, unit: '', progress: { value: done, max: rows.length },
      note: next ? `Next: ${next.title || 'a step'}${due}.` : 'Every step is done.' }
time:
  secs = sum(week values) + max(0, liveSeconds); todaySecs = sum(today values) + max(0, liveSeconds)
  status = goal reach ? deriveGoalStatus(tracker, entries, { now }) : null
  note = liveSeconds > 0 ? '' : todaySecs ? `${formatDurationPadded(todaySecs)} today.` : 'Nothing yet today.'
  if status && Number(status.target) > 0 && goalScopeOf(g) === 'week':
     left = max(0, status.target - secs)
     → { label: 'This week', value: fmtDur(secs), unit: `of ${fmtDur(status.target)}`, progress: { value: min(secs, target), max: target },
         note: left ? `${fmtDur(left)} to go this week.` : 'Goal reached this week.' }
  → { label: 'This week', value: fmtDur(secs), unit: '', progress: null, note }
list:
  n = week.length; w = listWords; last = max date (string)
  → { label: 'This week', value: String(n), unit: n === 1 ? w.one : w.many, progress: null,
      note: last ? `Last ${w.one} ${lastDayWord(last, now)}.` : w.none }
dataset:
  sessions = distinct week dates; last = lastSession(entries).date
  lastWords = last ? `Last session ${lastDayWord(last, now)}.` : 'No sessions yet.'
  streak && (freq || 'daily') === 'weekly':
     times = max(1, Number(timesPerPeriod) || 1); left = max(0, times - sessions)
     → { label: 'This week', value: String(sessions), unit: `of ${plural(times, 'session', 'sessions')}`,
         progress: { value: min(sessions, times), max: times },
         note: left ? `${plural(left, 'session', 'sessions')} to go this week.` : 'Done for this week.' }
  → { label: 'This week', value: String(sessions), unit: sessions === 1 ? 'session' : 'sessions', progress: null, note: lastWords }
game:
  wins = week.filter(result === 'win').length
  → { label: 'This week', value: String(week.length), unit: 'played', progress: null,
      note: week.length ? `${plural(wins, 'win', 'wins')} this week.` : 'No matches this week.' }
number:
  scale, unit, input = inputMethodOf || 'value'; byDate = valuesByDate(entries)
  todayReal = byDate[today] == null ? null : fromStored(Number(byDate[today]) || 0, scale); auto = hasConnection
  reach with targetValue != null:
    target = fromStored(Number(targetValue) || 0, scale); scope = goalScopeOf(g); latest = (agg || 'latest') === 'latest'
    latest && scope === 'day' → current = todayReal ?? 0
    latest && no entry has (date && finite Number(value)) → { ...empty, label: 'Latest', note: auto ? 'Nothing synced yet.' : 'Nothing logged yet.' }
    else current = deriveGoalStatus(tracker, entries, { now })?.current ?? 0
    label = scope ? SCOPE_LABEL[scope] : latest ? 'Latest' : mean ? 'Average' : 'So far'
            // SCOPE_LABEL = { day: 'Today', week: 'This week', month: 'This month', year: 'This year' }
    scopeWords = scope ? ` ${SCOPE_WORDS[scope]}` : ''
    left = max(0, Math.round((target - current) * 1000) / 1000); down = direction === 'decrease'
    note = down ? (current <= target ? `At or under ${withUnit(fmtShort(target, scale), unit)}.` : `${withUnit(fmtReal(current - target, scale), unit)} to lose.`)
                : (left > 0 ? `${withUnit(fmtReal(left, scale), unit)} to go${scopeWords}.` : `Goal reached${scopeWords}.`)
    → { label, value: fmtReal(current, scale), unit: withUnit(`of ${fmtShort(target, scale)}`, unit),
        progress: target > 0 && !down ? { value: min(current, target), max: target } : null, note }
  streak:
    n = Number(deriveGoalStatus(...)?.current) || 0; word = PERIOD_LABEL[freq || 'daily'] || 'day'   // 04 metrics: daily→day, weekly→week...
    note = toggle ? ((todayReal || 0) >= 1 ? 'Done today.' : 'Not done yet today.')
                  : (todayReal != null ? `${withUnit(fmtReal(todayReal, scale), unit)} today.` : 'Nothing yet today.')
    → { label: 'Streak', value: String(n), unit: n === 1 ? word : `${word}s`, progress: null, note }
  limit with targetValue != null:
    target = fromStored(...); status = deriveGoalStatus(...); cur = Number(status?.current) || 0
    scope = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }[freq || 'daily'] || 'day'
    target === 0 → { label: 'Clean for', value: status?.current == null ? '0' : String(status.current), unit: 'days', progress: null, note: '' }
    → { label: SCOPE_LABEL[scope], value: fmtReal(cur, scale), unit: withUnit(`of ${fmtShort(target, scale)}`, unit),
        progress: { value: min(cur, target), max: target },
        note: cur <= target ? `${withUnit(fmtReal(target - cur, scale), unit)} left ${SCOPE_WORDS[scope]}.`
                            : `Over by ${withUnit(fmtReal(cur - target, scale), unit)} ${SCOPE_WORDS[scope]}.` }
  range:
    status.current == null → { ...empty, label: 'Latest', note: 'Nothing logged yet.' }
    → { label: 'Latest', value: fmtReal(current, scale), unit, progress: null, note: status.met ? 'In your range.' : 'Outside your range.' }
  no goal:
    rating → vals = week reals (non-null); mean = avg or null; labels/min from rating
             word = todayReal != null ? labels[Math.round(todayReal) - min] : ''
             → { label: 'This week', value: mean == null ? null : formatNum(Math.round(mean * 10) / 10), unit: mean == null ? '' : 'average', progress: null,
                 note: todayReal != null ? `Today: ${word ? `${word}, ` : ''}${fmtShort(todayReal, scale)}.` : vals.length ? 'Not rated today.' : 'Nothing rated this week.' }
    toggle → days = weekWindow cols with key <= today; kept = week entries with value > 0
             → { label: 'This week', value: String(kept), unit: `of ${plural(days, 'day', 'days')}`, progress: { value: kept, max: days },
                 note: (todayReal || 0) >= 1 ? 'Done today.' : 'Not done yet today.' }
    counter || countsRecords → sum = week reals; day = todayReal ?? 0
             → { label: 'Today', value: fmtReal(day, scale), unit: unitFor(tracker, day), progress: null,
                 note: `${withUnit(fmtReal(sum, scale), unitFor(tracker, sum))} this week.` }
    amount → sorted = entries with date and realOf != null (ENTRY ORDER, not sorted by date)
             none → { ...empty, label: 'Latest', note: auto ? 'Nothing synced yet.' : 'Nothing logged yet.' }
             last = sorted.at(-1); lastReal; monthFrom = `${today.slice(0, 7)}-01`; month = sorted with date >= monthFrom
             note = last.date === today ? 'Logged today.' : `Logged ${lastDayWord(last.date, now)}.`
             month.length >= 2 → delta = round((lastReal - realOf(month[0])) * 1000) / 1000
                 sign = delta > 0 ? '+' : delta < 0 ? '−' (U+2212) : ''
                 note = delta ? `${sign}${withUnit(fmtReal(abs(delta), scale), unit)} this month.` : 'No change this month.'
             → { label: 'Latest', value: fmtReal(lastReal, scale), unit, progress: null, note }
```

Gotchas: "last" means the last in the store's array (entries are kept in
date order by the store, 02); `−` is U+2212 MINUS SIGN; a weekly time goal
needs `goalScopeOf === 'week'` (a `period: 'week', scope: 'current'` goal),
a cadence-only weekly goal does not qualify.

Vectors (fixture, TZ=UTC, Sun 18 Oct 2026 20:20): Run →
`This week|14.1|of 20 km|5.9 km to go this week.` with progress
`{ 14.1, 20 }`; Water → `Today 5 of 8 glasses · 3 glasses to go today.`;
Kitchen reno → `5 of 9 · Next: Splashback`; decreasing scale at 07:00 with
`2026-10-17: 718` → `Latest|71.8|of 70 kg|1.8 kg to lose.`; with today 699 →
`69.9|At or under 70 kg.`; no entries → `value: null`.

#### 2.5.3 `monthModel(tracker, entries = [], anchor = new Date(), now = new Date())`

```
a = anchor instanceof Date ? anchor : parseDayKey(String(anchor)); y, m = local year/month
first = new Date(y, m, 1); days = new Date(y, m + 1, 0).getDate()
key = `${y}-${pad2(m + 1)}`; nowKey = dayKey(now).slice(0, 7)
today = key === nowKey ? now.getDate() : key < nowKey ? null : 0
inMonth = entries whose String(date).slice(0, 7) === key; logged = inMonth.filter(counts)
   counts(entry) = number && (input || 'value') === 'toggle' ? Number(value) > 0 : true
done = [...new Set(logged.map(e => Number(date.slice(8, 10))))].sort((p, q) => p - q)
earliest = entries' min date, starting from dayKey(now)
return { key, name: MONTHS[m] (English), year: y, days, startWeekday: (first.getDay() + 6) % 7, done, today,
         meta: (entries || []).some(e => e?.value?.date) ? monthMeta(tracker, inMonth, logged, done.length) : '',
         hasPrev: earliest.slice(0, 7) < key, hasNext: key < nowKey }
```

A tracker with nothing ever logged (no entry with a `date`, in any month)
gets `meta: ''`: the head and the history already say so (one fact, one
place). A tracker with history keeps `monthMeta`'s words for an empty month
(`'Nothing yet'`, `'No sessions yet'`, ...).

`monthMeta(tracker, inMonth, logged, dayCount)`:

| substrate / input | meta |
|---|---|
| time | `dayCount ? `${fmtDur(sum all inMonth)} · ${plural(dayCount, 'day', 'days')}` : 'Nothing yet'` |
| list | `inMonth.length ? plural(inMonth.length, w.one, w.many) : w.none minus its final '.'` |
| dataset | `dayCount ? plural(dayCount, 'session', 'sessions') : 'No sessions yet'` |
| game | `inMonth.length ? `${n} played` : 'No matches yet'` |
| project | `''` |
| number, `!dayCount` | `'Nothing yet'` |
| toggle | `${plural(dayCount, 'day', 'days')} done` |
| rating | `Average ${formatNum(Math.round(mean * 10) / 10)} · ${plural(dayCount, 'day', 'days')}` (mean over logged reals, `/ (len \|\| 1)`) |
| counter, countsRecords, or reach+sum | `${withUnit(fmtReal(sum, scale), unitFor(tracker, sum))} · ${plural(dayCount, 'day', 'days')}` |
| other amount | `Average ${withUnit(fmtShort(Math.round(mean * 10 ** max(scale, 1)) / 10 ** max(scale, 1), max(scale, 1)), unit)} · ${plural(...)}` |

Vectors: Run October → done `2,4,7,9,11,15,17`, meta `'47.6 km · 7 days'`,
`startWeekday` 3, `today` 18, `hasPrev` true, `hasNext` false; connected Posts
→ `'20 posts · 11 days'`, one post → `'1 post · 1 day'`.

`shiftMonth(key, delta)`: `[y, m] = key.split('-').map(Number)`;
`new Date(y, m - 1 + delta, 1)` (local).

#### 2.5.4 `weekStats(tracker, entries = [], now = new Date())`

Not number → `[]`. `win = weekWindow(now, now)`; `f = weekNumberFigures(tracker, entries, win, now)`
(04: provides `f.days` and `f.mean`); `week = inWeek(entries, now)`; `logged = week.length`.

| input | rows |
|---|---|
| toggle | `Days done` = `${kept} of ${f.days}`; `Days missed` = `String(max(0, logged - kept))` |
| rating | `Average` = `f.mean ? f.mean : 'Nothing yet'`; `Days rated` = `${logged} of ${f.days}` |
| sums (counter, countsRecords, reach+sum, any limit) | `Total` = `amount(total)`; `Best day` = `amount(max)` when any; `Days logged` = `${logged} of ${f.days}` |
| else (a measurement) | `Average` = `f.mean \|\| 'Nothing yet'`; `Lowest to highest` = `${fmtReal(min, scale)} to ${withUnit(fmtReal(max, scale), unit)}` when more than one value; `Days logged` |

`amount(n) = withUnit(fmtReal(n, scale), unitFor(tracker, n))`. Vectors: connected
Posts week → `Total,Best day,Days logged`, `'12 posts'`; one post →
`'1 post'` (both Total and Best day); Weight → first label `Average`.

#### 2.5.5 `rowWords(fields = [], entry)`

```
namer = namingField(fields)                      // 04 dataset: the first text field, roughly
byKey = { [fv.key]: fv } over entry.value.fields
find(word) = fields.find(f => f.type !== 'text' && (f.key === word || String(f.label || '').toLowerCase() === word))
sets = find('sets'); reps = find('reps')
pair = sets && reps && byKey[sets.key]?.value != null && byKey[reps.key]?.value != null
rest = fields.filter(f => f.key !== namer?.key && !(pair && (f.key === sets.key || f.key === reps.key))).map(f => fieldDisplay(f, byKey[f.key])).filter(Boolean)
head = [namer ? byKey[namer.key]?.text : '', pair ? `${fieldDisplay(sets, ...)}×${fieldDisplay(reps, ...)}` : ''].filter(Boolean).join(' ')
return [head, ...rest].filter(Boolean).join(' · ') || 'A row'
```

`×` is U+00D7. Vectors: `'Squat 5×5 · 80 kg'`, `'Bench 5×5 · 55 kg'`.

#### 2.5.6 `historyItems(tracker, entries = [], { now, limit = Infinity })`

```
fields = tracker.value.fields || []; liveRkey = game ? liveMatchRkey(entries) : null
for e of sortNewest(entries) (stop when out.length >= limit):
  v = e.value || {}; if !v.date continue
  at = substrate === 'number' ? '' : hhmm(v.startedAt || v.createdAt)     // '' when none
  time = at
  number  → reading = figureFor(tracker, e); time = ''
  time    → span = startedAt && endedAt ? `${hhmm(startedAt)} to ${hhmm(endedAt)}` : ''
            reading = [fmtDur(Number(v.value) || 0), v.choice, span].filter(Boolean).join(' · '); time = ''
  list    → reading = v.choice || ''
  dataset → reading = rowWords(fields, e)
  game    → reading = [matchReading(tracker, e, { liveRkey }), matchWho(tracker, e)].filter(Boolean).join(' · ')
  push { id: e.rkey || `${v.date}`, entry: e, date: v.date, day: dayWords(v.date, now), time, at, reading,
         title: v.title || '', text: v.note || '', flag: v.backfill ? 'Imported' : v.auto ? 'Automatic' : '', images: Array.isArray(v.images) ? v.images : [] }
sortNewest: b.date.localeCompare(a.date) || at(b).localeCompare(at(a)), at(e) = String(startedAt || createdAt || rkey || '')
dayWords(key, now): today → 'Today'; yesterday → 'Yesterday'; same month → dayName(key) ("Thu 15");
                    else `${dayName(key)} ${MONTH_SHORT[month]}${year !== now's ? ` ${year}` : ''}` ("Tue 29 Sep")
```

`time` is the clock time the line shows (none where the reading carries
it: a number, a time session's `17:30 to 18:07`); `at` (new since 80b1978)
is the time that tells two entries of one day apart in a control's
accessibility name, `[day, at].filter(Boolean).join(', ')` ("Thu 15,
20:41"), and is `''` for a number (one entry a day). A time session has
`time: ''` but `at: '17:30'`.

`MONTH_SHORT` is English (`Jan` ... `Dec`); `dayName` (04) is English
`"Thu 15"`. Vectors: Run limit 2 →
`'Yesterday 6.1 km | Thu 15 8.0 km Hill repeats. Legs gone.'`;
Strength limit 1 reading → `'Bench 5×5 · 55 kg'`; an October list crossing
September carries `Sep`.

#### 2.5.7 `mainAction(tracker, entries = [], running = null, { ctx, now })` (exact)

```
none = { main: null, quick: null, reason: '' }; if !tracker → none
archivedAt → { main: { kind: 'unarchive', label: 'Unarchive' }, quick: null, reason: 'Archived. Unarchive it to log again.' }
number && hasConnection → { ...none, reason: 'It logs itself, so there’s nothing to log by hand.' }        // U+2019
time → mine = running && running.trackerUri === tracker.uri
       { main: mine ? { kind: 'stop', label: 'Stop' } : { kind: 'start', label: 'Start' },
         quick: { kind: 'sheet', label: 'Add past', ariaLabel: `Add past session for ${name}` }, reason: '' }
list → { main: { kind: 'sheet', label: choice ? 'Pick one' : composer ? 'Write an entry' : 'Add a note' }, quick: null, reason: '' }
dataset → last = lastSession(entries); when = last.date ? weekdayName(last.date) : ''
          { main: { kind: 'sheet', label: `Log ${name}` },
            quick: last.rows.length ? { kind: 'repeat', label: 'Same again', ariaLabel: `Same again: ${when ? `${when}’s session` : 'the last session'}` } : null, reason: '' }
game → { main: { kind: 'sheet', label: 'Log a match' }, quick: null, reason: '' }
project → rows = resolveMilestones(...); next = stepsInOrder(rows).find(m => !m.done && !m.linked)
          next ? { main: { kind: 'milestone', label: `Mark ${next.title || 'the next step'} done`, milestoneId: next.id }, quick: null, reason: '' }
               : none                       // every step done or linked, or none yet (the page's Steps section adds the first): no foot
number:
  input = inputMethodOf || 'value'; main = { kind: 'sheet', label: `${input === 'rating' ? 'Rate' : 'Log'} ${name}` }
  toggle → done = (valuesByDate(entries)[dayKey(now)] || 0) >= 1
           quick = { kind: 'toggle', label: done ? 'Done' : 'Mark done', ariaLabel: done ? `Done: ${name} today. Undo` : `Mark done: ${name} today`, pressed: done }
  counter → stepReal = Number(entry?.step) > 0 ? Number(entry.step) : 1
           quick = { kind: 'step', label: `+${formatNum(stepReal)}`, ariaLabel: `Add ${formatNum(stepReal)} to ${name}`, step: stepReal }
  value|timer → p = presets.find(x => x && x.value != null)
           p → label = p.label || `${p.op === 'add' ? '+' : ''}${withUnit(fmtShort(fromStored(p.value, scale), scale), unit)}`
               adds = (reach && sum) || p.op === 'add'
               quick = { kind: 'preset', label, ariaLabel: adds ? `Add ${label} to ${name} today` : `Log ${label} for ${name} today`, preset: p }
  → { main, quick (or null), reason: '' }
```

`name` = `nameOf` (`'This tracker'` fallback). Every quick action's
accessibility name starts with the words it shows (WCAG 2.5.3, the P7.3
pass): `Mark done: …`, `Done: … Undo`, `Add past session for …`,
`Same again: …` (`’` U+2019 in `Thursday’s`). Vectors: Run → quick
`'5 km'`, main `'Log Run'`, aria `'Add 5 km to Run today'`; Reading
start/stop, quick aria `'Add past session for Reading'`; Strength quick
aria `'Same again: Thursday’s session'`; Kitchen reno →
`'Mark Splashback done'`; a project with no steps, or every step done →
`{ main: null, quick: null, reason: '' }`; Mood → `'Rate Mood'`; Stretch
with no entries → `'Mark done'`, `pressed: false`, aria
`'Mark done: Stretch today'`; done today → `'Done'`, `pressed: true`, aria
`'Done: Stretch today. Undo'`.

#### 2.5.8 `missingState` and `remoteReadFailure` (new since 80b1978; exact)

`missingState({ status, loadedAt = null, settledAt = null } = {}, online = true)`:
why one of your own records (a tracker at its link, a board in `?board=`,
a tracker's settings) is not in the store, from the store's `status`,
`loadedAt` and `settledAt` (02: a snapshot makes the store `'ready'` at
once with `loadedAt` null; only a load whose every read answered sets
`loadedAt`; a failed or partial one sets only `settledAt`; a first load
that fails with no snapshot is `status: 'error'`):

```
status === 'error' → online === false ? 'offline' : 'failed'
status !== 'ready' → 'wait'                       // idle, loading, or no status at all (offline too)
loadedAt (truthy)  → 'gone'                       // a whole load came back without it
online === false   → 'offline'                    // nothing whole has loaded on this device
→ settledAt ? 'failed' : 'wait'                   // a load came back failed or partial: its absence proves nothing
```

Only `online === false` is offline (`undefined` and `null` read as online).
The words each state shows belong to the screens (12's `MissingRecord`,
`LoadNotice`); only `gone` may say the record is not there.

`remoteReadFailure(e)`: someone else's record whose public read threw.
`'missing'` when something answered no (its PDS has no such record, 400 or
404; the PLC directory has no such account or a tombstone, 404 or 410; a
handle that no longer resolves; a DID this app can't resolve or one with
no PDS); `'failed'` when nothing answered (a network error, a server error,
a timeout, a page that isn't JSON), so Try again can help:

```
status = Number(e?.status) || Number(/HTTP (\d{3})\b/.exec(String(e?.message || ''))?.[1]) || 0
status → status >= 500 || status === 408 || status === 429 ? 'failed' : 'missing'
name = e?.name || ''
name ∈ { TypeError, AbortError, TimeoutError, SyntaxError } → 'failed'
→ 'missing'
```

The resolver's own errors carry the HTTP status only in their message
(`'PLC directory lookup failed: HTTP 404'`), so the regex reads it there;
`\b` is JS ASCII (`'HTTP 4040'` and `'HTTP 404x'` do not match). Swift
(`TrackerPage.remoteReadFailure(_ error: any Error) -> RemoteReadFailure`):
`status` = `XRPCError.status` or `HTTPStatusError.status` (00 §3.5) when
non-zero, else the same regex over the error's message (`message` of those
two, `String(describing:)` of any other); a status → `isTransientStatus`
(00 §3.5, the same `>= 500 || 408 || 429`) ? `.failed` : `.missing`; with
no status, `URLError` (the JS `TypeError` of a failed fetch, `AbortError`,
`TimeoutError`), `CancellationError`, `DecodingError` and
`JSONSyntaxError` (the JS `SyntaxError` of a page that isn't JSON;
`TrackerJSON.decode` throws the last) → `.failed`; anything else →
`.missing`. 03's `IdentityResolver` keeps the status (in
`HTTPStatusError.status`, or `HTTP NNN` in the message) for these errors.
Callers on the web: `hooks/useRemoteRecord.js`, `useResolvedDid.js`,
`useActivityItem.js` (12 and 13's screens).

Swift shapes (`Util/Trackers/TrackerPage.swift`):

```swift
public struct LoadFacts: Sendable, Hashable {          // the store's own fields (02: status, loadedAt, settledAt)
    public var status: LoadStatus?                     // nil = JS status absent (reads as 'wait')
    public var loadedAt: Date?
    public var settledAt: Date?
    public init(status: LoadStatus? = nil, loadedAt: Date? = nil, settledAt: Date? = nil)
}
public enum MissingState: String, Sendable, CaseIterable { case wait, gone, offline, failed }
public enum RemoteReadFailure: String, Sendable, CaseIterable { case missing, failed }
extension TrackerPage {
    public static func missingState(_ facts: LoadFacts, online: Bool) -> MissingState
    public static func remoteReadFailure(_ error: any Error) -> RemoteReadFailure
}
```

Vectors in section 5.5.

### 2.6 `trackerPageLog.js`

- `logKindOf(tracker)`: no tracker or substrate → null; time → `'session'`;
  dataset → `'form'`; game → `'match'`; project → `'steps'`; list →
  choice/composer/`'note'`; number → toggle `'yesno'`, counter `'count'`,
  rating `'rating'`, else `'amount'`.
- `refusalFor(tracker)`:

```
!tracker → 'This tracker is gone.'
name = value.name || 'This tracker'
archivedAt → `${name} is archived. Unarchive it to log again.`
number && hasConnection → `${name} logs itself from ${sourceName(connection.collection)}, so there’s nothing to log by hand.`
project → `${name} is a project. Tick its steps on its page.`
→ ''
```

- `loggableTrackers(trackers)` = `trackers.filter(t => t?.uri && !refusalFor(t))`
  (fixture: 9 of 10).
- `logDateFor(day, picked, now)`: `'yesterday'` →
  `dayKey(new Date(y, m, d - 1))`; `'pick'` → `null` unless
  `/^\d{4}-\d{2}-\d{2}$/` and `picked <= today` (string compare); any other
  `day` → today. No calendar validation of a picked string.
- `dayChoiceFor(date, now)`: falsy or today → `'today'`; yesterday →
  `'yesterday'`; else `'pick'`.
- `dayWord(date, now)` (private): `'Today'`, `'Yesterday'`, `'That day'`.
- `decimalsOf(step)`: `t = String(step)`; `t.includes('e-')` →
  `Number(t.split('e-')[1])`; else `(t.split('.')[1] || '').length`
  (string form of the number: `1e-7` → 7, `0.000001` → 6, `0.5` → 1, `1` → 0).
- `amountPlan(tracker, entries = [], date, { now, edit = false })` (exact):

```
v = value; scale = v.scale || 0; unit = v.unit || ''; kind = logKindOf(tracker); g = goalOf
sums = g?.type === 'reach' && g.aggregation === 'sum'
mode = !edit && kind === 'amount' && sums ? 'add' : 'set'           // a COUNT never adds
byDate = valuesByDate(entries); day = date || dayKey(now)
existing = byDate[day] == null ? null : fromStored(Number(byDate[day]) || 0, scale)
existingNote = entries.find(e => e?.value?.date === day)?.value?.note || ''
cfg = v.entry || {}; counterStep = Number(cfg.step) > 0 ? Number(cfg.step) : 1
step = kind === 'count' ? counterStep : 1 / 10 ** Math.min(6, scale)
min = Number.isFinite(cfg.min) ? fromStored(cfg.min, scale) : 0       // NB Number.isFinite: a string min is ignored
max = Number.isFinite(cfg.max) ? fromStored(cfg.max, scale) : undefined
target = null; left = null
if sums && targetValue != null && day === dayKey(now):
   target = fromStored(Number(targetValue) || 0, scale)
   scoped = periodEntries(entries, g, now); sum = Σ fromStored(Number(value) || 0, scale)
   left = round(target - sum)                                          // 6 decimals
picks = up to 3 presets with value != null: { value: real, label: p.label || withUnit(fmtShort(real, scale), unit) }
if mode === 'add' && left > 0 && !picks.some(p => |p.value - left| < step / 2):
   picks.push({ value: left, label: withUnit(fmtReal(left, scale), unit), sub: `reaches ${fmtShort(target, scale)}` })
picks.sort((a, b) => a.value - b.value)
last = [...entries].filter(e => e?.value?.date && e.value.value != null).pop()     // array order
lastReal = last ? fromStored(Number(last.value.value) || 0, scale) : null
initial = count ? (existing != null && !edit ? round(existing + counterStep) : existing ?? counterStep)
        : add   ? (left > 0 ? left : lastReal ?? picks[0]?.value ?? 0)
        :         existing ?? lastReal ?? picks[0]?.value ?? 0
initial = max(min, max != null ? min(max, initial) : initial)
hint = existing != null ? (add ? `${dayWord} has ${fig} already. This adds to it.` : !edit ? `${dayWord} has ${fig} already. Saving changes it.` : '') : ''
   fig = withUnit(fmtReal(existing, scale), unit)
return { mode, existing, existingNote, initial: round(initial, decimalsOf(step) || 0), step, min, max, unit, scale, picks, hint, target, left }
periodEntries(entries, g, now): today; scope = goalScopeOf(g)
   week → from = dayKey(Monday of now's week, local); month → `${today.slice(0, 7)}-01`; day → today; else null
   entries with date != null && date <= today && (from == null || date >= from)
```

Vectors (fixture): Run today → mode `add`, initial `5.9`, picks
`'5 km, 5.9 km (reaches 20), 10 km'`; Run on 2026-10-17 → hint contains
`'6.1 km already'`, no reaching pick; Weight today → `set`, initial `71.4`,
hint matches `Saving changes it`; History edit of Run 2026-10-17 → `set`,
initial `6.1`; Water today → initial `6`, step `1`.

- `numberWrite(tracker, plan, date, real, note = '', { seededNote = false })`:

```
scale = value.scale || 0; typed = String(note || '').trim()
add  → { call: 'logNumber', value: toStored(real, scale), opts: { date, op: 'add', note: typed || plan.existingNote || undefined } }
set & existing != null → { call: 'editDay', date, value, opts: { note: seededNote ? typed : typed || undefined } }
set → { call: 'logNumber', value, opts: { date, op: 'set', note: typed || undefined } }
```

`note: undefined` = leave the day's note; `note: ''` (seeded and emptied) =
clear it. Swift: 02's `editDay(... note: String??)` (`.none` leave,
`.some("")` clear). Vectors: Run 5.9 today → `logNumber 59 add 2026-10-18`;
Weight with a value today → `editDay`; seeded empty → `''`; unseen →
`undefined`.

- `presetWrite(tracker, preset)` →
  `{ value: Number(preset?.value) || 0, opts: { op: sums || preset?.op === 'add' ? 'add' : 'set', note: preset?.note || undefined } }`.
- `logLabel(kind, { value, unit = '', scale = 0, plan = null, word = '', yes = null, seconds = null, edit = false })`:

```
verb = edit ? 'Save' : 'Log'
amount|count: value == null or not finite → verb
   fig = withUnit(count ? formatNum(Number(value)) : fmtReal(Number(value), scale), unit)
   !edit && plan?.mode === 'set' && plan?.existing != null → `Set to ${fig}`; else `${verb} ${fig}`
rating  → word ? `${verb} ${word}` : verb
yesno   → yes == null ? verb : `${verb} ${yes ? 'done' : 'not done'}`
session → seconds ? `${verb} ${fmtDur(seconds)}` : verb
match   → edit ? 'Save' : 'Log the match'
form    → edit ? 'Save the row' : 'Log the row'
else    → edit ? 'Save' : 'Log it'
```

- `titleFor` (private): rating `Rate ${name}`, note `Add a note to ${name}`,
  composer `Write in ${name}`, choice `Pick one for ${name}`, session
  `Add a session to ${name}`, else `Log ${name}`.
- `sheetHeading(tracker, entries, { now, edit, ctx })`: `name = value.name || 'Tracker'`;
  `h = heroModel(tracker, entries, { now, ctx })`;
  `fig = h.value != null && h.value !== '' ? `${h.label}: ${h.value}${h.unit ? ` ${h.unit}` : ''}` : ''`;
  `{ title: edit ? `Edit ${name}` : titleFor(...), description: fig }`.
  Vector: Run → `'This week: 14.1 of 20 km'`.
- `privacyFor(tracker, what = 'entry and its note')`:
  `first = what.split(' ')[0]`; public →
  `${name} is public, so this ${what} will be too.`; space →
  `${name} is in a private space, so only its members can ask for this ${first}.`;
  off-profile → `${name} is off your profile, so this ${first} is too. It can still be looked up.`
  (`name = value.name || 'This tracker'`).
- `longDay(date, locale)`: `''` for none;
  `parseDayKey(date).toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long' })`
  (`'2026-10-17'`, en-GB → `'Saturday 17 October'`).

### 2.7 `trackerGlyph.js`

#### 2.7.1 Tables (verbatim)

```js
export const TRACKER_GLYPHS = ['run', 'water', 'mood', 'stretch', 'strength', 'garden', 'book', 'meditate', 'weight', 'sleep',
  'trophy', 'yesNo', 'count', 'amount', 'rating', 'time', 'notes', 'form', 'project', 'plug']
export const FALLBACK_GLYPH = 'amount'
const EMOJI_GROUPS = {   // space-separated, each a single code point
  run: '🏃 👟 🥾 🚴 🏊 🚶',
  water: '💧 🚰 🥤 🫗',
  mood: '🙂 😊 😀 😃 😄 😐 🙁 😔 😌 🥰 😍 🤩 😢 😞 🫠',
  stretch: '🤸 🧎 🙆',
  strength: '🏋 💪 🤾',
  garden: '🌱 🌿 🪴 🥕 🌻 🌷 🍅 🌾',
  book: '📖 📚 📕 📗 📘 📙 🔖',
  meditate: '🧘 🕯 ☮',
  weight: '⚖',
  sleep: '😴 🛌 💤 🌙',
  trophy: '🏆 🥇 🏅 🃏 🎲 ♟ 🂡',
  project: '🔨 🛠 🏗 🧱 🪵 🪚 🔧',
  notes: '📝 ✏ 📓 📔',
  time: '⏱ ⏰ ⌛',
}
```

Code points (for the Swift literal table, all without U+FE0F): run U+1F3C3
U+1F45F U+1F97E U+1F6B4 U+1F3CA U+1F6B6; water U+1F4A7 U+1F6B0 U+1F964
U+1FAD7; mood U+1F642 U+1F60A U+1F600 U+1F603 U+1F604 U+1F610 U+1F641 U+1F614
U+1F60C U+1F970 U+1F60D U+1F929 U+1F622 U+1F61E U+1FAE0; stretch U+1F938
U+1F9CE U+1F646; strength U+1F3CB U+1F4AA U+1F93E; garden U+1F331 U+1F33F
U+1FAB4 U+1F955 U+1F33B U+1F337 U+1F345 U+1F33E; book U+1F4D6 U+1F4DA U+1F4D5
U+1F4D7 U+1F4D8 U+1F4D9 U+1F516; meditate U+1F9D8 U+1F56F U+262E; weight
U+2696; sleep U+1F634 U+1F6CC U+1F4A4 U+1F319; trophy U+1F3C6 U+1F947
U+1F3C5 U+1F0CF U+1F3B2 U+265F U+1F0A1; project U+1F528 U+1F6E0 U+1F3D7
U+1F9F1 U+1FAB5 U+1FA9A U+1F527; notes U+1F4DD U+270F U+1F4D3 U+1F4D4; time
U+23F1 U+23F0 U+231B. Build the Swift table from these scalars and assert
`emojiParts(key) == [key]` for every key (check-glyphs). Verify against the
JS by printing `[...key].map(c => c.codePointAt(0).toString(16))`.

```js
export const NAME_GLYPH = [   // tried in this order, flags `i`, NOT global
  [/\b(run|runs|running|runner|runners|jog\w*|marathon\w*|5k|10k|walk|walks|walking|walked|walker|walkers|hike|hikes|hiked|hiker|hikers|hiking|swim|swims|swimming|swimmer|swimmers|bike ride\w*|biking)\b|(?<!\b(?:sleep|menstrual|period|moon|life|spin|wash)\s)\bcycl(?:e|es|ed|ing|ist|ists)\b(?!\s+(?:track\w*|length\w*|day\w*|phase\w*|sync\w*))/i, 'run'],
  [/\b(water|hydrat\w*|drink\w*)\b/i, 'water'],
  [/\b(mood\w*|feel\w*|happiness)\b/i, 'mood'],
  [/\b(stretch\w*|yoga|mobility)\b/i, 'stretch'],
  [/\b(strength|lift\w*|gym|workouts?|weights|training|squat\w*)\b/i, 'strength'],
  [/\b(garden\w*|plant\w*|allotment\w*|beds|(?:flower|raised|seed|veg\w*) bed)\b/i, 'garden'],
  [/\b(read\w*|book\w*)\b/i, 'book'],
  [/\b(meditat\w*|mindful\w*|breath\w*)\b/i, 'meditate'],
  [/\b(weight|weigh\w*)\b/i, 'weight'],
  [/\b(sleep\w*|bedtime|naps?)\b|(?<!\b(?:make|makes|making|made) (?:the|my|your|our) )\bbed\b/i, 'sleep'],
]
export const INPUT_GLYPH = { toggle: 'yesNo', counter: 'count', value: 'amount', timer: 'amount', rating: 'rating', clock: 'time',
  note: 'notes', composer: 'notes', choice: 'notes', form: 'form', scorecard: 'trophy',
  yesno: 'yesNo', count: 'count', amount: 'amount', time: 'time', workout: 'form', game: 'trophy', project: 'project' }
export const SUBSTRATE_GLYPH = { number: 'amount', time: 'time', list: 'notes', dataset: 'form', game: 'trophy', project: 'project' }
```

Note `\s` inside the lookbehinds is a single whitespace char (`"sleep
cycles"` with two spaces is NOT excluded); `\w*` is ASCII. The `run` regex
has two alternatives at the top level: the first `\b(...)\b`, the second
the lookbehind-guarded `cycl...`. The port matches them with `NamePattern`,
a matcher of its own that reads each pattern's source as it is written
here: ASCII literals, `\b`, `\w` (`[A-Za-z0-9_]`), `\s` (the JS whitespace
set, `JSText.isWhitespace`), groups, `|`, the greedy `*`, `+` and `?` after
one character, `(?<!…)` and `(?!…)`; a source with anything else in it is
refused. ICU is not asked: it folds U+017F (long s) and U+212A (the Kelvin
sign) to `s` and `k` under `(?i)`, where the JS `i` flag without `u` folds
ASCII letters only (`/\bsleep/i.test('ſleep')` is `false`); its `\b` and
`\w` take "é" for a word character; its `\s` has U+0085 and no U+FEFF; and
whether it compiles a lookbehind is its version's to say. Lower A to Z in
the name, leave every other character, and match the patterns as written
(their letters are lower case). The lookbehind contents are bounded (fixed
alternatives), so the matcher looks back no further than twelve code
points, and a repeat is counted in a loop: a name of any length is matched
in time that goes by its length, on a small stack.

#### 2.7.2 `emojiParts(icon)` (exact)

```
cps = Array.from(String(icon ?? '').trim())          // code points; trim = JS whitespace
parts = []; joined = false
for ch of cps: cp = ch.codePointAt(0)
  isModifier(cp) → continue                            // FE0E, FE0F, 1F3FB-1F3FF, 20E3, E0020-E007F
  cp === 0x200D → joined = true; continue
  if parts.length && !joined → break
  parts.push(ch); joined = false
return parts
```

`glyphForEmoji(icon)`: the first part that is an OWN key of `EMOJI_GLYPH`.
`emojiParts('🧑‍🌾')` = `['🧑', '🌾']`; `'🏃🏽‍♀️'` → `['🏃', '♀']`; `'🙂🏃'` →
`['🙂']`; `''`/`null` → `[]`. A keycap `1️⃣` gives `['1']` (no glyph); a
flag `🇬🇧` gives `['🇬']` (a regional indicator, no glyph); a tag sequence
gives the black flag (no glyph). Swift: iterate `String.unicodeScalars`; a
number `icon` (JS `String(5)`) cannot occur in Swift (the lens reads a
non-string `icon` as nil).

#### 2.7.3 `glyphNameFor(tracker, { kind } = {})`

```
v = tracker?.value || {}
glyphForEmoji(v.icon) || glyphForName(v.name)
|| (substrateOf(tracker) === 'number' && hasConnection(tracker) ? 'plug' : null)
|| own(INPUT_GLYPH, inputMethodOf(tracker)) || own(INPUT_GLYPH, kind) || own(SUBSTRATE_GLYPH, substrateOf(tracker))
|| 'amount'
glyphForName(name): text = String(name ?? ''); blank (trim) → null; the first NAME_GLYPH regex that tests true
own(table, key) = key != null && hasOwnProperty(table, key) ? table[key] : null
```

`substrateOf(t) = t?.substrate ?? t?.kind` (legacy `kind` honoured).
`inputMethodOf(t) = t?.value?.inputMethod ?? null`.

#### 2.7.4 `draftAsTracker(draft)`, `challengeAsTracker(v)`, `colorIdOf`

```
draftAsTracker(draft): !draft?.substrate → null
  value = { name: String(draft.name ?? '') }; icon if truthy; inputMethod if truthy
  c = draft.connection; if c → value.connection = { ...c, collection: c.collection || 'source.to.pick' }
  → { substrate: draft.substrate, value }
challengeAsTracker(v): substrate = v?.substrate; none → null
  tpl = v.template is an object ? v.template : {}
  value = { name: v.name || 'Challenge' }; icon = v.icon || tpl.icon → value.icon
  substrate !== 'project' → value.inputMethod = tpl.inputMethod || (dataset ? 'form' : time ? 'clock' : 'value')
  → { substrate, value }
colorIdOf(tracker) = labelOf(tracker) || 'grey'       // labelOf takes a record or a raw color string (04)
```

`'source.to.pick'` is a sentinel collection only so `hasConnection` is true
before a source is chosen. Bench: `challengeAsTracker({ name: 'Pages', substrate: 'number', icon: '📖', template: { icon: '🏃', inputMethod: 'counter', unit: 'pages' } })`
= `{ substrate: 'number', value: { name: 'Pages', icon: '📖', inputMethod: 'counter' } }`.

### 2.8 `spec.js`

#### 2.8.1 Constants (verbatim)

```js
const COLUMN_TYPES = ['number', 'text', 'choice', 'rating', 'duration', 'toggle']
const FREQUENCIES = ['daily', 'weekly', 'monthly', 'yearly']
const AGGREGATIONS = ['latest', 'sum', 'mean']
const BASES = ['value', 'count', 'field', 'rollup']
const VISIBILITIES = ['public', 'unlisted']
const ENGAGEMENTS = ['everyone', 'followers', 'following', 'mutuals', 'nobody']
const SHARE_TRIGGERS = ['cadence', 'goal', 'record', 'streak']
const FILTER_LABELS = [['is not', 'neq'], ['is empty', 'absent'], ['contains', 'contains'], ['exists', 'exists'], ['is', 'eq']]
const FILTER_OP_LABEL = { eq: 'is', neq: 'is not', contains: 'contains', exists: 'exists', absent: 'is empty' }
const SINGLE_KEYS = ['name', 'about', 'description', 'substrate', 'input', 'unit', 'label', 'colour', 'color', 'decimals',
  'scale', 'rating', 'bounds', 'goal', 'visibility', 'engagement', 'share', 'connection', 'dates']
slug(s) = String(s || '').trim().toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '').slice(0, 64)
num(n) = Number.isFinite(Number(n)) ? String(Math.round(Number(n) * 1e6) / 1e6) : '0'
real(stored, scale = 0) = num(fromStored(stored, scale))
isNum(s) = String(s).trim() !== '' && Number.isFinite(Number(s))
```

#### 2.8.2 `serializeSpec(tracker, substrateHint)` (exact line order)

```
v = tracker?.value || tracker || {}
substrate = substrateHint || tracker?.substrate || tracker?.kind || INPUT_METHOD_META[v.inputMethod]?.substrate || ''
s = v.scale || 0; put(k, val) skips null/undefined/'' values
name; about (description with /\s*\n\s*/g → ' '); substrate; input; unit; label = labelOf(v.color)
decimals: only number && v.scale (String)
rating: `${min ?? 1}-${max ?? 5}` when v.rating
bounds: [min, max, step] present → `min ${real(min, s)}`, ... joined ' · '
preset (each with value != null): `${p.label || real(p.value, s)} = ${p.op === 'add' ? '+' : ''}${real(p.value, s)}`
category (each), choice (each vocabulary item), column (each field: columnLine), rollup: `${r.label || r.key} = ${r.expr}`
goal: goalLine(v.goal, goalScale(v), substrate)        // 04 goalText; 'none' for no goal
connection (when collection): [collection, distinct → 'unique' | metric || 'count', field || ''].filter(Boolean).join(' ')
  dates: dateField when set
  filter (each): [path, FILTER_OP_LABEL[op || 'eq'] || 'is', op exists|absent ? '' : equals ?? ''].filter(x => x !== '').join(' ')
saved in: shortSpaceLabel(tracker.space) || 'a private space'   (only when tracker.space)
visibility: v.visibility === 'public' ? 'public' : 'unlisted'    (always)
engagement: when set
share: enabled → trigger ∈ SHARE_TRIGGERS ? trigger : 'cadence'
         line = cadence ? `every ${max(1, Number(every) || 1)} logs` : `on ${trigger}`
         includeStreak === false ? `${line}, name only` : line
       not enabled but trigger or every set → 'off'
columnLine(f) = [`${f.label || f.key} - ${f.type || 'number'}`, unit, scale ? `(${scale} dp)`, rating ? `[${min ?? 1}-${max ?? 5}]`,
                 choice && vocabulary.length ? `[${vocabulary.join(' | ')}]`, required ? 'required'].filter(Boolean).join(' ')
goalScale(v) = basis field+key → that field's scale || 0; count|rollup → 0; else v.scale || 0
```

Lines joined with `\n` (no trailing newline). `specItems` splits on `\n`,
drops blanks, cuts at the FIRST colon: `{ key: `${label}-${i}`, label, value: rest.trim() }`.

#### 2.8.3 `parseSpec(text)` (exact)

```
lines = String(text || '').split(/\r?\n/); single = {}; many = { column, rollup, preset, filter, category, choice: [] }
for rawLine: line = trim; skip blank and '#…'
  at = indexOf(':'); at < 0 → error `Skipped "${line.slice(0, 40)}": every line is a key, a colon, then a value.`; continue
  key = line.slice(0, at).trim().toLowerCase(); value = rest.trim()
  column|rollup|preset|filter|category|choice → many[key].push(value)
  categories → many.category.push(...splitList(value)); choices|vocabulary → many.choice.push(...); columns → many.column.push(...)
  SINGLE_KEYS → single[key] = value (last wins)
  'saved in' → ignored on purpose (never writes into a space)
  else → error `Unknown line "${key}".`
splitList(s) = String(s || '').split(/[,\n]/).map(trim).filter(Boolean)
inputMethod = (single.input || '').trim().toLowerCase() || null
  unknown (not in INPUT_METHOD_META) → error `Input: "${inputMethod}" is not an input this app knows.` (kept in value!; `constructor` and `__proto__`, Object.prototype's lower-case keys, answer, so are no error)
substrate = (single.substrate || '').trim().toLowerCase() || ''
  not in SUBSTRATE_ORDER → error `Substrate: "${substrate}" is not a kind of tracker.`; substrate = ''
  !substrate && inputMethod → INPUT_METHOD_META[inputMethod]?.substrate || ''
  !substrate && many.column.length → 'dataset'
  !substrate → error 'No kind of tracker yet. Add a substrate: or an input: line.'
scaleRaw = single.decimals ?? single.scale; scale = isNum(scaleRaw) ? max(0, min(6, floor(Number(scaleRaw)))) : 0
config = {}; unit → config.unit
labelRaw = (single.label ?? single.colour ?? single.color ?? '').trim().toLowerCase()   // ?? : the first PRESENT key wins
  labelRaw && not in {none, grey, gray}: in LABEL_IDS → config.color; else error `Label: "${single.label || labelRaw}" is not one of the colours.`
scale → config.scale
rating: /(-?\d+)\s*(?:-|–|to)\s*(-?\d+)/ → config.rating = { min, max } (parseInt); else error 'Rating: write it as low-high, like 1-5.'
bounds: for part of split(/[·,]/): /^(min|max|step)\s+(-?\d+(?:\.\d+)?)$/i → entry[lower] = toStored(Number, scale); non-empty → config.entry
presets: /^(.*?)\s*=\s*(\+?)(-?\d+(?:\.\d+)?)\s*$/ → { value: toStored(Number(m[3]), scale), label?: trimmed m[1], op?: 'add' when '+' }
         else error `Preset "${p}": write it as a name, =, then a number.`
categories, vocabulary → raw lists (NOT cleaned here; buildFields cleans)
fields: parseColumn each; key = f.key || `f${fields.length + 1}`; uniq: key, key_2, key_3 ... against earlier fields
rollups: /^(.*?)\s*=\s*(.+)$/ → { key: slug(label) || `r${rollups.length + 1}`, expr: m[2].trim(), label? }; else error `Rollup "${r}": write it as a name, =, then a sum of columns.`
connection: parseConnection; dates → dateField; filters = many.filter.map(parseFilter).filter(Boolean) → filters when any
gScale: goalText /^\s*\w+\s+field\s+(\S+)/i → that parsed field's scale || 0; /^\s*\w+\s+(count|rollup)\b/i → 0; else scale
goal = goalText ? parseGoal(goalText, gScale, errors) : null
visibility: lowercased ∈ VISIBILITIES → it; else error `Visibility: "${single.visibility}" should be public or unlisted.`; absent → undefined
engagement: lowercased ∈ ENGAGEMENTS → it; 'default' → ''; else error `Engagement: "${single.engagement}" is not one of the choices.`
share = single.share != null ? parseShare(single.share) : null
return { ok: !!substrate, errors, value: { name: single.name || '', description: single.about || single.description || '', substrate, inputMethod,
         visibility, engagement, goal, share, color: config.color || '', config } }
```

Gotchas: `visibility` absent → the key is present with `undefined` (absent in
JSON: `JSON.stringify` drops it; Swift: absent). `label: Grey` with
`colour: moss` → `labelRaw = 'grey'` (label wins, `??` not `||`), no colour.
An unknown `input:` stays in `value.inputMethod` (draftFromSpec then picks
the substrate's first method).

`parseColumn(text, errors)`:

```
raw = trim; '' → null
m = raw.match(/^(.*?)\s*(?:—|–|:|\s-\s)\s*(.*)$/)      // em dash, en dash, colon or ' - '
label = (m ? m[1] : raw).trim(); rest = (m ? m[2] : '').trim(); !label → null
field = { key: slug(label), label, type: 'number' }
bracket = rest.match(/\[([^\]]*)\]/) → inner = trimmed; removed from rest (joined with a space, trimmed)
dp = rest.match(/\(\s*(\d+)\s*dp\s*\)/i) → scale = clamp 0...6 parseInt; removed from rest
for w of rest.split(/\s+/): low = lower; first COLUMN_TYPE → type; 'required' → required; the first other word → unit
!type → type = 'number'; if rest → error `Column "${label}" has a type this can't read, so it is a number.`   (ASCII apostrophe)
field.type = type; required → field.required = true
number|duration → unit if any; field.scale = scale (always)
rating → r = inner.match(/(-?\d+)\s*[-–]\s*(-?\d+)/); min = r ? parseInt : 1; max = r ? parseInt : 5
choice → vocab = inner.split(/\||,/).map(trim).filter(Boolean); non-empty → vocabulary
```

Key order of a parsed field: `key, label, type, required?, unit?, scale?,
min?, max?, vocabulary?`. Note `slug` here returns `''` for a label with no
ASCII alphanumerics (`'!!!'`), then the caller names it `f1`, `f2`.

`parseFilter(text)`:

```
raw = trim; '' → null
for [label, op] of FILTER_LABELS: at = raw.toLowerCase().indexOf(` ${label}`)   // NB leading space, first occurrence
   at < 0 → next; path = raw.slice(0, at).trim(); value = raw.slice(at + label.length + 1).trim(); !path → next
   f = { path, op }; op not exists/absent → f.equals = value; return f
[path, ...rest] = raw.split(/\s+/); path ? { path, op: 'eq', equals: rest.join(' ') } : null
```

The label search is a substring search: `'a.b is not x y'` → `neq` `'x y'`;
`'text is'` → `eq` `''`; `'is x'` (no leading space before `is`) → fallback
`{ path: 'is', op: 'eq', equals: 'x' }`; a path that itself contains
`" is"` matches early (`'my isbn is x'` → `{ path: 'my', op: 'eq', equals: 'bn is x' }`;
`'this is x'` is an ordinary match, `{ path: 'this', op: 'eq', equals: 'x' }`). Keep.

`parseConnection(text, errors)`: words split on whitespace; none → null;
`collection = words[0]`; not `/^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i` →
error `Connection: "${collection}" doesn't look like a collection id, like app.bsky.feed.post.`
(but kept); `conn = { collection, metric: 'count' }`; `words[1]` lowercased:
`unique|distinct` → `distinct`, `sum` → `sum`, other non-empty non-`count` →
error `Connection: "${words[1]}" is not a way to count. Use count, unique or sum.`;
`words[2]` → `field`.

`parseShare(text)`: lowercased; `''`, `off`, `none`, `no` →
`{ enabled: false }`; else `{ enabled: true, trigger: 'cadence', every: 1 }`;
`/every\s+(\d+)/` → `every = clamp 1...365`; `/on\s+(goal|record|streak|cadence)/`
→ trigger; `/name only|just the name/` → `includeStreak: false`.

#### 2.8.4 `secondsWords` and `parseGoal` (exact)

```js
function secondsWords(text) {
  return String(text || '')
    .replace(/\b(\d+)\s*h(?:\s*(\d+)\s*(?:mins|min|m)?(?!\w))?/gi, (_, h, m) => String(Number(h) * 3600 + (Number(m) || 0) * 60))
    .replace(/\b(\d+)\s*(?:mins|min|m)(?!\w)/gi, (_, m) => String(Number(m) * 60))
    .replace(/\b(\d+)\s*s(?!\w)/gi, (_, x) => String(Number(x)))
}
```

Note the first regex: `h` is NOT followed by `(?!\w)` when there are no
minutes, so in `"reach 10 hours"` `\b(\d+)\s*h` matches `10 h`, the optional
group fails on `ours`, and the text becomes `"reach 36000ours"`: not a number,
so the goal parses as `{ type: 'reach', targetValue: 0 }` with the error
`'Goal: reach needs a number.'` (verified). Reproduce exactly by hand
(`CodeUnitPattern`; `i` folds ASCII only, `\b` and `\w` ASCII, 2.0.3). The
three passes run in order over the whole goal text, each global.

```
parseGoal(text, scale, errors):
  raw = secondsWords(text).trim(); '' or /^none\b/i or /^open\b/i → null
  words = raw.split(/\s+/); type = words.shift().toLowerCase()
  type ∉ {streak, reach, range, limit} → error `Goal: "${type}" is not a kind of goal. Use streak, reach, range or limit.`; null
  basis/key: words[0] lowercased ∈ BASES → basis = shift; field|rollup && words[0] → key = shift (case kept)
  bind = basis ? { basis, key? } : {}
  streak → c = { frequency: 'daily' }; for w: FREQUENCIES → frequency; /^[x×]\d+$/i → timesPerPeriod = max(1, parseInt(w.slice(1)))
           /^\d+%$/ → rate = clamp 0...100 parseInt; → { type: 'streak', cadence: c }        // bind dropped for streak
  range  → m = words.join(' ').match(/(-?\d+(?:\.\d+)?)\s*(?:-|–|—|to)\s*(-?\d+(?:\.\d+)?)/)
           !m → error 'Goal: a range needs a low and a high, like 7-9.'; null
           → { type: 'range', ...bind, min: toStored(Number(m[1]), scale), max: toStored(Number(m[2]), scale) }
  limit  → target = first isNum word; freq = first FREQUENCIES word (lowercased)
           target == null → error 'Goal: a limit needs a number.'
           → { type: 'limit', ...bind, targetValue: toStored(Number(target) || 0, scale), direction: 'decrease', cadence: { frequency: freq || 'daily' } }
  reach  → g = { type: 'reach', ...bind }; target = null
           for i: w = words[i], low = lower
             'from' && isNum(next) → g.startValue = toStored(Number(next), scale); i++
             'by' && next → d = next; iso = /T/.test(d) ? d : dateToIso(d); iso → deadline else error `Goal: "${d}" is not a date. Write it like 2026-10-31.`; i++
             'per' && next → p = lower next; /^\d+d$/ → period 'rolling', rollingWindowDays = clamp 1...365 parseInt; day|week|month → period; i++
             AGGREGATIONS → aggregation; 'down'|'decrease' → direction 'decrease'; 'up'|'increase' → 'increase'
             'overall' → scope 'overall'; 'current' → scope 'current'
             target == null && isNum(w) → target = Number(w)
           target == null → error 'Goal: reach needs a number.'
           g.targetValue = toStored(target || 0, scale)
           aggregation === 'mean' && !scope → scope = 'current'
           → g
```

`dateToIso(d)` (04): local midnight ISO of a `YYYY-MM-DD`, else undefined.
A `T` deadline is kept verbatim (not normalized). Vectors in section 5.4.

#### 2.8.5 `specVerdict(text, errors = [])`

`lines` = non-blank, non-`#` trimmed lines; `understood = max(0, total - errors.length)`;
`text = total ? `${understood} of ${total} lines understood` : 'Nothing pasted yet'`.

### 2.9 `presetShape.js`

```
shapeOf(preset): !preset → 'bars'
  time → 'clips'; dataset → 'rows'; game → 'game'; project → 'project'
  list → inputMethod === 'choice' ? 'choice' : 'notes'
  toggle → 'yesno'; counter → 'ticks'; rating → 'steps'; else 'bars'
personaShape(persona, lookup = getPreset):
  shapes = (persona?.presetIds || []).map(id => shapeOf(lookup(id)))
  shapes.find(s => s !== 'yesno') || shapes[0] || 'bars'
```

Note `shapeOf` checks the substrate first, then the input method WITHOUT
checking `substrate === 'number'` (a preset with only `inputMethod: 'toggle'`
is `'yesno'`).

### 2.10 `homeModel.js`

Inputs are named (`config` = the check-ins Singleton or its value,
`deviceFor(id)`, `records` = occurrence records, `trackers`,
`entriesByTracker`, `laterFor(id, day)`, `letGo: Set<'<id>|<date>|<n>'>`,
`remindersLive` (new since 80b1978: reminders can reach this device now,
the web's `hooks/useRemindersLive.js`: push supported, the server set up,
notifications allowed; `false` keeps every "This device will remind you"
out; default `true`), `now`). Constants:

```js
export const SOON_MINUTES = 60
const STILL_TO_COME = new Set(['upcoming', 'due', 'waiting', 'open', 'in-progress'])
export const EVENING_FROM = '17:00'
const DAY_LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
```

Helpers: `validDate(d) = d instanceof Date && !isNaN(d.getTime())`;
`msOf(x)` = a valid Date's time, a string's `Date.parse`, else NaN;
`lowerFirst`; `live(t)`; `entriesOf(byTracker, uri)` = the array or `[]`.

#### 2.10.1 Words

- `partOfDay(now)`: hour (12 for an invalid date) `< 12` morning, `< 18`
  afternoon, else evening. `greetingFor(now)` = `Good ${partOfDay(now)}`.
- `remindsHere(checkin, device, live = true)` = `live === true && device?.remind === true && reminderEligibility(checkin, device) === 'ok'`
  (04). Copy mentions a reminder only then (spec §10.10). `live` is
  `remindersLive`; with A5's local notifications the app passes whether
  they can reach this device (notification permission granted; the
  reading is the app's, 11). Only a strict `true` counts (`'yes'` is
  false). Vectors:
  count check-in → false; times with a time and remind → true; without
  `remind` → false; with `live: false` → false.
- `dueSoon(checkin, next, now)` (new since 80b1978): does an upcoming
  occurrence read as due now?

```
next?.state !== 'upcoming' || !validDate(now) || !validDate(next.at) → false
normalizeSchedule(checkin?.schedule).kind === 'random' → false      // a random moment never does (04)
→ next.date === dayKey(now) && (next.at - now) / 60000 <= SOON_MINUTES
```

  `next` is 04's `nextOccurrence` (or `soonestCheckin(...).next`). Home's
  hero (`describe`) and the sidebar's next check-in chip (the web's
  `hooks/useNextCheckin.js`, 11's `NextCheckin.summary`) both ask it, so at
  20:20 for a 20:30 check-in both say "6 to go", never "Next at 20:30". A
  `next.at` already past with the state still `upcoming` gives a negative
  gap and reads due. Swift: `HomeModel.dueSoon(_ checkin: CheckinDef?, _
  next: SlotState?, now: Date, cal: JSCalendar) -> Bool` (`SlotState` is
  04's `nextOccurrence` result).
- `dateLine(now, locale)`: invalid → `''`; else
  `toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long' })`.
- `checkinTitle(checkin)`: trimmed name → `${name} check-in`, else
  `'Your check-in'`.
- `timeWords(seconds)`: `s = Number(seconds) || 0`; `< 60` →
  `'Under a minute'`; `m = Math.round(s / 60)`; `m <= 1` →
  `'About a minute'`; else `About ${m} minutes` (80 → a minute, 200 → 3).
- `streakText(st)`: `n = st?.length || 0`; `n <= 0` → `''`;
  `${n}-${st.unit === 'week' ? 'week' : 'day'} streak`.
- `weekdayOf(day)`: `parseDay(day)` (04 checkin) → `DAY_LONG[getDay()]`, else `''`.
- `untilWords(d)` (private): invalid → `'noon'`; 12:00 → `'noon'`; else `hhmm(d)`.
- `listWords(names)`: non-empty only; 0/1 → the one or `''`;
  `${all but last joined ', '} and ${last}`.
- `clockOf(mins)`: `m = ((Math.round(mins) % 1440) + 1440) % 1440` →
  `HH:MM`.
- `randomStretch(window, count, k)`:

```
start = parseClock(window?.start ?? window?.from); end = parseClock(window?.end ?? window?.to)
if start == null || end == null || start === end || start >= 1440 → DEFAULT_RANDOM_WINDOW (04: start '10:00', end '20:00')
if end <= start → end += 1440
n = max(1, Number(count) || 1); i = min(n, max(1, Number(k) || 1)); w = (end - start) / n
→ { from: clockOf(start + w * (i - 1)), to: clockOf(start + w * i) }
```

Vectors: `({ from: '10:00', to: '20:00' }, 3, 1)` → `10:00`/`13:20`;
`(…, 3, 3)` → `16:40`/`20:00`; `(null, 2, 2)` → `15:00`/`20:00`;
`({ from: '22:00', to: '02:00' }, 2, 2)` → `00:00`/`02:00`.

#### 2.10.2 `configOf`, `hasCheckins`

`configOf(config)`: `v = config?.value` when it is an object, else `config`;
`list = v.checkins` (array) filtered to `c && typeof c.id === 'string'`;
returns `{ list, pausedUntil: v?.pausedUntil, pauses: v?.pauses }`.
`hasCheckins(config) = configOf(config).list.length > 0`.

#### 2.10.3 `describe(r, ctx)` (private; one ranked check-in)

`r = { checkin, next }` from `rankCheckins` (04). `ctx = { now, today,
trackers, entriesByTracker, laterFor, recordsR, opts, deviceFor,
remindersLive }`.

```
device = deviceFor(id); sched = normalizeSchedule(checkin.schedule); name = checkinTitle(checkin)
target = startTarget(checkin, device, recordsR, now, opts); startable = !!target
if !next:
  sched.kind !== 'anytime' || !startable || isPaused(checkin, now, opts.pausedUntil) → null
  progress = progressFor(checkin, null, trackers, entriesByTracker, laterFor(id, today), today); !progress.total → null
  → { id, checkin, name, kind, actionable: false, today: false, state: 'anytime', startable, startLabel: 'Start',
      subtitle: `${plural(total, 'tracker', 'trackers')} · start any time`, queue: [], pending: [], date: today }
day = next.date || today; record = next.record || null; later = laterFor(id, day)
progress = progressFor(checkin, record, ..., later, day); queue = queueFor(...same...)
!progress.toGo → null
slots = random|count ? slotProgress(checkin, device, recordsR, day, now, opts) : null
at = valid next.at or null
words = timeWords(progress.seconds); weekly = count && period === 'week'; periodWord = weekly ? 'this week' : 'today'
reminds = remindsHere(checkin, device, ctx.remindersLive)
actionable = true; soon = false; catchUp = next.catchUp || next.rank === 3
switch next.state:
 'in-progress' | 'due':
    catchUp → state 'catchup'; line `Open until ${untilWords(next.closesAt)}, and dated ${weekdayOf(day)}.`; subtitle 'Left from last night'
    else    → state 'due'; line = words; subtitle `${toGo} to go`
    in-progress → startLabel 'Continue'
 'waiting' → state 'waiting'; line = at ? `A moment came at ${hhmm(at)}. ${words}.` : `${words}.`
             subtitle = (slots?.waiting || 1) > 1 ? `${slots.waiting} are waiting` : 'One is waiting'
 'open'    → count: state 'partial'; headline `${slots.done} of ${slots.total} ${periodWord}`; line `${words}. Any time ${periodWord}.`; subtitle = headline
             else: state 'due'; line = words; subtitle `${toGo} to go`
 'upcoming':
    isToday = next.date === today
    random → stretch = randomStretch(device?.window, sched.count, next.slot); between = `between ${from} and ${to}`
       isToday && slots?.done > 0 → state 'partial'
           line = reminds ? `This device reminds you next ${between}, or answer now.` : `The next moment comes ${between}, or answer now.`
           subtitle `${slots.done} of ${slots.total} today`
       else → actionable false; state 'upcoming'
           headline = isToday ? 'Later today' : next.date === addDays(today, 1) ? 'Tomorrow' : weekdayOf(next.date)
           line = reminds ? (isToday ? `This device reminds you ${between}, or answer now.` : `This device reminds you ${between}.`)
                          : (isToday ? `The first moment comes ${between}, or answer now.` : `Between ${from} and ${to}.`)
           subtitle `Between ${from} and ${to}`
    dueSoon(checkin, next, now) → state 'due'; soon = true; line = words       // isToday and at most 60 minutes away (2.10.1); same answer as 80b1978's inline test
           lineDesktop `${words}. It asks at ${hhmm(at)}, or start now.`; subtitle `At ${hhmm(at)} · ${toGo} to go`
    else → actionable false; state 'upcoming'; when = at ? hhmm(at) : null
           headline = isToday ? (when ? `Next at ${when}` : 'Later today') : tomorrow ? (when ? `Tomorrow at ${when}` : 'Tomorrow')
                     : (when ? `${weekdayOf(date)} at ${when}` : weekdayOf(date))
           early = isToday && startable
           tail = reminds ? (early ? ' This device will remind you, or start it early.' : ' This device will remind you.') : early ? ' You can start it early.' : ''
           line `${plural(toGo, 'tracker', 'trackers')}, ${lowerFirst(words)}.${tail}`; subtitle = headline
 default → null
→ { id, checkin, name, kind: sched.kind, state, actionable, soon, catchUp: state === 'catchup', today: day === today, date: day,
    n: next.n ?? null, rkey: next.rkey ?? null, at, remaining: waiting ? max(1, slots?.waiting || 1) : toGo,
    done: slots?.done ?? progress.done, total: slots?.total ?? progress.total, toGo, headline, line,
    lineDesktop: lineDesktop || line, startLabel, startable, subtitle,
    queue: queue.map(q => ({ id: q.uri, name: q.tracker?.value?.name || 'Untitled', color: colorIdOf(q.tracker) })),
    pending: queue.map(q => q.uri) }
```

`startLabel` is `undefined` except `'Continue'` (in progress) and `'Start'`
(anytime); `headline` is `undefined` unless set. Swift: optionals.

#### 2.10.4 `homeCheckins(input)` (exact)

```
empty = { hasCheckins: false, hero: null, upcoming: null, others: [], catchUps: [], lastNight: null, pending: Set(), pendingAt: Map(), pendingWord: 'tonight', allPaused: false }
!validDate(now) → empty; { list, pausedUntil, pauses } = configOf(config); !list.length → empty
today = dayKey(now); opts = { pausedUntil, pauses }
recordsR = withLetGo(records, letGo, now); laterR = laterWithLetGo(laterFor, letGo)
ctx = { now, today, trackers, entriesByTracker, laterFor: laterR, recordsR, opts, deviceFor, remindersLive }   // remindersLive = true by default
ranked = rankCheckins({ checkins: list, pausedUntil, pauses }, deviceFor, recordsR, now)
described = ranked.map(describe).filter(Boolean)
hero = described.find(d => d.actionable) || null
upcoming = hero ? null : described.find(d => d.state === 'upcoming') || null
lead = hero || upcoming
others = described.filter(d => d !== lead && !d.catchUp && (d.actionable || d.state === 'anytime'))
laterToday = described.filter(d => d !== lead && !others.includes(d) && d.state === 'upcoming' && d.today)
if lead: st = checkinStreak(lead.checkin, records /* REAL records */, now, { device: deviceFor(lead.id), pausedUntil, pauses })
   text = streakText(st); extra = { streak: text, streakRkey: text ? lastFinishedRkey(records, lead.id) : null }; merged into hero or upcoming
pending/pendingAt/early:
  for d of [lead, ...others, ...laterToday]: skip !d || !d.today || d.catchUp || d.state === 'anytime'
     each q of d.pending → pending.add; pendingAt keeps the FIRST time seen (d.at || null)
     t = d.at minutes of day or null; t == null || t < 17:00 → early = true
  for r of ranked with r.next && (r.next.catchUp || r.next.rank === 3), kind !== 'anytime':
     for o of occurrenceStates(r.checkin, deviceFor(id), recordsR, today, now, opts):
        skip !STILL_TO_COME.has(o.state) || (o.date && o.date !== today)
        queue = queueFor(r.checkin, o.record || null, trackers, entriesByTracker, laterR(id, today), today); skip empty
        at = valid o.at or null; add every q.uri (pendingAt first wins); same early rule
catchUps (in config list order): yesterday = addDays(today, -1)
  cu = catchUpFor(checkin, deviceFor(id), recordsR, now, { ...opts, later: laterR(id, yesterday) }); none → skip
  occ = cu.occurrence
  skip when hero?.catchUp && hero.id === checkin.id && hero.date === cu.date
  skip when cu.reason === 'unfinished' && letGo.has(letGoKey(id, cu.date, occ.n))
  queue = queueFor(checkin, occ.record || null, trackers, entriesByTracker, laterR(id, cu.date), cu.date)
  uris = cu.reason === 'later' ? cu.later.filter(u => queue.some(q => q.uri === u)) : queue.map(q => q.uri); none → skip
  names = uris → tracker name || 'Untitled'; n = uris.length
  subject = n <= 3 ? listWords(names) : checkinTitle(checkin); verb = n === 1 || n > 3 ? 'is' : 'are'
  push { key: letGoKey(id, cu.date, occ.n), id, name: checkinTitle(checkin), date: cu.date, n: occ.n ?? null, rkey: occ.rkey ?? null,
         reason: cu.reason, title: n === 1 ? 'One left from last night' : `${n} left from last night`,
         text: `${subject} ${verb} open until ${untilWords(cu.until)}, and will be dated ${weekdayOf(cu.date)}.`,
         color: colorIdOf(tracker of uris[0]), uris, names }
lastNight (only now.getHours() < 12):
  best = among records (REAL) with readOccurrence(r) o: o.date === yesterday && o.finished && list has o.checkin; max msOf(o.finishedAt)
  fin = new Date(msOf(best.finishedAt)); fin minutes >= 17:00 →
  lastNight = { id: best.checkin, date, n, rkey, title: 'Last night', subtitle: `${checkinTitle(checkin)} · ${best.answered.length} answered · ${hhmm(fin)}` }
allPaused = list.every(c => isPaused(c, now, pausedUntil))
→ { hasCheckins: true, hero, upcoming, others, catchUps, lastNight, pending, pendingAt, pendingWord: early ? 'today' : 'tonight', allPaused }
```

Notes: `catchUps` text uses `"will be dated"` while the hero's catch-up line
says `"and dated"` (different strings on purpose). `pendingAt` values are
`Date | null`; Swift holds `pending` and `pendingAt` as one
`PendingTrackers` (each URI once, in first-met order, with the first moment
met), and `whenAsked` reads it. With all check-ins paused `hero` is null and `allPaused`
true. `lastFinishedRkey(records, id)`: newest finished occurrence with an
rkey by `date` (string) then `n || 0`. `whenAsked(pendingAt, uri)`: not in
the map → `''`; `at` at or after 17:00 → `'Tonight'`, else (or null) `'Today'`.

Bench vectors (fixture): D1 (Sun 20:20): hero Evening, state `due`,
remaining 6, line `'About 2 minutes'`, lineDesktop
`'About 2 minutes. It asks at 20:30, or start now.'`, streak
`'23-day streak'`, queue `Water, Stretch, Mood, Run, Strength, Garden log`
colours `slate, moss, plum, brick, kraft, mustard`, `others` and `catchUps`
empty, `lastNight` null, `pendingWord` `'tonight'`. Full list in section 5.8.

#### 2.10.5 Today's trackers

- `dayWords(tracker, entries, key)` (exact):

```
list = entries on key; none → null
time    → { text: fmtDur(Σ value), clock: false }
list    → { text: n === 1 ? 'A note' : plural(n, 'note', 'notes'), clock: true }
dataset → { text: 'Done', clock: true }
game    → { text: `${n} played`, clock: true }
non-number → null
number: real = fromStored(Number(LAST entry's value) || 0, scale)
  toggle → { text: real > 0 ? 'Done' : 'Not done', clock: true }
  rating → { text: ratingWord(tracker, real) || figure(real, scale), clock: true }
  else   → { text: `${figure(real, scale)}${unit ? ` ${unit}` : ''}`, clock: true }
figure(n, scale) = !finite → '' : scale > 0 ? n.toFixed(min(scale, 3)) : formatReading(n, '', '')    // formatReading = formatNum when a number
ratingWord(t, real) = labels[Math.round(real) - min] || ''   (min = finite Number(rating.min) else 1)
```

- `inCheckinOrder(trackers, config)` (private): trackers in check-in order
  (each once, by the check-ins' `trackers` arrays), then the rest in store
  order.
- `soFarToday({ trackers, entriesByTracker, config, pending, now })`:
  invalid now → `[]`; for each tracker in check-in order: skip not live,
  `pending.has(uri)`, project; `w = dayWords(...)`; none → skip;
  `last = today's entries' stamps (updatedAt || createdAt || endedAt) with finite Date.parse, .sort().pop()`
  (string sort of ISO stamps); `clock = w.clock && last ? hhmm(new Date(Date.parse(last))) : null`;
  push `{ uri, name: name || 'Untitled', color: colorIdOf(t), glyph: glyphNameFor(t), value: clock ? `${w.text} · ${clock}` : w.text }`.
  D1: `['Meditate: Done · 07:12', 'Weight: 71.4 kg · 07:05', 'Reading: 1h 06m']`.
- `todayTrackers({ trackers, entriesByTracker, config, now })`: key =
  `dayKey(now)` or null; in check-in order; skip not live and projects;
  `logged = key && entries.some(date === key)`; skip `!logged && hasConnection(t)`;
  push to `done` or `todo`, and to `all`.
- `steadySplit(today, pins)`: `done = Set(today.done uris)`; iterate
  `today.all || [...todo, ...done]`; `where = pins?.get?.(uri) || (done.has(uri) ? 'done' : 'todo')`;
  push to `out.done` when `where === 'done'`, else `out.todo`. `steadySplit(null, null)`
  = `{ todo: [], done: [] }`.

#### 2.10.6 `rowReading(tracker, entries, now, ctx)` and `trackerSubtitle`

```
rowReading: list = entries || []; key = dayKey(now); today = list on key
number toggle → week = weekSummary(tracker, list, { window: weekWindow(now, now), now, ctx })   // kept.js
     /-day streak$/.test(week) → week
     !today.length → 'Not done yet'; last today value > 0 ? 'Done today' : 'Not done today'
time && Σ today > 0 → `${fmtDur(secs)} today`
number rating && !today.length → 'Not rated yet'
g = hasActiveGoal ? goal : null
number && (input || 'value') === 'value' && !today.length && !(g reach with targetValue != null):
     last = list.at(-1); !last?.value?.date → 'Nothing logged yet'
     w = dayWords(tracker, [last], last.date)
     when = last.date === addDays(key, -1) ? 'yesterday' : `on ${dayName(new Date(`${last.date}T12:00:00`))}`
     → `Last ${w.text} ${when}`
→ zeroOf(trackerReading(tracker, list, now, ctx))        // 04 readings
zeroOf(text) = String(text ?? '').replace(/^0\.0+ of /, '0 of ')
trackerSubtitle(tracker, entries, now, ctx, { offProfile = true }):
  auto = hasConnection; reading = rowReading(...); auto → reading.replace(/ · auto$/, '')
  bits = [reading]; auto → 'automatic'; space URI or tracker.space → 'private space'; else offProfile && visibility !== 'public' → 'off your profile'
  bits.filter(Boolean).join(' · ')
```

Vectors (fixture D1): Meditate `'13-day streak'`, Stretch `'5-day streak'`,
Reading `'1h 06m today'`, Mood `'Not rated yet · off your profile'`, Water
`'5 of 8 today'`, Weight `'71.4 kg today'`; Monday 09:00 Weight
`'Last 71.4 kg yesterday'`; Wednesday `'Last 71.4 kg on Sun 18'`; Stretch on
Monday `'Not done yet'`; `offProfile: false` → `'Not rated yet'`; Weight in a
space → `'71.4 kg today · private space'`; auto → ends `' · automatic'`.

#### 2.10.7 `newWeekReadings({ trackers, entriesByTracker, config, now })`

Only on an ISO Monday (`isoWeekday(dayKey(now)) === 1`, 04), else `[]`.
`thisWeek = Set(weekWindow(now, now) keys)`; `lastWeek` = keys of
`weekWindow(new Date(y, m, d - 7, 12), now)`. For each live tracker with an
active goal that is weekly (`cadence.frequency === 'weekly' || period === 'week'`):

```
streak or (reach && basis === 'count'):
   target = streak ? Number(timesPerPeriod) || 1 : Number(targetValue) || 0; !target → skip
   days(set) = entries in set (number: value > 0); streak → distinct dates; else count
   value = `${days(thisWeek)} of ${target} · last week ${days(lastWeek)}`
reach && sum && targetValue != null:
   time   → `${fmtDur(Σ this)} of ${fmtDur(Number(targetValue) || 0)} · last week ${fmtDur(Σ last)}`
   number → target = fromStored(targetValue, scale); short(n) = figure(n) with trailing zeros after '.' stripped
            zeroOf(`${figure(Σ this)} of ${short(target)}${unit ? ` ${unit}` : ''}`) + ` · last week ${figure(Σ last)}`
value → push { uri, name, color, glyph, value }
```

D1b (Mon 07:30): `['Run: 0 of 20 km · last week 20.0', 'Strength: 0 of 3 · last week 3']`.

#### 2.10.8 The week ledger

- `ledgerCell(c, pending, pendingWords)` (private) maps a `kept.ledgerRows`
  cell: `figure` → `{ kind: today && pending ? 'partial' : 'value', text: c.figure }`;
  `done` → `{ kind: 'done', sr: c.text || 'Done' }`; `not-done` →
  `{ kind: 'nothing', sr: c.text || 'Not done' }`; `note` →
  `{ kind: 'note', sr: c.text || 'A note' }`; `pending` → pending ?
  `{ kind: 'pending', sr: pendingWords }` : `{ kind: 'future', sr: 'Nothing yet' }`;
  `future` → `{ kind: 'future', sr: 'Not yet' }`; else `{ kind: 'nothing' }`.
- `weekFigure(tracker, entries, summary, win, now)`:

```
g = hasActiveGoal ? goal : null; per = Number(g?.cadence?.timesPerPeriod)
streak && weekly && per > 0 → days = distinct dates in window keys <= today (number: value > 0); `${days} of ${per}`
out = zeroOf(String(summary || '').replace(/^No days at /, '0 days at '))
unit && /^\d+ days? at /.test(out) && out.endsWith(` ${unit}`) → out.slice(0, -unit.length - 1)
→ out
```

- `spaceSentence(names)`: none → `''`; one → `${n} is in a private space.`;
  `${n.length <= 3 ? listWords(n) : `${n.length} of these`} are in private spaces.`
- `visibilitySentence(rows)`: `off` = names with `offProfile`; no rows →
  `''`; none off → `'All of these are public.'`; all off → one row ?
  `${off[0]} is off your profile.` : `'All of these are off your profile.'`;
  else `${off.length <= 3 ? listWords(off) : `${off.length} of these`} ${off.length === 1 ? 'is' : 'are'} off your profile. The rest is public.`
- `weekLedger({ trackers, entriesByTracker, config, order = [], pending = Set, pendingWord = 'tonight', now, hrefFor = () => undefined })`:

```
invalid now → { caption: '', days: [], groups: [], footnote: '', footnoteKind: 'public', words: {}, empty: true }
win = weekWindow(now, now)
days = win.cols.map(c => d = new Date(`${c.key}T12:00:00`); c.today ? { short: 'Today', long: 'Today', today: true } : { short: dayName(d), long: `${DAY_LONG[d.getDay()]} ${d.getDate()}` })
inSpace(t) = space URI || t.space; usable = live && !project && !inSpace
byUri = Map of usable trackers; spacesLeftOut = some live non-project tracker in a space
ids = [...order.filter(id in list), ...list ids not in order]
pendingWords = `Still to come ${pendingWord}`
rowsFor(ts) = ledgerRows(ts, entriesByTracker, { window: win, now, ctx: { trackers, entriesByTracker } }).map((r, i) => ({
   id: r.id, name: r.name, color: colorIdOf(ts[i]), offProfile: ts[i].value?.visibility !== 'public', href: hrefFor(ts[i]),
   cells: r.cells.map(c => ledgerCell(c, pending.has(r.trackerUri), pendingWords)),
   summary: weekFigure(ts[i], entriesOf(entriesByTracker, ts[i].uri), r.week, win, now) }))
groups: for id of ids: c's trackers that are usable and not used yet (marking used) → { id, title: checkinTitle(c), rows } when any
rest = usable trackers (store order) not used → { id: 'none', title: groups.length ? 'Not in a check-in' : undefined, rows }
rows = all rows; anyPending = some cell kind pending|partial
footnote = [visibilitySentence(rows), anyPending ? `Dashed days are still to come ${pendingWord}.` : ''].filter(Boolean).join(' ')
caption = `${spacesLeftOut ? 'Your trackers outside spaces' : 'Every tracker'}, Monday to Sunday${groups.length > 1 || list.length ? ', grouped by check-in' : ''}`
→ { caption, days, groups, footnote, footnoteKind: rows.some(offProfile) ? 'off-profile' : 'public', words: { pending: pendingWords }, empty: rows.length === 0 }
```

`title: undefined` (absent) for the lone ungrouped group. DD1 vectors in
section 5.8.

#### 2.10.9 Friends and the challenge rail

- `itemDay(it)`: `Date.parse(it.createdAt || it.startedAt || '')` finite →
  `dayKey(new Date(t))`, else `it.date || null`.
- `friendsToday(items, now, myDid = null)`:

```
invalid now → []; today = dayKey(now)
people (Map, insertion order) of items with actorDid, actorDid !== myDid, itemDay === today:
   { did, name: actorName || (actorHandle ? `@${actorHandle}` : 'Someone'), handle: actorHandle || '', avatar: actorAvatar || '', items }
per person: sorted = items sorted by String(createdAt).localeCompare (ascending)
   tracks (Map by trackerUri || name, first-seen order): { name: it.name || 'a tracker', items }
   what = tracks.map(first = items[0]:
       time → `${name} ${fmtDur(Σ Number(x.value) || 0)}`
       number && (inputMethod || 'value') === 'value' && first.value != null →
           last = items.at(-1); real = fromStored(Number(last.value) || 0, last.scale || 0)
           `${name} ${(last.scale || 0) > 0 ? real.toFixed(min(scale, 3)) : formatReading(real, '', '')}${last.unit ? ` ${last.unit}` : ''}`
       else → name).join(', ')
   latest = sorted.at(-1); t = Date.parse(latest.createdAt)
   push { did, name, handle, avatar, what, time: finite ? hhmm(new Date(t)) : '', count: sorted.length, latest: finite ? t : 0 }
sort by latest descending (b.latest - a.latest)
```

Vector: section 5.8 ("Run 8.4 km, Water" at 20:12; "Reading 1h 10m").

- `FRIENDS_FAILED = 'Friends’ check-ins didn’t load just now.'` (new; shown
  as an error, with its icon, beside the challenge card's own failed words).
- `friendsQuiet({ configured, following, loading, people, online = true, live = false, failed = false })`
  (the order changed since 80b1978: people already read now stay shown
  offline, while a read runs again, and after one that failed):

```
!configured → 'Friends’ check-ins are coming online.'
!following  → 'Follow people to see their check-ins here.'
(people || []).length → ''
!online     → 'Friends’ check-ins load when you’re online.'
loading     → null
→ failed ? FRIENDS_FAILED : live ? 'No one you follow has checked in today.' : 'Friends’ check-ins are coming online.'
```

  `configured` means the AppView is set up, not deployed (data-map §3.1),
  so an empty read says "no one checked in" only once `live`; a read that
  didn't come back says so rather than passing for a dark AppView. (U+2019
  in `Friends’`, `you’re`, `didn’t`.)
- `friendsCountText(n)` = `${plural(n, 'person', 'people')} checked in today`.
- `ordinal(n)`: `s = ['th', 'st', 'nd', 'rd']; v = n % 100; `${n}${s[(v - 20) % 10] || s[v] || s[0]}``.
  JS negative/`-0` indices are `undefined`/`'th'`; the result is the English
  rule: 11-13 → th, else 1 → st, 2 → nd, 3 → rd, else th. Swift: implement
  the rule (`[1, 2, 3, 4, 11, 12, 13, 21, 22]` →
  `1st 2nd 3rd 4th 11th 12th 13th 21st 22nd`).
- `pickChallenge(participations, challengeOf, lifecycleOf)`:
  `list = participations.map(p => ({ participation: p, challenge: challengeOf(p.value?.challenge) || null })).filter(x => x.participation?.value?.challenge)`;
  `active` = those with a challenge and `lifecycleOf(challenge.value) === 'active'`;
  sort by `endOf(a) - endOf(b) || joined(a).localeCompare(joined(b))` with
  `endOf = Date.parse(endDate)` or `Infinity`, `joined = String(createdAt || rkey || '')`;
  return `active[0] || null`. Two `Infinity` ends → NaN → falls through to `joined`.
- `daysFmt(n)` = `plural(Math.round(Number(n) || 0), 'day', 'days')` (new;
  a figure counted in days: a streak, a board of days logged; `1.4` →
  `'1 day'`, `2.5` → `'3 days'`, `null` → `'0 days'`).
- `rankLine(ranked, v, fmt, unit = '')` (signature changed since 80b1978):
  `words = gapWords(ranked, v, fmt, unit)` (06's `groups.js#gapWords`, the
  words the challenge's page uses); `words ? `${words}.` : ''`. `ranked`
  is `groups.js#rankRows` output (`[{ you, current, rank }]`, real numbers,
  ties sharing a rank) and `v` the challenge record (its goal decides
  whether lower is better), so the rail and the challenge page never
  disagree: two tied above you share 1st and the gap is to 1st; sharing
  1st with everyone on the board is `'Level with 1st.'`; a limit or a
  decreasing reach ranks the least first; a time board prints a duration
  and no unit. The old row-index rule (gap to the row above, "Level with
  2nd" when first) is gone. Swift: `HomeModel.rankLine(_ ranked:
  [RankedRow], _ v: ChallengeValue?, fmt: @escaping (Double?) -> String,
  unit: String) -> String` over 06's `Groups.gapWords` (06 owns `RankedRow`,
  `rankRows`, `fmtFor`).

### 2.11 `homeLetGo.js`

- `letGoKey(id, date, n)` = `` `${id}|${date}|${n}` `` (n printed with JS
  `String`, `1` → `'1'`, `undefined` → `'undefined'`).
- `withLetGo(records, letGo, now)`:

```
list = Array.isArray(records) ? records : []; !letGo || !letGo.size → list (same array)
stamp = valid now ? now.toISOString() : new Date(0).toISOString()
for r of list: o = readOccurrence(r) (04); key = o && letGoKey(o.checkin, o.date, o.n)
   o && letGo.has(key) → seen.add(key); out.push(o.finished ? r : { ...r, value: { ...(r.value || r), finishedAt: stamp } })
   else out.push(r)
for key of letGo not seen: [id, date, nStr] = key.split('|'); n = Number(nStr); rkey = occurrenceRkey(id, date, n) (04); none → skip
   out.push({ uri: null, rkey, value: { checkin: id, date, n, answered: [], skipped: [], startedAt: stamp, finishedAt: stamp } })
```

- `laterWithLetGo(laterFor, letGo)`: `read` = `laterFor` when a function,
  else `() => []`; no let-go → `read`; `days` = `'<id>|<date>'` of every key
  whose id and date are both non-empty (`if (id && date)`);
  returns `(id, date) => days.has(`${id}|${date}`) ? [] : read(id, date)`.
- `letGoContext({ records, laterFor, letGo, now })` =
  `{ records: withLetGo(...), laterFor: laterWithLetGo(...) }`.

### 2.12 `boardGroups.js`

```js
const NUMBER_WORD = { 1: 'Once', 2: 'Twice' }
scheduleWords(checkin): s = schedule || {}; n = max(1, Number(s.count) || 1); times = NUMBER_WORD[n] || `${n} times`
  anytime or no kind → 'Any time'; count → `${times} a ${period === 'week' ? 'week' : 'day'}`; random → `${times} a day, at random`; else `${times} a day`
whenWords(next, today): !next?.at → ''; t = hhmm(at); same day (or no date) → t; tomorrow → `Tomorrow ${t}`; else `${weekdayName(date)} ${t}`
```

`checkinGroups({ trackers, checkins, records = [], entriesByTracker = {}, now = new Date(), device = () => null, later = () => [] })` (exact):

```
v = Array.isArray(checkins) ? { checkins } : checkins?.value is object ? checkins.value : checkins || {}
list = (v.checkins array).filter(c => c?.id); opts = { pausedUntil: v.pausedUntil, pauses: v.pauses }
pool = live(trackers) (with uri); byUri; today = dayKey(now)
!list.length → pool.length ? [{ key: 'none', kind: 'none', checkinId: null, title: null, state: 'none', meta: '', doneAt: '', toGo: 0, trackers: pool }] : []
rated = list.map((checkin, i) => {
  dev = device(checkin.id) || null; paused = isPaused(checkin, now, opts.pausedUntil)
  next = paused ? null : nextOccurrence(checkin, dev, records, now, opts)
  prog = slotProgress(checkin, dev, records, today, now, opts)
  todayRecs = records with value.checkin === id && value.date === today && value.finishedAt
  lastFinish = todayRecs finishedAt sorted (string) .pop()
  busyToday = next && next.date === today && next.state ∈ {due, waiting, in-progress, open}
  state = paused ? 'paused' : prog.met && !busyToday ? 'done' : 'active'
  doneAt = done && lastFinish ? hhmm(new Date(lastFinish)) : ''
  return { checkin, i, dev, next, prog, state, doneAt } })
RANK = { active: 0, done: 1, paused: 2 }
sort: RANK diff || (both active? (next?.rank ?? 9) diff || (next?.at?.getTime() ?? Infinity) diff : 0) || i diff
groups: claimed Set; for r: mine = r.checkin.trackers live & unclaimed → claim
   skip none; title = `${r.checkin.name || 'Your'} check-in`
   paused → meta 'Paused'; done → `Done${doneAt ? ` ${doneAt}` : ''} · ${mine.length}`
   active → date = next?.date || today; p = progressFor(checkin, next?.record || null, pool, entriesByTracker, later(id, date), date)
            toGo = p.toGo; when = whenWords(next, today) || scheduleWords(checkin)
            meta = [when, toGo ? `${toGo} to go` : 'Nothing left to ask'].filter(Boolean).join(' · ')
   push { key: id, kind: 'checkin', checkinId: id, title, state, meta, doneAt, toGo, trackers: mine }
rest = pool unclaimed → { key: 'none', kind: 'none', checkinId: null, title: 'Not in a check-in', state: 'none', meta: '', doneAt: '', toGo: 0, trackers: rest }
```

Gotchas: records are NOT let-go-filtered here; `nextOccurrence` (04) not
`rankCheckins`; the sort's time key compares `Date` numbers (`NaN` from
two Infinities falls through). Fixture: `'Evening check-in | Morning
check-in | Not in a check-in'`, evening meta `'20:30 · 6 to go'`, morning
`'Done 07:12 · 2'`.

`folderGroups(trackers, folders, { withEmpty = false })`:

```
pool = live(trackers)
groups = groupTracks(pool, folders).map(g => ({ key: g.key, kind: ungrouped ? 'none' : 'folder', checkinId: null,
   title: ungrouped ? (g.name ? 'In no folder' : null) : g.name, state: ungrouped ? 'none' : 'folder',
   meta: ungrouped ? '' : plural(tracks.length, 'tracker', 'trackers'), doneAt: '', toGo: 0, trackers: g.tracks }))
!withEmpty → groups
all = folders.filter(f => f?.uri && !isSpaceDescriptor(f)); shown = Set(group keys)
no folder of `all` missing from shown → groups
out = for f of all: shown → its group; else members = f.value.members || []
   empty = members.some(u => allUris.has(u) && !liveUris.has(u)) ? 'Its trackers are archived.' : 'Nothing in it yet.'
   push { key: f.uri, kind: 'folder', checkinId: null, title: f.value?.name || 'Folder', state: 'folder', meta: 'Empty', doneAt: '', toGo: 0, trackers: [], empty }
rest = groups.find(kind === 'none') → push { ...rest, title: 'In no folder' }
```

`allUris` = every tracker uri passed (archived too); `liveUris` = pool's.
Without folders and `withEmpty`, the one group's title stays `null`.

- `folderPickList(trackers)` = live trackers with no `space` and a non-space URI.
- `folderMembersToSave(before = [], chosen = [], listed = [])`: chosen in
  order (non-empty, deduped), then `before` items not offered and not seen.
  `(['c1','a','chal','b'], ['b','a','n'], ['a','b','n'])` → `b,a,n,c1,chal`.
- `moveMember(list = [], uri, dir)`: `i = indexOf(uri)`, `j = i + dir`; out
  of range → the SAME array; else a copy with `i` and `j` swapped.
- `filterGroups(groups, query)`: blank → the same array; else
  `groups.map(g => ({ ...g, trackers: g.trackers.filter(t => matchesQuery(t, q)) })).filter(g => g.trackers.length)`
  (`q` trimmed).
- `countTrackers(groups)` = size of the Set of `t?.uri || t` over every group.

### 2.13 `boardTiles.js`

Constants: `LETTER = { Mon: 'M', Tue: 'T', Wed: 'W', Thu: 'T', Fri: 'F', Sat: 'S', Sun: 'S' }`,
`LONG = { Mon: 'Monday', ... }`; `axis(win)` = `{ labels: cols.map(c => LETTER[c.short] || c.short), longLabels: ..., todayIndex: cols.findIndex(c => c.today) }`
(`weekWindow` cols carry `short` English 3-letter names, 04). Helpers:
`round(n, d = 3)`; `dayWord(key, now)` = trackerPage's `lastDayWord`
(today/yesterday/weekday under 7 days/shortDate); `capWord`.

`boardWeek(now = new Date(), weekOffset = 0)`: `anchor = new Date(now)`;
`anchor.setDate(anchor.getDate() + 7 * (Number(weekOffset) || 0))`;
`weekWindow(anchor, now)`. `weekEntries(entries, win)` = entries whose date
is in `cols[0].key ... cols[6].key`.

#### 2.13.1 `tileModel(tracker, entries = [], { now, weekOffset = 0, ctx, liveSeconds = 0 })` (exact)

`base = { kind: 'text', value: '', unit: '', meta: '', metaShort: '', note: '', deskNote: undefined, caption: '', chart: null, action: null, summary: '', compact: null }`;
`name = v.name || 'Untitled'`; `thisWeek = weekOffset === 0`;
`scope = thisWeek ? 'this week' : 'last week'`; `ax = axis(win)`.

```
project: rows = stepsInOrder(resolveMilestones(...)); none → { ...base, note: 'No steps yet', summary: `${name}, no steps yet` }
   done; next = first !done; shown = rows.slice(0, 12)
   → { kind: 'steps', value: `${done} of ${rows.length}`, caption: next ? `Next: ${next.title || 'a step'}` : 'Every step is done',
       chart: { days: shown.map(done ? 'done' : 'todo'), columns: min(shown.length, 10), noun: 'steps' },
       summary: `${name}, ${done} of ${rows.length} steps done${next ? `, next ${next.title}` : ''}` }
time: live = thisWeek ? max(0, liveSeconds) : 0; secs = Σ week + live; split = durationByCategory(week).filter(seconds > 0)   // 04: [{ label (null = none), seconds, count, pct }] sorted by seconds desc, then String(label)
   value = fmtDur(secs); top = split[0]
   split.length > 1 || (one with a label):
     segments = split.slice(0, 3).map(g => ({ label: g.label || 'Other', value: Math.round(g.seconds / 60), display: fmtDur(g.seconds) }))
     → { kind: 'split', value, caption: top && secs ? `${top.label || 'Other'} ${Math.round(top.pct * 100)}%` : '',
         chart: { segments, label: `${name}, ${value} ${scope}: ${segments.map(s => `${s.label} ${s.display}`).join(', ')}` }, summary: `${name}, ${value} ${scope}` }
   perDay = cols.map(c => s = Σ that day + (c.today ? live : 0); c.future ? null : s ? Math.round(s / 60) : null)
   → { kind: 'bars', value, chart: { values: perDay, ...ax, format: m => fmtDur(m * 60), label: `${name}, ${value} ${scope}` }, summary }
list: sorted = entries with date sorted by String(createdAt || date) ascending; last = sorted.at(-1); w = listWords; none = w.none minus '.'
   !last → { ...base, note: none, summary: `${name}, ${none.toLowerCase()}` }
   text = last.title || last.note || last.choice || `A ${w.one}`; when = capWord(dayWord(last.date, now))
   → { kind: 'quote', meta: week.length ? `${plural(week.length, w.one, w.many)} ${scope}` : '',
       chart: { text: text.length > 140 ? `${text.slice(0, 139)}…` : text, when }, summary: `${name}, last ${w.one} ${dayWord(...)}: ${text}` }
dataset: sessions = distinct week dates; times = streak weekly ? max(1, timesPerPeriod || 1) : null
   meta = times ? `${sessions} of ${times} ${scope}` : `${plural(sessions, 'session', 'sessions')} ${scope}`
   last = lastSession(entries); no rows → { ...base, meta, note: 'No sessions yet', summary: `${name}, no sessions yet` }
   rows = last.rows.slice(0, 3).map(e => rowWords(fields, e)); when = capWord(dayWord(last.date, now))
   → { kind: 'session', meta, compact: { value: String(sessions), unit: times ? `of ${times} ${scope}` : scope, caption: `Last session ${dayWord(last.date, now)}` },
       chart: { when, rows }, summary: `${name}, ${meta}. Last session ${dayWord(...)}: ${rows.join(', ')}` }
game: rec = matchRecord(tracker, entries); played = week.length
   → { ...base, value: String(played), unit: 'played', caption: rec.decisive || rec.draws ? `Record ${recordLine(rec.wins, rec.losses, rec.draws)}` : '', summary: `${name}, ${played} played ${scope}` }
number: scale, unit, input, g; byDate = valuesByDate(week) (the WEEK's entries)
   dayReal(key) = byDate[key] == null ? null : fromStored(Number(byDate[key]) || 0, scale)
   todayReal = thisWeek ? dayReal(todayKey) : null; auto = hasConnection; stepReal = Number(entry?.step) > 0 ? Number(step) : 1
 counter: target = paceFor(tracker); action = !auto && thisWeek && !archivedAt ? { kind: 'step', step: stepReal, label: `Add ${formatNum(stepReal)} to ${name}` } : null
   thisWeek && target → n = todayReal ?? 0 → { kind: 'ring', chart: { value: n, max: target, label: `${fmtReal(n, scale)} of ${withUnit(fmtShort(target, scale), unit)} today` }, action,
                         summary: `${name}, ${fmtReal(n, scale)} of ${fmtShort(target, scale)}${unit ? ` ${unit}` : ''} today` }
   values = cols.map(c => c.future ? null : dayReal(c.key)); total = Σ
   → { kind: 'bars', value: thisWeek ? fmtReal(todayReal ?? 0, scale) : fmtReal(total, scale), unit,
       note: thisWeek ? `Today. ${withUnit(fmtReal(total, scale), unit)} this week` : '',
       chart: { values, ...ax, label: `${name}, ${withUnit(fmtReal(total, scale), unit)} ${scope}` }, action, summary: `${name}, ${withUnit(fmtReal(total, scale), unit)} ${scope}` }
 toggle: days = cols.map(c => future ? 'future' : today ? (r >= 1 ? 'done' : 'pending') : (r >= 1 ? 'done' : 'missed')); kept = done count
   streak → n = Number(deriveGoalStatus(tracker, entries, { now })?.current) || 0
            → { kind: 'boxes', value: String(n), unit: n === 1 ? 'day running' : 'days running', chart: { days }, summary: `${name}, ${n}-day streak, ${kept} days done ${scope}` }
   past = non-future count → { kind: 'boxes', value: String(kept), unit: `of ${plural(past, 'day', 'days')}`, chart: { days }, summary: `${name}, ${kept} of ${past} days done ${scope}` }
 rating: min/max (finite else 1/5); values = cols.map(future ? null : dayReal); vals = non-null
   mean = vals.length ? round(avg, 1) : null; pending = thisWeek && todayReal == null
   meta = [mean != null ? `Average ${formatNum(mean)}` : '', pending ? 'not rated today' : ''].filter(Boolean).join(' · ') → capitalized first letter
   → { kind: 'line', meta, metaShort: mean != null ? `Average ${formatNum(mean)}` : '',
       chart: { values, ...ax, min, max, pending, baseline: mean ?? undefined,
                label: `${name} ${scope}: ${vals.length ? vals.map(formatNum).join(', ') : 'nothing rated'}.${pending ? ' Not rated today.' : ''}` },
       summary: `${name}, ${mean != null ? `average ${formatNum(mean)} ${scope}` : `nothing rated ${scope}`}${pending ? ', not rated today' : ''}` }
 amount: values = cols.map(future ? null : dayReal); weekTotal = Σ
   dayLabel(vals) = cols.map((c, i) => vals[i] != null ? `${LONG[c.short]} ${withUnit(fmtReal(vals[i], scale), unit)}` : null).filter(Boolean).join(', ') || 'nothing yet'
   reach && sum && targetValue != null:
     target; period = goalScopeOf(g)
     !thisWeek && period !== 'week' → { kind: 'bars', value: fmtReal(weekTotal, scale), unit, chart: { values, ...ax, pending: false, format, label: `${name} ${scope}: ${dayLabel(values)}` },
                                       summary: `${name}, ${withUnit(fmtReal(weekTotal, scale), unit)} ${scope}` }
     current = period === 'week' ? weekTotal : Number(deriveGoalStatus(...)?.current) || 0
     left = max(0, round(target - current)); when = period === 'week' ? scope : period ? scopeWords(period) : 'so far'
     togo = period === 'week' ? '' : period ? ` ${scopeWords(period)}` : ''
     pendingBar = thisWeek && todayReal == null && left > 0 && (period === 'week' || period === 'day') ? left : false
     → { kind: 'bars', value: fmtReal(current, scale), unit: withUnit(`of ${fmtShort(target, scale)}`, unit),
         note: left > 0 ? `${withUnit(fmtReal(left, scale), unit)} to go${togo}` : `Goal reached${togo}`,
         deskNote: period === 'week' ? '' : undefined,
         chart: { values, ...ax, pending: pendingBar, format: x => withUnit(fmtReal(x, scale), unit),
                  label: `${name} ${scope}: ${dayLabel(values)}${left > 0 ? `. ${withUnit(fmtReal(left, scale), unit)} to go${togo}` : ''}` },
         summary: `${name}, ${fmtReal(current, scale)} of ${withUnit(fmtShort(target, scale), unit)} ${when}${left > 0 ? `, ${withUnit(fmtReal(left, scale), unit)} to go` : ''}` }
   agg = g?.aggregation || 'latest'
   (reach && (agg !== 'latest' || latestPerDay(g))) || limit:
     target = targetValue != null ? fromStored(...) : null
     perDay = reach ? goalScopeOf(g) === 'day' : (freq || 'daily') === 'daily'; mean = reach && agg === 'mean'
     current = !thisWeek ? weekTotal : perDay && !mean ? todayReal ?? 0 : Number(deriveGoalStatus(...)?.current) || 0
     of = thisWeek && target != null ? withUnit(`of ${fmtShort(target, scale)}`, unit) : unit
     period = limit ? { daily: 'day', weekly: 'week', monthly: 'month' }[freq || 'daily'] : goalScopeOf(g)
     note = !thisWeek ? '' : mean ? (period ? `average ${scopeWords(period)}` : 'average') : perDay ? 'today' : scopeWords(period)
     → { kind: 'bars', value: fmtReal(current, scale), unit: of, note, chart: { values, ...ax, format, label: `${name} ${scope}: ${dayLabel(values)}` },
         summary: `${name}, ${fmtReal(current, scale)}${thisWeek && target != null ? ` of ${fmtShort(target, scale)}` : ''}${unit ? ` ${unit}` : ''}${note ? ` ${note}` : ` ${scope}`}` }
   countsRecords → { kind: 'bars', value: thisWeek ? fmtReal(todayReal ?? 0) : fmtReal(weekTotal), unit: unitFor(tracker, thisWeek ? todayReal ?? 0 : weekTotal),
         note: thisWeek ? `Today. ${withUnit(fmtReal(weekTotal, scale), unitFor(tracker, weekTotal))} this week` : '',
         chart: { values, ...ax, label: `${name}, ${withUnit(fmtReal(weekTotal), unitFor(..., weekTotal))} ${scope}` }, summary: same as label }
   measurement: monthFrom = `${cols[6].key.slice(0, 7)}-01`
     readings = reals of entries dated monthFrom ... cols[6].key (array order)
     all = entries dated <= cols[6].key with a real; latest = all.at(-1) real; none → { ...base, note: 'Nothing logged yet', summary: `${name}, nothing logged yet` }
     readings.length >= 2 → d = round(last - first); meta = d ? `${d > 0 ? '+' : '−'}${withUnit(fmtReal(abs(d), scale), unit)} this month` : 'No change this month'
     → { kind: readings.length >= 2 ? 'trend' : 'text', value: fmtReal(latest, scale), unit, meta,
         chart: readings.length >= 2 ? { values: readings, format, label: `${name} this month, from ${withUnit(fmtReal(first))} to ${withUnit(fmtReal(last))}` } : null,
         summary: `${name}, ${withUnit(fmtReal(latest, scale), unit)}${meta ? `, ${meta}` : ''}` }
```

`format` closures in `chart` are functions; Swift: a `ChartFormat` enum
(`.duration(fromMinutes)`, `.real(scale:, unit:)`) the renderer applies,
never a stored closure in a `Sendable` struct (or store `@Sendable` closures;
prefer the enum). `'…'` is U+2026. Vectors (fixture) in section 5.9.

#### 2.13.2 `rowReading(tracker, entries = [], { now, ctx, running, liveSeconds })` (boardTiles)

```
base = rowFigure(...); bits = [base]; hasConnection → 'automatic'
vis = visibilityOf(tracker); off-profile → 'off your profile'; space → 'private space'
archivedAt → `Archived ${shortDate(String(archivedAt).slice(0, 10)) || ''}`.trim()
→ bits.filter(Boolean).join(' · ')
rowFigure:
 project → rows.length ? `${done} of ${rows.length} steps` : 'No steps yet'
 time → running && running.trackerUri === uri → `Running · ${fmtDur(max(0, liveSeconds))}`
        today secs → `${fmtDur} today`; week secs → `${fmtDur} this week`; else 'Nothing this week'
 list → last date (max) → `Last ${w.one} ${dayWord(last, now)}` else w.none minus '.'
 dataset → weekly streak → `${sessions} of ${plural(times, 'session', 'sessions')} this week`; else `${plural(sessions, ...)} this week`
 game → `${week.length} played this week${week.length ? ` · ${wins} won` : ''}`
 number: byDate = valuesByDate(ALL entries); todayReal
  counter → target = paceFor; n = todayReal ?? 0; target ? `${fmtReal(n)} of ${withUnit(fmtShort(target), unit)}` : `${withUnit(fmtReal(n), unit)} today`
  toggle → done = todayReal >= 1; streak → n = current; n > 0 → `${n}-${weekly ? 'week' : 'day'} streak`
           done → 'Done today'; kept = week entries > 0 → kept ? `${kept} of ${cols <= today count} days this week` : 'Not done yet'
  rating → todayReal == null → 'Not rated yet'; word = labels[round(todayReal) - min] → `${word ? `${word} · ` : ''}${fmtShort(todayReal, scale)} today`
  reach with targetValue != null → target; period = goalScopeOf; agg; of = `of ${withUnit(fmtShort(target), unit)}`
     latest && day → `${fmtReal(todayReal ?? 0)} ${of} today`
     latest && no dated real entry → 'Nothing logged yet'
     current = Number(deriveGoalStatus(...)?.current) || 0
     tail = mean ? ` on average${period ? ` ${scopeWords(period)}` : ''}` : sum && period ? ` ${scopeWords(period)}` : ''
     → `${fmtReal(current)} ${of}${tail}`
  countsRecords → `${withUnit(fmtReal(todayReal ?? 0), unitFor(tracker, todayReal ?? 0))} today`
  else: last dated real entry (array order); none → 'Nothing logged yet'
     when = dayWord(last.date, now); fig = withUnit(fmtReal(real), unit)
     when today|yesterday → `${fig} ${when}`; else `${fig} on ${when}`
```

Note the archived check comes AFTER the bits are built and replaces the
whole line. Vectors in section 5.9.

### 2.14 `charts.js`

#### 2.14.1 Constants (verbatim)

```js
export const CHARTABLE = ['number', 'time', 'list', 'dataset']
export const TYPE_WORD = { heatmap: 'Calendar', line: 'Days', area: 'Days', bar: 'Periods', stat: 'Figure', distribution: 'Split' }
export const PERIOD_WORD = { day: 'Daily', week: 'Weekly', month: 'Monthly', year: 'Yearly' }
export const STAT_WORD = { total: 'Total', average: 'Average', current: 'Current', streak: 'Streak', best: 'Best day', days: 'Days logged', rate: 'Success rate' }
export const WIDGET_OPTIONS = {
  range: [{ id: '0', label: 'All time' }, { id: '30', label: '30 days' }, { id: '90', label: '90 days' }, { id: '180', label: '6 months' }, { id: '365', label: '1 year' }],
  period: [{ id: 'day', label: 'Day' }, { id: 'week', label: 'Week' }, { id: 'month', label: 'Month' }, { id: 'year', label: 'Year' }],
  aggregation: ['sum', 'mean', 'max', 'min', 'last', 'count'] → { id, label: capitalized },     // Sum, Mean, Max, Min, Last, Count
  stat: STAT_WORD entries → { id, label },
}
const BINDABLE = ['number', 'rating', 'duration', 'toggle']
export const CELL_ROLES = ['solid', 'mark', 'mid', 'soft']
```

- `splitWord(substrate)` = `time ? 'Categories' : 'Choices'`.
- `TYPE_WORDS(substrate, current)`: heatmap Calendar, line Days, bar
  Periods, stat Figure; `+ area 'Days (area)'` when `current === 'area'`;
  `+ distribution 'Choices'` for a list, `'Categories'` for time.
- `datasetSources(tracker)`: `[{ id: 'count', label: 'Rows' }]` + each
  BINDABLE field `{ id: `field:${key}`, label: label || key }` + each rollup
  `{ id: `rollup:${key}`, label: label || key }`.
- `chartableTrackers(trackers)`: not archived, no `space` (only the field),
  substrate in `CHARTABLE`.
- `widgetConfig({ type, rangeDays = 0, period = 'week', aggregation = 'sum', stat = 'total', showGoal = false, isDataset = false, source = 'count' })`:

```
c = {}
type not stat/distribution → c.rangeDays = rangeDays || undefined         // key present with undefined
bar → c.period, c.aggregation
line|area|bar → c.showGoal = showGoal || undefined
stat → c.stat
isDataset && type !== distribution → [basis, key] = String(source || 'count').split(':'); c.basis = basis; key → c.fieldKey
```

The JS returns keys with `undefined` values (`{ rangeDays: undefined }`);
`dashboard.draftFields` deletes them before writing. Swift: return 01's
`WidgetConfig` lens over a `raw` without those keys (00 C-7; the bench's `same()` compares
`JSON.stringify`, which drops undefined, so it agrees).

- `sourceOf(config)`: basis field/rollup → `${basis}:${fieldKey || ''}`, else `'count'`.
- `rangeWord(rangeDays)`: 0 → `'all time'`; 365 → `'1 year'`; 180 →
  `'6 months'`; else `${n} days`.
- `emptyDayValue(tracker)`: inputMethod counter/toggle → 0, else null.
- `hasReading(points) = points.some(p => !p.empty)`.
- `projectSeries(substrate, rawEntries, tracker, cfg = NO_CONFIG)`:

```
time    → { entries: dailyDurationTotals(raw), scale: 0, unit: '' }
list    → { entries: dailyItemCounts(raw), scale: 0, unit: 'entries' }
dataset → basis = cfg.basis || 'count'
          field && fieldKey → f = field; { entries: fieldSeries(raw, fieldKey, f?.scale || 0), scale: 0, unit: f?.unit || '' }
          rollup && fieldKey → r; scales map; { entries: r ? rollupSeries(raw, r, scales) : [], scale: 0, unit: r?.unit || '' }
          else { entries: dailyItemCounts(raw), scale: 0, unit: 'rows' }
else    → { entries: raw, scale: v.scale || 0, unit: v.unit || '' }
```

- `computeStat(stat, entries, scale, unit, tracker, fmt = formatNum, streakEntries = entries, now = new Date())`:

```
pts = series(entries, { scale }) (04: no range, no fill; reals); vals = pts.map(value); sum
average → { value: fmt(vals.length ? sum / vals.length : 0), unit, sublabel: `over ${vals.length} days` }
current → { value: fmt(last or 0), unit, sublabel: pts.length ? last.key : '' }
best    → { value: fmt(max or 0), unit, sublabel: 'best single day' }
days    → { value: formatNum(distinct keys), unit: '', sublabel: 'days logged' }
streak  → s = habitStreak(streakEntries, habitPeriod(tracker), habitTarget(tracker), now) → { value: formatNum(s), unit: '', sublabel: `${habitPeriod(tracker)} streak` }
rate    → period, target; done = successCount(streakEntries, period, target); logged = loggedPeriodCount(streakEntries, period)
          word = PERIOD_LABEL[period] || 'day'
          { value: logged ? Math.round(100 * done / logged) : 0 (a NUMBER), unit: '%', sublabel: `${done} of ${logged} ${logged === 1 ? word : `${word}s`} met` }
default → { value: fmt(sum), unit, sublabel: `over ${distinct keys} days` }
```

`value` is a string except `rate` (a number). Swift: `StatFigure { value:
String }` with the rate formatted by `jsNumberString` (it is an integer).
Floss vector: `'2 of 3 days met'`.

- `capBars(bars, cap = 12)`: `length <= cap` → `{ rows: bars, of: length }`;
  else `{ rows: last cap, of: length }`.
- `cellTint(value, top)`: `!(Number(value) > 0)` → null; `!(Number(top) > 0)`
  → `'solid'`; `r = value / top`; `> 0.75` solid, `> 0.5` mark, `> 0.25` mid,
  else soft. Vectors: `[0,10]` null, `[null,10]` null, `[5,0]` solid,
  `[10,10]` solid, `[8,10]` solid, `[6,10]` mark, `[3,10]` mid, `[1,10]` soft.
- `goalLineOf(status)`: null for no status, `type === 'none'`,
  `indeterminate`; else `status.target ?? null`.

#### 2.14.2 `widgetModel(widget, tracker, entries = NO_ENTRIES, now = new Date())` (exact)

```
cfg = widget?.value?.config || {}; type = widget?.value?.type || 'line'; substrate = substrateOf(tracker)
name = tracker?.value?.name || 'Untitled'; heading = widget?.value?.title || name
isTime = time; fmt = isTime ? formatDurationPadded : formatNum
kindWord = bar ? `${PERIOD_WORD[cfg.period || 'week'] || 'Weekly'} bars` : stat ? STAT_WORD[cfg.stat || 'total'] : distribution ? splitWord(substrate) : TYPE_WORD[type] || 'Days'
scope = stat || distribution || !cfg.rangeDays ? null : rangeWord(cfg.rangeDays)
!tracker → { missing: true, heading, kindWord, scope, isTime, fmt, headline: null, share: null,
             body: { kind: 'missing', text: 'This tracker was deleted. Edit this chart or remove it from the board.' } }
projected = projectSeries(substrate, raw, tracker, cfg); points = projected.entries; scale = projected.scale
streakEntries = isTime ? dailyItemCounts(raw) : points
isCount = list || (dataset && (cfg.basis || 'count') === 'count'); emptyDay = isCount || isTime ? 0 : emptyDayValue(tracker)
status = deriveGoalStatus(tracker, raw, { now }); goalLine = goalLineOf(status)
statKind = stat ? cfg.stat || 'total' : goal streak ? 'streak' : 'total'
headline = computeStat(statKind, points, scale, projected.unit, tracker, fmt, streakEntries, now)
share = { valueText: `${headline.value}${headline.unit ? ` ${headline.unit}` : ''}`.trim(), sublabel: headline.sublabel || '' }
body:
  distribution → time ? { kind: 'distribution', data: durationByCategory(raw, { now }), valueKey: 'seconds', format: formatDurationPadded }
                      : { kind: 'distribution', data: distributionByChoice(raw), valueKey: 'count', format: formatNum }
  heatmap → weeks = cfg.rangeDays ? max(4, ceil(rangeDays / 7)) : 26 → { kind: 'heatmap', cells: calendarCells(points, { weeks, scale, now }), weeks }
  bar → agg = cfg.aggregation || 'sum'
        bars = buckets(points, { period: cfg.period || 'week', aggregation: agg, rangeDays: cfg.rangeDays || 0, scale, fill: true,
                                 empty: agg === 'count' ? 0 : agg === 'sum' ? emptyDay : null, now })
        hasReading(bars) ? { kind: 'bars', bars, period, goal: cfg.showGoal ? goalLine : null } : { kind: 'empty', text: 'Nothing logged yet.' }
  not stat → pts = series(points, { rangeDays: cfg.rangeDays || 0, scale, fill: true, empty: emptyDay, now })
        hasReading(pts) ? { kind: 'days', points: pts, area: type === 'area', goal: cfg.showGoal ? goalLine : null } : { kind: 'empty', text: 'Nothing logged yet.' }
  stat → null
→ { missing: false, heading, kindWord, scope, isTime, fmt, headline, share, body }
```

`fmt` and `format` are functions: Swift uses `ChartFormat` (section 3.3;
`.number` / `.secondsAsDuration`). Vectors in section 5.10.

### 2.15 `dashboard.js`

#### 2.15.1 Boards

- `liveBoards(dashboards = [])`: not archived; sort by
  `created(a).localeCompare(created(b)) || rkey compare` (`created` =
  `String(createdAt || '')`). NOTE: JS `.sort` sorts the filtered copy, fine.
- `boardName(d)` = trimmed title or `'Untitled board'`.
- `boardOptions(dashboards)` = `[{ value: '', label: 'Your trackers' }, ...live.map(d => ({ value: d.uri, label: boardName(d) }))]`.
- `boardForKey(dashboards, key)`: falsy → null; live board with
  `rkey === key || uri === key`, else null (archived, gone).
- `boardNameError(name, dashboards = [], selfUri = null)`:

```
n = trim; !n → 'Give the board a name.'
[...n].length > 200 → 'Keep it to 200 characters.'                       // code points
n.toLowerCase() === 'your trackers' → '“Your trackers” is the board every tracker is on. Pick another name.'   // U+201C U+201D
taken = liveBoards(...).some(d => d.uri !== selfUri && boardName(d).toLowerCase() === n.toLowerCase())
taken → `You have a board called “${n}” already.` : ''
```

- `boardCharts(dashboard, widgets = [])`: no dashboard → `[]`;
  `mine = widgets.filter(w => w.value.dashboard === dashboard.uri || dashboard.value.widgets.includes(w.uri))`;
  `listed = dashboard.value.widgets.map(u => byUri.get(u)).filter(Boolean)`;
  `rest = mine` not listed, sorted by `created` ascending; `[...listed, ...rest]`.
  Vector: widgets `[w2, gone, w1]` + unlisted `w3` → `w2, w1, w3`.
- `deleteBoardWords(dashboard, count)`: `charts = 0 → 'It has no charts.'`,
  `1 → 'Its chart goes with it.'`, else `Its ${n} charts go with it.`;
  `{ title: `Delete ${boardName(d)}?`, text: `${charts} Your trackers and everything you have logged stay as they are.` }`.
- `moveChart(order = [], uri, dir)`: copy; `j = i + (dir < 0 ? -1 : 1)`; out
  of range → the copy unchanged; else swap.
- `phoneSpans(wides = [])`: `out = wides.map(w => w ? 2 : 1)`; runs of 1s
  between wides: an odd run's LAST index becomes 2. `[t,f,f,t]` → `[2,1,1,2]`;
  `[t,f,t]` → `[2,2,2]`; `[f,f,f]` → `[1,1,2]`.
- `placeChart(order = [], uri, index)`: remove `uri`, clamp
  `index` to `0...list.length` (`Number(index) || 0`), insert.

#### 2.15.2 Which trackers

- `chartPickList(trackers)`: not archived, chartable; sorted by name with
  `localeCompare` (`nameOf = name || 'Untitled'`). Space trackers are listed.
  Vector: `[Run, Mood, Kitchen, Resting pulse (space), Old (archived), Garden log]`
  → `Garden log, Mood, Resting pulse, Run`.
- `archivedChartable(trackers = [])` (new since 80b1978) =
  `(trackers || []).filter(t => t && t.value?.archivedAt && CHARTABLE.includes(substrateOf(t))).length`:
  how many archived trackers could be charted once unarchived. The chart
  sheet reads it (`archivedChartable(store.trackers) > 0`) to choose its
  words when it can chart none (12's `ChartSheet`). Vectors: the list
  above → `1` (Old); an archived project and an archived game → `0`;
  `null` → `0`.
- `chartRefusal(tracker, dashboard)`: none → `'Pick a tracker to chart.'`;
  archived → `${name} is archived. Unarchive it to chart it.`; project →
  `${name} is a project. Its steps show on its page, not in a chart.`; not
  chartable (game) → `${name} can't be charted yet.` (ASCII `'`);
  `!sameRepo(dashboard || {}, tracker)` →
  `${name} is in a private space. Charts of private trackers can’t go on a board yet.`
  (U+2019); else `''`.

#### 2.15.3 Chart sheet options (verbatim)

```js
chartKinds(current) = [{ value: 'line', label: 'Line' }, { value: 'bar', label: 'Bars' }, { value: 'heatmap', label: 'Calendar' }, { value: 'stat', label: 'Figure' }]
                      // + { value: 'area', label: 'Area' } spliced in at index 1 when current === 'area'
export const RANGES = [{ value: 30, label: '30 days' }, { value: 90, label: '90 days' }, { value: 180, label: '6 months' }, { value: 365, label: '1 year' }, { value: 0, label: 'All time' }]
export const PERIODS = [{ value: 'day', label: 'Day' }, { value: 'week', label: 'Week' }, { value: 'month', label: 'Month' }, { value: 'year', label: 'Year' }]
export const AGGREGATIONS = [{ value: 'sum', label: 'Total' }, { value: 'mean', label: 'Average' }, { value: 'max', label: 'Highest' }, { value: 'min', label: 'Lowest' }, { value: 'last', label: 'Latest' }, { value: 'count', label: 'Days logged' }]
export const STATS = [{ value: 'total', label: 'Total' }, { value: 'average', label: 'Average' }, { value: 'current', label: 'Latest' }, { value: 'streak', label: 'Streak' },
  { value: 'best', label: 'Best day' }, { value: 'days', label: 'Days logged' }, { value: 'rate', label: 'Days the goal was met' }]
```

#### 2.15.4 The rate

```
FREQ_PERIOD = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }; PERIOD_FREQ inverse
PERIOD_PLURAL = { day: 'days', week: 'weeks', month: 'months', year: 'years' }
ratePeriod(tracker): no tracker / goal / type → null
  streak|limit → FREQ_PERIOD[freq || 'daily'] || 'day'; range → 'day'
  reach → scope === 'current' && period ∈ {day, week, month} → period
          counts = list || game || (dataset && (basis || 'count') === 'count'); agg = counts ? 'sum' : aggregation || 'latest'
          agg === 'latest' ? 'day' : null
  else null
statOptions(tracker) = STATS without 'rate' unless ratePeriod; the rate labelled `${cap(PERIOD_PLURAL[period])} the goal was met`
periodSpan(date, period): week → Monday start (local) to +6; month → 1st to last; year → Jan 1 to Dec 31; else the day
goalRate(tracker, entries, now):
  period = ratePeriod; none → null
  list = entries with date, sorted by date string ascending; today = localKey(now)
  streak → freq = PERIOD_FREQ[period]; times = max(1, floor(Number(timesPerPeriod)) || 1)
           series = number ? list : dailyItemCounts(list); current = periodSpan(today, period)
           past = series.filter(date < current.start); running = series in [current.start, current.end]
           nowMet = running.length > 0 && successCount(running, freq, times) > 0
           → { met: successCount(past, freq, times) + (nowMet ? 1 : 0), of: loggedPeriodCount(past, freq) + (nowMet ? 1 : 0), period }
  else: spans = distinct periodSpan(e.date) in date order
        upto = 0; for sp: advance upto while list[upto].date <= sp.end
           running = sp.end >= today; [y, m, d] = (running ? today : sp.end) parts
           at = running ? now : new Date(y, m - 1, d, 12)          // local noon of the period's last day
           ok = deriveGoalStatus(tracker, list.slice(0, upto), { now: at }).met === true
           running && !ok → continue; of++; ok → met++
        → { met, of, period }
rateFigure(tracker, entries, now):
  r null → why = goal type ? `${name}’s goal is met once, not each day or week.` : `${name} has no goal.`
           { value: '', unit: '', sublabel: `${why} Edit the chart to pick another figure.` }
  !r.of → { value: '', unit: '', sublabel: 'Nothing logged yet.' }
  word = r.of === 1 ? r.period : PERIOD_PLURAL[r.period]
  → { value: String(Math.round(100 * met / of)), unit: '%', sublabel: `${met} of ${of} ${word} met` }
hasGoalLine(tracker, entries, now): goal type reach|limit and deriveGoalStatus(...) with type !== 'none' and target != null
```

Vectors: Water (latest 8) with days `8, 6, 8, 5`, today 5 → `{ met: 2, of: 4 }`
and the tile `'50' '%' '2 of 4 days met'`; today 8 → `{ met: 3, of: 5 }`.

#### 2.15.5 Drafts

```
defaultDraft(tracker):
  base = { trackerUri: tracker?.uri || '', title: '', rangeDays: 90, period: 'week', aggregation: 'sum', stat: 'total', showGoal: false, source: 'count' }
  !tracker → { ...base, type: 'bar' }
  number: rating → { ...base, type: 'line', rangeDays: 30 }; toggle|counter → { ...base, type: 'heatmap' }
          reach+sum → { ...base, type: 'bar', showGoal: true }; else { ...base, type: 'line', rangeDays: 30, aggregation: 'mean' }
  time → bar; list → heatmap; dataset → { ...base, type: 'bar', source: rollups[0] ? `rollup:${key}` : 'count' }; else bar
draftFromWidget(widget, tracker): v = widget.value; c = v.config || {}; d = defaultDraft(tracker)
  { ...d, trackerUri: v.tracker || d.trackerUri, type: v.type || d.type, title: v.title || '',
    rangeDays: c.rangeDays == null ? 0 : Number(c.rangeDays) || 0, period: c.period || d.period, aggregation: c.aggregation || d.aggregation,
    stat: c.stat === 'rate' && !ratePeriod(tracker) ? 'total' : c.stat || d.stat, showGoal: !!c.showGoal, source: sourceOf(c) }
draftFields(draft, tracker):
  config = widgetConfig({ type: draft.type || 'line', rangeDays: Number(draft.rangeDays) || 0, period, aggregation, stat,
                          showGoal: !!draft.showGoal && hasGoalLine(tracker),        // NB hasGoalLine with no entries, real clock
                          isDataset: dataset, source })
  delete undefined keys; title = trim → { tracker: tracker?.uri || draft.trackerUri, type, title: title || undefined, config }
sourceOptions(tracker) = datasetSources(tracker).map(o => ({ value: o.id, label: o.label }))
```

`hasGoalLine(tracker)` is called with no entries and the real clock:
`deriveGoalStatus` still reports a target for a reach/limit with a
`targetValue`, so this only asks "does it have a target". Keep.

#### 2.15.6 Tiles

```
RANGE_WORD(n) = 0 → 'all time'; 365 → 'the last year'; 180 → 'the last 6 months'; else `the last ${n} days`
EACH = { day: 'Each day', week: 'Each week', month: 'Each month', year: 'Each year' }
KIND_WORD = { line: 'Line, each day', area: 'Line, each day', heatmap: 'Calendar', stat: 'Figure', distribution: 'Split', bar: 'Bars' }
NOTE = { total: 'total', average: 'average', current: 'latest', best: 'best day', days: 'days logged' }
leadStat(tracker, type, cfg = {}): stat → cfg.stat || 'total'
  dataset && basis !== count → 'total'; goal streak → 'streak'; number rating → 'average'
  number value → reach+sum ? 'total' : 'current'; else 'total'
LINE_PAD = 10
lineGoalTop(goal, lo, hi) = goal == null || !finite → null; hi === lo → 50; f = (goal - lo) / (hi - lo); 10 + (1 - clamp01(f)) * 80
barGoalTop(goal, top) = goal == null || !(top > 0) → null; (1 - clamp01(goal / top)) * 100
HEAT_STEP = { solid: 4, mark: 3, mid: 2, soft: 1 }
heatmapColumns(cells = []): top = maxValue(cells not future) (04); cols = []
  for c: if !cols.length || c.weekday === 0 → new column; role = future ? null : cellTint(c.value, top)
     push { key, value, today: !!today, future: !!future, step: role ? HEAT_STEP[role] : null }
  → { cols, top }
```

`widgetTile(widget, tracker, entries = NO_ENTRIES, now = new Date())` (exact):

```
m = widgetModel(...); type = widget.value.type || 'line'; cfg = widget.value.config || {}
m.missing → { missing: true, heading, meta: '', kindWord: KIND_WORD[type] || '', value: '', unit: '',
              note: 'Its tracker was deleted. Edit the chart to pick another, or remove it.', chart: null, alt: '', wide: false, deskWide: false }
isTime; fmt = isTime ? fmtDur : formatNum; unitOf(u) = isTime ? '' : u || ''
projected = projectSeries(...); range = stat|distribution ? 0 : Number(cfg.rangeDays) || 0
pts = withinRange(projected.entries, range, now); streakEntries = isTime ? dailyItemCounts(raw) : projected.entries
stat = leadStat(tracker, type, cfg)
statFmt = stat === 'average' && !isTime ? v => formatNum(Math.round(v * 10) / 10) : fmt
head = stat === 'rate' ? rateFigure(tracker, raw, now) : computeStat(stat, pts, projected.scale, unitOf(projected.unit), tracker, statFmt, streakEntries, now)
scope = RANGE_WORD(range)
note = streak|rate ? head.sublabel : current ? 'latest' : `${NOTE[stat] || 'total'}, ${scope}`
b = m.body; unit = rate ? head.unit : unitOf(head.unit); withUnit(v) = `${fmt(v)}${unit ? ` ${unit}` : ''}`
stat type → meta = ''
days → values = points' value (null stays null); real = non-null
       lo/hi = min/max of real (else 0/1); number rating → lo/hi = rating min/max (finite else 1/5); else stat === 'total' → lo = min(0, lo)
       b.goal != null → widen lo/hi to include it
       chart = { kind: 'line', values, min: lo, max: hi, goalTop: b.goal != null ? lineGoalTop(b.goal, lo, hi) : null }
       alt = real.length ? `Line of each day over ${scope}: from ${withUnit(first)} to ${withUnit(last)}${goal ? `, goal ${withUnit(goal)}` : ''}` : 'Nothing logged yet'
       meta = 'Each day'; wide = true
bars → { rows } = capBars(b.bars, 12); values = rows.map(x => x.empty || !(x.value > 0) ? null : x.value)
       top = max(b.goal || 0, ...values (null as 0), 1e-9)
       chart = { kind: 'bars', values, max: top, goalTop: b.goal != null ? barGoalTop(b.goal, top) : null, labels: rows.map(x => x.label) }
       alt = `${EACH[b.period] || 'Each week'}, ${AGGREGATIONS label lower-cased || 'total'}: ${rows.map((x, i) => `${x.label} ${values[i] == null ? 'nothing' : withUnit(values[i])}`).join(', ')}${goal ? `. Goal ${withUnit(goal)}` : ''}`
       meta = EACH[b.period] || 'Each week'; wide = true
heatmap → { cols, top } = heatmapColumns(b.cells); chart = { kind: 'heatmap', cols, weeks: cols.length }
       past = non-future cells; logged = past with value > 0
       alt = `Calendar of ${cols.length} weeks: ${logged} of ${past.length} days logged${logged && top !== 1 ? `, the most ${withUnit(top)} in a day` : ''}`
             // top === 1 (one a day at most): "the most 1 entries in a day" says nothing "days logged" doesn't
       meta = ''; wide = true; deskWide = cols.length > 14
distribution → chart = { kind: 'split', segments: data.slice(0, 3).map(d => ({ label: d.label || 'Other', value: d[valueKey] || 0, display: format(d[valueKey] || 0) })) }
       alt = ''; meta = isTime ? 'Categories' : 'Choices'
empty → note = 'Nothing logged yet.'; meta = bar ? EACH[cfg.period || 'week'] : heatmap ? '' : 'Each day'
empty = !pts.length && type !== 'stat'
kindWord = bar ? `Bars, ${(EACH[cfg.period || 'week'] || 'Each week').toLowerCase()}` : KIND_WORD[type] || 'Line, each day'
→ { missing: false, heading: m.heading, meta, kindWord, value: empty ? '' : String(head.value), unit: empty ? '' : unit, note,
    chart: b?.kind === 'empty' ? null : chart, alt, wide, deskWide }
```

Vectors (`check-journalboard`, real clock): Run 10 km every other day for 60
days, bar 90 days weekly sum with goal → value `'300'`, unit `'km'`, note
`'total, the last 90 days'`, meta `'Each week'`, alt starts `'Each week, total:'`
and includes `'Goal 20 km'`; Mood line 30 days `[3,4,2,3,4,4,null]` →
min 1 max 5, value `'3.3'`, note `'average, the last 30 days'`, 30 values;
Water heatmap 90 days → 13 weeks of 7, steps 4 (value 8) and 2 (value 4),
alt `'Calendar of 13 weeks: 20 of 91 days logged, the most 8 glasses in a day'`
(91 past days when `now` is a Sunday; the bench asserts the start and the
end);
a 30-day calendar of one note a day on three days matches
`/^Calendar of \d+ weeks: 3 of \d+ days logged$/` (no "the most"), and so
does a counter logged 1 on three days; two notes on one day keep
`', the most 2 entries in a day'`; an all-time calendar →
`deskWide`; Weight `[72.0, 71.8, null, 71.5]` line → `'71.5'`, note
`'latest'`; Reading stat total of three 3960 s sessions → `'3h 18m'`, unit
`''`, note `'total, all time'`; Strength rollup bars `sets * reps` = 25 ×2 →
`'50'`; empty list → chart null, note `'Nothing logged yet.'`; deleted
tracker → missing.

### 2.16 `kept.js`

- `paceFor(tracker)`:

```
g = goalOf; !g || g.type == null → null
tScale = number ? scaleOf : 0; per = { daily: 1, weekly: 7, monthly: 30, yearly: 365 }[freq || 'daily'] || 1
reach && targetValue != null → target = fromStored(Number(targetValue) || 0, tScale); sum ? target / per : target
limit && targetValue != null → fromStored(...)
range && max != null → fromStored(max)
streak → habitTarget(tracker) (04)
→ null
```

Run (weekly sum 200 at scale 1) → `20 / 7`. Note `per` comes from the
CADENCE, not `period` (a `period: 'week'` goal without a cadence reads per
day).

- `keptOnDate(tracker, entries, date, now, ctx)`: no active goal → null;
  `key = date string or dayKey(date)`; `pace = paceFor`; `day = entries on key`.
  project → `{ done, total } = projectSteps(tracker, ctx, 'kept.keptOnDate')`;
  `total > 0 && done === total` (warns without ctx). time → `secs = Σ day`;
  limit → `secs <= (pace ?? Infinity)`; else `pace ? secs >= pace : secs > 0`.
  list/dataset/game → `n = day.length` with the same rules. number →
  `v` = last entry's real or null; limit → `(v ?? 0) <= (pace ?? Infinity)`;
  `v == null` → false; range → `v >= min && v <= max` (missing ends ±Infinity);
  toggle → `v > 0`; else `pace ? v >= pace : v > 0`.
- `keptOn(trackers, entriesByTracker, date, now)`: over not-archived trackers
  with an active goal: `total++`, kept when `keptOnDate(..., ctx = { trackers, entriesByTracker })`.

Ledger words (verbatim): `STILL_TO_COME = 'Still to come tonight'`,
`NOTHING = 'Nothing'`, `NOT_YET = 'Not yet'`. `fmtFigure(n, scale)`: null or
not finite → `''`; `scale > 0` → `n.toFixed(min(scale, 3))`; else
`formatNum(n)`. `fmtShort(n, scale)` = `fmtFigure` with trailing zeros after
a `.` stripped (`/\.?0+$/`; locale gotcha: a `.` group separator would be
stripped too, open question 6; the port follows 00 I-28 and strips a `toFixed`
figure only).

- `cellFor(tracker, list)` (private): empty → null; time →
  `{ mark: 'figure', figure: d, text: d }` with `d = fmtDur(Σ)`; list →
  `{ mark: 'note', figure: '', text: n === 1 ? 'A note' : plural(n, 'note', 'notes') }`;
  dataset → `{ mark: 'done', figure: '', text: n === 1 ? 'Done' : `Done, ${plural(n, 'row', 'rows')}` }`;
  other non-number (game) → `{ mark: 'figure', figure: `${n}`, text: `${n} played` }`;
  number: real of the LAST entry; toggle → done/not-done; rating →
  `{ mark: 'figure', figure, text: `${word ? `${word} · ` : ''}${figure}` }`;
  else `{ mark: 'figure', figure, text: withUnit(figure, unit) }`.
- `windowKeys(window)`: `for (d = new Date(start); d < end; d.setDate(+1)) keys.push(dayKey(d))`
  (`weekWindow`'s `end` is the next Monday's midnight, 7 keys). A window
  without `start` or `end` gives `[]` (so `ledgerDays` is `[]` and every
  `ledgerRows` row has no cells).
- `dailyRun(tracker, entries, now, ctx)`: `d = now`; not kept today → step
  back a day; `first` = min entry date (from `dayKey(d)`); count back while
  `dayKey(d) >= first && keptOnDate(...)`.
- `weekSummary(tracker, entries, { window, now, ctx })` (exact):

```
!tracker → ''
keys = windowKeys(window) ≤ today; within = entries with date in keys
g = hasActiveGoal ? goal : null; freq = g?.cadence?.frequency || 'daily'; keptDays() = keys kept count
project → { done, total } = projectSteps(tracker, ctx, 'kept.weekSummary'); total ? `${done} of ${total} steps` : ''
streak && daily → n = dailyRun(...); n > 0 → `${n}-day streak`          (falls through when 0)
list → within.length ? plural(n, 'note', 'notes') : 'No notes'
game → within.length ? `${n} played · ${won} won` : ''
dataset → reach && count && weekly && targetValue != null → `${within.length} of ${fmtShort(Number(targetValue) || 0)}`
          sessions = distinct dates → sessions ? plural(sessions, 'session', 'sessions') : ''
isTime; scale = time ? 0 : scaleOf; unit = time ? '' : unit; input = time ? 'clock' : input || 'value'
values = within reals (non-null); fmt(n) = time ? fmtDur(n) : withUnit(fmtShort(n, scale), unit); sum
rating → values ? `Average ${fmtShort(Math.round((sum / len) * 10) / 10, 1)}` : ''
reach && targetValue != null && input !== 'toggle':
   target = fromStored(...); weekly && sum → time ? `${fmtDur(sum)} of ${fmtDur(target)}` : withUnit(`${fmtFigure(sum, scale)} of ${fmtShort(target, scale)}`, unit)
   daily → n = keptDays(); `${n ? plural(n, 'day', 'days') : 'No days'} at ${fmt(target)}`
g → `${keptDays()} of ${plural(keys.length, 'day', 'days')}`
toggle → values ? `${done} of ${plural(keys.length, 'day', 'days')}` : ''
!values → ''
value && !time → one → withUnit(fmtFigure(values[0], scale), unit)
   diff = Math.round((last - first) * 10 ** scale) / 10 ** scale; 0 → 'No change'; else withUnit(`${diff > 0 ? '+' : '−'}${fmtFigure(abs(diff), scale)}`, unit)
→ time ? fmtDur(sum) : withUnit(fmtFigure(sum, scale), unit)
```

DD1 pins (Sun 18 Oct 2026 20:12): Water `'4 days at 8'`, Stretch
`'5-day streak'`, Mood `'Average 3.3'`, Run `'14.1 of 20 km'`, Strength
`'2 of 3'`, Garden log `'2 notes'`, Meditate `'13-day streak'`, Weight
`'−0.4 kg'`, Reading `'4h 31m'`, Darts `'3 played · 1 won'`, Shed
`'2 of 3 steps'`. Smaller: empty week garden `'No notes'`, weight `''`,
reading `''`; weight one reading `'71.2 kg'`, same twice `'No change'`,
700 → 712 `'+1.2 kg'`; water nothing kept `'No days at 8'`; a broken
streak with 2 days `'2 of 7 days'`; weekly time sum `'2h 06m of 3h'`;
counter without a goal `'5 cups'`; coffee (limit) `'6 of 7 days'`; dataset
no goal `'2 sessions'`.

- `ledgerDays(trackers, entriesByTracker, { window, now })`: per window
  key: `{ key, label: dayName(parseDayKey(key)), today, future, kept, total, text: total ? (today ? `${kept} so far` : `${kept} of ${total}`) : '' }`
  (`future` → kept/total 0).
- `ledgerRows(trackers, entriesByTracker, { window, now, ctx })`: no window →
  `[]`; `links = ctx || { trackers, entriesByTracker }`; per tracker:

```
cells = keys.map(key => future = key > today; today = key === todayKey; c = future ? null : cellFor(t, entries on key)
  mark = c ? c.mark : future ? 'future' : today ? 'pending' : 'nothing'
  text = c ? c.text : ''
  sr = c ? (c.mark === 'figure' ? (today ? ', so far' : '') : c.text) : future ? '' : today ? STILL_TO_COME : NOTHING
  said = text || (future ? NOT_YET : today ? STILL_TO_COME : NOTHING)
  { id: `${t.uri}:${key}`, date: key, mark, figure: c ? c.figure : '', text, sr, blank: !text && today, future, today,
    aria: `${dayName(parseDayKey(key))}, ${name}: ${said}${c?.mark === 'figure' && today ? ', so far' : ''}` })
→ { id: t.uri, trackerUri: t.uri, name: name || 'Untitled', label: t.value?.color || null, week: weekSummary(t, entries, { window, now, ctx: links }), cells }
```

### 2.17 `oneTap.js`

```
oneTapFor(tracker, entries = [], running = null):
  !tracker?.uri → null; archivedAt → null; name = value.name || 'this tracker'
  number: hasConnection → null
    today = todayValueScaled(entries)     // 04 metrics: valuesByDate(entries)[localKey(new Date())]  — REAL CLOCK
    toggle → done = (today || 0) >= 1 → { action: 'toggle', label: 'Done', ariaLabel: `${name} done today`, done, pressed: done, step: null }
             // one name whatever the state; `pressed` says whether it is done ("Stretch done today, toggle button, pressed")
    counter → stepReal = Number(entry?.step) > 0 ? Number(step) : 1; step = toStored(stepReal, scale) || 1
              { action: 'step', label: `+${stepReal}`, ariaLabel: `Add ${stepReal} to ${name}`, done: (today || 0) > 0, pressed: null, step }
    else → { action: 'sheet', label: 'Log', ariaLabel: `Log ${name}`, done: today != null, pressed: null, step: null }
  time → mine → { action: 'stop', label: 'Stop', ariaLabel: `Stop the clock on ${name}`, done: false, pressed: null, step: null }
         else { action: 'start', label: 'Start', ariaLabel: `Start the clock on ${name}`, ... }
  list|dataset → { action: 'sheet', label: 'Log', ariaLabel: `Log ${name}`, done: false, pressed: null, step: null }
  else (game, project) → { action: 'open', label: 'Open', ariaLabel: `Open ${name}`, done: false, pressed: null, step: null }
```

`+${stepReal}` prints the raw number (`+2.5`, not `formatNum`), unlike
`mainAction`'s `+${formatNum(stepReal)}`. Swift: takes `now:` and `cal:` (no defaults, 00 C-31) and `healthDevice:` (00 C-8: `hasConnection` here is `logsItself`).
The toggle's name no longer changes with its state (since 80b1978): the
row's button is a toggle button whose state is its pressed trait, so
SwiftUI gives it `.accessibilityLabel("\(name) done today")` and
`.accessibilityAddTraits(.isToggle)` with the value from `pressed` (or a
`Toggle`), never a label that swaps between "Mark … done" and "… Undo".
(`mainAction`'s foot toggle, section 2.5.7, still names both states.)

### 2.18 `quicklog.js`

The layout lives in `preferences.value.quickLog` (01's `QuickLogLayout`).

```
normTracker(it): not an object or uri not a string → null
   out = { type: 'tracker', uri, size: size === 'square' ? 'square' : 'full' }; tap = it.tap ?? it.presetId; tap → out.tap
normItem(it): not an object → null
   folder → { type: 'folder', id: id || generateRkey(), name: name || 'Folder', icon: icon || undefined, items: (array ? map(normTracker).filter(Boolean) : []) }
   else normTracker(it)
normalizeQuickLog(ql) = { items: array ? map(normItem).filter(Boolean) : [], removed: array ? filter(string) : [] }
referencedUris(items): folder children's uris + top-level uris
findItemSize(items, uri): first match at the top level or inside a folder (in item order) → size; else null
findTap: same → tap (undefined when absent)
modeFor({ items, removed }, uri) = removed.includes(uri) ? 'off' : findItemSize === 'square' ? 'square' : 'full'
resolveLayout({ items, removed }, activeTrackers):
   for it: folder → { ...it, items: children with an active uri } (folders kept even when empty)
           tracker → kept when active
   then every active tracker not referenced and not removed → { type: 'tracker', uri, size: 'full' }
stripUri(items, uri): folders lose that child; top-level trackers with that uri dropped
setUriSize(items, uri, size): every matching item (top and children) gets size
setTap(items, uri, tap): every match gets tap: tap || undefined
moveIndex(list, from, to): equal or any out of range → the SAME list; else splice out, splice in (a move, not a swap)
moveTopTo = moveIndex(items, from, to)
moveChildTo(items, folderId, from, to): the folder's items moved; unchanged → the same folder object
addFolder(items, name) → { items: [...items, { type: 'folder', id: generateRkey(), name: name?.trim() || 'Folder', items: [] }], id }
updateFolder(items, folderId, patch) = map folder with that id to { ...it, ...patch }
ungroupFolder(items, folderId): the folder replaced in place by copies of its children
assignFolder(items, uri, folderId):
   size = findItemSize || 'full'; tap = findTap; entry = { type: 'tracker', uri, size, tap? }
   stripped = stripUri(items, uri); !folderId → [...stripped, entry]
   folder found → its items + entry; not found → [...stripped, entry]
tapOptions(tracker, labelFor):
   number toggle → { options: [{ value: 'done', label: 'Mark done' }, { value: 'missed', label: 'Mark missed' }], def: 'done' }
   time → [{ value: 'clock', label: 'Start / stop the clock' }], def 'clock'
   project → [{ value: 'next', label: 'Complete next milestone' }], def 'next'
   list → [{ value: 'write', label: 'Open to write' }], def 'write'
   dataset → [{ value: 'open', label: 'Open to add a row' }], def 'open'
   else (number counter/value/rating, game) → presets.map(p => ({ value: p.id, label: labelFor ? labelFor(p) : p.label || String(p.value) })), def: presets[0]?.id
resolveTap(tracker, item): toggle → item.tap === 'missed' ? 'missed' : 'done'; time 'clock'; project 'next'; list 'write'; dataset 'open'
   else: raw tap is a preset id → raw; else presets[0]?.id
applyMode({ items, removed }, uri, mode):
   off → { items: stripUri(items, uri), removed: includes ? removed : [...removed, uri] }
   size = square ? 'square' : 'full'; nextRemoved = removed without uri
   findItemSize != null → { items: setUriSize(items, uri, size), removed: nextRemoved }
   → { items: [...items, { type: 'tracker', uri, size }], removed: nextRemoved }
```

`icon: icon || undefined` on a folder: absent in Swift. A game falls into the
preset branch (games have no presets → empty options, `def` undefined).

### 2.19 `entryActions.js`

- `editTargetFor(tracker, entry = null, { milestoneId = null, item = null })`:

```
milestoneId → { kind: 'tracker', uri }
number  → { kind: 'history', uri, date: entry?.value?.date || item?.date || null }
time    → { kind: 'timeEntry', uri, rkey: entry?.rkey || null }
game    → { kind: 'scorecard', uri, rkey: entry?.rkey || null }
entry?.rkey && list    → { kind: 'logComposer', uri, rkey }
entry?.rkey && dataset → { kind: 'formComposer', uri, rkey }
item || entry → { kind: 'entry', uri, entry, item }
→ { kind: 'tracker', uri }
```

- `deleteActionFor(tracker)`: `{ number: 'clearDay', time: 'deleteTimeEntry', list: 'deleteListEntry', dataset: 'deleteRow', game: 'deleteGameSession' }[substrate] || null`.
- `photoCount(entry)`: `images` array → count of `img && img.image`.
- `deletedWords(photos = 0)`: `!(photos > 0)` → `'Entry deleted'`; 1 →
  `'Entry and its photo deleted'`; else `Entry and its ${photos} photos deleted`.
- `deleteEntry(tracker, entry, { actions, toast = null, milestoneId = null, confirm = null })` (async):

```
!tracker || !actions → false
milestoneId → await actions.toggleMilestone(tracker, milestoneId); true        // no toast
!entry → false
name = deleteActionFor; !name || actions[name] not a function → false
photos = photoCount(entry)
photos && (confirm is not a function || !(await confirm({ photos }))) → false     // never deleted without asking (since 80b1978)
clearDay → await actions.clearDay(tracker, entry.value?.date || null); else await actions[name](tracker, entry)
toast: photos → toast(deletedWords(photos), 'info')                              // two arguments, no Undo
       else toast(deletedWords(0), 'info', 6000, { label: 'Undo', onAction: () => actions.restoreEntry(tracker, entry) })
→ true
```

Swift: `EntryDeleteActions` protocol (`clearDay`, `deleteTimeEntry`,
`deleteListEntry`, `deleteRow`, `deleteGameSession`, `toggleMilestone`,
`restoreEntry`), `confirm: (@MainActor (Int) async -> Bool)?`, `toast` a
closure `(String, ToastKind, Duration?, ToastAction?)`, whose four
arguments are `ToastCenter.push`'s (00 §3.12): the time is 6000 ms with
Undo and, for the two-argument call, the 3500 ms `pushToast` then defaults
to (`toastStore.js`), never nil, which `push` reads as "stays". A project entry
(no delete action) returns false; a project with no `milestoneId` is false.
An entry with photos has no Undo (the blobs cannot come back), so without a
`confirm` it is refused: `false`, no action called, no toast (at 80b1978 it
went ahead). On the web every surface that can delete a photo entry asks
first: History and the Friends card pass `confirm`; the journal opens its
own confirm and then calls `deleteListEntry` itself (12, 13).

- `liveEntryFor(tracker, entries, { rkey = null, date = null })`: number → by
  `date`; else by `rkey`; else null.
- `readingOf(tracker, entry, { milestone = false })`: milestone → `'Done'`;
  time → `fmtDur(value || 0)`; list/dataset → `''`; toggle →
  `value >= 1 ? 'Done' : 'Not done'`; else
  `formatReading(Math.round(fromStored(value || 0, scale) * 1000) / 1000, unit)`.
  Run 80 at scale 1 → `'8 km'` (formatNum drops the `.0`); a 2100 s session →
  `'35m'`.

### 2.20 `guardrails.js`

```
checkGuardrail(entry, finalScaled, scale = 0, unit = ''):
  !entry || finalScaled == null → { ok: true }
  u = unit ? ` ${unit}` : ''
  entry.min != null && finalScaled < entry.min → { ok: false, message: `Below the minimum of ${formatNum(fromStored(entry.min, scale))}${u}` }
  entry.max != null && finalScaled > entry.max → { ok: false, message: `Over the daily cap of ${formatNum(fromStored(entry.max, scale))}${u}` }
  → { ok: true }
hasGuardrail(entry) = !!entry && (entry.min != null || entry.max != null)
```

Bounds compare SCALED integers. `checkGuardrail({ min: 400, max: 1200 }, 1300, 1, 'kg')`
→ `'Over the daily cap of 120 kg'`.

### 2.21 `connection.js`

#### 2.21.1 Constants (verbatim)

```js
export const KNOWN_SOURCES = [
  { collection: 'app.bsky.feed.post', name: 'Bluesky posts', one: 'post', many: 'posts', about: 'Each post you write', dateField: 'createdAt' },
  { collection: 'fm.teal.alpha.feed.play', name: 'teal.fm plays', one: 'play', many: 'plays', about: 'Each song you play', dateField: 'playedTime' },
  { collection: 'app.bsky.feed.like', name: 'Bluesky likes', one: 'like', many: 'likes', about: 'Each post you like', dateField: 'createdAt' },
  { collection: 'app.bsky.feed.repost', name: 'Bluesky reposts', one: 'repost', many: 'reposts', about: 'Each post you repost', dateField: 'createdAt' },
  { collection: 'app.bsky.graph.follow', name: 'Bluesky follows', one: 'follow', many: 'follows', about: 'Each account you follow', dateField: 'createdAt' },
]
export const FILTER_OPS = [
  { op: 'eq', label: 'is', needsValue: true }, { op: 'neq', label: 'is not', needsValue: true },
  { op: 'contains', label: 'contains', needsValue: true }, { op: 'exists', label: 'exists', needsValue: false },
  { op: 'absent', label: 'is empty', needsValue: false },
]
```

#### 2.21.2 Functions

- `hasConnection(tracker) = !!tracker?.value?.connection?.collection` (any
  substrate).
- `knownSource(collection)`: by `String(collection || '').trim()`, else null.
- `usualDateField(collection) = knownSource(collection)?.dateField || 'createdAt'`.
- `countsRecords(tracker)`: connected and `(metric || 'count') ∈ {count, distinct}`.
- `unitFor(tracker, n)`: `unit = value.unit || ''`; returns `unit` unless
  `Number(n) === 1 && unit && hasConnection && (metric || 'count') === 'count'`;
  then `k = knownSource(collection)`; `k && unit === k.many` → `k.one`; else
  `unit === 'records' ? 'record' : unit`. (Distinct one artist stays
  `'artists'`.)
- `getByPath(obj, path)`: `!path` → undefined;
  `String(path).split('.').reduce((o, k) => o == null ? undefined : o[k], obj)`.
  Array indices work (`'langs.0'`), and so do inherited JS properties (a
  path `'text.length'` reads a string's length in JS). Swift over `JSONValue`:
  object key lookup; array element by an integer segment; `length` of a
  string/array → its length (UTF-16 for strings) to match; anything else
  nil, a character of a string by its index (`'text.0'`) included (open
  question 7; 00 C-52).
- `recordLocalDate(rec, dateField = 'createdAt')`:
  `raw = getByPath(rec, dateField) ?? rec?.createdAt ?? rec?.indexedAt`;
  `!raw` → null; `d = new Date(raw)` (a string → JS date parse, a NUMBER →
  epoch milliseconds); invalid → null; else LOCAL `YYYY-MM-DD`. Note `??`:
  a present but empty-string `dateField` value does NOT fall back (and `!raw`
  then returns null).
- `localDateOf(iso)`: same without the fallbacks.
- `testFilter(rec, f)` (private): `v = getByPath(rec, f.path)`;
  `op = f.op || 'eq'`; exists → `v != null && v !== ''`; absent →
  `v == null || v === '' || (Array.isArray(v) && v.length === 0)`;
  `target = String(f.equals ?? '')`; contains → array:
  `v.some(x => String(x ?? '').includes(target))`, else
  `String(v ?? '').includes(target)`; neq → array:
  `!v.some(x => String(x ?? '') === target)`, else `String(v ?? '') !== target`;
  eq → array: some equal, else `String(v ?? '') === target`.
  `String(obj)` of an object is `'[object Object]'`; of a number its
  `jsNumberString`; of a boolean `true`/`false`; of null inside an array
  `''` (the `?? ''`). An unknown op behaves as `eq`.
- `matchesFilters(rec, filters)`: not an array or empty → true; every
  `f && testFilter(rec, f)` (a null filter fails the record).
- `flattenPaths(obj, prefix = '', out = [], seen = 0)`:

```
seen > 4 || obj == null || typeof obj !== 'object' → out
array → prefix → out.push({ path: prefix, preview: `[${obj.length}]`, array: true })
        first element a plain object → flattenPaths(obj[0], prefix, out, seen + 1)    // keys without an index
        return out
for [k, v] of Object.entries(obj):         // insertion order of the record JSON
   path = prefix ? `${prefix}.${k}` : k
   v is a non-null object → flattenPaths(v, path, out, seen + 1)
   else out.push({ path, preview: previewValue(v) })
previewValue(v) = s = v == null ? '' : String(v); s.length > 40 ? `${s.slice(0, 39)}…` : s     // UTF-16
```

Key order matters for the suggestions list: Swift `JSONObject` is unordered.
**Preserve source order** when decoding sample records for `flattenPaths`
(decode those with an order-keeping JSON reader or `JSONSerialization` +
the raw bytes' key order; open question 8). `null` values are leaves with
preview `''`.

- `toEntries(perDay, scale)`: dates sorted ascending; each
  `{ synthetic: true, rkey: `conn-${date}`, value: { date, value: toStored(perDay[date], scale) } }`.
- `deriveEntries(records, connection, scale = 0, { since })` (exact):

```
!connection?.collection → []
metric = connection.metric || 'count'; dateField = connection.dateField || 'createdAt'; since = opts.since || null
withDate = records passing matchesFilters(r, connection.filters) with recordLocalDate(r, dateField) → { r, date }
distinct:
  firstSeen = Map (insertion order)
  for { r, date }: raw = getByPath(r, connection.field)
     for v of (Array.isArray(raw) ? raw : [raw]): skip v == null || v === ''
        key = typeof v === 'object' ? JSON.stringify(v) : String(v)
        prev = firstSeen.get(key); prev == null || date < prev → firstSeen.set(key, date)
  for date of firstSeen.values(): since && date < since → skip; perDay[date] += 1
count|sum (any other metric reads as count):
  for { r, date }: since && date < since → skip
     sum → raw = Number(getByPath(r, connection.field)); finite → perDay[date] += raw     // Number('') is 0: an empty string counts as 0
     else perDay[date] += 1
→ toEntries(perDay, scale)
```

Gotchas: `distinct` treats the number `1` and the string `'1'` as the same
value (both `'1'`); objects are keyed by `JSON.stringify` (key order of the
source; Swift: canonical sorted keys, a harmless divergence for objects
with the same keys in another order); a missing `field` reads `undefined`
→ skipped. `sum` with `Number(true)` = 1, `Number(null)` = 0 (finite, so a
null field adds 0 to that day and makes the day exist), `Number('12')` = 12.
Use `jsNumber` (01). Per-day sums are doubles; `toStored` rounds once.
`SyntheticEntry.value` is the `Int` a record stores: a day whose figure is
past an `Int` or not finite (where the JS has a number no PDS takes) is
left out.

- `cleanConnection(draft)` (exact, key order matters for `definitionChanged`):

```
collection = (draft?.collection || '').trim(); !collection → null
metric = draft.metric || 'count'; out = { collection, metric }
metric !== 'count' && draft.field → out.field = draft.field.trim()
dateField = (draft.dateField || '').trim() || usualDateField(collection); dateField !== 'createdAt' → out.dateField
filters: for f of draft.filters || []: path = trim; !path → skip; op = f.op || 'eq'; needsValue = FILTER_OPS lookup ?? true
   needsValue && (equals === '' || equals == null) → skip
   cond = { path, op }; needsValue → cond.equals = String(f.equals); push
filters.length → out.filters
```

`connectedAt`, `backfilledAt` and row `id`s are dropped (callers add
`connectedAt`).

- `summarizeEntries(entries, metric = 'count')` →
  `{ days: entries.length, total: Σ Number(value) || 0, metric }`.
- `looksLikeNsid(s)` = `/^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i` on the
  trimmed string (`'1app.bsky.x'` false, `'app.bsky'` false).
- `previewWindowStart(connection, now)` =
  `localDateOf(connection?.connectedAt) || localDateOf(now.toISOString())`.
- `summarizePreview(res, connection, scale = 0, now)`: null without `res`;
  `entries = res.entries || []`; `sum = summarizeEntries(entries, metric)`;
  `start = previewWindowStart(connection, now)`;
  `past = entries.filter(e => (e.value?.date || '') < start).length`;
  `{ ...res, days: sum.days, total: fromStored(sum.total, scale), past }`.
  `summarizePreview({}, {}, 0, NOW).days === 0`.

### 2.22 `connectionForm.js`

- `NS` = `'to.atpota.tracker'` (01). `isOwn(c) = c === NS || c.startsWith(`${NS}.`)`.
  `SINGLETONS = { 'app.bsky.actor.profile', 'chat.bsky.actor.declaration', 'app.bsky.notification.declaration' }`.
- `isHiddenSource(c)` = own or singleton (trimmed).
- `hiddenWhy(c)`: own → `"That's this app's own records, so it would count itself"`;
  singleton → `"There's one of those per account, so there's nothing to count"`
  (ASCII apostrophes); else `''`.
- `authorityOf(nsid)`: fewer than 3 dot parts → `''`; all but the last part,
  reversed, joined by `.` (`'fm.teal.alpha.feed.play'` → `'feed.alpha.teal.fm'`).
- `sourceOf(collection)`: known → `{ ...k, known: true }`; else
  `{ collection: c, name: c, one: 'record', many: 'records', about: domain ? `From ${domain}` : '', known: false, dateField: usualDateField(c) }`.
- `recordsWords(n, source)` = `${formatNum(n)} ${n === 1 ? s.one : s.many}`
  (`s = source || sourceOf('')`). `1200` → `'1,200 posts'`.
- `namePlaceholderFor(connection)`: not an NSID → `'Posts'`; known → its
  name; else the last segment capitalized (first UTF-16 unit) or `'Posts'`.
- `sourceChoices(collections, { query = '' })`: trimmed ids, deduped, not
  hidden, NSID-like → `{ value: id, title: s.name, description: s.about, known }`;
  sorted by `rank(x) = known ? index in KNOWN_SOURCES : 5`, then
  `a.value.localeCompare(b.value)`; `q` lowercased and trimmed → keep those
  whose title, value or description lower-cased includes `q`. Fixture order:
  `post, play, like, follow, statusphere`.
- `typedError(text)`: blank → `''`; not NSID-like →
  `'Write it like app.bsky.feed.post'`; else `hiddenWhy(t)`.
- `METRICS = ['count', 'distinct', 'sum']`; `needsField(m) = m === 'distinct' || m === 'sum'`.
- `EXAMPLES = { 'app.bsky.feed.post': { distinct: 'a new language', sum: '' }, 'fm.teal.alpha.feed.play': { distinct: 'a new artist', sum: 'the seconds played' }, 'app.bsky.graph.follow': { distinct: '', sum: '' } }`.
- `metricOptions(source)`:

```
[{ value: 'count', title: `How many ${s.many}`, description: `Each ${s.one} counts once, on its day.` },
 { value: 'distinct', title: 'How many new ones', description: `A value counts the first time it shows up${ex.distinct ? `, like ${ex.distinct}` : ''}.` },
 { value: 'sum', title: 'A total', description: `Adds up a number in each ${s.one}${ex.sum ? `, like ${ex.sum}` : ''}.` }]
```

- `metricTitle(connection)`: metric (unknown → count) card's title for
  `sourceOf(collection)` (`{ metric: 'nonsense' }` → `'How many records'`).
- `NUMERIC = /^-?\d+(\.\d+)?$/`; `DATE_LIKE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/`;
  `isDateLike(p) = DATE_LIKE.test(String(p || ''))`.
- `fieldChoices(fields, metric, max = 10)`: skip no path, `array`, paths
  ending in `$type` (`/(^|\.)\$type$/`); `p = String(preview ?? '')`; sum →
  numeric previews only; distinct → not date-like and not empty; push
  `{ value: path, label: path, sub: p.length > 24 ? `${p.slice(0, 23)}…` : p }`;
  stop at `max`. A `count` metric gets every eligible field.
- `dateChoices(fields, max = 6)`: non-array date-like previews →
  `{ value: path, label: path }`, sorted `createdAt` first then
  `localeCompare`; first `max`.
- Row ids: `rowId() = `c${Date.now().toString(36)}${(rowSeq++).toString(36)}``
  (module counter; only uniqueness matters; Swift: a UUID or a counter).
- `editableConnection(connection)`: copy, or `{ metric: 'count', dateField: 'createdAt' }`;
  default `metric = 'count'`; `dateField ||= usualDateField(collection)`;
  `filters = (filters || []).map(f => ({ id: f.id || rowId(), path: f.path || '', op: f.op || 'eq', equals: f.equals ?? '' }))`.
  Other keys (`connectedAt`, `field`, `backfilledAt`) survive.
- `chooseSource(connection, collection)`:

```
c = editableConnection(connection); next = String(collection ?? '').trim()
next === (c.collection || '') → c
before = sourceOf(c.collection)
dateField = !c.dateField || c.dateField === 'createdAt' || c.dateField === before.dateField ? sourceOf(next).dateField : c.dateField
out = { ...c, collection: next, dateField, filters: [] }; delete out.field → out
```

- `chooseMetric(connection, metric)`: unknown → count; drop `field` when it
  needs none.
- `addCondition` appends `{ id: rowId(), path: '', op: 'eq', equals: '' }`;
  `updateCondition(c, id, patch)` merges into the row with that id;
  `removeCondition(c, id)` filters it out. All three go through
  `editableConnection` first.
- `conditionError(f)`: `path` trimmed, `hasValue = !(equals === '' || equals == null)`;
  neither → `''`; no path → `'Name the field this checks'`; op needs a value
  and none → `'Give it a value to match'`; else `''`.
- `connectionBlocker(connection)`: null → `''`; no collection →
  `'Pick where it counts from'`; not NSID → `'Name the records like app.bsky.feed.post'`;
  hidden → `'Pick records from another app'`; needs a field and none →
  `'Choose the field it reads'`; any condition error →
  `'Finish or remove the condition'`; else `''`.
- `readyConnection(c)` = blocked or null → null; else `cleanConnection(c)`.
- `conditionWords(f)`: op found and path → needs value ?
  `${path} ${op.label} ${f.equals ?? ''}`.trim() : `${path} ${op.label}`;
  else `''`.
- `refineMeta(connection, source)`: `n` = filters with a path;
  bits = `n ? `${n} ${n === 1 ? 'condition' : 'conditions'}` : ''`, plus the
  date field when set and different from `(source || sourceOf(collection)).dateField || 'createdAt'`;
  joined `' · '`, or `'None'`.
- `autoUnit(connection)` (private): a known source with metric count → its
  `many`; else `''`.
- `followUnit(unit, before, after)`: `u = String(unit || '')`; blank or
  `u === autoUnit(before)` → `autoUnit(after)`; else `u`.
- `withSource(draft, collection)`: `before = d.connection?.collection ? sourceOf(...) : null`;
  `after = sourceOf(collection)`; `connection = chooseSource(d.connection, collection)`;
  name blank or equal to `before`'s known name → `out.name = after.known ? after.name : ''`;
  `unit = followUnit(d.config?.unit, d.connection, connection)`; changed →
  `out.config = { ...config, unit }`.
- `withMetric(draft, metric)`: `connection = chooseMetric(...)`; unit
  follows as above.
- `previewFacts(res, { scale = 0, connectedAt = null, now })`:

```
!res → null; sum = summarizePreview(res, { connectedAt }, scale, now)
byDate = Map(entries.map(e => [e.value?.date, fromStored(Number(e.value?.value) || 0, scale)]))
today = dayKey(now); dates = [plusDays(-6, now) ... plusDays(0, now)]
last7 = dates.map(d => byDate.has(d) ? byDate.get(d) : null); sorted = [...byDate.keys()].filter(Boolean).sort()
→ { records: Number(res.records) || 0, capped: !!res.capped, days: sum.days, total: sum.total, past: sum.past,
    today: byDate.has(today) ? byDate.get(today) : null, last7, dates, firstDate: sorted[0] || '' }
```

- `figureWords(n, { connection, unit })` (private): count →
  `recordsWords(n, sourceOf(collection))`; else `${formatNum(n)}${unit ? ` ${unit}` : ''}`.
- `previewWords(facts, { connection, unit = '', connectedAt = null, backfilledAt = null, changed = false, counted = false })` (exact):

```
out = { headline: '', today: '', past: '', capped: '', empty: false }; !facts → out
s = sourceOf(collection); metric = connection?.metric || 'count'; filters = some filter with a path
!facts.records → empty; headline `No ${s.many} in your account yet`; today 'It starts counting with the next one.'
!facts.days → empty; headline `None of your ${recordsWords(records, s)} count`
              today = filters ? 'Check the conditions, or the field it reads.' : needsField(metric) ? 'Check the field it reads.' : 'Check the date field.'
dayWords = `${formatNum(days)} ${days === 1 ? 'day' : 'days'}`
headline = distinct → `${formatNum(total)} different ${total === 1 ? 'value' : 'values'} over ${dayWords}`
           sum → `${formatNum(total)}${unit ? ` ${unit}` : ''} in all, over ${dayWords}`
           count → `${recordsWords(total, s)} on ${dayWords}`
today = facts.today == null ? 'Today: none yet.' : `Today: ${figureWords(facts.today, { connection, unit })}.`
past && !counted && !(connectedAt && backfilledAt && changed):
   before = connectedAt ? `before it was connected on ${shortDate(connectedAt)}` : 'before today'
   one = past === 1
   which = past === days ? (days === 1 ? 'That day is' : 'All of those days are') : `${formatNum(past)} of those days ${one ? 'is' : 'are'}`
   out.past = connectedAt && backfilledAt ? `${which} ${before}. ${one ? 'It was' : 'They were'} brought in on ${shortDate(backfilledAt)}.`
                                          : `${which} ${before}, so ${one ? 'it comes' : 'they come'} in only if you bring in past history.`
capped → `It read your latest ${recordsWords(records, s)}. Older ones aren't counted.`     // ASCII apostrophe
```

- `last7Label(facts, { dayName = k => k, connection = null, unit = '' })`:
  `''` without facts; `words(n) = n == null ? 'none' : connection ? figureWords(n, ...) : formatNum(n)`;
  `Last 7 days: ${dates.map((d, i) => `${dayName(d)}: ${words(last7[i])}`).join(', ')}`.
- `connectOffer(tracker, entryCount = 0, handCount = entryCount)`: rating →
  `{ can: false, why: 'rating' }`; `min(n, handCount) > 0` → `{ can: false, why: 'logged' }`;
  `n > 0` → `{ can: true, why: 'again' }`; else `{ can: true, why: '' }`.
- `keptDays(entries, connection = null, now)`: `from = connectedDay(connection) || dayKey(now)`;
  count entries with a date `< from`.
- `metricChanged(stored, draft)`: stored with a collection and a draft →
  `(stored.metric || 'count') !== (draft.metric || 'count')`.
- `shapeScale(metric, chosen, { storedScale = 0, kept = 0 })`: kept > 0 →
  `max(0, Number(storedScale) || 0)`; sum → `max(0, Number(chosen) || 0)`;
  else 0.
- `sourceLocked(entryCount = 0) = (Number(entryCount) || 0) > 0`.
- `definition(c)` (private) = `c?.collection ? JSON.stringify(cleanConnection(c)) : ''`;
  `definitionChanged(stored, draft) = definition(stored) !== definition(draft)`.
  Swift: compare the `cleanConnection` results structurally (key order is
  fixed by construction, so JSON string equality is structural equality).
  `definitionChanged(null, { metric: 'count' })` is false (no collection on
  either).
- `changesSource(stored, draft)`: both have collections and they differ
  after trimming.
- `recountWords(stored, draft)`: `''` unless stored has a collection, the
  definition changed and the source did not; `since = shortDate(stored.connectedAt)`;
  head = since ? `Saving counts the days since ${since} again, the new way.` :
  `'Saving counts the days since it was connected again, the new way.'`;
  `backfilledAt` → `${head} The days brought in before that keep the old count unless you bring them in again.`.
- `checkinStopWords(names = [])`: names trimmed with `/\s*check-?in$/i`
  removed, blanks dropped; 1 → `The ${n} check-in stops asking for it.`;
  2 → `${a} and ${b}`; more → `a, b and c`; `The ${all} check-ins stop asking for it.`
- `summaryRows(connection)`: `[]` without a collection; rows `source`
  (`Counts`, name), `metric` (`As`, `metricTitle`), `field` (`Reads`, when
  needed and set), `filters` (`Only when`, conditionWords joined `'; '`),
  `date` (`Day from`, when `(dateField || 'createdAt') !== s.dateField`),
  `since` (`Since`, `shortDate(connectedAt) || 'It was connected'`), `past`
  (`The days before`, backfilledAt ? `Brought in ${shortDate(backfilledAt)}` : `'Not brought in'`).
- `connectedDay(connection) = localDateOf(connection?.connectedAt) || ''`.

`shortDate(iso)` is 04's ("Oct 6" style, `dates.shortDate`; it accepts an ISO
datetime or a day key).

### 2.23 `exportData.js`

- `slug(s)` = `String(s || 'tracker').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 60) || 'tracker'`.
- `csvCell(v)`: `s = v == null ? '' : String(v)`; `/[",\n]/` → quoted with
  `"` doubled; else `s`. `String(number)` uses `jsNumberString`;
  `String(true)` = `'true'`. Only `\n` (not `\r`) triggers quoting.
- `localTime(iso) = iso ? new Date(iso).toTimeString().slice(0, 8) : ''`
  (local `HH:mm:ss`).
- `gameScale(v)`: no scoring key or `aggregation === 'count'` → 0; else the
  scored round field's `scale || 0`.
- `trackerCsv(tracker, entries, ctx = null)` (exact columns):

| substrate | header | row |
|---|---|---|
| time | `date,startedAt,endedAt,durationSeconds,category,note` | `date, startedAt \|\| createdAt \|\| '', endedAt \|\| '', value ?? '', choice \|\| '', note \|\| ''` |
| list | `date,time,title,text,choice` | `date, localTime(createdAt), title \|\| '', note \|\| '', choice \|\| ''` |
| dataset | `date,time,<field keys...>,note` | `date, localTime(createdAt), per key: no fv → ''; fv.value != null → fromStored(value, field scale); else fv.text ?? fv.choice ?? ''; note \|\| ''` |
| game | `date,startedAt,endedAt,opponent,result,score,opponentScore,rounds,note` | `date, startedAt \|\| createdAt \|\| '', endedAt \|\| '', opponent \|\| '', result \|\| '', real(mine), real(opp), rounds.length, note \|\| ''` |
| project | `title,done,linkedTrackerUri` | over `stepsInOrder(ctx ? resolveMilestones(tracker, ctx.trackers, ctx.entriesByTracker, ctx.now) : milestones)`: `title \|\| '', done ? 'true' : '', trackerUri \|\| ''` |
| number (and anything else) | `date,value,unit,note,auto,backfill` | `date, fromStored(value \|\| 0, scale), v.unit \|\| '', note \|\| '', auto ? 'true' : '', backfill ? 'true' : ''` |

Game: cricket (`entryMode === 'cricket'`) → `cs = cricketState(e)` (04),
`mine = cs.mine.points`, `opp = versus ? cs.opp.points : null`; else when
`scoring?.key || scoring?.aggregation === 'count'` →
`gameSessionTotal(e, scoring, { side: 'mine'|'opp', scale })` (04); `real(n)`
= null or not finite → `''`, else `Number(n.toFixed(max(0, scale)))` (prints
with `jsNumberString`). Lines joined with `\n`, no trailing newline. The
header row also goes through `csvCell`. Vectors in section 5.11.

- `exportDocument(state = {}, now)` (exact key order):
  `exportedAt: now.toISOString(), trackers || [], entriesByTracker || {}, folders, challenges, participations, follows, likes, blocks, dashboards, widgets` (each `|| []`),
  `preferences ?? null, profile ?? null, progress ?? null, referral ?? null, runningTimer ?? null, checkins ?? null, checkinRecords || []`.
  Device-local check-in times, windows and Later are NOT in it. A running
  clock is written as the store holds it, with all four keys, `category`
  and `note` as `null` when there is none: Swift `state.runningTimer?.json`
  (02 §3.2), never a map that leaves a nil's key out. Swift:
  `ExportData.exportDocument(_:now:) -> OrderedJSON` (00 §3.1b), the top
  level in this order, written by `OrderedJSON.stringify(indent: 2)`, which
  is `JSON.stringify(doc, null, 2)` byte for byte (Foundation's
  `.prettyPrinted` writes `"key" : value` and keeps no order).
- `exportTrackerJson(tracker, entries)`: `{ exportedAt: new Date().toISOString(), tracker: { uri, value }, entries: entries.map(e => ({ rkey, value })) }`
  → `<slug>.json` (MIME `application/json`, `JSON.stringify(doc, null, 2)`).
  `exportTrackerCsv(tracker, entries, ctx = null)` → `<slug>.csv` with MIME
  `text/csv;charset=utf-8`. `exportAllJson(state)` → `tracker-data.json`
  (MIME `application/json`, `exportDocument(state)` with the real clock,
  2-space indent). `<slug>` is `slug(tracker.value.name)` above (`tracker`
  for a blank or symbol-only name).

### 2.24 `folders.js`

- `collectionOf(uri)`: space URI → `parseSpaceUri(uri)?.collection || null`;
  else `/^at:\/\/[^/]+\/([^/]+)\/[^/]+$/` group 1, else null.
- `isChallengeUri(uri) = collectionOf(uri) === TRACKER_COLLECTIONS.challenge`
  (`'to.atpota.tracker.challenge'`).
- `seedMembers(folder, trackers)`: members that are strings and either a
  known tracker uri (archived included) or a challenge uri; order kept.
- `folderCandidates(trackers, folder = null)`: not archived and
  `sameRepo(t, folder)` (01; `null` folder = the public repo). Swift passes
  each record's `spaceURI` (its `space`, else the space its URI is in), as
  01's `SpaceURI.sameRepo` asks.
- `shownMembers(members, candidates)`: members mapped to candidate trackers,
  missing dropped (member order).
- `outsideMembers(members, candidates)`: candidates not in members (store order).
- `setMember(members, uri, into)`: into → already there ? the SAME array :
  `[...m, uri]`; out → `m.filter(x => x !== uri)` (always a new array).
- `moveMember(members, from, to, isShown)`: `order = m.filter(isShown)`;
  equal or out of range → the SAME `m`; `order.splice(to, 0, order.splice(from, 1)[0])`
  (a move); then `m.map(u => isShown(u) ? order[k++] : u)`. Vector:
  members `[water, old, floss, chal, run]`, shown = water/floss/run:
  `(0 → 2)` → `[floss, old, run, chal, water]`; `(2 → 0)` →
  `[run, old, water, chal, floss]`.

### 2.25 `images.js`

Constants (verbatim): `MAX_ENTRY_IMAGES = 4`, `MAX_EDGE = 2048`,
`MAX_BYTES = 950_000`, `JPEG_QUALITIES = [0.85, 0.7, 0.55, 0.4]`.

- `prepareImage(file)` (APP TARGET, ImageIO): a file `<= 950_000` bytes whose
  type is not `image/heic`/`image/heif` passes through untouched (keeps a GIF
  or PNG); else decode honouring EXIF orientation, scale the long edge to
  `<= 2048` (`scale = min(1, 2048 / max(w, h))`, `w, h = max(1, round(...))`),
  re-encode JPEG at 0.85, 0.7, 0.55, 0.4 until `<= 950_000` bytes; else throw
  `'That image is too large even after resizing.'`. iOS: `CGImageSource`
  thumbnail with `kCGImageSourceCreateThumbnailWithTransform` +
  `kCGImageSourceThumbnailMaxPixelSize: 2048`, `CGImageDestination` JPEG with
  `kCGImageDestinationLossyCompressionQuality`. Strip GPS metadata from
  photos (the web canvas re-encode drops EXIF; a pass-through file keeps
  it; open question 9).
- `uploadEntryImages(oauthClient, drafts)`: no `uploadBlob` → throw
  `'Not signed in.'`; for each draft: prepare, upload bytes with
  `encoding: prepared.type || 'image/jpeg'`; no blob in the response → throw
  `'Upload failed.'`; push `{ image: blob, alt? }` (alt trimmed, only when
  non-empty). Sequential. (Net layer, 03.)
- `uploadBlobImage(oauthClient, file)` → the raw blob ref, same errors.
- `imageCid(img)`: `ref = img?.image?.ref`; none → null; string → it;
  `ref.$link` → it; else `ref.toString?.() || null`. Swift: 01's
  `BlobRef.cid`.
- `resolveImageUrl(did, img)`: `cid` and `did` required; PDS via
  `resolvePdsEndpoint(did)` cached per DID (a failed lookup caches `null`,
  so the app never retries that DID in a session; iOS keeps a failure for
  5 minutes, C-53); URL
  `${pds}/xrpc/com.atproto.sync.getBlob?did=${encodeURIComponent(did)}&cid=${encodeURIComponent(cid)}`.
  (`encodeURIComponent` escapes `:` as `%3A`; use an allowed set of
  `A-Z a-z 0-9 - _ . ! ~ * ' ( )`.)

### 2.26 `emojiSearch.js` and `constants/emojis.js`

#### 2.26.1 The data (summary, not copied)

`constants/emojis.js` is GENERATED by `scripts/build-emojis.js` from
`unicode-emoji-json` (grouping, order) and `emojibase-data` (keywords). It
exports:

- `EMOJI_CATEGORIES`: 9 categories in this order, `{ id, label, icon, emojis: [[emoji, keywords]] }`:
  `smileys` Smileys 😀 (171), `people` People 🧑 (388), `nature` Nature 🌿 (160),
  `food` Food 🍎 (131), `travel` Travel ✈️ (219), `activity` Activity ⚽ (85),
  `objects` Objects 💡 (266), `symbols` Symbols 🔣 (224), `flags` Flags 🏁 (270).
  Total 1914 entries. `keywords` is ONE space-separated lower-case string:
  the emoji's name words first, then its search keywords
  (`["🏃", "person running …"]`).
- `ALL_EMOJIS`: every entry across categories, deduped by emoji (first
  wins), category order: 1914.
- `SUGGESTED_EMOJIS = ['🎯', '🏃', '📚', '💧', '😴', '🧘', '💪', '💰', '✍️', '🎸', '🥗', '🔥']`.
- `isEmojiGlyph(str)`: false for falsy/blank; false for `/^[a-z0-9-]+$/i`
  (a legacy icon name like `PenLine`); else true.

iOS: ship the data as a JSON resource generated from the same JS file (a
build step: `node -e "import('./src/constants/emojis.js').then(m => …)"` →
`Resources/emojis.json` with `[{ id, label, icon, emojis: [[e, k], …] }]`),
loaded lazily into an immutable `EmojiCatalog` (a `static let`, Sendable).
Do NOT regenerate from Apple's emoji data: the keywords and order are part
of the search ranking. Keep entries iOS cannot render (newer Unicode) since
the web lists them; the app may filter by `font.canRender` (open question 11).

#### 2.26.2 Search (exact)

```
NAME_WORDS = 3; EXACT_NAME = 6; EXACT_KEY = 4; PREFIX_NAME = 3; PREFIX_KEY = 2
COMMON = Set(SUGGESTED_EMOJIS); COMMON_BOOST = 3; SEARCH_LIMIT = 300
STOP = { a an and are as at be but by can did do does each every for from get gets got had has have how i if in into is it its just keep many me much my no not of on once or our out per so some that the their them then there they this to too up was we were what when where which while who why will with you your
         count counter daily goal habit log logged logging logs record streak target total track tracked tracker tracking weekly }
FACES = the emojis of the 'smileys' category (built lazily)
INDEX = ALL_EMOJIS.map(([emoji, keywords]) => [emoji, keywords.split(' ')])
scoreToken(words, token): best = 0; for i, word: word === token → max(best, i < 3 ? 6 : 4)
                                               word.length > token.length && word.startsWith(token) → max(best, i < 3 ? 3 : 2)
tokenize(text) = String(text || '').toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean)
searchEmojis(query, limit = 300, minScore = 0):
  raw = trim; '' → { emojis: [], total: 0 }
  /[^\p{L}\p{N}\s'-]/u.test(raw) → hit = INDEX.find(([e]) => e === raw || e.includes(raw)); hit ? { emojis: [hit[0]], total: 1 } : { [], 0 }
  tokens = tokenize(raw); none → { [], 0 }
  for [emoji, words]: score = 0; for token: s = scoreToken(words, token); s < max(1, minScore) → score = 0, break; score += s
     score → scored.push([emoji, COMMON.has(emoji) ? score + 3 : score])
  stable sort by score descending → { emojis: first `limit`, total: scored.length }
suggestEmojis(text, limit = 12):
  words = tokens of text with length >= 3, not in STOP, deduped, at most 6
  perWord = words.map(w => hits = searchEmojis(w, 8, EXACT_KEY).emojis; [...non-faces, ...faces].slice(0, 4))
  round-robin rank 0...3 over perWord, skipping seen, until `limit`
  none → SUGGESTED_EMOJIS.slice(0, limit)
```

Gotchas: `e.includes(raw)` is a UTF-16 substring test (a pasted part of a
ZWJ sequence finds the first emoji containing it); `\p{L}\p{N}` are Unicode
letter/number classes (`NSRegularExpression` `\p{L}` and `\p{N}` agree);
`word.length > token.length` is UTF-16; the apostrophe in `don't` splits
into `don` and `t`; the sort is stable so equal scores keep Unicode/catalogue
order. `toLowerCase` of the query only; keywords are already lower-case.
Vectors in section 5.12.

### 2.27 `firstRun.js`

```js
export const CHECKIN_TIMES = {
  evening: { id: 'evening', name: 'Evening', label: 'Evenings', time: '20:30' },
  morning: { id: 'morning', name: 'Morning', label: 'Mornings', time: '07:00' },
}
const NUMBER_WORDS = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten']
numberWord(n) = NUMBER_WORDS[n] || String(n)
norm(s) = String(s || '').trim().toLowerCase().replace(/\s+/g, ' ')
```

- `pickedWords(n)` = `n > 0 ? `${n} picked` : 'Nothing picked yet'`.
- `alreadyTracking(idea, trackers)`: `name = norm(idea?.label)`; blank → null;
  the first live tracker with `norm(name) === name` and
  `(t.substrate || null) === idea.preset.substrate` (NB `t.substrate`, not
  `substrateOf`), else null.
- `startVisibility(idea, accountDefault)`: `idea.sensitive` → `'unlisted'`;
  `accountDefault === 'public'` → `'public'`; else `'unlisted'`.
- `planCheckins(ideas, times = {})` (exact):

```
list = ideas.filter(Boolean); askable = list.filter(i => i.asked !== false); left = list.filter(i => i.asked === false)
on = ['evening', 'morning'].filter(k => times[k]?.on)
groups = { evening: [], morning: [] }
on.length === 2 → each askable to groups[i.slot === 'morning' ? 'morning' : 'evening']
                  morning empty → groups.evening = askable; else evening empty → groups.morning = askable
on.length === 1 → groups[on[0]] = askable
checkins = on.map(k => ({ id: CHECKIN_TIMES[k].id, name: CHECKIN_TIMES[k].name, time: times[k]?.time || CHECKIN_TIMES[k].time, ideas: groups[k] }))
             .filter(c => c.ideas.length)                      // evening first
→ { checkins, left, askable }
```

- `joinSentence(plan)` (exact):

```
who(ideas) = ideas.length <= 3 ? listWords(labels) : cap(numberWord(ideas.length))     // homeModel.listWords
joins(n) = n === 1 ? 'joins' : 'join'
one check-in: n = ideas.length; subject = n === 1 ? label : n === 2 ? 'Both' : `All ${numberWord(n)}`
   `${subject} ${joins(n)} the ${name.toLowerCase()} check-in.`
two: morning = the 'morning' one || cs[1]; evening = the other
   `${who(m)} ${joins(m.length)} the ${morning.name.toLowerCase()} check-in.`
   `${e.length <= 3 ? who(e) : `The other ${numberWord(e.length)}`} ${joins(e.length)} the ${evening.name.toLowerCase()} one.`
none but askable → 'No check-in for now. Each one logs in one tap from Trackers.'
left && checkins → `${who(left)} ${left.length === 1 ? 'stays' : 'stay'} on Trackers.`
health && checkins → HealthWords.firstRunJoin(labels)   // iOS only (25 §3.1): planCheckins(ideas, times, healthFilled) puts those picks in `health`
checkins → total ideas === 1 ? 'You can move it later.' : 'You can move any of them later.'
parts.join(' ')
```

- `seedItemsFor(ideas, visibility = {}, { now, skip = new Set() })`: per idea
  (not null, not skipped, not a repeated id): `draft = draftFromPreset(idea.preset, { now })`;
  none → skip; `draft.name = idea.label`; `idea.prompt` → `draft.prompt`;
  `v` from a Map or an object; public/unlisted → `draft.visibility`; push
  `{ id: idea.id, substrate: draft.substrate, fields: buildFields(draft, { now }) }`.
  The fields carry no `$type`/`createdAt` (createTracker stamps them).
- `checkinList(config)` (private) = the config's `checkins` array (strings
  ids only); `findExisting(list, id, name)` = same id, else `norm(name)` match.
- `existingCheckin(config, planId)`: unknown planId → null; else
  `findExisting(list, def.id, def.name) || null`.
- `startTimes(config, deviceFor = () => ({}))`:

```
slot(k): have = existingCheckin(config, k)
         times = have && have.schedule?.kind !== 'times' ? [] : deviceFor(have?.id || CHECKIN_TIMES[k].id)?.times || []
         → { have: !!have, time: times[0] || CHECKIN_TIMES[k].time }
e = slot('evening'); m = slot('morning'); any = e.have || m.have
→ { evening: { on: any ? e.have : true, time: e.time }, morning: { on: m.have, time: m.time } }
```

- `deviceTimesWrite(write, existing, current = [])`: no time → null; create
  → `[time]`; not existing or not a `times` schedule → null;
  `cur[0] === time` → null; else `[time, ...cur.slice(1)]`.
- `checkinWrites(plan, uris, config)`:

```
uriOf(id) from a Map or an object; existing = checkinList(config)
for c of plan.checkins: trackers = unique uris of c.ideas that are strings starting 'at://'; none → skip
  have = findExisting(existing, c.id, c.name)
  have → cur = have.trackers (array) || []; add = trackers not in cur
         push { op: 'update', planId: c.id, id: have.id, name: have.name, time: c.time, trackers: [...cur, ...add], added: add.length }
  else → push { op: 'create', planId: c.id, id: c.id, name: c.name, time: c.time, trackers }
```

An update with `added: 0` is still pushed (the doc says "dropped"; the code
keeps it). Keep the code (open question 12).

- `firstCheckin(plan, now = new Date(), { counts = {} })`: none → null;
  `pick = (now.getHours() < 12 ? morning || evening : evening || morning) || cs[0]`;
  `n = max(pick.ideas.length, Number(counts[pick.id]) || 0)`;
  `time = timeWords(n * SECONDS_PER_CARD)` (04: `SECONDS_PER_CARD = 20`);
  `{ id: pick.id, count: n, sub: `${n === 1 ? 'One question' : `${n} questions`}, ${time[0].toLowerCase()}${time.slice(1)}` }`.
- `plannedCounts(plan, uris, config)`: each idea stands in as its uri or
  `at://planned/${encodeURIComponent(id)}`; returns
  `{ [planId]: write.trackers.length }` from `checkinWrites`.

### 2.28 `firstRunIdeas.js`

`IDEAS` (15, in this order), each `{ key, label, prompt?, note?, slot, sensitive?, preset }`
then mapped to `{ ...x, id: `idea:${key}`, asked: asked(preset) }` where
`asked(p) = !!p && !p.connection && p.substrate !== 'project'`:

| key | label | prompt | slot | sensitive | preset |
|---|---|---|---|---|---|
| `running` | Running | How far did you run? | evening | | number value, `name: 'Running'`, unit km, scale 1, color brick, presets `[{ id: 'easy', label: '5 km', value: 50, op: 'set' }, { id: 'long', label: '10 km', value: 100, op: 'set' }]` (STORED scaled values: draftFromPreset deserializes them at scale 1) |
| `water` | Water | How many glasses of water today? | evening | | `{ ...PRESETS['gen-water'], name: 'Water', color: 'slate', icon: undefined }` |
| `mood` | Mood | How was today, overall? | evening | `mood` | number rating, color plum, rating `{ min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] }` |
| `reading` | Reading | How long did you read today? | evening | | time, color mustard, categories `['Fiction', 'Non-fiction']` |
| `sleep` | Sleep | How long did you sleep? | morning | | `{ ...PRESETS['gen-sleep'], name: 'Sleep', color: 'slate', icon: undefined }` |
| `meditation` | Meditation | Did you meditate today? | morning | | `{ ...PRESETS['gen-meditate'], name: 'Meditation', color: 'moss', icon: undefined }` |
| `workouts` | Workouts | Did you train today? | evening | | dataset, color kraft, fields `exercise` text required, `sets` number scale 0, `reps` number scale 0, `weight` number unit kg scale 1; rollups `[{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight' }]` |
| `steps` | Steps | How many steps today? | evening | | `{ ...PRESETS['gen-steps'], name: 'Steps', color: 'brick', icon: undefined }` |
| `weight` | Weight | What did you weigh this morning? | morning | `weight` | number value, unit kg, scale 1 (no color) |
| `journal` | Journal | Anything to write down today? | evening | | list composer, color kraft |
| `stretching` | Stretching | Did you stretch today? | evening | | number toggle, color moss, goal `{ type: 'streak', frequency: 'daily' }` |
| `gardening` | Gardening | Anything from the garden today? | evening | | list note, color moss |
| `guitar` | Guitar practice | How long did you play today? | evening | | time, color plum, categories `[]` |
| `coffee` | Coffee | How many cups of coffee today? | evening | | `{ ...PRESETS['coffee-cups'], name: 'Coffee', color: 'kraft', icon: undefined }` |
| `bluesky` | Bluesky posts | (none) | evening | | number value, unit posts, color slate, connection `{ collection: 'app.bsky.feed.post', metric: 'count' }`; `note: 'counts itself'`; `asked: false` |

(`icon: undefined` overrides the catalogue's emoji: the idea's tracker
carries no icon.) The seeded fields of every idea are in section 5.13.

- `COVERED = { 'gen-water', 'gen-sleep', 'gen-mood', 'gen-meditate', 'gen-steps', 'coffee-cups' }`.
- `presetIdea(p)` = `{ id: `preset:${p.id}`, label: p.name, note: p.connection ? 'counts itself' : undefined, preset: { ...p, icon: undefined }, slot: 'evening', asked: asked(p) }`.
- `ideaGroups()`: `seen = COVERED`; per persona in `PERSONAS` order, its
  preset ids not seen and existing → ideas (marking seen); non-empty groups
  → `{ id: persona.id, label: persona.label, ideas }`. Output in section 5.13.
- `customName(text)`: trim, collapse whitespace, first 64 CODE POINTS,
  first UTF-16 unit upper-cased.
- `customIdea(text)`: no name → null; `{ id: `custom:${label.toLowerCase()}`, label, slot: 'evening', custom: true, asked: true, preset: { substrate: 'number', inputMethod: 'toggle', name: label } }`.
- `findIdea(text, index)`: `key = customName(text).toLowerCase()`; blank or
  no index → null; the first idea (Map order) whose label, trimmed and
  whitespace-collapsed, lower-cased, equals `key`.
- `ideaIndex(extra = [])`: Map of `IDEAS` by id, then `ideaGroups()` ideas,
  then `extra`, first wins.

### 2.29 `firstRunProfile.js`

- `isRecordNotFound(e)`: `e.code === 'RecordNotFound' || e.error === 'RecordNotFound' || e.status === 404 || /could not locate record/i.test(e.message)`.
- `probeBskyProfile(agent, did)` (Net; never throws): no `getRecord` or no
  did → `{ status: 'failed', record: null }`; `getRecord({ repo: did, collection: 'app.bsky.actor.profile', rkey: 'self' })`;
  `record = res?.data?.value || null` → `found` or `absent`; error →
  `isRecordNotFound ? 'absent' : 'failed'`. Swift: over 03's repo client
  (`XRPCError` with `code == "RecordNotFound"`, HTTP 404 or the words
  "could not locate record" → absent; any transport error or 5xx → failed).
- `inviterName(ref, profile)`: `profile.displayName` → it; `profile.handle` →
  `@${handle without a leading @}`; `r = String(ref?.ref || '').trim()`; `r`
  not starting `did:` → `@${r without @}`; else null.
- `inviterHandle(ref, profile)`: the handle forms only.
- `profileWrite(mode, draft = {}, typed = {})`: `sync` →
  `{ displayName: '', description: '' }`; `import` →
  `{ displayName: draft.displayName || '', description: draft.description || '' }`;
  else (`fresh`) → `{ displayName: typed.name ? draft.displayName || '' : '', description: typed.bio ? draft.description || '' : '' }`
  (both keys always present; an untyped field is `''`; the JS doc: "an
  untouched field keeps following Bluesky").

### 2.30 `onboarding.js`

- `needsOnboarding(state, sync)`: false unless `state.status === 'ready'`,
  `state.loadedAt` truthy, and `sync?.online !== false`; then
  `looksFirstRun(state)`.
- `looksFirstRun(state)`: false for no state, an `onboardedAt` preference,
  any tracker or any folder; else true.
- `has(set, id)`: a Set's `has`, else an array's `includes`.
- `buildGroups(selectedIds, essentials)`: `chosen = [ESSENTIALS if essentials, ...PERSONAS in CATALOGUE order filtered by selectedIds]`;
  each preset id assigned to the first chooser that suggests it; empty
  groups dropped; `[{ persona, presets }]`. Vectors in section 5.13.
- `groupPresetIds(groups)` = flat preset ids in order.
- `defaultFolderIds(groups)` = Set of persona ids with `presets.length >= 2`.
- `folderDefsFor(groups, folders, enabled)`: groups kept as folders →
  `{ name: persona.label, ids: enabled preset ids in order }` with `ids.length >= 2`
  (no icon).
- `seedItemsFor(groups, enabled, { now })`: enabled presets once, in order:
  `{ items: [{ id: p.id, substrate: p.substrate, fields: presetFields(p, { now }) }], picked: [p] }`.

(Two different `seedItemsFor` exist, in `firstRun.js` and `onboarding.js`;
Swift: `FirstRun.seedItems` and `Onboarding.seedItems`.)

### 2.31 `youSettings.js` and `youNotifications.js`

Helpers: `pad`, `validDate`, `dayKeyOf(d)` (local), `plural(n, one, many = one + 's')` (raw n).

#### 2.31.1 Row values and choices (verbatim strings)

| Export | Exact behaviour |
|---|---|
| `checkinsWord(count, known = true)` | `!known` → `''`; `n = max(0, Number(count) \|\| 0)`; `n ? String(n) : 'None'` |
| `defaultVisibilityOf(preferences)` | `defaultVisibility === 'public' ? 'public' : 'unlisted'` |
| `visibilityWord(v)` | `VISIBILITY[public ? 'public' : 'unlisted'].title` |
| `visibilityChoices()` | `['public', 'unlisted'].map(v => ({ value: v, title, description, badge: v === 'unlisted' ? 'Default' : undefined }))` |
| `engagementOf(preferences)` | `defaultEngagement` when it is an `ENGAGEMENT_OPTIONS` value, else `'everyone'` |
| `engagementWord(mode)` | `engagementLabel(mode)` (03: Everyone, Followers, People you follow, Mutuals, No one; unknown → Everyone) |
| `engagementChoices()` | each option `{ value, title: label, description: lines[value] \|\| help }`, lines: everyone `Anyone can like and reply.`, followers `Only people who follow you.`, following `Only people you follow.`, mutuals `Only people you follow who follow you back.`, nobody `No new likes or replies.` |
| `ENGAGEMENT_SCOPE` | `'For new trackers'` |
| `ENGAGEMENT_SHEET_WORDS` | `'New trackers start with this. Each tracker can change it in its own settings.'` |
| `engagementAppliedWords(mode, n)` (new) | the toast after "Use it for all", one sentence per mode: `c = max(0, floor(Number(n) \|\| 0))`; `all = c === 1 ? 'your tracker' : `all ${c} trackers``; `nobody` → `No one can like or reply on ${c === 1 ? 'your tracker' : `any of your ${c} trackers`} now.`; else `${who} can like and reply on ${all} now.` with `who` everyone `Anyone`, followers `Only people who follow you`, following `Only people you follow`, mutuals `Only people you follow who follow you back`, any other mode `Anyone` |
| `showStreakOf(p)` | `p?.showStreak === true` |
| `onOffWord(on)` | `on ? 'On' : 'Off'` |
| `STREAK_HONESTY` | `'Check-in records stay public.'` |
| `STREAK_HONESTY_FULL` | `'Check-in records are public, so anyone can still work out your streak.'` |
| `streakChoices()` | `[{ value: 'on', title: 'On', description: 'Your check-in streak shows on your profile in this app.' }, { value: 'off', title: 'Off', description: 'This app keeps it off your profile.' }]` |
| `THEME_WORDS` / `themeWord(c)` | `{ system: 'System', light: 'Light', dark: 'Dark' }`; unknown → `'System'` |
| `themeChoices()` | system `Follows this device’s light or dark setting.` (U+2019), light `Always light.`, dark `Always dark.` |
| `shortcutChoices()` | on `Space starts a check-in on Home, N makes a tracker, / searches, and a check-in answers to 1 to 5, N and L.`; off `No single-key shortcuts. Tab and Enter still reach everything.` |
| `autoShareChoices()` | on (`On`) `Trackers set to post to Bluesky do, on your own account.`; off (title `Paused`) `Nothing posts, whatever each tracker is set to.` |
| `notificationsWord(unread)` | `n ? `${n} new` : ''` |
| `blockedWord(count)` | `n ? String(n) : 'None'` |

iOS note: `shortcutChoices` describes web keyboard shortcuts; on iPad with a
hardware keyboard the same keys apply (10/11 specs); keep the strings.

#### 2.31.2 Pause

```
dayAfterKey(now, n = 1) = invalid → '' ; dayKeyOf(new Date(y, m, d + n))
startOfDayKey(key) = /^(\d{4})-(\d{2})-(\d{2})$/ → d = new Date(Y, M - 1, D); round trip (month and date) → d else null
longDay(d, now, locale) = invalid → ''; toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long', +year when not now's year })
shortDay(d, now, locale) = same with weekday/month 'short'
pauseOf(checkinsValue, now): t = Date.parse(pausedUntil || ''); !finite || invalid now || t <= now → { paused: false, until: null }; else { paused: true, until: new Date(t) }
pauseWord(pause, now, locale): !paused || invalid until → 'Off'
   dayKeyOf(until) === dayAfterKey(now, 1) && until is local midnight (hours and minutes 0) → 'Until tomorrow'
   → `Until ${shortDay(until, now, locale)}`
pauseChoices(now, locale): at(n) = { day: dayAfterKey(now, n), description: `Back on ${longDay(startOfDayKey(day), now, locale)}` }
   [{ value: 'tomorrow', title: 'Tomorrow', ...at(1) }, { value: 'week', title: 'A week from now', ...at(7) },
    { value: 'fortnight', title: 'Two weeks from now', ...at(14) }, { value: 'pick', title: 'A day you pick', day: '', description: 'Check-ins come back that day.' }]
pauseEnd(choice, pickedDay, now, locale):
   opt unknown → { error: 'Choose how long.' }; day = pick ? pickedDay : opt.day; d = startOfDayKey(day); none → { error: 'Pick a day.' }
   day < dayAfterKey(now, 1) → { error: 'Pick a day after today.' }; day > dayAfterKey(now, 366) → { error: 'Pick a day within a year.' }
   → { until: d, words: longDay(d, now, locale) }
```

The pause end is LOCAL midnight of that day (`until.toISOString()` is what
the store writes). en-GB vectors in section 5.14.

#### 2.31.3 Level card, streak note, badges, XP

```
yourStreak(checkinsValue, records = [], now, deviceFor = () => null):
  invalid now → null; for c of checkins with isValidCheckinId(c.id) (04):
    st = checkinStreak(c, records, now, { device: deviceFor(c.id) || undefined, pausedUntil, pauses }) (exceptions skipped)
    st.length > 0 && (none || longer) → best = { length, unit: st.unit === 'week' ? 'week' : 'day' }
  → best (null when none)
streakNote(st): n = Number(st?.length); !finite || n <= 0 → ''; `${st.unit === 'week' ? plural(n, 'week') : plural(n, 'day')} checked in`
levelCardProps(leveling):
  level = max(1, Number(leveling?.level) || 1); w = levelWords({ level, title, progress }) (04 levelText); has = w.span > 0
  { level, title: title || '', xpToNext: has ? w.left : null, nextLevel: level + 1, progress: has ? w.into / w.span : 0,
    label: `Level ${level}${title ? `, ${title}` : ''}.${has ? ` ${w.left.toLocaleString()} XP to ${level + 1}.` : ''}` }
  // since 80b1978: xpToNext is the NUMBER (the card prints it in the locale's digits; a formatted
  // "1,140" once came back as "NaN XP to 18"), and the label is the card's words in the order it
  // prints them, "Level 9, Committed. 340 XP to 10." (WCAG 2.5.3), the XP in the same digits
nextTitle(level): l = max(1, Number(level) || 1); t = TITLES.find(x => x.minLevel > l); t ? { title: t.name, level: t.minLevel } : null
levelNote(leveling): xp = max(0, Number(xp) || 0); [`${xp.toLocaleString()} XP in all`, next ? `${next.title} at level ${next.level}` : ''].filter(Boolean).join(' · ')
```

`TITLES` (04): Sprout 1, Habitual 3, Committed 6, Dedicated 10, Relentless 15,
Unstoppable 20, Legendary 30. `toLocaleString()` with grouping (`'4,160'`).
Swift: `LevelCardModel` (00 §5's name) carries `xpToNext: Int?`, which is
what 10's `LevelCard(xpToNext: Int?)` already takes; only `label` holds the
grouped digits (`JSFormat.formatNum` with the device locale).

`LOOK` (verbatim; icons are DesignSystem names, colours label ids):

| id | icon | color | name | how |
|---|---|---|---|---|
| firstSteps | garden | moss | First steps | Log your first entry. |
| onFire | run | brick | On fire | Keep a tracker’s streak for 7 days. |
| unstoppable | star | plum | Unstoppable | Keep a tracker’s streak for 30 days. |
| centurion | count | slate | Centurion | Log 100 entries. |
| collector | form | kraft | Collector | Keep 5 trackers. |
| finisher | flag | mustard | Finisher | Finish a step of a project. |
| dedicated | calendar | slate | Dedicated | Log something on 30 different days. |
| competitor | trophy | mustard | Competitor | Join a challenge. |
| connected | people | moss | Connected | Follow 5 people. |
| analyst | amount | plum | Analyst | Make a board of your own. |
| recruiter | invite | brick | Recruiter | Bring one friend to the app. |
| evangelist | share | kraft | Evangelist | Bring 3 friends to the app. |
| ambassador | globe | plum | Ambassador | Bring 10 friends to the app. |

(`tracker’s` with U+2019.)

- `badgeLook(id)`: LOOK → `{ id, ...look }`; else
  `{ id, icon: 'star', color: 'grey', name: badge?.name || 'A badge', how: badge?.desc ? `${desc}.` : '' }`.
- `badgeGallery(earnedIds = [], equipped = '')`: in `BADGES` order (04:
  firstSteps, onFire, unstoppable, centurion, collector, finisher, dedicated,
  competitor, connected, analyst, recruiter, evangelist, ambassador) split
  into `earned`/`locked` looks; `wearing = equipped && earned ? look : null`;
  `lost = equipped && !earned ? look : null`.
- `stackOrder(earned = [], wearing = null)`: ids; the worn one first when held.
- `badgesWord(n)`: `c ? plural(c, 'badge') : 'No badges yet'`.

```
SOURCE_NOUNS = { entry: ['log', 'logs'], autoEntry: ['day logged for you', 'days logged for you'], activeDay: ['active day', 'active days'],
  milestone: ['step finished', 'steps finished'], tracker: ['tracker', 'trackers'], folder: ['folder', 'folders'],
  challengeCreated: ['challenge started', 'challenges started'], challengeJoined: ['challenge joined', 'challenges joined'],
  follow: ['person followed', 'people followed'], like: ['like given', 'likes given'], referral: ['friend brought in', 'friends brought in'] }
SOURCE_TITLES = { entry: 'Logging', autoEntry: 'From other apps', activeDay: 'Showing up', milestone: 'Projects', tracker: 'Trackers', folder: 'Folders',
  challengeCreated: 'Challenges you started', challengeJoined: 'Challenges you joined', follow: 'Following', like: 'Likes', referral: 'Invites' }
xpRows(sources = []): rows with count > 0 → [one, many] = SOURCE_NOUNS[key] || ['time', 'times']; each = XP[key] (04)
   { key, title: SOURCE_TITLES[key] || r.label || 'Other', detail: `${count.toLocaleString()} ${count === 1 ? one : many}${each ? ` × ${each} XP` : ''}`,
     xp: r.xp, xpText: `${Number(r.xp || 0).toLocaleString()} XP` }
   sorted by xp descending, then title localeCompare
xpRowsTotal(rows) = Σ Number(xp) || 0
xpDifferenceWords(counted, xp):                       // new: Achievements' note when the two totals differ
   here = max(0, Number(counted) || 0); total = max(0, Number(xp) || 0); here === total → ''
   start = `This device counts ${here.toLocaleString()} XP. Your total, ${total.toLocaleString()} XP, comes from the server`
   here > total → `${start}, which hasn’t counted your latest yet.`          // most often right after logging
   else         → `${start}, which also sees what other people’s records add.`   // invites (referral XP)
```

`counted` is this device's breakdown (`xpRowsTotal(xpRows(sources))`), `xp`
the AppView's total; Achievements asks only when the level came from the
AppView (`leveling.source === 'appview'`, 13's `LevelingModel`), else
shows nothing. U+2019 in `hasn’t`, `people’s`.

`×` is U+00D7. Vector: `{ key: 'entry', title: 'Logging', detail: '282 logs × 12 XP', xp: 3384, xpText: '3,384 XP' }`.

#### 2.31.4 Sign out, names, data

- `signOutWarning(pending)`: 0 → `''`; 1 →
  `'One change hasn’t synced yet. It stays on this device and syncs the next time you sign in here.'`;
  n → `${n} changes haven’t synced yet. They stay on this device and sync the next time you sign in here.`
- `hasDeviceCheckinSettings(device)`: `has(o)` = an object with some value
  that is truthy and (not an object, or an object with keys); for
  `device.checkins` or `device.later`.
- `SIGN_OUT_DEVICE_LINE` = `'This device forgets your check-in times and anything saved for later. Signing back in won’t bring them back.'`
- `signOutMessage(pending, hasDevice)` = the two joined by a space, each when it applies.
- `youName(profileValue, session)`: `dn = (profileValue.displayName || session.displayName || '').trim()`;
  `dn` → `{ name: dn, showHandle: !!handle }`; else
  `{ name: handle ? `@${handle}` : 'You', showHandle: false }`.
- `shortDid(did)`: UTF-16 length > 24 → `${first 16}…${last 6}`; else itself.
- `blockedAccountWords(did, p)`: `who = displayName || (handle ? `@${handle}` : shortDid(did))`;
  `own = did.split(':').pop() || ''`;
  `{ name: who, sub: displayName && handle ? `@${handle}` : undefined, who, initials: displayName || handle ? undefined : own.slice(0, 2).toUpperCase() || '?' }`.
- `YOUR_DATA_WORDS` = `'Your trackers and entries, check-ins, folders, challenges, boards, follows, likes, blocks, profile and settings as one file, saved to this device. Your replies aren’t in it yet. Your account keeps it all; this is a copy.'`
- Agent access (new since 80b1978; Settings' Agent access sheet,
  `screens/settings/AgentSheet.jsx`, section 2.34):
  `AGENT_ACCESS_WORDS` = `'Instructions for an AI agent, like Claude, to read your trackers and log to them in your own account. The app isn’t in between.'`
  (the sheet's description);
  `agentTrackersWords(n)`: `c = max(0, floor(Number(n) || 0))`; `!c` → `''`;
  1 → `'They name the one tracker you log by hand.'`; else
  `They name the ${c} trackers you log by hand.`;
  `agentSpaceWords(n)`: same `c`; `!c` → `''`; 1 →
  `'Your tracker in a space isn’t in them, because what an agent logs is public.'`;
  else `Your ${c} trackers in a space aren’t in them, because what an agent logs is public.`
  The sheet's reading is `[agentTrackersWords(loggableTrackers(ts).length), agentSpaceWords(spaceTrackersLeftOut(ts).length)].filter(Boolean).join(' ')`.
- `updateCheckWords(found)`: true →
  `'A new version is ready. It opens the next time you come back to the app.'`;
  false → `'You have the latest version.'`; else
  `'Couldn’t check for a new version. Try again later.'`. iOS: the App Store
  updates the app; the row can be dropped or show the version (open
  question 13).
- `engagementTargets(trackers = [], inSpace = () => false)` = trackers that
  are not in a space. The toast after stamping them is
  `engagementAppliedWords(mode, n)` (2.31.1).

#### 2.31.5 `youNotifications.js`

```
who(n, name) = trimmed name || (n.actor_handle ? `@${n.actor_handle}` : 'Someone')
notificationTitle(n, name = ''):
  challenge_invite → `${w} invited you to “${n.record?.name || 'a challenge'}”`        // U+201C U+201D
  challenge_join → `${w} joined your challenge`; follow → `${w} followed you`; like → `${w} liked your entry`
  comment → `${w} replied`; referral → `${w} joined through your invite`; else `${w} sent you a notification`
notificationQuote(n) = comment ? String(n.record?.text || '').replace(/\s+/g, ' ').trim() : ''
notificationMeta(n, isNew) = [isNew ? 'New' : '', clockFor(n)].filter(Boolean).join(' · ')     // clockFor: local HH:MM of the notification time (03/13)
actorInitials(n): h = String(n.actor_handle || '') without a leading '@' → h.slice(0, 2).toUpperCase(); else String(n.actor_did || '').split(':').pop().slice(0, 2).toUpperCase() || '?'
```

### 2.32 `landingSample.js` and `landingModel.js`

#### 2.32.1 The sample week (exact data)

```js
const W_WATER = [null, 8, 8, 6, 8, 7, 8, 7, 8, 7, 8, 6, 8, 7]          // by day offset (1 = yesterday ... 13)
const W_STRETCH = [null, 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1]
const W_MOOD = [null, 4, 4, 3, 2, 4, 3, 3, 4, 4, 2, 3, 4, 3]
const W_RUN = { 1: 6.1, 3: 8.0, 8: 5.2, 10: 8.4, 12: 6.0 }
const W_WEIGHT = [71.4, 71.5, 71.6, 71.6, 71.7, 71.9, 71.8, 72.0, 71.9, 72.1, 72.0, 72.2, 72.1, 72.3]   // offset 0 = today
const W_READING = { 1: 80, 3: 30, 4: 55, 6: 40, 7: 45, 9: 35, 10: 50, 12: 25, 13: 60 }                // minutes
const W_TODAY_READING = [[7.5, 25, 'Fiction'], [12.5, 41, 'Non-fiction']]                               // [hour, minutes, category]
const W_LIFTS = { 3: [['Squat', 5, 5, 80], ['Bench', 5, 5, 55]], 6: [['Squat', 5, 5, 77.5], ['Row', 3, 8, 60]], 10: [['Deadlift', 1, 5, 120]], 13: [['Squat', 5, 5, 75], ['Press', 3, 5, 40]] }
const W_NOTES = { 3: 'Garlic in, bed three. Mulched with the last of the straw.', 5: 'Lifted the last potatoes.', 10: 'Sowed winter lettuce under the cloche.' }
const W_STEPS = [['Demo', -97, true], ['Electrics', -76, true], ['Plumbing', -48, true], ['Cabinets in', -30, true], ['Worktop', -3, true],
                 ['Splashback', 9, false], ['Paint', 21, false], ['Flooring', 31, false], ['Snag list', 41, false]]   // [title, due offset, done]
const W_EVENING_DAYS = 23, W_MORNING_DAYS = 13
export const LANDING_WEEK_DID = 'did:plc:samplelanding'
export const LANDING_TIME = [20, 20]
```

Date helpers: `startOfDay` (local midnight), `addDays` (local
`setDate`), `atHour(day, hour)` = local midnight of `day` then
`setMilliseconds(Math.round(hour * 3600 * 1000))` (WALL-CLOCK hours: 21.05 is
21:03:00; 7.08 is 07:04:48; 20.98 is 20:58:48; 21.15 is 21:09:00).

`landingMoment(now)`: invalid `now` → the real clock; local midnight, back
to Sunday (`setDate(d - getDay())`), 20:20:00.000 local.

`buildLandingWeek(now)` (exact):

```
iso(d) = new Date(d).toISOString(); did; uriOf(collection, rkey) = `at://${did}/to.atpota.tracker.${collection}/${rkey}`
today = startOfDay(now); dayAt(offset) = addDays(today, -offset); created = addDays(today, -90); seq = 0
track(substrate, rkey, value) → { substrate, uri: uriOf(substrate, rkey), rkey, cid: null,
   value: { $type: `to.atpota.tracker.${substrate}`, visibility: 'public', ...value, createdAt: iso(created), updatedAt: iso(created) } }
entry(t, when, value): when <= now only → rkey = `week${pad4(++seq)}`
   { uri: uriOf('entry', rkey), rkey, value: { $type: 'to.atpota.tracker.entry', tracker: t.uri, visibility: t.value.visibility, createdAt: iso(when), ...value } }
   (seq advances ONLY for entries that land)
number(t, offset, hour, real) = entry(t, atHour(dayAt(offset), hour), { trackerKind: 'number', date: dayKey(dayAt(offset)), value: Math.round(real * 10 ** (scale || 0)) })
trackers, in this order (store order):
  water    number  name Water, prompt 'How many glasses of water today?', counter, unit glasses, scale 0, color slate,
           goal { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } }
  stretch  number  Stretch, 'Did you stretch today?', toggle, scale 0, moss, goal { type: 'streak', cadence: { frequency: 'daily' } }
  mood     number  Mood, 'How was today, overall?', rating, scale 0, rating { min 1, max 5, labels Awful Low Okay Good Great }, plum, visibility 'unlisted'
  run      number  Run, 'How far did you run?', value, km, scale 1, brick, presets [{ id: 'easy', label: '5 km', value: 50, op: 'set' }, { id: 'long', label: '10 km', value: 100, op: 'set' }]
           goal { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } }
  strength dataset Strength, 'Did you train today?', form, kraft, fields exercise(text, required) sets(number 0) reps(number 0) weight(number kg 1),
           rollups [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', unit: 'kg', scale: 0 }], goal { type: 'streak', basis: 'count', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }
  garden   list    Garden log, 'Anything from the garden today?', note, mustard
  meditate number  Meditate, 'Did you meditate this morning?', toggle, scale 0, moss, goal daily streak
  weight   number  Weight, 'What did you weigh this morning?', value, kg, scale 1 (no color)
  reading  time    Reading, 'How long did you read?', clock, categories [Fiction, Non-fiction], mustard
  kitchen  project Kitchen reno, kraft, startDate iso(today - 99), targetDate iso(today + 41),
           milestones W_STEPS → { id: `step${i + 1}`, title, order: i, weight: 1, dueDate: iso(atHour(today + rel, 12.5)), done ? { done: true, doneAt: same iso } : { done: false } }
for o = 13 down to 1:
  number(water, o, 21.0, W_WATER[o]); number(stretch, o, 21.02, ...); number(mood, o, 21.03, ...); run if W_RUN[o] at 21.04
  number(meditate, o, 7.2, 1); number(weight, o, 7.08, W_WEIGHT[o])
  lifts: each [exercise, sets, reps, kg] at atHour(dayAt(o), 21.05 + k * 0.01) → { trackerKind: 'dataset', date, fields: [{ key: 'exercise', text }, { key: 'sets', value }, { key: 'reps', value }, { key: 'weight', value: Math.round(kg * 10) }] }
  note at 21.1 → { trackerKind: 'list', date, value: 1, note }
  reading W_READING[o] → session(o, 22, minutes, o % 3 ? 'Fiction' : 'Non-fiction')
today: number(weight, 0, 7.08, W_WEIGHT[0]); number(meditate, 0, 7.2, 1)
   h = now.getHours() + now.getMinutes() / 60; glasses = max(0, min(5, floor((h - 8) / 2) + 1)); glasses > 0 → number(water, 0, 8 + (glasses - 1) * 2, glasses)
   W_TODAY_READING → session(0, hour, minutes, category)
session(offset, hour, mins, category): start = atHour(dayAt(offset), hour); end = start + mins min (ms)
   entry(reading, end, { trackerKind: 'time', date: dayKey(start), value: mins * 60, startedAt: iso(start), endedAt: iso(end), choice: category })
each tracker's list sorted by date then createdAt (string compares)
checkins = { uri: uriOf('checkins', 'self'), rkey: 'self', cid: null, value: { $type: 'to.atpota.tracker.checkins',
   checkins: [{ id: 'morning', name: 'Morning', trackers: [meditate, weight] uris, schedule: { kind: 'times', count: 1 } },
              { id: 'evening', name: 'Evening', trackers: [water, stretch, mood, run, strength, garden] uris, schedule: { kind: 'times', count: 1 } }],
   createdAt: iso(created), updatedAt: same } }
device = { morning: { times: ['07:00'], window: null, remind: false }, evening: { times: ['20:30'], window: null, remind: false } }
occurrence(id, offset, members, startHour, finishHour): finishedAt = atHour(day, finishHour); only when <= now
   answered = members with an entry that day, skipped = the rest; rkey = `${id}-${date}-1`
   { uri: uriOf('checkin', rkey), rkey, cid: null, value: { $type: 'to.atpota.tracker.checkin', checkin: id, date, n: 1, answered, skipped, startedAt: iso(atHour(day, startHour)), finishedAt: iso(finishedAt) } }
evening: o = 23 down to 1 at 20.98 → 21.15; morning: o = 13 down to 0 at 7.05 → 7.2
→ { did, trackers, entriesByTracker, checkins, checkinRecords, device, today: dayKey(now) }
```

`buildLandingWeek` is deterministic for a given `now` (bench: same JSON
twice). The Swift port lives in TrackerKit (`LandingSample`) and builds the
same JSON object graph; test with `JSONValue` equality against a JS-exported
fixture.

#### 2.32.2 `landingModel(now)` (recut as a board at P7.5, PR #162)

The landing explains the app by drawing the sample week through the
board's own tile model, nothing else: the check-in hero, the Mood card,
the week ledger and the landing's own day words are gone (at 80b1978 the
model was `{ moment, sample, hero, mood, tiles, ledger, challenge }` and
read `checkin.js` and `homeModel.js`; it now imports only `landingSample`
and `boardTiles`).

```
LANDING_TILES = ['Run', 'Water', 'Stretch', 'Mood', 'Reading', 'Kitchen reno', 'Weight', 'Garden log']
   // one of each way of keeping track: an amount, a count, a yes or no, a rating, a time, a project,
   // a measurement, a journal; on desktop the first four sit beside the headline and the challenge beside the last two
LANDING_CHALLENGE = { name: 'Autumn kilometres', meta: 'Public challenge · 13 days left', unit: 'km', color: 'brick',
  rows: [{ id: 'jb', rank: 1, name: 'Jonas Berg', initials: 'JB', value: '58.3', fraction: 1 },
         { id: 'mo', rank: 2, name: 'Mira Okafor', initials: 'MO', value: '52.0', fraction: 52 / 58.3 },
         { id: 'you', rank: 3, name: 'You', value: '47.6', fraction: 47.6 / 58.3, you: true }],
  line: '4.4 km to 2nd. Tonight’s run counts.' }
at = landingMoment(now); sample = buildLandingWeek(at)
ctx = { trackers: sample.trackers, entriesByTracker: sample.entriesByTracker }
tiles = LANDING_TILES.map(name => the first sample tracker with that name).filter(Boolean)
          .map(t => ({ tracker: t, model: shortMeta(tileModel(t, entriesByTracker[t.uri] || [], { now: at, ctx })) }))
   shortMeta(m) = m?.kind === 'trend' && !m.metaShort && / this month$/.test(m.meta || '') ? { ...m, metaShort: meta without ' this month' } : m
   // a trend's "−0.9 kg this month" wraps beside the name in a desktop tile a quarter of the landing's measure; the
   // figure alone fits (its chart's words still say "this month")
→ { moment: at, sample, tiles, challenge: LANDING_CHALLENGE }
```

No tile carries an `href` (nothing opens signed out); Mood is the one
tile off the profile (its `visibility` is `unlisted`), which the screen
marks. The headline beside the board (`'Check in once or twice a day.
Track anything.'`, the same words as `APP_TAGLINE`, 01's
`AppInfo.tagline`) and the rest of the page's words are the screen's
(11). Swift: `LandingModel.model(now:cal:) -> LandingScreen`, whose
`LandingScreen` now carries only `moment`, `sample` (`LandingWeek`),
`tiles` (each a tracker with its `TileModel`) and `challenge` (the
`hero`, `mood` and `ledger` members of the 80b1978 shape are removed).
Vectors in section 5.13.

### 2.33 `constants/onboardingPresets.js` (the full catalogue)

#### 2.33.1 Rules

- `PRESETS = Object.fromEntries(Object.entries(RAW_PRESETS).map(([id, p]) => [id, { id, color: PRESET_COLOR[id] || '', ...p }]))`
  (insertion order of `RAW_PRESETS`; `p` has no `color`, so the colour is
  always `PRESET_COLOR`'s). `getPreset(id) = PRESETS[id] || null`.
- `PRESET_COLOR`: for each group of `[...PERSONAS, ESSENTIALS]`, preset at
  index `i` gets `LABEL_IDS[i % 6]` (04: `['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft']`)
  unless already assigned (first persona wins). Presets no persona names
  (`engineer-focus`, `musician-minutes`) get `''` (no colour).
- Figures are REAL; `presetFields` scales them (section 2.2.12).
- Dataset/game `fields`/`roundFields`/`rollups` are already in the stored
  shape (`toDraftRoundFields` turns them into editor rows, `serializeFields`
  back; rating fields carry flat `min`/`max`).
- A dataset goal carries its own `scale` (the bound key's), consumed by
  `draftFromPreset` and never written.
- `getPersona(id)`, `PERSONAS` (15, in order), `ESSENTIALS`.
- `buildPresetFields(p)` is the legacy builder (reads the real clock for
  `connectedAt`, `startDate`, deadlines); the bench asserts
  `presetFields(p)` equals it modulo ids, `connectedAt`, `startDate`,
  `deadline`, a toggle's explicit `scale: 0` and a manual step's
  `done: false`. The app calls only `presetFields`. `buildPresetFields` is
  ported too (unit 2e's task names it), as
  `OnboardingPresets.buildPresetFields(_:now:newId:)`: `now` where the JS
  reads the clock, `newId` where it calls `generateRkey()`. It is the Swift
  side of that bench (`OnboardingPresetsTests` holds it to
  `preset-fields.json` and to the JS's own answers), and its goal builder
  `presetGoal(_:scale:now:)` is the one `Drafts` needs.

#### 2.33.2 Presets (all 70, in catalogue order)


| id | substrate | input | name | icon | color | unit / scale | config | goal (REAL figures) | blurb |
|---|---|---|---|---|---|---|---|---|---|
| `gen-water` | number | counter | Water | 💧 | plum | `glasses` |  | {"type":"streak","frequency":"daily","timesPerPeriod":8} | Tap a glass each time; aim for 8 a day |
| `gen-sleep` | number | value | Sleep | 😴 | kraft | `hrs` / scale 1 |  | {"type":"reach","aggregation":"mean","targetValue":8} | Hours of sleep a night |
| `gen-mood` | number | rating | Mood | 🙂 | plum |  | rating: {"min":1,"max":5,"labels":["awful","bad","ok","good","great"]} | {"type":"reach","aggregation":"mean","direction":"increase","targetValue":4} | Rate each day 1 to 5 |
| `gen-meditate` | number | toggle | Meditate | 🧘 | moss |  |  | {"type":"streak","frequency":"daily"} | A few mindful minutes daily |
| `gen-steps` | number | value | Steps | 👟 | plum | `steps` |  | {"type":"reach","aggregation":"mean","targetValue":8000} | Daily step count |
| `farmer-chores` | number | toggle | Morning livestock check | 🐄 | brick |  |  | {"type":"streak","frequency":"daily"} | Daily rounds done |
| `farmer-harvest` | number | value | Harvest 500 kg | 🧺 | slate | `kg` |  | {"type":"reach","aggregation":"sum","targetValue":500} | Weigh in each haul |
| `farmer-rain` | number | value | Rainfall | 🌧️ | mustard | `mm` |  |  | Log the gauge daily |
| `farmer-planting` | project |  | Spring planting | 🌱 | moss |  | milestones: ["Prep the soil","Order seed","Plant the field","First irrigation","First sprouts"] |  | Season kickoff checklist |
| `gardener-log` | list | composer | Garden log | 🌱 | brick |  | description: "What went in the ground, what came up, what the weather did." |  | A running record of the garden |
| `gardener-water` | number | toggle | Water the garden | 🚿 | slate |  |  | {"type":"streak","frequency":"daily"} | Keep the beds watered |
| `gardener-seedlings` | number | value | Plant 50 seedlings | 🌿 | mustard | `seedlings` |  | {"type":"reach","aggregation":"sum","targetValue":50} | Count as you go |
| `gardener-harvest` | number | value | Daily harvest | 🥕 | moss | `kg` / scale 1 |  |  | Weigh what you pick |
| `gardener-beds` | project |  | Build raised beds | 🪵 | plum |  | milestones: ["Design the layout","Buy lumber","Assemble frames","Fill with soil","Plant them out"] |  | One-time build |
| `writer-log` | list | composer | Writing log | 📓 | slate |  | description: "What you worked on, ideas, snags: a page per session." |  | Notes from every session |
| `writer-daily` | number | toggle | Write every day | ✍️ | brick |  |  | {"type":"streak","frequency":"daily"} | Don't break the chain |
| `writer-words` | number | value | Write 50,000 words | 📝 | moss | `words` |  | {"type":"reach","aggregation":"sum","targetValue":50000} | Novel-length goal |
| `writer-wpd` | number | value | Words per day | 📈 | mustard | `words` |  | {"type":"reach","aggregation":"mean","targetValue":1000} | Keep your pace up |
| `writer-draft` | project |  | Finish the first draft | 📖 | plum |  | milestones: ["Outline","Act I","Act II","Act III","Type \"The End\""] |  | Draft milestones |
| `artist-sketch` | number | toggle | Sketch daily | ✏️ | brick |  |  | {"type":"streak","frequency":"daily"} | A drawing a day |
| `artist-sketchbook` | number | value | Fill a sketchbook | 📓 | mustard | `pages` |  | {"type":"reach","aggregation":"sum","targetValue":100} | 100 pages to go |
| `artist-hours` | number | value | Studio hours | 🖌️ | slate | `hrs` / scale 1 |  | {"type":"reach","aggregation":"mean","targetValue":10} | Time at the easel |
| `artist-series` | project |  | Finish a series | 🖼️ | moss |  | milestones: ["Concept","Studies","Piece 1","Piece 2","Piece 3"] |  | A body of work |
| `engineer-log` | list | composer | Build log | 🛠️ | slate |  | description: "Decisions, progress, and dead ends: a running project journal." |  | A journal of the work |
| `engineer-ship` | number | toggle | Ship something | 🚀 | brick |  |  | {"type":"streak","frequency":"daily"} | Commit / push daily |
| `engineer-problems` | number | value | Solve 100 problems | 🧩 | moss | `problems` |  | {"type":"reach","aggregation":"sum","targetValue":100} | Practice reps |
| `engineer-focus` | number | value | Focus hours | 🎯 | (none) | `hrs` / scale 1 |  | {"type":"reach","aggregation":"mean","targetValue":4} | Deep-work time a day |
| `engineer-side` | project |  | Launch a side project | 💡 | plum |  | milestones: ["Idea","Scope the MVP","Build it","Ship v1","Tell people"] |  | 0 → launch |
| `parent-read` | number | toggle | Read to my kid | 📚 | brick |  |  | {"type":"streak","frequency":"daily"} | Bedtime story |
| `parent-dinner` | number | toggle | Family dinner | 🍽️ | slate |  |  | {"type":"streak","frequency":"daily"} | Eat together |
| `parent-outings` | number | value | 12 family outings | 🎡 | mustard | `outings` |  | {"type":"reach","aggregation":"sum","targetValue":12,"dueInDays":365} | One a month |
| `parent-party` | project |  | Plan a birthday party | 🎉 | plum |  | milestones: ["Guest list","Book the venue","Order the cake","Send invites","Decorate"] |  | Party planning |
| `athlete-workout` | number | toggle | Workout | 💪 | brick |  |  | {"type":"streak","frequency":"daily"} | Move your body |
| `athlete-run` | number | value | Run 100 km this month | 🏃 | mustard | `km` / scale 1 |  | {"type":"reach","aggregation":"sum","targetValue":100,"dueInDays":30} | Log every run |
| `athlete-strength` | dataset |  | Strength log | 🏋️ | moss |  | fields: [{"key":"exercise","label":"Exercise","type":"text","required":true},{"key":"sets","label":"Sets","type":"number","scale":0},{"key":"reps","label":"Reps","type":"number","scale":0},{"key":"weight","label":"Weight","type":"number","unit":"kg","scale":0}]; rollups: [{"key":"volume","label":"Volume","expr":"reps * weight"}] | {"type":"reach","basis":"rollup","key":"volume","aggregation":"sum","direction":"increase","targetValue":10000,"scale":0} | Log sets, reps & weight per lift |
| `athlete-rhr` | number | value | Resting heart rate | ❤️ | plum | `bpm` |  |  | Track recovery |
| `athlete-race` | project |  | Race training plan | 🏅 | brick |  | milestones: ["Base building","Build phase","Peak week","Taper","Race day"] |  | Peak for the day |
| `student-study` | number | toggle | Study session | 📖 | brick |  |  | {"type":"streak","frequency":"daily"} | Show up daily |
| `student-books` | number | value | Read 30 books this year | 📚 | mustard | `books` |  | {"type":"reach","aggregation":"sum","targetValue":30,"dueInDays":365} | Year-long goal |
| `student-hours` | number | value | Study hours per day | ⏱️ | slate | `hrs` / scale 1 |  | {"type":"reach","aggregation":"mean","targetValue":3} | Keep a steady pace |
| `student-paper` | project |  | Term paper | 🧾 | moss |  | milestones: ["Pick a topic","Research","Outline","Draft","Final edit"] |  | From topic to turn-in |
| `musician-practice` | number | toggle | Practice | 🎸 | brick |  |  | {"type":"streak","frequency":"daily"} | Daily reps |
| `musician-minutes` | number | value | Practice minutes | ⏲️ | (none) | `min` |  | {"type":"reach","aggregation":"mean","targetValue":30} | Minutes a day |
| `musician-songs` | number | value | Learn 12 songs | 🎵 | mustard | `songs` |  | {"type":"reach","aggregation":"sum","targetValue":12} | Grow your set |
| `musician-ep` | project |  | Record an EP | 🎚️ | moss |  | milestones: ["Write the songs","Demo","Track","Mix","Master"] |  | Studio to release |
| `cook-home` | number | toggle | Cook at home | 🍳 | brick |  |  | {"type":"streak","frequency":"daily"} | Skip the takeout |
| `cook-recipes` | number | value | Try 24 new recipes | 🥘 | slate | `recipes` |  | {"type":"reach","aggregation":"sum","targetValue":24,"dueInDays":365} | Two a month |
| `cook-grocery` | number | value | Weekly grocery spend | 🧾 | mustard | `$` / scale 2 |  |  | Watch the budget |
| `cook-preserve` | project |  | Preserve the harvest | 🫙 | moss |  | milestones: ["Plan","Buy jars","Can tomatoes","Make jam","Label & store"] |  | Put food up |
| `reader-daily` | number | toggle | Read 20 minutes | 📖 | brick |  |  | {"type":"streak","frequency":"daily"} | A little every day |
| `reader-books` | number | value | Read 24 books this year | 📚 | moss | `books` |  | {"type":"reach","aggregation":"sum","targetValue":24,"dueInDays":365} | Two a month |
| `reader-pages` | number | value | Pages per day | 📄 | kraft | `pages` |  | {"type":"reach","aggregation":"mean","targetValue":30} | Keep turning pages |
| `reader-shelf` | dataset |  | Bookshelf | 📚 | slate |  | fields: [{"key":"title","label":"Title","type":"text","required":true},{"key":"author","label":"Author","type":"text"},{"key":"status","label":"Status","type":"choice","vocabulary":["Reading","Finished","Did not finish","Want to read"]},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5},{"key":"pages","label":"Pages","type":"number","scale":0}] |  | Every book you read — author, rating & status |
| `reader-progress` | dataset |  | Reading progress | 🔖 | mustard |  | fields: [{"key":"book","label":"Book","type":"text","required":true},{"key":"page","label":"Current page","type":"number","scale":0},{"key":"total","label":"Total pages","type":"number","scale":0}]; rollups: [{"key":"percent","label":"% complete","expr":"page / total * 100"}] |  | Log where you are in each book (% done) |
| `reader-timer` | time |  | Reading time | ⏳ | plum |  | categories: ["Fiction","Non-fiction","Audiobook","Comics"] | {"type":"streak","frequency":"daily"} | Time spent reading, by kind |
| `film-log` | dataset |  | Films watched | 🎬 | brick |  | fields: [{"key":"title","label":"Title","type":"text","required":true},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5},{"key":"year","label":"Year","type":"number","scale":0},{"key":"format","label":"Watched on","type":"choice","vocabulary":["Cinema","Streaming","Blu-ray / DVD","TV"]}] |  | Log every film — rating & where you saw it |
| `film-count` | number | value | Watch 52 films this year | 🍿 | slate | `films` |  | {"type":"reach","aggregation":"sum","targetValue":52,"dueInDays":365} | One a week |
| `tv-log` | dataset |  | TV shows | 📺 | mustard |  | fields: [{"key":"title","label":"Show","type":"text","required":true},{"key":"status","label":"Status","type":"choice","vocabulary":["Watching","Finished","Dropped","Want to watch"]},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}] |  | What you’re watching — status & rating |
| `music-scrobbles` | number | value | Songs played | 🎵 | brick | `plays` | connection: {"collection":"fm.teal.alpha.feed.play","metric":"count","dateField":"playedTime"} |  | Auto-counts your teal.fm scrobbles each day |
| `music-artists` | number | value | Discover 100 new artists | 🎧 | slate | `artists` | connection: {"collection":"fm.teal.alpha.feed.play","metric":"distinct","field":"artistName","dateField":"playedTime"} | {"type":"reach","aggregation":"sum","targetValue":100} | Unique artists, tallied automatically via teal.fm |
| `music-albums` | dataset |  | Albums heard | 💿 | mustard |  | fields: [{"key":"album","label":"Album","type":"text","required":true},{"key":"artist","label":"Artist","type":"text"},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}] |  | Log the records you spin, front to back |
| `wine-journal` | dataset |  | Wine journal | 🍷 | brick |  | fields: [{"key":"wine","label":"Wine","type":"text","required":true},{"key":"kind","label":"Type","type":"choice","vocabulary":["Red","White","Rosé","Sparkling","Dessert","Fortified"]},{"key":"region","label":"Region","type":"text"},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}] |  | Bottles tasted — type, region & rating |
| `coffee-cups` | number | counter | Coffee | ☕ | slate | `cups` |  |  | Tap a cup each time |
| `coffee-log` | dataset |  | Coffee log | ☕ | mustard |  | fields: [{"key":"drink","label":"Drink","type":"choice","vocabulary":["Espresso","Latte","Cappuccino","Pour-over","Cold brew","Drip","Americano"]},{"key":"origin","label":"Beans / origin","type":"text"},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}] |  | What you brewed and how it tasted |
| `games-backlog` | dataset |  | Games played | 🎮 | brick |  | fields: [{"key":"title","label":"Title","type":"text","required":true},{"key":"platform","label":"Platform","type":"choice","vocabulary":["PC","PlayStation","Xbox","Switch","Mobile","Board game"]},{"key":"status","label":"Status","type":"choice","vocabulary":["Playing","Beaten","Completed","Dropped","Backlog"]},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}] |  | Your backlog — platform, status & rating |
| `games-score` | game |  | Game night scores | 🎲 | slate |  | format: versus; roundFields: [{"key":"score","label":"Score","type":"number","scale":0}]; scoring: {"key":"score","aggregation":"sum","direction":"high"}; resultMode: derived |  | Score board & card game nights |
| `games-playtime` | time |  | Play time | 🕹️ | mustard |  | categories: ["Solo","Co-op","Multiplayer"] |  | Time spent gaming, by mode |
| `athlete-timer` | time |  | Workout timer | ⏱️ | slate |  | categories: ["Strength","Cardio","Mobility","Sport"] | {"type":"streak","frequency":"daily"} | Clock each session by type |
| `musician-timer` | time |  | Practice timer | ⏱️ | slate |  | categories: ["Scales","Repertoire","Technique","Improv"] | {"type":"streak","frequency":"daily"} | Time your practice, by focus |
| `engineer-focus-timer` | time |  | Focus timer | ⏱️ | mustard |  | categories: ["Deep work","Meetings","Admin","Learning"] |  | Where your day actually goes |


Notes on the table: `input` blank means the preset omits `inputMethod` and the substrate default applies (time = `clock`, project = none). `(none)` colour means `PRESET_COLOR` assigns nothing (`color: ""`, the grey label). Goal figures are REAL (the catalogue value); `presetFields` scales them by the preset scale (or a dataset goal's own `scale`) and renames `frequency`/`timesPerPeriod` into a nested `cadence` (see 2.33.4). The Swift port ships this table as a JSON resource generated from the JS module (`OnboardingPresets.json`), not hand-typed.

#### 2.33.3 Personas (`PERSONAS`, 15 in order, then `ESSENTIALS`)

| id | label | emoji | blurb | presetIds |
|---|---|---|---|---|
| `athlete` | Athlete | 🏃 | Training, runs & recovery | `athlete-workout`, `athlete-timer`, `athlete-run`, `athlete-strength`, `athlete-rhr`, `gen-sleep`, `athlete-race` |
| `writer` | Writer | ✍️ | Daily words & drafts | `writer-daily`, `writer-log`, `writer-wpd`, `writer-words`, `writer-draft` |
| `artist` | Artist | 🎨 | Practice & finished work | `artist-sketch`, `artist-hours`, `artist-sketchbook`, `artist-series`, `gen-mood` |
| `engineer` | Engineer | 🛠️ | Shipping & deep work | `engineer-ship`, `engineer-log`, `engineer-focus-timer`, `engineer-problems`, `engineer-side` |
| `parent` | Parent | 👶 | Family rhythms | `parent-read`, `parent-dinner`, `parent-outings`, `gen-sleep`, `parent-party` |
| `student` | Student | 📚 | Study & coursework | `student-study`, `student-hours`, `student-books`, `student-paper`, `gen-sleep` |
| `gardener` | Gardener | 🪴 | Beds, seedlings & harvest | `gardener-log`, `gardener-water`, `gardener-seedlings`, `gardener-harvest`, `gardener-beds` |
| `farmer` | Farmer | 🌾 | Land, animals & seasons | `farmer-chores`, `farmer-harvest`, `farmer-rain`, `farmer-planting`, `gen-water` |
| `cook` | Cook / homesteader | 🍳 | Home cooking & putting food up | `cook-home`, `cook-recipes`, `cook-grocery`, `cook-preserve`, `gen-water` |
| `musician` | Musician | 🎸 | Practice & recording | `musician-practice`, `musician-timer`, `musician-songs`, `musician-ep` |
| `reader` | Reader | 📖 | Books, pages & progress | `reader-daily`, `reader-shelf`, `reader-progress`, `reader-books`, `reader-timer`, `reader-pages` |
| `cinephile` | Film buff | 🎬 | Movies, TV & watchlist | `film-log`, `film-count`, `tv-log`, `gen-mood` |
| `musiclover` | Music lover | 🎧 | Listening & discovery | `music-scrobbles`, `music-artists`, `music-albums`, `gen-mood` |
| `taster` | Food & drink | 🍷 | Wine, coffee & tasting notes | `wine-journal`, `coffee-cups`, `coffee-log` |
| `gamer` | Gamer | 🎮 | Play, scores & backlog | `games-backlog`, `games-score`, `games-playtime` |
| `essentials` | Essentials | ✨ | A simple starter set | `gen-water`, `gen-sleep`, `gen-mood`, `gen-meditate`, `gen-steps` |

`ESSENTIALS` is not part of `PERSONAS` (a separate export; `getPersona(id)` searches `PERSONAS` only and returns `null` for `"essentials"` or any unknown id; `getPreset(id)` returns the preset or `null` (and, being `PRESETS[id]`, whatever every object inherits for an id like `toString`, which Swift answers nil); despite the source comment "Freeze each preset", nothing calls `Object.freeze`, so the JS objects are mutable and only convention keeps them unchanged; Swift `let` values are immutable anyway). Shared presets (`gen-sleep`, `gen-mood`, `gen-water`) appear in several personas and dedupe in `onboarding.js#buildGroups` (section 2.30): Essentials first when on, then personas in catalogue order (never pick order), each preset assigned to the first chooser naming it, empty groups dropped. `PRESETS` entries are `{ id, color: PRESET_COLOR[id] || "", ...raw }` (a raw preset carrying its own `color` would win; none does).

#### 2.33.4 `presetFields(p)` output for every preset

Computed by the JS with `now = 2026-10-18T20:20 Europe/London` (affects only `connectedAt`, a project `startDate`, and deadlines). Format: `id [shape, glyphName]: fields JSON` (JSON key order is the JS insertion order and is part of the contract for the fixture test; Swift may compare as `JSONValue` equality instead). Editor-row ids are stripped.

```text
gen-water [ticks, water]: {"name":"Water","icon":"💧","color":"plum","inputMethod":"counter","scale":0,"unit":"glasses","goal":{"type":"streak","cadence":{"frequency":"daily","timesPerPeriod":8}}}
gen-sleep [bars, sleep]: {"name":"Sleep","icon":"😴","color":"kraft","inputMethod":"value","unit":"hrs","scale":1,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":80}}
gen-mood [steps, mood]: {"name":"Mood","icon":"🙂","color":"plum","inputMethod":"rating","scale":0,"rating":{"min":1,"max":5,"labels":["awful","bad","ok","good","great"]},"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":4}}
gen-meditate [yesno, meditate]: {"name":"Meditate","icon":"🧘","color":"moss","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
gen-steps [bars, run]: {"name":"Steps","icon":"👟","color":"plum","inputMethod":"value","unit":"steps","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":8000}}
farmer-chores [yesno, yesNo]: {"name":"Morning livestock check","icon":"🐄","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
farmer-harvest [bars, amount]: {"name":"Harvest 500 kg","icon":"🧺","color":"slate","inputMethod":"value","unit":"kg","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":500}}
farmer-rain [bars, amount]: {"name":"Rainfall","icon":"🌧️","color":"mustard","inputMethod":"value","unit":"mm","scale":0}
farmer-planting [project, garden]: {"name":"Spring planting","icon":"🌱","color":"moss","milestones":[{"title":"Prep the soil","order":0,"done":false},{"title":"Order seed","order":1,"done":false},{"title":"Plant the field","order":2,"done":false},{"title":"First irrigation","order":3,"done":false},{"title":"First sprouts","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
gardener-log [notes, garden]: {"name":"Garden log","description":"What went in the ground, what came up, what the weather did.","icon":"🌱","color":"brick","inputMethod":"composer"}
gardener-water [yesno, water]: {"name":"Water the garden","icon":"🚿","color":"slate","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
gardener-seedlings [bars, garden]: {"name":"Plant 50 seedlings","icon":"🌿","color":"mustard","inputMethod":"value","unit":"seedlings","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":50}}
gardener-harvest [bars, garden]: {"name":"Daily harvest","icon":"🥕","color":"moss","inputMethod":"value","unit":"kg","scale":1}
gardener-beds [project, project]: {"name":"Build raised beds","icon":"🪵","color":"plum","milestones":[{"title":"Design the layout","order":0,"done":false},{"title":"Buy lumber","order":1,"done":false},{"title":"Assemble frames","order":2,"done":false},{"title":"Fill with soil","order":3,"done":false},{"title":"Plant them out","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
writer-log [notes, notes]: {"name":"Writing log","description":"What you worked on, ideas, snags: a page per session.","icon":"📓","color":"slate","inputMethod":"composer"}
writer-daily [yesno, yesNo]: {"name":"Write every day","icon":"✍️","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
writer-words [bars, notes]: {"name":"Write 50,000 words","icon":"📝","color":"moss","inputMethod":"value","unit":"words","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":50000}}
writer-wpd [bars, amount]: {"name":"Words per day","icon":"📈","color":"mustard","inputMethod":"value","unit":"words","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":1000}}
writer-draft [project, book]: {"name":"Finish the first draft","icon":"📖","color":"plum","milestones":[{"title":"Outline","order":0,"done":false},{"title":"Act I","order":1,"done":false},{"title":"Act II","order":2,"done":false},{"title":"Act III","order":3,"done":false},{"title":"Type \"The End\"","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
artist-sketch [yesno, notes]: {"name":"Sketch daily","icon":"✏️","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
artist-sketchbook [bars, notes]: {"name":"Fill a sketchbook","icon":"📓","color":"mustard","inputMethod":"value","unit":"pages","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":100}}
artist-hours [bars, amount]: {"name":"Studio hours","icon":"🖌️","color":"slate","inputMethod":"value","unit":"hrs","scale":1,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":100}}
artist-series [project, project]: {"name":"Finish a series","icon":"🖼️","color":"moss","milestones":[{"title":"Concept","order":0,"done":false},{"title":"Studies","order":1,"done":false},{"title":"Piece 1","order":2,"done":false},{"title":"Piece 2","order":3,"done":false},{"title":"Piece 3","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
engineer-log [notes, project]: {"name":"Build log","description":"Decisions, progress, and dead ends: a running project journal.","icon":"🛠️","color":"slate","inputMethod":"composer"}
engineer-ship [yesno, yesNo]: {"name":"Ship something","icon":"🚀","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
engineer-problems [bars, amount]: {"name":"Solve 100 problems","icon":"🧩","color":"moss","inputMethod":"value","unit":"problems","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":100}}
engineer-focus [bars, amount]: {"name":"Focus hours","icon":"🎯","inputMethod":"value","unit":"hrs","scale":1,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":40}}
engineer-side [project, project]: {"name":"Launch a side project","icon":"💡","color":"plum","milestones":[{"title":"Idea","order":0,"done":false},{"title":"Scope the MVP","order":1,"done":false},{"title":"Build it","order":2,"done":false},{"title":"Ship v1","order":3,"done":false},{"title":"Tell people","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
parent-read [yesno, book]: {"name":"Read to my kid","icon":"📚","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
parent-dinner [yesno, yesNo]: {"name":"Family dinner","icon":"🍽️","color":"slate","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
parent-outings [bars, amount]: {"name":"12 family outings","icon":"🎡","color":"mustard","inputMethod":"value","unit":"outings","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":12,"deadline":"2027-10-18T19:20:00.000Z"}}
parent-party [project, project]: {"name":"Plan a birthday party","icon":"🎉","color":"plum","milestones":[{"title":"Guest list","order":0,"done":false},{"title":"Book the venue","order":1,"done":false},{"title":"Order the cake","order":2,"done":false},{"title":"Send invites","order":3,"done":false},{"title":"Decorate","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
athlete-workout [yesno, strength]: {"name":"Workout","icon":"💪","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
athlete-run [bars, run]: {"name":"Run 100 km this month","icon":"🏃","color":"mustard","inputMethod":"value","unit":"km","scale":1,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":1000,"deadline":"2026-11-17T19:20:00.000Z"}}
athlete-strength [rows, strength]: {"name":"Strength log","icon":"🏋️","color":"moss","inputMethod":"form","fields":[{"key":"exercise","label":"Exercise","type":"text","required":true},{"key":"sets","label":"Sets","type":"number","scale":0},{"key":"reps","label":"Reps","type":"number","scale":0},{"key":"weight","label":"Weight","type":"number","unit":"kg","scale":0}],"rollups":[{"key":"volume","expr":"reps * weight","label":"Volume"}],"goal":{"type":"reach","basis":"rollup","aggregation":"sum","direction":"increase","key":"volume","targetValue":10000}}
athlete-rhr [bars, amount]: {"name":"Resting heart rate","icon":"❤️","color":"plum","inputMethod":"value","unit":"bpm","scale":0}
athlete-race [project, trophy]: {"name":"Race training plan","icon":"🏅","color":"brick","milestones":[{"title":"Base building","order":0,"done":false},{"title":"Build phase","order":1,"done":false},{"title":"Peak week","order":2,"done":false},{"title":"Taper","order":3,"done":false},{"title":"Race day","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
student-study [yesno, book]: {"name":"Study session","icon":"📖","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
student-books [bars, book]: {"name":"Read 30 books this year","icon":"📚","color":"mustard","inputMethod":"value","unit":"books","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":30,"deadline":"2027-10-18T19:20:00.000Z"}}
student-hours [bars, time]: {"name":"Study hours per day","icon":"⏱️","color":"slate","inputMethod":"value","unit":"hrs","scale":1,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":30}}
student-paper [project, project]: {"name":"Term paper","icon":"🧾","color":"moss","milestones":[{"title":"Pick a topic","order":0,"done":false},{"title":"Research","order":1,"done":false},{"title":"Outline","order":2,"done":false},{"title":"Draft","order":3,"done":false},{"title":"Final edit","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
musician-practice [yesno, yesNo]: {"name":"Practice","icon":"🎸","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
musician-minutes [bars, amount]: {"name":"Practice minutes","icon":"⏲️","inputMethod":"value","unit":"min","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":30}}
musician-songs [bars, amount]: {"name":"Learn 12 songs","icon":"🎵","color":"mustard","inputMethod":"value","unit":"songs","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":12}}
musician-ep [project, project]: {"name":"Record an EP","icon":"🎚️","color":"moss","milestones":[{"title":"Write the songs","order":0,"done":false},{"title":"Demo","order":1,"done":false},{"title":"Track","order":2,"done":false},{"title":"Mix","order":3,"done":false},{"title":"Master","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
cook-home [yesno, yesNo]: {"name":"Cook at home","icon":"🍳","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
cook-recipes [bars, amount]: {"name":"Try 24 new recipes","icon":"🥘","color":"slate","inputMethod":"value","unit":"recipes","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":24,"deadline":"2027-10-18T19:20:00.000Z"}}
cook-grocery [bars, amount]: {"name":"Weekly grocery spend","icon":"🧾","color":"mustard","inputMethod":"value","unit":"$","scale":2}
cook-preserve [project, project]: {"name":"Preserve the harvest","icon":"🫙","color":"moss","milestones":[{"title":"Plan","order":0,"done":false},{"title":"Buy jars","order":1,"done":false},{"title":"Can tomatoes","order":2,"done":false},{"title":"Make jam","order":3,"done":false},{"title":"Label & store","order":4,"done":false}],"startDate":"2026-10-18T19:20:00.000Z"}
reader-daily [yesno, book]: {"name":"Read 20 minutes","icon":"📖","color":"brick","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
reader-books [bars, book]: {"name":"Read 24 books this year","icon":"📚","color":"moss","inputMethod":"value","unit":"books","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":24,"deadline":"2027-10-18T19:20:00.000Z"}}
reader-pages [bars, amount]: {"name":"Pages per day","icon":"📄","color":"kraft","inputMethod":"value","unit":"pages","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":30}}
reader-shelf [rows, book]: {"name":"Bookshelf","icon":"📚","color":"slate","inputMethod":"form","fields":[{"key":"title","label":"Title","type":"text","required":true},{"key":"author","label":"Author","type":"text"},{"key":"status","label":"Status","type":"choice","vocabulary":["Reading","Finished","Did not finish","Want to read"]},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5},{"key":"pages","label":"Pages","type":"number","scale":0}]}
reader-progress [rows, book]: {"name":"Reading progress","icon":"🔖","color":"mustard","inputMethod":"form","fields":[{"key":"book","label":"Book","type":"text","required":true},{"key":"page","label":"Current page","type":"number","scale":0},{"key":"total","label":"Total pages","type":"number","scale":0}],"rollups":[{"key":"percent","expr":"page / total * 100","label":"% complete"}]}
reader-timer [clips, book]: {"name":"Reading time","icon":"⏳","color":"plum","inputMethod":"clock","categories":["Fiction","Non-fiction","Audiobook","Comics"],"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
film-log [rows, form]: {"name":"Films watched","icon":"🎬","color":"brick","inputMethod":"form","fields":[{"key":"title","label":"Title","type":"text","required":true},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5},{"key":"year","label":"Year","type":"number","scale":0},{"key":"format","label":"Watched on","type":"choice","vocabulary":["Cinema","Streaming","Blu-ray / DVD","TV"]}]}
film-count [bars, amount]: {"name":"Watch 52 films this year","icon":"🍿","color":"slate","inputMethod":"value","unit":"films","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":52,"deadline":"2027-10-18T19:20:00.000Z"}}
tv-log [rows, form]: {"name":"TV shows","icon":"📺","color":"mustard","inputMethod":"form","fields":[{"key":"title","label":"Show","type":"text","required":true},{"key":"status","label":"Status","type":"choice","vocabulary":["Watching","Finished","Dropped","Want to watch"]},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}]}
music-scrobbles [bars, plug]: {"name":"Songs played","icon":"🎵","color":"brick","inputMethod":"value","connection":{"collection":"fm.teal.alpha.feed.play","metric":"count","dateField":"playedTime","connectedAt":"2026-10-18T19:20:00.000Z"},"unit":"plays","scale":0}
music-artists [bars, plug]: {"name":"Discover 100 new artists","icon":"🎧","color":"slate","inputMethod":"value","connection":{"collection":"fm.teal.alpha.feed.play","metric":"distinct","field":"artistName","dateField":"playedTime","connectedAt":"2026-10-18T19:20:00.000Z"},"unit":"artists","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":100}}
music-albums [rows, form]: {"name":"Albums heard","icon":"💿","color":"mustard","inputMethod":"form","fields":[{"key":"album","label":"Album","type":"text","required":true},{"key":"artist","label":"Artist","type":"text"},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}]}
wine-journal [rows, form]: {"name":"Wine journal","icon":"🍷","color":"brick","inputMethod":"form","fields":[{"key":"wine","label":"Wine","type":"text","required":true},{"key":"kind","label":"Type","type":"choice","vocabulary":["Red","White","Rosé","Sparkling","Dessert","Fortified"]},{"key":"region","label":"Region","type":"text"},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}]}
coffee-cups [ticks, count]: {"name":"Coffee","icon":"☕","color":"slate","inputMethod":"counter","scale":0,"unit":"cups"}
coffee-log [rows, form]: {"name":"Coffee log","icon":"☕","color":"mustard","inputMethod":"form","fields":[{"key":"drink","label":"Drink","type":"choice","vocabulary":["Espresso","Latte","Cappuccino","Pour-over","Cold brew","Drip","Americano"]},{"key":"origin","label":"Beans / origin","type":"text"},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}]}
games-backlog [rows, form]: {"name":"Games played","icon":"🎮","color":"brick","inputMethod":"form","fields":[{"key":"title","label":"Title","type":"text","required":true},{"key":"platform","label":"Platform","type":"choice","vocabulary":["PC","PlayStation","Xbox","Switch","Mobile","Board game"]},{"key":"status","label":"Status","type":"choice","vocabulary":["Playing","Beaten","Completed","Dropped","Backlog"]},{"key":"rating","label":"Rating","type":"rating","min":1,"max":5}]}
games-score [game, trophy]: {"name":"Game night scores","icon":"🎲","color":"slate","inputMethod":"scorecard","format":"versus","roundFields":[{"key":"score","label":"Score","type":"number","scale":0}],"scoring":{"key":"score","aggregation":"sum","direction":"high"},"resultMode":"derived"}
games-playtime [clips, time]: {"name":"Play time","icon":"🕹️","color":"mustard","inputMethod":"clock","categories":["Solo","Co-op","Multiplayer"]}
athlete-timer [clips, time]: {"name":"Workout timer","icon":"⏱️","color":"slate","inputMethod":"clock","categories":["Strength","Cardio","Mobility","Sport"],"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
musician-timer [clips, time]: {"name":"Practice timer","icon":"⏱️","color":"slate","inputMethod":"clock","categories":["Scales","Repertoire","Technique","Improv"],"goal":{"type":"streak","cadence":{"frequency":"daily"}}}
engineer-focus-timer [clips, time]: {"name":"Focus timer","icon":"⏱️","color":"mustard","inputMethod":"clock","categories":["Deep work","Meetings","Admin","Learning"]}
```

### 2.34 `agentInstructions.js`

Status (changed since 80b1978, when no screen imported it): Settings'
Agent access sheet (`screens/settings/AgentSheet.jsx`, data-map §6.12)
copies `buildAgentInstructions(ctx)` to the clipboard and downloads
`buildSkillFile(ctx)` as `SKILL.md`, with `ctx = { handle, did,
pdsEndpoint, trackers }` (the PDS resolved from the DID when the sheet
opens, best effort: `null` when it does not resolve in time, and the
document then says how to find it), and reads its count line from
`loggableTrackers`/`spaceTrackersLeftOut` through 2.31.4's
`agentTrackersWords`/`agentSpaceWords`. 13-screens-social-you ports the
sheet (`AgentInstructions.build(...)`).

- `LOGGABLE_SUBSTRATES = ['number', 'time', 'list', 'dataset']` (no `game`,
  no `project`).
- `loggable(t)` (private) = `LOGGABLE_SUBSTRATES.includes(substrateOf(t)) &&
  !t.value?.archivedAt && !t.value?.connection` (Swift: and not
  `Connections.logsItself`, 00 C-8); `inSpace(t)` (private) =
  `!!t.space || isSpaceUri(t.uri)` (01's `SpaceURI`).
- `loggableTrackers(trackers = [])` = `(trackers || []).filter(t =>
  loggable(t) && !inSpace(t))`. Never a tracker in a space (new since
  80b1978): the document's recipe writes public entries to the public repo,
  and a public record naming a space record's URI publishes the space (the
  leak rule); the document also calls every record world-readable.
  `substrateOf` reads `t.substrate ?? t.kind` (the in-memory field, never
  the URI). Different rule from `trackerPageLog.loggableTrackers` (section
  2.6): keep both, namespaced (`AgentInstructions.loggableTrackers`,
  `TrackerPageLog.loggableTrackers`).
- `spaceTrackersLeftOut(trackers = [])` (new) = `(trackers || []).filter(t =>
  loggable(t) && inSpace(t))`: the ones left out only for their space, so
  the sheet says they aren't named rather than dropping them silently (an
  archived or connected space tracker is left out anyway and is not
  counted).
- `valueGuidance(t)` (private), exact strings (backticks are literal
  Markdown backticks; `**` literal):

| Case | String |
|---|---|
| time, `categories` a non-empty array | ``append a session (TID rkey); `value` = the duration in **whole seconds** (scale 0), with `startedAt`/`endedAt` + optional `choice` (a category); see the time section`` |
| time, otherwise | same without `` + optional `choice` (a category)`` |
| list, `inputMethod === 'choice'` | ``append a page (TID rkey); `value` is always `1` — the payload is `note` / `choice` (+ up to 4 images); see the list section`` |
| list, otherwise | ``append a page (TID rkey); `value` is always `1` — the payload is `note` (+ optional `title`) (+ up to 4 images); see the list section`` |
| dataset | ``append a row (TID rkey); **omit `value`** — the data goes in `fields[]`; see the dataset section`` |
| number toggle | ``use `1` to mark done today, `0` to clear it`` |
| number counter | ``the day's count — a non-negative integer (e.g. 1, 2, 3…); `0` clears it (scale 0)`` |
| number rating | `` `a plain integer from ${r.min ?? 1} to ${r.max ?? 5} (rating)` `` |
| number other (value, absent, unknown), `scale > 0` | `` `scaled integer = round(value × ${10**scale}) (scale ${scale}${unit ? `, unit ${unit}` : ''}; e.g. 2.5${u} → ${Math.round(2.5 * 10**scale)})` `` |
| number other, scale 0 | `` `plain integer${unit ? ` in ${unit}` : ''} (e.g. 7${u} → 7)` `` |

  where `scale = v.scale || 0`, `u = v.unit ? ' ' + v.unit : ''`. These
  strings (unlike app copy) DO contain em dashes (U+2014) and `→` (U+2192),
  `×` (U+00D7), `…` (U+2026); the document is for an agent, not the UI, and
  the bench's no-em-dash rule does not cover it. Copy verbatim.
- `trackerRows(trackers)` (private): one line per loggable tracker,
  `` `| ${name} | ${substrateOf(t)} | ${inputMethodOf(t) || '—'} | \`${t.uri}\` | ${valueGuidance(t)} |` ``
  with `name = (t.value?.name || '(unnamed)').replace(/\|/g, '\\|')` (a
  literal backslash before each `|`); `inputMethodOf` is the stored
  `inputMethod ?? null`, so an absent one prints `—` (U+2014). Joined
  with `\n`. No tracker → the table body is the single row
  `| _(no manual trackers yet — create one in the app first)_ | | | | |`.
- `buildAgentInstructions(ctx = {})`: `handle = ctx.handle || 'your-handle'`,
  `did = ctx.did || 'did:plc:...'`, `pds = ctx.pdsEndpoint || null`,
  `entryCollection = TRACKER_COLLECTIONS.entry`. PDS line:
  `` - **PDS:** `${pds}` `` or, without one,
  ``- **PDS:** resolve it from the DID (the DID doc's `#atproto_pds` service, via the PLC directory or `.well-known/did.json`).``
  The body is one template literal (lines 109 to 419 of the 434-line file); its first line is
  ``# Working with my "tracker" data (`to.atpota.tracker.*`)`` (the quoted
  word is `NS.split('.').slice(-1)`, an array stringified, so `tracker`).
  Interpolations used: `NS` (`to.atpota.tracker`), `handle`, `did`,
  `pdsLine`, `rows`, `entryCollection`, `TRACKER_COLLECTIONS.number|time|list|dataset|project`.
  Every other character is literal, including two code samples whose JS
  source escapes `\`` and `\${...}`: the output contains plain backticks
  and the literal text `${trackerUri}|${date}` inside the JS sample. The
  text ends with
  ``The full record schemas live in the app's source under `lexicons/${NS}.*.json`.`` and a final `\n`.
- `buildSkillFile(ctx = {})` = front matter + body:

```
---
name: tracker-log
description: Read and log numbers, timed sessions, lists, and structured datasets stored in ${handle}'s AT Protocol repo as ${NS}.* records. Use when asked to log a habit, record a value, mark something done, log time spent, add a log entry, fill in a form/row, or check tracker progress.
---

```

  (`handle` defaults to `your-handle` here too; the lines are joined with
  `\n` and end with an empty line, so the body's `#` starts line 5.)

Swift (`Util/Agent/AgentInstructions.swift`): the template as one
`#"""…"""#` raw multi-line string with `\#(…)` interpolations (a raw string
keeps the backslashes and backticks without escaping; the JS sample's
`${trackerUri}` is literal text). Do not reflow it: the SHA-256 vectors in
section 5.16 pin every byte. The app target offers the result through a
`ShareLink` / `fileExporter` as `SKILL.md` (13); the PDS line uses
03's `DidResolver.resolvePdsEndpoint`. Pure, no clock.

### 2.35 `device.js`, `geom.js`, `haptics.js`, `mobileAutofocus.js` (app target or dropped)

- `isTouchDevice()` = `matchMedia('(pointer: coarse)').matches` (false
  without `window`). Gates `autoFocus` (Composer, InviteSheet, Challenge,
  GameFoot, GroupPage). iOS: every device is touch-first; the Swift views
  simply never pre-focus a text field on appear (use `@FocusState` only in
  response to a tap; on iPad with a hardware keyboard a `.defaultFocus` is
  acceptable). No TrackerKit API.
- `isWakeLockSupported()` = `'wakeLock' in navigator` (only `useWakeLock`,
  salvage). iOS: `UIApplication.shared.isIdleTimerDisabled` is always
  available; drop the gate.
- `prefersReducedMotion()` = `matchMedia('(prefers-reduced-motion: reduce)')`.
  iOS: `@Environment(\.accessibilityReduceMotion)` in views and
  `UIAccessibility.isReduceMotionEnabled` for imperative code (haptics,
  celebration bursts).
- `haptics.js`: `supported = typeof navigator.vibrate === 'function'` (never
  on iOS Safari), `enabled = true` (module state), `setHapticsEnabled(v)`:
  `enabled = v !== false` (so `undefined` and any non-false value enable);
  `isHapticsSupported()`; `haptic(kind = 'light')`: no-op when `!enabled`,
  unsupported, or reduced motion; else `navigator.vibrate(PATTERNS[kind] ??
  PATTERNS.light)` in a try/catch. `PATTERNS` (ms; an array alternates
  vibrate/pause), verbatim:

| Intent | Pattern | Use |
|---|---|---|
| `select` | `4` | tab switch, chip pick |
| `light` | `8` | a tap landed (log saved, like) |
| `medium` | `14` | a state flip (toggle done, drag pickup) |
| `heavy` | `20` | a drop / commit |
| `success` | `[10, 40, 14]` | goal met, milestone complete |
| `warning` | `[8, 30, 8]` | destructive reveal |
| `celebrate` | `[12, 30, 12, 30, 24]` | level up / streak burst |

  Callers today: `trackerStore.tapToggle` (`haptic(today >= 1 ? 'light' :
  'medium')`: completing is weightier than un-completing), `stepCounter`
  (`'light'`), `toggleMilestone` (`haptic(becomingDone ? 'medium' :
  'light')`), `likeSubject` (`'light'`), `Celebration.jsx` (`'celebrate'`),
  `PreferencesSync` (`setHapticsEnabled(p.haptics !== false)`), Settings
  (`isHapticsSupported` to show the row). `select`, `heavy`, `success`,
  `warning` have no caller today.

  iOS (`ios/Tracker/Platform/Haptics.swift`, 02-store's path): an enum
  `HapticIntent: String, CaseIterable { case select, light, medium, heavy,
  success, warning, celebrate }` mapped to SwiftUI `SensoryFeedback`
  (`.selection`, `.impact(weight: .light)`, `.impact(weight: .medium)`,
  `.impact(weight: .heavy)`, `.success`, `.warning`, and `.success` followed
  by `.impact(weight: .light)` after 0.06 s for `celebrate`), or
  `UIImpactFeedbackGenerator` / `UINotificationFeedbackGenerator` for
  imperative calls from the store's `haptic` closure (02). Gate: the
  synced `preferences.haptics` (absent = on, the JS `v !== false` rule) AND
  not Reduce Motion. `isHapticsSupported` is true on iPhone, false on iPad
  and Mac (`UIDevice.current.userInterfaceIdiom == .phone`; Settings hides
  the row elsewhere). TrackerKit keeps only `HapticIntent` (so the store can
  name intents on Linux) and a `HapticsGate.shouldFire(enabled:reduceMotion:)`
  pure helper.
- `mobileAutofocus.js#initMobileAutofocusGuard()` (a `MutationObserver`
  blurring any field that mounts focused on a coarse pointer, except
  `[data-tap-focus]`): a DOM workaround with no iOS counterpart. Dropped,
  and so are the two pure helpers it gained since 80b1978,
  `opensKeyboard(el)` and `autoFocusedField(node, active)` (DOM-shaped:
  tag, attributes, parents; `check-shell.mjs` runs them over fake
  elements). The rules they encode become a view convention (10/23), with
  native focus through `@FocusState`:
  1. **Nothing raises the keyboard on open.** A sheet, a page or a step
     that appears never focuses a text field by itself (no
     `.defaultFocus` or `.onAppear` focus on a text field; on iPad with a
     hardware keyboard a `.defaultFocus` is acceptable, as above).
  2. **Only a field that opens the keyboard counts.** The web blurs a
     text input, a textarea or an editable region; it leaves alone a
     radio, a checkbox, a button-like input, a range, a colour, a file, a
     hidden input and a time or date field (`time`, `date`,
     `datetime-local`, `month`, `week`), which opens a picker, not the
     keyboard: Add a time focuses the new time. On iOS a picker, a
     `DatePicker`, a toggle or a choice may take focus on appear (a
     sheet's first choice); a `TextField`/`TextEditor` may not.
  3. **A tap that brings a field into being focuses it**, so nobody taps
     twice: the note a press on Add a note opens, the name field of New
     board or Rename, the search Find people opens, the field of a
     condition Add a condition just made, and the field a tap on a big
     number opens to type it (AmountInput). The app sets the
     `@FocusState` in that tap's action.

### 2.36 `ownRecords.js` (new since 80b1978; exact)

An empty list proves nothing about an account the store never read: after
a failed first load (a new device, cleared storage) the store holds no
participation, no follow and no block, and a screen that took that as fact
would offer Join on a challenge you are in (Join rewrites your place in
it), Follow to someone you follow, or show someone you blocked in full.
`trackerPage.missingState`'s rule (2.5.8) applied to those lists:

```
ownRecordsState(store = {}, online = true):
   why = missingState(store, online)
   why === 'gone' → 'known'                                    // a load this session came back complete
   why === 'offline' && store.status === 'ready' && !store.settledAt → 'known'
                                                               // a snapshot painted offline, no load yet: all it has, and it stands (offline first)
   → why                                                       // 'wait', 'offline' or 'failed'
```

| State | Meaning |
|---|---|
| `known` | a load this session came back complete (`loadedAt`), or a snapshot this device painted while offline with no load yet |
| `wait` | still loading, or a snapshot whose load is on its way |
| `offline` | nothing to go on until the device is back online (a failed first load, or a partial load, while offline) |
| `failed` | the load came back with an error, or partial |

Only an absence needs this: a participation or a follow the store holds is
yours whatever the load did. A screen offers Join, Follow or "No
challenges yet" on an absence only once it is `known`. On the web
`hooks/useOwnRecords.js` reads it (`useOwnRecords()`, `ownRecordsNow()`),
and `ownBlockRead()` hands the block-exclusion reads `localOutgoing` only
when it is `known` (until then the AppView's rows of who you blocked count
too, so a failed first load never brings back someone you blocked; 03, 13).

Swift (`Util/Trackers/OwnRecords.swift`, 00's canonical file):

```swift
public enum OwnRecordsState: String, Sendable, CaseIterable { case known, wait, offline, failed }
public enum OwnRecords {
    public static func ownRecordsState(_ facts: LoadFacts, online: Bool) -> OwnRecordsState   // LoadFacts: 2.5.8
}
```

Vectors in section 5.18.

---

## 3. Swift mapping

### 3.1 Files

Paths are under `ios/Packages/TrackerKit/Sources/TrackerKit/` unless they
start with `ios/Tracker/` (the app target). 12-screens-trackers wrote the
same modules as `Trackers/X.swift`, `Forms/X.swift`, `Boards/X.swift` without
the `Util/` prefix; this table is the full path (04 puts every util under
`Util/`), with the same file and type names. One caseless `enum` per JS
module holds its functions as `static func` with the JS names (so a reviewer
can diff Swift against JS one function at a time); value types carry the
outputs.

| Path | Ports | Main types (namespace enum first) |
|---|---|---|
| `Util/Trackers/BoardGroups.swift` | `boardGroups.js`, `trackers.js` | `BoardGroups` (`checkinGroups`, `folderGroups`, `folderPickList`, `folderMembersToSave`, `moveMember(_:uri:dir:)`, `filterGroups`, `countTrackers`), `TrackerList` (`isSpaceDescriptor`, `trackerFolders`, `groupTracks`, `archivedTracks`, `matchesQuery`, `folderWords`), `BoardGroup`, `BoardGroupKind`, `BoardGroupState`, `TrackGroup`, `FolderWord` |
| `Util/Trackers/BoardTiles.swift` | `boardTiles.js` | `BoardTiles` (`boardWeek`, `tileModel`, `rowReading`), `TileModel`, `TileKind`, `TileChart`, `TileAction`, `TileCompact` |
| `Util/Trackers/TrackerPage.swift` | `trackerPage.js` | `TrackerPage` (every export), `VisibilityKind`, `VisibilityWords`, `AskedIn`, `ListWords`, `PageGoalScope`, `HeroModel`, `HeroProgress`, `MonthModel`, `StatRow`, `HistoryItem` (+ `at`), `PageFoot`, `FootAction`, `FootActionKind`, `LoadFacts`, `MissingState`, `RemoteReadFailure` (the last three new, 2.5.8) |
| `Util/Trackers/OwnRecords.swift` | `ownRecords.js` (new) | `OwnRecords.ownRecordsState(_:online:)`, `OwnRecordsState` (2.36) |
| `Util/Trackers/TrackerPageLog.swift` | `trackerPageLog.js` | `TrackerPageLog`, `LogKind`, `DayChoice`, `AmountPlan`, `AmountMode`, `AmountPick`, `NumberWrite` (04 has a `Readings.NumberWrite`; this one is `TrackerPageLog.Write`, see 3.3), `PresetWrite`, `SheetHeading`, `PrivacySentence` (04 `CheckinFlow` has one: reuse it, same `{ kind, text }`) |
| `Util/Trackers/TrackerGlyph.swift` | `trackerGlyph.js` | `TrackerGlyph` (`name(for:kind:)` = `glyphNameFor`, `emojiParts`, `glyphForEmoji`, `glyphForName`, `draftAsTracker`, `challengeAsTracker`; `colorIdOf` is `TrackerLabels.colorIdOf`, 00 §5), `GlyphName`, `GlyphSubject`; `NamePattern` (internal), the matcher of the ten name patterns |
| `Util/Trackers/OneTap.swift` | `oneTap.js` (+ 12's `TrackerListRow.sheetWord`) | `OneTap.action(for:entries:running:now:cal:healthDevice:)` → `OneTapAction?`, `OneTapKind`; `sheetWord`, `sheetAccessibilityLabel` |
| `Util/Trackers/Kept.swift` | `kept.js` | `Kept` (`paceFor`, `keptOnDate`, `keptOn`, `weekSummary`, `ledgerDays`, `ledgerRows`), `KeptCount`, `LedgerDay`, `LedgerRow`, `LedgerCell`, `LedgerMark` |
| `Util/Trackers/EntryActions.swift` | `entryActions.js` | `EntryActions`, `EditTarget`, `EditTargetKind`, `DeleteAction`, `EntryDeleteActions` (protocol) |
| `Util/Trackers/EntryGuardrails.swift` | `guardrails.js` | `EntryGuardrails` (`check`, `has`), `GuardrailResult`. NOT named `Guardrails`: the app target imports FoundationModels, whose `SystemLanguageModel.Guardrails` 22 uses unqualified |
| `Util/Trackers/QuickLog.swift` | `quicklog.js` | `QuickLog` (every export), `QuickLogMode`, `QuickLogState` (`items`, `removed`), `TapOption`, `TapOptions`; the items are 01's `QuickLogItem` |
| `Util/Trackers/FolderMembers.swift` | `folders.js` | `FolderMembers` (`isChallengeUri`, `seedMembers`, `folderCandidates`, `shownMembers`, `outsideMembers`, `setMember`, `moveMember(_:from:to:isShown:)`) |
| `Util/Trackers/PresetShape.swift` | `presetShape.js` | `PresetShape: String` enum + `PresetShapes.shape(of:)`, `shape(substrate:inputMethod:)` (the rule over the two strings it reads), `personaShape(_:lookup:)` |
| `Util/Forms/TrackerDraft.swift` | `trackerDraft.js` | `TrackerDraft` (struct), `DraftConfig`, `PresetRow`, `RatingDraft`, `MilestoneRow`, `DraftOption`, `DraftOptionGroup`, `Drafts` (every function), `DraftLimits` (the constants) |
| `Util/Forms/TrackerForm.swift` | `trackerForm.js` | `TrackerForm` (every export), `KindID`, `KindDef`, `NoteStyle`, `NumberInputDef`, `PrecisionOption`, `FormStep`, `StepDef`, `RemovedParts`, `DraftShape`, `PreviewModel` (`Card`, `Row`, `Tile`), `AutoPreviewTile`, `VisibilityChoice`, `Locks`, `ColumnKeys` |
| `Util/Forms/TrackerSettings.swift` | `trackerSettings.js` | `TrackerSettings` (every export, and `stableKey(_:absent:)`), `GoalMeasure` (with `GoalMeasure.Format`), `GoalPeriodSummary`, `GoalPeriodBar`, `CategoryRows`, `CategoryRow`, `ConfigLine` |
| `Util/Forms/Spec.swift` | `spec.js` | `Spec` (`serialize(_:substrateHint:cal:locale:)`, `serialize(value:substrate:cal:locale:)`, `items`, `parse(_:cal:)`, `verdict(_:errors:)`; 22 calls `Spec.parse`), `SpecItem`, `SpecParse` (`ok`, `errors`, `value`), `SpecValue`, `SpecConfig`, `SpecVerdict`; `CodeUnitPattern` (internal) |
| `Util/Home/HomeModel.swift` | `homeModel.js` | `HomeModel` (every export; a struct over `cal` and `locale`, the words that read neither static), `HomeCheckins`, `DescribedCheckin`, `CheckinHeroState`, `CatchUpCardModel` (00 §5), `LastNight`, `PendingTrackers`, `DayWords`, `SoFarRow`, `TodaySplit`, `NewWeekRow` (= `SoFarRow`), `WeekLedger`, `LedgerGroup`, `LedgerRowModel`, `LedgerCellModel`, `HomeCellKind`, `FriendToday`, `ChallengePick`; `homeCheckins`, `soFarToday`, `todayTrackers`, `newWeekReadings` and `trackerSubtitle` take `healthDevice:` last (00 C-8) |
| `Util/Home/HomeLetGo.swift` | `homeLetGo.js` | `HomeLetGo` (`letGoKey`, `withLetGo`, `laterWithLetGo`, `letGoContext`) |
| `Util/Boards/ChartModels.swift` (00 §5) | `charts.js` | `ChartModels` (every export), `ChartType`, `ChartPeriod`, `ChartAggregation`, `ChartStat` (typealiases of 01's `WidgetType`, `WidgetPeriod`, `WidgetAggregation`, `WidgetStat`), `CellRole`, `ProjectedSeries`, `StatFigure`, `WidgetShare`, `WidgetModel`, `WidgetBody` (enum with payloads), `WidgetSplit`, `ChartFormat`, `ChartChoice`, `WidgetOptions` |
| `Util/Boards/Dashboard.swift` | `dashboard.js` | `Dashboard` (every export), `BoardOption`, `ChartDraft`, `GoalRate`, `HeatmapColumns`, `HeatmapCell`, `WidgetTile`, `WidgetTileChart`, `SplitSegment`, `DeleteBoardWords` |
| `Util/Connections/Connection.swift` | `connection.js` | `Connections` (every export), `KnownSource`, `FilterOp` (01 may already own it as `ConnectionFilterOp`: reuse), `SamplePath`, `SyntheticEntry`, `PreviewSummary` |
| `Util/Connections/ConnectionForm.swift` | `connectionForm.js` (+ `ConnectionFields.jsx`'s `autoUnitHint`, `CONNECTION_HONESTY`) | `ConnectionForm` (every export), `ConnectionSource`, `SourceChoice`, `MetricOption`, `FieldChoice`, `ConnectionDraft`, `ConditionRow`, `ConditionPatch`, `ConnectionDraftChange`, `PreviewFacts`, `PreviewWords`, `ConnectOffer`, `SummaryRow` |
| `Util/Export/ExportData.swift` | `exportData.js` (not `downloadFile`) | `ExportData` (`trackerCsv`, `trackerCsvFile`, `trackerJsonFile`, `exportDocument`, `exportAllFile`; 00 §5), `ExportFile` (`name`, `mime`, `data`) |
| `Util/Emoji/EmojiSearch.swift` | `emojiSearch.js` | `EmojiSearch` (`search(_:limit:minScore:)`, `suggest(_:limit:)`; 12 calls `EmojiSearch.suggest(name, 7)`), `EmojiSearchResult` |
| `Util/Emoji/EmojiCatalog.swift` | `constants/emojis.js` | `EmojiCatalog` (`categories`, `all`, `suggested`, `isEmojiGlyph`), `EmojiCategory`, `EmojiEntry`; data in `Resources/emojis.json` |
| `Util/FirstRun/FirstRun.swift` | `firstRun.js` | `FirstRun` (every export), `CheckinTimeDef` (`CHECKIN_TIMES`), `CheckinPlan` (+ `health`, 25 §3.1), `PlannedCheckin`, `SeedItem`, `CheckinWrite`, `FirstCheckin`, `StartTimes` |
| `Util/FirstRun/FirstRunIdeas.swift` | `firstRunIdeas.js` | `FirstRunIdeas` (`IDEAS` as `ideas`, `ideaGroups`, `customName`, `customIdea`, `findIdea`, `ideaIndex`), `FirstRunIdea` (00 §5; `{ id, key?, label, note?, prompt?, slot: .morning or .evening, sensitive?, custom, asked, preset: OnboardingPreset }`), `IdeaGroup`, `IdeaIndex` (the JS `Map`: `values`, `[id]`, `has`) |
| `Util/FirstRun/FirstRunProfile.swift` | `firstRunProfile.js` (pure half) | `FirstRunProfile` (`isRecordNotFound`, `inviterName`, `inviterHandle`, `profileWrite`), `ProfileProbe` (`found`/`absent`/`failed`); `probeBskyProfile` lives in `Services/ProfileProbe.swift` as `ProfileProbe.probeBskyProfile(agent: (any RepoAgent)?, did: String?)` |
| `Util/FirstRun/Onboarding.swift` | `onboarding.js` | `Onboarding` (`needsOnboarding`, `looksFirstRun`, `buildGroups`, `groupPresetIds`, `defaultFolderIds`, `folderDefsFor`, `seedItemsFor`; 11 calls `Onboarding.needsOnboarding/looksFirstRun`), `SuggestionGroup`, `FolderDef` |
| `Model/OnboardingPresets.swift` | `constants/onboardingPresets.js` | `OnboardingPreset`, `Persona`, `OnboardingPresets` (`personas`, `essentials`, `all`, `order`, `presets`, `preset(_:)`, `persona(_:)`, `buildPresetFields(_:now:newId:)`); data in `Resources/onboarding-presets.json` |
| `Util/Landing/Landing.swift` | `landingModel.js`, `landingSample.js` | `LandingSample` (`weekDid`, `time`, `moment(_:)`, `buildWeek(_:)`), `LandingModel` (`tiles`, `challenge`, `model(now:)`), `LandingWeek`, `LandingScreen` |
| `Util/You/YouSettings.swift` | `youSettings.js` | `YouSettings` (all 55 exports; 13's name), `PauseChoice`, `PauseEnd`, `LevelCard`, `BadgeLook`, `BadgeGallery`, `XPRow`, `YouName`, `BlockedAccountWords` (`BackParent` is NOT in `youSettings.js`: it ports `hooks/useYouBack.js#backParent`, outside this scope, owned by 13; check-you tests both) |
| `Util/You/YouNotifications.swift` | `youNotifications.js` | `YouNotifications` (`title`, `quote`, `meta`, `actorInitials`) |
| `Util/Agent/AgentInstructions.swift` | `agentInstructions.js` | `AgentInstructions` (`loggableTrackers(_:healthDevice:)`, `spaceTrackersLeftOut(_:healthDevice:)`, `build(_:healthDevice:)`, `skillFile(_:healthDevice:)`; 13 calls `AgentInstructions.build`), `AgentContext` |
| `Services/ImageService.swift` | `images.js` network half | `ImageService` (`uploadEntryImages`, `uploadBlobImage`, `resolveImageUrl(did:image:)`; 12's name; 13 writes `Images.uploadBlobImage`, the same function), `EntryImageDraft`, `PreparedImage` (protocol the app's `ImagePrep` output satisfies), `maxEntryImages = 4` |
| `Util/Platform/HapticIntent.swift` | `haptics.js` names only | `HapticIntent`, `HapticsGate` |
| `ios/Tracker/Platform/ImagePrep.swift` | `images.js#prepareImage` | `ImagePrep.prepare(_:) async throws -> PreparedJPEG` (ImageIO; 23 sketches it) |
| `ios/Tracker/Platform/Haptics.swift` | `haptics.js` | `Haptics.fire(_ intent: HapticIntent)`, the `SensoryFeedback` mapping (02's path) |
| `ios/Tracker/Platform/DeviceTraits.swift` | `device.js`, `geom.js` | `DeviceTraits.reduceMotion`, `.isPhone` (no wake-lock gate) |
| (dropped) | `mobileAutofocus.js` (incl. `opensKeyboard`, `autoFocusedField`), `exportData.downloadFile` | a view convention (2.35); `fileExporter`/`ShareLink` |

Resources: `ios/Packages/TrackerKit/Sources/TrackerKit/Resources/emojis.json`
and `Resources/onboarding-presets.json`, declared in `Package.swift` as
`resources: [.process("Resources")]` and read through `Bundle.module`
(works on Linux with swift-corelibs-foundation). Both are generated from
the JS, never hand-typed (section 4, step 0).

Tests, under `Tests/TrackerKitTests/Util/`, each in the subfolder of its
source file (00 §4.6): `Trackers/{BoardGroupsTests, BoardTilesTests,
TrackerPageTests, OwnRecordsTests, TrackerPageLogTests, TrackerGlyphTests, OneTapTests,
KeptTests, EntryActionsTests, EntryGuardrailsTests, QuickLogTests,
FolderMembersTests, PresetShapeTests}.swift`, `Forms/{TrackerDraftTests,
TrackerFormTests, TrackerSettingsTests, SpecTests}.swift`,
`Home/{HomeModelTests, HomeLetGoTests}.swift`, `Boards/{ChartsTests,
DashboardTests}.swift`, `Connections/{ConnectionTests,
ConnectionFormTests}.swift`, `ExportDataTests.swift`, `EmojiSearchTests.swift`,
`FirstRun/{FirstRunTests, FirstRunIdeasTests, FirstRunProfileTests,
OnboardingTests, OnboardingPresetsTests}.swift`, `LandingTests.swift`,
`You/{YouSettingsTests, YouNotificationsTests}.swift`,
`AgentInstructionsTests.swift`, `Platform/HapticIntentTests.swift`; fixtures under `Tests/TrackerKitTests/Fixtures/`
(section 5.0). Swift Testing (`@Test`, `#expect`) or XCTest; every test sets
`JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)` and
`Locale(identifier: "en_US")` unless the vector names `UTC` or `en-GB`.

### 3.2 Conventions (in addition to 04 section 3.1)

- Value types, `Sendable`, `Hashable` where the views diff them. No global
  mutable state: the JS module state in `haptics.js` (`enabled`) and
  `images.js` (`pdsCache`) becomes an injected value (`HapticsGate`) and an
  actor-owned cache (`ImageService` is an `actor` holding `[String: URL?]`).
- Inputs are 01's envelopes and lenses: `TrackerRef` (`substrate`, `uri`,
  `rkey`, `space`, `value: TrackerValue`), `EntryRef`, `FolderRef`,
  `RecordRef<DashboardWidgetValue>`, `ChallengeValue`, `CheckinsValue`,
  `CheckinOccurrenceRef`. `entriesByTracker: [String: [EntryRef]]`.
- Every function that the JS gives `now = new Date()` takes
  `now: Date = Date()`; every function that reads local time also takes
  `calendar: JSCalendar = .current` (04). A function whose JS reads the real
  clock *inside* while also taking `now` (`trackerSettings.goalPeriods` via
  `analytics.buckets`, open question 5; `oneTap.oneTapFor` via
  `todayValueScaled`) takes `now` and uses it for both, which is identical
  whenever `now` is the real clock.
- Locale-dependent words (`toLocaleDateString`, `toLocaleString`) take
  `locale: Locale = .current` and go through 04's `DateWords` templates and
  `JSFormat.formatNum`.
- JS `undefined` (key absent) vs `null` (key present, null) matters in three
  places only, all record-shaped: `buildFields` output, `settingsPatch`
  (a removed key), `previewTracker`. They return `JSONObject` /
  `RecordPatch` (01), never a synthesized `Codable` struct. Everything else
  maps `undefined`/`null` to Swift `nil`.
- Copy strings are `static let` constants in the namespace enum, characters
  exactly as in the JS (U+2019, U+2013, U+2014 only where the JS has it,
  U+00D7, U+2026, U+201C/D, U+2212 minus in `−0.4 kg`).
- Sorting: `stableSorted(by:)` (01) everywhere the JS sorts; comparators that
  can meet `NaN`/`Infinity` follow fact 16.

### 3.3 Shared types and signatures

```swift
// Util/Forms/TrackerDraft.swift
public struct PresetRow: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String          // as typed
    public var value: String          // the REAL figure as typed ("2.5"); "" = blank
    public var op: PresetOp           // .set | .add (01 enum)
    public var note: String?          // nil = absent
}
public struct RatingDraft: Sendable, Hashable {
    public var min: Double?           // JS accepts numbers or numeric strings; Swift editors give numbers
    public var max: Double?
    public var labels: [String]?      // may hold "" placeholders
}
public struct MilestoneRow: Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var trackerUri: String?    // nil = manual step
    public var done: Bool?
    public var doneAt: String?
    public var order: Int?
}
public enum Polarity: String, Sendable, CaseIterable { case good, bad }

/// The editors' shapes (section 2.2.1). Every member optional: absent = JS key absent.
public struct DraftConfig: Sendable, Hashable {
    public var unit: String?
    public var scale: Int?                       // fact 3: truncated 0...6
    public var step: Double?                     // REAL step (counter)
    public var presets: [PresetRow]?
    public var rating: RatingDraft?
    public var polarity: Polarity?               // never stored
    public var categories: [String]?
    public var vocabulary: [String]?
    public var fields: [FieldDraftRow]?          // 04 Dataset
    public var rollups: [RollupDraftRow]?        // 04 Dataset (keeps unit/scale)
    public var format: GameFormat?               // 01 enums
    public var entryMode: GameEntryMode?
    public var roundFields: [FieldDraftRow]?     // 04 GamePresets.toDraftRoundFields
    public var scoring: ScoringRule?             // 01 lens
    public var resultMode: GameResultMode?
    public var milestones: [MilestoneRow]?
    public var targetDate: String?               // "YYYY-MM-DD"
    public var entry: EntryConfig?               // the stored guardrails a settings draft carries
}

public struct TrackerDraft: Sendable, Hashable {
    public var substrate: Substrate?
    public var inputMethod: InputMethod?
    public var presetId: String?
    public var name: String = ""
    public var description: String = ""
    public var prompt: String = ""
    public var icon: String = ""
    public var color: String = ""
    public var visibility: TrackerVisibility?    // nil = absent (D-6: createTracker stamps the default); 00 C-25
    public var engagement: String = ""           // "" = inherit
    public var space: String?                    // a space URI or nil
    public var config = DraftConfig()
    public var connection: ConnectionDraft?      // the connection editor's draft (ConnectionForm, 2i)
    public var connectionBackfill = false        // UI intent, never written
    public var goal: Goal?                       // 01 lens, STORED shape (scaled); keeps unknown keys
    public static let empty = TrackerDraft()     // EMPTY_DRAFT
}

public enum Drafts {
    public static func buildFields(_ d: TrackerDraft, now: Date, cal: JSCalendar, newId: () -> String) -> JSONObject
    public static func blocker(for d: TrackerDraft) -> String                // blockerFor
    public static func withDefaultGoal(_ d: TrackerDraft) -> TrackerDraft
    public static func preset(for substrate: Substrate?, _ input: InputMethod?) -> PresetTile?  // presetFor (01 PRESET_CATALOG row)
    public static func applyPreset(_ d: TrackerDraft, _ p: PresetTile) -> TrackerDraft
    public static func pickPreset(_ d: TrackerDraft, _ p: PresetTile) -> TrackerDraft     // == d when the same
    public static func withConnection(_ d: TrackerDraft) -> TrackerDraft
    public static func draftFromSpec(_ r: SpecParse?, newId: () -> String) -> TrackerDraft?
    public static func specReadBack(_ d: TrackerDraft, cal: JSCalendar, locale: Locale) -> [(key: String, value: String)]
    public static func draftFromPreset(_ p: OnboardingPreset?, now: Date, newId: () -> String) -> TrackerDraft?
    public static func presetFields(_ p: OnboardingPreset?, now: Date, cal: JSCalendar, newId: () -> String) -> JSONObject?
    public static func draftGoalPeriod(_ goal: Goal?) -> String?
    public static func previewPace(_ goal: Goal?, scale: Int = 0, unit: String = "", substrate: Substrate? = nil, locale: Locale) -> (pace: Double, label: String)?
    public static func summaryLine(_ d: TrackerDraft, substrateLabel: String = "", locale: Locale) -> String
    public static func previewReading(_ d: TrackerDraft, locale: Locale) -> String
    public static func namePlaceholder(_ s: Substrate?, _ m: InputMethod?) -> String
    // quick picks, ratings, steps, categories
    public static func emptyPreset(id: String) -> PresetRow
    public static func deserializePresets(_ p: [Preset]?, scale: Int = 0, newId: () -> String) -> [PresetRow]
    public static func serializePresets(_ rows: [PresetRow]?, scale: Int = 0, newId: () -> String) -> [JSONValue]?   // nil = absent
    // graphemesOf, clampText: JSText.graphemes(_:) -> [Substring], JSText.clampText(_:graphemes:bytes:) (00 §5)
    public static func cleanRating(_ r: RatingDraft?) -> JSONObject?                          // nil = absent
    public static func serializeMilestones(_ rows: [MilestoneRow], newId: () -> String) -> [JSONValue]
    public static func clampCategory(_ s: String) -> String
    public static func addCategory(_ list: [String]?, _ text: String) -> [String]?
    public static func cleanCategories(_ list: [String]?) -> [String]
    public static func cleanChoices(_ list: [String]?) -> [String] { cleanCategories(list) }
    public static let notePreset: PresetTile                                                   // NOTE_PRESET
    public static let optionGroups: [DraftOptionGroup]                                         // OPTION_GROUPS
    public static func option(forPreset id: String?) -> DraftOption?
}
public enum DraftLimits {
    public static let maxRatingLabels = 16, ratingLabelMaxGraphemes = 20, ratingLabelMaxBytes = 40
    public static let maxCategories = 64, categoryMaxChars = 40, categoryMaxBytes = 80
}
```

`TrackerDraft` is a plain value. The app's `@Observable` holder is
12-screens-trackers' `TrackerDraftModel` (`var draft: TrackerDraft`); 23's
`@Bindable var draft: TrackerDraft` sketch and 02's
`updateTracker(_:mutate: (inout TrackerDraft) -> Void)` both need renaming
(open question 14).

```swift
// Util/Forms/TrackerForm.swift
public enum KindID: String, Sendable, Hashable, Codable, CaseIterable {   // KINDS order, then AUTO_KIND, then the app's health (00 §3.14)
    case yesno, count, amount, rating, time, notes, form, project, game, auto, health
}
public enum NoteStyle: String, Sendable, CaseIterable { case note, composer, choice }
public enum FormStep: String, Sendable, CaseIterable { case kind, details, goal, who }   // STEPS; ONE_PAGE = "all"
public struct Locks: Sendable, Hashable {                 // locksFor: exactly the keys of section 2.3.17
    public var count: Int
    public var inputMethod: Bool, scale: Bool, ratingRange: Bool, game: Bool
    public var fieldKeys: ColumnKeys                      // stored column keys (roundFields for a game), by code unit
}
public struct ColumnKeys: Sendable, Hashable, ExpressibleByArrayLiteral {   // a JS Set of keys: by code unit
    public private(set) var keys: [String]; public var isEmpty: Bool; public var count: Int
    public init(_ keys: [String] = []); public func contains(_ key: String) -> Bool; public mutating func insert(_ key: String)
}
public enum TrackerForm {
    public static let kinds: [KindDef]; public static let autoKind: KindDef
    public static func kind(byId: String?) -> KindDef?; public static func kind(_ id: KindID?) -> KindDef?
    public static func kindOf(_ d: TrackerDraft) -> KindID?
    public static func pickKind(_ d: TrackerDraft, _ id: KindID, newId: () -> String) -> TrackerDraft
    public static func setNoteStyle(_ d: TrackerDraft, _ m: InputMethod) -> TrackerDraft
    public static func inputWords(_ d: TrackerDraft) -> String
    public static func precisionOptions(current: Int = 0) -> [PrecisionOption]
    public static func setPrecision(_ d: TrackerDraft, _ scale: Int) -> TrackerDraft
    public static func rescaleGoal(_ g: Goal?, from: Int, to: Int) -> Goal?
    public static func createBlocker(_ d: TrackerDraft) -> String
    public static func settingsBlocker(_ d: TrackerDraft, storedKeys: ColumnKeys = []) -> String
    public static func removedParts(_ t: TrackerRef?, _ d: TrackerDraft) -> RemovedParts
    public static func setColumns(_ d: TrackerDraft, _ rows: [FieldDraftRow]) -> TrackerDraft
    public static func setTotals(_ d: TrackerDraft, _ rows: [RollupDraftRow]) -> TrackerDraft
    public static func setPolarity(_ d: TrackerDraft, _ p: Polarity) -> TrackerDraft
    public static func copyName(_ name: String) -> String
    public static func folderChoices(_ folders: [FolderRef], tracker: TrackerRef? = nil, inSpace: Bool = false) -> [FolderRef]
    public static func step(forPath rest: String) -> String?        // FormStep raw or "all"
    public static func path(for step: String) -> String
    public static func stepBlocker(_ s: FormStep, _ d: TrackerDraft) -> String
    public static func reachableStep(_ s: FormStep, _ d: TrackerDraft) -> FormStep
    public static func stepValue(_ s: FormStep, _ d: TrackerDraft, visibility: TrackerVisibility? = nil, space: String? = nil, locale: Locale) -> String
    public static func searchIdeas(_ q: String, _ presets: [OnboardingPreset], limit: Int = 6) -> [OnboardingPreset]
    public static func draftFromIdea(_ p: OnboardingPreset?, now: Date, newId: () -> String) -> TrackerDraft?
    public static func ideaWords(_ p: OnboardingPreset?) -> String
    public static func shapeOf(_ d: TrackerDraft) -> DraftShape
    public static func questionFor(_ s: DraftShape) -> String
    public static func previewModel(_ d: TrackerDraft, subtitle: String = "No goal yet", locale: Locale) -> PreviewModel
    public static func autoPreviewTile(_ f: PreviewFacts?, connection: ConnectionDraft?, unit: String = "", importPast: Bool = false, locale: Locale) -> AutoPreviewTile?
    public static func projectStepsWords(_ d: TrackerDraft) -> String
    public static func goalLine(for g: Goal?, shape: DraftShape = .init(), locale: Locale) -> String       // goalLineFor
    public static func defaultGoal(_ type: GoalType, shape: DraftShape = .init()) -> Goal?
    public static let visibility: [String: VisibilityChoice]                             // VISIBILITY: public, unlisted, space
    public static func checkinsWith(_ c: [CheckinDef], _ uri: String) -> [String]
    public static func membershipToggles(before: [String], after: [String]) -> [String]
    public static func checkinTitle(_ c: CheckinDef) -> String
    public static func draftFromTracker(_ t: TrackerRef, cal: JSCalendar, newId: () -> String) -> TrackerDraft
    public static func keepRowIds(_ prev: TrackerDraft?, _ next: TrackerDraft) -> TrackerDraft   // 2.3.22 (new)
    public static func locks(for t: TrackerRef, count: Int = 0) -> Locks
    public static func sameValue(_ a: JSONValue?, _ b: JSONValue?) -> Bool
    public static func settingsPatch(_ initial: TrackerDraft, _ d: TrackerDraft, _ t: TrackerRef, _ locks: Locks? = nil, cal: JSCalendar, newId: () -> String) -> RecordPatch
    public static func previewTracker(_ t: TrackerRef, _ d: TrackerDraft, fields: RecordPatch = .init(), newId: () -> String) -> TrackerRef
    public static func draftChanged(_ initial: TrackerDraft, _ d: TrackerDraft, cal: JSCalendar, newId: () -> String) -> Bool
    public static func checkinWhen(_ c: CheckinDef, device: CheckinDevice = .init()) -> String
    public static func mergeMilestones(stored: [Milestone] = [], rows: [MilestoneRow] = [], newId: () -> String) -> [Milestone]
}
```

```swift
// Util/Trackers/TrackerPageLog.swift (the shapes of section 2.6)
public enum LogKind: String, Sendable { case yesno, count, amount, rating, note, composer, choice, form, session, match, steps }
public enum DayChoice: String, Sendable { case today, yesterday, pick }
public enum AmountMode: String, Sendable { case add, set }
public struct AmountPick: Sendable, Hashable { public var value: Double; public var label: String; public var sub: String? }
public struct AmountPlan: Sendable, Hashable {   // keys of section 2.6, same names
    public var mode: AmountMode
    public var existing: Double?        // the day's REAL value; nil = nothing logged that day
    public var existingNote: String
    public var initial: Double
    public var step: Double
    public var min: Double
    public var max: Double?
    public var unit: String
    public var scale: Int
    public var picks: [AmountPick]      // sorted by value
    public var hint: String
    public var target: Double?
    public var left: Double?
}
public enum TrackerPageLog {
    public struct Write: Sendable, Hashable {   // numberWrite: { call, value, date?, opts }
        public enum Call: String, Sendable { case logNumber, editDay }
        public var call: Call
        public var value: Int              // toStored(real, scale)
        public var date: String?           // top-level date: editDay only
        public var optsDate: String?       // opts.date: logNumber only
        public var op: AmountMode?         // opts.op: logNumber only (editDay has none)
        public var note: String??          // opts.note: nil = key absent (keep), .some("") = clear, .some(t) = set
    }
    public static func logKind(of t: TrackerRef) -> LogKind?
    public static func refusal(for t: TrackerRef) -> String
    public static func loggableTrackers(_ ts: [TrackerRef]) -> [TrackerRef]
    public static func logDate(for day: DayChoice, picked: String?, now: Date = Date(), calendar: JSCalendar = .current) -> String?
    public static func dayChoice(for date: String, now: Date = Date(), calendar: JSCalendar = .current) -> DayChoice
    public static func amountPlan(_ t: TrackerRef, _ entries: [EntryRef], date: String, now: Date = Date(), edit: Bool = false) -> AmountPlan
    public static func numberWrite(_ t: TrackerRef, _ plan: AmountPlan, date: String, real: Double, note: String = "", seededNote: Bool = false) -> Write
    public static func presetWrite(_ t: TrackerRef, _ p: Preset) -> (value: Int, op: AmountMode, note: String?)
    public static func logLabel(_ kind: LogKind, _ args: LogLabelArgs) -> String
    public static func sheetHeading(_ t: TrackerRef, _ entries: [EntryRef], now: Date = Date(), edit: Bool = false, ctx: TrackerContext? = nil) -> (title: String, description: String)
    public static func privacy(for t: TrackerRef, what: String = "entry and its note") -> PrivacySentence
    public static func longDay(_ date: String, locale: Locale = .current) -> String
}
```

`note: String??` in `Write` encodes the JS rule exactly: `.none` = the key
is absent (the stored note is kept), `.some("")` = clear it,
`.some(text)` = set it (section 2.6, bench "an emptied note clears / an
unseen note is kept"). `TrackerContext` is 04's `{ trackers,
entriesByTracker }` (`ctx`), passed wherever the JS passes `ctx` (linked
milestones read it).

```swift
// Util/Trackers/TrackerGlyph.swift
public enum GlyphName: String, Sendable, CaseIterable {   // TRACKER_GLYPHS, in the JS order (section 2.7)
    case run, water, mood, stretch, strength, garden, book, meditate, weight, sleep,
         trophy, yesNo, count, amount, rating, time, notes, form, project, plug
}
public enum TrackerGlyph {
    public static let fallback: GlyphName = .amount
    public static func name(for t: TrackerRef?, kind: String? = nil, healthDevice: HealthDeviceState?) -> GlyphName  // glyphNameFor, of a stored tracker (00 C-8)
    public static func name(for t: GlyphSubject?, kind: String? = nil) -> GlyphName   // glyphNameFor, of a draft or a challenge's setup
    public static func emojiParts(_ icon: String?) -> [String]
    public static func glyph(forEmoji icon: String?) -> GlyphName?
    public static func glyph(forName name: String?) -> GlyphName?
    public static func draftAsTracker(_ d: TrackerDraft?) -> GlyphSubject?            // with TrackerDraft (step 4); until then:
    public static func draftAsTracker(substrate: Substrate?, name: String, icon: String?, inputMethod: InputMethod?, connection: ConnectionConfig?) -> GlyphSubject?
    public static func challengeAsTracker(_ c: ChallengeValue?) -> GlyphSubject?
    // the tables: emojiGlyph, nameGlyph (the JS patterns' sources), inputGlyph, substrateGlyph
}
/// What glyphNameFor reads: `substrate ?? kind` and the value's name, icon, inputMethod, connection.
public struct GlyphSubject: Sendable, Hashable { public var substrate: String?; public var value: TrackerValue }
```

`colorIdOf` is `TrackerLabels.colorIdOf(_:)` (04; 00 §5 removed
`TrackerGlyph.colorId(of:)` and `ColorSource`).

(The case order is `TRACKER_GLYPHS` verbatim. The
icons themselves are 10-design-system's `TrackerIcon` set: every case must
have an SF Symbol or a bundled glyph, checked by a test like
`check-glyphs`' "every answer is an icon".)

```swift
// Util/Trackers/BoardTiles.swift
public enum TileKind: String, Sendable { case text, bars, ring, boxes, line, session, quote, trend, split, steps }
public struct TileModel: Sendable, Hashable {
    public var kind: TileKind
    public var value: String, unit: String, meta: String, metaShort: String, note: String
    public var deskNote: String?, caption: String, summary: String
    public var chart: TileChart?          // enum with one payload per kind (values/pending/format/label, value/max, days, rows, when...)
    public var action: TileAction?        // { kind: .step, step: Double, label: String }
    public var compact: TileCompact?
}
public enum BoardTiles {
    public static func boardWeek(_ now: Date, weekOffset: Int = 0, calendar: JSCalendar = .current) -> WeekWindow   // 04 Dates
    public static func tileModel(_ t: TrackerRef, _ entries: [EntryRef], now: Date = Date(), weekOffset: Int = 0, ctx: TrackerContext? = nil, liveSeconds: Int? = nil) -> TileModel
    public static func rowReading(_ t: TrackerRef, _ entries: [EntryRef], now: Date = Date(), ctx: TrackerContext? = nil, running: TimerValue? = nil, liveSeconds: Int? = nil) -> String
}
```

`TileChart.format` (a JS closure `m => fmtDur(m * 60)` etc.) becomes a
`ChartFormat` enum (`.number`, `.plain(scale:)`, `.minutesAsDuration`,
`.secondsAsDuration`, `.unit(String, scale:)`) with a `func text(_:locale:)`, so
the model stays `Sendable` and `Hashable`. Same for `WidgetModel.fmt` /
`body.format` in `ChartModels` (bench: `m3.body.format(3960) === '1h 06m'`).

```swift
// Util/Trackers/EntryActions.swift
public enum EditTargetKind: String, Sendable { case history, timeEntry, scorecard, logComposer, formComposer, entry, tracker }
public struct EditTarget: Sendable, Hashable {
    public var kind: EditTargetKind; public var uri: String
    public var date: String?; public var rkey: String?; public var entry: EntryRef?; public var item: HistoryItem?
}
public enum DeleteAction: String, Sendable { case clearDay, deleteTimeEntry, deleteListEntry, deleteRow, deleteGameSession }
@MainActor public protocol EntryDeleteActions: Sendable {
    func clearDay(_ t: TrackerRef, date: String?) async
    func deleteTimeEntry(_ t: TrackerRef, _ e: EntryRef) async
    func deleteListEntry(_ t: TrackerRef, _ e: EntryRef) async
    func deleteRow(_ t: TrackerRef, _ e: EntryRef) async
    func deleteGameSession(_ t: TrackerRef, _ e: EntryRef) async
    func toggleMilestone(_ t: TrackerRef, _ id: String) async
    func restoreEntry(_ t: TrackerRef, _ e: EntryRef) async
}
public enum EntryActions {
    public static func editTarget(for t: TrackerRef, entry: EntryRef? = nil, milestoneId: String? = nil, item: HistoryItem? = nil) -> EditTarget
    public static func deleteAction(for t: TrackerRef) -> DeleteAction?
    public static func photoCount(_ e: EntryRef?) -> Int
    public static func deletedWords(photos: Int = 0) -> String
    public static let undoTTL: Duration = .milliseconds(6000)    // the toast with Undo
    public static let plainTTL: Duration = .milliseconds(3500)   // the toast without: pushToast's default, which the JS leaves to it
    /// toast(text, kind, ttl, undo). The JS passes 6000 ms with Undo and 2 arguments without, which pushToast keeps up for
    /// its default 3500 ms: the closure is handed `undoTTL` or `plainTTL`, never nil (to `ToastCenter.push` nil is a toast that stays).
    @MainActor
    public static func deleteEntry(_ t: TrackerRef?, _ e: EntryRef?, actions: some EntryDeleteActions,
                                   toast: (@MainActor (String, ToastKind, Duration?, ToastAction?) -> Void)? = nil,
                                   milestoneId: String? = nil,
                                   confirm: (@MainActor (_ photos: Int) async -> Bool)? = nil) async -> Bool
    public static func liveEntry(for t: TrackerRef, _ entries: [EntryRef], rkey: String? = nil, date: String? = nil) -> EntryRef?
    public static func reading(of t: TrackerRef, _ e: EntryRef?, milestone: Bool = false, locale: Locale) -> String
}
```

`ToastKind`/`ToastAction` are 11's `ToastCenter` types (TrackerKit
`state/toastStore` port). `TrackerStore` conforms to `EntryDeleteActions`.

```swift
// Util/Trackers/QuickLog.swift
public enum QuickLogMode: String, Sendable, CaseIterable { case off, full, square }   // QL_MODES
public struct QuickLogState: Sendable, Hashable { public var items: [QuickLogItem]; public var removed: [String] }
public enum QuickLog {
    public static func normalize(_ raw: JSONValue?, newId: () -> String) -> QuickLogState   // normalizeQuickLog (newId for a folder without id: ids.tid or generateRkey)
    public static func referencedUris(_ items: [QuickLogItem]) -> [String]   // the JS Set's values: each URI once (by code unit), in first-seen order
    public static func findItemSize(_ items: [QuickLogItem], _ uri: String) -> QuickLogSize?
    public static func findTap(_ items: [QuickLogItem], _ uri: String) -> String?
    public static func mode(for s: QuickLogState, _ uri: String) -> QuickLogMode
    public static func resolveLayout(_ s: QuickLogState, active: [TrackerRef]) -> [QuickLogItem]
    public static func stripUri(_ items: [QuickLogItem], _ uri: String) -> [QuickLogItem]
    public static func setUriSize(_ items: [QuickLogItem], _ uri: String, _ size: QuickLogSize) -> [QuickLogItem]
    public static func setTap(_ items: [QuickLogItem], _ uri: String, _ tap: String?) -> [QuickLogItem]
    public static func moveTopTo(_ items: [QuickLogItem], from: Int, to: Int) -> [QuickLogItem]
    public static func moveChildTo(_ items: [QuickLogItem], folderId: String, from: Int, to: Int) -> [QuickLogItem]
    public static func addFolder(_ items: [QuickLogItem], name: String?, newId: () -> String) -> (items: [QuickLogItem], id: String)
    public static func updateFolder(_ items: [QuickLogItem], folderId: String, name: String?, icon: String?) -> [QuickLogItem]
    public static func ungroupFolder(_ items: [QuickLogItem], folderId: String) -> [QuickLogItem]
    public static func assignFolder(_ items: [QuickLogItem], uri: String, folderId: String?) -> [QuickLogItem]
    public static func tapOptions(_ t: TrackerRef, labelFor: ((Preset) -> String)? = nil) -> TapOptions   // { options: [TapOption], def: String? }
    public static func resolveTap(_ t: TrackerRef, item: QuickLogItem?) -> String?
    public static func applyMode(_ s: QuickLogState, uri: String, mode: QuickLogMode) -> QuickLogState
}
```

The JS returns the same array object for no-op moves (identity is asserted
nowhere for quicklog; Swift value equality suffices). Where the bench
asserts identity (`pickKind`, `pickPreset`, `setPrecision`,
`setNoteStyle`, `withDefaultGoal`, `boardGroups.moveMember`,
`folders.moveMember`, `folders.setMember`), Swift returns an equal value;
the view models compare with `==` instead of `===`.

```swift
// Util/Connections/ConnectionForm.swift (what the editor holds)
public struct ConditionRow: Sendable, Hashable, Identifiable {
    public var id: String; public var path: String; public var op: String; public var equals: String?   // op as written; filterOp the known one
}
public struct ConnectionDraft: Sendable, Hashable {        // editableConnection output, or init(_ config:) a stored one as it is
    public var collection: String?; public var metric: String?   // as written; metricChoice: ConnectionMetric
    public var field: String?; public var dateField: String?
    public var filters: [ConditionRow]
    public var connectedAt: String?; public var backfilledAt: String?
}
public enum ConnectionForm {
    public static func readyConnection(_ d: ConnectionDraft?) -> ConnectionConfig?     // the clean record or nil
    public static func connectionBlocker(_ d: ConnectionDraft?) -> String
    public static func previewFacts(_ res: ConnectionPreview?, scale: Int = 0, connectedAt: String? = nil, now: Date, cal: JSCalendar) -> PreviewFacts?
    public static func previewWords(_ f: PreviewFacts?, connection: ConnectionDraft?, unit: String = "", connectedAt: String? = nil, backfilledAt: String? = nil, changed: Bool = false, counted: Bool = false, cal: JSCalendar, locale: Locale) -> PreviewWords
    // ... one static func per export of section 1.22
}
```

`ConnectionPreviewResult` is 03's `ConnectionService.preview` output
(`records`, `capped`, `entries`); `flattenPaths` reads 03's sample records,
which must keep their source key order (open question 8).

```swift
// Util/Export/ExportData.swift
public struct ExportFile: Sendable { public var name: String; public var mime: String; public var data: Data }
public enum ExportData {
    public static func trackerCsv(_ t: TrackerRef, _ entries: [EntryRef], ctx: ProjectContext? = nil, cal: JSCalendar, now: Date) -> String
    public static func trackerCsvFile(_ t: TrackerRef, _ entries: [EntryRef], ctx: ProjectContext? = nil, cal: JSCalendar, now: Date) -> ExportFile   // "<slug>.csv", text/csv;charset=utf-8
    public static func trackerJsonFile(_ t: TrackerRef, _ entries: [EntryRef], now: Date) -> ExportFile          // "<slug>.json"
    public static func exportDocument(_ state: StoreSnapshot, now: Date) -> OrderedJSON                         // key order of section 2.23 (00 §3.1b)
    public static func exportAllFile(_ state: StoreSnapshot, now: Date) -> ExportFile                           // "tracker-data.json"
    // The three files again as `@concurrent ... async`, off the caller's actor (00 §6.1: export serialization).
}
```

`exportDocument` must serialize with the JS key order (section 2.23 and
vector 5.11). 01's `JSONObject` is `[String: JSONValue]`, an unordered
`Dictionary`, and neither `JSONEncoder` (with or without `.sortedKeys`) nor
`JSONSerialization` keeps insertion order, so write the top level by hand
(the 18 keys in the documented order, each value encoded with
`TrackerJSON.encoder`) or carry an ordered `[(String, JSONValue)]` for it.
`StoreSnapshot` is 02's offline snapshot type. The app shares an
`ExportFile` through `ShareLink(item:)` (a `Transferable` wrapper) or
`.fileExporter`.

```swift
// Services/ImageService.swift
public protocol PreparedImage: Sendable { var data: Data { get }; var mimeType: String { get } }
public struct EntryImageDraft: Sendable { public var image: any PreparedImage; public var alt: String? }
public enum ImageServiceError: Error, Sendable, Hashable, CustomStringConvertible { case notSignedIn, uploadFailed }   // 'Not signed in.', 'Upload failed.'
public actor ImageService {
    public static let maxEntryImages = 4, failedLookupTTL: TimeInterval = 5 * 60                // C-53
    public init(agent: any RepoAgent, identity: IdentityResolver, clock: any StoreClock)       // 00 §3.16
    public func uploadEntryImages(_ drafts: [EntryImageDraft]) async throws -> [EntryImage]   // [{ image: blobRef, alt? }] (C-7: lens out)
    public func uploadBlobImage(_ image: any PreparedImage) async throws -> BlobRef
    public func resolveImageUrl(did: String, image: EntryImage) async -> URL?               // PDS cached per DID; a failure for 5 minutes (C-53)
    public func resolveImageUrl(did: String, blob: BlobRef?) async -> URL?                  // an avatar's (useAvatarUrl's { image: blob })
}
// ios/Tracker/Platform/ImagePrep.swift
enum ImagePrep {
    static let maxBytes = 950_000, maxEdge = 2048
    static func prepare(_ item: PhotosPickerItem) async throws -> PreparedJPEG   // section 2.25: thumbnail to 2048, JPEG, quality steps, strip GPS
}
```

```swift
// Model/OnboardingPresets.swift (decoded from Resources/onboarding-presets.json)
public struct OnboardingPreset: Sendable, Hashable, Identifiable {
    public let id: String           // "" for a preset with no id (a first-run idea's own)
    public let substrate: Substrate
    public init?(raw: JSONObject)   // nil unless `raw.substrate` is one of the six
    public let raw: JSONObject      // every catalogue key as the JS has it (name, icon, color, inputMethod, unit, scale,
                                    // rating, presets, categories, vocabulary, fields, rollups, roundFields, scoring,
                                    // format, entryMode, resultMode, milestones, connection, goal, blurb, prompt ...)
    // computed accessors over `raw` (01's JSONValue accessors):
    public var name: String { raw["name"]?.stringValue ?? "" }
    public var icon: String? { raw["icon"]?.stringValue }
    public var color: String { raw["color"]?.stringValue ?? "" }
    public var inputMethod: InputMethod? { raw["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:)) }
    public var blurb: String? { raw["blurb"]?.stringValue }
}
public struct Persona: Sendable, Hashable, Identifiable {
    public let id: String, label: String, emoji: String, blurb: String
    public let presetIds: [String]
}
public enum OnboardingPresets {
    public static let personas: [Persona]          // PERSONAS, 15, in order
    public static let essentials: Persona          // ESSENTIALS
    public static let all: [String: OnboardingPreset]   // PRESETS (id → preset, colour baked in)
    public static let order: [String]              // catalogue order (section 2.33.2)
    public static let presets: [OnboardingPreset]  // Object.values(PRESETS), in that order
    public static func preset(_ id: String?) -> OnboardingPreset?    // getPreset
    public static func persona(_ id: String?) -> Persona?            // getPersona (never essentials)
    public static func buildPresetFields(_ p: OnboardingPreset, now: Date, newId: () -> String) -> JSONObject   // section 2.33.1
}
```

The preset keeps its raw `JSONObject` because `draftFromPreset` reads
substrate-specific keys and the figures are REAL (unscaled) doubles; typed
accessors cover what the screens read (name, icon, colour, blurb).

```swift
// Util/Platform/HapticIntent.swift (TrackerKit) and the app's Haptics.swift
public enum HapticIntent: String, Sendable, CaseIterable { case select, light, medium, heavy, success, warning, celebrate }
public enum HapticsGate {
    /// haptics.js: fire only when enabled (preferences.haptics !== false) and Reduce Motion is off.
    public static func shouldFire(enabled: Bool?, reduceMotion: Bool) -> Bool { enabled != false && !reduceMotion }
}
```

### 3.4 String-raw enums introduced here

Every enum below has `String` raw values equal to the JS strings and
`CaseIterable` in the JS order:

| Enum | Cases (raw values) | Source |
|---|---|---|
| `KindID` | `yesno count amount rating time notes form project game auto health` (`health` is the app's own, 00 §3.14) | `trackerForm.KINDS` + `AUTO_KIND` |
| `NoteStyle` | `note composer choice` | `NOTE_STYLES` |
| `FormStep` | `kind details goal who` (+ `"all"` = `ONE_PAGE`, kept as a `String`) | `STEPS` |
| `Polarity` | `good bad` | config.polarity |
| `GlyphName` | the 20 `TRACKER_GLYPHS` | `trackerGlyph.js` |
| `PresetShape` | `bars ticks yesno steps clips notes choice rows game project` (time clips, dataset rows, game, project, list choice/notes, toggle yesno, counter ticks, rating steps, else bars; `null` preset bars) | `presetShape.js` |
| `TileKind` | `text bars ring boxes line session quote trend split steps` (`trend` only with two or more readings this month, else `text`) | `boardTiles.tileModel`; `TileAction.kind` is the separate value `step` |
| `LogKind` | `yesno count amount rating note composer choice form session match steps` (time → session, dataset → form, game → match, project → steps, list by input, number by input with `value` the default) | `trackerPageLog.logKindOf` |
| `DayChoice` | `today yesterday pick` | `dayChoiceFor` |
| `AmountMode` | `add set` | `amountPlan.mode` |
| `VisibilityKind` | `public off-profile space` (case `offProfile = "off-profile"`) | `visibilityOf` |
| `PageGoalScope` | `day week month` (nil = none) | `goalScopeOf` |
| `FootActionKind` | `unarchive start stop sheet repeat milestone toggle step preset` (`main` takes `unarchive start stop sheet milestone`; `quick` takes `sheet repeat toggle step preset`) | `trackerPage.mainAction` |
| `OneTapKind` | `toggle step sheet start stop open` | `oneTap.js` |
| `EditTargetKind` | `history timeEntry scorecard logComposer formComposer entry tracker` | `entryActions.js` |
| `DeleteAction` | `clearDay deleteTimeEntry deleteListEntry deleteRow deleteGameSession` | `deleteActionFor` |
| `QuickLogMode` | `off full square` | `QL_MODES` |
| `TapOptionValue` | `done missed clock next write open` (+ preset ids as plain strings) | `tapOptions` |
| `ChartType` | `heatmap line area bar stat distribution` (words `Calendar Days Days Periods Figure Split`; this and the next two are typealiases of 01's `WidgetType`, `WidgetPeriod`, `WidgetStat`) | `charts.TYPE_WORD` keys |
| `ChartPeriod` | `day week month year` (words `Daily Weekly Monthly Yearly`) | `PERIOD_WORD` |
| `ChartStat` | `total average current streak best days rate` (words `Total Average Current Streak`, `Best day`, `Days logged`, `Success rate`) | `charts.STAT_WORD` |
| `CellRole` | `solid mark mid soft` | `CELL_ROLES` |
| `LedgerMark` | `figure done not-done note future pending nothing` (case `notDone = "not-done"`) | `kept.ledgerRows` cell `mark` |
| `HomeCellKind` | `value partial done nothing note pending future` | `homeModel.weekLedger` cell `kind` |
| `BoardGroupKind` | `checkin folder none` | `boardGroups.js` |
| `BoardGroupState` | `active paused done folder none` | `checkinGroups`, `folderGroups` |
| `CheckinHeroState` | `due catchup waiting partial upcoming anytime` | `homeModel.describe` |
| `ProfileProbe.Status` | `found absent failed` | `probeBskyProfile` |
| `HapticIntent` | `select light medium heavy success warning celebrate` | `haptics.js` |
| `MissingState` | `wait gone offline failed` (new) | `trackerPage.missingState` |
| `RemoteReadFailure` | `missing failed` (new) | `trackerPage.remoteReadFailure` |
| `OwnRecordsState` | `known wait offline failed` (new) | `ownRecords.ownRecordsState` |

A JS value missing from a Swift enum is a test failure, not a fallback:
decode unknown stored strings (a `ChartType` or `ChartStat` written by a
newer client) to `nil` and let the model take its JS default branch.

---

## 4. Port order and dependencies

### 4.1 The import graph (read off the JS)

Within this scope (`→` = imports; outside modules in brackets, owned by the
spec named):

```
trackers           → [spaceUri 01]
trackerGlyph       → [kinds 01, labels 04], connection
presetShape        → onboardingPresets
onboardingPresets  → [scale 01, tid 01, labels 04], connection
connection         → [scale 01]
connectionForm     → connection, [trackerService.TRACKER_COLLECTIONS 01, scale, dates 04, format 04]
guardrails         → [scale, format]
quicklog           → [tid, kinds]
folders            → [trackerService.TRACKER_COLLECTIONS 01, spaceUri]
entryActions       → [kinds, scale, format, duration 04]
oneTap             → [kinds, metrics 04, scale], connection
kept               → [scale, metrics, kinds, dates, format, duration, project 04]
spec               → [scale, spaceUri, kinds, labels, dates, goalText 04]
trackerDraft       → [kinds, gamePresets 04, tid, scale, format, duration, labels, dataset 04, goalText, richtext 03], connection
trackerSettings    → [kinds, analytics 04, duration, format, scale, dates, project]
trackerForm        → trackerDraft, trackerSettings, kept, connectionForm, [kinds, gamePresets, duration, format, scale, labels, dates, spaceUri, dataset, tid, checkinFlow 04]
trackerPage        → connection, [kinds, scale, format, duration, dates, metrics, goals 04, goalText, readings 04, spaceUri, project, dataset, game 04]
trackerPageLog     → trackerPage, connection, [kinds, scale, format, duration, dates, metrics, readings]
boardTiles         → trackerPage, kept, connection, [kinds, scale, format, duration, dates, metrics, goals, analytics, readings, project, dataset, game]
boardGroups        → trackers, [checkin 04, spaceUri, dates]
charts             → [analytics, metrics, goals, kinds, format, duration]
dashboard          → charts, [analytics, kinds, goals, metrics, spaceUri, format, duration]
homeLetGo          → [checkin]
homeModel          → homeLetGo, kept, trackerGlyph, connection, [checkin, kinds, spaceUri, scale, duration, format, dates, readings, reminders 04, groups 06 (gapWords)]
ownRecords         → trackerPage
exportData         → [scale, kinds, analytics, cricket 04, project]
images             → [didResolver 03]
emojiSearch        → emojis
firstRunIdeas      → onboardingPresets
firstRunProfile    → (none)
onboarding         → onboardingPresets, trackerDraft
firstRun           → trackerDraft, homeModel, [checkin]
landingSample      → [dates]
landingModel       → landingSample, boardTiles
youSettings        → trackerForm, [checkin, engagement 03, leveling 04, levelText 04]
youNotifications   → [notifications 03]
agentInstructions  → [trackerService.NS / TRACKER_COLLECTIONS 01, kinds, spaceUri]
```

No cycles. `homeModel → groups` is the one edge out to 06 (since
80b1978): 06's `Groups` (`gapWords`, with `rankRows` and `fmtFor` from its
callers) must exist before `HomeModel.rankLine`. Everything outside the scope must exist first: 01 (JSON,
lenses, `Kinds`, `Scale`, `jsRound`/`jsNumberString`/`jsToFixed`,
`jsLocaleCompare`, `stableSorted`, `SpaceURI`, `TID`, `TRACKER_COLLECTIONS`),
04 (`JSCalendar`, `Dates`, `JSFormat`, `DurationText`, `TrackerLabels`,
`Metrics`, `GoalEngine`, `GoalText`, `Analytics`, `Readings`,
`DatasetSchema`, `ProjectModel`/`ProjectSteps`, `GameModel`, `Cricket`,
`CheckinModel` and friends, `CheckinFlow`, `Reminders`, `Leveling`,
`LevelWords`, `GamePresets`), 03 (`RichText.utf8Len`, `DidResolver`,
`ConnectionService`, `Engagement`, `Notifications`).

### 4.2 Order

0. **Generated data and fixtures (one Node tool, run once per JS change).**
   `ios/Tools/export-trackerkit-data.mjs` (new; lives with the iOS
   project, not in `scripts/`) writes:
   - `Sources/TrackerKit/Resources/emojis.json`: `EMOJI_CATEGORIES`
     exactly as the JS module holds it (`[{ id, label, icon, emojis:
     [[emoji, "space separated keywords"], ...] }]`, 9 categories, in
     order) and `SUGGESTED_EMOJIS`; `ALL_EMOJIS` is derived at load
     (section 2.26).
   - `Sources/TrackerKit/Resources/onboarding-presets.json`: `{ order,
     presets: PRESETS (id → frozen preset, colour baked), personas:
     PERSONAS, essentials: ESSENTIALS }`, plus the 70 `presetFields` outputs
     at the pinned moment for the tests (5.13).
   - `Tests/TrackerKitTests/Fixtures/preview-utc-2026-10-18T2020.json`:
     `buildFixture(undefined, new Date('2026-10-18T20:20:00'))` under
     `TZ=UTC`, variants `artboard` (the default), `connected`, `journal`
     (check-trackers).
   - `Tests/TrackerKitTests/Fixtures/preview-london-*.json`: the
     `stateOf(variant, built, now)` slices check-home reads (variants
     `artboard` built 2026-10-18T20:20, `evening:done` built
     2026-10-18T21:14, plus the device storage keys) under
     `TZ=Europe/London`, and check-you's/check-welcome's fixtures.
   - `Tests/TrackerKitTests/Fixtures/models-fixture.json`: the
     check-tracker-models fixture (lines 95 to 305: `NOW = new Date(2026,
     8, 19, 14, 32)` Europe/London, the 16 trackers `run water floss mood
     weight coffee sleep posts reading garden meals strength darts kitchen
     old older`, `entriesByTracker`, `runningTimer`, `WEEK`). It is
     module-local in the script, so the tool imports a copy of those lines
     (or the port hand-writes `ModelsFixture.swift`; either way, one
     source).
   As built (S0.4): a preview file is one zone and one build moment,
   `{ zone, built, variants: { <variant>: { ..., snapshot, storage, device } } }`;
   the 70 `presetFields` outputs are `Fixtures/preset-fields.json`, not part
   of the shipped resource; the tool also writes `landing-weeks-london.json`
   (F-welcome), `preview-space-london-2026-10-18T2020.json` (06 §5.0) and the
   app's `fixture-snapshot.json` (00 §3.15). Its exporters are the modules in
   `ios/Tools/trackerkit-data/`; `Fixtures/README.md` lists every file.
   The tests load the JSON through 01's `JSONValue` decoder into
   `TrackerRef`/`EntryRef`; nothing is hand-copied.
1. **Leaves (no in-scope deps):** `TrackerList` (trackers.js),
   `Connections` (connection.js), `EntryGuardrails`, `QuickLog`,
   `EntryActions`, `FolderMembers`, `YouNotifications`, `FirstRunProfile`
   (pure half), `LandingSample`, `EmojiCatalog`, `HapticIntent`.
2. **Catalogues:** `OnboardingPresets` (resource decode), `EmojiSearch`,
   `PresetShape`, `TrackerGlyph` (needs `Connections.hasConnection`),
   `FirstRunIdeas`.
3. **Readers:** `Kept`, `OneTap`, `Spec`, `TrackerSettings`, `Charts`,
   `HomeLetGo`, `ConnectionForm`, `ExportData`, `AgentInstructions`.
4. **The producer:** `TrackerDraft` + `Drafts` (`buildFields` with the
   twelve bench cases green before anything uses it), then `TrackerForm`.
5. **Pages and boards:** `TrackerPage` (with `missingState`,
   `remoteReadFailure`), `OwnRecords`, `TrackerPageLog`, `BoardTiles`,
   `BoardGroups`, `Dashboard`.
6. **Home and first run:** `HomeModel` (after 06's `Groups`), `Onboarding`,
   `FirstRun`, `LandingModel` (needs only `LandingSample` and `BoardTiles`
   now), `YouSettings`.
7. **Network and app target:** `ImageService` (TrackerKit `Services/`,
   over 03's `RepoAgent`/`IdentityResolver`), `ProfileProbe` service, then the
   app's `ImagePrep`, `Haptics`, `DeviceTraits`.

Each step lands with its test file from section 5 passing on Linux
(`swift test`), so 11/12/13's view models can start on any finished model
without waiting for the rest.

### 4.3 What the Apple-only features need from this scope

- **HealthKit sync (20-healthkit):** a Health-backed tracker is a number
  tracker whose entries are written by the app, like a connected one. It
  reuses `Drafts.buildFields` for its record, `TrackerGlyph` and
  `BoardTiles` unchanged, `EntryGuardrails.check` before writing a sample's
  day, and `OneTap.action` returns `nil` for it the way it does for a
  `connection` (20 decides whether that is a `connection` with a
  `collection` like `health.*` or a separate marker; `Connections.hasConnection`
  and `TrackerPageLog.refusal(for:)` must learn it either way, so every
  surface says "logs itself" consistently).
- **App Intents / Siri (21):** the intents' parameter resolution reuses
  `TrackerPageLog.loggableTrackers`, `logKind(of:)`, `amountPlan` (so "log
  5 km" follows the sum-goal add rule, fact 4), `numberWrite`,
  `presetWrite`, `EntryGuardrails.check`, and `OneTap.action` for the
  one-tap intents; the dialog words come from `TrackerPageLog.logLabel`
  and `privacy(for:)`.
- **Foundation Models (22):** the "describe a tracker" path emits spec
  text and round-trips it through `Spec.parse` → `Drafts.draftFromSpec`
  → `Drafts.buildFields`; `Spec.verdict` gives the "9 of 10 lines
  understood" line. Suggestions can rank `TrackerForm.searchIdeas` and
  `EmojiSearch.suggest` alongside the model.

---

## 5. Test vectors

Every vector below is an assertion the JS benches make (or, where marked
"generated", the JS run under Node 22 with the zone named). Port them as
Swift tests one for one. Unless a group says otherwise the zone is
`Europe/London` and the locale `en-US`. JSON shown is the JS output; Swift
compares `JSONValue` values (key order is irrelevant to a record and is NOT
asserted in Swift, except for the export document of 5.11 and the SHA-256
vectors of 5.16, which are byte-exact).

### 5.0 Fixtures

| Name | Source | Zone, moment | Used by |
|---|---|---|---|
| **F-models** | `check-tracker-models.mjs` lines 95 to 305 | London, `NOW = new Date(2026, 8, 19, 14, 32)` (Saturday 19 September 2026, 14:32 BST = 13:32Z) | 5.2, 5.6, 5.10 (charts), 5.17 (kept, entry actions, folders) |
| **F-preview-utc** | `buildFixture(undefined, new Date('2026-10-18T20:20:00'))` | UTC, Sunday 18 October 2026 20:20 (the global `Date` pinned to it) | 5.5, 5.9 (check-trackers) |
| **F-preview-london** | `buildFixture(PREVIEW_DID, new Date(built), { variant })` + device storage | London; `artboard` built and read 2026-10-18T20:20; `evening:done` built 2026-10-18T21:14, read 2026-10-19T07:30 | 5.8 (check-home), 5.14 (check-you) |
| **F-form** | `check-tracker-form.mjs` | London; entries `daysAgo(k)` from the REAL today at 12:00 | 5.3 (goal periods, preview tile): Swift pins `now` and builds the same `k`-days-back entries |
| **F-welcome** | `check-welcome.mjs` `MOMENTS` | London: `Sun 20:20` 2026-10-18T20:20, `Mon 06:30` 2026-10-19, `Wed 13:00` 2026-10-21, `Sat 23:59` 2026-10-24 | 5.13 |
| **F-journal** | `check-journalboard.mjs` | London, its own `NOW` | 5.10 (boards, tiles), 5.17 (delete with photos) |
| **F-connection** | `check-connection.mjs` | London, its own `NOW` | 5.15 |

In F-models, `tracker(substrate, rkey, value)` makes
`{ substrate, uri: 'at://did:plc:test/to.atpota.tracker.<substrate>/<rkey>', cid: null, rkey, value: { $type, visibility: 'public', createdAt: at(-90, 9), ...value } }`,
`entry(t, v)` makes `{ rkey: v.rkey || 'tid0001'..., value: { $type: 'to.atpota.tracker.entry', tracker: t.uri, trackerKind: t.substrate, visibility: 'public', createdAt: v.createdAt || '<date>T12:00:00.000Z', ...v } }`,
`day(n)` is the local day key `n` days from NOW, `at(n, h, m)` the ISO of
that local day at `h:m`.

### 5.1 Shared helpers (generated; the JS number semantics every module here leans on)

| Expression | JS result | Swift helper (01/04) |
|---|---|---|
| `String(1 / 10 ** s)` for s = 1...6 | `0.1 0.01 0.001 0.0001 0.00001 0.000001` | `jsNumberString` (never `1e-6`) |
| `Math.round(2.675 * 1000) / 1000` | `2.675` | `jsRound` |
| `Math.round(-2.5)`, `Math.round(2.5)` | `-2`, `3` | `jsRound` (half toward +inf) |
| `Math.round((20 - 14.1) * 1e6) / 1e6` | `5.9` | `round(n, 6)` of `trackerPageLog` |
| `(1.005).toFixed(2)`, `(2.345).toFixed(2)` | `1.00`, `2.35` | `jsToFixed` (exact binary value, ties up) |
| `(14.05).toFixed(1)`, `(0.5).toFixed(0)`, `(1.5).toFixed(0)`, `(-0.04).toFixed(1)` | `14.1`, `1`, `2`, `-0.0` | `jsToFixed` (keeps the minus on a negative zero) |
| `Number('')`, `Number(' 3 ')`, `Number('0x10')`, `Number('1e2')`, `Number('2.')`, `Number(null)`, `Number(undefined)` | `0 3 16 100 2 0 NaN` | `jsNumber` (01 `JSONCoercion`) |
| `fmtReal(14.1, 1)`, `fmtReal(5, 1)`, `fmtReal(1234.5, 1)`, `fmtReal(7, 0)`, `fmtReal(1234567, 0)` | `14.1`, `5.0`, `1234.5`, `7`, `1,234,567` | 04 `Readings.fmtReal` (scale > 0: `toFixed(min(scale, 3))`, never grouped; scale 0: `formatNum`, grouped) |
| `fmtShort(20, 1)`, `fmtShort(2.5, 2)` | `20`, `2.5` | 04 `Readings.fmtShort` |

### 5.2 `trackerDraft.js` (bench group "tracker draft", F-models; `T0 = new Date(2026, 8, 19, 9, 0)` = `2026-09-19T08:00:00.000Z`)

`base(p) = { ...EMPTY_DRAFT, name: ' Run ', ...p }`. `buildFields(d, { now: T0 })`:

| # | Draft (besides `base`) | Fields |
|---|---|---|
| 1 | `substrate: 'number', inputMethod: 'value', visibility: 'public', color: 'brick', icon: '🏃', description: ' Out the door ', engagement: 'followers', config: { unit: ' km ', scale: '1', presets: [{ id: 'p', label: ' Easy ', value: '3', op: 'set' }, { id: 'q', value: '', op: 'add' }] }, goal: { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' }` | `{ name: 'Run', visibility: 'public', description: 'Out the door', icon: '🏃', color: 'brick', engagement: 'followers', inputMethod: 'value', unit: 'km', scale: 1, presets: [{ id: 'p', value: 30, op: 'set', label: 'Easy' }], goal: { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' } }` |
| 2 | `substrate: 'number', inputMethod: 'counter', visibility: 'unlisted', color: 'grey', config: { unit: 'gl', step: '2.7', scale: 3, presets: [{ id: 'a', value: '2', op: 'add' }] }` | `{ name: 'Run', visibility: 'unlisted', inputMethod: 'counter', scale: 0, unit: 'gl', entry: { step: 2 }, presets: [{ id: 'a', value: 2, op: 'add' }] }` (a counter is scale 0; `grey` is no colour; the step floors) |
| 3 | `substrate: 'number', inputMethod: 'toggle', visibility: 'public', goal: { type: null }` | `{ name: 'Run', visibility: 'public', inputMethod: 'toggle', scale: 0 }` |
| 4 | `substrate: 'number', inputMethod: 'rating', config: { rating: { min: '1', max: '5', labels: ['', ' low ', ''] } }` | `{ name: 'Run', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5, labels: ['', 'low', ''] } }` |
| 5 | `substrate: 'time', inputMethod: 'clock', config: { categories: [' Fiction ', '', 'Papers'] }` | `{ name: 'Run', inputMethod: 'clock', categories: ['Fiction', 'Papers'] }` |
| 6 | `substrate: 'list', inputMethod: 'choice', config: { vocabulary: [' Pasta', ''] }` | `{ name: 'Run', inputMethod: 'choice', vocabulary: ['Pasta'] }` |
| 7 | `substrate: 'list', inputMethod: 'note', config: { vocabulary: ['ignored'] }` | `{ name: 'Run', inputMethod: 'note' }` |
| 8 | `substrate: 'dataset', inputMethod: null, config: { fields: [{ label: 'Lift', type: 'text' }, { label: 'Reps', type: 'number' }, { label: 'Done', type: 'toggle' }], rollups: [{ label: 'Load', expr: 'reps * done' }, { label: 'Bad', expr: 'lift * 2' }] }` | `{ name: 'Run', inputMethod: 'form', fields: [{ key: 'lift', label: 'Lift', type: 'text' }, { key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'done', label: 'Done', type: 'toggle' }], rollups: [{ key: 'load', expr: 'reps * done', label: 'Load' }] }` (a rollup over a text field is dropped) |
| 9 | `substrate: 'game', inputMethod: 'scorecard', config: { format: 'solo', entryMode: 'generic', roundFields: [{ label: 'Score', type: 'number' }], scoring: { key: 'score' }, resultMode: 'none' }` | `{ name: 'Run', inputMethod: 'scorecard', format: 'solo', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }], scoring: { key: 'score', aggregation: 'sum', direction: 'high' }, resultMode: 'none' }` (`generic` is not written) |
| 10 | `substrate: 'game', inputMethod: 'scorecard', config: { entryMode: 'cricket', roundFields: [] }` | `{ name: 'Run', inputMethod: 'scorecard', format: 'versus', entryMode: 'cricket', roundFields: [] }` |
| 11 | `substrate: 'project', inputMethod: null, goal: { type: 'reach' }, config: { targetDate: '2026-12-01', milestones: [{ id: 'a', title: ' Demo ' }, { id: 'b', title: '', trackerUri: 'at://did:plc:test/to.atpota.tracker.number/water' }, { id: 'c', title: '  ' }] }` | `{ name: 'Run', milestones: [{ id: 'a', title: 'Demo', order: 0, done: false }, { id: 'b', title: 'Milestone', order: 1, trackerUri: 'at://did:plc:test/to.atpota.tracker.number/water' }], startDate: '2026-09-19T08:00:00.000Z', targetDate: '2026-12-01T00:00:00.000Z' }` (no goal on a project; a blank manual step dropped; a blank linked step named `Milestone`; the linked step has no `done`) |
| 12 | `substrate: 'number', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' }, connectionBackfill: true` | `{ name: 'Run', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-09-19T08:00:00.000Z' }, scale: 0 }` (the default `dateField` is not written; `connectionBackfill` never is) |

More, same group:

- `EMPTY_DRAFT.visibility` absent; `buildFields(base({ substrate: 'number', inputMethod: 'toggle' }))` has no `visibility` key.
- `buildFields(base({ substrate: 'time', inputMethod: 'clock', connection: { collection: 'app.bsky.feed.post' } }))` has no `connection` (only a number connects).
- `blockerFor`: `base({ name: ' ' })` → `'Name it to continue'`;
  dataset with `fields: []` → `'Add a column to continue'`; with
  `fields: [{ label: '' }]` → `'Name your column to continue'`; game with
  `roundFields: []` → `'Add a score column to continue'`; a named number
  value → `''`.
- `withDefaultGoal`: a toggle with `config: {}` → goal `{ type: 'streak', cadence: { frequency: 'daily' } }`;
  with `polarity: 'bad'` → `{ type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }`;
  a toggle that has `goal: { type: 'reach' }` → the same draft; a number
  value → `goal: null`.
- `OPTION_GROUPS[0].options[0].name === 'Yes or no'`;
  `optionForPreset('measurement').name === 'An amount'`;
  `optionForPreset('nope') === null`; `optionForPreset('note').preset === NOTE_PRESET`.
- `presetFor('number', 'value').id === 'measurement'`, `presetFor('list', 'composer').id === 'note'`,
  `presetFor('project', null).id === 'project'`, `presetFor('x', 'y') === null`.
- `applyPreset(typed, presetFor('number', 'counter'))` where `typed = base({ substrate: 'number', inputMethod: 'value', presetId: 'measurement', config: { unit: 'km' }, goal: { type: 'reach' }, connection: { collection: 'x' } })`
  → `name === ' Run '` (untrimmed), `inputMethod === 'counter'`,
  `config == { step: 1, scale: 0 }`, `goal === null`, `connection === null`.
  `pickPreset(typed, presetFor('number', 'value'))` → `typed` itself.
- `withConnection(base({ substrate: 'list', inputMethod: 'note' }))` →
  `substrate 'number'`, `inputMethod 'value'`, `connection == { metric: 'count', dateField: 'createdAt' }`;
  `withConnection(typed)` keeps `connection.collection === 'x'` and `config.unit === 'km'`.
- `deserializePresets([{ id: 'p', label: 'Easy', value: 30, op: 'set', note: 'n' }, { value: 25, op: 'add' }], 1)`
  → values `'3'`, `'2.5'`, the second gets an id and keeps `op 'add'`;
  `serializePresets(that, 1).map(p => p.value)` → `[30, 25]`;
  `serializePresets([{ value: '' }, { value: 'x' }], 0)` → `undefined`;
  `Object.keys(emptyPreset('e'))` → `['id', 'label', 'value', 'op']`, `op 'set'`.
- `cleanRating({ min: 3, max: 1 })` → `undefined`; `cleanRating(null)` → `undefined`;
  `cleanRating({ min: '1.7', max: 5, labels: ['', ''] })` → `{ min: 1, max: 5 }`;
  21 labels → 16 kept;
  `cleanRating({ min: 1, max: 3, labels: ['x' × 30, '読' × 20, 'ok'] }).labels` → `['x' × 20, '読' × 13, 'ok']` (13 CJK = 39 bytes ≤ 40).
- `clampCategory('x' × 50).length === 40`; `clampCategory('読' × 40)` →
  26 characters, ≤ 80 bytes; `clampCategory('😀' × 45)` → 20 code points;
  `clampCategory('👨‍👩‍👧' × 6)` → `'👨‍👩‍👧' × 4` (18 bytes each, never split);
  `graphemesOf('👨‍👩‍👧ab').length === 3`; `clampText('abcdef', 3) === 'abc'`;
  `clampText('abcdef', 10, 4) === 'abcd'`.
- `addCategory(['A'], ' B ')` → `['A', 'B']`; `addCategory(['A'], 'A')` → `null`;
  `addCategory(['A'], '  ')` → `null`; a 65th → `null`.
  `cleanCategories([' A ', 'A', '', 'B'])` → `['A', 'B']`; 70 → 64.
  `MAX_CATEGORIES 64`, `CATEGORY_MAX_CHARS 40`, `CATEGORY_MAX_BYTES 80`.
- Limits inside `buildFields`: categories
  `[' Papers ', 'Papers', '', '   ', 'x' × 50, '読' × 40, ...('c0'..'c65' cycling to 70)]`
  → 64 unique, first `'Papers'`, each ≤ 40 graphemes and ≤ 80 bytes; the
  list `vocabulary` equals it. A pasted spec
  `'name: Read\nsubstrate: time\ninput: clock\ncategory: Novel\ncategory: Novel\ncategory: ' + 'y' × 60`
  → `categories: ['Novel', 'y' × 40]`.
- Round trips: `buildFields(draftFromSpec(parseSpec(serializeSpec(run))))`
  rebuilds F-models' `run` (`name 'Run'`, `unit 'km'`, `scale 1`,
  `color 'brick'`, `visibility 'public'`, `goal.targetValue 200`; an
  unnamed quick pick comes back named by its figure, so compare presets by
  `{ value, op }` and goals with `goalEquals`). The `strength` dataset
  rebuilds `fields` and `rollups` exactly (3 fields, each draft row has an
  id). `draftFromSpec(parseSpec('name: x'))` → `null`.
  `draftFromSpec(parseSpec('input: scorecard\nname: Darts'))` → one round
  field and `scoring.key 'score'`.
- Presets: for EVERY preset in `PRESETS`,
  `presetFields(p, { now })` equals `buildPresetFields(p)` after removing
  `id`, `connectedAt`, `startDate`, `deadline`, adding `scale: 0` to a
  number toggle and `done: false` to a project's manual steps; deadlines
  agree within a minute, `connection.connectedAt === now.toISOString()`.
  The full outputs are section 2.33.4. `draftFromPreset(PRESETS['reader-shelf'])`
  → dataset, form, every field row has an id, `presetId 'multifield'`.
  `draftFromPreset(null) === null`; `presetFields({}) === null`;
  `presetFields(PRESETS['gen-water'])` has no `visibility`.
- `specReadBack`: `'name: Run\nsubstrate: number\ninput: value\nunit: km'` →
  draft `visibility` absent, no `visibility` in its fields, and the
  read-back row `['who sees it', 'Your default']`; with
  `visibility: unlisted` → `'Off your profile'`; F-models `run` →
  `rb[0][1] === 'Run'`, `who sees it` `'Public'`, `colour` `'Brick'`, no
  em dash anywhere.
- `previewPace({ type: 'reach', targetValue: 200, aggregation: 'sum' }, 1, 'km') === null` (all time has no pace);
  `draftGoalPeriod({ type: 'reach', aggregation: 'sum' }) === null`,
  `draftGoalPeriod({ type: 'reach', aggregation: 'mean' }) === 'week'`,
  `draftGoalPeriod({ type: 'limit' }) === 'daily'`.
  With `fromRun` (the pasted Run): goal `reach 200 sum period week` →
  `previewReading` `'20 km a week'` and `summaryLine`
  `'Run · km · Brick · reach 20 a week'`; `goal: null` → `'No goal yet'`;
  `streak daily` → `'Every day'`. A time draft
  `{ type: 'reach', targetValue: 1800, aggregation: 'sum', period: 'day' }`:
  `previewPace(goal, 0, '', 'time').label === '30m a day'`.

### 5.3 `trackerForm.js` (`check-tracker-form.mjs`, 218 checks at HEAD)

Kinds (`pickKind(EMPTY_DRAFT, id)` → substrate / inputMethod; `kindOf` reads it back):

| id | substrate | input |
|---|---|---|
| yesno | number | toggle |
| count | number | counter |
| amount | number | value |
| rating | number | rating |
| time | time | clock |
| notes | list | note |
| form | dataset | form |
| project | project | null |
| game | game | scorecard |
| auto | number | value + a `connection` |

`KINDS.length === 9`; no title or sub has a code word
(`/\b(substrate|number|dataset|list|toggle|counter|scorecard|composer|inputMethod)\b/i`)
or an em dash. `pickKind(pickKind(EMPTY_DRAFT, 'yesno'), 'auto').inputMethod === 'value'`.

Picking:

- `d = { ...pickKind(EMPTY, 'amount'), name: 'Run', color: 'brick', prompt: 'How far did you run?', config: { ...d.config, unit: 'km', scale: 1 }, goal: { type: 'reach', targetValue: 200 } }`:
  `pickKind(d, 'amount')` is `d`; `pickKind(d, 'count')` keeps name,
  colour, prompt, drops the goal and `config.unit`.
- `pickKind(EMPTY, 'form').config.fields` → one row with an id;
  `game` → every `roundFields` row has an id; `project` → one milestone.
- Notes: `setNoteStyle(notes, 'choice')` → `inputMethod 'choice'` and an
  array `vocabulary`; `'composer'` → composer; `'clock'` → the same draft;
  still `kindOf` `notes`; `inputWords(composer)` → `'A page'`.
- `precisionOptions(0).map(o => o.label)` → `['5', '5.2', '5.25']`;
  `precisionOptions(3).length === 4`.
  `setPrecision({ amount, goal: { type: 'reach', aggregation: 'sum', targetValue: 20, period: 'week' } }, 1)`
  → `config.scale 1`, `goal.targetValue 200`; again at 1 → same draft;
  `rescaleGoal({ type: 'range', min: 70, max: 90 }, 1, 0).min === 7`.

Steps:

| Call | Result |
|---|---|
| `stepBlocker('kind', EMPTY)` | `'Pick a kind to continue'` |
| `stepBlocker('kind', amount)` | `''` |
| `stepBlocker('details', amount)` | `'Name it to continue'` |
| `stepBlocker('details', { ...amount, name: 'Run' })` | `''` |
| `stepBlocker('goal' or 'who', amount)` | `''` |
| `stepBlocker('details', { form, name: 'Strength' })` | `'Name your column to continue'` |
| `stepBlocker('details', { rating 'Mood', config: { rating: { min: 5, max: 1 } } })` | starts `'Make the top'` |
| `stepBlocker('details', { auto, name: 'Posts' })` | `'Pick where it counts from to continue'` |
| same with `collection: 'posts'` | starts `'Name the records'` |
| same with `collection: 'app.bsky.feed.post'` | `''` |
| `reachableStep('goal', EMPTY)` | `'kind'` |
| `reachableStep('goal', amount)` | `'details'` |
| `reachableStep('who', { amount, name: 'Run' })` | `'who'` |
| `stepForPath('')`, `('details')`, `('/who/')`, `('all')`, `('nope')` | `'kind'`, `'details'`, `'who'`, `'all'`, `null` |
| `pathForStep('kind')`, `('goal')`, `('all')` | `''`, `'goal'`, `'all'` |

`stepValue` with `d = { amount, name: 'Run', config: { unit: 'km', scale: 1 } }`:
`kind` → `'An amount'`; `details` → `'Run'`; `goal` → `'No goal'`; with
`goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' }`
→ `'20 km a week, in total'`; `who` with `{ visibility: 'unlisted' }` →
`'Off your profile'`; with `{ space: 'at://x' }` → `'A private space'`.

`goalLineFor(goal, shape)` with `run = { substrate: 'number', inputMethod: 'value', scale: 1, unit: 'km' }`:

| Goal | Shape | Line |
|---|---|---|
| `streak daily` | run | `Every day` |
| `streak weekly ×3` | run | `3 times a week` |
| `reach mean 80` | run, unit hrs | `8 hrs a day on average` |
| `reach latest 715` | run, unit kg | `71.5 kg, the latest one` |
| `reach sum 1000` | run | `100 km in all` |
| `reach latest 8` | counter, unit glasses | `8 glasses a day` |
| `reach latest 8, cadence daily` | value, unit glasses (scale 0) | `8 glasses a day` |
| `range 70 to 90` | run, unit hrs | `7 to 9 hrs` |
| `limit 20 daily` | run, unit coffees | `Under 2 coffees a day` |
| `reach count 10` | list | `10 entries in all` |
| `limit 0 daily` | toggle | `Not once a day` |
| `reach sum 18000 period week` | time | `5h a week, in total` |
| `reach field weight latest 1000` | dataset, field weight kg scale 1 | `100 kg, the latest one` |
| `null` | run | `''` |

`defaultGoal`: `('reach', run scale 1)` → `targetValue 100`, `period 'week'`,
`aggregation 'sum'`; `('reach', list)` → `basis 'count'`; `('reach', rating)`
→ `null`; `('limit', time)` → `targetValue 3600`; `('streak', number)` →
`cadence.frequency 'daily'`.

Ideas: `searchIdeas('water', PRESETS)[0].name === 'Water'`; `'sleep'` finds
`Sleep`; `'w'` → `[]`; `searchIdeas('read', PRESETS, 20)` has no repeated
names. `draftFromIdea(PRESETS['gen-water'])` → name `Water`, kind `count`,
unit `glasses`, visibility absent; `ideaWords(PRESETS['gen-water'])` →
`'A count · glasses'`.

Preview (`previewModel`), `d = { amount, name: 'Run', color: 'brick', prompt: 'How far did you run?', config: { unit: 'km', scale: 1, presets: ['5', '10'] } }`:
`question 'How far did you run?'`; `card.kind 'amount'`, `card.value '0.0'`,
`card.unit 'km'`, `card.picks ['5 km', '10 km']`; `tile.unit 'km this week'`;
`row.action 'Log'`; `row.subtitle 'No goal yet'`. Blank prompt →
`'How many km today?'`; yes/no `Meditate` → `'Meditate today?'`; a rating
→ `card.words.length === 5`; a count → `row.action '+1'`; notes with no
colour → `color 'grey'`. A project draft
`milestones: [{ title: 'Demo', done: true }, { title: 'Paint' }, { title: '' }]`
→ `projectStepsWords` `'1 of 2 steps done'`, `card.rows ['Paint']`, `tile
{ value: '1', unit: 'of 2 steps', chart: 'steps', steps: 2, done: 1 }`; no
milestones (or only blank titles) → `'No steps yet'` and `tile { value: '',
unit: '', note: 'No steps yet', chart: 'none' }` (never `0 of 0`), with
`card { kind: 'project', rows: [] }`, `row.action 'Open'`, question
`'Any progress on reno?'`.

`keepRowIds` (new; bench group "settings: a stored change read again
keeps the column rows", plus generated). `strength` = dataset
`fields [exercise (text), weight (number kg scale 1)]`, `rollups [volume =
weight * 2]`; `shown = draftFromTracker(strength)`;
`edited` renames `exercise` to `Lift` and adds `reps (number)`:

- `draftFromTracker` read twice mints different row ids (why they must be
  kept).
- `keepRowIds(shown, draftFromTracker(edited)).config.fields` →
  `[exercise 'Lift' (shown's id), weight 'Weight' (shown's id), reps 'Reps' (the new read's id)]`;
  `rollups[0].id === shown`'s; `buildFields` of it equals `buildFields` of
  the plain read.
- A game (`roundFields [score]`) renamed `Darts night`: the round column
  keeps `gShown`'s id, `name 'Darts night'`.
- A number `Run` (no column rows): `keepRowIds(rd, rd) === rd`,
  `keepRowIds(null, rd) === rd`, `keepRowIds(rd, null) === null`.
- Rows without a key in `prev` are ignored, a `prev` without `rollups`
  leaves `next.rollups` as read:
  `keepRowIds({ config: { fields: [{ id: 'x1', label: 'A' }, { id: 'x2', key: 'b' }] } }, { config: { fields: [{ id: 'n1', key: 'b' }, { id: 'n2', key: 'a' }], rollups: [{ id: 'r1', key: 'v' }] }, name: 'N' })`
  → `{ config: { fields: [{ id: 'x2', key: 'b' }, { id: 'n2', key: 'a' }], rollups: [{ id: 'r1', key: 'v' }] }, name: 'N' }`.

Settings (`run` = number value km scale 1, brick, prompt, public, presets
50/100, `entry { step: 1, min: 0, max: 1000 }`, goal reach sum 200 week
current):

- `draftFromTracker(run)`: preset values `'5'`, `'10'`; kind `amount`;
  `buildFields(d)` gives back `unit km`, `scale 1`, `presets[0].value 50`,
  the prompt.
- `settingsPatch(d, d, run, locksFor(run, 3))` → `{}`; `draftChanged(d, d)` false.
- `edited = { ...d, name: 'Morning run', prompt: '', config: { ...d.config, unit: 'mi', scale: 2 } }`:
  locked (3 entries) → `name 'Morning run'`, `unit 'mi'`, `prompt` present
  and `undefined` (removed), no `scale`; `draftChanged` true. Free (0
  entries) → `scale 2`, `presets[0].value 500`, no `goal`, no `visibility`.
- A name of spaces is never written (`'name' in patch` false).
- Counter `Water` `entry { step: 1, max: 30 }`, step → 2:
  `patch.entry == { max: 30, step: 2 }`.
- Rating `Mood` `{ min: 1, max: 5 }` with 4 entries, edited to
  `{ min: 0, max: 10, labels: ['Awful'] }` → `rating.min 1`, `max 5`,
  `labels[0] 'Awful'`.
- Dataset `Strength` (`exercise` text, `weight` number kg scale 1, rollup
  `volume = weight * 2`), 2 entries, `weight` edited to text/scale
  0/label `Load` → patch field `weight` keeps `type 'number'`, `scale 1`,
  takes `label 'Load'`; `buildFields(draftFromTracker(strength)).fields`
  equals the stored fields.
- Project `Reno` with `targetDate '2026-12-01T00:00:00.000Z'` → draft
  `config.targetDate '2026-12-01'`; a rename patch has no `milestones`.
- Game `Darts` (versus): with 0 matches, a `format: 'solo'` edit is in the
  patch; with 3 matches it is not, `scoring.direction 'low'` is, and the
  stored score column keeps `type 'number'` with `label 'Points'`.
- `mergeMilestones(stored, rows)` with stored
  `[a 'Plan' done doneAt order 0, b 'Tiles' linked order 1, c 'Paint' done false order 2]`
  and rows `[c 'Paint walls', a 'Plan', b 'Tiles' linked, n ' Grout ', blank '  ']`
  → 4 steps: `c` first, `title 'Paint walls'`, `order 0`; `a` keeps
  `done true` and `doneAt`; `b` keeps `trackerUri`, no `done`; `n`
  `'Grout'`, `done false`. A cleared title keeps the old one.
- `VISIBILITY.public.title 'Public'`, `.unlisted.title 'Off your profile'`,
  `.space.title 'A private space'`; no description has an em dash,
  `private` followed by a non-space, or `encrypt`.
- Check-ins: `checkinsWith(list, 'b')` → `['morning', 'evening']`; `'x'` →
  `[]`; `membershipToggles(['morning'], ['evening'])` →
  `['evening', 'morning']`; unchanged → `[]`;
  `checkinTitle({ name: 'Evening' })` → `'Evening check-in'`.
  `checkinWhen`: times count 1 with device `{ times: ['20:30'] }` →
  `'20:30'`; no device times → `'Times not set here'`;
  `{ kind: 'count', count: 2, period: 'week' }` → `'Twice a week'`;
  random 3 in `10:00` to `20:00` → `'3 times between 10:00 and 20:00'`;
  anytime → `'When you start it'`; paused → `'Paused'`.
- Save rules (dataset `Strength` rows `exercise`, `sets`, `reps`; total
  `volume = sets * reps` unit kg scale 0): intact →
  `settingsBlocker(d, { storedKeys })` `''`; `sets` label blanked →
  `'Name every column that holds data'` and `createBlocker` →
  `'Fix how Volume is worked out, or remove it'`; name `' '` →
  `'Name it to save'`; a form with only a blank column → matches
  `/column/i`; a goal bound to missing field `weight` →
  `'Choose what the goal measures'`. `removedParts` without `sets` and no
  rollups → `columns ['Sets']`, `totals ['Volume']`; unchanged → both
  empty. `setColumns` renaming new column `sets` → `rounds` rewrites the
  rollup to `'rounds * reps'` and the goal key to `rounds`; `setTotals`
  renaming `vol` → `load` moves a rollup goal. A stored total round-trips
  `serializeRollups(rollupsToRows(...))` →
  `[{ key: 'volume', expr: 'sets * reps', label: 'Volume', unit: 'kg', scale: 0 }]`.
- Polarity: `setPolarity(smoking toggle, 'bad')` → `limit 0`; back to
  `'good'` → `streak`; an own goal (weekly ×3 streak) is kept.
  `copyName('Run')` → `'Run copy'`; `copyName('x' × 100)` → 100
  characters ending `' copy'`. `folderChoices` drops a space descriptor
  and returns `[]` for a space tracker.
- `goalPeriod({ type: 'reach', aggregation: 'latest', cadence: { frequency: 'daily' } })` → `'day'`;
  `{ aggregation: 'sum', period: 'week' }` → `'week'`.
- `goalPeriods` (F-form; Water counter, goal reach latest 8 daily, entries
  1 to 6 days ago `8, 8, 6, 8, 7, 8` and today 5): `period 'day'`,
  `of 4`, `met 3`, `current false`, today absent from `bars`. Today 9
  instead → `current true`, `of 4`, `met 3`, `bars[3].met`. A daily
  limit 2 with today 1 and yesterday 3 → today left out. A tracker
  created yesterday with entries yesterday 8, today 3 → `of 1`, `met 1`.
  A record created today with imported entries 3 and 2 days ago →
  `of 3`.
- Preview tile: a count with no target → `tile.chart 'bars'`; with
  `reach latest 8 daily` → `ring`, `max 8`. Over the Water entries above,
  `tileModel(previewTracker(stored, draft, settingsPatch(draft, draft, stored)), entries)`
  → `ring 5/8`; `rowReading` starts `'5 of 8 glasses'`. Renamed `Fluids`
  moss cups → visible before Save, `goal` the same object. `goal: null` →
  `value.goal` absent, tile `bars`. `visibility: 'public'` shows; a space
  tracker keeps `visibility` absent. A Strength with one row today →
  `session` with one row.
- `autoPreviewTile(facts, ...)`, facts `{ records: 40, days: 11, total: 21, past: 9, today: 2, last7: [1, null, 3, 2, 2, 1, 2] }`:
  posts count with `importPast` → `value '2'`, `unit 'posts'`,
  `note 'Today. 11 posts in the last 7 days'`, values `1,,3,2,2,1,2`,
  `subtitle '2 posts today · automatic'`. Without import, `today 1` →
  `unit 'post'`, `note 'Today, its first day'`, only the last value set
  (`1`). teal.fm distinct `artistName`, unit `artists`, import →
  `unit 'artists'`, note starts `'Today. 11 artists'`. `null`,
  `records: 0`, `days: 0` → `null`.

### 5.4 `spec.js` (generated, London; plus the bench "spec" group)

`serializeSpec` (generated with these inputs):

```text
run = number { name Run, inputMethod value, unit km, scale 1, color brick, visibility public,
  presets [{label Easy, value 30, op set}, {value 50, op add}], entry {min 0, max 1000, step 5},
  goal {reach, basis value, aggregation sum, direction increase, targetValue 200, cadence weekly},
  share {enabled, trigger cadence, every 3, includeStreak false} }
→
name: Run
substrate: number
input: value
unit: km
label: brick
decimals: 1
bounds: min 0 · max 100 · step 0.5
preset: Easy = 3
preset: 5 = +5
goal: reach 20 sum
visibility: public
share: every 3 logs, name only

strength = dataset { name Strength, inputMethod form, description "Lifts\nand more",
  fields [lift text, reps number scale 0, weight number kg scale 1 required, feel rating 1-10, where choice Gym|Home],
  rollups [volume = reps * weight], goal {reach field weight latest 1000}, engagement mutuals }
→
name: Strength
about: Lifts and more
substrate: dataset
input: form
column: Lift - text
column: Reps - number
column: Weight - number kg (1 dp) required
column: Feel - rating [1-10]
column: Where - choice [Gym | Home]
rollup: Volume = reps * weight
goal: reach field weight 100 latest
visibility: unlisted
engagement: mutuals

posts = number in a space { name Posts, inputMethod counter, scale 0,
  connection {app.bsky.feed.post, distinct, field langs, dateField indexedAt,
  filters [embed.$type eq app.bsky.embed.external, reply absent]} }
→
name: Posts
substrate: number
input: counter
goal: none
connection: app.bsky.feed.post unique langs
dates: indexedAt
filter: embed.$type is app.bsky.embed.external
filter: reply is empty
saved in: personal
visibility: unlisted

reading = time { name Reading, inputMethod clock, categories [Fiction, Papers], goal {limit 8100 daily} }
→
name: Reading
substrate: time
input: clock
category: Fiction
category: Papers
goal: limit 2h 15m daily
visibility: unlisted
```

`parseSpec(serializeSpec(x))` (generated) gives back, for `run`:
`{ ok: true, errors: [], value: { name: 'Run', description: '', substrate: 'number', inputMethod: 'value', visibility: 'public', engagement: '', goal: { type: 'reach', aggregation: 'sum', targetValue: 200 }, share: { enabled: true, trigger: 'cadence', every: 3, includeStreak: false }, color: 'brick', config: { unit: 'km', color: 'brick', scale: 1, entry: { min: 0, max: 1000, step: 5 }, presets: [...] } } }`;
for `strength`: goal `{ type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', targetValue: 1000 }`, `engagement 'mutuals'`, `visibility 'unlisted'`, `share: null`, `color: ''`;
for `posts`: `goal: null`, `config.connection { collection: 'app.bsky.feed.post', metric: 'distinct', field: 'langs', dateField: 'indexedAt', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }, { path: 'reply', op: 'absent' }] }`;
for `reading`: `goal { type: 'limit', targetValue: 8100, direction: 'decrease', cadence: { frequency: 'daily' } }`, `config { categories: ['Fiction', 'Papers'] }`.

Goal grammar, `parseSpec('substrate: number\ndecimals: 1\ncolumn: Weight - number kg (2 dp)\ngoal: <g>')` (generated, scale 1 for value goals, the column's 2 dp for field goals):

| `<g>` | `value.goal` | errors |
|---|---|---|
| `reach 2.5 h` | `{ type: 'reach', targetValue: 22 }` | |
| `reach 5 m` | `{ type: 'reach', targetValue: 3000 }` | |
| `reach 30s` | `{ type: 'reach', targetValue: 300 }` | |
| `range 7-9 h` | `{ type: 'range', min: 70, max: 324000 }` | |
| `reach 1h30` | `{ type: 'reach', targetValue: 54000 }` | |
| `reach 8 mean` | `{ type: 'reach', aggregation: 'mean', targetValue: 80, scope: 'current' }` | |
| `limit 3 weekly` | `{ type: 'limit', targetValue: 30, direction: 'decrease', cadence: { frequency: 'weekly' } }` | |
| `streak weekly x3 80%` | `{ type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3, rate: 80 } }` | |
| `reach count 10` | `{ type: 'reach', basis: 'count', targetValue: 10 }` | |
| `range field weight 60-70` | `{ type: 'range', basis: 'field', key: 'weight', min: 6000, max: 7000 }` | |
| `reach 5 by 2026-10-31` | `{ type: 'reach', deadline: '2026-10-31T00:00:00.000Z', targetValue: 50 }` (local midnight; GMT on that date) | |
| `reach 5 by 2026-10-31T10:00:00Z` | `{ type: 'reach', deadline: '2026-10-31T10:00:00Z', targetValue: 50 }` (kept verbatim) | |
| `open`, `none` | `null` | |
| `reach` | `{ type: 'reach', targetValue: 0 }` | `Goal: reach needs a number.` |
| `limit daily` | `{ type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }` | `Goal: a limit needs a number.` |

These pin fact 18 (the duration rewrite runs on every goal): in
`2.5 h` the first pass matches `5 h` (a `\b` sits between `.` and `5`) and
writes `18000`, leaving `2.18000`, read as 2.18, so 22 at scale 1;
`range 7-9 h` becomes `7-32400` (the `h` attaches to `9` only).

More goals (generated): `'substrate: number\ngoal: reach 2h 15m per 14d overall from 3 down mean'`
→ `{ type: 'reach', period: 'rolling', rollingWindowDays: 14, scope: 'overall', startValue: 3, direction: 'decrease', aggregation: 'mean', targetValue: 8100 }`;
`'substrate: time\ngoal: reach 10 h sum per week'` →
`{ type: 'reach', aggregation: 'sum', period: 'week', targetValue: 36000 }`.

Bounds, `'substrate: number\ndecimals: 2\nbounds: <b>'` → `config.entry`:
`min 1 · max 10 · step 0.5` → `{ min: 100, max: 1000, step: 50 }`;
`min 1, max 2` → `{ min: 100, max: 200 }`; `MAX 4` → `{ max: 400 }`;
`min x` → absent.

Columns, `'column: <c>\ncolumn: <c>'` → `config.fields` (no errors for any):

| `<c>` | fields |
|---|---|
| `Weight: number kg` | `[{ key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 0 }, { key: 'weight_2', ... }]` |
| `Weight` | `[{ key: 'weight', label: 'Weight', type: 'number', scale: 0 }, { key: 'weight_2', ... }]` |
| `Mood — rating [0 – 10]` | `[{ key: 'mood', label: 'Mood', type: 'rating', min: 0, max: 10 }, { key: 'mood_2', ... }]` |
| `Kind – choice [a, b \| c]` | `[{ key: 'kind', label: 'Kind', type: 'choice', vocabulary: ['a', 'b', 'c'] }, { key: 'kind_2', ... }]` |
| `Time - duration min (1 dp)` | `[{ key: 'time', label: 'Time', type: 'duration', unit: 'min', scale: 1 }, ...]` |
| `Done - toggle required` | `[{ key: 'done', label: 'Done', type: 'toggle', required: true }, ...]` |
| `A - number kg lbs` | `[{ key: 'a', label: 'A', type: 'number', unit: 'kg', scale: 0 }, ...]` |
| `!!! - text` | `[{ key: 'f1', label: '!!!', type: 'text' }, { key: 'f2', label: '!!!', type: 'text' }]` |

Filters, `'substrate: number\nconnection: a.b.c\nfilter: <f>'` → `config.connection.filters`:
`a.b is not x y` → `[{ path: 'a.b', op: 'neq', equals: 'x y' }]`;
`reply is empty` → `[{ path: 'reply', op: 'absent' }]`;
`langs contains en` → `[{ path: 'langs', op: 'contains', equals: 'en' }]`;
`x exists` → `[{ path: 'x', op: 'exists' }]`;
`path value here` → `[{ path: 'path', op: 'eq', equals: 'value here' }]`;
`text is` → `[{ path: 'text', op: 'eq', equals: '' }]`;
` is x` → `[{ path: 'is', op: 'eq', equals: 'x' }]`.

Share, `'substrate: number\nshare: <s>'` → `value.share`:
`off` → `{ enabled: false }`; `on goal` → `{ enabled: true, trigger: 'goal', every: 1 }`;
`every 400 logs` → `{ enabled: true, trigger: 'cadence', every: 365 }`;
`on streak, name only` → `{ enabled: true, trigger: 'streak', every: 1, includeStreak: false }`;
`just the name` → `{ enabled: true, trigger: 'cadence', every: 1, includeStreak: false }`;
`weird` → `{ enabled: true, trigger: 'cadence', every: 1 }`.

Lists and labels (generated):
`'categories: a, b\nc\nchoices: x,y\nvocabulary: z\nsubstrate: list\nlabel: Grey\ncolour: moss\nengagement: default'`
→ errors `['Skipped "c": every line is a key, a colon, then a value.']`,
`value { name: '', description: '', substrate: 'list', inputMethod: null, engagement: '', goal: null, share: null, color: '', config: { categories: ['a', 'b'], vocabulary: ['x', 'y', 'z'] } }`
(`choices` and `vocabulary` merge; the label reads
`single.label ?? single.colour ?? single.color`, so a `label:` line wins
over `colour:` whatever their order: `label: Grey` (no colour) beats
`colour: moss`, and `'substrate: list\nlabel: plum\ncolour: moss'` →
`color 'plum'`);
`'substrate: list\ncolour: MOSS'` → `ok true`, `color 'moss'`,
`config { color: 'moss' }`.
`'input: note\nrollup: Total = a + b\nrollup: = a\nrollup: bad\npreset: = 5\npreset: Big = +2.5'`
→ errors `['Rollup "bad": write it as a name, =, then a sum of columns.']`,
`substrate 'list'` (from the input), `config.presets [{ value: 5 }, { value: 3, label: 'Big', op: 'add' }]`
(scale 0: `2.5` rounds to 3), `rollups [{ key: 'total', expr: 'a + b', label: 'Total' }, { key: 'r2', expr: 'a' }]`.

Errors: `'nonsense\nwhat: ever\ninput: frob\nlabel: teal\ngoal: zoom 4\nrating: high\npreset: oops\nvisibility: secret\nconnection: notanid frob\ncolumn: X - wibble'`
→ 11 errors, each a sentence starting upper-case with no em dash, in
this order (generated; NOT the line order: the line pass reports skipped
and unknown lines, then the single keys are read in a fixed order):

1. `Skipped "nonsense": every line is a key, a colon, then a value.`
2. `Unknown line "what".`
3. `Input: "frob" is not an input this app knows.`
4. `Label: "teal" is not one of the colours.`
5. `Rating: write it as low-high, like 1-5.`
6. `Preset "oops": write it as a name, =, then a number.`
7. `Column "X" has a type this can't read, so it is a number.`
8. `Connection: "notanid" doesn't look like a collection id, like app.bsky.feed.post.`
9. `Connection: "frob" is not a way to count. Use count, unique or sum.`
10. `Goal: "zoom" is not a kind of goal. Use streak, reach, range or limit.`
11. `Visibility: "secret" should be public or unlisted.`
 `parseSpec('')` → `ok false`,
`errors[0]` starts `'No kind of tracker'`.
`'column: Weight - number kg (1 dp) required'` and
`'column: Weight — number kg'` (the old em dash) both read unit `kg`.
`'input: value\ngoal: reach 5 by soon'` → one error.
`specItems(reading)` →
`[{ key: 'name-0', label: 'name', value: 'Reading' }, { key: 'substrate-1', ... 'time' }, { key: 'input-2', ... 'clock' }, { key: 'category-3', ... 'Fiction' }, { key: 'category-4', ... 'Papers' }, { key: 'goal-5', ... 'limit 2h 15m daily' }, { key: 'visibility-6', ... 'unlisted' }]`.
`specVerdict('a: b\n# c\n\nd: e', ['x'])` → `{ total: 2, understood: 1, text: '1 of 2 lines understood' }`;
`specVerdict('').text` → `'Nothing pasted yet'`. `spec.goalLine === goalText.goalLine`.

### 5.5 `trackerPage.js`, `trackerPageLog.js` (`check-trackers.mjs`, F-preview-utc, 234 checks at HEAD)

`T(name)` is the fixture tracker by name, `E(name)` its entries,
`ctx = { trackers, entriesByTracker }`, `now = 2026-10-18T20:20Z`.

Visibility: `visibilityOf(T('Run')).word 'Public'`; `T('Mood')` →
`'Off your profile'`; a space URI → `kind 'space'`, word
`'A private space'`; `{ value: {} }` → `'Off your profile'`.

Head, month, rows:

| Call | Result |
|---|---|
| `heroModel(Run)` label, value, unit, note | `This week`, `14.1`, `of 20 km`, `5.9 km to go this week.`; `progress { value: 14.1, max: 20 }` |
| `monthModel(Run, now, now)` | `done 2,4,7,9,11,15,17`; `meta '47.6 km · 7 days'`; `startWeekday 3`; `today 18`; `hasPrev` true, `hasNext` false |
| `monthModel(Run, [], now, now).meta` | `''` (nothing ever logged: the head and the history say so) |
| `monthModel(Run, [{ value: { date: '2026-09-02', value: 50 } }], now, now).meta` | `'Nothing yet'` (an empty month of a tracker with history) |
| `monthModel(T, [], now, now).meta` for Reading, Garden log, Strength, Stretch, Mood | `''` each (with their entries: `'7h 55m · 10 days'`, `'5 notes'`, `'7 sessions'`, `'13 days done'`, `'Average 3.2 · 17 days'`) |
| `goalRowWords` Run, Water, Mood, Kitchen reno | `20 km a week`, `8 glasses a day`, `No goal`, `null` |
| `askedIn(Run, checkins).words` | `Evening check-in` |
| `askedIn(Reading).words` | `Not in a check-in` |
| `askedIn(Mood).list.length` | `2` (but `.words` `Evening check-in`: the paused one is left out) |
| `heroModel(Water)` | `Today 5 of 8 glasses · 3 glasses to go today.` |
| `heroModel(Kitchen reno, [])` | `5 of 9 · Next: Splashback` (value, then the note up to the first comma) |
| `mainAction(Run)` quick / main labels | `5 km` / `Log Run`; quick `preset` adds: `presetWrite(Run, quick.preset)` → `{ value: 50, opts: { op: 'add' } }`, aria `Add 5 km to Run today` |
| `mainAction(Reading, null)` / with `{ trackerUri: Reading }` | `main.kind 'start'` / `'stop'`; quick `{ kind: 'sheet', label: 'Add past', ariaLabel: 'Add past session for Reading' }` |
| `mainAction(Strength).quick` | `{ kind: 'repeat', label: 'Same again', ariaLabel: 'Same again: Thursday’s session' }` |
| `mainAction(Kitchen reno)` | `Mark Splashback done` |
| `mainAction(Kitchen reno with milestones [])`, `(every milestone done)` | `{ main: null, quick: null, reason: '' }` both (no "Add steps in settings." any more) |
| `mainAction(Weight connected)` | no `main`; `reason` matches `/logs itself/`, never the NSID |
| `historyItems(Run, limit 2)` | `Yesterday 6.1 km` and `Thu 15 8.0 km Hill repeats. Legs gone.` |
| `historyItems(Strength, limit 1)[0].reading` | `Bench 5×5 · 55 kg` |
| `historyItems(T, E, { limit: 4 })` `[day, time, at]` | Run `[Yesterday, '', '']`, `[Thu 15, '', '']` (a number: no `at`); Reading `[Today, '', 17:30]`, `[Today, '', 12:35]`, `[Yesterday, '', 22:00]`, `[Yesterday, '', 15:10]` (the reading carries `17:30 to 18:07`); Strength `[Thu 15, 20:41, 20:41]`, `[Thu 15, 20:40, 20:40]`, `[Mon 12, 20:42, 20:42]`, `[Mon 12, 20:41, 20:41]`; Garden log `[Thu 15, 20:43, 20:43]`, ... |
| every Reading and Strength item, `[day, at].join(', ')` | distinct, each ending `, HH:MM` (`'Thu 15, 20:41'`) |
| `weekStats(Weight)[0].label` | `Average` |
| `historyItems(Run)` before October | `day` contains `Sep`; 2026-10-15 → `Thu 15` |
| `mainAction(Mood).main.label` | `Rate Mood` |
| `mainAction(Stretch, [])` quick | `Mark done`, `pressed false`, aria `Mark done: Stretch today` |
| `mainAction(Stretch, [{ rkey: 'd', value: { date: '2026-10-18', value: 1 } }])` quick | `Done`, `pressed true`, aria `Done: Stretch today. Undo` |
| `askedIn(Mood, [{ name: 'Mood', paused: true }])` | `Mood check-in, paused` |
| `askedIn(Run, [{ name: 'Morning check-in' }])` | `Morning check-in` |
| `askedIn(Run, [Morning, Evening])` | `Morning and Evening` |
| `foreignCopy({ name: 'X', share, engagement: 'mutuals', milestones: [{ trackerUri, done: true, title: 'Step' }] })` | no `share`, no `engagement`, milestone without `trackerUri`, `done false`, `title 'Step'` |

One figure everywhere (Juice: number value L scale 1, reach sum, entries
of 15 on nine days `2026-10-05/06/12..18`): for `period` `day`
(target 20), `month` (1000), all (1000, no period): `tileModel.value ===
heroModel.value` and `rowReading` starts with `${hero.value} of`.
`tileModel(day).note` `'0.5 L to go today'`; all → `'86.5 L to go'`;
Run's tile value `'14.1'`.

A decreasing latest target (Scale: reach latest decrease 700 kg scale 1,
one weigh-in 718 on 2026-10-17, `now 2026-10-18T07:00` UTC): head
`Latest|71.8|of 70 kg|1.8 kg to lose.`; row `71.8 of 70 kg`; tile value
`71.8`; nothing logged → head value `null`; Water's head still `5`. With
any of `{ cadence: daily }`, `{ period: 'day', scope: 'current' }`, both:
`deriveGoalStatus` → `current 71.8`, `met false`; `latestPerDay` false;
`goalScopeOf` null; the same head, row and tile (`71.8|kg`);
`goalRowWords` `'70 kg'`; after a 699 weigh-in today: head
`69.9|At or under 70 kg.`, met true, row `69.9 of 70 kg`. Water with
`direction` removed: `latestPerDay` true, goal row `8 glasses a day`.

Log sheet:

| Call | Result |
|---|---|
| `logDateFor('today', null, now)` / `'yesterday'` / `('pick', '2026-10-14')` / `('pick', '2026-10-19')` | `2026-10-18` / `2026-10-17` / `2026-10-14` / `null` |
| `dayChoiceFor('2026-10-17', now)` | `yesterday` |
| `amountPlan(Run, '2026-10-18')` | `mode 'add'`, `initial 5.9`, picks `5 km, 5.9 km (reaches 20), 10 km` |
| `logLabel('amount', { value: 5.9, unit: 'km', scale: 1, plan })` | `Log 5.9 km` |
| `numberWrite(Run, plan, '2026-10-18', 5.9, '')` | `call 'logNumber'`, `value 59`, `opts.op 'add'`, `opts.date '2026-10-18'` |
| `amountPlan(Run, '2026-10-17')` | hint contains `6.1 km already`; no pick has a `sub` |
| `amountPlan(Weight, today)` | `mode 'set'`, `initial 71.4`, hint matches `Saving changes it` |
| `logLabel('amount', { value: 71.2, unit: 'kg', scale: 1, plan })` | `Set to 71.2 kg` |
| `numberWrite(Weight, plan, today, 71.2)` | `call 'editDay'` |
| `amountPlan(Run, '2026-10-17', { edit: true })` | `mode 'set'`, `initial 6.1` |
| `amountPlan(Water, today)` | `initial 6`, `step 1` |
| `logKindOf` Mood, Garden log, Strength, Reading | `rating`, `note`, `form`, `session` |
| `privacyFor(Run).text` | `Run is public, so this entry and its note will be too.` |
| `privacyFor(Mood).text` | matches `/off your profile.*looked up/` |
| `sheetHeading(Run).description` | `This week: 14.1 of 20 km` |
| `sheetHeading` titles Garden log, Mood, Run | `Add a note to Garden log`, `Rate Mood`, `Log Run` |
| `refusalFor(Kitchen reno)` | matches `/project/` |
| `refusalFor(Run)` | `''` |
| `refusalFor(connected to app.bsky.feed.post)` | contains `Bluesky posts` |
| `loggableTrackers(S.trackers).length` | `9` (the project left out) |
| `numberWrite(Run, { mode: 'set', existing: 8 }, '2026-10-15', 8, '', { seededNote: true }).opts.note` | `''` |
| same without `seededNote` | `undefined` (absent) |
| `presetWrite(Weight, { value: 714, op: 'set' }).opts.op` | `set` |
| `longDay('2026-10-17', 'en-GB')` | `Saturday 17 October` |

States (fixture variants): connected `Posts` → `weekStats` labels
`Total,Best day,Days logged`, `[0].value '12 posts'`; month meta
`'20 posts · 11 days'`; one entry `{ date: '2026-10-18', value: 1, auto: true }`
→ `'1 post'` in week (both rows), month `'1 post · 1 day'`, history
`'1 post'`, head `'1 post · 1 post this week.'`; `askedIn(Posts).never`
true; a space tracker `never` true; Reading `never` false. Journal
variant `Sky` (list choice) → head `unit 'picks'`, note starts
`'Last pick '`, month meta ends `picks`, row starts `'Last pick '`, tile
meta ends `picks this week`; Garden log head unit `notes`; a composer list
with no entries → note `'No entries yet.'`;
`listWords({ substrate: 'list', value: { inputMethod: 'choice' } }).none`
→ `'Nothing picked yet.'`.

A record the store doesn't hold (`missingState(facts, online)`, new;
`check-trackers` "states and loose ends" plus generated, `F = { status,
loadedAt, settledAt }`):

| `facts` | online | Result |
|---|---|---|
| `{ status: 'idle' }`, `{ status: 'loading' }` | true | `wait` |
| `{ status: 'loading' }` | false | `wait` |
| `{ status: 'error' }`, `{ status: 'error', settledAt: 5 }` | true | `failed` |
| `{ status: 'error' }` | false | `offline` |
| `{ status: 'ready', loadedAt: null, settledAt: null }` (a snapshot, its load still out) | true / false | `wait` / `offline` |
| `{ status: 'ready', loadedAt: null, settledAt: 5 }` (its load failed or was partial) | true / false | `failed` / `offline` |
| `{ status: 'ready', loadedAt: 4, settledAt: 5 }` | true / false | `gone` / `gone` |
| `{ status: 'ready', loadedAt: 4 }` | undefined (reads online) | `gone` |
| `{}`, `undefined` | true | `wait` |
| `{ status: 'ready' }` | `null` (reads online) | `wait` |

Someone else's record (`remoteReadFailure(e)`, new; `check-trackers`,
`check-preview-social` and generated; `http(n)` = an `Error` with
`status: n`):

| `e` | Result |
|---|---|
| `http(400)`, `http(404)`, `http(410)` | `missing` |
| `http(408)`, `http(429)`, `http(500)`, `http(502)`, `http(503)` | `failed` |
| `Error('PLC directory lookup failed: HTTP 404')`, `'… HTTP 410'` | `missing` |
| `Error('PLC directory lookup failed: HTTP 503')` | `failed` |
| `Error('Failed to resolve handle old.example.com: HTTP 400')` | `missing` |
| `Error('Unsupported DID method: did:key:z6Mk')`, `Error('No PDS endpoint found for did:plc:x (did:plc:x)')` | `missing` |
| `TypeError('Failed to fetch')`, `SyntaxError('Unexpected token <')`, an error named `AbortError` or `TimeoutError` | `failed` |
| `null`, `undefined`, `{}`, `{ status: '404' }` | `missing` |
| `{ status: 0, message: 'HTTP 502' }` | `failed` (a zero status falls through to the message) |
| `Error('HTTP 4040')`, `Error('HTTP 404x')`, `{ message: 'oops HTTP 200' }` | `missing` (no `\b` after three digits; 200 is an answer) |

The Swift error types (`XRPCError`, `HTTPStatusError`, `URLError`,
`DecodingError`) map onto these rows by 2.5.8's rule; their tests are
written from that rule, not from the JS.

12-screens' spaces bench (`check-spaces.mjs`): a cloned challenge goal
`reach sum 4000` scale 1 km, no cadence → `goalRowWords` `'400 km in all'`;
`reach sum 200 period week scope current` → `'20 km a week'`;
`reach sum 80 cadence daily` → `'8 km a day'`.

### 5.6 `trackerSettings.js` (F-models group "tracker settings", plus generated)

- `goalEquals` treats as equal
  `{ type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' }`,
  the same with `direction: 'increase', basis: 'value', cadence: { frequency: 'weekly' }`,
  and the same keys in another order; NOT equal with `targetValue: 201`.
- `fieldTypeWord({ type: 'toggle' })` `'Yes or no'`; `text` → `'Text'`;
  `null` → `'Number'`.
- `rollupDetail(strength.rollups[0], strength.fields)` → `'Reps × Weight'`.
- `settingsSummary(garden unlisted, [])` ends
  `'nothing logged yet · off your profile'`;
  `visibilityWords({ space: 'at://x', value: { visibility: 'public' } })` →
  `'a private space'`.
- `lockNote(71)` →
  `'Fixed once you log: 71 entries already use it. Duplicate the tracker to start fresh.'`;
  `lockNote(1)` contains `'1 entry already'`.
- `categoryRows(reading, entries, NOW)` → `uncategorised 1`,
  `uncategorisedSeconds 3960`, `weekTotal 7560`; rows carry no `tint`.
- `configLine(kitchen, [], 'project', null, ctx).status` →
  `['3 of 4 done']` when Water's goal is met, else `['2 of 4 done']`;
  `configLine(run, entries, 'number', 'value')` →
  `{ config: ['Number', 'Value', 'km'], status: [] }`;
  `configLine(reading, [], 'time', 'clock').config` →
  `['Time', 'Clock', '3 categories']`.
- Generated: `plural(1, 'entry', 'entries')` `'1 entry'`;
  `plural(1200, ...)` `'1,200 entries'`; `plural(0, 'day', 'days')` `'0 days'`.
  `fieldDetail({ type: 'number', unit: 'kg', scale: 1, step: 5, required: true })`
  → `'kg · step 0.1 · required'` (the step word is `1 / 10 ** scale`, not
  the field's `step`); `{ type: 'choice', vocabulary: ['a', 'b'] }` →
  `'a · b'`; `{ type: 'rating', min: 1, max: 10 }` → `'1 to 10'`.
  `firstEntryDay([{ date: '2026-06-02' }, { date: '2026-07-01' }])` →
  `'Jun 2'` (en-US). `settingsSummary(number value km public, 71 entries from 2026-06-02)`
  → `'Number · km · 71 entries since Jun 2 · public'`.
  `goalScaleOf({ scale: 2 }, { type: 'reach' })` `2`;
  `goalScaleOf({ fields: [{ key: 'w', scale: 1 }] }, { basis: 'field', key: 'w' })` `1`;
  `goalScaleOf({ scale: 2 }, { basis: 'count' })` `0`.

### 5.7 `trackerGlyph.js` (`check-glyphs.mjs`, 29 checks; `check-home`, `check-trackers`)

`N(name, inputMethod = 'toggle', substrate = 'number', icon)` and
`T(value, substrate = 'number')` build `{ uri: 'at://did:plc:x/c/1', substrate, value }`.
`glyphNameFor(t)`:

| Name | Input | Substrate | Icon | Glyph |
|---|---|---|---|---|
| Build raised beds | (none) | project | 🪵 | project |
| Build raised beds | (none) | project | | garden |
| Beds to weed | toggle | number | | garden |
| Weed the flower bed | toggle | number | | garden |
| In bed by 11 | toggle | number | | sleep |
| Bed by 10:30 | toggle | number | | sleep |
| Bedtime | toggle | number | | sleep |
| Naps | counter | number | | sleep |
| Make the bed | toggle | number | | yesNo |
| Made my bed | toggle | number | | yesNo |
| Making the bed | counter | number | | count |
| Bedroom tidy | toggle | number | | yesNo |
| Read before bed | toggle | number | | book |
| Workouts | (none) | dataset | | strength |
| Workout | (none) | dataset | | strength |
| Focus hours | value | number | 🎯 | amount |
| Darts | scorecard | game | 🎯 | trophy |
| Run | | number | 📖 | book |
| Reading | | time | 🏃 | run |
| Lift | | number | 🏋️ | strength |
| Evening jog | toggle | number | | run |
| Garden log | note | list | | garden |
| Sleep | clock | time | | sleep |
| Read every day | | number | | book |
| Lift weights | | number | | strength |
| Brunch | counter | number | | count |
| Already | toggle | number | | yesNo |
| Morning run | | number | 🦄 | run |
| Cycling, Cycle to work, Cyclists, Bike rides, Biking, Swimming, Swims, Night walks, Walk the dog, Walking, Hiking, Hikes, Hike miles | value | number | | run (each) |
| Run | | number | 🚶 | run (equals "Night walks") |
| Sleep cycles | value | number | | sleep |
| Cycle tracking | toggle | number | | yesNo |
| Menstrual cycle | toggle | number | | yesNo |
| Cycle day | counter | number | | count |
| Walkthroughs | counter | number | | count |
| Swimwear | value | number | | amount |
| Posts (connected count) | value | number | 💬 | plug |
| Runs (connected) | value | number | | run |
| Songs played (connected) | counter | number | 💧 | water |
| Thing (a stray `connection`) | | list | | notes |
| Did it | toggle | number | | yesNo |
| Pages | counter | number | | count |
| Km | value | number | | amount |
| Old | timer | number | | amount |
| Energy | rating | number | | rating |
| Practice | clock | time | | time |
| Diary | composer | list | | notes |
| Weather | choice | list | | notes |
| Meals | form | dataset | | form |
| Chess | scorecard | game | | trophy |
| Thing | | number, time, list, dataset, game, project | | amount, time, notes, form, trophy, project |
| Thing | | mystery | | amount |
| Thing | unknown | number | | amount |
| Thing | toString | number | | amount (inherited keys are not answers) |
| Thing | | number | `constructor` | amount |

With a caller kind: `(Pages counter, { kind: 'rating' })` → `count` (the
tracker's input wins); `(Thing, no substrate, { kind: 'rating' })` →
`rating`; `(null, { kind: 'yesno' })` → `yesNo`; `workout` → `form`;
`choice` → `notes`; `(undefined, { kind: 'game' })` → `trophy`;
`(null, { kind: 'nonsense' })` → `amount`. `{ kind: 'project', value: { name: 'Thing' } }`
(the legacy field) → `project`. `null`, `undefined`, `{}` → `amount`.

Emoji edge cases, `E(icon, name = 'Thing')` with `inputMethod 'value'`:

| Icon | Glyph | Note |
|---|---|---|
| `🏋️` U+1F3CB U+FE0F, `🏋` U+1F3CB, `🏋︎` U+1F3CB U+FE0E | strength | variation selectors ignored |
| `⚖️`, `⚖` | weight | |
| `🕯️` | meditate | |
| `✏️` | notes | |
| `⏱️` | time | |
| `♟️` | trophy | |
| `☮️` | meditate | |
| `🏃‍♀️`, `🏃‍♂️`, `🏃‍♀️‍➡️` | run | ZWJ parts |
| `🏋️‍♀️` | strength | |
| `🧘‍♂️` | meditate | |
| `🧑‍🌾`, `👩‍🌾` | garden | the sheaf |
| `👩‍🍳` (name Thing or Bread baking) | amount | no part answers: input method |
| `👨‍👩‍👧` name Family dinner | amount | |
| `👨‍👩‍👧` name Family run | run | then the name |
| `🏃🏽`, `🚴🏼` | run | skin tones |
| `💪🏿` | strength | |
| `🧘🏻‍♀️` | meditate | |
| `🤸🏾‍♂️` | stretch | |
| ` 🏃` | run | a leading space |
| `🙂🏃`, `🙂 🏃` | mood | the first emoji answers |
| `🏃🙂` | run | |
| `1️⃣`, `🇬🇧`, `🏴󠁧󠁢󠁳󠁣󠁴󠁿` | amount | keycap, flag, tag sequence |
| `R` (name Run) | run | a letter is no emoji |
| `''`, `null`, `5` | amount | |

`emojiParts('🧑‍🌾')` → `['🧑', '🌾']`; `emojiParts('🏃🏽‍♀️')` → `['🏃', '♀']`;
`emojiParts('')` and `emojiParts(null)` → `[]`; `emojiParts('🙂🏃')` → `['🙂']`.

Emoji table code points (generated, the keys of `EMOJI_GLYPH` grouped by
glyph, in table order):

```text
run      U+1F3C3 U+1F45F U+1F97E U+1F6B4 U+1F3CA U+1F6B6
water    U+1F4A7 U+1F6B0 U+1F964 U+1FAD7
mood     U+1F642 U+1F60A U+1F600 U+1F603 U+1F604 U+1F610 U+1F641 U+1F614 U+1F60C U+1F970 U+1F60D U+1F929 U+1F622 U+1F61E U+1FAE0
stretch  U+1F938 U+1F9CE U+1F646
strength U+1F3CB U+1F4AA U+1F93E
garden   U+1F331 U+1F33F U+1FAB4 U+1F955 U+1F33B U+1F337 U+1F345 U+1F33E
book     U+1F4D6 U+1F4DA U+1F4D5 U+1F4D7 U+1F4D8 U+1F4D9 U+1F516
meditate U+1F9D8 U+1F56F U+262E
weight   U+2696
sleep    U+1F634 U+1F6CC U+1F4A4 U+1F319
trophy   U+1F3C6 U+1F947 U+1F3C5 U+1F0CF U+1F3B2 U+265F U+1F0A1
project  U+1F528 U+1F6E0 U+1F3D7 U+1F9F1 U+1FAB5 U+1FA9A U+1F527
notes    U+1F4DD U+270F U+1F4D3 U+1F4D4
time     U+23F1 U+23F0 U+231B
```

`colorIdOf`: `{ value: { color: 'brick' } }` → `brick`; `' Slate '` →
`slate`; `'#3E6CA0'` → `slate` (a legacy hex by hue); `'#888888'` →
`grey`; `'grey'` → `grey`; `'teal'` → `grey`; `''`, `{}` value, `{}`,
`null`, `undefined` → `grey`; the raw `'moss'` → `moss`; each of the six
label ids → itself.

Fixture checks (F-preview-utc): Run → `run` (its emoji), Reading → `book`,
`{ number, name: 'Coffee', counter }` → `count`, `{ number, name: 'Evening jog' }`
→ `run`. check-glyphs also asserts, over the preview fixtures, that the
same tracker wears the same glyph on every screen that asks (Home's model,
the check-in card with its card kind, a streak challenge's row, a group
page), that New tracker's preview (`draftAsTracker`) and a settings
preview wear the saved tracker's glyph, and that every onboarding preset
and first-run idea wears the glyph listed in section 2.33.4 / 5.13: port
those as loops over the exported fixtures.

### 5.8 `homeModel.js` (`check-home.mjs`, F-preview-london)

Words:

| Call | Result |
|---|---|
| `greetingFor` 07:30, 11:59 / 12:00, 17:59 / 18:00, 23:30 | `Good morning` / `Good afternoon` / `Good evening` |
| `partOfDay(00:10)` | `morning` |
| `dateLine(2026-10-18T20:20, 'en-GB')` | `Sunday 18 October` |
| `dateLine(Invalid Date)` | `''` |
| `timeWords` 0, 40 / 60, 80 / 120 / 200 | `Under a minute` / `About a minute` / `About 2 minutes` / `About 3 minutes` |
| `streakText({ length: 23, unit: 'day' })`, `({ 6, 'week' })`, `({ 0 })`, `(null)` | `23-day streak`, `6-week streak`, `''`, `''` |
| `listWords` `['Water']`, `['Water', 'Run']`, `['Water', 'Run', 'Mood']`, `[]` | `Water`, `Water and Run`, `Water, Run and Mood`, `''` |
| `ordinal` 1 2 3 4 11 12 13 21 22 | `1st 2nd 3rd 4th 11th 12th 13th 21st 22nd` |
| `randomStretch({ from: '10:00', to: '20:00' }, 3, 1)` | `{ from: '10:00', to: '13:20' }` |
| `randomStretch(same, 3, 3)` | `{ from: '16:40', to: '20:00' }` |
| `randomStretch(null, 2, 2)` | `{ from: '15:00', to: '20:00' }` |
| `randomStretch({ from: '22:00', to: '02:00' }, 2, 2)` | `{ from: '00:00', to: '02:00' }` |
| `visibilitySentence` Mood off + Run | `Mood is off your profile. The rest is public.` |
| Mood, Sleep off + Run | `Mood and Sleep are off your profile. The rest is public.` |
| Run only | `All of these are public.` |
| Mood only (off) | `Mood is off your profile.` |
| Mood, Sleep (both off) | `All of these are off your profile.` |
| `[]` | `''` |
| `spaceSentence(['Resting pulse'])` | `Resting pulse is in a private space.` |
| two names | `Resting pulse and Crew km are in private spaces.` |
| four | `4 of these are in private spaces.` |
| `friendsCountText(3)` / `(1)` | `3 people checked in today` / `1 person checked in today` |
| `remindsHere({ count 2 week }, { remind: true })` | `false` |
| `remindsHere({ times 1 }, { remind: true, times: ['07:00'] })` / without `remind` | `true` / `false` |
| `remindsHere({ times 1 }, { remind: true, times: ['07:00'] }, false)` / `(…, 'yes')` | `false` / `false` (only a strict `true` is live) |
| `remindsHere({ random 2 }, { remind: true }, true)` | `true` |
| `daysFmt` 0, 1, 1.4, 2.5, 5, `'3'`, `null`, `undefined`, -1 | `0 days`, `1 day`, `1 day`, `3 days`, `5 days`, `3 days`, `0 days`, `0 days`, `-1 days` |
| `FRIENDS_FAILED` | `Friends’ check-ins didn’t load just now.` |

`rankLine(ranked, v, fmt, unit)` (rewritten since 80b1978; `line(v, rows,
unit) = rankLine(rankRows(rows, v), v, fmtFor(v, 'reach'), unit)`, 06's
`rankRows`/`fmtFor`; `km` = `{ substrate: 'number', template: { unit: 'km',
scale: 1 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 1000 } }`):

| Call | Result |
|---|---|
| `line(km, [{ 52 }, { you, 47.6 }, { 58.3 }], 'km')` | `4.4 km to 2nd.` |
| `line(km, [{ 52 }, { you, 60 }], 'km')` | `8.0 km ahead of 2nd.` |
| `line(km, [{ you, 5 }], 'km')`, `line(km, [{ 5 }], 'km')` | `''`, `''` (alone; not on the board) |
| `line(km, [{ 10 }, { 10 }, { you, 7 }], 'km')` | `3.0 km to 1st.` (two tied above share 1st) |
| `line(km, [{ you, 10 }, { 10 }], 'km')` | `Level with 1st.` |
| `line(km, [{ you, 10 }, { 10 }, { 4 }], 'km')` | `6.0 km ahead of 3rd.` |
| streak `{ goal: { type: 'streak' } }`: `rankLine(rankRows([{ 7 }, { you, 5 }]), v, daysFmt, '')`; `[{ 6 }, { you, 5 }]` | `2 days to 1st.`; `1 day to 1st.` |
| limit `{ goal: { type: 'limit', targetValue: 2, cadence: daily }, template: { unit: 'coffees' } }`: `[{ you, 5 }, { 3 }]`; `[{ you, 3 }, { 5 }]` | `2 coffees to 1st.`; `2 coffees ahead of 2nd.` |
| decreasing reach (kg scale 1, target 700): `[{ 80.2 }, { you, 78.5 }]`; `[{ you, 81 }, { 78.5 }]` | `1.7 kg ahead of 2nd.`; `2.5 kg to 1st.` |
| time `{ substrate: 'time', goal: reach sum 36000 }`: `[{ 5400 }, { you, 3000 }]`, unit `'h'` | `40m to 1st.` (a duration, no unit) |
| check-preview-social: the Autumn kilometres public board | `4.4 km to 2nd.` |

`dueSoon` (new; check-home "due soon", `artboard` built 2026-10-18T14:00,
`top = soonestCheckin(...)`, the evening asks at 20:30):

| `now` | `top.next.state` | `dueSoon(top.checkin, top.next, now)` | Home |
|---|---|---|---|
| 19:00, 19:29 | `upcoming` | `false` | hero `null`, upcoming `headline 'Next at 20:30'` |
| 19:30, 19:31, 20:20, 20:29 | `upcoming` | `true` | hero `evening`, `soon true`, `subtitle 'At 20:30 · 6 to go'` |

Generated: a random check-in `{ state: 'upcoming', date: today, at: 20:30 }`
at 20:20 → `false`; `{ state: 'due', … }` → `false`; tomorrow's 00:10 at
23:40 → `false`; an `at` 20:00 already past at 20:20, still `upcoming` →
`true`; exactly 60 minutes away → `true`, 60 minutes and 1 ms → `false`;
`next` null or `at` null → `false`.

Reminders that can't reach this device (`remindersLive: false`, every
other input the bench's): `artboard` read 14:00 → upcoming line
`'6 trackers, about 2 minutes. You can start it early.'` (with it live:
`'… This device will remind you, or start it early.'`); `evening:done`
built 21:14 read 21:40 → `'2 trackers, under a minute.'`; `random-due` at
09:00 with the mood check-in set to remind → `'The first moment comes between 10:00 and 13:20, or answer now.'`
(live: `'This device reminds you between 10:00 and 13:20, or answer now.'`),
`headline 'Later today'`.

`friendsToday(items, 2026-10-18T20:20, 'me')` with mira (Run 84 scale 1
km at 19:50; Water 8 at 20:12 and 7 at 20:05, same `trackerUri`), sam
(Reading time 4200 at 19:15), jonas (yesterday), me: people
`['mira', 'sam']`; mira `what 'Run 8.4 km, Water'`, `time '20:12'`;
sam `what 'Reading 1h 10m'`.

`friendsQuiet` with `base = { configured: true, following: 3, loading: false, people: [] }`:
`configured false` → `Friends’ check-ins are coming online.`;
`following 0` → `Follow people to see their check-ins here.`;
`online false` → `Friends’ check-ins load when you’re online.`;
`loading true` → `null`; `base` → `Friends’ check-ins are coming online.`;
`live true` → `No one you follow has checked in today.`; a person → `''`;
a person with `online false`, `loading true` or `failed true` → `''`
(people already read stay); `failed true` (with or without `live`) →
`Friends’ check-ins didn’t load just now.`; `failed` and `online false`
→ `Friends’ check-ins load when you’re online.`; `failed` and `loading`
→ `null`; `configured false` or `following 0` with a person → their
lines as above (they come first).

`pickChallenge` (now 2026-10-18T20:20): participations in `a` (Oct 1 to
31), `b` (Oct 1 to 25), `d` (ended Sep 30) → `b`; only `d` → `null`; none
→ `null`.

D1 (variant `artboard`, built and read 2026-10-18T20:20):

- hero: `name 'Evening check-in'`, `state 'due'`, `remaining 6`,
  `line 'About 2 minutes'`,
  `lineDesktop 'About 2 minutes. It asks at 20:30, or start now.'`,
  `streak '23-day streak'`, queue
  `Water, Stretch, Mood, Run, Strength, Garden log` with colours
  `slate, moss, plum, brick, kraft, mustard`, `startable true`; `others`,
  `catchUps` `[]`; `lastNight null`; `pendingWord 'tonight'`.
- so far today: `Meditate: Done · 07:12`, `Weight: 71.4 kg · 07:05`,
  `Reading: 1h 06m`; glyphs `meditate, weight, book`; `newWeek` `[]`.
- ledger: day shorts `Mon 12, Tue 13, Wed 14, Thu 15, Fri 16, Sat 17, Today`;
  groups `Evening check-in`, `Morning check-in`, `Not in a check-in` with
  rows `[Water, Stretch, Mood, Run, Strength, Garden log]`,
  `[Meditate, Weight]`, `[Reading]`; footnote
  `Mood is off your profile. The rest is public. Dashed days are still to come tonight.`,
  `footnoteKind 'off-profile'`; Mood `offProfile` true, Run false.
- This week: Water `4 days at 8`, Stretch `5-day streak`, Mood
  `Average 3.3`, Run `14.1 of 20 km`, Strength `2 of 3`, Garden log
  `2 notes`, Meditate `13-day streak`, Weight `−0.4 kg` (U+2212),
  Reading `4h 31m`.
- cells (`kind:text`): Water `value:8, value:7, value:8, value:6, value:8, value:8, partial:5`;
  Stretch `nothing, done, done, done, done, done, pending`; Run
  `nothing, nothing, nothing, value:8.0, nothing, value:6.1, pending`;
  Garden log `nothing, note, nothing, note, nothing, nothing, pending`;
  Meditate all `done`; Weight last `value:71.4`; Reading
  `value:40m, nothing, value:55m, value:30m, nothing, value:1h 20m, value:1h 06m`.
  Stretch `cells[0].sr 'Not done'`, last `sr 'Still to come tonight'`;
  `words.pending 'Still to come tonight'`.
- `hero.streakRkey === lastFinishedRkey(records, 'evening')` and contains
  `2026-10-17`; `lastFinishedRkey([], 'evening') === null`.

D1b (variant `evening:done`, built 2026-10-18T21:14, read 2026-10-19T07:30):

- one catch-up: `title 'One left from last night'`,
  `text 'Garden log is open until noon, and will be dated Sunday.'`,
  `color 'mustard'`, `reason 'later'`, `id 'evening'`, `date '2026-10-18'`,
  an `rkey`; hero `Morning check-in`, `remaining 2`, `line 'Under a minute'`,
  `streak '24-day streak'`, queue `Meditate, Weight`; `others []`;
  `pendingWord 'today'`.
- new week: `Run: 0 of 20 km · last week 20.0`, `Strength: 0 of 3 · last week 3`;
  last night `title 'Last night'`,
  `subtitle 'Evening check-in · 5 answered · 21:14'`; so far `[]`.
- ledger: `days[0].short 'Today'`; Run's other six cells `future`;
  Meditate's first `pending`; first group `Morning check-in`; Reading's
  first cell `future` with `sr 'Nothing yet'`; Run summary `0 of 20 km`;
  Water `0 days at 8`.
- read at 12:30 instead: no catch-ups, `lastNight null`.

Other states (same file; the variant and moments are in the script):

| State | Result |
|---|---|
| artboard read Monday 09:00 (evening never started) | catch-up `reason 'unfinished'`, `title '6 left from last night'`, `text 'Evening check-in is open until noon, and will be dated Sunday.'`, not also a row; after Let it go: gone, hero `Morning check-in` with the same streak |
| the only check-in left unfinished | hero `state 'catchup'`, `catchUp true`, `remaining 6`, `line 'Open until noon, and dated Sunday.'`, `date '2026-10-18'`; `catchUps []`; `pending.size 6`; `whenAsked(pendingAt, Run) 'Tonight'`; `pendingWord 'tonight'` |
| nothing due at 14:00 | `hero null`; upcoming `state 'upcoming'`, `headline 'Next at 20:30'`, `line '6 trackers, about 2 minutes. This device will remind you, or start it early.'`, `startable true`, streak `23-day streak`; today todo `Stretch, Mood, Run, Strength, Garden log`, done `Meditate, Weight, Water, Reading` |
| done for the day | upcoming `headline 'Tomorrow at 07:00'`, `startable false`, `line '2 trackers, under a minute. This device will remind you.'`; `pending.size 0` |
| reminders off | `'6 trackers, about 2 minutes. You can start it early.'`; done: `'2 trackers, under a minute.'` |
| a random moment waiting | hero `Mood check-in`, `state 'waiting'`, `remaining 1`; others `[['Evening check-in', 'At 20:30 · 6 to go']]`; ledger first group `Mood check-in` |
| a weekly count on a Monday | row `state 'partial'`, `subtitle '0 of 2 this week'`, `startable true`; with its tracker logged today: no row |
| a count check-in alone | hero `state 'partial'`, `headline '1 of 2 this week'`, `line 'Under a minute. Any time this week.'` |
| in progress | hero `state 'due'`, `remaining 4`, `startLabel 'Continue'`, queue `Mood, Run, Strength, Garden log`; so far `Meditate, Weight, Water, Stretch, Reading` |
| no check-ins (D-15) | `hasCheckins false`, `hero null`, `upcoming null`, one ledger group with no title, footnote `Mood is off your profile. The rest is public.`, today todo + done = 9 |
| every check-in paused | `hero null`, `allPaused true` |
| row readings (Sunday) | Meditate `13-day streak`, Stretch `5-day streak`, Reading `1h 06m today`, Mood `Not rated yet · off your profile`, Water `5 of 8 today`, Weight `71.4 kg today` |
| `trackerSubtitle(Weight)` Monday / Wednesday | `Last 71.4 kg yesterday` / `Last 71.4 kg on Sun 18` |
| `trackerSubtitle(Stretch)` Monday | `Not done yet` |
| `trackerSubtitle(Mood, { offProfile: false })` | `Not rated yet` |
| Weight in a space | `71.4 kg today · private space` |
| auto-tracked | never in todo or done; `steadySplit(base, new Map())` = base; a pressed row keeps its place while pinned |
| ledger caption | `Every tracker, Monday to Sunday`; with a space tracker `Your trackers outside spaces, Monday to Sunday` |
| empty input | `hasCheckins false`; `soFarToday({ now })` `[]`; `newWeekReadings` `[]`; `todayTrackers` `{ todo: [], done: [], all: [] }`; `steadySplit(null, null)` `{ todo: [], done: [] }`; `weekLedger({ now }).empty` true; `friendsToday(null, now)` `[]`; `homeCheckins({ config: null, now: Invalid })` `hasCheckins false` |
| Monday morning Run | `trackerSubtitle` `0 of 20 km`; new week `0 of 20 km · last week 20.0`; Sunday `14.1 of 20 km` |
| let go (route) | before: `['resume', '2026-10-18']`; after: `['start', '2026-10-19']`; Home has no evening catch-up, hero `Morning check-in` |
| let go + Later | no "later" card; `laterWithLetGo(laterFor, letGo)('evening', '2026-10-18')` `[]`, `('morning', ...)` `[]`, with an empty set → `[garden]` |

### 5.9 Board groups, tiles and rows (`check-trackers.mjs`, F-preview-utc)

Rows (`rowReading(T, E, { now, ctx })`):

| Tracker | Row |
|---|---|
| Water | `5 of 8 glasses` |
| Stretch | `5-day streak` |
| Mood | `Not rated yet · off your profile` |
| Run | `14.1 of 20 km this week` |
| Strength | `2 of 3 sessions this week` |
| Garden log | `Last note Thursday` |
| Reading | `1h 06m today` |
| Kitchen reno | `5 of 9 steps` |
| Meditate | `13-day streak` |
| Weight | `71.4 kg today` |
| Reading, running 42 min (`liveSeconds 2520`) | `Running · 42m` |
| Run archived | starts `Archived` |

Groups: `checkinGroups(...)` titles
`Evening check-in | Morning check-in | Not in a check-in`; evening
`meta '20:30 · 6 to go'`, `state 'active'`; morning
`meta 'Done 07:12 · 2'`, `doneAt '07:12'`; evening trackers
`Water,Stretch,Mood,Run,Strength,Garden log`; the rest
`Reading,Kitchen reno`; `countTrackers` 10 (Mood in two counts once).
`checkinGroups({ checkins: null })` → one group, `title null`, 10
trackers. `filterGroups(groups, 'garlic')` → 0; `'slugs'` → 1 (Garden
log's description). `folderGroups(trackers, folders)` →
`Body:7,Home:3`; a space descriptor folder never groups.

Folders on the list (`{ withEmpty: true }`, adding `Later` (empty) and
`Old` (only an archived member)): board leaves both out; list keeps
`Later` with `trackers []`, `empty 'Nothing in it yet.'`, `Old` with
`empty 'Its trackers are archived.'`, order `Body,Home,Later,Old`; a loose
tracker → last group `kind 'none'`, `title 'In no folder'`; no folders →
one group `title null`; a tracker in two folders counts once.
`folderPickList` drops space and archived trackers.
`folderMembersToSave(['c1', 'a', 'chal', 'b'], ['b', 'a', 'n'], ['a', 'b', 'n'])`
→ `b,a,n,c1,chal`; `folderMembersToSave([], ['a', 'a', ''], ['a'])` →
`a`; `moveMember(['a', 'b', 'c'], 'c', -1)` → `a,c,b`;
`moveMember(['a', 'b'], 'a', -1)` → the same array.

Tiles (`tileModel(T, E, { now, ctx })`):

| Tracker | Tile |
|---|---|
| Run | `kind 'bars'`, `value unit` `14.1 of 20 km`, `chart.pending 5.9`, non-null values `8,6.1` |
| Water | `ring`, `chart 5/8`, `action.kind 'step'` |
| Stretch | `boxes`, `5 days running`, days `missed,done,done,done,done,done,pending` |
| Mood | `line`, `meta 'Average 3.3 · not rated today'`, `metaShort 'Average 3.3'` |
| Strength | `session`, rows `Squat 5×5 · 80 kg | Bench 5×5 · 55 kg`, `meta '2 of 3 this week'` |
| Garden log | `quote`, `chart.when 'Thursday'` |
| Weight | `trend`, `meta '−0.6 kg this month'` |
| Reading | `split`, `value '4h 31m'` |
| Kitchen reno | `steps`, `caption 'Next: Splashback'` |
| Run, `weekOffset -1` | `chart.pending false`, `value '19.8'` |

### 5.10 Charts and boards (F-models group "charts"; `check-journalboard.mjs`; `check-sharing.mjs`)

`charts.js` (F-models):

- `computeStat('rate', projectSeries('number', E(floss), floss).entries, 0, '', floss).sublabel`
  → `'2 of 3 days met'`.
- `hasReading([{ empty: true }, { empty: false }])` true; all empty false.
- `CELL_ROLES` `['solid', 'mark', 'mid', 'soft']`;
  `cellTint(v, top)` for `[0,10] [null,10] [5,0] [10,10] [8,10] [6,10] [3,10] [1,10]`
  → `null, null, solid, solid, solid, mark, mid, soft`.
- `TYPE_WORDS('list', 'line')` ids `heatmap, line, bar, stat, distribution`;
  `TYPE_WORDS('number', 'area')` includes `area`.
- `datasetSources(strength)` ids `count, field:reps, field:weight, rollup:volume`.
- `chartableTrackers([...trackers, run in a space])` = the live
  number/time/list/dataset trackers (no games, projects, archived, space).
- `widgetConfig({ type: 'bar', rangeDays: 90, period: 'month', aggregation: 'mean', showGoal: true })`
  → `{ rangeDays: 90, period: 'month', aggregation: 'mean', showGoal: true }`;
  `({ type: 'stat', stat: 'best', isDataset: true, source: 'field:weight' })`
  → `{ stat: 'best', basis: 'field', fieldKey: 'weight' }`;
  `({ type: 'heatmap' })` → `{ rangeDays: undefined }` (one key, value
  undefined: Swift `[:]` after dropping it); `({ type: 'distribution', isDataset: true })` → `{}`.
  `sourceOf({ basis: 'rollup', fieldKey: 'volume' })` → `rollup:volume`;
  `sourceOf({})` → `count`.
- `widgetModel` (`w(type, tracker, config, title)`):
  stat total over Run → `kindWord 'Total'`, `scope null`,
  `headline.value '26.8'`, `body null`, `share.valueText '26.8 km'`;
  bar week sum showGoal over Water → `kindWord 'Weekly bars'`,
  `scope null`, `body.kind 'bars'`, `body.goal 8`; bar `rangeDays 30` →
  `scope '30 days'`; distribution over Reading → `kindWord 'Categories'`,
  `body.kind 'distribution'`, `valueKey 'seconds'`, `isTime`; over Meals
  → `body.data[0].label 'Curry'`; heatmap `rangeDays 10` over Garden →
  `body.kind 'heatmap'`, `weeks 4`, `kindWord 'Calendar'`; line titled
  `Body` over Weight → `heading 'Body'`, `kindWord 'Days'`,
  `body.kind 'days'`, not `area`; area over the archived `Old` with no
  entries → `body.kind 'empty'`; a deleted tracker → `missing`,
  `body.kind 'missing'`, text mentions `tracker`, no em dash; stat total
  over Reading → `headline.value '2h 06m'`, `share.valueText '2h 06m'`;
  `m3.body.format(3960)` and `m3.fmt(3960)` → `1h 06m`.
- Generated: `rangeWord` 7, 30, 90, 180, 365, 0, undefined, 45 →
  `7 days, 30 days, 90 days, 6 months, 1 year, all time, all time, 45 days`;
  `capBars(0..13)` → `{ rows: [2..13], of: 14 }` (the last 12);
  `goalLineOf({ target: 8 })` → 8, `goalLineOf(null)` → null;
  `emptyDayValue` counter 0, toggle 0, value null, time null;
  `splitWord('time')` `Categories`, `splitWord('list')` `Choices`.

`dashboard.js` (`check-journalboard.mjs`, 233 checks; `list` = boards
`b1` (oldest), `b2` "Garden", `b3` archived "Old"):

- `liveBoards(list)` rkeys `b1, b2`; `boardOptions` first
  `{ value: DEFAULT_BOARD, label: 'Your trackers' }`, 3 options;
  `boardForKey(list, 'b2').value.title 'Garden'`; by URI `b1`; `b3`, `''`,
  `nope` → `null`; `boardName` of a blank title `Untitled board`.
- `boardNameError`: `''` and 201 characters → not empty; 200 → `''`;
  `' garden '` → taken (any case); `'Garden'` for its own URI → `''`;
  `'Old'` (archived) → `''`; `'your trackers'` → taken.
- `deleteBoardWords(garden, 5)` → `title 'Delete Garden?'`, text starts
  `'Its 5 charts go with it.'`; 1 → starts `'Its chart goes'`; 0 → starts
  `'It has no charts.'`.
- `boardCharts(d, widgets)` → listed order, a missing one dropped, an
  unlisted one of this board after (`w2, w1, w3`); no board → `[]`.
- `moveChart(['a', 'b', 'c'], 'b', -1)` → `b,a,c`; `('b', 1)` → `a,c,b`;
  the ends and an unknown chart unchanged; `placeChart(['a', 'b', 'c', 'n'], 'n', 1)`
  → `a,n,b,c`; `placeChart(['a', 'n'], 'n', 9)` → `a,n`.
- `chartPickList` → `Garden log, Mood, Resting pulse, Run` (by name);
  `archivedChartable` of the same list → `1` (generated);
  `chartRefusal(run, publicBoard)` `''`; a space tracker on a public board
  → mentions `private space` and `yet`, not `same space`; the same space →
  `''`; a project → mentions `project`; archived → `archived`; `null` → not empty.
- `defaultDraft`: Run (weekly sum) → `bar`, `showGoal`; Mood (rating) →
  `line`, `rangeDays 30`; Water (count) → `heatmap`; Weight (measure) →
  `line`; Reading (time) → `bar`; Garden (list) → `heatmap`; Strength →
  `source 'rollup:volume'`.
- `draftFields`: a blank name → no `title`; Run bars →
  `config { period: 'week', aggregation: 'sum', rangeDays: 90, showGoal: true }`;
  no goal → no `showGoal`; a stat → only `stat: 'average'`; a dataset →
  `basis 'rollup'`, `fieldKey 'volume'`; all time → no `rangeDays`.
  `draftFromWidget` round-trips (`bar`, `week`, 90, `showGoal`, title
  `Run km`); a heatmap with `config {}` → `rangeDays 0`.
  `chartKinds()` → `line, bar, heatmap, stat`; `chartKinds('area')`
  includes `area`. `sourceOptions(strength)` →
  `count,field:sets,field:reps,rollup:volume`.
- `widgetTile`: Run bars 90 days week sum showGoal → `chart.kind 'bars'`,
  1 to 12 values, `goalTop` in 0...100, `value '300'`, `unit 'km'`,
  `note 'total, the last 90 days'`, `meta 'Each week'`, `wide`, alt starts
  `'Each week, total:'` and includes `'Goal 20 km'`; Mood line 30 days →
  `chart.kind 'line'`, `min 1`, `max 5`, `value '3.3'`,
  `note 'average, the last 30 days'`, 30 values; Water heatmap 90 days →
  13 weeks of 7, steps include 4 and 2, future cells `step null`,
  `meta ''`, `note 'total, the last 90 days'`, `kindWord 'Calendar'`, bars'
  `kindWord 'Bars, each week'`, alt starts `'Calendar of 13 weeks: 20 of'`
  and ends `', the most 8 glasses in a day'`, not `deskWide`; a Garden log
  heatmap of 30 days with one note on each of three days → alt matches
  `/^Calendar of \d+ weeks: 3 of \d+ days logged$/` (no "the most 1
  entries"); an all-time heatmap is `deskWide`; Weight line →
  `value '71.5'`, `note 'latest'`, gaps for unlogged days; Reading stat
  total titled `Reading time` → `value '3h 18m'`, `unit ''`, `chart null`,
  `note 'total, all time'`; Strength volume bars → `value '50'`, note
  starts `total`; Garden line with no entries → `chart null`,
  `note 'Nothing logged yet.'`, `value ''`; a deleted tracker → `missing`,
  `heading 'Old run'`, note mentions `deleted`.
  `heatmapColumns([{ key: 'a', weekday: 0, value: 0 }, { b, 1, 1 }, { c, 2, 2 }, { d, 3, 3 }, { e, 4, 4 }]).cols[0].map(c => c.step)`
  → `[null, 1, 2, 3, 4]` (quarters of the busiest day); in the Water tile a
  day of 8 (of 8) is step 4 and a day of 4 is step 2.
- Rate: `ratePeriod(water)` `day`; Water rate → `met 2, of 4` (today
  not yet), `met 3, of 5` once today is met; the tile `value '50'`,
  `unit '%'`, `note '2 of 4 days met'`; `ratePeriod(run)` `week`, Run
  `met 2, of 3`; Strength (weekly streak) `week`; Weight, Mood, Garden →
  `null`; a running total → `null`; `statOptions(weight)` has no `rate`;
  `statOptions(run)` rate label `Weeks the goal was met`; a stored rate
  without a goal → `value ''`, note mentions `no goal`, and
  `draftFromWidget` edits it as `stat 'total'`; a time tracker's rate
  keeps `%` (`value '100'`).
- `phoneSpans([true, false, false, true])` → `[2, 1, 1, 2]`;
  `[true, false, true]` → `[2, 2, 2]`; `[false, false, false]` →
  `[1, 1, 2]`; `[]` → `[]`.
- `lineGoalTop(5, 0, 10)` 50; `(10, 0, 10)` 10; `(0, 0, 10)` 90;
  `(3, 3, 3)` 50; `(null, 0, 1)` null. `barGoalTop(20, 40)` 50;
  `(40, 40)` 0; `(80, 40)` 0; `(5, 0)` null.
- A figure is as of the `now` given (a toggle with a daily streak, done
  each of the 5 days up to NOW, stat `streak`): at NOW `'5'`; a week later
  (`+7` days, 12:00) `'0'`; two days back (21:00) `'3'`; a 7-day line a
  week later reads `Nothing logged yet.`

`check-sharing.mjs`: `chartSharePayload(runChart).message` starts with
`${widgetTile(runChart, run, entries).heading}: ${...value}` (the tile's
figure); the board post lists only public charts and names `Mood` in
`omitted`.

### 5.11 `exportData.js` (generated, London; `check-you.mjs`; `check-timeprojgame.mjs`)

Generated CSVs (`trackerCsv(tracker, entries)`, London):

```text
time { name Reading }, entries:
  { date 2026-10-18, startedAt 2026-10-18T07:20:00.000Z, endedAt 2026-10-18T07:45:00.000Z, value 1500, choice Fiction, note 'He said "hi", then\nleft' }
  { date 2026-10-18, createdAt 2026-10-18T09:00:00.000Z }          (no start: createdAt stands in; no value, no end)
→
date,startedAt,endedAt,durationSeconds,category,note
2026-10-18,2026-10-18T07:20:00.000Z,2026-10-18T07:45:00.000Z,1500,Fiction,"He said ""hi"", then
left"
2026-10-18,2026-10-18T09:00:00.000Z,,,,

list { name Garden }, entries:
  { date 2026-10-17, createdAt 2026-10-17T17:40:00.000Z, title 'Beds, south', note Mulched, choice '' }
  { date 2026-10-17 }                                               (no createdAt: no time)
→
date,time,title,text,choice
2026-10-17,18:40:00,"Beds, south",Mulched,
2026-10-17,,,,

dataset { fields: lift text, w number scale 1, k choice }, entry:
  { date 2026-10-17, createdAt 2026-10-17T19:15:00.000Z, fields [lift text Squat, w value 825, k choice Gym], note ok }
→
date,time,lift,w,k,note
2026-10-17,20:15:00,Squat,82.5,Gym,ok

number { scale 2, unit kg }, entries:
  { date 2026-10-15, value 7150, note 'a,b', auto true, backfill true }
  { date 2026-10-16 }                                               (no value prints 0)
→
date,value,unit,note,auto,backfill
2026-10-15,71.5,kg,"a,b",true,true
2026-10-16,0,kg,,,

project { milestones [B order 1, A order 0 done] }, no ctx → steps in order:
title,done,linkedTrackerUri
A,true,
B,,
```

The `time` column is the LOCAL clock time of `createdAt` (`HH:mm:ss`,
BST in October); the session columns are the stored ISO strings verbatim.

`exportDocument(state, now)` key order (generated, exact):
`exportedAt, trackers, entriesByTracker, folders, challenges,
participations, follows, likes, blocks, dashboards, widgets, preferences,
profile, progress, referral, runningTimer, checkins, checkinRecords`.

check-you (F-preview-london): every key of the store state is in the
document; `exportedAt === now.toISOString()`; `blocks.length 2`;
`profile.value.displayName 'Alex Rivera'`; `checkinRecords` non-empty;
an empty state → `trackers []`, `entriesByTracker {}`, `preferences null`,
`runningTimer null`; the JSON never contains `"times":`, `"window":`,
`"remind":` or `"later":` (device settings stay on the device, D-1).
A state with a clock running and no category or note (JS-run):
`exportDocument({ runningTimer: { trackerUri: u, startedAt: '2026-10-18T19:00:00.000Z', category: null, note: null } }, now).runningTimer`
→ `{ trackerUri: u, startedAt: '2026-10-18T19:00:00.000Z', category: null, note: null }`, all four keys
(Swift: `StoreSnapshot(runningTimer: RunningClock(trackerUri: u, startedAt: "2026-10-18T19:00:00.000Z"))`);
with `category: 'Novel'` → `category: 'Novel', note: null`.
A game CSV: header
`date,startedAt,endedAt,opponent,result,score,opponentScore,rounds,note`,
first row `2026-10-17,2026-10-17T19:00:00.000Z,2026-10-17T20:10:00.000Z,Sam,win,21.5,17.5,2,`
(scale 1: 215 stored is 21.5); cricket columns 5 to 7 → `40, 0, 2`;
a number row `2026-10-15,8,km,,,`.

check-timeprojgame (project CSV with ctx): steps `b 'Second'` (order 1,
done) and `a 'Run 5 a week'` (order 0, linked to a Run with `reach sum 5
week current` and 6 logged on 2026-10-18), with
`{ trackers: [linkedTo], entriesByTracker, now }` →
line 1 `Run 5 a week,true,at://did:plc:x/to.atpota.tracker.number/run`,
line 2 `Second,true,`; without ctx line 1 starts `Run 5 a week,,`.

### 5.12 `emojiSearch.js` (generated)

`searchEmojis(q)` → `total` and the first emojis:

| Query | Total | First |
|---|---|---|
| `run` | 10 | 🏃 🏃‍♂️ 🏃‍♀️ 🏃‍➡️ 🏃‍♀️‍➡️ 🏃‍♂️‍➡️ 🎽 👟 |
| `water` | 16 | 💧 🤽 🤽‍♂️ 🤽‍♀️ 🐃 🌊 🔫 🚿 |
| `money` | 17 | 💰 🤑 💸 🫰 🧧 💎 🪙 🪎 |
| `zin` | 0 | |
| `high five` | 4 | ✋ 🫷 🫸 🙏 |
| `sad` | 20 | 💧 😥 😔 😪 😕 😟 🙁 ☹️ |
| `💧` | 1 | 💧 |
| `🏃‍♀️` | 1 | 🏃‍♀️ |
| `x` | 20 | 🩻 ✖️ ❌ ❎ 🇽🇰 😍 😘 😗 |
| `'  '` | 0 | |
| `don't` | 5 | ⌛ ⏳ ✅ ☑️ ✔️ |
| `café` | 0 | |

`suggestEmojis(text)` (limit 12):

| Text | Suggestions |
|---|---|
| `Zine Time · how much time I spend on zine work` | ⌚ 👷 ⏱️ 👷‍♂️ 🕰️ 👷‍♀️ ⌛ 💦 ... |
| `Water` | 💧 🤽 🤽‍♂️ 🤽‍♀️ |
| `Daily habit tracker log` | 🎯 🏃 📚 💧 😴 🧘 💪 💰 ✍️ 🎸 🥗 🔥 (no word matches: `SUGGESTED_EMOJIS`) |
| `''` | the same twelve |
| `Morning run and swim` | 🌅 🏃 🏊 ☕ 🏃‍♂️ 🏊‍♂️ 🌄 🏃‍♀️ 🏊‍♀️ 💖 🏃‍➡️ 🛟 |
| `Guitar practice` | 🎸 |

`isEmojiGlyph` (generated): `'PenLine'` → `false` (a legacy icon name),
`'💧'` → `true`, `''` → `false`, `'a b'` → `true` (anything that is not
only ASCII letters, digits and dashes `/^[a-z0-9-]+$/i` after trimming counts as a glyph).

### 5.13 First run, ideas, onboarding, landing, preset shapes (`check-welcome.mjs`, 455 checks at HEAD; `check-social-models.mjs`; generated)

#### 5.13.1 `firstRunIdeas.js` (generated at `now = new Date(2026, 9, 18, 20, 20)` London)

| id | label | slot | asked | sensitive | note | glyph | seeded fields (`seedItemsFor([idea], {}, { now })`, ids stripped) |
|---|---|---|---|---|---|---|---|
| `idea:running` | Running | evening | true |  |  | run | `{"name":"Running","prompt":"How far did you run?","color":"brick","inputMethod":"value","unit":"km","scale":1,"presets":[{"value":50,"op":"set","label":"5 km"},{"value":100,"op":"set","label":"10 km"}]}` |
| `idea:water` | Water | evening | true |  |  | water | `{"name":"Water","prompt":"How many glasses of water today?","color":"slate","inputMethod":"counter","scale":0,"unit":"glasses","goal":{"type":"streak","cadence":{"frequency":"daily","timesPerPeriod":8}}}` |
| `idea:mood` | Mood | evening | true | mood |  | mood | `{"name":"Mood","prompt":"How was today, overall?","color":"plum","inputMethod":"rating","scale":0,"rating":{"min":1,"max":5,"labels":["Awful","Low","Okay","Good","Great"]}}` |
| `idea:reading` | Reading | evening | true |  |  | book | `{"name":"Reading","prompt":"How long did you read today?","color":"mustard","inputMethod":"clock","categories":["Fiction","Non-fiction"]}` |
| `idea:sleep` | Sleep | morning | true |  |  | sleep | `{"name":"Sleep","prompt":"How long did you sleep?","color":"slate","inputMethod":"value","unit":"hrs","scale":1,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":80}}` |
| `idea:meditation` | Meditation | morning | true |  |  | meditate | `{"name":"Meditation","prompt":"Did you meditate today?","color":"moss","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}` |
| `idea:workouts` | Workouts | evening | true |  |  | strength | `{"name":"Workouts","prompt":"Did you train today?","color":"kraft","inputMethod":"form","fields":[{"key":"exercise","label":"Exercise","type":"text","required":true},{"key":"sets","label":"Sets","type":"number","scale":0},{"key":"reps","label":"Reps","type":"number","scale":0},{"key":"weight","label":"Weight","type":"number","unit":"kg","scale":1}],"rollups":[{"key":"volume","expr":"sets * reps * weight","label":"Volume"}]}` |
| `idea:steps` | Steps | evening | true |  |  | amount | `{"name":"Steps","prompt":"How many steps today?","color":"brick","inputMethod":"value","unit":"steps","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":8000}}` |
| `idea:weight` | Weight | morning | true | weight |  | weight | `{"name":"Weight","prompt":"What did you weigh this morning?","inputMethod":"value","unit":"kg","scale":1}` |
| `idea:journal` | Journal | evening | true |  |  | notes | `{"name":"Journal","prompt":"Anything to write down today?","color":"kraft","inputMethod":"composer"}` |
| `idea:stretching` | Stretching | evening | true |  |  | stretch | `{"name":"Stretching","prompt":"Did you stretch today?","color":"moss","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}` |
| `idea:gardening` | Gardening | evening | true |  |  | garden | `{"name":"Gardening","prompt":"Anything from the garden today?","color":"moss","inputMethod":"note"}` |
| `idea:guitar` | Guitar practice | evening | true |  |  | time | `{"name":"Guitar practice","prompt":"How long did you play today?","color":"plum","inputMethod":"clock","categories":[]}` |
| `idea:coffee` | Coffee | evening | true |  |  | count | `{"name":"Coffee","prompt":"How many cups of coffee today?","color":"kraft","inputMethod":"counter","scale":0,"unit":"cups"}` |
| `idea:bluesky` | Bluesky posts | evening | false |  | counts itself | plug | `{"name":"Bluesky posts","color":"slate","inputMethod":"value","connection":{"collection":"app.bsky.feed.post","metric":"count","connectedAt":"2026-10-18T19:20:00.000Z"},"unit":"posts","scale":0}` |

(`idea:bluesky`'s `connection.connectedAt` is `now.toISOString()` =
`2026-10-18T19:20:00.000Z`; its `scale` is 0 and `unit` `posts`.) Bench:
every idea has `id === 'idea:' + key` and a preset with a substrate;
`bluesky` has `note 'counts itself'` and `asked false`; every asked idea
has a prompt of at most 120 characters ending `?`.

`ideaGroups()` ("More ideas", each preset once, never one D0a already
covers: `gen-water`, `gen-sleep`, `gen-mood`, `gen-meditate`, `gen-steps`,
`coffee-cups`; a project is never asked):

| group id | label | ideas (preset ids; `(not asked)` = `asked: false`) |
|---|---|---|
| `athlete` | Athlete | athlete-workout, athlete-timer, athlete-run, athlete-strength, athlete-rhr, athlete-race (not asked) |
| `writer` | Writer | writer-daily, writer-log, writer-wpd, writer-words, writer-draft (not asked) |
| `artist` | Artist | artist-sketch, artist-hours, artist-sketchbook, artist-series (not asked) |
| `engineer` | Engineer | engineer-ship, engineer-log, engineer-focus-timer, engineer-problems, engineer-side (not asked) |
| `parent` | Parent | parent-read, parent-dinner, parent-outings, parent-party (not asked) |
| `student` | Student | student-study, student-hours, student-books, student-paper (not asked) |
| `gardener` | Gardener | gardener-log, gardener-water, gardener-seedlings, gardener-harvest, gardener-beds (not asked) |
| `farmer` | Farmer | farmer-chores, farmer-harvest, farmer-rain, farmer-planting (not asked) |
| `cook` | Cook / homesteader | cook-home, cook-recipes, cook-grocery, cook-preserve (not asked) |
| `musician` | Musician | musician-practice, musician-timer, musician-songs, musician-ep (not asked) |
| `reader` | Reader | reader-daily, reader-shelf, reader-progress, reader-books, reader-timer, reader-pages |
| `cinephile` | Film buff | film-log, film-count, tv-log |
| `musiclover` | Music lover | music-scrobbles (not asked), music-artists (not asked), music-albums |
| `taster` | Food & drink | wine-journal, coffee-log |
| `gamer` | Gamer | games-backlog, games-score, games-playtime |

`customName('  pottery   class ')` → `'Pottery class'`;
`customName('x' × 70)` → 64 code points; `customIdea('Pottery class')` →
`id 'custom:pottery class'`, `label 'Pottery class'`, a toggle;
`customIdea('   ')` → `null`; `ideaIndex([c]).get(c.id) === c`;
`ideaIndex().get('idea:mood').label === 'Mood'`. `findIdea('water', index)`
and `findIdea('  WATER ', index)` → `idea:water`;
`findIdea('guitar   practice', index)` → `idea:guitar`;
`findIdea('pottery', index)` and `findIdea('', index)` → `null`; a typed
idea in the index is found again.

#### 5.13.2 `firstRun.js` (`by` = the ideas by key; `four` = running, water, mood, reading; `times(e, m) = { evening: { on: e, time: '20:30' }, morning: { on: m, time: '07:00' } }`)

| Plan | `joinSentence` |
|---|---|
| `planCheckins(four, times(true, false))` (one check-in `['evening', 4, '20:30']`) | `All four join the evening check-in. You can move any of them later.` |
| `[...four, sleep, weight]`, both on (evening running water mood reading, morning sleep weight) | `Sleep and Weight join the morning check-in. The other four join the evening one. You can move any of them later.` |
| `four`, both on | one check-in, `evening` |
| `[sleep]`, morning only | `Sleep joins the morning check-in. You can move it later.` |
| `four`, both off | no check-ins; `No check-in for now. Each one logs in one tap from Trackers.` |
| `[...four, bluesky]`, evening | `All four join the evening check-in. Bluesky posts stays on Trackers. You can move any of them later.` |
| `[]` | `''` |
| `[water, mood]` | starts `Both join` |

- `firstCheckin(planCheckins(four, times(true, false)), 2026-10-18T20:20)` →
  `{ id: 'evening', count: 4, sub: '4 questions, about a minute' }`; with
  both slots at 08:00 → `morning`, at 14:00 → `evening`; `[sleep]` morning
  at 20:00 → `sub 'One question, under a minute'`; no check-in → `null`.
- `plannedCounts(planCheckins([running], evening), {}, cfg)` with an
  existing evening of three trackers → `{ evening: 4 }`, and the first
  check-in says `'4 questions, about a minute'`; with
  `{ 'idea:running': 'at://me/b' }` (already asked) → `evening 3`.
- `pickedWords(4)` `'4 picked'`; `pickedWords(0)` `'Nothing picked yet'`.
- `startVisibility(running, undefined)` `unlisted`; `(running, 'public')`
  `public`; `(mood, 'public')` and `(weight, 'public')` `unlisted`.
- `seedItemsFor([...four, bluesky, weight, running], { 'idea:running': 'public', 'idea:mood': 'unlisted' }, { now, skip: new Set(['idea:reading']) })`
  → ids `idea:running, idea:water, idea:mood, idea:bluesky, idea:weight`;
  running `visibility 'public'`, mood `'unlisted'`, water absent; running
  `prompt 'How far did you run?'`, `scale 1`, 2 presets; mood
  `rating { min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] }`;
  bluesky `connection.collection 'app.bsky.feed.post'`,
  `connectedAt now.toISOString()`; no item has `$type` or `createdAt`.
- `checkinWrites(planCheckins([...four, sleep], both), uris, null)` →
  `[['create', 'evening', 4, '20:30'], ['create', 'morning', 1, '07:00']]`;
  with an existing `Evening` holding `water` and `old` →
  `{ op: 'update', planId: 'evening', id: 'evening', name: 'Evening', time: '20:30', trackers: ['at://me/n/water', 'at://me/n/old', 'at://me/n/run', 'at://me/n/mood', 'at://me/t/read'], added: 3 }`;
  a check-in named `' morning '` (id `abc123`) is matched by name; no uris →
  `[]`.
- `alreadyTracking(water, [{ number ' water ' }, ...])` → that tracker;
  an archived `Mood` → `null`; a list named `Running` (another kind) →
  `null`.
- `startTimes(random Evening, device { evening: ['11:00'] }).evening.time`
  → `'20:30'` (a random check-in lends no time);
  `existingCheckin(both, 'morning').id === 'm1'`;
  `existingCheckin(null, 'evening') === null`.
- `deviceTimesWrite({ op: 'update', time: '12:00' }, times, ['12:00', '20:30'])`
  → `null` (untouched); for a random or an anytime check-in → `null`.

#### 5.13.3 `firstRunProfile.js`

`probeBskyProfile` (a fake agent): a record → `{ status: 'found', record: { displayName: 'Alex' } }`;
`RecordNotFound` → `absent`; a 5xx, a network error, no agent → `failed`.
`inviterName({ did: 'did:plc:x', ref: 'did:plc:x' }, null)` → `null`;
`ref 'mira.bsky.social'` → `'@mira.bsky.social'`; with a resolved
profile `{ displayName: 'Mira Okafor', handle: 'mira.bsky.social' }` →
`'Mira Okafor'`; `inviterHandle(..., { handle: 'mira.bsky.social' })` →
`'@mira.bsky.social'`. `profileWrite` with
`draft = { displayName: 'Alex Rivera', description: 'Runs on Sundays' }`:
`('sync', draft, { name: true, bio: true })` →
`{ displayName: '', description: '' }` (Use Bluesky writes nothing);
`('import', draft, {})` → `draft`; `('fresh', draft, {})` →
`{ displayName: '', description: '' }` (the prefilled name is not
copied); `('fresh', draft, { name: true })` →
`{ displayName: 'Alex Rivera', description: '' }`. The probe's errors:
`{ code: 'RecordNotFound', status: 400 }` → absent; `{ status: 502 }`,
`TypeError('Failed to fetch')`, a `null` agent → failed.

#### 5.13.4 `onboarding.js` (`check-social-models.mjs`)

`buildGroups(selected, essentials)` → `persona:count`:

| Selected | Essentials | Groups |
|---|---|---|
| `[]` | no | `[]` |
| `[]` | yes | `essentials:5` |
| `athlete` | no | `athlete:7` |
| `athlete, reader` | yes | `essentials:5, athlete:6, reader:6` |
| `reader, athlete` | yes | the same (catalogue order, never pick order) |
| `musiclover, cinephile, gamer` | no | `cinephile:4, musiclover:3, gamer:3` |
| every persona | yes | `essentials:5, athlete:6, writer:5, artist:4, engineer:5, parent:4, student:4, gardener:5, farmer:4, cook:4, musician:4, reader:6, cinephile:3, musiclover:3, taster:3, gamer:3` |
| `nobody` | no | `[]` |

With `g = buildGroups(['reader', 'athlete'], true)`: every
`groupPresetIds(g)` once; `gen-sleep` in essentials, not athlete;
`defaultFolderIds(g)` = the groups with two or more presets (a `Set`);
`folderDefsFor(g, folders, enabled)` → each def two or more enabled ids,
no `icon`; arrays work like sets (`folderDefsFor(g, ['athlete'], ids)` →
`['Athlete']`); one tracker left → dropped.
`seedItemsFor(g, enabled)` → every enabled preset once, review order,
`picked` the same ids, each `fields` equal to `buildPresetFields` through
`buildFields` (section 5.2); `seedItemsFor(g, [])` →
`{ items: [], picked: [] }`.
`needsOnboarding({ status: 'ready', loadedAt: 1, trackers: [], folders: [] }, { online: true })`
→ `true`; with a tracker → `false`.

#### 5.13.5 `presetShape.js`

`shapeOf(null)` `bars`; `{ number, toggle }` `yesno`; `{ list, choice }`
`choice`; `personaShape({ presetIds: [] })` and `personaShape(null)`
`bars`; a persona of `[toggle, time]` → `clips`; all toggles → `yesno`.
The shape of every preset is the bracketed first word in section 2.33.4.

#### 5.13.6 Landing (`check-welcome.mjs`, F-welcome)

- `buildLandingWeek(now)` for each moment: deterministic (the same JSON
  twice); 10 trackers whose URIs start
  `at://did:plc:samplelanding/to.atpota.tracker.<substrate>/` with
  `$type`; no entry `createdAt` after `now`, none dated after today; every
  entry has `uri`, `rkey`, and sits in its tracker's list; dataset rows
  omit `value`; time sessions are whole seconds with `startedAt`/`endedAt`;
  check-ins name the sample's trackers; occurrences are readable and
  finished by `now`; tonight's evening has not happened; clock times live
  in the device part only (`20:30` never in `checkins`).
- For a visit, `buildLandingWeek(landingMoment(visit))` is the same every
  time; entries span last week's Monday to the sample's day; every tracker
  has a `trackerReading`; Run reads `'14.1 of 20 km'`; another moment gives
  another sample.
- `landingModel(now)` (the recut model, `{ moment, sample, tiles,
  challenge }`, keys in that order; the default export is the same
  function) for every visit Monday 19 to Sunday 25 October 2026 at 00:05,
  07:30, 13:00, 20:25 and 23:59: `moment` a Sunday 20:20, the Sunday on or
  before the visit (less than 22 h after, less than 7 days before); five
  or more of the six days before it have an entry; tile 0
  `'14.1 of 20 km'`; Stretch's `value` equals its run of done boxes before
  today; the Mood tile's `chart.values` has six days before today; the
  same tiles (kind, value, unit, meta, metaShort, caption, chart) all week
  until the next Sunday. Weight tile `metaShort '−0.9 kg'`,
  `meta '−0.9 kg this month'`. `landingMoment(Invalid Date)` is a valid
  Date (now).
- The board (P7.5; `now = new Date(2026, 9, 18, 20, 20)`, moment
  `2026-10-18T19:20:00.000Z`): tiles in `LANDING_TILES` order with kinds
  `bars, ring, boxes, line, split, steps, trend, quote` (no two alike):

| Tile | `value` / `unit` | `meta` / `metaShort` / `note` / `caption` | `summary` (generated) |
|---|---|---|---|
| Run | `14.1` / `of 20 km` | note `5.9 km to go` | `Run, 14.1 of 20 km this week, 5.9 km to go` |
| Water | `''` / `''` (the ring: `chart { value: 5, max: 8 }`, action `{ kind: 'step', step: 1, label: 'Add 1 to Water' }`) | | `Water, 5 of 8 glasses today` |
| Stretch | `5` / `days running` (`chart.days` `missed, done ×5, pending`) | | `Stretch, 5-day streak, 5 days done this week` |
| Mood | `''` / `''` (`chart.values [3, 4, 2, 3, 4, 4, null]`, min 1, max 5, `baseline 3.3`) | meta `Average 3.3 · not rated today`, metaShort `Average 3.3` | `Mood, average 3.3 this week, not rated today` |
| Reading | `4h 31m` / `''` (`Fiction 2h 40m`, `Non-fiction 1h 51m`) | caption `Fiction 59%` | `Reading, 4h 31m this week` |
| Kitchen reno | `5 of 9` / `''` | caption `Next: Splashback` | `Kitchen reno, 5 of 9 steps done, next Splashback` |
| Weight | `71.4` / `kg` | meta `−0.9 kg this month`, metaShort `−0.9 kg` | `Weight, 71.4 kg, −0.9 kg this month` |
| Garden log | `''` / `''` (`chart { text: 'Garlic in, bed three. Mulched with the last of the straw.', when: 'Thursday' }`, at most 80 characters) | meta `2 notes this week` | `Garden log, last note Thursday: Garlic in, bed three. Mulched with the last of the straw.` |

  Mood (tile 3) is the one tracker off the profile; no tile has an
  `href`; no em dash in any tile model or the challenge; the challenge
  has one `you` row and a line matching `/to 2nd/` that names no person
  (`'4.4 km to 2nd. Tonight’s run counts.'`).
- `LANDING_TILES` `['Run', 'Water', 'Stretch', 'Mood', 'Reading', 'Kitchen reno', 'Weight', 'Garden log']`;
  `LANDING_WEEK_DID 'did:plc:samplelanding'`; `LANDING_TIME [20, 20]`.
- Removed since 80b1978 (the model no longer has them): the hero
  (`'Evening check-in'`, 6 to go, `'About 2 minutes'`, `'23-day streak'`),
  the Mood card and its `chartLabel`, the week ledger (its footnote, the
  `Mon … Sat, Today` days, Water's `partial` cell).

check-welcome also pins `metrics.habitStreak(entries, 'daily', 1, Sunday 20:20)` → 5,
a week later → 0, and the auth words (`signInErrorWords`, `returnPathFor`,
`cleanHandle`, `handleProblem`); those belong to 04/11.

### 5.14 You (`check-you.mjs`, F-preview-london, `en-GB`, clock pinned at 2026-10-18T20:20)

| Call | Result |
|---|---|
| `visibilityWord(defaultVisibilityOf(prefs))` | `Off your profile` |
| `engagementWord(engagementOf(prefs))` | `People you follow` |
| `blockedWord(2)` / `checkinsWord(3)` | `2` / `3` |
| `onOffWord(showStreakOf(prefs))` | `Off` |
| `pauseWord(pauseOf(checkins, now), now, L)` | `Off` |
| `defaultVisibilityOf(null)`, `({ defaultVisibility: 'weird' })` | `unlisted` |
| `defaultVisibilityOf({ defaultVisibility: 'public' })` | `public` |
| `visibilityWord('public')` | `Public` |
| `engagementOf({})`, `({ defaultEngagement: 'nope' })` | `everyone` |
| `engagementWord('nobody')` | `No one` |
| `showStreakOf({ showStreak: 'yes' })` | `false` (only `true` shows) |
| `checkinsWord(0)` / `checkinsWord(4, false)` | `None` / `''` |
| `blockedWord(0)` | `None` |
| `notificationsWord(0)` / `(3)` | `''` / `3 new` |
| `themeWord('dark')` / `('nonsense')` | `Dark` / `System` |
| `visibilityChoices()` titles / badges | `Public, Off your profile` / `undefined, Default`; the second description contains `Still public data` |
| `engagementChoices()` values | `everyone, followers, following, mutuals, nobody` |
| `themeChoices()` titles | `System, Light, Dark` |
| `shortcutChoices()` values | `on, off` |

No string of the You copy (every exported word, badge names and hows,
level words) contains an em dash, `!`, `private` or `encrypt`.

Pause (`now` Sunday 18 October):
`pauseChoices(now, L)` values `tomorrow, week, fortnight, pick`;
`[0].day '2026-10-19'`, `[0].description 'Back on Monday 19 October'`;
`[1].day '2026-10-25'`; `[2].description 'Back on Sunday 1 November'`;
`pauseEnd('week', '', now, L)` → `until = new Date(2026, 9, 25)`,
`words 'Sunday 25 October'`. `pauseEnd('pick', '')` →
`{ error: 'Pick a day.' }`; `'2026-10-18'` → `{ error: 'Pick a day after today.' }`;
`'2027-12-01'` → `{ error: 'Pick a day within a year.' }`; `'2026-02-30'`
→ `{ error: 'Pick a day.' }` (impossible date); `('nope', '')` →
`{ error: 'Choose how long.' }`; `('pick', '2026-10-30').words` →
`'Friday 30 October'`. `pauseWord` with `pausedUntil` 2026-10-19 →
`'Until tomorrow'`; 2026-10-26 → `'Until Mon 26 Oct'`; 2026-10-01 (past)
→ `'Off'`; `'garbage'` → `'Off'`; 2027-01-04 →
`'Until Mon, 4 Jan 2027'` (en-GB puts the comma).

Level (the fixture derives 4160 XP, `deriveLeveling({ ...state, now })`):
`levelCardProps` → level 9, `title 'Committed'`, `xpToNext 340` (a
number since 80b1978), `nextLevel 10`, progress 62%
(`0.6222222222222222`), `label 'Level 9, Committed. 340 XP to 10.'`; from
0 XP → `[1, 'Sprout', 100, 0]`, label `'Level 1, Sprout. 100 XP to 2.'`;
from 12345 XP → level 16 `Relentless`, `xpToNext 1255` (=
`progress.toNext`), label `'Level 16, Relentless. 1,255 XP to 17.'`; from
14160 XP → level 17, `xpToNext 1140`, label
`'Level 17, Relentless. 1,140 XP to 18.'` (the card prints `1,140 XP to
18`, never `NaN`); `levelCardProps(null)` → `{ level: 1, title: '',
xpToNext: null, nextLevel: 2, progress: 0, label: 'Level 1.' }`; no title
→ `'Level 3. 250 XP to 4.'` (generated). Streak badges are read at the
`now` given: months later (`now: new Date(2027, 2, 1, 12)`) `bestStreak`
0 and `streakSum` 0 (13 and 18 at the fixture's moment), the same 4160 XP,
and `onFire` no longer earned. `nextTitle(9)` → `{ title: 'Dedicated', level: 10 }`;
`nextTitle(1)` → `{ title: 'Habitual', level: 3 }`; `nextTitle(30)` →
`null`. `levelNote(leveling)` → `'4,160 XP in all · Dedicated at level 10'`;
`levelNote(levelingFromXp(999999))` → `'999,999 XP in all'`.

Streak: `yourStreak(checkins, records, now)` → `{ length: 24, unit: 'day' }`;
no check-ins, `null`, no records → `null`. `streakNote({ 23, day })`
`'23 days checked in'`; `({ 1, day })` `'1 day checked in'`;
`({ 6, week })` `'6 weeks checked in'`; `null` or 0 → `''`; never names
who sees it. `STREAK_HONESTY.length <= 32`; it and `STREAK_HONESTY_FULL`
say `public`. `ENGAGEMENT_SCOPE` mentions `new trackers`, at most 32
characters; `ENGAGEMENT_SHEET_WORDS` starts `New trackers start with this.`
and mentions `its own settings`; neither says all or every tracker.

Badges: every badge has an icon, a label colour, a sentence-case name and
a `how` ending `.`; `badgeLook('nope').color 'grey'`;
`badgeGallery(earnedIds, 'onFire')` → earned
`firstSteps, onFire, centurion, collector, finisher, dedicated, competitor`,
`wearing.id 'onFire'`; `'ambassador'` (not earned) → `wearing null`,
`lost.id 'ambassador'`; `'onFire'` → `lost null`; `([], '')` → both
`null`. `stackOrder(earned, wearing).slice(0, 3)` →
`onFire, firstSteps, centurion`; with `null` → `firstSteps, onFire`; with a
badge not held → `firstSteps` first. `badgesWord(7)` `'7 badges'`, `(1)`
`'1 badge'`, `(0)` `'No badges yet'`.

XP rows: `xpRowsTotal(xpRows(sources)) === 4160`; `rows[0]` →
`{ key: 'entry', title: 'Logging', detail: '282 logs × 12 XP', xp: 3384, xpText: '3,384 XP' }`;
follow detail `'3 people followed × 6 XP'`; sorted by XP descending;
`xpRows([{ key: 'like', label: 'Likes given', count: 1, xp: 2 }])[0].detail`
→ `'1 like given × 2 XP'`; `xpRows([])` → `[]`.

XP note (`xpDifferenceWords`, new; `en-GB`): `(4160, 4160)` → `''`;
`(4172, 4160)` →
`'This device counts 4,172 XP. Your total, 4,160 XP, comes from the server, which hasn’t counted your latest yet.'`;
`(4160, 4260)` →
`'This device counts 4,160 XP. Your total, 4,260 XP, comes from the server, which also sees what other people’s records add.'`;
`(0, 0)` and `(-5, 0)` → `''`; `(1200, 'x')` → the "hasn’t counted"
sentence with `0 XP`; `(null, 1000)` → the "other people’s" sentence with
`0 XP` and `1,000 XP` (generated).

"Use it for all" (`engagementAppliedWords`, new):
`('everyone', 10)` → `'Anyone can like and reply on all 10 trackers now.'`;
`('following', 1)` → `'Only people you follow can like and reply on your tracker now.'`;
`('followers', 2)` → `'Only people who follow you can like and reply on all 2 trackers now.'`;
`('mutuals', 2)` → `'Only people you follow who follow you back can like and reply on all 2 trackers now.'`;
`('nobody', 10)` → `'No one can like or reply on any of your 10 trackers now.'`;
`('nobody', 1)` → `'No one can like or reply on your tracker now.'`;
`('weird', 3)` → `'Anyone can like and reply on all 3 trackers now.'`;
generated: `n` `'3'` → 3, `2.7` → 2, `-1` and `0` → `all 0 trackers` /
`any of your 0 trackers`; no sentence says `use` or `uses`.

Agent access (new): `agentTrackersWords(7)` →
`'They name the 7 trackers you log by hand.'`; `(1)` →
`'They name the one tracker you log by hand.'`; `(0)` → `''`;
`agentSpaceWords(2)` →
`'Your 2 trackers in a space aren’t in them, because what an agent logs is public.'`;
`(1)` → `'Your tracker in a space isn’t in them, because what an agent logs is public.'`;
`(0)` → `''`; generated: `2.9` → 2, `-1` and `null` → `''`.
`AGENT_ACCESS_WORDS` =
`'Instructions for an AI agent, like Claude, to read your trackers and log to them in your own account. The app isn’t in between.'`.
None of the new words has an em dash or `!`.

Sign-out: `signOutWarning(0)` `''`; `(1)` →
`'One change hasn’t synced yet. It stays on this device and syncs the next time you sign in here.'`;
`(3)` → `'3 changes haven’t synced yet. They stay on this device and sync the next time you sign in here.'`.
`hasDeviceCheckinSettings({ checkins: { evening: { times: ['20:30'] } }, later: {} })`
true; `({ checkins: {}, later: {} })` false; empty entries false; Later
alone true. `signOutMessage(0, false)` `''`; `(0, true)` →
`SIGN_OUT_DEVICE_LINE`; `(1, true)` → warning + `' '` + the device line;
`(2, false)` → the warning.

Names: `youName({ displayName: 'Alex Rivera' }, { handle: 'alex.bsky.social' })`
→ `{ name: 'Alex Rivera', showHandle: true }`; `({}, { handle, displayName: 'Alex B' })`
→ `{ name: 'Alex B', showHandle: true }`; `(null, { handle })` →
`{ name: '@alex.bsky.social', showHandle: false }`; `(null, null)` →
`{ name: 'You', showHandle: false }`.
`blockedAccountWords('did:plc:preview7harness7blocked7two', { displayName: 'Mira', handle: 'mira.bsky.social' })`
→ `{ name: 'Mira', sub: '@mira.bsky.social', who: 'Mira', initials: undefined }`;
handle only → `who '@mira.bsky.social'`; nothing resolved → `who` =
`shortDid(did)`, `name` = `who`, `initials 'PR'`; two unknown DIDs differ.
`engagementTargets(trackers, isSpace)` leaves space trackers out;
`engagementTargets(null)` → `[]`. `updateCheckWords(true)` mentions
`ready`; `(false)` `latest`; `(null)` `Couldn’t check`, never `latest`.
`YOUR_DATA_WORDS` mentions `replies` and not `everything`.
`backParent` (`hooks/useYouBack`, 13's): from `you` →
`{ parent: { href: '/profile', label: 'You' }, pushed: true }`; from
`settings` → `/settings`, `Settings`, pushed; from elsewhere →
`/settings`, not pushed; `('you', 'default')` → You, not pushed; a
`from: 'toString'` state is not a known parent.

Notifications (`youNotifications.js`; check-you and `check-friends.mjs`):
a reply `{ type: 'comment', actor_handle: 'sam.bsky.social', record: { text: '  Nice hill repeats,\n how long was the climb?  ' }, indexed_at: 18:50 local }`
→ title `'@sam.bsky.social replied'`, quote
`'Nice hill repeats, how long was the climb?'`, meta (new) `'New · 18:50'`,
meta `'18:50'`. `notificationTitle({ type: 'challenge_invite', actor_handle: 'mira', record: { name: 'Autumn kilometres' } })`
→ `'@mira invited you to “Autumn kilometres”'`; `{ type: 'follow' }` →
`'Someone followed you'`; a like quotes `''`.
`actorInitials({ actor_handle: 'sam.bsky.social' })` `'SA'`;
`({ actor_did: 'did:plc:zq3abc' })` `'ZQ'`; `({})` `'?'`.
check-friends: `notificationTitle(reply, 'Mira Okafor')` →
`'Mira Okafor replied'`; without a name →
`'@miraokafor.bsky.social replied'`; an invite with a name →
`'Jonas Berg invited you to “Sunday long runs”'`;
`notificationTitle({ type: 'follow' }, '')` → `'Someone followed you'`.

### 5.15 Connections (`check-connection.mjs`, 162 checks, `NOW = new Date(2026, 9, 18, 20, 20)`; `check-social-models` "connection · the preview", `NOW = new Date(2026, 9, 18, 20, 12)`)

Sources (`repo` = posts, likes, teal.fm plays, statusphere, this app's
records, a profile):

- `sourceChoices(repo)`: `Bluesky posts` first with
  `description 'Each post you write'`, `known`; then `teal.fm plays`; an
  unknown app `xyz.statusphere.status` with `description 'From statusphere.xyz'`,
  not known. `isHiddenSource('to.atpota.tracker.entry')`,
  `('to.atpota.tracker')`, `('app.bsky.actor.profile')` true;
  `('app.bsky.feed.post')` false. Query `teal` →
  `['fm.teal.alpha.feed.play']`; `statusphere` →
  `['xyz.statusphere.status']`; `like` → `['app.bsky.feed.like']`;
  `sourceChoices([])`, `(null)` → `[]`.
- `authorityOf('fm.teal.alpha.feed.play')` → `'feed.alpha.teal.fm'`;
  `('a.b')` → `''`. `recordsWords(1, posts)` `'1 post'`; `(1200, posts)`
  `'1,200 posts'`; `(2, statusphere)` `'2 records'`.
- `typedError('')`, `('  ')` → `''`; `('posts')` →
  `'Write it like app.bsky.feed.post'`; `('app.bsky')` → not empty;
  `(' xyz.statusphere.status ')` → `''`; `('to.atpota.tracker.entry')`
  matches `/this app's own records/`; `('app.bsky.actor.profile')`
  matches `/one of those per account/`.
  `connectionBlocker({ collection: 'to.atpota.tracker.entry', metric: 'count' })`
  → `'Pick records from another app'`;
  `readyConnection({ collection: 'app.bsky.actor.profile', metric: 'count' })` → `null`.

Metrics: `metricOptions(posts)` values `count, distinct, sum`;
`[0].title 'How many posts'`, description matches `/Each post counts once/`;
`[1]` mentions `a new language`; `[2].description 'Adds up a number in each post.'`;
plays: `a new artist`, `seconds played`; an unknown app:
`'A value counts the first time it shows up.'`,
`'Adds up a number in each record.'`. `needsField('distinct')`,
`('sum')` true; `('count')` false. `metricTitle({ posts, count })`
`'How many posts'`; `({ plays, distinct })` `'How many new ones'`;
`({ metric: 'nonsense' })` `'How many records'`.

Fields (sample: `$type`, `artistName 'Nick Drake'`, `artists '[1]'`
array, `artists.artistName`, `duration '245'`, `playedTime` ISO,
`createdAt` ISO, `trackName` long, `empty ''`):
`fieldChoices(fields, 'sum')` → `['duration']`;
`fieldChoices(fields, 'distinct')` →
`['artistName', 'artists.artistName', 'duration', 'trackName']`;
`trackName`'s `sub` ends `…` and is at most 24 UTF-16 units;
`fieldChoices(fields, 'distinct', 2).length 2`;
`dateChoices(fields)` → `['createdAt', 'playedTime']`.
`isDateLike('2026-10-18T19:02:00Z')` true; `('2026-10-18')`, `('245')`
false.

Drafts: `editableConnection({ collection: 'app.bsky.feed.post' })` →
`metric 'count'`, `dateField 'createdAt'`, `filters []`;
`editableConnection({ teal.fm, count }).dateField 'playedTime'`;
`usualDateField('fm.teal.alpha.feed.play')` `playedTime`,
`('xyz.statusphere.status')` `createdAt`.
`cleanConnection({ teal.fm, count, dateField: ' ' })` →
`{ collection: 'fm.teal.alpha.feed.play', metric: 'count', dateField: 'playedTime' }`;
`cleanConnection({ posts, count, dateField: '' })` →
`{ collection: 'app.bsky.feed.post', metric: 'count' }`. Editing gives
condition rows ids, never stored (`cleanConnection(ed) == cleanConnection(stored)`).
`chooseSource(c, other)` drops `field` and conditions and takes the
other's date; a hand-changed date (`endedAt`) stays; the same source
changes nothing; `chooseMetric(c, 'count').field` absent;
`chooseMetric(c, 'nonsense').metric 'count'`; `removeCondition` removes
the right row.

Blockers: `connectionBlocker(null)` `''`; `({ metric: 'count' })`
`'Pick where it counts from'`; `({ collection: 'posts' })`
`'Name the records like app.bsky.feed.post'`; posts count `''`; plays
distinct → `'Choose the field it reads'`; plays sum `field ' '` → the same;
a blank condition row ignored; `[{ path: 'langs', op: 'eq', equals: '' }]`
→ `'Finish or remove the condition'`; `reply absent` → `''`.
`conditionError({ path: '', equals: 'en' })` `'Name the field this checks'`;
`({ path: 'langs', op: 'contains', equals: '' })` `'Give it a value to match'`.
`readyConnection({ posts, sum })` `null`;
`readyConnection({ posts, count, dateField: 'createdAt', filters: [] })`
→ `{ collection: 'app.bsky.feed.post', metric: 'count' }`.
Create (`trackerForm.createBlocker`): a fresh auto draft ends
`to continue`; nothing chosen → `'Pick where it counts from to continue'`;
then a name; our own records → `'Pick records from another app to continue'`;
plays distinct without a field → `'Choose the field it reads to continue'`;
with `artistName` → `''`.

Words: `conditionWords({ embed.$type eq app.bsky.embed.external })` →
`'embed.$type is app.bsky.embed.external'`; `reply absent` →
`'reply is empty'`; no path → `''`. `refineMeta({ posts, filters: [] })`
`'None'`; one real + one blank → `'1 condition'`; `indexedAt` with two →
`'2 conditions · indexedAt'`; teal.fm on `playedTime` → `'None'`.
Name and unit follow the source until typed: posts → name
`Bluesky posts`, unit `posts`; then teal.fm → `teal.fm plays`, `plays`,
date `playedTime`; a typed name `Songs` stays (unit `likes` for likes);
an unknown source fills nothing and clears its own unit; `distinct` →
unit `''`; a typed unit `artists` stays; back to count → `plays`.
`followUnit('', null, post)` `posts`; `('posts', post, play)` `plays`;
`('posts', post, { post distinct })` `''`; `('', { distinct }, post)`
`posts`; `('links', post, play)` `links`. `namePlaceholderFor(post)`
`'Bluesky posts'`; `({ collection: 'xyz.statusphere.status' })`
`'Status'`; `(null)` `'Posts'`.

Preview facts: posts at `[day(0) 12:00, day(0) 09:00, day(0) 08:00, day(1), day(3), day(3), day(10), day(40)]`
(`day(off, h) = new Date(2026, 9, 18 - off, h)`) counted →
`records 8, days 5, total 8, today 3, past 4`;
`last7 [null, null, null, 2, null, 1, 3]`, `dates[0] '2026-10-12'`,
`dates[6] '2026-10-18'`, `firstDate '2026-09-08'`; with
`connectedAt = new Date(2026, 9, 15, 9)` → `past 2`; one entry of 25 at
scale 1 → `today 2.5`, `total 2.5`.

Preview words, `facts = { records: 8, capped: false, days: 5, total: 8, past: 4, today: 3 }`, posts count:

| Change | Result |
|---|---|
| unit posts | `headline '8 posts on 5 days'`, `today 'Today: 3 posts.'` (unit `kg` the same), `past '4 of those days are before today, so they come in only if you bring in past history.'`, `capped ''`, not `empty` |
| `past 5` | past starts `All of those days are before today` |
| `days 1, past 1` | `That day is before today, so it comes in only if you bring in past history.` |
| `past 0, today null` | `past ''`, `today 'Today: none yet.'` |
| `past 2`, `connectedAt` Oct 6 09:00 | past matches `/before it was connected on /` |
| `capped, records 4000` | `It read your latest 4,000 posts. Older ones aren't counted.` |
| `total 57`, plays distinct artistName, unit artists | `57 different values over 5 days`, `Today: 3 artists.` |
| `total 1234.5`, plays sum duration, unit seconds | `1,234.5 seconds in all, over 5 days` |
| `records 0, days 0` | `empty`, `No posts in your account yet`, `It starts counting with the next one.` |
| `days 0` with a `langs eq fr` condition | `empty`, `None of your 8 posts count`, today mentions `conditions` |
| `past 2`, connected Oct 6, `backfilledAt` Oct 7 | past matches `/before it was connected on .+\. They were brought in on /`, not `only if` |
| the same, `changed` | `past ''`, headline `8 posts on 5 days` |
| connected Oct 6, `changed`, never brought in | past mentions `only if you bring in past history` |
| `past 4`, `counted` | `past ''`, `today 'Today: 3 posts.'` |

`last7Label({ dates: ['2026-10-17', '2026-10-18'], last7: [null, 2] })` →
`'Last 7 days: 2026-10-17: none, 2026-10-18: 2'`; with posts and
`[1, 2]` → `'Last 7 days: 2026-10-17: 1 post, 2026-10-18: 2 posts'`;
plays sum, unit seconds, `[245]` → `'Last 7 days: 2026-10-18: 245 seconds'`.

Summary rows (`connectedAt '2026-10-06T09:00:00.000Z'`): plays distinct
artistName, `playedTime`, `trackName contains Live` → ids
`source, metric, field, filters, since, past`; values
`teal.fm plays`, `How many new ones`, `artistName`, `trackName contains Live`,
..., `Not brought in`; posts on `indexedAt` → a `date` row `indexedAt`,
metric `How many posts`; a plain posts count brought in → ids
`source, metric, since, past`, past starts `Brought in `;
`summaryRows(null)` `[]`. `changesSource({ a.b.c }, { a.b.d })` true;
`({ a.b.c }, { ' a.b.c ' })` false; `(null, { a.b.c })` false.
`connectedDay({ connectedAt: new Date(2026, 9, 6, 9).toISOString() })`
`'2026-10-06'`; `(null)` `''`.

First seen (`deriveEntries`): plays (Nick Drake Sep 1, Bon Iver Oct 10,
Nick Drake Oct 12, Neil Young Oct 12, Bon Iver Oct 14, at 12:00 local)
distinct artistName on `playedTime` → `[['2026-09-01', 1], ['2026-10-10', 1], ['2026-10-12', 1]]`;
`{ since: '2026-10-11' }` → `[['2026-10-12', 1]]`; posts with langs
`['en'] d1, ['en'] d2, ['en', 'fr'] d3, ['fr'] d4, [] d5` →
`[['2026-10-01', 1], ['2026-10-03', 1]]`; `n: 1` and `n: '1'` → one
entry (a value is its text); count since Oct 11 →
`[['2026-10-12', 2], ['2026-10-14', 1]]`.

Settings (`tracker(input)` a number `X`):
`connectOffer(counter, 0)` → `{ can: true, why: '' }`; `(value, 7)` →
`{ can: false, why: 'logged' }`; `(rating, 0)` →
`{ can: false, why: 'rating' }`; `(value, 7, 0)` →
`{ can: true, why: 'again' }`; `(value, 7, 1)` → `logged`;
`(rating, 7, 0)` → `rating`. `sourceLocked(3)` true, `(0)` false.
`keptDays([Sep 30, Oct 5, Oct 6, Oct 18 auto], connected Oct 6 09:00, NOW)`
→ 2; with `null` → 3; `([], at)` and `(null, null)` → 0.
`metricChanged(at, { at, sum, x })` true; filters only → false; `null`
stored → false. `shapeScale('sum', 2)` 2; `('count', 2)` 0;
`('distinct', 3)` 0; `('sum', 2, { storedScale: 0, kept: 4 })` 0;
`('count', 0, { storedScale: 2, kept: 1 })` 2;
`('sum', 1, { storedScale: 0, kept: 0 })` 1. `definitionChanged(stored, editableConnection(stored))`
false; a blank condition row false; a real condition true;
`(null, { collection })` true; `(null, { metric: 'count' })` false.
`recountWords` matches `/^Saving counts the days since .+ again, the new way\.$/`;
after a backfill ends `keep the old count unless you bring them in again.`;
unchanged or a new source → `''`. `checkinStopWords(['Morning'])` →
`'The Morning check-in stops asking for it.'`;
`(['Morning check-in', 'Evening'])` →
`'The Morning and Evening check-ins stop asking for it.'`; `([])` `''`.
`unitFor(posts, 1)` `post`, `(posts, 2)` and `(posts, 0)` `posts`;
`({ unit: 'kg' }, 1)` `kg`; a distinct plays with unit `artists` →
`artists`. `countsRecords` true for count and distinct, false for sum and
no connection.

check-social-models: `looksLikeNsid('app.bsky.feed.post')`,
`(' fm.teal.alpha.feed.play ')` true; `('app.bsky')`, `('1app.bsky.x')`,
`('')` false. `previewWindowStart({ connectedAt: at(10, 12, 0) }, NOW)` →
`'2026-10-10'`; `({})` and `(null)` → `'2026-10-18'`.
`summarizePreview({ records: 9, capped: false, entries: [Oct 9 25, Oct 10 15, Oct 18 10] }, { metric: 'sum', connectedAt: at(10, 12, 0) }, 1, NOW)`
→ `days 3, total 5, past 1, records 9, capped false`; with `{}` → `past 2`;
`summarizePreview(null, ...)` `null`; `({}, ...)` → `days 0`.

### 5.16 `agentInstructions.js` (generated, byte-exact)

Fixture: `T(coll, rkey, value) = { uri: 'at://did:plc:abc/to.atpota.tracker.<coll>/<rkey>', substrate: coll, value }`:

```text
number w1 { name Water, counter }            number m1 { name Mood, rating, rating { min 0, max 10 } }
number m2 { name 'Mood|B', rating }          number r1 { name Run, value, unit km, scale 2 }
number r2 { name Steps, value, unit steps }  number r3 { name '', value }
number g1 { name Gym, toggle }               number n1 { name NoInput }  (no inputMethod)
number c1 { name Posts, counter, connection { collection app.bsky.feed.post } }
number a1 { name Old, toggle, archivedAt 2026-01-01T00:00:00Z }
time t1 { name Focus, clock, categories [Deep] }   time t2 { name Clock, clock, categories [] }
list l1 { name Journal, note }   list l2 { name Coffee, choice, vocabulary [a] }
dataset d1 { name Lifts, form }  project p1 { name Book }
```

`loggableTrackers` → `Water, Mood, Mood|B, Run, Steps, (empty name), Gym, NoInput, Focus, Clock, Journal, Coffee, Lifts`
(no `Posts`: connected; no `Old`: archived; no `Book`: project). The
fixture has no space tracker, so the three documents below are unchanged
at HEAD (re-run; adding a space number tracker to the list leaves the
`alice.test` document byte-identical).

Space trackers (check-you, new): `ts = [Water (public repo), Resting pulse
(number, a space URI), Group notes (list, public URI with a `space`
field)]` → `loggableTrackers` `Water`; `spaceTrackersLeftOut` `Resting
pulse, Group notes`; an archived space tracker is in neither;
`buildSkillFile({ handle: 'x.test', did: 'did:plc:x', trackers: ts })`
names `Water` and neither space tracker, and contains no `/space/`.
Generated: a space project and a connected space number are in neither
list; `spaceTrackersLeftOut(null)` → `[]`.

The table rows of `buildAgentInstructions({ handle: 'alice.test', did: 'did:plc:abc', trackers })`:

```text
| Name | Substrate | Input | Tracker AT-URI | What to write |
| --- | --- | --- | --- | --- |
| Water | number | counter | `at://did:plc:abc/to.atpota.tracker.number/w1` | the day's count — a non-negative integer (e.g. 1, 2, 3…); `0` clears it (scale 0) |
| Mood | number | rating | `at://did:plc:abc/to.atpota.tracker.number/m1` | a plain integer from 0 to 10 (rating) |
| Mood\|B | number | rating | `at://did:plc:abc/to.atpota.tracker.number/m2` | a plain integer from 1 to 5 (rating) |
| Run | number | value | `at://did:plc:abc/to.atpota.tracker.number/r1` | scaled integer = round(value × 100) (scale 2, unit km; e.g. 2.5 km → 250) |
| Steps | number | value | `at://did:plc:abc/to.atpota.tracker.number/r2` | plain integer in steps (e.g. 7 steps → 7) |
| (unnamed) | number | value | `at://did:plc:abc/to.atpota.tracker.number/r3` | plain integer (e.g. 7 → 7) |
| Gym | number | toggle | `at://did:plc:abc/to.atpota.tracker.number/g1` | use `1` to mark done today, `0` to clear it |
| NoInput | number | — | `at://did:plc:abc/to.atpota.tracker.number/n1` | plain integer (e.g. 7 → 7) |
| Focus | time | clock | `at://did:plc:abc/to.atpota.tracker.time/t1` | append a session (TID rkey); `value` = the duration in **whole seconds** (scale 0), with `startedAt`/`endedAt` + optional `choice` (a category); see the time section |
| Clock | time | clock | `at://did:plc:abc/to.atpota.tracker.time/t2` | append a session (TID rkey); `value` = the duration in **whole seconds** (scale 0), with `startedAt`/`endedAt`; see the time section |
| Journal | list | note | `at://did:plc:abc/to.atpota.tracker.list/l1` | append a page (TID rkey); `value` is always `1` — the payload is `note` (+ optional `title`) (+ up to 4 images); see the list section |
| Coffee | list | choice | `at://did:plc:abc/to.atpota.tracker.list/l2` | append a page (TID rkey); `value` is always `1` — the payload is `note` / `choice` (+ up to 4 images); see the list section |
| Lifts | dataset | form | `at://did:plc:abc/to.atpota.tracker.dataset/d1` | append a row (TID rkey); **omit `value`** — the data goes in `fields[]`; see the dataset section |
```

Whole documents (`length` is JS UTF-16 units; SHA-256 of the UTF-8 bytes):

| Call | Length | Lines | SHA-256 |
|---|---|---|---|
| `buildAgentInstructions({ handle: 'alice.test', did: 'did:plc:abc', trackers })` | 15723 | 323 | `389a41c09b6fb97d292f413d1616f291821151604909f3f8a05ccd78d961b2b8` |
| `buildAgentInstructions({})` | 13762 | | `9930caa0959a4b1923e82ace3abf20276014138fec800ad0771f6530a55adb8b` |
| `buildSkillFile({ handle: 'alice.test' })` | 14089 | | `9caa163e9b2ecc05f144e9ae61425a893e863af6828dbe4f2e7e6d8a4ece2c7a` |

The first 13 lines of the `alice.test` document:

```text
# Working with my "tracker" data (`to.atpota.tracker.*`)

I track habits, goals, and metrics as records in **my own AT Protocol repo**,
under the `to.atpota.tracker.*` collections. This explains how that data is modeled so you
can help me read it and log to it. It's all standard `com.atproto.repo.*`
records — there's no third-party API.

## My repo

- **Handle:** `alice.test`
- **DID:** `did:plc:abc`
- **PDS:** resolve it from the DID (the DID doc's `#atproto_pds` service, via the PLC directory or `.well-known/did.json`).
```

`buildAgentInstructions({})`: handle `your-handle`, DID `did:plc:...`,
the empty table row `| _(no manual trackers yet — create one in the app first)_ | | | | |`.
`buildAgentInstructions({ pdsEndpoint: 'https://pds.example' })` → the
PDS line ``- **PDS:** `https://pds.example` ``. `buildSkillFile`'s first
five lines are the front matter of section 2.34 with
`alice.test's AT Protocol repo`, then the `#` title. Both documents end
``...under `lexicons/to.atpota.tracker.*.json`.`` plus `\n`.

### 5.17 The small modules

`oneTap.js` (generated, `now` pinned 2026-10-18T20:20 London; entries
`E(date, value)`):

| Tracker, entries, running | Action |
|---|---|
| toggle `Floss`, `[]` | `{ action: 'toggle', label: 'Done', ariaLabel: 'Floss done today', done: false, pressed: false, step: null }` |
| toggle, today 1 | `{ action: 'toggle', label: 'Done', ariaLabel: 'Floss done today', done: true, pressed: true, step: null }` (the same name; `pressed` carries the state) |
| toggle, yesterday 1; today 0 | the not-done action |
| toggle, no name | `ariaLabel: 'this tracker done today'` |
| counter `Water` scale 1 `entry.step 2.5`, today 10 | `{ action: 'step', label: '+2.5', ariaLabel: 'Add 2.5 to Water', done: true, pressed: null, step: 25 }` |
| counter, no step | `{ action: 'step', label: '+1', ariaLabel: 'Add 1 to Water', done: false, pressed: null, step: 1 }` |
| value `Run`, today 0 | `{ action: 'sheet', label: 'Log', ariaLabel: 'Log Run', done: true, pressed: null, step: null }` (a logged 0 is a log) |
| connected counter | `null` |
| time `Reading`, idle / its clock running / another clock running | `start` (`Start the clock on Reading`) / `stop` (`Stop the clock on Reading`) / `start` |
| list, no name | `{ action: 'sheet', label: 'Log', ariaLabel: 'Log this tracker', ... }` |
| project `Reno` | `{ action: 'open', label: 'Open', ariaLabel: 'Open Reno', ... }` |
| archived, or no `uri` | `null` |

`quicklog.js` (generated). `n = normalizeQuickLog({ items: [{ type: 'tracker', uri: 'a', size: 'square', presetId: 'p1' }, { type: 'folder', id: 'f', name: '', items: [{ uri: 'b' }, { uri: 5 }, 'junk'] }, null, { uri: 'c', size: 'huge' }], removed: ['d', 7] })`:

| Call | Result |
|---|---|
| `n` | `{ items: [{ type: 'tracker', uri: 'a', size: 'square', tap: 'p1' }, { type: 'folder', id: 'f', name: 'Folder', items: [{ type: 'tracker', uri: 'b', size: 'full' }] }, { type: 'tracker', uri: 'c', size: 'full' }], removed: ['d'] }` |
| `normalizeQuickLog(null)` | `{ items: [], removed: [] }` |
| `referencedUris(n.items)` | `a, b, c` |
| `findItemSize(n.items, 'b')` / `findTap(n.items, 'a')` | `full` / `p1` |
| `modeFor(n, a / b / d / z)` | `square, full, off, full` |
| `resolveLayout(n, [a, b, e, d])` | `a` (square, p1), folder `f` with `b`, then `e` full (`d` removed, `c` inactive) |
| `moveTopTo(['x', 'y', 'z'], 0, 2)` / `(['x', 'y'], 1, 1)` | `y, z, x` / unchanged |
| `ungroupFolder(n.items, 'f')` | `a, b, c` flat |
| `assignFolder(n.items, 'a', 'f')` | folder `f` = `b`, `a` (square, p1); then `c` |
| `assignFolder(n.items, 'b', null)` | `a`, folder `f` empty, `c`, `b` full |
| `applyMode(n, 'a', 'off')` | items without `a`; `removed ['d', 'a']` |
| `applyMode(n, 'd', 'square')` | `d` appended square; `removed []` |
| `applyMode(n, 'b', 'full')` | unchanged items; `removed ['d']` |
| `tapOptions(counter with presets p1 = 2, p2 = 5 'Big')` | `{ options: [{ value: 'p1', label: '2' }, { value: 'p2', label: 'Big' }], def: 'p1' }` |
| `tapOptions(toggle)` | `{ options: [{ value: 'done', label: 'Mark done' }, { value: 'missed', label: 'Mark missed' }], def: 'done' }` |
| `resolveTap(counter, { tap: 'nope' })` / `(toggle, { tap: 'missed' })` | `p1` / `missed` |

`guardrails.js` (generated): `checkGuardrail({ min: 400, max: 1200 }, 1300, 1, 'kg')`
→ `{ ok: false, message: 'Over the daily cap of 120 kg' }`; `(..., 350, 1, 'kg')`
→ `{ ok: false, message: 'Below the minimum of 40 kg' }`;
`({ max: 30 }, 30)` → `{ ok: true }`; `({ max: 12345 }, 20000, 1)` →
`{ ok: false, message: 'Over the daily cap of 1,234.5' }` (no unit, no
trailing space); `(null, 5)` → `{ ok: true }`;
`hasGuardrail({ min: 0 })` true, `({ step: 1 })` false, `(null)` false.

`homeLetGo.js` (generated): `letGoKey('evening', '2026-10-18', 1)` →
`'evening|2026-10-18|1'`; `laterWithLetGo(laterFor, new Set([that key]))('evening', '2026-10-18')`
→ `[]` where `laterFor` returns `['at://g']` for that day.

`kept.js` (F-models "project and kept"):

- `paceFor(run)` = 20 / 7 (a weekly 20 km sum).
- A goal-carrying project whose linked step's goal is met (Water at 9 of 8
  today): `keptOnDate(proj, [], day(0), NOW, { trackers: [metWater], entriesByTracker })`
  → `true`; without ctx → `false` and ONE warning starting
  `'kept.keptOnDate:'`; `keptOn([proj, metWater], entries, day(0), NOW).kept === 2`.
- `ledgerRows(trackers, entriesByTracker, { window: WEEK, now: NOW })`:
  one row per tracker, 7 cells; `ledgerDays` 7 entries, `[6]` future with
  `text ''`, `[5]` today with text ending `so far`; row 0 cell 6
  `future`, `text ''`, not `blank`, `mark 'future'`; Reading's today cell
  `text` and `figure` `'1h 31m'`, `sr ', so far'`, `aria` ending
  `'1h 31m, so far'`; Run's Monday `mark 'nothing'`, `sr 'Nothing'`,
  `aria 'Mon 14, Run: Nothing'`; Run's today `mark 'pending'`, `blank`,
  `sr 'Still to come tonight'`; Run's Tuesday `figure '8.0'`,
  `text '8.0 km'`; Floss Thursday `done`/`Done`, Friday
  `not-done`/`Not done`; Garden Wednesday `note`/`A note`; Strength
  Tuesday `done`, `text 'Done, 2 rows'`; no `H:MM` clock texts and no
  lower-case `nothing` in any aria.
- The DD1 week (Mon 12 to Sun 18 October 2026, `now = new Date(2026, 9, 18, 20, 12)`,
  trackers built in the bench): `week` per row

| Tracker | This week |
|---|---|
| Water (counter, reach sum 8 daily) | `4 days at 8` |
| Stretch (toggle, daily streak) | `5-day streak` |
| Mood (rating 1 to 5) | `Average 3.3` |
| Run (km scale 1, reach sum 200 weekly) | `14.1 of 20 km` |
| Strength (dataset, count 3 weekly) | `2 of 3` |
| Garden log (note) | `2 notes` |
| Meditate (13 days running) | `13-day streak` |
| Weight (kg scale 1, 718 down to 714) | `−0.4 kg` |
| Reading (time) | `4h 31m` |
| Darts (game: win, loss, draw) | `3 played · 1 won` |
| Shed (project: one done, one linked to a met goal, one open) | `2 of 3 steps` |

  Reading's cells `40m||55m|30m||1h 20m|1h 06m`; Water's today
  `figure '5'`, `sr ', so far'`; Stretch's Monday `sr 'Nothing'`, today
  `sr 'Still to come tonight'`; Mood Monday `figure '3'`; Garden Tuesday
  `sr 'A note'`; Strength Monday `sr 'Done'`. `weekSummary(shed, [])`
  without ctx → `'1 of 3 steps'` plus one warning.
  `weekSummary`: garden `[]` → `'No notes'`; weight `[]` and reading `[]`
  → `''`; weight one reading 712 → `'71.2 kg'`; 712 twice → `'No change'`;
  700 then 712 → `'+1.2 kg'`; water `[]` → `'No days at 8'`; stretch two
  days → `'2 of 7 days'`; a weekly time sum 10800 with 3960 + 3600 →
  `'2h 06m of 3h'`; a counter without a goal 2 + 3 → `'5 cups'`; F-models
  `coffee` (another goal) → `'6 of 7 days'`; a dataset without a count goal
  (two rows one day, one another) → `'2 sessions'`; `ledgerDays` texts read
  `N of M` and today `N so far`.

`entryActions.js` (F-models; `e(t, i)` = the i-th entry):

- `editTargetFor(run, e(run, 2))` → `{ kind: 'history', uri: run.uri, date: day(-4) }`;
  `(run, null, { item: { date: day(-1) } })` → the same with `day(-1)`;
  reading → `{ kind: 'timeEntry', uri, rkey }`; darts → `scorecard`;
  garden → `logComposer`; strength → `formComposer`;
  `(garden, { value: {} })` → `kind 'entry'`;
  `(kitchen, null, { milestoneId: 'm1' })` → `{ kind: 'tracker', uri }`;
  `(garden, null)` → `{ kind: 'tracker', uri }`.
- `deleteActionFor` run `clearDay`, reading `deleteTimeEntry`, garden
  `deleteListEntry`, strength `deleteRow`, darts `deleteGameSession`,
  kitchen `null`.
- `deleteEntry(run, e(run, 2), { actions, toast })` → `true`, calls
  `clearDay(run, day(-4))`, toast `['Entry deleted', 'info', 6000, { label: 'Undo', onAction }]`;
  Undo calls `restoreEntry(run, <the same entry>)`; a session →
  `deleteTimeEntry(reading, entry)`; `(kitchen, null, { milestoneId: 'm2' })`
  → `toggleMilestone(kitchen, 'm2')`, no toast; `(garden, null)` and
  `(kitchen, e(garden))` → `false`.
- With photos (check-journalboard): `photoCount(two blobs)` 2, a plain
  note 0, `{ images: [{ alt: 'no blob' }] }` 0; `deletedWords(0)`
  `'Entry deleted'`, `(1)` `'Entry and its photo deleted'`, `(2)`
  `'Entry and its 2 photos deleted'`; without `confirm` an entry with
  photos is refused (`false`, no action called, no toast; at 80b1978 it
  went ahead), and so is a `confirm` that is not a function; a declined
  `confirm` deletes nothing and was told `{ photos: 2 }`; an accepted
  async confirm deletes it with the two-argument toast
  `['Entry and its 2 photos deleted', 'info']` (no Undo), also on a
  dataset row; an entry without photos is never asked and keeps Undo
  (`['Entry deleted', 'info', 6000, { label: 'Undo', … }]`).
- `liveEntryFor(run, entries, { date: day(-2) })` → `e(run, 3)`;
  `(garden, entries, { rkey })` → that entry; `{ rkey: 'gone' }` → `null`.
  `readingOf(reading, e(reading))` `'35m'`; garden `''`;
  `(kitchen, null, { milestone: true })` `'Done'`; floss `'Done'` /
  `'Not done'`; `readingOf(run, e(run, 2))` `'8 km'`.

`trackers.js` and `folders.js` (F-models "trackers and folders";
folders `f1 Health [water, floss, oldOne, a challenge]`, `f2 Empty []`,
`f3 Gone [a missing uri]`, `f4 (no name) [reading, water]`):

- `groupTracks(trackers, fold)`: first `Health` with 2 tracks, last
  `Everything else`; no archived tracker grouped;
  `archivedTracks(trackers)[0] === oldOne` (newest `archivedAt` first).
- `matchesQuery(garden, q)` for `'', 'gar', 'greenhouse beds', 'GARDEN', 'zzz', '  '`
  → `true, true, true, true, false, true`.
- `folderWords([])` `[]`; a space descriptor never shows;
  `isSpaceDescriptor(descriptor)` and `({ uri: descriptor.uri, value: {} })`
  true, `(f1)` false; `groupTracks(trackers, [descriptor])[0].name === null`.
- `seedMembers(f1, trackers)` → all four (archived and challenge kept);
  `seedMembers(f3)` `[]`; `isChallengeUri(challenge)` true, a tracker
  false; `folderCandidates(trackers, f1)` = the live trackers (not
  `oldOne`); a space tracker never a candidate for a public folder.
  With `members = [water, oldOne, floss, challenge, run]` and `shown` =
  in the candidates: `shownMembers` names `Water, Floss, Run`;
  `moveMember(members, 0, 2, shown)` → `[floss, oldOne, run, challenge, water]`;
  `(members, 2, 0, shown)` → `[run, oldOne, water, challenge, floss]`;
  `(0, 9)` and `(1, 1)` → `members` itself. `setMember([water], run, true)`
  → `[water, run]`; `([water], water, false)` → `[]`; adding a member
  already there → the same array. `outsideMembers([water], cands).length`
  = candidates − 1.

### 5.18 `ownRecords.js` (new; `check-social-models.mjs`, plus generated)

`ownRecordsState(store, online)`:

| `store` | online | Result |
|---|---|---|
| `{ status: 'ready', loadedAt: 1, settledAt: 1 }` | true | `known` (a load this session came back complete) |
| `{ status: 'error', settledAt: 1 }` | true / false | `failed` / `offline` |
| `{ status: 'error' }` | true / false | `failed` / `offline` (generated) |
| `{ status: 'loading' }`, `{ status: 'idle' }` | true | `wait` |
| `{ status: 'loading' }` | false | `wait` (generated) |
| `{ status: 'ready', loadedAt: null, settledAt: null }` | true | `wait` (a snapshot whose load is on its way) |
| `{ status: 'ready', loadedAt: null, settledAt: null }` | false | `known` (a snapshot offline with no load yet stands: offline first) |
| `{ status: 'ready', loadedAt: null, settledAt: 5 }` | true / false | `failed` / `offline` (a partial load proves nothing) |
| `{ status: 'ready', loadedAt: 3, settledAt: 5 }` | false | `known` (a later partial load keeps a complete one) |
| `{}` | true / false | `wait` / `wait` (generated) |
| `undefined` | `undefined` | `wait` (generated) |

---

## 6. Open questions

Numbered as the sections above cite them. Each says what the JS does and
what this spec recommends; none blocks starting the port.

1. **Two `clamp6`s.** `trackerDraft.buildFields` clamps a scale without
   truncating (`'1.5'` → 1.5); `trackerForm` and `onboardingPresets`
   truncate. No editor produces a fractional scale, so Swift keeps `scale:
   Int` and truncates everywhere. Confirm that a fractional scale from a
   foreign record is not worth preserving.
2. **`scaleOf(t) = t.value.scale || 0` is not clamped** (page, tiles,
   kept): a stored string `"2"` would flow into JS arithmetic as a string
   (`10 ** "2"` works, `"2" + 1` does not). Swift reads 01's
   `TrackerValue.effectiveScale` (an `Int`, clamped 0...6), which diverges
   only for malformed records. Confirm.
3. **`exportData.localTime` of an invalid date is `"Invalid "`** (the first
   8 characters of `Invalid Date`) in the CSV `time` column. Section 2.0.5
   reproduces it for byte parity; writing `""` would be cleaner. Decide.
4. **A retired `inputMethod: 'timer'`** on a number tracker reads back in
   `draftFromTracker` as the substrate's first method (`toggle`), so its
   settings show "Yes or no". `settingsPatch` diffs two drafts that both
   say `toggle`, so the stored `timer` survives a Save unless the person
   touches the input, and `inputMethod` is held to the stored value once
   entries exist. Keep (no such records exist after the D-7 hard swap) or
   map `timer` to `value` on read?
5. **`trackerSettings.goalPeriods` reads the real clock inside**
   (`analytics.buckets` anchors on today while the filter uses `now`), and
   the bench builds its entries off the real clock for that reason. Swift
   passes `now` to both; identical whenever `now` is the real clock.
   Confirm the divergence for a pinned `now` is acceptable (it only
   affects tests).
6. **`fmtShort` strips trailing zeros with `/\.?0+$/` after `toFixed`**: in
   a locale whose decimal or group separator is not `.` the regex either
   misses or eats a group separator. The JS uses `toFixed` (always `.`),
   so it is safe today; keep Swift on `jsToFixed` (POSIX) and never
   localize these figures, or decide to localize figures app-wide (a
   bigger product question for 10-design-system).
7. **`connection.getByPath` reads inherited JS properties**, so a path
   ending `.length` gives a string's or array's length. Swift supports
   object keys, integer array indices and `length` (UTF-16 for strings)
   and returns nil for any other inherited name (`constructor`,
   `toString`). Confirm nobody relies on more.
8. **`flattenPaths` depends on JSON key order** (the field suggestions are
   offered in the sample record's own key order). 01's `JSONObject` is an
   unordered dictionary. Recommend 03's `ConnectionService` decodes sample
   records with an order-keeping decoder (or keeps `[(String, JSONValue)]`
   pairs for this path only).
9. **Photo metadata.** The web's canvas re-encode drops EXIF (location
   included); ImageIO keeps it unless told otherwise. Recommend
   `ImagePrep` always strips GPS (`kCGImagePropertyGPSDictionary`) and
   orientation-normalizes; confirm stripping all EXIF is wanted.
10. **`resolveImageUrl` caches a failed PDS lookup as `null` for the whole
    session**, so a transient DID-resolution failure hides that account's
    images until relaunch. Recommend the Swift `ImageService` caches
    failures for 5 minutes only.
11. **Emoji the OS cannot draw.** `emojis.js` is generated from Unicode
    data newer than some iOS versions' fonts. Keep every entry (search
    ranking depends on the list) and let the picker hide glyphs
    `CTFontGetGlyphsForCharacters` cannot draw? Or regenerate the JSON for
    the iOS 27 emoji set (changes search results vs the web)?
12. **`firstRun.checkinWrites` pushes an `update` with `added: 0`** (the
    comment says such a write is dropped). Swift keeps the code's
    behaviour (the store's update is a no-op merge). Fix both, or keep?
13. **`youSettings.updateCheckWords`** (the "check for a new version" row)
    has no meaning on iOS (the App Store updates the app). Recommend
    dropping the row and showing the app version and build as a plain
    reading instead; 13-screens-social-you decides.
14. **`TrackerDraft` naming across specs.** This spec makes `TrackerDraft`
    a `Sendable` value type (the JS draft). 23-swiftui-xcode27 sketches
    `@Bindable var draft: TrackerDraft` as an `@Observable` class, and
    02-store mentions `updateTracker(_:mutate: (inout TrackerDraft) -> Void)`.
    Recommend: the value stays `TrackerDraft`; the observable holder is
    12's `TrackerDraftModel`; 02's overload takes `inout TrackerValue`.
15. **01 vs 02 record types.** This spec takes 01's `TrackerRef` /
    `RecordRef<V>` / `RecordPatch`; 02-store's signatures use
    `RepoRecord` and `[String: PatchValue]`. The coordinator should pick
    one envelope and one patch type; every signature here maps
    mechanically (`TrackerRef` ↔ `RepoRecord<TrackerValue>`, `RecordPatch`
    ↔ `[String: PatchValue]` with `.remove`).
16. **Image service naming.** 12 calls `ImageService.resolveImageUrl(did:image:)`
    (and a `BlobURL` helper); 13 calls `Images.uploadBlobImage`. This spec
    uses one `ImageService` actor for all three network functions; 13's
    call sites should read `ImageService.uploadBlobImage`.
17. **Generated data and fixtures.** Section 4 step 0 needs a Node tool
    (`ios/Tools/export-trackerkit-data.mjs`) that imports the JS modules
    and the bench fixtures and writes JSON. The `check-tracker-models`
    fixture is module-local (not exported), so the tool either copies its
    lines or the script is changed to export it (a change to `scripts/`,
    outside this port). Decide which; the Swift tests must not hand-copy
    fixture data.
18. **`Guardrails` name clash.** FoundationModels exports
    `SystemLanguageModel.Guardrails` and 22 writes `Guardrails.default`
    unqualified; this spec names the entry-bounds helper `EntryGuardrails`
    to avoid an ambiguous type in the app target. Confirm.
19. **How HealthKit-backed trackers present themselves here.** (Settled by
    00 C-8: every surface below reads `Connections.logsItself(_:device:)`;
    Build corrections, K2.10b.) Every
    "logs itself" surface keys on `Connections.hasConnection`
    (`value.connection.collection` truthy): the glyph (`plug`), `OneTap`
    (nil), `refusalFor`, `mainAction`'s reason, the export's `auto`
    column (not `kindOf`, which reads the draft's own `connection`, 2j2). If 20-healthkit stores the Health link as
    a `connection` with a pseudo-collection (`health.*`), all of that works
    unchanged but the web would try to `listRecords` it; if it is a
    separate field (`healthLink`), each of those functions needs one more
    branch. 20 decides; this scope needs to know which.
20. **Locale of copy.** Every string here is English, and dates go through
    `toLocaleDateString(locale)` with the browser default. Swift passes
    `Locale.current` to the date templates, so a French device gets French
    dates inside English sentences (as the web does today). Confirm, or
    pin the locale to `en` until the app is localized.
21. **`agentInstructions.js` is unreferenced in the web UI** (salvage).
    13 plans a SKILL.md export on iOS. Ship it in v1, or leave it for a
    later release (the port is cheap either way)? **Update 2026-11-22:**
    no longer unreferenced: the web's Settings now has Agent access
    (`screens/settings/AgentSheet.jsx`, section 2.34), which copies the
    instructions and downloads `SKILL.md`. The question is now only
    whether iOS v1 has the row (00 I-39, whose default was argued from "no
    web screen uses it").
22. **Haptics preference.** The web reads `preferences.haptics` (absent =
    on) but Concept D's You screen has no row for it (10-design-system
    open question 7 recommends adding one on iOS). Swift honours the
    synced value either way.

---

## Verification log

Adversarial pass over this file against the source at
`/home/user/habit-tracker` (2026-10-20), every claim re-derived from the JS,
not from this document. Throwaway scripts only under the session scratchpad;
nothing in the repo changed except this file.

### What was checked

| Category | Count | How |
|---|---|---|
| Inventory completeness (exports per scoped module) | 41 modules, every export | `grep "^export"` per file against section 1; youSettings' 50 exports counted one by one against 2.31 |
| Constants, enums and verbatim tables | 46 | read against the source: `EMPTY_DRAFT`, the limits, `NOTE_PRESET`, `OPTION_GROUPS`, the ten `PRESET_CATALOG` defaults (01's table), `INPUT_METHODS`, `KINDS`/`AUTO_KIND`/`NOTE_STYLES`/`NUMBER_INPUTS`/`STEPS`/`VISIBILITY`, `TRACKER_GLYPHS` (20), the 75 emoji code points (printed with Node), `NAME_GLYPH` (10), `INPUT_GLYPH` (18), `SUBSTRATE_GLYPH` (6), spec.js constants, charts/dashboard option tables, `KNOWN_SOURCES`, `FILTER_OPS`, `EXAMPLES`, image constants, emoji catalogue (9 category counts, 1914, `SUGGESTED_EMOJIS`, `STOP`, the scoring tiers), `CHECKIN_TIMES`, `IDEAS` (15), the landing data arrays, `LOOK` (13), `SOURCE_NOUNS`/`SOURCE_TITLES`, `TITLES`, `PATTERNS`, `PERSONAS`/`ESSENTIALS` |
| Algorithms (pseudo-code read line by line against the JS) | 52 | `buildFields`, `clampText`, `cleanRating`, `serializeMilestones`, `draftFromSpec`, `draftFromPreset`/`presetGoal`, `previewPace`/`summaryLine`/`previewReading`, `pickKind`/`seedConfig`, `createBlocker`/`settingsBlocker`, `removedParts`, `setColumns`/`setTotals`, `setPolarity`, `searchIdeas`, `shapeOf`, `previewModel`, `autoPreviewTile`, `goalLineFor`, `defaultGoal`, `checkinWhen`, `draftFromTracker`, `locksFor`, `settingsPatch`, `previewTracker`, `draftChanged`, `mergeMilestones`, the trackerSettings readers (`goalPeriods`, `goalEquals`, `categoryRows`, ...), `heroModel`, `monthModel`/`monthMeta`, `weekStats`, `rowWords`, `historyItems`, `mainAction`, `amountPlan`/`numberWrite`/`presetWrite`/`logLabel`, `emojiParts`/`glyphNameFor`, `serializeSpec`/`parseSpec`/`parseColumn`/`parseFilter`/`secondsWords`/`parseGoal`/`parseShare`/`parseConnection`, `describe`/`homeCheckins`, the Home day/row/ledger/friends functions, `withLetGo`, `checkinGroups`/`folderGroups`, `tileModel`/`rowFigure`, `computeStat`/`widgetModel`, the dashboard board/rate/draft/tile functions, the kept functions, `oneTapFor`, quicklog, entryActions, guardrails, connection (`deriveEntries`, `flattenPaths`, `cleanConnection`, ...), connectionForm, exportData, folders, images, emojiSearch, firstRun, firstRunIdeas, firstRunProfile, onboarding, youSettings, youNotifications, landingSample/landingModel, onboardingPresets, agentInstructions, haptics/device/geom |
| Test vectors re-run against the real JS (Node 22, `TZ=Europe/London` unless named) | 330+ | the 12 `buildFields` cases; all 70 `presetFields` lines of 2.33.4 (byte diff: identical); the 70-row preset table of 2.33.2 (substrate, input, name, icon, colour, unit/scale, goal, blurb: all identical); the 15 IDEAS rows of 5.13.1 with their seeded fields and glyphs (identical) and `ideaGroups`; the spec.js goal grammar (16), the 11 ordered errors, `serializeSpec(run/reading)`, round-trips, filters, rollups/presets; emoji search (12 queries) and suggestions (6); the three agentInstructions SHA-256 / lengths / line count and `loggableTrackers`; quicklog (12), guardrails (6), oneTap (3), the five CSVs and the export key order, `fieldDetail`/`firstEntryDay`/`plural`; pause/sign-out/blocked/level/XP rows of 5.14; `randomStretch` (4), `rankLine` (3), `ordinal` (13), `timeWords`; glyph names (11) and `emojiParts` (8); trackerForm/trackerSettings spot vectors (12); JS date leniency and the number-formatting row of 5.1 |
| Benches re-run | 14 scripts | all green: check-tracker-form 209, check-trackers 207, check-connection 162, check-glyphs 29, check-welcome 522, check-tracker-models 759, check-social-models 233 (3 hook groups skipped: no esbuild), check-journalboard 233, check-friends 52, check-timeprojgame 139, check-sharing 26, check-spaces 58, and (with `react`/`react-router-dom` stubbed through a scratch Node loader, since the repo has no `node_modules`) check-home 45 and check-you 26 groups. check-preview-social needs `@supabase/postgrest-js` and was not run; its `rankLine` vector was re-run directly |
| Verbatim user-visible strings | ~120 | compared character for character while reading each module (U+2019, U+201C/D, U+2212, U+00D7, U+2026, U+2014 in the agent document only) |
| Swift sanity (Swift 6.4.1, Linux, `-swift-version 6`) | 4 compiles | the corrected `Locks`, `OnboardingPreset` accessors, `TrackerPageLog.Write` (`String??`, `Hashable`), `HapticsGate`; `DateFormatter.setLocalizedDateFormatFromTemplate` for the five templates of 2.0.5 in `en_GB` and `en_US` (output identical to Node's `Intl` for all ten); the ICU port of the `run` and `sleep` name regexes with explicit ASCII boundaries and bounded lookbehind (identical to JS on `Sleep  cycles`, `Sleep cycles`, `Cycling`, `Walkthrough`, `Bikes sold`, `Evening jog`, `Cycle tracking`, `Night walks`, `Make the bed`, `In bed by 11`, `Naps`), and ICU's own `\bwalk` failing on `Caféwalk` as 2.0.3 says |

### Corrections made (old → new)

1. Fact 18: "`reach 2.5 h` reads `2.18000` → 2.18" → the real 2.18 is
   stored `toStored(2.18, scale)` (2 at scale 0, 22 at scale 1, 218 at
   scale 2). Re-run: `targetValue` 2 at scale 0.
2. 2.8.3 `parseFilter`: the "matches early" example `'this is x'` is an
   ordinary match (`{ path: 'this', op: 'eq', equals: 'x' }`) → the early
   match is shown with `'my isbn is x'` → `{ path: 'my', op: 'eq', equals: 'bn is x' }`.
3. 2.29 `profileWrite('fresh')`: "each field only when `typed.name` /
   `typed.bio`" → both keys always present, `''` for an untyped field.
4. 2.31.5 `actorInitials`: "`did.split(':')`" → `n.actor_did` (the field
   the JS reads), with the `String(... || '')` guards.
5. 2.32.2 `moodFor`: "past = first six non-null" → `values.slice(0, 6).filter(v => v != null)`.
6. 2.33.3: "`getPreset(id)` returns the frozen preset" → not frozen (the
   source comment says "Freeze" but no `Object.freeze` is called).
7. 2.0.5 date table, `yEEEEdMMMM` en-GB example "Sunday 4 January 2027" →
   "Monday, 4 January 2027" (4 January 2027 is a Monday, and en-GB adds a
   comma once the year is in; verified in Node and in Swift on Linux).
8. 3.3 `Locks` (would not have matched `locksFor`): fields
   `inputMethod, scale, rating, format, source: Bool` +
   `storedFieldKeys` → `inputMethod, scale, ratingRange, game: Bool` +
   `fieldKeys: Set<String>` (the keys of 2.3.17 exactly).
9. 3.3 `OnboardingPreset`: `public var name: String { get }` etc. (protocol
   syntax, does not compile in a struct) → computed accessors over `raw`
   using 01's `JSONValue.stringValue`.
10. 3.3 `ExportData`: "encode with `TrackerJSON.encoder` with `.sortedKeys`
    OFF and an ordered object type" → 01's `JSONObject` is an unordered
    `Dictionary` and no Foundation encoder keeps insertion order; write the
    18 top-level keys by hand (or carry ordered pairs).
11. Fact 20: the list of clock readers was incomplete → adds
    `analytics.buckets` inside `goalPeriods`, `connectionForm`'s
    `rowId()` (`Date.now()`), and `landingMoment`'s fallback for an invalid
    `now`.
12. 3.1 `Util/You/YouSettings.swift` listed `BackParent` as a youSettings
    type → it ports `hooks/useYouBack.js#backParent` (outside this scope,
    13's); check-you tests both.

Items 1, 5 and 11 were imprecise rather than wrong; 2, 3, 4, 6, 7, 8, 9,
10 and 12 were wrong.

### Added

- 2.16 `windowKeys`: a window without `start`/`end` gives `[]`.
- 2.23: the MIME types and indent of the two JSON downloads, the
  `exportTrackerCsv` signature with `ctx`, and the `slug` fallback to
  `tracker`.
- This log.

### Cross-spec conflicts (noted, not resolved)

- `PRESET_CATALOG` row type: this file's `Drafts.preset(for:)` /
  `applyPreset` take `CatalogPreset`; 01 (`Model/Kinds.swift`) names it
  `PresetTile`.
- Linked-milestone context: this file says `TrackerContext` "is 04's
  `{ trackers, entriesByTracker }`"; 04 defines it as `ProjectContext`
  (with an extra `now: Date?`).
- Haptics: this file's `HapticIntent` (7 cases, TrackerKit) and
  `Haptics.fire(_:)`; 02-store's store takes
  `haptic: @MainActor (HapticKind) -> Void` with `HapticKind { light, medium }`;
  11 calls `Haptics.tap()`.
- Toasts: this file says `ToastKind`/`ToastAction` are 11's `ToastCenter`
  types; 02-store defines both (`ToastKind { info, success, error }`,
  `ToastAction { label, perform: @MainActor @Sendable () -> Void }`).
- DID resolution: this file's `ImageService.init(repo:resolver: DidResolver)`
  and section 4.1/4.2 name `DidResolver`; 03 defines the actor as
  `IdentityResolver` (`resolvePdsEndpoint` returns `DidResolution`).
- Filter op enum: this file's `FilterOp` vs 01's `ConnectionFilterOp` (this
  file already says reuse 01's).
- OneTap entry point: this file `OneTap.action(for:entries:running:now:)`,
  11 `OneTap.action(for:entries:running:)` (no `now`), 12
  `OneTap.oneTapFor(...)`.
- 13 calls `ExportData.allJson(store)` and `EntryActions.delete`; this file
  names them `ExportData.exportAllFile(_:now:)` / `exportDocument` and
  `EntryActions.deleteEntry`.
- Already raised in section 6 and still open: `Util/…` paths vs 12's
  `Trackers/…`, `Forms/…` paths (3.1); `TrackerDraft` value vs 23's
  `@Bindable` class (OQ 14); 01 `TrackerRef`/`RecordPatch` vs 02
  `RepoRecord`/`PatchValue` (OQ 15); `Images` vs `ImageService` (OQ 16);
  `EntryGuardrails` vs 22's `Guardrails` (OQ 18).

### Residual concerns

- `flattenPaths` order (OQ 8) cannot be met with 01's unordered
  `JSONObject`; the field-suggestion order will differ from the web unless
  03 keeps the sample records' key order.
- The section 5 bench-derived vectors were confirmed by the benches
  passing, not re-derived one by one; the benches that import React
  (check-home, check-you) ran only with a stubbed `react`, which their
  pure-model groups do not exercise but a hook-level change could.
- check-preview-social was not run (missing `@supabase/postgrest-js`).
- `goalPeriods` anchors `buckets` on the real clock (OQ 5); Swift tests
  that pin `now` must build their entries the way check-tracker-form does
  or accept the divergence.
- The emoji keyword data is generated from npm packages pinned at build
  time; a regenerated `emojis.js` changes the 5.12 vectors.

---

## Update log (2026-11-22: web 80b1978 → 71efad6)

Every module in this file's scope, plus the new `src/utils/ownRecords.js`,
was diffed against 80b1978 (`git diff 80b1978 HEAD -- <path>`) and the
changed ones read at HEAD. Values were re-run with Node 22.23.5 against the
HEAD modules (`TZ=UTC` for F-preview-utc, `Europe/London` otherwise, `en_GB`
where a row says so) with throwaway scripts in the session scratchpad;
nothing in the repo changed except this file.

**Sections changed, and the web source each now follows:**

- Front matter: `ownRecords.js` in scope; `check-social-models`
  (ownRecordsState) and `check-preview-social` (remoteReadFailure) among the
  benches; `mobileAutofocus.js` keeps its behaviour rules.
- 0: fact 4 says a check-in's amount card writes the day's total
  (`trackerPageLog.js` header, the owner's call of 2026-10-20); new fact 21,
  a failed load is never read as none or gone (`trackerPage.js#missingState`,
  `ownRecords.js`).
- 1.3, 2.3.22, 3.3, 5.3: new `keepRowIds(prev, next)`
  (`trackerForm.js#keepRowIds`, called by `hooks/useTrackerSettings.js#load`).
- 2.3.10, 5.3: a project draft with no steps previews the board's empty
  tile `{ value: '', unit: '', note: 'No steps yet', chart: 'none' }`
  (`trackerForm.js#previewModel`).
- 1.5, 2.5.3, 2.5.6, 2.5.7, 2.5.8, 3.1, 3.4, 5.5 (`trackerPage.js`): new
  `missingState` and `remoteReadFailure` with Swift `LoadFacts`,
  `MissingState`, `RemoteReadFailure`; `monthModel.meta` is `''` for a
  tracker with nothing ever logged; `historyItems` items carry `at`; the
  foot's names start with their words (`Mark done: … today`,
  `Done: … today. Undo`, `Add past session for …`, `Same again: …’s
  session`); a project with no next step has no foot (the
  `'Add steps in settings.'` reason is gone).
- 1.10, 2.10, 4.1, 4.2, 5.8 (`homeModel.js`): new `dueSoon` (Home's hero and
  the sidebar's chip), `remindsHere(…, live)` and `homeCheckins({
  remindersLive })` (`hooks/useRemindersLive.js`), `FRIENDS_FAILED` and
  `friendsQuiet({ failed })` with people kept shown first, `daysFmt`, and
  `rankLine(ranked, v, fmt, unit)` rebuilt on 06's `groups.js#gapWords`
  (ties, lower-is-better, time boards); the import graph gains
  `homeModel → groups (06)`.
- 1.15, 2.15.2, 2.15.6, 5.10 (`dashboard.js`): new `archivedChartable`; a
  heatmap whose busiest day is 1 drops "the most … in a day" from its alt.
- 2.17, 5.17 (`oneTap.js`): a toggle's `ariaLabel` is
  `${name} done today` whatever its state (`pressed` carries it).
- 1.19, 2.19, 5.17 (`entryActions.js#deleteEntry`): an entry with photos is
  refused without a `confirm`.
- 1.31, 2.32.2, 4.1, 4.2, 5.13 (`landingModel.js`, PR #162):
  `{ moment, sample, tiles, challenge }`, `LANDING_TILES` of eight (adds
  Mood and Garden log); the hero, Mood card and week ledger are removed,
  with their vectors; new tile vectors.
- 1.32, 2.31, 3.1, 5.14 (`youSettings.js`, 55 exports): new
  `engagementAppliedWords`, `xpDifferenceWords`, `AGENT_ACCESS_WORDS`,
  `agentTrackersWords`, `agentSpaceWords` (the shipped words for 00 I-34's
  "Use it for all" toasts and the Achievements XP note);
  `levelCardProps.xpToNext` is a number and its label reads
  `… 340 XP to 10.`.
- 1.33, 2.34, 3.1, 4.1, 5.16 (`agentInstructions.js`): `loggableTrackers`
  leaves space trackers out; new `spaceTrackersLeftOut`; Settings' Agent
  access (`screens/settings/AgentSheet.jsx`) uses the module now. The three
  SHA-256 vectors re-ran unchanged.
- 1.34, 2.35, 3.1 (`mobileAutofocus.js`): the new `opensKeyboard` and
  `autoFocusedField` are dropped with the guard; their rules (a time or
  date field opens a picker, not the keyboard; the list of taps that may
  focus the field they create) are written out as the view convention.
- 1.36, 2.36, 3.1, 3.4, 5.18: new `ownRecords.js#ownRecordsState`, file
  `Util/Trackers/OwnRecords.swift`.
- 2.1: `trackers.js`'s doc comment now agrees that a tracker in two folders
  is drawn in both.
- 6, open question 21: `agentInstructions.js` is no longer unreferenced.
- Bench counts in the 5.3, 5.5 and 5.13 headings: 218, 234 and 455 checks
  at HEAD (209, 207 and 522 at 80b1978; check-welcome lost the hero, Mood
  card and ledger groups).

**Checked and found unchanged at HEAD** (no diff since 80b1978):
`trackerSettings.js`, `trackerGlyph.js`, `spec.js`, `presetShape.js`,
`homeLetGo.js`, `boardGroups.js`, `boardTiles.js`, `kept.js`, `quicklog.js`,
`guardrails.js`, `connection.js`, `connectionForm.js`, `exportData.js`,
`folders.js`, `images.js`, `emojiSearch.js`, `constants/emojis.js`,
`firstRun.js`, `firstRunIdeas.js`, `firstRunProfile.js`, `onboarding.js`,
`landingSample.js`, `youNotifications.js`, `device.js`, `haptics.js`.
Changed in comments only, no behaviour or string: `trackerDraft.js`
(`buildPresetFields` has no caller, as 1.35 says), `trackerPageLog.js`
(the amount-card note, carried into fact 4), `charts.js`, `geom.js`,
`trackers.js`, `constants/onboardingPresets.js` and `constants/kinds.js`
(01's). No string in this file names the app, so `APP_NAME` touches
nothing here; `SPACE_COPY.notEncrypted` (D-8) is not quoted here either.

**Benches run at HEAD, all green:** `check-tracker-form` 218,
`check-trackers` 234, `check-connection` 162, `check-glyphs` 29,
`check-welcome` 455, `check-tracker-models` 892, `check-social-models` 355,
`check-journalboard` 234, `check-friends` 55, `check-timeprojgame` 139,
`check-sharing` 26, `check-spaces` 58, `check-home` 46, `check-you` 32,
`check-shell` 708 (`autoFocusedField`) and `check-preview-social` 55 (one
known gap against the artboards, its README's). `node_modules` is installed
now, so check-home, check-you and check-preview-social ran unstubbed, which
the first pass could not do.

**Not re-derived:** the section 5 vectors of functions with no diff were
not re-run one by one (their benches pass). The heatmap alt figures that
depend on the real clock (`20 of 91 days logged`) are quoted for a Sunday
`now`; the bench asserts only their start, end or pattern, and so should
the Swift tests.

---

## Build corrections

- 2026-11-22, §4.2 step 0: the preview variant written as `default` is keyed `artboard` (`fixture.mjs`'s own name for it, and what check-home passes); the 70 `presetFields` outputs go to `Fixtures/preset-fields.json` rather than into `onboarding-presets.json` (they are test data, and that resource ships in the app); a note says what S0.4's tool writes and where its file list is.
- 2026-11-22, §0 fact 9 and §2.0.4 (K1.1 fixer round 1): "Swift `Character` iteration matches `Intl.Segmenter`" is wrong for stacked consonants: `clampText('ស្រី', 1)` keeps the whole word in JS (one cluster, four code points) and a `Character` cuts it after the joining sign. Node 22 and Chromium (Unicode 17) join consonant + joining sign + consonant in twenty scripts; the Swift 6.4 standard library in six. `JSText.graphemes` writes the rule out with its own tables.
- 2026-11-22, §2.0.6 (K1.1 fixer round 1): `JSDate.parse` reads two more forms V8 reads, `±HHMM` and a space for the `T`, because `recordLocalDate` parses other apps' timestamps (01 §3.6).
- 2026-11-23, §3.1 (2e): the tests are under `Tests/TrackerKitTests/Util/`, each in the subfolder of its source file, as 00 §4.6 has it; the section said `Tests/TrackerKitTests/Trackers/` and so on. `Platform/HapticIntentTests.swift` is added: `HapticsGate` had no suite. `TrackerList`'s tests are in `BoardGroupsTests` and `EmojiCatalog`'s in `EmojiSearchTests`, the suites of the files they share.
- 2026-11-23, §3.1 and §3.3 (2e, entryActions): `DeleteToast` is removed from the type list: no section declared it and `deleteEntry` hands its toast's four arguments to a closure. `EntryDeleteActions`, `deleteEntry` and its two closures are `@MainActor` and the toast's time is a `Duration?` (00 §5); a `@MainActor` closure type is `Sendable`, so a caller's closure may capture main-actor state. `reading(of:)` takes `locale:` (C-31). `EditTarget.date` and the cleared day are the entry's `date` when it is a string.
- 2026-11-23, §3.3 (2e, quicklog): `normalize` and `addFolder` take `newId:`, the maker of a folder's id, where the section called `generateRkey()` inside: only `TIDGenerator.shared` and `SystemIDSource` read the clock (00 §3.8), and a fixture can then hold the answer. `tapOptions` returns `TapOptions` (§3.1's type) and `TapOption.value` is `String?`, nil for a preset with no id (JS `undefined`); `TapOptionValue` is declared with its six cases. `updateFolder`'s `name` and `icon` are each left alone when nil.
- 2026-11-23, §2.21.2 (2e): `getByPath` does not read a character of a string by its index (`text.0`), which is an own property in JS and no inherited one; C-52 has keys, list indices and `.length` only. A day `deriveEntries` cannot store is left out (`SyntheticEntry.value` is an `Int`). `matchesFilters` is typed (`[ConnectionFilter]?`); `deriveEntries` reads the connection's own list, where a `null` item fails every record. `cleanConnection` takes and returns a `ConnectionConfig` and reads a `collection`, `field`, `dateField` or `path` that is not a string as blank, where the JS throws. FILTER_OPS is `Connections.filterOps` with `label` and `needsValue` on 01's `ConnectionFilterOp`. `summarizeEntries` returns `(days, total, metric)`.
- 2026-11-23, §2.24 (2e): `folderCandidates` compares `RepoRecord.spaceURI`, so a tracker with a space URI and no `space` is not offered to a public folder; the JS reads `space` alone. No store holds such a record.
- 2026-11-23, §3.1 (2e, as built): `FirstRunProfile.isRecordNotFound(code:error:status:message:)`, `inviterName(ref:displayName:handle:)`, `inviterHandle(ref:handle:)` and `profileWrite(_:draft:typedName:typedBio:)` take the fields the JS reads (03's error and profile types and 02's `PendingReferrer` are not built yet), with `FirstRunProfile.Mode` (`sync`, `import`, `fresh`) and `Fields`; `ProfileProbe` is `{ status, record }` with `Status`. `LandingSample.moment(_:cal:)` and `buildWeek(_:cal:)` take the calendar; an invalid `now` has no Swift counterpart. `LandingWeek.device` is the raw object (`{ times, window, remind }` by check-in id) until 04's `CheckinDevice` exists. `EmojiCatalog.all` is `[EmojiEntry]`; a bundle without the resource gives an empty catalogue.
- 2026-11-23, §0 fact 7 and §2.7.1 (2e): "`(?i)` folds ASCII the same way for these ASCII words" is wrong. ICU's `(?i)` folds U+017F (long s) and U+212A (Kelvin sign) to `s` and `k` (measured on Linux: `(?i)sleep` matches `ſleep`, `(?i)walk` matches `walK`); the JS `i` flag without `u` does not (both are `false` in Node). `TrackerGlyph` lowers A to Z in the name and matches without `(?i)`; ICU's `\s` is not the JS set either (measured: it has U+0085 and no U+FEFF), so the class is written out.
- 2026-11-23, §2.33.1, §3.1 and §3.3 (2e): `buildPresetFields` is ported, as `OnboardingPresets.buildPresetFields(_:now:newId:)`; the section said Swift ports only `presetFields`, and unit 2e's task asks for it checked against `preset-fields.json`. The app still calls only `presetFields`. `OnboardingPreset` has `init?(raw:)` (nil without one of the six substrates) and `id` is `""` for a preset with none; `OnboardingPresets.presets` is the catalogue in order; `preset(_:)` and `persona(_:)` take an optional id. `getPreset` of an inherited name (`toString`) is a function in JS and nil here (§2.33.3).
- 2026-11-23, §3.1 and §3.3 (2e, trackerGlyph): `colorId(of:)` and `ColorSource` are gone from the listing (00 §5 moved them to `TrackerLabels.colorIdOf`). `name(for:kind:)` has an overload for a stored `TrackerRef` beside the `GlyphSubject` one (a bare `nil` reads as no tracker). `draftAsTracker` is built over the five things the JS reads of a draft, because `TrackerDraft` is step 4's; the `TrackerDraft` form joins then. `challengeAsTracker` reads the record raw, so a substrate this app does not know still makes a tracker, as in the JS. The four tables are public.
- 2026-11-23, §3.1 (2e, as built): `PresetShapes.shape(substrate:inputMethod:)` is the rule of `shapeOf` over the two strings it reads (an `OnboardingPreset` cannot be made without a substrate, and the JS reads the input method whatever the substrate). `FirstRunIdea` (00 §5's name for `TrackerIdea`) holds `slot` as `FirstRunIdea.Slot` and `custom` as a `Bool`; `ideaIndex` returns `IdeaIndex`, ordered as the JS `Map` is, its ids compared by code unit. `EmojiSearch` tells letters and digits by `Unicode.Scalar.Properties.generalCategory` (the `\p{L}` and `\p{N}` of §2.26.2) and uses no regular expression.
- 2026-11-23, §2.23 and §5.11 `exportDocument` (unit 2w fixer round 1): the document's `runningTimer` has all four of the clock's keys, `category` and `note` as `null` when there is none, as trackerStore.js holds every clock it makes; the section did not say, and its one vector has no clock running. `RunningClock.json` (02 §3.2, Build corrections) is that object, and a vector with a clock is added. Found in 2w's review: built from the Swift clock's optionals with a map, the export would have lost the two keys.
- 2026-11-23, §3.3 and §2.18 (2e fixer round 1, quicklog): `referencedUris` returns `[String]`, each URI once in first-seen order, where the section had `Set<String>`. The JS answers with a `Set`, which tells two URIs apart by code unit; a `Set<String>` calls two spellings of one character one URI (`at://d/c/é` typed as one code point and as `e` + U+0301: `referencedUris(items).size` is 2 in Node, and the port said 1), and `resolveLayout`, which read that set, then listed an arranged tracker a second time as a trailing row. `moveChildTo` had the same fault another way: it told "no move was made" by comparing the folder's lists with `==`, so a move that swapped two spellings was dropped; it now asks the places, as `moveIndex` does (the JS's `next === kids`). The rows of `js-leaves-quicklog.json` now hold arrangements with both spellings, and the suite compares every answer as written, not by Swift's `==`. No real URI is affected (a DID, an NSID and a record key are ASCII).
- 2026-11-23, §2.19 and §3.3 (2e fixer round 1, entryActions): `deleteEntry` hands its toast closure a time every time: `undoTTL` (6000 ms) with Undo and `plainTTL` (3500 ms) without, where the section said nil for "the toast's usual life". The JS hands the toast without Undo no time and `pushToast` gives it its default 3500 ms; but the closure's `Duration?` is `ToastCenter.push`'s (00 §3.12), where nil is a toast that stays, so the plain wiring `{ toasts.push($0, $1, ttl: $2, action: $3) }` would have left "Entry and its 2 photos deleted" up until dismissed. `js-leaves-entries.json` now holds, for each toast, how long the web's own toast store keeps it (`stays`). `ToastKind` and `ToastAction` are 2w's, in `Store/ToastCenter.swift`: the stand-ins this unit had are gone.
- 2026-11-23, §0 fact 7, §2.0.3 and §2.7.1 (2e fixer round 1, trackerGlyph): the ten name patterns are matched by `NamePattern`, a matcher written out in `TrackerGlyph.swift` that reads each pattern's JS source, and not by `NSRegularExpression`. Fact 7's "its behaviour is the same on Darwin and Linux" could not be checked from Linux, the unit had already found ICU differing from the JS three ways (`(?i)`, `\s`, `\b`), and a pattern Apple's ICU refused would have been dropped without a word (`try?`). The matcher has no ICU and no Foundation in it, so the Linux tests vouch for every platform. It was held to the ICU matching it replaces over 400,000 generated names (none differed), to V8 over the names of `js-catalogues-glyphs.json` and, for its syntax, over 66 small patterns against 125 texts (`patterns`, added). It refuses a source it does not read, counts a repeat in a loop and bounds a lookbehind, so a 200,000-character name is matched on a 512 KB stack.
- 2026-11-23, §3.1 (2e fixer round 1): `FirstRunProfile.isRecordNotFound(_ error: any Error)` is added over the four-key form, now that 2w has declared 03's `XRPCError` and `HTTPStatusError`: the probe hands it what it caught. `ConnectionPreview` is declared in `Services/ConnectionService.swift` (00 §3.7), with `SampleFields`, and no longer in `Connections.swift`. `JSText.includes` moved to `Util/Core/JSText.swift`, public (00 §3.10). `EmojiCatalog` and `OnboardingPresets` still answer an empty catalogue when the bundle has no file they can read, and a debug build now stops there (`assertionFailure`), so an app or widget target built without the resource says so on its first run.
- 2026-11-23, §6 Q19 and `Connections` (K2.10a fixer round 1): `Connections.logsItself(_:device:)` is in `Util/Connections/Connections.swift`, as 00 C-8 (amended by 25 §11.1) defines it: `hasConnection`, or the Apple Health link in effect (`HealthGate.effectiveLink`: this device's entry's link, else the record's `health`) reads. `hasConnection` keeps its JS meaning. The "logs itself" surfaces of Q19 still key on `hasConnection` until K2.10b switches them.
- 2026-11-23, §2.5.8 `remoteReadFailure` (unit 3c): `JSONSyntaxError` is read as `.failed` beside `DecodingError`. `IdentityResolver` parses every public answer with `TrackerJSON.decode`, which throws `JSONSyntaxError`, never a `DecodingError`, so a page that is not JSON (the JS SyntaxError, `'failed'`) would have read as `.missing`. `IdentityTests` reads each of `js-identity.json`'s thrown errors by this rule and gets the web's `remoteReadFailure` answer for every one.
- 2026-11-24, §3.1 and §3.4 (unit 2g builder 2): the scope enum of `goalScopeOf` is `PageGoalScope`, as 00 §5 renames it (01 owns `GoalScope`, `current`/`overall`); both tables said `GoalScope`.
- 2026-11-24, §2.5.8 (unit 2g builder 2): `remoteReadFailure` also reads a `JSONSyntaxError` as `.failed`: it is what `TrackerJSON.decode`, which every public read parses its answer with, throws for a page that is not JSON (the JS `SyntaxError`); the section named only `DecodingError`. `LoadFacts.init` takes each field with a nil default.
- 2026-11-24, §2.16 (unit 2g builder 2): `fmtShort` follows 00 I-28's default, as 04 §2.11.1 does: the zeros are stripped from a `toFixed` figure only, through `GoalText.fmtShort`. In en-US the JS and the port agree on every input.
- 2026-11-24, §3.1 (unit 2g builder 2, as built): `TrackerPage` and `Kept` are structs, not caseless enums, because they read a calendar and a locale and TrackerKit has no `.current` default (00 C-31). `TrackerPage(cal:locale:)` holds a `GoalText` and a `Dates`; what reads neither is `static` (`missingState(_:online:)`, `remoteReadFailure(_:)`, `sourceName(_:)`, `inSpace(_:)`, `visibilityOf(_:)`, `askedIn(_:checkins:)` over 01's `CheckinDef`, `foreignCopy(_:)` over a `JSONObject?`, `listWords(_:)`, `latestPerDay(_:)` and `goalScopeOf(_:)` over 01's `Goal?`, `scopeWords(_:)`); `goalRowWords(_:)` is an instance method and the private `lastDayWord(_:now:)` an internal one. `Kept(project:locale:)` (or `Kept(cal:locale:log:)`) reads a project's steps through the `ProjectModel` it is handed, so the app's one model keeps the warn-once set; `paceFor(_:)` is `static`; `keptOnDate(_:entries:date:now:ctx:)` and `keptOn(_:entriesByTracker:date:now:)` take a day key or a `Date`; `weekSummary(_:entries:window:now:ctx:)`, `ledgerDays(_:entriesByTracker:window:now:)` and `ledgerRows(_:entriesByTracker:window:now:ctx:)` take a `WeekWindow?` (nil is the JS's missing window). `now` has no default (00 C-31); a linked step's goal is judged at it, where the JS hands the goal engine no moment.
- 2026-11-23, §2.17 and §3.1 (2i): `OneTap.action(for:entries:running:now:cal:healthDevice:)`. `running` is 02's `RunningClock` (the store's `state.runningTimer`, which names the tracker `trackerUri`), not 01's `TimerValue` record. `now` and `cal` have no defaults (00 C-31). The trailing `healthDevice: HealthDeviceState?` has no default (00 C-8): the JS's `hasConnection` in the number branch means "fills itself in", so it is `Connections.logsItself(tracker, device: healthDevice?.trackers[uri])`. The other branches keep the JS's, so a time tracker Apple Health reads still offers Start; K2.10b decides that with 25 §9.5 step 8's `both` input. The file also holds 12 §13's `TrackerListRow.sheetWord` as `sheetWord` and `sheetAccessibilityLabel`.
- 2026-11-23, §2.34 and §3.1 (2i): `loggableTrackers`, `spaceTrackersLeftOut`, `build` and `skillFile` take a trailing `healthDevice: HealthDeviceState?` (00 C-8): a tracker whose Apple Health link reads is left out of the agent's table as a connected one is, since an agent's hand entry would be one more hand-logged day over the figures Health fills in. The JS's `!t.value?.connection` stays too (a connection object without a collection is left out, where `hasConnection` is false). §5.16's documents are byte-identical.
- 2026-11-23, §2.34 (2i): `10 ** scale` of a fractional stored `scale` is the platform's `pow`, which can differ from V8's in the last place (`10 ** 2.5`: V8 316.2277660168379, glibc 316.22776601683796). No writer stores one; a whole scale is V8's own power on every platform (`AgentInstructions.v8Pow10`, 2026-11-24 below), and the fixtures draw whole scales only.
- 2026-11-23, §2.0.3 and §2.8.4 (2i): spec.js's regular expressions are not handed to `NSRegularExpression`, which 2e measured differing from the JS in `(?i)`, `\s`, `\b` and `\w`: each is written out as `CodeUnitPattern` nodes in `Spec.swift` and matched by hand over UTF-16 code units, backtracking in V8's order, and held to V8 by `js-readers-spec-parse.json`.
- 2026-11-23, §2.8.3 (2i): `INPUT_METHOD_META[inputMethod]` reads a plain object, so `constructor` and `__proto__` (the two keys of Object.prototype that are lower case already) answer and are no input error; the port keeps that. One read differs on purpose: serializeSpec's `FILTER_OP_LABEL[f.op || 'eq']` reads own keys only, so a stored `op` naming an Object.prototype member (`toString`), which no writer stores, prints `is` where the JS prints the function's source.
- 2026-11-23, §3.1 (2i, as built): `Spec.serialize` takes `cal:` and `locale:` for the goal line (`GoalText(cal:locale:).goalLine`), and its `value:` form has no `saved in` (a value does not say where it lives); `parse(_:cal:)` reads a typed deadline as local midnight in `cal`. `SpecValue` is typed (`Substrate?`, `TrackerVisibility?`, `Engagement?`, `TrackerLabel?`, `Goal?`, `ShareConfig?`, nil where the JS holds `''` or `null`, the unknown `inputMethod` kept as a `String`), with `json` for the JS's shape, and `config` is `SpecConfig`, a new lens over the raw object, so `draftFromSpec` (2j) reads lexicon-shaped figures through 01's lenses.
- 2026-11-23, §3.1 and §3.3 (2i, connectionForm): `ConnectionDraft.metric` is `String?` and `ConditionRow.op` a `String`, the values as written, with `metricChoice` and `filterOp` the typed ones; the section had `ConnectionMetric` and `FilterOp`. A metric or an operator a newer client wrote is kept by every edit, as the JS keeps it, so a save writes it back (`cleanConnection` keeps it): typed, a draft would have turned it into `count` or `eq` on the next save. `ConnectionDraft(_:)` reads a stored connection as it is, with none of `editableConnection`'s defaults, since the JS hands stored connections to the same readers (`summaryRows` shows a `Day from` row for a stored teal.fm connection with no `dateField`; through `editableConnection` it would not). `ConditionRow.id` is `""` on a stored condition; `equals` is the text `String(x)` gives, nil for none.
- 2026-11-23, §1.22 and §3.3 (2i, connectionForm): `withSource(name:unit:connection:collection:newId:)` and `withMetric(unit:connection:metric:newId:)` take the three parts of the tracker draft they read and answer `ConnectionDraftChange` (the connection, and the name and unit to set, nil where the draft keeps its own), because `TrackerDraft` is unit 2j's; 2j can wrap them. `editableConnection`, `chooseSource`, `chooseMetric` and the three condition edits take `newId:` (fact 20's `rowId`), with no default (00 §3.8, C-31: TrackerKit reads no random source of its own; the editor passes its `IDSource`'s), so a fixture can hold their answers; `updateCondition` takes a `ConditionPatch` (path, op, equals; nil leaves one as it is). `previewFacts(_:scale:connectedAt:now:cal:)` takes 03's `ConnectionPreview` (00 §5) and, like `previewWords`, `last7Label`, `recordsWords`, `keptDays`, `recountWords`, `summaryRows` and `connectedDay`, the `cal:` and `locale:` it reads; none has a default (00 C-31). `sourceOf` answers `ConnectionSource`; `fieldChoices`' `sub` and `dateChoices` share `FieldChoice`. The file also holds 12 §13's `autoUnitHint` and `CONNECTION_HONESTY` (`connectionHonesty`), the two exports of `ConnectionFields.jsx`.
- 2026-11-23, §2.22 (2i, connectionForm): nothing in connectionForm.js calls `hasConnection`, so 00 C-8 adds no `healthDevice:` here. Its four regular expressions (`NUMERIC`, `DATE_LIKE`, `/(^|\.)\$type$/`, `/\s*check-?in$/i`) are matched by hand over UTF-16 code units (§2.0.3); the last folds ASCII letters only, as `i` without `u` does, so a Kelvin sign is no `k`. A `fieldChoices` preview cut inside a surrogate pair loses the half the JS keeps (`JSText.utf16Prefix`).
- 2026-11-23, §3.1, §3.3 and §3.4 (2i, charts): the file is `Util/Boards/ChartModels.swift` and the namespace `ChartModels` (00 §5). `ChartType`, `ChartPeriod`, `ChartAggregation` and `ChartStat` are typealiases of 01's `WidgetType`, `WidgetPeriod`, `WidgetAggregation` and `WidgetStat` (the lens enums of the widget record, the same cases), with the words as `word`, so there is one type for each. `ChartFormat` has a fifth case, `.number` (`formatNum`), the widget's `fmt` for anything but time, and `text(_:locale:)` takes the locale `formatNum` needs; `.plain` and `.unit` read `readings.js#fmtReal`, which sits in `ChartModels.swift` under a `MOVE(2g)` note until `Readings` lands (unit 2g writes the first `Readings.swift`). §2.14.2's "`FigureFormat` enum" is `ChartFormat`. Added: `ChartChoice<ID>` (`{ id, label }`), `WidgetOptions` (WIDGET_OPTIONS), `WidgetShare` (the model's `share`: 06 owns `ShareFigure`) and `WidgetSplit` (a split's rows, `valueKey` and `format`).
- 2026-11-23, §2.14 (2i, charts): `computeStat` takes `fmt` as a closure (`(Double) -> String`, `formatNum` when nil), because `Dashboard.widgetTile` hands it a one-decimal average format no `ChartFormat` case names. A stored `config` is read raw where the JS's fallback is not the absent key's: a `period` this app does not know is "Weekly bars" bucketed by the day and `WidgetBody.bars.period` is nil; an `aggregation` it does not know sums with no empty value; a `basis` it does not know counts rows without zero days. A `type` or `stat` it does not know reads as none (§3.4), so an unknown stat's `kindWord` is `Total` where the JS's is `STAT_WORD[stat]`, undefined. `rangeDays` is a whole JSON number, else all time (the lexicon's integer; the JS would compute with a string or a fraction). A dataset field's or a series' `scale` is `Scale.clamp`ed (§2.0.1's open question 2).
- 2026-11-24, §2.34 (2i fixer round 1, agentInstructions): `valueGuidance` prints V8's `10 ** scale` for every whole scale, through `AgentInstructions.v8Pow10`, not the platform's `pow`. V8's whole powers are not the nearest double everywhere (`10 ** 26` is 9.999999999999999e+25, one ulp below; 36 of 0 to 308 are one ulp off it) and glibc's `pow` is off the nearest at 10^23 and 10^210, so the two documents differed at scales 23, 26, 29, 34, 36, 39 and beyond. `v8Pow10` is the nearest double (`Double("1e…")`, correctly rounded on every platform) moved one ulp at V8's 36, and Infinity past 308; `js-readers-agent.json`'s `pow10` holds it to V8 for 0 to 330. A fractional scale is still `pow`.
- 2026-11-24, §2.8 and §2.0.3 (2i fixer round 1, spec): `CodeUnitPattern` compiles its nodes to a small program and searches it depth first with a mark on each (instruction, position) it has tried, kept across every start a search tries. With no back references a place that failed fails however it is reached, so only failing paths are pruned and the match and captures are V8's; a search is at most one step per instruction and position, so a line with a long run of spaces or digits (`column: a` + 30,000 spaces + `b`, `rating:` + 10,000 digits) is linear where plain backtracking, V8's included, is quadratic (it took seconds to minutes before). `(?!x)` is of one unit's class only, the one lookahead spec.js has, and a repeat that can take nothing is refused (none in spec.js). `serializeSpec`'s `/\s*\n\s*/g` collapse of the description is a scan (every leftmost-greedy match is a whole whitespace run that holds a line feed), held to the pattern by a test.
- 2026-11-24, §2.8 (2i fixer round 1, spec): where the JS's cut leaves half a surrogate pair (a filter's words found in lowered text that a capital İ made longer, an items label cut as `slice(0, -1)`), the half is dropped (00 C-60, as `JSText.utf16Prefix` drops it), not made U+FFFD.
- 2026-11-24, §2.17 and §3.1 (2i fixer round 1, oneTap): `OneTapAction.step` is an `Int`, as 02's `stepCounter(delta:)` takes it (00 §5), so a scaled step past `Int` (`entry.step` 1e21, or 1e13 at six decimals), which the JS keeps as a double no record can store, is `Int.max`; the words are the JS's.
- 2026-11-24, §1.22 and §3.3 (2i fixer round 1, connectionForm): `newId:` has no default on `editableConnection`, `chooseSource`, `chooseMetric`, the three condition edits, `withSource` and `withMetric`, and `ConnectionForm.newRowId` (a UUID) is gone: only `SystemStoreClock`, `SystemIDSource` and `TIDGenerator.shared` read a random source (00 §3.8, C-31). 12's editor state passes its `IDSource`'s, as Quick Log's callers do.
- 2026-11-24, §2.14.1 (2i fixer round 1, charts): `widgetConfig` returns 01's `WidgetConfig` lens (00 C-7: lens out where a 01 lens exists), over a `raw` without the keys the JS leaves `undefined`; the section said a `JSONObject`. `sourceOf` takes it back as it is.
- 2026-11-24, §2.12 and §3.1 (2k, boardGroups): `checkinGroups(trackers:checkins:records:entriesByTracker:now:cal:devices:later:healthDevice:)` takes the singleton's value (`CheckinsValue?`, or the bare `[CheckinDef]` in an overload), this device's settings as 04's `CheckinDeviceLookup`, `now` and `cal` with no default (00 C-31), and a trailing `healthDevice: HealthDeviceState?` with no default (00 C-8): a tracker that fills itself in (`Connections.logsItself`, this device's Health entry included) is not counted in `toGo`, as the queue leaves it out, and is still listed in its group. A check-in id that is no string is no check-in (the JS reads a number as its text), and a `finishedAt` that is no date gives `doneAt` `""` where the JS's is null (the meta reads the same).
- 2026-11-24, §2.15 and §3.1 (2k, dashboard): every function that reads a day takes `now:` and `cal:` with no default, and `widgetTile` `locale:` (00 C-31); `draftFields(_:tracker:now:cal:)` takes them too, because the JS asks `hasGoalLine(tracker)` there with the real clock, and returns the widget record's fields as a `RecordPatch` (the fixer round 1 line below). The option lists are 2i's `ChartChoice`s (`RANGES` as `ranges`, `PERIODS`, `AGGREGATIONS`, `STATS`, `chartKinds`, `statOptions`); the Board Select's and `sourceOptions`' choices are `BoardOption`; `deleteBoardWords` returns `DeleteBoardWords`; a tile's chart is `WidgetTileChart`, a calendar's day `HeatmapCell` and a split's part `SplitSegment` (a board tile's split, 2k2's, has the same `{ label, value, display }`).
- 2026-11-24, §2.15.5 (2k, dashboard): `ChartDraft` holds 01's enums, so a stored `type`, `period`, `aggregation` or `stat` this app does not know reads as the default draft's (§3.4), where the JS keeps the string and `draftFields` writes it back; `rangeDays` is read as `ChartModels.wholeDays` reads it (a whole JSON number, else 0), where the JS's `Number(c.rangeDays) || 0` reads `"30"` as 30. `leadStat` answers `.total` for a stored stat this app does not know, which is what the JS's `computeStat` and `NOTE` make of the string, so the tile is the same.
- 2026-11-24, §2.15.4 and §2.15.6 (2k, dashboard): `goalRate` leaves out an entry whose `date` is no `YYYY-MM-DD` day key (`JSCalendar.parseLocal(day:)`; the JS splits any string on `-`), and a bar chart with nothing logged whose `period` this app does not know has the meta `""`, where the JS's `EACH[...]` is undefined.
- 2026-11-24, §3.3 (2j, trackerDraft): `Drafts` takes what it reads and makes, with no defaults (00 §3.8, C-31): `buildFields(_:now:cal:newId:)` (`cal` reads `targetDate` as local midnight; `newId` names a quick pick or a step with no id, the JS's `generateRkey()`), `presetFields(_:now:cal:newId:)`, `draftFromPreset(_:now:newId:)`, `draftFromSpec(_:newId:)` (an optional `SpecParse`), `deserializePresets(_:scale:newId:)`, `serializePresets(_:scale:newId:)`, `serializeMilestones(_:newId:)` and `emptyPreset(id:)`; `specReadBack(_:cal:locale:)` (the goal line's and the quick picks' words), `summaryLine(_:substrateLabel:locale:)`, `previewReading(_:locale:)` and `previewPace(_:scale:unit:substrate:locale:)`, whose `substrate` is `Substrate?` (nil for the JS's `''`). A row's id is `""` until one is made.
- 2026-11-24, §3.3 (2j, trackerDraft): `TrackerDraft.connection` is 2i's `ConnectionDraft?`, which every `ConnectionForm` function takes (`buildFields` hands `cleanConnection` its `config`), and `visibility` is `TrackerVisibility?` (00 C-25); the presets are 01's `PresetTile` (00 §5), with `notePreset` (NOTE_PRESET) added and `option(forPreset:)` taking a `String?`. `graphemes` and `clampText` are not in `Drafts`: they are `JSText.graphemes(_:) -> [Substring]` and `JSText.clampText(_:graphemes:bytes:)` (00 §5, the K1.1 log), which `Drafts` calls.
- 2026-11-24, §2.2.9 (2j, trackerDraft): `applyPreset` reads the preset's `defaults` into `DraftConfig`, so a game's stored-shape `roundFields` come as editor rows with no id yet (`""`), as the JS's have none until `TrackerForm`'s `seedConfig` gives them one; `draftFromSpec` gives the defaults' rows ids as `toDraftRoundFields` does. Added in their own files (§3.1's rows): `TrackerGlyph.draftAsTracker(_ d: TrackerDraft?)` in `TrackerGlyph.swift` (§2.7.4's form over a whole draft, which 2e could not write) and `ConnectionForm.withSource(_:_:newId:)` and `withMetric(_:_:newId:)` over a whole draft in `ConnectionForm.swift` (connectionForm.js's own signatures, over 2i's three-part ones).
- 2026-11-24, §2.2.12 (2j, trackerDraft): a preset's `scale` is `Math.max(0, Math.min(6, Math.trunc(Number(n) || 0)))`, so `'Infinity'` is 6, where 01's `Scale.clamp` (scale.js#clampScale) reads an infinity as 0; `draftFromPreset` reads it through `OnboardingPresets.clampScale` (internal), the clamp `OnboardingPresets.buildPresetFields` uses.
- 2026-11-24, §2.3.21 (2j fixer round 1, trackerDraft): `MilestoneRow.trackerUri` stays `String?` (§3.3), not `String??` or a `linkTouched` flag, and `mergeMilestones` (unit 2j2) reads nil as "the key is there with no link": the JS's `'trackerUri' in r` only matters for a row with a stored id and no `trackerUri` key, and no path makes one. `draftFromTracker` always writes the key; projectSteps.js's `addStep` leaves it out only on a new row, whose id is fresh; `linkStep` writes the uri or `null`; `renameStep`, `moveStep` and `restoreStep` keep the row's keys.
- 2026-11-24, §2.2.6 (2j fixer round 1, trackerDraft): a project's `targetDate` that is not a real `YYYY-MM-DD` day (an impossible day such as `2026-04-31` or `2026-02-29`, a `YYYY` or `YYYY-MM`, a six-digit year such as `+002026-12-01`) is left out, where V8 rolls it over or reads it after `T00:00:00` is appended (`2026-04-31` is 1 May's local midnight); `JSDate.parse` (01 §3.6) reads only a real day. No writer makes such a string (the date picker; `isoToDate` in `draftFromTracker`).
- 2026-11-24, §2.15.5 (2k fixer round 1, dashboard): `draftFields` returns a `RecordPatch`, not a `JSONObject`: a blank title is `.remove`, the JS's `title: undefined`, which `trackerStore.updateWidget`'s spread turns into a record with no title (02's `updateWidget(_:_:)` takes the patch; a dictionary could only leave the key alone, so a cleared name stayed), and `createWidget(dashboardUri:fields:)` takes its `values`. `js-boards-rates.json`'s drafts carry `saved`, the stored chart with each spread over it.
- 2026-11-24, §3.1 and §3.3 (2i2, as built): `TrackerSettings` is a struct, `TrackerSettings(project:locale:)` or `(cal:locale:log:)`, because it reads a calendar and a locale (00 C-31); what reads neither is `static` (`visibilityWords`, `goalScaleOf`, `goalMeasure`, `goalPeriod`, `fieldTypeWord`, `fieldDetail`, `rollupDetail` over raw `JSONObject` defs, `goalEquals` over `Goal?`), and `plural`, `firstEntryDay`, `settingsSummary`, `lockNote`, `goalPeriods(_:entries:goal:n:now:)`, `categoryRows(_:entries:now:)` and `configLine(_:entries:substrate:method:ctx:now:)` are instance methods with no `now` default. A goal measure's `fmt` is `GoalMeasure.Format` (`duration`, `number`, `stored(scale:)`), a value with `text(_:locale:)`; `GoalPeriodSummary.period` is the JS's text (a period this app does not know is bucketed by the day over all time, as the JS buckets it). §2.0.2's one `stableKey` is `TrackerSettings.stableKey(_:absent:)`, public, for trackerForm.js's `sameValue` too (`absent: "undefined"`); `goalEquals` compares the two texts by code unit.
- 2026-11-24, §3.3 (2i2, ExportData): §3.3's `ExportContext`, which no spec declares, is 04's `ProjectContext` (the JS `ctx` is `{ trackers, entriesByTracker, now }`). `trackerCsv` and `trackerCsvFile` take `cal:` (the `time` column's local clock, and the linked steps' goal engine; 00 C-31) and `now: Date` (no default, 00 C-31), the moment a linked step is judged at when `ctx.now` is nil (the JS's engine clock). `exportDocument` returns `OrderedJSON`, not `JSONObject`, which cannot keep §2.23's key order (00 §3.1b names this place); `exportAllFile` writes it with `stringify(indent: 2)`. A record in it is the JS store's envelope in its order, `{ substrate, uri, cid, rkey, space, value }` (`cid` `null` for none, no `collection`), and a value's keys and `entriesByTracker`'s URIs are in `OrderedJSON`'s order (a `JSONObject` keeps no order). `trackerJson` is internal: the app takes `trackerJsonFile` (00 §5). `ExportFile` is also `Hashable`; `csvMime`, `jsonMime` and `allFileName` name the two MIME types and the account's file.
- 2026-11-24, §2.23 (2i2, ExportData): a `createdAt` on a day its month lacks (`2026-02-30T19:15:00.000Z`) writes `Invalid ` in the `time` column, where V8 rolls it into March: `JSDate.parse` reads no such day (01 §3.6's recorded choice). No writer stores one. `localTime` reads a number (or `true`) as milliseconds and a list as its text, as `new Date(x)` does.
- 2026-11-24, §3.1 (2i2, HomeLetGo): `HomeLetGo` is a struct over a `CheckinModel` (`HomeLetGo(model:)` or `(cal:)`), because an occurrence's day is a day in a zone (checkin.js#isDay); `letGoKey` and `laterWithLetGo` are `static`. The let-go keys are `[String]`, `CheckinDeviceStore.letGo` in its order, each told apart by code unit and counted once, since the stand-ins follow the JS `Set`'s order; `laterFor` is `(@Sendable (String, String) -> [String])?` (04's `FlowContext.laterFor`), and `letGoContext` answers `(records:, laterFor:)`. A `now` of nil is the JS's invalid moment (the epoch stamps the stand-ins).
- 2026-11-24, §2.11 (2i2): `laterWithLetGo` leaves out a key whose id or date is empty (`if (id && date)`); the section did not say.
- 2026-11-24, §2.23 and §3.3 (2i2 fixer round 1, ExportData): a record in `exportDocument` is `{ substrate, uri, cid, rkey, space, value }`, as trackerService.js's loads, spaceService.js's and trackerStore.js's optimistic records hold it: `cid` on every record (`null` until a load gives one) and no `collection`. The port had written `collection` in every record and left a nil `cid` out, so no whole-account document matched the JS's bytes; the earlier 2i2 line above said the same wrongly and is corrected. The functions take `now: Date` with no default (00 C-31; §3.3's block had `= Date()`), and the three files have `@concurrent` `async` forms of the same names (00 §6.1 names export serialization), for Your data (13) and the export intent (21) to await.
- 2026-11-24, §2.4 (2i2 fixer round 1, TrackerSettings): `rollupDetail` turns `*` and `/` into `×` and `÷` over the whole text once the names are in, a field's name's own included (`Speed (km/h)` reads `Speed (km÷h)`), as the section says; the port had turned only the expression's own. `goalMeasure` (and `goalPeriods` through it) reads a dataset goal's `key` and its fields' and rollups' keys as strings, as `GoalEngine` and `GoalText` do (00 C-52: no writer makes a keyless field): a goal whose key is none, `null` or a number binds nothing and measures no points, where the JS's `===` binds the first field or rollup whose key is the same.
- 2026-11-24, §2.7.3, §3.1 and §6 Q19 (K2.10b, 00 C-8): the "logs itself" surfaces built so far read `Connections.logsItself` where the JS reads `hasConnection`, each with a trailing `healthDevice: HealthDeviceState?` that has no default and passes `healthDevice?.trackers[uri]`. `TrackerGlyph.name(for: TrackerRef?, kind:, healthDevice:)` wears the plug for a number tracker that logs itself, an Apple Health link that reads included (in the record, or kept only on this device); the `GlyphSubject` overload, for a draft or a challenge's setup, keeps its signature and reads the subject's own value (`Connections.logsItself(value:device: nil)`), since neither is in the device's state. `TrackerPage.askedIn(_:checkins:healthDevice:)` is `never` for such a tracker too, as the check-in queue never asks it (04 §3.11). A link that only saves changes neither. `TrackerGlyphTests.aTrackerAppleHealthFillsInWearsThePlug` and `TrackerPageTests.aTrackerAppleHealthFillsIn` hold them. `OneTap` and `AgentInstructions` were switched by 2i; `refusalFor`, `mainAction`'s reason and the export's `auto` column are not built yet and take the same parameter when they are (not `kindOf`: it reads the draft's own `connection`, 2j2). `HealthPresets.candidates` keeps `hasConnection` (a connection and a Health link exclude each other, 20 §10).
- 2026-11-24, §3.1 and §3.3 (2j2, trackerForm): `TrackerForm` takes what it mints, reads and words, with no defaults (00 §3.8, C-31): `pickKind(_:_:newId:)` (a form's first column, a project's first step, a game's columns), `draftFromIdea(_:now:newId:)`, `draftFromTracker(_:cal:newId:)` (each column, total and quick pick; `cal` reads `targetDate`), `settingsPatch(_:_:_:_:cal:newId:)` and `draftChanged(_:_:cal:newId:)` (both builds at the epoch, as the JS's; `newId` names a quick pick with no id in each build), `previewTracker(_:_:fields:newId:)` and `mergeMilestones(stored:rows:newId:)` (a new step); `stepValue`, `previewModel`, `goalLine(for:shape:locale:)` and `autoPreviewTile` take `locale:`. `autoPreviewTile` takes the draft's `ConnectionDraft?`, `stepValue` a `TrackerVisibility?` (00 C-25), `removedParts` a `TrackerRef?`, `ideaWords` an `OnboardingPreset?`; `kind(byId:)` takes a `String?`, with `kind(_:)` over a `KindID?`. Added: `noteStyles`, `numberInputs`, `steps` (`StepDef`), `onePage`, `DraftShape` (every key; a hand-made one leaves the rest at its default), `PreviewModel.Card`/`Row`/`Tile` with `Kind` and `Chart` enums. `CheckinMembership` is not built: `checkinsWith` and `membershipToggles` answer id lists.
- 2026-11-24, §2.3.9 (2j2, trackerForm): `shapeOf` and `ideaWords` read no clock and mint no id: the JS builds them at the real clock and mints a TID for a row with none, then reads neither. So a `DraftShape`'s connection has no `connectedAt`, and a quick pick or a step that had no id has `""` in the shape; `ideaWords` reads a `draftFromPreset` made at the epoch.
- 2026-11-24, §1.3 and §2.3 (2j2, trackerForm, 00 C-8): no function of trackerForm.js calls `hasConnection` (a draft's own `connection` makes the `auto` kind), so nothing in `TrackerForm` takes the device's Health state.
- 2026-11-24, §2.3.11 (2j2, trackerForm): `autoPreviewTile`'s `[\d,.\s]` is not an ASCII class: JS `\s` is Unicode whitespace without the `u` flag too, so U+00A0 and U+202F (a locale's group separators) are cut with the figure. The port uses `JSText.isWhitespace`.
- 2026-11-24, §2.3.15 (2j2, trackerForm): `checkinWhen` reads a `random` check-in's window as `{ from, to }` only, as the JS reads it (`CheckinWindow(json:)` also takes `{ start, end }`, which the JS here does not); its count is the record's own, at least 1 but not held to 24 (`Math.trunc(Number(count) || 1)`: `30` reads "30 times"), not `CheckinSchedule.effectiveCount`. `checkinsWith` passes over a check-in with no id, where the JS lists `undefined`.
- 2026-11-24, §3.3 and §4's enum table (2j2 fixer round 1, 00 §3.14): `KindID` is `Hashable, Codable` (it rides `FlowRoute.newTracker(step:kind:startIn:)`, which does not synthesize `Codable` without it) and gains `case health` after `auto` (00 §3.14's native-only routes, 25 §3.2: the *From Apple Health* card, `?kind=health`). The web has no such kind, so `TrackerForm` treats it as the JS treats an id it does not know: `kind(.health)` and `kind(byId: "health")` are nil (the card's words are `HealthWords.newTrackerCard`), `kindOf` never answers it, and `pickKind(d, .health, newId:)` is `d` (25 §3.2's seeding from `HealthMapping` belongs to N6.3b, marked `HOOK(N6.3b)`). `TrackerFormTests.theHealthKindIsWhatTheJSMakesOfAnIdItDoesNotKnow` and `aKindEncodesAsItsRawValue` hold them.
- 2026-11-24, §6 Q19 and the K2.10b line above (2j2 fixer round 1, 00 C-8): `kindOf` is not a "logs itself" surface: it reads the draft's own `connection` (`pickKind(d, 'auto')` makes one that `hasConnection` reads as none), so it takes no Health state and is struck from both lists; the 2j2 line above (§1.3 and §2.3) already said so.
- 2026-11-24, §5.3 Settings (2j2 fixer round 1): the `edited` draft spreads the config, `config: { ...d.config, unit: 'mi', scale: 2 }`, as check-tracker-form.mjs writes it; with the config replaced the JS removes `presets`, which contradicts the vector's own `presets[0].value 500`.
- 2026-11-24, §5.3 Preview tile (2j2 fixer round 1): the cases that read `tileModel` and `rowReading` over `previewTracker` (`ring 5/8` over the Water entries, `rowReading` starting `'5 of 8 glasses'`, `goal: null` giving `bars`, a Strength with one row today giving `session` with one row; check-tracker-form's group "the preview tile and row (second review)") are ported with `BoardTiles` (unit 2k2) in `BoardTilesTests`, over `TrackerForm.previewTracker`; `TrackerFormTests` checks the tracker they read.
- 2026-11-24, §2.3.16, §2.3.17 and §3.3 (2j2 fixer round 1): `Locks.fieldKeys` and `settingsBlocker`'s `storedKeys` are `ColumnKeys`, a JS `Set` of keys told apart by code unit, where §3.3 had `Set<String>` (which joins "é" and "e" + U+0301, so a row keyed one way with a blank label read as a stored column keyed the other way). A stored key that is not text is left out of `fieldKeys` (no row's key could match it). `draftFromTracker` reads the colour as `labelOf(v.color)` reads it: text as a colour, an object as a tracker (`.value.color`), anything else (`123456`, `["brick"]`) as none, where the port had read any value as text (`slate`); a stored `categories`, `vocabulary` or rating `labels` that is text spreads into its characters (`[...'abc']`), and one that is neither text nor a list reads as empty where the JS throws. Narrowed on purpose (TrackerForm.swift's header): a project step's stored link that is not text (`trackerUri: 5`) reads as none, so the step reads unlinked and not done and `buildFields` writes `done: false`, where the JS keeps the link (a row's link is a `String?`; no writer stores one).
- 2026-11-24, §3.1 and §2.10 (unit 2n2, 00 C-8): `HomeModel.homeCheckins`, `soFarToday`, `todayTrackers`, `newWeekReadings` and `trackerSubtitle` take `healthDevice: HealthDeviceState?` last, with no default: the queue (`queueFor`/`progressFor`), the "never to log" rule and `automatic` call `Connections.logsItself(t, device: healthDevice?.trackers[uri])` where the JS calls `hasConnection`, and the glyph (`TrackerGlyph.name(for:healthDevice:)`) needs it too; `rowReading`'s ` · auto` still follows `Readings.trackerReading`'s `hasConnection`.
- 2026-11-24, §2.10.4 (unit 2n2): `pending` (a `Set`) and `pendingAt` (a `Map`) are always filled together, so the port holds them as one `PendingTrackers` (URIs by code unit in first-met order, each with the first moment met); `whenAsked(_:_:)` and the `pending:` of `soFarToday` and `weekLedger` read it. `weekLedger`'s `words.pending` is `WeekLedger.pendingWords`, its `footnoteKind` 05's `VisibilityKind` (`public`, `off-profile`), and its `hrefFor` a closure returning `String?`.
- 2026-11-24, §2.10 (unit 2n2, 00 C-31): `HomeModel` is a struct over `cal` and `locale` (as `TrackerPage` and `Readings`); `dueSoon(_:_:now:cal:)`, `remindsHere(_:_:live:)`, `rankLine(_:_:fmt:unit:)`, `listWords`, `timeWords` and the other words that read no zone are static. Every `now` is a parameter with no default, `Date?` where the JS tests `validDate` (nil is its Invalid Date). `homeCheckins`' `letGo` is the ordered `[String]` of `HomeLetGo`, `laterFor` its `@Sendable` closure, `deviceFor` 04's `CheckinDeviceLookup`; `friendsQuiet` takes the people as a count and `following` as a number; `pickChallenge` takes `lifecycleOf` returning `ChallengeLifecycle`; `steadySplit` takes `pins: [String: TodaySplit.Side]` and returns `(todo, done)`.
- 2026-11-24, §2.27 and §3.1 (unit 2n2, 25 §3.1, §11.5): `FirstRun.planCheckins(_:times:healthFilled:)` keeps the picks first run's Apple Health step fills in out of every check-in, in `CheckinPlan.health` (not `left`, whose words differ), and `joinSentence` adds `HealthWords.firstRunJoin` after the `stays on Trackers` line when a check-in is planned; with none it is the JS's. `seedItemsFor` takes `newId:` (C-31) and `skip:` as an ordered `[String]`; `checkinWrites` reads a config check-in's `trackers` as its strings only (a number among them is dropped, where the JS keeps it).
- 2026-11-24, §2.10.5 (unit 2n2 fixer round 1): `TodaySplit(todo:done:)` with `all` left out holds `todo + done`, so `steadySplit` over a split made of its two lists walks `[...todo, ...done]` as the JS's `today.all || ...` does (the port had walked nothing); an `all` given, even empty, is kept, as the JS's `[]` is truthy. `randomStretch`'s clock words for a minute that is no number (an infinite `count` and `k`: `0 * Infinity`) are the JS's `NaN:NaN`, where the port trapped converting NaN to an `Int`.
- 2026-11-24, §2.27 (unit 2n2 fixer round 1): `checkinWrites` and `plannedCounts` take `uris` and `seedItemsFor` takes `visibility` as ordered `(id:, …)` pairs, read as a JS `Map` (a later pair for the same id wins), not as `[String: …]` dictionaries: a Swift dictionary holds two typed ideas whose ids differ only in normal form (`custom:évening walk` composed and decomposed) as one key, so one of the two trackers first run seeds was left out of its check-in and `plannedCounts` counted one; firstRun.js keys by code unit and keeps both. `firstCheckin`'s `counts` stays a dictionary (its keys are the plan ids `evening` and `morning`).
- 2026-11-24, §2.25, §3.3 (unit 3e builder 2): the `ImageService` block as built. `init(agent:identity:clock:)` (00 §3.16, §5; the clock times C-53's five minutes, which also replaces open question 10's "cached for the session" for a failure); `uploadEntryImages` answers `[EntryImage]`, where the block had `[JSONValue]` (C-7: lens out, and `TrackerService.appendEntry` takes `[EntryImage]`); `ImageServiceError` carries images.js's two messages, `.notSignedIn` being what the agent's `XRPCError.notAuthenticated` becomes (the web's agent is null signed out); `resolveImageUrl(did:blob:)` for an avatar. Any other upload failure is passed on as the agent threw it (C-77). A blob, or a profile `value`, that is no object is none here, where the JS hands on any truthy value: no PDS sends one.
- 2026-11-24, §2.29, §3.1, §4.2 step 7 (unit 3e builder 2): `probeBskyProfile` is `ProfileProbe.probeBskyProfile(agent:did:)` over 03's `RepoAgent` (no `RepoClient` or `DidResolver` exists, 00 §5); 03's `XRPCError` carries the PDS's error name in `code`, not `error`, and the words "could not locate record" also read as absent (`FirstRunProfile.isRecordNotFound`, as the JS).
