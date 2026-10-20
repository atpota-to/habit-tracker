# Concept D: data map

The calls a screen makes. `spec.md` says what the UI looks like,
`architecture.md` says where its code lives, `plan.md` says what to build
next; this file lets a screen builder wire a screen to the data layer
(`src/state/`, `src/services/`, the pure `src/utils/`, `src/constants/`) and
see which screens already call what.

Surveyed at commit `38c7748` (2026-10-20, after P6.18 and P7.2). When you
change an export, update its row here in the same PR. Every name here exists
in the code; a proposal says it is one. The signed-out public pages (P6.19,
D-22) are not described here yet: they are added in their own pass once that
item lands, and `<!-- P6.19 -->` comments mark the spots.

**Tags used throughout**

| Tag | Meaning |
|---|---|
| OFF | Works offline: optimistic store update, localStorage snapshot, IndexedDB outbox op. Safe from any screen. |
| NET | Needs the network now. Say so in the UI when offline (architecture rule 8). |
| AV | Reads the Supabase AppView. Returns an empty value when Supabase is unset or the consumer is dark; almost never throws. |
| PDS | Unauthenticated read of someone's PDS, the PLC directory or the public Bluesky AppView. |
| BFF | Authenticated call to `backend/` with the frontend session token. |

**Six rules that prevent most bugs**

1. Read your own data from `useTrackers()`; write through `trackerStore`
   actions. Never call `services/trackerService.js` writers from a screen:
   they are dead code that bypasses the outbox (no offline, no optimistic
   state, no coalescing).
2. Pass the *current* tracker object from `useTrackers().trackers`, not a copy
   held in component state (`toggleArchive` and `logNumber`'s guardrail read
   the object you pass).
3. `entriesByTracker[uri]` is `undefined` for a tracker with no entries. Use
   `entriesFor(uri)` or `?? []`. For a tracker with a goal,
   `deriveGoalStatus(t, undefined)` means "not loaded" and returns
   `indeterminate`; pass `[]` for "loaded, empty". (A tracker with no goal
   returns `type: 'none'` either way.)
4. Optimistic entries are `{ rkey, value }` with no `uri` or `cid` until the
   next `load()`. Build an entry URI with
   `trackerService.buildAtUri(did, TRACKER_COLLECTIONS.entry, rkey)` (or
   `utils/spaceUri.js#buildSpaceRecordUri` in a space) before using it as a
   like or reply subject or a permalink.
5. Scaled integers in, scaled integers out. Convert with
   `utils/scale.js#toStored(real, scale)` and `fromStored(stored, scale)`.
   Time values are whole seconds (scale 0).
6. Substrates and input methods are code words. Never print them (spec §2.6).
   The plain words are in the tables below.

---

## 1. Reading state

### 1.1 Auth: `hooks/useAuth.js`

`const { isReady, isAuthenticated, offline, needsSignIn, signInReason, session, authError, oauthClient, login, logout, revalidate } = useAuth()`

| Field | Shape | Notes |
|---|---|---|
| `isReady` | bool | false until `oauthClient.initialize()` settles |
| `isAuthenticated` | bool | true on an offline cold launch with a saved token (`offline` is then true): the snapshot paints and writes queue (`oauth-client-backend.js#_enterOffline`) |
| `offline` | bool | signed in on the saved session because the backend couldn't be reached at launch; checked again on `online` and when the page becomes visible |
| `needsSignIn`, `signInReason` | bool, `'expired' \| 'reauth' \| null` | the session is over; writes keep queuing and `effects/SignInPrompt` asks you to sign in again |
| `session` | `{ did, sub, handle, displayName, avatar } \| null` | Bluesky profile fetched by the BFF |
| `authError` | string \| null | from `?error=` on the OAuth callback |
| `oauthClient` | `BackendOAuthClient` singleton | `.agent`, `.capabilities.spaces`, `.readSpace()`, `.proxyCall()`, `.sessionToken` |
| `login(handleOrHostUrl, { redirectPath? })` | full-page redirect | a handle, a DID, or a PDS/entryway URL for Create an account (`config/pdsHosts.js#PDS_HOSTS[i].host`). OAuth returns to `redirectPath` (a same-origin path) or to this page's path; the sign-in passes `screens/auth/authWords.js#returnPathFor(path)` (§5.2) |
| `logout({ discardClock?, reload? })` → `{ ok }` | async | signs out, forgets this device's snapshot, check-in times and spaces cache (`resetTrackers({ forgetSnapshot: true })`, `resetSpaces({ forgetCache: true })`), drops the push subscription and reloads `/`. A clock on a space tracker is committed first; when it can't be, the first call refuses with a toast and a second within a minute discards it. Queued writes stay in the outbox |
| `revalidate()` | Promise | asks the backend about the session again |

Also exported: `hadSession()` → bool (`localStorage['tracker-had-session'] === '1'`),
a boot hint for showing a skeleton instead of a splash.

`oauthClient.agent` has only these methods (each resolves `{ data }`; errors
carry `.code` and `.status`):

```
com.atproto.repo.{createRecord, putRecord, deleteRecord, getRecord, listRecords, describeRepo}
com.atproto.space.{createRecord, putRecord, deleteRecord, getRecord, listRecords, listSpaces}
com.atproto.simplespace.{createSpace, updateSpace, deleteSpace, getSpace, putMember, removeMember, listMembers}
app.bsky.actor.getProfile          (unused)
uploadBlob(bytes, { encoding })    POST /oauth/upload-blob, NET
```

Anything else: `oauthClient.proxyCall('GET'|'POST', nsid, params, body, { atprotoProxy: getAppViewProxyHeader() })`.

### 1.2 `useTrackers()` (`state/trackerStore.js`)

Returns the whole store object through `useSyncExternalStore`, so every write
re-renders every subscriber. For heavy screens add a selector hook in
`src/hooks/` rather than more full subscriptions.

