# Concept D: data map

The calls a screen makes. `spec.md` says what the UI looks like,
`architecture.md` says where its code lives, `plan.md` says what to build
next; this file lets a screen builder wire a screen to the data layer
(`src/state/`, `src/services/`, the pure `src/utils/`, `src/constants/`) and
see which screens already call what.

Surveyed again on 2026-11-01, on the branch that moved private spaces to
the October 29 2026 alpha, added Open Social groups beside the app's own
(D-24) and reworked the store and outbox after a whole-repo review: the
auth client and its deadlines (§1.1), the store's state and selectors
(§1.2, §1.3), the drain (§2.1), spaces (§2.20, §3.13), the toasts (§2.23),
the feeds (§3.2), supporters (§3.11), the utils (§4), the storage keys
(§5.6), every screen that branch touched (§6) and the harness (§10).
Before that: `47283fa` (2026-10-21, after P7.3, the accessibility pass) for
the title hooks, the toast store and the Toaster, the focus helpers and the
autofocus guard; `0be6772` (2026-10-20, after P6.18 and P7.2) for the rest;
and `2614341` for the signed-out public pages (P6.19, D-22: §5.7 and the
"Signed out" rows in §6). When you change an export, update its row here in
the same PR. Every name here exists in the code, except the deleted legacy
files that §4.3, §7 and §8 keep as a record; a proposal says it is one.

**Tags used throughout**

| Tag | Meaning |
|---|---|
| OFF | Works offline: optimistic store update, localStorage snapshot, IndexedDB outbox op. Safe from any screen. |
| NET | Needs the network now. Say so in the UI when offline (architecture rule 8). |
| AV | Reads the Supabase AppView. Returns an empty value when Supabase is unset or the consumer is dark; almost never throws. |
| PDS | Unauthenticated read of someone's PDS, the PLC directory or the public Bluesky AppView. |
| BFF | Authenticated call to `backend/` with the frontend session token. Every one has a deadline (§1.1). |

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

`const { isReady, isAuthenticated, offline, needsSignIn, signInReason, session, capabilities, authError, oauthClient, login, logout, revalidate } = useAuth()`

