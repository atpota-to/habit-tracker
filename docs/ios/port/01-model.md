# iOS port spec 01: the model (lexicons, records, keys, addressing)

Scope of this file: every `lexicons/*.json` (26 record lexicons and the 2 space
declarations; as of web `42a9fe7`, main at its merge into this branch, the
one lexicon change since `ddecb23` is #177's: the five tracker lexicons'
`#goal` gained `startDate`, `countFrom` and `checkpoints`, and a
`#checkpoint` def, P9.2 and P9.3, D-30),
`src/constants/kinds.js`, `src/constants/spaces.js`,
`src/constants/features.js`, `src/constants/app.js` (the app's name, `AppInfo`),
`src/utils/scale.js`, `src/utils/tid.js`,
`src/utils/spaceUri.js`, the registry and record (de)serialisation helpers in
`src/services/trackerService.js`, and the in-memory record shapes the store
(`src/state/trackerStore.js`) builds from them. Also the resolved decisions
R1-R16 of `docs/tracker-framework-build-spec.md` as they bear on the model.
The record keys Phase 8 added (units, metrics, private columns and their
parts, areas' parts, workouts and routes) are specified here as wire shapes
and lenses only; what they mean is the new util specs' (07: `units.js`,
`figures.js`, `measureRecord.js`, `trackerMetrics.js`; 08: `fieldPrivacy.js`,
`areas.js`; 09: `workout.js`, `route.js`, `routeParse.js`), cited by spec and
JS name.

The spec follows the web at `7ad3c23` (main after #177 and #176). #176
(P10, D-31, Books and Films) changed no lexicon and no file of 01's; it
added five foreign collections that Books and Films read and write in the
person's repo (3.1).

Everything below was read from the files in full. Where the lexicon JSON and
the running code disagree, the code is what the web app actually writes, and
the Swift port must round-trip what the web app writes (section 2.10, 2.11).

Target: `ios/Packages/TrackerKit` (SwiftPM, Swift 6 language mode, strict
concurrency, builds and tests on Linux with Foundation/FoundationNetworking/
Observation only, plus Synchronization for `Mutex`, C-78). Everything in this
file belongs in TrackerKit; nothing here needs an Apple-only framework. K1.2
built it: `Model/`, `Util/AtURI.swift` and `Util/Core/JSCoercion.swift` (4.1),
259 tests in 30 suites with K1.1's, K1.3's, K1.4's, the package's and the
2026-12-17 follow-ups (`SourceLintTests`, the JSDate millisecond rows;
section 6); 480 in 45 since S0.8 and K2.1 to K2.1c (2026-12-17); 487 in
45 at the merge of main `42a9fe7` (the goal's plan keys and `Checkpoint`,
6.13 item 23, and 04's `dayStamp` and `stampDay`).

---

## 0. The ten facts a builder must not get wrong

1. **Records are raw JSON first.** The web app treats every record value as an
   open JSON object (`{ ...cur.value, ...fields }` merges, `delete record.x`,
   `JSON.stringify` dropping `undefined`). The Swift model therefore stores each
   record value as a raw `JSONObject` and exposes typed, lenient *lenses* over
   it (section 4.3). Unknown keys, unknown enum values and mistyped values all
   survive a read-modify-write untouched. This is the unknown-field
   preservation strategy; it is not optional, because the web app already
   writes fields no lexicon declares (section 2.10).
2. **Collection registry** (verbatim, `trackerService.js`): namespace
   `app.ethogram`; keys `number time list dataset game project entry
   entryPart folder folderPart challenge challengeParticipant comment follow
   like block dashboard dashboardWidget(=dashboard.widget) preferences progress
   referral profile timer checkins checkin privateSettings` (26). `checkins` (setup singleton)
   and `checkin` (one occurrence) differ by one letter; always go through the
   enum. `entryPart` and `folderPart` are **space-only**: written only into the
   owner's personal space, never the public repo (and never a `repo:` OAuth
   grant: `backend/lib/scopes.js#SPACE_ONLY_COLLECTIONS`).
3. **Six substrates, in this order:** `['number','time','list','dataset','game','project']`
   (`TRACKER_SUBSTRATES` = `SUBSTRATE_ORDER`). Each has its own collection.
   In memory the tracker object carries `substrate` (never on the wire). The
   entry record carries the substrate string in the wire field **`trackerKind`**
   (R3). The challenge record carries it in the wire field **`substrate`**; the
   participant record in **`trackerKind`**.
4. **Record keys:** trackers, folders, challenges, comments, dashboards, widgets
   and time/list/dataset/game entries use a **TID**; **number entries use the
   deterministic day rkey** `base32lower(sha256("<trackerUri>|<YYYY-MM-DD>"))[0..<13]`;
   follow/block use `deterministicRkey("<myDid>|<subjectDid>")`, like uses
   `deterministicRkey("<myDid>|<subjectUri>")`, challengeParticipant uses
   `deterministicRkey("<myDid>|<challengeUri>")`; the six singletons use the
   literal `self`; a check-in occurrence uses `<checkinId>-<YYYY-MM-DD>-<n>`.
   An imported workout's entry uses a TID **derived from its source**
   (`tid.js#tidFrom` through 09 `route.importRkey`), so re-importing upserts.
   An `entryPart` or `folderPart` uses the **same rkey as its entry or
   folder**, in the personal space (skey `self`). The TID alphabet (`234567abcdefghijklmnopqrstuvwxyz`) and the hash alphabet
   (`abcdefghijklmnopqrstuvwxyz234567`) are **different**.
5. **Entry `value` is substrate-conditional (R15):** number = scaled int (toggle
   1/0); time = whole seconds (scale 0); list = always `1`; **dataset = key
   absent** (and its `fields` may be `[]` when every value of the row is
   private, kept in its `entryPart`); game = optional denormalized session total (absent when no
   scoring/no data; a `cricket` game always writes its points). A Swift writer
   must be able to *omit* the key, not write 0 or null.
6. **Scaled integers:** `stored = Math.round(real * 10^scale)`, `scale` clamped
   with `Number.isFinite → trunc → clamp 0...6`, else 0. `Math.round` rounds
   halves toward +infinity (`-1.5 → -1`), not away from zero; Swift's
   `.rounded()` is wrong here.
7. **Dates:** `date` fields are the *local civil day* `YYYY-MM-DD` computed
   with the **Gregorian** calendar in the device time zone (never
   `Calendar.current`, which can be Buddhist/Japanese on iOS). Every datetime
   the app writes is `Date#toISOString()`: UTC, millisecond precision, exactly
   three fraction digits, `Z` suffix.
8. **Absent is not default.** Lexicon defaults (scale 0, engagement
   `everyone`, basis `value`, weight 1, ...) are applied when *reading*,
   because any record (older, foreign, hand-edited) may lack them. The store
   and service writers in this layer add no defaults of their own, **except
   `visibility`**, which every create path writes explicitly (trackers: the
   account default or `unlisted`; folders and dashboards `'unlisted'`;
   challenges `'public'`; comments `'public'`; entries copy the tracker's).
   Some *callers* also write default values on purpose: the create flow's
   `trackerDraft.js#buildFields` always writes `inputMethod` (`clock`/`form`/
   `scorecard` included), a number tracker's `scale` (`0` for
   toggle/counter/rating), a game's `format` (`versus` when not solo) and
   `scoring.aggregation`/`direction` (`sum`/`high`), and a time tracker's
   `categories` (even `[]`). Port each writer exactly as its JS: neither add a
   default it does not write nor drop one it does. A goal object with no
   `type` is an OPEN tracker, not a goal. Removing a goal removes the key
   (`clearGoal`), it never writes `{}`.
9. **Linked milestones never store `done`/`doneAt`.** Every project *update*
   (service `mutateProject`, store `putProject`, store `updateTracker` when the
   patch carries `milestones`, `copyTracker`) passes through `stripLinkedDone`.
   The store's `createTracker` does not call it (it applies only
   `keepReachableLinks`): its callers pre-strip (`serializeMilestones`,
   `copyTracker`), except `joinChallengeByClone`, which writes `done: false` on
   every template milestone (see 7, item 8).
10. **Spaces:** a permissioned record URI is
    `at:space/{authority}/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}`,
    told apart from a public URI by its prefix alone, `at:space/` for
    `at://` (`isSpaceUri`; `isAtUri` is true of both). A public record may
    never store a space URI (the leak rule). A private part names its public
    record (`entryPart.entry`, `folderPart.folder`), never the reverse; a public folder never lists a
    space tracker, so an area holding personal-space trackers keeps its whole
    order in its `folderPart`. `SPACE_COPY.notEncrypted` is the one sentence
    every surface offering a space must show, verbatim: a space is access
    control, not encryption.

---

## 1. Inventory

### 1.1 Lexicon files (29: 26 records, 2 spaces, 1 permission set)

| File (NSID) | Type | Key | Required | Purpose |
|---|---|---|---|---|
| `app.ethogram.number` | record | `tid` | name, inputMethod, visibility, createdAt | Number tracker: one scaled int per local day; optional measure (`dimension`) and `metrics`. |
| `app.ethogram.time` | record | `tid` | name, visibility, createdAt | Time tracker: start/stop sessions, optional categories and `metrics`. |
| `app.ethogram.list` | record | `tid` | name, inputMethod, visibility, createdAt | List tracker: timestamped notes / composer pages / choice picks. |
| `app.ethogram.dataset` | record | `tid` | name, fields, visibility, createdAt | Dataset tracker (a "form"): typed multi-field rows + rollups, `metrics`, per-column visibility; a workout is a mode of it (`entryMode: workout`, `sport`, `routes`). |
| `app.ethogram.game` | record | `tid` | name, roundFields, visibility, createdAt | Game tracker: match sessions made of rounds, optional opponent/result. |
| `app.ethogram.project` | record | `tid` | name, milestones, visibility, createdAt | Project: manual and linked milestones, no goal. |
| `app.ethogram.entry` | record | `any` | tracker, date, visibility, createdAt | One datapoint/session/page/row/match for any non-project tracker; a workout row may carry a public `route`. |
| `app.ethogram.entryPart` | record | `any` | entry, tracker, fields, createdAt | **Space-only.** The private part of a public dataset row (its private columns' values, a private route), same rkey as its entry, in the personal space. |
| `app.ethogram.folder` | record | `tid` | name, members, visibility, createdAt | Ordered group of tracker/challenge AT-URIs (an "area" in the UI); also a group space's descriptor. |
| `app.ethogram.folderPart` | record | `any` | folder, members, createdAt | **Space-only.** An area's whole member order when it holds personal-space trackers, same rkey as its folder, in the personal space. |
| `app.ethogram.challenge` | record | `tid` | name, substrate, startDate, endDate, createdAt | Goal-driven challenge with clonable template and advisory allowlist. |
| `app.ethogram.challengeParticipant` | record | `any` | challenge, tracker, createdAt | Joins a challenge, binds own tracker. |
| `app.ethogram.comment` | record | `tid` | subject, text, createdAt | Comment/reply on a tracker/entry/challenge. |
| `app.ethogram.follow` | record | `any` | subject, createdAt | App follow of a DID. |
| `app.ethogram.like` | record | `any` | subject, createdAt | Like of an AT-URI. |
| `app.ethogram.block` | record | `any` | subject, createdAt | App-scoped block of a DID. |
| `app.ethogram.dashboard` | record | `tid` | title, widgets, createdAt | Report: ordered widget AT-URIs. |
| `app.ethogram.dashboard.widget` | record | `tid` | dashboard, type, createdAt | One chart/stat bound to a tracker. |
| `app.ethogram.preferences` | record | `literal:self` | createdAt | Synced UI preferences (+ Quick Log layout, the units system). |
| `app.ethogram.progress` | record | `literal:self` | createdAt | Equipped badge + claimedLevel. |
| `app.ethogram.referral` | record | `literal:self` | referrer, createdAt | Who referred this account. |
| `app.ethogram.profile` | record | `literal:self` | createdAt | App profile (displayName, bio, avatar, banner). |
| `app.ethogram.timer` | record | `literal:self` | tracker, startedAt, createdAt | The one running clock; exists only while running. |
| `app.ethogram.checkins` | record | `literal:self` | checkins, createdAt | Check-in setup: ids, names, ordered trackers, schedule shape, pauses. |
| `app.ethogram.checkin` | record | `any` | checkin, date, n, startedAt, createdAt | One check-in occurrence: answered/skipped/entries. |
| `app.ethogram.personal` | **space** | `literal:self` | n/a | One private space per account (10 collections, the two parts included); title "Private tracking". |
| `app.ethogram.group` | **space** | `tid` | n/a | Shared group/challenge space (11 collections, no parts); title "Tracker group". |
| `app.ethogram.authFull` | **permission-set** | n/a | n/a | What a sign-in asks for, as one line on the host's consent page (#184, web D-33): the 23 records of the public repo, not the two parts. The backend's; the app never names it. |

`scripts/validate-lexicons.js` rules (ported as `LexiconFixtureTests` over
`<repo>/lexicons`, C-51; 6.14 lists them all): `lexicon === 1`; id starts
`app.ethogram.`; filename equals `${id}.json`; `defs.main.type` is
`record`, `space` or `permission-set`; a record has `defs.main.key` and
`record.required` includes `createdAt`; a space has `key`, a non-blank
`title` of at most 64 characters and no `name`, a non-empty
`collections` array with no `*` and every item an NSID with at least 3
dot-separated segments. Since `ddecb23` it also asserts the cross-file
invariants of Phase 8: `#goal`/`#cadence` byte-identical across the five
tracker lexicons that declare them, `#metric` byte-identical across number,
time and dataset (and absent elsewhere), the shapes and keys of `entryPart`,
`folderPart`, `#route` and `#routeSettings`, the knownValues of
`#field.visibility`, `entryMode` and `sport`, which lexicons may carry
`metrics`, `sport`, `entryMode`, `routes` and `route`, and that each space's
`collections` equals `src/constants/spaces.js#SPACE_COLLECTIONS` (the parts
in personal only). Since `42a9fe7` (#177) it also asserts `#checkpoint`
byte-identical across the five, no `checkpoints`, `countFrom` or
`#checkpoint` on the challenge, and `#goal.countFrom` a string with
knownValues [`all`, `start`]. `node scripts/validate-lexicons.js` at
`ddecb23` and at `42a9fe7` prints `All 27 lexicons OK.`

### 1.2 Shared object defs (duplicated per lexicon; one Swift type each)

| Def | Declared in | Swift type |
|---|---|---|
| `#goal` | number, time, list, dataset, game, challenge | `Goal` |
| `#cadence` | number, time, list, dataset, game, challenge | `Cadence` |
| `#checkpoint` | number, time, list, dataset, game (byte-identical; not the challenge; P9.2) | `Checkpoint` |
| `#reached` | number, time, list, dataset, game, project (byte-identical; web D-46) | `ReachedMark` |
| `#source` | number, time, list, dataset, game, project | `TrackerSource` |
| `#share` | time, game, project (written on all six, 2.10) | `ShareConfig` |
| `#reminder` | number, time, game | `Reminder` |
| `#rating` | number, challenge | `RatingDef` |
| `#preset` | number | `Preset` |
| `#entry` / `#entryOption` | number | `EntryConfig` / `EntryOption` |
| `#connection` / `#connectionFilter` | number, challenge | `ConnectionConfig` / `ConnectionFilter` |
| `#metric` | number, time, dataset (byte-identical) | `MetricDef` |
| `#field` | dataset, game, challenge (the copies differ, 2.2) | `FieldDef` |
| `#rollup` | dataset, game, challenge (the copies differ, 2.2) | `RollupDef` |
| `#routeSettings` | dataset | `RouteSettings` |
| `#precision` | number, dataset (web D-54) | `PrecisionDef` |
| `#milestone` | project, challenge | `Milestone` |
| `#scoring` | game | `ScoringRule` |
| `#template` | challenge | `ChallengeTemplate` |
| `#fieldValue` / `#round` / `#image` | entry (`#fieldValue` also by ref from `entryPart.fields`) | `FieldValue` / `GameRound` / `EntryImage` |
| `#route` | entry (also by ref from `entryPart.route`) | `RouteValue` |
| `#config` | dashboard.widget | `WidgetConfig` |
| `#bskyGraph` | preferences | `BskyGraphChoice` (D-36; `27-bluesky-graph.md`) |
| `#quickLog` / `#trackerItem` / `#folderItem` | preferences | `QuickLogLayout` / `QuickLogTrackerItem` / `QuickLogFolderItem` (+ enum `QuickLogItem`) |
| `#checkin` / `#pause` / `#schedule` | checkins | `CheckinDef` / `PauseStretch` / `CheckinSchedule` |
| blob (inline type) | entry `#image.image`, profile `avatar`/`banner` | `BlobRef` |

The five tracker copies (number, time, list, dataset, game) of `#goal`,
`#cadence` and, since `42a9fe7`, `#checkpoint` are byte-identical,
descriptions included (`validate-lexicons.js` asserts it since `ddecb23`; a
parity contract: any edit lands in all five). The challenge's `#cadence` is
byte-identical too. Its `#goal` is the trackers' less `startDate`,
`countFrom` and `checkpoints` (a challenge's own days decide what it
counts), each other property byte-identical, with its own description; it
declares no `#checkpoint`. `#metric` is byte-identical across number, time
and dataset. One Swift type serves each: `Goal` reads the challenge's copy
too, where the three plan getters read nil. `#field` is not one shape: the
dataset copy has `dimension`, `unitOverride` and `visibility`, the challenge
copy `dimension` and `unitOverride` (never `visibility`), the game copy none
of the three; `#rollup` has `dimension` in dataset and challenge, not game.
One superset `FieldDef` / `RollupDef` reads them all.

### 1.3 JavaScript modules in scope (one line per export)

**`src/services/trackerService.js`**

| Name | Signature | Purpose |
|---|---|---|
| `NS` | `'app.ethogram'` | Namespace, the only place to rename. |
| `TRACKER_COLLECTIONS` | `{ key: nsid }` | Registry (section 3.1): 26 keys, `entryPart` and `folderPart` added at `ddecb23`, `privateSettings` with D-50. |
| `TRACKER_SUBSTRATES` | `['number','time','list','dataset','game','project']` | Substrates with their own collection. |
| `TRACKER_KINDS` | `= TRACKER_SUBSTRATES` | Deprecated alias. |
| `nowIso` (private) | `() => new Date().toISOString()` | Timestamp stamp. |
| `todayLocalDate` | `(d = new Date()) => 'YYYY-MM-DD'` | Local civil day of an instant. |
| `buildAtUri` | `(did, collection, rkey) => 'at://did/collection/rkey'` | Public record URI. |
| `createTracker` | `async (agent, did, substrate, fields={}) => { substrate, rkey, uri, cid, value }` | TID rkey, `putRecord`; throws `Unknown tracker substrate: X`. |
| `loadTrackersOfKind` | `async (agent, did, substrate) => [{ substrate, uri, cid, rkey, value }]` | Paged `listRecords` (limit 100) of one substrate. |
| `loadAllTrackers` | `async (agent, did, { onError }) => tracker[]` | All six in parallel; failed substrate → `onError(substrate, e)` or `[]`; sorted newest first. |
| `loadFolders` | `async (agent, did) => rec[]` | Folders, newest first. |
| `loadOwnCollection` (private) | `async (agent, did, collection) => rec[]` | Generic paged read. |
| `byNewest` (private) | comparator | `updatedAt \|\| createdAt` descending (`localeCompare`). |
| `loadChallenges` / `loadParticipations` / `loadFollows` / `loadLikes` / `loadBlocks` / `loadDashboards` / `loadDashboardWidgets` | `async (agent, did) => rec[]` | Own collection, newest first. |
| `isRecordNotFound` (private) | `(e) => bool` | `code==='RecordNotFound'`, or `/could not locate record\|record not found/i` in the message; never the status alone (`utils/recordNotFound.js`, 00 C-250). |
| `isRecordMissing` | `async (e, rkey, list) => bool` | `isRecordNotFound(e)`; else, of a 404 only, asks one page of the collection: true for a whole list without the record (`utils/recordNotFound.js`, 00 C-263). |
| `loadSingleton` (private) | `async (agent, did, collection) => { uri, cid, rkey:'self', value } \| null` | `getRecord(rkey 'self')`; null only when missing (`isRecordMissing`); other errors throw. |
| `loadPreferences` / `loadCheckins` / `loadRunningTimer` / `loadProgress` / `loadReferral` / `loadProfile` | `(agent, did) => Promise<singleton\|null>` | The six singletons (all via `loadSingleton`). |
| `byOccurrence` | comparator | `date`, then `startedAt`, then `rkey`, ascending. |
| `loadCheckinRecords` | `async (agent, did) => rec[]` | All occurrences, sorted `byOccurrence`. |
| `loadBskyProfileRecord` | `async (agent, did) => value \| null` | `app.bsky.actor.profile/self` through `loadSingleton`: null only when there is none; a failed read throws. |
| `updateTracker` | `async (agent, did, substrate, rkey, fields) => { substrate, rkey, uri, cid, value }` | getRecord, shallow merge, `$type`, `updatedAt`, putRecord. |
| `deleteTracker` | `async (agent, did, substrate, rkey)` | deleteRecord (entry cascade is the store's job). |
| `logNumber` | `async (agent, did, { trackerUri, date, value, note, visibility='unlisted' }) => { rkey, uri, cid, value }` | Number entry upsert at the day rkey. |
| `appendEntry` | `async (agent, did, { trackerUri, substrate, date, note, title, choice, fields, images, visibility='unlisted' }) => { rkey, uri, cid, value }` | List/dataset append at a TID (value conditional, R15). |
| `loadEntries` | `async (agent, did, trackerUri) => rec[]` | Full entry scan filtered by `value.tracker === trackerUri`, sorted `byEntryTime`. |
| `byEntryTime` | comparator | `date`, then `createdAt`, ascending. |
| `loadEntriesByTracker` | `async (agent, did) => { [trackerUri]: rec[] }` | Full scan grouped by tracker, each list sorted `byEntryTime`; entries without `tracker` skipped. |
| `deleteEntry` | `async (agent, did, rkey)` | deleteRecord in `entry`. |
| `deleteEntryForDate` | `async (agent, did, trackerUri, date)` | Recompute day rkey, delete. |
| `stripLinkedDone` (private) | `(milestones) => milestones` | Drop `done`/`doneAt` from rows with `trackerUri`. |
| `_projectWriteChain` (private) | `Promise` | Module-global FIFO for project writes. |
| `_mutateProjectImpl` (private) | `async (agent, did, rkey, mutator, space)` | Read-merge-write one project (public or space). |
| `mutateProject` | `(agent, did, rkey, mutator, { space=null }) => Promise<tracker>` | Serialized project write. |
| `toggleMilestone` | `(agent, did, rkey, milestoneId, opts) => Promise<tracker>` | Toggle a manual milestone; linked rows untouched. |
| `projectPercent` | `(projectValue, { resolveDone }) => number 0..1` | Weighted completion. |

**`src/constants/kinds.js`**: `SUBSTRATES`, `SUBSTRATE_ORDER`, `SUBSTRATE_META`,
`INPUT_METHODS`, `INPUT_METHOD_META`, `GOAL_TYPES`, `GOALS_FOR_INPUT`,
`REACH_AGG_FOR_INPUT`, `PRESET_CATALOG` (values verbatim in 3.14);
`substrateOf(t) = t?.substrate ?? t?.kind`; `inputMethodOf(t) = t?.value?.inputMethod ?? null`;
`goalOf(t) = t?.value?.goal ?? null`; `hasActiveGoal(t) = goalOf(t)?.type != null`;
`usesDayRkey(t) = substrate==='number'`; `usesTidRkey(t) = substrate ∈ {time,list,dataset,game}`;
`isConnectable(t) = substrate==='number'`; `isChallengeEligible(t) = substrate ∈ {number,time,list,dataset,game,project}`;
`canAttachImages(t) = substrate ∈ {list,dataset}`;
`goalsForInput(substrate, inputMethod) = GOALS_FOR_INPUT[substrate==='project' ? 'project' : substrate+':'+inputMethod] ?? ['none']`.

**`src/constants/spaces.js`**: `SPACE_TYPES` (`personal`, `group` NSIDs),
`PERSONAL_SKEY = 'self'`, `SPACE_COLLECTIONS` (personal gained `entryPart` and
`folderPart` at `ddecb23`), `spaceAcceptsCollection(spaceType, collection)`,
`POLICY_TYPES`, `POLICY` (`personal()`, `member({…})`, `managed(app, {…})`),
`PUBLISHED`, `policyLabel(policy)`, `DESTINATION`, `SPACE_COPY` (values verbatim in 3.15).

**`src/constants/features.js`**: `SHOW_PROFILE_BANNER = false`.

**`src/constants/app.js`** (new since `80b1978`): `APP_NAME`, `APP_SHORT_NAME`,
`APP_TAGLINE`, `APP_DESCRIPTION` (values verbatim in 3.16). No imports, plain
values only.

**`src/utils/scale.js`**: `clampScale` (private), `toStored(value, scale=0)`,
`fromStored(stored, scale=0)`.

**`src/utils/tid.js`**: `tidFrom(micros, clockId = 0)` (pure, new at
`ddecb23`: the TID of a given time and clock id, or null; its one caller is 09
`route.importRkey`), `generateTid()` (now `tidFrom` over the monotonic clock),
`generateRkey` (alias), `deterministicEntryRkey(trackerUri, date)` (async in
JS, WebCrypto), `deterministicRkey(input)` (async), private
`base32FromBytes`, `B32_SORTABLE`, `B32_LOWER`, `_lastMicros`, `_clockId`.

**`src/utils/spaceUri.js`**: `buildSpaceUri(authority, type, skey)`,
`buildSpaceRecordUri(spaceUri, authorDid, collection, rkey)`, `isSpaceUri(uri)`,
`parseSpaceUri(uri)`, `spaceOfUri(uri)`, `rkeyOfUri(uri)`,
`shortSpaceLabel(spaceUri)`, `sameRepo(a, b)`.

**Store-side pure helpers that are part of the model contract** (live in
`trackerStore.js` / `outbox.js`; ported by 02, not into 01's `Util/`; 01 pins
only the record shapes they read): `spaceOf(tracker)`, `canReference(dest, uri)`,
`namesSpace(v, depth)`, `inferSpace(collection, record)`, `PARENT_URI_FIELDS`,
`opKey(did, collection, rkey, space)`, store `stripLinkedDone`,
`keepReachableLinks`, `clampText` (code points), `PROMPT_MAX = 120`,
`occRkey`, `CHECKIN_ID_RE`, `ISO_DATE_RE`, `KNOWN_SCHEDULE_KINDS`. (00 C-28
moved the leak helpers to 02's `Store/Pure/LeakRule.swift`; 00 §5 renames
`opKey` to `OutboxOp.key`. K1.2's `Util/SpaceURI.swift` has none of them.)

**Phase 8 readers of these records (not specified here).** The meaning of the
keys 2.2 to 2.7 add is the new util specs': 07 (`units.js` dimensions and
units, `measureRecord.cleanMeasure`, `trackerMetrics.js`), 08
(`fieldPrivacy.js`: `ownFieldVisibility`, `splitRow`, `partFor`, `joinPart`,
`publicValueOf`, `unjoinRow`, `cleanFieldPrivacy`, `partRecordUri`;
`areas.js`: `splitMembers`, `folderPartFor`, `folderPartUri`, `areaMembers`)
and 09 (`workout.js`: `isWorkout`, `sportOf`, `cleanRoutes`; `route.js`:
`storedRoute`, `isRouteShape`, `importRkey`, `importTimes`). This file gives
their wire shapes and lenses only.

**Parity copies (cited, not ported).** `jetstream-consumer/src/collections.js`
holds a `DIMENSIONS` set equal to `units.js#DIMENSIONS`'s ids (the seven of
2.2), maps a number tracker's `dimension`/`unitOverride` only for an amount
(`inputMethod` absent or `value`) that is not connected, a challenge's
`template.dimension` (a known one, only when the template's `inputMethod` is
absent or `value`, so a form's or a workout's template promotes none), and an
entry's `route.polyline` (`sql/026`); it never
sees a part (no firehose for spaces). `mcp/src/units.js` copies the unit
factors (07's). `backend/lib/scopes.js` lists `APP_COLLECTIONS` (the 23
non-space-only NSIDs of 3.1, sorted) and `SPACE_ONLY_COLLECTIONS =
['app.ethogram.entryPart', 'app.ethogram.folderPart']`; never a
`repo:` grant for those two (`scripts/check-oauth-scopes.mjs` fails on
drift from `lexicons/`).

### 1.4 In-memory shapes (what the store holds; port these exactly)

| Slice | Shape | Notes |
|---|---|---|
| `trackers` | `[{ substrate, uri, cid, rkey, space?, value }]` | `substrate` comes from the collection it was loaded from. `space` only for space records. Sorted `byNewest`. |
| `entriesByTracker` | `{ [trackerUri]: [{ uri, cid, rkey, space?, value, part? }] }` | Keyed by the exact string in `value.tracker` (space-form URIs included). Each list sorted `byEntryTime`. A load leaves **no key** for a tracker without entries, while local deletes can leave `[]` (and `overlayLocalWrites` deletes emptied keys); treat absent and empty alike. Optimistic entries are `{ rkey, value }` (no uri, no cid). On the owner's device a dataset row with a part is **joined** (08 `fieldPrivacy.joinPart`, below); the snapshot persists the joined rows as they are. |
| `entryParts`, `folderParts` | `[{ uri, cid, rkey, space, value }]` | The owner's `entryPart` / `folderPart` rows (`space` = the personal space URI, `uri` its space-record form), persisted on the owner's device only. Slice semantics (`partsAt`, `folderPartsAt`, holds) are 02's. |
| `folders`, `challenges`, `participations`, `follows`, `likes`, `blocks`, `dashboards`, `widgets`, `checkinRecords` | `[{ uri, cid, rkey, space?, value }]` | `checkinRecords` sorted `byOccurrence`; the rest newest first. |
| `preferences`, `progress`, `referral`, `profile`, `checkins` | `{ uri, cid, rkey:'self', value } \| null` | Null = confirmed absent or never read (see store spec for `known`). |
| `runningTimer` | `{ trackerUri, startedAt, category: string\|null, note: string\|null } \| null` | UI shape, NOT the record shape. Record is `{ tracker, startedAt, category?, note?, createdAt }`. |
| comment (returned, not stored) | `{ uri, rkey, space?, value }` | |

`cid` is `null` for anything created locally until the next load replaces it.
`uri` for a public record is `at://<did>/<nsid>/<rkey>`; for a space record it
is the space-record form and `space` holds the bare space URI.

**A joined row** (08 `fieldPrivacy.joinPart(entry, partRow, tracker)`): the
public entry row with `value.fields` replaced by the merge of its own fields
and the part's (the part wins by key, in the tracker's column order), plus
`part: { uri, cid, rkey, space, value, entryFields }`, where `value` is the
`entryPart` record and `entryFields` is the public entry's own `fields`
array as stored (`null` when the entry had no `fields` key). A part holding
only a route leaves `value` unchanged and is attached the same way. The
public record is recovered with 08 `fieldPrivacy.publicValueOf(row)` (restores
`fields` from `entryFields`, or deletes it when `null`), both records with
`unjoinRow(row)` → `{ entry, part }`. A route is read with 08
`fieldPrivacy.routeOf(row)`: the part's `route` first, then the entry's. Produced by node
from `fieldPrivacy.js` at `ddecb23` (`TZ=Europe/London`; the part was built
with `now` 08:00, where the store's `importWorkouts` would date a new part as
its workout, `createdAt` 07:00):

```json
{"uri":"at://did:plc:me/app.ethogram.entry/3mycljfew222b","cid":"bafyx","rkey":"3mycljfew222b",
 "value":{"$type":"app.ethogram.entry","tracker":"at://did:plc:me/app.ethogram.dataset/3kdat","trackerKind":"dataset","date":"2026-10-20","startedAt":"2026-10-20T07:00:00.000Z","endedAt":"2026-10-20T07:52:10.000Z","fields":[{"key":"distance","value":10200000},{"key":"moving","value":3130},{"key":"hr","value":152}],"visibility":"public","auto":true,"createdAt":"2026-10-20T07:00:00.000Z"},
 "part":{"uri":"at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.entryPart/3mycljfew222b","cid":null,"rkey":"3mycljfew222b","space":"at:space/did:plc:me/app.ethogram.personal/self",
  "value":{"$type":"app.ethogram.entryPart","entry":"at://did:plc:me/app.ethogram.entry/3mycljfew222b","tracker":"at://did:plc:me/app.ethogram.dataset/3kdat","fields":[{"key":"hr","value":152}],"route":{"polyline":"kviyHviWkCbkB{JkjC"},"createdAt":"2026-10-20T08:00:00.000Z"},
  "entryFields":[{"key":"distance","value":10200000},{"key":"moving","value":3130}]}}
```

**The part records** (08's builders; shapes for the lenses of 4.7):
`partFor` → `{ $type: entryPart, entry, tracker, fields, route?, createdAt, updatedAt? }`
(`createdAt` = the prior part's or now; `updatedAt` only when re-put over a
prior part; `fields: []` when it holds only a route; null, nothing written,
when there is neither, or when the entry or tracker URI is missing or a space
URI).
`folderPartFor` → `{ $type: folderPart, folder, members, createdAt, updatedAt }`
(`updatedAt` stamped on every write, the first included; `members` the
whole order, public and personal-space URIs, deduplicated, any other space's
URI dropped; null when no member is a
personal-space tracker or the folder is not public). Folder parts are never
joined into a folder row: 08 `areas.areaMembers` reads both at use.

---

## 2. Lexicon reference (field by field)

### 2.1 Conventions used in every table

- `string(L/G)`: string with lexicon `maxLength` L (**UTF-8 bytes**) and
  `maxGraphemes` G (grapheme clusters). `string(L)`: bytes only.
- `array(N)`: array with at most N elements (`maxLength` on an array is an
  element count). `min1`: `minLength: 1`.
- `datetime`: RFC 3339 string. Writers MUST emit `toISOString()` output
  (`2026-10-20T08:00:00.000Z`); readers must accept any RFC 3339 (other
  clients, microsecond precision, offsets).
- `at-uri`, `did`, `nsid`: strings in those formats; never validated by the app.
- `int[a..b]`: integer with minimum/maximum. JSON numbers only; atproto has no floats.
- `enum[...]`: closed in the lexicon; `known[...]`: `knownValues`, an open set.
- `default X`: a lexicon default. **Read-side only** (section 3.8).
- `blob`: `{ "$type": "blob", "ref": { "$link": "<cid>" }, "mimeType": "...", "size": <int> }`
  on the wire (JSON form). Readers also tolerate `ref` as a bare string
  (`utils/images.js#imageCid`: `typeof ref === 'string' ? ref : ref.$link`).
- Every record value also carries `"$type": "<its nsid>"`; the app stamps it on
  every write.

### 2.2 Shared defs

**`#goal`** (all properties optional; an object with no `type` = no goal)

| Key | Type | Notes |
|---|---|---|
| `type` | enum[`streak`,`reach`,`range`,`limit`] | Absent = open tracker. `'none'` is never written (UI vocabulary only). |
| `basis` | enum[`value`,`count`,`field`,`rollup`] default `value` | `count` for list/game/dataset row count; `field`/`rollup` for dataset. |
| `key` | string(64) | Dataset `#field`/`#rollup` key; required when basis is field/rollup. |
| `aggregation` | enum[`latest`,`sum`,`mean`] | reach only. |
| `direction` | enum[`increase`,`decrease`] | reach/limit. |
| `targetValue` | integer | reach/limit target, scaled int (the bound field's scale for dataset). |
| `min` / `max` | integer | range bounds, scaled. |
| `deadline` | datetime | reach only; full RFC 3339, never a bare date (the app writes the day's noon UTC, `dates.js#dayStamp`, the same day in every zone). Written only on a goal that builds over time (P9.2, D-30: a sum in all, a count, a latest reading). |
| `startDate` | datetime | P9.2: the plan's start, stamped when a deadline, a checkpoint or `countFrom` is first set; Start again and a copy re-stamp it (`goalPace.js#restartedGoal`). Absent: the tracker's `createdAt`. The challenge's `#goal` carries none. |
| `countFrom` | known[`all`,`start`] | P9.3: on a sum in all or a count, `start` counts only entries on or after `startDate`'s day (else the tracker's `createdAt`'s; `goals.js#countFromDay`); absent or any other string = `all` (JS `=== 'start'`). The challenge's `#goal` carries none. |
| `checkpoints` | array(12) of `#checkpoint` | P9.2: in order toward the target (smallest first; largest first when `direction` is `decrease`). The challenge's `#goal` carries none. |
| `cadence` | `#cadence` | streak and limit (limit window; default daily when absent, R13). |
| `startValue` | integer | reach baseline, scaled; default 0. |
| `period` | enum[`day`,`week`,`month`,`rolling`] | reach(mean) bucket. |
| `rollingWindowDays` | int[1..365] | when period = rolling. |
| `scope` | enum[`current`,`overall`] | reach(mean) scope. |

**`#checkpoint`** (P9.2, D-30; the five tracker lexicons, not the
challenge): `value` (required) integer, scaled like the goal's `targetValue`;
`date` datetime (the app writes its noon UTC, 04 `dates.dayStamp`, with or
without the goal's `deadline`: 2.11 item 15); `name` string(300/60).

**`#reached`** (web D-46, P21.3; all six tracker lexicons, not the challenge):
`kind` (required) string knownValues[`goal`,`checkpoint`,`project`]; `at` (required)
datetime, when it was written down; `value` integer, the figure reached, scaled like
the goal's `targetValue` (a project's step count); `startDate` datetime, the goal's at
the time; `name` string(300/60), a checkpoint's. In the trackers' common key `reached`,
array(500), oldest first. What goes in and what comes off is 04 §2.22's.

**`#cadence`**: `frequency` (required) enum[`daily`,`weekly`,`monthly`,`yearly`];
`timesPerPeriod` int min 1 default 1; `rate` int[0..100] (forgiving streak %).

**`#source`**: `uri` (required) at-uri; `did` did; `handle` string(253).

**`#share`** (time, game, project; written by the app on any tracker):
`enabled` (required) boolean default false; `every` int min 1 default 1;
`includeStreak` boolean default true; `message` string(300/200).
Off-lexicon but written: `trigger` (`cadence`|`goal`|`record`|`streak`, read
default `cadence`), see 2.10.

**`#reminder`**: `time` (required) string(5) `HH:MM` 24h local; `daysOfWeek`
array(7) of int[0..6] (**0 = Sunday**, unlike check-ins); `enabled` boolean default true.

**`#rating`**: `min` (required) integer; `max` (required) integer; `labels`
array(16) of string(40/20), ordered min to max.

**`#preset`**: `id` string(64); `label` string(40/20); `value` (required)
integer (scaled); `op` enum[`set`,`add`] default `set`; `note` string(200).

**`#entry`** (number tracker's `entry` key; Swift `EntryConfig`): `method`
enum[`manual`,`slider`,`dropdown`,`cycle`] default `manual`; `min` integer;
`max` integer; `step` int min 1 (also the counter step written by the create
flow: `entry: { step }` when step > 1); `options` array(24) of `#entryOption`.

**`#entryOption`**: `label` string(40/20); `value` (required) integer.

**`#connection`** (number only): `collection` (required) nsid; `metric`
enum[`count`,`distinct`,`sum`] default `count`; `field` string(128) dot-path;
`dateField` string(128) default `createdAt`; `filters` array(8) of
`#connectionFilter`; `connectedAt` datetime; `backfilledAt` datetime. Since
2027-01-02 (web D-69) also `linkPath` string(512): the connection counts the
records in other people's repos that name its owner there, which this app reads
and keeps and doesn't count (`Connections.isLinked`; 00's I-172).

**`#connectionFilter`**: `path` (required) string(128); `op`
enum[`eq`,`neq`,`contains`,`exists`,`absent`] default `eq`; `equals` string(256);
since 2027-01-02 (web D-79) `orEquals` array(100) of string(256): more values,
any of which will do as `equals` does (`neq`: none of them), which the app reads,
keeps and counts by (`Connections.values(of:)`; 00's C-339).

**`#field`** (dataset `fields`, game `roundFields`, challenge template), in
lexicon key order: `key` (required) string(64); `label` (required)
string(80/40); `type` (required)
enum[`number`,`text`,`choice`,`rating`,`duration`,`toggle`]; `unit`
string(32); `scale` int[0..6] default 0; `dimension` (dataset, challenge)
known[`distance`,`elevation`,`length`,`mass`,`volume`,`temperature`,`speed`];
`unitOverride` (dataset, challenge) string(16)
known[`km`,`m`,`cm`,`mm`,`mi`,`yd`,`ft`,`in`,`kg`,`g`,`lb`,`oz`,`ml`,`L`,`fl oz`,`°C`,`°F`,`km/h`,`mph`]
(`°` is U+00B0); `precision` (dataset only, since 2027-01-01, web D-54)
`#precision`: `unit` (required, `unitOverride`'s known values) and `places`
(required, int[0..2]), read and kept here, not acted on (00 §8, I-155);
`min` integer; `max` integer (rating); `labels` array(16) of
string(40/20); `vocabulary` array(64) of string(80/40); `required` boolean
default false; `visibility` (dataset only, last)
known[`public`,`unlisted`,`private`], **no default**, absent = public.

- `dimension` present: `unit`/`scale` hold the dimension's base unit and fixed
  scale (distance and elevation `m` at 3; length `m` at 4; mass `g` at 1;
  volume `ml` at 1; temperature `°C` at 2; speed `m/s` at 3), so a reader
  that ignores `dimension` still reads a true figure; absent: `unit` is free
  text. The lexicon cannot enforce the pairing; 07
  `measureRecord.cleanMeasure` does on every tracker write (it drops both
  keys from anything but a number column, a game's `roundFields` included,
  and from a column whose `dimension` it doesn't know; it forces the base
  unit and scale, and drops a pin that is not a unit of the dimension, an
  unknown string included). `unitOverride` is the owner's display
  pin, meaningful only with `dimension`; it never changes a stored figure
  (07).
- `visibility` (D-26): `unlisted` keeps the value in the public entry but off
  the app's broadcast surfaces; `private` keeps it out of the public entry,
  in the row's `entryPart`. A column is never more visible than its tracker,
  and the key means nothing on a tracker in a space. An unknown value reads
  as public (08 `fieldPrivacy.ownFieldVisibility`). 08
  `fieldPrivacy.cleanFieldPrivacy` drops it everywhere but a dataset outside
  a space, and there keeps only `unlisted` and `private`: it never writes
  `public` (absent means it) and drops an unknown value on the next write.

**`#rollup`**: `key` (required) string(64); `label` string(80/40); `expr`
(required) string(512) arithmetic over field keys (real values); `unit`
string(32); `scale` int[0..6] default 0; `dimension` (dataset, challenge;
not game) known[the seven above]: the expression scales one measured column,
so its figure is in that dimension's base unit (04
`dataset.inferRollupDimension` infers it; `cleanMeasure` drops an unknown
dimension and any `unitOverride` on a rollup).

**`#metric`** (number, time, dataset `metrics`; byte-identical; D-26):
derived on every read, never stored, worked out by 07 `trackerMetrics.js`.

| Key | Type | Notes |
|---|---|---|
| `key` | string(64) (R) | Stable id, unique within the tracker. |
| `label` | string(640/64) (R) | The owner's name for it. |
| `basis` | known[`value`,`field`,`rollup`,`count`,`ratio`] (R) | value/count on number and time; field, rollup, count, ratio on dataset. |
| `field` | string(64) | basis field: a `#field` key; rollup: a `#rollup` key; ratio: the numerator's `#field` key. |
| `over` | string(64) | basis ratio only: the denominator's `#field` key. |
| `choice` | string(80/40) | Only entries filed under this choice (a time tracker's category). |
| `aggregation` | known[`sum`,`mean`,`max`,`min`,`latest`,`count`] (R) | Ignored for basis count and ratio (writers put `count` and `sum`). |
| `period` | known[`day`,`week`,`month`,`year`,`all`] (R) | Today, the Monday-start week, the calendar month or year, all time, in the reader's local days. |
| `goal` | `#goal` | Only `type: reach`, `targetValue`, `direction` mean anything; `targetValue` at the metric's own scale (the tracker's or column's scale; 0 for count, rollup and seconds; 6 for ratio). |

**`#routeSettings`** (dataset `routes`, D-28): `visibility` (R)
known[`public`,`private`], no default. Present only when routes are on; the
app writes exactly `{ visibility }` (09 `workout.cleanRoutes`, which drops
`routes` whose visibility it doesn't know, and drops it from anything but a
workout outside a space).

**`#route`** (entry `route`; `entryPart.route` refs
`app.ethogram.entry#route`; D-28): `polyline` (R) string(7200), Google's
encoded polyline at precision 5, latitude first (ASCII, so bytes = chars);
`trimmed` int min 0, metres cut along the path from each end. A public route
(in the entry) carries `trimmed` (500 as written by 09 `route.storedRoute`);
a private route (in the part) is whole and carries none. No other key: the
lexicon takes no times, heights or heart rates (09 `route.isRouteShape`
refuses any other key).

**`#milestone`** (project; challenge template copy has the same keys):
`id` (required) string(64), stable TID-like; `title` (required)
string(400/200); `done` boolean (manual only; must be absent when
`trackerUri` set); `trackerUri` at-uri (linked); `weight` int min 1 default 1;
`dueDate` datetime; `doneAt` datetime (manual only); `order` integer.

**`#scoring`** (game): `key` string(64); `aggregation`
enum[`sum`,`last`,`count`,`mean`] default `sum`; `direction` enum[`high`,`low`] default `high`.

**`#fieldValue`** (entry `fields`, round `fields`/`oppFields`): `key`
(required) string(64); `value` integer (number/rating/duration/toggle, scaled;
toggle 0/1); `text` string(30000/3000); `choice` string(200/100). Exactly one
of value/text/choice by the field's type.

**`#round`** (entry `rounds`): `index` int min 0; `fields` array(32) of
`#fieldValue`; `oppFields` array(32) of `#fieldValue` (versus only; the app
omits it when empty).

**`#image`** (entry `images`): `image` (required) blob accept `image/*`
maxSize 1000000; `alt` string(2000/1000).

### 2.3 Tracker records

Common keys (all six unless noted):

| Key | Type | number | time | list | dataset | game | project |
|---|---|---|---|---|---|---|---|
| `name` | string(200/100) | R | R | R | R | R | R |
| `description` | string(2000/1000) | o | o | o | o | o | o |
| `prompt` | string(1200/120) | o | o | o | o | o | o |
| `inputMethod` | enum (see below) | **R** | o default `clock` | **R** | o default `form` | o default `scorecard` | n/a |
| `color` | string(32) | o | o | o | o | o | o |
| `icon` | string(64) | o | o | o | o | o | o |
| `goal` | `#goal` | o | o | o | o | o | n/a (no goal) |
| `reached` | array(500) of `#reached` | o | o | o | o | o | o |
| `tile` | string(64) known[`progress`,`week`,`calendar`,`year`,`figure`] (web D-58), read and kept, not acted on (00 §8, I-159) | o | o | o | o | o | o |
| `position` | integer (web D-80), read and kept, not acted on (00 §8, I-181) | o | o | o | o | o | o |
| `source` | `#source` | o | o | o | o | o | o |
| `share` | `#share` | (written, undeclared) | o | (written, undeclared) | (written, undeclared) | o | o |
| `reminders` | array(16) `#reminder` | o | o | n/a | n/a | o | n/a |
| `engagement` | enum[`everyone`,`followers`,`following`,`mutuals`,`nobody`] | o | o | o | o | o | o |
| `visibility` | enum[`public`,`unlisted`] default `unlisted` | R | R | R | R | R | R |
| `archivedAt` | datetime | o | o | o | o | o | o |
| `createdAt` | datetime | R | R | R | R | R | R |
| `updatedAt` | datetime | o | o | o | o | o | o |

`inputMethod` enums: number `[toggle, counter, value, rating, timer]` (`timer`
is retired in code, `INPUT_METHODS.number` omits it, but old records may carry
it and the lexicon still accepts it); time `[clock]`; list
`[note, composer, choice]`; dataset `[form]`; game `[scorecard]`.

Substrate-specific keys:

- **number**: `unit` string(32); `scale` int[0..6] default 0; `dimension`
  `unitOverride` and `precision` (after `scale`; the same knownValues and rules as on
  `#field`, 2.2; only an amount, `inputMethod` absent or `value` and not
  connected, keeps them: 07 `measureRecord.cleanMeasure`); `rating`
  `#rating` (when inputMethod = rating); `presets` array(12) `#preset`;
  `entry` `#entry`; `metrics` array(8) `#metric` (after `goal`);
  `connection` `#connection` (number only, R7).
- **time**: `categories` array(64) of string(80/40) (stored in entry
  `choice`); `metrics` array(8) `#metric` (after `goal`).
- **list**: `vocabulary` array(64) of string(80/40) (choice mode). No `metrics`.
- **dataset** (lexicon key order `name, description, prompt, inputMethod,
  entryMode, sport, routes, fields, rollups, goal, metrics, color, icon,
  source, engagement, visibility, archivedAt, createdAt, updatedAt`):
  `entryMode` known[`generic`,`workout`] default `generic` (D-28; fixed at
  create: the store's `updateTracker` keeps the stored one); `sport`
  known[`run`,`ride`,`swim`,`walk`,`hike`,`row`], no default, workout only,
  editable, never changes a stored figure; `routes` `#routeSettings` (workout
  only; absent = off); `fields` (required, min1) array(32) `#field`;
  `rollups` array(16) `#rollup` (a workout writes none); `metrics` array(8)
  `#metric`. A workout's columns are the fixed workout fields (09
  `workout.WORKOUT_KEYS`: `distance`, `moving`, `elevation`, `hr`, `hrMax`,
  `cadence`, `calories`), each an ordinary `#field`.
- **game**: `format` enum[`solo`,`versus`] default `versus`; `entryMode`
  enum[`generic`,`cricket`] default `generic` (a closed enum, unlike the
  dataset's knownValues `entryMode` of the same name; 2.11 item 11);
  `roundFields` (required, min1) array(32) `#field` (the game copy: no
  `dimension`, `unitOverride` or `visibility`); no `metrics`; `scoring` `#scoring`; `resultMode`
  enum[`derived`,`manual`,`none`] (absent = `derived` for versus, `none` for
  solo: JS `resultMode || (format === 'solo' ? 'none' : 'derived')`, so an
  absent format reads as versus/derived); `rollups` array(16) `#rollup`.
- **project**: `milestones` (required) array(256) `#milestone`; `startDate`
  datetime; `targetDate` datetime. No `metrics`.

`sport` is declared only on dataset (and the challenge `#template`),
`entryMode` only on dataset and game, `routes` only on dataset
(`validate-lexicons.js` asserts all three).

Note the time lexicon's description still says the running clock is
device-local; that is stale. The running clock is the `timer` singleton
(2.7), device-local only for a tracker in a space.

### 2.4 `app.ethogram.entry` (key `any`)

| Key | Type | Written for | Notes |
|---|---|---|---|
| `tracker` | at-uri (R) | all | Parent tracker URI (space-form for a space tracker). Durable URI, not strongRef. |
| `trackerKind` | enum[`number`,`time`,`list`,`dataset`,`game`] | all (store always stamps) | Parent substrate string. Old/foreign entries may lack it; readers fall back to `'number'` (`utils/feedItem.js`). |
| `date` | string(10) (R) | all | Local civil day `YYYY-MM-DD`. Time session: local day of `startedAt` (no midnight split). |
| `value` | integer | number, time, list, game(optional) | R15, section 3.7. **Absent for dataset.** |
| `choice` | string(200/100) | list choice, time category | |
| `startedAt` | datetime | time, game, dataset (an imported workout) | An imported row's is its source's start (09 `route.importTimes`). |
| `endedAt` | datetime | time, game (absent = match in progress), dataset (an imported workout, when the file has an end) | time: `value` = round((endedAt-startedAt)/1000) clamped ≥ 0. A workout's moving time stays its own column. |
| `fields` | array(32) `#fieldValue` | dataset | Store writers (`addRow`, `editRow`, `importWorkouts`) always write the key; it is `[]` when every value of the row is private (in its `entryPart`). The service's `appendEntry` writes it only when non-empty. A key in the part is never also in the entry. |
| `route` | `#route` | dataset (a workout row whose tracker keeps routes Public, or a re-imported row that already stored one) | Lexicon key order: after `fields`. Only an import writes one (09); an edit and a re-import keep it as stored; a private route is in the part, never here. |
| `rounds` | array(128) `#round` | game | Written as `[]` at match start. |
| `opponent` | string(200/100) | game versus | Free text. |
| `result` | enum[`win`,`loss`,`draw`] | game | Absent = in progress / open. |
| `title` | string(640/200) | list | |
| `note` | string(30000/3000) | number (opt), time, list, dataset | Bytes limit sized for 3000 multibyte graphemes. |
| `images` | array(4) `#image` | list, dataset | Sliced to 4 by writers. |
| `visibility` | enum[`public`,`unlisted`] default `unlisted` (R) | all | Copied from the tracker at write time (`tracker.value.visibility \|\| 'unlisted'`). Re-writes of an existing number day keep the held entry's: `editDay` uses `existing.visibility \|\| tracker.visibility \|\| 'unlisted'` and keeps `existing.createdAt`; `stepCounter` keeps `existing.createdAt`. |
| `auto` | boolean | number (connected), dataset (an imported workout) | Derived by connection sync, or an import (always `true`); `createdAt` of a connected auto entry is `${date}T12:00:00.000Z`, of an imported row its `startedAt`. |
| `backfill` | boolean | number (connected), dataset (an imported workout) | Imported history (before `connectedAt`), or an import that started more than 48 h before it was imported; written only when true; kept by `editDay`, and by a re-import of a held row. |
| `createdAt` | datetime (R) | all | |

**`app.ethogram.entryPart`** (key `any`; space-only: written only into
the owner's personal space, skey `self`; the rkey is its public entry's):
`entry` (R) at-uri, the PUBLIC entry, same rkey; `tracker` (R) at-uri, the
public dataset (denormalized); `fields` (R) array(32) of
`app.ethogram.entry#fieldValue`, the private columns' values (`[]` when
the part holds only a route); `route` `app.ethogram.entry#route`, a
private route, whole (no `trimmed`); `createdAt` (R) datetime; `updatedAt`
datetime. The public entry never names its part. A part whose entry is gone
is ignored (kept, never joined, never swept: 08, 02).

### 2.5 Social and organising records

**folder** (`tid`): `name` (R) string(200/100); `description`
string(2000/1000); `members` (R) array(1000) at-uri, ordered (trackers and/or
challenges in the owner's repo); `color` string(32); `icon` string(64);
`visibility` (R) enum default `unlisted`; `archivedAt`, `createdAt` (R),
`updatedAt` datetime. A group space's name is a *descriptor folder* written
into the space: `{ name, description?, members: [], visibility: 'unlisted', createdAt, updatedAt }`
where `name` is cut to its first 200 and `description` (only when non-empty)
to its first 3000 **UTF-16 code units** (JS `String#slice`) (`spaceService.writeSpaceDescriptor`).
If the cut splits a surrogate pair JS keeps a lone surrogate; Swift cannot
hold one, so drop the dangling half (06's `JSText.utf16Prefix`, K1.1's `Util/Core/JSText.swift`). The UI
calls a public folder an **area** (D-27; 08 `areas.isAreaFolder`); a group's
descriptor folder never is one. A public folder never lists a space URI;
its writers split the order (08 `areas.splitMembers`) and put the whole
order in a `folderPart` when any member is a personal-space tracker. The
folder record itself gained no key at `ddecb23` (its description changed).

**`app.ethogram.folderPart`** (key `any`; space-only: the owner's
personal space, skey `self`; the rkey is its folder's): `folder` (R) at-uri,
the PUBLIC folder, same rkey; `members` (R) array(1000) at-uri, the area's
whole order, public URIs and personal-space tracker URIs together, never a
record in any other space; `createdAt` (R) datetime; `updatedAt` datetime.
The folder never names its part. The join (08 `areas.areaMembers`): the
part's order wins, a public member it lists counts only while the folder
still lists it, then the folder's other members in the folder's order.

**challenge** (`tid`): `name` (R) string(200/100); `description`
string(3000/1500); `substrate` (R) enum[`number`,`time`,`list`,`dataset`,`project`]
(no `game`: new challenges never use it, `CHALLENGE_SUBSTRATES` excludes it);
`goal` `#goal` (absent = "track together", no ranking); `winBy` string(64)
known[`run`,`periods`], no default (absent = `run`; web D-67), read and kept
here, not acted on (00 §8, I-170); `template` `#template`;
`startDate` (R) datetime; `endDate` (R) datetime; `allowlist` array(500) of did
(advisory); `icon` string(64); `visibility` enum default **`public`**;
`createdAt` (R), `updatedAt`.

**`#template`** (lexicon key order): `inputMethod` enum[`toggle`,`counter`,`value`,`rating`,`timer`,`clock`,`note`,`composer`,`choice`,`form`];
`entryMode` known[`generic`,`workout`], **no default** (a dataset form's mode,
D-28; absent = generic); `sport` known[`run`,`ride`,`swim`,`walk`,`hike`,`row`];
`unit` string(32); `scale` int[0..6] default 0; `dimension` known[the seven
of 2.2] (the challenge's figure's measure, D-24); `rating` `#rating`;
`vocabulary` array(64) string(80/40); `categories` array(64) string(80/40);
`fields` array(**64**) `#field` (the challenge copy: `dimension` and
`unitOverride`, no `visibility`); `rollups` array(**32**) `#rollup`;
`milestones` array(**200**) `#milestone`. Never `routes`, `route` or
`metrics`. Since 2027-01-01 (web D-57) also `connection` `#connection`, what
a joiner's new tracker counts from another app: read and kept here, not acted
on (00 §8, I-158). Off-lexicon: `icon` (written when the template is lifted off a
tracker, read by `joinChallengeByClone`). The keys the app copies are
exactly `TEMPLATE_KEYS = ['inputMethod','unit','scale','dimension','rating','vocabulary','categories','fields','rollups','milestones']`
(+ `icon`; `dimension` added at `ddecb23`), and for a workout `entryMode:
'workout'` and `sport` (06 `challenge.pickTemplate`, which also drops
`dimension` unless the figure is measured and strips each column's
`unitOverride` and `visibility`).

**challengeParticipant** (`any`): `challenge` (R) at-uri; `tracker` (R)
at-uri; `trackerKind` enum[`number`,`time`,`list`,`dataset`,`project`];
`joinedVia` enum[`clone`,`bind`]; `displayName` string(100); `createdAt` (R).

**comment** (`tid`): `subject` (R) at-uri; `subjectDid` did; `subjectCollection`
string(128); `text` (R) string(3000/1500); `visibility` enum default **`public`**
(forced `unlisted` in a space); `createdAt` (R).

**follow** (`any`): `subject` (R) did; `createdAt` (R).
**block** (`any`): `subject` (R) did; `createdAt` (R).
**like** (`any`): `subject` (R) at-uri; `subjectDid` did; `subjectCollection` string(128); `createdAt` (R).

### 2.6 Report records

**dashboard** (`tid`): `title` (R) string(400/200); `description`
string(2000/1000); `widgets` (R) array(100) at-uri, display order; `color`
string(32); `icon` string(64); `visibility` enum default `unlisted`;
`archivedAt`, `createdAt` (R), `updatedAt`.

**dashboard.widget** (`tid`): `dashboard` (R) at-uri; `tracker` at-uri;
`type` (R) enum[`heatmap`,`line`,`area`,`bar`,`stat`] (+ off-lexicon
`distribution`, 2.10); `title` string(400/200); `config` `#config`;
`createdAt` (R), `updatedAt`.

**`#config`**: `rangeDays` int[0..3650] (0/absent = all history); `period`
enum[`day`,`week`,`month`,`year`]; `aggregation`
enum[`sum`,`mean`,`max`,`min`,`last`,`count`]; `stat`
enum[`total`,`average`,`current`,`streak`,`best`,`days`,`rate`]; `showGoal`
boolean; `color` string(32). Off-lexicon: `basis` (`count`|`field`|`rollup`)
and `fieldKey` (dataset source).

### 2.7 Singletons (rkey `self`)

**preferences**: `hand` enum[`right`,`left`] default `right`; `theme`
enum[`system`,`light`,`dark`] default `system`; `units`
known[`metric`,`imperial`], no default (added at `ddecb23`, D-24: absent = the
device's region decides; the read is 07's); `timeFormat` known[`12h`,`24h`]
(since 2027-01-01, web D-64), read and kept here, not acted on (00 §8, I-163); `bskyApp`
string(64), a Bluesky app's id or `ask` (since 2027-01-02, web D-72), the same (I-175); `scheme`
enum[`sky`,`indigo`,`violet`,`ocean`,`emerald`,`rose`,`amber`,`slate`,`sunset`,`nebula`,`aurora`,`gold`]
default `sky`; `uiStyle` enum[`default`,`anisota`] default `default`;
`quickLog` `#quickLog`; `navOrder` array(8) of
enum[`trackers`,`feed`,`insights`,`challenges`,`profile`] (right-hand frame);
`onboardedAt` datetime; `defaultEngagement` enum default `everyone`;
`defaultVisibility` enum[`public`,`unlisted`] default `public` (D-35; `unlisted` before);
`showStreak` boolean default false; `haptics` boolean default true;
`createdAt` (R), `updatedAt`. Off-lexicon: `autoShareEnabled` boolean.
Exact JS reads (they are not plain "absent → default"): `haptics !== false`;
`autoShareEnabled !== false` (absent = on); `showStreak === true`;
`healthData.startsAs(preferences, { known })` for `defaultVisibility` (D-35):
`public` or `unlisted` as stored; absent is `public`, but `unlisted` while no
preferences record has been read (`known` false); any other value `unlisted`;
`defaultEngagement || 'everyone'`.

**`#quickLog`**: `items` array of union [`#trackerItem`,`#folderItem`];
`removed` array of at-uri. **Wire reality:** items are discriminated by a plain
`type` key (`'tracker'` | `'folder'`), not `$type` (`utils/quicklog.js`).
**`#trackerItem`**: `uri` (R) at-uri; `size` (R) enum[`full`,`square`] default
`full`; `tap` string (preset id, or `done`/`missed`; legacy key `presetId` read
as a fallback). **`#folderItem`**: `id` (R) string; `name` (R) string(80);
`icon` string; `items` array of `#trackerItem`.

**progress**: `equippedBadge` string(64) (`''` = none); `claimedLevel` int min 0; `createdAt` (R), `updatedAt`.

**referral**: `referrer` (R) did; `via` string(64) (app writes `'link'`); `createdAt` (R). Write once; never overwrite.

**profile**: `displayName` string(640/64); `description` string(2560/256);
`avatar` blob accept [`image/png`,`image/jpeg`,`image/webp`,`image/gif`] maxSize
1000000; `banner` blob (same); `createdAt` (R), `updatedAt`. A `null` field in
a `saveProfile` patch *removes* the key.

**timer**: `tracker` (R) at-uri (a time tracker); `startedAt` (R) datetime
(captured once, preserved verbatim across devices: the double-stop
reconciliation key); `category` string(200/100); `note` string(3000/3000);
`createdAt` (R) (the app writes `createdAt = startedAt`). Exists only while a
clock runs; deleted on stop/cancel. Never written for a tracker in a space.

**checkins**: `checkins` (R) array(32) `#checkin`; `pausedUntil` datetime;
`pauses` array(64) `#pause` (oldest first); `createdAt` (R), `updatedAt`.
**`#checkin`**: `id` (R) string(32) matching `^[a-z0-9][a-z0-9-]{0,31}$`, never
reused; `name` (R) string(640/64); `trackers` (R) array(64) at-uri, ask order,
public-repo URIs only; `schedule` (R) `#schedule`; `paused` boolean default
false; `pauses` array(64) `#pause`. **`#pause`**: `start` (R) datetime; `end`
datetime (absent = still paused). **`#schedule`**: `kind` (R) known[`anytime`,`times`,`random`,`count`]
(unknown kinds pass through untouched and read as `anytime`); `count`
int[1..24] default 1; `period` known[`day`,`week`] default `day` (count only;
unknown reads as `day`; a week starts Monday); `days` array(7) of int[1..7]
(**ISO weekday, 1 = Monday**, times/random only; absent or empty = every day).
Clock times, random windows and reminders are device-local and must never be
written into this record.

### 2.8 `app.ethogram.checkin` (one occurrence, key `any`)

`checkin` (R) string(32) (a `#checkin.id`, not a URI); `date` (R) string(10)
`YYYY-MM-DD`; `n` (R) int[1..99]; `answered` array(64) at-uri; `skipped`
array(64) at-uri; `entries` array(128) at-uri (entry URIs written for
time/list/dataset/game answers, D-19); `startedAt` (R) datetime; `finishedAt`
datetime; `createdAt` (R), `updatedAt`. rkey = `<checkin>-<date>-<n>`. Empty
`answered`/`skipped` are written as `[]` at start; empty `entries` is removed
(`undefined`). Space URIs are never listed.

### 2.9 Space declarations

**`app.ethogram.personal`**: key `literal:self`; title `Private tracking`;
collections (in order): number, time, list, dataset, game, project, entry,
folder, entryPart, folderPart (the last two added at `ddecb23`; only this
space declares them).

**`app.ethogram.group`**: key `tid`; name `Tracker group`; collections (in
order): challenge, challengeParticipant, number, time, list, dataset, game,
project, entry, folder, comment.

Neither declares `timer`, `preferences`, `like`, `dashboard`,
`dashboard.widget`, `follow`, `block`, `checkins`, `checkin`, `progress`,
`referral`, `profile`; the group space declares neither part. A space is an
access perimeter, not encryption (`SPACE_COPY.notEncrypted`, 3.15).

### 2.10 Fields the web app writes that no lexicon declares

The Swift model must read, write and preserve these exactly like the web app.

| Where | Key | Values / shape | Writer |
|---|---|---|---|
| number, list, dataset trackers | `share` | `#share` shape | `trackerStore.saveShareConfig` writes `share` on any tracker. |
| any `share` object | `trigger` | `cadence` \| `goal` \| `record` \| `streak` (read default `cadence`; a stored trigger the tracker can no longer offer reads as `cadence`) | Sharing settings. |
| challenge `template` | `icon` | string | `buildTemplate` from a tracker. |
| dashboard.widget | `type` | `distribution` | Charts editor. |
| widget `config` | `basis`, `fieldKey` | `basis` ∈ `count`/`field`/`rollup`; `fieldKey` = the field/rollup key | `utils/charts.js#widgetConfig` (dataset only, not for distribution). |
| preferences | `autoShareEnabled` | boolean | Settings kill switch. |
| preferences `quickLog.items[]` | `type` | `'tracker'` \| `'folder'` | `utils/quicklog.js#normalizeQuickLog`. |
| preferences `quickLog.items[]` (legacy read) | `presetId` | string, read as `tap` | Older clients. |

Rechecked at `ddecb23`: every row above is still undeclared (`share` is
declared on time, game and project only; `trigger` nowhere;
`autoShareEnabled` not on preferences). Phase 8 added no undeclared key:
`preferences.units`, the measure keys, `metrics`, `#field.visibility`,
`entryMode`/`sport`/`routes`, `route` and both parts are all declared.

### 2.11 Lexicon/code divergences to respect (do not "fix" by stripping)

1. `entry.trackerKind` includes `game` in the lexicon; the build spec's R3/§1c
   text (`number|list|dataset`) is stale. Code writes all five.
2. `challenge.substrate` and `challengeParticipant.trackerKind` enums omit
   `game`; `isChallengeEligible` allows game but new challenges exclude it
   (`CHALLENGE_SUBSTRATES`). Decode leniently; never write `game` there.
3. `#template.inputMethod` omits `scorecard`. `joinChallengeByClone` falls back
   to `tpl.inputMethod || (dataset ? 'form' : time ? 'clock' : 'value')`, so a
   template-less **list** challenge clones a list tracker with
   `inputMethod: 'value'`, which the list lexicon's enum does not allow.
   Mirror it (the lens keeps the raw string; `inputMethod` reads nil).
4. number `inputMethod: 'timer'` is retired but legal; `goalsForInput('number','timer')` is `['none']`.
5. `preferences.quickLog` declares a lexicon union but the wire uses `type`.
6. Lexicon limits differ between copies: template `fields` 64 / `rollups` 32 /
   `milestones` 200 versus dataset 32 / 16 and project 256.
7. `#goal` description in challenge says "number/list/dataset"; its shape is
   the trackers' less `startDate`, `countFrom` and `checkpoints` (#177), each
   other property byte-identical (6.14 item 2).
8. The build spec lists 4 substrates and 15 lexicons; the tree has 6
   substrates (time, game added) and 29 files (26 records, 2 spaces and,
   since #184, a permission set). The tree wins.
9. The group descriptor folder (`spaceService.writeSpaceDescriptor`) cuts
   `description` to 3000 UTF-16 code units, more than the folder lexicon's
   `description` limit (2000 bytes / 1000 graphemes). Port the JS cut as is;
   a long description may be refused by a validating PDS (see 7).
10. The challenge `#field` declares `unitOverride`, but no writer ever puts
    one there (06 `challenge.pickTemplate` and `joinChallengeByClone` strip
    it), and the build spec (§7) says the challenge copies carry `dimension`
    alone. The lens reads it like any key; writers never set it.
11. `entryMode` is two different enums under one key: the dataset's
    known[`generic`,`workout`] (default `generic`, open) and the game's
    enum[`generic`,`cricket`] (closed). One superset `TrackerValue` reads it
    through two typed getters (4.7); an unknown dataset mode reads as generic
    (JS `entryMode === 'workout'`).
12. `#metric.goal` refs the full `#goal`, but only `type: reach`,
    `targetValue` and `direction` mean anything there, and `targetValue` is at
    the metric's own scale (6 for a ratio), not the tracker's. Read it with
    `Goal`; never feed it to the main goal engine as a tracker goal.
13. Nothing in the lexicons ties `unit`/`scale` to `dimension` (the base unit
    and scale are in the descriptions only), and nothing stops a public
    `#route` without `trimmed` or a private one with it. The writers enforce
    both (07 `measureRecord.cleanMeasure`; 09 `route.storedRoute`, and 08
    `fieldPrivacy.refusesEntryRoute`, the store's backstop at enqueue, 02);
    a reader takes any lexicon-valid record.
14. The dataset lexicon allows `rollups` on a workout and `routes` or `sport`
    on a generic form; the app never writes them there (09
    `workout.cleanRoutes`; a workout's figures are its `metrics`). Decode
    whatever is there.
15. `#checkpoint.date`'s description says "local midnight of the day" and
    "only with the goal's deadline" (the `#checkpoint` def's own says
    "(only with a deadline)"); `goalForm.js` writes the day's noon UTC
    (`dates.dayStamp`) whether or not the goal has a `deadline`, and
    `goalPace.js` reads a dated checkpoint without one (the last dated one
    ends the pace line, `check-goal-pace.mjs` line 730). `#goal.checkpoints`'
    own description, on all five copies, says a dated one "bends the pace
    line between startDate and the deadline", which holds only when there
    is a deadline. Port the code; read any datetime there through
    `stampDay`. Likewise `#goal.startDate`'s description leaves out
    `countFrom`: a goal counting from its start carries one with no
    deadline or checkpoint (2.2's row).

---

## 3. Semantics and gotchas the port must preserve

### 3.1 Namespace and collection registry (verbatim)

```js
export const NS = 'app.ethogram'
export const TRACKER_COLLECTIONS = {
  number: `${NS}.number`, time: `${NS}.time`, list: `${NS}.list`, dataset: `${NS}.dataset`,
  game: `${NS}.game`, project: `${NS}.project`, entry: `${NS}.entry`,
  // The private part of a public dataset row (D-26, P8.3): only ever in the
  // owner's personal space, same rkey as its entry, never named by it.
  entryPart: `${NS}.entryPart`,
  folder: `${NS}.folder`,
  // The private part of an area (D-27, P8.4): only ever in the owner's
  // personal space, same rkey as its folder, never named by it.
  folderPart: `${NS}.folderPart`,
  challenge: `${NS}.challenge`, challengeParticipant: `${NS}.challengeParticipant`,
  comment: `${NS}.comment`, follow: `${NS}.follow`, like: `${NS}.like`, block: `${NS}.block`,
  dashboard: `${NS}.dashboard`, dashboardWidget: `${NS}.dashboard.widget`,
  preferences: `${NS}.preferences`, progress: `${NS}.progress`, referral: `${NS}.referral`,
  profile: `${NS}.profile`, timer: `${NS}.timer`,
  checkins: `${NS}.checkins`,   // setup singleton (rkey 'self')
  checkin: `${NS}.checkin`,     // one record per occurrence
}
export const TRACKER_SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
```

- The namespace is centralised here, the consumer registry, the MCP server
  (`mcp/src/rkey.js`) and SQL. In Swift it is one constant (`trackerNS`), and
  every NSID is derived from it (section 4.8). Never write an NSID literal
  elsewhere.
- 26 keys: 25 in this order (the Swift enum's case order, 4.8), then
  `privateSettings` (D-50). Run with node at
  `ddecb23`: `Object.keys(TRACKER_COLLECTIONS)` = `number, time, list,
  dataset, game, project, entry, entryPart, folder, folderPart, challenge,
  challengeParticipant, comment, follow, like, block, dashboard,
  dashboardWidget, preferences, progress, referral, profile, timer, checkins,
  checkin`, each `app.ethogram.<key>` except `dashboardWidget` →
  `app.ethogram.dashboard.widget`.
- Space-only collections: `entryPart`, `folderPart` (the backend's
  `SPACE_ONLY_COLLECTIONS`). The other 23, sorted, are the backend's
  `APP_COLLECTIONS` (one `repo:` OAuth scope each; checked with node: equal).
- Singleton collections: `preferences`, `progress`, `referral`, `profile`,
  `timer`, `checkins`. The store's `SINGLETON_SLICE` covers all but `timer`
  (resolved on its own). The parts are not singletons (key `any`), though
  each part's rkey is fixed by its public record.
- `trackerService.js` itself touches one foreign collection:
  `app.bsky.actor.profile` (rkey `self`, `loadBskyProfileRecord`). Other
  foreign collections belong to the services spec: `app.bsky.feed.post`
  (`postService`, TID rkey) and a connected tracker's source collection
  (`connectionService.listForeignRecords`).
- Books and Films (P10, D-31) read and write five more foreign collections
  in the person's own repo: Bookhive's `buzz.bookhive.book` and Popfeed's
  `social.popfeed.feed.log`, `social.popfeed.feed.review`,
  `social.popfeed.feed.list` and `social.popfeed.feed.listItem`
  (`library.js`' `BOOKHIVE_BOOK` and `POPFEED`). All of it is 14's:
  `LibraryService.listAll` (JS `libraryService.js#listAll`) reads a
  collection whole (`{ uri, cid, value }`, 100 a page, at most
  `MAX_PAGES` 40, `capped` past that), and `LibraryService.run` (JS
  `runOps`) writes a plan in order, over the network and never the
  outbox (a create with a fresh `generateTid` rkey, a put or a delete
  with `swapRecord` = the cid read, this run's creates deleted again on a
  failure). The records are built only by 14's `Library`
  (`library.js#bookRecord`, `planFilmSave`, `planFilmDelete`,
  `planUnwatchlist`, `listRecord`) from the record they replace, keeping
  every field the app doesn't know (fact 1's rule). They are never
  decoded into the app's own record types: no lens in 4, raw `JSONObject`
  values (14's `LibraryRecord.value`), their shapes in 14. Their NSIDs
  are 14's constants (`Library.bookhiveBook`, `Library.Popfeed`), outside
  `TrackerCollection` (still the ones above), and their write grant is 03's
  step-up over `backend/lib/scopes.js`' `INTEGRATIONS` (`bookhive`,
  `popfeed`), never `APP_COLLECTIONS`, which is still 23.

### 3.2 `substrate` vs `trackerKind` vs `kind`

| Where | Field | Values | Notes |
|---|---|---|---|
| In-memory tracker object | `substrate` | the 6 substrates | Set by the loader from the collection; never written to the PDS. |
| In-memory (legacy snapshots) | `kind` | old values | `substrateOf(t) = t.substrate ?? t.kind`. Swift: on decoding a cached TrackerRef, fall back to `kind`, then to the collection in `value.$type`, then to the URI's collection segment. |
| Entry record (wire) | `trackerKind` | `number`/`time`/`list`/`dataset`/`game` | Value is the substrate string (R3). Absent on foreign/old entries: read as `number`. |
| Participant record (wire) | `trackerKind` | `number`/`time`/`list`/`dataset`/`project` | Denormalized bound tracker's substrate. |
| Challenge record (wire) | `substrate` | `number`/`time`/`list`/`dataset`/`project` | |
| AppView rows | `kind` (trackers), `tracker_kind` (entries) | substrate | Not this layer's concern; the names are why R3 kept `trackerKind`. |

Connection sync hard-codes `trackerKind: 'number'` (connections are
number-only, R7).

### 3.3 Record keys

| Record | rkey | Rule |
|---|---|---|
| number/time/list/dataset/game/project tracker | TID | `generateTid()` at create. |
| entry, substrate number | day rkey | `deterministicEntryRkey(trackerUri, date)`; one per (tracker, day); re-log upserts. Auto (connected) entries use it too. |
| entry, substrate time/list/dataset/game | TID | Append; many per day; game sessions keep their TID while rounds are edited. |
| entry, an imported workout (dataset) | TID from its source | 09 `route.importRkey(sourceId, startedAt)` = `tidFrom(Math.trunc(ms) * 1000, hash32(sourceId) & 0x3ff)`, `ms` being `startedAt` as epoch ms (a Date, a number, or an ISO string through `Date.parse`; `hash32`: 09's FNV-1a); null for an empty or non-string id, a non-finite or negative time, or one past `Number.MAX_SAFE_INTEGER` µs (where `tidFrom` is null). The same workout always gets the same rkey, so a re-import upserts. Entry rkeys are repo-wide, so an rkey another tracker holds is skipped (02 `heldEntryRkeys`). The store accepts an import rkey only if it matches `^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$` (02's `TID_RE`). |
| entryPart | its entry's rkey | Same rkey as the public entry (TID, import TID); in the personal space (skey `self`). |
| folder, challenge, comment, dashboard, dashboard.widget | TID | |
| folderPart | its folder's rkey | Same rkey as the public folder; in the personal space. |
| follow, block | `deterministicRkey("${myDid}\|${subjectDid}")` | One per subject; unfollow/unblock uses the *existing record's* rkey when one is held (a record written by another client may have any rkey), else recomputes. |
| like | `deterministicRkey("${myDid}\|${subjectUri}")` | Same unlike rule. |
| challengeParticipant | `deterministicRkey("${myDid}\|${challengeUri}")` | Re-joining upserts. |
| preferences, progress, referral, profile, timer, checkins | `self` | |
| checkin (occurrence) | `${checkinId}-${date}-${n}` | The store's `startOccurrence` builds it inline: `checkinId` matches `^[a-z0-9][a-z0-9-]{0,31}$`, `date` matches `^\d{4}-\d{2}-\d{2}$` (shape only), `n` (after JS `Math.trunc(Number(n))`) integer 1...99; else refused (null). `checkin.js#occurrenceRkey(id, date, n)`, the Swift `occurrenceRkey` (4.12), is stricter: the same id, `date` a real proleptic Gregorian day (`checkin.js#ymd` probes `new Date(y, m, d, 12)`, which reads years 0 to 99 as 1900 + y, so `0000-01-01` to `0099-12-31` and `2026-02-30` are null; `0100-01-01` passes), `n` already an integer 1...99 (`Number.isInteger`, no truncation). |
| space skey | personal `self`, group TID | |
| Ids inside records | TID | milestone `id`, preset `id`, quick-log folder `id`. |
| check-in `id` (`newCheckinId(wanted)`) | slug, TID fallback | `wanted` lowercased, every run of `[^a-z0-9-]` → `-`, runs of `-` collapsed, cut to 28 chars, leading/trailing `-` trimmed. Empty → TID. Unused (by any check-in in the setup **and** any occurrence's `checkin`) → the slug; else the first free `${slug}-2` ... `${slug}-999`; else TID. Ids are never reused. |

**TID algorithm** (`tidFrom` and `generateTid` at `ddecb23`, byte-for-byte):

```js
const B32_SORTABLE = '234567abcdefghijklmnopqrstuvwxyz'
let _lastMicros = 0
const _clockId = Math.floor(Math.random() * 1024)      // per process, 0...1023

// A TID from its two parts (pure): (micros << 10 | clockId & 0x3ff) as 13
// base32-sortable chars. `micros` is a non-negative integer below 2^53, so
// the 64-bit value's top bit stays clear and the first char is one of
// 234567ab (inside a TID's 234567abcdefghij). null for anything else. TIDs
// sort by `micros`, then by the clock id. utils/route.js#importRkey builds an
// imported workout's rkey with it (...)
export function tidFrom(micros, clockId = 0) {
  if (!Number.isSafeInteger(micros) || micros < 0) return null
  let n = (BigInt(micros) << 10n) | BigInt((Number(clockId) || 0) & 0x3ff)
  let s = ''
  for (let i = 0; i < 13; i++) { s = B32_SORTABLE[Number(n & 31n)] + s; n >>= 5n }
  return s
}

export function generateTid() {
  let micros = Date.now() * 1000                        // ms precision * 1000
  if (micros <= _lastMicros) micros = _lastMicros + 1   // strictly monotonic
  _lastMicros = micros
  return tidFrom(micros, _clockId)
}
```

13 chars x 5 bits = 65 bits; with `micros <= 2^53 - 1`, `micros << 10` is
below 2^63, so a `UInt64` is exact and the top 5-bit group is below 8: the
first character is one of `234567ab`. Output always matches
`^[2-7a-z]{13}$` and, for current dates, starts with `3`. The clock id is JS
`(Number(clockId) || 0) & 0x3ff`: a non-number or NaN is 0, a fraction is
truncated, and `&` takes the low 10 bits of the two's-complement 32-bit
integer (`-1` → 1023, `1024` → 0, `4294967301` → 5). `generateTid`'s output
is unchanged by the refactor (it was the same loop inline).

**Deterministic rkeys** (`deterministicEntryRkey`, `deterministicRkey`):

```js
const B32_LOWER = 'abcdefghijklmnopqrstuvwxyz234567'   // RFC 4648 alphabet, lowercase, no padding
digest = SHA-256( UTF-8( `${trackerUri}|${date}` ) )    // deterministicRkey: UTF-8(String(input))
rkey   = base32Lower(digest).slice(0, 13)               // first 13 chars = first 65 bits
```

`base32FromBytes` is standard RFC 4648 base32 (MSB-first, 5-bit groups, final
partial group left-aligned, no `=` padding) in lowercase. Its JS `value` is not
masked, but only the low 12 bits are ever read, so an unmasked accumulator is
equivalent to the textbook algorithm. JS is async only because WebCrypto is;
Swift is synchronous. SHA-256 must be a pure-Swift implementation (no
CryptoKit, Linux build). The entry rkey of a space tracker hashes the
*space-form* tracker URI.

The day-rkey and TID spaces share the `entry` collection; they use different
alphabets and do not collide in practice.

### 3.4 URIs and spaces

```
public record:  at://{did}/{collection}/{rkey}
space:          at:space/{authority}/{spaceType}/{skey}
space record:   at:space/{authority}/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
```

The live form since 2026-12-27 (C-290). The alpha's
`at://{authority}/space/{spaceType}/{skey}/…` is not read: it is an ordinary
`at://` string that names no space. The app's own **paths** keep
`/space/{authority}/{type}/{skey}/{did}/{collection}/{rkey}` (06 §2.30, 11).

Exact helper semantics (`spaceUri.js`):

- `buildSpaceUri(a, t, k)`: null if any argument is falsy (`''` included), else
  `at:space/a/t/k`. The parts are not checked otherwise.
- `buildSpaceRecordUri(s, d, c, r)`: null if any falsy, else `${s}/${d}/${c}/${r}`.
- `isSpaceUri(u)`: `typeof u === 'string' && u.startsWith('at:space/')`,
  whatever follows: `at:space/` alone is one, and `parseSpaceUri` rejects it.
- `isAtUri(u)`: a string that starts `at://`, or `isSpaceUri(u)`. **A test for
  `at://` says no to every space address**, and nothing fails: a row opens the
  wrong page, a report can't be sent. So "is this an address?" is
  `SpaceURI.isAtURI`, and a bare `at://` test stays only where the web has one
  because the value must be public (05 `checkinWrites`, 02's occurrences).
- `parseSpaceUri(u)`: null unless `isSpaceUri`; `parts =
  u.slice('at:space/'.length).split('/')`; null unless there are exactly 3 or
  6; `[authority, type, skey, did, collection, rkey] = parts`; null if
  `authority` isn't a DID (`/^did:[a-z]+:[A-Za-z0-9._:%-]+$/`, never a handle)
  or `type` or `skey` is empty, and of 6 if `did` isn't a DID or `collection`
  or `rkey` is empty; result
  `{ authority, type, skey, spaceUri: buildSpaceUri(...), did, collection, rkey }`,
  the last three null for a space's own address. **JS `split` keeps empty
  segments and cuts at every `/` code unit**; the built Swift works on the
  UTF-8 bytes throughout (`split(separator: UInt8(ascii: "/"),
  omittingEmptySubsequences: false)` over `utf8`, comparisons by bytes): a
  `Character` split would not cut a `/` followed by a combining mark
  (`"at:space/did:plc:x/\u{301}a/b"` has three parts), the DID is matched by
  hand, since a regex's `$` may take a line break at the end where JS's
  doesn't, and
  Swift's `==` on `String` calls canonically equivalent text equal
  (`"\u{e9}" == "e\u{301}"`) where JS `===` does not, so `sameRepo` of those
  two is false, as of `"\u{212a}"` and `"K"` (Node 22; `SpaceURITests`).
- `spaceOfUri(u)`: `parseSpaceUri(u)?.spaceUri || null`.
- `rkeyOfUri(u)`: `isSpaceUri` → parsed `rkey || null`; non-string → null;
  otherwise `parts = u.split('/')` and `parts.length >= 5 ? parts[last] : null`
  (no `at://` check; `"at://did/c/"` returns `""`, an empty string, not null).
- `shortSpaceLabel(s)`: `''` if not parseable; `leaf = type.split('.').pop()`;
  `skey === 'self' ? leaf : leaf + ' · ' + skey` (U+00B7 with a space each side).
- `sameRepo(a, b)`: `(a?.space || null) === (b?.space || null)`. Takes the
  record **objects** (their `space` property), not URIs; `''` counts as null.

Store-side helpers (02 ports them, `Store/Pure/LeakRule.swift`, C-28, and
`OutboxOp.key`; pinned here because they read these shapes):

- `spaceOf(tracker) = tracker?.space || spaceOfUri(tracker?.uri) || null`.
- `canReference(dest, uri)`: `target = spaceOfUri(uri)`; true when `!target` or
  `target === (dest || null)`. The leak rule: a record kept in `dest` may store
  `uri` only if `uri` is public or in the same space.
- `namesSpace(v, depth = 0)`: string → `isSpaceUri(v)`; falsy or non-object →
  false; `depth > 16` → false; else any value (array elements / object values)
  `namesSpace(x, depth + 1)`. The outbox drops (never strips) a public put whose
  record names a space.
- `PARENT_URI_FIELDS = ['tracker', 'challenge', 'subject']`;
  `inferSpace(collection, record)`: for each field in that order, skip unless
  `record[field]` is a string with a space; at the **first** such field return
  `space` if the space's type declares `collection`
  (`spaceAcceptsCollection(parseSpaceUri(space).type, collection)`), else null
  (it does not try the next field).
- `opKey(did, collection, rkey, space = null)`:
  with a space `<did>::<space>::<collection>::<rkey>`, without one
  `<did>::<collection>::<rkey>` (the pre-Spaces shape, kept so old queued ops still drain).

A tracker's destination is fixed at create. A tracker created in a space has
visibility forced to `unlisted`; so does a challenge or comment in a space.
A copy of a space tracker made elsewhere drops `source`; linked milestones that
point into another space become plain not-done steps (`keepReachableLinks`).

**The private parts** (D-26, D-27; since `ddecb23`):

```
entryPart:   at:space/{did}/app.ethogram.personal/self/{did}/app.ethogram.entryPart/{entry rkey}
folderPart:  at:space/{did}/app.ethogram.personal/self/{did}/app.ethogram.folderPart/{folder rkey}
```

(08 `fieldPrivacy.partRecordUri(personal, did, rkey)` and
`areas.folderPartUri(partSpace, folder)`: `buildSpaceRecordUri` over the
owner's own personal space; null unless the space is that DID's personal
space, and also null for an empty `rkey` or, for `folderPartUri`, a folder
URI that is not a public folder's.)

- **Direction of the leak rule.** A part names its public record
  (`entryPart.entry` and `.tracker`, `folderPart.folder`); the public record
  never names its part, and a part never names a record in any space but the
  owner's personal one. A part is private and may name public URIs freely
  (`canReference(personalSpace, publicUri)` is true).
- **A public folder never names a space URI.** An area holding
  personal-space trackers lists only its public members; its whole order is
  in the `folderPart`, which therefore names space URIs:
  `namesSpace(folderPart value)` is true, so it may only ever be written into
  the personal space (the outbox's public-put backstop would drop it). An
  `entryPart` names only public URIs (`namesSpace` false).
- **Destination is explicit, never inferred.** A part's op carries its
  `space` (the store's `privatePartSpace()`, 02); `inferSpace` does not route
  parts. With the parts declared in personal, `inferSpace(entryPart, record)`
  would return the personal space only if the record's `tracker` were a
  personal-space URI, which `partFor` never writes (it returns null for a
  space tracker); a `folderPart` has none of `tracker`/`challenge`/`subject`,
  so `inferSpace` is null for it.
- **Never the group space.** The group space declares neither part
  (`spaceAcceptsCollection(group, entryPart) == false`); the store refuses at
  enqueue a part bound anywhere but the personal space, and a folder naming
  a space URI (02, 08).
- A tracker in a space has no parts: its columns are already private, and
  08 `fieldPrivacy.cleanFieldPrivacy` / 09 `workout.cleanRoutes` drop
  `visibility` and `routes` there.

### 3.5 Scaled integers (`scale.js`, verbatim)

```js
function clampScale(scale) {
  const s = Number.isFinite(scale) ? Math.trunc(scale) : 0
  return Math.max(0, Math.min(6, s))
}
export function toStored(value, scale = 0)   { const s = clampScale(scale); return Math.round(Number(value) * 10 ** s) }
export function fromStored(stored, scale = 0) { const s = clampScale(scale); return Number(stored) / 10 ** s }
```

- `Number.isFinite` does **not** coerce: a string scale `"2"`, `null`,
  `undefined`, `NaN`, `Infinity` all clamp to 0. `2.9` truncates to 2; `-1` to 0;
  `7` to 6.
- `10 ** s` for s in 0...6 is exact; use a table `[1, 10, 100, 1e3, 1e4, 1e5, 1e6]` of `Double`.
- `Math.round(x)`: nearest integer, **ties toward +infinity**
  (`2.5 → 3`, `-2.5 → -2`, `-1.5 → -1`). Swift: `let f = x.rounded(.down); return x - f >= 0.5 ? f + 1 : f`
  (this also keeps `0.49999999999999994 → 0`, as JS does).
- The multiplication happens in IEEE double exactly as JS does:
  `2.675 * 100 → 268`, `1.005 * 100 → 100`, `72.35 * 10 → 724`.
- `toStored` returns `NaN` for a non-numeric input (`Number('abc')`,
  `Number(undefined)`) and `0` for `null`/`''`. Callers in JS check
  `Number.isFinite` first. Swift: `toStored(_ value: Double, scale:) -> Int?`
  returns nil when the product is not finite or outside `Int` range; string
  coercion is the caller's job via `jsNumber` (section 4.11).
- `formatStored` (`fromStored(stored, s).toFixed(s)`) had no caller left and is
  gone from both apps (2026-12-26): a figure is printed by `formatPlaces` or
  `formatFixed` (04 §2.0.2), in its reader's signs. For what still goes
  through `jsToFixed`: `toFixed` rounds the exact binary value with ties to the larger
  magnitude (`1.25.toFixed(1) = "1.3"`, `(-1.25).toFixed(1) = "-1.3"`,
  `1.005.toFixed(2) = "1.00"`), and `|x| >= 1e21` returns `String(x)`. Never use
  `String(format: "%.*f")`: glibc/Darwin printf rounds exact ties to even.
- Real values become strings in JS with `String(x)` (ECMAScript
  Number::toString): `5` not `5.0`, `1e+21`, `1e-7`, `0.000001`,
  `10000000000000000`. Swift's `Double.description` differs (`5.0`, `1e+16`).
  Port `jsNumberString` (section 4.11) wherever the JS stringifies a real.
- Toggle stores strictly 1/0 (R11); counter scale 0 and never below 0
  (`Math.max(0, base + delta)`); rating is a plain integer between `rating.min`
  and `rating.max`, scale 0.

### 3.6 Dates and times

- **Local civil day** (`todayLocalDate`): `getFullYear()`,
  `getMonth()+1` padded to 2, `getDate()` padded to 2, joined with `-`, in the
  JS engine's local time zone. Swift: K1.1's `JSCalendar` (00 §3.10, a
  proleptic Gregorian calendar in one zone, passed as `cal:` with no default,
  C-31; the app passes the device's zone). **Never
  `Calendar.current`**: an iOS device set to the Japanese or Buddhist calendar
  would produce `0008-10-20` or `2569-10-20`. The year is not padded (JS
  `${y}`), which only matters before year 1000.
- **Writer timestamps** are `new Date().toISOString()`:
  `YYYY-MM-DDTHH:mm:ss.sssZ`, UTC, exactly 3 fraction digits, the time value
  cut to whole milliseconds (JS TimeClip truncates toward zero; after 1970 that
  is a floor). Swift must truncate `timeIntervalSince1970 * 1000` before
  formatting (`12:00:00.9999` → `.999`, never rounded up); `ISO8601DateFormatter` is not needed (format by hand from
  UTC Gregorian components so it is Sendable and identical on Linux).
- `createdAt` and `updatedAt` of a new tracker (store path) are the same
  instant. The service path calls `nowIso()` twice; Swift uses one value.
- Special timestamps: an auto (connected) entry's `createdAt` is
  `${date}T12:00:00.000Z`; a timer record's `createdAt` equals its `startedAt`.
- A time session's `date` is the local day of `startedAt` (a session crossing
  midnight belongs wholly to its start day); editing `startedAt` recomputes
  `date` and `value`.
- **Parsing** (`Date.parse` / `new Date(x)` as used on stored strings;
  `JSDate`, 4.13): accept `YYYY-MM-DD` as **UTC midnight**;
  `YYYY-MM-DDTHH:mm[:ss[.fraction]]` (a lowercase `t` too) with no offset as
  **local time**; with `Z`, `z` or `±HH:MM` (hours to 23, minutes to 59) as
  that offset; a fraction of any length truncated to milliseconds; `T12:00Z`
  (no seconds) is accepted; `24:00` (with zero seconds and milliseconds) is
  the next midnight, as in V8 (`24:00:01` is nil there too). The year is four
  digits, or V8's extended form: a sign and six digits (`+002026-10-20`,
  `-000001-01-01T00:00:00.000Z`), `-000000` refused, and a result outside
  ±8.64e15 ms is nil (V8's NaN), so whatever `ISOTime` prints reads back
  (C-115; built in K1.1's 2026-12-17 follow-up). Anything else → nil.
  That last rule is a Swift choice, not JS: V8's
  legacy fallback parser also accepts e.g. `2026-10-20 12:00:00` (space,
  local), `+0200` offsets (after the space form or a `T`) and RFC 1123
  (`Tue, 20 Oct 2026 07:00:00 GMT`), and V8 reads ECMAScript's own
  date-only forms `2026-10` and `2026` (not legacy: UTC midnight on the
  first, also with a time, `2026-10T06:17:05+02:00`), which this grammar
  leaves out; none is ever written by this app (writers emit `toISOString()`),
  so nil is safe for the model. GPX files do carry the first and third, so
  09's GPX reader asks for them by name (`forms: .gpx`, C-116, 4.13);
  so do the reads of what other apps wrote: a connected collection's dates and
  a group's invites. No record of this app's own is read so. An impossible calendar date
  (`2026-02-30`) rolls over to `2026-03-02` in V8 (Node, Chrome); engines
  differ here and no code path relies on it; Swift returns nil. Example
  (Europe/London, BST): `new Date('2026-10-20')` = `2026-10-20T00:00:00.000Z`
  but `new Date('2026-10-20T00:00:00')` = `2026-10-19T23:00:00.000Z`. The create
  flow writes a project `targetDate` from `new Date(`${d}T00:00:00`)` (local
  midnight). A connected source's bare date (Popfeed's `experiencedOn`,
  Films, 14) never goes through this rule: 05 `connection.recordLocalDate`
  reads a bare `YYYY-MM-DD` as the local day it names before any parse,
  so a film watched on 15 August counts on 15 August west of Greenwich
  too.
- Datetime writer contract (build spec §1f): every `deadline`, `dueDate`,
  `startDate`, `targetDate`, `connectedAt`, `archivedAt` is a full datetime,
  never a bare date.
- Stored datetimes stay **strings** in the model: sorts compare the raw strings
  (`updatedAt || createdAt`), and a reformat would change bytes the web wrote.

### 3.7 Entry `value` per substrate (R15) and other entry write shapes

| Substrate | `value` | Other keys written | Writer |
|---|---|---|---|
| number | scaled int (toggle 1/0) | `note` when one is given, else the day's own (00 C-257); `backfill:true` kept on edit; `auto` dropped on manual edit | `logNumber`, `editDay`, `stepCounter`, `tapToggle` |
| number (connected) | derived scaled int | `auto: true`, `backfill: true` only if before `connectedAt` day, `createdAt = ${date}T12:00:00.000Z` | `syncConnectedTracker` |
| time | `max(0, round(seconds))` | `startedAt`, `endedAt` (full ISO), `choice` (category, trimmed, if non-empty), `note` (trimmed, if non-empty) | `addTimeEntry`, `editTimeEntry` |
| list | `1` always | `note` (text), `choice`, `title` (trimmed, only if non-empty), `images` (≤ 4) | `addListEntry`; svc `appendEntry` |
| dataset | **key absent** | `fields` (keyless values dropped; the input must hold at least one value; the entry gets the public and off-your-profile ones and may be `[]` when all went to the part), `note`, `images` (≤ 4); the private values in an `entryPart` at the same rkey, queued with it in one outbox batch | `addRow`, `editRow` (never introduces `value`; keeps a stored `route`, `auto`, `startedAt`, `endedAt` as they were); svc `appendEntry` |
| dataset (an imported workout) | **key absent** | key order `$type, tracker, trackerKind: 'dataset', date, startedAt, endedAt?, fields, route?, visibility, auto: true, backfill?: true, createdAt (= startedAt), note?, title?, images?` (`note`/`title`/`images` only those a held row already had, never from the file); `route` when the tracker's routes are Public (a private route goes in the part), or when a re-imported held row already stores a public route, which is kept wherever the setting points now (a held row's stored route is never moved or replaced) | `importWorkouts` (02; rkey 3.3, times and route 09) |
| game | `toStored(sessionTotal, scoringFieldScale)` or cricket points; **absent** when no scoring key or no data | `rounds` (each `{ index, fields, oppFields? }`), `startedAt`, `endedAt?`, `opponent?`, `result?` | `startGameSession` ... `logGameSession` |

Service `logNumber` record (key order as written):
`{ $type: entry, tracker, trackerKind: 'number', date, value, visibility, createdAt }`
plus `note` when truthy. Service `appendEntry`:
`{ $type, tracker, trackerKind: substrate, date, visibility, createdAt }`, then
`value: 1` iff substrate is `list`, then `title`, `note`, `choice` when truthy,
`fields`/`images` when non-empty arrays. `appendEntry` has no time branch
(`value` would be missing for `time`; the store writes time sessions itself),
and no private-field split: a form with a private column is written only
through the store.

Store `addRow` record (key order as written): `{ $type: entry, tracker,
trackerKind: 'dataset', date, fields, visibility, createdAt }`, then `note`
(trimmed, if non-empty), `images` (≤ 4). Its part, when there are private
values and a personal space: 1.4's `partFor` record with `createdAt` equal to
the entry's.

### 3.8 Absent vs default; `undefined` vs `null`; stamping

- Lexicon defaults are **not materialized** by this layer's writers, except
  `visibility` (always written at create, 3.11); the create flow's
  `buildFields` writes a few on purpose (0.8). Readers apply them:
  visibility `unlisted` (trackers, entries, folders, dashboards) but `public`
  (challenge, comment); engagement `everyone`; scale 0; inputMethod `clock` /
  `form` / `scorecard` for time / dataset / game; `format` `versus`;
  `entryMode` `generic`; `resultMode` as in 2.3; scoring `sum`/`high`;
  goal basis `value`; cadence `timesPerPeriod` 1; milestone weight 1; preset
  op `set`; `#entry.method` `manual`; reminder `enabled` true; share `enabled`
  false, `every` 1, `includeStreak` true, `trigger` `cadence`; connection
  metric `count`, dateField `createdAt`, filter op `eq`; preferences as in 2.7;
  schedule `count` 1, `period` `day`; quick-log size `full`. Phase 8 keys
  with a read-side meaning for absence: dataset `entryMode` `generic` (the
  lexicon default; any value but `workout` reads generic); `#field.visibility`
  public (no lexicon default; unknown reads public); `routes` absent = off;
  `preferences.units` absent = the device's region (07); no `dimension` =
  free-text unit, nothing converts. None of these is ever written as a
  default (08's `cleanFieldPrivacy` never writes `visibility: 'public'`).
- `undefined` in a JS patch **removes** the key (`JSON.stringify` drops it):
  `clearGoal` = `{ goal: undefined }`; `toggleArchive` = `{ archivedAt: undefined }`
  when unarchiving; `disconnectTracker` = `{ connection: undefined }`;
  `setTrackerEngagement(t, '')` = `{ engagement: undefined }`;
  `setTrackerPrompt(t, '')` = `{ prompt: undefined }`; toggling a manual
  milestone off = `{ ...m, done: false, doneAt: undefined }`; an occurrence's
  empty `entries` and a cleared `finishedAt`. The Swift patch type models
  "remove" explicitly (section 4.3).
- `null` is a real JSON value and survives `JSON.stringify`. The model keeps
  any `null` it reads. `saveProfile` treats a `null` patch value as "remove"
  (`fields[k] == null`, i.e. null or undefined).
- Every create stamps `$type`. Updates of trackers, folders, challenges,
  dashboards, widgets, projects, singletons and occurrences stamp it **after**
  the spread (`{ ...cur.value, ...fields, $type, updatedAt: nowIso() }`, so a
  patch cannot override it); creates put it **first** (`{ $type, ...fields, createdAt, updatedAt }`;
  `copyTracker` strips a source `$type` so nothing overrides it in practice).
  Swift: always set `$type` last. Singletons keep
  `createdAt = cur.createdAt || nowIso()`.
- **Entry edits are the exception:** `editTimeEntry`, `editListEntry`,
  `editRow`, the game round/result/opponent edits, `setEntryVisibility` and
  `restoreEntry` copy the held value (`{ ...entry.value }`) and change only
  the touched keys. They neither re-stamp `$type` nor add `updatedAt` (the
  entry lexicon declares no `updatedAt`; a Swift writer must never add one to
  an entry). The number-day rewriters (`logNumber`, `editDay`, `stepCounter`,
  connection sync) rebuild the record and so also carry no `updatedAt`.
- A goal object whose `type` is absent or null is OPEN: `hasActiveGoal` is
  false. The goal engine returns the no-goal sentinel
  `{ type: 'none', met: null, progress: null, ... }` and **never `met: true`** (R12).
- `prompt` is trimmed and clamped to 120 **code points** (`Array.from`) by
  `cleanPrompt`, removed when empty. Check-in names: 64 code points.

### 3.9 Merge semantics and the project chokepoint

- Every update is a **shallow** spread: `{ ...cur.value, ...fields, $type, updatedAt }`.
  Nested objects (`goal`, `connection`, `share`, `quickLog`, `template`) are
  replaced whole by the patch value, never deep-merged. Unknown top-level keys
  survive because they are in `cur.value`.
- Service `updateTracker` reads the record from the PDS first
  (`getRecord`), the store merges over its in-memory copy.
- Some writers **rebuild** a record from scratch and so drop unknown keys on
  purpose (the Swift port must do the same, not "preserve" them): `logNumber`,
  `editDay`, `stepCounter`, connection sync (number entries); `putRunningTimer`
  (timer); `recordReferral`; `createTracker` (by definition). Spread-based
  writers (preserve unknown keys): `updateTracker`, `putProject`,
  `editTimeEntry`, `editListEntry`, `editRow`, game round/result/opponent edits,
  `setEntryVisibility`, `updateFolder`, `updateChallenge`, `updateDashboard`,
  `updateWidget`, `savePreferences`, `saveProgress`, `saveProfile`,
  `putCheckins`, `putOccurrence`.
- `stripLinkedDone(milestones)`: for every element with a truthy `trackerUri`,
  drop `done` and `doneAt`; other elements unchanged (non-objects pass through).
  Applied by `_mutateProjectImpl` when `next.milestones` is an array, by the
  store's `putProject` on every milestone write, by `updateTracker` when the
  patch contains `milestones`, and by `copyTracker`.
- `mutateProject(agent, did, rkey, mutator, { space })`: one module-global FIFO
  chain for **all** project writes (not per project). Each step: get the record
  (space namespace when `space`), `value = { ...existing.data.value }`,
  `next = mutator(value) || value` (the mutator may mutate in place and return
  nothing), strip linked done, stamp `$type` and `updatedAt`, put. A failed
  step rejects the caller's promise but does not break the chain. Returned
  `uri` is the space-record URI for a space project, else the put response's
  `uri` or `buildAtUri`.
- `toggleMilestone(id)`: rows with another id unchanged; a row with
  `trackerUri` unchanged (refused); else `{ ...m, done: !m.done, doneAt: !m.done ? nowIso() : undefined }`.
- `projectPercent(projectValue, { resolveDone })` (service): empty → 0;
  `total = Σ (m.weight || 1)`; done when linked ? `resolveDone?.(m) === true` :
  `!!m.done`; returns `total ? doneWeight / total : 0`. JS truthiness: weight
  `0`, missing, `NaN` → 1; a negative weight stays negative. (The store has its
  own `projectPercent` returning `{ percent, indeterminate, done, total }` with
  `Number(w) > 0 ? Number(w) : 1`; that one belongs to the store spec.)

### 3.10 Read paths

- `listRecords` pages with `limit: 100` and the returned `cursor` until none.
  Every loader maps `{ uri, cid, rkey: uri.split('/').pop(), value }` (public
  repo; space loaders use the space read's own `rkey`).
- `loadAllTrackers`: the six substrate reads in parallel; a failed read yields
  `onError(substrate, error)` (the store passes the trackers it already holds
  for that substrate) or `[]`; the lists are concatenated in substrate order
  and stably sorted **newest first** by `String(updatedAt || createdAt || '')`.
- `loadEntries(trackerUri)` scans the whole entry collection and keeps records
  whose `value.tracker === trackerUri` (exact string equality).
  `loadEntriesByTracker` skips entries with a falsy `tracker`.
- Singleton reads: `getRecord(repo, collection, rkey: 'self')`. Not found
  (`code === 'RecordNotFound'` or a message matching `/could not locate
  record|record not found/i`; a bare 404 is settled by one page of the
  collection's list, 00 C-250, C-263) → `null`;
  **every other error throws** (a
  failed read must never look like an absent record, or the next merge-write
  rebuilds the record from `{}`). A found record with no value reads as `{}`.
- `loadBskyProfileRecord` reads as a singleton does: `null` is a host that has
  none, and a failed read throws (the import says it couldn't, 13 §15.3).
- Comparators (all ascending unless noted; JS `localeCompare` on strings;
  `Array#sort` is stable):
  - `byEntryTime`: `String(a.value?.date || '')` vs b, then `String(a.value?.createdAt || '')`.
  - `byOccurrence`: `date`, then `startedAt`, then `rkey`.
  - `byNewest` (descending): `String(updatedAt || createdAt || '')`.
  `localeCompare` is ICU root collation, not code-unit order. For the
  canonical formats the app writes (ISO dates, `toISOString`, TIDs, check-in
  rkeys) the two agree; they differ on mixed case and some punctuation (JS
  sorts `.000Z` before `+01:00`). Section 4.14 gives a faithful comparator.

### 3.11 Visibility and engagement stamping (create paths)

- Store `createTracker` (`ddecb23`): `record = cleanRoutes(substrate, { $type, ...cleanFieldPrivacy(substrate, cleanMeasure(substrate, fields), { inSpace }), createdAt: t0, updatedAt: t0 }, { inSpace })`
  (07 `measureRecord.cleanMeasure`, 08 `fieldPrivacy.cleanFieldPrivacy`, 09
  `workout.cleanRoutes`: deletes only, each returning the same object when
  nothing changes);
  if `visibility` is undefined use `getDefaultVisibility()` =
  `healthData.startsAs(preferences, { known })` (D-6, D-35: Public when never
  set, `unlisted` until the preferences are read);
  then `cleanPrompt(record)` (trim + 120 code points, removed when empty);
  forced `unlisted` in a space; `source` deleted when `!canReference(space, source.uri)`;
  `milestones` (if an array) through `keepReachableLinks(ms, space)`; if
  `engagement` is undefined and `preferences.defaultEngagement` is set and not
  `everyone`, stamp it. The order matters only in that the space rule runs
  after the visibility default.
- Store `updateTracker` (`ddecb23`, 02's): `cleanFieldPrivacy(substrate,
  cleanMeasure(substrate, { ...cur.value, ...fields, $type, updatedAt }), { inSpace })`,
  then `cleanPrompt` when the patch touches `prompt`; a dataset's `entryMode`
  is fixed at create (a patch's `entryMode` is replaced by the stored one, or
  removed when none is stored); then `cleanRoutes`; then the `source` and
  milestone rules as before.
- Store `createFolder`: `{ $type, visibility: 'unlisted', members: [], ...fields, createdAt: t0, updatedAt: t0 }`.
  With no space URI among `members`, they are filtered by
  `reachableMembers(members, null)` (non-strings and URIs the folder's repo
  cannot reference are dropped, with an error toast). With one, 08
  `areas.splitMembers` gives the folder the public members and, when a
  personal space exists, a `folderPart`
  (`folderPartFor(uri, partMembers, { now: t0 })`) at the same rkey, queued
  with the folder in one outbox batch (02); a member of a group's space is
  dropped with `A tracker in a group’s space can’t be in an area.`, and where
  no part can be written (`privatePartSpace()` is nil) a personal-space
  member is dropped too, said by 08 `areas.privateUnsavedWords(names,
  'unavailable')` (`Resting pulse wasn’t saved in the area: it’s kept in your
  private space, which isn’t available here.`). The leak rule's backstop
  (`refusesPublicFolder`) is asked after the split and before any state
  change; a refusal returns nil and keeps nothing.
  `createDashboard`: `{ $type, visibility: 'unlisted', widgets: [], ...fields, createdAt: t0, updatedAt: t0 }`.
  `createChallenge`: `{ $type, visibility: 'public', ...fields, createdAt: t0, updatedAt: t0 }`,
  template milestones through `keepReachableLinks`, `unlisted` in a space.
  `createWidget`: `{ $type, dashboard, ...fields, createdAt: t0, updatedAt: t0 }`
  (no visibility; refused when `fields.tracker` names a space).
  `postComment`: `{ $type, subject, text: trim(text), visibility: space ? 'unlisted' : visibility /* param default 'public' */, createdAt }`
  `+ subjectDid?, subjectCollection?`. Follow/block `{ $type, subject, createdAt }`;
  like `{ $type, subject, createdAt, subjectDid?, subjectCollection? }`;
  participant `{ $type, challenge, tracker, trackerKind, createdAt, joinedVia?, displayName? }`.
- Service `createTracker`: `{ $type, visibility: 'unlisted', ...fields, createdAt, updatedAt }`.
- `copyTracker`: drops `$type`, `createdAt`, `updatedAt`, `archivedAt`,
  `visibility` from the source; visibility from `opts.visibility` or the
  default; manual milestones reset to `done: false` (doneAt removed), linked
  ones stripped; `connection.connectedAt = now`, `backfilledAt` removed;
  a goal with a plan (04 `goalPace.hasPlan`: it builds over time and has
  a deadline or a checkpoint) restarts through `goalPace.restartedGoal`
  (from today, or the day after a deadline gone by within the month; the
  old plan read from its `startDate`, else the source's `createdAt`), its
  `startDate`, `deadline` and dated checkpoints moved with it, else a
  `startDate` the goal has is re-stamped today (`dates.dayStamp`) (02
  §2.15, 04 §2.21);
  `source = { uri, did?, handle? }`; `routes` deleted when `source.did` is
  someone else's (Track this too; Duplicate keeps it, `ddecb23`). Then
  `createTracker`, so the measure, column-visibility and routes cleaners run.
- `joinChallengeByClone`: `{ name: v.name || 'Challenge', visibility: 'public', icon?, inputMethod?, entryMode: 'workout' and sport (a known one) for a workout template, unit/scale/dimension/rating/vocabulary/categories/fields/rollups from template, milestones (project; done:false), startDate (project), goal (only if goal.type) }`;
  a workout clone drops `rollups` and gets its sport's default `metrics`
  (09 `workout.defaultMetrics`, less any broken over a column the template
  has off); `fields` lose their `visibility` (08 `stripForTemplate`) and
  `unitOverride`; a measured number (`inputMethod` `value` with a known
  `dimension`) gets the dimension's base `unit` and `scale`, any other
  record loses `dimension` (`ddecb23`);
  unlisted in a space; then `source: { uri: challengeUri }`.
- Store `createChallenge`/`updateChallenge`: the template's milestones through
  `keepReachableLinks` and, since `ddecb23`, its `fields` through 08
  `stripForTemplate` (no column visibility in a template).
- Entries copy the tracker's visibility at write time; changing a tracker's
  visibility does not rewrite its entries.
- Challenge `visibility: 'public'`, comment `'public'`, folder and dashboard
  `'unlisted'` are **written** at create, not left to the reader (folder,
  dashboard, challenge: before the `fields` spread, so a caller's value wins;
  comment: the `visibility` parameter, default `'public'`).

### 3.12 Strings

- Lexicon `maxLength` on a string counts UTF-8 bytes (`s.utf8.count`);
  `maxGraphemes` counts grapheme clusters (Swift `s.count`). JS clamps in two
  ways: the store's `clampText` keeps the first N **code points**
  (`Array.from(String(s ?? '').trim()).slice(0, max).join('')`, Swift:
  `unicodeScalars.prefix(N)`), the draft's `clampText(s, maxGraphemes, maxBytes)`
  keeps whole graphemes until either limit. Use the one the JS call site uses.
- Hash inputs are UTF-8 of the JS string (`TextEncoder`). A JS string may hold
  a lone surrogate (encoded as U+FFFD); a Swift `String` cannot. Irrelevant in
  practice; noted.
- **Equality differs:** Swift `String ==` is canonical equivalence (NFC "é" ==
  NFD "e\u{301}"), JS `===` compares code units. Dictionary keys collapse the
  same way. Where JS identity matters on user text (vocabulary/category dedupe,
  `includes`, choice distribution keys) compare `a.utf8.elementsEqual(b.utf8)`
  or key dictionaries by `Array(s.utf8)`. URIs, DIDs, rkeys and dates are ASCII
  and unaffected.
- JS `String(x)` of `null`/`undefined` is `'null'`/`'undefined'`; the code
  guards with `|| ''` before stringifying.

### 3.13 Resolved decisions R1-R16 as they bind the model

| # | Decision | Model consequence |
|---|---|---|
| R1 | `kinds.js` filename kept, exports replaced | Swift file `Model/Kinds.swift`; no legacy names (`KIND_META`, `NUMERIC_ENTRY_KINDS`, `kindStyle`). |
| R2 | in-memory `tracker.substrate`, tolerant `substrateOf` | `TrackerRef.substrate` non-optional; decoder falls back to legacy `kind`. |
| R3 | entry field stays `trackerKind`, value = substrate | `EntryValue.trackerKind: Substrate?` over key `trackerKind`. |
| R4 | goal engine is `utils/goals.js#deriveGoalStatus` | Not in this file; consumes `Goal`. |
| R5 | store writer names | Store spec. |
| R6 | `createTracker(substrate, fields)` | Swift `createTracker(_ substrate: Substrate, fields: RecordPatch)`. |
| R7 | connections number-only; challenges all-substrate goal-driven | `isConnectable`, `isChallengeEligible` exact. |
| R8 | lexicon ids locked | Section 3.1. |
| R9 | toggle stays number | `InputMethod.toggle` under `.number`. |
| R10 | `sql/019_substrate_recut.sql` | n/a. |
| R11 | multi-per-day habit = counter + `cadence.timesPerPeriod`; toggle strictly 1/0; `perDayMax` retired | No `perDayMax` key in the model. |
| R12 | no-goal sentinel `met: null`, never true | `Goal.type == nil` means open. |
| R13 | limit reuses `#cadence`, default daily | `Goal.cadence` applies to streak and limit. |
| R14 | list/dataset XP per active day | Leveling spec. |
| R15 | list `value: 1`, dataset value omitted | Section 3.7; the model must support an absent `value` key. |
| R16 | `inputMethod`, rating `min`/`max`, `scale` locked once entries exist | A settings concern; the model allows writes, the store refuses them. |

### 3.14 `kinds.js` constants (verbatim)

```js
export const SUBSTRATES = { NUMBER: 'number', TIME: 'time', LIST: 'list', DATASET: 'dataset', GAME: 'game', PROJECT: 'project' }
export const SUBSTRATE_ORDER = ['number', 'time', 'list', 'dataset', 'game', 'project']
export const SUBSTRATE_META = {
  number:  { label: 'Number',  blurb: 'A number per day' },
  time:    { label: 'Time',    blurb: 'Start / stop the clock' },
  list:    { label: 'List',    blurb: 'A running log' },
  dataset: { label: 'Dataset', blurb: 'A form / table' },
  game:    { label: 'Games',   blurb: 'Scores & matches' },
  project: { label: 'Project', blurb: 'Milestones & goals' },
}
export const INPUT_METHODS = {
  number: ['toggle', 'counter', 'value', 'rating'], time: ['clock'], list: ['note', 'composer', 'choice'],
  dataset: ['form'], game: ['scorecard'], project: [],
}
export const INPUT_METHOD_META = {
  toggle:    { substrate: 'number',  label: 'Yes / No',  blurb: 'Did I do it' },
  counter:   { substrate: 'number',  label: 'Counter',   blurb: 'Tap to count' },
  value:     { substrate: 'number',  label: 'Value',     blurb: 'A number + unit' },
  rating:    { substrate: 'number',  label: 'Rating',    blurb: '1–5 / mood' },          // U+2013 en dash
  clock:     { substrate: 'time',    label: 'Clock',     blurb: 'Start / stop the clock' },
  note:      { substrate: 'list',    label: 'Note',      blurb: 'Quick lines' },
  composer:  { substrate: 'list',    label: 'Text log',  blurb: 'A journal' },
  choice:    { substrate: 'list',    label: 'Choice',    blurb: 'Pick from a list' },
  form:      { substrate: 'dataset', label: 'Form',      blurb: 'A form / table' },
  scorecard: { substrate: 'game',    label: 'Scorecard', blurb: 'Rounds & results' },
}
export const GOAL_TYPES = { NONE: 'none', STREAK: 'streak', REACH: 'reach', RANGE: 'range', LIMIT: 'limit' }
export const GOALS_FOR_INPUT = {
  'number:toggle':  ['none', 'streak', 'reach', 'limit'],          // no range; reach agg locked to sum
  'number:counter': ['none', 'streak', 'reach', 'range', 'limit'],
  'number:value':   ['none', 'streak', 'reach', 'range', 'limit'],
  'number:rating':  ['none', 'streak', 'reach', 'range', 'limit'], // reach agg: latest|mean only
  'time:clock':     ['none', 'streak', 'reach', 'limit'],          // no range; value = summed daily seconds
  'list:note':      ['none', 'streak', 'reach'],                   // reach basis forced to count
  'list:composer':  ['none', 'streak', 'reach'],
  'list:choice':    ['none', 'streak', 'reach'],
  'dataset:form':   ['none', 'streak', 'reach', 'range', 'limit'], // reach/range/limit require basis=field|rollup|count
  'game:scorecard': ['none', 'streak', 'reach'],                   // reach on match count (basis forced to count)
  project: [],
}
export const REACH_AGG_FOR_INPUT = {
  'number:toggle': ['sum'], 'number:counter': ['latest', 'sum', 'mean'], 'number:value': ['latest', 'sum', 'mean'],
  'number:rating': ['latest', 'mean'], time: ['sum', 'mean'], list: ['count'], dataset: ['latest', 'sum', 'mean'], game: ['count'],
}
```

`REACH_AGG_FOR_INPUT` keys mix `substrate:input` and bare substrate, and its
`'count'` is a UI token (basis = count), not a wire `aggregation` value.

`PRESET_CATALOG` (ten presets, in order, that New tracker's kinds apply:
`utils/trackerForm.js#KINDS` finds each through `utils/trackerDraft.js#presetFor`,
whose `OPTION_GROUPS` hold every preset but `textlog`; `defaults` are
create-draft config, not record keys):

| id | label | blurb | substrate | inputMethod | defaults |
|---|---|---|---|---|---|
| `yesno` | `Yes / No` | `Did I do it` | number | toggle | `{ polarity: 'good' }` |
| `counter` | `Counter` | `Tap to count` | number | counter | `{ step: 1, scale: 0 }` |
| `measurement` | `Measurement` | `A number + unit` | number | value | `{ scale: 0 }` |
| `rating` | `Rating` | `1–5 / mood` | number | rating | `{ rating: { min: 1, max: 5 } }` |
| `stopwatch` | `Timer` | `Start / stop the clock` | time | clock | `{ categories: [] }` |
| `choice` | `Choice` | `Pick from a list` | list | choice | `{ vocabulary: [] }` |
| `textlog` | `Text log` | `A journal` | list | composer | `{}` |
| `multifield` | `Multi-field` | `A form / table` | dataset | form | `{ fields: [], rollups: [] }` |
| `game` | `Game / score` | `Darts, tennis, golf…` (U+2026) | game | scorecard | `{ format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }], scoring: { key: 'score', aggregation: 'sum', direction: 'high' }, resultMode: 'derived', rollups: [] }` |
| `project` | `Project` | `Tasks & goals` | project | `null` | `{ milestones: [] }` |

Predicates (verbatim semantics; `substrateOf(t) = t?.substrate ?? t?.kind`):

```js
inputMethodOf(t)       = t?.value?.inputMethod ?? null
goalOf(t)              = t?.value?.goal ?? null
hasActiveGoal(t)       = goalOf(t)?.type != null            // {} or {type:null} is OPEN
usesDayRkey(t)         = substrateOf(t) === 'number'
usesTidRkey(t)         = ['time', 'list', 'dataset', 'game'].includes(substrateOf(t))
isConnectable(t)       = substrateOf(t) === 'number'
isChallengeEligible(t) = ['number', 'time', 'list', 'dataset', 'game', 'project'].includes(substrateOf(t))
canAttachImages(t)     = ['list', 'dataset'].includes(substrateOf(t))
goalsForInput(s, i)    = GOALS_FOR_INPUT[s === 'project' ? 'project' : `${s}:${i}`] ?? ['none']
```

Project is neither day-rkey nor TID-rkey (it has no entries).

### 3.15 `spaces.js` constants (verbatim)

```js
export const SPACE_TYPES = { personal: `${NS}.personal`, group: `${NS}.group` }
export const PERSONAL_SKEY = 'self'
export const SPACE_COLLECTIONS = {
  [SPACE_TYPES.personal]: [number, time, list, dataset, game, project, entry, folder,
                           entryPart,    // a public form row's private part (D-26): personal only
                           folderPart],  // an area's private part (D-27): personal only
  [SPACE_TYPES.group]:    [challenge, challengeParticipant, number, time, list, dataset, game, project, entry, folder, comment],
}   // byte-identical to the lexicons' `collections` (validate-lexicons.js asserts it); the OAuth `space:` grant defaults to this set
spaceAcceptsCollection(spaceType, collection) = (SPACE_COLLECTIONS[spaceType] || []).includes(collection)
export const POLICY_TYPES = {      // every host knows these three; a group's host adds org.atgrp.policy
  personal: 'com.atproto.personalspace.policy',
  member:   'com.atproto.memberspace.policy',
  managed:  'com.atproto.managedspace.policy',
}
export const POLICY = {
  personal: () => ({ $type: POLICY_TYPES.personal }),
  member: ({ publicRead = false, publicWrite = false, allowedApps, publishPolicy = true, publishMembers = true } = {}) => ({
    $type: POLICY_TYPES.member, publicRead, publicWrite,
    ...(Array.isArray(allowedApps) && allowedApps.length ? { allowedApps } : {}),
    publishPolicy, publishMembers,
  }),
  managed: (managingApp, { publishPolicy = false } = {}) => ({ $type: POLICY_TYPES.managed, managingApp, publishPolicy }),
}
// What the host writes into the authority's own repo in the space when the policy says so; only that copy counts.
export const PUBLISHED = { policy: 'com.atproto.space.policy', member: 'com.atproto.memberspace.member' }
policyLabel(p): t = p?.$type || ''; personal → 'Only you'; member → p.publicRead ? 'Anyone' : 'Members only';
  managed → 'App-decided'; 'org.atgrp.policy' → p.publicRead ? 'Anyone' : 'By role'; else 'Unknown'
export const DESTINATION = { public: 'public', personal: 'personal', group: 'group' }
export const SPACE_COPY = {
  publicLabel:   'Public network',
  publicSub:     'Saved to your public repo. On the firehose, like a Bluesky post.',
  personalLabel: 'Private space',
  personalSub:   'Saved to a permissioned repo on your PDS. Off the firehose.',
  groupLabel:    'Group space',
  groupSub:      'Only members of the group can read it.',
  notEncrypted:  'A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it.',
  beta:          'Spaces are new across the Atmosphere and may still change.',
  unsupported:   'Your PDS doesn’t serve spaces yet. Everything still works on the public network; this turns on by itself once your host ships support.',
}
```

`notEncrypted` is D-8's sentence (decided 2026-10-20; 00 I-1): no em dash,
one U+2019 (right single quote, in `isn’t`); `unsupported` contains U+2019
too. All nine `SPACE_COPY` values were re-printed with node at `fe7dc45`
(#185): `alpha` is `beta` there, the other eight are unchanged since
`ddecb23`. The personal space takes `personal()`, a private group `member()`,
which publishes its policy and its members to whoever may read it: that is how
a member sees who else is in it (03 §2.8.2). Copy
them byte for byte; check-spaces asserts that no other copy it
collects rewords "not encryption".

`features.js`: `SHOW_PROFILE_BANNER = false` (banner hidden in view and editor;
the blob stays on the record and must be preserved).

### 3.16 `app.js` constants (verbatim)

```js
export const APP_NAME = 'Ethogram'
export const APP_SHORT_NAME = APP_NAME
export const APP_TAGLINE = 'Track anything in your life, alone or with friends.'
export const APP_DESCRIPTION = `${APP_TAGLINE} Your data lives in your own account.`
```

- `APP_NAME` is D-14's name, decided 2026-12-27 (00 I-2). It is the
  one name every web surface reads: the screens through
  `screens/auth/Brand.jsx` and `screens/auth/authWords.js` (re-exports),
  composed posts and link cards through `utils/shareText.js` (re-export;
  `utils/shareBoard.js` imports it from there), page titles
  (`hooks/useDocumentTitle.js`: `` `${words} · ${APP_NAME}` ``, the bare name
  with no `h1`), the sidebar (`app/Shell.jsx` passes it to
  `ui/shell/Sidebar.jsx`'s `appName`), the PWA manifest and `index.html`
  (`vite.config.js`), the OG card's wordmark (`api/og.js`) and the share page
  (`api/share.js`).
- `APP_SHORT_NAME` is the manifest's `short_name` (launchers cut it after
  about 12 characters); the same as the name while that fits.
- `APP_TAGLINE` is the default subtitle of a share with none of its own
  (`shareText.js` imports it as `TAGLINE`; `api/og.js`, `api/share.js`).
  `app.js`'s comment also names it as the landing's headline, but
  `screens/landing/Landing.jsx` writes those words in its JSX rather than
  importing the constant (11 quotes them there). `APP_DESCRIPTION` is the
  manifest's and `index.html`'s description.
- All four are plain ASCII (no curly quote, no dash). `APP_NAME` is 8 UTF-16
  units, `APP_TAGLINE` 51, `APP_DESCRIPTION` 88.

---

## 4. Swift mapping

### 4.1 Files (all under `ios/Packages/TrackerKit/Sources/TrackerKit/`)

| Path | Contents |
|---|---|
| `Model/JSON/JSONValue.swift` | `JSONValue`, `JSONObject`, accessors, `Codable`. |
| `Model/JSON/JSONCoding.swift` | `TrackerJSON.encoder` / `.decoder` (shared configuration), `encode(_:) -> Data` through `JSONByteWriter` and `decode(_:) -> JSONValue` through `OrderedJSON`. |
| `Model/JSON/JSONByteWriter.swift` | `JSONByteWriter.write(_:) -> [UInt8]`: the bytes of `OrderedJSON(value).stringify()`, with neither that ordered copy nor a string made on the way (§4.2). |
| `Model/JSON/OrderedJSON.swift` | `OrderedJSON` (`Member`, `ParseError`, `parse`, `init(_ JSONValue)`, `json`, `subscript(key:)`, `stringify(indent:)`): JSON with its key order, `JSON.parse` / `JSON.stringify` exactly (4.2). |
| `Model/Lens/JSONConvertible.swift` | `JSONConvertible`, conformances for `String`/`Int`/`Double`/`Bool`/`Array`/`JSONValue`, `LexEnum`. |
| `Model/Lens/LexiconObject.swift` | `LexiconObject`, `LexiconRecord`, `get`/`set`/`has`/`remove`, `merged(with:)`. |
| `Model/Lens/RecordPatch.swift` | `RecordPatch` (JS `fields` object with explicit removal). |
| `Model/RepoRecord.swift` | `RepoRecord` (00 §3.3; replaces `RecordRef<V>` and `TrackerRef`), the 19 `*Ref` typealiases, `JoinedPart`, `CodingUserInfoKey.trackerDid` (4.4). |
| `Model/Collections.swift` | `trackerNS`, `singletonRkey`, `TrackerCollection` (26 cases; `nsid`, `isSingleton`, `isSpaceOnly`, `substrate`, `appCollections`), `Substrate` extensions. |
| `Model/Enums.swift` | Every string enum (section 4.5; ten added at `ddecb23`, `MeasureUnit` among them; `GoalCountFrom` at `42a9fe7`). |
| `Model/Defs/Goal.swift` | `Goal`, `Checkpoint` (`#checkpoint`, `42a9fe7`), `ReachedMark` (`#reached`, web D-46), `Cadence`. |
| `Model/Defs/TrackerDefs.swift` | `TrackerSource`, `ShareConfig`, `Reminder`, `RatingDef`, `Preset`, `EntryConfig`, `EntryOption`, `RouteSettings` (`#routeSettings`, `ddecb23`), `PrecisionDef` (`#precision`, web D-54). |
| `Model/Defs/Connection.swift` | `ConnectionConfig`, `ConnectionFilter`. |
| `Model/Defs/SchemaDefs.swift` | `FieldDef` (+ `dimension`, `unitOverride`, `visibility`), `RollupDef` (+ `dimension`), `ScoringRule`. |
| `Model/Defs/Metric.swift` (new, `ddecb23`) | `MetricDef` (`#metric`). |
| `Model/Defs/Milestone.swift` | `Milestone`. |
| `Model/Defs/EntryDefs.swift` | `FieldValue`, `GameRound`, `EntryImage`, `BlobRef`, `RouteValue` (`#route`, `ddecb23`). |
| `Model/Defs/HealthLink.swift` | `HealthLink` (`TrackerValue.health`, the off-lexicon key, 00 C-8): written by K1.2 only as far as the lens needs; 20 owns and finishes it (`HealthCategoryMap`). |
| `Model/Records/TrackerValue.swift` | The one value type for all six tracker collections. |
| `Model/Records/EntryValue.swift` | `EntryValue` (+ `route`). |
| `Model/Records/PartRecords.swift` (new, `ddecb23`) | `EntryPartValue`, `FolderPartValue` (the two space-only records). |
| `Model/Records/SocialRecords.swift` | `FolderValue`, `ChallengeValue`, `ChallengeTemplate`, `ChallengeParticipantValue`, `CommentValue`, `FollowValue`, `LikeValue`, `BlockValue`. |
| `Model/Records/ReportRecords.swift` | `DashboardValue`, `DashboardWidgetValue`, `WidgetConfig`. |
| `Model/Records/Singletons.swift` | `PreferencesValue`, `BskyGraphChoice`, `QuickLogLayout`, `QuickLogItem`, `QuickLogTrackerItem`, `QuickLogFolderItem`, `ProgressValue`, `ReferralValue`, `ProfileValue`, `TimerValue`. |
| `Model/Records/Checkins.swift` | `CheckinsValue`, `CheckinDef`, `PauseStretch`, `CheckinSchedule`, `CheckinOccurrenceValue`. |
| `Model/Kinds.swift` | `kinds.js` constants and predicates. |
| `Model/Spaces.swift` | `SpaceType` (with `collections`, the JS `SPACE_COLLECTIONS`), `personalSkey` (`"self"`), `spaceAcceptsCollection`, `SpacePolicy`, `SpacePublished`, `policyLabel`, `SpaceCopy` (`TrackerDestination` is in `Enums.swift`). |
| `Model/Features.swift` | `FeatureFlags.showProfileBanner = false`, `FeatureFlags.healthCopying = true` (25's flag, the App Review fallback of 25 §10.2). |
| `Model/AppInfo.swift` | `AppInfo` (`app.js`, section 4.17): `name`, `shortName`, `tagline`, `description`. |
| `Model/RecordOrder.swift` | `byEntryTime`, `byOccurrence`, `byNewest`, `stableSorted(by:)`. |
| `Model/RecordBuilders.swift` | Pure halves of `trackerService.js` (record shapes, `stripLinkedDone`, `toggledMilestones`, `projectPercent`, tracker create/update merges). |
| `Util/Scale.swift` | `Scale.clamp` (three overloads), free `toStored`, `fromStored`. |
| `Util/Core/JSCoercion.swift` | `jsTruthy`, `jsNumber` (and `jsNumber(string:)`, the whole `StringToNumber` grammar), `jsString` (JS coercions for util ports; K1.2). |
| `Util/Core/JSNumber.swift` | `jsRound`, `jsNumberString`, `jsToFixed` (K1.1). |
| `Util/Core/JSText.swift` | 06's `JSText` (was `JSString.swift`): `clampCodePoints`, UTF-16 slicing, `utf8Equal`, `trim`, grapheme and byte clamps (K1.1). |
| `Util/Core/JSCollation.swift` | `jsLocaleCompare`: ICU root as Node's ICU 78.3 orders it, the tables generated by `ios/Tools/export-collation.mjs` (4.14; K1.1). |
| `Util/SHA256.swift` | Pure-Swift SHA-256. |
| `Util/Base32.swift` | RFC 4648 base32, lowercase, unpadded. |
| `Util/TID.swift` | `TID.encode`, `TID.from` (`tidFrom`, `ddecb23`), `TIDGenerator`, `generateTid()`, free `tidFrom(micros:clockId:)`. |
| `Util/RecordKeys.swift` | `deterministicEntryRkey`, `deterministicRkey`, `followRkey`/`likeRkey`/`blockRkey`/`participantRkey`, `occurrenceRkey`, `isValidCheckinId`. |
| `Util/AtURI.swift` | `buildAtUri`, `collectionOfPublicUri`. |
| `Util/SpaceURI.swift` | `SpaceURI` helpers and `ParsedSpaceURI` only. The leak helpers (`canReference`, `namesSpace`, `inferSpace`, `spaceOf`) are 02's `Store/Pure/LeakRule.swift` (C-28); `opKey` is 02's `OutboxOp.key`. |
| `Util/Core/JSDate.swift` | `LocalDay.string(from:cal:)`, `LocalDay.isValid`, `ISOTime.string(_:)`, `JSDate.parse(_:cal:)` (K1.1); `JSDate.parseMs`, `JSDate.Forms` and `ISOTime.string(ms:)` (K1.1's 2026-12-17 follow-up, C-115, C-116). No `ISOTime.now` (C-31: callers pass `now`). |

The network halves (`TrackerService`, the FIFO behind `mutateProject`) are
03's (C-29: `TrackerService(agent:ids:clock:)` over `RepoAgent`,
`ProjectWriteChain`), specified there from 4.15's pure halves.

Tests (Swift Testing, 00 §4.6): `Tests/TrackerKitTests/Model/{JSONValueTests,
OrderedJSONTests, LensRoundTripTests, LexiconFixtureTests, CollectionsTests,
KindsTests, SpacesTests, AppInfoTests, RecordOrderTests,
RecordBuilderTests}.swift` and `Tests/TrackerKitTests/Util/{ScaleTests,
SHA256Tests, Base32Tests, TIDTests, RecordKeyTests, SpaceURITests}.swift`,
`Util/Core/{JSCoercionTests, JSNumberTests, JSDateTests,
JSCollationTests}.swift`, with `Support/Lexicons.swift` (the C-51 reader) and
`Support/Fixtures.swift` (section 6 lists the vectors and the counts).

**00 governs paths and names.** 00 §4.1 is the canonical file list
(`Model/RepoRecord.swift` replaces `Model/Lens/RecordRef.swift`; the JS
helpers live in `Util/Core/`; the leak helpers in 02's
`Store/Pure/LeakRule.swift`, C-28), 00 §4.6 the test folders, and 00 §5's
renames apply to every name in this file (`Visibility` →
`TrackerVisibility`, `RepoClient` → `RepoAgent`, `opKey` →
`OutboxOp.key`, …). The `ddecb23` additions above are written in 00's
names; the two new files go to 00 §4.1 (Update log, "For 00 and the
README").

`Package.swift` is 00 §1.2's: `swift-tools-version: 6.4`,
`swiftLanguageModes: [.v6]`, platforms `.iOS(.v27)`, `.macOS(.v27)`, the
upcoming features `NonisolatedNonsendingByDefault`,
`InferIsolatedConformances`, `MemberImportVisibility` and `ExistentialAny`,
resources `.process("Resources")`, test resources `.copy("Fixtures")`, no
dependencies.

### 4.2 `JSONValue` (the storage of every record)

```swift
import Foundation

public typealias JSONObject = [String: JSONValue]

public enum JSONValue: Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int)          // every atproto number: an integer literal in Int range, or any other integral value up to 2^53
    case double(Double)    // the rest: non-integral, out of Int range, or integral past 2^53 when not written as an integer literal
    case string(String)
    case array([JSONValue])
    case object(JSONObject)
}

extension JSONValue: Codable {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let v = try? c.decode(Bool.self) { self = .bool(v); return }   // JSONDecoder never reads 0/1 as Bool
        if let v = try? c.decode(Int.self) {
            // JSONDecoder's Int truncates a fraction from 2^52 up (9007199254740993.5 → …993):
            // keep the Int only when the literal's exact value (its Decimal) is that integer.
            let exact = (try? c.decode(Decimal.self)).map { $0 == Decimal(v) } ?? true
            if exact { self = .int(v); return }
        }
        if let v = try? c.decode(Double.self) { self = JSONValue.safeInt(v).map(JSONValue.int) ?? .double(v); return }
        if let v = try? c.decode(String.self) { self = .string(v); return }
        if let v = try? c.decode([JSONValue].self) { self = .array(v); return }
        if let v = try? c.decode(JSONObject.self) { self = .object(v); return }
        throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not a JSON value")
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .int(let v): try c.encode(v)
        case .double(let v):          // JSON.stringify: a non-finite number is null; an integral one in Int range its integer
            if !v.isFinite { try c.encodeNil() }
            else if let i = JSONValue.exactInt(v) { try c.encode(i) }
            else { try c.encode(v) }
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
}

public extension JSONValue {
    var stringValue: String? { if case .string(let s) = self { s } else { nil } }
    var boolValue: Bool? { if case .bool(let b) = self { b } else { nil } }
    /// `.int`, or a `.double` that is integral and inside Int range. Never parses strings.
    var intValue: Int? {
        switch self {
        case .int(let i): i
        case .double(let d) where d.rounded(.towardZero) == d && abs(d) < 9.2e18: Int(d)
        default: nil
        }
    }
    var doubleValue: Double? { switch self { case .int(let i): Double(i); case .double(let d): d; default: nil } }
    var arrayValue: [JSONValue]? { if case .array(let a) = self { a } else { nil } }
    var objectValue: JSONObject? { if case .object(let o) = self { o } else { nil } }
    var isNull: Bool { self == .null }
}
```

`safeInt(d)` is `Int(d)` when `d` is integral and |d| ≤ 2^53 (where
`String(Int(d))` is the text JS prints); `exactInt(d)` the same for the whole
`Int` range (the writer only). Literals: `JSONValue` is **not**
`ExpressibleByNilLiteral` (write `.null`); a float literal is `.double` as
written (`1.0` is `.double(1.0)`, not equal to a decoded `.int(1)`); a
dictionary literal keeps a repeated key's last value. `intValue` takes a
`.double` that is integral with `abs < 9.2e18`.

`TrackerJSON.encoder`: `JSONEncoder` with `outputFormatting = [.withoutEscapingSlashes]`
(tests add `.sortedKeys`); JS `JSON.stringify` does not escape `/`. Key order
is irrelevant to the PDS: it stores a record as DAG-CBOR, whose map keys are
sorted canonically (length first, then bytewise), so the order a client
sends reaches neither a stored byte nor the record's CID (00 §3.1b names
the only outputs that keep the JS's order, C-33). A `1.0` read from foreign
data decodes as `.int(1)` and re-encodes as `1` (same atproto value). This is
the Codable path (the snapshot, 02). It spells some numbers as the JS does not
(`1e-07` for `1e-7`, `1e+20` for `100000000000000000000`: the same number), so
`TrackerJSON.encode(_:)` and `decode(_:)`, the request and response bodies
(03), go through `OrderedJSON` (`Model/JSON/OrderedJSON.swift`, 00 §3.1b):
`JSON.stringify` and `JSON.parse` byte for byte where Swift can hold the
value, keys in JS order (array-index keys ascending, then the rest in UTF-16
code-unit order for an unordered object), a repeated key's last value kept,
a leading byte-order mark skipped, nesting past 512 a `ParseError { offset,
message }`. Two deliberate differences, both where the JS would lose data: an
integer literal past 2^53 in `Int` range stays exact, and a lone surrogate
escape (`"\ud800"`), which a Swift `String` can't hold, reads as U+FFFD. One
difference drops what the JS keeps: a negative zero (`-0`, `-0.0`, `-0e5`)
reads as `.int(0)`, in the Codable decoder too, where `JSON.parse` keeps -0.
So a range goal's `min` and an entry's `value` of -0 reach 04's engine as
+0, where the JS's status keeps `min` and `current` at -0; the label is
`"0  (0–0.5)"` either way (04 §5.8). This is harmless: no stored record
holds a -0 (the data model's integers are CBOR integers, which have no -0,
and `encode` writes `.double(-0.0)` as `0`, as `JSON.stringify(-0)` does).
Were one read, a figure the JS prints through `toLocaleString` would
differ: `formatNum(-0)` is `"-0"` (04 §5.12), where Swift, holding +0,
prints `"0"`. `OrderedJSONTests.negativeZeroReadsAsZero` pins it (`-0`,
`-0.0` and `-0e5` through `TrackerJSON.decode` and `TrackerJSON.decoder`,
`{"min":-0}`, and `encode(.double(-0.0))` as `0`), and `JSONCoding.swift`'s
header names it. The Codable decoder differs from `decode` where no
Swift-written snapshot goes (a repeated key keeps its FIRST value; `1e400`
and a lone surrogate throw): `JSONCoding.swift`'s header lists it.

`encode(_:)` writes its bytes itself (`JSONByteWriter`), since this app's own
copy of an account is tens of thousands of small records written after every
change: a text with nothing to escape goes out as the bytes it is held in, and
the order worked out for one object's keys is tried on the next. They are the
bytes of `OrderedJSON(value).stringify()`, which the preview's snapshot, every
fixture and made-up values hold it to (`JSONByteWriterTests`), and the open
containers are kept in a list of its own, as there, so a deep value needs no
deep call stack.

**Never `JSONSerialization`** for record or body JSON. On Linux it drops a
raw U+FEFF at the start of a string (`"\u{FEFF}ab"` reads `"ab"`, a string
of U+FEFF alone reads `""`) and reads many doubles one ulp off
(`-4075157343910.6147`; 7,903 and 8,936 of 20,000 random doubles in this
pass's two samples, 47,347 of 108,986 17-digit values in 09's); `JSONDecoder`
and `OrderedJSON` read both exactly (checked on Swift 6.4.1, Linux).

`Util/Core/JSCoercion.swift` (00 §3.10; for ports of util code that call
`Number(x)`, `!!x`, `String(x)`, `x || fallback`):

```swift
/// JS truthiness of a record value: nil (undefined), .null, false, 0, NaN, "" are false; arrays/objects true.
public func jsTruthy(_ v: JSONValue?) -> Bool
/// JS Number(x): nil→NaN, .null→0, .bool→0/1, numbers as is, .string→jsNumber(string:),
/// [] → 0, [x] → Number(String(x)), else NaN.
public func jsNumber(_ v: JSONValue?) -> Double
/// JS StringToNumber: JSText.trim (JS white space and line terminators), then "" → 0;
/// unsigned 0x / 0o / 0b integers, either case, at least one digit (rounded half to even past 2^53);
/// a sign then "Infinity"; a StrDecimalLiteral (digits, ".5", "5.", an exponent) → its Double;
/// anything else NaN ("1_0", "-0x10", "0x1p3", "nan", "inf", "−5" with U+2212). Swift's Double(String)
/// takes hex floats, "nan" and "inf" and refuses "0b11", so it is only the last step.
public func jsNumber(string s: String) -> Double
/// JS String(x) on a record value (numbers through jsNumberString; arrays joined with ","; objects "[object Object]").
public func jsString(_ v: JSONValue?) -> String
```

09's C-182 rows are pinned by `JSCoercionTests` and match Node 22
(`"-Infinity"` → −∞ and `"+Infinity"` → ∞ among them). The probe also
checked four rows the suite doesn't hold: `" 5 "` → 5, `"91"` → 91,
`"0B11"` → 3, `"0O7"` → 7.

### 4.3 Lenses: typed, lenient views over the raw object

```swift
public protocol JSONConvertible: Sendable {
    init?(json: JSONValue)          // nil = absent or wrong type (never throws)
    var json: JSONValue { get }
}
extension String: JSONConvertible { /* .string only */ }
extension Int: JSONConvertible    { /* JSONValue.intValue */ }
extension Double: JSONConvertible { /* JSONValue.doubleValue */ }
extension Bool: JSONConvertible   { /* .bool only (no JS truthiness) */ }
extension JSONValue: JSONConvertible { /* identity */ }
extension Array: JSONConvertible where Element: JSONConvertible {
    // .array only; elements that fail to convert are dropped (writing the
    // array back through a typed setter therefore drops them, as the JS
    // normalizers do: e.g. members/vocabulary filter non-strings).
}

/// A string enum mirroring a lexicon enum/knownValues. Unknown raw values read as nil
/// through the typed getter, but stay in `raw` until a setter overwrites them.
public protocol LexEnum: RawRepresentable, CaseIterable, Hashable, Sendable, JSONConvertible where RawValue == String {}
public extension LexEnum {
    init?(json: JSONValue) { guard let s = json.stringValue else { return nil }; self.init(rawValue: s) }
    var json: JSONValue { .string(rawValue) }
}

public protocol LexiconObject: JSONConvertible, Codable, Hashable, Sendable {
    var raw: JSONObject { get set }
    init(raw: JSONObject)
}
public extension LexiconObject {
    init() { self.init(raw: [:]) }
    init?(json: JSONValue) { guard let o = json.objectValue else { return nil }; self.init(raw: o) }
    var json: JSONValue { .object(raw) }

    // Named read/write (not get/set) so accessor bodies stay unambiguous: `get { read("unit") }`.
    func read<T: JSONConvertible>(_ key: String, as _: T.Type = T.self) -> T? { raw[key].flatMap(T.init(json:)) }
    /// nil removes the key (JS `undefined` / `delete`). Never writes JSON null.
    mutating func write<T: JSONConvertible>(_ key: String, _ value: T?) {
        if let value { raw[key] = value.json } else { raw.removeValue(forKey: key) }
    }
    func has(_ key: String) -> Bool { raw[key] != nil }   // JS `x.key !== undefined`
    mutating func remove(_ key: String) { raw.removeValue(forKey: key) }
    /// JS `{ ...raw, ...patch }`: shallow; patch values replace whole, removals delete.
    func merged(with patch: RecordPatch) -> Self {
        var next = raw
        for (k, v) in patch.values { next[k] = v }
        for k in patch.removed { next.removeValue(forKey: k) }
        return Self(raw: next)
    }
}
// Each conforming struct writes its Codable as a pass-through of `raw`
// (explicit, so synthesis never kicks in):
//   public init(from d: any Decoder) throws { self.init(raw: try JSONObject(from: d)) }
//   public func encode(to e: any Encoder) throws { try raw.encode(to: e) }

/// A record lens with a fixed collection (all but TrackerValue).
public protocol LexiconRecord: LexiconObject {
    static var collection: TrackerCollection { get }
}
public extension LexiconRecord {
    /// Writers call this last, after every other mutation (JS stamps $type after the spread).
    mutating func stampType() { raw["$type"] = .string(Self.collection.nsid) }
}
```

Why this design (and not synthesized `Codable` structs):

- **Round-trip by construction.** The raw object is the storage, so a key the
  Swift model does not know, a value of an unknown enum case, a mistyped value
  (`"scale": "2"`), a nested unknown key (`goal.futureKey`, an extra key on a
  milestone) and an explicit `null` all survive any read-modify-write that does
  not set that key. This is the "keep the raw JSON alongside the typed view"
  strategy without two copies that can drift: the typed view is computed.
- **JS semantics for free.** `{ ...cur.value, ...fields }` is
  `merged(with:)`; `delete record.x` / `x: undefined` is `write(key, nil)`;
  `'prompt' in fields` is `patch.touches("prompt")`; `x?.y ?? null` is the
  optional getter.
- **Lenient reads never throw.** A wrongly typed field reads as nil, which is
  what the JS guards (`Array.isArray`, `typeof ... === 'string'`, `?.`) do.

Property pattern (one line each; required keys get a fallback where JS uses one):

```swift
public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
public var name: String  { get { read("name") ?? "" } set { write("name", newValue) } }
```

Rules for every lens below: Swift names equal JSON keys except
`description → descriptionText`, `entry` (number tracker config) →
`entryConfig`, `$type → lexType`, `presetId → legacyPresetId`. Datetimes are
`String?` (never `Date`): they are sorted as strings and must keep the bytes
another client wrote; parse on demand with `JSDate.parse`.

**Typed reads that must look at `raw`, not the typed getter** (JS semantics
depend on presence, not on a known value):

- `Goal.isActive` = `raw["type"] != nil && raw["type"] != .null` (JS
  `goal?.type != null`: an unknown type string still counts as active).
- `EntryValue.hasValueKey` = `raw["value"] != nil` (R15 tests).
- `Milestone.isLinked` = `jsTruthy(raw["trackerUri"])` (JS `if (m.trackerUri)`).
- `TrackerValue.isArchived` = `jsTruthy(raw["archivedAt"])`.
- `TrackerValue.effectiveScale` = `Scale.clamp(raw["scale"])` (JS
  `clampScale(v.scale)`: any non-number, including `"2"`, is 0).

`RecordPatch.swift`:

```swift
/// One change: set the key to a value (`.null` included), or remove it (JS `undefined` / `delete`).
public enum PatchValue: Sendable, Hashable { case set(JSONValue), remove }

/// The JS `fields` argument of update/create: 00 §3.4's shape, as built.
public struct RecordPatch: Sendable, Hashable, ExpressibleByDictionaryLiteral {
    public private(set) var changes: [String: PatchValue]
    public init()
    /// `values` set (`.null` kept), then every key in `removing` removed (a key in both is removed).
    /// `values` defaults to empty so `RecordPatch(removing: ["goal"])` reads as it says (00 §3.4 has no default).
    public init(_ values: JSONObject = [:], removing: Set<String> = [])
    public init(dictionaryLiteral elements: (String, PatchValue)...)   // a repeated key keeps the last
    public var values: JSONObject { get }        // the .set entries
    public var removed: Set<String> { get }      // the keys to remove
    public subscript(key: String) -> PatchValue? { get set }   // setting nil drops the key from the patch
    /// nil = remove the key (JS `{ key: undefined }`).
    public mutating func set<T: JSONConvertible>(_ key: String, _ value: T?)
    /// Explicit JSON, including `.null` (kept as null, unlike `set(_, nil)`); nil removes.
    public mutating func setJSON(_ key: String, _ value: JSONValue?)
    public mutating func remove(_ key: String)
    public func touches(_ key: String) -> Bool     // JS `key in fields`: a set or a removal
    public var isEmpty: Bool { get }
    /// JS `{ ...raw, ...fields }`, shallow: each set replaces its key whole, each removal deletes it.
    public func applied(to raw: JSONObject) -> JSONObject
}
```

`set`, `setJSON` and `remove` are `mutating`: build a patch in a `var`
(`var p = RecordPatch(); p.set("goal", nil as Goal?)`), never on the
temporary `RecordPatch()`.

### 4.4 Envelopes (the in-memory shapes of 1.4)

One envelope for every collection: 00 §3.3's `RepoRecord`, built by K1.2 in
`Model/RepoRecord.swift`. It replaced this section's earlier
`RecordRef<Value>` and `TrackerRef` structs; the `*Ref` names stay as
typealiases of it that say what a parameter expects.

```swift
public struct RepoRecord: Sendable, Hashable, Identifiable, Codable {
    public var uri: String            // ALWAYS set (JS optimistic entries omit it): buildAtUri or SpaceURI.buildRecord
    public var rkey: String
    public var cid: String?           // nil until a load replaces the optimistic copy
    public var collection: String     // NSID; a tracker's is its substrate collection
    public var space: String?         // bare space URI when the record lives in a permissioned repo
    public var value: JSONObject      // the raw record: the ONLY storage
    public var part: JoinedPart?      // only on a joined dataset row (below)
    public var id: String { uri }
    public init(uri: String, rkey: String, cid: String? = nil, collection: String, space: String? = nil,
                value: JSONObject, part: JoinedPart? = nil)
    /// The JS `persist()` shape of one slice (an entry or folder may have no collection, $type or uri).
    public init(persisted: JSONObject, defaultCollection: String, did: String?) throws
}
public extension CodingUserInfoKey {
    static let trackerDid: CodingUserInfoKey   // rawValue "app.ethogram.did"; a String DID
}
public extension RepoRecord {
    var substrate: Substrate? { get }                 // Substrate(collection:); nil for a non-tracker
    var trackerCollection: TrackerCollection? { get }
    var spaceURI: String? { get }                     // JS spaceOf(record): space || SpaceURI.spaceOf(uri) ("" = nil)
    func lens<V: LexiconObject>(_ type: V.Type = V.self) -> V
    mutating func modify<V: LexiconObject, R>(_ type: V.Type, _ body: (inout V) throws -> R) rethrows -> R
    // 20 named lenses (get/set over `value`): tracker, entry, folder, challenge, participant, comment,
    // follow, like, block, dashboard, widget, occurrence, checkins, preferences, progress, referral,
    // profile, timer, entryPart, folderPart. Use the one matching `collection`.
}
// 19 aliases, all = RepoRecord: TrackerRef, EntryRef, FolderRef, ChallengeRef, ParticipantRef, FollowRef,
// LikeRef, BlockRef, DashboardRef, WidgetRef, OccurrenceRef, CheckinsRef, PreferencesRef, ProgressRef,
// ReferralRef, ProfileRef, TimerRef, EntryPartRef, FolderPartRef.
```

Snapshot JSON (store persistence, 02 §3.6) uses the JS keys: `uri`, `cid`
(omitted when nil), `rkey`, `collection`, `space` (omitted when nil),
`value`, `part` (omitted when nil), and a tracker also writes `substrate`
(the JS shape). Decoding (`init(from:)` and `init(persisted:…)`, one path)
is lenient where the JS snapshot is loose, and decides what the JS leaves
open:

- the collection is `collection`, else a valid `substrate`, else a valid
  legacy `kind`, else `value["$type"]`, else the URI's (a space URI's parsed
  collection; a public URI's through `collectionOfPublicUri`, the strict
  `^at://[^/]+/([^/]+)/[^/]+$` over the UTF-8 bytes), else (the persisted
  init only) `defaultCollection`; it throws only when every step fails;
- a missing `uri` (a JS optimistic entry) is rebuilt from the account's DID
  (`decoder.userInfo[.trackerDid]`, or the persisted init's `did`):
  `SpaceURI.buildRecord` when `space` is set, else `buildAtUri`; with no DID
  or no `rkey` it throws;
- a missing `rkey` is the URI's (`SpaceURI.rkeyOf`);
- a missing or null `value` is `{}`, any other non-object throws; a `cid` or
  `space` that isn't a string is nil; a `part` that isn't an object is nil.

The DID the decoder is given is the account whose snapshot it reads. With
several accounts on one device (P9.1; 03 §2.2a: a token per DID, the switch
an in-process store swap, not a reload) the store that swaps reads the new
account's snapshot with that account's DID, never the one it is leaving; no
record, lens or key in this file depends on which account is signed in.

`RunningClock` (`{ trackerUri, startedAt, category?, note? }`, the store's
running-clock UI shape, not the record) is 02's, `Store/Core/StoreTypes.swift`
(00 §4.1).

**The joined part** (`ddecb23`; built in `Model/RepoRecord.swift`). Three
additions to the envelope, all additive: the `entryPart` and `folderPart`
lenses, their `*Ref` aliases, and `part`:

```swift
/// The private part joined into one of the owner's dataset rows: the JS `row.part`
/// (1.4; built by 08 `fieldPrivacy.joinPart`, undone by `fieldPrivacy.publicValueOf` / `unjoinRow`).
/// Flat, not a nested `RepoRecord`: a struct cannot store an optional of itself.
public struct JoinedPart: Sendable, Hashable, Codable {
    public var uri: String                 // the part's space-record URI
    public var cid: String?
    public var rkey: String                // = the entry's rkey
    public var space: String?              // the personal space URI (always set by the store)
    public var value: JSONObject           // the app.ethogram.entryPart record
    public var entryFields: [JSONValue]?   // the public entry's own `fields` as stored; nil = it had no `fields` key
    public var lens: EntryPartValue { EntryPartValue(raw: value) }
    public var record: RepoRecord { get }  // RepoRecord(uri:rkey:cid:collection: entryPart nsid, space:value:)
    public init(uri: String, rkey: String, cid: String? = nil, space: String?, value: JSONObject, entryFields: [JSONValue]?)
}
```

Decoding a `JoinedPart` rebuilds a missing `uri` (a JS optimistic part) in
the personal space as `RepoRecord` does, and reads a missing `rkey` from the
URI.

- `part` rides the snapshot, as the JS snapshot keeps joined rows
  (`persist()` writes `entriesByTracker` as held), so 00 §3.3's
  `init(persisted:defaultCollection:did:)` reads `persisted["part"]` too
  (an object decodes as `JoinedPart`; null, missing or a non-object is
  nil). Decoding accepts the JS shape of 1.4 exactly: `cid` and
  `entryFields` null or missing read as nil;
  an encode omits a nil `cid` (as `RepoRecord.cid`) and writes a nil
  `entryFields` as JSON `null`, because 08's `publicValueOf` must tell "the
  entry had no `fields` key" (null) from a missing part.
- A joined row's `value` is the merged value (public and private fields
  together): never send it to the PDS. Every writer that puts a row back
  starts from 08 `publicValueOf(row)` (02).
- The `entryParts` and `folderParts` slices hold plain `RepoRecord`s with
  `collection` = the part's NSID and `space` = the personal space URI.

### 4.5 Enums (raw values are the wire strings)

```swift
public enum Substrate: String, LexEnum { case number, time, list, dataset, game, project }   // order = SUBSTRATE_ORDER
public enum InputMethod: String, LexEnum {
    case toggle, counter, value, rating, timer      // number (timer: retired, still legal)
    case clock                                      // time
    case note, composer, choice                     // list
    case form                                       // dataset
    case scorecard                                  // game
}
public enum TrackerVisibility: String, LexEnum { case `public`, unlisted }
public enum Engagement: String, LexEnum { case everyone, followers, following, mutuals, nobody }
public enum GoalType: String, LexEnum { case streak, reach, range, limit }          // wire; "none" is absence
public enum GoalChoice: String, CaseIterable, Sendable { case none, streak, reach, range, limit }   // GOAL_TYPES (UI)
public enum GoalBasis: String, LexEnum { case value, count, field, rollup }
public enum GoalAggregation: String, LexEnum { case latest, sum, mean }
public enum ReachAggChoice: String, CaseIterable, Sendable { case latest, sum, mean, count }        // REACH_AGG_FOR_INPUT tokens
public enum GoalDirection: String, LexEnum { case increase, decrease }
public enum GoalPeriod: String, LexEnum { case day, week, month, rolling }
public enum GoalScope: String, LexEnum { case current, overall }
public enum GoalCountFrom: String, LexEnum { case all, start }      // #goal.countFrom (P9.3; knownValues, open: absent or unknown = all)
public enum ReachedKind: String, LexEnum { case goal, checkpoint, project }      // #reached.kind (web D-46; knownValues, open)
public enum TilePicture: String, LexEnum { case progress, week, calendar, year, figure }  // a tracker's `tile` (web D-58; knownValues, open)
public enum ChallengeWinBy: String, LexEnum { case run, periods }                // a challenge's `winBy` (web D-67; knownValues, open: absent = run)
public enum CadenceFrequency: String, LexEnum { case daily, weekly, monthly, yearly }
public enum PresetOp: String, LexEnum { case set, add }
public enum EntryControlMethod: String, LexEnum { case manual, slider, dropdown, cycle }
public enum ConnectionMetric: String, LexEnum { case count, distinct, sum }
public enum ConnectionFilterOp: String, LexEnum { case eq, neq, contains, exists, absent }
public enum FieldType: String, LexEnum { case number, text, choice, rating, duration, toggle }
public enum GameFormat: String, LexEnum { case solo, versus }
public enum GameEntryMode: String, LexEnum { case generic, cricket }
public enum GameResultMode: String, LexEnum { case derived, manual, none }
public enum ScoringAggregation: String, LexEnum { case sum, last, count, mean }
public enum ScoringDirection: String, LexEnum { case high, low }
public enum GameResult: String, LexEnum { case win, loss, draw }
public enum JoinedVia: String, LexEnum { case clone, bind }
public enum WidgetType: String, LexEnum { case heatmap, line, area, bar, stat, distribution }  // distribution: off-lexicon
public enum WidgetPeriod: String, LexEnum { case day, week, month, year }
public enum WidgetAggregation: String, LexEnum { case sum, mean, max, min, last, count }
public enum WidgetStat: String, LexEnum { case total, average, current, streak, best, days, rate }
public enum WidgetSourceBasis: String, LexEnum { case count, field, rollup }                  // off-lexicon config.basis
public enum Hand: String, LexEnum { case right, left }
public enum ThemePreference: String, LexEnum { case system, light, dark }
public enum PaletteScheme: String, LexEnum {                                                  // not "ColorScheme" (SwiftUI clash)
    case sky, indigo, violet, ocean, emerald, rose, amber, slate, sunset, nebula, aurora, gold
}
public enum UIStyle: String, LexEnum { case `default`, anisota }
public enum NavTab: String, LexEnum { case trackers, feed, insights, challenges, profile }
public enum QuickLogSize: String, LexEnum { case full, square }
public enum ScheduleKind: String, LexEnum { case anytime, times, random, count }              // knownValues (open)
public enum SchedulePeriod: String, LexEnum { case day, week }                                // knownValues (open)
public enum ShareTrigger: String, LexEnum { case cadence, goal, record, streak }               // off-lexicon share.trigger
public enum TrackerDestination: String, CaseIterable, Sendable, Codable { case `public`, personal, group }   // Codable: 00 §3.14

// Since ddecb23 (Phase 8). Every one is a lexicon knownValues list (open): unknown strings stay in raw.
public enum MeasureDimension: String, LexEnum {               // number.dimension, dataset/challenge #field.dimension,
    case distance, elevation, length, mass, volume, temperature, speed   // #rollup.dimension, #template.dimension
}                                                              // not "Dimension" (Foundation)
public enum UnitSystem: String, LexEnum { case metric, imperial }                   // preferences.units
public enum TimeFormat: String, LexEnum { case twelveHour = "12h", twentyFourHour = "24h" }   // `timeFormat`, preferences and privateSettings (web D-64; knownValues, open)
public enum FieldVisibility: String, LexEnum { case `public`, unlisted, `private` }  // dataset #field.visibility
public enum RouteVisibility: String, LexEnum { case `public`, `private` }           // #routeSettings.visibility
public enum FormEntryMode: String, LexEnum { case generic, workout }                // dataset entryMode, #template.entryMode
public enum SportID: String, LexEnum { case run, ride, swim, walk, hike, row }      // dataset sport, #template.sport (not "Sport": 09's model)
public enum MetricBasis: String, LexEnum { case value, field, rollup, count, ratio }        // #metric.basis
public enum MetricAggregation: String, LexEnum { case sum, mean, max, min, latest, count } // #metric.aggregation
public enum MetricPeriod: String, LexEnum { case day, week, month, year, all }             // #metric.period (not "Period": 22)
/// unitOverride's knownValues (number, dataset and challenge #field), in order; 07's UNITS keys.
/// Case names are 07's (C-157); ° is U+00B0. The lenses still type `unitOverride` as `String?`
/// (an unknown pin must survive; read it typed with `MeasureUnit(rawValue:)`). Not "Unit" (Foundation).
public enum MeasureUnit: String, LexEnum {
    case km, m, cm, mm, mi, yd, ft
    case inch = "in"
    case kg, g, lb, oz, ml
    case litre = "L"
    case flOz = "fl oz"
    case celsius = "°C", fahrenheit = "°F"
    case kmh = "km/h", mph
}
// MeasureDimension, UnitSystem and MeasureUnit are declared here once, cases and raw values only;
// 07 adds their members (words, label, base, scale, pickerOrder, factor, ...) in extensions in
// Util/Measure/Units.swift, never a second declaration (07's C-157).
```

The order of each new enum's `allCases` is its lexicon's `knownValues`
order (6.14 asserts it). Three wire facts the typed getters hide, so keep the
raw getters of 4.6 and 4.7 beside them:

- `entryMode` is one key with two lists: a game's closed `enum`
  [generic, cricket] (`GameEntryMode`) and a dataset's `knownValues`
  [generic, workout] (`FormEntryMode`). A tracker lens reads it through the
  getter of its substrate (4.7); never decode one substrate's key with the
  other's enum.
- An absent `visibility` on a `#field` is public, and so is an unknown
  string (08 `fieldPrivacy.ownFieldVisibility`); an absent `routes` is off.
  Neither is ever written as a default (3.8).
- `TrackerVisibility` stays two cases. "A private space" is a destination
  (`TrackerDestination`), not a visibility value, and `FieldVisibility.private`
  is a column's, never a tracker's or an entry's.

Closed enums are safe here because unknown wire values are never lost (they
stay in `raw`); the typed getter just returns nil for them, which matches how
the JS treats an unrecognized string in every switch it has.

Two enums have a case named `none` (`GameResultMode.none`, `GoalChoice.none`).
Comparing an *optional* of them with `.none` silently means `Optional.none`
(the compiler only warns): `tracker.value.resultMode == .none` is true for an
absent key, not for `"none"`. Always compare the non-optional
`effectiveResultMode`, or spell `GameResultMode.none`; treat that warning as an
error in the package (`-warnings-as-errors` is not needed, a lint grep is).
The grep is `[!=]= \.none|case \.none?` over code, not comments; at K1.2 its
one hit is the comment in `Enums.swift` that states this rule. No script ran
it at K1.2. C-117: 01 owns it inside TrackerKit as a test (a
`SourceLintTests` suite reading `Sources/` through the C-51 walk-up from
`#filePath`, gated `.enabled(if: insideRepo)` like `LexiconFixtureTests`,
failing on a hit outside a `//` comment), and 23 runs the same grep over the
app targets in its CI step.

### 4.6 Shared def lenses

All are `public struct X: LexiconObject { public var raw: JSONObject; public init(raw:) }`
plus the explicit Codable pass-through, plus these properties (JSON key = name
unless noted; all optional unless a fallback is shown).

```swift
struct Goal {           // #goal
    type: GoalType?; basis: GoalBasis?; key: String?; aggregation: GoalAggregation?
    direction: GoalDirection?; targetValue: Int?; min: Int?; max: Int?; deadline: String?
    startDate: String?; countFrom: GoalCountFrom?; checkpoints: [Checkpoint]?   // P9.2, P9.3 (D-30); none on a challenge's goal
    cadence: Cadence?; startValue: Int?; period: GoalPeriod?; rollingWindowDays: Int?; scope: GoalScope?
    var typeRaw: String? { read("type") }                       // keep unknown type strings visible
    var countFromRaw: String? { read("countFrom") }             // keep an unknown countFrom visible (JS counts from the start only on "start")
    var isActive: Bool                                          // raw-based, see 4.3
    var effectiveBasis: GoalBasis { basis ?? .value }
    var effectiveStartValue: Int { startValue ?? 0 }
}
struct Checkpoint {     // #checkpoint (P9.2), Model/Defs/Goal.swift
    value: Int?             // required, no fallback: which ones count is goalPace.checkpointsOf's (a finite Number(c.value)), from raw
    date: String?           // a datetime; the app writes its noon UTC (04 Dates.dayStamp)
    name: String?           // string(300/60)
}
struct ReachedMark {    // #reached (web D-46), Model/Defs/Goal.swift
    kind: ReachedKind?; at: String?                                 // both required, no fallback: an unknown kind counts nowhere
    var kindRaw: String? { read("kind") }
    value: Int?; startDate: String?; name: String?
}
struct Cadence {        // #cadence
    frequency: CadenceFrequency?; timesPerPeriod: Int?; rate: Int?
    var effectiveTimesPerPeriod: Int { timesPerPeriod ?? 1 }
}
struct TrackerSource { uri: String?; did: String?; handle: String? }
struct ShareConfig {    // #share (+ off-lexicon trigger)
    enabled: Bool?; every: Int?; includeStreak: Bool?; message: String?; trigger: ShareTrigger?
    var effectiveEnabled: Bool { jsTruthy(raw["enabled"]) }                 // JS `if (share.enabled)`
    var effectiveEvery: Int { every ?? 1 }
    var effectiveIncludeStreak: Bool { raw["includeStreak"] != .bool(false) }   // JS `!== false`
    var effectiveTrigger: ShareTrigger { trigger ?? .cadence }
}
struct Reminder { time: String?; daysOfWeek: [Int]?; enabled: Bool? }   // daysOfWeek 0 = Sunday
struct RatingDef { min: Int?; max: Int?; labels: [String]? }
struct Preset { id: String?; label: String?; value: Int?; op: PresetOp?; note: String? }
struct EntryConfig { method: EntryControlMethod?; min: Int?; max: Int?; step: Int?; options: [EntryOption]? }   // key "entry"
struct EntryOption { label: String?; value: Int? }
struct ConnectionConfig {
    collection: String?; metric: ConnectionMetric?; field: String?; dateField: String?
    filters: [ConnectionFilter]?; connectedAt: String?; backfilledAt: String?
    var effectiveMetric: ConnectionMetric { metric ?? .count }
    var effectiveDateField: String          // JS `dateField || 'createdAt'`: "" reads createdAt too
}
struct ConnectionFilter { path: String?; op: ConnectionFilterOp?; equals: String?
    var effectiveOp: ConnectionFilterOp { op ?? .eq } }
struct FieldDef {       // #field (dataset fields, game roundFields, challenge #template.fields: one lens, 2.2)
    key: String?; label: String?; type: FieldType?; unit: String?; scale: Int?
    dimension: MeasureDimension?; unitOverride: String?          // ddecb23: dataset and challenge copies
    precision: PrecisionDef?                                     // web D-54: dataset copy only
    min: Int?; max: Int?; labels: [String]?; vocabulary: [String]?; required: Bool?
    visibility: FieldVisibility?                                 // ddecb23: dataset copy only
    var dimensionRaw: String? { read("dimension") }
    var visibilityRaw: String? { read("visibility") }
    var effectiveType: FieldType { type ?? .number }           // JS `f.type || 'number'`
    var ownVisibility: FieldVisibility { visibility ?? .public } // 08 fieldPrivacy.ownFieldVisibility: absent or unknown = public
}
struct RollupDef {      // #rollup
    key: String?; label: String?; expr: String?; unit: String?; scale: Int?
    dimension: MeasureDimension?                                 // ddecb23: dataset and challenge copies
    var dimensionRaw: String? { read("dimension") }
}
struct MetricDef {      // #metric (number, time, dataset; byte-identical), Model/Defs/Metric.swift
    key: String?; label: String?
    basis: MetricBasis?; field: String?; over: String?; choice: String?
    aggregation: MetricAggregation?; period: MetricPeriod?
    goal: Goal?             // a #goal; the app writes only type "reach", targetValue, direction (2.2)
    var basisRaw: String? { read("basis") }
    var aggregationRaw: String? { read("aggregation") }
    var periodRaw: String? { read("period") }
    // no read defaults here: what a missing or unknown basis, aggregation or period means is 07's
    // (07 trackerMetrics.js: such a metric is broken, computes nothing, and a save keeps it)
}
struct RouteSettings {  // #routeSettings (dataset `routes`), Model/Defs/TrackerDefs.swift
    visibility: RouteVisibility?
    var visibilityRaw: String? { read("visibility") }
    // the app writes exactly { visibility }; an absent `routes` key is off (09 workout.cleanRoutes)
}
struct RouteValue {     // #route (entry `route`, entryPart `route`), Model/Defs/EntryDefs.swift
    polyline: String?       // Google encoded polyline, precision 5 (09 route.js decodes it)
    trimmed: Int?           // metres cut from each end; 500 on a public route, absent on a private one
    // not "Route": 23's navigation enum. 09 route.isRouteShape decides what a writer accepts.
}
struct ScoringRule { key: String?; aggregation: ScoringAggregation?; direction: ScoringDirection?
    var effectiveAggregation: ScoringAggregation { aggregation ?? .sum }
    var effectiveDirection: ScoringDirection { direction ?? .high } }
struct Milestone {      // #milestone
    id: String?; title: String?; done: Bool?; trackerUri: String?; weight: Int?
    dueDate: String?; doneAt: String?; order: Int?
    var isLinked: Bool                                          // raw-based, see 4.3
}
struct FieldValue { key: String (fallback ""); value: Int?; text: String?; choice: String? }
struct GameRound { index: Int?; fields: [FieldValue]?; oppFields: [FieldValue]? }
struct EntryImage { image: BlobRef?; alt: String? }
struct BlobRef {        // {"$type":"blob","ref":{"$link":cid},"mimeType":..,"size":..}
    lexType: String?; mimeType: String?; size: Int?
    var cid: String? {  // utils/images.js#imageCid: ref as string, else ref.$link
        if let s = raw["ref"]?.stringValue { return s }
        return raw["ref"]?.objectValue?["$link"]?.stringValue
    }
}
```

### 4.7 Record lenses

```swift
public struct TrackerValue: LexiconObject {      // number, time, list, dataset, game, project (superset; see why below)
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }
    // shared
    public var lexType: String?            { get { read("$type") }        set { write("$type", newValue) } }
    public var name: String                { get { read("name") ?? "" }   set { write("name", newValue) } }
    public var descriptionText: String?    { get { read("description") }  set { write("description", newValue) } }
    public var prompt: String?             { get { read("prompt") }       set { write("prompt", newValue) } }
    public var inputMethod: InputMethod?   { get { read("inputMethod") }  set { write("inputMethod", newValue) } }
    public var color: String?              { get { read("color") }        set { write("color", newValue) } }
    public var icon: String?               { get { read("icon") }         set { write("icon", newValue) } }
    public var goal: Goal?                 { get { read("goal") }         set { write("goal", newValue) } }
    public var health: HealthLink?         { get { read("health") }       set { write("health", newValue) } }   // off-lexicon (00 C-8); `HealthLink` (with `directionRaw`, `aggregationRaw`) is 20's, Model/Defs/HealthLink.swift
    public var reached: [ReachedMark]?     { get { read("reached") }      set { write("reached", newValue) } }   // web D-46
    public var tile: TilePicture?          { get { read("tile") }         set { write("tile", newValue) } }      // web D-58
    public var source: TrackerSource?      { get { read("source") }       set { write("source", newValue) } }
    public var share: ShareConfig?         { get { read("share") }        set { write("share", newValue) } }
    public var engagement: Engagement?     { get { read("engagement") }   set { write("engagement", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var archivedAt: String?         { get { read("archivedAt") }   set { write("archivedAt", newValue) } }
    public var createdAt: String?          { get { read("createdAt") }    set { write("createdAt", newValue) } }
    public var updatedAt: String?          { get { read("updatedAt") }    set { write("updatedAt", newValue) } }
    public var reminders: [Reminder]?      { get { read("reminders") }    set { write("reminders", newValue) } }   // number, time, game
    // number
    public var unit: String?               { get { read("unit") }         set { write("unit", newValue) } }
    public var scale: Int?                 { get { read("scale") }        set { write("scale", newValue) } }
    public var rating: RatingDef?          { get { read("rating") }       set { write("rating", newValue) } }
    public var presets: [Preset]?          { get { read("presets") }      set { write("presets", newValue) } }
    public var entryConfig: EntryConfig?   { get { read("entry") }        set { write("entry", newValue) } }
    public var connection: ConnectionConfig? { get { read("connection") } set { write("connection", newValue) } }
    public var dimension: MeasureDimension? { get { read("dimension") } set { write("dimension", newValue) } }   // ddecb23
    public var dimensionRaw: String?       { read("dimension") }
    public var unitOverride: String?       { get { read("unitOverride") } set { write("unitOverride", newValue) } }  // ddecb23; display only, owner's pin
    public var precision: PrecisionDef?    { get { read("precision") }    set { write("precision", newValue) } }      // web D-54
    // number, time, dataset (ddecb23)
    public var metrics: [MetricDef]?       { get { read("metrics") }      set { write("metrics", newValue) } }      // at most 8
    // time
    public var categories: [String]?       { get { read("categories") }   set { write("categories", newValue) } }
    // list
    public var vocabulary: [String]?       { get { read("vocabulary") }   set { write("vocabulary", newValue) } }
    // dataset (rollups also game)
    public var fields: [FieldDef]?         { get { read("fields") }       set { write("fields", newValue) } }
    public var rollups: [RollupDef]?       { get { read("rollups") }      set { write("rollups", newValue) } }
    // dataset only (ddecb23). `entryMode` is one key with two lists: formEntryMode is the dataset's
    // reading of it, entryMode (below) the game's. Both read and write the same raw key.
    public var formEntryMode: FormEntryMode? { get { read("entryMode") } set { write("entryMode", newValue) } }
    public var entryModeRaw: String?       { read("entryMode") }
    public var sport: SportID?             { get { read("sport") }        set { write("sport", newValue) } }
    public var sportRaw: String?           { read("sport") }
    public var routes: RouteSettings?      { get { read("routes") }       set { write("routes", newValue) } }
    // game
    public var format: GameFormat?         { get { read("format") }       set { write("format", newValue) } }
    public var entryMode: GameEntryMode?   { get { read("entryMode") }    set { write("entryMode", newValue) } }
    public var roundFields: [FieldDef]?    { get { read("roundFields") }  set { write("roundFields", newValue) } }
    public var scoring: ScoringRule?       { get { read("scoring") }      set { write("scoring", newValue) } }
    public var resultMode: GameResultMode? { get { read("resultMode") }   set { write("resultMode", newValue) } }
    // project
    public var milestones: [Milestone]?    { get { read("milestones") }   set { write("milestones", newValue) } }
    public var startDate: String?          { get { read("startDate") }    set { write("startDate", newValue) } }
    public var targetDate: String?         { get { read("targetDate") }   set { write("targetDate", newValue) } }

    // read-side defaults (never written)
    public var effectiveVisibility: TrackerVisibility { visibility ?? .unlisted }
    public var effectiveEngagement: Engagement { engagement ?? .everyone }
    public var effectiveScale: Int { Scale.clamp(raw["scale"]) }
    public var effectiveFormat: GameFormat { format ?? .versus }
    public var effectiveEntryMode: GameEntryMode { entryMode ?? .generic }                // a game's
    public var effectiveFormEntryMode: FormEntryMode { formEntryMode ?? .generic }        // a dataset's; unknown reads generic
    // "is this a workout" is 09's (`workout.isWorkout` reads the row's substrate as well), never a lens property
    public var effectiveResultMode: GameResultMode { resultMode ?? (format == .solo ? .none : .derived) }
    public var isArchived: Bool { jsTruthy(raw["archivedAt"]) }
    public func effectiveInputMethod(_ s: Substrate) -> InputMethod? { inputMethod ?? s.lexiconDefaultInputMethod }
    /// Raw milestones array (for chokepoints that must pass non-object elements through untouched).
    public var milestonesRaw: [JSONValue]? { raw["milestones"]?.arrayValue }
    public mutating func stampType(_ substrate: Substrate) { raw["$type"] = .string(substrate.collection.nsid) }
}
```

Why one superset type for six collections: the store keeps all trackers in one
array, every util (`goals.js`, `analytics.js`, `quicklog.js`, `challenge.js`)
reads `tracker.value.x` regardless of substrate, and the web writes keys a
substrate's lexicon does not declare (`share` on number/list/dataset).
`Kinds.allowedKeys[substrate]` (below) documents which keys each lexicon declares;
writers may consult it, readers never filter by it.

```swift
public extension Kinds {
    /// Keys each tracker lexicon declares (plus `$type`). Informational / for tests; never used to strip.
    static let allowedKeys: [Substrate: Set<String>] = [
      .number:  shared.union(["inputMethod", "unit", "scale", "dimension", "unitOverride", "precision", "rating", "presets",
                              "entry", "reminders", "goal", "metrics", "connection"]),
      .time:    shared.union(["inputMethod", "categories", "goal", "metrics", "reminders", "share"]),
      .list:    shared.union(["inputMethod", "vocabulary", "goal"]),
      .dataset: shared.union(["inputMethod", "entryMode", "sport", "routes", "fields", "rollups", "goal", "metrics"]),
      .game:    shared.union(["inputMethod", "format", "entryMode", "roundFields", "scoring", "resultMode", "rollups", "goal", "reminders", "share"]),
      .project: shared.union(["milestones", "startDate", "targetDate", "share"]),
    ]
    private static let shared: Set<String> = ["$type", "name", "description", "prompt", "color", "icon", "tile", "reached", "source",
                                              "engagement", "visibility", "archivedAt", "createdAt", "updatedAt"]
}
```

```swift
public struct EntryValue: LexiconRecord {        // collection .entry
    tracker: String?; trackerKind: Substrate?; date: String?; value: Int?
    choice: String?; startedAt: String?; endedAt: String?
    fields: [FieldValue]?; rounds: [GameRound]?; opponent: String?; result: GameResult?
    route: RouteValue?                                          // ddecb23: an imported workout's public route
    title: String?; note: String?; images: [EntryImage]?
    visibility: TrackerVisibility?; auto: Bool?; backfill: Bool?; createdAt: String?
    var hasValueKey: Bool { raw["value"] != nil }              // true for "value": null too (the key is there)
    var hasFieldsKey: Bool { raw["fields"] != nil }            // a store-written row always has it, `[]` when every value is private
    var substrateOrNumber: Substrate { trackerKind ?? .number }      // utils/feedItem.js fallback
    var effectiveVisibility: TrackerVisibility { visibility ?? .unlisted }
}
public struct FolderValue: LexiconRecord {       // .folder (an area in the UI, D-27; members: public URIs only, 3.4)
    name: String (""); descriptionText: String? ("description"); members: [String]?
    color: String?; icon: String?; visibility: TrackerVisibility?; archivedAt: String?; createdAt: String?; updatedAt: String?
}
// Model/Records/PartRecords.swift (ddecb23). Both live only in the personal space (TrackerCollection.isSpaceOnly);
// each names its public record, never the reverse (3.4). Writers: 08's partFor / folderPartFor through 02.
public struct EntryPartValue: LexiconRecord {    // .entryPart, rkey = its entry's rkey
    entry: String?                  // the public entry's at:// URI
    tracker: String?                // the public tracker's at:// URI
    fields: [FieldValue]?           // the row's private values; `[]` when the part holds only a route
    route: RouteValue?              // a workout's private route, whole (no `trimmed`)
    createdAt: String?; updatedAt: String?
}
public struct FolderPartValue: LexiconRecord {   // .folderPart, rkey = its folder's rkey
    folder: String?                 // the public folder's at:// URI
    members: [String]?              // the area's WHOLE ordered member list, public and personal-space URIs
    createdAt: String?; updatedAt: String?
}
public struct ChallengeValue: LexiconRecord {    // .challenge
    name: String (""); descriptionText: String?; substrate: Substrate?; goal: Goal?; template: ChallengeTemplate?
    startDate: String?; endDate: String?; allowlist: [String]?; icon: String?; visibility: TrackerVisibility?
    createdAt: String?; updatedAt: String?
    winBy: ChallengeWinBy?                                // web D-67
    var effectiveVisibility: TrackerVisibility { visibility ?? .public }
}
public struct ChallengeTemplate: LexiconObject { // #template (+ off-lexicon icon)
    inputMethod: InputMethod?
    entryMode: FormEntryMode?; sport: SportID?            // ddecb23: a workout's template only (never a game's mode)
    unit: String?; scale: Int?; dimension: MeasureDimension?   // ddecb23: dimension
    rating: RatingDef?; vocabulary: [String]?
    categories: [String]?; fields: [FieldDef]?; rollups: [RollupDef]?; milestones: [Milestone]?; icon: String?
    var entryModeRaw: String? { read("entryMode") }
    var sportRaw: String? { read("sport") }
    var dimensionRaw: String? { read("dimension") }
    var effectiveEntryMode: FormEntryMode { entryMode ?? .generic }
    /// challenge.js TEMPLATE_KEYS (ddecb23), in order. A workout's template also carries entryMode
    /// and sport right after inputMethod (06 `challenge.pickTemplate`); icon is added, first, only by
    /// 06 `challenge.buildTemplate` when the template is lifted off a tracker that has one.
    static let templateKeys = ["inputMethod","unit","scale","dimension","rating","vocabulary","categories","fields","rollups","milestones"]
}
public struct ChallengeParticipantValue: LexiconRecord {   // .challengeParticipant
    challenge: String?; tracker: String?; trackerKind: Substrate?; joinedVia: JoinedVia?; displayName: String?; createdAt: String?
}
public struct CommentValue: LexiconRecord {      // .comment
    subject: String?; subjectDid: String?; subjectCollection: String?; text: String (""); visibility: TrackerVisibility?; createdAt: String?
    var effectiveVisibility: TrackerVisibility { visibility ?? .public }
}
public struct FollowValue: LexiconRecord { subject: String?; createdAt: String? }     // .follow  (subject = DID)
public struct BlockValue: LexiconRecord  { subject: String?; createdAt: String? }     // .block   (subject = DID)
public struct LikeValue: LexiconRecord   { subject: String?; subjectDid: String?; subjectCollection: String?; createdAt: String? }  // .like (subject = AT-URI)
public struct DashboardValue: LexiconRecord {    // .dashboard
    title: String (""); descriptionText: String?; widgets: [String]?; color: String?; icon: String?
    visibility: TrackerVisibility?; archivedAt: String?; createdAt: String?; updatedAt: String?
}
public struct DashboardWidgetValue: LexiconRecord {   // .dashboardWidget
    dashboard: String?; tracker: String?; type: WidgetType?; title: String?; config: WidgetConfig?; createdAt: String?; updatedAt: String?
}
public struct WidgetConfig: LexiconObject {
    rangeDays: Int?; period: WidgetPeriod?; aggregation: WidgetAggregation?; stat: WidgetStat?
    showGoal: Bool?; color: String?; basis: WidgetSourceBasis?; fieldKey: String?
}
public struct PreferencesValue: LexiconRecord {  // .preferences, rkey self
    hand: Hand?; theme: ThemePreference?; units: UnitSystem?; scheme: PaletteScheme?; uiStyle: UIStyle?   // units: ddecb23
    timeFormat: TimeFormat?                     // web D-64
    bskyApp: String?                            // web D-72
    quickLog: QuickLogLayout?; navOrder: [NavTab]?; onboardedAt: String?
    defaultEngagement: Engagement?; defaultVisibility: TrackerVisibility?; showStreak: Bool?; haptics: Bool?
    autoShareEnabled: Bool?                     // off-lexicon
    createdAt: String?; updatedAt: String?
    // read defaults (2.7 has the exact JS reads), as built:
    var effectiveHand: Hand { hand ?? .right }
    var effectiveTheme: ThemePreference { theme ?? .system }
    var effectiveScheme: PaletteScheme { scheme ?? .sky }
    var effectiveUIStyle: UIStyle { uiStyle ?? .default }
    var effectiveDefaultEngagement: Engagement { defaultEngagement ?? .everyone }      // unknown → everyone
    var effectiveDefaultVisibility: TrackerVisibility { HealthData.startsAs(raw) }    // absent → public (D-35), unknown → unlisted
    var effectiveShowStreak: Bool { raw["showStreak"] == .bool(true) }                // JS `=== true`
    var effectiveHaptics: Bool { raw["haptics"] != .bool(false) }
    var effectiveAutoShareEnabled: Bool { raw["autoShareEnabled"] != .bool(false) }   // JS `!== false`
    // units: no default here; absent (or unknown) means the device's region: 07 `units.systemFromPreference` (05 `youSettings.unitsOf`).
    var unitsRaw: String? { read("units") }
}
public struct QuickLogLayout: LexiconObject { items: [QuickLogItem]?; removed: [String]? }
public enum QuickLogItem: JSONConvertible, Hashable, Sendable {
    case tracker(QuickLogTrackerItem), folder(QuickLogFolderItem)
    // init?(json:): object with type == "folder" → .folder; else object whose `uri` is a String → .tracker; else nil
    // json: the wrapped raw object (its `type` key included)
}
public struct QuickLogTrackerItem: LexiconObject {
    type: String? (written as "tracker"); uri: String?; size: QuickLogSize?; tap: String?; legacyPresetId: String? ("presetId")
    var effectiveTap: String? { (tap ?? legacyPresetId).flatMap { $0.isEmpty ? nil : $0 } }   // JS `it.tap ?? it.presetId`, then `if (tap)`
}
public struct QuickLogFolderItem: LexiconObject { type: String? (written as "folder"); id: String?; name: String?; icon: String?; items: [QuickLogTrackerItem]? }
// A folder's `items` keep an element with no string `uri` (a plain lens over each object; 05's
// `normalizeQuickLog` drops it), where the top-level `QuickLogItem.init?(json:)` drops it on read.
public struct ProgressValue: LexiconRecord { equippedBadge: String?; claimedLevel: Int?; createdAt: String?; updatedAt: String? }
public struct ReferralValue: LexiconRecord { referrer: String?; via: String?; createdAt: String? }
public struct ProfileValue: LexiconRecord {
    displayName: String?; descriptionText: String? ("description"); avatar: BlobRef?; banner: BlobRef?; createdAt: String?; updatedAt: String?
}
public struct TimerValue: LexiconRecord { tracker: String?; startedAt: String?; category: String?; note: String?; createdAt: String? }
public struct CheckinsValue: LexiconRecord {     // .checkins, rkey self
    checkins: [CheckinDef]?; pausedUntil: String?; pauses: [PauseStretch]?; createdAt: String?; updatedAt: String?
}
public struct CheckinDef: LexiconObject {
    id: String?; name: String?; trackers: [String]?; schedule: CheckinSchedule?; paused: Bool?; pauses: [PauseStretch]?
}
public struct PauseStretch: LexiconObject { start: String?; end: String? }
public struct CheckinSchedule: LexiconObject {
    kindRaw: String? ("kind"); kind: ScheduleKind?; count: Int?; period: SchedulePeriod?; days: [Int]?
    var effectiveKind: ScheduleKind { kind ?? .anytime }       // unknown kinds read as anytime, raw kept
    var effectivePeriod: SchedulePeriod { period ?? .day }
}
public struct CheckinOccurrenceValue: LexiconRecord {   // .checkin
    checkin: String?; date: String?; n: Int?; answered: [String]?; skipped: [String]?; entries: [String]?
    startedAt: String?; finishedAt: String?; createdAt: String?; updatedAt: String?
}
```

(The shorthand `name: Type (fallback)` above expands to the one-line
`get { read(...) } set { write(...) }` pattern of 4.3.)

### 4.8 Collections and substrates

```swift
public let trackerNS = "app.ethogram"   // the one place to rename

public enum TrackerCollection: String, CaseIterable, Sendable, Codable {   // order = TRACKER_COLLECTIONS key order (25 at ddecb23)
    case number, time, list, dataset, game, project, entry
    case entryPart      // ddecb23: a form row's private part, personal space only
    case folder
    case folderPart     // ddecb23: an area's private part, personal space only
    case challenge, challengeParticipant
    case comment, follow, like, block, dashboard
    case dashboardWidget = "dashboard.widget"
    case preferences, progress, referral, profile, timer
    case checkins       // setup singleton (rkey "self")
    case checkin        // one occurrence
    case privateSettings // D-50: singleton, personal space only
    public var nsid: String { "\(trackerNS).\(rawValue)" }
    public init?(nsid: String)                // strips "\(trackerNS)." then init(rawValue:)
    public var isSingleton: Bool { [.preferences, .progress, .referral, .profile, .timer, .checkins].contains(self) }
    /// Written only into the personal space, never to the public repo; never a `repo:` OAuth scope
    /// (backend/lib/scopes.js SPACE_ONLY_COLLECTIONS). Parts are keyed by their record's rkey, not "self".
    public var isSpaceOnly: Bool { self == .entryPart || self == .folderPart }
    public var substrate: Substrate? { Substrate(rawValue: rawValue) }   // the six tracker collections
    /// backend/lib/scopes.js APP_COLLECTIONS: every NSID but the two parts, sorted by UTF-8 bytes (23 NSIDs).
    public static var appCollections: [String] { get }
}

public extension Substrate {
    static let order: [Substrate] = allCases                    // TRACKER_SUBSTRATES / SUBSTRATE_ORDER
    var collection: TrackerCollection { TrackerCollection(rawValue: rawValue)! }
    init?(collection nsid: String)                               // TrackerCollection(nsid:)?.substrate
    var lexiconDefaultInputMethod: InputMethod? {   // lexicon `default`s; number/list require one, project has none
        switch self { case .time: .clock; case .dataset: .form; case .game: .scorecard; default: nil }
    }
}
public let singletonRkey = "self"
```

### 4.9 `Model/Kinds.swift`

```swift
public struct SubstrateMeta: Sendable, Hashable { public let label: String; public let blurb: String }
public struct InputMethodMeta: Sendable, Hashable { public let substrate: Substrate; public let label: String; public let blurb: String }
public struct PresetTile: Sendable, Hashable {
    public let id: String, label: String, blurb: String
    public let substrate: Substrate; public let inputMethod: InputMethod?
    public let defaults: JSONObject          // create-draft config, verbatim from PRESET_CATALOG
}
public enum Kinds {
    public static let substrateMeta: [Substrate: SubstrateMeta]          // 3.14 verbatim
    public static let inputMethods: [Substrate: [InputMethod]]            // number omits .timer
    public static let inputMethodMeta: [InputMethod: InputMethodMeta]     // no entry for .timer
    public static let goalsForInputTable: [String: [GoalChoice]]          // keys exactly as JS ("number:toggle", ..., "project")
    public static let reachAggForInput: [String: [ReachAggChoice]]        // keys exactly as JS (mixed forms)
    public static let presetCatalog: [PresetTile]                         // 10 tiles, JS order
    /// JS goalsForInput: raw strings so an unknown input method keys exactly like JS ("number:foo" → miss → [.none]).
    public static func goalsForInput(substrate: String?, inputMethod: String?) -> [GoalChoice]   // keys compare by code units
    public static func goalsForInput(_ s: Substrate?, _ i: InputMethod?) -> [GoalChoice]          // nil substrate [.none], project []
}
public extension Substrate {
    var usesDayRkey: Bool { self == .number }
    var usesTidRkey: Bool { [.time, .list, .dataset, .game].contains(self) }
    var isConnectable: Bool { self == .number }
    var isChallengeEligible: Bool { true }            // all six; new challenges still exclude .game (CHALLENGE_SUBSTRATES)
    var canAttachImages: Bool { [.list, .dataset].contains(self) }
}
public extension RepoRecord {                             // TrackerRef = RepoRecord (4.4)
    var inputMethod: InputMethod? { tracker.inputMethod }    // inputMethodOf
    var goal: Goal? { tracker.goal }                         // goalOf
    var hasActiveGoal: Bool { goal?.isActive ?? false }
}
```

A `Substrate?` that is nil (unknown) answers false to every predicate and
`goalsForInput` returns `[.none]`, as JS does for a bogus substrate.

### 4.10 `Model/Spaces.swift` and `Util/SpaceURI.swift`

```swift
public enum SpaceType: String, CaseIterable, Sendable {
    case personal, group
    public var nsid: String { "\(trackerNS).\(rawValue)" }
    public init?(nsid: String)
    public var keyRule: String { self == .personal ? "literal:self" : "tid" }
    public var displayName: String { self == .personal ? "Private tracking" : "Tracker group" }
    public var collections: [TrackerCollection] {
        switch self {
        case .personal: [.number, .time, .list, .dataset, .game, .project, .entry, .folder,
                         .entryPart, .folderPart]          // ddecb23: the two parts, personal only
        case .group: [.challenge, .challengeParticipant, .number, .time, .list, .dataset, .game, .project, .entry, .folder, .comment]
        }
    }
}
public let personalSkey = "self"
/// JS spaceAcceptsCollection(spaceTypeNsid, collectionNsid): false for any foreign space type.
public func spaceAcceptsCollection(_ spaceType: String?, _ collection: String) -> Bool
public enum SpacePolicy {
    static let personalType, memberType, managedType, groupType: String      // POLICY_TYPES, and "org.atgrp.policy"
    public static let personal: JSONObject                                   // POLICY.personal()
    public static func member(publicRead: Bool = false, publicWrite: Bool = false, allowedApps: [JSONValue] = [],
                              publishPolicy: Bool = true, publishMembers: Bool = true) -> JSONObject
    public static func managed(_ app: String, publishPolicy: Bool = false) -> JSONObject
}
public enum SpacePublished { public static let policy, member: String }      // PUBLISHED
public func policyLabel(_ policy: JSONObject?) -> String   // "Only you" | "Anyone" | "Members only" | "App-decided" | "By role" | "Unknown"; a missing or non-string $type is "Unknown"
public enum SpaceCopy { public static let publicLabel, publicSub, personalLabel, personalSub, groupLabel, groupSub, notEncrypted, beta, unsupported: String }  // 3.15 verbatim
```

(Shorthand, here and in 4.9: a `static let` with no initializer does not
compile. Write one `public static let notEncrypted = "…"` per key with the
3.15 text, and give the `Kinds` tables their 3.14 values inline.)

(`JSONValue` should conform to `ExpressibleByStringLiteral`,
`ExpressibleByIntegerLiteral`, `ExpressibleByBooleanLiteral`,
`ExpressibleByArrayLiteral`, `ExpressibleByDictionaryLiteral` so these read
naturally.)

```swift
public struct ParsedSpaceURI: Sendable, Hashable {
    public let authority: String, type: String, skey: String, spaceUri: String
    public let did: String?, collection: String?, rkey: String?
}
public enum SpaceURI {
    public static let prefix = "at:space/"                 // the app's own paths begin "/space/" (06 Permalinks)
    public static func build(authority: String?, type: String?, skey: String?) -> String?          // nil if any nil/empty
    public static func buildRecord(spaceUri: String?, authorDid: String?, collection: String?, rkey: String?) -> String?
    public static func isSpace(_ uri: String?) -> Bool
    public static func isAtURI(_ uri: String?) -> Bool     // public, or in a space
    public static func parse(_ uri: String?) -> ParsedSpaceURI?
    public static func spaceOf(_ uri: String?) -> String?
    public static func rkeyOf(_ uri: String?) -> String?   // may return "" exactly where JS does
    public static func shortLabel(_ spaceUri: String?) -> String
    /// JS sameRepo(a, b) over the two records' `space` values ("" == nil).
    public static func sameRepo(_ a: String?, _ b: String?) -> Bool
}
// Implementation notes (as built): every function works on the UTF-8 bytes, as the JS works on code
// units: the "at:space/" prefix checked and dropped by bytes; split on the byte "/" keeping empty
// segments; segments and DIDs read by bytes, never Swift `==` on String (3.4 has the cases).
// "falsy" means nil or "". `spaceAcceptsCollection` and `goalsForInput` compare by code units too.
```

The leak helpers (`canReference`, `namesSpace`, `parentURIFields`,
`inferSpace`, `spaceOf(record)`) are 02's `Store/Pure/LeakRule.swift` (C-28)
and `opKey` is 02's `OutboxOp.key` (00 §5); 3.4 pins what they read. None is
in `Util/SpaceURI.swift`.

### 4.11 `Util/Scale.swift` and `Util/Core/JSNumber.swift`

```swift
public enum Scale {
    static let pow10: [Double] = [1, 10, 100, 1_000, 10_000, 100_000, 1_000_000]
    /// clampScale: finite number → trunc → 0...6; anything else (nil, string, NaN, inf, bool) → 0.
    public static func clamp(_ scale: JSONValue?) -> Int
    public static func clamp(_ scale: Double?) -> Int
    public static func clamp(_ scale: Int?) -> Int
}
// Three overloads, so a bare `Scale.clamp(nil)` is ambiguous: write `Scale.clamp(nil as Int?)` (0).
/// Math.round(Number(value) * 10^s), ties toward +∞. nil when the result is not finite or exceeds Int.
/// An Int has no −0: where the JS gives −0 (`toStored(-0.4)`), Swift gives 0 (the same stored number).
public func toStored(_ value: Double, scale: Int? = 0) -> Int?
public func fromStored(_ stored: Double, scale: Int? = 0) -> Double        // stored / 10^s
public func fromStored(_ stored: Int, scale: Int? = 0) -> Double

/// JS Math.round: nearest, ties toward +infinity. NaN/inf pass through.
public func jsRound(_ x: Double) -> Double   // let f = x.rounded(.down); return x - f >= 0.5 ? f + 1 : f
/// JS Number#toString (ECMAScript Number::toString, radix 10).
public func jsNumberString(_ x: Double) -> String
/// JS Number#toFixed(digits), digits 0...6 here.
public func jsToFixed(_ x: Double, _ digits: Int) -> String
```

`jsNumberString` algorithm: NaN → `"NaN"`; ±0 → `"0"`; negative → `"-"` +
format(-x); ±inf → `"Infinity"`. Otherwise take the shortest round-trip
decimal digits `s` (k digits) and exponent `n` such that value = 0.s × 10^n
(obtain them by parsing Swift's `x.description`, which is also shortest
round-trip, e.g. `"1.5"`, `"5.0"`, `"1e-07"`, `"1.2345678901234568e+20"`,
stripping leading/trailing zeros). Then: if `k <= n <= 21` → digits followed by
`n-k` zeros; if `0 < n <= 21` → first `n` digits, `.`, the rest; if
`-6 < n <= 0` → `"0."` + `-n` zeros + digits; else exponential: `d[0]` (+ `"."`
+ rest when k > 1) + `"e"` + (`n-1 >= 0` ? `"+"` : `"-"`) + `abs(n-1)`.

`jsToFixed` algorithm: if `x` is NaN → `"NaN"`; if `|x| >= 1e21` →
`jsNumberString(x)`; sign `"-"` when `x < 0` (so `-0.001` → `"-0.00"` but
`-0` → `"0.00"`); take the **exact** decimal expansion of `|x|` with
`String(format: "%.80f", abs(x))` (exact for every double ≥ 1e-7; below that
the first dropped digit is 0 anyway); keep the integer part and the first
`digits` fraction digits; round the magnitude up by one unit in the last place
(with decimal carry: `9.996, 2` → `"10.00"`) iff the first dropped digit is `>= 5` (ties go to the larger magnitude, which
is the JS rule); drop the `.` when `digits == 0`.

### 4.12 `Util/SHA256.swift`, `Util/Base32.swift`, `Util/TID.swift`, `Util/RecordKeys.swift`

```swift
public enum SHA256 {   // FIPS 180-4; constants verified against node:crypto
    static let k: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ]
    static let h0: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]

    public static func hash(_ message: [UInt8]) -> [UInt8] {
        var h = h0
        var msg = message
        let bitLen = UInt64(message.count) &* 8
        msg.append(0x80)
        while msg.count % 64 != 56 { msg.append(0) }
        for i in stride(from: 7, through: 0, by: -1) { msg.append(UInt8(truncatingIfNeeded: bitLen >> UInt64(i * 8))) }
        var w = [UInt32](repeating: 0, count: 64)
        for chunk in stride(from: 0, to: msg.count, by: 64) {
            for i in 0..<16 {
                let j = chunk + i * 4
                w[i] = UInt32(msg[j]) << 24 | UInt32(msg[j + 1]) << 16 | UInt32(msg[j + 2]) << 8 | UInt32(msg[j + 3])
            }
            for i in 16..<64 {
                let s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }
            var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7]
            for i in 0..<64 {
                let t1 = hh &+ (rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)) &+ ((e & f) ^ (~e & g)) &+ k[i] &+ w[i]
                let t2 = (rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)) &+ ((a & b) ^ (a & c) ^ (b & c))
                hh = g; g = f; f = e; e = d &+ t1; d = c; c = b; b = a; a = t1 &+ t2
            }
            h[0] &+= a; h[1] &+= b; h[2] &+= c; h[3] &+= d; h[4] &+= e; h[5] &+= f; h[6] &+= g; h[7] &+= hh
        }
        return h.flatMap { [UInt8($0 >> 24), UInt8(truncatingIfNeeded: $0 >> 16), UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0)] }
    }
    @inline(__always) static func rotr(_ x: UInt32, _ n: UInt32) -> UInt32 { (x >> n) | (x << (32 - n)) }
}

public enum Base32 {
    static let lower = Array("abcdefghijklmnopqrstuvwxyz234567".utf8)
    /// RFC 4648, lowercase, no padding (tid.js#base32FromBytes).
    public static func encodeLower(_ bytes: [UInt8]) -> String {
        var out = [UInt8](); out.reserveCapacity((bytes.count * 8 + 4) / 5)
        var buffer: UInt32 = 0, bits = 0
        for b in bytes {
            buffer = (buffer << 8) | UInt32(b); bits += 8
            while bits >= 5 { out.append(lower[Int((buffer >> UInt32(bits - 5)) & 31)]); bits -= 5 }
            buffer &= (1 << UInt32(bits)) - 1          // keep only the unread bits (JS never needs more than 12)
        }
        if bits > 0 { out.append(lower[Int((buffer << UInt32(5 - bits)) & 31)]) }
        return String(decoding: out, as: UTF8.self)
    }
}

public enum TID {
    static let sortable = Array("234567abcdefghijklmnopqrstuvwxyz".utf8)
    /// (micros << 10 | clockId & 0x3ff) as 13 chars, most significant first.
    public static func encode(micros: UInt64, clockId: UInt16) -> String {
        var n = (micros << 10) | UInt64(clockId & 0x3ff)
        var chars = [UInt8](repeating: 0, count: 13)
        for i in stride(from: 12, through: 0, by: -1) { chars[i] = sortable[Int(n & 31)]; n >>= 5 }
        return String(decoding: chars, as: UTF8.self)
    }

    /// Number.MAX_SAFE_INTEGER (2^53 − 1), the largest `micros` tidFrom takes.
    public static let maxMicros = 9_007_199_254_740_991
    /// tid.js#tidFrom (ddecb23): a TID from its two parts, pure. nil unless
    /// 0 <= micros <= maxMicros, so the first character is one of `234567ab`. The clock id keeps
    /// its low 10 bits, two's complement, on the Int itself (exact for any Int, past ±2^53 too;
    /// JS `(Number(clockId) || 0) & 0x3ff`): -1 → 1023, 1024 → 0, 4_294_967_301 → 5.
    /// Caller: 09 `WorkoutRoute.importRkey` (the JS `route.importRkey`), an imported workout's rkey.
    public static func from(micros: Int, clockId: Int = 0) -> String?
    /// The same for a JS number read off JSON: nil unless finite, integral and in range
    /// (`Number.isSafeInteger`); -0 reads as 0. The clock id is JS ToInt32: truncated toward zero,
    /// taken modulo 2^32, NaN and ±∞ are 0 (1.7 → 1, -1.5 → 1023, 1e20 → 0).
    public static func from(micros: Double, clockId: Double = 0) -> String?
}
/// The free-function spelling of tid.js, for ports that read side by side with the JS.
public func tidFrom(micros: Int, clockId: Int = 0) -> String? { TID.from(micros: micros, clockId: clockId) }
import Synchronization
/// Process-wide monotonic generator (tid.js module state: _lastMicros, _clockId), the one TrackerKit
/// clock and random reader besides SystemStoreClock and SystemIDSource (00 §3.8, C-31).
public final class TIDGenerator: Sendable {
    public static let shared = TIDGenerator()
    public let clockId: UInt16                                   // 0…1023
    private let last = Mutex<Int>(0)
    public init(clockId: UInt16 = .random(in: 0..<1024))        // keeps the low 10 bits: 2000 → 976
    /// micros = JSEpoch.ms(now) * 1000 (whole ms); bumped to last + 1 when not strictly greater, so a
    /// clock that stands still or runs backwards never repeats, and a clock before 1970 gives 1, 2, ….
    /// Calls TID.encode directly and never traps: past 2255 (micros above maxMicros), where the JS
    /// tidFrom returns null, it keeps encoding the low bits (no device gets there).
    public func next(now: Date = Date()) -> String
}
public func generateTid() -> String { TIDGenerator.shared.next() }
public func generateRkey() -> String { generateTid() }   // a function, not a global `let` of function type (not Sendable)

/// base32Lower(sha256(utf8("\(trackerUri)|\(date)"))).prefix(13)
public func deterministicEntryRkey(trackerUri: String, date: String) -> String
/// base32Lower(sha256(utf8(input))).prefix(13)
public func deterministicRkey(_ input: String) -> String
public func followRkey(myDid: String, subjectDid: String) -> String      // deterministicRkey("\(myDid)|\(subjectDid)")
public func blockRkey(myDid: String, subjectDid: String) -> String       // same formula as follow
public func likeRkey(myDid: String, subjectUri: String) -> String        // deterministicRkey("\(myDid)|\(subjectUri)")
public func participantRkey(myDid: String, challengeUri: String) -> String
/// checkin.js#occurrenceRkey: `${checkinId}-${date}-${n}`; nil unless the id is valid, `date` is a
/// real proleptic Gregorian YYYY-MM-DD day with a year from 0100 (checkin.js#isDay: `new Date(y, …)`
/// reads a year below 100 as 1900 + y, so 0000–0099 are not days) and 1 <= n <= 99. The longest is 46.
public func occurrenceRkey(checkinId: String?, date: String?, n: Int?) -> String?
/// ^[a-z0-9][a-z0-9-]{0,31}$ over ASCII bytes; nil is false.
public func isValidCheckinId(_ id: String?) -> Bool
```

`occurrenceRkey`'s parameters are optional because the JS takes anything; a
non-integer `n` (04's `1.5` and `"1"` rows, which the JS refuses through
`Number.isInteger`) can't be written in Swift, so those rows have no Swift
form. The store's `startOccurrence` (02, K3) does not call it: it checks only
the shape (3.3's occurrence row) and builds the rkey inline, so `2026-02-30`
passes there and is nil here, as on the web.

Several accounts on one device (P9.1) change nothing here: `TIDGenerator`
is process-wide and serves every account, which is safe because a TID only
has to be unique and increasing within one repo, and the deterministic
rkeys take the DID they are given (`followRkey(myDid:…)`).

### 4.13 `Util/Core/JSDate.swift`

K1.1 built the file (00 §3.10; it was this section's `Util/LocalDay.swift`
and 02's `Util/ISOTime.swift`), over 04's `JSCalendar` and the internal
`JSEpoch` arithmetic:

```swift
public enum LocalDay {
    /// todayLocalDate(d): cal.dayKey(date), proleptic Gregorian, "\(year)-\(MM)-\(dd)" (year unpadded).
    public static func string(from date: Date, cal: JSCalendar) -> String
    /// ^\d{4}-\d{2}-\d{2}$ over ASCII bytes (mcp/src/rkey.js#isValidDate; the store's ISO_DATE_RE). Shape only.
    public static func isValid(_ s: String) -> Bool
}
public enum ISOTime {
    /// Date#toISOString(): cut to whole ms toward zero, UTC; a year outside 0…9999 as ±YYYYYY.
    public static func string(_ date: Date) -> String
    /// Built (C-115): `new Date(ms).toISOString()` whole. ms truncated toward zero
    /// (1.9 → …00.001Z, -1.9 → 1969-12-31T23:59:59.999Z, -0 → 1970-01-01T00:00:00.000Z); a year
    /// outside 0…9999 as ±YYYYYY; nil for NaN, ±∞ or |ms| > 8.64e15 (where the JS throws a RangeError).
    /// `string(_ date:)` is `string(ms: JSEpoch.ms(date))!` (JSEpoch.ms clamps, so never nil).
    public static func string(ms: Double) -> String?
}
public enum JSDate {
    /// Built (C-116): which strings a parse takes. `.model` is the record subset (3.6);
    /// `.gpx` adds the two forms GPX writers emit (below). No record read passes `.gpx`.
    public enum Forms: Sendable { case model, gpx }
    /// Built (C-115): Date.parse(s) as epoch ms (a whole number), nil where the JS gives NaN or
    /// the form is refused. Keeps every millisecond, which Date(timeIntervalSince1970: ms / 1000)
    /// and back does not (09 §5.1.11), so 09's import rkeys and times go through it.
    public static func parseMs(_ s: String?, cal: JSCalendar, forms: Forms = .model) -> Double?
    /// Built: `parseMs(s, cal:, forms:)` as a Date.
    public static func parse(_ s: String?, cal: JSCalendar, forms: Forms = .model) -> Date?
}
```

No `ISOTime.now` and no defaulted `now:` or zone (C-31): the caller passes
`now` and `cal`; the store passes its clock (`TIDGenerator` is the one
exception, 4.12). Never `Calendar.current`.

**`.model`** (3.6; built): `YYYY-MM-DD` (UTC
midnight); `YYYY-MM-DDTHH:mm[:ss[.fraction]]`, `T` or `t`, with no offset
(local, in `cal`'s zone; a wall time the clocks skip reads as V8 reads it,
London `2026-03-29T01:30:00` → `01:30:00.000Z`, and a repeated one as its
first, `2026-10-25T01:30:00` → `00:30:00.000Z`), `Z`/`z`, or `±HH:MM` (hours
to 23, minutes to 59); a fraction of any length cut to milliseconds; `24:00`
only with zero seconds and milliseconds, as the next midnight. The year is
four ASCII digits or the extended `±YYYYYY` (six digits, `-000000`
refused) in both the date-only and the date-time form. A real day only
(`2026-02-30` is nil; V8 rolls it). A result outside ±8.64e15 ms is nil.

**`.gpx`** adds, and nothing else:

1. The date-time form above with one space (U+0020) in place of the `T`
   (`2026-10-20 07:00:00`, `…07:00:00.123456`, `…07:00:00Z`,
   `…07:00:00+02:00`, `2026-10-20 24:00:00`), read exactly as with the `T`
   for a four-digit year from 0100. A year 0000 to 0099 in the space form is
   nil (V8's legacy parser reads it as 1950 to 2049: `0049-10-20 07:00:00Z`
   → 2049-10-20T07:00:00.000Z), so it is refused rather than misread.
2. RFC 1123: `[Www, ]D[D] Mmm YYYY HH:MM[:SS] zone`: an optional English
   three-letter weekday, a comma and one space (the name is not checked
   against the date, as V8 does not); a day of one or two digits; an English
   three-letter month; a four-digit year from 0100; the time; one space and a
   zone of `GMT`, `UTC`, `Z` or `±HHMM` (hours to 23, minutes to 59). Weekday,
   month and zone letters are ASCII case-insensitive. A real day only; `24:00`
   as the next midnight.

Vectors (`cal` = Europe/London; each checked with Node 22 at `2ac5180`, `TZ=Europe/London`):

| Input | forms | Result |
|---|---|---|
| `2026-10-20 07:00:00` | `.gpx` | `2026-10-20T06:00:00.000Z` (1792476000000) |
| `2026-10-20 07:00:00` | `.model` | nil (the JS reads it; K1.1's row) |
| `2026-10-20 07:00:00.123456` | `.gpx` | `2026-10-20T06:00:00.123Z` |
| `2026-10-20 07:00:00Z` | `.gpx` | `2026-10-20T07:00:00.000Z` |
| `2026-10-20 07:00:00+02:00` | `.gpx` | `2026-10-20T05:00:00.000Z` |
| `2026-10-20 24:00:00` | `.gpx` | `2026-10-20T23:00:00.000Z` |
| `Tue, 20 Oct 2026 07:00:00 GMT` | `.gpx` | `2026-10-20T07:00:00.000Z` (1792479600000) |
| `Mon, 20 Oct 2026 07:00:00 GMT`, `tue, 20 oct 2026 07:00:00 gmt`, `20 Oct 2026 07:00:00 GMT`, `Tue, 20 Oct 2026 07:00 UTC` | `.gpx` | `2026-10-20T07:00:00.000Z` |
| `Tue, 20 Oct 2026 07:00:00 +0200` | `.gpx` | `2026-10-20T05:00:00.000Z` |
| `Tue, 5 Oct 2026 07:00:00 GMT` | `.gpx` | `2026-10-05T07:00:00.000Z` |
| `Tue, 20 Oct 2026 07:00:00 GMT` | `.model` | nil |
| `20/10/2026`, `nope` | either | nil (NaN in the JS too) |
| `+002026-10-20` | either | `2026-10-20T00:00:00.000Z` (C-115; K1.1's row said nil) |
| `+002026-10-20T07:00:00` | either | `2026-10-20T06:00:00.000Z` |
| `+011496-08-14T05:20:00.000Z` | either | 300631065600000 |
| `-001143-12-04T21:13:20.000Z` | either | -98207520400000 |
| `+275760-09-13T00:00:00.000Z` / `-271821-04-20T00:00:00.000Z` | either | 8.64e15 / -8.64e15 |
| `+275760-09-13T00:00:00.001Z`, `-271821-04-19T23:59:59.999Z` | either | nil (NaN in the JS) |
| `-000000-01-01T00:00:00Z`, `+2026-10-20T07:00:00Z`, `+0002026-10-20T07:00:00Z` | either | nil (NaN in the JS) |

Refused here where V8 reads them, so a GPX point carrying one has a time on
the web and none on iOS (09 §2.2.2 lists the rest): two spaces or a one-digit
hour (`2026-10-20  07:00:00`, `2026-10-20 7:00:00`), a space-form time with a
` GMT` suffix, RFC 1123 with no zone (V8: local) or no space after the comma,
a two-digit or pre-0100 year (V8 reads `26` and `0026` as 2026), a fraction
in RFC 1123, an RFC 1123 offset past 23 hours or 59 minutes (V8 reads
`+2400` as a day back, `07:00:00 +0260` as 04:00Z), and every impossible day (`2026-02-30 07:00:00`, `Tue, 31 Sep
2026 07:00:00 GMT`, `+002026-02-30T07:00:00Z`, which V8 rolls forward).
The list is not exhaustive: the grammar above is the reference, and it also
refuses, where V8 reads them, a space-form year 0000 to 0099 (item 1), an
RFC 1123 weekday other than the seven three-letter names (`Xyz,`,
`Tuesday,`) or with no comma (`Tue 20 Oct …`), more than one space anywhere
in RFC 1123, a month spelled out (`October`), the zones `UT`, `EST`,
`GMT+0200` and `+02:00` (or a zone with a trailing space), RFC 1123
`07:60` and `07:00:60` (V8 reads both as 07:00), `±HHMM` after the space
form or a `T` (`2026-10-20 07:00:00 +0200`, `2026-10-20T07:00:00+0200`,
which V8 reads as 05:00Z), a one-digit offset hour (`+2:00`), and
the date-only `-000000-01-01` (V8: 2001-01-01). Each was checked with Node
22, `TZ=Europe/London`; a GPX point carrying one has a time on the web and
none on iOS.

`ISOTime.string(ms:)` rows: 300631065600000 → `+011496-08-14T05:20:00.000Z`;
-98207520400000 → `-001143-12-04T21:13:20.000Z`; -62198755200000 →
`-000001-01-01T00:00:00.000Z`; 253402300800000 → `+010000-01-01T00:00:00.000Z`;
8.64e15 → `+275760-09-13T00:00:00.000Z`; 8640000000000001 and NaN → nil;
1.9, -1.9 and -0 as above (Node 22).

### 4.14 `Model/RecordOrder.swift` and `Util/Core/JSCollation.swift`

```swift
/// String#localeCompare: -1, 0 or 1 in the ICU root collation that V8 uses with the default
/// locale (00 §3.10, C-19; K1.1). Strings that differ only in ignorable characters or in
/// normalization compare 0, as in JS.
public func jsLocaleCompare(_ a: String, _ b: String) -> Int

public func byEntryTime(_ a: EntryRef, _ b: EntryRef) -> Bool              // date, then createdAt ("" when absent)
public func byOccurrence(_ a: OccurrenceRef, _ b: OccurrenceRef) -> Bool   // date, startedAt, rkey
public func byNewest(_ a: RepoRecord, _ b: RepoRecord) -> Bool             // (updatedAt || createdAt || "") descending
/// Array#sort is stable; Swift's sort is not documented as stable. Sorts (index, element) pairs.
public extension Array {
    func stableSorted(by areInIncreasingOrder: (Element, Element) throws -> Bool) rethrows -> [Element]
}
```

The comparators take `RepoRecord` (`EntryRef` and `OccurrenceRef` are its
aliases, 4.4); the old `HasRecordValue` protocol is gone. Each key is JS
`String(x || '')`: `jsTruthy(x) ? jsString(x) : ""`, so a missing or empty
value is `""` and a non-string JSON value is stringified as JS does
(`String(123)` = `"123"`); the keys go through `jsLocaleCompare`, the first
non-zero result deciding, as the JS `||` chain of `localeCompare`s.

**`jsLocaleCompare`** is the Unicode Collation Algorithm at tertiary
strength with non-ignorable punctuation, ICU root's defaults. Its data
tables are generated by `ios/Tools/export-collation.mjs` from Node's
`Intl.Collator('en')` (ICU 78.3), data and not rules to edit by hand: re-run
the tool after a Node or ICU upgrade (a second run prints "unchanged").

- What it promises, the same sign as Node 22's `localeCompare`: ASCII and
  every Latin letter; the letters, contractions and marks of Greek, Cyrillic,
  Armenian, Georgian, Hebrew, Arabic, the Indic scripts, Thai/Lao and kana;
  all punctuation, symbols, emoji, currency signs and digits in
  U+0000–33FF, A000–ABFF, FB00–FFFF and 1F000–1FAFF; compatibility forms in
  ICU's order; native digits equal to their ASCII digit.
- Where it may differ: Han sorts by code point (ICU orders it by radical and
  stroke; about 0.3 % of common pairs); other scripts sort by code point
  within ICU's script order; a few tertiary-only cases (a 12,752-character
  sample found 31, all combining marks such as U+1ACC and U+1DCA); a
  character that is neither in the generated tables nor known to the Swift
  runtime's Unicode data sorts as unassigned. Swift 6.4.1's data is Unicode
  17.0, as Node 22's ICU 78.3 is, and ꟱ (U+A7F1, added in 17) is in the
  generated tables, so it sorts as Node sorts it.
- Measured (r-tk-fix2): 202 of 16,886,030 exhaustive pairs differ from Node,
  62 of them not Han, every one an approximation named in the file's header.

### 4.15 `Model/RecordBuilders.swift` and `Services/TrackerService.swift`

Pure builders (all take `now: String` = `ISOTime.string(clock())` so tests are deterministic):

```swift
public enum RecordBuilders {
    /// svc createTracker: { $type, visibility: "unlisted", ...fields, createdAt: now, updatedAt: now }.
    public static func serviceTracker(_ substrate: Substrate, fields: RecordPatch, now: String) -> TrackerValue
    /// svc updateTracker: { ...existing, ...fields, $type, updatedAt: now } (shallow).
    public static func updatedTracker(_ existing: TrackerValue, _ substrate: Substrate, fields: RecordPatch, now: String) -> TrackerValue
    /// svc logNumber record: $type, tracker, trackerKind "number", date, value, visibility, createdAt (+ note if non-empty).
    public static func numberEntry(trackerUri: String, date: String, value: Int, note: String?, visibility: TrackerVisibility = .unlisted, now: String) -> EntryValue
    public struct AppendEntryInput: Sendable, Hashable {
        public var trackerUri: String, substrate: Substrate, date: String
        public var note: String?, title: String?, choice: String?
        public var fields: [FieldValue]?, images: [EntryImage]?
        public var visibility: TrackerVisibility = .unlisted
        public init(trackerUri: String, substrate: Substrate, date: String, note: String? = nil, title: String? = nil,
                    choice: String? = nil, fields: [FieldValue]? = nil, images: [EntryImage]? = nil,
                    visibility: TrackerVisibility = .unlisted)   // explicit: a public struct's memberwise init is internal
    }
    /// svc appendEntry: value 1 iff list; title/note/choice iff non-empty; fields/images iff non-empty.
    public static func appendedEntry(_ input: AppendEntryInput, now: String) -> EntryValue
    /// For every OBJECT element with a truthy trackerUri, drop done/doneAt. Non-objects pass through.
    public static func stripLinkedDone(_ milestones: [JSONValue]) -> [JSONValue]
    /// toggleMilestone mapper: linked rows and other ids unchanged; else done = !done, doneAt = now or removed.
    public static func toggledMilestones(_ milestones: [JSONValue], id: String, now: String) -> [JSONValue]
    /// svc projectPercent over the project VALUE (its raw `milestones`; not an array = no steps):
    /// weight = jsTruthy(w) ? jsNumber(w) : 1, so 0 and an absent weight weigh 1 and `true` weighs 1;
    /// a linked step is done only when resolveDone answers exactly true, a manual one by `!!m.done`;
    /// a total of 0 (or no steps, or no project) gives 0.
    public static func projectPercent(_ project: TrackerValue?, resolveDone: ((Milestone) -> Bool?)? = nil) -> Double
}
```

`projectPercent` reads a weight through `jsNumber`, where the JS adds it with
`+`: the same for every number and boolean (`[{done:"yes", weight:2.5},
{done:0, weight:true}]` → 0.7142857142857143 in both), different only for a
string weight, which the JS concatenates (`[{done:true, weight:"2"},
{done:false, weight:1}]` → 0.09523809523809523 in Node, 2/3 here). The
lexicon types `weight` as an integer and no writer stores a string.

**The network halves are 03's** (00 C-29): `Services/TrackerService.swift`
(`TrackerService(agent:ids:clock:)` over 03's `RepoAgent`, which replaced
this section's `RepoClient`; create takes `fields: JSONObject`, update takes
`patch: RecordPatch`) and `ProjectWriteChain` (the tail-`Task` FIFO behind
`mutateProject`, replacing `ProjectWriteQueue`; the mutator is `(inout
TrackerValue) -> Void`, covering JS `mutator(value) || value`). 03 builds
them on the pure halves above. What they must keep from the JS, pinned here
because the model's order depends on it: `loadAllTrackers` runs the six
reads concurrently and reassembles them **in substrate order** (not
completion order), concatenates, then `stableSorted(by: byNewest)`; paging
loops use `limit: 100` and follow `cursor` until nil or empty; a listed
record's `rkey` is the last `/` segment of its `uri`. 6.15's vectors are
03's `TrackerServiceTests`.

### 4.16 Concurrency and Linux notes

- Every model type is a value type and `Sendable`. `JSONValue` is a recursive
  enum through `Array`/`Dictionary` (no `indirect` needed).
- The only shared mutable state in 01's files is `TIDGenerator`
  (`Mutex<Int>`, Synchronization, C-78). The FIFO behind `mutateProject` is
  03's `ProjectWriteChain` (C-29).
- No `Date()`, `TimeZone.current` or randomness hidden inside pure functions;
  pass them in as parameters without defaults (C-31: `now:`, `cal:`), the
  one exception `TIDGenerator.next(now:)`, the system source.
- `String(format:)` is available on Linux Foundation (used only by `jsToFixed`).
- Never use `NSRegularExpression` in hot paths; the regexes here are tiny and
  can be hand-written character checks (or Swift `Regex`, available on Linux
  with Swift 5.7+). **Caution:** JS `\d` (no `u` flag) is ASCII `0-9` only,
  but Swift `Regex`'s `\d` matches every Unicode decimal digit (`٢٠٢٦-١٠-٢٠`
  would pass `ISO_DATE_RE`). Use explicit `[0-9]` / `.asciiOnlyDigits()` or a
  byte check over `utf8` for `LocalDay.isValid` and `occurrenceRkey`.

### 4.17 `Model/AppInfo.swift`

```swift
/// src/constants/app.js: the app's name and the sentences that say what it is.
/// The name is D-14's (00 I-2); another edits this file, app.js, the backend's client_name and
/// TRACKER_DISPLAY_NAME together.
public enum AppInfo: Sendable {
    public static let name = "Ethogram"                                        // APP_NAME
    public static let shortName = name                                           // APP_SHORT_NAME
    public static let tagline = "Track anything in your life, alone or with friends."  // APP_TAGLINE
    public static let description = "\(tagline) Your data lives in your own account."   // APP_DESCRIPTION
}
```

- **Every string that names the app reads `AppInfo.name`**, built exactly as
  the web builds it, so the two apps match byte for byte: the share text and
  link cards (06's `ShareText`, whose `appName` becomes a reader of
  `AppInfo.name`; its `TAGLINE` reads `AppInfo.tagline`), the sign-in, landing
  and first-run brand words, the "What is Ethogram?" links of the public
  pages, and the sidebar's name. `document.title`
  (`` `${words} · ${APP_NAME}` ``) is not ported; what a screen keeps of its
  words as a navigation title or an accessibility label is the screen spec's
  call (11, 12, 13), and any of it that names the app reads `AppInfo.name`.
- **Not the home-screen label.** `CFBundleDisplayName` is
  `$(TRACKER_DISPLAY_NAME)`, a build setting (`ios/Config/Base.xcconfig`) that
  says the same name since D-14 (00 I-2); Siri phrases use
  `\(.applicationName)`.
- `shortName` and `description` have no reader in the native app (the web's
  are the PWA manifest and `index.html`, which a native app has none of); they
  are kept so `app.js` and this file stay one-for-one.
- No imports beyond the module itself; `Sendable` by construction (static
  `String` constants).

---

## 5. Port order and dependencies

| Step | Files | Depends on | Unblocks |
|---|---|---|---|
| 1 | `JSONValue`, `JSCoercion` (`Util/Core`), `JSONCoding`, `OrderedJSON` | Foundation | everything |
| 2 | `JSONConvertible`, `LexiconObject`, `RecordPatch` | 1 | all lenses |
| 3 | `Collections`, `Enums` | 2 | lenses, kinds, spaces |
| 4 | `Defs/*` then `Records/*` | 2, 3 | store, services, every util port |
| 5 | `RepoRecord` (its decode chain; `AtURI`) | 3, 4, `SpaceURI.parse` (step 8) for the URI fallback | store snapshot |
| 6 | `Scale`, `JSNumber`, `JSText` (06's) | 1 | goals/analytics/format ports |
| 7 | `SHA256`, `Base32`, `TID`, `RecordKeys` | Synchronization | store writers, MCP parity |
| 8 | `SpaceURI`, `Spaces` (the leak-rule helpers are 02's, C-28) | 1, 3 | store routing, spaces service |
| 9 | `JSDate` (`LocalDay`, `ISOTime`, `JSDate`; K1.1) | `JSCalendar` (04) | store writers, goals, analytics |
| 10 | `Kinds`, `Features`, `AppInfo` | 3, 4 (`AppInfo`: nothing) | every screen and util; `ShareText` (06) |
| 11 | `JSCollation`, `RecordOrder` | 4 | store, services |
| 12 | `RecordBuilders` | 4, 6, 7, 9 | services, store |
| 13 | 03's `TrackerService`, `ProjectWriteChain` (C-29) | 12 + 03's `RepoAgent` | store `load()` |

Steps 1-4 are the gate: nothing else in TrackerKit can be written before the
lens infrastructure exists. Steps 6, 7, 8, 9 are independent of each other.

As built: K1.1 wrote step 6's `JSNumber` and `JSText`, step 9 and step
11's `JSCollation` (`Util/Core/`); K1.3 wrote step 6's `Scale`, step 7 and
step 8's `SpaceURI`; K1.2 wrote steps 1 to 5, step 8's `Spaces`, step 10,
step 11's `RecordOrder` and step 12. Step 9's `JSDate.parseMs`, `JSDate.Forms` and
`ISOTime.string(ms:)` (C-115, C-116) were built in K1.1's 2026-12-17
follow-up, before 09's R3 and R4; step 13 is 03's.

The `ddecb23` additions land in the same steps (00 §4.1's names; step 5 is
00 §3.3's `RepoRecord`): step 3 gains the two part collections, `isSpaceOnly`
and the ten enums of 4.5 (`MeasureUnit` among them); step 4 gains
`Defs/Metric.swift` (`MetricDef`), `RouteSettings` in `TrackerDefs.swift`,
`RouteValue` in `EntryDefs.swift`, the new keys on `FieldDef`, `RollupDef`,
`TrackerValue`, `EntryValue`, `ChallengeTemplate` and `PreferencesValue`, and
`Records/PartRecords.swift` (`EntryPartValue`, `FolderPartValue`); step 5 gains the
`entryPart` and `folderPart` lenses and `JoinedPart` (4.4); step 7 gains
`TID.from` (it needs nothing new); step 8's personal space lists the parts.
None of it waits on 07, 08 or 09: those specs read these lenses, never the
other way round.

Downstream specs that consume this one: the store (offline outbox, snapshot,
`load()`), the goal engine (`Goal`, `Cadence`, `EntryValue`), analytics
(`FieldDef`, `RollupDef`, `FieldValue`, `GameRound`), connections
(`ConnectionConfig`), check-ins (`CheckinsValue`, `CheckinOccurrenceValue`),
spaces service, leveling, sharing. They must use these lenses, never their own
decoding of record JSON.

---

## 6. Test vectors (Swift Testing; every expected value was produced by running the JS)

Run date/time tests with an explicit `JSCalendar`; the JS values below come from
`TZ=...` runs of `src/services/trackerService.js#todayLocalDate`.

Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`), not XCTest
(00 §4.6). As built and run at this reconcile (`swift test` on Swift 6.4.1,
Linux: 259 tests in 30 suites, all passing, with the 2026-12-17 follow-ups),
01's vectors live in 21 suites, 178 tests (180 at the merge of `42a9fe7`,
item 23's two; 181 at K2.2 wave 3's fold, with
`OrderedJSONTests.negativeZeroReadsAsZero`, 4.2, when the package passes
738 tests in 54 suites):

| Suite | Tests | Folder | Sections |
|---|---|---|---|
| `JSONValueTests` | 8 | `Model/` | 4.2 (`JSONValue`, its coders, literals, accessors), 4.3's conformances |
| `OrderedJSONTests` | 15 | `Model/` | 4.2 (`OrderedJSON`, `TrackerJSON`; a negative zero) |
| `LensRoundTripTests` | 40 | `Model/` | 4.3, 4.4, 6.13 items 1–23 (item 14 through the C-51 reader) |
| `LexiconFixtureTests` | 15 | `Model/` | 6.14 items 1–14 and the required lists (C-51 reader) |
| `CollectionsTests` | 5 | `Model/` | 6.8's collection rows |
| `KindsTests` | 7 | `Model/` | 6.8 |
| `SpacesTests` | 7 | `Model/` | 6.9 |
| `AppInfoTests` | 2 | `Model/` | 6.16 |
| `RecordOrderTests` | 5 | `Model/` | 6.10 (the comparators) |
| `RecordBuilderTests` | 9 | `Model/` | 6.11, 6.12 |
| `SourceLintTests` | 2 | `Model/` | 4.5 (C-117) |
| `ScaleTests` | 7 | `Util/` | 6.4 |
| `SHA256Tests`, `Base32Tests` | 2, 3 | `Util/` | 6.1 |
| `TIDTests` | 12 | `Util/` | 6.3 |
| `RecordKeyTests` | 5 | `Util/` | 6.2 |
| `SpaceURITests` | 8 | `Util/` | 6.7 |
| `JSCoercionTests` | 4 | `Util/Core/` | 4.2, C-182 |
| `JSNumberTests` | 3 | `Util/Core/` | 6.5 |
| `JSDateTests` | 14 | `Util/Core/` | 6.6, 4.13 (C-115, C-116) |
| `JSCollationTests` | 8 | `Util/Core/` | 4.14, 6.10 (the collation rows) |

The other nine suites (`JSCalendarTests`, `JSFormatTests`, `JSTextTests`,
`JSLocaleNumberTests`, `FormURLEncodingTests`, `LogSinkTests`, `LabelsTests`,
`ContrastTests`, `PackageTests`, 81 tests) are 04's, 06's, 10's and 00's.
`TrackerServiceTests` (6.15) is 03's (C-29). C-115 and C-116 added
rows to `JSDateTests` (4.13's tables); C-117 added `SourceLintTests`.

### 6.1 SHA-256 and base32 (`SHA256Tests`, `Base32Tests`)

| Input (UTF-8) | SHA-256 hex |
|---|---|
| `""` | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| `"abc"` | `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad` |
| `"a" x 55` | `9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318` |
| `"a" x 56` | `b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a` |
| `"a" x 64` | `ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb` |
| `"a" x 1000` | `41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3` |
| `"at://did:plc:abc/app.ethogram.number/3kabc\|2026-10-20"` | `d4eebfed78a8aaaeed1e26ad9ea1db437df7e7e4da9a6f2eee207323689aaa1c` |
| `"did:plc:me\|did:plc:you"` | `2aa527c531c1a91a80ec207a526e7deb13febc5e8c8a405fa0aef8d7b7622be9` |

| `Base32.encodeLower` input | output |
|---|---|
| bytes of `"f"` | `my` |
| bytes of `"fo"` | `mzxq` |
| bytes of `"foobar"` | `mzxw6ytboi` |
| `SHA256("")` | `4oymiquy7qobjgx36tejs35zeqt24qpemsnzgtfeswmrw6csxbkq` |
| `SHA256("abc")` | `xj4bnp4pahh6uqkbidpf3lrceoyagyndsylxvhfucd7wd4qacwwq` |
| `SHA256("at://did:plc:abc/app.ethogram.number/3kabc\|2026-10-20")` | `2txl73lyvcvk53i6e2wz5io3in67pz7e3kng6lxoebzsg2e2vioa` |

### 6.2 Deterministic rkeys (`RecordKeyTests`)

`deterministicEntryRkey(trackerUri:date:)`:

| trackerUri | date | rkey |
|---|---|---|
| `at://did:plc:abc/app.ethogram.number/3kabc` | `2026-10-20` | `2txl73lyvcvk5` |
| `at://did:plc:abc/app.ethogram.number/3kabc` | `2026-10-21` | `7wi2fje4fpvs6` |
| `at://did:plc:x/app.ethogram.number/ü` | `2028-02-29` | `3fxk7igiikzfk` |
| `at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/secret` | `2026-01-01` | `vi6xmr2dze5u7` |
| `at:space/did:plc:rowan/app.ethogram.group/3kgrp/did:plc:me/app.ethogram.number/km` | `2026-10-18` | `elq4yj4ckjloh` |
| `""` | `""` | `zps47x34eemkt` (the hash of the one-character string `\|`) |

`deterministicRkey(_:)`:

| input | rkey |
|---|---|
| `did:plc:me\|did:plc:you` (follow/block) | `fkssprjrygurv` |
| `did:plc:me\|at://did:plc:you/app.ethogram.entry/3kabc` (like) | `cpkp7kg7xvj5v` |
| `did:plc:me\|at://did:plc:you/app.ethogram.challenge/3kxyz` (participant) | `7eriigeope2v5` |
| `""` | `4oymiquy7qobj` |
| `hello` | `ftze3os7wcrq4` |

Every result has length 13 and matches `^[a-z2-7]{13}$`. (check-checkin.mjs,
"parity · the fixture's entry rkey", asserts that the preview fixture's
synchronous `node:crypto` copy equals `tid.js` on four cases: two fixture
tracker URIs, a space-form URI and the `ü` URI on `2028-02-29`. The Swift
port is a third implementation of the same function and must match the JS on
every vector above.)

`occurrenceRkey`: (`morning`, `2026-10-20`, 1) → `morning-2026-10-20-1`;
(`3kabcdefghijk`, `2026-10-20`, 99) → `3kabcdefghijk-2026-10-20-99`;
(`Morning`, ...) → nil (uppercase); (`-x`, ...) → nil; (`a` + 32 more chars, ...)
→ nil (33 chars); (`m`, `2026-1-2`, 1) → nil; (`m`, `2026-10-20`, 0) → nil;
(`m`, `2026-10-20`, 100) → nil. The real-day rule (4.12; Node 22 at
`2ac5180`): (`m`, `0100-01-01`, 1) → `m-0100-01-01-1`; (`m`, `0050-01-01`, 1),
(`m`, `0099-12-31`, 1), (`m`, `0000-01-01`, 1), (`m`, `2100-02-29`, 1) and
(`m`, `2026-02-30`, 1) → nil; a date in fullwidth digits → nil.

### 6.3 TID (`TIDTests`)

`TID.encode(micros:clockId:)`:

| micros | clockId | tid |
|---|---|---|
| 0 | 0 | `2222222222222` |
| 1 | 0 | `2222222222322` |
| 0 | 1 | `2222222222223` |
| 0 | 1023 | `22222222222zz` |
| 1700000000000000 | 0 | `3ke6kg3wk2222` |
| 1760000000000000 | 512 | `3m2qrrgw222k2` |
| 1792497600000000 (2026-10-20T12:00:00Z) | 7 | `3mycljfew222b` |
| 1792497600000001 | 7 | `3mycljfew232b` |

`TIDGenerator(clockId: 7)`: `next(now: 2026-10-20T12:00:00.000Z)` → `3mycljfew222b`;
called again with the same `now` → `3mycljfew232b` (micros + 1); then with
`now` one second **earlier** → `3mycljfew242b` (micros + 2: the clock going
backwards never makes a smaller TID).
`generateTid()` always matches `^[2-7a-z]{13}$`; 1000 consecutive calls are
strictly increasing as strings.

`TID.from(micros:clockId:)` (tid.js#tidFrom at `ddecb23`; every row from a
node run of the file, `TZ=Europe/London`, scratch `tid.mjs`):

| micros | clockId | tid |
|---|---|---|
| 0 | 0 | `2222222222222` |
| 1 | 0 | `2222222222322` |
| 0 | 1 | `2222222222223` |
| 0 | 1023 | `22222222222zz` |
| 0 | 1024 | `2222222222222` (low 10 bits) |
| 0 | 1025 | `2222222222223` |
| 0 | -1 | `22222222222zz` (two's complement: 1023) |
| 0 | -1024 | `2222222222222` |
| 0 | -1025 | `22222222222zz` |
| 0 | 4294967301 | `2222222222227` (5) |
| 1700000000000000 | 0 | `3ke6kg3wk2222` |
| 1760000000000000 | 512 | `3m2qrrgw222k2` |
| 1792497600000000 | 7 | `3mycljfew222b` |
| 1792497600000001 | 7 | `3mycljfew232b` |
| 1797233400000000 (2026-12-14T07:30:00.000Z) | 0 | `3n4mg3a7fk222` |
| 1797233400000000 | 777 | `3n4mg3a7fk2sd` |
| 1000000000000000 | 3 | `2whjumgh22225` |
| 9007199254740991 (2^53 − 1) | 1023 | `bzzzzzzzzzzzz` |
| 9007199254740991 | 0 | `bzzzzzzzzzz22` |
| 9007199254740992 (2^53) | 0 | nil |
| -1 | 0 | nil |

The `Double` overload (a number read off JSON), same file: micros `-0.0` →
`2222222222222`; micros `1.5`, `.nan`, `.infinity` → nil; clockId `1.7` →
`2222222222223`; `2.9` → `2222222222224`; `-1.5` → `22222222222zz`; `-0.5`,
`1e20`, `.infinity`, `-.infinity`, `.nan` → `2222222222222` (scratch
`tid2.mjs` for the last row's fractional and huge values). The JS also
coerces strings (`"5"` → clock 5) and returns nil for a string micros; Swift
has no such input, so there is no row for it.

For every non-nil row, `TID.from(micros: m, clockId: c) == TID.encode(micros: UInt64(m), clockId: UInt16(c & 0x3ff))`,
and `TIDGenerator(clockId: 7).next(now:)` equals `TID.from(micros: ms * 1000, clockId: 7)`
for a fresh generator. Ordering: `TID.from(micros: 1792497600000000, clockId: 1023)`
= `3mycljfew22zz` sorts before `TID.from(micros: 1792497600000001, clockId: 0)`
= `3mycljfew2322` (micros first, then the clock). The first character of any
non-nil result is one of `234567ab`.

Its one caller outside `tid.js`, 09 `route.importRkey(sourceId, startedAt)` =
`tidFrom(Math.trunc(startedAtMs) * 1000, hash32(sourceId) & 0x3ff)` (`startedAt` a
Date, epoch ms or an ISO string, read as `startedAtMs`; FNV-1a 32-bit over the
UTF-16 code units), cross-checked here so 09's vectors and
these agree (node, scratch `imp.mjs`; the hash and the null rules are 09's):

| sourceId | startedAtMs | hash32 | clock | rkey |
|---|---|---|---|---|
| `gpx:run-morning.gpx:2026-10-20T07:00:00Z` | 1792479600000 (2026-10-20T07:00:00Z) | 122858431 | 959 | `3myc2qxaj22xz` |
| `fit:123456789` | 1792479600000 | 3087981409 | 865 | `3myc2qxaj22v3` |
| `x` | 1792479600000 | 4245442695 | 135 | `3myc2qxaj226b` |

`TID.from(micros: 1792479600000000, clockId: 0)` = `3myc2qxaj2222`; with
clock 959, 865 and 135 it gives the three rkeys above.

### 6.4 Scale (`ScaleTests`)

`toStored(value, scale)`:

| value | scale | result | why |
|---|---|---|---|
| 1.5 | 1 | 15 | |
| 2.675 | 2 | 268 | IEEE product is exactly 267.5, a tie, so up |
| 1.005 | 2 | 100 | IEEE product 100.49999999999999 |
| 0.1 + 0.2 | 1 | 3 | |
| -1.5 | 0 | **-1** | ties toward +inf |
| -2.5 | 0 | **-2** | |
| 2.5 | 0 | 3 | |
| 72.35 | 1 | 724 | product 723.5 |
| 3 | 7 | 3000000 | scale clamps to 6 |
| 3.14159 | -1 | 3 | clamps to 0 |
| 3.7 | NaN (or nil) | 4 | non-finite scale → 0 |
| 3.7 | 2.9 | 370 | trunc to 2 |
| 1e21 | 0 | `1e21` as Double; Swift `toStored` → nil (exceeds Int) | |
| `jsNumber("4.2")` | 1 | 42 | caller coerces |
| `jsNumber(.null)` | 1 | 0 | |
| `jsNumber(.string(""))` | 2 | 0 | |
| `jsNumber(nil)` / `jsNumber("abc")` | 1 | nil (JS NaN) | |
| 3.7 | `"2"` (a string scale) | 4 | `Number.isFinite("2")` is false → 0 |

The `scale:` parameter of the Swift `toStored` is `Int?`, so the rows whose
JS scale is not an integer (`NaN`, `2.9`, `-1`, `"2"`) are written as
`toStored(3.7, scale: Scale.clamp(<that value as JSONValue/Double>))`.

`fromStored(stored, scale)`: (15,1) → 1.5; (2675,2) → 26.75; (-25,1) → -2.5;
(5,0) → 5; (1234567,6) → 1.234567; (7,9) → 0.000007 (scale clamps to 6);
(`jsNumber("42")`,1) → 4.2.

`Scale.clamp`: `.int(2)` → 2; `.double(2.9)` → 2; `.string("2")` → **0**;
`.null` → 0; nil → 0; `.int(-3)` → 0; `.int(9)` → 6; `.bool(true)` → 0.

`jsRound`: 0.49999999999999994 → 0; 0.5 → 1; -0.5 → -0 (compare `== 0`);
-1.5 → -1; 1.5 → 2; -2.6 → -3.

### 6.5 JS number formatting (`JSNumberTests`)

`jsNumberString`: 5 → `5`; 1.5 → `1.5`; 0.1+0.2 → `0.30000000000000004`;
1e21 → `1e+21`; 1e-7 → `1e-7`; 1.2345678901234568e20 → `123456789012345680000`;
0.000001 → `0.000001`; 5e-7 → `5e-7`; -0 → `0`; 26.75 → `26.75`;
100/3 → `33.333333333333336`; -2.5 → `-2.5`; 1e16 → `10000000000000000`;
1.23e-18 → `1.23e-18`; 2^53 → `9007199254740992`; NaN → `NaN`; inf → `Infinity`.

`jsToFixed(x, d)`: (1.25,1) `1.3`; (0.125,2) `0.13`; (-1.25,1) `-1.3`;
(2.5,0) `3`; (1.005,2) `1.00`; (1e21,2) `1e+21`; (-0.001,2) `-0.00`;
(-0,2) `0.00`; (0.5,0) `1`; (-0.5,0) `-1`; (1.45,1) `1.4`; (8.345,2) `8.35`;
(1e-10,3) `0.000`; (123.456,0) `123`; (-1e21,1) `-1e+21`.

### 6.6 Dates (`JSDateTests`, K1.1)

`LocalDay.string(from:cal:)`:

| instant (UTC) | America/Los_Angeles | Europe/London | Asia/Tokyo | Pacific/Kiritimati | Australia/Lord_Howe |
|---|---|---|---|---|---|
| 2026-10-20T23:30:00.000Z | 2026-10-20 | 2026-10-21 | 2026-10-21 | 2026-10-21 | 2026-10-21 |
| 2026-03-29T00:30:00.000Z | 2026-03-28 | 2026-03-29 | 2026-03-29 | 2026-03-29 | 2026-03-29 |
| 2026-10-25T00:59:59.999Z | 2026-10-24 | 2026-10-25 | 2026-10-25 | 2026-10-25 | 2026-10-25 |
| 2026-01-01T00:00:00.000Z | 2025-12-31 | 2026-01-01 | 2026-01-01 | 2026-01-01 | 2026-01-01 |

Also: local 2026-01-05 00:00:00 → `2026-01-05`; local 2026-12-31 23:59:59 →
`2026-12-31`; a local date in year 999 → `999-01-01` (unpadded). Gregorian
guard: the result is identical when the process `Locale`/`Calendar.current`
is Japanese or Buddhist (construct the function's calendar explicitly; test by
passing a non-Gregorian calendar to any helper that accepts one and asserting
the helper ignores it).

`ISOTime.string`: 1792497600.0 → `2026-10-20T12:00:00.000Z`;
1792497600.9999 → `2026-10-20T12:00:00.999Z` (never rounded up); 0 →
`1970-01-01T00:00:00.000Z`.

`JSDate.parse` (zone Europe/London): `2026-10-20` → 2026-10-20T00:00:00.000Z;
`2026-10-20T00:00:00` → 2026-10-19T23:00:00.000Z; `2026-10-20T12:00:00.123456Z`
→ 12:00:00.123Z; `2026-10-20T12:00:00+02:00` → 10:00:00.000Z;
`2026-10-20T12:00Z` → 12:00:00.000Z; `2026-10-20T12:00:00.5Z` → 12:00:00.500Z;
`2026-10-20T12:00:00z` → 12:00:00.000Z; `nope` → nil; `2026-02-30` → nil (Swift
choice). As built also: `2026-10-20t12:00:00Z` → 12:00:00.000Z; `T24:00:00`
→ 2026-10-20T23:00:00.000Z (local) and `T24:00:00.000Z` → 2026-10-21T00:00:00.000Z;
`T24:00:01Z`, `12:00:00.Z` and `+24:00` → nil, `-23:59` accepted; the spring
gap `2026-03-29T01:30:00` → 01:30:00.000Z and the repeated hour
`2026-10-25T01:30:00` → 00:30:00.000Z; `2026-10-20T12:00:00+0200`,
`2026-10-20 12:00:00`, `2026-10`, `999-01-01T00:00:00Z` → nil. K1.1 pinned
`+002026-10-20` → nil; C-115 turned that row into 2026-10-20T00:00:00.000Z,
and C-115 and C-116 added 4.13's tables (`parseMs`, `.gpx`,
`ISOTime.string(ms:)`; built 2026-12-17). `ISOTime.string` extended rows (built):
-62198755200000 ms → `-000001-01-01T00:00:00.000Z`, 253402300800000 ms →
`+010000-01-01T00:00:00.000Z`.

### 6.7 Space URIs (`SpaceURITests`)

| uri | isSpace | parse (authority, type, skey, spaceUri, did, collection, rkey) | spaceOf | rkeyOf | shortLabel |
|---|---|---|---|---|---|
| `at:space/did:plc:me/app.ethogram.personal/self` | true | (did:plc:me, app.ethogram.personal, self, same uri, nil, nil, nil) | same uri | nil | `personal` |
| `at:space/did:plc:me/app.ethogram.group/3kgrp/did:plc:you/app.ethogram.number/3krec` | true | (did:plc:me, app.ethogram.group, 3kgrp, `at:space/did:plc:me/app.ethogram.group/3kgrp`, did:plc:you, app.ethogram.number, 3krec) | `at:space/did:plc:me/app.ethogram.group/3kgrp` | `3krec` | `group · 3kgrp` |
| `at://did:plc:me/app.ethogram.number/3krec` | false | nil | nil | `3krec` | `""` |
| `at:space/`, `at:space/did:plc:me`, `at:space/did:plc:me/app.ethogram.group` | **true** | nil (too few parts) | nil | nil | `""` |
| `at:space/did:plc:me/app.ethogram.group/3kgrp/did:plc:you`, `…/did:plc:you/app.ethogram.number`, `…/3krec/x`, `at:space/did:plc:me/app.ethogram.group/3kgrp/` | true | nil (4, 5, 7 and 4 parts) | nil | nil | `""` |
| `at:space/did:plc:me//x`, `at:space/did:plc:me/a/b/did:plc:you//r` | true | nil (an empty part) | nil | nil | `""` |
| `at:space/alice.test/app.ethogram.group/3kgrp`, `at:space/did:plc:me/a/b/alice.test/c/r`, `at:space/did:PLC:me/a/b`, `at:space/did:plc:me\n/a/b` | true | nil (no DID) | nil | nil | `""` |
| `at:space/did:web:x.test%3A8080/a/b` | true | (did:web:x.test%3A8080, a, b, same uri, nil, nil, nil) | same uri | nil | `a · b` |
| `at:/space/did:plc:me/a/b` | false | nil | nil | `b` | `""` |
| `AT:SPACE/did:plc:me/a/b` | false | nil | nil | nil | `""` |
| the alpha's `at://did:plc:me/space/app.ethogram.group/3kgrp` | false | nil | nil | `3kgrp` | `""` |
| the alpha's `…/3kgrp/did:plc:you/app.ethogram.number/3krec` | false | nil | nil | `3krec` | `""` |
| `did:plc:me` | false | nil | nil | nil | `""` |
| `at://` | false | nil | nil | nil | `""` |
| `""` / nil | false | nil | nil | nil | `""` |
| `at://did/c/` | false | nil | nil | `""` (empty string) | `""` |

Computed with Node 22 over `src/utils/spaceUri.js` (2026-12-27). `isAtURI` is
true of every row but `at:/space/…`, `AT:SPACE/…`, `did:plc:me`, `""` and nil.

`rkeyOf` public-form extras: `at://did/c/r` → `r`; `at://did/c` → nil;
`a/b/c/d/e` → `e` (no `at://` check); `x` → nil.
`build(authority:type:skey:)`: (did:plc:me, app.ethogram.personal, self) →
`at:space/did:plc:me/app.ethogram.personal/self`; ("", x, y) → nil.
`buildRecord(...)`: (personal space uri, did:plc:me, app.ethogram.entry,
3kabc) → `at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.entry/3kabc`;
(nil, a, b, c) → nil.
`sameRepo`: ("a","a") true; (nil,nil) true; ("a",nil) false; (nil,nil from
undefined objects) true; ("", nil) true; (`"\u{e9}"`, `"e\u{301}"`) false;
(`"\u{212a}"`, `"K"`) false.
Code units, not characters (3.4; Node 22): `at:space\u{301}/did:plc:x/a/b` → not
a space URI, `rkeyOf` nil, label `""`; `at:space/\u{301}did:plc:x/a/b` → one that
doesn't parse; `at:space/did:plc:x/a\u{301}/b` → parse (did:plc:x, `a\u{301}`, b,
same uri, nil, nil, nil), label `a\u{301} · b`; `at://x/c/\u{301}` → `rkeyOf`
`\u{301}`; parsed strings keep their code units (no normalization).
`canReference`: (nil, public uri) true; (nil, group record uri) false;
(group space uri G, record in G) true; (G, record in another space) false;
(G, public uri) true.
`namesSpace`: `.string(group record uri)` true; `{"a":[1,{"b":"at:space/did:plc:x/t/k"}]}`
true; `{"members":["at://did/c/r"]}` false; `.null` false; `[]` false. Depth:
the space URI string wrapped in N single-key objects (`{"a":{"a":…"at:space/did:plc:x/t/k"}}`)
→ true for N = 0, 1, 16, 17 and **false for N = 18** (objects deeper than 16 are
not entered; a string is checked at any depth).
`inferSpace`: (collection entry, `{tracker: <personal-space tracker uri>}`) →
the personal space uri; (collection `app.ethogram.dashboard.widget`,
`{tracker: <space uri>}`) → nil (personal declares no widget); (comment,
`{subject: <personal-space uri>}`) → nil; (comment, `{subject: <group-space uri>}`)
→ group space; (entry, `{tracker: "at://did/c/r", challenge: <group uri>}`) →
group space (first field without a space is skipped); (entry,
`{tracker: <personal uri>, challenge: <group uri>}`) with collection comment →
nil (stops at the first field that names a space).
`opKey`: (did:plc:me, app.ethogram.entry, r1) → `did:plc:me::app.ethogram.entry::r1`;
with space S → `did:plc:me::S::app.ethogram.entry::r1`.

**The private parts (`ddecb23`).** Node over `spaceUri.js` and the store's
`namesSpace`, `canReference` and `inferSpace` copied out of `trackerStore.js`
at HEAD (scratch `leak.mjs`). P = `at:space/did:plc:me/app.ethogram.personal/self`,
G = `at:space/did:plc:me/app.ethogram.group/3kgrp`. The `SpaceURI`
rows belong to `SpaceURITests`; the leak rows to 02's `LeakRuleTests` (the
helpers moved to `Store/Pure/LeakRule.swift`, C-28), listed here because they
pin the model's direction rule (3.4).

- `buildRecord(P, did:plc:me, app.ethogram.entryPart, 3kabc)` →
  `at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.entryPart/3kabc`;
  `rkeyOf` of it → `3kabc`.
- `parse` of `buildRecord(P, did:plc:me, app.ethogram.folderPart, 3kfol)` →
  (did:plc:me, app.ethogram.personal, self, P, did:plc:me,
  app.ethogram.folderPart, 3kfol).
- `inferSpace(app.ethogram.entryPart, {entry: <public entry>, tracker: <public dataset>, fields: []})`
  → nil (a part's destination is never inferred: the store names it, 3.4);
  with `tracker` a personal-space tracker → P; with `tracker` a tracker in G
  → nil (G does not declare `entryPart`).
- `inferSpace(app.ethogram.folderPart, {folder: <public folder>, members: [<public>, <personal-space tracker>]})`
  → nil (`members` is not a parent field); with `{tracker: <personal-space tracker>}` → P.
- `namesSpace` of that folderPart value → true (so a `folderPart` must only
  ever go to P); of `{entry: <public entry>, tracker: <public dataset>, fields: [{key: "hr", value: 150}]}` → false.
- `canReference(P, <public entry>)` → true (a part may name its public
  entry); `canReference(nil, <personal-space tracker>)` → false (a public
  folder may not name it); `canReference(P, <personal-space tracker>)` → true.

### 6.8 Kinds (`KindsTests`)

Predicates per substrate (`usesDayRkey`, `usesTidRkey`, `isConnectable`,
`isChallengeEligible`, `canAttachImages`):

| substrate | day | tid | connectable | challenge | images |
|---|---|---|---|---|---|
| number | T | F | T | T | F |
| time | F | T | F | T | F |
| list | F | T | F | T | T |
| dataset | F | T | F | T | T |
| game | F | T | F | T | F |
| project | F | F | F | T | F |
| unknown (`"bogus"` / nil) | F | F | F | F | F |

`substrateOf` legacy: `{kind:"list"}` → list; `{substrate:"time", kind:"list"}` → time; nil → nil.
`hasActiveGoal`: `{goal:{type:"streak"}}` T; `{goal:{}}` F; `{}` F; nil F;
`{goal:{type:null}}` F; `{goal:{type:"frobnicate"}}` **T**.
`goalsForInput`: (number, toggle) `[none, streak, reach, limit]`; (number,
timer) `[none]`; (time, clock) `[none, streak, reach, limit]`; (list, choice)
`[none, streak, reach]`; (dataset, form) `[none, streak, reach, range, limit]`;
(game, scorecard) `[none, streak, reach]`; (project, nil) `[]`; (project, "x")
`[]`; ("bogus", "x") `[none]`; (number, nil) `[none]`.
`Kinds.presetCatalog.map(\.id)` = `[yesno, counter, measurement, rating, stopwatch, choice, textlog, multifield, game, project]`;
`Kinds.inputMethods[.number]` = `[toggle, counter, value, rating]`;
`Kinds.substrateMeta[.game]?.label` = `Games`;
`Kinds.inputMethodMeta[.rating]?.blurb` = `1–5 / mood` (U+2013).
The `TrackerCollection` and `Substrate` rows below are built in
`CollectionsTests` (with `TrackerCollection.appCollections`), not
`KindsTests`.
`TrackerCollection.allCases.map(\.nsid)` equals the 25 values of 3.1 in that
order (`ddecb23`; `entryPart` after `entry`, `folderPart` after `folder`);
`TrackerCollection.dashboardWidget.nsid` = `app.ethogram.dashboard.widget`;
`TrackerCollection(nsid: "app.ethogram.checkin")` = `.checkin` and
`(nsid: "app.ethogram.checkins")` = `.checkins`;
`TrackerCollection(nsid: "app.ethogram.entryPart")` = `.entryPart` and
`(nsid: "app.ethogram.folderPart")` = `.folderPart`;
`Substrate.allCases.map(\.collection.nsid)` = the six tracker NSIDs in order.
`allCases.filter(\.isSpaceOnly)` = `[.entryPart, .folderPart]`; neither is a
singleton nor has a substrate. `allCases.filter { !$0.isSpaceOnly }.map(\.nsid).sorted()`
(code-unit order) equals `backend/lib/scopes.js` `APP_COLLECTIONS`, 23 NSIDs,
and the two space-only cases equal its `SPACE_ONLY_COLLECTIONS` (node over
`git show HEAD:backend/lib/scopes.js`, scratch `appcol.mjs`): `app.ethogram.block`, `…challenge`,
`…challengeParticipant`, `…checkin`, `…checkins`, `…comment`, `…dashboard`,
`…dashboard.widget`, `…dataset`, `…entry`, `…folder`, `…follow`, `…game`,
`…like`, `…list`, `…number`, `…preferences`, `…profile`, `…progress`,
`…project`, `…referral`, `…time`, `…timer`.

### 6.9 Spaces constants (`SpacesTests`)

`policyLabel`: `SpacePolicy.personal` → `Only you`; `.member()` → `Members
only`, with `publicRead` → `Anyone`; `.managed("did:web:x")` → `App-decided`;
`{"$type":"org.atgrp.policy"}` → `By role`, with `publicRead` → `Anyone`; `{}`,
nil and the alpha's `com.atproto.simplespace.defs#publicPolicy` → `Unknown`.
The three policies equal what the web's `POLICY` prints (node, `fe7dc45`).
`spaceAcceptsCollection`: (personal, comment) F; (group, comment) T; (personal,
entry) T; ("nope", entry) F; (personal, timer) F; since `ddecb23` (node,
scratch `reg.mjs`): (personal, entryPart) T; (personal, folderPart) T; (group,
entryPart) F; (group, folderPart) F; (personal, challenge) F; ("nope",
entryPart) F. `SpaceType.personal.collections.count` = 10, `.group` = 11.
`SpaceType.personal.collections` / `.group.collections` equal the lexicon
`collections` arrays byte for byte (if the lexicon JSON is bundled as a test
resource, assert against it directly). `SpaceCopy.notEncrypted` equals the
3.15 string exactly: 143 UTF-16 units, 145 UTF-8 bytes, one U+2019 and no
U+2014 (computed with node from `src/constants/spaces.js` at `71efad6`, and
again at `ddecb23`, `2ac5180` and `fe7dc45`: unchanged). `SpaceCopy.beta`
equals 3.15's (it was `alpha` until `fe7dc45`; `SpacesTests` asserts it).
`policyLabel` of `{"$type": 5}` (a truthy non-string) → `Unknown`, as the JS.

### 6.10 Ordering (`RecordOrderTests`)

`byEntryTime` on entries (date, createdAt) [(`2026-10-02`, `…10-02T09:00`),
(`2026-10-01`, `…10-01T20:00`), (`2026-10-01`, `…10-01T08:00`), (nil, `z`),
(`2026-10-01`, nil)] sorts to [(nil, `z`), (`2026-10-01`, nil),
(`2026-10-01`, `…T08:00…`), (`2026-10-01`, `…T20:00…`), (`2026-10-02`, …)].

`byOccurrence` on (date, startedAt, rkey) [(`2026-10-02`, `a`, `x`),
(`2026-10-01`, `…T20:00:00Z`, `evening-2026-10-01-1`), (`2026-10-01`,
`…T07:00:00Z`, `morning-2026-10-01-1`), (`2026-10-01`, `…T07:00:00Z`,
`a-2026-10-01-1`)] → rkeys `[a-2026-10-01-1, morning-2026-10-01-1, evening-2026-10-01-1, x]`.

`jsLocaleCompare` (sign): (`ab`,`aB`) -1; (`a`,`A`) -1; (`B`,`a`) 1; (`Z`,`a`)
1; (`2026-10-20T08:00:00+01:00`, `2026-10-20T08:00:00.000Z`) **1**; (`x10`,`x9`)
-1; (`""`, `a`) -1; (`abc`, `ab`) 1; (`2026-10-20`, `2026-10-20T00:00:00.000Z`)
-1; (`_`, `-`) -1; (`a-b`, `ab`) -1; (`3kabc`, `3kAbc`) -1;
(`morning-2026-10-01-1`, `evening-2026-10-01-1`) 1; (`x-2026-10-01-10`,
`x-2026-10-01-9`) -1; (`é`, `f`) -1; (`a b`, `ab`) -1.

`stableSorted`: equal keys keep input order (sort 5 trackers with identical
`updatedAt` by `byNewest`; order unchanged).

### 6.11 `projectPercent` (`RecordBuilderTests`)

| milestones | resolveDone | result |
|---|---|---|
| `[]` | | 0 |
| `[{done:true},{done:false}]` | | 0.5 |
| `[{done:true,weight:3},{done:false,weight:1}]` | | 0.75 |
| `[{trackerUri:"u"},{done:true}]` | none | 0.5 |
| same | `{ _ in true }` | 1 |
| same | `{ _ in nil }` | 0.5 |
| `[{done:true,weight:0},{done:false,weight:2}]` | | 0.3333333333333333 (weight 0 → 1) |
| project nil | | 0 |
| `[{done:true,weight:-1},{done:false,weight:1}]` | | 0 (the total is 0) |
| `[{done:"yes",weight:2.5},{done:0,weight:true}]` | | 0.7142857142857143 (a truthy non-number weight is `Number(w)`: `true` → 1) |
| `[{trackerUri:"",done:true}]` | | 1 (an empty `trackerUri` is not linked) |
| `milestones: {}` (not an array) | | 0 |
| `[{trackerUri:"u",done:true}]` | `{ _ in false }` | 0 |

The last five rows are the built `projectPercentEdges` (Node 22 at `2ac5180`).

### 6.12 Record builders (`RecordBuilderTests`; compare with `.sortedKeys`)

`numberEntry(trackerUri: "at://did:plc:abc/app.ethogram.number/3kabc", date: "2026-10-20", value: 15, note: nil, visibility: .public, now: "2026-10-20T08:00:00.000Z")`
→ `{"$type":"app.ethogram.entry","createdAt":"2026-10-20T08:00:00.000Z","date":"2026-10-20","tracker":"at://did:plc:abc/app.ethogram.number/3kabc","trackerKind":"number","value":15,"visibility":"public"}`
(rkey `2txl73lyvcvk5`). With `note: ""` → no `note` key. With `note: "  "` →
`"note":"  "` (the service does not trim; JS `if (note)`).

`appendedEntry` list: `(T, .list, "2026-10-20", note: "Planted tomatoes", title: "", choice: nil, fields: nil, images: [], .unlisted)`
→ keys exactly `$type, tracker, trackerKind:"list", date, visibility:"unlisted", createdAt, value:1, note`
(no `title`, no `images`).
`appendedEntry` dataset: `(T, .dataset, "2026-10-20", fields: [{key:"reps",value:10},{key:"weight",value:625}])`
→ has `fields` (2 items), **no `value` key** (`hasValueKey == false`), `trackerKind:"dataset"`.
`appendedEntry` with `fields: []` → no `fields` key.

`stripLinkedDone([{id:"a",title:"A",done:true,doneAt:"X"}, {id:"b",title:"B",trackerUri:"U",done:true,doneAt:"Y",order:1}, "junk", null])`
→ `[{id:"a",title:"A",done:true,doneAt:"X"}, {id:"b",title:"B",trackerUri:"U",order:1}, "junk", null]`.

`toggledMilestones(ms, id:, now: N)`: manual `{id:"a",done:false}` →
`{id:"a",done:true,doneAt:N}`; manual `{id:"a",done:true,doneAt:"X"}` →
`{id:"a",done:false}` (doneAt removed); linked `{id:"b",trackerUri:"U"}` →
unchanged; unknown id → array unchanged.

`serviceTracker(.number, fields: {name:"Run", inputMethod:"value"}, now: N)` →
`{$type: app.ethogram.number, visibility: "unlisted", name: "Run", inputMethod: "value", createdAt: N, updatedAt: N}`;
with `fields.visibility = "public"` → `visibility: "public"` (fields win).
`updatedTracker(existing {…, "futureKey": 1, goal: {...}}, .number, fields: removing "goal", now: N2)`
→ `futureKey` kept, `goal` absent, `$type` re-stamped, `updatedAt: N2`, `createdAt` unchanged.

### 6.13 Lens round trips (`LensRoundTripTests`)

1. **Unknown and off-lexicon keys survive an edit.** Decode
   `{"$type":"app.ethogram.number","name":"Run","inputMethod":"value","unit":"km","scale":1,"visibility":"public","createdAt":"2026-10-01T08:00:00.000Z","share":{"enabled":true,"every":3,"trigger":"goal","futureShareKey":7},"goal":{"type":"reach","aggregation":"sum","targetValue":4000,"futureGoalKey":"x"},"futureField":{"a":[1,2,{"b":null}]}}`
   as `TrackerValue`. Typed: `name == "Run"`, `unit == "km"`, `scale == 1`,
   `share?.trigger == .goal`, `share?.every == 3`, `goal?.type == .reach`,
   `goal?.targetValue == 4000`, `goal?.isActive == true`. Set `unit = "mi"`;
   re-encode with `.sortedKeys`: identical to the input (itself decoded and
   re-encoded with `.sortedKeys`, since the literal above is not key-sorted)
   except `"unit":"mi"`
   (the `null`, `futureField`, `futureShareKey`, `futureGoalKey` all present).
2. **Mistyped value.** `"scale":"2"` → `scale == nil`, `effectiveScale == 0`,
   re-encode keeps `"scale":"2"`; after `scale = 3` it is `3`.
3. **Unknown enum value.** `"inputMethod":"hologram"` → `inputMethod == nil`,
   re-encode keeps `"hologram"`; `Kinds.goalsForInput(substrate: "number", inputMethod: "hologram") == [.none]`.
4. **Active goal by presence.** `goal {"type":"frobnicate"}` → `type == nil`,
   `isActive == true`; `{}` → false; `{"type":null}` → false.
5. **Removal, not empty.** `merged(with: RecordPatch(removing: ["goal"]))` →
   no `goal` key (not `{}`, not `null`); `RecordPatch(removing:)` compiles
   because `values` defaults to `[:]` (4.3). `var p = RecordPatch();
   p.set("goal", nil as Goal?)` gives the same result (`set` is `mutating`, so
   not on the temporary `RecordPatch()`). `touches("goal") == true`.
6. **Dataset entry has no value.** An `EntryValue` built from
   `{"tracker":"T","trackerKind":"dataset","date":"2026-10-20","fields":[{"key":"reps","value":10}],"visibility":"unlisted","createdAt":"N"}`
   has `hasValueKey == false` and re-encodes without `value`.
7. **Integers stay integers.** `{"value":1.0}` decodes as `.int(1)` and
   encodes as `1`; `{"value":1.5}` stays `.double(1.5)` and `value == nil`.
8. **Quick log wire shape.** `quickLog.items =
   [{"type":"folder","id":"f1","name":"AM","items":[{"type":"tracker","uri":"at://a/b/c","size":"square"}]},{"uri":"at://x/y/z","size":"full","presetId":"p1"},{"type":"tracker"},"junk"]`
   → typed `items` has 2 elements: `.folder` (id `f1`, 1 tracker of size
   `.square`) and `.tracker` (uri `at://x/y/z`, `effectiveTap == "p1"`); the raw
   array still has 4 until a typed setter writes it.
9. **Blob refs.** `{"$type":"blob","ref":{"$link":"bafkreiabc"},"mimeType":"image/jpeg","size":12345}`
   → `cid == "bafkreiabc"`, round-trips byte-identical; `{"ref":"bafkreixyz"}`
   → `cid == "bafkreixyz"`.
10. **Linked by truthiness.** milestone `{"id":"m","title":"T","trackerUri":""}`
    → `isLinked == false`; `trackerUri:"at://…"` → true.
11. **Legacy cached tracker.** `RepoRecord` (`TrackerRef`, 4.4) from
    `{"kind":"list","uri":"at://did/app.ethogram.list/r","rkey":"r","value":{"name":"x"}}`
    → `substrate == .list`; with no `kind` but `value.$type == "app.ethogram.game"`
    → `.game`; with neither but `uri == "at://did/app.ethogram.time/r"` → `.time`.
    Built in `LensRoundTripTests` with 4.4's whole chain (a `collection` key
    first, an invalid `substrate` or `kind` skipped, a missing `uri` rebuilt
    from `.trackerDid`, a missing `rkey` from the URI, a null `value` read as
    `{}`).
12. **Null is kept.** `{"name":"x","color":null}` round-trips with
    `"color":null`; `color == nil`; `write("color", nil as String?)` removes the key.
13. **Defaults are not written.** A freshly built `TrackerValue()` with only
    `name` set encodes to `{"name": ...}`: no `visibility`, `scale`,
    `engagement`, etc.; `effectiveVisibility == .unlisted`.
14. **Every lexicon example.** For each of the 25 record lexicons (`ddecb23`:
    `entryPart` and `folderPart` included), build a
    maximal record (every declared key set) from the field tables in section 2,
    decode it with the matching lens, re-encode, and assert byte equality with
    `.sortedKeys`; then assert each typed getter returns the value set. As
    built (`LensRoundTripTests.item14EveryLexiconExample`), the records are
    generated from the lexicon JSON itself through the C-51 reader
    (`Support/Lexicons.swift`, walking up from `#filePath`), covering every
    def, every getter and every setter key, gated `.enabled(if: insideRepo)`
    so the suite still runs from a package copy without the repo.

Since `ddecb23` (P = `at:space/did:plc:me/app.ethogram.personal/self`;
every JSON below is a node print of the HEAD function named, scratch
`shapes.mjs`, `TZ=Europe/London`):

15. **A workout tracker.** `TrackerValue` from
    `{"$type":"app.ethogram.dataset","name":"Running","inputMethod":"form","entryMode":"workout","sport":"run","routes":{"visibility":"public"},"fields":[{"key":"distance","label":"Distance","type":"number","unit":"m","scale":3,"dimension":"distance","unitOverride":"mi"},{"key":"moving","label":"Moving time","type":"duration","unit":"s","scale":0},{"key":"hr","label":"Heart rate","type":"number","unit":"bpm","scale":0,"visibility":"private"}],"metrics":[{"key":"week-distance","label":"This week","basis":"field","field":"distance","aggregation":"sum","period":"week","goal":{"type":"reach","targetValue":20000000,"direction":"increase"}},{"key":"pace","label":"Pace","basis":"ratio","field":"moving","over":"distance","aggregation":"mean","period":"month"}],"visibility":"public","createdAt":"2026-10-01T08:00:00.000Z"}`:
    `formEntryMode == .workout`, `effectiveFormEntryMode == .workout`,
    **`entryMode == nil`** (the game getter does not know "workout") while
    `entryModeRaw == "workout"`; `sport == .run`; `routes?.visibility == .public`;
    `fields?[0].dimension == .distance`, `fields?[0].unitOverride == "mi"`,
    `fields?[0].ownVisibility == .public`, `fields?[2].visibility == .private`;
    `metrics?.count == 2`, `metrics?[1].basis == .ratio`, `metrics?[1].over == "distance"`,
    `metrics?[0].goal?.targetValue == 20000000`. Round-trips byte-identical
    with `.sortedKeys`. Set `sport = .ride`: only `"sport"` changes.
16. **Unknown Phase 8 strings stay.** The same with `"sport":"kayak"`,
    `"entryMode":"relay"`, `"routes":{"visibility":"friends"}` and a field
    `"visibility":"secret"`, `"dimension":"luminance"`: `sport == nil`,
    `sportRaw == "kayak"`, `formEntryMode == nil`, `effectiveFormEntryMode == .generic`,
    `routes?.visibility == nil`, `routes?.visibilityRaw == "friends"`,
    `fields?[0].visibility == nil`, `ownVisibility == .public`,
    `dimension == nil`, `dimensionRaw == "luminance"`; re-encode keeps every
    raw string.
17. **A measured number tracker.** `{"$type":"app.ethogram.number","name":"Water","inputMethod":"value","unit":"ml","scale":1,"dimension":"volume","unitOverride":"fl oz","createdAt":"N"}`
    → `dimension == .volume`, `unitOverride == "fl oz"`, and
    `MeasureUnit(rawValue: unitOverride!) == .flOz`; with `"unitOverride":"°F"`
    (U+00B0) → `"°F"` round-trips as the two characters, UTF-8 `C2 B0 46`.
18. **An imported workout entry.** `EntryValue` from the `value` of the
    joined row below with its `fields` set to the two public values and
    `"route":{"polyline":"kviyHviWkCbkB{JkjC","trimmed":500}` added:
    `route?.polyline == "kviyHviWkCbkB{JkjC"`, `route?.trimmed == 500`,
    `auto == true`, `hasValueKey == false`, `hasFieldsKey == true`. With
    `"fields":[]` → `fields == []` (not nil), `hasFieldsKey == true`, and it
    re-encodes as `"fields":[]`.
19. **The entry part.** `EntryPartValue` from
    `{"$type":"app.ethogram.entryPart","entry":"at://did:plc:me/app.ethogram.entry/3mycljfew222b","tracker":"at://did:plc:me/app.ethogram.dataset/3kdat","fields":[{"key":"hr","value":152}],"route":{"polyline":"kviyHviWkCbkB{JkjC"},"createdAt":"2026-10-20T08:00:00.000Z"}`
    (08 `fieldPrivacy.partFor`, a new part): `entry`, `tracker` as written,
    `fields?.first?.key == "hr"`, `fields?.first?.value == 152`,
    `route?.trimmed == nil`, `updatedAt == nil`. The route-only part (same
    with `"fields":[]`) gives `fields == []`. The edited part (`partFor` with
    that part as prior, now `2026-10-21T09:00:00.000Z`, hr 150) is the same
    with `"value":150` and `"updatedAt":"2026-10-21T09:00:00.000Z"` after
    `createdAt`. Each round-trips byte-identical; the collection's NSID is
    `TrackerCollection.entryPart.nsid`.
20. **The folder part.** `FolderPartValue` from
    `{"$type":"app.ethogram.folderPart","folder":"at://did:plc:me/app.ethogram.folder/3kfol","members":["at://did:plc:me/app.ethogram.number/3kpub","at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/3knum","at://did:plc:me/app.ethogram.challenge/3kch"],"createdAt":"2026-10-20T08:00:00.000Z","updatedAt":"2026-10-20T08:00:00.000Z"}`
    (08 `areas.folderPartFor`): `members?.count == 3`, `members?[1]` is a
    space URI (`SpaceURI.isSpace`), `createdAt == updatedAt`. Round-trips
    byte-identical.
21. **A joined row from the snapshot.** `RepoRecord(persisted:defaultCollection: "app.ethogram.entry", did: "did:plc:me")` over
    `{"uri":"at://did:plc:me/app.ethogram.entry/3mycljfew222b","cid":"bafyx","rkey":"3mycljfew222b","value":{"$type":"app.ethogram.entry","tracker":"at://did:plc:me/app.ethogram.dataset/3kdat","trackerKind":"dataset","date":"2026-10-20","startedAt":"2026-10-20T07:00:00.000Z","endedAt":"2026-10-20T07:52:10.000Z","fields":[{"key":"distance","value":10200000},{"key":"moving","value":3130},{"key":"hr","value":152}],"visibility":"public","auto":true,"createdAt":"2026-10-20T07:00:00.000Z"},"part":{"uri":"at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.entryPart/3mycljfew222b","cid":null,"rkey":"3mycljfew222b","space":"at:space/did:plc:me/app.ethogram.personal/self","value":{"$type":"app.ethogram.entryPart","entry":"at://did:plc:me/app.ethogram.entry/3mycljfew222b","tracker":"at://did:plc:me/app.ethogram.dataset/3kdat","fields":[{"key":"hr","value":152}],"route":{"polyline":"kviyHviWkCbkB{JkjC"},"createdAt":"2026-10-20T08:00:00.000Z"},"entryFields":[{"key":"distance","value":10200000},{"key":"moving","value":3130}]}}`
    (08 `fieldPrivacy.joinPart`): `collection == "app.ethogram.entry"`,
    `entry.fields?.count == 3` (the merged row), `part?.rkey == rkey`,
    `part?.cid == nil`, `part?.space == P`, `part?.entryFields?.count == 2`,
    `part?.lens.route?.polyline == "kviyHviWkCbkB{JkjC"`. Encode then decode
    gives an equal `RepoRecord`; the encoded `part` has no `cid` key and keeps
    `entryFields`. The same row with `"entryFields":null` decodes
    `part?.entryFields == nil` and encodes `"entryFields":null`. A row without
    `part` decodes `part == nil` and encodes no `part` key. (Unjoining it, 08
    `fieldPrivacy.unjoinRow`, gives the entry with the two public fields and
    the part value above: 08's vector, not this suite's.)
22. **Templates and preferences.** `ChallengeTemplate` from
    `{"inputMethod":"form","entryMode":"workout","sport":"ride","dimension":"distance","fields":[{"key":"distance","label":"Distance","type":"number","unit":"m","scale":3,"dimension":"distance"}]}`
    → `entryMode == .workout`, `sport == .ride`, `dimension == .distance`,
    `fields?[0].dimension == .distance`; `templateKeys` equals `TEMPLATE_KEYS`
    (`["inputMethod","unit","scale","dimension","rating","vocabulary","categories","fields","rollups","milestones"]`).
    `PreferencesValue` with `"units":"imperial"` → `.imperial`;
    `"metric"` → `.metric`; `"nautical"` → nil, `unitsRaw == "nautical"`,
    kept on re-encode; absent → nil (never written by a default).

Since `42a9fe7` (#177, P9.2, P9.3; the goal is a node print of
`goalForm.goalFromForm`, scratch `goalshape.mjs`, `TZ=Europe/London`):

23. **A goal with a plan.** `TrackerValue` from
    `{"$type":"app.ethogram.list","name":"Books","inputMethod":"note","visibility":"public","createdAt":"2026-01-01T09:00:00.000Z","goal":{"type":"reach","basis":"count","targetValue":24,"deadline":"2026-12-31T12:00:00.000Z","checkpoints":[{"value":6},{"value":12,"date":"2026-06-30T12:00:00.000Z","name":"Halfway"}],"countFrom":"start","startDate":"2026-01-01T12:00:00.000Z"}}`:
    `goal?.startDate == "2026-01-01T12:00:00.000Z"`, `countFrom == .start`,
    `countFromRaw == "start"`, two checkpoints (`[0]` only `value` 6; `[1]`
    12, `date` `2026-06-30T12:00:00.000Z`, `name` `Halfway`); round-trips
    byte-identical with `.sortedKeys`. Setting `checkpoints?[1].name` changes
    that key only; `countFrom = nil` removes the key (never null). With
    `"countFrom":"since"`, a checkpoint `{"value":"6","futureCheckpointKey":true}`
    and `"startDate":20260101`: `countFrom == nil`, `countFromRaw == "since"`,
    `startDate == nil`, `checkpoints?[0].value == nil`, and every raw value
    kept on re-encode. `checkpoints` `[{"value":3},"x",null]` reads one
    checkpoint and keeps three until a typed set writes `[{"value":3}]`. A
    challenge's goal reads nil for all three.

### 6.14 Lexicon fixtures (`LexiconFixtureTests`, over `<repo>/lexicons`)

The suite reads the repo's `lexicons/*.json` in place, found by walking up
from `#filePath` (C-51), so it is no longer optional and needs no copied
resources. It ports `scripts/validate-lexicons.js` at `42a9fe7` (which
prints `All 27 lexicons OK.`) check for check, then adds the Swift-side
checks.

The script's checks:

1. **Every file:** 29 files; each `lexicon == 1`; id prefix
   `app.ethogram.`; filename `== id + ".json"`; `defs.main.type` is
   `record`, `space` or, since #184, `permission-set`
   (`app.ethogram.authFull`, what a sign-in asks for, web D-33: a `title`, a
   `detail` and `permissions` naming only `app.ethogram.*`; the app never
   names it). A record has `key` and `required ∋ createdAt`; a space
   has `key`, a non-blank `title` of at most 64 characters, no `name`, and a non-empty `collections` of NSIDs (at
   least three dot-separated parts) without `*`.
2. **Parity:** `defs.goal`, `defs.cadence` and (since `42a9fe7`)
   `defs.checkpoint` are byte-identical (`JSON.stringify` equal, none
   missing) across number, time, list, dataset, game; `defs.metric` across
   number, time, dataset. The challenge has neither
   `defs.goal.properties.checkpoints` nor `defs.checkpoint`, and no
   `defs.goal.properties.countFrom`; number's `#goal.countFrom` is a
   `string` whose `knownValues` is exactly [all, start]. Swift adds, as
   built: the challenge's `#goal` properties equal number's less
   `startDate`, `countFrom` and `checkpoints` (members, values and order;
   number's holds all three), its `#goal` without `description` and those
   three equals number's the same way, and its `#cadence` is number's
   byte for byte (2.11 item 7); and number's `#goal.checkpoints` is an
   array of `#checkpoint` with `maxLength` 12 and `#checkpoint.name` has
   `maxLength` 300 and `maxGraphemes` 60 (2.2; the caps the goal form
   reads: `goalPace.js#MAX_CHECKPOINTS`, `goalForm.js#CHECKPOINT_NAME_MAX`
   and its bytes). In Swift compare the
   decoded `JSONValue`s (key order is not significant to `JSONValue`
   equality; the script's string compare also pins key order, so compare
   the files' raw bytes of each def too, or the key arrays in file order).
   As built: compared as `OrderedJSON` values (the C-51 reader parses each
   file with `OrderedJSON.parse`), whose equality includes key order, so one
   comparison does both.
3. **Metrics:** number, time and dataset `record.properties.metrics` is
   `{type: array, maxLength: 8, items.ref: "#metric"}`; list, game and
   project have neither `defs.metric` nor `metrics`.
4. **entryPart:** `defs.main.type == record`; `required` ⊇ [entry, tracker,
   fields, createdAt]; `entry` and `tracker` are `string` with
   `format: at-uri`; `fields` is an array whose `items.ref` is
   `app.ethogram.entry#fieldValue`, with `maxLength` equal to the
   entry's `fields.maxLength` (32); `key` equals the entry's (`any`); the
   entry defines `#fieldValue`.
5. **The spaces:** personal's `collections` include `…entryPart` and
   `…folderPart`; group's include neither.
6. **Column visibility:** dataset `#field.visibility` is a `string` whose
   `knownValues` is exactly [public, unlisted, private], with no `default`
   and no `enum`; no def in challenge or game that has `key`, `label` and
   `type` properties also has `visibility`.
7. **Workouts:** dataset `entryMode` is a `string`, `knownValues` exactly
   [generic, workout], no `enum`, `default: "generic"`; dataset `sport` is a
   `string`, `knownValues` exactly [run, ride, swim, walk, hike, row], no
   `enum`, no `default`; challenge `#template.entryMode` and `#template.sport`
   the same lists with no `default`. number, time, list, game, project carry
   no `sport`; number, time, list, project no `entryMode`; game's
   `entryMode.enum` is exactly [generic, cricket].
8. **Routes:** entry `#route` is an `object` requiring `polyline`;
   `polyline` a `string` with `maxLength >= 7200`; `trimmed` an `integer`
   with `minimum: 0`; its property keys are exactly {polyline, trimmed}.
   Entry `route` is `{type: ref, ref: "#route"}`, not required. entryPart
   `route` is `{type: ref, ref: "app.ethogram.entry#route"}`, not
   required, and `fields` stays required. Dataset `routes` is
   `{type: ref, ref: "#routeSettings"}`, not required, and sits right after
   `sport` in the property order; `#routeSettings` is an `object` requiring
   `visibility`, a `string` with `knownValues` exactly [public, private], no
   `enum`, no `default`. number, time, list, game, project carry neither
   `routes` nor `defs.routeSettings`; none of number, time, list, dataset,
   game, project, challenge defines `#route`; challenge `#template` has no
   `routes` or `route`.
9. **folderPart:** `defs.main.type == record`; `required` ⊇ [folder,
   members, createdAt]; `folder` a `string` with `format: at-uri`; `members`
   an array of at-uri strings with `maxLength` equal to the folder's (1000);
   `createdAt` and `updatedAt` `datetime` strings; `key == "any"`. No folder
   record property matches `/part/i` (a public folder never names its part).
10. **The in-app copy:** each space's `collections`, in order, equals
    `SpaceType.<type>.collections.map(\.nsid)` (the script reads
    `SPACE_COLLECTIONS` out of `spaces.js` as text; Swift compares with its
    own port, 4.10): personal 10, group 11.

The Swift-side checks:

11. Every record lexicon's `main.record.properties` keys ⊆ the matching
    lens's known keys (for the six trackers, `Kinds.allowedKeys[substrate]`,
    4.7, which must then equal the lexicon's keys plus `$type` exactly), so a
    lexicon field the Swift model forgot fails here.
12. The set of record lexicon ids equals `Set(TrackerCollection.allCases.map(\.nsid))`
    (25), and the space ids equal `SpaceType.allCases.map(\.nsid)`.
13. Each open enum's `allCases.map(\.rawValue)`, in order, equals its
    lexicon `knownValues`: `MeasureDimension` (number `dimension`, dataset
    and challenge `#field.dimension` and `#rollup.dimension`, challenge
    `#template.dimension`: all six lists equal; counted with node at
    `2ac5180`, there is no seventh), `FieldVisibility`,
    `RouteVisibility`, `FormEntryMode` (dataset and template), `SportID`
    (dataset and template), `MetricBasis`, `MetricAggregation`,
    `MetricPeriod` (each from number's `#metric`, equal by item 2),
    `GoalCountFrom` (number's `#goal.countFrom`, equal by item 2; none on
    the challenge),
    `UnitSystem` (preferences `units`); `MeasureUnit.allCases.map(\.rawValue)` equals
    number's, dataset's `#field` and challenge's `#field` `unitOverride`
    lists, and both `#precision.unit` lists; `GameEntryMode.allCases` equals game's `enum`.
14. `RouteValue`'s and `RouteSettings`'s properties are exactly the def's
    keys (`polyline`, `trimmed`; `visibility`), so a new key is a test
    failure, not a silent pass-through.

### 6.15 Service behaviour with a fake `RepoAgent` (03's `TrackerServiceTests`)

These rows belong to 03's `TrackerServiceTests` (C-29: 03 owns
`TrackerService`, over a fake `RepoAgent`); they stay here as the JS
behaviour the service must keep. K1.2 built none of them.

- `loadPreferences`: fake throws `{status: 400, errorName: "RecordNotFound"}` →
  nil; `{status: 404}` → **throws**; `{status: 404, message: "Record not found"}` → nil; `{status: 400, message: "Could not locate record: at://…"}` → nil;
  `{status: 500}` → **throws**; `{status: 400, errorName: nil, message: "boom"}`
  → **throws**; found with `value: nil` → `value.raw == [:]`.
  (`errorName` is what JS reads as `e.code`: the BFF proxy answers
  `{ success: false, error: <message>, code: <XRPC error name> }` and
  `oauth-client-backend.js#_failure` sets `err.code = data.code`,
  `err.status = res.status`, `err.message = data.error`. JS never looks at a
  field called `error` on the thrown object.)
- `loadBskyProfileRecord`: `RecordNotFound` → nil; `{status: 503}` → throws; no
  request without a DID.
- `loadTrackers` follows `cursor` across 3 pages of 100/100/7 records → 207,
  `rkey` = last URI segment, `substrate` set.
- `loadAllTrackers` with `number` failing and `onError` returning one held
  tracker → result contains it; without `onError` the number slice is empty;
  final order newest first by `updatedAt || createdAt`, ties in substrate
  order.
- `loadEntries(trackerUri:)` keeps only exact `value.tracker` matches; sorted
  `byEntryTime`. `loadEntriesByTracker` drops entries without `tracker`.
- `createTracker(.number, fields)` puts at a fresh TID rkey in
  `app.ethogram.number`, record has `visibility: "unlisted"` unless
  fields set it, returned `cid` from the put response or nil.
- `updateTracker` gets then puts the merged record; unknown keys of the stored
  record survive.
- `logNumber` puts at `deterministicEntryRkey`; `deleteEntryForDate` deletes
  that same rkey.
- `mutateProject`: two concurrent mutations on the same project both land (the
  second sees the first's write); a linked row with `done:true` returned by the
  mutator is written without `done`/`doneAt`; with `space` the space
  namespace is used and the returned `uri` is the space-record form; a failing
  first mutation does not block the second.
- `toggleMilestone` on a linked id writes the record unchanged (still stamps
  `updatedAt`).

### 6.16 App name constants (`AppInfoTests`)

Computed with node from `src/constants/app.js` (the name and its length again after D-14, at `8888166c`; the tagline and the description again on 31 December 2026, when the tagline changed):

| Constant | Value | UTF-16 units |
|---|---|---|
| `AppInfo.name` (`APP_NAME`) | `Ethogram` | 8 |
| `AppInfo.shortName` (`APP_SHORT_NAME`) | `Ethogram` (equal to `name`) | 8 |
| `AppInfo.tagline` (`APP_TAGLINE`) | `Track anything in your life, alone or with friends.` | 51 |
| `AppInfo.description` (`APP_DESCRIPTION`) | `Track anything in your life, alone or with friends. Your data lives in your own account.` | 88 |

All four are ASCII only (no scalar above U+007F). `AppInfo.description ==
AppInfo.tagline + " Your data lives in your own account."`.

---

## 7. Open questions for the coordinator / owner

1. **`share` on number/list/dataset trackers.** The web writes it, the
   lexicons do not declare it. The port mirrors the web; should someone also
   add `#share` (with `trigger`) to those lexicons? (Doc-level fix, no
   behaviour change.)
2. **HealthKit provenance on entries.** Number entries are rebuilt from
   scratch by the web's `logNumber`/`editDay`, so any new key the iOS app puts
   on an entry (for example a HealthKit sample id) is lost the next time the
   web re-logs that day. A tracker-level config key (like `connection`) is
   preserved by every web update (spread merges). Recommend tracker-level
   config plus `auto: true` entries, and a decision on whether HealthKit-derived
   days count as `auto` (they would then hide manual logging on the web, as
   connections do).
3. **`1.0` → `1` normalization** of foreign numeric values on re-encode is
   semantically identical in atproto; confirm acceptable.
4. **Unicode canonical equivalence.** Swift `==` merges NFC/NFD variants that
   JS keeps apart. Recommend `utf8`-based equality only in dedupe/identity
   spots (vocabulary, categories, choice distribution keys); confirm.
5. **Optimistic `uri`.** Swift fills `uri` on optimistic entries where the JS
   leaves it undefined. No JS path depends on its absence; confirm. *Built
   that way by K1.2: `RepoRecord.uri` is always set, and decoding a JS
   optimistic entry rebuilds it from the account's DID (4.4).*
6. **Game challenges.** `isChallengeEligible(game)` is true but the challenge
   lexicons cannot carry it; the port follows the web (`CHALLENGE_SUBSTRATES`
   without game). A lexicon change would be needed to enable them anywhere.
7. **Bundling the lexicon JSON** into TrackerKit test resources (for 6.14)
   duplicates the files; alternatively the test reads `../../../lexicons` by
   relative path from the package. Pick one. *Settled by C-51 (00): the test
   reads `<repo>/lexicons` by walking up from `#filePath`; 6.14 says so.*
8. **`joinChallengeByClone` and linked template milestones.** It maps every
   template milestone to `{ ...m, done: false }` (dropping `done`/`doneAt`
   first), and the store's `createTracker` never calls `stripLinkedDone`, so a
   template milestone that carried `trackerUri` would be written as a linked
   row with `done: false`, against the invariant in 0.9. Templates built by
   `templateFromTracker` normally carry no linked rows; the port mirrors the
   web unless the owner wants the clone to strip (one-line fix on both sides).
9. **Descriptor folder description length** (2.11 item 9): the web cuts to
   3000 code units, the lexicon allows 2000 bytes / 1000 graphemes. Mirror the
   web, or clamp to the lexicon on both sides?
10. **`share` still undeclared at `ddecb23`** (item 1, 2.10; 00 I-40 (a),
    default: mirror the web): Phase 8 declared every key it added, but not
    `share` on number, list and dataset, nor `share.trigger` anywhere. The
    port still mirrors the web.
11. **The joined row on `RepoRecord`** (4.4, `ddecb23`). The JS keeps a
    joined row's part on the row (`row.part`) and persists it. This spec
    proposes one optional stored property, `RepoRecord.part: JoinedPart?`,
    for 00 §3.3, rather than a parallel map in the store; 02 and 08 must
    agree (the Update log's "For 00 and the README" carries it as a
    proposed ruling). *Built by K1.2 as proposed (C-111; 08's
    C-168 agrees); still a C-new until 00 adopts it.*
12. **`#field.unitOverride` on a challenge's `#field`** is declared but never
    written: 06 `challenge.pickTemplate` strips it. Keep the declaration
    (default, the web's), or drop it from the lexicon? No behaviour change
    either way; 2.11 item 10. Proposed as a third part of 00 I-40.

---

## Verification log

Adversarial pass against the source on 2026-10-20 (`lexicons/*.json`,
`src/constants/{kinds,spaces,features}.js`, `src/utils/{scale,tid,spaceUri}.js`,
`src/services/trackerService.js`, `docs/tracker-framework-build-spec.md`, and
the store/outbox/service/draft code this file describes: `trackerStore.js`,
`outbox.js`, `spaceService.js`, `trackerDraft.js`, `quicklog.js`, `images.js`,
`feedItem.js`, `charts.js`, `challenge.js`, `shareTriggers.js`,
`oauth-client-backend.js`, `backend/api/oauth/proxy.js`). Throwaway scripts
lived in the session scratchpad only; nothing in the repo besides this file
changed.

### What was checked (about 760 claims)

| Category | Count | How | Wrong |
|---|---|---|---|
| Lexicon fields (sections 1.1, 1.2, 2.2-2.9): type, key rule, required set, every property's type, maxLength/maxGraphemes, min/max, enum/knownValues, defaults, blob accept/maxSize, array limits; shared-def shapes identical across copies | ~280 | Script dump of all 25 files compared row by row; `#goal`, `#cadence`, `#field`, `#rollup`, `#milestone`, `#rating`, `#share`, `#reminder`, `#source` compared with descriptions stripped (all identical); lexicon descriptions grepped for the device-local / weekday / createdAt claims | 0 |
| Constants and enums (registry, `SUBSTRATE_*`, `INPUT_METHOD*`, `GOAL_TYPES`, `GOALS_FOR_INPUT`, `REACH_AGG_FOR_INPUT`, `PRESET_CATALOG`, `SPACE_*`, `POLICY`, `APP_ACCESS`, `DESTINATION`, `SHOW_PROFILE_BANNER`) | ~100 | Read in full; verbatim strings matched against the source by script (all 9 `SPACE_COPY` values, all labels/blurbs, U+2013 / U+2026 / U+2014 / U+2019 code points) | 0 |
| Test vectors re-run against the real JS (node 22): SHA-256 (8), base32 (6), `deterministicEntryRkey` (5), `deterministicRkey` (5), TID encode (8) and generator (3), `toStored` (20), `fromStored` (7), `formatStored` (12), `Math.round` (8), `String(x)` (17), `toFixed` (16), `todayLocalDate` in 5 zones (20 + 3), `toISOString` (3), `Date.parse` (14), space URI table (13 rows x 6 columns + 13 extras), kinds predicates (8 x 5), `substrateOf`/`hasActiveGoal`/`goalsForInput` (19), `policyLabel` (6), `spaceAcceptsCollection` (5), `localeCompare` signs (16) and the ASCII order string, `byEntryTime`/`byOccurrence` sorts, `projectPercent` (9) | ~330 | `node` scripts importing the repo modules; date vectors with `TZ=` per zone | 0 |
| Service behaviour with a fake agent (`createTracker` key order, visibility, error text; `logNumber`/`appendEntry` shapes for list/dataset/time; `updateTracker` merge + `$type` override; `mutateProject` FIFO, linked strip, space URI, failure isolation; `toggleMilestone`; `loadSingleton` error classification and empty value) | 17 | `node` with an in-memory agent | 1 (test-vector field name, 6.15) |
| Store and caller behaviour the spec states (create/copy/clone shapes, entry writers per substrate, connection sync, timer singleton, referral/profile/preferences/progress/check-in/occurrence writers, follow/like/block/participant rkeys and un-action rkeys, leak-rule helpers, outbox drop rule, overlay key removal, descriptor folder, quick-log normalization, widget config, share trigger, BFF error mapping) | ~45 | Read against `trackerStore.js` and the files above | 8 |
| Swift sanity (compiled with Swift 6.4.1 on Linux, Swift 6 language mode, `.iOS("18.0")`/`.macOS("15.0")`): `JSONValue` + Codable + accessors, `JSONConvertible`/`LexEnum`/`LexiconObject`/`merged(with:)`, a `TrackerValue` lens incl. `effectiveResultMode`, `TrackerCollection`/`Substrate` extensions, `Kinds.allowedKeys` (private static in a public extension), `SpacePolicy` literal, `SHA256`, `Base32`, `TID`, `TIDGenerator` (`Mutex`), `ProjectWriteQueue`, `stableSorted(by: byNewest)` with `some` parameters, `JSONDecoder` number decoding (`1.0`, `1e3`, `-0.0`, `0`, `true`, 2^64-ish), `%.80f` exactness, Swift `Regex` `\d` | 16 | `swift build` + run in the scratchpad; the Swift SHA/base32/TID output matched the JS vectors | 3 (non-escaping mutator, non-compiling `static let` shorthand, missing public inits) |

### Corrections made (old -> new)

1. **0.5** game `value`: "absent when no scoring/no data" -> adds "a `cricket`
   game always writes its points" (`withGameTotal`).
2. **0.8** "Lexicon defaults ... writers never materialize them" -> this
   layer's writers add none **except `visibility`**, which every create path
   writes (trackers, folders, dashboards, challenges, comments, entries); and
   the create flow's `buildFields` writes `inputMethod` (incl. `clock`/`form`/
   `scorecard`), number `scale` (0 for toggle/counter/rating), game `format`
   and `scoring.aggregation`/`direction`, time `categories` (even `[]`) on
   purpose. Port each writer exactly.
3. **0.9** "Every project write passes through `stripLinkedDone`" -> every
   project *update* does; the store's `createTracker` applies only
   `keepReachableLinks`, and `joinChallengeByClone` writes `done: false` on
   every template milestone (new open question 7.8).
4. **2.4** entry `visibility` row: adds that `editDay` keeps the held entry's
   visibility and `createdAt` and `stepCounter` keeps `createdAt`.
5. **2.7** preferences: adds the exact JS reads (`haptics !== false`,
   `autoShareEnabled !== false`, `showStreak === true`,
   `defaultVisibility === 'public' ? ... : 'unlisted'`, now `startsAs` (D-35), `defaultEngagement || 'everyone'`);
   4.7 `PreferencesValue` comment gains the `autoShareEnabled` default.
6. **2.11 item 3** `joinChallengeByClone` fallback: adds that a template-less
   list challenge clones with `inputMethod: 'value'`, outside the list enum.
7. **3.1** "`app.bsky.actor.profile` and `app.bsky.feed.post` are the only
   foreign collections this layer reads or writes" -> `trackerService.js`
   touches only `app.bsky.actor.profile`; `app.bsky.feed.post` (postService)
   and connection source collections (connectionService) are the services
   spec's.
8. **3.3** "Ids inside records: TID ... generated check-in ids" -> check-in ids
   are a slug of the wanted name (`newCheckinId`: lowercase, `[^a-z0-9-]+` ->
   `-`, collapse, 28 chars, trim dashes, `-2`...`-999` on collision with any
   setup id or occurrence `checkin`), TID only as the fallback (new table row).
   The occurrence row notes JS truncates `n` first.
9. **3.6** "anything else → nil (JS NaN)" -> nil is a Swift choice; V8 also
   accepts `2026-10-20 12:00:00`, `+0200`, `+002026-10-20`, none of which the
   app writes.
10. **3.8** "Every write stamps `$type`. Updates stamp it after the spread
    (`..., $type, updatedAt`)" -> true for trackers/folders/challenges/
    dashboards/widgets/projects/singletons/occurrences; **entry edits**
    (`editTimeEntry`, `editListEntry`, `editRow`, game edits,
    `setEntryVisibility`, `restoreEntry`) copy the held value and add neither
    `$type` nor `updatedAt` (the entry lexicon has no `updatedAt`).
11. **3.8** "Lexicon defaults are never materialized by writers" -> "not by
    this layer's writers, except `visibility`".
12. **3.11** store `createTracker`: adds `cleanPrompt` at create, the exact
    `getDefaultVisibility` rule, the `source`/`keepReachableLinks` leak rule;
    adds the create shapes of `createFolder`, `createDashboard`,
    `createChallenge`, `createWidget`, `postComment`, follow/block, like and
    participant records.
13. **3.11** "Challenge default `visibility: 'public'`; comment default
    `'public'`; folder and dashboard `'unlisted'`" -> these are **written** at
    create (folder/dashboard/challenge before the `fields` spread; comment via
    its parameter), not left to readers.
14. **4.15** `mutateProject(..., _ mutator: @Sendable (inout TrackerValue) -> Void)`
    -> `@escaping @Sendable`. Without `@escaping` Swift 6 rejects it:
    "escaping closure captures non-escaping parameter 'mutator'" (reproduced).
15. **4.15** adds explicit `public init`s to `TrackerService` and
    `RecordBuilders.AppendEntryInput` (memberwise inits of public structs are
    internal, so the app module could not build them).
16. **4.10** adds a note that `public static let a, b: String` with no
    initializer (here and in 4.9) is shorthand and does not compile.
17. **4.16** adds: Swift `Regex` `\d` matches any Unicode decimal digit
    (`٢٠٢٦-١٠-٢٠` passes, reproduced), JS `\d` only ASCII; use `[0-9]`,
    `.asciiOnlyDigits()` or a byte check.
18. **6.4** adds the string-scale row (`toStored(3.7, "2")` = 4) and a note
    that non-`Int` JS scales are passed through `Scale.clamp` in Swift.
19. **6.13 test 1**: "identical to the input" -> identical to the input
    decoded and re-encoded with `.sortedKeys` (the literal is not sorted).
20. **6.15** `{status: 400, error: "RecordNotFound"}` -> `{status: 400, errorName: "RecordNotFound"}`:
    the JS reads `e.code` (the BFF sends the XRPC error name as `code`; with
    only an `error` field and no matching message the JS **throws**, verified).
    Adds a 400/"Could not locate record" vector and a 400/"boom" → throws vector.

### Added

- 2.11 item 9: the descriptor folder's 3000-code-unit description cut exceeds
  the folder lexicon's limit.
- 3.3 check-in id row; 3.11 create shapes for the non-tracker records.
- Section 7 questions 8 (clone of linked template milestones) and 9
  (descriptor description length).

Everything else in the scope was found present: every export of the seven
scoped JS files appears in 1.3/3.14/3.15/4.x, and every lexicon property
appears in a lens (6.14 asserts it).

### Residual concerns

- **Per-module `clampScale` copies.** `utils/challenge.js` uses
  `Math.max(0, Math.min(6, Number(s) || 0))` (coerces `"2"` to 2, no trunc),
  `constants/onboardingPresets.js` uses `Math.trunc(Number(n) || 0)`, and many
  call sites use `v.scale || 0` with `10 ** s`. So a mistyped `"scale": "2"` is
  not uniformly 0 in the JS. `TrackerValue.effectiveScale` matches only
  `scale.js`; the util specs must port each call site's own coercion.
- `jsLocaleCompare` is an approximation for non-ASCII (diacritic folding); the
  ASCII order and every vector in 6.10 match node, but name sorts in other
  specs can still differ on exotic input.
- `JSONDecoder` decoding `1.0` as `Int` was verified on Linux
  (swift-corelibs/swift-foundation) only; 6.13 test 7 must also pass on Darwin.
- `20-healthkit.md` writes `auto: true` on **time** sessions and adds a
  tracker-level HealthKit config key; this file documents `auto` as
  number-only. The lenses preserve both, but 2.4 / 2.10 should list them once
  the HealthKit design is final.
- The store tests that would pin correction 10 (no `updatedAt` on edited
  entries) belong to the store spec; nothing in this file's section 6 tests
  them.

### Cross-spec conflicts (noted, not resolved)

1. **`JSONValue.int` width:** `.int(Int)` here (4.2) vs `.int(Int64)` in
   02-store 3.2; 03-services `logNumber(value: Int64)` and 02-store
   `CounterResult.value: Int64?` vs `Int` here.
2. **Record envelope:** `RecordRef<Value>` / `TrackerRef` with typed lens
   values and non-optional `uri` (here; consumed by 04, 05, 06) vs
   `RepoRecord { uri: String?, cid, rkey, substrate: Substrate?, space, value: JSONObject }`
   in 02-store and 03-services.
3. **Patch type:** `struct RecordPatch { values, removed }` (4.3) vs
   `typealias RecordPatch = [String: PatchValue]` with `PatchValue.set/.remove`
   (02-store 3.2).
4. **XRPC errors:** `protocol XRPCErrorInfo { status, errorName, message }` +
   free `isRecordNotFound(_:)` (4.15) vs `struct XRPCError { status, code, message }`
   with an `isRecordNotFound` property (03-services `Net/XRPCError.swift`).
5. **Network protocol:** `RepoClient` (4.15) vs 03-services `RepoAgent` /
   `XRPCAgent` vs 02-store `StoreServices`.
6. **TrackerService ownership and shape:** both 01 and 03 define
   `Services/TrackerService.swift`; 01 returns typed refs with
   `init(client:clock:)` and an `inout TrackerValue` mutator, 03 returns
   `RepoRecord` with `init(agent:ids:clock:)` and a
   `(JSONObject) -> JSONObject?` mutator. The write queue is
   `ProjectWriteQueue` (01) vs `ProjectWriteChain` (03); `stripLinkedDone` and
   `projectPercent` exist in both (01 `RecordBuilders`, 03 free functions).
7. **Collection registry:** `Model/Collections.swift` with `trackerNS` and
   `enum TrackerCollection` (01) vs `Services/TrackerCollections.swift` with
   `TrackerNS.ns`, `enum TrackerCollections` static strings and `substrates`
   (03).
8. **Duplicate types:** `Substrate` (01 4.5 `LexEnum` vs 02 3.2 `Codable`
   enum) and `RunningClock` (01 4.4 vs 02 `Store/Core/StoreTypes.swift`).
9. **Comparators:** free `byEntryTime`/`byOccurrence`/`byNewest` +
   `Array.stableSorted(by:)` in `Model/RecordOrder.swift` (01) vs
   `enum TrackerSort` with a static `stableSorted(_:by:)` (03).
10. **Local day / time files:** 03-services
    `todayLocalDate(_:calendar: Calendar = .current)` contradicts this file's
    "never `Calendar.current`" rule; 02-store names `Util/ISOTime.swift`,
    this file puts `ISOTime` in `Util/LocalDay.swift`.
11. **Leak-rule helpers** (`canReference`, `namesSpace`, `inferSpace`,
    `spaceOf`, `opKey`): placed in `Util/SpaceURI.swift` here, specified again
    inside the store (02-store 1.x tables, `OutboxOp.key(...)`).
12. **Package manifest:** tools 6.0 with `.iOS("18.0")`/`.macOS("15.0")` here
    vs tools 6.2 with iOS/macOS 27 (21-appintents-siri) vs tools 6.4 with
    `.v27` (23-swiftui-xcode27).
13. **`auto` entries:** number-only here vs time sessions too in 20-healthkit.

## Update log (2026-11-22: web 80b1978 → 71efad6)

Read against `git diff 80b1978 HEAD` for every file in this spec's scope.
Lexicons and SQL did not change: `git diff --stat 80b1978 HEAD -- lexicons sql`
is empty, so sections 1.1, 1.2,
2.x and the lexicon rows of 6.14 were not re-audited, and
`src/utils/{scale,tid,spaceUri}.js`, `src/services/trackerService.js` and
`src/constants/features.js` are byte-identical, so sections 3.1 to 3.13,
4.2 to 4.16 and vectors 6.1 to 6.7 and 6.10 to 6.15 stand as verified on
2026-10-20.

| Section | Change | Web source at HEAD |
|---|---|---|
| Scope, 1.3 | Adds `src/constants/app.js` (new file) and its four exports. | `src/constants/app.js` |
| 3.14 | `PRESET_CATALOG`'s description: "ten Step-1 tiles" → the ten presets New tracker's kinds apply (`trackerForm.js#KINDS` through `trackerDraft.js#presetFor`; `OPTION_GROUPS` holds all but `textlog`). The values are unchanged. | `src/constants/kinds.js` (comment), `src/utils/trackerDraft.js` |
| 3.15 | `SPACE_COPY.notEncrypted` → D-8's sentence, "A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it." The note on its code points: no em dash now, one U+2019. | `src/constants/spaces.js`, `docs/design/decisions.md` D-8 |
| 3.16 (new) | `app.js` constants verbatim, and where the web reads each. | `src/constants/app.js`, the importers listed there |
| 4.1 | Adds `Model/AppInfo.swift` and `AppInfoTests`. | |
| 4.17 (new) | `AppInfo` (`name`, `shortName`, `tagline`, `description`), the canonical name of 00 I-2; every app-naming string reads `AppInfo.name`; `CFBundleDisplayName` stays `$(TRACKER_DISPLAY_NAME)`. | `src/constants/app.js`; 00 §8 I-2 |
| 5 | Step 10 gains `AppInfo` (no dependencies). | |
| 6.9 | The `notEncrypted` vector: 143 UTF-16 units, 145 UTF-8 bytes, one U+2019, no U+2014 (was "contains U+2014 once"). | node over `src/constants/spaces.js` |
| 6.16 (new) | `AppInfoTests`: the four values and their lengths. | node over `src/constants/app.js` |

**Checked and unchanged.** `kinds.js`: the diff touches only comments (the
header now names six substrates and says colour is a tracker's own label;
`INPUT_METHOD_META`, `REACH_AGG_FOR_INPUT` and `PRESET_CATALOG` comments
reworded); no exported value changed, so 3.14's tables, 4.9 and the 6.8
vectors stand. `spaces.js`: only `notEncrypted` changed; the other eight
`SPACE_COPY` values, `SPACE_TYPES`, `SPACE_COLLECTIONS`, `POLICY`,
`APP_ACCESS`, `DESTINATION` and `policyLabel` are as 3.15 quotes them
(re-printed with node). `docs/tracker-framework-build-spec.md` gained a status
note and three history paragraphs (the legacy UI it names is gone; the store
functions it pins still exist); R1 to R16 are unchanged, so 3.13 stands.
`scripts/check-spaces.mjs` still asserts that no collected copy rewords "not
encryption" (3.15's note).

**Not verified.** No Swift toolchain was available for this pass, so 4.17's
declaration was not compiled (it is plain `static let` strings on a caseless
enum).

## Update log (2026-12-16: web 71efad6 → ddecb23)

Read against `git diff 71efad6 ddecb23` (38 commits) for every file in this
spec's scope, each read with `git show HEAD:<path>`; the working tree's
`src/`, `lexicons/` and `scripts/` equal HEAD, so the node runs below ran
HEAD's code. In scope, 15 files changed: ten lexicons (`challenge`,
`dataset`, `entry`, `folder` (its description only), `number`, `personal`,
`preferences`, `time`, and the new `entryPart` and `folderPart`),
`scripts/validate-lexicons.js` (+215 lines of invariants),
`src/utils/tid.js` (`tidFrom`), `src/constants/spaces.js` and
`src/services/trackerService.js` (the two part collections, with comments),
and `src/state/outbox.js` (comments only; 02's). Phase 8 (units, metrics,
private fields, areas, workouts, routes; D-24 to D-28) is specified here as
wire shapes and lenses only; what the keys mean is 07's, 08's and 09's.
Vectors come from node 22, `TZ=Europe/London`, `en-US`, over HEAD's files
(scratch scripts named at each table; none is in the repo).

| Section | Change | Web source at HEAD |
|---|---|---|
| Scope, 0 (facts 2, 4, 5, 10) | 25 record lexicons and 2 spaces; the two space-only parts, never a `repo:` grant; an imported workout's TID from its source; parts share their record's rkey in the personal space (skey `self`); a dataset entry's `fields` may be `[]`; a part names its public record, never the reverse; a space is access control, not encryption. | `lexicons/`, `src/utils/tid.js`, `backend/lib/scopes.js` |
| 1.1 | 27 files; rows for `entryPart` and `folderPart`; the changed rows' purposes; personal 10 collections, group 11; the new validate-lexicons invariants in summary; `All 27 lexicons OK.` | `lexicons/*.json`, `scripts/validate-lexicons.js` |
| 1.2 | `#metric` (byte-identical on number, time, dataset) → `MetricDef`; `#routeSettings` → `RouteSettings`; `#route` → `RouteValue`; `#fieldValue` also by ref from `entryPart`; the parity paragraph (five `#goal`/`#cadence` copies asserted byte-identical; which `#field` copies carry `dimension`, `unitOverride`, `visibility`). | the lexicons, `validate-lexicons.js` |
| 1.3 | 25 registry keys; `SPACE_COLLECTIONS.personal` gains the parts; `tidFrom` and `generateTid` over it; the Phase 8 readers named by spec (07, 08, 09); the parity copies cited, not ported (consumer `DIMENSIONS` and `route.polyline`, `mcp/src/units.js`, `APP_COLLECTIONS` / `SPACE_ONLY_COLLECTIONS`). | `trackerService.js`, `spaces.js`, `tid.js`, `jetstream-consumer/src/collections.js`, `mcp/src/units.js`, `backend/lib/scopes.js` |
| 1.4 | `entriesByTracker` rows may carry `part`, and are persisted joined; new slices `entryParts`, `folderParts`; the joined row's shape with a node-printed example; the part records `partFor` and `folderPartFor` write. | `src/state/trackerStore.js` (`persist`), `src/utils/fieldPrivacy.js`, `src/utils/areas.js` |
| 2.2 | `#field` (+ `dimension`, `unitOverride`; dataset `visibility`), `#rollup` (+ `dimension`), new `#metric`, `#routeSettings`, `#route` tables. | the lexicons |
| 2.3 | number (+ `dimension`, `unitOverride`, `metrics`), time (+ `metrics`), dataset (+ `entryMode`, `sport`, `routes`, `metrics`; key order); game's closed `entryMode`; which tracker takes which Phase 8 key. | the tracker lexicons |
| 2.4 | entry `startedAt`/`endedAt` and `auto`/`backfill` on an imported workout; `fields` may be `[]`; new `route`; the `entryPart` paragraph. | `entry.json`, `entryPart.json`, `route.js#importTimes` |
| 2.5 | folder as an area (no new key); `folderPart`; `#template` (+ `entryMode`, `sport`, `dimension`), `TEMPLATE_KEYS`. | `folder.json`, `folderPart.json`, `challenge.json`, `src/utils/challenge.js` |
| 2.7, 2.9, 2.10 | `preferences.units`; personal declares the parts, group neither; the undeclared-keys table rechecked (Phase 8 added no undeclared key). | `preferences.json`, `personal.json`, `group.json` |
| 2.11 | Item 8 → 27 files; new items 10 to 14 (challenge `#field.unitOverride` never written; one `entryMode` key, two lists; `#metric.goal`; what the writers enforce that the lexicons don't; workout-only keys on a generic form). | the lexicons, `docs/tracker-framework-build-spec.md` §7, §10 |
| 3.1 | The registry block with the two part keys and their source comments; space-only collections and `APP_COLLECTIONS`. | `trackerService.js`, `backend/lib/scopes.js` |
| 3.3 | Rows for an imported workout's rkey (`route.importRkey`), `entryPart`, `folderPart`; the TID block now `tidFrom` + `generateTid`, with the clock id's coercion. | `tid.js`, `route.js` |
| 3.4 | "The private parts": their URIs, the leak direction, the destination named never inferred, never a group space. | `spaceUri.js`, `fieldPrivacy.js#partRecordUri`, `areas.js#folderPartUri`, the store |
| 3.7, 3.8 | The imported workout entry's key order; `addRow`'s record; Phase 8 absences (never written as defaults). | `trackerStore.js`, `route.js` |
| 3.11 | `createTracker`'s chain (`cleanMeasure`, `cleanFieldPrivacy`, `cleanRoutes`); `updateTracker`'s `entryMode` lock; `createFolder`'s split and its toast; `copyTracker` drops `routes` for someone else's; `joinChallengeByClone` and the template's `stripForTemplate`. | `trackerStore.js`, `measureRecord.js`, `fieldPrivacy.js`, `workout.js`, `areas.js` |
| 3.15 | `SPACE_COLLECTIONS` with the parts; the nine `SPACE_COPY` values re-printed, unchanged. | `spaces.js` |
| 4.1 | New files `Model/Defs/Metric.swift`, `Model/Records/PartRecords.swift`; additions to six rows; "00 governs paths and names". | |
| 4.4 | 00 §3.3's `RepoRecord` gains the `entryPart` and `folderPart` lenses, `EntryPartRef`/`FolderPartRef`, and the proposed `part: JoinedPart?` with its Codable rules. | |
| 4.5 | Ten enums (`MeasureUnit`, `unitOverride`'s list, in 07's case names); `Visibility` written as 00 §5's `TrackerVisibility` in 4.5 to 4.15's code. | |
| 4.6, 4.7 | `FieldDef`, `RollupDef`, new `MetricDef`, `RouteSettings`, `RouteValue`; `TrackerValue` (+ `dimension`, `unitOverride`, `metrics`, `formEntryMode`, `entryModeRaw`, `sport`, `routes`), `Kinds.allowedKeys` (now equal to the lexicons, checked with node), `EntryValue` (+ `route`, `hasFieldsKey`), new `EntryPartValue`, `FolderPartValue`, `ChallengeTemplate` (+ `entryMode`, `sport`, `dimension`), `PreferencesValue` (+ `units`). | |
| 4.8, 4.10, 4.12 | `TrackerCollection` 25 cases + `isSpaceOnly`; personal space 10 collections; `TID.from` (Int and Double), free `tidFrom`. | |
| 5 | Where the additions land in the port order. | |
| 6.3 | `TID.from` vectors (21 rows, the Double overload's, ordering) and the `importRkey` cross-check. | node: `tid.js`, `route.js` |
| 6.7 | Part URIs and the leak rows for the parts. | node: `spaceUri.js`, the store's helpers |
| 6.8, 6.9 | 25 `TrackerCollection` values, `isSpaceOnly`, `APP_COLLECTIONS`; `spaceAcceptsCollection` for the parts; `notEncrypted` unchanged. | node: `trackerService.js`, `spaces.js`, `backend/lib/scopes.js` |
| 6.13 | Item 14 → 25 lexicons; new items 15 to 22 (workout tracker, unknown Phase 8 strings, measured number, imported entry, both parts, the joined row from the snapshot, template and preferences). | node: `fieldPrivacy.js`, `areas.js`, `route.js` |
| 6.14 | No longer optional (C-51); the script's ten groups of checks at `ddecb23` and four Swift-side checks. | `scripts/validate-lexicons.js` |
| 6.16 | `app.js` byte-identical at `ddecb23`. | |
| 7 | Item 7 settled by C-51; new items 10 (`share`, 00 I-40), 11 (`JoinedPart`), 12 (challenge `#field.unitOverride`). | |

**Checked and unchanged.** `src/utils/spaceUri.js`, `src/utils/scale.js`,
`src/constants/kinds.js`, `src/constants/features.js` and
`src/constants/app.js` are byte-identical (`git diff --quiet 71efad6 HEAD`),
so 3.5, 3.14, 3.16, 4.9, 4.11, 4.13, 4.14, 4.17 and vectors 6.1, 6.2, 6.4 to
6.6, 6.10 to 6.12 and 6.16 stand. `trackerService.js` changed only by the two
registry keys and their comments: its functions, so 3.9, 3.10, 4.15 and 6.15,
stand. `generateTid`'s output is unchanged (it now calls `tidFrom` with the
same arguments), so 6.3's existing rows stand. The list, game, project,
group, checkin, checkins, comment, follow, like, block, dashboard, widget,
participant, progress, referral, profile and timer lexicons are unchanged;
the folder lexicon changed only in its description. `#goal` and `#cadence`
still have equal property sets across the five trackers and the challenge,
and the challenge's copy still differs only in descriptions. All nine
`SPACE_COPY` values are unchanged (re-printed with node). `node
scripts/validate-lexicons.js` passes at HEAD.

**Not verified.** No Swift toolchain was available for this pass: none of
4.4 to 4.12's new declarations was compiled, `JoinedPart`'s Codable (a nil
`cid` omitted, a nil `entryFields` written as `null`) is untested, and the
`TID.from(micros: Double, …)` overload's vectors were computed from the JS
only. 07 and 08 were drafts written alongside this pass and 09 did not
exist yet, so every citation of them names the JS function (`07 units.systemFromPreference`, `08 fieldPrivacy.joinPart`,
`09 route.importRkey`, …), not a Swift name or a section; when they land,
their Swift names may need to replace these. The store behaviour 3.11 and
1.4 describe (snapshot, `createFolder`'s split, the part writes) is 02's to
specify; this pass read it only to pin record shapes.

**Verification (adversarial), 2026-12-16.** A second pass checked about 170
claims against HEAD (`ddecb23`): `git diff 71efad6 HEAD` for each scoped file
(15 files, 38 commits, as the table says), the lexicons dumped with node,
`validate-lexicons.js` read check by check against 6.14 (all ten groups
match), and the vectors re-run with node 22 (`TZ=Europe/London`, `en-US`):
every `TID.from` row, the Double and clock rows, the ordering row, the
`importRkey` cross-check, the joined-row JSON of 1.4 and 6.13 items 19 to
21, 6.7's part rows, 6.9 and all nine `SPACE_COPY` strings byte for byte.
Corrections, one per line:

- 2.2 `dimension`: `cleanMeasure` also drops both keys from a game column
  and from an unknown dimension, and drops any pin that is not a unit of the
  dimension (an unknown string too), not only another dimension's.
- 2.2 `visibility`: `cleanFieldPrivacy` also drops an unknown value.
- 2.2 `#routeSettings`: `cleanRoutes` drops an unknown visibility, and
  `routes` on anything but a workout outside a space.
- 2.3 number: the measure survives for `inputMethod` absent or `value`
  (`measureRecord`'s `amount`), not only `value`.
- 1.3 parity: the consumer promotes a challenge's `template.dimension` only
  when the template's `inputMethod` is absent or `value`.
- 1.4: the example part's 08:00 `createdAt` comes from an explicit `now`;
  `partFor` is also null for a missing URI; `folderPartFor` dedupes members
  and drops another space's URI.
- 2.4 `route` row and 3.7's import row: a re-imported row keeps a public
  route it already stores, whatever the routes setting now says.
- 3.3 and 6.3: `importRkey`'s second argument is a Date, epoch ms or an ISO
  string; it is also null past `Number.MAX_SAFE_INTEGER` µs; "its one
  caller" is outside `tid.js` (`generateTid` calls `tidFrom` too).
- 3.4: the part URI builders are also null for an empty rkey, and
  `folderPartUri` for a folder URI that is not a public folder's.
- 3.11 `createFolder`: with no part space a personal-space member is
  dropped too, with `privateUnsavedWords`' toast (quoted, checked with
  node); the leak backstop runs after the split and before any state change.
- 4.7 `ChallengeTemplate`: `icon` is added by 06 `challenge.buildTemplate`
  (first, from a tracker's icon), not by `createChallenge`.
- 4.5 (and 4.1, 5, 6.13 item 17, 6.14 item 13, C-109, C-113,
  K1.2): the caseless `UnitOverride.knownValues` became `MeasureUnit`, with
  the case names of 07's draft, declared once here and extended by 07 (07's
  C-157): 07 declared `MeasureDimension`, `UnitSystem` and its own
  `MeasureUnit` as well, which would not compile beside 01's. C-113's
  reason "no Swift identifiers" was wrong (raw values carry `fl oz` and
  `°C`); the string lens stays for an unknown pin.
- "Not verified" above: 07 and 08 exist as drafts; 09 does not.

Unverified still: nothing was compiled (no Swift toolchain), so neither
`MeasureUnit`, the 4.4 to 4.12 declarations nor `JoinedPart`'s Codable has
run; 07 and 08 are unverified drafts, so the `MeasureUnit` alignment must be
rechecked when 07 is verified, and every 09 citation (`workout.*`,
`route.*`) names JS that no Swift spec yet ports; 6.13 item 14's maximal
records were not generated; 3.11's and 1.4's store behaviour was read for
record shapes only (02's outbox ordering, `partDecision` and the sweeps
were not checked).

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Web: `git diff ddecb23 2ac5180 -- lexicons` is empty; of the web files this
spec cites only `src/constants/spaces.js` changed (`SPACE_COPY.alpha`, #173's
one edit to this spec, already merged at 3.15). P9.1 (#173) adds no record,
key or lexicon; #172 (the boot reveal) touches nothing here. The build: K1.2
(`373e2af`), checked against r-tk-k12-verify, r-tk-verify §4 and r-tk-fix2;
`swift test` at this pass: 251 tests in 29 suites, all passing (259 in 30
after the 2026-12-17 follow-ups).

- Header: as of web `2ac5180`; K1.2 named, with its files and test count;
  Synchronization in the import list (C-78).
- 1.3: the store-side helpers are ported by 02 (C-28, `OutboxOp.key`), not
  into 01's `Util/`.
- 1.4 (descriptor cut): the dangling-half drop is 06's `JSText.utf16Prefix`.
- 3.3 occurrence row: `checkin.js#occurrenceRkey` also needs a real
  proleptic Gregorian day, years 0000 to 0099 refused, `n` already an integer;
  the store's inline build checks the shape only.
- 3.4: the built SpaceURI works on UTF-8 bytes (the `Character` split and
  `String ==` cases, from `SpaceURITests`, checked with Node); the store
  helpers' paragraph points to 02.
- 3.5: `formatStored` divides as a double in the JS and in Swift: exact
  for every `|stored|` below 2^52 at every scale (2^53 at `s = 0`), the
  last digit able to differ past it (the `8215986821699064, 5` example,
  Node and Swift; 0 differences in a million or more samples per scale
  below 2^52, Swift equal to Node on 2,000 rows above it).
- 3.6: `JSCalendar` (C-31) for the local day; the parse rules as built (`t`,
  `24:00`, offsets to 23:59) plus the extended year (C-115) and the GPX
  forms by name (C-116).
- 3.15: `alpha` changed at `2ac5180` (the Atmosphere wording); the other
  eight unchanged, all nine re-printed with node.
- 4.1: the file table as built (`OrderedJSON.swift`, `RepoRecord.swift`,
  `HealthLink.swift` (20's), `Util/Core/JSCoercion`, `JSNumber`, `JSText`,
  `JSCollation`, `JSDate`; `SpaceType.collections`, `personalSkey`; `TrackerDestination` in
  `Enums.swift`; `FeatureFlags.healthCopying`); the network rows to 03
  (C-29); the test list as built; `Package.swift` is 00 §1.2's (tools 6.4,
  `.v27`, the four upcoming features).
- 4.2: `JSONValue` as built (the Decimal check, `safeInt`, `exactInt`, the
  encoder's null and integer rules, the literals); `TrackerJSON.encode` and
  `decode` through `OrderedJSON`; never `JSONSerialization` (U+FEFF and
  doubles, probed on Linux, two samples); `JSCoercion.swift` in `Util/Core` with
  `jsNumber(string:)` and `jsString`; C-182 confirmed (`±Infinity`
  pinned by the suite, four more rows probed).
- 4.3: `RecordPatch` as built (00 §3.4's `changes` and `PatchValue`, plus
  the `values: JSONObject = [:]` default, `remove`, `applied(to:)`, the
  subscript); `set` needs a `var`.
- 4.4: `RepoRecord` as built replaces `RecordRef<V>`/`TrackerRef` (the
  decode chain, `.trackerDid`, the 20 lenses, the 19 aliases);
  `RunningClock` is 02's; a store swap between accounts (P9.1) decodes with
  the new account's DID.
- 4.5: `TrackerDestination` is `Codable`; the `.none` lint grep's owner
  (C-117).
- 4.6, 4.7: the built read-default getters (`ShareConfig`,
  `ConnectionConfig`, `ConnectionFilter`, `ScoringRule`, `PreferencesValue`),
  `RollupDef.dimensionRaw`, `ChallengeTemplate.dimensionRaw`,
  `TrackerValue.health` (20's `HealthLink`), `hasValueKey` true for `null`,
  a folder's quick-log items kept without a `uri`.
- 4.8: `TrackerCollection` is `Codable`, with `appCollections`.
- 4.9: the `TrackerRef` predicates are on `RepoRecord`; `goalsForInput`
  compares code units.
- 4.10: `policyLabel` and the code-unit comparisons; the implementation
  note is UTF-8 bytes; the leak helpers and `opKey` are 02's.
- 4.11: `Scale.clamp(nil as Int?)`; `toStored`'s −0; `formatStored(Int)`
  through the double, exact below 2^52 (3.5).
- 4.12: `TID.maxMicros`; `TIDGenerator` as built (`Mutex<Int>`, the low 10
  bits, `encode`, before-1970, past 2255); `occurrenceRkey` and
  `isValidCheckinId` take optionals, the real-day rule; one generator for
  every account.
- 4.13: rewritten to the built `Util/Core/JSDate.swift`, with
  C-115's `parseMs`/`string(ms:)` and C-116's `Forms` and their
  vectors (Node 22, `TZ=Europe/London`); the refused list names RFC 1123
  offsets past 23 hours or 59 minutes, which V8 reads.
- 4.14: the comparators take `RepoRecord`, no `HasRecordValue`,
  `stableSorted` rethrows; `jsLocaleCompare` worded as r-tk-fix2 words it
  (generated tables, ICU 78.3, what it promises, where it may differ), with
  the Unicode version as measured: Swift 6.4.1's data is Unicode 17.0, and
  ꟱ (U+A7F1) is in the generated tables, so it does not sort as unassigned.
- 4.15: `AppendEntryInput` is Hashable; `projectPercent` as built (the
  `jsNumber` weight, the string-weight difference); the network half is
  03's (C-29).
- 4.16: the shared state is `TIDGenerator` alone; no defaulted `now:`.
- 5: the steps as built (K1.1, K1.2, K1.3) and what step 9 still owes.
- 6: Swift Testing; the built suites and counts (20 suites, 170 tests of
  01's), each with the sections its tests cover (read from the suites).
- 6.2: the real-day rows. 6.6: `JSDateTests`, the built rows, C-115's
  changed row. 6.7: the code-unit rows. 6.8: the collection rows are
  `CollectionsTests`'. 6.9: `alpha` at `2ac5180`, `policyLabel`'s non-string
  `$type`. 6.11: the five edge rows.
- 6.13 items 5, 11, 14: `RecordPatch(removing:)` and `set` on a `var`;
  `RepoRecord`; item 14 generated through the C-51 reader.
- 6.14 items 2 and 13: `OrderedJSON` equality; six `dimension` lists, not
  seven.
- 6.15: 03's suite (C-29), over a fake `RepoAgent`.
- 7 items 5 and 11: settled as built.

### For 00 and the README

**New Swift files for 00 §4.1** (all owner 01):

| Path | Contents | Suite |
|---|---|---|
| `Model/Defs/Metric.swift` | `MetricDef` (`#metric`, number, time, dataset) | `LensRoundTripTests` (6.13 items 15, 16), `LexiconFixtureTests` (6.14 item 13) |
| `Model/Records/PartRecords.swift` | `EntryPartValue`, `FolderPartValue` | `LensRoundTripTests` (6.13 items 14, 19, 20), `CollectionsTests` |

**Additions to existing 00 §4.1 rows** (owner 01, no new file):
`Model/Enums.swift` gains `MeasureDimension`, `UnitSystem`,
`FieldVisibility`, `RouteVisibility`, `FormEntryMode`, `SportID`,
`MetricBasis`, `MetricAggregation`, `MetricPeriod` and `MeasureUnit`
(cases and raw values only; 07 extends `MeasureDimension`, `UnitSystem` and
`MeasureUnit` in `Util/Measure/Units.swift`, 07's C-157);
`Model/Defs/TrackerDefs.swift` gains
`RouteSettings`; `Model/Defs/SchemaDefs.swift`'s `FieldDef` and `RollupDef`
gain their keys; `Model/Defs/EntryDefs.swift` gains `RouteValue`;
`Model/Records/TrackerValue.swift`, `EntryValue.swift`,
`SocialRecords.swift` (`ChallengeTemplate`) and `Singletons.swift`
(`PreferencesValue`) gain their keys; `Model/RepoRecord.swift` gains the
`entryPart`/`folderPart` lenses, `EntryPartRef`/`FolderPartRef` and
`JoinedPart` with `RepoRecord.part`; `Model/Collections.swift` gains the
two cases and `isSpaceOnly`; `Model/Spaces.swift`'s personal space lists the
parts; `Util/TID.swift` gains `TID.from` and `tidFrom` (suite `TIDTests`).
00 §3.3's code block should show the two lenses, the two aliases and
`part`.

**Renames for 00 §5.** None new. 01's code now spells 00 §5's
`TrackerVisibility` in 4.5 to 4.15.

**Proposed rulings** (numbers are the coordinator's to assign):

- **C-109 (Phase 8 wire enums).** The ten enums above (cases and raw
  values) are declared once, by 01, in `Model/Enums.swift`; 07, 08 and 09
  use them and declare no other enum for these keys. 07 adds its members
  (`words`, `label`, `base`, `scale`, `pickerOrder`, `factor`, …) to
  `MeasureDimension`, `UnitSystem` and `MeasureUnit` in extensions in its
  `Util/Measure/Units.swift`, as 07's C-157 offers; `MeasureUnit`'s case
  names are 07's (`inch`, `litre`, `flOz`, `celsius`, `fahrenheit`, `kmh`).
  Names avoid Foundation (`Dimension`, `Unit`), 22's `Period`, 23's `Route`
  and 04's `Metrics`. 00 §3.16 then lists the three as declared by 01 and
  extended by 07 (07's draft names owner 07 for them; its C-157 allows
  this split). Why: one wire enum per key, as for every other lexicon enum;
  two declarations of one type do not compile.
- **C-110 (`entryMode`, one key, two lists).**
  `TrackerValue.entryMode: GameEntryMode?` stays the game's;
  `TrackerValue.formEntryMode: FormEntryMode?` is the dataset's; both read the
  raw `entryMode`, with `entryModeRaw` beside them. "Is a workout" is 09's
  (`workout.isWorkout` reads the substrate too), never a lens property.
  Why: the game's list is a closed `enum`, the dataset's open
  `knownValues`; one Swift enum would misread one of them.
- **C-111 (the joined row).** `RepoRecord` gains one stored optional,
  `part: JoinedPart?` (JSON key `part`, omitted when nil, read by
  `init(persisted:defaultCollection:did:)`), set only by 08's join and
  cleared by its unjoin; 02 never writes a joined `value` to the PDS (it
  starts from 08's `publicValueOf`). Why: the JS keeps and persists the part
  on the row; a side map in the store would split one row in two.
- **C-112 (space-only collections).** `TrackerCollection.isSpaceOnly`
  is `backend/lib/scopes.js` `SPACE_ONLY_COLLECTIONS` (`entryPart`,
  `folderPart`): the store writes them only into the personal space (02's
  enqueue refuses otherwise), no public read or AppView path ever asks for
  them, and `allCases.filter { !$0.isSpaceOnly }` sorted is
  `APP_COLLECTIONS` (6.8). Why: a part on the firehose publishes the
  private values it exists to keep.
- **C-113 (`unitOverride` stays a string).** Every lens types
  `unitOverride` as `String?` and reads it typed with
  `MeasureUnit(rawValue:)`; `MeasureUnit.allCases`' raw values are exactly
  the lexicons' `unitOverride` knownValues, in order (6.14 item 13 and 07's
  own tests). Why: an unknown pin must survive a read and a re-encode, and
  the pin is display only (07 drops one that is not a unit of the
  dimension).
- **C-114 (`TID.from`).** `TID.from(micros:clockId:)` is the one
  parameterised TID encoder (09's `importRkey` calls it, with
  `clockId = hash32(sourceId) & 0x3ff`); `TIDGenerator.next`'s output is
  unchanged. Why: re-importing a file must give the same rkey on every
  device and in the web app.

**Owner questions.**

- **I-54 (extend 00 I-40).** The challenge `#field` declares
  `unitOverride`, which no writer puts there. Options: (a) keep the
  declaration; (b) drop it from `challenge.json` (lexicon only, no
  behaviour change). **Default (the web's): (a).** I-40 (a), `share` on
  number, list and dataset, is still open at `ddecb23`: Phase 8 did not
  declare it.

**Build plan (README Phase 1).**

- **K1.2** adds, from 01 at `ddecb23`: the ten enums, `MeasureUnit` among
  them (4.5); `MetricDef`, `RouteSettings`,
  `RouteValue` and the new `FieldDef`/`RollupDef` keys (4.6); the
  `TrackerValue`, `EntryValue`, `ChallengeTemplate` and `PreferencesValue`
  keys, `Kinds.allowedKeys`, `EntryPartValue`, `FolderPartValue` (4.7); the
  two collections and `isSpaceOnly` (4.8); the personal space's parts
  (4.10); `RepoRecord`'s lenses, aliases and `part` (4.4); tests 6.8, 6.9,
  6.13 items 14 to 22 and 6.14 (27 files, items 1 to 14).
- **K1.3** adds `TID.from` (both overloads) and `tidFrom` (4.12) with 6.3's
  `TID.from` table, the Double rows, the ordering check and the
  `importRkey` cross-check (whose `hash32` is 09's; K1.3 asserts only that
  the clocks 959, 865 and 135 give the three rkeys), and 6.7's part URI
  rows (`SpaceURITests`). The leak rows for the parts go to `LeakRuleTests`
  in K3.3 (C-28).

**Added by the reconcile:**

- **New files for 00 §4.1.** One test file:
  `Tests/TrackerKitTests/Model/SourceLintTests.swift` (owner 01,
  C-117; 00 §4.6). 00 §4.1 already lists `Model/JSON/OrderedJSON.swift`
  and `Util/AtURI.swift` (01) and `Model/Defs/HealthLink.swift` (20; K1.2
  wrote its lens half). The `Util/Core/JSDate.swift` row gains
  `JSDate.Forms` and the `parseMs` / `string(ms:)` members (C-115,
  C-116); 00 §3.10's `JSDate` and `ISOTime` signatures gain them too.
- **Renames for 00 §5.** None new. Recorded as applied: `RecordRef<V>` and
  `TrackerRef` (struct) → `RepoRecord` and its aliases; `HasRecordValue` →
  gone (the comparators take `RepoRecord`); `JSONCoercion.swift` →
  `Util/Core/JSCoercion.swift`; `LocalDayTests` → `JSDateTests`. 09's
  `route.importRkey` is cited by its Swift name `WorkoutRoute.importRkey`
  in 4.12.
- **Pitfalls for 00 §6.4.**
  - Never `JSONSerialization` for record or body JSON: on Linux it drops a
    raw U+FEFF at the start of a string and reads many doubles one ulp off;
    `JSONDecoder` and `OrderedJSON` are exact (4.2).
  - `JSONDecoder`'s `Int` truncates a fraction from 2^52 up: keep the `Int`
    only when the literal's `Decimal` equals it (pitfall 27's check, 4.2).
  - `Scale.clamp(nil)` is ambiguous across its three overloads: write
    `nil as Int?` (4.11).
  - Work on UTF-8 bytes, not `Character`s, wherever the JS splits or
    compares code units (`/` before a combining mark; `"\u{e9}" ==
    "e\u{301}"` is true in Swift, false in JS) (3.4, 4.10).
  - `RecordPatch`'s `set` is `mutating`: build a patch in a `var` (4.3).
  - `formatStored` divides through a double, as the JS does: the
    integer's own digits only below 2^52 (2^53 at scale 0); past it the
    last digit can differ, in both (3.5).
- **New or changed C-new / I-new.**
  - **C-115 (import instants in milliseconds; answers 09's
    C-181).** `Util/Core/JSDate.swift` adds
    `JSDate.parseMs(_:cal:forms:) -> Double?` (epoch ms, nil for NaN) and
    `ISOTime.string(ms:) -> String?` (`toISOString` whole: truncated toward
    zero, ±YYYYYY outside 0…9999, nil past ±8.64e15 ms); `JSDate.parse` and
    `ISOTime.string(_ date:)` go through them. Both forms read V8's
    extended year (`±YYYYYY`, `-000000` refused, a result past ±8.64e15 ms
    nil), so whatever `ISOTime` prints reads back and an extended-year end
    imports as on the web (09 §2.2.6's difference is gone). Changes one
    K1.1 row: `+002026-10-20` reads as 2026-10-20T00:00:00.000Z, not nil.
    Applies to 09 (R3, R4); 02's `importWorkouts` `now` (a `Date`) reads
    TrackerKit's internal `JSEpoch.ms` (04, built), the same millisecond,
    so `JSEpoch` stays internal (02 §2.29, settled by the fold). Why: an import's
    rkey must match the web's to the millisecond, and a `Date` round trip
    does not keep every millisecond.
  - **C-116 (the GPX date forms; answers 09's C-180).**
    `JSDate.Forms { model, gpx }`: `.model` (the default) is 3.6's record
    subset; `.gpx` adds the date-time form with one space for the `T` and
    RFC 1123 (`[Www, ]D[D] Mmm YYYY HH:MM[:SS] GMT|UTC|Z|±HHMM`), as 4.13
    pins with its vectors. 09's `GpxReader.timeOf` passes `.gpx`; nothing
    else does. Why: one date parser, in 01, with one set of vectors, and no
    record read accepts a form the web's writers never emit.
  - **C-117 (the `.none` lint).** 01 owns the 4.5 grep inside
    TrackerKit as `SourceLintTests` (reads `Sources/` through the C-51
    walk-up, gated `.enabled(if: insideRepo)`, fails on a hit outside a
    comment); 23 runs the same grep over the app targets. Why: 4.5 requires
    it and nothing ran it at K1.2.
  - **C-182** (`jsNumber`'s string grammar): already true. K1.2's
    `jsNumber(string:)` is the full StringToNumber grammar; every row of
    09's C-182 is pinned by `JSCoercionTests` (`"-Infinity"` and
    `"+Infinity"` among them) and matched Node 22 in this pass's probe,
    which also checked `" 5 "`, `"91"`, `"0B11"` and `"0O7"`.
  - C-111 (the joined row) is built; 08's C-168 agrees. C-154
    (`templateKeys` lists `dimension`) and C-157 (the three unit enums
    declared here, extended by 07) are already true in 4.5, 4.7 and
    `Model/Enums.swift`.
- **README build plan.**
  - Tick **K1.1**, **K1.2** and **K1.3**, still open in the README (K1.2
    built at `373e2af`; K1.1 and K1.3 earlier, r-tk-verify): 251 tests in
    29 suites with K1.4's, all passing at this pass.
  - New item before 09's R3 and R4 (a K1.1 follow-up, owner 01):
    `JSDate.parseMs`, `JSDate.Forms`, `ISOTime.string(ms:)` and 4.13's
    vectors in `JSDateTests`, the `+002026-10-20` row changed (C-115,
    C-116).
  - New item with it (owner 01): `SourceLintTests` (C-117).
  - `TrackerService`, `ProjectWriteChain` and 6.15's `TrackerServiceTests`
    are 03's items (C-29), not K1.2's.

### Build (2026-12-17: what S0.8 and K2.1 to K2.1c found)

No 01 file changed: K2.1b and K2.1c read dates through `JSDate.parseMs`
(`.model` and `.gpx`) and print through `ISOTime.string(ms:)` as built;
their differential runs against V8 found the forms below read by V8 and
refused here (C-180), so the lists name them. The package stands at 480
tests in 45 suites.

- Header: Build (2026-12-17): the package's count after S0.8 and K2.1 to
  K2.1c (480 in 45).
- 3.6 (the parsing bullet): Build (2026-12-17): `2026-10` and
  `2026` are ECMAScript's own date-only forms (UTC midnight on the
  first, with a time too), not legacy; `+0200` after a `T` as well as
  after the space form.
- 4.13 (refused list): Build (2026-12-17): `±HHMM` after the space form or
  a `T` (`2026-10-20T07:00:00+0200`, V8 05:00Z), as `JSDate.swift`'s doc
  comment already lists.

### Merge (2026-12-17: main `42a9fe7`, #177's goal plan, built)

#177 gave the five tracker lexicons' `#goal` three keys and a def (P9.2,
P9.3, D-30) and lightly edited 2.2 and 4.6 against the old text. Built in
TrackerKit at the merge: `Goal.startDate`, `countFrom` (`GoalCountFrom`,
with `countFromRaw`), `checkpoints`, and the `Checkpoint` lens. The package
stands at 487 tests in 45 suites.

| Section | Change | Rests on |
|---|---|---|
| Header | Merge (2026-12-17): the lexicon scope at `42a9fe7`; the package's count (487 in 45) | the merge |
| 1.1, 1.2 | Merge (2026-12-17): the script's D-30 checks; `#checkpoint` in the def table; the parity paragraph (the challenge's `#goal` lacks the three plan keys and has no `#checkpoint`) | the lexicons, `validate-lexicons.js` (All 27 lexicons OK) |
| 2.2 | Merge (2026-12-17): #177's rows in lexicon order (`startDate`, `countFrom`, `checkpoints`), `countFrom` in 2.1's notation, `#checkpoint` as its own def | the lexicons; `goalForm.js` |
| 2.11 | Merge (2026-12-17): item 7 (the challenge's shape); item 15 (`#checkpoint.date`'s description against `goalForm.js`; at the merge's critic pass, the `#checkpoint` def's own description too, and `#goal.startDate`'s, which leaves out `countFrom`) | the lexicons; `goalForm.js`, `goalPace.js` |
| 4.1, 4.5, 4.6 | Merge (2026-12-17): `GoalCountFrom` typed like every knownValues list (#177's sketch had `String?`), `countFromRaw`, `Checkpoint` | `Goal.swift`, `Enums.swift` |
| 6, 6.13, 6.14 | Merge (2026-12-17): item 23 (two tests); item 2 ports the script's D-30 checks and pins the challenge's `#goal` as number's less the three, and (at its verification) the caps the goal form reads, 12 checkpoints and a name of 300 bytes, 60 graphemes; item 13 `GoalCountFrom`. Verified by mutating a copy of the lexicons: a key the lens lacks, a changed `#checkpoint` required list, any of the three on the challenge's `#goal`, a changed `countFrom` list and the caps each fail a test; only the challenge's own `#goal` description is free | `LensRoundTripTests`, `LexiconFixtureTests`; Node |

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

#176 (P10, D-31, Books and Films) changed no lexicon and none of 01's
files (`git diff 42a9fe7a 7ad3c23e` over `lexicons/`, `kinds.js`,
`spaces.js`, `features.js`, `app.js`, `scale.js`, `tid.js`, `spaceUri.js`,
`trackerService.js` and `validate-lexicons.js` is empty). It added five
foreign collections that Books and Films read and write in the person's
repo (`backend/lib/scopes.js`' `INTEGRATIONS` gained two entries for
them), and taught `connection.js#recordLocalDate` to read a bare date as
the day it names (05's; one clause in 3.6). #177's lexicon keys were
carried at the merge (the log above); its rest adds one lexicon
description to 2.11's item 15 and, in 3.11, `copyTracker`'s restart of a
goal's plan (`trackerStore.js`, 02's; 2.2's `startDate` row already named
it, 3.11's list of what a copy changes did not).

| Section | Change | Rests on |
|---|---|---|
| Header | Update (2026-12-17, web `7ad3c23`): the spec follows the web at `7ad3c23` (its own paragraph after the scope); #176 changed no lexicon and no file of 01's | `git diff 42a9fe7a 7ad3c23e` over 01's files (empty but `backend/lib/scopes.js`, whose `INTEGRATIONS` is 03's) |
| 2.11 | Update (2026-12-17, web `7ad3c23`): item 15 adds `#goal.checkpoints`' description ("bends the pace line between startDate and the deadline", all five copies), which holds only with a deadline; with none the last dated checkpoint ends the line | the five tracker lexicons (`grep -c`: 1 each, 0 on the challenge); `check-goal-pace.mjs` line 730, "dated checkpoints without a date: the last one ends the line" |
| 3.1 | Update (2026-12-17, web `7ad3c23`): a bullet for Bookhive's `buzz.bookhive.book` and Popfeed's `social.popfeed.feed.log`, `.review`, `.list` and `.listItem`: read whole and written by 14's `LibraryService` (`listAll`, and `run`, JS `runOps`: over the network, never the outbox, `swapRecord`, a create's rkey from `generateTid`, this run's creates undone on a failure), built only by 14's `Library` from the record they replace, keeping unknown fields; raw `JSONObject` (14's `LibraryRecord.value`), no lens; their NSIDs 14's (`Library.bookhiveBook`, `Library.Popfeed`), outside `TrackerCollection`; their grant 03's `INTEGRATIONS` step-up, `APP_COLLECTIONS` still 23 | `library.js` (`BOOKHIVE_BOOK`, `POPFEED`, `bookRecord`, `planFilmSave`, `planFilmDelete`, `planUnwatchlist`, `listRecord`), `libraryService.js` (`listAll`, `MAX_PAGES` 40, `runOps`), `BookSheet.jsx` and `FilmSheet.jsx` (`generateTid`), `backend/lib/scopes.js`; Node 22: `node scripts/validate-lexicons.js` (All 27 lexicons OK), `scripts/check-oauth-scopes.mjs` (62 passed), `APP_COLLECTIONS.length` 23 |
| 3.6 | Update (2026-12-17, web `7ad3c23`): a connected source's bare date (Popfeed's `experiencedOn`) never goes through `JSDate`'s `YYYY-MM-DD` rule; 05 `connection.recordLocalDate` reads it as the local day it names | `git diff 3ecea517 7ad3c23e -- src/utils/connection.js`; Node 22: `recordLocalDate({ experiencedOn: '2026-08-15' }, 'experiencedOn')` is `2026-08-15` under `TZ=America/Los_Angeles` (where `new Date('2026-08-15').getDate()` is 14) and `Europe/London`; `2026-02-30` gives null |
| 3.11 | Update (2026-12-17, web `7ad3c23`), at verification: `copyTracker` restarts a goal with a plan through 04 `goalPace.restartedGoal` (from today, or the day after a deadline gone by within the month; its `startDate`, `deadline` and dated checkpoints moved), else re-stamps a `startDate` today with `dayStamp` (#177; 02 §2.15 owns the action) | `trackerStore.js#copyTracker` at `7ad3c23` (`git diff 2ac5180 9c1794f`); `goalPace.js#hasPlan`, `restartedGoal` |
| 4.2 | Update (2026-12-18, K2.2 wave 3): `TrackerJSON.decode` (and the Codable decoder) read a negative zero (`-0`, `-0.0`, `-0e5`) as `.int(0)`, where `JSON.parse` keeps -0: a range goal's `min` of -0 reaches 04's engine as +0, where the JS's status keeps -0, the label the same; harmless, since no stored record holds a -0 and `JSON.stringify(-0)` writes `0`; were one read, a JS figure through `toLocaleString` would print `"-0"` where Swift prints `"0"` | `OrderedJSON.swift#number()` and `JSONValue.init(from:)` at `8075ecc8`, compiled with a probe (Swift 6.4.1, Linux; scratch `k3fold/f01/tkjson`): `-0`, `-0.0`, `-0e5` and `{"min":-0}` are `.int(0)` through both decoders, `encode(.double(-0.0))` is `0`; Node 22 (scratch `neg0.mjs`, `neg0c.mjs`): `JSON.parse('-0')` is -0, `JSON.stringify(-0)` `0`, `goals.js#deriveGoalStatus` on a parsed `{"type":"range","min":-0,"max":5}` at scale 1 with an entry of -0 keeps `min` and `current` at -0 with the label `0  (0–0.5)` (as for 0), `format.js#formatNum(-0)` `-0`, `toLocaleString` `-0`; `GoalEngineTests.signedZeros`; the verify pass of K2.2d's differential run; atproto.com/specs/data-model (an integer is CBOR major 0 or 1; no floats) |
| 4.2 | Update (2026-12-18, K2.2 wave 3): why key order is irrelevant to the PDS: it stores a record as DAG-CBOR, whose map keys are sorted canonically (length first, then bytewise), so the order a client sends reaches neither a stored byte nor the record's CID; 00 §3.1b names the only outputs that keep the JS's order (C-33). 04's `GoalForm.goalFrom` rests on it: a goal's keys need not be written in the JS's order | atproto.com/specs/data-model (records are stored, linked and signed as the data model's normalized CBOR, DAG-CBOR's successor); the DAG-CBOR codec spec (map keys sorted length first, then bytewise); 00 §3.1b, C-33 |
| 4.2 | Critic (2026-12-18, wave 3 fold): the negative-zero paragraph says `encode` writes `.double(-0.0)` as `0`, as `JSON.stringify(-0)` does (it read as if `encode` wrote -0.0) | `JSNumber.swift#jsNumberString` at `8075ecc8` (`x == 0` returns `"0"`), through which `OrderedJSON` writes a `.double`; `JSONValue.swift` L69-71 (the Codable writer, `-0.0` → `0`); Node 22: `JSON.stringify(-0)` and `JSON.stringify({v:-0})` are `0` and `{"v":0}` |
| 4.2, 6 | Update (2026-12-18, K2.2 wave 3): the negative zero is pinned and named at the fold: `OrderedJSONTests.negativeZeroReadsAsZero` (`-0`, `-0.0` and `-0e5` read as `.int(0)` through `TrackerJSON.decode` and `TrackerJSON.decoder`, `{"min":-0}` as `["min": .int(0)]`, `encode(.double(-0.0))` writes `0`) and `JSONCoding.swift`'s header ("One difference drops what the JS keeps: a negative zero (`-0`, `-0.0`, `-0e5`) reads as `.int(0)`, in the Codable decoder too, where `JSON.parse` keeps -0; no stored record holds one (01 §4.2)."); 4.2's paragraph cites both; 6's table gives `OrderedJSONTests` 15 and its lead 181 tests in 01's 21 suites at the fold (the package 738 in 54) | the test and the header in the working tree on `8075ecc8` (`git diff HEAD -- ios/`); `grep -c '@Test'` over 01's 21 suites (`OrderedJSONTests` 15, the rest as the table, 181 in all); `swift test --filter 'OrderedJSONTests\|GoalPaceTests'` (Swift 6.4.1, Linux; scratch `k3fold2/r01/build`): 47 tests in 2 suites pass; the whole package: 738 tests in 54 suites pass; Node 22 (scratch `k3fold2/r01/neg0.mjs`): `JSON.parse` of `-0`, `-0.0`, `-0e5` and `{"min":-0}`'s `min` are -0 (`Object.is`), `JSON.stringify(-0)` `0` |

### For 00 and the README

- No new Swift file, suite, ruling or owner question from 01. The five
  foreign NSIDs are 14's constants (`Util/Trackers/Library.swift`), not
  `Model/Collections.swift`'s; 00 §4.1 needs no 01 row for them.
- 14 keeps its records as raw `JSONObject` values kept whole through a
  read-modify-write (01 fact 1; 14 fact 3, `LibraryRecord`), with no
  `Model/` lens, as 3.1 says: checked, nothing to carry.
- README S0.9's lexicon-description faults gain `#goal.checkpoints`'
  ("between startDate and the deadline", 2.11 item 15), a web fault for
  the owner; S0.10's 01 item (the foreign collections, 3.1) is carried.
- K2.2 wave 3 (2026-12-18): no new Swift file, suite, ruling or owner
  question from 01, and no change to the model's code. 00's wave 3
  paragraph gains a 4.2 bullet (a negative zero reads as `.int(0)`; why
  key order never reaches a stored record). At the fold,
  `OrderedJSONTests.negativeZeroReadsAsZero` pins the negative zero
  (`-0`, `-0.0` and `-0e5` read as `.int(0)` through `TrackerJSON.decode`
  and `TrackerJSON.decoder`, `{"min":-0}` as `["min": .int(0)]`,
  `encode(.double(-0.0))` writes `0`), and `JSONCoding.swift`'s header,
  after the two deliberate differences, names it. So `OrderedJSONTests`
  holds 15 tests (00 §4.6 names the pin), 01's 21 suites 181, and the
  package passes 738 tests in 54 suites.

## Update log (2026-12-25: as built)

Built (README K1.2) and unchanged by the rest of the build but for these:

| Section | As built |
|---|---|
| §4.2 | `JSONValue.foreign` (`Model/JSON/JSONValue+Foreign.swift`): what is read from someone else's repo, the AppView or a catalogue is held to a lexicon's most before anything keeps or draws it (C-240): 200 characters on one line, 3,000 for a note, a description or a reply, 500 in a list, 32 levels deep, 8 marks on a letter |
| §4.2 | the reader takes 512 levels of nesting, and 576 in the app's own kept files, so a record near the limit doesn't lose the file it is in; files are written by `TrackerJSON.encode`, which doesn't recurse (`JSONEncoder` overflowed a background thread's stack on a record some 300 deep) |
| §3.11 | `copyTracker` and a challenge's clone leave out members nested past 32 levels |

## Update log (2026-12-26: the web's second round)

`isRecordMissing` (00 C-263), and `loadBskyProfileRecord` throws for a read
that failed (§1's rows, §2's singleton reads, §5's vector). Both apps had read
a host's 502 as "no Bluesky profile"; `../web-faults.md` §2, the second round,
entry 14.

## Update log (2026-12-26: the web's last round)

`formatStored` is gone from both apps, with its rows and vectors here (§1,
§3.5, §4.11, §5; the dated notes above still name it): nothing but its own
checks called it. A handle of "unknown", the index's placeholder, is read as
none (`JSONValue.noHandle`; 00 C-240).

## Update log (2026-12-28: your Bluesky follows and blocks)

`app.ethogram.preferences` has `bskyGraph` (`#bskyGraph`: `follows`, `blocks`,
`unfollowed`, `unblocked`; web D-36), read by `PreferencesValue.bskyGraph`. What
counts, and what an exception is, is `BskyGraph.Settings`'
(`27-bluesky-graph.md` §1), which reads the record itself: only `true` is on.

## Update log (2026-12-27: spaces in the live form, the address)

00 C-290. §1 item 10, §3.4 and §6.7: a space's address is
`at:space/{authority}/{type}/{skey}[/…]` (`src/utils/spaceUri.js`), read
strictly: 3 or 6 parts, both DIDs DIDs. `isAtURI` is new, and
`SpaceURI.marker` is `SpaceURI.prefix`. The examples and the vectors that hold
a space's address are in that form, and a space tracker's day keys, hashed
from the address, are new (§6.2, by the web's own `tid.js`).

## Update log (2026-12-27: spaces in the live form, the policies)

00 C-290. §1, §3.15, §4.1, §4.10 and §6.9: `SpacePolicy` is the live
network's three policies (`personal`, `member`, `managed`; the web's `POLICY`
at `fe7dc45`, #185), `SpacePublished` what a host publishes into a space, and
`policyLabel` knows them and a group host's. `AppAccess` is gone: which apps
may ask is a field of the policy (`allowedApps`). `SpaceCopy.alpha` is `beta`,
with new words.

## Update log (2026-12-31: what a tracker reached)

Web D-46, P21.3. §1.2, §2.2, §4.5 and §4.6: `#reached`, on the six tracker lexicons, is
`ReachedMark` and `ReachedKind`; `TrackerValue.reached`; `reached` is one of
`Kinds.allowedKeys`' shared keys. Suites: `LexiconFixtureTests`, `LensRoundTripTests`,
`KindsTests`.

## Update log (2027-01-01: how precise a measured figure is, and how a tile is drawn)

Web D-54. §1.2, §2.2, §2.3 and §4.6: `#precision`, on number and the dataset's `#field`, is
`PrecisionDef`; `TrackerValue.precision` and `FieldDef.precision`; `precision` is one of a number
tracker's `Kinds.allowedKeys`. Web D-58. §2.3, §4.5 and §4.6: `tile`, on the six tracker lexicons,
is `TilePicture`; `TrackerValue.tile`; one of `Kinds.allowedKeys`' shared keys. Both are read and
kept, and neither is acted on (00 §8, I-155 and I-159). Suites: `LexiconFixtureTests`, `LensRoundTripTests`, `KindsTests`.

## Update log (2027-01-02: how a challenge is won)

Web D-67. §2.5, §4.5 and §4.7: `winBy`, on the challenge, is `ChallengeWinBy`;
`ChallengeValue.winBy`. Read and kept, not acted on (00 §8, I-170). Suites:
`LexiconFixtureTests`, `LensRoundTripTests`.

## Update log (2027-01-02: which Bluesky app things open in)

Web D-72. §2.7 and §4.7: `bskyApp`, on the preferences and on
`app.ethogram.privateSettings`, is a plain `String?` (an app's id in the web's list, or
`ask`; the lexicon names no values, since the list is the web's to change):
`PreferencesValue.bskyApp` and `PrivateSettingsValue.bskyApp`. Read and kept, not acted on
(00 §8, I-175). Suites: `LexiconFixtureTests`, `LensRoundTripTests`.

## Update log (2027-01-01: how a clock time reads)

Web D-64. §2.7, §4.5 and §4.7: `timeFormat`, on the preferences and on
`app.ethogram.privateSettings`, is `TimeFormat`; `PreferencesValue.timeFormat` and
`PrivateSettingsValue.timeFormat`. Read and kept, not acted on (00 §8, I-163). Suites:
`LexiconFixtureTests`, `LensRoundTripTests`.

## Update log (2027-01-01: what else the private space keeps)

Web D-50. §1.1, §3.1, §4.8: `app.ethogram.privateSettings` is
`TrackerCollection.privateSettings` (a singleton, space only), `PrivateSettingsValue` and
`CheckinTimes`; the personal space's `collections` are 16 (`checkins`, `checkin`, `timer`,
`dashboard`, `dashboard.widget` and `privateSettings` are new); `CheckinsValue.order`;
`PreferencesValue.inPrivateSpace` (00, C-319). The app reads and writes none of the private
ones yet (00, I-148). Suites: `CollectionsTests`, `SpacesTests`, `LexiconFixtureTests`,
`LensRoundTripTests`, `LeakRuleTests`.

## Update log (2027-01-02: where a tracker was put on the board)

Web D-80. §2.3, §4.5 and §4.6: `position`, on the six tracker lexicons, is an `Int?`
(the lower the earlier): `TrackerValue.position`; one of `Kinds.allowedKeys`' shared keys.
Read and kept, not acted on (00 §8, I-181). Suites: `LexiconFixtureTests`,
`LensRoundTripTests`, `KindsTests`.