| Field | Type | Notes |
|---|---|---|
| `status` | `'idle' \| 'loading' \| 'ready' \| 'error'` | `ready` at once when a snapshot exists; `error` only if the first load fails with no snapshot, and it stays `error` while a load runs again (`retrying` below); an offline cold start with no snapshot stays `loading` (the gate shows the offline boot screen) |
| `retrying` | boolean | a load is running again after the first one failed (`status` `error`): the gate keeps the app up, so an open flow keeps its draft; a Try again reads it to show itself busy |
| `error` | string \| null | first-load failure message |
| `loadedAt`, `settledAt` | ms \| null | `loadedAt`: the last `load()` this session came back with every read intact (never from the snapshot). `settledAt`: the last one came back at all (whole, partial or failed). An own record missing from the store is gone only once `loadedAt` is set (`utils/trackerPage.js#missingState`: `wait`, `offline`, `failed`, `gone`) |
| `refused` | at-uri[] | trackers whose put the server refused for good this session (the six tracker collections only); a new array on each change. Cleared on sign-out; a later put to the same key that lands takes it off |
| `trackers` | `Tracker[]` | all six substrates, public and space, newest `updatedAt` (or `createdAt`) first, **archived included** (`value.archivedAt`) |
| `entriesByTracker` | `{ [trackerUri]: Entry[] }` | ascending by `value.date`, then `createdAt` (`trackerService.byEntryTime`); no key for a tracker without entries |
| `folders` | `Record[]` | `value.members` = ordered URIs (trackers and challenges). Also holds the **descriptor folder** of every group space you created (`space` set, `members: []`, written by `spaceService.writeSpaceDescriptor`: it is the group's name). Filter those out of any folder grouping with `utils/trackers.js#isSpaceDescriptor` (`trackerFolders` drops them and empty folders) |
| `challenges` | `Record[]` | challenges **you created** (own repo and spaces). Joined ones live in the creator's repo (§2.14) |
| `participations` | `Record[]` | your `challengeParticipant` records |
| `follows`, `blocks` | `Record[]` | `value.subject` = DID |
| `likes` | `Record[]` | `value.subject` = AT-URI |
| `dashboards`, `widgets` | `Record[]` | widgets are flat; resolve with `widgetsForDashboard(uri)` |
| `preferences`, `progress`, `referral`, `profile`, `checkins` | `Singleton \| null` | rkey `self`; `null` means absent or not read yet on this device: a failed read keeps what the store held (§2.16) |
| `runningTimer` | `{ trackerUri, startedAt, category, note } \| null` | the one global clock |
| `timerConflicts` | `[{ trackerUri, startedAt, sessions: [{ rkey, endedAt, seconds }] }]` | sessions stopped on two devices |
| `pendingReferrer` | `{ did, ref } \| null` | resolved `?ref=` inviter awaiting accept or decline |
| `checkinRecords` | `Record[]` | every check-in occurrence, oldest first (`trackerService.byOccurrence`); §2.7 |

`Record` = `{ uri, cid, rkey, space?, value }`. `Singleton` = `{ uri, cid, rkey: 'self', value }`.
Records created optimistically have `cid: null`.

Non-reactive selectors (read current state, subscribe to nothing):
`getTrackerState()` (the whole store),
`entriesFor(uri)` (default `[]`), `trackerByUri(uri)` (`undefined`, not
`null`, when missing), `trackersReady()`,
`foldersContaining(uri)`, `participationForChallenge(challengeUri)`,
`isFollowing(did)`, `isLiked(uri)`, `isBlocked(did)`, `blockedDids()`,
`getDefaultEngagement()`, `getDefaultVisibility()`, `getShowStreak()`,
`isAutoShareEnabled()`, `spaceOf(record)`, `canReference(dest, uri)` (the
leak rule's check: may a record kept in `dest`, a space URI or null, store
`uri`), `isLocalClock(running?)` (§2.8),
`widgetsForDashboard(uri)`, `dashboardByUri(uri)`, `wasRefused(uri)`, and for
check-ins `getCheckins()`, `checkinById(id)`, `checkinsPaused(now)`,
`occurrenceByRkey(rkey)`, `occurrencesFor(checkinId, date?)`. Narrow
subscriptions that re-render only on a check-in change: `useCheckinConfig()`
(`state.checkins`), `useCheckinsKnown()` (the record is read or confirmed
absent: a null `useCheckinConfig()` alone may be a failed read, so never print
"No check-ins yet" on it), `useCheckinOccurrences()` (`state.checkinRecords`).
`claimRefused(uri)` (and `useClaimRefused(uri, active)`, which claims each
refusal while `active`) is for a screen that says itself a tracker wasn't
saved: the dropped-write toast then counts it out (§2.1).

### 1.3 Other hooks and small stores

| Hook or store | Returns | Notes |
|---|---|---|
| `useClock()` (trackerStore) | `{ running }` (= `runningTimer`) | does not tick |
| `useTrackerClock()` (`hooks/useTrackerClock.js`) | `{ running, liveSeconds, liveFor(uri) }` | ticks once a second while a clock runs, not at all otherwise; `liveFor(uri)` is the elapsed seconds when the clock is on that tracker, else 0. The same file has the clock's writes with their words: `startClockWithToast(tracker, { category? })` (starts in the last session's category, `lastCategoryFor`) and `stopClockWithToast()` ("Logged 1h 06m of Reading") |
| `useTimerConflicts()` (trackerStore) | `timerConflicts` | |
| `useForegroundResync()` (trackerStore) | | mounted once in `app/AppRoot.jsx`: `refresh()` when the page becomes visible or comes back from the back-forward cache, at most every 30 s counting every other resync (`startForegroundResync` is the plain form) |
| `useSync()` (`state/syncStore.js`) | `{ online, pending, syncing, waited }` | written only by trackerStore; feeds the sync status slot (spec §10.5). `waited`: changes have waited 3 s without a break (the store's own timer) |
| `useLeveling()` (`hooks/useLeveling.js`) | `{ stats, xp, sources, level, progress, title, earnedIds, earnedBadges, source: 'appview'\|'local', status, referrals, referralPerks, equippedBadge, claimedLevel, hasProgressRecord }` | local `deriveLeveling`, with the AppView XP swapped in when it loads (AV, falls back to local) |
| `useUserLevel(did)` | `{ level, loading, failed, retrying, retry }`, `level` = `{ xp, equippedBadge } \| null` | someone else's level (AV, module cache primed by feedService); a failed read is never cached and is read again on `retry()`, the next mount and coming back online; level and title via `utils/leveling.js#levelingFromXp(xp)` |
| `useOwnRecords()` (`hooks/useOwnRecords.js`) | `'known' \| 'wait' \| 'offline' \| 'failed'` | whether the store's lists of your own challenges, participations, follows, likes and blocks are the whole of them (`utils/ownRecords.js#ownRecordsState`: a whole load this session, or a snapshot painted offline with no load yet). Offer Join, Follow, Track this too or "none" on an absence only when `known`. One answer for every list: after a partial load it can't say which read failed. `ownRecordsNow()` outside React; `ownBlockRead()` → `{ blockedDids, localOutgoing }` for the AppView reads (§3.2) |
| `useLoadRetry(key, shown, { retry, target })` (`hooks/useLoadRetry.js`) | `{ ref, busy, attempt, retry }` | Try again on a screen's own "didn't load" card: holds the load-error toast back while `shown` or busy (§5.3), busy while it reads and while the store's `retrying`, focus to `target()` (default `<main>`) when the card goes and back to Try again when it fails again; key the card's `Empty live` by `attempt` |
| `useLoadErrorCard(active)` (`state/loadErrorStore.js`) | | a screen drawing its own failed-first-load card says so while `active`, and the app's toast (`LoadErrorPrompt`, §5.3) stands aside; `useLoadErrorCardShown()` is the toast's side |
| `useRetryFocus()` (`hooks/useRetryFocus.js`) | `wrap(fn)` | wrap a Try again whose button goes away when the read brings content back: focus then moves to `<main>` rather than the top of the document |
| `useFriendsAppView()` (`hooks/useFriendsAppView.js`) | `{ configured, live, state: 'dark' \| 'unknown' \| 'live' }` | is the AppView proven to answer this session (§3.1); `markAppViewLive()` from a read that came back with rows |
| `useRemindersLive(asked)` (`hooks/useRemindersLive.js`) | bool | web push supported here, the server says reminders are set up, and notifications are allowed: copy that promises a reminder asks this as well as the device flag; `asked` false answers false without asking the server |
| `useCheckinDevice()` (`state/checkinDevice.js`) | this device's check-in settings | times, windows, reminder flags, Later, Let go and the keyboard-shortcuts switch, kept in localStorage (§2.7) |
| `useNotifications()` (`state/notificationStore.js`) | `{ items, lastSeen, loading, failed }` | with `unreadCount(items, lastSeen)`, `refreshNotifications()`, `markAllRead()`, `tsOf(n)`; read state is per device; `failed`: the last read didn't answer (a failed block read too), and the items already shown stay |
| `useSpaces()` (`state/spaceStore.js`) | `{ status: 'idle'\|'checking'\|'ready'\|'unsupported', supported, reason: 'backend'\|'pds'\|null, personal, groups: [{ uri, authority, skey, mine }], membersBySpace, labelsBySpace, busy, error, errorStatus }` | `errorStatus`: the HTTP status of the last failed probe or listing (a 401 or 403 is a refusal signing in again can fix); §2.20 |
| `useSpaceLeaderboard(challenge)` | `{ rows: [{ did, displayName, trackerUri, status }], loading, partial, error, retry }` | private group standings, BFF `/spaces/read`, NET; screens reach it through `hooks/useGroups.js` |
| `useToasts()`, `pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {})` → id, `dismissToast(id)`, `toastShowing(id)` (`state/toastStore.js`) | `toasts[]` | `type` info, success, error; `action = { label, onAction }`; `ttl` 0 is sticky; `dismissible: false` has no close button (§5.3) |
| `useCelebration()` (`state/celebrationStore.js`) | `{ pending, held, retracted }` | `celebrate({ title, kind })` → id, `retractCelebration(id)` (a completion taken back: dropped if not said yet, else its toast comes down), `clearCelebration()`, `holdCelebrations()` → release (the check-in's cards hold them; they are said once the last hold goes), `useCelebrationsHeld()` |
| `useOnboarding()`, `openOnboarding()`, `closeOnboarding()` | `{ open }` | manual replay latch |
| `useIsMobile()` | bool | `(max-width: 999px)`: the spec's 1000px breakpoint |
| `useResolvedDid(actor)` | DID \| null | PDS when `actor` is a handle; null while resolving or on failure |
| `useRecordUri()` | at-uri \| null | from `/profile/:actor/:nsid/:rkey` or `/space/:authority/:type/:skey/:did/:nsid/:rkey` params. `useRecordUriState()` → `{ uri, status, retry }` adds why there is none yet (`ready`, `resolving`, `missing`, `offline`, `failed`, from `useResolvedActor`) |
| `useAvatarUrl(did, blob, fallback)` | URL | NET (`utils/images.js#resolveImageUrl`, cached per DID) |
| `useWakeLock(active)` | | keeps the screen on (a live match: `screens/tracker/game/GameParts.jsx`) |
| `useKeyboardInset()` | sets `--kb` on `<html>` | no screen uses it (§7.4) |

### 1.4 Tracker shape

`{ substrate, uri, cid, rkey, space?, value }`. Read the substrate with
`constants/kinds.js#substrateOf(t)`, the input method with `inputMethodOf(t)`,
the goal with `goalOf(t)`.

Common `value` fields: `$type`, `name`, `description?`, `color?` (label id
`brick slate mustard moss plum kraft`; absent means grey), `icon?` (an emoji),
`prompt?` (the check-in question, at most 120 graphemes; `setTrackerPrompt(t,
text)` trims, clamps and clears), `visibility: 'public' | 'unlisted'`,
`engagement?: 'everyone' | 'followers' | 'following' | 'mutuals' | 'nobody'`
(absent = everyone: a viewer applies the tracker's own field, never the owner's
`preferences.defaultEngagement`, which is only stamped onto new trackers), `goal?`,
`source?: { uri, did?, handle? }` (copied from), `share?: { enabled, every,
includeStreak, message, trigger? }`, `archivedAt?`, `createdAt`, `updatedAt`.
`reminders` is declared on three lexicons but never written: don't start, it
publishes clock times (D-1).

A tracker's colour and glyph, on every screen: `utils/trackerGlyph.js#colorIdOf(t)`
(the label id for `data-label`, through `labelOf`, legacy hexes included;
`'grey'` when it has none) and `screens/shared/TrackerGlyph.jsx`, which draws
`glyphNameFor(t, { kind })` (its emoji, then a word in its name, then how it is
logged, then its substrate; `scripts/check-glyphs.mjs`). A draft or a
challenge's clone draws through `draftAsTracker(draft)` and
`challengeAsTracker(value)`.

| Substrate | Input methods, with plain words | Extra `value` fields |
|---|---|---|
| `number` | `toggle` (yes or no), `counter` (a count), `value` (an amount), `rating` (a rating); `timer` only in old records, never offer it | `unit?`, `scale` 0..6, `rating?: { min, max, labels? }`, `presets?: [{ id, label, value, op: 'set'\|'add', note? }]` (max 12), `entry?: { min?, max?, step?, method?: 'manual'\|'slider'\|'dropdown'\|'cycle', options?: [{ label?, value }] }` (min/max are the guardrails, step the counter step; `method` and `options` (max 24) are declared but read by no code), `connection?` (§2.13) |
| `time` | `clock` (a timer) | `categories: string[]` (max 64, 40 graphemes each) |
| `list` | `note` (a line), `composer` (a page with a title and photos), `choice` (pick a word) | `vocabulary?: string[]` |
| `dataset` | `form` (rows of fields, e.g. a workout) | `fields: [{ key, label, type: 'number'\|'text'\|'choice'\|'rating'\|'duration'\|'toggle', unit?, scale?, min?, max?, labels?, vocabulary?, required? }]` (1 to 32), `rollups?: [{ key, label, expr, unit?, scale? }]` (max 16) |
| `game` | `scorecard` (a game or match) | `format: 'solo'\|'versus'`, `entryMode?: 'generic'\|'cricket'`, `roundFields: #field[]`, `scoring?: { key, aggregation: 'sum'\|'last'\|'count'\|'mean', direction: 'high'\|'low' }`, `resultMode?: 'derived'\|'manual'\|'none'`, `rollups?` |
| `project` | none (steps) | `milestones: [{ id, title, done?, doneAt?, trackerUri?, weight?, dueDate?, order }]` (a linked row never carries `done`), `startDate?`, `targetDate?`; no goal, no entries |

`goal` (the shared `#goal`; numbers are scaled ints):

```js
{ type?: 'streak'|'reach'|'range'|'limit', basis?: 'value'|'count'|'field'|'rollup', key?,
  aggregation?: 'latest'|'sum'|'mean', direction?: 'increase'|'decrease',
  targetValue?, min?, max?, deadline?, startValue?,
  cadence?: { frequency: 'daily'|'weekly'|'monthly'|'yearly', timesPerPeriod?, rate? },
  period?: 'day'|'week'|'month'|'rolling', rollingWindowDays?, scope?: 'current'|'overall' }
```

Two period vocabularies coexist (`cadence.frequency` daily..yearly, `period`
day..rolling); don't mix them. A sum or latest reach with no `period` is
all-time, never "a week". Allowed goal types per input:
`constants/kinds.js#goalsForInput(substrate, inputMethod)` (toggle: no range;
time: no range; list and game: streak and reach only; project: none). Reach
aggregations per input: `REACH_AGG_FOR_INPUT`.

Goal status is derived, never stored:
`utils/goals.js#deriveGoalStatus(tracker, entries, { now })` →
`{ type: 'none'|'streak'|'reach'|'range'|'limit', met: bool|null, progress: 0..1|null, current, target, min, max, unit, direction, label, indeterminate }`
(real numbers). `met` is `null` with no goal; never treat null as done.
`now` is honoured throughout (§4.4).

### 1.5 Entry shape (`to.atpota.tracker.entry`)

Loaded: `{ uri, cid, rkey, space?, value }`. Optimistic: `{ rkey, value }`.
Common value: `tracker` (URI), `trackerKind` (the substrate string), `date`
(`YYYY-MM-DD`, local day), `visibility` (copied from the tracker **when
written**), `createdAt`.

| `trackerKind` | rkey | Value specifics |
|---|---|---|
| `number` | `deterministicEntryRkey(trackerUri, date)`: one per day, a re-log upserts | `value` scaled int (toggle: 1 kept, 0 a recorded miss), `note?`, `auto?` (connection-derived), `backfill?` (imported history) |
| `time` | TID | `value` = whole seconds, `startedAt`, `endedAt`, `date` = local day of `startedAt`, `choice?` = category, `note?` |
| `list` | TID | `value: 1`, `note?`, `title?`, `choice?`, `images?: [{ image: blobRef, alt }]` (max 4) |
| `dataset` | TID | **no `value`**, `fields: [{ key, value? \| text? \| choice? }]`, `note?`, `images?` |
| `game` | TID, edited live | `rounds: [{ index, fields, oppFields? }]`, `startedAt`, `endedAt?` (absent = in progress), `opponent?`, `result?: 'win'\|'loss'\|'draw'`, `value?` (my total) |

A "No X today" is never an entry (D-2); it lives on the check-in occurrence (§2.7).

### 1.6 Other records (value fields)

| Record | Fields |
|---|---|
| folder | `name, description?, members: uri[], color?, icon?, visibility, archivedAt?` |
| challenge | `name, description?, substrate: 'number'\|'time'\|'list'\|'dataset'\|'project'` (no `game`, §2.14), `goal?, template?: { inputMethod, unit, scale, rating, vocabulary, categories, fields, rollups, milestones }, startDate, endDate, allowlist?: did[], icon?, visibility`. The template has no `icon` (the lexicon doesn't declare one and the legacy builders never write one; `joinChallengeByClone` reads `v.icon` first and `template.icon` only as a fallback) |
| challengeParticipant | `challenge, tracker, trackerKind` (same five values, no `game`), `joinedVia?: 'clone'\|'bind', displayName?` |
| follow, block | `subject: did` |
| like | `subject: uri, subjectDid?, subjectCollection?` |
| comment | `subject, subjectDid?, subjectCollection?, text, visibility` (never kept in the store) |
| dashboard | `title, description?, widgets: widgetUri[], color?, icon?, visibility, archivedAt?` |
| dashboard.widget | `dashboard, tracker?, type: 'heatmap'\|'line'\|'area'\|'bar'\|'stat'` (the legacy UI also wrote undeclared `'distribution'`), `title?, config?: { rangeDays, period, aggregation, stat, showGoal, color, basis?, fieldKey? }` |
| preferences | `hand, theme: 'system'\|'light'\|'dark', scheme, uiStyle, quickLog?, navOrder?, onboardedAt?, defaultEngagement?, defaultVisibility?, showStreak?, haptics?, autoShareEnabled?` (`autoShareEnabled` is written by the store but not declared in the lexicon, §9.5) |
| checkins | `checkins: [{ id, name, trackers: uri[], schedule: { kind, count?, period?, days? }, paused?, pauses? }], pausedUntil?, pauses?: [{ start, end? }]` (rkey `self`, §2.7) |
| checkin | `checkin, date, n, answered?: uri[], skipped?: uri[], entries?: uri[]` (D-19), `startedAt, finishedAt?` (rkey `<id>-<YYYY-MM-DD>-<n>`) |
| progress | `equippedBadge?, claimedLevel?` |
| referral | `referrer: did, via` |
| profile | `displayName?, description?, avatar?: blob, banner?: blob` |
| timer | `tracker, startedAt, category?, note?` (in memory it is `runningTimer`) |

---

## 2. Store API by job

Every export below is from `src/state/trackerStore.js` unless noted. "async"
means it returns a Promise. Every write is OFF unless marked NET.

### 2.1 Lifecycle and sync

| Call | Does | Mode |
|---|---|---|
| `initTrackers(agent, did, handle?)` | paints the snapshot `tracker-cache-v2-<did>`, binds `state/checkinDevice.js` to the DID, attaches the online listener, counts the outbox, then flush and load. Idempotent per DID; a different DID resets the store first | `app/effects/useBoot.js` calls it once signed in (§5.2) |
| `resetTrackers({ forgetSnapshot })` | sign-out: memory back to empty and no agent; a load or drain still in flight drops its result. `forgetSnapshot` also deletes the snapshot and this device's check-in times and Later. The outbox is kept (its ops are keyed by DID and drain at the next sign-in) | `useAuth().logout` |
| `load()` async | reads every collection in parallel. A collection whose read fails keeps what the store holds and the load counts as partial (`loadedAt` stays, `settledAt` moves); a failed entries read fails the whole load and keeps everything. Every write still queued or in flight is laid back over the result (`overlayLocalWrites`), so a record written while the reads ran doesn't vanish. Then it merges the space bundles, resolves a pending referrer and forward-syncs connected trackers. Started from `error`, it keeps `error` and sets `retrying` | NET (no-op offline) |
| `refresh()` async | flush, then load (pull to refresh) | NET |
| `flush()` → Promise | drains the outbox oldest `ts` first; a concurrent caller gets the in-flight promise, so `await flush()` really waits. A public put whose record names a space URI anywhere is dropped before it is sent (the leak rule's backstop, toast "A change that would have made private space data public wasn't saved."). A retryable error (offline, no status, 5xx, 408, 429, or the codes `FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING` and `VALIDATION_TRANSIENT_ERROR`) stops the drain and leaves the rest queued; any other error drops the op: dropped **puts** are said in one toast ("A change couldn't be saved and was reverted.", or "N changes couldn't be saved and were reverted.": a pass that drops more while it is up replaces it with the running count) and reload once the pass ends, a dropped **delete** goes silently. A dropped put of a tracker record is noted in `refused` (§1.2); a refusal a screen has claimed (`claimRefused`) is left out of the toast's count | NET |
| `syncConnectedTracker(t, { history = false })` async → `{ ok, capped?, changed? }` | the connection reconcile behind `refreshConnection` and `backfillConnectedTracker` (§2.13); `load()` runs it forward for every connected tracker | NET |
| `startForegroundResync()`, `useForegroundResync()` | §1.3 | |

Risks left: a failed entries read fails the whole load; the store keeps
everything, `settledAt` moves and `loadedAt` doesn't, so a screen built on
`utils/trackerPage.js#missingState` or `screens/shared/LoadNotice.jsx#loadNotice`
says the figures may be out of date (Home and Friends show the cache without a
word: plan, "Known gaps P6.18 left"). There is no periodic retry beyond
reconnect and the foreground resync.

Outbox ops are keyed `did::collection::rkey`, or `did::space::collection::rkey`
for a write into a space (`state/outbox.js#opKey`); a later write to the same
key replaces the queued op.

### 2.2 Logging, by input method

The three ways to log: the one-tap action (`hooks/useOneTap.js` over
`utils/oneTap.js#oneTapFor`: a row on the Trackers list, Home with no check-in
due), the exact value (a check-in card, the tracker page, the log sheet), and a
past day (the log sheet with a picked day).

| Input | One tap or card answer | Exact value | Past day | Notes |
|---|---|---|---|---|
| number · toggle | `tapToggle(t, entries, { note? })` flips today between kept and cleared | `logNumber(t, 1)` kept, `logNumber(t, 0)` a recorded miss | `logNumber(t, 1 \| 0, { date })`, or `editDay` when the day exists | `untapToggle(t, entries)` = `clearDay(t)`. A check-in's "No" is `logNumber(t, 0)` (D-21, below) |
| number · counter | `stepCounter(t, delta = 1, { date?, note? })` → `Promise<{ ok, value }>` | `logNumber(t, total, { op: 'set' })` | `editDay` or `logNumber({ date })` | **`stepCounter` is the only tap path**: a serialized per-(uri, date) accumulator, so rapid taps never lose increments. Never reimplement taps with `logNumber`. It skips the guardrail check. Step = `value.entry.step` |
| number · value | `applyPreset(t, preset, note?)` for a quick pick | `logNumber(t, scaled, { op })` | same with `{ date }` | **Sum-goal rule** (see below) |
| number · rating | `logNumber(t, toStored(n, scale))` | same | same with `{ date }` | five buttons from `value.rating { min, max, labels }` |
| time · clock | `startClock(t, { category? })`, `stopClock()` | `addTimeEntry(t, { startedAt, endedAt, category?, note?, durationSeconds? })` | `addTimeEntry` with past times | §2.8 |
| list · note | `addListEntry(t, { text })` | | `addListEntry(t, { text, date })` | |
| list · choice | `addListEntry(t, { choice })` | | `{ choice, date }` | |
| list · composer | `addListEntry(t, { text, title?, images? })` | | `{ ..., date }` | upload images first, NET (§2.9) |
| dataset · form | `addRow(t, { fields, note?, images?, date? })` | | same with `date` | "Log the same again" = `addRow(t, { fields: lastRow.value.fields })` |
| game · scorecard | `startGameSession`, rounds, `endGameSession` (`hooks/useGameMatch.js`) | `logGameSession(t, { rounds, opponent?, result?, date? })` (the log sheet's finished match) | `logGameSession({ date })` | §2.11 |
| project | `toggleMilestone(t, milestoneId)` (manual steps only) | | | §2.12 |

`logNumber(tracker, valueScaled, { date?, op?: 'add' | 'set', note? })` async → `{ ok }`.
It refuses a non-number tracker (silently), an archived tracker (toast), a
connected tracker (toast) and a guardrail breach (`value.entry.min/max`,
toast with the bound). It writes `{ tracker, trackerKind: 'number', date, value,
visibility, createdAt: now, note? }`, and a new day may fire auto-share (§2.19).

**Sum-goal rule** (decided: spec §5, and "Amounts outside a check-in" in spec
§6). In a check-in an amount card writes the day's total, never a delta: an
empty day with `logNumber`, a logged day rewritten with `editDay`. Outside a
check-in (the log sheet, a tracker's page and its quick picks) an amount on a
sum goal adds to the day (`op: 'add'`); every other number sets it. Editing a
day from History always sets. The writes are worked out by
`utils/trackerPageLog.js` (`amountPlan`, `numberWrite`, `presetWrite`).

**Yes/no "No"** (D-21): a recorded miss, `logNumber(t, 0)`, and the tracker
counts as answered on the occurrence. A 0 on a toggle is a legitimate value
(it breaks a streak honestly).

The check-in logs through exactly these calls and never writes entries another
way (D-2). "No run today" on an amount is a skip on the occurrence, never a 0.

### 2.3 Editing history

| Call | Does |
|---|---|
| `editDay(t, date, valueScaled, { note? })` async → `{ ok }` | number: rewrite a day (or write one that doesn't exist yet); keeps `createdAt`, `visibility`, `backfill`; drops `auto`; `note: ''` clears, `undefined` keeps; refuses a connected tracker (toast) and a guardrail breach (toast); no archived check; no auto-share |
| `clearDay(t, date = today)` async | number: delete the day (silent no-op when connected; no archived check) |
| `editTimeEntry(t, entry, { startedAt?, endedAt?, category?, note? })` async | recomputes value and date when the times change; `''` clears category or note |
| `deleteTimeEntry(t, entry)` async | |
| `editListEntry(t, entry, { text?, title?, choice?, images? })` async | needs text or choice after the edit; `images` undefined keeps the photos, `[]` removes them all, an array replaces them (the kept ones plus new uploads, already blob refs, capped at four; `utils/journal.js#imagesForEdit` builds it). A removed photo's blob goes from the PDS with the edit |
| `deleteListEntry(t, entry)` async | |
| `editRow(t, entry, { fields?, note? })`, `deleteRow(t, entry)` async | |
| `deleteGameSession(t, session)` async (alias `cancelGameSession`) | |
| `restoreEntry(t, entry)` async | Undo for any delete (an rkey-addressed re-put); also undoes a number `clearDay`. Sorts by `createdAt` or rkey, so a restored past entry can sit out of order until the next load. Not for an entry with photos: the PDS drops a deleted record's unreferenced blobs, so the re-put is refused. `entryActions.deleteEntry` offers no Undo for one (`photoCount`; its toast names the photos) and deletes it only after its `confirm` resolves true (the journal, History and a friend card ask with `journal/DeletePhotosSheet.jsx`); without a `confirm` it refuses (false, nothing written) |
| `setEntryVisibility(t, entry, 'public' \| 'unlisted')` async → `{ ok }` | per-entry discoverability |

One dispatch by substrate lives in `utils/entryActions.js`:
`editTargetFor(tracker, entry)`, `deleteActionFor`, `deleteEntry(tracker,
entry, { actions, toast, confirm, milestoneId })` (with Undo, none for an entry with
photos, see `restoreEntry` above), `liveEntryFor`, `readingOf`, `photoCount`,
`deletedWords`. The calls behind it:

| Substrate | Edit | Delete | Undo |
|---|---|---|---|
| number | `editDay(t, date, v)` | `clearDay(t, date)` | `restoreEntry(t, entry)` |
| time | `editTimeEntry` | `deleteTimeEntry` | `restoreEntry` |
| list | `editListEntry` | `deleteListEntry` | `restoreEntry` |
| dataset | `editRow` | `deleteRow` | `restoreEntry` |
| game | the scorecard (`hooks/useGameMatch.js` over `addGameRound`, `deleteGameRound`, `editGameRound`) | `deleteGameSession` | `restoreEntry` |
| project step | `toggleMilestone` | `toggleMilestone` | `toggleMilestone` |

`setVisibility(tracker)` does not restamp past entries, and the feed filters on
each entry's own visibility. Copy must not imply that making a tracker public
publishes its history.

### 2.4 Trackers

| Call | Does |
|---|---|
| `createTracker(substrate, fields, { space? })` async → tracker | TID rkey; record `{ $type, ...fields, createdAt, updatedAt }`. Visibility left undefined takes `preferences.defaultVisibility` (`getDefaultVisibility()`, absent: unlisted, D-6); a space forces unlisted. Stamps `engagement` from `preferences.defaultEngagement` unless set or `'everyone'`. Clamps `prompt`, and drops a `source` or a linked step the destination can't reference (the leak rule). `fields` must already be lexicon-shaped: build them with `utils/trackerDraft.js#buildFields(draft)` (`draftFromPreset(preset)` for a preset) |
| `copyTracker(substrate, record, source { uri, did?, handle? }, { space?, visibility? })` async | Track this too, Duplicate, Discover save: strips timestamps, archive and the source's visibility, so the copy takes the account default (D-20; `visibility` overrides), resets manual milestones (and strips `done` off linked ones), re-stamps `connection.connectedAt` and drops `backfilledAt`, adds `source`; keeps `share`, `engagement` and `goal` as they were |
| `updateTracker(t, fields)` async | merge; a key set to `undefined` is removed. Name, description, icon, color (`undefined` for grey), prompt, unit, presets, rating labels, counter step, categories, vocabulary, fields, rollups |
| `toggleArchive(t)` | reads the passed object's `archivedAt` |
| `setVisibility(t, 'public' \| 'unlisted')` | |
| `setTrackerEngagement(t, mode \| '')` | `''` clears it, and viewers then read everyone (the account default is never inherited). Tracker settings save a real mode instead: `updateTracker(t, { engagement: utils/engagement.js#engagementToSave(mode) })` |
| `applyEngagementToAll(mode, { include? })` async → count | overwrites per-tracker choices; `include(t)` narrows the set (You's settings leave out space trackers); a tracker already on `mode` is counted, not rewritten |
| `setTrackerPrompt(t, prompt)` | the check-in question, trimmed and clamped to 120 graphemes (`PROMPT_MAX`); `''` clears it |
| `deleteTracker(t)` async | deletes the record and **every entry** (bulk), removes it from folders and from every check-in's `trackers` (past occurrences keep the URI), cancels a clock running on it, and forgets a refusal noted for it. It doesn't clean linked milestones, widgets or participations: readers skip unknown URIs |

Locked once entries exist (print why, spec §7: "fixed once you log"):
`inputMethod`, number `scale`, `rating.min/max`, dataset field `type` and
`scale`, a rating column's range, and for a game once matches exist the
format, a cricket scorecard, a score column's type and precision once it holds
data, and the column the score adds up (`utils/gameScorecard.js#gameLocks`,
`screens/tracker/settings/GameEditor.jsx`). Reason text:
`utils/trackerSettings.js#lockNote(count, what)`. Fixed at create: the
destination (public repo or a space). Never locked: everything else. Gaps to
know: `polarity` (build or break a habit) is never stored, it only seeds the
default goal; changing `scale` with zero entries does not rescale stored
presets or the goal; renaming a category or choice word does not rewrite past
entries; guardrails (`entry.min/max`) have no editor.

### 2.5 Goals

| Call | Does |
|---|---|
| `setGoal(t, goal)` | write a complete `#goal`; build it with `utils/goalForm.js` (through `hooks/useGoalForm.js`) |
| `clearGoal(t)` | |
| read | `deriveGoalStatus(t, entriesFor(t.uri), { now })`; "is Save offered" with `goalEquals(a, b)`; the last N periods with `goalPeriods(t, entries, goal, 4)` (both `utils/trackerSettings.js`); words with `goalWords(t, goal)` and `paceWords(t, goal)` (`utils/goalText.js`) |

### 2.6 Folders (D-13: a grouping on Trackers, no screen of its own)

`createFolder({ name, visibility, members })` async (public repo only),
`updateFolder(folder, fields)` async, `toggleFolderMember(folder, memberUri)`,
`deleteFolder(folder)` async (trackers stay), `foldersContaining(uri)`.
Members may include challenge URIs: keep them when saving (the legacy editor
dropped them). Only same-repo members: the store drops any other and says so
(toast, §2.23), and the UI offers only `sameRepo` ones. Skip group descriptor
folders (`utils/trackers.js#isSpaceDescriptor`, §1.2). D-13 leaves no folder
screen: grouped by folder, the Trackers list is their home
(`screens/trackers/FolderTools.jsx`: New folder, and each folder's Edit and
Delete; the sheet sets the name, the trackers and their order, with
`utils/boardGroups.js#folderPickList`, `moveMember` and `folderMembersToSave`).
The record has no order field, so folders keep the store's order among
themselves.

### 2.7 Check-ins

From D-1, D-2, D-11, D-17 and D-19; the lexicons are in §9.

| Piece | Where | Calls |
|---|---|---|
| Setup singleton `to.atpota.tracker.checkins`, rkey `self` | PDS, public | `state.checkins`; `saveCheckins(fields)` (merge-write), `createCheckin({ id?, name, trackers?, schedule?, paused? })` → check-in \| null (at most 32: "You can have up to 32 check-ins."), `updateCheckin(id, fields)`, `deleteCheckin(id)` (past occurrences stay; this device forgets its times), `reorderCheckins(ids)`, `reorderCheckinTrackers(id, uris)`, `moveCheckinTracker(id, uri, toIndex)`, `toggleCheckinTracker(id, uri)`, `setCheckinPaused(id, bool)`, `pauseCheckins(until)` → `{ ok }`, `resumeCheckins()`; a pause is recorded in `pauses` so its days stay out of streaks. Reads: §1.2 (`getCheckins`, `checkinById`, `checkinsPaused`, `useCheckinConfig`, `useCheckinsKnown`). Over a record not known on this device each write reads it first or refuses (§2.16). OFF |
| Occurrences `to.atpota.tracker.checkin`, rkey `<id>-<YYYY-MM-DD>-<n>` | PDS, public | `state.checkinRecords`; `startOccurrence(id, date, n)` → Record (idempotent: one already there comes back untouched), `answerOccurrence(occ, uri, { entryRkey?, entryUri? })` (pass the entry a time, list, dataset or game answer wrote, D-19; a number answer needs none), `skipOccurrence(occ, uri, …)`, `unanswerOccurrence(occ, uri, { reopen? })`, `finishOccurrence(occ)` (keeps the first `finishedAt`); `occ` is the rkey or the Record, each → `{ ok }`; aliases `answerInOccurrence`, `skipInOccurrence`, `unanswer`. Reads: `occurrenceByRkey`, `occurrencesFor(id, date?)`, `useCheckinOccurrences()`. Every edit to one occurrence coalesces on its key, and the drain merges a put with the PDS copy another device may have written (`utils/checkinFlowMerge.js`). OFF |
| This device (localStorage, by DID) | `tracker-checkin-device-<did>`, `tracker-checkin-later-<did>`, `tracker-home-letgo-<did>`; `tracker-keyboard-shortcuts` device-wide (D-17) | `state/checkinDevice.js`: `useCheckinDevice()`, `getCheckinDevice()`, `deviceSettingsFor(id)` → `{ times, window, remind }`, `setCheckinDevice(id, { times?, window?, remind? })`, `laterFor(id, date)`, `setLater(id, date, uri, on)`, `clearLater(id, date)`, `letGoSet()`, `setLetGo(key, on)` (last night's catch-up let go, D1b), `keyboardShortcutsEnabled()`, `setKeyboardShortcuts(on)`. Sign-out forgets the account's keys and drops the push subscription (`settleDeviceSignOut`) |
| Pure logic | `utils/checkin.js` | occurrences for a day, seeded random times, due, waiting and done (`occurrenceStates`), the queue (`queueFor`), Later, catch-up until noon (`catchUpFor`), `streak`, `occurrenceRkey(id, date, n)` and `parseOccurrenceRkey(rkey)` (§9.3); the flow and its summary `utils/checkinFlow.js` (through `hooks/useCheckinFlow.js`); setup `utils/checkinSetup.js` (through `hooks/useCheckinSetup.js`); Let go `utils/homeLetGo.js`; `scripts/check-checkin.mjs`, `check-checkin-flow.mjs`, `check-checkin-setup.mjs` |

Rules: a space tracker never goes into `checkins.trackers[]` or an
occurrence (both are public: the leak rule): the setup writes drop it and say
"Trackers in a private space can't be in a check-in.", and the answer calls
return `{ ok: false }`; a skip is never an entry and earns no XP; a number
tracker logged today outside a check-in counts as answered, except a counter,
whose day is a running count (`utils/checkin.js#asksAgainAfterLogging`);
`checkins` is one record, so two offline devices editing different check-ins
are last-write-wins for the whole record; a new check-in's `id` never reuses
one a past occurrence names (its old occurrence rkeys would collide).

### 2.8 Time and the running clock

The clock is the PDS singleton `to.atpota.tracker.timer/self`, so it follows
the account across devices. The one exception is a clock on a space tracker,
which lives only on this device (the leak note below); don't build any other
device-local clock.

| Call | Does |
|---|---|
| `startClock(t, { category?, note? })` async | stops and commits any running clock first (returns that result, or `null`); if that one can't commit (archived), the new one doesn't start. It checks neither the substrate nor archive on the new tracker: a clock started on an archived tracker commits only after it is unarchived, and one started on a non-time tracker never commits (every stop returns `{ ok: false }` and the clock keeps running until `cancelClock()`). Pass a live time tracker |
| `stopClock()` → `Promise<null \| { ok, rkey } \| { ok: false }>` | single-flight; under 1 s is discarded (`null`); tracker gone: a public clock is discarded once the store is `ready` and kept before (`null`); a space clock whose tracker hasn't loaded keeps running ("This clock's tracker hasn't loaded yet. Try again in a moment."), and one whose tracker is gone for good is discarded ("This clock's tracker is gone, so its session wasn't saved."); archived: toast, keeps running, `null`; else `addTimeEntry`, and the singleton is deleted only on `ok`. The store pushes no success toast: every Stop goes through `hooks/useTrackerClock.js#stopClockWithToast` ("Logged 1h 06m of Reading") |
| `cancelClock()` async | discard with no entry |
| `restoreClock(running)` async → `{ ok }` | puts back a clock `startClock` stopped (the check-in's Undo), as it was; only while no clock runs |
| `isLocalClock(running?)` | the clock is on a space tracker: kept on this device only |
| `settleLocalClock()` async → bool | commits a device-local clock before sign-out; false when it couldn't (`logout` then asks) |
| `setClockCategory(category \| null)`, `setClockNote(note)` | re-put the singleton |
| `addTimeEntry(t, { startedAt, endedAt, category?, note?, durationSeconds? })` async → `{ ok, rkey }` | refuses non-time (silent), archived (toast), invalid dates; `date` = local day of the start |
| `resolveTimerConflict(trackerUri, dropRkeys[], { keep? })` async → `{ ok }` | keep one stop, delete the others; with `keep`, refuses (deletes nothing) when that session is already gone. `deleteTimeEntry`, `editTimeEntry` and a time `restoreEntry` recompute `timerConflicts`, and the page reads them against the live sessions (`timeTracking.liveConflicts`) |

Reads: `analytics.sessionsForDay(entries, dateKey)`,
`durationByCategory(entries, { rangeDays })`, `dailyDurationTotals(entries)`.
Format: `utils/duration.js#formatDurationPadded(seconds)` gives spec §7's
`1h 06m`; `formatDuration` stays `1h 6m`, `2h`, `45m` for share text.
`formatClock` gives the ticking `MM:SS`/`H:MM:SS`. The page and the strip read
`utils/timeTracking.js` (`clockModel`, `todaySessions`, `weekByCategory`,
`categoryChoices`, `liveConflicts`, the category edits). `utils/clock.js` holds
`readLastClock(did)`, `writeLastClock(did, uri)` (localStorage
`tracker-last-clock`), `elapsedSeconds`, `timeTrackers` and
`armedClockTracker`; "Start the last clock" has no screen
(`hooks/useArmedClock.js` is unreferenced, §7.4).

Leak: the timer singleton is public and stores the tracker URI, so a clock on
a space tracker never writes it: the clock lives only in this device's store
and snapshot (`isLocalClock`), a singleton naming a space tracker (written
before that rule) is moved to the device and deleted at the next load, and
the strip says "Only on this device" (`app/RunningClock.jsx`).

### 2.9 Lists

`addListEntry(t, { text?, title?, choice?, date?, images? })` async → `{ ok, rkey }`
(needs text or choice; refuses an archived tracker with a toast; no substrate
check, so pass list trackers only; `images` is cut to 4),
`editListEntry`, `deleteListEntry`. Images: first
`utils/images.js#uploadEntryImages(oauthClient, [{ file, alt }])` →
`[{ image, alt }]` (NET: refuse offline and say so; images cannot ride the
outbox), then `addListEntry({ ..., images })`. Show them with
`resolveImageUrl(did, img)` (async, NET). Max `MAX_ENTRY_IMAGES` (4);
`prepareImage` passes a file of 950 KB or less through untouched (unless it is
HEIC/HEIF) and re-encodes anything larger as JPEG, long edge at most 2048px,
under 950 KB, throwing "That image is too large even after resizing." when no
quality step fits. Both upload helpers call it, so a screen never does. The
log sheet re-picks an entry's word, or None, through `editListEntry(…, {
choice })` (`screens/log/JournalBody.jsx`); a journal's page, its photos and
the composer's rules are `utils/journal.js` (photos through
`hooks/useJournalPhotos.js`; new ones wait in `hooks/useImageDrafts.js` until
they upload).

### 2.10 Datasets

`addRow(t, { fields, date?, note?, images? })` async → `{ ok, rkey }` (at least
one keyed field; never writes `value`), `editRow`, `deleteRow`. Build `fields`
with `draftToFields(fieldDefs, draft)`; prefill with `rowToDraft(fieldDefs,
entry)` or `blankDraft(fieldDefs)` (`utils/dataset.js`). `required` columns
are checked by `dataset.js#missingRequired(fieldDefs, draft)` in the log sheet
and the check-in's workout form (`screens/checkin/WorkoutForm.jsx`). Rollups:
`analytics.parseRollupExpr(expr, keys)` (throws on bad input),
`evalRollup(ast, vars)`, and `dataset.js#rowRollup(entry, ast, fieldScales)`.
`NUMERIC_FIELD_TYPES` (with `toggle`) is the one list; `MEASURE_FIELD_TYPES`
(without it) is what a best or headline figure reads (`headlineMeasure`,
`bestPerField`, `weeklyVolume`, `lastSession`).

### 2.11 Games

`startGameSession(t, { opponent?, date? })` → `{ ok, rkey }`;
`addGameRound(t, session, { fields, oppFields? })`;
`editGameRound(t, session, index, round)`;
`deleteGameRound(t, session, index)` (on a finished match whose result came
from its scores, the three round writes work the result out again; one picked
by hand stays); `endGameSession(t, session, { result? })` (ends a live match:
stamps `endedAt`, may auto-share); `setGameResult(t, session, result)` (a
correction: keeps `endedAt` and the day, never shares);
`setGameOpponent(t, session, name)`;
`deleteGameSession(t, session)`; `logGameSession(t, { rounds, opponent?,
result?, date? })` (a past match, from the log sheet). The live match:
`utils/game.js#liveMatchRkey(entries)` (latest entry with no `endedAt` and no
`result`); a match's state and writes: `hooks/useGameMatch.js` over
`utils/gameScorecard.js`; the record and words: `utils/game.js`
(`matchRecord`, `recordLine`, `scoreWord`, `endButton`).
Totals and results: `analytics.gameSessionTotal(session, scoring, { side:
'mine'|'opp', scale })`, `deriveGameResult`, `isFinishedMatch`,
`winLossRecord`, `headToHead`, `sessionScoreSeries`. Cricket:
`utils/cricket.js#cricketState`, `deriveCricketResult`, `CRICKET_KEYS`,
`MARKS_TO_CLOSE`, `markGlyph`.

### 2.12 Projects

Every milestone edit is a whole-record put through the store's private
`putProject` (not `trackerService.mutateProject`, despite CLAUDE.md).

`toggleMilestone(t, id)` (refuses a linked step: `{ ok: false }` and a toast),
`addMilestone(t, title)`, `addLinkedMilestone(t, { trackerUri, title })`,
`relinkMilestone(t, id, trackerUri | '')`, `removeMilestone(t, id)`,
`renameMilestone(t, id, title)` (blank refused), `moveMilestoneTo(t, id, toIndex)`,
`moveMilestone(t, id, -1 | 1)`, `reorderMilestones(t, orderedIds)`.

Reads: `projectMilestoneStatus(project)` →
`[{ ...m, done, linked, goalStatus, broken, indeterminate }]`;
`projectPercent(project)` → `{ percent: 0..1, indeterminate, done, total }`
(use this one, not `trackerService.projectPercent`). A linked target needs an
active goal, not archived, same repo. "Mark the next step": the first
milestone with `!done && !linked`. Pace: `utils/pace.js#projectPace({
startDate, targetDate, actualPct, today })`. The steps a page, its settings
and New tracker read: `utils/project.js` (`resolveMilestones`, `stepsInOrder`,
`linkedNote`, `projectSpan`) and `utils/projectSteps.js` (the steps model, its
edits and words), with `hooks/useProjectSteps.js` for the writes.

Leak: `putProject` writes the project back where it lives (a space project
into its space) and drops a linked step its repo can't reference
(`keepReachableLinks`); linking one is refused with a toast (§2.23).

### 2.13 Connections (auto-tracking; number only, `isConnectable`)

| Call | Mode |
|---|---|
| `connectTracker(t, connection)` async: writes the config (keeps `connectedAt` and `backfilledAt` when the collection is unchanged), then syncs | OFF write, then NET |
| `disconnectTracker(t)` async: keeps the logged entries | OFF |
| `refreshConnection(t)` → `{ ok, capped?, changed? }`: forward sync (`syncConnectedTracker(t, { history: false })`) | NET |
| `backfillConnectedTracker(t)` → same: history import (`history: true`; tags pre-`connectedAt` days `backfill`; additive when the read was capped, and a whole read recounts the past, removing auto days that no longer count) and stamps `connection.backfilledAt` on success; no toast | NET |
| `backfillWithFeedback(t)`: `backfillConnectedTracker` plus the toasts (§2.23) | NET |
| `previewConnection(connection, scale)` → `{ records /* a count */, entries, capped } \| null` (null only with no agent or no collection); **throws** when the source read fails, so catch it | NET |
| `fetchRepoCollections()` → NSID[] (`describeRepo`; `null` when the read failed, never throws) | NET |
| `fetchSampleFields(collection)` → `{ sample, fields: [{ path, preview }], count }` (`{ sample: null, fields: [] }` with no `count` on failure) | NET |

Build the config with `utils/connection.js#cleanConnection(draft)` (a blank
date field is the source's usual one, `usualDateField`); filter ops
`FILTER_OPS`; summaries with `summarizeEntries`. `deriveEntries` works out a
`distinct` value's first day over every record read and only then cuts to the
window, so the preview, an import and the forward sync agree. Order on save with import:
`connectTracker` first, then `backfillWithFeedback`, so the import uses the new
config. A connected tracker refuses hand logging: hide its log actions and say
why. `distinct` and `sum` need a field: `utils/connectionForm.js#connectionBlocker` says so (and a half-made condition, and this app's own records), and `trackerForm.createBlocker` asks it, before the name. A tracker's settings connect only one with nothing logged (writing its unit and precision with it) and fix the source once it has counted days; a connected count reads as a count (today and the week, `countsRecords`), never as a measurement. The UI (P6.9) is `screens/tracker/settings/ConnectionFields.jsx` over `hooks/useConnectionForm.js`, in New tracker's details step and one page and in the settings' `ConnectionSection`.

### 2.14 Challenges

| Call | Does |
|---|---|
| `createChallenge(fields, { space? })` async | default public (unlisted in a space); `fields.template` from `utils/challenge.js#templateFromTracker` (New challenge builds the whole record with `utils/groups.js#challengeFields`) |
| `updateChallenge(c, fields)`, `deleteChallenge(c)` async | substrate and template are fixed after create |
| `joinChallenge({ challengeUri, trackerUri, substrate, joinedVia?, displayName? })` async | bind your tracker; deterministic rkey (rejoining upserts); written into the challenge's space if it has one |
| `joinChallengeByClone(challenge, displayName?)` async → tracker \| null | copy the template (`inputMethod`, `unit`, `scale`, `rating`, `vocabulary`, `categories`, `fields`, `rollups`; a project's milestones reset with `startDate` now) plus the challenge goal into a new public (or in-space, unlisted) tracker named after the challenge, back-link it with `source: { uri: challenge }`, and join with `joinedVia: 'clone'`. `null` when the challenge has no `substrate` |
| `leaveChallenge(challengeUri)` async | keeps the tracker |
| `participationForChallenge(uri)` → record \| null | |
| `challengeSelfProgress(challenge)` → status \| null | your standing, windowed to the challenge dates (project: manual milestones only) |

D-3: default to your existing tracker when it is compatible (same substrate,
unit, scale and aggregation, public, and `sameRepo` with the challenge),
otherwise the copy; the other option is one tap away:
`utils/challenge.js#compatibleTrackers(challenge, trackers, spaceOf)`. A joined
challenge you didn't create is read with `getRecordFromPds(ownerDid,
collection, rkey)` (PDS) through `hooks/useChallengeRecord.js`. Public
cross-user standings come from `services/challengeService.js#loadChallengeStandings`
(AV, the `trackerapp_challenge_leaderboard` view, §3.17) through
`hooks/useChallengeStandings.js` and `hooks/useChallengeBoard.js` (the board a
screen draws, public or group); group standings from the members' repos
(`useSpaceLeaderboard`, through `hooks/useGroups.js`). Pure helpers:
`utils/challenge.js` (`rankDescriptor`, `challengeLifecycle(value, now)`,
`LIFECYCLE_LABEL`, `challengeProgressFor`, `rankParticipants`,
`CHALLENGE_SUBSTRATES`, `buildTemplate`, `metricFor`, `goalAggregation`),
`utils/challengeView.js`, `utils/groups.js` (rows, ranks, `gapWords`,
`challengeColor`, New challenge's draft) and `utils/challengeEdit.js` (owner
edit, leaving).

**Game challenges.** `constants/kinds.js#isChallengeEligible` allows `game`,
but the challenge lexicon's `substrate` enum, its `#template.inputMethod` enum
(no `scorecard`) and the participant's `trackerKind` enum all leave `game`
out, and the template carries no `roundFields`, `scoring`, `format` or
`resultMode`, so `joinChallengeByClone` would build a game tracker without the
`roundFields` its lexicon requires. The UI leaves game out
(`utils/challenge.js#CHALLENGE_SUBSTRATES`) until a lexicon change adds them
(additive, §9.5).

### 2.15 Social

| Call | Does |
|---|---|
| `followUser(did)`, `unfollowUser(did)` | deterministic rkey; follow no-ops on yourself, someone you follow, or someone you block |
| `likeSubject({ subjectUri, subjectDid?, subjectCollection? })` → `{ ok }`, `unlikeSubject(subjectUri)` | for feed items, `subjectCollection = feedService.FEED_SUBJECT_COLLECTION`; a space subject is refused (`{ ok: false, reason: 'space' }`, toast) |
| `postComment({ subjectUri, subjectDid?, subjectCollection?, text, visibility = 'public' })` async → `{ uri, rkey, space?, value }` \| null | **not kept in state**: hold your own replies in a module cache until the AppView indexes them. On a group-space subject the comment is written into that space (the group type declares `comment`, visibility unlisted) and the returned `uri` is space-form; on a personal-space subject it is refused (null, toast) |
| `blockUser(did)`, `unblockUser(did)` | block also unfollows; never notifies |
| `setDefaultEngagement(mode)`, `getDefaultEngagement()` | account default "Who can like and reply": what new trackers are stamped with (`createTracker`), never read by a viewer; `applyEngagementToAll` stamps it onto existing ones |

Engagement gate (`utils/engagement.js`): `canEngage({ ownerDid, viewerDid,
mode, rel: { viewerFollowsOwner, ownerFollowsViewer } })` (an unknown edge
denies), `effectiveEngagement(t)` (the tracker's own mode, else everyone: viewers
can't read the owner's default), `engagementToSave(mode)`, `engagementOptions(defaultMode)`
(the five modes, the default marked), `needsOwnerEdge(mode)` (then
`feedService.loadRelationship`, AV), `engagementBlockedReason(mode)`,
`ENGAGEMENT_OPTIONS`, `engagementLabel`. Until `useOwnRecords()` is
`known`, a gate that `needsViewerEdge(mode)` and doesn't find your follow
still denies, saying `FOLLOWS_UNKNOWN[own]` instead of its reason, and Follow
toasts `FOLLOW_WAITS[own]` (both `failed` and `offline`; `wait` says
nothing). A feed item's `engagement: null`
means "everyone" to other viewers. Like count including your own fresh tap:
`utils/engagement.js#likeCountWithLocal(item, likes, uri, { known, unliked })`
→ `{ liked, count }`, `max(0, item.likeCount + (liked ? 1 : 0) - (item.likedByMe ? 1 : 0))`;
until your likes are known (`useOwnRecords()`) it takes the AppView's
`likedByMe` as yours unless you unliked it this session. While the AppView is
dark, following and mutuals gates deny everyone but the owner.

Leak: a like is refused on any space item and a reply on a personal-space
item (the records would be public and name the space URI); hide both there
rather than offer a control that is refused.

### 2.16 Preferences, profile, progress

| Call | Does |
|---|---|
| `savePreferences(fields)` async | merge-write the singleton (theme, haptics, defaultEngagement, defaultVisibility, showStreak, onboardedAt, autoShareEnabled) |
| `setHaptics(bool)` | |
| `setDefaultVisibility(v)`, `getDefaultVisibility()` | the visibility new trackers and copies get (D-6, D-20) |
| `setShowStreak(bool)`, `getShowStreak()` | "Show my streak on my profile" on the public preferences record, so other people's clients can honour it (D-10, D-16) |
| `saveProfile(fields)` async → `{ ok }` | merge; a `null` field deletes the key; upload blobs first with `utils/images.js#uploadBlobImage(oauthClient, file)` (NET); refused (toast) when the record isn't known on this device and can't be read now |
| `getBskyProfileRecord()` | NET read of `app.bsky.actor.profile/self`: the record's `value` (not a `Record`), or null when absent, offline or failed |
| `importBskyProfile()` → `{ ok, refused } \| { ok: false, empty: true }` | NET read, then saves; re-references the blob CIDs (no upload) |
| `saveProgress(fields)`, `equipBadge(id \| '')`, `markLevelClaimed(level)` | |
| display | `utils/profile.js#effectiveProfile(profileValue, session)` → `{ hasCustom, handle, displayName, description, avatarBlob, bannerBlob, bskyAvatarUrl }`; `DISPLAY_NAME_MAX` 64, `BIO_MAX` 256 |

A failed singleton read keeps the value the store held (the loaders throw on
a failed read and return `null` only for an absent record). A merge-write over
a singleton not yet known on this device reads the record first
(`confirmSingleton`), or refuses: preferences, profile and check-ins say "Your
settings haven't loaded yet. Try again in a moment." (or "Your profile…",
"Your check-ins…"), and progress refuses quietly (its caller tries again).
`LevelWatcher` adopts a first level only after a complete load (`loadedAt`).
Still, don't write a singleton in reaction to a load that may have failed.

### 2.17 Onboarding

`completeOnboarding()` (sets `preferences.onboardedAt`);
`seedOnboarding(items: [{ id, substrate, fields }], groups: [{ name, icon?, ids }])`
async → created trackers (dedupes ids, creates folders, starts connection
sync). First run (`screens/onboarding/FirstRun.jsx`) passes no folders: its
items come from `utils/firstRun.js#seedItemsFor(ideas, visibility)` (the New
tracker producer, `trackerDraft.js#draftFromPreset` and `buildFields`, with the
question as `prompt` and the visibility chosen); then it writes the Morning
and Evening `times` check-ins with `createCheckin` (or `updateCheckin` on a
replay) and this device's times with `setCheckinDevice`
(`utils/firstRun.js#checkinWrites`, `deviceTimesWrite`), then
`completeOnboarding()`. Ideas: `utils/firstRunIdeas.js` (`IDEAS`,
`ideaGroups`, over `constants/onboardingPresets.js#PERSONAS` and `PRESETS`).
Profile: `utils/firstRunProfile.js` (`probeBskyProfile`, `profileWrite`) with
`hooks/useProfileDraft.js#commitOnboardingProfile`. The gate's predicates:
`utils/onboarding.js#needsOnboarding(state, sync)`, `looksFirstRun(state)`.
`constants/onboardingPresets.js#buildPresetFields` and
`utils/onboarding.js#buildGroups` and `folderDefsFor` are no longer called.

### 2.18 Referral

`state.pendingReferrer` (resolved in `load()`), `acceptReferral()` (writes
`referral/self` once; refuses yourself), `declineReferral()` (writes nothing),
`recordReferral(did, via)`. Capture: `services/referralService.js#captureRefFromUrl()`
in `main.jsx` before the router. Ladder: §3.6.

### 2.19 Sharing to Bluesky

| Call | Does |
|---|---|
| `saveShareConfig(t, cfg)` | `share: { enabled, every, includeStreak, message, trigger }` |
| `setAutoShareEnabled(bool)`, `isAutoShareEnabled()` | account-wide switch |
| `previewTrackerShare(t, { share?, visibility? })` | builds a post and calls `openBskyCompose(payload)` (`state/uiStore.js`: queued until `app/OverlayHost.jsx` registers `app/overlays.js#composeHandler`, then drawn by `app/Composer.jsx` over `hooks/useBskyCompose.js`); `share` is the settings' draft (Message, Include the figure), so the preview is what those settings would post; the payload names the tracker in `subject` and carries the draft's `visibility`, so the composer's privacy sentence reads the choice on screen, saved or not |
| `markTrackerShared(trackerUri)` | the composer's hook calls it only after a first-run preview **posts**. Not now, Esc, the scrim and the close button skip that one post and record nothing, so the next one previews again (P6.14) |
| auto-share (private) | fires after a new number day, every time session, list entry, row, finished match and completed milestone. Stops when: share is off, the account switch is off, connected, archived, **in a space**. Until a tracker's first preview is posted on this device, each post opens the composer; after that they post silently (NET, not the outbox; offline fails silently) and toast "Shared to Bluesky" |

`openBskyCompose` payload: `{ kind: 'log' | 'challenge' | 'invite', message,
mentions?: [{ did, handle, displayName? }], embed?: { $type, external: { uri,
title, description, thumb? } }, link?, ogImageUrl?, trackerUri?, firstRun?,
subject?, visibility?, omitted?, omittedAll? }`. `subject` is the at-uri of
what is shared (a challenge, a board, a tracker): the composer refuses
anything in a space a second time and says when a tracker is off your
profile (by `visibility` when a settings preview passes its draft's, else the
saved one: `utils/shareCompose.js#offProfileName`). `omitted` names the
trackers a summary or a board left out, `omittedAll` says none of a
summary's answers went in; the composer's one privacy sentence says why
(`utils/shareCompose.js#composerPrivacy`). The builders are
`utils/shareText.js` (challenge invite, the summary, the referral invite,
`accountabilityPost`), `utils/shareBoard.js` (a board, a chart) and
`utils/shareLog.js#logShareFigure` (an auto-share's figure: a summed goal in
its own window, "Run this week: 14.1 of 20 km"); with Include the figure off,
no figure goes in the text, the card or the OG image. Every link is public:
a challenge's or a tracker's permalink, else your profile, never the Board.
Triggers per tracker: `utils/shareTriggers.js#triggersFor(tracker)` (the
settings' `SharingSection`), which must match the store's trigger evaluation. Pacing is device-local in
`state/shareStore.js` (`tracker-share-<did>`: the every-N counter, the
"shared before" flag, the once-per-milestone latches); none of it syncs, so a
second device previews its first post again and restarts the count. The
first-run preview opens from inside the store mid-flow; during a check-in
`app/overlays.js#holdsCompose` holds it until the summary (decided in P6.14),
where it opens over D3.

### 2.20 Spaces (`state/spaceStore.js`)

`initSpaces(oauthClient, did)` (`app/effects/useBoot.js`),
`refreshSpaces({ force })` → `{ answered, listed }`,
`ensurePersonalSpace()` → uri \| null, `createGroup({ name, description,
members })` → uri \| null, `createGroupSteps(draft, resume?)` → `{ uri, failed:
null \| 'space' \| 'members' \| 'name', pending, named, error }` (New group:
says where it stopped and carries on from there, never toasts;
`utils/spacesCreate.js`), `nameGroup(space, { name, description? })` → bool
(a group whose name was never written), `loadSpaceLabel(space)` → name \|
null (cached in `labelsBySpace`), `loadMembers(space)` → `[{ did, read, write
}]` (`[]` when refused), `addMember(space, did, access = { read: true, write:
true })` → bool, `removeMember(space, did)` → bool, `deleteGroup(space)` →
bool, `resetSpaces({ forgetCache })` (sign-out calls it). The writers and
loaders are NET and toast their own failures (§2.23); `allSpaceUris()`,
`getSpaceState()` and `subscribeSpaces(listener)` read memory.
Records go into a space through trackerStore (`createTracker(…, { space })`;
children follow the parent URI they name). Every space surface shows
`constants/spaces.js#SPACE_COPY.notEncrypted` verbatim (wording open: D-8).
Gate every cross-reference with `utils/spaceUri.js#sameRepo(a, b)`.
`createGroup` adds members one at a time, so a mid-way failure leaves a
half-made group; `createGroupSteps` is the one that reports it. The settings
page and a group's page read `utils/spacesView.js`.

### 2.21 Dashboards (D-4: extra boards on Trackers)

`createDashboard(fields)`, `updateDashboard(d, fields)`, `deleteDashboard(d)`
(and its widgets), `createWidget(dashboardUri, fields)` (null and a toast for
a space tracker), `updateWidget(w, fields)`, `deleteWidget(w)`,
`reorderWidgets(d, orderedUris)`, `widgetsForDashboard(uri)`,
`dashboardByUri(uri)`. Public repo, OFF. Chart maths: `utils/analytics.js` and
`utils/charts.js`; the boards, their charts and the chart sheet's draft:
`utils/dashboard.js` (`widgetTile`, `goalRate`, `boardOptions`,
`draftFields`); which board a link names: `hooks/useDashboardBoard.js` (§6.5).
Chartable substrates:
number, time, list, dataset; not in a space.

### 2.22 Legacy-only store API (don't build on it)

`getQuickLog`, `saveQuickLog`, `quickLogMode`, `setQuickLogMode`: the Multitrack
Mark page layout in `preferences.quickLog`. Check-ins and the Trackers list
replace Mark, and no screen calls these. Leave the store code (it imports
`utils/quicklog.js`) or remove both together; the one-tap choice is
`utils/oneTap.js#oneTapFor`.

### 2.23 Toasts and haptics the store emits

The new `Toast` renders `toastStore`. Messages the store pushes (rewrite in the
spec §7 voice when you touch them; "lexicon" is jargon):

| Message | Type |
|---|---|
| This tracker is archived. Unarchive it to log. | info |
| It logs itself from another app, so there’s nothing to log by hand. | info |
| Below the minimum of X unit / Over the daily cap of X unit | info |
| This milestone completes automatically from its linked tracker. | info |
| Unarchive this tracker to save the running session | info, 4 s |
| Shared to Bluesky | success, 2.5 s |
| Brought in N days (, from your latest records only). / Nothing new to bring in. | success |
| Couldn't bring in past history. Try again. / Bringing in past history needs a connection. Try again when you're back online. | error |
| A change couldn't be saved and was reverted. / N changes couldn't be saved and were reverted. (one toast, the count running on while it is up) | error |
| A change that would have made private space data public wasn't saved. | error |
| Couldn't queue an offline change. | error |
| This clock's tracker is gone, so its session wasn't saved. / This clock's tracker hasn't loaded yet. Try again in a moment. | info, 4 s |
| Trackers in a private space can't be added to a dashboard yet. | error |
| A tracker in a private space can only be in a folder in the same space. / A project can only link to a private tracker kept in the same space. / Only a tracker kept in the same place as the challenge can join it. / Likes aren't available in a private space yet. / Replies aren't available in a private space yet. (the leak refusals, `LEAK_REFUSED`) | error |
| Trackers in a private space can't be in a check-in. | error |
| You can have up to 32 check-ins. | info |
| Your settings haven't loaded yet. Try again in a moment. / Your profile hasn't loaded yet. … / Your check-ins haven't loaded yet. … | info, 4 s |

`state/spaceStore.js` pushes its own, all `error`: "Couldn't create your
private space.", "Couldn't create the group space.", "Couldn't name the
group.", "Couldn't delete the space.", and the server's message (else
"Couldn't add that member." / "Couldn't remove that member.") from
`addMember`/`removeMember`. Toasts outside the stores: a stopped or switched
clock ("Logged 1h 06m of Reading", `hooks/useTrackerClock.js`), a post
("Shared to Bluesky" with View, `hooks/useBskyCompose.js`), a level-up and a
double-stop (§5.3), a completion (`effects/Celebration.jsx`), an overlay that
couldn't open (`app/OverlayHost.jsx`), and sign-out's clock warning
(`hooks/useAuth.js`).

Haptics: `tapToggle`, `stepCounter`, `toggleMilestone`, `likeSubject` call
`utils/haptics.js#haptic()`, enabled by `setHapticsEnabled(preferences.haptics !== false)`
from the preferences sync effect (§5.3).

---

## 3. Services screens call directly

Own-repo data never comes from a service in a screen (rule 1). Screens call
services directly only for AppView reads, other people's records, Bluesky,
and BFF extras.

### 3.1 Channels

| Channel | Config | Offline | AppView dark |
|---|---|---|---|
| BFF XRPC proxy (`oauthClient.agent`) | `VITE_BACKEND_URL` + `/oauth/proxy` | throws (`err.status` undefined) | n/a |
| BFF extras (`/spaces/read`, `/oauth/upload-blob`, `/moderation/report`, `/api/stripe/*`, `/push/*`) | `VITE_BACKEND_URL` | throws or `null`s | n/a |
| Supabase AppView | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, schema `trackerapp` | caught, empty | empty |
| Public Bluesky AppView | `utils/appViewService.js#getAppViewUrl()` (default `https://public.api.bsky.app`) | `[]`, empty Map, null | n/a |
| PLC directory | `utils/plcDirectoryService.js#getPlcDirectoryUrl()` | throws | n/a |
| Someone's PDS | from their DID doc | throws | n/a |

`services/supabase.js#supabase` is the client or `null` (`requireSupabase()`
returns it or throws; nothing calls it). `!!supabase` means
**configured**, not deployed: with the consumer dark every table is empty and
looks the same as "no activity yet", so "coming online" copy can't be keyed on
empty data alone: `hooks/useFriendsAppView()` → `{ configured, live, state:
'dark' | 'unknown' | 'live' }` is `live` once any AppView read this session
came back with rows (`markAppViewLive()`), and only then is an empty answer
printed as a fact. Never hardcode `plc.directory` or the AppView; go through
the two URL helpers.

### 3.2 `services/feedService.js` (AV; never throws)

Every read but `loadRelationship` and `loadSupporterSet` takes an optional
`onError` (in its options object): a read that failed still answers empty
and `onError` hears it, so a screen can tell "couldn't load" from "nothing
yet". The feeds and `loadEngagement` read the blocks first, with
`blockedDids` and `localOutgoing` from `ownBlockRead()` (§1.3); a block read
that failed fails the read it guards, since it can't say whom to leave out.

| Call | Returns | Dark |
|---|---|---|
| `loadGlobalFeed({ viewerDid, blockedDids = [], localOutgoing, limit = 40, before = null, onError })` | `FeedItem[]`, public, non-backfill, newest `indexed_at` first, blocked authors removed | `[]` |
| `loadFollowingFeed({ did, followees = null, blockedDids = [], localOutgoing, limit = 40, before = null, onError })` | `{ items, followingCount }` (pass `follows.map(f => f.value.subject)`) | `{ items: [], followingCount: followees.length }` |
| `loadUserFeed({ did, viewerDid, blockedDids, localOutgoing, limit = 30, before, onError })` | `FeedItem[]` (`[]` if blocked either way) | `[]` |
| `loadEngagement(subjectUri, viewerDid, blockedDids, { localOutgoing, onError })` | `{ likeCount, likedByMe, comments: [{ uri, did, handle, text, createdAt }] }` | zeros |
| `loadRelationship(viewerDid, ownerDid)` | `{ viewerFollowsOwner, ownerFollowsViewer }` (bool \| null) | both null (deny) |
| `loadFollowCounts(did, { onError })` | `{ followers, following }` | `{ 0, 0 }`: show "Not available yet" rather than a false 0 |
| `loadFollowerDids(did, limit = 200, { onError })`, `loadFollowingDids(did, { onError })` | DID[] | `[]` |
| `loadPublicTrackers(did, limit = 30, { onError })` | discovery rows (§3.15) | `[]` |
| `loadSupporterSet(dids)` | `Set<did>` | empty Set |
| `loadBlockEdges(viewerDid, { onError })` | `{ outgoing, incoming }`, Sets of DIDs (who you blocked, who blocked you) | both empty |
| `loadBlockExclusion(viewerDid, extra = [], { localOutgoing = false, onError })` | `Set<did>` (blocks both ways; with `localOutgoing` only who blocked you, since your own come from the store and an Unblock must count at once; until the store's blocks are known the AppView's outgoing rows count too). `hooks/useChallengeBlocks(viewerDid)` is the cached both-ways set screens use; `useBlockedBy(viewerDid, owner)` → `{ known, blocked, iBlocked, failed, busy, retry }` is one account's side of it (`blocked`: they blocked you; `iBlocked`: the AppView's row of your block, counted only while the store's aren't known; `busy` while the read runs, a Try again after a failure included). A screen about someone else (their profile and its people lists, their tracker, their check-in) shows nothing of theirs until `known`, and fails closed when `failed` (owner, 2026-10-20) | `Set(extra)` |
| `FEED_SUBJECT_COLLECTION` | `TRACKER_COLLECTIONS.entry` | |

Paging: page size N; `hasMore = page.length === N`; next
`before = items.at(-1).indexedAt`; dedupe appended items by `id`. Always pass
`...ownBlockRead()` (the store's blocks, and whether they are the whole of
them). The Following feed
puts every followee DID in a GET URL; very large follow sets can exceed URL
limits.

### 3.3 `services/levelingService.js` (AV)

`loadLevel(did, { onError })` → `{ did, handle, xp, equippedBadge } | null`;
`loadLevels(dids)` → `Map`; `loadLeaderboard({ limit = 50, onError })` →
level rows by XP (xp > 0 only), dark `[]`. Join names with `getProfiles`.
Paging is client-side over the 50.

### 3.4 `services/discoveryService.js` (AV; **throws**)

`isDiscoveryConfigured()` = `!!supabase`.
`loadDiscoverTrackers({ kind = 'all', search = '', sort = 'popular' | 'recent', limit = 60 })`
→ `{ configured, items }`; **throws on a PostgREST error**, so catch it and show
an error state. Save one: `copyTracker(item.kind, item.record, { uri: item.uri,
did: item.did, handle: item.handle })` (OFF). Remember saved state in the store,
not the component, or a re-mount lets someone save twice. Also exported and
uncalled: `loadTrackerSavers(uri, limit = 12)` → `[{ did, handle, created_at }]`
(who copied a tracker, newest first; also **throws**). `search` matches `name`
only (`ilike`), not the description.

### 3.5 Notifications (`state/notificationStore.js` over `notificationService`)

`initNotifications(did)` (the shell), `refreshNotifications()`,
`markAllRead()`, `useNotifications()`, `unreadCount(items, lastSeen)`. The
service is `notificationService.loadNotifications(did, limit = 50,
blockedDids = [])` (newest 50, blocked actors removed both ways); the store
passes `trackerStore.blockedDids()` to `loadNotificationsResult`, which also
says when the read (or its block read) failed (`useNotifications().failed`).
Rows: `{ id, key, recipient_did, type, actor_did, actor_handle, subject_uri,
subject_collection, reason_uri, record, indexed_at, created_at }`, `type` one
of `challenge_invite challenge_join comment follow like referral`. No paging.
It loads at init, on `refreshNotifications()` (opening Notifications) and when
the app comes back to the foreground, at most once a minute
(`app/effects/useBoot.js`). The service's `loadNotificationsResult` takes `{
localOutgoing }` (default: whether your blocks are known, §3.2). Read state is
per device (`tracker-notif-seen-<did>`); the page's words are
`utils/notifications.js` and `utils/youNotifications.js`. AV, dark `[]`.

### 3.6 `services/referralService.js`

Pure: `REFERRAL_XP` 100, `PREMIUM_SCHEMES_AT` 3, `SUPPORTER_AT` 10,
`REFERRAL_TIERS` (`Friend` 1, `Advocate` 3, `Ambassador` 10, `Champion` 25),
`referralTier(count)` → name \| null, `nextReferralReward(count)` →
`{ at, reward } \| null`, `referralPerks(count)` → `{ count, xp,
premiumSchemes, supporter, tier }`. AV: `loadReferralCount(did)` (dark 0; read
through `useLeveling().referrals`), `readReferralCount(did)` → number \| null
(null: not configured or the read failed; the invites page reads this one
through `hooks/useReferralStats.js`, so a failed read is hedged rather than
printed as 0), `loadReferralStats(did)` (=
`referralPerks(loadReferralCount)`), `loadReferralLeaderboard({ limit = 25 })`
→ `[{ did, handle, referrals }]` (no caller yet). Boot: `captureRefFromUrl()`
(stores `tracker-pending-ref` and strips `?ref=`). Store-only:
`getPendingRef()`, `clearPendingRef()`. Links: use `utils/og.js#shareUrl({ ...,
ref: handle || did, to })`, not the unused `buildInviteLink`. The ladder and
the invites page's model: `utils/referrals.js` (`invitesModel`; D-23: only
rewards that exist).

### 3.7 `services/bskyService.js` (PDS; never throws)

`searchActorsTypeahead(query, limit = 8, { onError })` → `[{ did, handle, displayName, avatar }]`
(empty query → `[]`); `getProfiles(dids)` → `Map<did, { did, handle, displayName, avatar, description }>` (the Bluesky bio, the per-field fallback for `effectiveProfile`; chunks of 25,
sequential, no cache). Wrap the typeahead in
`hooks/useActorSearch.js` (debounced 220 ms, stale-safe, excludes chosen);
several profiles for a screen: `hooks/useProfiles.js`.

### 3.8 `utils/didResolver.js` (PDS)

| Call | Returns | Notes |
|---|---|---|
| `getRecordFromPds(handleOrDid, collection, rkey)` | `{ did, pdsEndpoint, uri, cid, value }` | throws (`err.status` set); 2 to 3 round trips, no cache. Never for space records |
| `listRecordsFromPds(pdsEndpoint, did, collection, { cursor, limit = 100 })` | one raw `listRecords` page `{ records, cursor }` | throws (`err.status` set); one page per call, page with `cursor` yourself. The reader for someone else's whole collection (their check-in occurrences, §3.15). Get `pdsEndpoint` from `resolvePdsEndpoint` |
| `resolveDidToHandle(did)` | handle \| null | via the public Bluesky AppView's `getProfile`; caches null forever, even for a transient failure |
| `resolveHandleToDid(handle)` | DID | via the public Bluesky AppView's `resolveHandle`; throws |
| `resolvePdsEndpoint(handleOrDid)` | `{ did, pdsEndpoint, didDoc }` | throws |
| `fetchDidDocument(did)`, `extractPdsEndpoint(didDoc)` | DID doc; endpoint \| null | did:plc through the PLC helper, did:web through `.well-known/did.json`; other methods throw |

### 3.9 `services/postService.js` (NET, not the outbox)

`sendComposedPost(agent, did, { message, mentions = [], embed, ogImageUrl, langs })`
→ `{ uri, cid, rkey }`: mentions become facets after the message; the text is
clamped to 300 graphemes minus the mention line; the OG PNG is uploaded as the
card thumb when it fits. `createBskyPost(agent, did, { text, facets, embed, langs })`
for pre-built posts. Payload helpers: `utils/richtext.js`, `utils/shareText.js`,
`utils/og.js`. Offline: refuse and say so.

### 3.10 `services/reportService.js` (BFF, NET)

`reportingEnabled` (`!!VITE_BACKEND_URL`), `REPORT_REASONS [{ value, label, help }]`,
`REPORT_DETAILS_MAX` 1000, `submitReport(oauthClient, subject, reason, details)`
(subject `{ type: 'account', did }` or `{ type: 'tracker' | 'entry' | 'comment' |
'challenge', uri, did, collection }`, built by `utils/moderation.js#reportSubject`;
throws with `status` and `code`: `not_configured` (503: no backend, no Supabase,
or no report table), `rate_limited` (429: 20 an hour per account), and 401 for a
lapsed session; `utils/moderation.js#reportFailure` turns that into the sheet's
words). The reporter is the session's DID alone (the body names none); the same
open report again within a day answers with it. A private table, deliberately
not a PDS record; the reported person is never told.

### 3.11 `services/supporterService.js` (BFF)

`PATREON_URL`, `stripeEnabled`, `startCheckout(oauthClient, plan: 'monthly' | 'yearly')`
(form POST, navigates away), `openBillingPortal(oauthClient)`,
`fetchSupportInfo(oauthClient)` → `{ supporter: { active, tier, source } | null,
stripeConfigured: bool | null }` (never throws; `hooks/useSupportInfo.js`).
Show Stripe when `stripeEnabled && stripeConfigured !== false`. Stripe returns
to `/settings?support=success&session_id=…` or `?support=cancelled`:
`hooks/useSupportReturn.js`, mounted by `screens/settings/Settings.jsx`,
toasts it, strips the params and, after a success, reads your status again a
few times (the webhook can land after the first read).
`readSupporterSet(dids)` → `Set<did>` \| null (null: couldn't ask; the badge
beside names reads it through `hooks/useSupporters.js`;
`feedService.loadSupporterSet` is the lenient twin feed enrichment uses).

### 3.12 `services/connectionService.js`

Called through the store (§2.13); don't call it from a screen. Exports
`listForeignRecords(agent, did, collection, { maxPages = 40 })` →
`{ records, capped }` (100 a page, so at most about 4,000 records),
`listRepoCollections`, `previewConnection`, `fetchSampleFields`.

### 3.13 `services/spaceService.js`

Called through `spaceStore` (§2.20), the store's `load()`
(`loadSpaceBundle`) and the group hooks (`useSpaceField`,
`useGroupsChallenges`, `useChallengeNotes`, `useSpaceRecord`); don't call it
from a screen.
`loadSpaceChallengeField(oauthClient, space, substrate)` is the group
standings source; `readAcrossMembers` (BFF `/spaces/read`) reads other
members' repos; `probeSupport`/`resetSupportCache` own the cached capability
probe (`tracker-spaces-support`, a "no" expires after 24 h). Pure and safe
anywhere: `isOwnSpace(spaceUri, did)`.

### 3.14 Images (`utils/images.js`, NET)

`uploadEntryImages(oauthClient, [{ file, alt }])`, `uploadBlobImage(oauthClient, file)`,
`resolveImageUrl(did, img)` (async; PDS cached per DID), `imageCid(img)`,
`prepareImage(file)` (§2.9), `MAX_ENTRY_IMAGES`. Online and
signed in only; gate on `useSync().online` and `oauthClient.agent?.uploadBlob`.

### 3.15 Shapes services return

`FeedItem` (from `feedService`, also produced by `utils/feedItem.js#myFeedItems`
and the cold activity mapper `feedItemFromRecords`):

```js
{ id, uri /* entry at-uri = like and reply subject */, actorDid, actorHandle, actorName, actorAvatar,
  actorXp, actorFlair, actorSupporter, trackerUri, engagement /* null = everyone (the tracker sets none) */,
  substrate, inputMethod, fieldSchema, fields, name, icon, color, unit, scale, goal, rating /* the tracker's, from its record */, date, value,
  title, note, choice, startedAt, endedAt, images, createdAt, indexedAt /* cursor */,
  likeCount, likedByMe, commentCount }
// myFeedItems adds: result, type ('entry'|'milestone'), rkey, total, mine: true, tracker, entry
// runningItem: { id: `${uri}:live`, live: true, ... } (no record: no like, no reply; no caller)
```

Spec §5 `FeedCard` groups items by check-in ("Evening check-in · 20:12"), but
check-in occurrences are consumer-ignored (D-2), so the AppView knows nothing
about them. Cards group by check-in: yours from the store's occurrence
records, anyone else's read off their PDS (`hooks/useFriendsOccurrences.js`,
`utils/friendsOccurrences.js`); until those land, or for someone with no
check-ins, by time ("Run · 20:12"). `utils/friendsFeed.js` builds the cards
(`clusterItems`, `cardWords`, `cardGate`).

Discovery row: `{ uri, did, handle, kind /* substrate */, name, description, icon,
unit, save_count, created_at, record }`. Level row: `{ did, handle, xp,
equippedBadge }`. Bluesky profile: `{ did, handle, displayName, avatar }`.

### 3.16 `services/pushService.js` (BFF, NET; check-in reminders, P6.3)

Called through `hooks/useReminders.js` (the setup row's `useCheckinReminder`,
and `useAppReminders`, mounted once in `app/AppRoot.jsx`),
`hooks/useRemindersLive.js` (§1.3) and `state/checkinDevice.js` (sign-out
drops the subscription); don't call it from a screen. The browser: `pushSupport()` → `'ok' | 'unsupported' |
'ios-home-screen'`, `notificationPermission()`, `watchPermission(cb)`,
`subscribeDevice(publicKey)` (from the press: it asks for permission) →
`{ ok, subscription } | { ok: false, reason }`, `deviceSubscription()`,
`dropDeviceSubscription()` (sign-out), `listenToWorker({ onOpen, onResync })`.
The backend (`VITE_BACKEND_URL`, the BFF session token): `getPushConfig()` →
`{ status: 'configured' | 'unconfigured' | 'unknown', publicKey, said }`
(never throws; `cachedPushConfig()` without asking), and `putReminder`,
`deleteReminder`, `reminderStatus`, which **throw** when offline or refused.
What was last sent per check-in is remembered per account
(`sentFingerprint`, `sentEndpoint`). The schedule it sends holds this device's
times or window and time zone (D-1's note): a private backend table, never the
PDS. Pure parts: `utils/reminders.js`; design: `docs/design/reminders.md`.

### 3.17 `services/challengeService.js` (AV; never throws)

A public challenge's cross-user board and who is in it, read from the
`trackerapp_challenge_leaderboard` view (`sql/022`) and the indexed challenge
and participant rows. Each answers empty when the AppView is dark and says
whether it answered, so a screen can tell "nobody yet" from "not on yet" and
from "couldn't read it": `loadChallengeStandings(uri, { limit = 200 })` →
`{ rows, answered, failed }`, `countChallengePeople(uri)` → `{ count,
answered, failed }`, `loadOpenChallenges({ exclude, blocked, viewerDid,
limit = 6, page = 24, now })` → `{ items, answered, failed }` (the public
challenges you could join), `firstFollowedIn(uri, dids)` → did \| null,
`challengeReadsConfigured()` (`!!supabase`). A challenge in a space always
answers as dark (its board comes from the members' repos, §2.14). Through
`hooks/useChallengeStandings.js`, `useChallengeBoard.js`,
`useChallengePeople.js`, `useChallengeDiscovery.js` and
`useFeaturedChallenge.js`.

### 3.18 `services/friendsService.js` (PDS and AV; never throws)

The "You follow them on Bluesky" card on Friends (DD5):
`loadBskyFollows(did, { max = 200 })` → `{ follows: [{ did, handle,
displayName, avatar }], answered }` (who you follow on Bluesky, newest first,
from the public Bluesky AppView) and `loadPublicTrackerNames(dids)` → `{
byDid: Map<did, [{ name, createdAt }]>, answered }` (which of them have public
trackers here, from the app's AppView). `answered` false keeps the card
hidden rather than claim nobody you follow is here. Through
`hooks/useFriendsBluesky.js` over `utils/friendsBluesky.js#blueskySuggestions`.

---

## 4. Pure utils

### 4.1 KEEP (import as is)

| Module | Key exports | Notes |
|---|---|---|
| `utils/scale.js` | `toStored`, `fromStored`, `formatStored` | scale clamped 0..6 |
| `utils/duration.js` | `formatDuration`, `formatClock`, `hmsToSeconds` | add a `1h 06m` variant (§2.8) and the salvaged `hoursMins` |
| `utils/format.js` | `relativeTime`, `timeLabel`, `dayLabel`, `formatNum`, `formatCompact`, `formatReading(real, unit)`, `pluralize` | `formatReading` clashes with `timeline.formatReading` (rename the salvaged one) |
| `utils/goals.js` | `deriveGoalStatus` | the one goal engine |
| `utils/metrics.js` | `habitStreak`, `forgivingStreak`, `successCount`, `loggedPeriodCount`, `periodData`, `periodProgress`, `lastNPeriods` (streak boxes), `lastNDays`, `heatmapDays`, `todayState`, `todayValueScaled`, `valuesByDate`, `recentValues`, `targetCurrentScaled`, `meanScaled`, `habitPeriod`, `habitTarget`, `habitRate`, `habitMultiPerDay`, `habitPerDayMax`, `PERIOD_LABEL`, `PERIOD_THIS`, `goalReached`, `allTimeMaxScaled`, `streakMilestone`, `STREAK_MILESTONES` (3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000), `entriesInScope` | Monday weeks; real clock (§4.4); no imports |
| `utils/analytics.js` | `localKey`, `parseDay`, `dailyItemCounts` (alias `dailyCountEntries`), `dailyDurationTotals`, `withinRange`, `series`, `fillDays`, `buckets`, `fillBuckets`, `bucketLabel`, `calendarCells`, `maxValue`, `distributionByChoice`, `durationByCategory`, `sessionsForDay` (→ `[{ rkey, startedAt, endedAt, seconds, category, note, entry }]`), `findSessionConflicts`, `fieldSeries`, `rollupSeries`, `parseRollupExpr`, `evalRollup`, game helpers (§2.11) | real numbers out, local-day buckets |
| `utils/leveling.js` | `XP`, `cumulativeXpForLevel`, `levelForXp`, `levelProgress`, `TITLES`, `titleForLevel`, `titleUnlockedBetween`, `schemesUnlockedBetween`, `nextSchemeUnlock`, `BADGES`, `BADGES_BY_ID`, `deriveStats`, `computeXp`, `levelingFromXp`, `deriveLeveling` | XP weights are a parity contract with `trackerapp_levels` SQL; check-in records must not score (D-2); imports `constants/schemes.js` for the scheme unlocks |
| `utils/challenge.js` | `rankDescriptor`, `challengeLifecycle`, `LIFECYCLE_LABEL`, `challengeProgressFor`, `rankParticipants` | add `compatibleTrackers`, `templateFromTracker`, `templateFromDraft`, `metricFor` (§7) |
| `utils/connection.js` | `hasConnection`, `getByPath`, `recordLocalDate`, `localDateOf`, `FILTER_OPS`, `matchesFilters`, `flattenPaths`, `deriveEntries`, `cleanConnection`, `summarizeEntries`, `summarizePreview`, `looksLikeNsid`, `previewWindowStart` | the form's rules are `utils/connectionForm.js` (P6.9): `KNOWN_SOURCES` (from `connection.js`, with `knownSource`, `usualDateField`, `countsRecords`, `unitFor`), `sourceOf`, `sourceChoices`, `typedError` and `hiddenWhy` (never this app's own or one-per-account records), `namePlaceholderFor`, `metricOptions`, `metricTitle`, `fieldChoices`, `dateChoices`, `editableConnection`, `chooseSource`, `chooseMetric`, the condition editors, `connectionBlocker`, `readyConnection`, `followUnit`, `withSource`, `withMetric`, `previewFacts`, `previewWords`, `last7Label`, and for a tracker's settings `connectOffer` (nothing logged yet, not a rating), `sourceLocked` (once it has counted), `definitionChanged`, `recountWords`, `checkinStopWords`, `summaryRows` (`scripts/check-connection.mjs`) |
| `utils/spaceUri.js` | `buildSpaceUri`, `buildSpaceRecordUri`, `isSpaceUri`, `parseSpaceUri`, `spaceOfUri`, `rkeyOfUri`, `shortSpaceLabel`, `sameRepo` | parse space URIs only with this |
| `utils/tid.js` | `generateTid`, `generateRkey`, `deterministicEntryRkey` (async), `deterministicRkey` (async) | `crypto.subtle`: HTTPS or localhost only. Over a LAN IP on http, number logging breaks, and so do follow, like, block and joining a challenge (their rkeys come from `deterministicRkey`) |
| `utils/guardrails.js` | `checkGuardrail`, `hasGuardrail` | the store enforces; the UI shows hints |
| `utils/engagement.js` | §2.15, plus `ENGAGEMENT_MODES`, `DEFAULT_ENGAGEMENT` (`'everyone'`) | add `likeCountWithLocal` |
| `utils/profile.js` | `effectiveProfile`, `DISPLAY_NAME_MAX`, `BIO_MAX` | |
| `utils/images.js` | §3.14 | NET |
| `utils/richtext.js` | `utf8Len`, `buildRichText`, `externalEmbed`, `clampPostText` | add the grapheme budget and `hostOf` |
| `utils/og.js` | `ogImageUrl(params)`, `shareUrl({ ref, to, ... })` | URL builders; the functions may not be deployed |
| `utils/appLink.js` | `appOrigin`, `buildAppLink` | |
| `utils/pace.js` | `daysBetween`, `targetPace`, `targetPaceForTracker`, `projectPace` | `targetPaceForTracker` needs a `reach` goal and `value.startDate`; only projects carry `startDate` and projects have no goal, so today it never returns a pace (use `targetPace` with explicit dates) |
| `utils/cricket.js` | §2.11, plus `CRICKET_TARGETS`, `faceValue`, `cricketDecided` | |
| `utils/emojiSearch.js` | `searchEmojis`, `suggestEmojis` | |
| `utils/feed.js` | `buildFeed(trackers, entriesByTracker)` → `[{ date, items }]` | excludes backfill but not unlisted |
| `utils/haptics.js` (`haptic(kind)`, `setHapticsEnabled`, `isHapticsSupported`), `utils/geom.js` (`prefersReducedMotion`; `haptics.js` imports it), `utils/device.js` (`isTouchDevice`, `isWakeLockSupported`), `utils/mobileAutofocus.js` (`initMobileAutofocusGuard`) | | haptics exist only where the Vibration API does (not iOS) |
| `utils/versionService.js` | `init`, `onUpdate`, `getVersionInfo`, `checkForUpdates`, `setBusy`, `applyPendingReload` | busy flag: §5.5 |
| `utils/agentInstructions.js` | `loggableTrackers`, `spaceTrackersLeftOut`, `buildAgentInstructions`, `buildSkillFile` | excludes game, archived and connected trackers, and any in a space (the leak rule: an agent writes public entries) |
| `utils/didResolver.js`, `plcDirectoryService.js` (`getPlcDirectoryUrl`, `setPlcDirectoryUrl`, `buildPlcDirectoryUrl`, `fetchFromPlcDirectory`), `appViewService.js` (`getAppViewUrl`, `setAppViewUrl`, `buildXrpcUrl`, `getAppViewProxyHeader`) | §3.8 | `getAppViewProxyHeader()` is hardcoded to Bluesky; the two setters write `tracker-appview-url` / `tracker-plc-directory-url` and no screen calls them (no settings row exists) |
| `utils/landingSample.js`, `utils/landingModel.js` | `buildLandingWeek(now)`, `landingMoment(now)`, `LANDING_WEEK_DID`, `LANDING_TIME`; `landingModel(now)` (`LANDING_TILES`, `LANDING_CHALLENGE`) | `dayKey` comes from `dates.js` |
| `constants/kinds.js` | `SUBSTRATES` (`NUMBER` … `PROJECT`), `SUBSTRATE_ORDER` (six, game included), `SUBSTRATE_META`, `INPUT_METHODS`, `INPUT_METHOD_META`, `GOAL_TYPES`, `GOALS_FOR_INPUT`, `REACH_AGG_FOR_INPUT`, `PRESET_CATALOG`, `substrateOf`, `inputMethodOf`, `goalOf`, `hasActiveGoal`, `usesDayRkey`, `usesTidRkey`, `isConnectable`, `isChallengeEligible`, `canAttachImages`, `goalsForInput` | `PRESET_CATALOG` has no list-note preset (salvage `NOTE_PRESET`); `isChallengeEligible` admits `game`, which the challenge lexicons don't (§2.14); `goalsForInput('project')` is `[]`, and an unknown pair is `['none']` |
| `constants/onboardingPresets.js` | §2.17 | `buildPresetFields` duplicates `buildFields` by hand; merge once both live in utils |
| `constants/spaces.js` | `SPACE_TYPES`, `PERSONAL_SKEY`, `SPACE_COLLECTIONS`, `spaceAcceptsCollection`, `POLICY`, `APP_ACCESS`, `policyLabel`, `DESTINATION`, `SPACE_COPY` | must match the two space lexicons byte for byte |
| `constants/gamePresets.js` | `GAME_TEMPLATES`, `toDraftRoundFields` | emits the legacy field-builder draft row; the new field builder must accept it |
| `constants/schemes.js`, `features.js`, `emojis.js` | | schemes are visually inert but still level and referral rewards: product decision owed. (`uiStyles.js` was deleted at the swap: its one importer, the legacy `utils/theme.js`, is gone, and the `preferences.uiStyle` ids live on in the lexicon enum only; `PreferencesSync` drops the field, D-12.) |
| `config/pdsHosts.js` | `PDS_HOSTS [{ id, name, host, domain, region, recommended? }]` | Create an account |
| `services/trackerService.js` constants | `NS`, `TRACKER_COLLECTIONS`, `TRACKER_SUBSTRATES` (`TRACKER_KINDS` is a deprecated alias), `todayLocalDate(d = new Date())`, `buildAtUri`, `byEntryTime` | the loaders (`loadAllTrackers` over `loadTrackersOfKind`, `loadEntriesByTracker`, `loadFolders`, `loadChallenges`, `loadParticipations`, `loadFollows`, `loadLikes`, `loadBlocks`, `loadDashboards`, `loadDashboardWidgets`, the five singleton loaders and `loadBskyProfileRecord`) are store-only; `loadEntries` and the writers (`createTracker`, `updateTracker`, `deleteTracker`, `logNumber`, `appendEntry`, `deleteEntry`, `deleteEntryForDate`, `mutateProject`, `toggleMilestone`, `projectPercent`) are dead: nothing calls them (other importers take only the constants) |

### 4.2 KEEP with a fix

| Module | Fix |
|---|---|
| `utils/labels.js` | keep `LABELS`, `LABEL_IDS`, `labelOf`, `labelName`; delete `labelVar`, `labelHex`, `TINTS`, `tintFor` (Multitrack tokens). The new UI applies `data-label="<id>"` and `tokens.css` maps it to `--l-solid`, `--l-on`, `--l-tint`, `--l-ink`, `--l-dot` (architecture rule 3), with dark tint and ink (spec §3.3a). Time-category shading needs a new rule (the old one was opacity ramps) |
| `utils/theme.js` | rewrite as `app/theme.js` (§5.4) |
| `utils/shareText.js` | exports `APP_NAME` (`'tracker'`), `logPostText`, `logCardEmbed` (the store's auto-share), `challengeInviteText`, `challengeCardEmbed`, `referralInviteText`, `inviteCardEmbed`, `widgetPostText`, `widgetCardEmbed`. `challengeInviteText` and `challengeCardEmbed` say "league"; spec says "challenge". The text builders exist already; what gets salvaged is the payload assembly around them (§7.1) |
| `utils/exportData.js` | `exportTrackerCsv` treats game as number; `exportAllJson` omits blocks, progress, referral, profile, runningTimer and (P1.3) check-ins |
| `utils/quicklog.js` | the store imports it; Mark is gone (§2.22) |

### 4.3 LEGACY (delete at the swap, after salvage)

`utils/timeline.js` (the engine: `xOf`, `nowX`, `marksFor` and the per-substrate
mark builders, `logLines`, `LANE`, `ZOOMS`, `labelForWindow`, `colIndexAt`),
`utils/homeView.js`, `soloView.js`, `soloBodyView.js`, `profileView.js`,
`leaguesView.js`, `insightsView.js`, `trackSettingsView.js`, `createView.js`,
`feedTimeline.js`, `sheetRoutes.js` (each after its §7 salvage),
`utils/hand.js` (D-12), `utils/navConfig.js` (D-12), `utils/navDirection.js`
(view transitions), `utils/theme.js` (replaced). State and hooks:
`state/chromeStore.js`, `state/timelineStore.js`, `state/screenStore.js`
(its remembered keep-awake flag `trackerapp:keepAwake` and focus mode;
`hooks/useWakeLock.js` is separate and kept), `state/clockStore.js` (a re-export shim; import from
trackerStore), `hooks/useChrome.js`, `hooks/useClosePage.js` (rule moves to
`app/nav.js`). `state/uiStore.js` and `state/router.js`: see §8.

CLAUDE.md is stale on four points this file relies on: `src/utils/sky.js` does
not exist (the clock thresholds are inline in `utils/theme.js`); there are six
substrates (game), not five; the milestone chokepoint is
`trackerStore.putProject`, not `trackerService.mutateProject`; the theme
"system" means the clock today, the OS after the rewrite.

### 4.4 Gotchas in the kept utils

- **Real clock leaks.** `metrics.habitStreak`, `periodProgress`, `lastNDays`,
  `todayState`, `todayValueScaled`, `analytics.withinRange`, `fillDays`,
  `fillBuckets`, `calendarCells`, `format.relativeTime`, `dayLabel` call
  `new Date()` internally, so `deriveGoalStatus({ now })` only partly honours
  `now`. Fixture shots and check scripts with a fake date drift unless the
  browser clock is pinned too (§10.3).
- **Day keys.** Four implementations (`analytics.localKey`,
  `timeline.dayKey`, `trackerService.todayLocalDate`,
  `connection.localDateOf`, plus private copies). All local time. Never
  `new Date('YYYY-MM-DD')` (that is UTC midnight); use `parseDay` or
  `parseDayKey`. Consolidate into `utils/dates.js` over time.
- **Deadlines.** The goal form writes a local-midnight ISO; `parseSpec` wrote
  UTC midnight. Pick local midnight.
- **Week boundary.** `metrics` uses Monday weeks; P1.2 must decide the same
  for `count` per week and the one-rest-day rule (open question, §9.6).

---

## 5. Bootstrap, global effects, routes

### 5.1 Boot order today

| Step | Where | What | Keep? |
|---|---|---|---|
| 1 | `index.html` | `<html data-theme-mode data-hand>`, `meta theme-color #ECEBE6`, Archivo from Google Fonts, iOS metas (`black-translucent`, `viewport-fit=cover`), the pre-paint theme script, `/theme.css`, `/main.css` | rewrite the theme script and meta; drop the stylesheet links and Archivo; keep the iOS metas and pad `env(safe-area-inset-top)` |
| 2 | `main.jsx` | `captureRefFromUrl()` (must stay first: before the router and before OAuth strips params) | keep |
| 3 | `main.jsx` | `initTheme()`, `initHand()` | replace with `app/theme.js`; drop `initHand` |
| 4 | `main.jsx` | `initMobileAutofocusGuard()`, `versionService.init()` | keep |
| 5 | `main.jsx` | `createBrowserRouter([{ path: '*', element: <App/> }])`, StrictMode | use the `app/routes.jsx` table; every `init*` must stay idempotent (StrictMode double effects) |
| 6 | `App.jsx` | `refreshAutoTheme` every 60 s and on visibility | replace with a `matchMedia` listener in `app/theme.js` |
| 7 | `components/Layout.jsx` | the gate and the init calls (§5.2) | move to `app/Shell.jsx` and `app/effects/` |

Import-time side effects in kept code: `trackerStore` subscribes to
`spaceStore` and reloads when the set of spaces changes; `syncStore` seeds
`online` from `navigator.onLine`.

### 5.2 The gate to re-create (with fixes)

Today (`Layout.jsx`):

```
effect [isAuthenticated, oauthClient, session]:
  if (isAuthenticated && oauthClient.agent && session.did)
    initTrackers(oauthClient.agent, session.did, session.handle)
    initNotifications(session.did)
    initSpaces(oauthClient, session.did)
if (!isReady)          return hadSession() ? <Shell skeleton/> : <BootSplash/>
if (!isAuthenticated)  return <Login/>       // landing, /sign-in, /create-account
needsOnboarding = status === 'ready' && !preferences?.value?.onboardedAt
                  && trackers.length === 0 && folders.length === 0
if (onboardingOpen || needsOnboarding) return <Onboarding/>   // instead of the Shell
return <Shell/>
```

Fixes the new shell should make:

1. **Mount the global effects above the gate.** Today none of the watchers,
   the Toaster or the preferences sync run during sign-in or first run, so
   toasts are invisible, the synced theme isn't applied and the store's
   `openBskyCompose` does nothing. Put `RouterBridge`, the toast host, the
   overlay host and `PreferencesSync` in a root that is always mounted.
2. **Offline cold launch.** `initialize()` reports signed-out when
   `/oauth/session` can't be reached (the token is kept) and `useAuth` then
   clears `tracker-had-session`, so the offline-first store never starts.
   Treat "token present, network error" as signed in offline (use
   `tracker-backend-did`, paint the snapshot, let the outbox queue). This
   changes `oauth-client-backend.js`/`useAuth.js`: give it its own plan item.
3. **Onboarding gate.** An existing user on a new device, offline with no
   snapshot, gets `ready` with empty arrays and would see first run. Also
   require a successful online load (or `getSync().online`) before opening it.
   Put the predicate in `utils/onboarding.js#needsOnboarding(state, sync)`.
4. **Sign-out.** `logout()` resets nothing (`trackerStore`, `spaceStore`,
   `notificationStore` keep the old account; `resetSpaces()` is never
   called). Call `resetSpaces()` and reload the page after `logout()`.
5. **Session expiry.** Detect 401 `FRONTEND_SESSION_INVALID` and
   `OAUTH_SESSION_MISSING` and prompt sign-in. Today the first is permanent,
   so the outbox drops every queued op; the second is retryable, so the drain
   stalls on the first op until the session comes back (store change; own
   plan item).
6. **OAuth params.** The router is created before `initialize()` strips
   `?session=&did=`, so `useLocation().search` still holds the token until the
   next navigation. Never copy `location.search` into a share link or a log.
7. **OAuth landing path.** The callback returns to the path sign-in started
   from (`origin + pathname`, the query dropped). `/sign-in` and
   `/create-account` already redirect to `/` when signed in (`AppRoutes`);
   keep that in `app/routes.jsx`, and keep deep paths working. As built,
   `screens/auth/authWords.js#returnPathFor` keeps the deep link's query
   (less `ref`, `session`, `did` and `error`), so a group page's `?group=`
   survives sign-in and first run.

A flow's address boots by `app/gate.js#flowBootShape`: `'flow'` (BootScreen
inside FocusLayout) once the session has resolved or `hadSession()`,
`'neutral'` (a plain page) before that, `null` offline or for any other
address. First run's lazy fallback is `<Lazy bootShape="first-run">`
(spec §10.5).

### 5.3 Global effects the shell must re-create

Homes follow `architecture.md` (`src/app/effects/`, one file each).

Where they mount today: `useAppUpdater` runs in `Layout` above the gate;
everything else (`RouterBridge`, the watchers, the overlay, the toaster, the
clock strip, `useKeyboardInset`) lives inside `Shell`, which also renders for
the `hadSession()` boot skeleton. So they run during the skeleton, but not on
`Login` or `Onboarding`. `Shell` also writes `--dock-h` and `--clock-h` on
`<html>` (legacy layout variables; drop them).

| Today | Does | New home |
|---|---|---|
| `RouterBridge` | registers `navigate` and `location` in `state/router.js` for non-component code (drop the `data-nav` view-transition attribute) | `app/effects/RouterBridge.jsx` |
| `SettingsSync` | applies `preferences` to the page, skipping repeats: theme, haptics (drop hand, scheme, uiStyle) | `app/effects/PreferencesSync.jsx` |
| `LevelWatcher` | waits 1500 ms for the level to settle; first run adopts silently (`markLevelClaimed`); a rise toasts `Level N · <title>` with "See it" → achievements, then `markLevelClaimed`; never lowers `claimedLevel` | `app/effects/LevelWatcher.jsx` |
| `GoalWatcher` | celebrates goal met, project 100%, toggle streak milestones, only on a real false-to-true change (first observation is silent) | `app/effects/GoalWatcher.jsx` (pure diff in `utils/completions.js`) |
| `ReconcileTimerWatcher` | one toast per conflict key `trackerUri::startedAt` ("A timer was stopped on two devices", 8 s), action Resolve | `app/effects/ReconcileTimerWatcher.jsx` |
| `CelebrationOverlay` | `haptic('celebrate')`, clears after 1900 ms (1300 ms reduced motion), never blocks taps; give it an `aria-live` region | `app/effects/` + `ui/Toast` |
| `Toaster` | `role="status" aria-live="polite"`, tap to dismiss, one action button, error tone; a pressed toast puts focus on `<main>` (an open sheet keeps it). Above the tab bar on a phone, bottom right on desktop; at the top while a sheet is open on a phone; on the check-in's page, under its bar on a phone and top right beside its column on desktop. A toast pushed with `{ dismissible: false }` (`effects/useStateToast.js`: `SignInPrompt`, `LoadErrorPrompt`) has no close button and stays; while one is up the Toaster publishes their height plus the region's gap on `<html>` as `--toast-hold`, which moves the check-in's page (its sync line, then the card) down on a phone (spec §10.5) | `app/effects/Toaster.jsx` + `ui/Toast` |
| `LoadErrorPrompt` | a failed first load with nothing on the device: a toast that stays, with Try again (`refresh()`). It stands aside while a screen draws its own "didn't load" card (`state/loadErrorStore.js#useLoadErrorCard(shown)`), and that card is announced (`Empty live`). Cards built on `hooks/useLoadRetry` (Home, the check-in, its summary, the check-ins list and setup, the log sheet's picker, You's and Achievements' level card, Blocked accounts, Settings' Your data and Agent access) and `screens/shared/MissingRecord#TryAgainButton` show Try again busy while the store's `retrying` | `app/effects/LoadErrorPrompt.jsx` |
| `RunningClockChip` | 1 s tick while a clock runs, Stop then "Logged 42m", name opens the tracker | `app/RunningClock.jsx` (P6.4) |
| `useAppUpdater` | `setBusy(!isReady \|\| isFlowPath(pathname))`, `applyPendingReload()` on path change | the shell, with `isFlowPath` re-keyed and open overlays with drafts reported as busy (§5.5) |
| sync status (`mt/Status`) | offline / `offline · n` / syncing / `syncing · n` / `queued · n` / nothing | `app/SyncStatus.jsx`, under the account in the sidebar; on a phone its own line under a tab page's title (in the back row on a sub-page), and under a flow's bar at both sizes. Those in-page placements draw offline and unreachable at once and the online words only once `waited`, so a write that lands never moves the page (spec §10.5) |
| scroll to top, focus `<main>` on route change | | the shell |
| notifications badge | `unreadCount` on the You tab, `9+` cap | `TabBar`, `Sidebar` |
| Stripe return | `?support=` toast, strip params | `hooks/useSupportReturn.js`, mounted at `/settings` |
| (new) foreground resync | `visibilitychange` to visible → `refresh()` | the shell |
| (new) keyboard shortcuts | spec §8, switchable off | `app/keyboard.js` |

### 5.4 Theme: dark mode is required (D-5)

Change these together in one PR or the theme flashes or comes out wrong:

1. **`index.html` pre-paint script.** Read the cached choice; resolve `system`
   (or absent) with `matchMedia('(prefers-color-scheme: dark)')`; set
   `data-theme="light"` or `"dark"` on `<html>`; set `theme-color` to the
   spec's page colour (`#FFFFFF` light, `#131218` dark). Stop writing the
   inline `html.style.background` (an inline style beats the token CSS). Ship
   two `<meta name="theme-color" media="(prefers-color-scheme: …)">` tags for
   the System case and have the script set both when the choice is pinned.
2. **`app/theme.js`** (replaces `utils/theme.js`): `resolveTheme(choice)`,
   `setTheme(choice)` (applies, caches, updates the meta), `initTheme()`, and a
   `matchMedia` change listener while the choice is System (replaces the
   60 s clock tick in `App.jsx`). Cache key: either reuse
   `tracker-color-mode` and allow `system`, or use a new key and treat an old
   `light`/`dark` value as pinned. Today's `system` means "by the clock,
   08:00 to 18:30": that meaning goes.
3. **`PreferencesSync`**: map `preferences.theme` (`system`, `light`, `dark`,
   absent = system) to `setTheme`. The setting writes
   `savePreferences({ theme })` and calls `setTheme`.
4. **`vite.config.js`**: manifest `theme_color` and `background_color` are
   `#ECEBE6` (one static value; use the light page colour; P7.2 finishes it).
5. **`tokens.css`**: light on `:root`, dark on `:root[data-theme="dark"]`
   (architecture). Components never branch on the theme.
6. **Harness**: `shoot.mjs` seeds `tracker-color-mode`; seed the new key,
   keep `preferences.theme` in the fixture, add `--theme system` and put the
   theme in the file name (§10.3).
7. **Lexicon**: the `preferences.theme` description still calls `system`
   legacy; replace it (draft in §9.4).

Root attributes that go away with the legacy CSS: `data-theme-mode`,
`data-hand`, `data-nav`, `data-clock`, `html.focus-mode`, `data-color-scheme`,
`data-ui-style`.

### 5.5 PWA and updates

- `navigateFallback: '/index.html'` has **no denylist**, so on an installed
  PWA the service worker answers `/s?…&to=…` from cache, the SPA's catch-all
  sends it to `/` and `to` is lost. Add
  `navigateFallbackDenylist: [/^\/s$/, /^\/api\//]`.
- Runtime caching targets Google Fonts (Archivo). Self-hosting Gabarito and
  Rethink Sans (P2.2) puts the `.woff2` files in the precache; drop the Google
  rules then.
- `versionService` reloads on a new worker unless busy. Busy is route-based
  (`isFlowPath`). The new flows are routes (check-in, create, onboarding) and
  overlays (the log sheet, the composer): rewrite `isFlowPath` for the new
  routes and call `setBusy(true)` while an overlay holds a draft.
- `define` constants `__APP_VERSION__`, `__COMMIT_SHORT__`,
  `__BUILD_TIMESTAMP__` feed `getVersionInfo()` (Settings → About).

### 5.6 Routes and public URLs

New routes (spec §6; proposals until a screen lands):

| Path | Screen | Status |
|---|---|---|
| `/` | Home | new |
| `/check-ins`, `/check-ins/:id` | check-in list and setup | new (P3.9) |
| `/check-in/:id`, `/check-in/:id/done` | the check-in and its summary (FocusLayout) | new (P3.4, P3.7) |
| `/trackers`, `/trackers/board` | Trackers list and board | new (P4.1, P4.2) |
| `/trackers/new` | New tracker (FocusLayout) | keep |
| `/friends` | Friends | new |
| `/friends/groups` | Groups and challenges | new |
| `/challenge/:did/:rkey` | a challenge | proposal |
| `/profile` | You | keep |
| `/profile/:actor`, `/profile/:actor/:tab` | someone's profile (`:actor` is a DID or a handle; tabs activity, trackers, people) | keep |
| `/profile/:actor/:nsid/:rkey` | a tracker page; nsid `…challenge` must render (or redirect to) the challenge page; nsid `…folder` has no screen (D-13): redirect to `/trackers` grouped by folder; someone else's record read-only via `getRecordFromPds` | keep |
| `…/:rkey/edit`, `…/edit/:section`, `…/history`, `…/log` | old suffixes under a public prefix: map `edit` to tracker settings (P4.5), `history` to the page's history, `log` to the page with the log sheet open | keep resolving |
| `/space/:authority/:type/:skey/:did/:nsid/:rkey[…]` | the same pages in a space | keep |
| `/activity/:did/:rkey` | one logged entry with its thread | keep |
| `/sign-in`, `/create-account` | auth; redirect to `/` when signed in | keep (OAuth lands here) |

`app/RecordRoute.jsx` hands every record screen `uri`, `uriStatus` and
`retryUri` (`useRecordUriState`, §1.3): a challenge or an activity whose
handle is missing, offline or failed renders
`screens/friends/UnresolvedLink.jsx`; a tracker and its settings read the
same state themselves.

Legacy paths and what to do with them:

| Legacy path | Why it matters | Do |
|---|---|---|
| `/feed` | was a tab | redirect `/friends` |
| `/challenges` | `to=` target in published `/s` links | redirect `/friends/groups` |
| `/insights` | `to=` target in published `/s` links | redirect `/trackers/board` (D-4) |
| `/settings` | Stripe success, cancel and portal return URL | keep (settings under You), handle `?support=` |
| `/achievements` | level-up toast target | keep or redirect into You |
| `/leaderboard`, `/notifications`, `/profile/edit`, `/settings/blocked` | in-app pages | keep as sub-pages (P6.16, P6.11, P5.5) |
| `/challenges/new` | in-app; its hint carries `uri` (the source tracker or challenge) and `invite` (`{ did, handle }`) | redirect to the new create route |
| `/log`, `/log/entry`, `/log/past`, `/record`, `/quick-log`, `/quick-log/edit`, `/folder/new`, `/insights/report`, `/insights/chart` | in-app, no public links | drop (catch-all → `/`) |
| `/compose`, `/moderate`, `/report`, `/settings/spaces/members` | relied on `history.state.hint`; empty when opened cold | become overlays (`app/overlays.js`) or sub-pages; no redirect needed |
| `/timer/reconcile`, `/settings/groups/new` | work cold (the first reads `timerConflicts` from the store, the second needs no input) | sub-pages or overlays; no redirect needed |
| `/s?kind&title&subtitle&value&unit&handle&hue&ref&to` | Vercel rewrite to `api/share.js` (OG meta, then redirect to `to` with `?ref=`) | keep; add the SW denylist (§5.5) |
| `/api/og?…` | OG card PNG, also the Bluesky thumb | keep (P7.2 restyles; legacy colours are hardcoded) |
| any path `?ref=` | `captureRefFromUrl` | keep |
| any path `?session=&did=` or `?error=` | OAuth callback | keep |

Storage keys touched by the kept layer: `tracker-had-session`,
`tracker-backend-did`, `tracker-backend-session-<did>`, `tracker-pending-ref`,
`tracker-color-mode` (theme cache, to rework), `tracker-cache-v2-<did>`
(snapshot), `tracker-notif-seen-<did>`, `tracker-spaces-<did>`,
`tracker-spaces-support`, `tracker-share-<did>`, `tracker-appview-url`,
`tracker-plc-directory-url`, `tracker-last-clock`; IndexedDB
`tracker-outbox-v2`/`ops`. Legacy, delete with the UI: `tracker-color-scheme`,
`tracker-ui-style`, `tracker-hand`, `tracker-tl-zoom`, `tracker-feed-view`,
`trackerapp:keepAwake`. New in P1.3: the device check-in keys (§2.7).

---

## 6. Feature inventory by place

Every user-facing capability of the legacy app, placed in Concept D, so nothing
is dropped silently. "New" marks Concept D additions with no legacy code.
Anything marked **gap** has no home in the spec or plan yet: decide where it
lives before deleting its legacy screen.

### 6.1 Home (P3.1 to P3.3)

| Capability | Calls | Mode |
|---|---|---|
| Hero: the next check-in, "N to go", the queue as chips, Start (new) | `utils/checkin.js` (P1.2) over `state.checkins`, `checkinRecords`, device times | OFF |
| Streak link (new) | `utils/checkin.js` streak | OFF |
| Several check-ins: soonest in the hero, the rest as rows (new) | same | OFF |
| Still to come, today (new) | queue minus answered | OFF |
| No check-ins or nothing due: today's trackers, each logged in one tap | salvaged `notYetToday(trackers, entriesByTracker, now)`, `quickInputFor(t)`, the §2.2 one-tap calls | OFF |
| Next morning: last night's check-in open until noon (D1b) | `utils/checkin.js` catch-up | OFF |
| Week ledger (desktop): one row per tracker grouped by check-in, days across, This week column | salvaged `ledgerRows` (transpose), `keptOnDate`, `entryText`, `runningTotal`; `dates.weekWindow` | OFF |
| Friends and challenge rails (desktop) | `loadFollowingFeed` (AV), `challengeSelfProgress`, `useSpaceLeaderboard` | AV, NET |
| Space press to start (`Space` key) | `app/keyboard.js` | |

### 6.2 The check-in (P3.4 to P3.7)

| Capability | Calls | Mode |
|---|---|---|
| Start or resume an occurrence | `startOccurrence` (P1.3) | OFF |
| Card question | `tracker.value.prompt`, else a question worded from the name | |
| Rating card (5 buttons, tap logs and moves on) | `logNumber(t, toStored(n, scale))`, `answerOccurrence` | OFF |
| Amount card (drag or type, quick picks, the goal-reaching pick, "Log 5.9 km") | `applyPreset` or `logNumber` (sum-goal rule, §2.2); `deriveGoalStatus` for "reaches 20"; salvaged `pickerBounds` | OFF |
| Workout card ("Same as Thursday?", Log the same again, Change it first) | last row by `createdAt` from `entriesFor(uri)`; `addRow`; salvaged `rowToDraft`, `rowLine`, `bestByName` | OFF |
| Yes/no, count, note, clock cards (spec §10.3) | `tapToggle`/`logNumber`; `stepCounter`; `addListEntry`; `startClock`/`stopClock` | OFF |
| Real no ("No run today") | `skipOccurrence` (never an entry) | OFF |
| Later | device Later (P1.3) | device |
| Back | previous card; the answer stays | |
| Undo and Add a note in the undo strip | `restoreEntry`/`clearDay`/delete per §2.3; note via `editDay(t, date, v, { note })` or `editListEntry`/`editRow`/`editTimeEntry` | OFF |
| Leave (keeps answers) | nothing to write; occurrence stays without `finishedAt` | |
| Summary: change any answer, what's public, streak (D3) | §2.3 edit calls; `finishOccurrence`. For list, time and dataset answers the occurrence holds tracker URIs, not entry URIs: open question §9.6 | OFF |
| First auto-share preview during a check-in | hold until the summary (§2.19) | NET |

### 6.3 Check-in setup (P3.9, new)

| Capability | Calls | Mode |
|---|---|---|
| List check-ins, create, rename, delete | `saveCheckins` | OFF |
| Their order on the list (Change the order: Move up, Move down; Trackers groups by it) | `reorderCheckins(orderedIds)`, the record's own array order (no new field) | OFF |
| Trackers in a check-in and their order (public-repo trackers only) | `saveCheckins`; filter with `sameRepo`/`isSpaceUri` and say why a space tracker can't be added | OFF |
| Schedule kind and count, days | `saveCheckins` | OFF |
| This device's times or window | device keys (P1.3) | device |
| Reminders on or off for this device (P6.3) | `hooks/useReminders.js#useCheckinReminder` → `services/pushService.js` (§3.16); the device key `remind` | NET: offline the switch keeps its state, disabled, with "You’re offline, so this can’t change now." |
| Pause one, pause all (`pausedUntil`) | `saveCheckins` | OFF |
| Say the occurrence records are public (D-2) | copy | |
| "Asked in" from a tracker page | read `state.checkins` | OFF |

### 6.4 Logging outside a check-in (P3.8, the log sheet D4b)

| Capability | Calls | Mode |
|---|---|---|
| Log today, yesterday or a picked day, by substrate | §2.2 "Past day" column; legacy `openPastEntry` dispatch (number: day editor; time: session; list: composer; dataset: form; game: scorecard) | OFF |
| Day already logged: "saving rewrites it" | `editDay` vs `logNumber({ date })`; date ≤ today | OFF |
| Pick a tracker first (the legacy past-entry chooser) | active, non-project trackers | |
| Time session entry: day, start, end (past midnight = start day), category, note | `addTimeEntry`, `editTimeEntry`; salvaged `utils/timeEntry.js` (`parseMin` accepts `7:30`, `730`, `7h30`); edit with untouched times saves category and note only | OFF |
| List composer: title, body, up to 4 photos with alt text | `uploadEntryImages` (NET) then `addListEntry` | NET for photos |
| Dataset form: one control per field type, note, photos, repeat from a row | `addRow`, `editRow`; salvaged `draftToFields`, `ratingOptions`; native select past 12 choices | OFF |

### 6.5 Trackers: list and board (P4.1, P4.2)

| Capability | Calls | Mode |
|---|---|---|
| Group by check-in or by folder (D-13), "Not in a check-in" | `state.checkins`; salvaged `groupTracks(trackers, folders, folderUri)` | OFF |
| One-tap action per tracker | §2.2 one-tap column; salvaged `quickInputFor` | OFF |
| Reading per tracker | salvaged `trackerReading(t, entries, now)` (was `timeline.formatReading`), live clock elapsed | OFF |
| Search name and description, empty-search state | salvaged `matchesQuery` | |
| Archived trackers reachable (collapsed) | salvaged `archivedTracks` | |
| Board tiles (seven drawings) and inspector (desktop) | `analytics.*`, `metrics.lastNPeriods`, `deriveGoalStatus`, salvaged `charts.js` | OFF |
| Custom dashboards as extra boards (D-4); add, edit, reorder, delete charts. A linked board (`?board=<rkey>`) falls back to the default only after a whole load came back without it | §2.21; salvaged `widgetModel`, `CHARTABLE`, `TYPE_WORDS`; `hooks/useDashboardBoard()` → `{ boards, dashboard, boardUri, setBoard, pending }`, `pending` the reason it isn't shown yet (`wait`, `offline`, `failed`) or null | OFF |
| Share a board or a chart to Bluesky (P6.14): a board from its ⋯ (the public charts' figures, landing on your profile; offered while one may be posted), a chart from its sheet (under the picture; waits while the sheet holds changes) | `openBskyCompose` with `utils/shareBoard.js#boardSharePayload`, `chartSharePayload`; `utils/og.js` | NET |
| Folder create, rename, reorder members, delete, on the list grouped by folder (`FolderTools`: New folder, a folder's ⋯ Edit and Delete) | §2.6; `utils/boardGroups.js#folderPickList`, `moveMember`, `folderMembersToSave` | OFF |
| Pull to refresh | `refresh()` | NET |
| Empty: no trackers yet, with "Not sure" replaying first run | `openOnboarding()` | |
| Loading skeleton, error with retry, the out-of-date line after a refresh that failed (spec §10.5) | `status`, `error`, `refresh()`; `screens/shared/LoadNotice.jsx#loadNotice({ ...store, total, online, stale })` (`null` when there is nothing to say) | |
| Start the last clock (the legacy Record transport) | salvaged `useArmedClock` (running → last used → only time tracker), `startClock` | OFF |

### 6.6 A tracker's page (P4.3; also P6.4 to P6.7 for the substrates)

| Capability | Calls | Mode |
|---|---|---|
| Head: label, emoji, name, the big figure, goal sentence | salvaged `soloFigure(t, entries, now, liveSeconds)`, `goalClause`, `specLine`, `runOut` | OFF |
| Goal progress | `deriveGoalStatus`; `goalPeriods` | OFF |
| Log any day with an exact value | §2.2 | OFF |
| History: edit and delete past entries, Undo | §2.3 dispatch | OFF |
| Which check-ins ask for it | `state.checkins` | OFF |
| Number: this week (kept, average, total, best day, pace), day lines with imported and auto flags | salvaged `weekNumberFigures`, `figureFor`, `entryText` | OFF |
| Time: today's sessions, this week by category, conflict row "Two stops" | `sessionsForDay`, `durationByCategory`, `useTimerConflicts`, `resolveTimerConflict` | OFF |
| List: entries newest first by day, paged 25, photos | salvaged `newestFirst`, `groupByDay`; `resolveImageUrl` (NET) | OFF |
| Dataset: this week's volume vs last week, last session, best, rows by day | salvaged `rollupAstsFor`, `rowRollup`, `namingField`, `bestByName`, `bestPerField`, weekly volume | OFF |
| Game: record (played, W-L-D, % won, best), head to head, results, new or resume match, scorecard (opponent, rounds per side, cricket grid, result, discard), wake lock | §2.11; salvaged `utils/game.js`, `hooks/useCricketTurn.js`; `useWakeLock` | OFF |
| Project: pace, steps (manual toggle, linked status line), add, rename, unlink, remove, reorder, link a step to a tracker | §2.12; salvaged `linkedNote` | OFF |
| Running clock: start, stop, category, discard, "running on another tracker: start here" | §2.8 | OFF |
| Connected: "Tracked automatically from …", no log actions | `hasConnection` | |
| Archived: "Unarchive to log" | `toggleArchive` | OFF |
| Someone else's tracker (read-only) and Track this too | `hooks/useRemoteRecord` (`getRecordFromPds`, never for space records) → `{ record, status, busy, retry }`, status `idle`, `loading`, `ready`, `missing` (an answer of no), `offline` or `failed` (no answer; `retry` reads again, `busy` meanwhile); `useBlockedBy` holds the page until `known` and fails it closed when `failed` (§3.2); `copyTracker`. Track this too holds until `useOwnRecords()` is `known` (busy while `wait`; held with its reason, `screens/friends/trackToo.js#TRACK_TOO_WAITS`, when `failed` or `offline`); with a copy (`value.source.uri`) it is "Tracking it", which opens your copy | PDS, AV |
| Your tracker missing from the store: gone, didn't load, offline, or refused | `missingState(store, online)`; `wasRefused(uri)` (§1.2); `screens/shared/MissingRecord.jsx`, whose `useRefusedCard(uri, active)` claims the refusal (`useClaimRefused`) and dismisses the made toast that New tracker, Duplicate or Track this too passed as navigation state (`madeState(toastId)`) | OFF |
| Keep awake and focus (legacy `screenStore`) | `useWakeLock`; focus mode dropped | |

### 6.7 Tracker settings (P4.5; the one-page create reuses the rows)

| Capability | Calls | Mode |
|---|---|---|
| Name (max 100), description (1000), emoji, label, prompt (new) | `updateTracker` | OFF |
| Folders (same repo), new folder | `toggleFolderMember`, `createFolder` | OFF |
| How it's logged (read-only; fixed once you log) | salvaged `lockNote` | |
| Amount: unit (max 16), how precise (fixed once you log), quick picks | `updateTracker({ unit, scale, presets })`; salvaged `serializePresets`, `deserializePresets` | OFF |
| Count: unit, each tap, quick picks | `updateTracker({ entry: { ...entry, step } })` | OFF |
| Rating: range (fixed once you log), step names | `updateTracker({ rating })`; salvaged `cleanRating` | OFF |
| Timer categories: add, rename, remove, reorder, this week's split | `updateTracker({ categories })`; salvaged category rules, `categoryRows` | OFF |
| Choice words | `updateTracker({ vocabulary })` | OFF |
| Dataset fields and rollups (type and precision fixed once you log; at least one field) | `updateTracker({ fields, rollups })`; salvaged `utils/dataset.js`. Reading the stored tracker again keeps the column rows' ids (`utils/trackerForm.js#keepRowIds`), so a stored change doesn't remount the rows or move focus (games' columns too) | OFF |
| Game settings (**gap**: none after create today) | `updateTracker` | OFF |
| Goal: add, change, remove; last periods; Save only when changed | §2.5 | OFF |
| Who can see it (Public, Off your profile; a space shows the not-encrypted sentence and locks it) | `setVisibility` | OFF |
| Who can like and reply ("Likes and replies from": one of the five modes, your default marked; choosing a narrower one says the likes and replies it has stay) | `updateTracker({ engagement: engagementToSave(mode) })` | OFF |
| Auto-share to Bluesky: on, trigger, every N (1 to 365), include the figure, message (max 200), preview; space and connected show why not | §2.19 | OFF write, NET post |
| Auto-tracking: source, counts, field, filters, suggest fields, preview, import past, backfill now, disconnect | §2.13; salvaged `hooks/useConnectionEditor.js` | NET |
| Spec text and copy spec (only if paste-a-spec survives) | salvaged `utils/spec.js` | |
| Duplicate (stays in the same repo) | `copyTracker(substrate, value, undefined, { space: spaceOf(t) })` | OFF |
| Archive, unarchive | `toggleArchive` | OFF |
| Export CSV or JSON (disabled with no entries) | `exportTrackerCsv`, `exportTrackerJson`, `downloadFile` | |
| Delete, saying how many entries go with it | `deleteTracker` | OFF |
| Hidden or listed on Mark | dropped (Mark is gone) | |

### 6.8 New tracker (P4.4)

| Capability | Calls | Mode |
|---|---|---|
| Pick what it tracks (count, amount, yes or no, rating, timer, notes, pick a word, rows, scores, steps) | `PRESET_CATALOG` + salvaged `NOTE_PRESET`, `OPTION_GROUPS`, `optionForPreset` | |
| Name with a placeholder per kind | salvaged `namePlaceholder` | |
| Build or break a habit (seeds the default goal) | salvaged `withDefaultGoal` | |
| Per-kind setup (the §6.7 rows), game templates (darts, racket, cards, golf; cricket mode) | `constants/gamePresets.js#GAME_TEMPLATES` | |
| Project steps, linked steps, due date | salvaged `serializeMilestones`; linked targets need a goal and the same repo | |
| Label, emoji (suggested from the name), description, prompt (new) | `utils/emojiSearch.js#suggestEmojis` | |
| Where it's saved (public or a space; fixed at create) | `useSpaces`, `ensurePersonalSpace` (NET) | |
| Who can see it, who can reply, folder | default from `preferences.defaultVisibility` (P1.4) | |
| Goal step | salvaged `utils/goalForm.js` | |
| Auto-track a collection, with optional import | §2.13 | NET |
| Paste a spec (keep only if wanted) | salvaged `parseSpec`, `draftFromSpec`, `specVerdict` | |
| Live previews and a summary line | salvaged `summaryLine`, `previewReading`, `previewPace` (drop the mark geometry) | |
| Why Create is disabled | salvaged `blockerFor` | |
| Create, file in the folder (same repo), refresh or import a connection | `createTracker`, `toggleFolderMember`, `refreshConnection` or `backfillWithFeedback` | OFF, then NET |
| "Set everything on one page" (new) | the §6.7 rows over a draft | |

### 6.9 Friends (P5.1)

| Capability | Calls | Mode |
|---|---|---|
| Following, All, Discover | `loadFollowingFeed`, `loadGlobalFeed`, `loadDiscoverTrackers` (catch) | AV |
| Card: who, check-in and time, logged items on their tints, notes on their tracker | `FeedItem`; grouping open (§3.15) | AV |
| Like and unlike with your tap counted at once | `likeSubject`, `unlikeSubject`, `likeCountWithLocal` | OFF |
| Replies (inline on desktop): read, post, keep yours until indexed | `loadEngagement`, `postComment`; salvaged `hooks/useThread.js` | AV, OFF |
| Engagement gate and its reason | `canEngage`, `loadRelationship` when `needsOwnerEdge` | AV |
| Older activity | paging by `indexedAt`; `useFeed` and `useFriendsFeed` return `failed` (the first page) and `moreFailed` (an older one) | AV |
| Pull to refresh | refetch | AV |
| You follow nobody: people search with Follow | `useActorSearch`, `followUser` | PDS, OFF |
| Discover: search, filter by kind, popular or recent, Track this too (held as on a tracker's page, §6.6), report | `loadDiscoverTrackers`, `screens/friends/trackToo.js#trackThisToo`, `openReport` | AV |
| Your own items while the AppView is dark | salvaged `myFeedItems(trackers.filter(t => !spaceOf(t)), …)` (exclude unlisted too: it doesn't today) | OFF |
| Your own logged entry: Public or Off your profile, delete with Undo | `setEntryVisibility`, delete per §2.3 | OFF |
| Activity permalink `/activity/:did/:rkey` (cold: entry, its tracker, profile from the PDS) | salvaged `feedItemFromRecords`, `hooks/useActivityItem.js`; `getRecordFromPds` ×2, `getProfiles` | PDS |
| Dark state copy ("Not switched on yet") | `!!supabase` plus empty data | |

### 6.10 Someone's profile (P5.2)

| Capability | Calls | Mode |
|---|---|---|
| Resolve `:actor` | `useResolvedDid` | PDS |
| Head: avatar, name, bio (custom profile wins field by field), level and flair, supporter badge | `getProfiles`, `getRecordFromPds(did, TRACKER_COLLECTIONS.profile, 'self')`, `effectiveProfile`, `useUserLevel`, `loadSupporterSet` | PDS, AV |
| Follow, followers and following counts and lists | `followUser`; `loadFollowCounts`, `loadFollowerDids`, `loadFollowingDids`, `getProfiles` (count = max of the AppView count and the list length; your own following = `follows.length`) | AV |
| Activity, paged | `loadUserFeed` | AV |
| Their public trackers, Track this too | `loadPublicTrackers`, `copyTracker` | AV |
| Invite to a challenge | the challenge create flow with the invitee | |
| Report, block, unblock; blocked state hides everything. Someone who blocked you: "This profile isn't available", and their week, streak and level aren't read; a block read that failed holds every part on its failed state, with Try again | `openReport`, `blockUser`, `unblockUser`, `blocks`; `useBlockedBy(viewerDid, owner)` (§3.2) | OFF, BFF, AV |
| View on Bluesky | `https://bsky.app/profile/<handle>` | |
| Load all of it in one place | salvaged `hooks/useUserProfile.js` (adds `failed: { counts, feed, trackers, people }`, `retry()`, `olderFailed`), `hooks/useProfiles.js` | |

### 6.11 Groups and challenges (P5.3, P5.4, P6.10)

| Capability | Calls | Mode |
|---|---|---|
| List: all, mine, joined; lifecycle, what it ranks, goal, window, days left, your standing, your tracker | `challenges`, `participations`, `getRecordFromPds` for joined, `challengeLifecycle`, `rankDescriptor`, `challengeSelfProgress`; salvaged `challengeView.js`, `goalLine` | OFF, PDS |
| A challenge: head, your standing and pace, the field | `challengeSelfProgress`, `useSpaceLeaderboard` (groups); public standings dark (no reader) | OFF, NET |
| Join: your compatible tracker by default, or a copy (D-3); offered only once `useOwnRecords()` is `known` (else whether you're in it isn't known) | `joinChallenge`, `joinChallengeByClone`, `compatibleTrackers` | OFF |
| Leave, edit (owner), delete (owner) | `leaveChallenge`, `updateChallenge`, `deleteChallenge` | OFF |
| Invite on Bluesky (public) or add members (space) | salvaged `challengeInvitePayload`, `resolveDidToHandle`, `openBskyCompose`; `addMember` | NET |
| Invited people with their level | `resolveDidToHandle`, `useUserLevel` | PDS, AV |
| Notes on a challenge (only yours show today; read others with `loadEngagement`) | `postComment({ subjectCollection: TRACKER_COLLECTIONS.challenge })` | OFF |
| Report a challenge | `openReport` | BFF |
| Create from a tracker or from scratch; name, emoji, description, dates, where it runs, invitees, visibility; then compose the invite | salvaged `templateFromTracker`, `templateFromDraft`, `metricFor`, `buildFields`; `createChallenge`; `useActorSearch` | OFF |
| Groups: create, members (add, remove, delete group), group total without a target (D-9) | §2.20 | NET |
| Bound tracker not public: say past entries keep their old visibility | §2.3 note | |

### 6.12 You and settings (P5.5 and Phase 6)

| Capability | Calls | Mode |
|---|---|---|
| Profile head, edit profile (picture, name, About you, import from Bluesky) | `effectiveProfile`, `saveProfile`, `uploadBlobImage` (NET), `importBskyProfile` (NET); salvaged `hooks/useProfileDraft.js` | OFF, NET |
| Your own supporter badge beside your name | `loadSupporterSet([did])` | AV |
| Your week (one row per tracker) and Recent (your latest entries, newest first, the running clock live) | legacy `profileView.ownTracks` (mark geometry: drop) and `recentOwnLines` (salvage into `readings.js` if You keeps it) | OFF |
| Level card, XP to next, badges, equip, how XP was earned (achievements) | `useLeveling`, `levelWords` (salvaged), `equipBadge`, `BADGES` | OFF |
| Followers and following, under the name and handle, each linking to `/profile/<you>/followers` or `/following` | `hooks/useYouFollows()`: following is `follows.length` (a 0 only once `useOwnRecords()` is `known`); followers is `loadFollowCounts` less `loadFollowerDids` in the block set, printed only once the AppView is proven live or the count is above 0, else the bare noun | OFF, AV |
| Notifications: list by day, mark all read, open the subject, unread badge (P6.11) | §3.5; salvaged `utils/notifications.js` (`textFor`, `targetFor`, `groupByDay`) | AV |
| Leaderboard (P6.16) | `loadLeaderboard`, `getProfiles` | AV |
| Check-ins · N (spec §10.9), pause check-ins | §6.3 | OFF |
| Default visibility (D-6) | `savePreferences({ defaultVisibility })` (P1.4) | OFF |
| Who can like and reply by default; apply to all | `setDefaultEngagement`, `applyEngagementToAll` | OFF |
| Show my streak on my profile (D-10) | storage open (§9.6) | |
| Keyboard shortcuts on or off (spec §8) | storage open (§9.6) | |
| Theme: System, Light, Dark | `setTheme`, `savePreferences({ theme })` | OFF |
| Haptics (where supported) | `setHaptics`, `isHapticsSupported` | OFF |
| Blocked accounts (a row's shape while a snapshot's load is on its way and it holds no blocks; "Your blocks didn't load" after a failed load) | `blocks`, `getProfiles`, `unblockUser`, `useOwnRecords` | OFF |
| Private spaces and groups (status, create personal, check again, new group, members) | §2.20 | NET |
| Auto-share switch for every tracker | `setAutoShareEnabled` | OFF |
| Supporters: monthly or yearly checkout, manage, Patreon, status, return toast (P6.15) | §3.11 | BFF |
| Referrals: copy link, post the invite, ladder, accept or decline an invite (P6.15) | `shareUrl`, `openBskyCompose`, `referralTier`, `nextReferralReward`, `acceptReferral`, `declineReferral`, `followUser` | NET, OFF |
| Download my data (P6.17) | `exportAllJson(state)`, `downloadFile` (fix the gaps, §4.2) | |
| Agent access, a row on the Settings page opening `screens/settings/AgentSheet.jsx`: copy the instructions, download `SKILL.md`, how many trackers they name (never one in a space; the note says how many are left out) | `buildAgentInstructions`, `buildSkillFile` through `downloadFile`, `loggableTrackers`, `spaceTrackersLeftOut` with `utils/youSettings.js#agentSpaceWords`; `resolvePdsEndpoint` best effort, capped at 4 s (without it the file says how to resolve the PDS) | PDS |
| About: version, updated, check for a new version | `getVersionInfo`, `relativeTime`, `checkForUpdates` | |
| Replay first run | `openOnboarding()` | |
| Signed in as, sign out | `session`, `logout` (+ §5.2 reset) | |
| Colour schemes, handedness, tab order | dropped (D-12; schemes need a reward decision) | |

### 6.13 First run (P6.2)

| Capability | Calls | Mode |
|---|---|---|
| Welcome, with the referral prompt when invited | `pendingReferrer`, `acceptReferral`, `declineReferral`, `getProfiles` | OFF |
| Who sees what: D0b's "Who can see each one", no more (no "How your data works" disclosure); the three visibility words with the not-encrypted sentence are the landing's alone (`screens/landing/DataLevels.jsx`) | copy | |
| Profile: use Bluesky, import and edit, or start fresh | `getBskyProfileRecord` (NET), `saveProfile`, `uploadBlobImage` (NET) | |
| Ideas (personas, essentials) and recommended trackers, as folders | `PERSONAS`, `ESSENTIALS`, `buildPresetFields`, salvaged `buildGroups`; `seedOnboarding` | OFF |
| Morning and Evening check-ins from D0b (new) | `saveCheckins`, device times | OFF |
| Skip on every step; done | `completeOnboarding()`, `closeOnboarding()` | OFF |
| Stays open while trackers seed | latch with `openOnboarding()` on mount | |

### 6.14 Landing and sign-in (P2.10, P6.1)

| Capability | Calls | Mode |
|---|---|---|
| Handle field with suggestions (2+ characters, 220 ms) | `useActorSearch` over `searchActorsTypeahead(q, 6)` | PDS |
| Sign in; empty submit focuses the field; show `authError` | `login(handle)` | NET |
| Create an account: pick a host | `PDS_HOSTS`, `login(host.host)` | NET |
| Sample week (P6.1), drawn at the Sunday evening on or before the visit | `landingModel(now)` over `buildLandingWeek(landingMoment(now))` | |
| Landing sections: How a check-in works, Trackers without a check-in, Friends and challenges, How your data works (`screens/landing/DataLevels`), Start with what you already keep track of | copy | |

### 6.15 App-wide

| Capability | Calls | Mode |
|---|---|---|
| Running clock anywhere: elapsed, Stop, open its tracker (P6.4) | `useClock`, `stopClock`, `trackerByUri` | OFF |
| Double-stop toast and resolve | `useTimerConflicts`, `resolveTimerConflict` | OFF |
| Level-up toast | §5.3 | OFF |
| Goal-met and streak celebrations | §5.3 | |
| Sync status | `useSync` | |
| Report and block from any person, tracker, entry, reply, note or challenge (P6.12) | `openReport` target `{ type: 'account' \| 'tracker' \| 'entry' \| 'comment' \| 'challenge', did, uri?, collection?, handle?, name?, label?, noun? }` (`noun: 'note'` for a note on a challenge; menus build it with `screens/moderation/items.jsx#reportItem`), `submitReport`; Block through `screens/moderation/block.js#blockWithUndo` (`blockUser`, Undo, focus to the toast's Undo), its words `utils/moderation.js#blockWords`, a person named by `personWords` | BFF, OFF |
| Bluesky composer: edit message, remove mentions, link card, copy link, post, skip on first run (skips that one post only; only a post marks the tracker shared) (P6.14) | `sendComposedPost`, `markTrackerShared`; salvaged grapheme budget, `hostOf`; `utils/shareCompose.js` | NET |
| Empty, loading, error, offline, syncing states (P6.18) | `status`, `useSync`, `!!supabase` | |

---

## 7. Salvage list for P2.11

Logic that lives in files the swap deletes. Move it before deleting, with its
behaviour unchanged (fix only the bugs noted). Where the surveys proposed
different destinations, this table picks one. Rows marked **blocking** are
imported by kept code, so the app breaks without them.

### 7.1 Pure modules (`src/utils/`)

| Destination | Functions | From |
|---|---|---|
| `dates.js` | `dayKey`, `parseDayKey`, `dayName`, `isoWeek`, `weekWindow` (the week branch of `windowFor`: `{ start, end, cols: [{ key, label, long, short, today, future }] }`), `shiftWeek` (from `shiftAnchor`), `weekDays(now)`, `dateToIso`, `isoToDate`, `plusDays`, `hhmm`, `shortDate`, `groupByDay` | `timeline.js` (**blocking**: `landingSample.js` imports `dayKey`), `soloView.js`, `soloBodyView.js`, `CreateChallengeSheet.jsx`, `CreateTrackerSheet.jsx` |
| `duration.js` (existing) | `hoursMins` (`0:42`), `hoursSpaced` (only if that voice is kept) | `timeline.js` (**blocking** for `spec.js#goalLine`) |
| `readings.js` | `trackerReading` (was `timeline.formatReading`: `3 of 8 today`, `14.2 of 20 km`; rename), `entryText` (export it), `runningTotal`, `notYetToday`, `soloFigure`, `figureFor`, `weekNumberFigures`, `quickInputFor` (was `laneInputFor`), `pickerBounds` (merge `laneScrub`, `QuickLogSheet` value bounds, `HistorySheet#pastBounds`, the `NumberEntryBar` span rule and exact typed capture), `fmtReal`, `fmtShort`, `itemReading` (AppView item) | `timeline.js`, `homeView.js`, `soloView.js`, `NumberDetail.jsx`, `NumberEntryBar.jsx`, `profileView.js`. Copy uses Multitrack words (`wk`, `sess`, em dashes): rewrite to spec §7 |
| `kept.js` | `paceFor`, `keptOnDate` (fix: a project with linked steps reads `m.done`, which linked rows never carry; use `projectMilestoneStatus`), `keptOn`, `ledgerRows` (transpose to one row per tracker; keep the hidden per-cell text) | `timeline.js` |
| `trackers.js` | `groupTracks`, `archivedTracks`, `matchesQuery`, `folderWords` (drops empty folders; make the group-descriptor filter explicit, §1.2) | `homeView.js` |
| `goalText.js` | `goalLine(goal, scale, substrate)`, `goalClause`, `specLine`, `runOut`, `goalWords`, `paceWords`, `readTarget` | `mt/spec.js`, `soloView.js`, `trackSettingsView.js` |
| `goalForm.js` | `goalFormFrom(goal, ctx)` and `goalFromForm(form, ctx)` (was `initForm`/`build`: time h:m to seconds, scaled targets, sum period and scope, mean period and rolling window, start value, deadline as local midnight, streak cadence and forgiving rate, limit), `reachAggFor`, `defaultAgg`, `PER_DAY`, `resolveBinding`, effective scale/unit/bounds, `bindingOptions`, kind labels | `GoalParamsForm.jsx`, `GoalPicker.jsx`, `GoalFieldBinding.jsx` |
| `trackerDraft.js` | `EMPTY_DRAFT`, `buildFields(draft)` (**the only producer of `createTracker` fields**), `blockerFor`, `withDefaultGoal`, `presetFor`, the apply-preset rule, `draftFromSpec`, `specReadBack`, `emptyPreset`, `serializePresets`, `deserializePresets`, `cleanRating` (max 16 named steps), `serializeMilestones` (linked rows never carry `done`), category rules (max 64, 40 code points, unique, no blank), `NOTE_PRESET`, `OPTION_GROUPS` (minus `mark`), `optionForPreset`, `summaryLine`, `previewReading`, `namePlaceholder`, `previewPace` (keep `pace` and `label`, drop `y`), the all-time-goal rule | `CreateTrackerSheet.jsx`, `PresetEditor.jsx`, `RatingRangeEditor.jsx`, `ProjectMilestoneBuilder.jsx`, `TimeInputConfig.jsx`, `TimeConfigSettings.jsx`, `createView.js`. Later merge with `buildPresetFields` |
| `dataset.js` | schema: `FIELD_TYPES`, `newField` (the draft row `gamePresets` emits), `slug`, `serializeFields`, `numericFieldKeys`, `detailOf`, `fieldsToRows`, `rollupsToRows`, `isValidExpr`, `serializeRollups`, `ratingOptions`, `SELECT_AT` (12); rows: `draftToFields`, `rowToDraft`, `blankDraft`, `fieldDisplay`, `fieldFigure`, `fieldHead`, `fieldKeyLine`, `rowLine`, `namingField`, `rollupAstsFor`, `astVars`, `rowRollup`, `bestPerField`, `bestByName`, `newestFirst`, `NUMERIC_FIELD_TYPES` (settle `toggle`), weekly volume and headline measure, table vs line (4 columns) | `StructuredFieldBuilder.jsx`, `RollupEditor.jsx`, `StructuredSchemaSettings.jsx`, `FormComposerSheet.jsx`, `soloBodyView.js`, `StructuredDetail.jsx`. Add required-field validation |
| `spec.js` | `serializeSpec`, `specItems`, `parseSpec` (only if paste-a-spec survives; known lossy for games, projects, share and guardrails) | `components/mt/spec.js` |
| `entryActions.js` | `editTargetFor(tracker, entry)`, `deleteEntry(tracker, entry)` with Undo (none for an entry with photos, which it deletes only once `confirm` says yes, and refuses without one), `readingOf(entry)`, live-entry lookup (rkey for TID substrates, date for number) | `LogEntryActions.jsx` (the correct copy), `LogDetailSheet.jsx` |
| `timeEntry.js` | `fmtMin`, `parseMin`, `seedFor`, `dayBefore`, midnight wrap, `timeLocked` | `TimeEntrySheet.jsx` |
| `game.js` | `liveMatchRkey`, record figures (W-L-D, % won, best by direction), `scoreWord`, `readingOf`, result-mode default, `scoreScale`, end-button label and derived result | `GameDetail.jsx`, `GameScorecardSheet.jsx` |
| `project.js` | `linkedNote(milestone, trackers)`, the month-window rule | `ProjectDetail.jsx` |
| `clock.js` | `LAST_CLOCK_KEY`, `readLastClock`, `writeLastClock`, `elapsedSeconds` | `homeView.js` |
| `charts.js` | `projectSeries`, `computeStat`, `rangeWord`, `capBars`, `emptyDayValue`, `hasReading`, `goalLineOf`, `cellTint` (re-tint for the new labels), `TYPE_WORD`, `STAT_WORD`, `PERIOD_WORD`, `splitWord`, `NO_ENTRIES`, `NO_CONFIG`, `CHARTABLE`, `TYPE_WORDS`, `datasetSources`, the widget config builder, `widgetModel(widget, tracker, entries)` | `insightsView.js`, `WidgetSheet.jsx`, `DashboardWidget.jsx` |
| `trackerSettings.js` | `goalEquals` (decides whether Save is offered), `goalScaleOf`, `goalMeasure`, `goalPeriod`, `goalPeriods`, `settingsSummary`, `firstEntryDay`, `plural`, `lockNote`, `fieldTypeWord`, `fieldDetail`, `rollupDetail`, `categoryRows` (counts, not tints), `configLine` | `trackSettingsView.js`, `TrackerSettings.jsx` |
| `challengeView.js` | `clamp01`, `fmtDate`, `windowText`, `challengeWindow`, `heroReading`, `readingText`, `paceLine`, `valueFormatter`, `challengeCount` (was `leagueCount`; copy says league) | `leaguesView.js` |
| `challenge.js` (existing) | `templateFromDraft`, `templateFromTracker`, template keys, `metricFor` (scale clamped 0..6), `compatibleTrackers` (new for D-3) | `CreateChallengeSheet.jsx`, `ChallengeDetailSheet.jsx` |
| `feedItem.js` | `myFeedItems` (exclude unlisted), `runningItem`, `feedEntryText`, `feedDetailText`, `whoOf`, `trackOf`, `clockOf`, `isTextPayload`, `isNotes`, `feedItemFromRecords(entry, tracker, profile)`, one `feedItemFor` (drop the duplicate `logItemFor`), `stampOf`, `engagementWord` (says "noted"), the AppView-item-to-entry reshape from `publicTracks` | `feedTimeline.js`, `ActivityDetailSheet.jsx`, `homeView.js`, `soloBodyView.js`, `profileView.js`, `FeedView.jsx` |
| `levelText.js` | `levelWords({ level, title, progress })` → `{ head, xp, pct, into, span }` | `profileView.js` |
| `notifications.js` | `TYPE_WORD`, `textFor(n)`, `targetFor(n)` (was `navigate`; return `{ kind, uri \| did }` and let the router decide), `groupByDay` | `NotificationsSheet.jsx` |
| `shareTriggers.js` | `TRIGGERS`, `triggersFor(tracker)`, `every` clamp 1..365, unit words | `ShareSettings.jsx` |
| `shareText.js` (existing) | `challengeInvitePayload({ challenge, mentions, session })`, report and widget share payloads | `ChallengeDetailSheet.jsx`, `CreateChallengeSheet.jsx`, `InsightsView.jsx`, `DashboardWidget.jsx` |
| `richtext.js` (existing) | grapheme budget (300 minus the mention line), `hostOf` | `BskyComposeSheet.jsx` |
| `engagement.js` (existing) | `likeCountWithLocal(item, likes)` | `FeedView.jsx`, `FeedInspector.jsx` |
| `connection.js` (existing) | `summarizePreview` (past days before `connectedAt` or today), `looksLikeNsid` | `ConnectionForm.jsx`, `LexiconPicker.jsx` |
| `onboarding.js` | `buildGroups(selectedIds, essentials)`, folder defs (2+ enabled), `needsOnboarding(state, sync)` | `Onboarding.jsx`, `Layout.jsx` |
| `folders.js` | member reorder that keeps hidden (archived) slots; keep challenge URIs | `FolderSheet.jsx` |
| `completions.js` | the goal-met, project-complete and streak-milestone diff | `GoalWatcher.jsx` |
| `num.js` | `clamp`, `snapToStep`, `ratio`, `pct`, `pctStr`, `initials` | `components/mt/num.js` |
| `permalinks.js` | `splitAtUri`, `recordUri`, `recordPathForUri`, `parseRecordRoute`, `composerForCollection`, `isFlowPath` (rewritten for the new flows) | `sheetRoutes.js` (**blocking**: `hooks/useRecordUri.js`, `hooks/useAppUpdater.js`) |
| `presetShape.js` (optional) | `shapeOf(preset)`, `personaShape(persona)` | `onboarding/MiniLane.jsx` |
| `services/reportService.js` (existing) | `SUBJECT_LABEL` (rename `league` to challenge, `mark` to entry) | `ModerationSheet.jsx`, `ReportSheet.jsx` |

### 7.2 Hooks (`src/hooks/`)

| Hook | Does | From |
|---|---|---|
| `useActorSearch(query, { limit, minLength, exclude })` → `{ results, loading, settled }` | debounced 220 ms, drops stale answers, excludes chosen | `HandleTypeahead.jsx`, `PeopleSearch.jsx`, `landing/SignInForm.jsx` (the last has no stale guard) |
| `useFeed(scope)` | paging, dedupe, `hasMore`, following count, blocked list in the refetch key | `FeedView.jsx` |
| `useThread(uri, item)` | `loadEngagement`, the owner edge when needed, the gate, optimistic replies, like reconciliation | `FeedInspector.jsx` |
| `useActivityItem(did, rkey)` | own entry from the store (offline) or the cold PDS read | `ActivityDetailSheet.jsx` |
| `useUserProfile(did)`, `useProfiles(dids)` | the seven parallel reads, older paging, the count rules, the custom profile | `UserProfileBody.jsx` |
| `useProfileDraft()` | avatar draft (`File`, `'remove'`, unchanged), preview URL lifecycle, upload on save, then `saveProfile` with null clears | `EditProfileSheet.jsx`, `onboarding/ProfileStep.jsx` |
| `useImageDrafts()` | `image/*` filter, cap 4 with a toast, object URLs created and revoked, alt text, online and agent gate | `LogComposerSheet.jsx`, `FormComposerSheet.jsx` |
| `useSupportReturn()`, `useSupportInfo()` | `?support=` toast and strip; status with a 3 s re-check | `SupporterSection.jsx` |
| `useRemoteRecord(did, nsid, rkey)` | someone else's record, idle/loading/ready/missing/offline/failed with `retry` and `busy` (§6.6), never for spaces (`useSpaceRecord(uri)` has `retry` and `busy` too) | `RecordView.jsx` |
| `useChallengeRecord(uri)` | local or `getRecordFromPds` | `ChallengeDetailSheet.jsx`, `ChallengesView.jsx` |
| `useLeaderboard()` | `loadLeaderboard` and `getProfiles`; returns `failed` and `settled` | `LeaderboardView.jsx` |
| `useBskyCompose(payload)` | budget, mention removal, `sendComposedPost`, then `markTrackerShared` | `BskyComposeSheet.jsx` |
| `useTrackerDraft()` | patch, patchConfig, pickPreset, startConnect, submit (folder filing by `sameRepo`, refresh vs import) | `CreateTrackerSheet.jsx` |
| `useGoalForm(ctx)` | re-init on `type`, `basis`, `key`, `scale`; every edit emits a whole goal | `GoalParamsForm.jsx` |
| `useNumberEntry(tracker, entries)` | the amount picker state and the sum-goal write | `NumberEntryBar.jsx` |
| `useArmedClock()` | running, else last used, else the only time tracker | `TracksTransport.jsx`, `ClockBar.jsx`, `ChooserPage.jsx` |
| `useConnectionEditor(tracker, { onSaved, entryCount })` | `editableConnection` on begin, `connectOffer`/`sourceLocked`, `connectionBlocker` (`blocker`), `cleanConnection`, `updateTracker` (a first connection's input method, unit and precision), `connectTracker`, then `backfillWithFeedback`; `useConnectionForm({ connection, scale, connectedAt })` is the form's reads (repo collections, sample fields, the debounced preview) | `TrackerSettings.jsx` |
| `useCricketTurn(session)` | pending marks to field values, thrower swap | `CricketGrid.jsx` |
| `useStableRowIds(list)` | stable row ids for string arrays | `VocabularyEditor.jsx`, `CategoryEditor` |
| `useElementWidth(ref)` | ResizeObserver width | `charts/useChartWidth.js` |
| `useMinute()` | minute tick | `profile/useMinute.js` |
| `useEscapeClose(fn)` | capture-phase Escape (or fold into `Sheet`/`Dialog`) | `settings/useEscapeClose.js` |

### 7.3 App and screens

| Destination | What | From |
|---|---|---|
| `app/effects/useBoot.js` + `app/Shell.jsx` | init calls, the gate order, scroll and focus on route change, the skeleton boot | `Layout.jsx` |
| `app/effects/*` | §5.3 | `RouterBridge.jsx`, `SettingsSync.jsx`, `LevelWatcher.jsx`, `GoalWatcher.jsx`, `ReconcileTimerWatcher.jsx`, `CelebrationOverlay.jsx`, `Toaster.jsx` |
| `app/RunningClock.jsx` | the running-clock strip | `RunningClockChip.jsx` |
| `app/SyncStatus.jsx` | sync words | `mt/Status.jsx` |
| `app/nav.js` | the `open*` names and argument shapes worth keeping, `openPastEntry`'s substrate dispatch, back-or-replace (`location.key !== 'default'` → back, else replace with a fallback) | `state/uiStore.js`, `hooks/useClosePage.js` |
| `app/overlays.js` | the log sheet, the composer, report and moderation, reconcile timer, space members (their hints become in-memory payloads) | the hint-only pages |
| `screens/auth/` | `/sign-in` and `/create-account` handling, `authError`, the host chooser | `Login.jsx`, `SignInForm.jsx`, `PdsHostChooser.jsx` |
| `screens/onboarding/` | latch open on mount, `close()` = `completeOnboarding()` + `closeOnboarding()`, the seeding input shape, the referral prompt | `onboarding/Onboarding.jsx` |

Deliberately dropped: all mark and lane geometry (`marksFor`, `optionMarks`,
`previewMarks`, `paceLineY`, `hourSpan`, `monthWindow`, `MiniLane` drawing),
the Log and Ledger screens (D-4), the Mark page and its editor, chooser pages,
focus mode, view-transition direction, handedness and tab order (D-12), the
Multitrack copy.

### 7.4 Unreferenced salvage (kept; no screen imports it yet)

After the swap these modules are reached by no entry point (the app, the
gallery or a script's runtime). They are kept for the screens named here.
`scripts/check-social-models.mjs` bundles each one (its `SALVAGE` list), so a
broken import shows now, not in the phase that picks it up. Take a module off
that list once a screen imports it.

| Module | First import (plan item) |
|---|---|
| `constants/emojis.js`, `utils/emojiSearch.js` | P4.4 (the emoji suggested from the name, §6.8) |
| `constants/features.js` | P5.5 (the profile banner flag) |
| `hooks/useElementWidth.js` | P4.2, P6.8 (chart widths) |
| `hooks/useEscapeClose.js` | P3.8, or fold into `Sheet`/`Dialog` and delete |
| `hooks/useKeyboardInset.js` | P3.4 (cards above the phone keyboard) |
| `hooks/useSpaceLeaderboard.js` | P6.10 (private group standings) |
| `hooks/useWakeLock.js` | P6.6 (the scorecard) |
| `services/discoveryService.js` | P5.1 (Discover), P5.2 |
| `utils/exportData.js` | P6.17 |
| `utils/pace.js` | P4.3 (the pace line on a tracker's page) |

---

## 8. Couplings the swap breaks

Kept code that imports something the swap deletes or changes.

| Kept file | Depends on | Breaks how | Resolve |
|---|---|---|---|
| `state/trackerStore.js:27` | `import { openBskyCompose } from './uiStore.js'`, called in `maybeAutoShare` (~789), `maybeAutoShareMilestone` (~838), `previewTrackerShare` (~873) | `uiStore` imports `sheetRoutes`; deleting either fails the store's import, so nothing boots | Keep `state/uiStore.js` and its export name, and reduce it to a registry: `setBskyComposeHandler(fn)` plus `openBskyCompose(payload)` that calls the handler (queue the payload if none yet). `app/overlays.js` registers the handler at the always-mounted root. The store's import line doesn't change, and `state/` doesn't import `app/` |
| `state/uiStore.js` | `utils/sheetRoutes.js#pathForSheet`, `utils/navDirection.js#setNextNav`, `state/router.js` | about 95 legacy callers; silent no-op until a `RouterBridge` renders | as above; the other `open*` helpers move to `app/nav.js` with new targets |
| `hooks/useRecordUri.js` | `sheetRoutes#recordUri` | import error | import from `utils/permalinks.js` |
| `hooks/useAppUpdater.js` | `sheetRoutes#isFlowPath` | import error; busy flag knows only legacy routes | `permalinks.js#isFlowPath` for the new flows, plus overlay drafts (§5.5) |
| `hooks/useClosePage.js` | `navDirection#setNextNav` | import error | move the rule to `app/nav.js`, delete the hook |
| `hooks/useChrome.js` | `state/chromeStore.js` | legacy | delete both |
| `state/clockStore.js` | trackerStore clock API | harmless shim, legacy importers only | delete; import from trackerStore |
| `services/feedService.js` | `hooks/useUserLevel.js#primeUserLevels` | a service importing a hook module | keep `useUserLevel.js` (or move the cache to a util) |
| `constants/spaces.js`, `utils/agentInstructions.js` | `NS`, `TRACKER_COLLECTIONS` from `trackerService` | fine (kept) | add the check-in NSIDs to `SPACE_COLLECTIONS` only if they become space-capable |
| `utils/landingSample.js`, every view-model util | `utils/timeline.js` | import error when the engine goes | salvage first (§7.1), re-point `landingSample` to `dates.js` |
| `components/mt/spec.js#goalLine` (league screens, create) | `timeline.js#hoursSpaced` | | move `goalLine` to `goalText.js` and `hoursSpaced` to `duration.js` |
| `constants/onboardingPresets.js` | mirrors `CreateTrackerSheet#buildFields`; imports `labels.LABEL_IDS` | drift | keep; merge with `trackerDraft.buildFields` later |
| `constants/gamePresets.js` | emits `StructuredFieldBuilder` draft rows | the new builder must accept them | `dataset.js#newField` keeps the row shape |
| `state/trackerStore.js` | `utils/quicklog.js` | none (kept) | §2.22 |
| `utils/labels.js` | `labelVar` emits `var(--label-*)` from `public/theme.css` | broken colours once `theme.css` goes | drop `labelVar`, `tintFor`; use `data-label` (§4.2) |
| `main.jsx` | `utils/theme.js#initTheme`, `utils/hand.js#initHand`; renders `App.jsx` | | `app/theme.js`; drop `initHand`; `app/routes.jsx` |
| `App.jsx` | `components/Layout.jsx`; `refreshAutoTheme` tick | | replace with the new root |
| `index.html` | `/theme.css`, `/main.css`, Archivo, pre-paint script writing `data-theme-mode`, `data-hand`, inline background | a link to a missing file is served `index.html` as text/html, Chromium logs an error and every harness run fails | remove links and files in the same PR; new pre-paint script (§5.4) |
| `package.json` | `dev` and `build` run `build:main-css` | breaks once `src/styles/main/` or the script goes | drop the prefix in the same PR |
| `vite.config.js` | manifest `#ECEBE6`, Google Fonts caching, no SW denylist | | §5.5 |
| `scripts/check-timeline.mjs` | the engine, `labelVar`, `tintFor`, `landingSample` | | delete; move the labels and determinism groups to `check-checkin.mjs` |
| `scripts/preview/shoot.mjs` | `.mt-*` selectors, legacy targets and storage keys | every shot times out | §10.2 |
| `api/og.js`, `api/share.js` | legacy colours hardcoded | looks wrong, still works | P7.2 |
| `components/RecordView.jsx` (deleted) | was the only place a `…challenge` permalink rendered the challenge | old challenge links stop resolving | an explicit case in `app/routes.jsx` (§5.6) |
| `CreateChallengeSheet.jsx` ↔ `CreateTrackerSheet.jsx` | `buildFields`, `serializeFields`, `serializeRollups`, `goalLine` | both deleted together; the logic is needed again | §7.1 |
| `components/SettingsSync.jsx`, `ProfileView.jsx`, `SettingsView.jsx` | `utils/theme.js#setThemeChoice` (and `setHand`, `setScheme`, `setUiStyle`) | deleted with the UI | `app/theme.js#setTheme` (§5.4) |

Kept-to-kept imports to preserve (they cross module boundaries, not the swap):
`state/notificationStore.js` reads `trackerStore.blockedDids()`;
`hooks/useSpaceLeaderboard.js` reads `trackerStore.spaceOf`;
`services/notificationService.js` uses `feedService.loadBlockExclusion`;
`state/trackerStore.js` subscribes to `spaceStore` and imports `shareStore`,
`syncStore`, `toastStore` and `outbox`.

**The `open*` helpers in `state/uiStore.js`.** Every one navigates to a page
(`pathForSheet`) and passes what it knows as `history.state.hint`, which is
gone when the page opens cold. `app/nav.js` keeps the names worth keeping.

| Helper | Path | Hint | Legacy callers | Concept D |
|---|---|---|---|---|
| `openCreate()` | `/trackers/new` | | TrackersView, QuickLogSheet, TracksTransport | New tracker (P4.4) |
| `openQuickLog()`, `openQuickLogEdit()` | `/quick-log`, `/quick-log/edit` | | LogView, TracksTransport, ProfileView; QuickLogSheet | drop (Mark is gone) |
| `openFolder(uri = null)` | `/folder/new`, or the folder's permalink | `uri` | TrackersView, TrackerSettings | gap: no folder screen (D-13, §2.6) |
| `openChallengeCreate(uri = null, { invite } = {})` | `/challenges/new` | `uri` (source tracker or challenge), `invite: { did, handle }` | ChallengesView, ChallengeDetailSheet, profile/ProfileActions | challenge create (P5.4) |
| `openChallengeDetail(uri)` | the challenge's permalink | `uri` | ChallengesView, NotificationsSheet | the challenge page (§5.6) |
| `openNotifications()` | `/notifications` | | ProfileView | P6.11 |
| `openBskyCompose(payload)` | `/compose` | `payload` (§2.19) | trackerStore (3 sites), DashboardWidget, InsightsView, ChallengeDetailSheet, ReferralSection; CreateChallengeSheet navigates there itself through `pathForSheet` | the registry (row 1 above) |
| `openDashboardEdit(uri = null)`, `openWidgetEdit(dashboardUri, uri = null)` | `/insights/report`, `/insights/chart` | `uri`, `dashboardUri` | InsightsView | board editors (D-4) |
| `openDetail(uri, { replace })` | the record permalink | `uri` | 11 components (TrackersView, TrackerSettings, ChallengesView, ChallengeDetailSheet, NotificationsSheet, ProfileView, RunningClockChip, HistorySheet, LogDetailSheet, LogEntryActions, QuickLogSheet) | a tracker's page |
| `openHistory(uri)` | `…/history` | | NumberDetail, LogDetailSheet, LogEntryActions | the page's history |
| `openActivity(uri, item = null)` | `/activity/:did/:rkey` | `item` (the feed row) | FeedView, FeedActivityCard, NotificationsSheet | keep |
| `openUserProfile(did, actor = null, tab = null)` | `/profile/:did[/:tab]` | `actor: { handle, displayName, avatar }`, `tab` | 10 components (FeedView, FeedInspector, NotificationsSheet, UserProfileBody, ProfileView, PeopleSearch, LeaderboardView, BlockedAccountsSheet, ChallengeDetailSheet, SpaceLeaderboard) | keep |
| `openLogComposer(uri, rkey)`, `openFormComposer(uri, rkey, { from })`, `openTimeEntry(uri, rkey)`, `openScorecard(uri, rkey)` | `…/log` (`composerForCollection` picks the composer by NSID) | `rkey` (edit that entry), `from` (repeat a row) | the solos and their foot (`solo/SoloFoot`, StructuredDetail, TimeDetail, ClockBar, GameDetail), LogDetailSheet, LogEntryActions, QuickLogSheet (the composer pages read the hint; they don't call these) | the log sheet (§6.4); the scorecard stays a page |
| `openLog(item)` | `/log/entry` | `item` | ListDetail, LogDetailSheet, LogEntryActions | drop the route; review and delete live in history (§2.3) |
| `openModeration(target)`, `openReport(target)` | `/moderate`, `/report` | `target` (§6.15) | ModerationMenu, ModerationSheet, profile/ProfileActions | overlays (P6.12) |
| `openBlockedAccounts()` | `/settings/blocked` | | ModerationSection | P5.5 |
| `openSpaceMembers(space)`, `openCreateGroup()` | `/settings/spaces/members`, `/settings/groups/new` | `space` | SpacesSection, ChallengeDetailSheet | P6.10 |
| `openEditProfile()` | `/profile/edit` | | ProfileView | keep |
| `openAchievements()` | `/achievements` | | ProfileView, SettingsView, the LevelWatcher toast | keep or fold into You |
| `openReconcileTimer()` | `/timer/reconcile` | | TimeDetail, the ReconcileTimerWatcher toast | P6.4 |
| `openPastEntry(tracker, { replace })` | number → `…/history`; time, list, dataset, game → `…/log`; project → its page | | ChooserPage | the log sheet's substrate dispatch (§6.4) |
| `openRecordChooser()`, `openPastEntryChooser()` | `/record`, `/log/past` | | TrackersView, LogView | drop (chooser pages) |
| `closeSheet(fallback = '/')` (alias `goBack`) | back when the app pushed the page, else replace with `fallback` | | none | the rule moves to `app/nav.js` |

Suggested order inside P2.11 (each step leaves the app building):

1. Add the new pure modules (§7.1) by copying the functions; point
   `landingSample.js` at `dates.js`; add the `check-checkin.mjs` labels and
   determinism groups.
2. Add `utils/permalinks.js`; re-point `useRecordUri` and `useAppUpdater`.
3. Reduce `state/uiStore.js` to the compose registry; add `app/nav.js` and
   `app/overlays.js`.
4. The theme change set (§5.4).
5. Make the new root the app; delete `src/components/`, `src/styles/main/`,
   `public/theme.css`, `scripts/build-main-css.js`, the npm prefix, the two
   links, the view-model utils, `timeline.js`, `check-timeline.mjs`,
   `chromeStore`, `timelineStore`, `screenStore`, `clockStore`, `useChrome`,
   `useClosePage`, `hand.js`, `navConfig.js`, `navDirection.js`.
6. Update the harness readiness and targets (§10.2) in the same PR so it still
   shoots the app.

---

## 9. Phase 1 lexicon drafts

Validated against a scratch copy of `scripts/validate-lexicons.js` with every
lexicon (`All 25 lexicons OK`; local refs resolve). Lexicon changes stay
additive (decisions.md). Nothing validates records at runtime (the PDS doesn't
know the namespace), so every limit below holds only if the UI enforces it.

### 9.1 `prompt` on all six tracker lexicons (D-1)

Insert into `defs.main.record.properties` of `number`, `time`, `list`,
`dataset`, `game` and `project`, after `description`. Not required.

```json
"prompt": {
  "type": "string",
  "maxLength": 1000,
  "maxGraphemes": 100,
  "description": "The question a check-in asks for this tracker, e.g. 'How far did you run?' (decision D-1). Optional; absent = the client words a question from the name. Public like the rest of the record. Editable anytime (it re-interprets nothing)."
}
```

Writes: `createTracker(substrate, { ...fields, prompt })`,
`updateTracker(t, { prompt })`, clear with `{ prompt: undefined }`.
`copyTracker` already copies it. The card sets the question at 40px, so soft-cap
it in the UI well below 100 graphemes. The consumer stores it in the `record`
jsonb with no SQL.

### 9.2 `to.atpota.tracker.checkins` (singleton, D-1 and D-11)

File: `lexicons/to.atpota.tracker.checkins.json`

```json
{
  "lexicon": 1,
  "id": "to.atpota.tracker.checkins",
  "defs": {
    "main": {
      "type": "record",
      "description": "The signed-in user's check-in setup, kept as a singleton record (rkey 'self'). Each check-in is a guided run through an ordered list of trackers, asked one card at a time. This record holds only each check-in's id, name, ordered trackers and the SHAPE of its schedule (decisions D-1, D-11). Clock times, random windows and reminder choices are deliberately NOT stored here: they stay on each device, because every PDS record is world-readable and times would publish the user's routine. Personal UI record: the AppView/consumer ignores this collection. Edits are a read-merge-write putRecord of the whole record (like preferences).",
      "key": "literal:self",
      "record": {
        "type": "object",
        "required": ["checkins", "createdAt"],
        "properties": {
          "checkins": {
            "type": "array",
            "maxLength": 32,
            "description": "Every check-in, in the order the user arranged them. May be empty (someone with no check-ins has a complete app, D-15).",
            "items": { "type": "ref", "ref": "#checkin" }
          },
          "pausedUntil": {
            "type": "string",
            "format": "datetime",
            "description": "'Pause check-ins' for the whole account: no check-in is due before this instant. Absent or in the past = not paused. Per-check-in pausing is #checkin.paused."
          },
          "createdAt": { "type": "string", "format": "datetime" },
          "updatedAt": { "type": "string", "format": "datetime" }
        }
      }
    },
    "checkin": {
      "type": "object",
      "description": "One check-in: a named, ordered set of trackers plus the shape of when it runs.",
      "required": ["id", "name", "trackers", "schedule"],
      "properties": {
        "id": {
          "type": "string",
          "maxLength": 32,
          "description": "Stable id, unique within this record, never reused. It is the prefix of every to.atpota.tracker.checkin occurrence rkey (<id>-<YYYY-MM-DD>-<n>), so it must be record-key safe: lowercase a-z, 0-9 and '-', starting with a letter or digit (e.g. 'morning', 'evening', or a TID for user-created ones). Renaming a check-in changes `name`, never `id`."
        },
        "name": {
          "type": "string",
          "maxLength": 640,
          "maxGraphemes": 64,
          "description": "Display name, e.g. 'Morning', 'Evening', 'Weekend review'."
        },
        "trackers": {
          "type": "array",
          "maxLength": 64,
          "description": "AT-URIs of the trackers this check-in asks about, in the order it asks. A tracker may appear in several check-ins, or in none. Public-repo trackers only: a tracker in a space must not be listed here (a public record holding a space URI leaks it; see utils/spaceUri.js#sameRepo). Missing/archived/deleted targets are skipped at read time, never rewritten silently.",
          "items": { "type": "string", "format": "at-uri" }
        },
        "schedule": {
          "type": "ref",
          "ref": "#schedule"
        },
        "paused": {
          "type": "boolean",
          "default": false,
          "description": "This one check-in is paused (not due, not counted against its streak)."
        }
      }
    },
    "schedule": {
      "type": "object",
      "description": "The shape of a check-in's schedule (D-11), never its clock times. anytime = no schedule, the user starts it; times = at set times on chosen days (count = times per day; the times themselves are device-local); random = `count` times a day at random within a device-local window, on chosen days; count = `count` times per `period`, whenever the user likes.",
      "required": ["kind"],
      "properties": {
        "kind": {
          "type": "string",
          "knownValues": ["anytime", "times", "random", "count"],
          "description": "Clients treat an unknown kind as 'anytime'."
        },
        "count": {
          "type": "integer",
          "minimum": 1,
          "maximum": 24,
          "default": 1,
          "description": "times: occurrences per day (one per device-local time); random: draws per day; count: occurrences per `period`. Ignored for anytime."
        },
        "period": {
          "type": "string",
          "knownValues": ["day", "week"],
          "default": "day",
          "description": "count only: the window `count` applies to. Unknown values read as 'day'."
        },
        "days": {
          "type": "array",
          "maxLength": 7,
          "description": "times and random only: the ISO-8601 weekdays it runs on, 1 = Monday ... 7 = Sunday (NOT the 0-6 Sunday-first daysOfWeek of the tracker #reminder def). Absent or empty = every day.",
          "items": { "type": "integer", "minimum": 1, "maximum": 7 }
        }
      }
    }
  }
}
```

| `kind` | `count` | `period` | `days` | On the device only |
|---|---|---|---|---|
| `anytime` | ignored | ignored | ignored | nothing |
| `times` | per day (default 1) | ignored | weekdays | the `count` clock times |
| `random` | draws per day | ignored | weekdays | the window (from, to) |
| `count` | per period | `day` or `week` | ignored | nothing |

Choices to confirm in P1.1 (reversible before the first write): `knownValues`
(an open set) for `kind` and `period` rather than `enum`, so a future kind
doesn't make old validators reject records (the existing lexicons use `enum`
everywhere; switch if consistency wins); `days` uses ISO weekdays
(`iso = ((d.getDay() + 6) % 7) + 1`). First run (D0b) example:
`{ id: 'morning', name: 'Morning', trackers: [...], schedule: { kind: 'times', count: 1 } }`
and the same for `evening`, with `07:00` and `20:30` in device storage.

### 9.3 `to.atpota.tracker.checkin` (one per occurrence, D-2)

File: `lexicons/to.atpota.tracker.checkin.json`

```json
{
  "lexicon": 1,
  "id": "to.atpota.tracker.checkin",
  "defs": {
    "main": {
      "type": "record",
      "description": "One occurrence of a check-in (decision D-2): which trackers were answered and which got a real no ('No run today'). Streaks and 'done' read from these records; entries, aggregations, XP and feeds are untouched, because the answers themselves are ordinary to.atpota.tracker.entry records and a skip is never an entry. The rkey is deterministic, '<checkinId>-<YYYY-MM-DD>-<n>', so two devices starting the same occurrence write the same record and the later write wins (nothing logged is lost: answers are entries). 'Later' is device-local and never stored. Public like every PDS record: it shows when the user checked in and what they said no to. Personal record: the AppView/consumer ignores this collection.",
      "key": "any",
      "record": {
        "type": "object",
        "required": ["checkin", "date", "n", "startedAt", "createdAt"],
        "properties": {
          "checkin": {
            "type": "string",
            "maxLength": 32,
            "description": "The #checkin.id (in the to.atpota.tracker.checkins singleton) this is an occurrence of. Not a URI. An occurrence whose check-in no longer exists is kept as history."
          },
          "date": {
            "type": "string",
            "maxLength": 10,
            "description": "YYYY-MM-DD, the local civil day the occurrence belongs to (same convention as entry.date). A weekly `count` check-in still keys by the day it happened."
          },
          "n": {
            "type": "integer",
            "minimum": 1,
            "maximum": 99,
            "description": "1-based occurrence number within that day. 1 for a check-in that runs once a day; for times/random the index of the device-local slot or draw; for count/anytime one more than that day's existing occurrences."
          },
          "answered": {
            "type": "array",
            "maxLength": 64,
            "description": "AT-URIs of the trackers answered in this occurrence (an entry was logged). Absent = none.",
            "items": { "type": "string", "format": "at-uri" }
          },
          "skipped": {
            "type": "array",
            "maxLength": 64,
            "description": "AT-URIs of the trackers given a real no ('No run today'). Never an entry, never a 0. Absent = none.",
            "items": { "type": "string", "format": "at-uri" }
          },
          "startedAt": {
            "type": "string",
            "format": "datetime",
            "description": "When the occurrence was started."
          },
          "finishedAt": {
            "type": "string",
            "format": "datetime",
            "description": "When the last card was answered or skipped. Absent = still in progress (or abandoned)."
          },
          "createdAt": { "type": "string", "format": "datetime" },
          "updatedAt": { "type": "string", "format": "datetime" }
        }
      }
    }
  }
}
```

Rkey helpers for `utils/checkin.js` (P1.2):

```js
// atproto record-key charset is [A-Za-z0-9._:~-]; ids are restricted to [a-z0-9-]
export const occurrenceRkey = (id, date, n) => `${id}-${date}-${n}`
const RKEY_RE = /^([a-z0-9][a-z0-9-]{0,31})-(\d{4}-\d{2}-\d{2})-(\d{1,2})$/
export const parseOccurrenceRkey = (rkey) => {
  const m = RKEY_RE.exec(rkey); return m ? { id: m[1], date: m[2], n: Number(m[3]) } : null
}
```

Parse from the end (anchored): an id may contain `-`. Longest rkey: 46
characters. Neither new record uses the field names `tracker`, `challenge` or
`subject`, so `inferSpace` never routes them into a space.

### 9.4 `preferences.defaultVisibility` (D-6) and the `theme` description (D-5)

Add after `defaultEngagement` in `to.atpota.tracker.preferences`:

```json
"defaultVisibility": {
  "type": "string",
  "enum": ["public", "unlisted"],
  "default": "unlisted",
  "description": "Account-wide default visibility stamped onto NEW trackers when the create flow doesn't set one (decision D-6), like defaultEngagement. Absent = unlisted ('Off your profile'). A space is chosen per tracker, never as a default; a tracker created in a space is always unlisted. Personal UI setting; the consumer ignores this record."
}
```

Replace the `theme` description (the enum is unchanged):

```json
"description": "Light/dark appearance: 'system' follows the device (prefers-color-scheme) and is the default when absent; 'light'/'dark' pin it (decision D-5). Older clients read 'system' as 'unpinned, by the local clock'; the enum is unchanged."
```

Stamping in `trackerStore.createTracker` (P1.4):

```js
if (fields.visibility === undefined) {
  record.visibility = state.preferences?.value?.defaultVisibility === 'public' ? 'public' : 'unlisted'
}
if (space) record.visibility = 'unlisted' // unchanged, must stay after the default
```

Add `setDefaultVisibility(v)` (→ `savePreferences({ defaultVisibility: v })`)
and `getDefaultVisibility()`, mirroring the engagement pair. The legacy
`buildFields` always set `visibility`, so the new create flow must leave it
undefined or seed the draft from the preference.

### 9.5 Optional housekeeping (documents what the store already writes)

Add `trigger` to every `#share` def (time, game, project), and add the same
`#share` def and a `share` property to number, list and dataset:

```json
"trigger": {
  "type": "string",
  "knownValues": ["cadence", "goal", "record", "streak"],
  "default": "cadence",
  "description": "what fires a post: cadence = every `every`th new log; goal = the goal is reached (project: when complete); record = a new personal best; streak = a streak milestone (7/30/100...). Each event trigger fires once per milestone."
}
```

```json
"share": { "type": "ref", "ref": "#share", "description": "auto cross-post this tracker's logs to Bluesky for public accountability" }
```

```json
"autoShareEnabled": { "type": "boolean", "default": true, "description": "App-wide kill switch for per-tracker auto-sharing to Bluesky. false pauses every tracker's share config." }
```

Also refresh the stale descriptions: the time lexicon says the running clock is
device-local; `entry.tracker` says number/list/dataset; `dashboard.widget.tracker`
says habit/target/average/project; the preferences main text mentions the FAB
and Quick Log. The widget `type` enum lacks `distribution` and `config` lacks
`basis` and `fieldKey`, which the legacy UI wrote. If game challenges stay
(§2.14), add `game` to `challenge.substrate` and `challengeParticipant.trackerKind`,
`scorecard` to `#template.inputMethod`, and `roundFields`, `scoring`, `format`,
`entryMode` and `resultMode` to `#template`; otherwise drop `game` from
`isChallengeEligible`.

### 9.6 Touch points and open questions

| Place | Change |
|---|---|
| `services/trackerService.js#TRACKER_COLLECTIONS` | `checkins: \`${NS}.checkins\``, `checkin: \`${NS}.checkin\`` (use the keys, never string literals: the two NSIDs differ by one letter) |
| `services/trackerService.js` | `loadCheckins(agent, did)` (getRecord `self`, null when absent, like `loadPreferences`), `loadCheckinRecords(agent, did)` (paged listRecords) |
| `state/trackerStore.js` | the slices in the initial state, the `load()` reset, `persist()`, cold hydrate; load both in `load()`; the §2.7 actions |
| `utils/exportData.js#exportAllJson` | include both |
| `jetstream-consumer/src/collections.js` | no change: a collection absent from `COLLECTIONS` is ignored (P1.6 is "don't add them") |
| `mcp/src/rkey.js` | no change (it also lacks `game`) |
| space declarations, `constants/spaces.js` | no change in Phase 1 |
| SQL | none |

Volume: one occurrence record per occurrence forever (about 1,100 a year at
three a day). `listRecords` sorts by rkey (check-in id, then date) with no date
filter, so the store pages through all of them at load; cache them in the
snapshot and keep parsing cheap.

Open questions (ask the owner, don't guess):

1. **D-10 storage.** "Show my streak on my profile" must be readable by other
   viewers' clients, so it needs a public record: `preferences`, `checkins` or
   `profile`.
2. **Keyboard shortcuts** (spec §10.8): synced (`preferences.keyboardShortcuts`)
   or device-local?
3. **Week boundary** for `count` per week and for "one rest day a week":
   Monday (as `metrics` does) or the locale's first day?
4. **Changing a list, time or dataset answer from the summary.** The occurrence
   stores tracker URIs, not entry URIs. Derive the entry (that tracker's
   entries with `createdAt` in `[startedAt, finishedAt ?? now]`) or add an
   optional `entries: at-uri[]` to the occurrence (additive).
5. **Does D-6 apply to copies** (Track this too, Duplicate)? Today copies are
   always unlisted.
6. **Yes/no "No, not today"**: a recorded 0 or a skip (§2.2).

---

## 10. Verification tooling

### 10.1 What carries over unchanged

`scripts/preview/shoot.mjs`: the dev server spawn (`npm run dev` with
`VITE_BACKEND_URL=<origin>/__bff`, so no CORS), the same-origin fake BFF
(`/oauth/session`, `/oauth/proxy`, `/oauth/upload-blob`, `/spaces/read`,
Stripe and moderation stubs), the in-memory fake PDS (a new collection needs
no harness change: add rows to `fixture.records`), the space fakes
(`--spaces`), the off-origin stubs (images as a 1×1 GIF, other DIDs resolve to
nothing, Supabase unset so every AV read is empty), session and snapshot
seeding, the failure checks (any `console.error`, `pageerror`, the Vite
overlay, an empty `#root`, a failed step), the `--click`/`--type`/`--press`
steps, `--tag`, `--out`, `--keep`, `--verbose`, `--logged-out`,
`--size phone|desktop|both` (phone 390×844 @2x, desktop 1280×800 @1x).

React dev warnings print through `console.error`, so the new UI must be
warning-free under StrictMode or every shot fails.

### 10.2 Legacy couplings to change in the swap PR

| Where | Coupling | Change |
|---|---|---|
| `waitForApp` | `.mt-app`, `.mt-landing`, `.mt-landing-form`, `.mt-dock`, `.mt-desk-nav`, `.mt-page > .mt-tl[aria-hidden=true]` | CSS Modules hash class names, so agree a data-attribute contract now: `[data-shell="app"]` on Shell and FocusLayout, `[data-shell="signin"]` on the logged-out page, `aria-busy="true"` on skeleton regions; wait for the shell, then for no `[aria-busy="true"]` |
| `FIXTURE_NAME_RE` | `Reading time\|Garden log\|Kitchen reno\|Strength log` | the new fixture's names, or `[data-ready]` |
| landing guard | throws if `.mt-landing` renders while signed in | throw on `[data-shell="signin"]` unless `--logged-out` |
| targets | `settings:`, `log:`, `history:`, `folder:`, `sheet:` map to legacy pages | keep `detail:<Name>`; add `checkin:<id>` → `/check-in/<id>`, `done:<id>` → `/check-in/<id>/done`, `checkins:<id>` → `/check-ins/<id>`, `challenge:<Name>` (from `snapshot.challenges`), `person:<Name>` (social fixture); open the log sheet with `--click` (or a deep-link param if `app/overlays.js` grows one) |
| `--safe-area` | writes `--safe-top`, `--safe-bottom` (from `public/theme.css`) | `tokens.css` keeps both names, fed by `env(safe-area-inset-*)` |
| storage seeds | `tracker-color-mode`, `tracker-color-scheme`, `tracker-ui-style`, `tracker-hand` | seed the new theme key; keep the session, snapshot and notification keys; add the device check-in keys |
| click roles | `button link tab radio menuitem` | add `checkbox`, `switch`, `option` |
| `fetch-fonts.mjs`, `serveFont` | Archivo only; `serveFont` answers every Google Fonts request with the one cached CSS, so Gabarito links would silently render in Archivo | self-host the fonts (P2.2) and drop the interception, or cache the new families |
| `npm run dev` | runs `build:main-css` | becomes plain `vite`; the harness call is unchanged |
| `check-timeline.mjs` | the engine | delete; move its labels group (`labelOf` passthrough, legacy hex `#3E6CA0` → slate, grey hex → null, none → null) and the determinism idiom to `check-checkin.mjs` |
| snapshot keys | must equal `persist()`'s key set: `trackers, entriesByTracker, folders, challenges, participations, follows, likes, blocks, dashboards, widgets, preferences, progress, referral, profile, runningTimer` | add the check-in slices to both, or the first paint lacks them and a shot races `load()` |

### 10.3 Flags to add

| Flag | Why |
|---|---|
| `--now <iso>` | anchor `buildFixture(did, now)` and pin the browser clock (`context.clock.setFixedTime`, Playwright 1.56 installed). The artboards' figures ("October 47.6 km", "13 days left", weekday columns) only match at their own moment; default for comparisons `2026-10-18T20:20` |
| `--clock <iso>` | browser clock only (D1b: the fixture at Sun 21:14 with the evening done, the clock at Mon 07:30) |
| `--variant <name>` | §10.4 |
| `--theme system\|both`, theme in the file name | light and dark shots of the same target overwrite each other today; "done means" needs both (`<name>-<size>-dark.png`) |
| `--size wide` | 1440×960 @1x full page, to match the DD artboard renders |
| `--social` | fake PostgREST (including `HEAD` counts answered with `Content-Range: 0-0/<n>`), `getProfiles` and `getProfile` for friends, and a fake PLC and PDS for friends' records (`tracker-plc-directory-url` and `tracker-appview-url` can point at a fake origin). Off by default so the honest "AppView dark" state stays the default shot |
| no horizontal scroll at 390px | copy the artboard renderer's `scrollWidth > viewport` check |

To pin the time zone, set `process.env.TZ` before building the fixture and pass
the same `timezoneId` to the context.

### 10.4 The Concept D fixture (P1.5)

The moment: **Sunday 18 October 2026, 20:20 local** (D1, DD1: Mira checked in
at 20:12, the evening check-in asks at 20:30). The week is Mon 12 to Sun 18
Oct. D1b is Monday 19 Oct before noon; D3 is Sunday after the evening check-in,
finished at 21:14.

Account: **Alex Rivera**, `@alexrivera.bsky.social`, initials avatar. Level 9
"Committed" with "340 XP to 10" needs a derived XP of exactly **4160**
(`cumulativeXpForLevel(9)` = 3600, `(10)` = 4500); tune it by printing
`deriveLeveling(snapshot).xp` from the check script. "Blocked accounts 2" means
two `block` records.

| # | Name | Kind · input | `color` | Goal (stored) | Visibility | Check-in | Mon 12 to Sun 18 |
|---|---|---|---|---|---|---|---|
| 1 | Water | number · counter, glasses, scale 0 | slate | reach latest 8, daily | public | Evening | 8, 7, 8, 6, 8, 8, **5** (today, logged outside the check-in) → "5 of 8" |
| 2 | Stretch | number · toggle | moss | streak daily | public | Evening | none Mon, then 1 ×5, tonight open → "5-day streak" |
| 3 | Mood | number · rating 1 to 5 `Awful Low Okay Good Great` | plum | none | unlisted (Off your profile) | Evening | 3, 4, 2, 3, 4, 4, tonight → "Average 3.3"; Sat note "Long day, good dinner with Sam." |
| 4 | Run | number · value, km, scale 1, presets 5 km and 10 km | brick | reach sum 200, `period: 'week'`, `scope: 'current'`, weekly | public | Evening | Thu 8.0, Sat 6.1 → "14.1 of 20 km"; Thu note "Hill repeats. Legs gone." |
| 5 | Strength | dataset · form: exercise, sets, reps, weight (kg, scale 1) | kraft | streak weekly ×3 (counts days with rows) | public | Evening | Mon and Thu → "2 of 3"; Thu Squat 5×5 80 kg, Bench 5×5 55 kg |
| 6 | Garden log | list · note | mustard | none | public | Evening | Tue note; Thu "Garlic in, bed three. Mulched with the last of the straw." |
| 7 | Meditate | number · toggle | moss | streak daily | public | Morning | every day off 0 to 12, none off 13 → "13-day streak"; today 07:12 |
| 8 | Weight | number · value, kg, scale 1 | none (grey) | none | public | Morning | 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.4; Oct 1 72.0 → "−0.6 kg this month" |
| 9 | Reading | time · clock, Fiction and Non-fiction | mustard | none | public | none | 40m, none, 55m, 30m, none, 1h 20m, 1h 06m → "4h 31m" |
| 10 | Kitchen reno | project, 9 milestones, 5 done | kraft | (project) | public | none | "5 of 9 · Next: splashback" |

Run's October for "47.6 km · 7 runs" and the challenge: Oct 1 6.2, Oct 3 7.5,
Oct 6 5.8, Oct 8 6.4, Oct 10 7.6, Oct 15 8.0, Oct 17 6.1. Prompts: Mood "How
was today, overall?", Run "How far did you run?", Strength "Did you train
today?"; invent the rest.

Check-ins: `morning` (Meditate, Weight), `evening` (Water, Stretch, Mood, Run,
Strength, Garden log, in ask order), both `times`, count 1, every day; a
`random` mood check-in, count 3, **paused** (active, it would log Mood by day
and contradict "Not rated yet"). Occurrences: morning off 0 to 23 (off 13
answered Weight, skipped Meditate), evening off 1 to 23, with this week's
answered and skipped sets matching the entries; no forgiven rest day inside
either run; generate them from the entries. Device state (keys final in P1.3):
morning 07:00, evening 20:30, mood window 10:00 to 20:00, Later empty.

Variants:

| Variant | Records | Shoots |
|---|---|---|
| `artboard` (default) | as above, no running clock, no Cribbage | D1, DD1, D4, D5, DD3, D6, D16 |
| `evening:<k>` | tonight's evening occurrence started 20:31 with the first k answered, no `finishedAt` | DD2 (k = 2), D2b (k = 3), D2c (k = 4) |
| `evening:done` | five answered, finished 21:14, Later holds Garden log | D3; with `--clock 2026-10-19T07:30`, D1b |
| `no-checkins` | no check-ins record, no occurrences | Home with no check-ins (P3.2) |
| `random-due`, `count` | mood unpaused with one waiting; a "Weigh in, twice a week" count check-in | P3.2 |
| `first-run` | no `onboardedAt`, no trackers, no check-ins | D0a, D0b |
| `legacy-extra` | plus Cribbage and a running clock on Reading | P6.4, P6.6 |

Keep in the fixture: `preferences.autoShareEnabled: false` and
`progress.claimedLevel: 99` (keeps the level-up toast off shots). Add
`defaultVisibility: 'unlisted'` and `defaultEngagement: 'following'` (D16).
Rename the `--spaces` personal-space "Weight" (it clashes with the public one)
and recut the group to D12 (Morning run crew: 4 members, 268 of 400 km; Book
club: 5 members, 3 books this month).

Social seeds for `--social` (fake DIDs such as `did:plc:preview7friend7mira`):
Mira Okafor (Evening check-in 20:12: Run 8.4 km, Water 8 of 8, Meditate,
Reading 40m; note on Run "Canal loop, finally dry."; 3 likes, a reply from Sam
Lee; Level 14 Dedicated, 212 followers, 180 following), Jonas Berg, Sam Lee,
Ana Ruiz, Tomas Kral, Priya Nair, Ben Ortiz; challenges Autumn kilometres
(Jonas 58.3, Mira 52.0, You 47.6, Ana 31.0, Sam 22.4, Tomas 9.8; ends Sat 31
Oct), Read every day, 100 km in November, 8 glasses, 30 days. Replace the
legacy "September pages" challenge with Read every day.

Artboard conflicts to settle in `spec.md`: Reading is 4h 31m in DD1 but 4h 10m
in D5; "Read every day · 17 of 18 days" contradicts two empty Reading days this
week; D4 says "10 trackers" but lists nine (Kitchen reno is the tenth, on the
board only); Mood labels are Title-case in the artboards, lower-case in the
legacy fixture.

`fixture.mjs` carries a synchronous `node:crypto` copy of
`deterministicEntryRkey` and the TID layout; keep it byte-identical to
`src/utils/tid.js` (add a parity assertion to `check-checkin.mjs`). Because of
`node:crypto`, the fixture can't be reused in the browser dev gallery (P2.7)
without a port; `utils/landingSample.js` is the browser-safe sample.

### 10.5 `scripts/check-checkin.mjs` (P1.2)

Shape it like `check-timeline.mjs`: `ok(cond, what)` and `group(name, fn)`
counters, a **pinned** `NOW = new Date(2026, 9, 18, 20, 20)` and
`MON_AM = new Date(2026, 9, 19, 7, 30)`, records built in their exact stored
shapes, a final `check-checkin: N checks passed` or exit 1.

Groups: rkeys (round trip, charset) · occurrences for `anytime`, `times`,
`random` (count inside the window, stable for the same id and date, different
across dates), `count` (per day or week) · state (morning done 07:12; evening
due 20:30, "6 to go" at 20:20; paused never due) · queue (order minus
answered, skipped and Later; archived or deleted trackers dropped; "3 of 6") ·
Later · catch-up (open until 12:00, dated the day before) · streak daily (23
before tonight, 24 after; one missed day a week forgiven, two break it) ·
streak count (weeks wording) · the artboard week through `deriveGoalStatus`
(Run 14.1 of 20, Water 5 of 8, Stretch 5-day, Mood 3.3, Strength 2 of 3,
Meditate 13-day, Weight 71.4, Reading 4h 31m, Kitchen 5 of 9) · labels (moved
from check-timeline) · determinism.

To run under plain Node: `utils/checkin.js` stays pure (no `localStorage`,
`window` or `import.meta.env` at module scope; device times, Later and `now`
are arguments); every relative import in its graph carries an explicit `.js`;
seeded randomness uses an LCG with a seed hashed from `id + date`, the same in
the app, the fixture and the check.

Also planned: `scripts/design/check-tokens.mjs` (P2.1: contrast of every token
pair in both themes, no hex outside `tokens.css`). Suggested npm scripts:
`"check": "node scripts/check-checkin.mjs && node scripts/design/check-tokens.mjs && npm run lint:lexicons"`
and `"shoot": "node scripts/preview/shoot.mjs"`.

`scripts/design/shoot-artboards.mjs` renders the light-only reference
artboards (D* at 390×844 @1x, DD* at 1440×960 full page plus a phone shot).
There is no dark reference: check dark shots against spec §3.3a tokens.