| Field | Shape | Notes |
|---|---|---|
| `isReady` | bool | false until `oauthClient.initialize()` settles, or at once for a device signed in before: it paints on the profile and capabilities it last confirmed while `/oauth/session` answers, and the stores hold every read and write until it does (`useAuth.js#signInEarly`, `trackerStore#holdLoadsUntil`, which passes the hold to `spaceStore#holdSpacesUntil`); a no then signs out and resets them |
| `isAuthenticated` | bool | true on an offline cold launch with a saved token (`offline` is then true): the snapshot paints and writes queue (`oauth-client-backend.js#_enterOffline`) |
| `offline` | bool | signed in on the saved session because the backend couldn't be reached at launch; checked again on `online` and when the page becomes visible |
| `needsSignIn`, `signInReason` | bool, `'expired' \| 'reauth' \| null` | the session is over; writes keep queuing and `effects/SignInPrompt` asks you to sign in again |
| `session` | `{ did, sub, handle, displayName, avatar } \| null` | Bluesky profile fetched by the BFF |
| `capabilities` | `oauth-client-backend.js#normalizeCapabilities`'s shape \| null | what this session's sign-in covers: `{ spaces, spaceTypes: { personal, group, hostedGroup }, spacesEnv, spacesRefused, groups, spacesWildcard, groupHosts, scopeUnknown? }`. `scopeUnknown` (the backend couldn't read the granted scope) is no "not granted": the client keeps what it confirmed for that account this session, else the cached profile's, and never caches it. Screens read it through `state/spaceStore.js` (§2.20) |
| `authError` | string \| null | from `?error=` on the OAuth callback |
| `oauthClient` | `BackendOAuthClient` singleton | `.agent`, `.capabilities`, `.readSpace()`, `.groupHost()`, `.proxyCall()`, `.sessionToken` |
| `login(handleOrHostUrl, { redirectPath? })` | full-page redirect | a handle, a DID, or a PDS/entryway URL for Create an account (`config/pdsHosts.js#PDS_HOSTS[i].host`). OAuth returns to `redirectPath` (a same-origin path) or to this page's path, with this sign-in's one-time nonce on it (`?signin=`, §5.7); the sign-in passes `screens/auth/authWords.js#returnPathFor(path)` (§5.2) |
| `logout({ discardClock?, reload? })` → `{ ok }` | async | signs out, forgets this device's snapshot, check-in times and spaces cache (`resetTrackers({ forgetSnapshot: true })`, `resetSpaces({ forgetCache: true })`), drops the push subscription and reloads `/`. A clock on a space tracker is committed first; when it can't be, the first call refuses with a toast and a second within a minute discards it. Queued writes stay in the outbox |
| `revalidate()` | Promise | asks the backend about the session again |

Also exported: `hadSession()` → bool (`localStorage['tracker-had-session'] === '1'`),
a boot hint for showing a skeleton instead of a splash.

`oauthClient.agent` has only these methods (each resolves `{ data }`; errors
carry `.code` and `.status`):

```
com.atproto.repo.{createRecord, putRecord, deleteRecord, getRecord, listRecords, describeRepo}
com.atproto.space.{putRecord, deleteRecord, getRecord, listRecords, clearRecords,
                   listSpaces, createSpace, updateSpace, deleteSpace, getSpace}
com.atproto.memberspace.{putMember, removeMember, listMembers}   (an app-made group's owner only)
app.bsky.actor.getProfile          (unused)
uploadBlob(bytes, { encoding })    POST /oauth/upload-blob, NET
```

The space methods are the October 29 alpha's: a `space` URI on every record
call, `createSpace({ spaceType, skey?, policy })` with one policy
(`constants/spaces.js#POLICY`); the agent has no space `createRecord`, so
every record goes up as a put under its own rkey. The backend passes only
this app's three space types. The
credential calls (`getDelegationToken`, `getSpaceCredential`) never reach
the browser. Nothing calls `com.atproto.simplespace.*` any more (the alpha
dropped it, and the harness fails a run that does).

Anything else: `oauthClient.proxyCall('GET'|'POST', nsid, params, body, { atprotoProxy: getAppViewProxyHeader(), timeoutMs })`.

Two calls go to backend endpoints of their own, both NET and BFF:

- `oauthClient.readSpace(space, collections, { dids?, record? })` (POST
  `/spaces/read`): another member's records in a space, which need a space
  credential only the backend holds. `dids` narrows whose repos are read;
  `record: { did, collection, rkey }` asks one writer's host for one record
  (`com.atproto.space.getRecord`). Resolves `{ space, records: [{ uri, did,
  collection, rkey, cid, value }], writers, partial, truncated,
  writersTruncated, failures: [{ did, code, collections }] }`; the codes are
  `backend/lib/spaces.js#READ_FAILURE_CODES` (`unresolved`, `timeout`,
  `unreachable`, `refused`, `error`, `bad-response`, `too-large`,
  `truncated`, `budget`). A refusal throws `code: 'SpaceRefused'` with
  `refused` (`constants/spaces.js#REFUSAL_CODES`), an answer with no
  `records` throws `SpaceReadMalformed`. Call it through
  `services/spaceService.js#readAcrossMembers` (§3.13), never directly.
- `oauthClient.groupHost(method, params)` (POST `/groups/host`): an Open
  Social group host, asked with service auth the backend mints, only
  `getActorGroups` `{ cursor? }`, `getGroup` `{ group }` and `createSpace`
  `{ group }`. A refusal throws `code: 'GroupRefused'` with `refused`
  (`unknown-host`, `stuck`, `forbidden`, `deactivated`).

Every call through the backend that the app waits on has a deadline
(`oauth-client-backend.js#fetchJson`, over the fetch and its JSON body):
`PROXY_TIMEOUT_MS` 30 s for the proxy, `SPACE_READ_TIMEOUT_MS` 45 s for
`readSpace` and `groupHost`, `UPLOAD_TIMEOUT_MS` 120 s for `uploadBlob`,
`CLEAR_RECORDS_TIMEOUT_MS` 120 s for `com.atproto.space.clearRecords`, and
`SESSION_CHECK_TIMEOUT_MS` 8 s for the session check (`_checkSession`, an
abort of its own). Sign-out's revoke is best effort and has none. A
`fetchJson` call that runs out throws `code: 'TIMEOUT'` with
no `status`, which the drain treats as a network failure and keeps queued
(§2.1). A failure with no JSON answer from the backend carries `bodyless:
true` (`spaceService` halves a space listing's page for one).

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
| `spacesBehind` | `null \| 'wait' \| 'failed'` | after a whole load (`loadedAt` set), `'wait'` once the spaces store names a set of spaces (your groups' first listing, a group joined or left) that no load since has merged, so the store's challenges and participations stand for the old set; cleared by a load that merged the set the spaces store names with every challenge and participation listing in it read or refused for good (a group whose listing failed for now or was cut short holds none of yours yet), `'failed'` when no load is left to merge it (Try again loads). Set only online; never in the snapshot; `useOwnRecords({ spaces: true })` reads it |
| `refused` | at-uri[] | trackers whose put the server refused for good this session (the six tracker collections only); a new array on each change. Cleared on sign-out; a later put to the same key that lands takes it off, and so does deleting the tracker |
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
| `connectionNotes` | `{ [trackerUri]: 'uncounted' \| 'undated' }` | what a connected tracker's last forward sync couldn't do, this launch only; read it through `useConnectionNote(uri)` (§2.13) |

`Record` = `{ uri, cid, rkey, space?, held?, value }`. `Singleton` = `{ uri, cid, rkey: 'self', value }`.
Records created optimistically have `cid: null`.

`held` marks a tracker, folder, challenge or participation in a space this
session can't write or couldn't read whole (entries go by their tracker's):

- a closed group's code (`'not-member'`, `'closed-to-members'`, `'deleted'`,
  `'deactivated'`, `'unknown-host'`, `'app-refused'`, `'version'`:
  `constants/spaces.js#CLOSED_SPACE_CODES`), from `spaceStore#spaceHeldCode`,
  which counts the refusal this device cached, so a cold launch marks them at
  once;
- a capability code under a definite no for spaces as a whole (the probe's
  `'env-off'`, `'not-granted'`, `'refused'`, `'pds'`, `'scope'`), and
  `'not-granted'` for a space type this sign-in doesn't cover; `'scope'` or
  `'unsupported'` when this session's read of the space was refused for the
  sign-in or the host;
- `'unreachable'`: the last load couldn't read that collection in the space
  whole (a failure for now, a listing cut at its page cap, a refusal for good
  with no closed code known), so it shows as this device last had it.

What a screen does with it is `utils/spacesView.js#heldKind(code)`: `'closed'`
(nothing can be logged or changed: `closedLockOf(tracker)` gives `{ code,
line }`), `'stale'` (shown as last had, and what you change still goes) or
null. A read of the space that comes back open clears it.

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
saved: the dropped-write toast then counts it out (§2.1). More narrow
subscriptions: `useLoadSettled()` (a load this session came back at all,
`settledAt` set; the reminders hook waits on it), `useConnectionNote(uri)`
(`connectionNotes[uri]` or null), `useClock()` and `useTimerConflicts()`
(their slice only).

`CLOSED_REFUSAL` (`{ ok: false, refused: 'closed' }`, frozen) is what an
action that puts a record into a group closed to you resolves, having
changed nothing and toasted why (§2.20); the actions whose success is the new
record (`createTracker`, `copyTracker`, `createChallenge`, `joinChallenge`,
`joinChallengeByClone`, `postComment`) resolve null instead, as for every
refusal. A deletion into a closed group still goes. A screen that says
"Saved" or "Connected" checks the answer first
(`hooks/useTrackerSettings.js#save` resolves false and keeps the draft;
`useConnectionEditor`'s save and disconnect, JoinSheet, More's Archive, a
session edit, a challenge edit and a folder edit do the same).
`forgetSpaceRecords(space, before?)` drops the ops queued into a space and
your records there from the store and the snapshot; the store calls it itself
once `spaceStore`'s `cleared` names the space (Delete what I wrote, §2.20),
and the checks call it directly.

### 1.3 Other hooks and small stores

| Hook or store | Returns | Notes |
|---|---|---|
| `useClock()` (trackerStore) | `{ running }` (= `runningTimer`) | does not tick; re-renders only when the clock changes |
| `useTrackerClock({ tick = true })` (`hooks/useTrackerClock.js`) | `{ running, liveSeconds, liveFor(uri) }` | ticks once a second while a clock runs, not at all otherwise; `{ tick: false }` never ticks (TrackerFoot, TimeFoot, TimeParts, the challenge page: they only ask whether a clock runs). `liveFor(uri)` is the elapsed seconds when the clock is on that tracker, else 0. `useLiveSeconds(running, uri)` ticks for one tracker only, so on Trackers and the board only the running row re-renders (TimeParts and the inspector's figure use it; TimeTop keeps the full tick). The same file has the clock's writes with their words: `startClockWithToast(tracker, { category? })` (starts in the last session's category, `lastCategoryFor`) and `stopClockWithToast()` ("Logged 1h 06m of Reading") |
| `useTimerConflicts()` (trackerStore) | `timerConflicts` | |
| `useForegroundResync()` (trackerStore) | | mounted once in `app/AppRoot.jsx`: `refresh()` when the page becomes visible or comes back from the back-forward cache, at most every 30 s counting every other resync (`startForegroundResync` is the plain form) |
| `useSync()` (`state/syncStore.js`) | `{ online, pending, held, heldClosed, heldWhy, syncing, waited }` | `online` follows the browser's `online` and `offline` events from load, signed in or out (syncStore's own listeners, §5.7); the rest is written by trackerStore. Feeds the sync status slot (spec §10.5). `waited`: changes have waited 3 s without a break (the store's own timer). `held`: private changes the outbox keeps but this session can't save, not counted in `pending`; `heldWhy` their counts by reason (`'not-granted'`, `'scope'`, `'closed'`, `'env-off'`, `'refused'`, `'pds'`, `'unsupported'`, `'unreachable'`), `heldClosed` the `'closed'` count. `heldWords(held, why = heldWhy)` is the line: only a hold a new sign-in can release says to sign in again, a closed group says its group isn't open to you, the rest say they are waiting and why |
| `useSignedOut()` (`hooks/useSignedOut.js`) | bool | the session has resolved and nobody is signed in (`isReady && !isAuthenticated`): the one flag a public page drops what writes on (§5.7); false while the session resolves. Never infer it from the store being `idle` or `useOwnRecords()` saying `wait`: signed out both hold for good |
| `useHeadingTitle()`, `useDocumentTitle(title)` (`hooks/useDocumentTitle.js`) | | the browser tab's name (WCAG 2.4.2). `useHeadingTitle`, run by the three layouts (`AppShell`, `FocusLayout`, `PublicLayout`), keeps it "<the screen's h1> · [App name]" ("Settings · [App name]", "History, Run · [App name]"), following the h1 in `<main id="main">` as a reader hears it (its aria-label, else its words without aria-hidden parts, `headingWords(el)`); no h1 yet, the app's name alone. `useDocumentTitle` names the tab while mounted and wins over the h1 ("Mira Okafor · [App name]"); when it goes the newest claim left wins, else the h1 again, and with no layout following the h1 the title it found comes back. A falsy title claims nothing, so a public page passes null signed in and its tab follows its h1. The public pages signed out, sign-in and Create an account (`AuthFrame`), the landing, first run ("Welcome"), Home ("Home"), the check-in and its summary use it; `titleFor(words)` → "<words> · [App name]" (the app's name alone for none) builds Home's, the check-in's and its summary's. check-shell asserts `headingWords` and `titleFor` |
| `useLeveling()` (`hooks/useLeveling.js`) | `{ stats, xp, sources, level, progress, title, earnedIds, earnedBadges, source: 'appview'\|'local', status, referrals, referralPerks, equippedBadge, claimedLevel, hasProgressRecord }` | the higher of the local derivation (`utils/leveling.js#cachedDeriveLeveling`, cached per tracker) and the AppView's XP (`levelShown`; `source` says which): an AppView total below this device's count never lowers it. Every mounted instance shares one AppView read per change (`sharedLevelRead`). AV, falls back to local |
| `useUserLevel(did)` | `{ level, loading, failed, retrying, retry }`, `level` = `{ xp, equippedBadge } \| null` | someone else's level (AV, module cache primed by feedService); a failed read is never cached and is read again on `retry()`, the next mount and coming back online; level and title via `utils/leveling.js#levelingFromXp(xp)` |
| `useOwnRecords({ spaces })` (`hooks/useOwnRecords.js`) | `'known' \| 'wait' \| 'offline' \| 'failed'` | whether the store's lists of your own challenges, participations, follows, likes and blocks are the whole of them (`utils/ownRecords.js#ownRecordsState`: a whole load this session, or a snapshot painted offline with no load yet). Offer Join, Follow, Track this too or "none" on an absence only when `known`. One answer for every list: after a partial load it can't say which read failed. `spaces: true` is for a list that holds records kept in spaces (your challenges and participations: Groups and challenges, a challenge's page, the Friends strip): it also waits while the store's `spacesBehind` is set (`'wait'`, `'failed'`, or `'offline'` offline); follows and blocks are never in a space and don't ask. `ownRecordsNow({ spaces })` outside React; `ownBlockRead()` → `{ blockedDids, localOutgoing }` for the AppView reads (§3.2) |
| `useLoadRetry(key, shown, { retry, target })` (`hooks/useLoadRetry.js`) | `{ ref, busy, attempt, retry }` | Try again on a screen's own "didn't load" card: holds the load-error toast back while `shown` or busy (§5.3), busy while it reads and while the store's `retrying`, focus to `target()` (default `<main>`) when the card goes and back to Try again when it fails again; key the card's `Empty live` by `attempt` |
| `useLoadErrorCard(active)` (`state/loadErrorStore.js`) | | a screen drawing its own failed-first-load card says so while `active`, and the app's toast (`LoadErrorPrompt`, §5.3) stands aside; `useLoadErrorCardShown()` is the toast's side |
| `useRetryFocus()` (`hooks/useRetryFocus.js`) | `wrap(fn)` | wrap a Try again whose button goes away when the read brings content back: focus then moves to `<main>` rather than the top of the document |
| `useFriendsAppView()` (`hooks/useFriendsAppView.js`) | `{ configured, live, state: 'dark' \| 'unknown' \| 'live' }` | is the AppView proven to answer this session (§3.1); `markAppViewLive()` from a read that came back with rows |
| `useRemindersLive(asked)` (`hooks/useRemindersLive.js`) | bool | web push supported here, the server says reminders are set up, and notifications are allowed: copy that promises a reminder asks this as well as the device flag; `asked` false answers false without asking the server |
| `useCheckinDevice()` (`state/checkinDevice.js`) | this device's check-in settings | times, windows, reminder flags, Later, Let go and the keyboard-shortcuts switch, kept in localStorage (§2.7) |
| `useNotifications()` (`state/notificationStore.js`) | `{ items, lastSeen, loading, failed }` | with `unreadCount(items, lastSeen)`, `refreshNotifications()`, `markAllRead()`, `tsOf(n)`; read state is per device; `failed`: the last read didn't answer (a failed block read too), and the items already shown stay |
| `useSpaces()` (`state/spaceStore.js`) | the space store's state (§2.20) | `{ status, supported, reason, capabilities, personal, groups, membersBySpace, membersStateBySpace, membersPartialBySpace, labelsBySpace, refusedBySpace, spaceReads, ownListing, hosted, lookup, visits, dataEpoch, cleared, clearing, opened, busy, error, errorStatus }`; `useWritableGroups()` is `writableGroups(state)` as a hook |
| `useSpaceLeaderboard(challenge)` | `{ rows: [{ did, displayName: null, trackerUri, status }], loading, partial, error, refused, retry }` | a group challenge's standings, from the members' repos (`spaceService#loadSpaceChallengeField` through `hooks/useSpaceField.js`), NET; your own row from the store once it has loaded. `displayName` is always null (a participant's is self-declared): `hooks/useGroups.js#useGroupBoard` names each member from the group host's roster or their profile, and screens reach the board through it |
| `useSpaceRecord(uri)` (`hooks/useSpaceRecord.js`) | `{ status: 'idle'\|'loading'\|'ready'\|'unavailable'\|'confirm', reason, record, busy, retry, open }` | someone else's record in a space, read through `/spaces/read` for that member and collection (RemoteTracker's space case). `'confirm'`: a group that isn't one of yours, nothing read until `open()` (`spaceStore#confirmSpaceLink`). `reason` when unavailable: `'unsupported'` (checked before the confirm, so no "Open this group?" where nothing could open), `'personal'`, `'offline'`, `'refused'`, `'signin'`, `'signedout'`, `'missing'`, `'partial'`, `'error'` (the spaces check got no answer: `retry()` checks again) or a refusal's code; `utils/spacesView.js#remoteSpaceWhy` words each |
| `useToasts()`, `pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {})` → id, `dismissToast(id)`, `toastShowing(id)`, `holdToast(id, held)`, `ACTION_TTL` (`state/toastStore.js`) | `toasts[]` | `type` info, success, error; `action = { label, onAction }`, and a timed toast with one lives at least `ACTION_TTL` (8000 ms) whatever its `ttl`; `ttl` 0 is sticky (no timer); `dismissible: false` has no close button (§5.3). `holdToast(id, true)` stops a timed toast's clock (the Toaster calls it while focus or the pointer is inside), `holdToast(id, false)` runs it on with the time it had left; a sticky toast is unaffected (WCAG 2.2.1). check-shell asserts both |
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
| dashboard.widget | `dashboard, tracker?, type: 'heatmap'\|'line'\|'area'\|'bar'\|'stat'` (the chart sheet also writes the undeclared `'distribution'`, a list's or a time tracker's split: `utils/charts.js#TYPE_WORDS`), `title?, config?: { rangeDays, period, aggregation, stat, showGoal, color, basis?, fieldKey? }` (`basis` and `fieldKey`, a dataset chart's source, are undeclared too: `charts.js#widgetConfig`; §9.5) |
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
| `holdLoadsUntil(answered)` | a device signed in before paints its snapshot before `/oauth/session` answers (`useAuth`, §1.1): until `answered` resolves, loads and drains wait, then go on (true) or stop (false: useAuth resets the store). It hands the same hold to `spaceStore#holdSpacesUntil` | `hooks/useAuth.js` |
| `load()` async | reads every collection in parallel. It asks the account's host for its head first (`com.atproto.sync.getLatestCommit`) and skips the public reads, and the syncs of public connected trackers, while the head equals the rev of the last whole read and nothing was written, refused or laid over from another tab since; spaces are read every time. A collection whose read fails keeps what the store holds and the load counts as partial (`loadedAt` stays, `settledAt` moves); a failed entries read fails the whole load and keeps everything. Every write still queued or in flight is laid back over the result (`overlayLocalWrites`), so a record written while the reads ran doesn't vanish. Then it merges the space bundles (§2.20: a space read that fails for now, or a definite refusal of a space still in your list, keeps your records there, marked `held`; only a space that leaves your list takes them), resolves a pending referrer and forward-syncs connected trackers, three at a time. Started from `error`, it keeps `error` and sets `retrying` | NET (no-op offline) |
| `refresh()` async | flush, then load (pull to refresh) | NET |
| `flush()` → Promise | drains the outbox, one drain at a time across tabs and windows (the Web Lock `tracker-outbox-<did>`; a tab that finds it taken tries again in 3 s). Each op is read again from the outbox just before it is written, so a newer edit from any tab wins. Two lanes, public and space, each stopping at its own first failure for now and keeping its own retry wait (5 s, doubling to 5 min, back to 5 s after a pass that stops on nothing); a concurrent caller gets the in-flight promise, so `await flush()` really waits. A public put whose record names a space URI anywhere is dropped before it is sent (the leak rule's backstop, toast "A change that would have made something in a private space public wasn't saved.", or "…in a private group…", §2.23). A retryable error (offline, no status, a `TIMEOUT`, 5xx, 408, 429, or the codes `FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING` and `VALIDATION_TRANSIENT_ERROR`) stops its lane and leaves the rest queued; a space op the sign-in or the host can't take is held (§2.20); any other error drops the op: dropped **puts** are said in one toast ("A change couldn't be saved and was reverted.", or "N changes couldn't be saved and were reverted.": a pass that drops more while it is up replaces it with the running count) and reload once the pass ends, a dropped **delete** goes silently. A dropped put of a tracker record is noted in `refused` (§1.2); a refusal a screen has claimed (`claimRefused`) is left out of the toast's count | NET |
| `syncConnectedTracker(t, { history = false })` async → `{ ok, capped?, changed? }` | the connection reconcile behind `refreshConnection` and `backfillConnectedTracker` (§2.13); `load()` runs it forward for every connected tracker | NET |
| `startForegroundResync()`, `useForegroundResync()` | §1.3 | |

Risks left: a failed entries read fails the whole load; the store keeps
everything, `settledAt` moves and `loadedAt` doesn't, so a screen built on
`utils/trackerPage.js#missingState` or `screens/shared/LoadNotice.jsx#loadNotice`
says the figures may be out of date (Home and Friends show the cache without a
word: plan, "Known gaps P6.18 left"). A load has no periodic retry beyond
reconnect and the foreground resync; a drain's failure for now is tried
again on its lane's wait.

Outbox ops are keyed `did::collection::rkey`, or `did::space::collection::rkey`
for a write into a space (`state/outbox.js#opKey`); a later write to the same
key replaces the queued op. When IndexedDB won't open (or takes 5 s) the
outbox keeps ops in memory (`outbox.isDurable()` false) and the store says so
once ("This browser won’t let the app keep changes offline. Keep it open
until they’ve synced."). `outbox.discardSpace(did, space, { before })` drops
a space's queued ops (Delete what I wrote, §2.20).

The snapshot (`tracker-cache-v2-<did>`) is written 400 ms after changes
stop, at once on hide or close and for a clock on a space tracker. It is
held to 2.5M characters by keeping fewer days (730, 365, 180, 90, then 30);
a cut snapshot carries `trimmedBefore`, and one that won't fit at 30 days is
removed rather than left stale. A write that builds on a day's value
(`stepCounter`, `tapToggle`, `editDay`, `clearDay`, an add) is refused with
"That day hasn’t loaded yet. Try again in a moment." on a day before
`trimmedBefore`, or on an empty day of a space whose entries were listed
only in part (`cutScopes`), until a load reads them. A tracker deleted while
its entries are still the cut snapshot's is kept in
`tracker-orphans-v1-<did>`, and the first load that reads its entries whole
deletes the rest.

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
| `createTracker(substrate, fields, { space? })` async → tracker, or null when refused (signed out, a group closed to you, or a group host's group `spaceStore#writableGroups` doesn't offer, each with its toast; `refuseUnofferedGroup`), so `copyTracker` and `joinChallengeByClone` refuse the same | TID rkey; record `{ $type, ...fields, createdAt, updatedAt }`. Visibility left undefined takes `preferences.defaultVisibility` (`getDefaultVisibility()`, absent: unlisted, D-6); a space forces unlisted. Stamps `engagement` from `preferences.defaultEngagement` unless set or `'everyone'`. Clamps `prompt`; drops a `source` the destination can't reference and unlinks a step whose tracker it can't reference (the step stays, plain and not done: the leak rule, `keepReachableLinks`). `fields` must already be lexicon-shaped: build them with `utils/trackerDraft.js#buildFields(draft)` (`draftFromPreset(preset)` for a preset) |
| `copyTracker(substrate, record, source { uri, did?, handle? }, { space?, visibility? })` async | Track this too, Duplicate, Discover save: strips timestamps, archive and the source's visibility, so the copy takes the account default (D-20; `visibility` overrides), resets manual milestones (and strips `done` off linked ones), re-stamps `connection.connectedAt` and drops `backfilledAt`, adds `source`; keeps `share`, `engagement` and `goal` as they were. Track this too passes someone else's record through `utils/trackerPage.js#foreignCopy` first, which drops their `share` and `engagement` and unlinks their linked steps (`screens/friends/trackToo.js#trackThisToo`, `screens/tracker/RemoteTracker.jsx`); Duplicate passes the tracker's own value with a renamed copy |
| `updateTracker(t, fields)` async | merge; a key set to `undefined` is removed; resolves nothing, or `CLOSED_REFUSAL` for a tracker whose group is closed to you (§1.2), and so do the writers built on it (`toggleArchive`, `setGoal`, …). Name, description, icon, color (`undefined` for grey), prompt, unit, presets, rating labels, counter step, categories, vocabulary, fields, rollups |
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
`utils/trackerSettings.js#lockNote(count, { canCopy })` ("Fixed once you log:
1 entry already uses it. Duplicate the tracker to start fresh.", "… 71
entries already use it. …"; without the Duplicate sentence where Duplicate
makes no copy, `canCopy` false from `settings/MoreSection.jsx#duplicateLockOf`
through `TrackerSettings`). Fixed at create: the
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
"Trackers in a private space can't be in a check-in." ("…in a private
group…" for a group's tracker), and the answer calls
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
| `stopClock()` → `Promise<null \| { ok, rkey } \| { ok: false }>` | single-flight; under 1 s is discarded (`null`); tracker gone: a public clock is discarded once the store is `ready` and kept before (`null`); a space clock whose tracker hasn't loaded keeps running ("This clock's tracker hasn't loaded yet. Try again in a moment."), and one whose tracker is gone for good is discarded ("This clock's tracker is gone, so its session wasn't saved."); archived: toast, keeps running, `null`; else `addTimeEntry`, and the singleton is deleted only on `ok`. The store pushes no success toast: a Stop says what it logged through `hooks/useTrackerClock.js#stopClockWithToast` ("Logged 1h 06m of Reading"; Home's today row calls `stopClock()` and words the same toast itself, `screens/home/HomeToday.jsx`), and the check-in's clock card calls `stopClock()` with no toast, its card being the answer (`hooks/useCheckinFlow.js`) |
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

The singleton is never written blind: each timer op names the clocks this
device knew it could hold, and the drain reads it first (`timerPlan`). A
clock not on that list is never overwritten or deleted; the later start
wins, and the earlier clock is committed as a session ending where the later
began. A clock committed for a tracker this store hasn't loaded waits up to
60 s for a load (`TIMER_WAIT_MS`): dropped only when that load read the
tracker's own collection whole without it, else written from the clock's own
fields. A category or note change never puts back a clock stopped on another
device or in another tab (it shows stopped, with a toast, §2.23). A clock
on a tracker whose group is closed to you still stops: the session is kept
in the outbox, held while the group is closed (`evenIfClosed`), and the
strip and the page show its category as words, not a select
(`spacesView#closedLockOf`; "Stop still works, and keeps the session on
this device.", `CLOSED_STOP_WORDS`).

### 2.9 Lists

`addListEntry(t, { text?, title?, choice?, date?, images? })` async → `{ ok, rkey }`
(needs text or choice; refuses an archived tracker with a toast; no substrate
check, so pass list trackers only; `images` is cut to 4),
`editListEntry`, `deleteListEntry`. Images: first
`utils/images.js#uploadEntryImages(oauthClient, [{ file, alt }])` →
`[{ image, alt }]` (NET: refuse offline and say so; images cannot ride the
outbox), then `addListEntry({ ..., images })`. Show them with
`resolveImageUrl(did, img)` (async, NET). Max `MAX_ENTRY_IMAGES` (4).
Blobs are public, so `prepareImage` sends nothing with its metadata: a PNG
of 950 KB or less with no metadata chunk goes up as it is
(`keepsOriginal`, `pngHasMetadata`), a GIF of that size goes up without its
comment, plain-text and application blocks but with every frame and its
loop count (`gifWithoutMetadata`); anything else (a JPEG, HEIC or WebP,
which can carry EXIF and a location; a PNG with metadata; a larger file; a
GIF that doesn't parse) is redrawn with its long edge at most 2048px, as a
PNG first for a PNG, WebP or GIF, then as a JPEG, under 950 KB, throwing
"That image is too large even after resizing." when no quality step fits.
Both upload helpers call it, so a screen never does. The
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
`putProject` (not `trackerService.mutateProject`, which nothing calls).

`toggleMilestone(t, id)` (refuses a linked step and an archived project:
`{ ok: false }` and a toast),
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
startDate, targetDate, actualPct, today })`; `projectSteps.js#paceLine` says
"Past 28 Nov, with steps to go." only from the local day after the finish-by
day. The steps a page, its settings
and New tracker read: `utils/project.js` (`resolveMilestones`, `stepsInOrder`,
`linkedNote`, `projectSpan`) and `utils/projectSteps.js` (the steps model, its
edits and words), with `hooks/useProjectSteps.js` for the writes.

Leak: `putProject` writes the project back where it lives (a space project
into its space) and unlinks a step whose tracker its repo can't reference
(`keepReachableLinks`: the step stays, plain and not done); linking one is
refused with a toast (§2.23).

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

A read takes at most 40 pages of 100 (`connectionService.listForeignRecords`,
§3.12). A forward read stops near the connected day only when a record's day
is when it was written (`utils/connection.js#datedByKey`), else it reads the
whole collection. A read the cap cut never rewrites or deletes a day on or
before the last one it reached (`partialReadFloor`), and writes nothing at
all for a `distinct` count (`uncounted`) or a day taken from another field
(`undated`). The note lands in `state.connectionNotes` (`useConnectionNote`,
§1.2), and `screens/tracker/settings/connectionNote.js` words it:
`connectionNoteWords(note, connection)`, then `notedHero` (the tracker page's
head and the board inspector show "New ones aren’t being counted." in the
figure's place, and the week figures go), `notedTile` (a board tile and the
settings preview's tile), the Trackers row and Home's ledger
(`homeModel#notedLedger`, "Not counted" in the week column) the same; the
settings' connection section says why and what would work.
`backfillWithFeedback` toasts "There are too many records to tell which ones
are new, so nothing was brought in." (or "…to read them all…" for
`undated`).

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
| `createChallenge(fields, { space? })` async | default public (unlisted in a space); `fields.template` from `utils/challenge.js#templateFromTracker` (New challenge builds the whole record with `utils/groups.js#challengeFields`). Into a group closed to you it, `joinChallenge` and `joinChallengeByClone` resolve null with the closed toast (§1.2) |
| `updateChallenge(c, fields)`, `deleteChallenge(c)` async | substrate and template are fixed after create |
| `joinChallenge({ challengeUri, trackerUri, substrate, joinedVia?, displayName? })` async → participation \| null | bind your tracker; deterministic rkey (rejoining upserts); written into the challenge's space if it has one; a tracker kept anywhere but where the challenge is is refused (null, toast, §2.23) |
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
| `postComment({ subjectUri, subjectDid?, subjectCollection?, text, visibility = 'public' })` async → `{ uri, rkey, space?, value }` \| null | **not kept in state**: hold your own replies in a module cache until the AppView indexes them. On a subject in a group of either kind the comment is written into that group (both group types declare `comment`, visibility unlisted) and the returned `uri` is space-form; on a personal-space subject it is refused (null, toast) |
| `blockUser(did)`, `unblockUser(did)` | block also unfollows; never notifies |
| `setDefaultEngagement(mode)`, `getDefaultEngagement()` | account default "Who can like and reply": what new trackers are stamped with (`createTracker`), never read by a viewer; `applyEngagementToAll` stamps it onto existing ones |

Engagement gate (`utils/engagement.js`): `canEngage({ ownerDid, viewerDid,
mode, rel: { viewerFollowsOwner, ownerFollowsViewer } })` (an unknown edge
denies, and so does no viewer whatever the mode, §5.7), `effectiveEngagement(t)` (the tracker's own mode, else everyone: viewers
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
| auto-share (private) | fires after a new number day, every time session, list entry, row, finished match and completed milestone. Stops when: share is off, the account switch is off, connected, archived, **in a space**. Until a tracker's first preview is posted on this device, each post opens the composer; after that they post silently (NET, not the outbox) and toast "Shared to Bluesky". The trigger in effect is `utils/shareTriggers.js#triggerFor`. A post that can't go out (offline, a failure for now) waits on this device, the latest per tracker (`tracker-share-pending-<did>`), and goes out after the next load from one tab (Web Lock `tracker-share-<did>`); a goal or streak milestone latches only once its post is sent |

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

Three space types (`constants/spaces.js#SPACE_TYPES`): `personal` (skey
`self`, a personalspace only you read), `group` (skey a TID, a group this app
made: a memberspace whose owner adds and removes people and publishes the
member list as `com.atproto.memberspace.member` records) and `hostedGroup`
(skey `self`, the app's space inside an Open Social group: the authority is
the group's own DID on a group host, and the host's admins decide who reads
it, up to anyone). `utils/spaceUri.js#groupKindOf(uri)` says `'own'`,
`'hosted'` or null; parse space URIs only with that file. The store reads
`services/spaceService.js` (§3.13) and nothing from `trackerStore`, so
`trackerStore` can import it.

**Lifecycle.** `initSpaces(oauthClient, did)` (`app/effects/useBoot.js`)
paints the cache (`tracker-spaces-<did>`: whether spaces work, your personal
space, the listings per type, the group host's word on each group, the names
read, and each space's last refusal), then `refreshSpaces({ force })` →
`{ answered, listed }`: the probe (`spaceService.probeSupport`), then three
filtered listings (personal with `did` = you, then the two group types; never
an unfiltered one). A type this sign-in doesn't cover isn't listed and keeps
its last listing; a listing that fails keeps that type's spaces. Afterwards
it reads the group host in the background (`refreshHosted`) and confirms,
two at a time, every group someone else runs that you hold records in and
nothing has read this session (`confirmSpace`). `holdSpacesUntil(answered)`
holds all of it while the session's answer is out (§2.1).
`resetSpaces({ forgetCache })` is sign-out's.

**State** (`useSpaces()`, `getSpaceState()`, `subscribeSpaces(listener)`):

| Field | Meaning |
|---|---|
| `status`, `supported`, `reason` | `'idle' \| 'checking' \| 'ready' \| 'unsupported'`; why not: `'env-off'`, `'not-granted'`, `'refused'`, `'pds'`, `'scope'`, or null (no answer, not a no) |
| `capabilities` | the sign-in's coverage (§1.1) |
| `personal` | your private space's URI once made |
| `groups` | the group rows, both kinds: `{ uri, kind: 'own' \| 'hosted', authority, skey, mine, joined, name }`, and for a hosted group `did, handle, url, host, canAdd, added, stuck, private, open, access, memberCount, deactivated, vouched, known, hostRefused` |
| `membersBySpace`, `membersStateBySpace`, `membersPartialBySpace` | who is in each group (`[{ did, joined, owner?, handle?, name?, roles? }]`), its read's state (`'loading' \| 'ready' \| 'error'`; a failed read keeps what was known), and `true` when the last read came back in part |
| `labelsBySpace` | group names found (an app-made group's from its owner's descriptor folder, a hosted group's from its host) |
| `refusedBySpace` | each space's last refusal code, cached on the device |
| `spaceReads` | this session's reads only: `'open'` or the last refusal's code; a space not read yet has no entry |
| `ownListing` | the listing of your groups: `'idle' \| 'loading' \| 'ready' \| 'error'`; `'ready'` once both group listings came back whole this session, and it stays so. "No groups" is said only when `'ready'` |
| `hosted`, `lookup` | the group host read (`{ status: 'off' \| 'idle' \| 'loading' \| 'ready' \| 'error', truncated }`) and whether this device looks your groups up there (`tracker-hosted-lookup-<did>`) |
| `visits`, `opened` | group links opened that aren't in your list (`openGroup`), and every link you said to open this session |
| `cleared`, `clearing`, `dataEpoch` | Delete what I wrote: `clearing[uri]` while the clear is out (the tracker store sends nothing into that space), `cleared[uri]` once it came back (the tracker store forgets your records and queued ops there), `dataEpoch` bumped so the space is read again |
| `busy`, `error`, `errorStatus` | a write out; the last failed probe or listing's message and HTTP status (a 401 or 403 is a refusal signing in again can fix) |

**Reads** (memory only): `allSpaceUris()` (the spaces your own records are
read from, personal first; never from the group host), `spaceTypeCovered(type)`
(true while nothing is known), `groupRowFor(uri, s?)` (a listed row, else a
visited one, else null), `isSpaceClosed(uri)` → the closed code or null
(`'not-member'`, `'closed-to-members'`, `'deleted'`, `'deactivated'`,
`'unknown-host'`, `'app-refused'`, `'version'`: this session's read, else the
refusal this device cached, else the group host's word; `isGroupClosed` is
its yes or no), `spaceHeldCode(uri)` (what your records there carry as
`held`, §1.2), `spaceWriteState(uri)` → `'open' \| 'closed' \| 'held' \|
'unread'` (for the drain: `'unread'` is a group someone else runs that
nothing has read yet this session), `writableGroups(s?)` and
`useWritableGroups()` (the groups you can put data in: an app-made one you
made or joined, a hosted one that added the app and keeps it private; never
one closed to you or of a type the sign-in doesn't cover), `groupOfferWhy(uri,
s?)` → `{ gate, covered }` (what besides its row keeps a group out of
`writableGroups`: the spaces gate, `spacesView#spaceGate`, and whether the
sign-in covers its type; the store's refusal, the join sheet and Duplicate
all word it through `utils/groups.js#newTrackerGroupWords`),
`spaceLinkState(uri, s?)` → `'open' \| 'confirm' \| 'wait'` (may a record's
link into this group be read now: `'confirm'` for a group that isn't yours
and that you haven't said to open this session, `'wait'` until the store
knows your groups), `whenSpacesKnown(ms = 10000)` → bool, `groupConfirmed(uri)`,
`visitOf(uri)`.

**Writers and reads that go out**, all NET; each toasts its own failure
(§2.23) unless noted:

| Call | Does |
|---|---|
| `confirmSpace(uri)` → `'open'` \| code \| null | reads a group once (your own records there through `/spaces/read`) so this session knows whether a write would reach it; single-flight; null is no answer (asked again later), and so is a refusal code this build doesn't know. No toast |
| `noteSpaceRead(space, code?)`, `noteSpaceWrite(space)` | what a read found (every `readAcrossMembers` reports through `onSpaceRead`); a space the tracker store queued a write into joins your list at once (your PDS lists a space once you wrote there) |
| `ensurePersonalSpace()` → uri \| null | makes your private space on first use |
| `createGroupSteps({ name, description, members }, resume?)` → `{ uri, failed: null \| 'space' \| 'name' \| 'members', pending, named, error }` | New group, step by step (`utils/spacesCreate.js#runGroupSteps`: the space, its name, then each person); pass the result back as `resume` to finish; never toasts. You are never added (the authority reads and writes by being it) |
| `nameGroup(space, { name, description? })` → bool | names a group of yours that has none |
| `loadSpaceLabel(space)` → name \| null | cached once found; a miss is asked again after a minute. A hosted group's comes from its host, never a call of its own. No toast |
| `loadMembers(space)` → members | one read in flight per space; an app-made group's owner sees who was added and hasn't joined (`joined: false`), anyone else only who joined; `joined: null` when the writer list was cut or couldn't be read (the read is then partial). A hosted group's roster from its host, asked only where the host may be. No toast |
| `addMember(space, did)`, `removeMember(space, did)` → bool | an app-made group you made only (read and write; it tells them nothing) |
| `deleteGroup(space)` → bool | a group you made |
| `deleteMyData(space)` → bool | Delete what I wrote in a group closed to you (`com.atproto.space.clearRecords` on your own repo there); offline it refuses with a toast |
| `joinGroup(space)` → `{ ok }` | Join an app-made group you were added to: writes `to.atpota.tracker.membership/self` there, so your PDS lists it from then on; not queued; offline it refuses. There is no Leave (the alpha has none) |
| `openGroup(uri)` → visit | opens a group link you said to open: an app-made group's name (an invitee if it reads), a hosted group's word from its host. No toast |
| `refreshHosted({ force })`, `refreshHostedGroup(uri)` | the group host's groups, or one group, asked only when the lookup is on, you hold data in the group, or you opened its link (asking tells the host who you are). No toast |
| `lookUpHostedGroups()`, `setHostedLookup(on)` | turn this device's lookup on (and look now) or off (off forgets what the host said of groups you hold nothing in) |
| `addAppToGroup(groupDid)` → `{ ok, uri?, stuck?, refused?, offline? }` | Add [App name] to an Open Social group, for a member holding `space.create`; `stuck` when the host says the space exists but the group doesn't list it; `refused` `'forbidden'` turns the row's `canAdd` off, `'deactivated'` marks it switched off. Words: `utils/spacesView.js#addAppRefusedWords` |

**What the tracker store does with it.** Records go into a space through
trackerStore (`createTracker(…, { space })`; children follow the parent URI
they name, `inferSpace`, and only into a space whose type declares the
collection, `spaceAcceptsCollection`). Space ops drain in their own lane
(§2.1). A put into a group closed to you is refused before anything changes
(`CLOSED_REFUSAL`, the toast "{why} That change wasn’t saved.", §2.23); one
already queued is held (`'closed'`) until a read says the group is open; a
deletion still goes. An op into a group someone else runs that nothing has
read this session waits while `confirmSpace` reads it. A space op the
sign-in or the host can't take (`ScopeMissingError`, 501, …) is held
(`'caps'`), or (`'read'`) when this session's read of that space was refused
for the sign-in or the host; a new sign-in, or a later read, lets it go.
`useSync().held` and `heldWhy` count them (§1.3). Loading, `loadSpaceBundle`
(§3.13) names each failed collection and how sure it is: a failure for now
keeps your records there, held `'unreachable'`; a definite refusal of a
space still in your list keeps them too, held with the group's closed code
(asked of the backend once when the read named none; in your private space,
`'unreachable'`); only a space that
leaves `allSpaceUris()` takes them with it. A listing cut at its page cap
merges with what the store held and marks the space's entries cut. Once
`cleared` names a space the store calls `forgetSpaceRecords` (§1.2), and a
put that may have landed during the clear is deleted again.

Every space surface shows `constants/spaces.js#SPACE_COPY.notEncrypted`
verbatim (its wording is D-8's), after the lead for the place's kind
(`utils/spacesView.js#groupPrivacyLead`, `spaceChoiceLead`, `pickedGroupLead`,
`SPACE_COPY.hostedLead`); a group is never called a space on screen. Gate
every cross-reference with `utils/spaceUri.js#sameRepo(a, b)`, passing the
records (they carry `space`), never their URIs. The settings page, a group's
page and every place a held tracker shows read `utils/spacesView.js` (§4.5).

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
| Couldn’t post to Bluesky. It will go out later. / You’re offline, so the post to Bluesky will go out when you’re back online. (the post waits on this device) | info, 4 s |
| Couldn’t post to Bluesky. | error |
| Brought in N days (, from your latest records only). / Nothing new to bring in. | success |
| There are too many records to tell which ones are new, so nothing was brought in. / There are too many records to read them all, so nothing was brought in. | info |
| Couldn't bring in past history. Try again. / Bringing in past history needs a connection. Try again when you're back online. | error |
| A change couldn't be saved and was reverted. / N changes couldn't be saved and were reverted. (one toast, the count running on while it is up) | error |
| A change that would have made something in your private space public wasn’t saved. (by where it is, as the leak refusals below: "a private space" for someone else's, "a private group", "a group" for an Open Social one, or the places joined) | error |
| Couldn't queue an offline change. | error |
| This browser won’t let the app keep changes offline. Keep it open until they’ve synced. (the outbox fell back to memory, once) | info, 8 s |
| That day hasn’t loaded yet. Try again in a moment. (a write on a day the cut snapshot left out, §2.1) | info |
| {why} That change wasn’t saved. (a put into a group closed to you, `groupRefusedWords(code)`: "This group was deleted.", "This group isn’t open to you.", "[App name] isn’t open to this group’s members right now.", "This group is switched off.", "This group is on a server [App name] doesn’t know.", else "This group isn’t open to you right now."; once for a burst) | error |
| This clock's tracker is gone, so its session wasn't saved. / This clock's tracker hasn't loaded yet. Try again in a moment. | info, 4 s |
| This clock was stopped on another device. / This clock was stopped in another tab. (a category or note change met a clock stopped elsewhere) | info, 4 s |
| The leak refusals (`LEAK_REFUSED`, worded by where the private record is, `privatePlace` over `utils/groups.js#placesWords`: "your private space", someone else's "a private space", "a private group" for a group this app made, "a group" for an Open Social one, or the places joined, "your private space or a private group"): Trackers in a private group can’t be added to a dashboard yet. / A tracker in your private space can only be in a folder in the same space. / A project can only link to a private tracker kept in the same group. / Only a tracker kept in the same place as the challenge can join it. / Likes aren’t available in a group yet. / Replies aren’t available in a private group yet. / Trackers in your private space can’t be in a check-in. (the noun "space", "group" or "space or group") | error |
| A new tracker (New tracker, Duplicate, a challenge's clone) in a group host's group that `spaceStore#writableGroups` doesn't offer (`createTracker` resolves null, `refuseUnofferedGroup`), by the first reason that holds (`utils/groups.js#newTrackerGroupCode`, worded by `#newTrackerGroupWords` over the row and `spaceStore#groupOfferWhy`): "This group is open to anyone, so a new tracker can’t go in it." / "This group hasn’t added [App name] yet, so a new tracker can’t go in it." / "Your sign-in doesn’t cover groups yet, so a new tracker can’t go in this one. Sign out and back in to use them." / "Couldn’t check whether groups work here, so a new tracker can’t go in this one." / "Groups aren’t available here yet, so a new tracker can’t go in this one." / "Your sign-in doesn’t cover groups on other servers, so a new tracker can’t go in this one." / "This group hasn’t loaded, so a new tracker can’t go in it." | error |
| You can have up to 32 check-ins. | info |
| Your settings haven't loaded yet. Try again in a moment. / Your profile hasn't loaded yet. … / Your check-ins haven't loaded yet. … | info, 4 s |

`state/spaceStore.js` pushes its own, all `error`: "Couldn’t create your
private space.", "Couldn’t name the group.", "Only the person who made this
group can add people.", "Couldn’t add them. Try again.", "Couldn’t take them
out. Try again.", "Couldn’t delete the group.", "Deleting it needs a
connection." / "Couldn’t delete it. Try again." (Delete what I wrote),
"Joining needs a connection." / "Couldn’t join the group. Try again.", and
Add [App name]'s refusals (`utils/spacesView.js#addAppRefusedWords`: "An
admin of the group can add [App name].", "This group is switched off.",
"Adding it needs a connection.", "Couldn’t add it to the group. Try
again.", …). `createGroupSteps` never toasts. Toasts outside the stores: a
stopped or switched clock ("Logged 1h 06m of Reading",
`hooks/useTrackerClock.js` and `screens/home/HomeToday.jsx`), a post
("Shared to Bluesky" with View, `hooks/useBskyCompose.js`), the composer's
refusal of something private ("That’s in a private group, so it isn’t posted
to Bluesky.", `utils/shareCompose.js#spaceRefusedToast`), a level-up and a
double-stop (§5.3), a completion (`effects/Celebration.jsx`), an overlay that
couldn't open (`app/OverlayHost.jsx`), the Stripe return
(`hooks/useSupportReturn.js`, §3.11), and sign-out's clock warning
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
| BFF extras (`/spaces/read`, `/groups/host`, `/oauth/upload-blob`, `/moderation/report`, `/api/stripe/*`, `/push/*`) | `VITE_BACKEND_URL`; spaces and group hosts also need the backend's `ENABLE_SPACES` (group hosts: `GROUP_HOSTS`, opensocial.fyi when unset, `off` for none) | throws or `null`s | n/a |
| Supabase AppView | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, schema `trackerapp`; a bare `PostgrestClient` (`@supabase/postgrest-js`), one attempt per read (`retry: false`) with a 15 s deadline over the whole answer (`APPVIEW_TIMEOUT_MS`, `timeoutFetch`), so a read that times out says it didn't load | caught, empty | empty |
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
| `loadFollowingFeed({ did, followees = null, blockedDids = [], localOutgoing, limit = 40, before = null, onError })` | `{ items, followingCount, hasMore }` (pass `follows.map(f => f.value.subject)`). `followingCount` is null when it can't say (no local follows and the follow list or block read failed: a failed read, never nobody); `hasMore` comes from the feed's own reads, so a short page still offers the next | `{ items: [], followingCount: followees.length, hasMore: false }` |
| `loadUserWeek({ did, from, viewerDid, blockedDids, localOutgoing, limit = WEEK_ROWS, onError })` | `{ items, partial }`: their public entries dated `from` or later, only the columns a week's figures read, none of the feed's enrichment; `partial` when `limit` (1000) rows came back | `{ items: [], partial: false }` |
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

The feeds read the AppView's `trackerapp_feed_entries` view (`sql/025`: a
public entry whose tracker is still public, so switching a tracker off your
profile takes its earlier entries off the feeds), newest first by
`(indexed_at, uri)`. Paging: each item carries `cursor`
(`feedCursor(row)`, `"<indexed_at>|<uri>"`); pass the last one as `before`
(a bare `indexed_at` still pages, strictly older); dedupe appended items by
`id`. `hooks/useFeed.js` offers an older page on the Following feed's
`hasMore` and on a full page elsewhere. Always pass `...ownBlockRead()` (the
store's blocks, and whether they are the whole of them). Following reads up
to `FOLLOW_CHUNK` (100) followed accounts at once; past that it reads each
part of 100 for keys only (`uri`, `indexed_at`), merges them, then reads the
page's own rows whole, `URI_CHUNK` (50) URIs a read.

### 3.3 `services/levelingService.js` (AV)

`loadLevel(did, { onError })` → `{ did, handle, xp, equippedBadge } | null`;
`loadLevels(dids)` → `Map`; `loadLeaderboard({ limit = 50, onError })` →
level rows by XP (xp > 0 only), dark `[]`. Join names with `getProfiles`.
Paging is client-side over the 50.

### 3.4 `services/discoveryService.js` (AV; **throws**)

`isDiscoveryConfigured()` = `!!supabase`.
`loadDiscoverTrackers({ kind = 'all', search = '', sort = 'popular' | 'recent', limit = 60 })`
→ `{ configured, items }`; **throws on a PostgREST error**, so catch it and show
an error state. Save one with `screens/friends/trackToo.js#trackThisToo(item)`
(OFF): it holds until `useOwnRecords()` is `known` (`TRACK_TOO_WAITS`), then
`copyTracker(item.kind, foreignCopy(item.record), { uri, did, handle }, {
visibility: getDefaultVisibility() })` (§2.4). Saved state is read from the
store (a copy's `value.source.uri`), never the component, or a re-mount lets
someone save twice. Also exported and
uncalled: `loadTrackerSavers(uri, limit = 12)` → `[{ did, handle, created_at }]`
(who copied a tracker, newest first; also **throws**). `search` matches `name`
only (`ilike`), not the description.

### 3.5 Notifications (`state/notificationStore.js` over `notificationService`)

`initNotifications(did)` (`app/effects/useBoot.js`), `refreshNotifications()`,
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
`fetchSupportInfo(oauthClient)` → `{ ok, supporter: { active, tier, source } | null,
stripeConfigured: bool | null }` (never throws; `ok: false` with both unknown
when it couldn't ask). The status can be `{ active: false, tier: null,
source: 'stripe' }` for an account that only opened checkout; the app reads
only `active` and `source`. `hooks/useSupportInfo.js` returns `{ supporter,
isSupporter, known, stripeConfigured, showStripe, patreonUrl, starting,
support, manage, retry }`, one reading shared by every component: `known`
once the backend answered for this account (`supporter: null` before that is
unknown, not "not a supporter"), and `support(plan)` opens checkout only
after an answered read says this account isn't paying (`checkoutGate`,
`beginCheckout`). Show Stripe when `stripeEnabled && stripeConfigured !==
false`; the support sheet (`screens/settings/SettingsRows.jsx`) reads the
status again as it opens and holds Monthly and Yearly until it is known
(`utils/youSettings.js#supportOfferState` → `'offer' | 'checking' |
'failed'`; "Your supporter status didn’t load." with Try again,
`SUPPORT_UNKNOWN_WORDS`). Stripe returns to
`/settings?support=success&session_id=…` or `?support=cancelled`; the
backend's form answers return to `?support=already` (checkout refused to an
account that already pays) or `?support=error&reason=unavailable|signed_out|not_found|failed&from=checkout|manage[&plan=…]`.
`hooks/useSupportReturn.js`, mounted by `screens/settings/Settings.jsx`,
toasts each (`supportReturnNote(params)`, with Try again where it can help:
checkout again through `beginCheckout`, or the portal), strips the params
and, after a success, reads your status again a few times
(`recheckSupportAfterCheckout`; the webhook can land after the first read).
`readSupporterSet(dids)` → `Set<did>` \| null (null: couldn't ask; the badge
beside names reads it through `hooks/useSupporters.js`;
`feedService.loadSupporterSet` is the lenient twin feed enrichment uses).

### 3.12 `services/connectionService.js`

Called through the store (§2.13); don't call it from a screen. Exports
`listForeignRecords(agent, did, collection, { maxPages = 40, stopBefore })` →
`{ records, capped, oldest }` (newest record key first, 100 a page, so at most
about 4,000 records; `stopBefore` (ms) stops once a page ends on a record
whose TID key is older; `capped` only when the cap stopped it with records it
needed left; `oldest` the last record read, `{ at, value }`),
`listRepoCollections`, `previewConnection`, `fetchSampleFields`.

### 3.13 `services/spaceService.js`

Called through `spaceStore` (§2.20), the store's `load()` and drain, and the
space hooks (`useSpaceField`, `useGroupsChallenges`, `useChallengeNotes`,
`useSpaceRecord`, `useActivityItem`); don't call it from a screen.

| Group | Calls |
|---|---|
| Support | `probeSupport(oauthClient, { force, did })` → `{ supported, reason, error? }`: the sign-in's gate first (`capabilityReason(caps)`: `'refused'`, `'env-off'`, `'not-granted'`, null for `scopeUnknown`), then one `listSpaces` of a type the grant covers (personal with `did` = you, else a group type; never unfiltered). `'pds'` (404, 501, MethodNotImplemented) is cached per DID for 24 h (`tracker-spaces-support-<did>`), `'scope'` for the session only, a yes for good; no answer is never cached. `resetSupportCache(did?)`, `looksUnsupported(err)`, `looksScopeMissing(err)` |
| Spaces | `listSpaces(agent, { spaceType, did? })` (required type, 20 pages of 100), `getSpace`, `createSpace(agent, spaceType, { skey, policy })`, `updateSpace`, `deleteSpace`, `clearMySpaceRecords(agent, space, did)` (`clearRecords`), `ensurePersonalSpace(agent, did)` (`SpaceAlreadyExists` is success), `createGroupSpace(agent, did, { skey })`, `writeSpaceDescriptor(agent, did, space, { name, description, rkey })` (the folder that names a group), `loadSpaceLabel(oauthClient, space, { group })` (the authority's named folder, else one of its challenges' names; throws on a failed read, so a miss is never cached) |
| Members (an app-made group) | `listMembers`, `putMember`, `removeMember` (owner only, `NotSpaceOwner` otherwise; never the owner), `loadGroupMembers(oauthClient, space, { me })` → `{ members: [{ did, joined: true \| false \| null, owner }], partial }` (the owner reads `listMembers`, anyone else the published `com.atproto.memberspace.member` records; `joined` from the writer list, null when it was cut, `writersTruncated`, or couldn't be read; a member who isn't the owner sees only `true`) |
| Your own records in a space | `putSpaceRecord`, `deleteSpaceRecord`, `listSpaceRecords(agent, space, did, collection)` (1000 a page, `SPACE_LIST_LIMIT`, until the cursor runs out; a page too big for the backend, a 413 or a `bodyless` 5xx, is asked again at half the size down to 100; a safety stop at 250 pages, `SPACE_LIST_MAX_PAGES`, or a repeated cursor marks the array `truncated`), `loadSpaceTrackers`, `loadSpaceEntriesByTracker`, `loadSpaceFolders` |
| One pass for the store | `loadSpaceBundle(agent, did, space)` → `{ space, trackers, entriesByTracker, folders, challenges, participations, failed, failedWhy, failedCode, truncated }`; never throws. `failed` names the collections whose read failed, `failedWhy` how sure (`spaceReadFailureKind(err)`: `'definite'` for a closing refusal or the alpha's SpaceNotFound, `'transient'` for anything else), `failedCode` the closed code a definite one named (`spaceReadClosedCode(err)`: a refusal's own, or the alpha's SpaceDeleted as `'deleted'`, AppNotAuthorized and InvalidClientAttestation as `'app-refused'`), `truncated` the collections listed only in part. A personal space reads no challenges or participants |
| Across members (BFF `/spaces/read`) | `readAcrossMembers(oauthClient, space, collections, { dids?, record? })` (`oauthClient.readSpace`, §1.1, with `partial` set whenever a failure is named or the read was cut; only this app's three types; tells `onSpaceRead(fn)` how it went, which `spaceStore` keeps as `refusedBySpace` and `spaceReads`), `readCutShort(out, did, collection)` (a `'truncated'` failure: reading again gets the same), `loadSpaceChallengeField(oauthClient, space, substrate)` → `{ participants, trackers, entriesByTracker, partial, truncated, writers }`: two reads, every member's participant records (shared by every board on the page that asks within 400 ms, the module's own `readParticipants`, not exported), then entries and that substrate's trackers only from the participants who count with their own tracker in the space (`dids`, up to `SPACE_READ_MAX_DIDS` 500, else everyone); an entry counts only on its own writer's tracker |
| Group hosts (BFF `/groups/host`) | `loadHostedGroups(oauthClient, { also, all })` → `{ rows, truncated, partial }` (getActorGroups when `all`, then getGroup for each, four at a time; `also` names groups to read even if the host doesn't list them), `loadHostedGroup(oauthClient, groupDid)`, `loadHostedRoster`, `addAppToGroup(oauthClient, groupDid)` (createSpace), `hostedPartFrom(view, { host, basic })` (the row's hosted part: the app's space found by its exact URI, `private` only while the host names who reads it and that isn't anyone) |
| Pure | `isOwnSpace(spaceUri, did)` |

### 3.14 Images (`utils/images.js`, NET)

`uploadEntryImages(oauthClient, [{ file, alt }])`, `uploadBlobImage(oauthClient, file)`,
`resolveImageUrl(did, img)` (async; PDS cached per DID), `imageCid(img)`,
`prepareImage(file)` (§2.9, with `keepsOriginal`, `pngHasMetadata` and
`gifWithoutMetadata`), `MAX_ENTRY_IMAGES`. Online and
signed in only; gate on `useSync().online` and `oauthClient.agent?.uploadBlob`.

### 3.15 Shapes services return

`FeedItem` (from `feedService`, also produced by `utils/feedItem.js#myFeedItems`
and the cold activity mapper `feedItemFromRecords`):

```js
{ id, uri /* entry at-uri = like and reply subject */, actorDid, actorHandle, actorName, actorAvatar,
  actorXp, actorFlair, actorSupporter, trackerUri, engagement /* null = everyone (the tracker sets none) */,
  substrate, inputMethod, fieldSchema, fields, name, icon, color, unit, scale, goal, rating /* the tracker's, from its record */, date, value,
  title, note, choice, startedAt, endedAt, images, createdAt, indexedAt,
  cursor /* "<indexed_at>|<uri>", the next page's `before` */,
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
`trackerapp_challenge_leaderboard` view (rebuilt in `sql/025` with one
participant row per challenge and DID and a `score` the read orders by,
leaders first) and the indexed challenge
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
| `utils/duration.js` | `formatDuration`, `formatDurationPadded` (`1h 06m`, §2.8), `formatClock`, `hoursMins` (`0:42`), `hoursSpaced` (the legacy goal voice), `hmsToSeconds` | nothing outside the file calls `hoursMins` or `hoursSpaced` |
| `utils/format.js` | `relativeTime`, `timeLabel`, `dayLabel`, `formatNum`, `formatCompact`, `formatReading(real, unit)`, `pluralize` | a tracker's reading is `utils/readings.js#trackerReading` |
| `utils/dates.js` | `dayKey`, `parseDayKey`, `dayName`, `weekdayName`, `isoWeek`, `weekWindow`, `shiftWeek`, `weekDays`, `dateToIso`, `isoToDate`, `plusDays`, `hhmm`, `shortDate`, `groupByDay` | local days, Monday weeks (D-18) |
| `utils/labels.js` | `LABELS`, `LABEL_IDS`, `labelOf`, `labelName` | screens go through `utils/trackerGlyph.js#colorIdOf` (§1.4); the UI applies `data-label="<id>"` and `tokens.css` maps it to the `--l-*` roles (architecture rule 3) |
| `utils/exportData.js` | `downloadFile`, `trackerCsv`, `exportTrackerCsv`, `exportTrackerJson`, `exportDocument(state)`, `exportAllJson(state)` | a game's rows are scored with `gameSessionTotal`; `exportDocument` covers every record kind, check-ins included |
| `utils/goals.js` | `deriveGoalStatus` | the one goal engine |
| `utils/metrics.js` | `habitStreak`, `forgivingStreak`, `successCount`, `loggedPeriodCount`, `periodData`, `periodProgress`, `lastNPeriods` (streak boxes), `lastNDays`, `heatmapDays`, `todayState`, `todayValueScaled`, `valuesByDate`, `recentValues`, `targetCurrentScaled`, `meanScaled`, `habitPeriod`, `habitTarget`, `habitRate`, `habitMultiPerDay`, `habitPerDayMax`, `PERIOD_LABEL`, `PERIOD_THIS`, `goalReached`, `allTimeMaxScaled`, `streakMilestone`, `STREAK_MILESTONES` (3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000), `entriesInScope` | Monday weeks; real clock (§4.4); no imports |
| `utils/analytics.js` | `localKey`, `parseDay`, `dailyItemCounts` (alias `dailyCountEntries`), `dailyDurationTotals`, `withinRange`, `series`, `fillDays`, `buckets`, `fillBuckets`, `bucketLabel`, `calendarCells`, `maxValue`, `distributionByChoice`, `durationByCategory`, `sessionsForDay` (→ `[{ rkey, startedAt, endedAt, seconds, category, note, entry }]`), `findSessionConflicts`, `fieldSeries`, `rollupSeries`, `parseRollupExpr`, `evalRollup`, game helpers (§2.11) | real numbers out, local-day buckets |
| `utils/leveling.js` | `XP`, `cumulativeXpForLevel`, `levelForXp`, `levelProgress`, `TITLES`, `titleForLevel`, `titleUnlockedBetween`, `schemesUnlockedBetween`, `nextSchemeUnlock`, `BADGES`, `BADGES_BY_ID`, `deriveStats`, `computeXp`, `levelingFromXp`, `deriveLeveling`, `cachedDeriveLeveling` (cached per tracker, what `useLeveling` calls) | XP weights and counting rules are a parity contract with `sql/025`'s `trackerapp_levels`: entries once per (tracker, day, `auto`) for every substrate; `auto`, `backfill` and a step's `done` only when exactly `true`; a date only when it is a real YYYY-MM-DD; follows and likes as distinct `value.subject`s (an object subject counts nothing); every public participant record; no self-referral; nothing in a space. Check-in records must not score (D-2); imports `constants/schemes.js` for the scheme unlocks |
| `utils/challenge.js` | `rankDescriptor`, `challengeLifecycle`, `LIFECYCLE_LABEL`, `challengeProgressFor`, `rankParticipants`, `TEMPLATE_KEYS`, `CHALLENGE_SUBSTRATES`, `templateFromTracker`, `templateFromDraft` (no caller), `buildTemplate`, `metricFor`, `goalAggregation`, `compatibleTrackers` | §2.14 |
| `utils/connection.js` | `hasConnection`, `getByPath`, `recordLocalDate`, `localDateOf`, `FILTER_OPS`, `matchesFilters`, `flattenPaths`, `deriveEntries`, `cleanConnection`, `summarizeEntries`, `summarizePreview`, `looksLikeNsid`, `previewWindowStart`, and for a read the page cap cut `datedByKey`, `partialReadFloor`, `startOfLocalDay`, `tidTime` (§2.13) | the form's rules are `utils/connectionForm.js` (P6.9): `KNOWN_SOURCES` (from `connection.js`, with `knownSource`, `usualDateField`, `countsRecords`, `unitFor`), `sourceOf`, `sourceChoices`, `typedError` and `hiddenWhy` (never this app's own or one-per-account records), `namePlaceholderFor`, `metricOptions`, `metricTitle`, `fieldChoices`, `dateChoices`, `editableConnection`, `chooseSource`, `chooseMetric`, the condition editors, `connectionBlocker`, `readyConnection`, `followUnit`, `withSource`, `withMetric`, `previewFacts`, `previewWords`, `last7Label`, and for a tracker's settings `connectOffer` (nothing logged yet, not a rating), `sourceLocked` (once it has counted), `definitionChanged`, `recountWords`, `checkinStopWords`, `summaryRows` (`scripts/check-connection.mjs`) |
| `utils/spaceUri.js` | `buildSpaceUri`, `buildSpaceRecordUri`, `isSpaceUri`, `parseSpaceUri`, `spaceOfUri`, `rkeyOfUri`, `groupKindOf` (`'own'`, `'hosted'` or null), `hostedSpaceUri(groupDid)` (the app's space in an Open Social group, skey `self`), `didToRecordKey`, `recordKeyToDid` (a published member record's key), `shortSpaceLabel`, `sameRepo` | parse space URIs only with this; `sameRepo` takes records or `{ space }` objects, never URIs; it holds the two group type NSIDs as literals |
| `utils/tid.js` | `generateTid`, `generateRkey`, `deterministicEntryRkey` (async), `deterministicRkey` (async) | `crypto.subtle`: HTTPS or localhost only. Over a LAN IP on http, number logging breaks, and so do follow, like, block and joining a challenge (their rkeys come from `deterministicRkey`) |
| `utils/guardrails.js` | `checkGuardrail`, `hasGuardrail` | the store enforces; the UI shows hints |
| `utils/engagement.js` | §2.15, plus `ENGAGEMENT_MODES`, `DEFAULT_ENGAGEMENT` (`'everyone'`), `needsViewerEdge`, `FOLLOWS_UNKNOWN`, `FOLLOW_WAITS`, `likeCountWithLocal` | |
| `utils/profile.js` | `effectiveProfile`, `DISPLAY_NAME_MAX`, `BIO_MAX` | |
| `utils/images.js` | §3.14 | NET |
| `utils/richtext.js` | `utf8Len`, `buildRichText`, `externalEmbed`, `clampPostText`, `POST_MAX_GRAPHEMES`, `postBudget`, `hostOf` | the composer's budget (300 graphemes less the mention line) |
| `utils/og.js` | `ogImageUrl(params)`, `shareUrl({ ref, to, ... })` | URL builders; the functions may not be deployed; `hue` is accepted from older links and ignored |
| `utils/appLink.js` | `appOrigin`, `buildAppLink` | |
| `utils/pace.js` | `daysBetween`, `targetPace`, `targetPaceForTracker`, `projectPace` | `targetPaceForTracker` needs a `reach` goal and `value.startDate`; only projects carry `startDate` and projects have no goal, so today it never returns a pace (use `targetPace` with explicit dates) |
| `utils/cricket.js` | §2.11, plus `CRICKET_TARGETS`, `faceValue`, `cricketDecided` | |
| `utils/emojiSearch.js` | `searchEmojis`, `suggestEmojis` | |
| `utils/feed.js` | `buildFeed(trackers, entriesByTracker)` → `[{ date, items }]` | excludes backfill but not unlisted |
| `utils/haptics.js` (`haptic(kind)`, `setHapticsEnabled`, `isHapticsSupported`), `utils/geom.js` (`prefersReducedMotion`; `haptics.js` imports it), `utils/device.js` (`isTouchDevice`, `isWakeLockSupported`), `utils/mobileAutofocus.js` (`initMobileAutofocusGuard`, `autoFocusedField(node, active)`, `opensKeyboard(el)`) | | haptics exist only where the Vibration API does (not iOS). The guard (`main.jsx`, touch devices only) blurs a field that arrives on the page already focused and would open the on-screen keyboard (a text input, a textarea, a contenteditable), so the keyboard opens only on a tap. It leaves alone a field a tap brought into being, which carries `data-tap-focus` or sits in a wrapper that does (AmountInput's typing field, the check-in's note sheet, the log sheet's journal field, New board and Rename, Find people's search, a condition Add a condition just made), and an input that opens no keyboard (radio, checkbox, button-like, range, colour, file, hidden) or a picker (time, date, datetime-local, month, week). The decision is pure over fake elements, asserted by check-shell |
| `utils/versionService.js` | `init`, `onUpdate`, `getVersionInfo`, `checkForUpdates`, `setBusy`, `hasPendingReload`, `reloadForUpdate`, `applyPendingReload` | busy flag: §5.5 |
| `utils/agentInstructions.js` | `loggableTrackers`, `spaceTrackersLeftOut`, `buildAgentInstructions`, `buildSkillFile` | excludes game, archived and connected trackers, and any in a space (the leak rule: an agent writes public entries) |
| `utils/didResolver.js`, `plcDirectoryService.js` (`getPlcDirectoryUrl`, `setPlcDirectoryUrl`, `buildPlcDirectoryUrl`, `fetchFromPlcDirectory`), `appViewService.js` (`getAppViewUrl`, `setAppViewUrl`, `buildXrpcUrl`, `getAppViewProxyHeader`) | §3.8 | `getAppViewProxyHeader()` is hardcoded to Bluesky; the two setters write `tracker-appview-url` / `tracker-plc-directory-url` and no screen calls them (no settings row exists) |
| `utils/landingSample.js`, `utils/landingModel.js` | `buildLandingWeek(now)`, `landingMoment(now)`, `LANDING_WEEK_DID`, `LANDING_TIME`; `landingModel(now)` (`LANDING_TILES`, `LANDING_CHALLENGE`) | `dayKey` comes from `dates.js` |
| `constants/kinds.js` | `SUBSTRATES` (`NUMBER` … `PROJECT`), `SUBSTRATE_ORDER` (six, game included), `SUBSTRATE_META`, `INPUT_METHODS`, `INPUT_METHOD_META`, `GOAL_TYPES`, `GOALS_FOR_INPUT`, `REACH_AGG_FOR_INPUT`, `PRESET_CATALOG`, `substrateOf`, `inputMethodOf`, `goalOf`, `hasActiveGoal`, `usesDayRkey`, `usesTidRkey`, `isConnectable`, `isChallengeEligible`, `canAttachImages`, `goalsForInput` | `PRESET_CATALOG` has no list-note preset (it is `utils/trackerDraft.js#NOTE_PRESET`); `isChallengeEligible` admits `game`, which the challenge lexicons don't (§2.14); `goalsForInput('project')` is `[]`, and an unknown pair is `['none']` |
| `constants/onboardingPresets.js` | `PERSONAS`, `ESSENTIALS`, `PRESETS`, `getPersona(id)`, `getPreset(id)`, `buildPresetFields(preset)` | `PERSONAS` and `PRESETS` feed `utils/firstRunIdeas.js`; `buildPresetFields` is superseded by `trackerDraft.js#draftFromPreset` and no longer called (§2.17) |
| `constants/app.js` | `APP_NAME` (`'[App name]'` until D-14), `APP_SHORT_NAME`, `APP_TAGLINE`, `APP_DESCRIPTION` | no imports, plain values: the manifest (`vite.config.js`), `index.html`'s title, description and `apple-mobile-web-app-title` (the `appWords` plugin fills `%APP_NAME%` and `%APP_DESCRIPTION%`), `api/og.js` and `api/share.js` import it; `app/Shell.jsx` passes it to the sidebar; screens read the name through `screens/auth/Brand.jsx`, and `screens/auth/authWords.js` (for `app/nav.js`) and `utils/shareText.js` re-export it. Naming the app is an edit here |
| `constants/spaces.js` | `SPACE_TYPES` (`personal`, `group`, `hostedGroup`), `GROUP_SPACE_TYPES`, `isGroupSpaceType`, `isAppSpaceType`, `PERSONAL_SKEY`, `HOSTED_SKEY`, `MEMBER_COLLECTION` (`com.atproto.memberspace.member`), `SPACE_COLLECTIONS`, `spaceAcceptsCollection`, `POLICY` (personalspace, memberspace with `publishMembers`), `REFUSAL_CODES`, `GONE_REFUSALS`, `CLOSED_SPACE_CODES`, `GROUP_HOST_DEFAULT` (`opensocial.fyi`), `SPACE_COPY` (`notEncrypted`, `alpha`, `ownGroupLead`, `hostedLead`, `hostedLookUp`, `hostedOpen`, `inviteSend`, `openUnknown`, …) | `SPACE_COLLECTIONS` must match the three space lexicons byte for byte (only the app-made group declares `…membership`) |
| `constants/gamePresets.js` | `GAME_TEMPLATES`, `toDraftRoundFields` | emits the legacy field-builder draft row (`dataset.js#newField` keeps that shape); New tracker and `settings/GameEditor.jsx` start from it |
| `constants/schemes.js`, `features.js`, `emojis.js` | | schemes are visually inert and nothing shows them: D-23 took the scheme rung off the invites ladder (`utils/referrals.js#OMITTED_REWARDS`), and `leveling.js#schemesUnlockedBetween` and `nextSchemeUnlock` have no caller; the ids stay for the `preferences.scheme` enum. (`uiStyles.js` was deleted at the swap: its one importer, the legacy `utils/theme.js`, is gone, and the `preferences.uiStyle` ids live on in the lexicon enum only; `PreferencesSync` drops the field, D-12.) |
| `config/pdsHosts.js` | `PDS_HOSTS [{ id, name, host, domain, region, recommended? }]` | Create an account |
| `services/trackerService.js` constants | `NS`, `TRACKER_COLLECTIONS`, `TRACKER_SUBSTRATES` (`TRACKER_KINDS` is a deprecated alias), `todayLocalDate(d = new Date())`, `buildAtUri`, `byEntryTime` | the loaders (`loadAllTrackers` over `loadTrackersOfKind`, `loadEntriesByTracker`, `loadFolders`, `loadChallenges`, `loadParticipations`, `loadFollows`, `loadLikes`, `loadBlocks`, `loadDashboards`, `loadDashboardWidgets`, the six singleton loaders (`loadPreferences`, `loadCheckins`, `loadRunningTimer`, `loadProgress`, `loadReferral`, `loadProfile`), `loadCheckinRecords` and `loadBskyProfileRecord`) are store-only; `byOccurrence` is the occurrence sort the store shares; `loadEntries` and the writers (`createTracker`, `updateTracker`, `deleteTracker`, `logNumber`, `appendEntry`, `deleteEntry`, `deleteEntryForDate`, `mutateProject`, `toggleMilestone`, `projectPercent`) are dead: nothing calls them (other importers take only the constants) |

### 4.2 Kept, with a known issue

| Module | Issue |
|---|---|
| `utils/shareText.js` | exports `APP_NAME` (re-exported from `constants/app.js`), `logPostText`, `logCardEmbed`, `accountabilityPost` (the store's auto-share), `challengeInviteText`, `challengeCardEmbed`, `challengeInvitePayload`, `referralInviteText`, `inviteCardEmbed`, `referralInvitePayload`, `widgetPostText`, `widgetCardEmbed`, `widgetSharePayload`, `reportSharePayload`, `checkinSummaryPayload`, `shareableTracker`, `shareableAnswer`, `fitPostLines`, `cleanMentions`, `recordSharePath`, `challengeSharePath`, `profileSharePath`, `inSpace`. `challengeInviteText` and `challengeCardEmbed` say "league"; spec says "challenge" |
| `utils/quicklog.js` | the store imports it; Mark is gone (§2.22) |
| `utils/shareBoard.js` | a board's link card ends on its own `TAGLINE` ("Track your habits and goals on the AT Protocol."), not `constants/app.js#APP_TAGLINE` |

### 4.3 Deleted at the swap

P2.11 deleted the legacy UI's modules after moving their logic out (§7; plan
session log, 2026-10-19): the timeline engine `utils/timeline.js`, the view
models (`homeView.js`, `soloView.js`, `soloBodyView.js`, `profileView.js`,
`leaguesView.js`, `insightsView.js`, `trackSettingsView.js`, `createView.js`,
`feedTimeline.js`), `sheetRoutes.js`, `utils/hand.js` and `utils/navConfig.js`
(D-12), `utils/navDirection.js`, `utils/theme.js` (now `app/theme.js`, §5.4),
`state/chromeStore.js`, `state/timelineStore.js`, `state/screenStore.js`,
`state/clockStore.js`, `hooks/useChrome.js` and `hooks/useClosePage.js` (the
back rule is in `app/nav.js`). `state/uiStore.js` is now only the composer
registry (`openBskyCompose`, `setBskyComposeHandler`, `pendingBskyCompose`),
and `state/router.js` holds the live `navigate` and location for code outside
components (`app/effects/RouterBridge.jsx` registers them).

If CLAUDE.md still says five substrates, or names
`trackerService.mutateProject` as the milestone chokepoint, this file is the
one that's right: there are six substrates (game), and the chokepoint is the
store's private `putProject` (§2.12).

### 4.4 Gotchas in the kept utils

- **Real clock leaks.** `deriveGoalStatus(t, entries, { now })` honours `now`
  throughout: `metrics.habitStreak`, `periodProgress` and `entriesInScope`,
  and `analytics.withinRange`, `fillDays`, `fillBuckets` and `calendarCells`
  take it. Still on the real clock: `metrics.forgivingStreak`,
  `lastNPeriods`, `lastNDays`, `heatmapDays`, `todayState`,
  `todayValueScaled`, and `format.relativeTime`, `dayLabel`. Fixture shots
  pin the browser clock (`--now`, §10.3).
- **Day keys.** Several implementations (`dates.dayKey` and `parseDayKey`,
  `checkin.dayKey`, `analytics.localKey`, `trackerService.todayLocalDate`,
  `connection.localDateOf`, plus private copies). All local time. Never
  `new Date('YYYY-MM-DD')` (that is UTC midnight); use `parseDay` or
  `parseDayKey`. Consolidating them into `utils/dates.js` is still open.
- **Deadlines.** The goal form writes a local-midnight ISO; `parseSpec` wrote
  UTC midnight. Local midnight is the rule.
- **Week boundary.** Monday weeks everywhere (D-18): `metrics`, a `count` per
  week check-in and the one-rest-day rule.

### 4.5 Screen models (pure, one area each)

Each screen reads its words and figures from a pure model under `src/utils/`
(no React, runs under plain Node, checked by a `scripts/check-*.mjs`), usually
through a hook of the same area.

| Area | Modules |
|---|---|
| Home, one tap | `homeModel.js` (through `hooks/useHomeModel.js`: `homeCheckins`, `todayTrackers`, `soFarToday`, `newWeekReadings`, `weekLedger` over `kept.js#ledgerRows`; `friendsToday` for `useHomeFriends`; `notedLedger`, `NOT_COUNTED` for a connection that isn't counting), `homeLetGo.js`, `oneTap.js`, `kept.js` (`ledgerRows`, `weekSummary`, `keptOnDate`, `sumPeriodOf`), `readings.js` (`trackerReading`) |
| The check-in, its summary, setup | `checkin.js`, `checkinFlow.js` (`hooks/useCheckinFlow.js`), `checkinFlowMerge.js`, `checkinSetup.js` (`hooks/useCheckinSetup.js`), `reminders.js` |
| A tracker's page, History, the log sheet | `trackerPage.js` (`heroModel`, `mainAction`, `missingState`, `askedIn`, `weekStats`, `monthModel`, `rowWords`, `goalRowWords`, `historyItems`, `foreignCopy`), `trackerPageLog.js` (`amountPlan`, `numberWrite`, `presetWrite`, `refusalFor`, `logKindOf`, `privacyFor`, `logDateFor`), `entryActions.js`; beside the screens, `screens/tracker/settings/connectionNote.js` (`connectionNoteWords`, `notedHero`, `notedTile`) and `previewReadings.js` (the settings preview's row and tile), `screens/log/logSeed.js` (`sheetDate`, `reseedFor`), `screens/shared/useEntryPrivacy.js` |
| New tracker and its settings | `trackerForm.js` (`createBlocker`, `settingsBlocker`, `stepForPath`, `keepRowIds`, `draftFromTracker`, `settingsPatch`), `trackerDraft.js` (`buildFields`, `draftFromPreset`, `NOTE_PRESET`), `trackerSettings.js` (`lockNote`, `goalEquals`, `goalPeriods`), `goalForm.js`, `goalText.js`, `connectionForm.js` |
| Trackers and boards | `boardGroups.js` (`checkinGroups`, `folderGroups`, `filterGroups`, the folder edits; `hooks/useTrackerGroups.js`), `boardTiles.js` (`rowReading`, `tileModel`, `boardWeek`), `trackers.js` (`matchesQuery`, `archivedTracks`, `isSpaceDescriptor`), `dashboard.js`, `charts.js` |
| The substrates | `journal.js` (list), `dataset.js`, `game.js` and `gameScorecard.js`, `project.js` and `projectSteps.js`, `timeTracking.js` and `timeEntry.js` (time) |
| Friends and profiles | `friendsFeed.js` (the cards; `followsNobody`, `spaceEngageWords`), `friendsOccurrences.js`, `friendsProfile.js`, `friendsGroups.js` (the strip and the featured card, `featuredFromDiscovery`, `stripGroups`, `groupTileWords`), `friendsBluesky.js`, `feedItem.js` (`myFeedItems`, `feedItemFromRecords`) |
| Groups, challenges, spaces | `groups.js` (`gapWords`, `challengeColor`, `challengeFields`, `rankedBoard`, `readingOf` (no figure for a reach with nothing logged), `boardNote`, `togetherWords`, `sortGroupRows`, `splitMembers`, `myRecordsIn`, `inviteMode`, `createNeedsNet`, `createNetWords`, `isClosedCode`, `profilesByDid`), `groupsNotes.js`, `challengeEdit.js`, `challengeView.js`, `challenge.js`, `spacesView.js` (the gate `spaceGate`; a group's words: `groupPrivacyLead`, `groupRefusedWords`, `groupRefusedPage`, `closedGroupWords`, `hostedStateWords`, `inviteeWords`, `openGroupWords`; lists: `groupsListState`, `groupsNoteLead`, `spacesGroupLine`, `groupListLine`; boards: `fieldPlaces`, `groupBoardRows`, `heardFromRows`, `partialBoardWords`, `partialMembersWords`, `partialChallengesWords`, `partialGroupPageWords`, `shownMemberCount`; a tracker in a space: `trackerVisibility`, `spaceRowWord`, `heldKind`, `heldRowWords`, `heldRowOf`, `closedLockOf`, `closedTrackerWords`, `CLOSED_STOP_WORDS`, `heldSpacesLine`; reads that couldn't be made: `remoteSpaceWhy`, `unreadSpaceWords`, `ownSpaceRecordState`, `activityFailWords`, `spaceReadReason`; New group: `newGroupProblem`, `afterFailedCreate`, `halfMadeWords`; `addAppRefusedWords`, `joinPrivacy`), `spacesCreate.js` (`runGroupSteps`, `groupMembersToAdd`) |
| You, settings, social | `youSettings.js` (`levelCardProps`, `badgeGallery`, `agentSpaceWords`, `supportOfferState`, `SUPPORT_UNKNOWN_WORDS`), `youNotifications.js`, `notifications.js`, `levelText.js`, `referrals.js`, `moderation.js` (`reportSubject`, `reportFailure`, `personWords`, `blockWords`), `shareCompose.js` (`payloadPlace`, `spaceRefusedToast`), `shareBoard.js`, `shareLog.js`, `shareTriggers.js` |
| First run, the landing | `firstRun.js`, `firstRunIdeas.js`, `firstRunProfile.js`, `onboarding.js` (`needsOnboarding`, `looksFirstRun`), `landingModel.js`, `landingSample.js` |
| Every screen's glyph and colour | `trackerGlyph.js` (§1.4, `scripts/check-glyphs.mjs`) |

---

## 5. Bootstrap, global effects, routes

### 5.1 Boot order

| Step | Where | What |
|---|---|---|
| 1 | `index.html` | `<html data-app="booting">`; the two `theme-color` metas (light and dark page colours, as `rgb()`); the favicon and apple-touch icon; the iOS metas (`black-translucent`, `viewport-fit=cover`); the title, description and `apple-mobile-web-app-title`, filled from `constants/app.js` by `vite.config.js`'s `appWords` plugin; the pre-paint script (a copy of `app/theme.js#PREPAINT_SCRIPT`, checked by `check-tokens.mjs`), which reads `ui-theme`, resolves System through `prefers-color-scheme` and sets `data-theme`, `color-scheme` and both metas before first paint. The type is self-hosted (`ui/fonts.css`) |
| 2 | `main.jsx` | `captureRefFromUrl()` first (before the router and before OAuth strips params) |
| 3 | `main.jsx` | `initTheme()` (the System listener), `initMobileAutofocusGuard()`, `versionService.init()` |
| 4 | `main.jsx` | `createBrowserRouter(routes)` over `app/routes.jsx`, under StrictMode: every `init*` stays idempotent (StrictMode double effects) |
| 5 | `app/AppRoot.jsx` | the app-wide effects (§5.3), then the gate (§5.2) |

Import-time side effects: `trackerStore` subscribes to `spaceStore` and
reloads when the set of spaces changes (`spaceKey`: whether spaces work,
`dataEpoch`, every space URI and whether this sign-in covers its type), and
drops a space's records once `cleared` names it; `syncStore` seeds `online` from
`navigator.onLine` and listens to the browser's `online` and `offline` events
itself, signed in or out (§5.7).

### 5.2 The gate

`app/gate.js#gatePhase({ auth, store, sync, onboardingOpen })`, written on
`<html data-app>` by `app/AppRoot.jsx` (the preview harness waits on it).
`AppRoot` itself reads no store (only the session, through `useBoot`), so a
write doesn't redraw it or the effects under it: its `GateRoot` follows the
tracker store and hands the memoised `Gate` only the phase, the boot chrome,
whether auth is ready and whether it is offline, and the reminders effect is
a leaf of its own (`AppReminders`).

- **booting**: the session is resolving; or signed in with the first load
  still in flight (no snapshot); or signed in, online, with a snapshot that
  looks like first run and no load back yet this session
  (`awaitingFirstLoad`, so Home doesn't paint and then get pulled into first
  run). The hold ends when any load comes back (`settledAt`), or at once
  offline or with the backend unreachable (`auth.offline`). Offline with no
  snapshot it says why nothing loads. `gate.js#bootChrome` says whether the
  loading screen sits in the shell: while the session resolves for a device
  that had one (`hadSession()`), and signed in once the store holds a
  preferences record with `onboardedAt` (the load publishes that record the
  moment its one read lands, before the rest, while there is no snapshot;
  `onboardedAt` means first run never opens); anyone else sees it bare, so
  no tabs show before first run. The loading screen itself is the page's
  own shape (`app/BootPlaces.jsx`, spec §10.5).
- **signed-out**: nobody is signed in; `gate.js#signedOutView(pathname)` says
  what the address draws: `'landing'` at `/`, `'create-account'` at
  `/create-account`, `'public'` for a public page (`nav.js#publicPageOf`,
  §5.6), which the gate draws as `<Outlet/>` so the route itself renders
  (its params, `RecordRoute` and the screen's error boundary as signed in)
  and `Shell` frames it in `PublicLayout` (§5.7), and `'sign-in'` at
  `/sign-in` and every other address (it returns to the address). The phase
  stays `signed-out` for all four, so `GATE_PHASES` is unchanged.
- **onboarding**: first run in FocusLayout, while
  `utils/onboarding.js#needsOnboarding(store, sync)` holds (an empty account a
  complete online load just confirmed) or a replay is open
  (`state/onboardingStore.js`).
- **ready**: the routes, inside Shell or FocusLayout (§5.6).

`app/effects/useBoot.js` calls `initTrackers`, `initNotifications` and
`initSpaces` once signed in with an agent and a DID (each idempotent per DID),
and reads notifications again on foreground. The effects are mounted above
the gate (§5.3), so toasts, the synced theme and the composer work in first
run too, and toasts and the theme signed out (where the overlays that need
an account don't open, §5.7). Sign-out resets the stores itself (§1.1), an offline
launch with a saved token is signed in offline (§1.1), and a lapsed session
keeps the queue and asks you to sign in (`needsSignIn`, `SignInPrompt`).

Two standing rules:

1. **OAuth params.** The router is created before `initialize()` strips
   the trip's params (`session`, `did`, `signin`, `error`:
   `oauth-client-backend.js#CALLBACK_PARAMS`), so `useLocation().search`
   still holds the token until the next navigation. Never copy
   `location.search` into a share link or a log.
2. **OAuth landing path.** The callback returns to the path sign-in started
   from. Signed in, `/sign-in` and `/create-account` redirect to `/`
   (`app/routes.jsx`), and deep paths keep working:
   `screens/auth/authWords.js#returnPathFor` keeps the deep link's query (less
   `ref`, `session`, `did`, `signin` and `error`), so a group page's `?group=`
   survives sign-in and first run. At `/sign-in` the page to return to is the
   router state `from` that sent it there (a public page's bar, the landing,
   Create an account); a reload keeps that state, a new tab doesn't.

A flow's address boots by `app/gate.js#flowBootShape`: `'flow'` (BootScreen
inside FocusLayout) once the session has resolved or `hadSession()`,
`'neutral'` (a plain page) before that, `null` offline or for any other
address. First run's lazy fallback is `<Lazy bootShape="first-run">`
(spec §10.5).

### 5.3 App-wide effects

`app/AppRoot.jsx` mounts these above the gate, so they run on every page,
signed out and during first run included; homes follow `architecture.md`
(`src/app/effects/`, one file each).

| Effect | Does |
|---|---|
| `app/effects/RouterBridge.jsx` | registers `navigate` and `location` in `state/router.js` for non-component code |
| `ScrollRestoration`, `app/useRouteFocus.js` | scroll: top on a push, restored on Back. Focus (`useRouteFocus`, in Shell, FocusLayout, PublicLayout, the sign-in frame and the landing): after a route change focus moves to the new screen's `<main id="main">` unless the screen put it inside itself; Back to a page puts it on the control that opened the page you are leaving, else on `<main>`; the first page of a visit is left alone (the skip link) |
| `app/effects/PreferencesSync.jsx` | applies `preferences` to the page, skipping repeats: theme (`app/theme.js#setTheme`), haptics (`setHapticsEnabled`) |
| `app/effects/Toaster.jsx` + `ui/Toast` | `role="status" aria-live="polite"` in a region named "Messages", a close button, one action button (it runs, then the toast goes), error tone with an icon and words; a toast that goes with focus in it puts focus on `<main>` (an open sheet keeps it). Its timer waits while focus or the pointer is in it (`toastStore.holdToast`); one with an action lives at least 8s (`ACTION_TTL`). Above the tab bar on a phone (above a page's own foot, `--tabbar-h`, and a sticky Save), bottom right on desktop, in the band right of a column marked `data-column="main"` (`--toast-band`, at least 280px); at the top while a sheet is open on a phone; on the check-in's page, under its bar on a phone and top right beside its column on desktop. A toast pushed with `{ dismissible: false }` (`effects/useStateToast.js`: `SignInPrompt`, `LoadErrorPrompt`) has no close button and stays; while one is up the Toaster publishes their height plus the region's gap on `<html>` as `--toast-hold`, which moves the check-in's page (its sync line, then the card) down on a phone, and elsewhere `--toast-room` (from the window's bottom edge to its top, and a 16px gap; on desktop only while it reaches over the main column), which the shell's and FocusLayout's end and scroll padding take and a phone foot grows by (`--toast-foot-room`); a control focused under it is scrolled clear (`app/useFocusClear.js`) (spec §10.5) |
| `app/OverlayHost.jsx` | draws the app-wide overlays (`app/overlays.js` kinds `compose`, `log`, `report`) and registers the composer hand-off with `state/uiStore.js`; a held one (asked for during a check-in, or over another overlay) opens at the first moment nothing holds it. An error boundary (`OverlayBoundary`) closes a sheet that fails to load (its chunk not cached, offline) or throws while drawing, with a toast ("That needs a connection the first time. Try again when you're back online." offline, else "Couldn't open that. Try again."), rather than taking the screen under it to the route's error page. Signed out (`useSignedOut`) all three kinds need an account (`NEEDS_ACCOUNT`): one asked for is never drawn and is closed at once (held ones are released first, then closed), so it holds nothing else back |
| `app/effects/LevelWatcher.jsx` | waits 1500 ms for the level to settle and adopts silently (`markLevelClaimed`) only after a complete load (`loadedAt`); a rise toasts `Level N · <title>` with "See it" → achievements, then `markLevelClaimed`; never lowers `claimedLevel` |
| `app/effects/GoalWatcher.jsx` | celebrates goal met, project 100%, toggle streak milestones, only on a real false-to-true change (first observation is silent); the pure diff is `utils/completions.js`; waits while celebrations are held |
| `app/effects/ReconcileTimerWatcher.jsx` | one toast per conflict key `trackerUri::startedAt` ("A timer was stopped on two devices", 8 s), action Resolve opens the tracker's page with `state.focus = 'reconcile'` (the "Stopped on two devices" card); held back while that page is open, which shows the card itself |
| `app/effects/Celebration.jsx` | `haptic('celebrate')` and a success toast (4 s), no overlay; a retracted completion takes its toast down |
| `app/effects/SignInPrompt.jsx` | a toast that stays while `needsSignIn` |
| `app/effects/LoadErrorPrompt.jsx` | a failed first load with nothing on the device: a toast that stays, with Try again (`refresh()`). It stands aside while a screen draws its own "didn't load" card (`state/loadErrorStore.js#useLoadErrorCard(shown)`), and that card is announced (`Empty live`). Cards built on `hooks/useLoadRetry` (Home, the check-in, its summary, the check-ins list and setup, the log sheet's picker, You's and Achievements' level card, Blocked accounts, Settings' Your data and Agent access) and `screens/shared/MissingRecord#TryAgainButton` show Try again busy while the store's `retrying` |
| `app/effects/useBoot.js` | the init calls (§5.2); notifications again on foreground, at most once a minute |
| `useForegroundResync()` | §1.3 |
| `hooks/useReminders.js#useAppReminders()` | keeps check-in reminders in step on every page and routes a pressed one in the app (P6.3) |
| `app/keyboard.js#installKeyboard` | the keyboard shortcuts (spec §8), switchable off on this device (`checkinDevice.setKeyboardShortcuts`, D-17). Screens and layouts register their own keys (`useShortcuts`): `N` and `/` are the app shell's, so signed out, in `PublicLayout`, no key opens anything that writes |
| `hooks/useAppUpdater({ firstRun, busy })` | `setBusy` while auth initialises, on a flow path, in first run or while an overlay holds a draft; `applyPendingReload()` on a path change (§5.5) |

Drawn by the shell rather than mounted at the root:

| Piece | Does |
|---|---|
| `app/RunningClock.jsx` (in Shell) | the running-clock strip: elapsed ticking, the category, Stop (`stopClockWithToast`), the name opens the tracker; a space clock says "Only on this device". It publishes its measured height on `<html>` while it shows (`--clock-h` at the bottom, which the page's end padding, the shell's scroll padding, toasts and sticky Saves add; `--sticky-top` when sticky on desktop), and scrolls a control that takes keyboard focus behind it clear (`useFocusClear`, below). Not drawn signed out (`PublicLayout` has none) |
| `app/useFocusClear.js` (`useFocusClear(boxes, on)`, `inFixed(el)`; in RunningClock and the Toaster) | while `on`, a control that takes keyboard focus (`:focus-visible`) under one of `boxes()` (the clock strip; the toasts that stay) is scrolled clear of it with a 24px gap, whatever scroll padding its page set (WCAG 2.4.11). A box in the top half of the window leaves the control below it, one in the bottom half above it; a control inside something fixed or sticky (the tab bar, a sticky foot, a sheet) is left alone (`inFixed`) |
| `app/SyncStatus.jsx` over `app/syncWords.js` | "Offline" / "Offline · 3 changes to sync", "Can’t reach the server" (`useAuth().offline`; with the same count), "Syncing" / "Syncing 3 changes", "3 changes to sync", nothing when synced; online with nothing else to say, the held private changes by why (`syncStore#heldWords(held, heldWhy)`, §1.3), never cut short (they wrap, in a rounded box on a phone); under the account in the sidebar; on a phone its own line under a tab page's title, on a sub-page or a tracker's or challenge's hero at the right of the back row while it fits beside the back link, else on a line under it (`app/Screen.jsx#BackWithSync`), and under a flow's bar at both sizes. Those in-page placements draw offline and unreachable at once and the online words only once `waited`, so a write that lands never moves the page (spec §10.5). Signed out it draws nothing, wherever a screen places it: its words are about your changes |
| the notifications badge | `unreadCount` on the You tab (Shell; `ui/shell/navIcons.jsx#badgeText` caps it at `99+`; the link's name adds ", 5 new notifications", read with a space before the comma: spec §10.25), and on the Notifications row in settings |
| `hooks/useSupportReturn.js` | the Stripe return, mounted by `screens/settings/Settings.jsx` (§3.11) |

### 5.4 Theme (D-5)

Built in P2.8 to P2.11 and finished by P7.2:

1. **`index.html`**: the pre-paint script (§5.1) resolves the cached choice
   and sets `data-theme`, `color-scheme` and both
   `<meta name="theme-color" media="(prefers-color-scheme: …)">` tags to the
   page colour (`rgb(255, 255, 255)` light, `rgb(19, 18, 24)` dark: `--page`
   in `ui/tokens.css`); no inline background.
2. **`app/theme.js`**: `THEME_KEY` `'ui-theme'`, `THEME_CHOICES`,
   `PAGE_COLORS`, `resolveTheme(choice)`, `setTheme(choice, { persist })`
   (applies, caches, updates the metas), `initTheme()` (a `matchMedia`
   listener while the choice is System), `onThemeChange(fn)`,
   `getThemeChoice()`, `getResolvedTheme()`, `setChromeColor(token)` (points
   the browser chrome at another page token: FocusLayout's check-in page),
   and
   `PREPAINT_SCRIPT`, which `index.html` copies verbatim
   (`scripts/design/check-tokens.mjs` fails if they drift).
3. **`PreferencesSync`** maps `preferences.theme` (`system`, `light`, `dark`,
   absent = system) to `setTheme`; Settings' Theme row
   (`hooks/useSettingsTheme.js`) writes `savePreferences({ theme })` and calls
   `setTheme`.
4. **The manifest** (`vite.config.js`): one `theme_color` and
   `background_color`, the check-in ink `#17161D` (`--checkin`), so the splash
   on a dark device isn't a white glare; once the page loads, the two metas
   and `app/theme.js` paint the status bar per theme. Every icon is the
   Concept D mark (P7.2): the raster ones (`public/pwa-192.png`,
   `pwa-512.png`, `pwa-maskable-512.png`, `apple-touch-icon.png` and the
   notification badge `pwa-badge-96.png`) are rendered from
   `scripts/icons/*.svg` by `scripts/icons/render-icons.mjs`; the favicon is
   `public/favicon.svg` itself, the mark drawn to read at 16px.
5. **`ui/tokens.css`**: light on `:root`, dark on `:root[data-theme="dark"]`
   (architecture). Components never branch on the theme.
6. **Harness**: `shoot.mjs --theme light|dark|system|both|all` (with `--os`
   for System), the theme in the file name (§10.3; `scripts/preview/README.md`).
7. **Lexicon**: the `preferences.theme` description says `system` follows the
   device (§9.4).

The legacy root attributes (`data-theme-mode`, `data-hand`, `data-nav`,
`data-clock`, `html.focus-mode`, `data-color-scheme`, `data-ui-style`) went
with the legacy CSS.

### 5.5 PWA and updates

- `navigateFallback: '/index.html'` with
  `navigateFallbackDenylist: [/^\/s(?:[?#]|$)/, /^\/api\//]`: the share route
  and the API are server responses, so an installed PWA never answers
  `/s?…&to=…` from the cache (which would lose `to`).
- The fonts are self-hosted (`ui/fonts.css`, `@fontsource`): the `.woff2`
  files are build assets in the precache, so the type works offline with no
  runtime caching.
- `public/sw-push.js` (the reminders' push and notificationclick handlers) is
  imported by the generated worker (`importScripts`).
- `versionService` reloads on a new worker unless busy. Busy
  (`hooks/useAppUpdater.js`): auth not ready, a flow path
  (`utils/permalinks.js#isFlowPath`: New tracker, a check-in and its summary,
  check-in setup, `/profile/edit`, New challenge, New group, a record's
  `/edit`), first run, or an overlay holding a draft (`app/overlays.js#overlaysBusy`).
- `define` constants `__APP_VERSION__`, `__COMMIT_SHORT__`,
  `__BUILD_TIMESTAMP__` feed `getVersionInfo()` (Settings → About).

### 5.6 Routes and public URLs

Routes (`app/routes.jsx`, every screen lazy through `app/screens.jsx`; spec §6):

| Path | Screen | Layout |
|---|---|---|
| `/` | Home | Shell |
| `/check-ins`, `/check-ins/:id` | check-in list and setup | Shell |
| `/check-in/:id`, `/check-in/:id/done` | the check-in and its summary | FocusLayout |
| `/trackers`, `/trackers/board` | Trackers list and board (a board by `?board=<rkey>`) | Shell |
| `/trackers/new/*` | New tracker (`/details`, `/goal`, `/who`, `/all`) | FocusLayout |
| `/friends` | Friends | Shell |
| `/friends/groups` | Groups and challenges (a group's page is `?group=`) | Shell |
| `/friends/groups/new`, `/friends/groups/new-group` | New challenge, New group | FocusLayout |
| `/challenge/:did/:rkey` | a challenge | Shell |
| `/activity/:did/:rkey` | one logged entry with its thread | Shell |
| `/profile` | You | Shell |
| `/profile/edit` | Edit profile | Shell |
| `/profile/:actor`, `/profile/:actor/:tab` | someone's profile (`:actor` is a DID or a handle; tabs in `utils/friendsProfile.js#PROFILE_TABS`, with `followers` and `following`) | Shell |
| `/profile/:actor/:nsid/:rkey/*` and `/space/:authority/:type/:skey/:did/:nsid/:rkey/*` | `app/RecordRoute.jsx` by `app/nav.js#recordTarget`: a tracker's page (`/history` its history, `/log` the page with the log sheet open, `/edit[/:section]` its settings), a challenge, an entry (the activity page), a folder (no screen, D-13: Trackers grouped by folder), else not found; someone else's tracker read-only through `getRecordFromPds` | Shell |
| `/settings`, `/settings/blocked`, `/settings/spaces`, `/settings/invites` | Settings and its pages | Shell |
| `/notifications`, `/achievements`, `/leaderboard` | the pages under You | Shell |
| `/sign-in`, `/create-account` | signed in, redirect to `/` (OAuth lands on the address sign-in started from) | |
| anything else | NotFound | Shell |

Signed out, `app/nav.js#publicPageOf(pathname)` names the screen a visitor
reads at an address, read only in `PublicLayout` (§5.7), or null: the gate
then draws its own page there (§5.2). It mirrors the table above and
`recordTarget`, and `scripts/check-shell.mjs` holds it to a table of cases.

| Address signed out | `publicPageOf` |
|---|---|
| `/profile/:actor` (a DID, encoded or not, or a handle, `@` optional; not `edit` in any case or escape, `/profile/%45dit` included) | `'profile'` |
| `/profile/:actor/:tab` for a tab `utils/friendsProfile.js#profileTab` knows (its three views, `followers`, `following`, the older `activity`, `checkins`, `people`; any case) | `'profile'` |
| a tracker's permalink, plain or `/history` | `'tracker'` |
| `/challenge/:did/:rkey`, a challenge's permalink | `'challenge'` |
| `/activity/:did/:rkey`, an entry's permalink | `'activity'` |
| `/profile`, `/profile/edit`, a tracker's `/log` (it opens the log sheet) and `/edit[/:section]`, a folder, the `/space/…` form (a space read needs a session), any other lexicon, an unknown tab or suffix, an empty segment inside the path (`/profile//x`, `//profile/x`), a malformed escape in any segment, every other route | null (the sign-in, at that address) |

A trailing slash, the query and the hash don't change the answer.

Each layout's routes sit under a pathless `errorElement`
(`app/RouteError.jsx`), so a broken screen shows an error inside its layout.

`app/RecordRoute.jsx` hands every record screen `uri`, `uriStatus` and
`retryUri` (`useRecordUriState`, §1.3): a challenge or an activity whose
handle is missing, offline or failed renders
`screens/friends/UnresolvedLink.jsx`; a tracker and its settings read the
same state themselves.

Legacy paths (`app/routes.jsx#REDIRECTS`) and the other public addresses:

| Path | Why it matters | What happens |
|---|---|---|
| `/feed`, `/feed/*` | was a tab | redirect `/friends` |
| `/challenges`, `/challenges/*` | `to=` target in published `/s` links | redirect `/friends/groups`; `/challenges/new` → `/friends/groups/new` |
| `/insights`, `/insights/*` | `to=` target in published `/s` links | redirect `/trackers/board` (D-4) |
| `/folder/*` | in-app | redirect `/trackers` |
| `/log`, `/log/*`, `/quick-log`, `/quick-log/*`, `/record` | in-app, no public links | redirect `/` |
| `/compose`, `/moderate`, `/report`, `/timer/reconcile`, `/settings/spaces/members`, `/settings/groups/new` | legacy hint-only pages | not found: compose and report are overlays (`app/overlays.js`), the double stop is a card on the tracker's page, members are managed on the group's page, New group is `/friends/groups/new-group` |
| `/settings` | Stripe success, cancel and portal return URL | Settings, which handles `?support=` (§3.11) |
| `/achievements` | the level-up toast's target | Achievements |
| `/s?kind&title&subtitle&value&unit&handle&ref&to` | Vercel rewrite to `api/share.js`: OG meta, then a redirect to `to` with `?ref=` (an off-site `to` lands on `/`; `session`, `did`, `signin` and `error` are dropped from it, so a share link never carries a session); the page follows the device's theme for the moment before the redirect | kept; the SW never answers it (§5.5) |
| `/api/og?…` | the OG card PNG, also the Bluesky thumb: Concept D's light page (white ground, ink type, Gabarito for the title and figure, the brand mark; no tracker colour, no gradients; `docs/OG.md`) | kept; `hue` from older links is ignored |
| any path `?ref=` | `captureRefFromUrl` | kept |
| any path `?signin=…&session=&did=` or `?error=` | OAuth callback: the session is taken only with a `signin` nonce this browser started (§5.7); the params come off the address either way | kept |

Storage keys (localStorage unless named): `tracker-had-session`,
`tracker-backend-did`, `tracker-backend-session-<did>`,
`tracker-backend-signin` (the sign-ins this browser started, their nonces;
sessionStorage when localStorage refuses, §5.7),
`tracker-backend-profile-<did>` (the last confirmed profile and capabilities,
for an offline launch), `tracker-pending-ref`, `ui-theme` (the theme cache),
`tracker-cache-v2-<did>` (snapshot), `tracker-orphans-v1-<did>` (trackers
deleted while the snapshot was cut, §2.1), `tracker-notif-seen-<did>`,
`tracker-spaces-<did>` (the spaces cache, §2.20), `tracker-spaces-support-<did>`
(a "no" from the spaces probe, 24 h; the old browser-wide
`tracker-spaces-support` is removed on reset), `tracker-hosted-lookup-<did>`
(Look them up on this device), `tracker-share-<did>`,
`tracker-share-pending-<did>` (auto-posts waiting, §2.19),
`tracker-appview-url`, `tracker-plc-directory-url`, `tracker-last-clock`, the
device check-in keys (`tracker-checkin-device-<did>`,
`tracker-checkin-later-<did>`, `tracker-home-letgo-<did>`,
`tracker-keyboard-shortcuts`, §2.7), `tracker-push-config` and
`tracker-push-sent-<did>` (`services/pushService.js`), `tracker-friends-scope`
(Friends' last scope), `tracker-challenges-read-<did>`
(`hooks/useChallengeRecord.js`) and `tracker-challenge-notes-<did>`
(`hooks/useChallengeNotes.js`); sessionStorage `screen-error-reload` (the
route error page's one reload per path for a stale chunk, `app/RouteError.jsx`)
and `report-draft:<type>:<subject>` (an unsent report kept across a sign-in,
`utils/moderation.js#reportDraftKey`); IndexedDB `tracker-outbox-v2`/`ops`
(in memory when it won't open); the Web Locks `tracker-outbox-<did>` (one
drain at a time) and `tracker-share-<did>` (one tab sends the waiting
posts). The legacy
UI's keys (`tracker-color-mode`, `tracker-color-scheme`, `tracker-ui-style`,
`tracker-hand`, `tracker-tl-zoom`, `tracker-feed-view`,
`trackerapp:keepAwake`) are read nowhere now.

### 5.7 Signed out: the public pages (P6.19, D-22)

A visitor who isn't signed in opens a shared link to a profile, a tracker, a
challenge or a check-in (§5.6) and reads it read only, from the owner's PDS
and the public AppView: the same reads a signed-in viewer makes, with no
viewer DID. What makes it work:

- **The flag.** `useSignedOut()` (`hooks/useSignedOut.js`, §1.3). Every public screen, and the
  pieces it draws, reads it, or `useAuth().session?.did` where a viewer DID
  is already threaded: with no viewer `utils/friendsFeed.js#cardGate`,
  `hooks/useThread.js`, `utils/engagement.js#canEngage`,
  `screens/moderation/items.jsx#reportItem` and `FeedThread`'s reply menu
  refuse on their own.
- **The frame.** `app/Shell.jsx` is a thin wrapper: once the session has
  resolved with nobody signed in (and not `booting`) it draws
  `app/PublicLayout.jsx`, else `AppShell` (the app's chrome), so each layout
  keeps its hooks in order. `PublicLayout` (`data-shell="public"`): the skip
  link, `useRouteFocus()`, `useHeadingTitle()`, the outlet, and
  `app/PublicBar.jsx` drawn twice, `place="top"` (desktop: a `<header>`, the
  brand as a link to `/` carrying `from`, the pair at `md`) and
  `place="foot"` (phone: a `<nav
  aria-label="Sign in or create an account">`, the landing's sticky foot, the
  pair at `lg`), CSS showing the one for the width (the other is
  `display: none`). The pair are links to `/create-account` and `/sign-in`
  with location state `from: returnPathFor(pathname + search)`, which both
  pages hand to `login(…, { redirectPath })`; never `login()` from the bar.
  Under 1000px the layout sets `--tabbar-h` and `scroll-padding-bottom` to
  the foot's height (98px plus half the bottom inset; 162px below 360px,
  where the pair stacks), so toasts and a focused control clear it. No
  Sidebar, TabBar, RunningClock, SyncStatus, account or shortcuts.
- **Back.** `app/nav.js#usePublicBack(parent)` gives the props for
  `PageHeader`'s or `SolidHero`'s `back` or a BackLink (`{ label, href,
  linkAs, onClick?, state?, plain?, link? }`), or null. `parent` is
  `{ href, label }` (a tracker's or a check-in's owner,
  `{ href: profilePath(did), label: 'Profile' }`) or null for the root of a
  shared link (a profile, a challenge, a link whose handle no account has).
  Pushed, it pops ("Back", `plain`, with no parent); cold with a parent, the
  parent replaces the page; cold without one, on a phone `{ label: 'What is
  [App name]?', link: true, href: '/', state: { from } }` (`ui/BackLink`'s
  text link), on desktop null. A hook: screens call it every render and use
  it while `useSignedOut()`.
- **`isPushed(location)` and `FIRST_OF_VISIT`** (`app/nav.js`). `isPushed` is
  true when the key isn't `'default'` and `state.firstOfVisit` isn't set;
  `canGoBack`, `goBack`, `useGoBack`, `usePublicBack`,
  `hooks/useYouBack.js#backParent`, `screens/tracker/Tracker.jsx`,
  `screens/challenge/Challenge.jsx`, `screens/profile/Profile.jsx#TabLink`
  and the three flows (`NewTracker`, `NewGroup`, `NewChallenge`) ask it.
  `FIRST_OF_VISIT` (`{ firstOfVisit: true }`) is the state a cold Back's
  replace carries, signed in too, so the parent it puts in place is still the
  visit's first page and its own Back follows the same rule rather than
  popping out of the app. Signed out a profile's tab press replaces the
  address too, carrying it when the page wasn't pushed
  (`screens/profile/Profile.jsx#TabLink`). No such replace lands on a flow.
  `keepVisit(location, state)` is the state for any replace that puts
  another page in place of this one: FIRST_OF_VISIT when this is the visit's
  first page, else the state as it was (and the same object when there is
  nothing to merge, so a `<Navigate replace state>` is stable). It rides a
  tracker's `/log` redirect (`Tracker.jsx`), New tracker's step replaces and
  redirects and its Create (`NewTracker.jsx`), Duplicate in a tracker's More
  (`MoreSection.jsx`), New group's and Start something together's way out
  when opened cold and the group or challenge they land on (`NewGroup.jsx`,
  `NewChallenge.jsx`), a group's delete (`GroupPage.jsx`), a challenge's
  delete, leave and join flag (`Challenge.jsx`), the check-in to its summary
  and back (`Checkin.jsx`, `CheckinDone.jsx`), and first run's finish
  (`FirstRun.jsx`).
- **The tab's name.** `PublicLayout`'s `useHeadingTitle()` follows the h1
  until the page names itself: each public page signed out calls
  `hooks/useDocumentTitle` with "<h1> · [App name]" (spec §6), which wins;
  `APP_NAME` comes from `constants/app.js` (re-exported by
  `screens/auth/authWords.js`, which `nav.js` can import in plain Node, and
  by `screens/auth/Brand.jsx`). Signed in the same pages pass null, and the
  shell's `useHeadingTitle()` names the tab from their h1 (§1.3).
- **Nothing writes.** The pages draw no control that writes (the "Signed
  out" rows in §6). Behind them:
  - `state/trackerStore.js#noAccount()` (no DID bound: `initTrackers` never
    ran) guards every mutation a page could reach, 49 in all, each before
    its optimistic `set()` and returning what its callers already take for a
    refusal (`{ ok: false }`, `null`, `[]` or nothing): follows, likes and
    blocks and their undos, `postComment`, joining and leaving a challenge,
    creating (and so copying), updating and deleting trackers, challenges,
    folders, dashboards and widgets, every log path, starting and restoring
    the clock, games, milestones, restoring an entry, setting an entry's
    visibility, and `seedOnboarding`. Without it `enqueue` would drop the op (no DID) and the
    page would show a write that never happened. `check-shell` calls each
    one with no account: no state change, no outbox op, no toast.
  - `state/syncStore.js` listens to the browser's `online` and `offline`
    events itself from load, so `useSync().online` is live signed out
    (before, only `initTrackers` attached the listeners); the tracker
    store's own `online` listener only resyncs, and only with an agent and a
    DID.
  - `SyncStatus` and `FollowButton` draw nothing, `OverlayHost` refuses
    `compose`, `log` and `report` (§5.3), `screens/profile/PublicTiles.jsx#PublicTile` has no
    action, and `reportItem` returns null with no viewer.
  - `cardGate` and `useThread` answer `{ allowed: false, reason: '' }` with
    no viewer (no Like, no reply field, no line about who may respond), and
    `toggleLike` and `reply` return before anything; `canEngage` with no
    viewer is false whatever the mode (it used to let anyone respond on an
    open tracker).
  - Space reads never start: `hooks/useSpaceRecord` is `unavailable` with
    reason `'signedout'` at once (`utils/spacesView.js#remoteSpaceWhy`),
    `hooks/useChallengeRecord` returns `members: true` for a challenge in a
    space without reading it, and `hooks/useChallengeNotes` reads a group's
    notes only with a DID (and `post` refuses). The `/space/…` form isn't a
    public address, so these are guards.
  - No public screen and no part of `PublicLayout` registers a shortcut.
- **The sign-in trip** (`oauth-client-backend.js`). `signIn()` keeps a
  one-time nonce (128 random bits; `tracker-backend-signin` holds the last
  five started, in localStorage, else this tab's sessionStorage) and puts it
  on the return address as `?signin=<nonce>`; the backend keeps that
  address's query and adds `session` and `did`. `initialize()` reads the
  trip's params (`readCallbackQuery`) and takes the session only when
  `signin` names a sign-in this browser started within `SIGN_IN_WINDOW_MS`
  (15 minutes), spending it (`claimPendingSignIn`); otherwise it takes
  nothing and keeps any saved session. Either way `session`, `did`, `signin`
  and `error` (`CALLBACK_PARAMS`) come off the address. So a link carrying
  someone's `?session=&did=` signs nobody in. `api/share.js` drops the same
  four from `/s`'s `to`, and `returnPathFor` drops them (and `ref`) from a
  return path.
- **Booting** is unchanged: while the session resolves `useSignedOut()` is
  false, so a device with `hadSession()` gets the app's chrome around a
  loading screen before the public page (spec §10.24).
- **The error pages** (`app/RouteError.jsx`) say "Your changes are kept"
  only when signed in, or while the session resolves on a device that had
  one.

---

## 6. Feature inventory by place

Every user-facing capability, where it lives and what it calls, so nothing is
dropped silently. Anything marked **gap** has no home in the spec or the code
yet. The headings name the plan items that built each place.

Four places are also public pages signed out (P6.19, D-22; §5.7): someone's
profile (§6.10), a tracker (§6.6), a challenge (§6.11) and a check-in
(§6.9), each read only under the public bar (§6.14). Their "Signed out" rows
say what each keeps and drops; every call they make is one a signed-in
viewer makes too, with no viewer DID.

### 6.1 Home (P3.1 to P3.3)

| Capability | Calls | Mode |
|---|---|---|
| Hero: the next check-in, "N to go", the queue as chips, Start | `hooks/useHomeModel.js` over `utils/homeModel.js#homeCheckins` (`utils/checkin.js` over `state.checkins`, `checkinRecords`, this device's times, Later and Let go); a reminder is promised only when `useRemindersLive` | OFF |
| Streak link | `utils/checkin.js#streak` | OFF |
| Several check-ins: soonest in the hero, the rest as rows | same | OFF |
| So far today, still to come | `homeModel.soFarToday`, the queue minus answered | OFF |
| No check-ins or nothing due: today's trackers, each logged in one tap | `homeModel.todayTrackers`, `hooks/useOneTap.js` (§2.2) | OFF |
| A tracker in a space on today's list: where it is in its row ("your private space", "private group", "open to anyone": `homeModel` over `spacesView#spaceRowWord`, with `spaceStore#groupRowFor`); one note over the rows (`homeModel#spaceSentence`, given each tracker's group kind: "Resting pulse is in your private space.", "Crew km is in a private group.", "Cycling is in a group." for an Open Social group, "… are in groups." for several with an Open Social group among them, "… are in your private space or a group." with your own, then `SPACE_COPY.notEncrypted`; a tracker in a group opened to anyone is left out of it); one whose group is closed to you has no one-tap action and says why (`spacesView#closedLockOf`, `heldRowOf`) | `screens/home/HomeToday.jsx` | OFF |
| A new week's readings | `homeModel.newWeekReadings` | OFF |
| Next morning: last night's check-in open until noon (D1b), or Let it go | `utils/checkin.js#catchUpFor`, `utils/homeLetGo.js`, `checkinDevice.setLetGo` | OFF |
| Week ledger (desktop): one row per tracker grouped by check-in, days across, This week column; a connected tracker that isn't counting has unmarked days and "Not counted" in its week column | `homeModel.weekLedger` over `kept.js#ledgerRows`, `weekSummary`; `dates.weekWindow`; `homeModel#notedLedger` over `state.connectionNotes` | OFF |
| Friends rail (desktop) | `hooks/useHomeFriends.js` (`useFeed('following')`, `homeModel.friendsToday`) | AV |
| Challenge rail (desktop): the board's top three and the gap ("4.4 km to 2nd.", "Level with 1st"), public or a group's; a board read in part gives only your own figure, never a place (`groups.js#rankedBoard`); a reach with nothing logged in its window shows no figure (`readingOf`); a group's note leads with its kind's line (a group host's: `spacesView#hostedStandingsLead`; an app-made group's: "Only the group’s members can see these standings."; your own space, which only a sign-in that opens every space reads a challenge in: "These standings are in your private space.", headed "Private challenge" rather than "Group challenge") | `screens/home/HomeChallenge.jsx`: `useJoinedChallenge`, `useChallengeBoard`, `challengeSelfProgress`, `homeModel.rankLine` (over `groups.js#gapWords`), `spaceStore#groupRowFor` | OFF, AV, NET |
| Space press to start (`Space` key) | `app/keyboard.js` | |

### 6.2 The check-in (P3.4 to P3.7)

| Capability | Calls | Mode |
|---|---|---|
| Start or resume an occurrence | `hooks/useCheckinFlow.js` over `utils/checkinFlow.js`: `startOccurrence` | OFF |
| Card question | `tracker.value.prompt`, else a question worded from the name | |
| Rating card (5 buttons, tap logs and moves on) | `logNumber(t, toStored(n, scale))`, `answerOccurrence` | OFF |
| Amount card (drag or type, quick picks, the goal-reaching pick, "Log 5.9 km") | `logNumber` or `editDay`: the day's total (sum-goal rule, §2.2); `deriveGoalStatus` for "reaches 20"; `checkinFlow.js#amountPicks`, `amountStart` | OFF |
| Workout card ("Same as Thursday?", Log the same again, Change it first) | the last session from `entriesFor(uri)`; `addRow`; `dataset.js#rowToDraft`, `rowLine`, `missingRequired` (`screens/checkin/WorkoutForm.jsx`) | OFF |
| Yes/no, count, note, clock cards (spec §10.3) | `logNumber(t, 1 \| 0)` (D-21); `stepCounter`; `addListEntry`; `startClock`/`stopClock`, and `restoreClock` to undo a clock it stopped | OFF |
| Real no ("No run today") | `skipOccurrence` (never an entry) | OFF |
| Later | `checkinDevice.setLater`, `laterFor` | device |
| Back | previous card; the answer stays | |
| Undo and Add a note in the undo strip | `restoreEntry`/`clearDay`/delete per §2.3 and `unanswerOccurrence`; note via `editDay(t, date, v, { note })` or `editListEntry`/`editRow`/`editTimeEntry` | OFF |
| Leave (keeps answers) | nothing to write; occurrence stays without `finishedAt` | |
| Summary: change any answer, what's public, streak, share (D3), where you stand in a challenge ("Now 2nd in Autumn kilometres") | §2.3 edit calls on exactly the entry the occurrence lists (`entries`, D-19); `finishOccurrence`; Share to Bluesky with `shareText#checkinSummaryPayload` (public, non-space answers only); the challenge line through `useChallengeBoard`, with no place from a group board read in part (`groups.js#rankedBoard`) and no figure for a reach with nothing logged (`readingOf`) | OFF, NET |
| Celebrations and the first auto-share preview during a check-in | held until the summary (`holdCelebrations`, `app/overlays.js#holdsCompose`, §2.19) | NET |

### 6.3 Check-in setup (P3.9)

| Capability | Calls | Mode |
|---|---|---|
| List check-ins, create, rename, delete | `hooks/useCheckinSetup.js` over `utils/checkinSetup.js`: `createCheckin`, `updateCheckin`, `deleteCheckin` | OFF |
| Their order on the list (Change the order: Move up, Move down; Trackers groups by it) | `reorderCheckins(orderedIds)`, the record's own array order (no new field) | OFF |
| Trackers in a check-in and their order, each one's question (public-repo trackers only) | `updateCheckin` (its `trackers`), `setTrackerPrompt`; filter with `sameRepo`/`isSpaceUri` and say why a space tracker can't be added | OFF |
| Schedule kind and count, days | `updateCheckin` | OFF |
| This device's times or window | `checkinDevice.setCheckinDevice` | device |
| Reminders on or off for this device (P6.3) | `hooks/useReminders.js#useCheckinReminder` → `services/pushService.js` (§3.16); the device key `remind`; `screens/checkins/Reminders.jsx` | NET: offline the switch keeps its state, disabled, with "You’re offline, so this can’t change now." |
| Pause one, pause all (`paused`, `pausedUntil`, `pauses`) | `updateCheckin(id, { paused })`; `pauseCheckins(until)`, `resumeCheckins()` (`screens/checkins/Checkins.jsx`, `screens/settings/PauseSheet.jsx`) | OFF |
| Say the occurrence records are public (D-2) | copy (`checkinSetup.js#PRIVACY_LINE`) | |
| "Asked in" from a tracker page | `utils/trackerPage.js#askedIn`; changed in the tracker's settings (`toggleCheckinTracker` through `hooks/useTrackerSettings.js`) | OFF |

### 6.4 Logging outside a check-in (P3.8, the log sheet D4b)

| Capability | Calls | Mode |
|---|---|---|
| Log today, yesterday or a picked day, by substrate | §2.2 "Past day" column; `app/overlays.js#openLogSheet(trackerUri?, { date? })` opens `screens/log/LogSheet.jsx`, whose body is picked by substrate (`LogBodies.jsx`, `JournalBody.jsx`; `trackerPageLog.js#logKindOf`): number a day editor, time a session, list the composer, dataset the form, game a finished match | OFF |
| Day already logged: "saving rewrites it" | `editDay` vs `logNumber({ date })`; date ≤ today | OFF |
| Pick a tracker first (the sheet's picker, with its own "didn't load" card) | `trackerPageLog.js#loggableTrackers`: not archived, not connected, not projects (`refusalFor` says why for the rest), and none whose group is closed to you (`spacesView#closedLockOf`); a space tracker's row says where it is (`spaceRowWord` with `spaceStore#groupRowFor`) | |
| A tracker whose group is closed to you, opened straight at its sheet: refused, its line in place of the form | `closedLockOf(tracker).line` | |
| The day it logs to, kept through an edit that crosses midnight; what a change of day re-seeds | `screens/log/logSeed.js#sheetDate`, `reseedFor` (over `trackerPageLog.js#logDateFor`) | |
| Who can read the entry, by where the tracker is: "X is in your private space, so only you can ask for this entry.", "…in a private group, so only its members can ask…", "…in a group, so only the people its admins let in can ask…", "X’s group is open to anyone, so anyone can read this entry and its note.", each then `notEncrypted`; the match sheet the same | `screens/shared/useEntryPrivacy.js` over `trackerPageLog.js#privacyFor(tracker, what, { group })` | |
| Time session entry: day, start, end (past midnight = start day), category, note | `addTimeEntry`, `editTimeEntry`; `utils/timeEntry.js` (`parseMin` accepts `7:30`, `730`, `7h30`; `sessionTimes`, `canSaveSession`); edit with untouched times saves category and note only | OFF |
| List composer: title, body, a word or None, up to 4 photos with alt text (none in a space: "Photos can’t go in your private space yet." / "…in a private group yet." / "…in a group yet." for an Open Social group) | `hooks/useImageDrafts.js`, `uploadEntryImages` (NET) then `addListEntry` or `editListEntry`; `utils/journal.js#composerBlocker` says why it can't save, `spacePhotosWords(space)` why there are no photos | NET for photos |
| Dataset form: one control per field type, note, photos, repeat from a row | `addRow`, `editRow`; `dataset.js#draftToFields`, `ratingOptions`, `missingRequired`; native select past 12 choices (`SELECT_AT`) | OFF |

### 6.5 Trackers: list and board (P4.1, P4.2)

| Capability | Calls | Mode |
|---|---|---|
| Group by check-in or by folder (D-13), "Not in a check-in" | `hooks/useTrackerGroups.js` over `utils/boardGroups.js#checkinGroups`, `folderGroups`; `filterGroups`, `countTrackers` | OFF |
| One-tap action per tracker (none on a tracker whose group is closed to you: the row says why, "Its group was deleted", `spacesView#heldRowOf`, `closedLockOf`) | `hooks/useOneTap.js` (§2.2) | OFF |
| Reading per tracker: the figure, where a space tracker is ("· your private space", "· private group", "· open to anyone": `spacesView#spaceRowWord` with `spaceStore#groupRowFor`), "· may be out of date" for a record held `'stale'`, "New ones aren’t being counted" in the figure's place for a connection that isn't counting | `utils/boardTiles.js#rowReading(tracker, entries, { group, noted, liveSeconds, … })`, `useConnectionNote` with `connectionNote.js#connectionNoteWords`, the running row's seconds through `useLiveSeconds` (§1.3) | OFF |
| Search name and description, empty-search state | `utils/trackers.js#matchesQuery` | |
| Archived trackers reachable (collapsed) | `utils/trackers.js#archivedTracks` | |
| Board tiles (seven drawings) and inspector (desktop); a tile for a connection that isn't counting says so with no figure or chart; a tile or inspector for a tracker whose group is closed to you takes no action (the inspector's foot gets the lock, its body only reads) | `utils/boardTiles.js#tileModel`, `boardWeek`; `analytics.*`, `deriveGoalStatus`, `charts.js`; `connectionNote.js#notedTile`, `notedHero`; `closedLockOf` | OFF |
| Custom dashboards as extra boards (D-4); add, edit, reorder, delete charts. A linked board (`?board=<rkey>`) falls back to the default only after a whole load came back without it. The chart sheet's picker names where a space tracker is ("Crew km (private group)"), and picking one says why it can't be charted ("Crew km is in a private group. Charts of private trackers can’t go on a board yet.", or "…in your private space…", "…in a group…") | §2.21; `utils/dashboard.js#widgetTile` over `charts.js#widgetModel`, `CHARTABLE`, `chartRefusal`; `spacesView#spaceRowWord`; `hooks/useDashboardBoard()` → `{ boards, dashboard, boardUri, setBoard, pending }`, `pending` the reason it isn't shown yet (`wait`, `offline`, `failed`) or null | OFF |
| Share a board or a chart to Bluesky (P6.14): a board from its ⋯ (the public charts' figures, landing on your profile; offered while one may be posted), a chart from its sheet (under the picture; waits while the sheet holds changes) | `openBskyCompose` with `utils/shareBoard.js#boardSharePayload`, `chartSharePayload`; `utils/og.js` | NET |
| Folder create, rename, reorder members, delete, on the list grouped by folder (`FolderTools`: New folder, a folder's ⋯ Edit and Delete) | §2.6; `utils/boardGroups.js#folderPickList`, `moveMember`, `folderMembersToSave` | OFF |
| Pull to refresh | `refresh()` | NET |
| Empty: no trackers yet, with "Not sure" replaying first run | `openOnboarding()` | |
| Loading skeleton, error with retry, the out-of-date line after a refresh that failed ("These may be out of date: [App name] couldn’t read them all.", spec §10.5) | `status`, `error`, `refresh()`; `screens/shared/LoadNotice.jsx#loadNotice({ ...store, total, online, stale })` (`null` when there is nothing to say) | |
| Start the last clock (the legacy Record transport) | **gap**: no screen offers it; `utils/clock.js#armedClockTracker` (running → last used → only time tracker) and the unreferenced `hooks/useArmedClock.js` are kept for it (§7.4) | OFF |

### 6.6 A tracker's page (P4.3; also P6.4 to P6.7 for the substrates)

| Capability | Calls | Mode |
|---|---|---|
| Head: glyph and colour, name, the big figure, goal sentence, the main action ("Log <name>") | `utils/trackerPage.js#heroModel`, `mainAction`, `goalRowWords`; `colorIdOf`, `TrackerGlyph` (§1.4) | OFF |
| Goal progress | `deriveGoalStatus`; `goalPeriods` | OFF |
| Log any day with an exact value; quick picks in the foot | §2.2; `openLogSheet`; `trackerPageLog.js#presetWrite` (`TrackerFoot.jsx`) | OFF |
| History: edit and delete past entries, Undo | `trackerPage.js#historyItems`; `entryActions.js#deleteEntry` (§2.3); an entry with photos asks first (`journal/DeletePhotosSheet.jsx`) | OFF |
| Which check-ins ask for it | `trackerPage.js#askedIn` over `useCheckinConfig()` | OFF |
| Number: this week (kept, average, total, best day, pace), the month, day lines with imported and auto flags | `trackerPage.js#weekStats`, `monthModel`, `rowWords` | OFF |
| Time: today's sessions, this week by category, the "Stopped on two devices" card | `utils/timeTracking.js` (`todaySessions`, `weekByCategory`, `liveConflicts`, `conflictChoice`), `useTimerConflicts`, `resolveTimerConflict` (`screens/tracker/time/ReconcileCard.jsx`) | OFF |
| List: entries newest first by day, paged, photos with a viewer | `screens/tracker/journal/Journal.jsx` over `utils/journal.js` (`journalDays`, `JOURNAL_PAGE`, `photoLabel`), `hooks/useJournalPhotos.js`, `resolveImageUrl` (NET) | OFF |
| Dataset: this week's volume vs last week, last session, best, rows by day | `dataset.js` (`lastSession`, `bestByName`, `bestPerField`, `weeklyVolume`, `rowRollup`, `namingField`) | OFF |
| Game: record (played, W-L-D, % won, best), head to head, results, new or resume match, scorecard (opponent, rounds per side, cricket grid, result, discard), wake lock | §2.11; `utils/game.js`, `utils/gameScorecard.js`, `hooks/useGameMatch.js`, `hooks/useCricketTurn.js`; `useWakeLock` | OFF |
| Project: pace, steps (manual toggle, linked status line), add, rename, unlink, remove, reorder, link a step to a tracker | §2.12; `utils/projectSteps.js` (`stepsModel`, `paceLine`, `linkCandidates`, `linkedTitle`, `finishByWords`), `hooks/useProjectSteps.js` | OFF |
| Running clock: start, stop, category, discard, "running on another tracker: start here" | §2.8; `startClockWithToast`, `stopClockWithToast`, `timeTracking.js#clockModel` | OFF |
| Connected: "Tracked automatically from …", no log actions; one whose last catch-up couldn't count shows "New ones aren’t being counted." in the head's figure (said once: the week figures and the Counts row leave it out) | `hasConnection`; `useConnectionNote`, `connectionNote.js#connectionNoteWords`, `notedHero` | |
| Who can see it, and its one privacy note: a tracker in a group reads "A private group", or "Open to anyone" (the public icon) once a group host's admins open it; the note leads with the group's kind (`groupPrivacyLead`), or "Only you can ask for {name}." in your private space, then `notEncrypted` | `utils/trackerPage.js#visibilityOf` through `spacesView#trackerVisibility(vis, group)`, `spaceStore#groupRowFor` (`TrackerBody.jsx`) | |
| A tracker of yours whose group is closed to you (held with a closed code): one line at its foot ("The group it was in was deleted, so you can’t log to it or edit it.", by code), its actions, Save and More's Duplicate and Archive in reach as aria-disabled controls described by that line, the steps, history, a match in play, the clock's Discard and today's sessions only read; Stop stays live for a clock already running ("Stop still works, and keeps the session on this device."), and More's Delete still works (deletions go through) | `spacesView#closedLockOf(tracker)` → `{ code, line }` (`closedTrackerWords`), `CLOSED_STOP_WORDS`; passed as `lock` to `TrackerFoot` and `locked` to `TrackerBody` (`TimeParts` and `GameParts` ask it themselves; `FullHistory` gets `editable` false) | OFF |
| One of yours at a space-form link this session doesn't read (spaces off on this account, the sign-in doesn't cover that kind of space, or the listing of your spaces didn't come back whole and doesn't name it): "This tracker can’t be opened here" with why, "This tracker didn’t load" with Try again (lists again), or offline that it needs a connection; it waits while the spaces check or listing is out, never says gone | `tracker/OwnSpaceRecord.jsx` (`useOwnSpaceState(uri, active)` over `spacesView#ownSpaceRecordState`, `spaceStore#allSpaceUris`, `spaceTypeCovered`, `refreshSpaces`); its settings page the same | NET |
| Archived: "Unarchive to log" | `toggleArchive` | OFF |
| Someone else's tracker (read-only) and Track this too | `hooks/useRemoteRecord` (`getRecordFromPds`, never for space records) → `{ record, status, busy, retry }`, status `idle`, `loading`, `ready`, `missing` (an answer of no), `offline` or `failed` (no answer; `retry` reads again, `busy` meanwhile); a member's tracker in a group through `hooks/useSpaceRecord` (§1.3), which asks "Open this group?" first for a group that isn't yours (`screens/shared/SpaceLinkConfirm.jsx`, `SPACE_COPY.openUnknown`; Open it confirms the link for the session, `spaceStore#confirmSpaceLink`, and moves focus to the new page's `<main>`) and words why it can't be shown with `spacesView#remoteSpaceWhy(reason, { group })`, `group` the group's kind (`groupKindOf`: "a private group" for one this app made, "a group" for an Open Social one) (a read only in part, `'partial'`, whether its owner's server didn't answer or the read was cut: "It’s kept in a private group, and not all of it could be read. Try again later."); `useBlockedBy` holds the page until `known` and fails it closed when `failed` (§3.2); `copyTracker` over `utils/trackerPage.js#foreignCopy` (`screens/tracker/RemoteTracker.jsx`; a space tracker's copy stays in its space, offered only into a group you can write, `useWritableGroups`). Track this too holds until `useOwnRecords()` is `known` (busy while `wait`; held with its reason, `screens/friends/trackToo.js#TRACK_TOO_WAITS`, when `failed` or `offline`); with a copy (`value.source.uri`) it is "Tracking it", which opens your copy | PDS, AV |
| Signed out (a public page): every tracker, the owner's own included, is someone else's tracker's page, and `/history` the same page. The eyebrow names the owner ("Mira Okafor’s tracker", the handle when there is no name, "Tracker" until the profile answers); no Track this too or its note, no More, no back-row actions, no block dialogs. Back is the owner's profile; a link whose handle no account has offers "What is [App name]?" in its card unless the back slot is that link. The tab: "<name> · [App name]" ("Tracker · [App name]" until it shows) | `screens/tracker/Tracker.jsx#PublicTracker` sends it to `RemoteTracker` before anything asks the store (`AppTracker` is the signed-in page): `useRemoteRecord`, `getProfiles` and `personWords`; `usePublicBack({ href: profilePath(owner), label: 'Profile' })` (the link's actor while it resolves), or null when no account has the handle (`Unresolved`); `useDocumentTitle`; a space is never read (`useSpaceRecord` says `'signedout'`) | PDS |
| Your tracker missing from the store: gone, didn't load, offline, or refused | `missingState(store, online)`; `wasRefused(uri)` (§1.2); `screens/shared/MissingRecord.jsx`, whose `useRefusedCard(uri, active)` claims the refusal (`useClaimRefused`) and dismisses the made toast that New tracker, Duplicate or Track this too passed as navigation state (`madeState(toastId)`) | OFF |
| Keep awake on a live match | `useWakeLock` (`game/GameParts.jsx`); focus mode dropped | |

### 6.7 Tracker settings (P4.5; the one-page create reuses the rows)

| Capability | Calls | Mode |
|---|---|---|
| Name (max 100), description (1000), emoji, label, the check-in question (not for a tracker in a space or one that logs itself: no check-in asks about it, `DetailsFields.jsx#PromptField`) | `updateTracker`; `trackerForm.js#questionFor`; `utils/emojiSearch.js#suggestEmojis` | OFF |
| Folders (same repo), new folder | `toggleFolderMember`, `createFolder` | OFF |
| How it's logged (read-only; fixed once you log, pointing to Duplicate only where Duplicate makes a copy) | `utils/trackerSettings.js#lockNote(count, { canCopy })`, `canCopy` from `settings/MoreSection.jsx#duplicateLockOf` (`TrackerSettings.jsx`'s form, `settings/InputFields.jsx#LockNote`) | |
| Amount: unit (max 16), how precise (fixed once you log), quick picks | `updateTracker({ unit, scale, presets })` through `hooks/useTrackerSettings.js` (`trackerForm.js#settingsPatch`; `trackerDraft.js#serializePresets`, `deserializePresets`, `emptyPreset`) | OFF |
| Count: unit, each tap, quick picks | `updateTracker({ entry: { ...entry, step } })` | OFF |
| Rating: range (fixed once you log), step names | `updateTracker({ rating })`; `trackerDraft.js#cleanRating` (at most 16 named steps) | OFF |
| Timer categories: add, rename, remove, reorder, this week's split | `updateTracker({ categories })`; the category rules in `utils/timeTracking.js` (`categoryIssues`, `renameCategory`, `moveCategory`) and `trackerDraft.js#cleanCategories`; `trackerSettings.js#categoryRows` | OFF |
| Choice words | `updateTracker({ vocabulary })` | OFF |
| Dataset fields and rollups (type and precision fixed once you log; at least one field) | `updateTracker({ fields, rollups })`; `utils/dataset.js` (`serializeFields`, `serializeRollups`, `FIELD_TYPES`). Reading the stored tracker again keeps the column rows' ids (`utils/trackerForm.js#keepRowIds`), so a stored change doesn't remount the rows or move focus (games' columns too) | OFF |
| Game settings: what it starts from, against someone, the score columns, the scored column, who wins, who decides the result (format, a cricket scorecard and the scored column fixed once matches exist) | `updateTracker`; `screens/tracker/settings/GameEditor.jsx` over `utils/gameScorecard.js` (`gameLocks`, `resultModes`, `scoreFieldOptions`) | OFF |
| Goal: add, change, remove; last periods; Save only when changed | §2.5 | OFF |
| Who can see it (Public, Off your profile; a tracker in a space can't change it: "A private space", or for a group "A private group" or "Open to anyone", with the place's lead and the not-encrypted sentence) | `setVisibility`; `settings/WhoFields.jsx#VisibilityChoice` over `spacesView#trackerVisibility`, `groupPrivacyLead`, `spaceStore#groupRowFor`, `loadSpaceLabel` (an app-made group's name) | OFF |
| Who can like and reply ("Likes and replies from": one of the five modes, your default marked; choosing a narrower one says the likes and replies it has stay) | `updateTracker({ engagement: engagementToSave(mode) })` | OFF |
| Auto-share to Bluesky: on, trigger, every N (1 to 365), include the figure, message (max 200), preview; space and connected show why not | §2.19 | OFF write, NET post |
| Auto-tracking: source, counts, field, filters, suggest fields, preview, import past, backfill now, disconnect | §2.13; `hooks/useConnectionEditor.js`, `hooks/useConnectionForm.js` | NET |
| Save: writes only what changed and says "Saved"; a refused tracker write keeps the draft and says nothing saved (`save()` resolves false); "Saved, but some changes didn’t go through." when only a check-in or folder change was refused | `hooks/useTrackerSettings.js` | OFF |
| The preview's row and tile read as Trackers and the board do (where a space tracker is, a group opened to anyone, a connection's note) | `screens/tracker/settings/previewReadings.js` (`previewReadings`, `previewNoted`) through `hooks/useTrackerSettingsPreview.js` | |
| A tracker whose group is closed to you: the lock line, Save and every section's actions (From another app's Connect, Change it, Bring in past history, Disconnect; More's Duplicate and Archive) aria-disabled beside it; Delete still works | `spacesView#closedLockOf` (`TrackerSettings.jsx`, `settings/MoreSection.jsx`, `settings/ConnectionSection.jsx`) | |
| A connection that isn't counting: why, and what would work ("There are too many {many} to tell which values are new, so nothing new is counted. …", or for a day from another field "…Leaving “The date it counts on” blank would work.") | `useConnectionNote`, `connectionNote.js#connectionNoteWords` (`settings/ConnectionSection.jsx`) | |
| One of yours at a space-form link this session doesn't read | `tracker/OwnSpaceRecord.jsx`, as on its page (§6.6) | NET |
| Spec text and copy spec | dropped with paste-a-spec (`utils/spec.js` is unreferenced, §7.4) | |
| Duplicate (stays in the same repo); in a group host's group the store wouldn't make a new tracker in (`writableGroups` doesn't offer it) it stays in reach and copies nothing, with the store's reason in a copy's words under the buttons and as its toast ("Its group is open to anyone, so a copy can’t go in it.", "Its group hasn’t added [App name] yet, so a copy can’t go in it.", "Its group hasn’t loaded, so a copy can’t go in it.", "Groups aren’t available here yet, so a copy can’t go in its group." and the other `newTrackerGroupWords` reasons); a group closed to you holds it with the lock line instead | `copyTracker(substrate, value, undefined, { space: spaceOf(t) })`; `settings/MoreSection.jsx#duplicateLockOf(tracker, sp)` over `spacesView#copyLockOf(tracker, groupRowFor(space, sp), { writable, gate, covered })` (`writableGroups`, `spaceStore#groupOfferWhy`), `OPEN_GROUP_COPY` | OFF |
| Archive, unarchive | `toggleArchive` | OFF |
| Export CSV or JSON (disabled with no entries) | `exportTrackerCsv`, `exportTrackerJson`, `downloadFile` (`settings/MoreSection.jsx`) | |
| Delete, saying how many entries go with it | `deleteTracker` | OFF |
| Hidden or listed on Mark | dropped (Mark is gone) | |

### 6.8 New tracker (P4.4)

| Capability | Calls | Mode |
|---|---|---|
| Pick what it tracks (count, amount, yes or no, rating, timer, notes, pick a word, rows, scores, steps, from another app) | `utils/trackerForm.js` (`KINDS`, `kindOf`, `pickKind`, `searchIdeas`, `draftFromIdea`) over `PRESET_CATALOG` and `trackerDraft.js#NOTE_PRESET` | |
| Name with a placeholder per kind | `trackerDraft.js#namePlaceholder` (`connectionForm.js#namePlaceholderFor` for another app) | |
| Build or break a habit (seeds the default goal) | `trackerForm.js#setPolarity`, `trackerDraft.js#withDefaultGoal` | |
| Per-kind setup (the §6.7 rows), game templates (darts, racket, cards, golf; cricket mode) | `constants/gamePresets.js#GAME_TEMPLATES` | |
| Project steps, linked steps, due date | `trackerDraft.js#serializeMilestones`, `projectSteps.js#linkCandidates`; linked targets need a goal and the same repo | |
| Label, emoji (suggested from the name), description, the check-in question (not once a space is picked) | `utils/emojiSearch.js#suggestEmojis` | |
| Where it's saved (public or "A private space", then In which space: Just you, or a group you can put data in, either kind; fixed at create). The note under the choice leads with the picked place's kind, then `notEncrypted` | `hooks/useCreateTracker.js` (`spaces`, `spaceUri`, `spaceKind`) over `useSpaces`, `spaceStore#writableGroups`, `ensurePersonalSpace` (NET, made on demand at Create); `spacesView#spaceChoiceLead` (`settings/WhoFields.jsx#VisibilityChoice`) | |
| Who can see it, who can reply, folder, which check-ins ask for it; in a space the reply, folder and check-in lines name the place picked ("A tracker in a private group can’t be liked or replied to.", "Folders are public records, so a tracker in a private group isn’t filed in one.", "Check-ins are public records, so a tracker in a private group can’t be in one. Log it yourself from Trackers."), and the step's summary reads "A private group" or "A private space" | default from `getDefaultVisibility()`; `trackerForm.js#VISIBILITY`, `#stepValue`, `folderChoices`; `useCreateTracker`'s `place` and `spaceKind` over `groups.js#spacePlace`, `WhoFields.jsx#engagementSpaceReason`, `checkinSetup.js#spaceCheckinsWords` (`hooks/useCreateTracker.js`) | |
| Goal step | `utils/goalForm.js`, `hooks/useGoalForm.js` | |
| Auto-track a collection, with optional import | §2.13 | NET |
| Paste a spec | dropped (`utils/spec.js#parseSpec` and `trackerDraft.js#draftFromSpec` have no screen caller) | |
| Live previews and a summary line | `create/Preview.jsx`: `trackerForm.js#previewModel`, `autoPreviewTile`, `goalLineFor`; the glyph from `draftAsTracker(draft)` | |
| Why Create is disabled | `trackerForm.js#createBlocker`, `stepBlocker` (it asks `connectionForm.js#connectionBlocker`) | |
| Create, file in the folder (same repo), add to check-ins, refresh or import a connection | `hooks/useCreateTracker.js` over `useTrackerDraft`: `createTracker`, `toggleFolderMember`, `toggleCheckinTracker`, `refreshConnection` or `backfillWithFeedback` | OFF, then NET |
| "Set everything on one page" (`/trackers/new/all`, `create/OnePage.jsx`) | the §6.7 rows over a draft | |

### 6.9 Friends (P5.1)

| Capability | Calls | Mode |
|---|---|---|
| Following, All, Discover (the scope remembered on this device) | `hooks/useFriendsFeed.js` over `useFeed` (`loadFollowingFeed`, `loadGlobalFeed`); `hooks/useFriendsDiscover.js` (`loadDiscoverTrackers`, caught) | AV |
| "You don’t follow anyone yet" only once your follows are known (the store read them, or the AppView answered this session) | `utils/friendsFeed.js#followsNobody({ scope, followingCount, followsKnown, live })`, `useOwnRecords`, `useFriendsAppView` | |
| Card: who, check-in and time, logged items on their tints, notes on their tracker | `FeedItem`; `utils/friendsFeed.js` (`clusterItems`, `cardWords`); grouped by check-in (§3.15) | AV, PDS |
| Like and unlike with your tap counted at once | `likeSubject`, `unlikeSubject`, `likeCountWithLocal` | OFF |
| Replies (inline on desktop): read, post, keep yours until indexed | `loadEngagement`, `postComment`; `hooks/useThread.js` | AV, OFF |
| Engagement gate and its reason; an entry in a space takes no like or reply ("Likes and replies aren’t available in a private group yet.", "…in a group yet." for an Open Social group, "…in your private space yet." for your own, or "…in a private space yet.") | `canEngage`, `loadRelationship` when `needsOwnerEdge`; `friendsFeed.js#cardGate` and `hooks/useThread.js` (whose reason `FeedThread` prints), both over `spaceEngageWords(uri, viewerDid)` | AV |
| Older activity | paging by each item's `cursor` (§3.2); Show older on the Following feed's `hasMore`, a full page elsewhere; `useFeed` and `useFriendsFeed` return `failed` (the first page) and `moreFailed` (an older one, which keeps `hasMore`) | AV |
| Pull to refresh | refetch (`hooks/useFriendsPull.js`) | AV |
| You follow nobody: people search with Follow | `useActorSearch`, `followUser` | PDS, OFF |
| Discover: search, filter by kind, popular or recent, Track this too (held as on a tracker's page, §6.6), report | `loadDiscoverTrackers`, `screens/friends/trackToo.js#trackThisToo`, `openReport` | AV |
| Your own items while the AppView is dark | `hooks/useFriendsFeed.js#useOwnItems` over `feedItem.js#myFeedItems` (public, non-space entries; `includeUnlisted` keeps the rest), merged with `friendsFeed.js#mergeOwnItems` | OFF |
| Your own logged entry: Public or Off your profile, delete with Undo | `setEntryVisibility`, delete per §2.3 | OFF |
| Activity permalink `/activity/:did/:rkey` (cold: entry, its tracker, profile from the PDS) | `feedItem.js#feedItemFromRecords`, `hooks/useActivityItem.js` → `{ uri, item, loading, failed, refused, cut, confirm, busy, retry, open }`: a cold read tied to its entry, loading until it answers, `failed` (no answer: Try again, read again once back online) told apart from gone (`utils/trackerPage.js#remoteReadFailure`); `getRecordFromPds` ×2, with the owner's `getProfiles` beside them | PDS |
| A member's check-in in a group (the space-form permalink): "Open this group?" first for a group that isn't yours (`confirm`, `open()`, `SpaceLinkConfirm`); then the entry and the tracker it names, each read as one record (`/spaces/read`'s `record`, `com.atproto.space.getRecord` on that member's host; a backend without it lists that one collection). A read cut short for good says "This check-in can’t be opened here" / "Its owner has more in this group than [App name] can read at once." (`cut`, with Try again); spaces off on this account says it can't be opened here with no Try again (`refused: 'unsupported'`, never the confirm); the spaces check unanswered says "Couldn’t check whether groups work here" with Try again; a named refusal says why, worded by the group's kind (`group`: `groupKindOf`'s `'own'` or `'hosted'`, as `remoteSpaceWhy` takes it) | `useActivityItem` over `spaceService#readAcrossMembers` with `{ dids, record }`, `readCutShort`; `spaceStore#spaceLinkState`, `confirmSpaceLink`, `refreshSpaces`; `spacesView#activityFailWords({ offline, cut, refused, gate, group })`, `spaceGate`, `remoteSpaceWhy` (`friends/Activity.jsx`) | BFF |
| Signed out, the activity page (a public page): the card and its replies read only, no Like, reply field, privacy sentence or More on the card or a reply; the replies are a figure there too, since the thread is always open; "No replies yet." only once the AppView has proven live. Back is the owner's profile (none when no account has the handle, and its card then offers "What is [App name]?"). The tab: "<h1> · [App name]" | `FriendCard` with `mod={null}` and `replies: { count, readOnly: true }`, `FeedThread` (its signed-out branch, `useFriendsAppView().live`); `usePublicBack({ href: profilePath(owner), label: 'Profile' })` (the permalink's actor until it resolves); `UnresolvedLink`'s `action`; `useDocumentTitle` | PDS, AV |
| Dark state copy ("Not switched on yet") | `useFriendsAppView()` (§3.1): an empty answer is a fact only once the AppView is proven live | |
| "You follow them on Bluesky" card (DD5) | `hooks/useFriendsBluesky.js` (§3.18), `friends/BlueskyCard.jsx` | PDS, AV |
| Groups and challenges strip, and the featured challenge ("214 people in, including Jonas"). Groups of both kinds: an app-made one you're in, a group host's that added the app; never one closed to you, switched off or no longer listing you. Names: an app-made group's descriptor name, else "A private group"; a hosted group's host name, its handle, else "A group" (the last ones known survive an answer that leaves them out). The strip's note leads with `groupsNoteLead` | `hooks/useFriendsGroups.js` (`useHomeChallenges`, `useFeaturedChallenge`, `groupName`, `utils/friendsGroups.js#challengeEntries`, `featuredFromDiscovery`, `stripGroups`, `groupTileWords`); `friends/GroupsStrip.jsx` (`useStripGroups` over `useSpaces`' `labelsBySpace`, `refusedBySpace`) on `useChallengeBoard`, with `groups.js#rankedBoard` | OFF, AV |
| A failed read says so, with Try again | `screens/friends/ReadFailed.jsx` (the feed, an older page, people search, a thread, notes, notifications, a challenge's board, a group's standings, challenges and members), `useRetryFocus` | AV |

### 6.10 Someone's profile (P5.2)

| Capability | Calls | Mode |
|---|---|---|
| Resolve `:actor` | `hooks/usePeopleActor.js` (`resolveHandleToDid` for a handle) | PDS |
| Head: avatar, name, bio (custom profile wins field by field), level and flair, supporter badge | `getProfiles`, `getRecordFromPds(did, TRACKER_COLLECTIONS.profile, 'self')`, `effectiveProfile`, `useUserLevel`, `loadSupporterSet` | PDS, AV |
| Follow, followers and following counts and lists | `followUser`; `loadFollowCounts`, `loadFollowerDids`, `loadFollowingDids`, `getProfiles` (count = max of the AppView count and the list length; your own following = `follows.length`) | AV |
| Activity, paged; cards grouped by check-in | `loadUserFeed`; `useFriendsOccurrences` (§3.15) | AV, PDS |
| Their week and check-in streak (the streak only when their `preferences.showStreak`) | `hooks/usePeopleWeek.js` → `{ byTracker, loading, partial }` (one lean read, `feedService.loadUserWeek`, of their public entries since Monday, so the figures don't depend on how far the Check-ins tab paged; `partial` past 1000 rows, and the tiles then say "lately"), `hooks/usePeopleStreak.js` (their preferences, then their check-ins and each check-in's newest occurrences off their PDS; only answers are cached for the session: a 400 or 404 is no streak, any other failure is asked again on the next visit); `utils/friendsProfile.js` (`trackerTile`, `bestStreak`, `streakWords`) | AV, PDS |
| Their public trackers, Track this too | `loadPublicTrackers`; `screens/profile/PublicTiles.jsx` over `screens/friends/trackToo.js#trackThisToo` (§3.4) | AV, OFF |
| Invite to a challenge | the challenge create flow with the invitee | |
| Report, block, unblock; blocked state hides everything. Someone who blocked you: "This profile isn't available", and their week, streak and level aren't read; a block read that failed holds every part on its failed state, with Try again | `openReport`, `blockUser`, `unblockUser`, `blocks`; `useBlockedBy(viewerDid, owner)` (§3.2) | OFF, BFF, AV |
| Open on Bluesky (the More menu) | `https://bsky.app/profile/<handle>` | |
| Load all of it in one place | `hooks/useUserProfile.js` (adds `failed: { counts, feed, trackers, people }`, `retry()`, `olderFailed`), `hooks/useProfiles.js` | |
| Signed out (a public page): the same reads, with no viewer, so no block applies. No Follow in the head or on the people lists, no Track this too and no tile menus (the loading tiles take a bare tile's height), More holds only Open on Bluesky ("More for Mira Okafor: open on Bluesky"), and Share moves up beside it. The Check-ins cards read only: the likes a figure, Replies still opens the check-in on a phone and the read-only thread inline on desktop. A tab press replaces the address. Back pops when pushed; opened cold it is the landing's link on a phone and none on desktop. Your own DID or handle is just a profile. The tab: "Mira Okafor · [App name]", "Followers · Mira Okafor · [App name]", "Can’t find this account · [App name]" | `useBlockedBy(null, owner)` (known at once); `FollowButton` draws nothing; `PublicTile` has no action, `.tileSkeletonsBare`; `FriendCard` with `mod={null}`; `TabLink` with `replace` (carrying `FIRST_OF_VISIT` when not pushed); `usePublicBack(null)`; no `isMe` without a session; `useDocumentTitle` | PDS, AV |

### 6.11 Groups and challenges (P5.3, P5.4, P6.10, D-24)

Two kinds of group sit side by side (D-24): the ones this app made, and the
Open Social groups you're in on a group host. On screen a group is a private
group (or, once a host's admins open it, one open to anyone), never a space.

| Capability | Calls | Mode |
|---|---|---|
| Your challenges: all you made or joined; lifecycle, what it ranks, goal, window, days left, your standing ("3rd of 6", else your own figure), your tracker. A joined one in a group that isn't yours waits for Open on its page (`'confirm'`, never a spinner: "It’s in a group you haven’t opened here yet. Open it to see it."), one gone or out of reach says so (`groups.js#unreadChallengeWords`); "No challenges yet" only once your own records are known (`screens/groups/OwnUnknown.jsx`); with nothing listed it also waits while the spaces are checked and your groups are first listed (`spacesView#challengesGroupsWait`); while your groups' listing didn't come back (`ownListing` `'error'`), "A challenge in one of your groups may be missing." under the list or in place of "No challenges yet", kept while Try again reads (`spacesView#challengesGroupsShort`, `listingShown`) | `hooks/useChallengeList.js` → `{ items: [{ uri, challenge, participation, tracker, mine, state: 'ready' \| 'loading' \| 'confirm' \| 'missing' \| 'unreachable' }], loading }`, over `useChallengeRecord#readChallenge` (`getRecordFromPds` for a public one, `useGroupsChallenges#loadGroupChallenges` for one in a group) and `spaceStore#spaceLinkState`; `challengeLifecycle`, `rankDescriptor`, `challengeSelfProgress`, `useGroupBoard`, `groups.js#rankedBoard`, `standingFor`; `challengeView.js`, `groups.js` | OFF, PDS, BFF |
| Private groups (only where spaces work), both kinds, sorted yours, joined, added hosted, not added, closed last: an app-made group's members and its combined total without a target (D-9, "268 km together"; none for an average or a latest figure); a hosted group by its handle and count, "Not added yet", "Didn’t finish adding"; a closed one "Not open to you", "Deleted", "Switched off", or "Can’t be opened here" for the codes about the server (`unknown-host`, `app-refused`, `version`; `spacesView#groupClosedLine`, `rowClosedCode`); "Nothing running yet" only after its challenges were read; no member count from a read in part. "No private groups yet" only once `ownListing` is `'ready'`, else a loading row, or "Couldn’t load your groups." with Try again; with rows shown and your own listing out, "Couldn’t load all your groups, so some may be missing." under them with Try again (offline "Your groups need a connection."), and a re-read keeps either line, busy, until it answers. One privacy note (`groupsNoteLead`, then `notEncrypted`) | `hooks/useGroups.js#useGroupRows` → `{ supported, status, groups, busy, hosted, lookup }` (each row adds `members`, `memberList`, `membersPartial`, `refused`, `challenge`, `challenges`, `challengesState`, `challengesPartial`; names from `spaceStore#loadSpaceLabel`, people from `loadMembers`, challenges from `loadGroupChallenges`, a partial read asked again with `force`); `groups.js#sortGroupRows`, `togetherWords`; `spacesView#groupsListState`, `groupsListShort`, `listingShown`, `groupListLine`, `shownMemberCount`; `spaceStore#refreshSpaces({ force: true })` for Try again (`groups/Groups.jsx`) | NET |
| Look your groups up on the group host (per device): "Your groups on opensocial.fyi", Look them up, described by `SPACE_COPY.hostedLookUp` (and why not, offline); on, the hosted part waits while the host is read, says when it failed (Try again), and when the host listed more than were read | `spaceStore#lookUpHostedGroups`, `refreshHosted`; `spacesView#hostedLookUpTitle`, `hostedLookUpWords`, `hostedReadWords` | NET |
| A group's page (`?group=<space uri>`), by `useGroup`'s status: `loading`; `confirm` (a link not in your list: "Open this group?", nothing read until Open it; focus then goes to the new page's `<main>`); `error` (Try again); `refused` (the code's words, and Delete what I wrote when the store holds your records in a group closed to you, saying how many first; not offered again once `cleared` has it); `invitee` ("You were added to …", Join); `ready` | `hooks/useGroups.js#useGroup(uri)` → `{ status, refused, group, confirm, join, joining, membersLoaded, retry, … }` over `spaceStore#groupRowFor`, `openGroup`, `joinGroup`, `refreshHostedGroup`, `loadMembers`, `loadGroupChallenges`; `spacesView#groupRefusedPage`, `inviteeWords`, `deleteMyDataWords`; `groups.js#myRecordsIn`, `isClosedCode`; `spaceStore#deleteMyData`; `screens/shared/SpaceLinkConfirm.jsx` (`StatePage`) (`groups/GroupPage.jsx`) | NET |
| A group's page, ready, made by this app: its challenges with their standings (your place, ranked rows, the combined total without a target; the note under each board says what its figures are, "Totals in km", "Averages in km", "Latest figures in kg"), a member's row opening their tracker in the group, else their profile; Start a challenge here for anyone who can write in it; who is in it and, for its owner, who was added and hasn't joined yet with Copy invite link (`SPACE_COPY.inviteSend`); for the owner Add people, Remove, Delete the group and, for one never named, Name it | `useGroupBoard(challenge, myDid)` (over `useSpaceLeaderboard`, §1.3) with `spacesView#groupBoardRows`, `boardLine`, `groups.js#boardNote`, `togetherWords`; `groups.js#splitMembers` (only `joined: false` goes under "Added, hasn’t joined yet", `ADDED_NOT_JOINED`), `profilesByDid`, `spacesView#memberRoleWords`; `spaceStore#addMember`, `removeMember`, `deleteGroup`, `nameGroup`; `spacesView#deleteGroupWords` | NET |
| A group's page, ready, on a group host: added and private, its challenges, Start a challenge here, the host's roster and Open the group's site; added and open to anyone, the same without Start (`SPACE_COPY.hostedOpen` in the note); not added yet, Add [App name] to this group for a member who holds `space.create`, else who can and the site; one whose add didn't finish, Add [App name] again for whoever may, with how it went beside it; one the host hasn't answered for waits, then says it didn't reach the host, with Try again. Never Add people or Delete: its admins run it | `spaceStore#addAppToGroup`, `refreshHostedGroup`; `spacesView#hostedStateWords`, `addAppRefusedWords`, `groupKicker`, `groupPlace` | NET |
| A board read in part (some members couldn't be read: a server that didn't answer, the call budget, a writer list cut short): the members heard from with their figures and no rank, bar or total, yours first, under "Not every member could be read, so someone may be missing. Places show once they can be." with Try again; the challenges list and the members list in part say so the same way ("…so a challenge may be missing.", "…so someone may be missing."), and one line for both when the list and a board are in part | `screens/groups/HeardFrom.jsx` over `spacesView#heardFromRows`, `partialBoardWords`; `partialChallengesWords`, `partialMembersWords`, `partialGroupPageWords`; `groups.js#rankedBoard` | BFF |
| One privacy note per group page: the lead for the group's kind (`groupPrivacyLead`: `SPACE_COPY.ownGroupLead`, or `hostedLead` for a group host's), then `notEncrypted` | `utils/spacesView.js#groupPrivacyLead` | |
| A challenge: head ("Public challenge · 214 people", "Private group · 6 people", or "Group · …" with a globe for one its host's admins opened to anyone; `groups.js#eyebrowFor`), your standing and pace, the field (public standings §3.17; a group's from the members' repos, partial as above); in a group that isn't yours, "Open this group?" first (`SpaceLinkConfirm`); where spaces don't work here, "This challenge can’t be opened here" (or Check again), never the confirm | `useChallengeRecord` (with `readState(uri)`: `'unread'` only while the group waits for Open; a read that gave up waiting for the spaces store is `'unreachable'`, with Try again), `challengeSelfProgress`, `useChallengeBoard` (public, or `useGroupBoard`), `useChallengePeople`, `useTrackerClock({ tick: false })`; `groups.js#eyebrowFor`, `readingOf`, `boardNote`; `spaceStore#spaceLinkState`, `confirmSpaceLink`, `groupRowFor`, `refreshSpaces`; `spacesView#unreadSpaceWords`, `remoteSpaceWhy`, `hostedStandingsLead`, `heardFromRows` (`challenge/Challenge.jsx`) | OFF, AV, BFF |
| Counted with (desktop rail): the tracker you count it with and its Who can see it word as its own page reads it ("Public", "Off your profile", "A private space", "A private group", or "Open to anyone" in a group host's group its admins opened) | `utils/trackerPage.js#visibilityOf` through `spacesView#trackerVisibility(vis, group)`, `spaceStore#groupRowFor` (`challenge/Challenge.jsx#CountedWith`) | |
| A challenge in a group closed to you: it says why once, by code, with no Try again: in Standings when their read was refused, else beside the foot, else in Notes; no Join, no Invite and no "Join it to add a note." (the join flag doesn't open the sheet there either); counted with a tracker in that group, the foot offers only Stop on a clock already running, with the tracker's lock line ("Stop still works, and keeps the session on this device." after it) | `spaceStore#isSpaceClosed`, `spacesView#closedGroupWords`, `closedLockOf`, `closedTrackerWords`, `CLOSED_STOP_WORDS` (`Challenge.jsx#standingsSayClosed`, `StandingsBlock`, `Notes`'s `closed` and `closedSaid`) | |
| Join: your compatible tracker by default, or a copy (D-3); offered only once `useOwnRecords({ spaces: true })` is `known` (else whether you're in it isn't known, a place in a group included). In a group host's group the note opens with `SPACE_COPY.hostedLead`, then what joining shows to everyone who can read the group. Where the store would refuse a new tracker in the challenge's group (a group host's group `writableGroups` doesn't offer, or one closed to you), "A new tracker for this" isn't offered and the line under the choices says why, in the store's toast words (`newTrackerGroupWords` over `spaceStore#groupOfferWhy`: "This group is open to anyone, so a new tracker can’t go in it.", "Your sign-in doesn’t cover groups yet, so a new tracker can’t go in this one. Sign out and back in to use them." and the rest), or the closed group's words; with none of yours to count either, "… None of your trackers in the group can count for it." and only Close | `joinChallenge`, `joinChallengeByClone`, `compatibleTrackers`; `groups.js#joinModel`; `spacesView#joinPrivacy`; `spaceStore#isSpaceClosed`, `groupRowFor`, `writableGroups`, `groupOfferWhy`; `spacesView#joinCopyLockOf`, `JOIN_NONE_IN_GROUP` (`challenge/JoinSheet.jsx`; no second toast after a refusal the store worded) | OFF |
| Leave, edit (owner), delete (owner) | `leaveChallenge`, `updateChallenge`, `deleteChallenge`; `utils/challengeEdit.js` (`editModel`, `editFields`, `leaveModel`, `othersJoined`) | OFF |
| Invite, by `groups.js#inviteMode(space, myDid)`: `'public'` a Bluesky post that mentions them; `'add'` (a group you made) add them; `'link'` (an app-made group someone else made) pass its link on ("Only the person who made the group can add people. Someone they’ve added joins from its link."); none in a group host's group | `shareText#challengeInvitePayload`, `resolveDidToHandle`, `openBskyCompose`; `spaceStore#addMember`; `spacesView#groupDoneWords`; `friends/share.js#copyLink` (`challenge/InviteSheet.jsx`) | NET |
| Invited people with their level | `resolveDidToHandle`, `useUserLevel` | PDS, AV |
| Notes on a challenge | `hooks/useChallengeNotes.js` → `{ notes, loading, failed, refused, retry, retrying, busy, post }`: everyone's from the AppView (`loadEngagement`, public) or across the group (`readAcrossMembers`, space; a refusal is a failure, never "no notes"), yours at once (`postComment({ subjectCollection: TRACKER_COLLECTIONS.challenge })`); `utils/groupsNotes.js` | OFF, AV, BFF |
| Report a challenge | `openReport` | BFF |
| Start something together (`/friends/groups/new`): from a tracker or from scratch; name, emoji, description, dates, who it is for (a public challenge or a private group: one you can write, either kind, or a new one), invitees; then compose the invite. Create needs a connection only to make a new group or add people to one you made; otherwise the challenge and your joining it queue, and the done screen says members can open it once it syncs | `groups/NewChallenge.jsx`: `utils/groups.js#challengeFields` (over `challenge.js#templateFromTracker`), `draftBlocker`, `groupChoices`, `createNeedsNet`, `createNetWords`, `takePartWords`, `inviteMode`; `createChallenge`, `joinChallenge`, `joinChallengeByClone`; `spaceStore#useWritableGroups`, `createGroupSteps`, `addMember`, `loadSpaceLabel`; `spacesView#pickedGroupLead`; `useActorSearch` | OFF, NET |
| New group (`/friends/groups/new-group`): name, about, people; made step by step and finished from where it stopped (`failed`, `pending`); after a failed create it lists your groups again to tell a group that wasn't made from an answer that was lost; where spaces don't work, why | `spaceStore#createGroupSteps`, `refreshSpaces`, `getSpaceState`; `spacesCreate.js#groupMembersToAdd`; `spacesView#newGroupProblem`, `newGroupWhy`, `afterFailedCreate`, `halfMadeWords`, `groupRowWords`, `spaceGate` (`groups/NewGroup.jsx`, made over the network, not queued) | NET |
| Bound tracker not public: say past entries keep their old visibility | §2.3 note | |
| Signed out (a public page, both addresses): the hero, Standings (honest while the AppView is dark), the people it invites and the invite-only line, the notes read only (no field, no per-note More, no line under them). No Share, More, sync words, foot, Invite or "Join it to add a note.", and none of its sheets. On a phone the page no longer fills the screen (the public foot follows it); on desktop a rail holding only Invited takes that card's heading as its name. A challenge that can't be shown offers "What is [App name]?" (left out where the back slot is that link) in a visitor's words, never Remove; one in a space says it can't be shown. The tab: "<name> · [App name]" ("Challenge · [App name]" until it shows) | `useChallengeBoard`; `Notes` (`poster` false); `JoinSheet`, `InviteSheet`, `EditSheet` and the confirm sheet not mounted; the maker's `useProfiles` read (only for Report's words) skipped, and the loading test doesn't wait on the store; `.screen` dropped; `usePublicBack(null)` handed to `SolidHero` as it comes; `Unavailable`, `UnresolvedLink`; `useChallengeRecord`'s `members`; `useDocumentTitle` | PDS, AV |

### 6.12 You and settings (P5.5 and Phase 6)

| Capability | Calls | Mode |
|---|---|---|
| Profile head, edit profile (picture, name, About you, import from Bluesky) | `effectiveProfile`, `saveProfile`, `uploadBlobImage` (NET), `importBskyProfile` (NET); `hooks/useProfileDraft.js` (`you/EditProfile.jsx`) | OFF, NET |
| Your own supporter badge beside your name | `hooks/useSupporters.js#useIsSupporter`, `useSupportInfo` | AV, BFF |
| Level card with your check-in streak, badges (on desktop in a rail beside Settings) | `useLeveling`, `hooks/useYouStreak.js`, `hooks/useYouRail.js`; `utils/youSettings.js#levelCardProps`, `badgeGallery`, `streakNote` | OFF |
| Achievements: level, XP to next, badges, equip, how XP was earned | `useLeveling`, `youSettings.js` (`levelCardProps`, `badgeGallery`, `xpRows`, `xpDifferenceWords`), `equipBadge`, `BADGES`; someone else's level words `levelText.js#levelWords` | OFF |
| Followers and following, under the name and handle, each linking to `/profile/<you>/followers` or `/following` | `hooks/useYouFollows()`: following is `follows.length` (a 0 only once `useOwnRecords()` is `known`); followers is `loadFollowCounts` less `loadFollowerDids` in the block set, printed only once the AppView is proven live or the count is above 0, else the bare noun | OFF, AV |
| Notifications: list by day, mark all read, open the subject, unread badge (P6.11) | §3.5; `utils/notifications.js` (`targetFor`, `groupByDay`), `utils/youNotifications.js` | AV |
| Leaderboard (P6.16) | `hooks/useLeaderboard.js` (`loadLeaderboard`, `getProfiles`; `failed`, `settled`) | AV |
| Check-ins · N (spec §10.9), pause check-ins | §6.3 | OFF |
| Default visibility (D-6) | `setDefaultVisibility` | OFF |
| Who can like and reply by default; apply to all | `setDefaultEngagement`, `applyEngagementToAll` | OFF |
| Show my streak on my profile (D-10) | `setShowStreak` (`preferences.showStreak`, D-16) | OFF |
| Keyboard shortcuts on or off (spec §8) | `checkinDevice.setKeyboardShortcuts` (this device, D-17) | device |
| Theme: System, Light, Dark | `hooks/useSettingsTheme.js`: `setTheme`, `savePreferences({ theme })` | OFF |
| Haptics (where supported) | `setHaptics`, `isHapticsSupported` | OFF |
| Blocked accounts (a row's shape while a snapshot's load is on its way and it holds no blocks; "Your blocks didn't load" after a failed load) | `blocks`, `getProfiles`, `unblockUser`, `useOwnRecords` | OFF |
| Private spaces and groups (`/settings/spaces`): whether spaces work here and, when not, which gate failed in plain words, with Check again only where a check could change it; Just you (your personal space, made on demand, and its first few trackers); Groups of both kinds, sorted as Groups and challenges, a closed one saying so, no member count from a read in part; the group host lookup on or off (what it tells which host beside it); how many trackers this device still shows from spaces it can't read now; the alpha sentence, the wide-grant line under `SPACE_SCOPES=wildcard`, then `notEncrypted` once. "No groups yet." only once `ownListing` is `'ready'`, else a loading row or "Couldn’t load your groups." with Try again; with rows shown and your own listing out, "Couldn’t load all your groups, so some may be missing." under them with Try again, kept while it reads (`groupsListShort`, `listingShown`) | §2.20; `settings/Spaces.jsx` over `hooks/useSpaceSettings.js` → `{ gate, personal, groups, hosted, lookup, setLookup, lookUpWords, wildcard, recheck, said, checking, makePersonal, making, online }` (`spaceStore#refreshSpaces({ force: true })`, `ensurePersonalSpace`, `setHostedLookup`); `spacesView#spaceGate`, `recheckWords`, `groupsListState`, `groupsNoteLead`, `spacesGroupLine`, `heldKind`, `heldSpacesLine`, `hostedLookUpTitle`, `hostedReadWords`, `wildcardWords`; `groups.js#sortGroupRows` | NET |
| The Private spaces row's value: "Just you", "2 groups", "Not available" (nothing while the check is out or had no answer); on You only where spaces work | `spacesView#spacesRowValue(useSpaces())` (`settings/SettingsRows.jsx`) | |
| Auto-share switch for every tracker | `setAutoShareEnabled` | OFF |
| Supporters: monthly or yearly checkout, manage, Patreon, status, return toast (P6.15). The sheet reads the status again as it opens ("Checking your supporter status") and offers Monthly and Yearly only once it is known; no answer says "Your supporter status didn’t load." with Try again, announced once per failed read | §3.11; `hooks/useSupportInfo.js` (`known`, `retry`, `beginCheckout`), `useSupportReturn`; `utils/youSettings.js#supportOfferState`, `SUPPORT_UNKNOWN_WORDS` (`settings/SettingsRows.jsx`) | BFF |
| Invites (`/settings/invites`): share or copy your link, post the invite, how many joined, the ladder; accept or decline an invite (P6.15) | `settings/Invites.jsx`: `hooks/useReferralStats.js` (`readReferralCount`), `utils/referrals.js#invitesModel`, `shareText#referralInvitePayload`, `openBskyCompose`, `screens/friends/share.js`; the invite prompt `hooks/useReferralInvite.js` (`settings/ReferralSheet.jsx`, first run's profile step): `acceptReferral`, `declineReferral`, `followUser` | AV, NET, OFF |
| Download my data (P6.17) | `exportAllJson(state)` over `exportDocument` (every record kind), `downloadFile` | |
| Agent access, a row on the Settings page opening `screens/settings/AgentSheet.jsx`: copy the instructions, download `SKILL.md`, how many trackers they name (never one in a space; the note says how many are left out and where: "Your tracker in your private space isn’t in them, because what an agent logs is public." / "…in a private group…" / "…in a group…" / "Your 3 trackers in your private space and groups aren’t …"; `agentSpaceWords` is given the trackers, `spaceTrackersLeftOut(trackers)`) | `buildAgentInstructions`, `buildSkillFile` through `downloadFile`, `loggableTrackers`, `spaceTrackersLeftOut` with `utils/youSettings.js#agentSpaceWords`; `resolvePdsEndpoint` best effort, capped at 4 s (without it the file says how to resolve the PDS) | PDS |
| About: version, updated, check for a new version | `getVersionInfo`, `relativeTime`, `checkForUpdates` | |
| Replay first run | `openOnboarding()` | |
| Signed in as, sign out | `session`, `logout` (it resets the stores itself, §1.1; `settings/SignOut.jsx`) | |
| Colour schemes, handedness, tab order | dropped (D-12; D-23 dropped schemes as an invite reward too, §4.1) | |

### 6.13 First run (P6.2)

`screens/onboarding/FirstRun.jsx`, three steps in its own state (Back and Next
never lose an answer):

| Capability | Calls | Mode |
|---|---|---|
| 1. Ideas (D0a): what to keep track of, from the ideas or typed | `onboarding/IdeasStep.jsx` over `utils/firstRunIdeas.js` (`IDEAS`, `ideaGroups`); a typed one `customIdea`, `findIdea` | |
| 2. You: how friends see you (use Bluesky, import and edit, or start fresh), and a pending invite (accept, with an optional follow, or decline); left out on a replay that already has a profile and no invite | `onboarding/ProfileStep.jsx` with `hooks/useReferralInvite.js` (`pendingReferrer`, `acceptReferral`, `declineReferral`, `getProfiles`); `FirstRun.jsx` reads `firstRunProfile.js#probeBskyProfile` (NET) and holds the draft (`useProfileDraft`) | OFF, NET |
| 3. Setup (D0b): when to check in, and who sees each one | `onboarding/SetupStep.jsx` (`firstRun.js#CHECKIN_TIMES`, `checkinSetup.js#PRIVACY_LINE`, `reminders.js#deviceReminds`); `FirstRun.jsx`'s `firstRun.js#planCheckins`, `startTimes`, `startVisibility` | |
| Finish ("First check-in", "Not now", or "Done" with no check-in): the profile, the trackers, the Morning and Evening `times` check-ins with this device's times, then done | `commitOnboardingProfile` with `profileWrite`; `seedOnboarding([item], [])` for each of `seedItemsFor(…)`, one at a time, skipping ideas already tracked or seeded by an earlier try; `createCheckin` (or `updateCheckin` on a replay), `setCheckinDevice` (`checkinWrites`, `deviceTimesWrite`); `completeOnboarding()`; it opens the check-in, Home, or the shared link first run opened on (a replace carrying `nav.js#keepVisit`, §5.7) | OFF |
| Who sees what: D0b's "Who can see each one", no more (no "How your data works" disclosure); the three visibility words with the not-encrypted sentence are the landing's alone (`screens/landing/DataLevels.jsx`) | copy | |
| Stays open while trackers seed | latch with `openOnboarding()` on mount; `closeOnboarding()` at the end | |

### 6.14 Landing and sign-in (P2.10, P6.1)

| Capability | Calls | Mode |
|---|---|---|
| Handle field with suggestions (2+ characters, 220 ms) | `useActorSearch` over `searchActorsTypeahead(q, 6)` | PDS |
| Sign in; empty submit focuses the field; show `authError` | `login(handle, { redirectPath })`, the path from `returnPathFor` (§5.2) | NET |
| Create an account: pick a host | `PDS_HOSTS`, `login(host.host, { redirectPath })` | NET |
| Sample week (P6.1), drawn at the Sunday evening on or before the visit, as a board (P7.5): the headline's tile, the tiles in `LANDING_TILES` order (`utils/boardTiles.js#tileModel`) and the challenge's standings (`LANDING_CHALLENGE`) | `landingModel(now)` over `buildLandingWeek(landingMoment(now))` → `{ moment, sample, tiles, challenge }` | |
| Landing words: the headline, "Sign in with Bluesky, or any account on the AT Protocol.", the Sample line, How your data works (`screens/landing/DataLevels`) | copy, typed in `screens/landing/Landing.jsx`: the headline is the same words as `constants/app.js#APP_TAGLINE`, but it isn't imported, so a new tagline is two edits | |
| The public pages' bar (P6.19): Create an account and Sign in, links carrying the page (`state.from`), the foot on a phone and a banner with the brand on desktop | `app/PublicBar.jsx` in `app/PublicLayout.jsx` (§5.7); `returnPathFor` | |
| What a signed-out address draws: the landing, Create an account, a public page, else the sign-in at that address, which returns there | `app/gate.js#signedOutView`, `app/nav.js#publicPageOf` (§5.2, §5.6) | |
| Create an account's own Sign in: always `/sign-in`, carrying `from` (a public page draws itself at its address, not the sign-in) | `screens/auth/CreateAccount.jsx` | |
| A link carrying `?session=&did=` without this browser's nonce signs nobody in | `oauth-client-backend.js#initialize` (§5.7) | |

### 6.15 App-wide

| Capability | Calls | Mode |
|---|---|---|
| Running clock anywhere: elapsed, the category, Stop, open its tracker (P6.4) | `app/RunningClock.jsx`: `useClock`, `useTrackers` (its tracker), `stopClockWithToast`, `setClockCategory`; a space clock says "Only on this device" (`isLocalClock`); on a tracker whose group is closed to you the category is words, not a select, and Stop still works (`spacesView#closedLockOf`, §2.8) | OFF |
| Double-stop toast and resolve | `useTimerConflicts` (§5.3), `resolveTimerConflict` on the tracker's page | OFF |
| Level-up toast | §5.3 | OFF |
| Goal-met and streak celebrations | §5.3 | |
| Sync status, held private changes by why | `useSync`, `app/SyncStatus.jsx` over `app/syncWords.js` and `syncStore#heldWords` (§5.3) | |
| Report and block from any person, tracker, entry, reply, note or challenge (P6.12; never signed out, where `reportItem` has no viewer, §5.7) | `openReport` target `{ type: 'account' \| 'tracker' \| 'entry' \| 'comment' \| 'challenge', did, uri?, collection?, handle?, name?, label?, noun? }` (`noun: 'note'` for a note on a challenge; menus build it with `screens/moderation/items.jsx#reportItem`), `submitReport`; Block through `screens/moderation/block.js#blockWithUndo` (`blockUser`, Undo, focus to the toast's Undo), its words `utils/moderation.js#blockWords`, a person named by `personWords` | BFF, OFF |
| Bluesky composer: edit message, remove mentions, link card, copy link, post, skip on first run (skips that one post only; only a post marks the tracker shared) (P6.14); anything in a space is refused a second time, with a toast by where it is ("That’s in a private group, so it isn’t posted to Bluesky.") | `app/Composer.jsx` over `hooks/useBskyCompose.js`: `sendComposedPost`, `markTrackerShared`; `richtext.js#postBudget`, `hostOf`; `utils/shareCompose.js` (`composeBlocker`, `spaceRefusedToast`, `payloadPlace`) | NET |
| Empty, loading, error, offline, syncing states (P6.18) | `status`, `retrying`, `loadedAt`/`settledAt` (`trackerPage.js#missingState`, `screens/shared/LoadNotice.jsx`, `screens/shared/MissingRecord.jsx`), `refused` (`wasRefused`, `useClaimRefused`), `useOwnRecords`, `useLoadRetry`, `useLoadErrorCard`, `useRetryFocus`, `screens/friends/ReadFailed.jsx`, `useFriendsAppView`, `useSync` and `app/syncWords.js` | |
| An overlay that can't open (offline, its code not cached) | `app/OverlayHost.jsx`'s error boundary closes it with a toast (§5.3) | |
| Focus after a route change, and back to the opener on Back | `app/useRouteFocus.js` (§5.3) | |

---

## 7. Salvage list for P2.11 (done)

P2.11 moved this logic out of the legacy UI before deleting it, with its
behaviour unchanged except for the bugs noted (plan session log, 2026-10-19).
The tables stay as the record of where each piece went and where it came
from: the "From" files are deleted, and code comments that say "salvaged from
X (data-map §7.1)" point here. What each module exports now is in §4 and the
check scripts (`check-tracker-models.mjs`, `check-social-models.mjs`).

### 7.1 Pure modules (`src/utils/`)

| Destination | Functions | From |
|---|---|---|
| `dates.js` | `dayKey`, `parseDayKey`, `dayName`, `isoWeek`, `weekWindow` (the week branch of `windowFor`: `{ start, end, cols: [{ key, label, long, short, today, future }] }`), `shiftWeek` (from `shiftAnchor`), `weekDays(now)`, `dateToIso`, `isoToDate`, `plusDays`, `hhmm`, `shortDate`, `groupByDay` | `timeline.js`, `soloView.js`, `soloBodyView.js`, `CreateChallengeSheet.jsx`, `CreateTrackerSheet.jsx` |
| `duration.js` (existing) | `hoursMins` (`0:42`), `hoursSpaced` | `timeline.js` |
| `readings.js` | `trackerReading` (was `timeline.formatReading`: `3 of 8 today`, `14.2 of 20 km`; rename), `entryText` (export it), `runningTotal`, `notYetToday`, `soloFigure`, `figureFor`, `weekNumberFigures`, `quickInputFor` (was `laneInputFor`), `pickerBounds` (merge `laneScrub`, `QuickLogSheet` value bounds, `HistorySheet#pastBounds`, the `NumberEntryBar` span rule and exact typed capture), `fmtReal`, `fmtShort`, `itemReading` (AppView item) | `timeline.js`, `homeView.js`, `soloView.js`, `NumberDetail.jsx`, `NumberEntryBar.jsx`, `profileView.js`. Several have no screen caller now (`notYetToday`, `soloFigure`, `quickInputFor`): the screen models in §4.5 replaced them |
| `kept.js` | `paceFor`, `keptOnDate` (fix: a project with linked steps reads `m.done`, which linked rows never carry; use `projectMilestoneStatus`), `keptOn`, `ledgerRows` (transpose to one row per tracker; keep the hidden per-cell text) | `timeline.js` |
| `trackers.js` | `groupTracks`, `archivedTracks`, `matchesQuery`, `folderWords`, and the group-descriptor filter made explicit (`isSpaceDescriptor`, `trackerFolders`, §1.2) | `homeView.js` |
| `goalText.js` | `goalLine(goal, scale, substrate)`, `goalClause`, `specLine`, `runOut`, `goalWords`, `paceWords`, `readTarget` | `mt/spec.js`, `soloView.js`, `trackSettingsView.js` |
| `goalForm.js` | `goalFormFrom(goal, ctx)` and `goalFromForm(form, ctx)` (was `initForm`/`build`: time h:m to seconds, scaled targets, sum period and scope, mean period and rolling window, start value, deadline as local midnight, streak cadence and forgiving rate, limit), `reachAggFor`, `defaultAgg`, `PER_DAY`, `resolveBinding`, effective scale/unit/bounds, `bindingOptions`, kind labels | `GoalParamsForm.jsx`, `GoalPicker.jsx`, `GoalFieldBinding.jsx` |
| `trackerDraft.js` | `EMPTY_DRAFT`, `buildFields(draft)` (**the only producer of `createTracker` fields**), `blockerFor`, `withDefaultGoal`, `presetFor`, the apply-preset rule, `draftFromSpec`, `specReadBack`, `emptyPreset`, `serializePresets`, `deserializePresets`, `cleanRating` (max 16 named steps), `serializeMilestones` (linked rows never carry `done`), category rules (max 64, 40 code points, unique, no blank), `NOTE_PRESET`, `OPTION_GROUPS` (minus `mark`), `optionForPreset`, `summaryLine`, `previewReading`, `namePlaceholder`, `previewPace` (keep `pace` and `label`, drop `y`), the all-time-goal rule | `CreateTrackerSheet.jsx`, `PresetEditor.jsx`, `RatingRangeEditor.jsx`, `ProjectMilestoneBuilder.jsx`, `TimeInputConfig.jsx`, `TimeConfigSettings.jsx`, `createView.js`. Merged since: `draftFromPreset` replaced `buildPresetFields` |
| `dataset.js` | schema: `FIELD_TYPES`, `newField` (the draft row `gamePresets` emits), `slug`, `serializeFields`, `numericFieldKeys`, `detailOf`, `fieldsToRows`, `rollupsToRows`, `isValidExpr`, `serializeRollups`, `ratingOptions`, `SELECT_AT` (12); rows: `draftToFields`, `rowToDraft`, `blankDraft`, `fieldDisplay`, `fieldFigure`, `fieldHead`, `fieldKeyLine`, `rowLine`, `namingField`, `rollupAstsFor`, `astVars`, `rowRollup`, `bestPerField`, `bestByName`, `newestFirst`, `NUMERIC_FIELD_TYPES` (settled: with `toggle`; `MEASURE_FIELD_TYPES` without), weekly volume and headline measure, table vs line (4 columns) | `StructuredFieldBuilder.jsx`, `RollupEditor.jsx`, `StructuredSchemaSettings.jsx`, `FormComposerSheet.jsx`, `soloBodyView.js`, `StructuredDetail.jsx`. Required fields added since (`missingRequired`) |
| `spec.js` | `serializeSpec`, `specItems`, `parseSpec` (known lossy for games, projects, share and guardrails; unreferenced since paste-a-spec was dropped, §7.4) | `components/mt/spec.js` |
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
| `folders.js` (unreferenced, §7.4) | member reorder that keeps hidden (archived) slots; keep challenge URIs | `FolderSheet.jsx` |
| `completions.js` | the goal-met, project-complete and streak-milestone diff | `GoalWatcher.jsx` |
| `num.js` (unreferenced, §7.4) | `clamp`, `snapToStep`, `ratio`, `pct`, `pctStr`, `initials` | `components/mt/num.js` |
| `permalinks.js` | `splitAtUri`, `recordUri`, `recordPathForUri`, `parseRecordRoute`, `composerForCollection`, `isFlowPath` (rewritten for the new flows) | `sheetRoutes.js` |
| `presetShape.js` (unreferenced, §7.4) | `shapeOf(preset)`, `personaShape(persona)` | `onboarding/MiniLane.jsx` |
| `services/reportService.js` (existing) | `SUBJECT_LABEL` (renamed: `league` to challenge, `mark` to entry) | `ModerationSheet.jsx`, `ReportSheet.jsx` |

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
| `useNumberEntry(tracker, entries)` (unreferenced, §7.4) | the amount picker state and the sum-goal write | `NumberEntryBar.jsx` |
| `useArmedClock()` (unreferenced, §7.4) | running, else last used, else the only time tracker | `TracksTransport.jsx`, `ClockBar.jsx`, `ChooserPage.jsx` |
| `useConnectionEditor(tracker, { onSaved, entryCount })` | `editableConnection` on begin, `connectOffer`/`sourceLocked`, `connectionBlocker` (`blocker`), `cleanConnection`, `updateTracker` (a first connection's input method, unit and precision), `connectTracker`, then `backfillWithFeedback`; `useConnectionForm({ connection, scale, connectedAt })` is the form's reads (repo collections, sample fields, the debounced preview) | `TrackerSettings.jsx` |
| `useCricketTurn(session)` | pending marks to field values, thrower swap | `CricketGrid.jsx` |
| `useStableRowIds(list)` | stable row ids for string arrays | `VocabularyEditor.jsx`, `CategoryEditor` |
| `useElementWidth(ref)` | ResizeObserver width | `charts/useChartWidth.js` |
| `useMinute()` | minute tick | `profile/useMinute.js` |
| `useEscapeClose(fn)` (unreferenced, §7.4) | capture-phase Escape (or fold into `Sheet`/`Dialog`) | `settings/useEscapeClose.js` |

### 7.3 App and screens

| Destination | What | From |
|---|---|---|
| `app/effects/useBoot.js` + `app/Shell.jsx` | init calls, the gate order, scroll and focus on route change, the skeleton boot | `Layout.jsx` |
| `app/effects/*` | §5.3 | `RouterBridge.jsx`, `SettingsSync.jsx`, `LevelWatcher.jsx`, `GoalWatcher.jsx`, `ReconcileTimerWatcher.jsx`, `CelebrationOverlay.jsx`, `Toaster.jsx` |
| `app/RunningClock.jsx` | the running-clock strip | `RunningClockChip.jsx` |
| `app/SyncStatus.jsx` | sync words | `mt/Status.jsx` |
| `app/nav.js` | the `open*` names and argument shapes worth keeping, `openPastEntry`'s substrate dispatch, back-or-replace (`location.key !== 'default'` → back, else replace with a fallback) | `state/uiStore.js`, `hooks/useClosePage.js` |
| `app/overlays.js` | the log sheet, the composer and report (their hints became in-memory payloads); the reconcile timer became a card on the tracker's page and space members the group's page | the hint-only pages |
| `screens/auth/` | `/sign-in` and `/create-account` handling, `authError`, the host chooser | `Login.jsx`, `SignInForm.jsx`, `PdsHostChooser.jsx` |
| `screens/onboarding/` | latch open on mount, `close()` = `completeOnboarding()` + `closeOnboarding()`, the seeding input shape, the referral prompt | `onboarding/Onboarding.jsx` |

Deliberately dropped: all mark and lane geometry (`marksFor`, `optionMarks`,
`previewMarks`, `paceLineY`, `hourSpan`, `monthWindow`, `MiniLane` drawing),
the Log and Ledger screens (D-4), the Mark page and its editor, chooser pages,
focus mode, view-transition direction, handedness and tab order (D-12), the
Multitrack copy.

### 7.4 Unreferenced salvage (kept; nothing in the app imports it)

These modules are reached by no import from `src/main.jsx` (an esbuild walk,
lazy screens included; checked at the commit at the top of this file). They
are kept for the reason given, and the check scripts bundle them so a broken
import shows: `scripts/check-tracker-models.mjs` imports `utils/num.js`,
`utils/folders.js` and `utils/spec.js` and bundles `useNumberEntry` and
`useArmedClock`; `scripts/check-social-models.mjs` imports
`utils/presetShape.js` and bundles the rest through its `SALVAGE` array. Take
a module off once a screen imports it, or delete it with its checks.

| Module | Why it's kept |
|---|---|
| `constants/features.js` | the profile banner flag (`SHOW_PROFILE_BANNER`, false: the banner is hidden in the view and the editor) |
| `hooks/useEscapeClose.js` | a capture-phase Escape; fold into `Sheet`/`Dialog` or delete |
| `hooks/useKeyboardInset.js` | `--kb` on `<html>`, if a screen needs cards above a phone keyboard |
| `hooks/useArmedClock.js` (and `utils/clock.js#armedClockTracker`) | "Start the last clock" (§6.5, a gap) |
| `hooks/useNumberEntry.js` | the legacy amount picker's state (the log sheet uses `trackerPageLog.js`) |
| `utils/folders.js` | the legacy member reorder (`boardGroups.js#moveMember` replaced it) |
| `utils/num.js`, `utils/presetShape.js` | no caller |
| `utils/spec.js` | paste-a-spec, dropped from New tracker and settings |

The modules this table listed before P6 now have importers and left it:
`constants/emojis.js` and `utils/emojiSearch.js`
(`tracker/settings/DetailsFields.jsx`), `hooks/useElementWidth.js`
(`home/Home.jsx`), `hooks/useSpaceLeaderboard.js` (`hooks/useGroups.js`),
`hooks/useWakeLock.js` (`tracker/game/GameParts.jsx`),
`services/discoveryService.js` (`hooks/useFriendsDiscover.js`),
`utils/exportData.js` (`tracker/settings/MoreSection.jsx`,
`settings/SettingsRows.jsx`, `settings/AgentSheet.jsx`), `utils/pace.js`
(`utils/projectSteps.js`), and `utils/agentInstructions.js`
(`settings/AgentSheet.jsx`). `check-social-models.mjs`'s `SALVAGE` array
now holds only modules from the table above (`constants/features.js`,
`hooks/useEscapeClose.js`, `hooks/useKeyboardInset.js`).

---

## 8. Couplings the swap broke (resolved)

Kept code that imported something the swap deleted or changed. P2.11
resolved every row as its "Resolve" column says (plan session log,
2026-10-19), P7.2 the `api/og.js` and `api/share.js` row; the table stays as
the record, and code that cites data-map §8 points here. Navigation now is
`app/nav.js` (`go`, the `open*` movers, `goBack`/`useBack`, `tabForPath`,
`flowOf`, `recordTarget`); overlays are `app/overlays.js` (`openOverlay`,
`openLogSheet`, `openReport`, held during a check-in).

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

Imports to preserve that cross module boundaries:
`state/notificationStore.js` reads `trackerStore.blockedDids()`;
`hooks/useSpaceLeaderboard.js` reads `trackerStore.spaceOf`;
`services/notificationService.js` uses `feedService.loadBlockExclusion` and
`hooks/useOwnRecords.js#ownRecordsNow` (a service importing a hook module, as
`feedService` does with `useUserLevel.js#primeUserLevels`);
`state/trackerStore.js` subscribes to `spaceStore` and imports `shareStore`,
`syncStore`, `toastStore`, `outbox`, `checkinDevice` and `uiStore` (and
`utils/spacesView.js#groupRefusedWords` for the closed-group toast);
`state/spaceStore.js` reads `services/spaceService.js`, never
`trackerStore`, and imports `toastStore`, `syncStore#getSync`,
`oauth-client-backend.js#normalizeCapabilities`, `utils/spacesCreate.js` and
`utils/spacesView.js#addAppRefusedWords`; `utils/homeModel.js` and
`utils/boardTiles.js` import `utils/spacesView.js#spaceRowWord`;
`state/checkinDevice.js` imports `services/pushService.js` (sign-out drops the
push subscription). `state/` never imports `app/`.

**The `open*` helpers of the legacy `state/uiStore.js`.** Every one navigated
to a page (`pathForSheet`) and passed what it knew as `history.state.hint`,
which was gone when the page opened cold. `app/nav.js` kept the names worth
keeping (`openCreate`, `openNotifications`, `openAchievements`,
`openEditProfile`, `openBlockedAccounts`, `openActivity`, and as aliases
`openDetail`, `openHistory`, `openChallengeDetail`, `openUserProfile`,
`closeSheet`); the last column says where each went.

| Helper | Path | Hint | Legacy callers | Concept D (as built) |
|---|---|---|---|---|
| `openCreate()` | `/trackers/new` | | TrackersView, QuickLogSheet, TracksTransport | `nav.openCreate` → `/trackers/new` |
| `openQuickLog()`, `openQuickLogEdit()` | `/quick-log`, `/quick-log/edit` | | LogView, TracksTransport, ProfileView; QuickLogSheet | dropped (Mark is gone; `/quick-log*` redirects `/`) |
| `openFolder(uri = null)` | `/folder/new`, or the folder's permalink | `uri` | TrackersView, TrackerSettings | no folder screen (D-13): `trackers/FolderTools.jsx` on Trackers (§2.6) |
| `openChallengeCreate(uri = null, { invite } = {})` | `/challenges/new` | `uri` (source tracker or challenge), `invite: { did, handle }` | ChallengesView, ChallengeDetailSheet, profile/ProfileActions | `nav.openNewChallenge` → `/friends/groups/new` |
| `openChallengeDetail(uri)` | the challenge's permalink | `uri` | ChallengesView, NotificationsSheet | `nav.openChallenge` → `/challenge/:did/:rkey` (alias `openChallengeDetail`) |
| `openNotifications()` | `/notifications` | | ProfileView | `nav.openNotifications` |
| `openBskyCompose(payload)` | `/compose` | `payload` (§2.19) | trackerStore (3 sites), DashboardWidget, InsightsView, ChallengeDetailSheet, ReferralSection; CreateChallengeSheet navigates there itself through `pathForSheet` | the registry: `state/uiStore.js` → `app/overlays.js#composeHandler` → `app/Composer.jsx` |
| `openDashboardEdit(uri = null)`, `openWidgetEdit(dashboardUri, uri = null)` | `/insights/report`, `/insights/chart` | `uri`, `dashboardUri` | InsightsView | the board's sheets on `/trackers/board` (`screens/boards/`, D-4) |
| `openDetail(uri, { replace })` | the record permalink | `uri` | 11 components (TrackersView, TrackerSettings, ChallengesView, ChallengeDetailSheet, NotificationsSheet, ProfileView, RunningClockChip, HistorySheet, LogDetailSheet, LogEntryActions, QuickLogSheet) | `nav.openTracker` (alias `openDetail`) |
| `openHistory(uri)` | `…/history` | | NumberDetail, LogDetailSheet, LogEntryActions | `nav.openTrackerHistory` (alias `openHistory`) |
| `openActivity(uri, item = null)` | `/activity/:did/:rkey` | `item` (the feed row) | FeedView, FeedActivityCard, NotificationsSheet | `nav.openActivity` |
| `openUserProfile(did, actor = null, tab = null)` | `/profile/:did[/:tab]` | `actor: { handle, displayName, avatar }`, `tab` | 10 components (FeedView, FeedInspector, NotificationsSheet, UserProfileBody, ProfileView, PeopleSearch, LeaderboardView, BlockedAccountsSheet, ChallengeDetailSheet, SpaceLeaderboard) | `nav.openProfile` (alias `openUserProfile`) |
| `openLogComposer(uri, rkey)`, `openFormComposer(uri, rkey, { from })`, `openTimeEntry(uri, rkey)`, `openScorecard(uri, rkey)` | `…/log` (`composerForCollection` picks the composer by NSID) | `rkey` (edit that entry), `from` (repeat a row) | the solos and their foot (`solo/SoloFoot`, StructuredDetail, TimeDetail, ClockBar, GameDetail), LogDetailSheet, LogEntryActions, QuickLogSheet (the composer pages read the hint; they don't call these) | `app/overlays.js#openLogSheet` (§6.4); a live match is played on the tracker's page |
| `openLog(item)` | `/log/entry` | `item` | ListDetail, LogDetailSheet, LogEntryActions | dropped; review and delete live in History and the journal (§2.3) |
| `openModeration(target)`, `openReport(target)` | `/moderate`, `/report` | `target` (§6.15) | ModerationMenu, ModerationSheet, profile/ProfileActions | `app/overlays.js#openReport`; Block through `screens/moderation/block.js` |
| `openBlockedAccounts()` | `/settings/blocked` | | ModerationSection | `nav.openBlockedAccounts` |
| `openSpaceMembers(space)`, `openCreateGroup()` | `/settings/spaces/members`, `/settings/groups/new` | `space` | SpacesSection, ChallengeDetailSheet | a group's page (`?group=`) and `nav.openNewGroup` → `/friends/groups/new-group` |
| `openEditProfile()` | `/profile/edit` | | ProfileView | `nav.openEditProfile` |
| `openAchievements()` | `/achievements` | | ProfileView, SettingsView, the LevelWatcher toast | `nav.openAchievements` |
| `openReconcileTimer()` | `/timer/reconcile` | | TimeDetail, the ReconcileTimerWatcher toast | the card on the tracker's page (Resolve opens it, §5.3) |
| `openPastEntry(tracker, { replace })` | number → `…/history`; time, list, dataset, game → `…/log`; project → its page | | ChooserPage | the log sheet's body by substrate (§6.4) |
| `openRecordChooser()`, `openPastEntryChooser()` | `/record`, `/log/past` | | TrackersView, LogView | dropped (the log sheet has its own picker) |
| `closeSheet(fallback = '/')` (alias `goBack`) | back when the app pushed the page, else replace with `fallback` | | none | `nav.goBack` (alias `closeSheet`), `useBack` |

The order P2.11 followed (each step left the app building):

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

## 9. Phase 1 lexicons

Shipped in P1.1 and P1.4. The lexicon files in `lexicons/` are the source of
truth (`npm run lint:lexicons`: `All 25 lexicons OK`); this section keeps the
drafts they were written from and the notes on what was decided, and says
where the shipped file differs. Lexicon changes stay additive (decisions.md).
Nothing validates records at runtime (the PDS doesn't know the namespace), so
every limit holds only if the UI enforces it.

### 9.1 `prompt` on all six tracker lexicons (D-1)

In `defs.main.record.properties` of `number`, `time`, `list`, `dataset`,
`game` and `project`, after `description`. Not required. As shipped:

```json
"prompt": {
  "type": "string",
  "maxLength": 1200,
  "maxGraphemes": 120,
  "description": "The question a check-in asks for this tracker, e.g. 'How far did you run?' (decision D-1). Optional; absent means the client words a question from the name. Public like the rest of the record, and editable anytime (it re-interprets nothing)."
}
```

Writes: `createTracker(substrate, { ...fields, prompt })`,
`updateTracker(t, { prompt })` or `setTrackerPrompt(t, text)`; clear with
`{ prompt: undefined }` or `''`. The store trims and clamps it to 120
(`trackerStore.PROMPT_MAX`). `copyTracker` copies it. The consumer stores it
in the `record` jsonb with no SQL.

### 9.2 `to.atpota.tracker.checkins` (singleton, D-1 and D-11)

File: `lexicons/to.atpota.tracker.checkins.json`. The draft below; the shipped
file adds `pauses: #pause[]` (at most 64, oldest first, a `#pause` being `{
start, end? }`) on the record and on each `#checkin`, so the days inside a
pause stay out of streaks after it ends, and its defs are `main`, `checkin`,
`pause`, `schedule`.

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

Decided in P1.1: `knownValues` (an open set) for `kind` and `period` rather
than `enum`, so a future kind doesn't make old validators reject records (the
older lexicons use `enum`); `days` uses ISO weekdays
(`iso = ((d.getDay() + 6) % 7) + 1`). First run (D0b) example:
`{ id: 'morning', name: 'Morning', trackers: [...], schedule: { kind: 'times', count: 1 } }`
and the same for `evening`, with `07:00` and `20:30` in device storage.

### 9.3 `to.atpota.tracker.checkin` (one per occurrence, D-2)

File: `lexicons/to.atpota.tracker.checkin.json`. The draft below; the shipped
file adds `entries: at-uri[]` (at most 128): the entries this occurrence wrote
for time, list, dataset and game answers, so the summary can edit or delete
exactly that one (D-19; a number answer is found by its day rkey).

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

The rkey helpers are `utils/checkin.js#occurrenceRkey(id, date, n)` (null for
an id, day or n the rkey can't carry) and `parseOccurrenceRkey(rkey)` → `{ id,
date, n } | null`, over `CHECKIN_ID_RE`-safe ids (`[a-z0-9][a-z0-9-]{0,31}`)
and `n` from 1 to 99; the store keeps its own copy (`occRkey`), so change both
together. The atproto record-key charset is `[A-Za-z0-9._:~-]`; ids are
restricted to `[a-z0-9-]`.

Parse from the end (anchored): an id may contain `-`. Longest rkey: 46
characters. Neither new record uses the field names `tracker`, `challenge` or
`subject`, so `inferSpace` never routes them into a space.

### 9.4 `preferences.defaultVisibility` (D-6) and the `theme` description (D-5)

Shipped in P1.4. The draft, after `defaultEngagement` in
`to.atpota.tracker.preferences` (the shipped description also says copies
follow it, D-20):

```json
"defaultVisibility": {
  "type": "string",
  "enum": ["public", "unlisted"],
  "default": "unlisted",
  "description": "Account-wide default visibility stamped onto NEW trackers when the create flow doesn't set one (decision D-6), like defaultEngagement. Absent = unlisted ('Off your profile'). A space is chosen per tracker, never as a default; a tracker created in a space is always unlisted. Personal UI setting; the consumer ignores this record."
}
```

The `theme` description as shipped (the enum is unchanged):

```json
"description": "Light/dark appearance: 'system' follows the device (prefers-color-scheme) and is the default when absent; 'light'/'dark' pin it (decision D-5). Older clients read 'system' as 'unpinned, by the local clock'; the enum is unchanged."
```

Stamping in `trackerStore.createTracker`: a visibility left undefined takes
`getDefaultVisibility()`, and a space forces unlisted after it (§2.4);
`copyTracker` drops the source's visibility, so a copy takes the default too
(D-20). `setDefaultVisibility(v)` and `getDefaultVisibility()` mirror the
engagement pair. The same record carries `showStreak` (D-16: "Show my streak
on my profile", public so other viewers' clients can read it).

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
`basis` and `fieldKey`, which the chart sheet writes today
(`utils/charts.js#TYPE_WORDS`, `widgetConfig`; §1.6). If game challenges stay
(§2.14), add `game` to `challenge.substrate` and `challengeParticipant.trackerKind`,
`scorecard` to `#template.inputMethod`, and `roundFields`, `scoring`, `format`,
`entryMode` and `resultMode` to `#template`; until then the UI leaves game
out of challenges (`utils/challenge.js#CHALLENGE_SUBSTRATES`).

### 9.6 Touch points and the questions settled

Done in P1.1 to P1.3: `TRACKER_COLLECTIONS.checkins` and `.checkin` (use the
keys, never string literals: the two NSIDs differ by one letter),
`trackerService.loadCheckins` and `loadCheckinRecords` (paged listRecords),
the store's slices (initial state, reset, `persist()`, the cold paint, `load()`)
and the §2.7 actions, and `exportData.exportDocument`. Unchanged on purpose:
`jetstream-consumer/src/collections.js` (a collection absent from
`COLLECTIONS` is ignored, so the AppView never indexes check-ins: P1.6),
`mcp/src/rkey.js`, the space declarations and `constants/spaces.js`, and the
SQL.

Volume: one occurrence record per occurrence forever (about 1,100 a year at
three a day). `listRecords` sorts by rkey (check-in id, then date) with no date
filter, so the store pages through all of them at load; they are cached in the
snapshot, and parsing stays cheap.

The open questions this section listed are settled as D-16 (the streak
setting on `preferences`), D-17 (keyboard shortcuts per device), D-18 (Monday
weeks), D-19 (`entries` on the occurrence), D-20 (copies follow the default
visibility) and D-21 (a yes/no "No" is a recorded 0) in `decisions.md`.

---

## 10. Verification tooling

### 10.1 The preview harness

`scripts/preview/shoot.mjs` (its `README.md` has every flag, target and
variant): the dev server spawn (vite with `VITE_BACKEND_URL=<origin>/__bff`,
so no CORS), the same-origin fake BFF (`/oauth/session`, `/oauth/login`,
`/oauth/proxy`, `/oauth/upload-blob`, `/spaces/read`, `/groups/host`, Stripe
and moderation stubs), the in-memory fake PDS (a new collection needs no
harness change: add rows to `fixture.records`; its DID document names a host
that answers `getLatestCommit`, so the head gate runs in shoots), the space
fakes (`--spaces`, `scripts/preview/spaces.mjs`: the October 29 alpha PDS,
`/spaces/read` with its one-record form and failure codes, `/groups/host`
and an Open Social host, over the backend's own `checkProxyCall`,
`validateReadRequest`, `buildCapabilities` and group host client), the
off-origin stubs (images as a 1×1 GIF, other DIDs resolve to nothing, and
Supabase unset so every AV read is empty unless `--social` lights a fake
AppView built from the consumer's own mapper), session and snapshot seeding,
the failure checks (any `console.error`, `pageerror`, the Vite overlay, an
empty `#root`, a failed step, a page that scrolls sideways), and the steps
and flags its README lists: the `--click`, `--type`, `--press`, `choose:`,
`--goto`, `--resync` (the `online` event, noting how often the head was
asked and how many public reads the load made) and `--absent` (a control
that must not show: an exact name, `~part` or `re:<pattern>`) steps; `--size phone|desktop|both|wide`,
`--theme`, `--os`, `--now`, `--clock`, `--tz`, `--variant`, `--all`,
`--expect`, `--expect-path` (the address a target must end at, compared
decoded), `--list` (print the names, paths and screen keys without
shooting), `--tag`, `--out`, `--keep`, `--verbose`; and state flags such as
`--logged-out`, `--booting`, `--offline`, `--preload`, `--cold`,
`--first-load`, `--appview`, `--pds error|hold[:<who>]` (the people's PDS
failing or held), `--fail-writes`, `--report`, `--stripe`, `--referral`,
`--referrals`, `--share`, `--bsky-profile`, `--unread`, `--spaces [words]`
(fixture words such as `invitee`, `refused`, `partial`, `cut`, `timeout`,
`budget`, `unreachable`, `returning`, `opened`, `own-challenge`, and at most
one gate: `not-granted`, `signin-refused`, `wildcard`, `pds-off`, `scope`),
`--groups error|hold|truncated|slow` and `--social`. Under `--spaces` the
shortcuts `space:<Tracker|Challenge>`, `group:<Name>` and
`space-entry:<Person>/<Tracker>` look the space fixture's records up. The run
fails on any `com.atproto.simplespace.*` call, an unfiltered `listSpaces`, a
proxy call or a `/spaces/read` or `/groups/host` request the real backend
would refuse, a public record that names a space, and a write into a group
closed to you.

Signed out (`--logged-out`, and `--all`'s signed-out rows) the people's PLC,
PDS and Bluesky answer from the social fixture with the AppView dark unless
`--social`; a public page's shot is `public-<name>`, any other address
`sign-in-<name>`. Until a step signs in, a BFF call that needs a session
answers 401 and is a failure, as is any write to the AppView or another
host. A step that signs in (the bar's Sign in, a handle, Enter) goes through
the fake `/oauth/login`, which answers 302 to the `redirect_uri` (its
`?signin=` nonce kept) with `session` and `did`; the run then waits for the
app again and checks it is `ready` at the starting address (or
`--expect-path`'s) with no trip params left.

React dev warnings print through `console.error`, so the UI must be
warning-free under StrictMode or every shot fails.

### 10.2 Readiness contract

A shot waits for `<html data-app>` to reach the gate phase the scenario
expects (`ready`, or `onboarding`, `signed-out`, `booting`), exactly one
`main#main[data-screen]` whose screen is past `loading` and `booting`, the
fake PDS to go quiet, and no `[aria-busy="true"]` region inside `<main>` at
the shot (noted, or a failure where the README says so). Every screen's root
is `<main id="main" data-screen="…">` with one `h1` (spec §4).

The frames say which side of the gate drew the page: `[data-shell="app"]`
(Shell and FocusLayout, `[data-layout="focus"]` for FocusLayout),
`[data-shell="signin"]` (the landing, the sign-in, Create an account) and
`[data-shell="public"]` (`app/PublicLayout.jsx`). Signed out on a public
page (`publicPageOf`) the harness wants `data-app="signed-out"`, exactly one
`[data-shell="public"]`, no `[data-shell="signin"]`, one visible "Sign in"
link to `/sign-in` and one "Create an account" link to `/create-account`,
the screen key `publicPageOf` names, no move off the address, and no busy
region at the shot (a failure there, not a note, unless `--appview hold` or
`--pds hold`); any other address signed out must be the sign-in's frame, and
signed in the public layout must never show.

### 10.3 Flags (added)

The flags this section asked for exist: `--now <iso>` (anchors
`buildFixture(did, now)` and pins the browser clock; the artboards' default
moment is `2026-10-18T20:20`), `--clock <iso>` (the browser clock only, for
D1b), `--variant <name>` (§10.4), `--theme` with the theme in the file name,
`--size wide` (1440×960 full page, as the DD renders), `--social`, and the
no-horizontal-scroll check. `--tz` sets the time zone for the fixture and the
browser context alike.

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
either run; generate them from the entries. Device state (the §2.7 keys):
morning 07:00, evening 20:30, mood window 10:00 to 20:00, Later empty.

Variants (the first seven; `scripts/preview/README.md` "Variants" lists the rest: `depth`, `double-stop`, `journal`, `dashboards`, `connected`, `no-trackers`, `all-archived`, `reminders-off`, `uncounted` (a `distinct` connection over the sync's cap, Artists heard), `undated` (a day from another field over the cap, Night walks)):

| Variant | Records | Shoots |
|---|---|---|
| `artboard` (default) | as above, no running clock, no Cribbage | D1, DD1, D4, D5, DD3, D6, D16 |
| `evening:<k>` | tonight's evening occurrence started 20:31 with the first k answered, no `finishedAt` | DD2 (k = 2), D2b (k = 3), D2c (k = 4) |
| `evening:done` | five answered, finished 21:14, Later holds Garden log | D3; with `--clock 2026-10-19T07:30`, D1b |
| `no-checkins` | no check-ins record, no occurrences | Home with no check-ins (P3.2) |
| `random-due`, `count` | mood unpaused with one waiting; a "Weigh in, twice a week" count check-in | P3.2 |
| `first-run` | no `onboardedAt`, no trackers, no check-ins | D0a, D0b |
| `legacy-extra` | plus Cribbage and a running clock on Reading | P6.4, P6.6 |

The fixture keeps `preferences.autoShareEnabled: false` and
`progress.claimedLevel: 99` (keeps the level-up toast off shots), and carries
`defaultVisibility: 'unlisted'` and `defaultEngagement: 'following'` (D16).
Under `--spaces` the personal space holds "Resting pulse" (not "Weight", which
clashes with the public one), the app-made group you made is D12's Morning
run crew, and the fixture adds groups of both kinds (Rainshadow riders on the
fake Open Social host among them); `scripts/preview/README.md` "The groups"
lists them and which word turns on each state.

Social seeds for `--social` (fake DIDs such as `did:plc:preview7friend7mira`):
Mira Okafor (Evening check-in 20:12: Run 8.4 km, Water 8 of 8, Meditate,
Reading 40m; note on Run "Canal loop, finally dry."; 3 likes, a reply from Sam
Lee; Level 14 Dedicated, 212 followers, 180 following), Jonas Berg, Sam Lee,
Ana Ruiz, Tomas Kral, Priya Nair, Ben Ortiz; challenges Autumn kilometres
(Jonas 58.3, Mira 52.0, You 47.6, Ana 31.0, Sam 22.4, Tomas 9.8; ends Sat 31
Oct), Read every day (in place of the legacy "September pages"), 100 km in
November, 8 glasses, 30 days. `scripts/preview/socialFixture.mjs` and the
README's `--social` section are the current list.

Artboard conflicts the fixture can't match, still not settled in `spec.md`:
Reading is 4h 31m in DD1 but 4h 10m in D5; "Read every day · 17 of 18 days"
contradicts two empty Reading days this week; D4 says "10 trackers" but lists
nine (Kitchen reno is the tenth, on the board only). The Mood labels follow
the artboards' Title case.

`fixture.mjs` carries a synchronous `node:crypto` copy of
`deterministicEntryRkey` and the TID layout; keep it byte-identical to
`src/utils/tid.js` (`check-checkin.mjs`'s parity group checks it). Because of
`node:crypto`, the fixture can't be reused in the browser dev gallery (P2.7)
without a port; `utils/landingSample.js` is the browser-safe sample.

### 10.5 The check scripts

`scripts/check-checkin.mjs` (P1.2) set the shape the others follow: `ok(cond,
what)` and `group(name, fn)` counters, a **pinned** `NOW = new Date(2026, 9,
18, 20, 20)` and `MON_AM = new Date(2026, 9, 19, 7, 30)`, records built in
their exact stored shapes, a final `check-checkin: N checks passed` or exit 1.
Its groups: rkeys, occurrences for each schedule kind, state, the queue,
Later, catch-up, streaks, the artboard week through `deriveGoalStatus`,
labels, determinism, and the fixture's rkey parity.

To run under plain Node, a model stays pure (no `localStorage`, `window` or
`import.meta.env` at module scope; device times, Later and `now` are
arguments), every relative import in its graph carries an explicit `.js`, and
seeded randomness uses an LCG with a seed hashed from `id + date`, the same in
the app, the fixture and the check.

The check scripts now: `scripts/check-checkin.mjs`, `check-checkin-flow.mjs`,
`check-checkin-setup.mjs`, `check-home.mjs`, `check-trackers.mjs`,
`check-tracker-form.mjs`, `check-tracker-models.mjs`, `check-timeprojgame.mjs`,
`check-journalboard.mjs`, `check-connection.mjs`, `check-friends.mjs`,
`check-groups.mjs`, `check-spaces.mjs`, `check-moderation.mjs`,
`check-sharing.mjs`, `check-referrals.mjs`, `check-reminders.mjs`,
`check-welcome.mjs`, `check-you.mjs`, `check-glyphs.mjs`,
`check-social-models.mjs`, `check-preview-social.mjs`, `check-shell.mjs`,
`check-store.mjs` (the store and outbox run whole against a fake PDS, an
in-memory IndexedDB and two tabs: connection sync, the clock, the outbox, the
snapshot, resync, sharing, boot, spaces), `cd backend && npm run check` (the
reminder schedule, the session lock and restores, the Stripe endpoints, the
space calls, `/spaces/read` and the group host), `cd jetstream-consumer &&
npm test`, and
`scripts/design/check-tokens.mjs` (contrast of every token pair in both
themes, no hex outside `tokens.css`, the pre-paint script in step) and
`check-controls.mjs` (keyboard, focus and targets in the gallery). There is
no npm script that runs them all; run the ones covering what you touched.

`scripts/design/shoot-artboards.mjs` renders the light-only reference
artboards (D* at 390×844 @1x, DD* at 1440×960 full page plus a phone shot).
There is no dark reference: check dark shots against spec §3.3a tokens.
