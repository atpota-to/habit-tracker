# Concept D: data map

The calls a screen makes. `spec.md` says what the UI looks like,
`architecture.md` says where its code lives, `plan.md` says what to build
next; this file lets a screen builder wire a screen to the data layer
(`src/state/`, `src/services/`, the pure `src/utils/`, `src/constants/`) and
see which screens already call what.

Surveyed at commit `47283fa` (2026-10-21, after P7.3, the accessibility
pass) for what P7.3 changed: the title hooks, the toast store and the
Toaster, the focus helpers and the autofocus guard (§1.3, §4.1, §5.3,
§5.7). The rest was surveyed at `0be6772` (2026-10-20, after P6.18 and
P7.2), and the signed-out public pages (P6.19, D-22: §5.7 and the "Signed
out" rows in §6) at `2614341`. Units (P8.1, D-24, D-25: §1.4, §2.4, §2.16,
§4.6, §6.7, §6.8, §6.12, §10) were written with the code that built them,
after `985b40e`, and so were Metrics (P8.2, D-26: §1.4, §4.5, §4.6, §5.7,
§6.5 to §6.8, §10), Private fields (P8.3, D-26: §1.2, §1.4 to §1.6, §2.10,
§2.20, §4.7, §6, §10), Areas (P8.4, D-27: §1.2, §1.6, §2.6, §4.8, §6.5a,
§7, §10), Workouts (P8.5 and P8.7, D-28: §1.4, §2.6, §2.10, §4.5, §4.9,
§6.6a, §10) and Routes (P8.6, D-28: §1.4 to §1.6, §2.4, §2.10, §3.15,
§4.10, §5.3, §6.2, §6.6a, §10). When you change an export, update its row
here in the same PR. Every name here exists in the code, except the deleted
legacy files that §4.3, §7 and §8 keep as a record; a proposal says it is
one.

**Tags used throughout**

| Tag | Meaning |
|---|---|
| OFF | Works offline: optimistic store update, this device's snapshot, IndexedDB outbox op. Safe from any screen. |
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
   Time values are whole seconds (scale 0). A measured tracker's integers
   are in its dimension's base unit (metres, grams…): compute on them as
   they are, and print or take a typed figure only through
   `utils/figures.js` (§4.6), never by hand.
6. Substrates and input methods are code words. Never print them (spec §2.6).
   The plain words are in the tables below.

---

## 1. Reading state

### 1.1 Auth: `hooks/useAuth.js`

`const { isReady, isAuthenticated, offline, needsSignIn, signInReason, session, authError, accounts, termsAccepted, contact, oauthClient, login, logout, revalidate, switchAccount, changesLeft, unkeptChanges, signOutAccount, forgetAccount, checkAccounts, acceptTerms } = useAuth()`

| Field | Shape | Notes |
|---|---|---|
| `isReady` | bool | false until `oauthClient.initialize()` settles: with the backend's answer about the session, or before it where the app may open on the saved one ("A launch on the saved session", below) |
| `isAuthenticated` | bool | true on an offline cold launch with a saved token (`offline` is then true): the snapshot paints and writes queue (`oauth-client-backend.js#_enterOffline`) |
| `offline` | bool | signed in on the saved session because the backend couldn't be reached at launch; checked again on `online` and when the page becomes visible |
| `needsSignIn`, `signInReason` | bool, `'expired' \| 'reauth' \| null` | the session is over; writes keep queuing and `effects/SignInPrompt` asks you to sign in again |
| `session` | `{ did, sub, handle, displayName, avatar } \| null` | Bluesky profile fetched by the BFF |
| `authError` | string \| null | from `?error=` on the OAuth callback |
| `signInFailed` | string \| null | the same error, only when this browser started the sign-in (its `?signin=` nonce); `AppRoot` says it in a toast where the page it came back to is a public one |
| `oauthClient` | `BackendOAuthClient` singleton | `.agent`, `.capabilities.spaces`, `.readSpace()`, `.proxyCall()`, `.sessionToken` |
| `login(handleOrHostUrl, { redirectPath? })` | full-page redirect | a handle, a DID, or a PDS/entryway URL for Create an account (`config/pdsHosts.js#PDS_HOSTS[i].host`). OAuth returns to `redirectPath` (a same-origin path) or to this page's path, with this sign-in's one-time nonce on it (`?signin=`, §5.7); the sign-in passes `screens/auth/authWords.js#returnPathFor(path)` (§5.2) |
| `logout({ discardClock?, reload? })` → `{ ok, next }` | async | signs out, forgets this device's snapshot, check-in times and spaces cache (`resetTrackers({ forgetSnapshot: true })`, `resetSpaces({ forgetCache: true })`) and the kept pictures (`forgetPictures()`), drops the push subscription and reloads `/`. With another account signed in here (`next`), the reload carries on as it and the push subscription stays (it may be that account's reminders). A clock on a space tracker is committed first; when it can't be, the first call refuses with a toast and a second within a minute discards it. Queued writes stay in the outbox |
| `revalidate()` | Promise | asks the backend about the session again |
| `accounts` | `[{ did, handle, displayName, avatar, lastUsed, signedOut?, ended?, signedIn, active }]` | the accounts this device has signed in with, newest first (P9.1, `oauthClient.accounts()`, `utils/accounts.js`, localStorage `tracker-accounts`, public fields only); `signedIn` while this browser holds its token, `active` the one the app is in, `ended` where the session ended by itself rather than by a sign-out |
| `switchAccount(did, { leavePending?, to?, reload? })` → `{ ok, reason?, pending?, unkept? }` | async | sends what the account you're in queued (`changesLeft`, at most 4 s), then `{ reason: 'pending', pending, unkept }` when some is left unless `leavePending`; else `oauthClient.switchTo(did)` and a reload to `to` (a same-origin path, `/` by default). `reason` `'signed-out'` or `'reauth'` when it didn't move |
| `changesLeft()` → `{ pending, unkept }` | async | the active account's queued ops after a flush, and how many of them only this page holds (`outbox.countUnstored`): a reload loses those |
| `unkeptChanges()` → number | async | the `unkept` of `changesLeft`, at once 0 when everything is stored |
| `signOutAccount(did, { discardClock? })` → `{ ok, reason? }` | async | another account signed in here (never the active one): its backend session, token, snapshot, check-in device keys and spaces cache (`forgetAccountOnDevice`, `forgetSpacesCacheOf`); `reason: 'clock'` the first time this device holds a clock of its own for it (`deviceClockOf`). Its queued writes stay |
| `forgetAccount(did)` → bool | async | a signed-out account off this device whole (D-32, `accountDeletionService.eraseAccountOnDevice`): its list entry, its keys and its queued writes, read back; false when something wouldn't go. What it would lose is asked first: `forgetCosts(did)`, `screens/accounts/useForget.js` (two presses) |
| `checkAccounts()` | Promise | asks the backend about every other saved token (`oauthClient.checkAccounts`); a refused one is listed signed out |
| `termsAccepted` | int \| null | the newest version of the terms the account had accepted when **this launch's** session check answered (0: none), or, on a launch on the saved session, when the last one did; null when it wasn't told (offline, a backend with nowhere to keep acceptances). The gate reads only this, through `utils/terms.js#termsDue` (D-40) |
| `acceptTerms({ news? })` → `{ ok }` \| `{ ok: false, reason: 'offline' \| 'failed' }` | async, BFF, NET | POST `/account/terms` with the app's `TERMS_VERSION` and `POLICY_DATE`; `news: true` (the newsletter's tick, drawn only where `contact.held`) also turns the newsletter on; an unticked box sends nothing. `termsAccepted` moves with it. Asks `mayWrite(did)` first |
| `contact` | `{ offered, held }` | `offered`: this backend keeps addresses (`capabilities.email`, D-41); `held`: one is kept for the account. Never the address, and never the two choices: those are `hooks/useEmailChoices.js`'s |

`useAuth().moderator` (bool, D-66): this launch's session check said the
backend's `MODERATOR_DIDS` names the account (`capabilities.moderator`). It
only decides what is drawn; the server checks every action. Screens ask
`hooks/useModerator.js`, not this (§3.10b).

`hooks/useEmailChoices.js` (Settings only): `const { known, email, confirmed, news, notifications, saving, set } = useEmailChoices({ enabled })`. GET `/account/email` through `services/emailService.js` when Settings opens: the address the server keeps and the two choices; `email` null when none is kept (no rows are drawn). `set('news' \| 'notifications', on)` POSTs the one choice, shown at once and put back with a toast when it isn't saved. The address stays in the hook's memory: never stored on the device. Asks `mayWrite(did)` before each call and after each wait.

Also exported: `hadSession()` → bool (`localStorage['tracker-had-session'] === '1'`
as the page loaded: the session check then writes the hint for whoever it
finds), a boot hint for showing a skeleton instead of a splash, and
`signingIn()` → bool, whether the page was opened as the way back from a
sign-in this browser started (`oauth-client-backend.js#isSignInReturn`, which
only looks: `initialize()` spends the nonce), read as the page loads.

**A launch on the saved session.** `/oauth/session` is a round trip or two, so
a launch doesn't wait for it where nothing it could say would have drawn
another page than the account's own (`useAuth.js#opensAhead`, given to
`initialize({ ahead })`): a token and a saved profile for the active account,
whose session wasn't found over last time; the terms it last accepted not older
than `TERMS_VERSION`; no deletion held on this device; a copy on this device
with trackers in it, or a first run done; and nothing of a sign-in on the
address, nor the browser offline. Anything else waits, and an answer that comes
first is taken as before. The check is out from the start either way.
Until it has answered, `oauthClient.settled()` is a promise, else null:

- Nothing carrying the token is sent, but a sign-out. The client holds every
  such call (`_afterCheck`), a service that sends the token itself (email,
  reminders, reports, supporters) awaits `settled()` first, the store's
  `flush()`, `load()` and due posts (`sendWaitingShares`) wait before they
  begin (`trackerStore#checkOut`), so
  what is tapped meanwhile is queued, coalesced and sent once, and
  `agent.ownReads()` waits to hear where your host is
  (`ownRepo.js#readsWhenKnown`). The spaces probe, the groups, the supporter's
  state, the reminders' sync and the look at the other accounts wait too, so a
  saved "no" is never read for the answer's.
- A good answer lands as `revalidate()`'s does: what hasn't changed is the same
  object and draws nothing.
- Refused (`needsSignIn`, `'expired'`): the page stays, with `SignInPrompt`'s
  toast; the queue is kept and nothing of it was sent. The profile is marked
  (`ended`), so the next launch waits, and shows the sign-in. `DATA_DELETED`
  clears the device as on a running page. An answer about another account is
  a refusal.
- No answer (8 s), or a 5xx: `offline`, and calls go as an offline launch's do.
- Terms due after all: nothing comes up this launch. The profile then says so,
  and the next launch waits and asks.

`oauthClient.agent` has only these methods (each resolves `{ data }`; errors
carry `.code` and `.status`):

```
com.atproto.repo.{createRecord, putRecord, deleteRecord, getRecord, listRecords, describeRepo}
com.atproto.space.{createRecord, putRecord, deleteRecord, getRecord, listRecords, listSpaces,
                   createSpace, updateSpace, deleteSpace, getSpace}
com.atproto.memberspace.{putMembers, removeMembers, listMembers}
app.bsky.actor.getProfile          (unused)
uploadBlob(bytes, { encoding })    POST /oauth/upload-blob, NET: a picture as the body itself,
                                   in base64 in JSON where the backend can't read that
ownReads()                         what one load reads your own public repo with (§3.1);
                                   through `services/ownRepo.js#ownReads(agent)`, never a screen
```

Beside the agent, the client's own calls: `readSpace` (POST `/spaces/read`)
and the Atmosphere Groups ones (`/groups/*`: `groupHost`, `resolveGroup`,
`groupSignIn`, `groupSession`, `groupSignOut`, `asGroup`, `groupRpc`,
`uploadGroupBlob`, `groupBlobUrl`; `docs/GROUPS.md`).

Anything else: `oauthClient.proxyCall('GET'|'POST', nsid, params, body, { atprotoProxy: getAppViewProxyHeader() })`.

### 1.2 `useTrackers()` (`state/trackerStore.js`)

Returns the whole store object through `useSyncExternalStore`, so every write
re-renders every subscriber. For heavy screens add a selector hook in
`src/hooks/` rather than more full subscriptions. A load keeps the held
object of whatever it brings back the same (`utils/keepHeld.js`, by value, the
joined part included): a record, a list and the map of entries are new only
when something in them is, so work keyed on them isn't done again. A figure
that says today or this week has to be keyed on the day too.

| Field | Type | Notes |
|---|---|---|
| `status` | `'idle' \| 'loading' \| 'ready' \| 'error'` | `idle` until the snapshot has been read (a moment: the boot screen), then `ready` at once when there is one; `error` only if the first load fails with no snapshot, and it stays `error` while a load runs again (`retrying` below); an offline cold start with no snapshot stays `loading` (the gate shows the offline boot screen) |
| `retrying` | boolean | a load is running again after the first one failed (`status` `error`): the gate keeps the app up, so an open flow keeps its draft; a Try again reads it to show itself busy |
| `error` | string \| null | first-load failure message |
| `loadedAt`, `settledAt` | ms \| null | `loadedAt`: the last `load()` this session came back with every read intact (never from the snapshot). `settledAt`: the last one came back at all (whole, partial or failed). An own record missing from the store is gone only once `loadedAt` is set (`utils/trackerPage.js#missingState`: `wait`, `offline`, `failed`, `gone`) |
| `refused` | at-uri[] | trackers whose put the server refused for good this session (the six tracker collections only); a new array on each change. Cleared on sign-out; a later put to the same key that lands takes it off, and so does deleting the tracker |
| `trackers` | `Tracker[]` | all six substrates, public and space, newest `updatedAt` (or `createdAt`) first, **archived included** (`value.archivedAt`) |
| `entriesByTracker` | `{ [trackerUri]: Entry[] }` | ascending by `value.date`, then `createdAt` (`trackerService.byEntryTime`); no key for a tracker without entries. A form row with a private part is the two joined (§1.5, §4.7): it carries `part`, and `value.fields` holds private values, so a write or a broadcast surface reads `publicValueOf(row)` |
| `entryParts` | `Record[]` | the private parts of your public form rows (`app.ethogram.entryPart`, P8.3), read from your personal space, rows `{ uri, cid, rkey, space, value }`; persisted in the snapshot on this device only. A failed part read keeps what the store held |
| `partsAt` | ms \| null | when this session last read the personal space's parts whole; never from the snapshot, and cleared when a public entry write is refused for good (the parts held may no longer be the host's) until the next whole read. While null, an edit of a row that doesn't carry its part can't move a private value (`resplitRow`'s `writable`) and its private inputs say they haven't loaded (§4.7) |
| `folders` | `Record[]` | the public folder records: an area each (the UI's word, D-27), `value.members` = ordered URIs (trackers and challenges in the public repo; the area's trackers kept in the personal space are in its part, `folderParts`). Also holds the **descriptor folder** of every group space you created (`space` set, `members: []`, written by `spaceService.writeSpaceDescriptor`: it is the group's name), which is never an area: read areas through `utils/areas.js#isAreaFolder` / `areaFolders` (`utils/trackers.js#isSpaceDescriptor`; `trackerFolders` drops them and empty folders) |
| `folderParts` | `Record[]` | the private parts of your areas (`app.ethogram.folderPart`, P8.4, §2.6), read from your personal space, rows `{ uri, cid, rkey, space, value }` (the folder's rkey; `value.members` the area's whole order); persisted in the snapshot on this device only, and kept where spaces turn out not to work here (so an area can say its private trackers aren't available). Never joined into `folders`: `areaMembersOf` joins an area's two records when a screen asks. A failed part read keeps what the store held |
| `folderPartsAt` | ms \| null | when this session last read the personal space's area parts whole (or learnt there can be none: spaces work and you have no personal space); never from the snapshot, and cleared when a folder write is refused for good until the next whole read. While null, an area with no part held can't write one (`areaGateFor` `'loading'`) |
| `challenges` | `Record[]` | challenges **you created** (own repo and spaces). Joined ones live in the creator's repo (§2.14) |
| `participations` | `Record[]` | your `challengeParticipant` records |
| `follows`, `blocks` | `Record[]` | this app's own records, `value.subject` = DID. Only XP, the export and Delete account read them (`check-bsky-graph` holds that): a screen reads `graph` |
| `graph` | `{ follows, blocks, allFollows, allBlocks, key }` | who you follow and block here, this app's records and the Bluesky ones you count (D-36, `utils/bskyGraph.js#graphOf`), a block over a follow. `follows` and `blocks`: DIDs of those who are here, for a count, a list, a feed; `allFollows` and `allBlocks`: Sets of everyone, for a question about one person (`isFollowing`, `isBlocked`). Worked out in `set()`; a new object only when the answer changes, so it can be an effect's dependency |
| `bsky`, `bskyAt`, `bskyFailed` | `{ follows, blocks, here }` \| null, ms \| null, boolean | your Bluesky lists as last read, kept on this device under a key of their own (`tracker-bsky-graph-<did>`, not the snapshot); when this session read them whole; whether the last read failed (what was held stays) |
| `likes` | `Record[]` | `value.subject` = AT-URI |
| `dashboards`, `widgets` | `Record[]` | widgets are flat; resolve with `widgetsForDashboard(uri)` |
| `preferences`, `progress`, `referral`, `profile`, `checkins` | `Singleton \| null` | rkey `self`; `null` means absent or not read yet on this device: a failed read keeps what the store held (§2.16) |
| `checkinSetup`, `privateCheckins`, `privateSettings` | `Singleton \| null` | the public check-ins record as stored, and the two private singletons (D-50), read from the personal space and persisted on this device. Screens read the joins: `checkins` (public and private check-ins, a private one marked `private: true`) and `settings` (the preferences with the private settings over them) |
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
`foldersContaining(uri)` (the public folders listing it), and for areas
(§2.6) `folderPartOf(folder)`, `areaGateFor(folder)`,
`areaMembersOf(folder, { challenges? })`, `areasContaining(uri)` (through
the parts too) and `getAreaPartsState()` (with `useAreaPartsState()`),
`participationForChallenge(challengeUri)`,
`isFollowing(did)`, `isLiked(uri)`, `isBlocked(did)`, `blockedDids()`,
`getDefaultEngagement()`, `getDefaultVisibility()`, `getShowStreak()`,
`isAutoShareEnabled()`, `spaceOf(record)`, `canReference(dest, uri)` (the
leak rule's check: may a record kept in `dest`, a space URI or null, store
`uri`), `isLocalClock(running?)` (§2.8), `privatePartSpace()` (where a form
row's private part goes: your personal space URI, or null where spaces don't
work here or it isn't made yet; P8.3, §2.10),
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
| `useLiveSeconds(uri)` (`hooks/useTrackerClock.js`) | seconds | the time run so far while the clock is on that tracker, ticking once a second, else 0 and no tick. Called where the figure is drawn (a Trackers row, a board tile, that tracker's page), never at the root of a screen of trackers, which would work every figure out again each second |
| `useTrackerClock()` (`hooks/useTrackerClock.js`) | `{ running }` | ticks once a second while any clock runs, not at all otherwise: for the line on a time tracker's page about a clock on another (`time/TimeParts.jsx#TimeTop`). The same file has the clock's writes with their words: `startClockWithToast(tracker, { category? })` (starts in the last session's category, `lastCategoryFor`) and `stopClockWithToast()` ("Logged 1h 06m of Reading") |
| `useTimerConflicts()` (trackerStore) | `timerConflicts` | |
| `useForegroundResync()` (trackerStore) | | mounted once in `app/AppRoot.jsx`: `refresh()` when the page becomes visible or comes back from the back-forward cache, at most every 30 s counting every other resync (`startForegroundResync` is the plain form) |
| `useSync()` (`state/syncStore.js`) | `{ online, pending, syncing, waited }` | `online` follows the browser's `online` and `offline` events from load, signed in or out (syncStore's own listeners, §5.7); the rest is written by trackerStore. Feeds the sync status slot (spec §10.5). `waited`: changes have waited 3 s without a break (the store's own timer) |
| `useOnline()` (`state/syncStore.js`) | bool | `online` alone, for everything that prints no count: `pending` and `syncing` move several times on each log, and `useSync()` redraws for each |
| `useSignedOut()` (`hooks/useSignedOut.js`) | bool | the session has resolved and nobody is signed in (`isReady && !isAuthenticated`): the one flag a public page drops what writes on (§5.7); false while the session resolves. Never infer it from the store being `idle` or `useOwnRecords()` saying `wait`: signed out both hold for good |
| `useHeadingTitle()`, `useDocumentTitle(title)` (`hooks/useDocumentTitle.js`) | | the browser tab's name (WCAG 2.4.2). `useHeadingTitle`, run by the three layouts (`AppShell`, `FocusLayout`, `PublicLayout`), keeps it "<the screen's h1> · Ethogram" ("Settings · Ethogram", "History, Run · Ethogram"), following the h1 in `<main id="main">` as a reader hears it (its aria-label, else its words without aria-hidden parts, `headingWords(el)`); no h1 yet, the app's name alone. `useDocumentTitle` names the tab while mounted and wins over the h1 ("Mira Okafor · Ethogram"); when it goes the newest claim left wins, else the h1 again, and with no layout following the h1 the title it found comes back. A falsy title claims nothing, so a public page passes null signed in and its tab follows its h1. The public pages signed out, sign-in and Create an account (`AuthFrame`), the landing, first run ("Welcome"), Home ("Home"), the check-in and its summary use it; `titleFor(words)` → "<words> · Ethogram" (the app's name alone for none) builds Home's, the check-in's and its summary's. check-shell asserts `headingWords` and `titleFor` |
| `useLeveling()` (`hooks/useLeveling.js`) | `{ stats, xp, sources, level, progress, title, earnedIds, earnedBadges, publicXp, publicLevel, privateXp, source: 'appview'\|'local', status, referrals, referralPerks, equippedBadge, claimedLevel, levelSaid, hasProgressRecord }` | local `deriveLeveling` through `ownLeveling`: this device's count, so a log counts at once, with the AppView's figure (AV) only where it is the higher of the two public totals (asked again after 5 s then: a deleted record it hasn't heard of), and what private spaces earned on top. `publicLevel` is what other people see |
| `useUserLevel(did)` | `{ level, loading, failed, retrying, retry }`, `level` = `{ xp, equippedBadge } \| null` | someone else's level (AV, module cache primed by feedService); a failed read is never cached and is read again on `retry()`, the next mount and coming back online; level and title via `utils/leveling.js#levelingFromXp(xp)` |
| `useOwnRecords()` (`hooks/useOwnRecords.js`) | `'known' \| 'wait' \| 'offline' \| 'failed'` | whether the store's lists of your own challenges, participations, follows, likes and blocks are the whole of them (`utils/ownRecords.js#ownRecordsState`: a whole load this session, or a snapshot painted offline with no load yet). Offer Join, Follow, Track this too or "none" on an absence only when `known`. One answer for every list: after a partial load it can't say which read failed. For follows and blocks use `useOwnGraph('follow' \| 'block', { fresh? })`, which waits for the Bluesky list too while it counts (`utils/bskyGraph.js#graphState`; `fresh` when a follow made there since would be missed). `ownRecordsNow()` outside React; `ownBlockRead()` → `{ blockedDids, localOutgoing }` for the AppView reads (§3.2) |
| `useLoadRetry(key, shown, { retry, target })` (`hooks/useLoadRetry.js`) | `{ ref, busy, attempt, retry }` | Try again on a screen's own "didn't load" card: holds the load-error toast back while `shown` or busy (§5.3), busy while it reads and while the store's `retrying`, focus to `target()` (default `<main>`) when the card goes and back to Try again when it fails again; key the card's `Empty live` by `attempt` |
| `useLoadErrorCard(active)` (`state/loadErrorStore.js`) | | a screen drawing its own failed-first-load card says so while `active`, and the app's toast (`LoadErrorPrompt`, §5.3) stands aside; `useLoadErrorCardShown()` is the toast's side |
| `useRetryFocus()` (`hooks/useRetryFocus.js`) | `wrap(fn)` | wrap a Try again whose button goes away when the read brings content back: focus then moves to `<main>` rather than the top of the document |
| `useFriendsAppView()` (`hooks/useFriendsAppView.js`) | `{ configured, live, state: 'dark' \| 'unknown' \| 'live' }` | is the AppView proven to answer this session (§3.1); `markAppViewLive()` from a read that came back with rows |
| `useRemindersLive(asked)` (`hooks/useRemindersLive.js`) | bool | web push supported here, the server says reminders are set up, and notifications are allowed: copy that promises a reminder asks this as well as the device flag; `asked` false answers false without asking the server |
| `useCheckinDevice()` (`state/checkinDevice.js`) | this device's check-in settings | times, windows, reminder flags, Later, Let go and the keyboard-shortcuts switch, kept in localStorage (§2.7) |
| `useNotifications()` (`state/notificationStore.js`) | `{ items, lastSeen, loading, failed }` | with `unreadCount(items, lastSeen)`, `refreshNotifications()`, `markAllRead()`, `tsOf(n)`; read state is per device; `failed`: the last read didn't answer (a failed block read too), and the items already shown stay |
| `useSpaces()` (`state/spaceStore.js`) | `{ status: 'idle'\|'checking'\|'ready'\|'unsupported', supported, reason: 'backend'\|'pds'\|null, personal, groups: [{ uri, authority, skey, mine }], membersBySpace, labelsBySpace, busy, error, errorStatus }` | `errorStatus`: the HTTP status of the last failed probe or listing (a 401 or 403 is a refusal signing in again can fix); §2.20 |
| `useSpaceLeaderboard(challenge)` | `{ rows: [{ did, displayName, trackerUri, status }], loading, partial, error, retry }` | a circle's or a group's standings, BFF `/spaces/read`, NET; screens reach it through `hooks/useGroups.js` |
| `useToasts()`, `pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {})` → id, `dismissToast(id)`, `toastShowing(id)`, `holdToast(id, held)`, `ACTION_TTL` (`state/toastStore.js`) | `toasts[]` | `type` info, success, error; `action = { label, onAction }`, and a timed toast with one lives at least `ACTION_TTL` (8000 ms) whatever its `ttl`; `ttl` 0 is sticky (no timer); `dismissible: false` has no close button (§5.3). One confirmation at a time: a new toast dismisses every earlier `brief` one (timed, no action, closable, not an error), so an Undo, an error and a sticky toast stay. `holdToast(id, true)` stops a timed toast's clock (the Toaster calls it while focus or the pointer is inside), `holdToast(id, false)` runs it on with the time it had left; a sticky toast is unaffected (WCAG 2.2.1). check-shell asserts both |
| `useCelebration()` (`state/celebrationStore.js`) | `{ pending, held, retracted }` | `celebrate({ title, kind })` → id, `retractCelebration(id)` (a completion taken back: dropped if not said yet, else its toast comes down), `clearCelebration()`, `holdCelebrations()` → release (the check-in's cards hold them; they are said once the last hold goes), `useCelebrationsHeld()` |
| `useOnboarding()`, `openOnboarding()`, `closeOnboarding()` | `{ open }` | manual replay latch |
| `useIsMobile()` | bool | `(max-width: 999px)`: the spec's 1000px breakpoint |
| `useResolvedDid(actor)` | DID \| null | PDS when `actor` is a handle; null while resolving or on failure, which a lookup with no answer in ten seconds is |
| `useRecordUri()` | at-uri \| null | from `/profile/:actor/:nsid/:rkey` or `/space/:authority/:type/:skey/:did/:nsid/:rkey` params. `useRecordUriState()` → `{ uri, status, retry }` adds why there is none yet (`ready`, `resolving`, `missing`, `offline`, `failed`, from `useResolvedActor`) |
| `useAvatarUrl(did, blob, fallback)` | URL | NET (`utils/images.js#resolveImageUrl`, cached per DID); nothing is read where `fallback` already shows that blob, as a picture imported from Bluesky does (`utils/bskyPictures.js#showsBlob`), unless that address didn't draw this session (`utils/undrawnPictures.js`, told by `ui/usePicture.js`) |
| `useWakeLock(active)` | | keeps the screen on (a live match: `screens/tracker/game/GameParts.jsx`) |
| `useKeyboardInset()` | sets `--kb` on `<html>` | no screen uses it (§7.4) |

### 1.4 Tracker shape

`{ substrate, uri, cid, rkey, space?, value }`. Read the substrate with
`constants/kinds.js#substrateOf(t)`, the input method with `inputMethodOf(t)`,
the goal with `goalOf(t)`.

Common `value` fields: `$type`, `name`, `description?`, `color?` (label id
`brick slate mustard moss plum kraft`; absent means grey), `icon?` (an emoji), `tile?` (how its tile on the board is displayed: `progress week calendar year figure`, D-58), `position?` (a whole number: its place among its owner's trackers in no area or no check-in, the lower the earlier, D-80; `utils/trackerOrder.js`),
`prompt?` (the check-in question, at most 120 graphemes; `setTrackerPrompt(t,
text)` trims, clamps and clears), `visibility: 'public' | 'unlisted'`,
`engagement?: 'everyone' | 'followers' | 'following' | 'mutuals' | 'nobody'`
(absent = everyone: a viewer applies the tracker's own field, never the owner's
`preferences.defaultEngagement`, which is only stamped onto new trackers), `goal?`,
`reached?: [{ kind: 'goal' | 'checkpoint' | 'project', at, value?, startDate?, name? }]`
(what it has reached, oldest first, D-46: `utils/reached.js`),
`source?: { uri, did?, handle? }` (copied from), `share?: { enabled, every,
includeStreak, message, trigger? }`, `archivedAt?`, `createdAt`, `updatedAt`.
`reminders` is declared on three lexicons but never written: don't start, it
publishes clock times (D-1).

A tracker's colour and emoji, on every screen (D-37):
`utils/trackerGlyph.js#colorIdOf(t)` (the colour id for `data-label`, through
`labelOf`: a label id or the owner's own hex; `'grey'` when it has none) and
`screens/shared/TrackerGlyph.jsx`, which draws `emojiFor(t, { kind })` (the
tracker's own `icon`, else a stand-in: the emoji for a word in its name, then
its sport's, then the one for how it is logged, then its substrate's, the
order `glyphNameFor` keeps; `scripts/check-glyphs.mjs`). A draft or a
challenge's clone draws through `draftAsTracker(draft)` and
`challengeAsTracker(value)`; a challenge's own mark is
`utils/groups.js#challengeEmoji`.

In New tracker the two follow the name until they are picked by hand (D-77):
`utils/trackerMark.js#wearMark(draft, name)` over `constants/trackerWords.js`
and `constants/emojiColours.js` (`scripts/check-tracker-mark.mjs`).
`hooks/useCreateTracker.js` is the one caller: the `draft` it hands out wears
them, `form.pickMark({ icon, color })` is the way to set either by hand
(`draft.picked`), and `draft.markName` is the name an idea came with. Neither
key is ever written to the record.

| Substrate | Input methods, with plain words | Extra `value` fields |
|---|---|---|
| `number` | `toggle` (yes or no), `counter` (a count), `value` (an amount), `rating` (a rating); `timer` only in old records, never offer it | `unit?`, `scale` 0..6, `dimension?`, `unitOverride?`, `precision?` (an amount only, below), `rating?: { min, max, labels? }`, `presets?: [{ id, label, value, op: 'set'\|'add', note? }]` (max 12), `entry?: { min?, max?, step?, method?: 'manual'\|'slider'\|'dropdown'\|'cycle', options?: [{ label?, value }] }` (min/max are the guardrails, step the counter step; `method` and `options` (max 24) are declared but read by no code), `connection?` (§2.13) |
| `time` | `clock` (a timer) | `categories: string[]` (max 64, 40 graphemes each) |
| `list` | `note` (a line), `composer` (a page with a title and photos), `choice` (pick a word) | `vocabulary?: string[]` |
| `dataset` | `form` (rows of fields, e.g. lifts; a workout is a form too, below) | `entryMode?: 'generic'\|'workout'` and `sport?` (a workout's, below), `routes?: { visibility: 'public'\|'private' }` (a workout's routes, P8.6, below; absent = off), `fields: [{ key, label, type: 'number'\|'text'\|'choice'\|'rating'\|'duration'\|'toggle', unit?, scale?, dimension?, unitOverride?, min?, max?, labels?, vocabulary?, required?, visibility? }]` (1 to 32; `dimension` and `unitOverride` on a number column only; `visibility` below), `rollups?: [{ key, label, expr, unit?, scale?, dimension? }]` (max 16) |
| `game` | `scorecard` (a game or match) | `format: 'solo'\|'versus'`, `entryMode?: 'generic'\|'cricket'`, `roundFields: #field[]`, `scoring?: { key, aggregation: 'sum'\|'last'\|'count'\|'mean', direction: 'high'\|'low' }`, `resultMode?: 'derived'\|'manual'\|'none'`, `rollups?` |
| `project` | none (steps) | `milestones: [{ id, title, done?, doneAt?, trackerUri?, weight?, dueDate?, order }]` (a linked row never carries `done`), `startDate?`, `targetDate?`; no goal, no entries |

**Units** (D-24, D-25, P8.1). An amount (`number` with `inputMethod: 'value'`
and no `connection`) or a dataset number column may name a `dimension`
(`distance`, `elevation`, `length`, `mass`, `volume`, `temperature`,
`speed`: `utils/units.js#DIMENSIONS`, picker order `DIMENSION_ORDER`).
Then its `unit` and `scale` are the dimension's base unit and scale
(distance and elevation `m` at 3, length `m` at 4, mass `g` at 1, volume
`ml` at 1, temperature `°C` at 2, speed `m/s` at 3), and every stored
figure (entries, the goal, picks, guardrails) is in that base. `unitOverride`
is the owner's display pin, one of the dimension's units; it never changes
a stored figure. `precision?: { unit, places }` (D-54) is how precise it is
read and typed in one of those units (places 0 to 2, `units.js#placesOffered`),
for whoever reads that unit; absent, the unit's own (`decimalsFor`), which is
never written. It changes no stored figure either: `decimalsOf` and `stepOf`
read it, and `figureHelpers.js#typedPlaces` rounds what is typed. A rollup's `dimension` is inferred on save
(`utils/dataset.js#inferRollupDimension`), never chosen or pinned. Absent,
the unit is free text and nothing converts. The store's backstop
`utils/measureRecord.js#cleanMeasure` keeps the three keys only where they
mean something (a connected tracker, a counter, or a pin or a precision from
another dimension loses them; a rollup has neither).

**Metrics** (D-26, P8.2). A number amount or counter (connected ones too),
a time tracker or a dataset may carry `metrics?: [{ key, label, basis:
'value'|'field'|'rollup'|'count'|'ratio', field?, over?, choice?,
aggregation: 'sum'|'mean'|'max'|'min'|'latest'|'count', period:
'day'|'week'|'month'|'year'|'all', goal?: { type: 'reach', targetValue,
direction } }]` (at most 8, the lexicons' byte-identical `#metric`), in the
owner's order. Derived, never stored: `utils/trackerMetrics.js#deriveMetric`
works each one out from the entries (record numbers in, the viewer's units
out), and a metric's target is stored at `metricTargetScale` (the tracker's
or the column's scale, 0 for a count, a total or seconds, 6 for a ratio).
`metricsOf(t)` is the one read (a frozen `[]` for none, or for a tracker
that takes none). The main `goal` stays the only one Home, check-ins,
challenges, linked steps and auto-share read.

**Private fields** (D-26, P8.3). A dataset column may carry `visibility?:
'unlisted' | 'private'` (the lexicon's knownValues also name `public`, which
is never written: absent is public). It is never more visible than its
tracker: `utils/fieldPrivacy.js#fieldVisibility(t, field)` is the effective
value (an unlisted tracker's public column reads `unlisted`; every column of
a tracker in a space reads `private` and keeps no value of its own),
`ownFieldVisibility(field)` the stored one. An unlisted column's values stay
in the public entry; a private column's go in the row's private part (§1.5).
The column's name, unit, goal and metrics stay in this public record. The
store's backstop `cleanFieldPrivacy(substrate, value, { inSpace })` runs on
every create and update and only deletes keys. No other substrate, and no
challenge or game `#field`, carries it.

**Workouts** (D-28, P8.5 and P8.7). A
workout is a dataset with `entryMode: 'workout'` (knownValues `generic`,
`workout`; absent is generic, as a game's `entryMode` is its own) and a
`sport` (knownValues `run`, `ride`, `swim`, `walk`, `hike`, `row`; another
client's value rides through a save). `entryMode` is fixed at create
(`trackerForm.js#locksFor`, and `updateTracker` keeps the stored one); the
sport is editable and never changes a stored figure. Its columns are the
known workout fields with fixed keys, types and units, each optional
(`utils/workout.js#WORKOUT_FIELDS`, §4.9): `distance` (number, `dimension`
distance, `m` at scale 3), `moving` (duration, `s` at scale 0: whole
seconds), `elevation` (number, `dimension` elevation, `m` at scale 3),
`hr` and `hrMax` (number, `bpm`, scale 0), `cadence` (number, the sport's
`spm` or a ride's `rpm`; none for a swim) and `calories` (number, `kcal`).
No `rollups`. A new one carries its sport's `defaultMetrics` (four). Its
entries are form rows (§1.5); P8.3's `visibility` applies per column.
Nothing server side reads the mode: the consumer, SQL and AppView see a
dataset.

**Routes** (D-28, P8.6). A workout's `routes` (`#routeSettings`,
after `sport`) is absent until its owner turns routes on in How you log it,
then `{ visibility: 'public' }` or `{ visibility: 'private' }` (knownValues,
no default). It is written last by `trackerDraft.js#buildFields`, kept only
on a workout outside a space by the store's backstop
`workout.js#cleanRoutes(substrate, record, { inSpace })` (deletes only), and
read through `workout.js#routesOf` (the stored setting) and
`fieldPrivacy.js#routeVisibility` (the effective one: null in a space).
Duplicate keeps it; Track this too (`trackerPage.js#foreignCopy`) and a
challenge's template drop it. A change applies to workouts written from
then on; routes already written stay where they are (a re-import of a
workout already held keeps its route as stored, in the entry or put again
in its part: `trackerStore#importWorkouts`).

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

### 1.5 Entry shape (`app.ethogram.entry`)

Loaded: `{ uri, cid, rkey, space?, value }`. Optimistic: `{ rkey, value }`.
Common value: `tracker` (URI), `trackerKind` (the substrate string), `date`
(`YYYY-MM-DD`, local day), `visibility` (copied from the tracker **when
written**), `createdAt`.

| `trackerKind` | rkey | Value specifics |
|---|---|---|
| `number` | `deterministicEntryRkey(trackerUri, date)`: one per day, a re-log upserts | `value` scaled int (toggle: 1 kept, 0 a recorded miss), `note?`, `auto?` (connection-derived), `backfill?` (imported history) |
| `time` | TID | `value` = whole seconds, `startedAt`, `endedAt`, `date` = local day of `startedAt`, `choice?` = category, `note?` |
| `list` | TID | `value: 1`, `note?`, `title?`, `choice?`, `images?: [{ image: blobRef, alt }]` (max 4) |
| `dataset` | TID | **no `value`**, `fields: [{ key, value? \| text? \| choice? }]`, `note?`, `images?`; a workout's row is the same (its `moving` whole seconds, its `distance` metres at scale 3), and carries no `startedAt` or `endedAt` from a manual log. An imported workout (P8.6) has the rkey `route.js#importRkey(sourceId, startedAt)` (a TID from its start and its source), `startedAt`, `endedAt?`, `auto: true`, `backfill?` (it started more than 48 h before the import), `createdAt` = `startedAt`, and with routes Public `route?: { polyline, trimmed: 500 }` (`#route`: Google's encoded polyline at precision 5, at most 7,200 characters) |
| `game` | TID, edited live | `rounds: [{ index, fields, oppFields? }]`, `startedAt`, `endedAt?` (absent = in progress), `opponent?`, `result?: 'win'\|'loss'\|'draw'`, `value?` (my total) |

A "No X today" is never an entry (D-2); it lives on the check-in occurrence (§2.7).

**A form row with private values** (D-26, P8.3) is two records with one
rkey: the entry above, holding the public and off-your-profile values, and
its part, an `app.ethogram.entryPart` in your personal space holding the
private ones (§1.6). The entry never names its part. In the store the owner's
row is the two joined (`fieldPrivacy.js#joinEntryParts`): `{ ...entry, value:
{ ...entry.value, fields: <merged> }, part: { uri, cid, rkey, space, value,
entryFields } }`, `entryFields` being the entry's own fields as stored. A row
without a part has no `part` key. Never print or re-put `row.value` of a row
with a part: `publicValueOf(row)` is the stored public record, `unjoinRow(row)`
both records.

**A workout's route** (D-28, P8.6) is in the entry only when
it is public (`route: { polyline, trimmed }`, the first and last 500 m cut
off before it was written). A private route is never in the entry: it is
the part's `route: { polyline }` (whole), the part writing `fields: []`
when it holds nothing else. The join leaves a private route on
`row.part.value.route`, never in `row.value`; read it with
`fieldPrivacy.js#routeOf(row)` (the owner's, the part's first) and, for
anyone else, `broadcastRoute(tracker, row)` (the public entry's, routes
Public in effect and trimmed).

### 1.6 Other records (value fields)

| Record | Fields |
|---|---|
| folder | `name, description?, members: uri[], color?, icon?, visibility, archivedAt?` (an area in the UI, D-27; `members` never names a space record) |
| challenge | `name, description?, substrate: 'number'\|'time'\|'list'\|'dataset'\|'project'` (no `game`, §2.14), `goal?, template?: { inputMethod, unit, scale, dimension?, rating, vocabulary, categories, fields, rollups, milestones }, startDate, endDate, allowlist?: did[], icon?, visibility`. A measured template's `unit` and `scale` are its dimension's base ones and it never carries `unitOverride`; its goal is stored in base. The template has no `icon` (the lexicon doesn't declare one and the legacy builders never write one; `joinChallengeByClone` reads `v.icon` first and `template.icon` only as a fallback) |
| challengeParticipant | `challenge, tracker, trackerKind` (same five values, no `game`), `joinedVia?: 'clone'\|'bind', displayName?` |
| follow, block | `subject: did` |
| like | `subject: uri, subjectDid?, subjectCollection?` |
| comment | `subject, subjectDid?, subjectCollection?, text, visibility` (never kept in the store) |
| dashboard | `title, description?, widgets: widgetUri[], color?, icon?, visibility, archivedAt?` |
| dashboard.widget | `dashboard, tracker?, type: 'heatmap'\|'line'\|'area'\|'bar'\|'stat'` (the chart sheet also writes the undeclared `'distribution'`, a list's or a time tracker's split: `utils/charts.js#TYPE_WORDS`), `title?, config?: { rangeDays, period, aggregation, stat, showGoal, color, basis?, fieldKey? }` (`basis` and `fieldKey`, a dataset chart's source, are undeclared too: `charts.js#widgetConfig`; §9.5) |
| preferences | `hand, theme: 'system'\|'light'\|'dark', scheme, uiStyle, quickLog?, navOrder?, onboardedAt?, defaultEngagement?, defaultVisibility?, showStreak?, haptics?, units?: 'metric'\|'imperial', timeFormat?: '12h'\|'24h', bskyApp?, autoShareEnabled?` (`units` absent: the device's region, §2.16; `timeFormat` absent: 12-hour, D-64; `bskyApp`: an app's id or `ask`, absent = ask, D-72; `autoShareEnabled` is written by the store but not declared in the lexicon, §9.5); `inPrivateSpace: true` once the theme, the time format, haptics, the Bluesky app, the two defaults and `autoShareEnabled` are kept in `privateSettings` (D-50) |
| privateSettings | `checkinTimes?: [{ checkin, times?, from?, to?, updatedAt }], theme?, timeFormat?, haptics?, bskyApp?, defaultVisibility?, defaultEngagement?, autoShareEnabled?`; rkey `self`, the personal space only (D-50). Read both as one: `state.settings` (`utils/privateSettings.js#joinSettings`) |
| checkins | `checkins: [{ id, name, trackers: uri[], schedule: { kind, count?, period?, days? }, paused?, pauses? }], pausedUntil?, pauses?: [{ start, end? }]` (rkey `self`, §2.7) |
| checkin | `checkin, date, n, answered?: uri[], skipped?: uri[], entries?: uri[]` (D-19), `startedAt, finishedAt?` (rkey `<id>-<YYYY-MM-DD>-<n>`) |
| progress | `equippedBadge?, claimedLevel?` |
| referral | `referrer: did, via` |
| profile | `displayName?, description?, avatar?: blob, banner?: blob` |
| timer | `tracker, startedAt, category?, note?` (in memory it is `runningTimer`) |
| entryPart | `entry` (the public entry's at:// URI), `tracker` (the public dataset's), `fields: #fieldValue[]` (at most 32, the private values; `[]` when the part holds only a route), `route?` (a workout's private route, `app.ethogram.entry#route`, whole: P8.6), `createdAt`, `updatedAt?`; only in your personal space, with the entry's rkey (P8.3; in memory `entryParts`, §1.2) |
| folderPart | `folder` (the public folder's at:// URI), `members: uri[]` (at most 1000: the area's whole order, its public members and the trackers kept in your personal space), `createdAt`, `updatedAt?`; only in your personal space, with the folder's rkey; the folder never names it (P8.4; in memory `folderParts`, §1.2, §2.6) |

---

## 2. Store API by job

Every export below is from `src/state/trackerStore.js` unless noted. "async"
means it returns a Promise. Every write is OFF unless marked NET.

### 2.1 Lifecycle and sync

| Call | Does | Mode |
|---|---|---|
| `initTrackers(agent, did, handle?)` | reads the snapshot (`state/deviceCopy.js`, §2.1 "The snapshot") and the queue, and paints the one with the other laid over it in one `set()`, with what only this device knows (`tracker-only-here-<did>`: `recount`, §2.13, and a clock on a private tracker; apart, so that another tab's snapshot never takes it back), binds `state/checkinDevice.js` to the DID, attaches the online listener, counts the outbox, then flush and load; both wait for that first paint. Idempotent per DID; a different DID resets the store first | `app/effects/useBoot.js` calls it once signed in (§5.2) |
| `resetTrackers({ forgetSnapshot })` | sign-out: memory back to empty and no agent; a load or drain still in flight drops its result. `forgetSnapshot` also deletes the snapshot, `tracker-only-here-<did>`, `tracker-counted-<did>` and this device's check-in times and Later. The outbox is kept (its ops are keyed by DID and drain at the next sign-in) | `useAuth().logout` |
| `load({ launch = false })` async | reads every collection in parallel, straight from your own host where its address is known (§3.1). Unless it is the `launch`'s (a resync says so, the session having just been asked about), it asks beside that whether this session still stands, and one that was refused applies nothing: what is held stays and `loadedAt` doesn't move. A collection whose read fails keeps what the store holds and the load counts as partial (`loadedAt` stays, `settledAt` moves); a failed entries read fails the whole load and keeps everything. Every write still queued or in flight is laid back over the result (`overlayLocalWrites`), so a record written while the reads ran doesn't vanish. Then it merges the space bundles (a space's entries that didn't read are kept for every tracker of it still there, however many loads fail), resolves a pending referrer and forward-syncs connected trackers, archived ones aside. Started from `error`, it keeps `error` and sets `retrying` | NET (no-op offline) |
| `refresh()` async | flush, then load, then the Bluesky posts that are due (§2.19) (pull to refresh) | NET |
| `flush()` → Promise | drains the outbox oldest `ts` first, except that a private part (an `entryPart` or `folderPart` op) goes after every queued op on the public record it follows (its entry and its tracker, or its folder: `drainOrder`), and an entry or folder write refused for good decides that rkey's live part op before it is itself dropped (`partDecision`: the part op's versions riding with refused writes go, and it is put back as the newest left that is tagged 0 (the host's part, or one written alone) or rode with a write this tab saw land, with any later put whose write's answer never came merged over it, or deleted when that is the host's part already; while a newer write of the record is queued it waits for the next pass); a retried failure leaves that op taken (`_tried`: it may have landed), so an edit over it starts its own `since`; a concurrent caller gets the in-flight promise, so `await flush()` really waits. A public put whose record names a space URI anywhere is dropped before it is sent (the leak rule's backstop, toast "A change that would have made private space data public wasn't saved."). A retryable error (offline, no status, 5xx, 408, 429, or the codes `FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING` and `VALIDATION_TRANSIENT_ERROR`) stops the drain and leaves the rest queued. An answer that isn't the host's word (`isUnclear`: a 404 without a name a host gives one, `XRPCNotSupported` included, since the backend's SDK calls a bare 404 that; any other 4xx with no error name, which the backend passes on as `HOST_UNCLEAR`, `backend/lib/unclear-answer.js`, but for the ones about the request itself: 400, 413, 414, 415, 422 and 431, `utils/unclearAnswer.js`) keeps that op and the parts that follow it, and the drain goes on: later passes send such ops last, the one asked longest ago first, and three such answers in a row end the pass. It is never dropped; the sync words count it as any change that waits. A space's own `MethodNotImplemented`, 501 or `XRPCNotSupported` is final. Any other error drops the op: dropped **puts** are said in one toast ("A change couldn't be saved and was reverted.", or "N changes couldn't be saved and were reverted.": a pass that drops more while it is up replaces it with the running count) and reload once the pass ends, a dropped **delete** goes silently. A dropped put of a tracker record is noted in `refused` (§1.2); a refusal a screen has claimed (`claimRefused`) is left out of the toast's count | NET |
| `syncConnectedTracker(t, { history = false, from })` async → `{ ok, capped?, changed? }` (`from`: a history import of only the days from that one on, `importPastFrom`) | the connection reconcile behind `refreshConnection` and `backfillConnectedTracker` (§2.13); `load()` runs it forward for every connected tracker that isn't archived | NET |
| `startForegroundResync()`, `useForegroundResync()` | §1.3 | |

Risks left: a failed entries read fails the whole load; the store keeps
everything, `settledAt` moves and `loadedAt` doesn't, so a screen built on
`utils/trackerPage.js#missingState` or `screens/shared/LoadNotice.jsx#loadNotice`
says the figures may be out of date (Home and Friends show the cache without a
word: plan, "Known gaps P6.18 left"). A failed load has no periodic retry
beyond reconnect and the foreground resync.

A pass that ends with writes it couldn't send does (`retryLater`): one timer,
which only calls `flush()`, set as long as a 429 asked (`retryAfter`), else 3
seconds, twice that after each try and 2 minutes at most, a little over at
random; a write that lands starts it over. It runs only while the page is on
screen and online: a page that comes back to the foreground with changes
waiting sends them at once, as one back online does. A sign-in that ended
(`FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING`) or that doesn't cover the
app's own records (`SCOPE_MISSING`, `base`) sets none, and a sign-out, a switch
of account and a deletion clear it.

A long run of plain writes goes in one `applyWrites`, at most 200 of them and
100 KB (`state/outboxBatch.js`, `trackerStore#sendTogether`): the entries of a
deleted tracker, and the days an import brought in that it had seen nothing of
(`fresh` on the op). Only ten or more in a row, public entries all, each still
queued as the pass read it and none with a private part behind it; anything else
goes one at a time. Anything but a plain yes from the host (refused, lost, not an
answer to each) and the pass goes on with each of them alone, as if it had been
sent once before without an answer, so it ends as it would have. It takes every
record's turn first (`utils/tabTurn.js#takeTurns`), as each would alone, and looks
at the queue after that. A 429 ends the pass as it always does. With less than a
tenth of the host's limit left (half, for an import: a create counts for three
where a put counts for two) the rest of the pass goes one at a time.

**The snapshot** (`state/deviceCopy.js`) is what the app paints at launch and
all it has offline: the store's own slices, private parts included, on this
device only. It is kept in IndexedDB, a row for each tracker's entries and for
each other slice or few, under a head row that says it is whole. `persist()`
asks for a save after every change; about a tenth of a second later, and at
once when the page is hidden or left, the rows whose slice is another object
than the one last stored are written, all in one transaction.

- **The snapshot and the queue together are what the person last saw.** An op
  leaves the outbox only once the snapshot holds what it did (the drain awaits
  `copyHolds`), and a launch lays what is still queued over it before anything
  is shown. So a tap on the first paint builds on every tap before it, wherever
  the page was closed. Two tabs can still part the two, as they could before:
  a page that ends within that tenth of a second while another tab has sent the
  op it queued, and a load that read the host before another tab logged and
  saves after it. The next launch paints without that log until its load lands.
  Until then the next load in either tab puts it right: where another tab has
  saved since this one last wrote every row, and not since the load began, its
  save writes them all (`copyStamp`).
- **One that can't be brought up to date is given up, never left behind.** A
  save the browser dropped is made once more at once. With no room, or a
  database that doesn't open or answer (5 seconds; 3 at launch, 15 offline),
  saves go to `localStorage` as one value
  (`tracker-cache-v2-<did>`) for a minute; where that won't take it either, the
  next op that lands empties the value, which says there is no snapshot (the
  rows go, where there is no room even for that): the next launch is a new
  device's. So is a snapshot this launch couldn't read, when a change from
  before is sent and nothing has been saved yet. Where none of that can be
  done, an op the host has stays queued, this page neither sends it again nor
  lays it over what a load reads, and the rest goes on; one only this page
  holds leaves the queue all the same.
- **The old value comes first while it holds anything**, since a build from
  before the rows wrote it, or this one in their stead. The first save stored in
  rows, and read back, replaces it. Where there is no IndexedDB it is the
  snapshot, written whole at every change.
- **If a build from before the rows is ever put back**, it neither reads nor
  clears them: an account signed out of meanwhile leaves its rows on the device,
  and one whose snapshot is too long for the old value (about 5 MB) is painted
  from rows older than what was logged since, where a tap at once builds on an
  old figure. So the build that goes out after it must take another `DB_NAME`
  and delete this database (`utils/accountDeletion.js#DEVICE_KEYS` names it
  too). The old value, where there is one, is then the snapshot, else the host.
- None, or none that could be read, is `loading` ("not loaded yet"), never an
  empty account. A sign-out empties the old value at once and the rows a moment
  later (`forgetCopy`, `copiesGone`), at the next launch if the page closed
  first (`sweepCopies`).
- Two tabs: the last to change a tracker's entries, or another slice, has its
  row stored.

Outbox ops are keyed `did::collection::rkey`, or `did::space::collection::rkey`
for a write into a space (`state/outbox.js#opKey`); a later write to the same
key replaces the queued op. An op IndexedDB won't take (no room, no database)
is held in this page's memory and sent all the same (`isStored()` false, an
app update's reload waits: §5.5); it is stored as soon as it can be, and
"Couldn’t queue an offline change." is said only when it can't be sent now
either, once for what waits and not at each try, and not beside a question that
says it (`flush({ asks: true })`).
While there is one, closing or reloading the tab gets the browser's own
question, and a trip to another site (`useAuth().login`, `requestAccess`,
Stripe) sends it first or asks (`hooks/useAuth.js#mayLeave`, the `leave`
overlay); `outbox.letGo()` says the person knows, so nothing asks twice.

### 2.2 Logging, by input method

The three ways to log: the one-tap action (`hooks/useOneTap.js` over
`utils/oneTap.js#oneTapFor`: a row on the Trackers list, Home with no check-in
due), the exact value (a check-in card, the tracker page, the log sheet), and a
past day (the log sheet with a picked day).

| Input | One tap or card answer | Exact value | Past day | Notes |
|---|---|---|---|---|
| number · toggle | `tapToggle(t, entries, { note? })` flips today between kept and cleared | `logNumber(t, 1)` kept, `logNumber(t, 0)` a recorded miss | `logNumber(t, 1 \| 0, { date })`, or `editDay` when the day exists | `untapToggle(t, entries)` = `clearDay(t)`. A check-in's "No" is `logNumber(t, 0)` (D-21, below) |
| number · counter | `stepCounter(t, delta = 1, { date?, note? })` → `Promise<{ ok, value }>` | `logNumber(t, total, { op: 'set' })` | `editDay` or `logNumber({ date })` | A count's own plus (a row, a board's tile, its page's foot) calls it through `hooks/logNow.js#stepNow`, which says what was added, with Undo (spec §10.95). **`stepCounter` is the only tap path**: a serialized per-(uri, date) accumulator, so rapid taps never lose increments. Never reimplement taps with `logNumber`. It skips the guardrail check. Step = `value.entry.step` |
| number · value | `applyPreset(t, preset, note?)` for a quick pick | `logNumber(t, scaled, { op })` | same with `{ date }` | **Sum-goal rule** (see below) |
| number · rating | `logNumber(t, toStored(n, scale))` | same | same with `{ date }` | five buttons from `value.rating { min, max, labels }` |
| time · clock | `startClock(t, { category? })`, `stopClock()` | `addTimeEntry(t, { startedAt, endedAt, category?, note?, durationSeconds? })` | `addTimeEntry` with past times | §2.8 |
| list · note | `addListEntry(t, { text })` | | `addListEntry(t, { text, date })` | |
| list · choice | `addListEntry(t, { choice })` | | `{ choice, date }` | |
| list · composer | `addListEntry(t, { text, title?, images? })` | | `{ ..., date }` | upload images first, NET (§2.9) |
| dataset · form | `addRow(t, { fields, note?, images?, date? })` | | same with `date` | "Log the same again" = `addRow(t, { fields: lastRow.value.fields })` |
| game · scorecard | `startGameSession`, rounds, `endGameSession` (`hooks/useGameMatch.js`) | `logGameSession(t, { rounds, opponent?, result?, date? })` (the log sheet's finished match) | `logGameSession({ date })` | §2.11 |
| project | `toggleMilestone(t, milestoneId)` (manual steps only) | | | §2.12 |

`logNumber(tracker, valueScaled, { date?, op?: 'add' | 'set', note?, presetNote? })` async → `{ ok }`.
It refuses a non-number tracker (silently), an archived tracker (toast), a
connected tracker (toast) and a guardrail breach (`value.entry.min/max`,
toast with the bound). It writes `{ tracker, trackerKind: 'number', date, value,
visibility, createdAt: now, note? }`, and a new day may fire auto-share (§2.19).
A day's note stays when its number is logged again, by this, `stepCounter`,
`applyPreset` or a check-in: a `note` given replaces it, a quick pick's own
(`presetNote`) is written only on a day with none, and `clearDay` takes the
note with the day.

**A figure no record can hold** (architecture rule 23): `logNumber`, `editDay`,
`stepCounter`, `addTimeEntry`, `addRow`, `editRow`, `addGameRound`,
`editGameRound` and `logGameSession` change nothing and answer
`{ ok: false }`, the toast "That number is too large to save." (past 2^53 once
scaled), or "That wasn’t saved: one of its numbers can’t be kept." for a
fraction or NaN, which no form makes. `createTracker` and `createChallenge`
answer null for one, `updateTracker` and `updateChallenge` `false`. The outbox
refuses any write that holds one, with everything of the same rkey in that
write (a row and its private part), and the next load puts back what was drawn.
A day a connected source adds up to one is left out of what is written
(`toWrite`), since each load would write it, be refused and load again.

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
| `clearDay(t, date = today, { own? })` async → the entries deleted | number: delete every record of the day, whichever app wrote it, one this app has logged over since the load included (D-59; `[]` and nothing done when connected; no archived check). `own: true` deletes only this app's record of the day and leaves another app's in view: a check-in's Undo |
| `editTimeEntry(t, entry, { startedAt?, endedAt?, category?, note? })` async | recomputes value and date when the times change; `''` clears category or note |
| `deleteTimeEntry(t, entry)` async | |
| `editListEntry(t, entry, { text?, title?, choice?, images? })` async | needs text or choice after the edit; `images` undefined keeps the photos, `[]` removes them all, an array replaces them (the kept ones plus new uploads, already blob refs, capped at four; `utils/journal.js#imagesForEdit` builds it). A removed photo's blob goes from the PDS with the edit |
| `deleteListEntry(t, entry)` async | |
| `editRow(t, entry, { fields?, note? })`, `deleteRow(t, entry)` async | |
| `deleteGameSession(t, session)` async (alias `cancelGameSession`) | |
| `restoreEntry(t, entry)` async | Undo for any delete (an rkey-addressed re-put); also undoes a number `clearDay`, once for each entry it gave back. Sorts by `createdAt` or rkey, so a restored past entry can sit out of order until the next load. Not for an entry with photos: the PDS drops a deleted record's unreferenced blobs, so the re-put is refused. `entryActions.deleteEntry` offers no Undo for one (`photoCount`; its toast names the photos) and deletes it only after its `confirm` resolves true (the journal, History and a friend card ask with `journal/DeletePhotosSheet.jsx`); without a `confirm` it refuses (false, nothing written) |
| `setEntryVisibility(t, entry, 'public' \| 'unlisted')` async → `{ ok }` | per-entry discoverability; 'public' shows only while its tracker is public too (D-38), so offer it only then |

One dispatch by substrate lives in `utils/entryActions.js`:
`editTargetFor(tracker, entry)`, `deleteActionFor`, `deleteEntry(tracker,
entry, { actions, toast, confirm, milestoneId })` (with Undo, none for an entry with
photos, see `restoreEntry` above), `liveEntryFor`, `readingOf`, `photoCount`,
`deletedWords`. The calls behind it:

| Substrate | Edit | Delete | Undo |
|---|---|---|---|
| number | `editDay(t, date, v)` | `clearDay(t, date)` | `restoreEntry(t, entry)` for each it deleted |
| time | `editTimeEntry` | `deleteTimeEntry` | `restoreEntry` |
| list | `editListEntry` | `deleteListEntry` | `restoreEntry` |
| dataset | `editRow` | `deleteRow` | `restoreEntry` |
| game | the scorecard (`hooks/useGameMatch.js` over `addGameRound`, `deleteGameRound`, `editGameRound`) | `deleteGameSession` | `restoreEntry` |
| project step | `toggleMilestone` | `toggleMilestone` | `toggleMilestone` |

`setVisibility(tracker)` does not restamp past entries. The feeds and profiles
show an entry only while it is public and its tracker is too (D-38;
`feedItem.js#entryOnProfile`), so taking a tracker off your profile hides its
past entries, and making it public brings back only those that were public. Copy
must not imply that making a tracker public publishes its history.

### 2.4 Trackers

| Call | Does |
|---|---|
| `createTracker(substrate, fields, { space? })` async → tracker | TID rkey; record `{ $type, ...fields, createdAt, updatedAt }`. Visibility left undefined takes `preferences.defaultVisibility` (`getDefaultVisibility()`, absent: public, D-6, D-35; unlisted while the settings haven't been read whole, `settingsSettled()`); a space forces unlisted. A health tracker's is always passed, picked by its owner (`utils/healthData.js`). Stamps `engagement` from `preferences.defaultEngagement` unless set or `'everyone'`. Clamps `prompt`; drops a `source` the destination can't reference and unlinks a step whose tracker it can't reference (the step stays, plain and not done: the leak rule, `keepReachableLinks`). `fields` must already be lexicon-shaped: build them with `utils/trackerDraft.js#buildFields(draft)` (`draftFromPreset(preset)` for a preset) |
| `copyTracker(substrate, record, source { uri, did?, handle? }, { space?, visibility?, heart?, now? })` async | Track this too, Duplicate, Discover save: strips timestamps, archive, what it reached (`reached`, D-46) and the source's visibility, so the copy takes the account default (D-20; `visibility` overrides; Duplicate's is never more than its original's), keeps a workout's heart rate off your profile unless `heart` is `'public'` (D-35; a duplicate's own columns keep what they say), drops the iOS app's `health` link, resets manual milestones (and strips `done` off linked ones), re-stamps `connection.connectedAt` and drops `backfilledAt`, adds `source`; keeps `share`, `engagement` and `goal` as they were. Track this too passes someone else's record through `utils/trackerPage.js#foreignCopy` first, which drops their `share`, `engagement` and unit pin (`unitOverride`, on the record and on each column: the copy reads in its new owner's system, D-25) and unlinks their linked steps (`screens/friends/trackToo.js#trackThisToo`, `screens/tracker/RemoteTracker.jsx`); Duplicate passes the tracker's own value with a renamed copy, its `dimension` and pin kept. A workout's `routes` (P8.6): `foreignCopy` drops them, and `copyTracker` drops them too whenever `source` names another account's DID, so a copier starts with routes off; Duplicate keeps them |
| `updateTracker(t, fields)` async | merge; a key set to `undefined` is removed. Name, description, icon, color (`undefined` for grey), prompt, unit, `dimension` and `unitOverride` (§1.4), presets, rating labels, counter step, categories, vocabulary, fields, rollups. Every create and update passes through `utils/measureRecord.js#cleanMeasure`, so connecting a tracker or making an amount a count, a yes or no or a rating drops its `dimension` and `unitOverride` (the settings' connection editor also moves its goal back out of base units). `false` when a figure in it can't be kept (§2.2), and nothing is changed |
| `toggleArchive(t)` | reads the passed object's `archivedAt` |
| `setVisibility(t, 'public' \| 'unlisted')` | |
| `setTrackerEngagement(t, mode \| '')` | `''` clears it, and viewers then read everyone (the account default is never inherited). Tracker settings save a real mode instead: `updateTracker(t, { engagement: utils/engagement.js#engagementToSave(mode) })` |
| `applyEngagementToAll(mode, { include? })` async → count | overwrites per-tracker choices; `include(t)` narrows the set (You's settings leave out space trackers); a tracker already on `mode` is counted, not rewritten |
| `setTrackerPrompt(t, prompt)` | the check-in question, trimmed and clamped to 120 graphemes (`PROMPT_MAX`); `''` clears it |
| `deleteTracker(t)` async | deletes the record and **every entry** (bulk), removes it from every area holding it (`areasContaining`, so one kept in the personal space leaves its area's part, through `setAreaMembers`) and from a folder in a space, and from every check-in's `trackers` (past occurrences keep the URI), cancels a clock running on it, and forgets a refusal noted for it. It doesn't clean linked milestones, widgets or participations: readers skip unknown URIs |

Locked once entries exist (print why, spec §7: "fixed once you log"):
`inputMethod`, number `scale` and `dimension` (`utils/trackerForm.js#locksFor`'s
`dimension`: a free-text amount with entries can't become measured, and a
measured one keeps its base unit and scale), `rating.min/max`, dataset field
`type`, `scale` and `dimension`, a rating column's range, and for a game
once matches exist the format, a cricket scorecard, a score column's type
and precision once it holds data, and the column the score adds up
(`utils/gameScorecard.js#gameLocks`,
`screens/tracker/settings/GameEditor.jsx`). Reason text:
`utils/trackerSettings.js#lockNote(count, what)`. Fixed at create: the
destination (public repo or a space). Never locked: everything else,
`unitOverride` and a measured one's `precision` included (neither changes a
stored figure; `trackerForm.js#setPlaces` and `setColumnPlaces` round the
goal, metrics' targets and quick picks when it goes down). Gaps to
know: `polarity` (build or break a habit) is never stored, it only seeds the
default goal; changing `scale` with zero entries keeps the quick picks,
the goal and the metrics' targets reading as they did, at the new precision
(`trackerForm.js#setPrecision`); renaming a category or choice word does not rewrite past
entries; guardrails (`entry.min/max`) have no editor.

### 2.5 Goals

| Call | Does |
|---|---|
| `setGoal(t, goal)` | write a complete `#goal`; build it with `utils/goalForm.js` (through `hooks/useGoalForm.js`) |
| `clearGoal(t)` | |
| read | `deriveGoalStatus(t, entriesFor(t.uri), { now })`; "is Save offered" with `goalEquals(a, b)`; the last N periods with `goalPeriods(t, entries, goal, 4)` (both `utils/trackerSettings.js`); words with `goalWords(t, goal)` (`utils/goalText.js`) |

### 2.6 Areas (D-27: a folder with a page of its own)

The UI says Area and Areas; the record (`app.ethogram.folder`), the
collection, the store's calls and `?group=folder` keep `folder`. An area is
a public folder in your repo (`utils/areas.js#isAreaFolder`); a group's
descriptor folder never is (§1.2), and no screen, list or picker shows one.
A public folder can't name a space tracker (the leak rule), so an area that
holds trackers from your personal space keeps its whole order in a private
part there (`app.ethogram.folderPart`, the folder's rkey,
`{ folder, members, createdAt, updatedAt? }`; `docs/SPACES.md` "Areas").
The folder never names its part. An area with no private member writes
exactly what a folder always did.

| Call | Does |
|---|---|
| `createFolder(fields)` async → folder | in the public repo (`visibility` unlisted unless given); `fields.members` is the whole order: a member kept in the personal space goes in the part, put with the folder (a new rkey has no part anywhere, so it never waits on the gate) |
| `createArea({ name, description?, members }, { quiet? })` async → folder | an area: the name trimmed and held to the lexicon (100 graphemes, 200 bytes), no icon; a member that can't be in an area here (`areas.js#canJoinArea`: a tracker in a group's space, or one in the personal space where no part can be written) is left out, and said unless `quiet` (first run) |
| `seedArea({ name, description?, draft, system? })` async → `{ folder, created }` | a template's area: the ticked new trackers one at a time through `createTracker` (`areas.js#templateSeedItems`), then `createArea` holding them and the ones you had in the template's order (`templateFolderMembers`), then the first sync of a connected one |
| `setAreaMembers(folder, order)` async → `{ ok, refused }` | **the** write of an area's whole ordered member list: `order` holds its public members and its personal-space trackers (start from `areaMembersOf(folder).order`, which keeps the members a screen doesn't draw in their slots). `areas.js#splitMembers` by `privatePartSpace()`: the folder gets the public subsequence (written only when it changed), the part the whole order (when it changed and `areaGateFor` is `'ready'`; its own outbox op, keyed `did::space::folderPart::rkey`), a part held is deleted once no member is private, and with no part space (`'keep'`) only the folder is written and the part is left as it is. A personal-space tracker added while the gate is `'loading'` or `'unavailable'` is left out and toasted (`areas.js#privateUnsavedWords`, its name in `refused`), a group-space one with `LEAK_REFUSED.folder`. A folder in a space (a descriptor) is written as before |
| `updateFolder(folder, fields)` async → `{ ok, refused }` for an area written through the split | an area's `members` in `fields` are its whole order (setAreaMembers' write, the name and description with it; a plain area given no space member is written as a folder always was); without them only the folder is written and the part is untouched, unless the folder was written before the leak rule and names a personal-space tracker: then its whole order goes through the split, moving it to the part where the gate is `'ready'`, else the edit is refused and said (`privateUnsavedWords`). An emptied description is taken off |
| `toggleFolderMember(folder, uri)` | toggled in the joined order (a new one at the end), so the part's trackers keep their places; a tracker's settings and New tracker choose its areas through it. A plain area (no part held, no space named) given a public member keeps the raw write it had before P8.4 (a gone tracker or a board it lists keeps its place) |
| `deleteFolder(folder)` async → `{ folder, part }` | the folder and its part, only where `areaGateFor` is `'ready'`: the one held, else (the parts read whole this session) a delete of one made on another device (one that isn't there is no failure). Before the parts are read no part delete is queued (this session's sweep keeps that part, so this Undo finds it; a later session's or another device's whole load sweeps it once its folder is gone: an Undo after another device's sweep brings the area back with its public members only, a known gap), and where spaces don't work only this device's copy is dropped. Its trackers stay. The result is the Undo's |
| `restoreArea({ folder, part })` async → folder | Undo of a delete: the folder back at its rkey (createdAt kept), its part where one was held and the personal space can be written, each put under the key its delete was queued with; where spaces don't work the copy held here comes back, never queued |
| `deleteTracker`, `deleteChallenge`, `leaveChallenge` | take the tracker or challenge out of every area holding it (`trackerStore#dropFromAreas`; `leaveChallenge` only for someone else's challenge, since one of yours stays in your areas): a plain area by its raw members as before P8.4, any other through `setAreaMembers`' split |
| `folderPartOf(folder)` | the part row the store holds (`state.folderParts`), or null |
| `areaGateFor(folder)` | may its part be written now (`areas.js#areaPartGate`): `'ready'` (a part held, or the parts read whole this session), `'loading'` (the personal space exists, but neither), `'unavailable'` (no part space here). A part this device deleted with its last private member this session counts as held, so the Undo is written |
| `areaMembersOf(folder, { challenges? })` | the join (`areas.js#areaMembers` over the store's trackers and `privateRead`): `{ members, order, missing, unavailable, partUnavailable, hasPart }` |
| `areaOrderOf(folder)` | the whole order an edit of the area starts from, its private part's while that hasn't been read (D-80) |
| `areasContaining(uri)` | the areas whose joined order holds it (a private tracker found through its area's part) |
| `getAreaPartsState()`, `useAreaPartsState()` | one frozen `{ partSpace, read, reachable, privateRead }`, the same object until a field changes: where a part goes, the parts read whole this session, whether they can be read on this device, and whether the personal space's trackers were read whole |

**The join** (`areas.js#joinedOrder`, `areaMembers`). The part's order
comes first: a public URI in it counts only while the folder still lists it
(so a public member removed where the part couldn't be read stays removed),
a personal-space URI while it is listed at all; then the folder's other
members in the folder's order. With no part, the folder's order. A tracker
that is gone leaves the order (`missing`); a personal-space tracker the
store doesn't hold keeps its slot (`unavailable`) until the personal space's
trackers were read whole this session (rule 9); every challenge stays (one
you joined is read on its own). A reorder made where the part couldn't be
read changes only the folder, so where the part is read its order wins.

**Load.** `spaceService.loadSpaceBundle` takes `app.ethogram.folderPart`
from a space whose type declares it (the personal space) beside `entryPart`;
`mergeSpaceData` gathers the rows into `folderParts` and `folderPartsRead`
stamps `folderPartsAt`. A failed part read keeps the parts held (never read
as none), and where spaces turn out not to work here the held parts stay too;
where spaces work and there is no personal space, the parts read whole as
none. After a whole load, a part whose folder is gone
(`areas.js#partsOfGoneFolders`) is left out, and deleted by the next one that
finds it so (`stillGone`), once a session: a folder the
host still lists counts as present even while its delete is queued here,
and the part of an area deleted this session with no part delete queued is
kept for this session, so the area its Undo brings back joins it again. Leveling, the
first-run gate and Your data's `folders` read `state.folders` (the public
folders, plus the group descriptors, which leveling scores as "Groups you
named"), never a part (XP never counts a part); Your data carries the parts as
`folderParts`.

**Backstops.** `enqueuePut` refuses a public folder naming a space URI and a
part that isn't its own folder's, in the personal space, naming nothing kept
anywhere else ("A change that would have made private space data public
wasn't saved."); the drain drops either if one is ever queued.

**The page** (`screens/area/Area.jsx`, `AreaSheets.jsx`, §6.5a) reads
`hooks/useArea.js#useArea(uri, { now, did })` →
`{ folder, part, gate, model, drawn, items, candidates(query), add(uris),
remove(uri), move(uri, ±1), saveDetails({ name, description }),
deleteArea() }`: the folder (your area, or null), `folderPartOf`,
`areaGateFor`, the join (`areas.js#areaMembers` over `useAreaPartsState()`'s
`privateRead`), what it draws (every tracker and project, and each challenge
`hooks/useChallengeList.js` holds), the challenge rows' items, and the edits,
each reading the area as it is at that moment and written at once through
`setAreaMembers` (`move` through `utils/folders.js#moveMember` over the drawn
members, the others keeping their slots; `remove` with Undo back into its
slot), `updateFolder` (Edit details, `cleanDetails`: the name 100 graphemes
and 200 bytes, the description 1000 and 2000), and `deleteFolder` with
`restoreArea` as the Undo. `candidates(query)` is `areas.js#areaCandidates`:
your live trackers and public challenges not in it, by Trackers' search, a
personal-space tracker only while the gate is `'ready'`. The head's count is
`areas.js#areaReading`, the lock line `privateMembersLine` with
`SPACE_COPY.notEncrypted` (`ui/PrivacyNote`), the set-aside line counted
(`areas.js#areaPrivateWords`: "1 private tracker hasn’t loaded yet." while
the personal space is reachable and its trackers weren't read whole, else
"…isn’t available here."). The page's edits start from the join, never the
raw folder. Members draw through `screens/trackers/TrackerListRow.jsx` (its
ctx carries `usePartsState()`) and `screens/groups/ChallengeRow.jsx`
/ `UnreadRow` with `compact` (ListRow's `density="tracker"` and a 36px
`RowIcon`, TrackerRow's measure; standings through `useChallengeBoard`,
dark until the AppView answers). Open on Trackers goes to Trackers grouped
by area with `state.area` (the folder's URI): the list brings that group
into view and focuses its heading link once, then drops the state. A missing or failed area is `utils/trackerPage.js#missingState`
over `screens/shared/MissingRecord.jsx`, a stale refresh `LoadNotice`.

**Templates** (`constants/areaTemplates.js`): `AREA_TEMPLATES`, 15 frozen
`{ id, name, blurb, presetIds, persona }` from first run's `PERSONAS` (not
Essentials), named for what they hold (athlete Training, writer Writing,
artist Art, engineer Engineering, parent Family, student Study, gardener
Garden, farmer Farm, cook Kitchen, musician Music, reader Reading, cinephile
Film and TV, musiclover Listening, taster Tasting, gamer Games; P8.7's
Running and Cycling will come with `persona: null`), and
`getAreaTemplate(id)`. New area (`screens/trackers/NewArea.jsx`, opened by
`FolderTools.jsx#NewFolderButton`) builds its checklist with
`areas.js#templateDraft(template, { trackers, starts })` (one you already have,
`existingForPreset`: live, the same substrate and name, case and spacing
aside, not in a space) and makes it with `seedArea`, or `createArea` for
Start empty, then `app/nav.js#openArea(folder)`. A new one about health, or a
workout's heart rate, has no default there: `areas.js#templatePicks(draft)`
lists what is still to pick, and nothing is made until each is (D-35).

**Trackers grouped by area**: `utils/boardGroups.js#folderGroups(trackers,
folders, { withEmpty, parts, privateRead, partsLoading })` over
`hooks/useTrackerGroups.js` (the parts joined, so a private tracker draws
under its area), each heading a link to `areas.js#areaPath(folder)`. An
area with no live tracker carries meta '' or its challenge count ("1
challenge") and a line: "Nothing in it yet.", "Its trackers are archived.",
"No trackers in it yet." (challenges only) or the counted private words
(`areaPrivateWords`); there is no "Empty" meta. The
record has no order field, so areas keep the store's order among
themselves. The pure model is §4.8.

### 2.7 Check-ins

From D-1, D-2, D-11, D-17 and D-19; the lexicons are in §9.

| Piece | Where | Calls |
|---|---|---|
| Setup singleton `app.ethogram.checkins`, rkey `self` | PDS, public; the private check-ins in a second one in the personal space (D-50: `createCheckin({ private: true })`, `updateCheckin(id, { private })` moves one) | `state.checkins`, the two joined (`utils/privateCheckins.js#joinCheckins`); `saveCheckins(fields)` (merge-write), `createCheckin({ id?, name, trackers?, schedule?, paused? })` → check-in \| null (at most 32: "You can have up to 32 check-ins."), `updateCheckin(id, fields)`, `deleteCheckin(id)` (past occurrences stay; this device forgets its times), `reorderCheckins(ids)`, `reorderCheckinTrackers(id, uris)`, `moveCheckinTracker(id, uri, toIndex)`, `toggleCheckinTracker(id, uri)`, `setCheckinPaused(id, bool)`, `pauseCheckins(until)` → `{ ok }`, `resumeCheckins()`; a pause is recorded in `pauses` so its days stay out of streaks. Reads: §1.2 (`getCheckins`, `checkinById`, `checkinsPaused`, `useCheckinConfig`, `useCheckinsKnown`). Over a record not known on this device each write reads it first or refuses (§2.16). OFF |
| Occurrences `app.ethogram.checkin`, rkey `<id>-<YYYY-MM-DD>-<n>` | PDS, public; a private check-in's in the personal space (`record.space`; `publicOccurrences` leaves them out) | `state.checkinRecords`; `startOccurrence(id, date, n)` → Record (idempotent: one already there comes back untouched), `answerOccurrence(occ, uri, { entryRkey?, entryUri? })` (pass the entry a time, list, dataset or game answer wrote, D-19; a number answer needs none), `skipOccurrence(occ, uri, …)`, `unanswerOccurrence(occ, uri, { reopen? })`, `finishOccurrence(occ)` (keeps the first `finishedAt`); `occ` is the rkey or the Record, each → `{ ok }`; aliases `answerInOccurrence`, `skipInOccurrence`, `unanswer`. Reads: `occurrenceByRkey`, `occurrencesFor(id, date?)`, `useCheckinOccurrences()`. Every edit to one occurrence coalesces on its key, and the drain merges a put with the PDS copy another device may have written (`utils/checkinFlowMerge.js`), then names the version it merged from (`swapRecord`: the copy's cid, or null when it showed none), so a write landing in between is read and merged in turn, up to five times, before the put waits for a later pass. OFF |
| This device (localStorage, by DID) | `tracker-checkin-device-<did>`, `tracker-checkin-later-<did>`, `tracker-home-letgo-<did>`; `tracker-keyboard-shortcuts` device-wide (D-17) | `state/checkinDevice.js`: `useCheckinDevice()`, `getCheckinDevice()`, `deviceSettingsFor(id)` → `{ times, window, remind }` (the times and the window also go to the private settings and come from them, the later one winning: `trackerStore#syncCheckinTimes`, D-50), `setCheckinDevice(id, { times?, window?, remind? })`, `laterFor(id, date)`, `setLater(id, date, uri, on)`, `clearLater(id, date)`, `letGoSet()`, `setLetGo(key, on)` (last night's catch-up let go, D1b), `keyboardShortcutsEnabled()`, `setKeyboardShortcuts(on)`. Sign-out forgets the account's keys and drops the push subscription (`settleDeviceSignOut`) |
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

The clock is the PDS singleton `app.ethogram.timer/self`, so it follows
the account across devices. The one exception is a clock on a space tracker,
which lives only on this device (the leak note below); don't build any other
device-local clock.

Each write of the singleton names the clocks this device knew of
(`op.clocks`), and the drain reads the host's before it sends one
(`yieldsToAnotherClock`): a clock it finds that isn't among them was started
on another device meanwhile. A stop leaves that one running; of two starts
the later runs, and the earlier is logged up to it, on a tracker this device
hasn't read yet too (its record is read first; while it can't be, the write
waits).

A change of category or note (`op.over`) is written only over the clock it
was chosen for: the host's is read first and put over that version
(`putClockChange`, `swapRecord`). When the host has no such clock any more
nothing is written, and this device lets the clock go as a load that read
that would: the running clock leaves the screen, or the other device's
shows, and the session it logged comes with the reload. Chosen before the
clock's start has left, it goes with the start.

| Call | Does |
|---|---|
| `startClock(t, { category?, note? })` async | stops and commits any running clock first (returns that result, or `null`); if that one can't commit (archived), the new one doesn't start. It checks neither the substrate nor archive on the new tracker: a clock started on an archived tracker commits only after it is unarchived, and one started on a non-time tracker never commits (every stop returns `{ ok: false }` and the clock keeps running until `cancelClock()`). Pass a live time tracker |
| `stopClock()` → `Promise<null \| { ok, rkey } \| { ok: false }>` | single-flight; under 1 s is discarded (`null`); tracker not in the store: the clock keeps running while the tracker may only not have loaded ("This clock's tracker hasn't loaded yet. Try again in a moment."), and is discarded once it is gone for good, which for a public one is once the last load read its collection without it (a space one says "This clock's tracker is gone, so its session wasn't saved."); archived: toast, keeps running, `null`; else `addTimeEntry`, and the singleton is deleted only on `ok`. The store pushes no success toast: a Stop says what it logged through `hooks/useTrackerClock.js#stopClockWithToast` ("Logged 1h 06m of Reading"; Home's today row calls `stopClock()` and words the same toast itself, `screens/home/HomeToday.jsx`), and the check-in's clock card calls `stopClock()` with no toast, its card being the answer (`hooks/useCheckinFlow.js`) |
| `cancelClock()` async | discard with no entry |
| `restoreClock(running)` async → `{ ok }` | puts back a clock `startClock` stopped (the check-in's Undo), as it was; only while no clock runs |
| `isLocalClock(running?)` | the clock is on a tracker in a space and can't sync (a group's, or a sign-in that can't write one to the personal space yet): kept on this device only |
| `settleLocalClock()` async → bool | commits a device-local clock before sign-out; false when it couldn't (`logout` then asks) |
| `setClockCategory(category \| null)`, `setClockNote(note)` | re-put the singleton, over the clock it was chosen for only |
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

Leak: the public timer singleton stores the tracker URI, so a clock on a space
tracker never writes it. One on a tracker in your private space has a singleton
there (`running.space`, D-50) and follows you to another device. Any other lives
only in this device's store and snapshot (`isLocalClock`), and the strip says
"Only on this device" (`app/RunningClock.jsx`). A public singleton naming a space
tracker (written before that rule) is moved to the device and deleted at the next
load.

### 2.9 Lists

`addListEntry(t, { text?, title?, choice?, date?, images? })` async → `{ ok, rkey }`
(needs text or choice; refuses an archived tracker with a toast; no substrate
check, so pass list trackers only; `images` is cut to 4),
`editListEntry`, `deleteListEntry`. Images: first
`utils/images.js#uploadEntryImages(oauthClient, [{ file, alt }])` →
`[{ image, alt }]` (NET: refuse offline and say so; images cannot ride the
outbox), then `addListEntry({ ..., images })`. Show them with
`resolveImageUrl(did, img)` (async, NET). Max `MAX_ENTRY_IMAGES` (4);
`prepareImage` draws every picture again, a small one too, so nothing the
camera wrote (where a photo was taken) goes up with it: a PNG or GIF stays a
PNG while it fits, one you can see through stays see-through, the rest are
JPEGs, long edge at most 2048px, under 950 KB, an animation its first frame.
Given `AVATAR`, as an account's and a group's picture are (a banner isn't), it
is at most 512px and about 150 KB, or under the 950 KB where it can be seen
through.
It throws "That image couldn’t be read. Try another." or "That image is too
large even after resizing." Both upload helpers call it, so a screen never
does. The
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
and the check-in's workout form (`screens/checkin/WorkoutForm.jsx`), which
also names a column typed with what no record can hold, words no figure is
read from ("5 km") or one too large (`unheldFigures`; `draftToFields` never
writes one). Rollups:
`analytics.parseRollupExpr(expr, keys)` (throws on bad input),
`evalRollup(ast, vars)`, and `dataset.js#rowRollup(entry, ast, fieldScales)`.
`NUMERIC_FIELD_TYPES` (with `toggle`) is the one list; `MEASURE_FIELD_TYPES`
(without it) is what a best or headline figure reads (`headlineMeasure`,
`bestPerField`, `weeklyVolume`, `lastSession`).

**Private fields** (D-26, P8.3; the rules are `utils/fieldPrivacy.js`, §4.7).
Pass the row as the store holds it (joined) and whole `fields`; the store
splits:

- `addRow` splits by each column's visibility now (`splitRow`): the entry gets
  the public and off-your-profile values, the part the private ones, both
  queued (OFF). The part goes to `privatePartSpace()`; where that is null its
  values aren't written anywhere and a toast names the column ("Heart rate
  wasn’t saved: it’s kept in your private space, which isn’t available
  here."; "Heart rate and Calories weren’t saved: they’re kept …" for
  several). Lock those inputs first (`hooks/usePrivateInputLocks.js`, and
  `utils/rowLocks.js#withoutLocked`, `unlockedDefs`; `lockedOnce` for several
  new rows at once, so the toast is said once).
- `editRow` re-splits by the current visibility (`resplitRow`): puts the part
  when its values change, deletes it when none are left. Only when writable
  (`privatePartSpace()` set, and the row carries its part or `state.partsAt`
  is set); otherwise every private value stays where it was.
- `deleteRow` deletes a part only when the store holds it (joined in or
  listed) and remembers it with the row; `restoreEntry` (Undo) puts both
  back. A part the store doesn't hold is never deleted blind: it stays where
  it is, so `restoreEntry` and a check-in's revert find it joined again. A
  part whose entry is gone is kept after a whole load, never joined and
  never deleted (no sweep: an orphaned part is private and read by
  nothing). `deleteTracker` deletes every part naming the tracker.
- Each writer queues a row's entry op and its part op in one outbox
  transaction (`trackerStore#enqueueBatch`: `addRow`, `editRow`,
  `deleteRow`, `restoreEntry`, `importWorkouts`, `deleteTracker`; an
  area's folder and part in `createFolder`, `writeArea`, `deleteFolder`,
  `restoreArea`), under one outbox lock per tab with the drain's snapshot
  and its refusal decisions. An entry (or folder) op carries `since`, the
  oldest write it stands for that no pass has sent (an op replacing one a
  pass in this tab took, whose request left, or that this page didn't
  queue, from before a relaunch or a sign-out or another tab's, starts its
  own); a part op
  carries `versions`, oldest first, each tagged with the `since` of the
  entry op queued with it (0 for a part written alone, or the part the
  host had when the op was first queued).
- The drain (`trackerStore#drainOrder`) sends a part op after every queued
  op on its public entry and on the tracker it names (an area's part after
  its folder's), whatever their stamps, and never while that write keeps
  failing. An op another tab has sent, or queued over, since the pass read the
  queue isn't sent from here, where it would land on top of the later one;
  one queued over in this tab is, and the later one, which another tab may have
  sent by then, goes again after it, unless the host has something later still
  (`newerGoesAgain`). Only one tab sends a record's writes at a time: the drain
  takes its turn (`utils/tabTurn.js#takeTurn`, `tracker-write::<op key>`, over the
  Web Locks API) before that look at the queue and ends it with the answer; one
  waited for 35 s is taken, with every other its tab kept, since a frozen tab may
  never end its own. An entry (or folder)
  write refused for good decides that rkey's
  live part op before the refused op leaves the outbox (`partDecision`):
  the versions tagged at or after its `since` (or with a write this tab
  saw refused) go, but when the refused op may have landed (this page
  didn't queue it, or its request got no answer: `mayHaveLanded`) only
  those after its `since` go, its own counted as unsure; the newest left
  that is tagged 0 or rode with a write this tab saw land is sent, with
  the fields of any later put whose write's answer never came merged over
  it (a later delete skipped); the op is deleted when that is the host's
  part already. While a newer write of the record is queued, nothing is
  sent or changed that pass. The reload shows the row as the host has it:
  at worst a stale part, or one merged column by column (a value from a
  write that may not have landed beside the host's entry), not a lost
  value to a refusal of the public write (but for a second tab on the same
  outbox whose pass took an op this page queued, whenever that pass ran,
  the part's own write refused for good, dropped and said by the
  dropped-write toast as any refused put, and an evicted outbox:
  `docs/SPACES.md`). The refusal clears `partsAt` (`folderPartsAt` for a
  folder) until a whole read, so no part is written blind; a decision that
  rewrites the part op to a put holds that record as the store's part
  (`holdSentPart`), and one that drops or rewrites it marks the rkey, so
  an edit leaving the part as held still queues it (`_partsDecidedAway`).
  A part op's `versions` have no hard cap (one more per round whose answer
  never came, and per relaunch or sign-in with an edit while it is
  queued).
- `importWorkouts` deletes only a part the store holds, never one blind;
  a part it doesn't hold is left, an orphan kept and ignored.
- A form with no private column, and a tracker in a space, writes exactly as
  before. The backstops: enqueue refuses a part bound anywhere but the
  personal space, and an entry gaining a private value its stored entry
  didn't hold; both say the leak toast spaces already use ("A change that
  would have made private space data public wasn’t saved."), and the flush
  drops a queued part bound anywhere else with the same words.

**Workouts** (D-28, P8.5; §1.4, §4.9). A workout's row goes through the same
`addRow`, `editRow` and `deleteRow`, unchanged: a manual log asks no start
time, so it writes no `startedAt` or `endedAt`. Its moving time is typed and
read as a clock only in `utils/dataset.js`, gated on
`workout.js#isMovingField`: `rowToDraft` gives the clock text
(`movingText`, "52:10"), `draftToFields` writes whole seconds
(`parseMoving`), and `movingError(fields, draft, { tracker, locale })` is the one
refusal ("Moving time needs h:mm:ss, mm:ss or minutes.", `MOVING_ERROR`),
which the log sheet and the check-in's card check before anything is
written. Its distance is typed in the reader's unit through the figures
adapter, as any measured column (a swim's or a row's metres or yards).
`updateTracker` keeps the stored `entryMode` whatever a patch says (a
workout stays one, a plain form never becomes one); the sport goes through
like any field.

**Routes and imports** (D-28, P8.6; §4.10). Only an import
writes a route; `addRow`, `editRow` and the check-in's card never add one,
and an edit keeps a stored route, `auto`, `startedAt` and `endedAt` as they
were.

| Call | Does |
|---|---|
| `importWorkouts(tracker, workouts, { now })` async → `{ ok, written: [rkey], skipped: [{ rkey, reason: 'elsewhere' \| 'invalid', trackerUri? }], routes: 'kept' \| 'none' \| 'unavailable' \| 'loading' }` | `workouts` are `[{ rkey, startedAt, endedAt?, fields, route? }]` (`utils/workoutImport.js#importRows`; `route` already in the stored shape, never points). Each is one form row, the record key for key `{ $type, tracker, trackerKind: 'dataset', date, startedAt, endedAt?, fields, route?, visibility, auto: true, backfill?, createdAt }` (`createdAt` = `startedAt`, `route.js#importTimes`), split by `fieldPrivacy.js#splitRow` with the route: Public's trimmed route in the entry, a private one in the part, none when off; private routes where the part can't be written save no route anywhere (`routes: 'unavailable'`), and before the space has answered nothing is written (`'loading'`). A row this tracker already holds keeps its hand-added `note`, `title` and `images` and its own `backfill`; an rkey another tracker holds is skipped (`'elsewhere'`). One state change, one snapshot and one outbox batch; never a post, a toast or a haptic per row (OFF) |
| `routeWriteState(tracker)` | where a workout's routes are written now: `null` (not a workout, routes off, or in a space), `'public'`, `'private'` (the personal space can be written), `'unavailable'` (private, and spaces don't work here or there is no personal space: no route is saved) or `'loading'` (private, the space check hasn't settled). Reads a settings draft's `routes` too |
| `useRouteWriteState(tracker)` | the same, re-rendering when the store or the space state changes it |
| `heldEntryRkeys()` | `Map<rkey, trackerUri>` of every entry rkey the store holds (entry rkeys are repo-wide: "Already in Running"), the same Map until the entries change |

The enqueue backstop refuses a public entry gaining a route that isn't
trimmed, or any route on a tracker whose routes aren't Public, unless it is
exactly the route the stored entry already held
(`fieldPrivacy.js#refusesEntryRoute`); deleting a row or a tracker deletes
its part, a route-only part included.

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
result?, date? })` (a past match, from the log sheet, whose scores
`gameScorecard.js#pastErrors` refuses where they aren't numbers). The live match:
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
startDate, targetDate, actualPct, today })`. The steps a page, its settings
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
| `connectTracker(t, connection)` async: writes the config (keeps `connectedAt` and `backfilledAt` when the source is unchanged: `linkSources.js#sourceKey`), then syncs | OFF write, then NET |
| `disconnectTracker(t)` async: keeps the logged entries, and those an import still reading brings in | OFF |
| `refreshConnection(t)` → `{ ok, capped?, changed? }`: forward sync (`syncConnectedTracker(t, { history: false })`). `{ ok: false }` for an archived tracker (counted once it is back), and when what it counts was changed while the source was read | NET |
| `backfillConnectedTracker(t)` → same: history import (`history: true`; tags pre-`connectedAt` days `backfill`; additive when the read was capped, and a whole read recounts the past, removing auto days that no longer count) and stamps `connection.backfilledAt` on success if the tracker is still connected; no toast | NET |
| `backfillWithFeedback(t)`: `backfillConnectedTracker` plus the toasts (§2.23) | NET |
| `importPastFrom(t, day)` → same: a part import, the days from `day` (`YYYY-MM-DD`) on, each before `connectedAt` marked `backfill`; days before `day` are neither read in nor taken away, and `backfilledAt` is not stamped. `{ ok: false }` for anything but a day. Where a tracker suggested from another app starts (D-45, `appSuggestions.js#pastFor`) | NET |
| `readOtherApps()` → `{ reads: { [collection]: { records, capped } } } \| null`: `describeRepo`, then the collections `appSuggestions.js#suggestionReads` names, each a few pages deep, in parallel. `null` when the repo's collections can't be read (never read as none); a collection whose read failed is left out. Asks `mayWrite` before and after. Call it through `hooks/useAppSuggestions.js` | NET |
| `previewConnection(connection, scale)` → `{ records /* a count */, entries, capped } \| null` (null only with no agent or no collection); **throws** when the source read fails, so catch it | NET |
| `fetchRepoCollections()` → NSID[] (`describeRepo`; `null` when the read failed, never throws) | NET |
| `fetchOtherLinks()` → `[{ collection, linkPath, records, people }]` (what else names the account, D-69; `null` when the index couldn't say, never throws). Only on a press | NET |
| `fetchPublications(connection, { picked })` → `{ own, seen, named, capped }` (what Which publications lists, D-79; `null` when the account couldn't be read, never throws). Only once picking has begun | NET |
| `fetchPublicationNames(uris)` → `{ [uri]: value \| null }` (the records of the publications a tracker counts, for the settings' Only in; never throws) | NET |
| `fetchSampleFields(collection)` → `{ sample, fields: [{ path, preview }], count }` (`{ sample: null, fields: [] }` with no `count` on failure) | NET |

Build the config with `utils/connection.js#cleanConnection(draft)` (a blank
date field is the source's usual one, `usualDateField`); filter ops
`FILTER_OPS`; summaries with `summarizeEntries`. A count is told from the days
held when it is queued, in one step, so a day logged or a tracker deleted
while the source was read stands. A tracker told to count another way is in
`tracker-only-here-<did>` (`recount`) until it has been counted again, so a reload before
that still does it. `deriveEntries` works out a
`distinct` value's first day over every record read and only then cuts to the
window, so the preview, an import and the forward sync agree. A source is
read newest first, at most 4,000 records; a read that stopped there leaves
the day it reached (`reachedDay`) and the counted days before it as they are
and takes no day away, except one it read whole when the owner has just
changed what is counted; a `distinct` count then only grows from its last
counted day on, since a value first seen before the read looks new.

After each load every connected tracker is counted again, a source at a time,
read once however many trackers count it (`syncAllConnections`, `syncSource`).
A source of three pages or more isn't read when nothing in it has changed: the
host's proofs for the lowest and the highest key the collection could have
(`com.atproto.sync.getRecord`, two requests, about 10 KB) hold a mark of every
record in it (`ownRepo.js#rangeMark`, `utils/repoRange.js`), which stays the
same while the rest of the repo is written to. The mark of the last whole read
is kept in `tracker-counted-<did>` (`state/countedSources.js`, which has the
rules), and goes for nothing when the connection, the time zone, the days the
tracker holds or `COUNTED_AS` isn't what it was, when the tracker has a write
waiting or is to be counted again, when it couldn't be told that the records
read were the ones the mark is of, and after a day. A host that doesn't
answer, or a read through the backend, has no mark, and the source is read.
Raise `COUNTED_AS` with any change to what the same records count as.

**Records that name you** (D-69). A connection with a `linkPath` counts the
records in anyone else's repo that name the tracker's owner at that place, from
Constellation (`services/linkIndex.js`, 100 a page, at most 40 pages a place).
An address is all that is read: `linkSources.js#linkRecord` takes the day from
the record's key and leaves out the owner's own and any key with no moment in
it. The index lists the newest it heard of first, so a forward read stops once
30 in a row are from before the first day wanted (`listLinkedRecords`'s `since`),
where that is enough to tell them: a count, or a person who can be there only
once (`stopsAtADay`). A page can be short, or empty, with more to come: go by
the cursor. Mentions are filed under two places and read as one. Nothing at all
listed, over days already counted, is a failed read (`trackerStore.js#readFor`).
`sourceMark` for one is the total and the first page of each place.

**Which publications** (D-79). `utils/publications.js` (pure) knows which sources'
records name a publication (`PUBLICATION_SOURCES`: the path, and the collection the
account's own are in) and keeps a pick as an ordinary condition on that path, its
first value in `equals` and the others in `orEquals`, any of which will do
(`connection.js#valuesOf`). `fetchPublications(connection, { picked })` → `{ own,
seen, named, capped }` \| null on a failure reads the account's publications and the
whole source, and the records of the others its articles name, at most 20, each from
its own host within five seconds (`connectionService.js#listPublications`);
`publicationChoices` makes the list. `hooks/usePublications.js` asks once picking has
begun, never before; `usePublicationNames` reads the names for the settings' row.
`withoutPublications` is what `copyTracker` (someone else's) and
`templateFromTracker` (a tracker with an address) keep.

Order on save with import:
`connectTracker` first, then `backfillWithFeedback`, so the import uses the new
config. A connected tracker refuses hand logging: hide its log actions and say
why. `distinct` and `sum` need a field: `utils/connectionForm.js#connectionBlocker` says so (and a half-made condition, and this app's own records), and `trackerForm.createBlocker` asks it, before the name. A tracker's settings connect only one with nothing logged (writing its unit and precision with it) and fix the source once it has counted days; a connected count reads as a count (today and the week, `countsRecords`), never as a measurement. The UI (P6.9) is `screens/tracker/settings/ConnectionFields.jsx` over `hooks/useConnectionForm.js`, in New tracker's details step and one page and in the settings' `ConnectionSection`.

### 2.14 Challenges

| Call | Does |
|---|---|
| `createChallenge(fields, { space? })` async | default public (unlisted in a space); `fields.template` from `utils/challenge.js#templateFromTracker` (New challenge builds the whole record with `utils/groups.js#challengeFields`); a workout's template carries `entryMode` and `sport` after `inputMethod`, as the lexicon's `#template` declares them, and never a column's `visibility` |
| `updateChallenge(c, fields)`, `deleteChallenge(c)` async | substrate and template are fixed after create; `updateChallenge` is `false` when a figure in it can't be kept (§2.2) |
| `joinChallenge({ challengeUri, trackerUri, substrate, joinedVia?, displayName? })` async → participation \| null | bind your tracker; deterministic rkey (rejoining upserts); written into the challenge's space if it has one; a tracker kept anywhere but where the challenge is is refused (null, toast, §2.23) |
| `joinChallengeByClone(challenge, displayName?)` async → tracker \| null | copy the template (`inputMethod`, `unit`, `scale`, `dimension` (a measured amount then stores the dimension's base unit and scale), `rating`, `vocabulary`, `categories`, `fields`, `rollups`, never a `unitOverride`; a project's milestones reset with `startDate` now; a workout's `entryMode` and a known `sport`, no `rollups`, and the sport's `defaultMetrics`, D-28) plus the challenge goal into a new public (or in-space, unlisted) tracker named after the challenge, back-link it with `source: { uri: challenge }`, and join with `joinedVia: 'clone'`. `null` when the challenge has no `substrate` |
| `leaveChallenge(challengeUri)` async | keeps the tracker |
| `participationForChallenge(uri)` → record \| null | |
| `challengeSelfProgress(challenge)` → status \| null | your standing, windowed to the challenge dates (project: manual milestones only) |

D-3: default to your existing tracker when it is compatible (same substrate,
unit, scale and aggregation, public, and `sameRepo` with the challenge),
otherwise the copy; the other option is one tap away:
`utils/challenge.js#compatibleTrackers(challenge, trackers, spaceOf)`. Units
(D-25): a template with a `dimension` matches a tracker of the same
dimension, whatever unit either owner reads or pins (unit and scale are then
the base ones); a free-text template matches as before, and a measured
tracker never matches a free-text template, or the reverse. A workout's
template (D-28) matches only a workout of its sport (one naming no sport,
any workout), so a count reads in that sport's nouns; a workout still
matches a plain form's template, as any form does. The public
board leaves out a participant whose tracker's dimension differs from the
challenge's (`sql/025_units.sql`). In a group's challenge your public
trackers can count beside those in its space (D-57): the participant record,
which is in the space, names the public tracker, never the reverse, and the
board reads what such a member logged from the index, else from their own host
(`services/memberTrackers.js#loadMemberTrackers`, only for the people whose
record names one, and only their own; one that can't be read shows no figure).
`joinChallenge(challenge, tracker)` again is Count it with another tracker:
the same record with the new tracker, its `createdAt` kept. A template that
says what it counts from another app (`template.connection`) is anyone's
record, so it is read only through `utils/challenge.js#templateConnection`; a
clone of one is a connected tracker, and Books and Films go in your own repo,
off your profile, when the challenge is a group's (D-31). A joined
challenge you didn't create is read with `getRecordFromPds(ownerDid,
collection, rkey)` (PDS) through `hooks/useChallengeRecord.js`. Public
cross-user standings come from `services/challengeService.js#loadChallengeStandings`
(AV, the `trackerapp_challenge_leaderboard` view, §3.17) through
`hooks/useChallengeStandings.js` and `hooks/useChallengeBoard.js` (the board a
screen draws, public or group); group standings from the members' repos
(`useSpaceLeaderboard`, through `hooks/useGroups.js`). Pure helpers:
`utils/challenge.js` (`rankDescriptor`, `challengeProgressFor`, `rankParticipants`,
`CHALLENGE_SUBSTRATES`, `buildTemplate`, `metricFor`, `goalAggregation`),
`utils/challengeView.js`, `utils/groups.js` (rows, ranks, `gapWords`,
`challengeColor`, New challenge's draft, what it is counted with),
`utils/challengeMake.js` (the kinds New challenge sets up with New tracker's
editors) and `utils/challengeEdit.js` (owner
edit, leaving).

**A target reached together** (D-81 §14). `sharedTarget` on the record, a
scaled figure as a goal's `targetValue` is, beside a goal that is a plain total
with no target of its own: ask `groups.js#hasShared(v)`, never the field, which
on any other challenge means nothing. `asOne(v)` is the same challenge with that
figure as its goal's target, for what words a target or a pace. The total is
`hooks/useSharedTotal.js#useSharedTotal(challenge, board, { now })` → null for
any other challenge, else `{ figure, loading, online, failed, retry }`, `figure`
being `groups.js#sharedFigure`'s (`strong`, `rest`, `full`, `met`, `value`,
`max`), null while it isn't known: a public one's from the index
(`loadChallengeTotal`, plus `board.ahead`, what this device has logged that the
index hasn't heard of), a group's the sum of its board. `screens/shared/SharedTotal.jsx`
draws it on a card; the page's head has it in `Challenge.jsx`. Its words are
`challengeView.js#sharedNote`, `sharedSoFar` and `sharedMark`. A yes or no's
total is in `groups.js#DAYS_DONE`, never "days"; `doersNote(v, { target, start,
end, now, locale })` is how many people a target in them takes, and
`draftDoers(draft, metric, opts)` the same for one being made.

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
| `setBskyGraph({ follows, blocks }, read?)` async → saved? | count your Bluesky follows, blocks, both or neither here (D-36; `preferences.bskyGraph`). `read` is what the asking screen just read, so it answers at once. Then follow, unfollow, block and unblock write an exception (`unfollowed`, `unblocked`) for someone a counted Bluesky list has, and no record; never a Bluesky record |
| `blueskyHas('follow' \| 'block', did)` | does a counted Bluesky list have them: ask before undoing, for the toast `bskyGraph.js#stillOnBluesky(kind, who)` |
| `syncBskyGraph({ force? })` | read the counted lists again: after each load, and coming back after 30 minutes; in the background |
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
| `savePreferences(fields)` async | merge-write the singleton (theme, timeFormat, haptics, bskyApp, units, defaultEngagement, defaultVisibility, showStreak, onboardedAt, autoShareEnabled, bskyGraph); what `privateSettings.js#PRIVATE_KEYS` names goes to the private record instead where this sign-in can write it (D-50). Read `state.settings`; `useSettingsSettled()` is false while the private ones may still come |
| `setHaptics(bool)` | |
| `setUnits('metric' \| 'imperial')` | the Units row (D-24): `savePreferences({ units })`. Nothing writes `units` until someone chooses; absent, the device's region decides (`utils/units.js#systemFromPreference`). The store keeps the units viewer (`utils/units.js#setUnitsViewer`: the system and the session's DID) current inside `set()`, before listeners run, so every subscribed screen re-renders in the new system; add no other viewer mechanism |
| `setTimeFormat('12h' \| '24h')` | the Time format row (D-64): `savePreferences({ timeFormat })`. Absent, 12-hour. The store keeps the reader's format (`utils/timeOfDay.js#setTimeFormatViewer`) current inside `set()`, beside the units viewer |
| `setBskyApp(id \| 'ask')` | the Bluesky app row and the list's Always use the one I pick (D-72): `savePreferences({ bskyApp })`. Takes only an id of `constants/bskyApps.js` or `ask`. Read it through `utils/bskyApps.js#bskyAppOf(settings)`: null asks |
| `setDefaultVisibility(v)`, `getDefaultVisibility()`, `useDefaultVisibility()` | the visibility new trackers and copies get (D-6, D-20), over `utils/healthData.js#startsAs`: Public when never set, Off your profile until the preferences have been read. Never a health tracker's (D-35) |
| `setShowStreak(bool)`, `getShowStreak()` | "Show my streak on my profile" on the public preferences record, so other people's clients can honour it (D-10, D-16) |
| `saveProfile(fields)` async → `{ ok }` | merge; a `null` field deletes the key; upload blobs first with `utils/images.js#uploadBlobImage(oauthClient, file)` (NET); refused (toast) when the record isn't known on this device and can't be read now |
| `getBskyProfileRecord()` | NET read of `app.bsky.actor.profile/self`: the record's `value` (not a `Record`), or null when there is none; throws when it wasn't read |
| `importBskyProfile()` → `{ ok, refused } \| { ok: false, empty: true }` | NET read, then saves; re-references the blob CIDs (no upload) |
| `saveProgress(fields)`, `equipBadge(id \| '')`, `markLevelClaimed(level)` | |
| `recordReached(uri, reached)` | writes a tracker's `reached` list whole (D-46), leaving `updatedAt` alone: reaching a goal isn't an edit. Only `GoalWatcher.jsx` calls it |
| `setTileView(uri, view)` | how the tracker's tile on the board is drawn (`tile`, D-58); `''` takes the field away, so it is drawn to fit again. Leaves `updatedAt` alone, as `recordReached` does, works on a tracker past the free limit, and writes nothing when it is that already. `copyTracker` drops it from someone else's. Only `TileSheet.jsx` calls it |
| `arrangeTrackers(uris, moved)` async | the order of a run of trackers after `moved` was taken to its place (D-80): `uris` is the whole run as it is drawn now, and `trackerOrder.js#positionsFor` says which of them need a new `position` (every one the first time, then mostly the one that moved), all in one outbox transaction. Leaves `updatedAt` alone. `copyTracker` drops the field from every copy. Only `screens/trackers/moveTile.js` calls it, for the trackers in no area or no check-in; an area's move goes to `setAreaMembers` from `areaOrderOf(folder)` and a check-in's to `updateCheckin` |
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
`seedOnboarding(items: [{ id, substrate, fields, space?, past? }], groups: [{ name, ids }])`
async → created trackers (dedupes ids, makes each group an area quietly
through `createArea`, no icon or description, starts connection sync; an
item's `space` is passed to `createTracker` as its destination, so the
tracker and whatever its past import writes go into that space).
First run (`screens/onboarding/FirstRun.jsx`) passes no groups: its items
come from `utils/firstRun.js#seedItemsFor(ideas, visibility, { now, skip, space })`
(the New tracker producer, `trackerDraft.js#draftFromPreset` and
`buildFields`, with the question as `prompt` and the visibility chosen; a
pick for A private space gets `space`, the personal space first run made
first with `spaceStore.js#ensurePersonalSpace`, and is left out, never made
public, when there is none). Then it makes the areas
(D-27): `utils/areas.js#firstRunAreas(ideas)` gives one per area template two
of the kept ideas come from through its own presets (not a shared `gen-`
one, which joins every area made whose template lists it; a typed idea, an
Essentials pick or a template with fewer than two joins none), and
`utils/firstRun.js#areaWrites(areas, uris, { folders, partSpace })` turns
them into writes in the template's order (an area left with fewer than two
resolved members is left out, a tracker no area may hold dropped silently):
a new area through `createArea({ name, members }, { quiet: true })`, or on a
replay the area that already has the template's name (case and spacing
aside) extended through `setAreaMembers` with what it doesn't hold (a
private tracker only while `areaGateFor` is `'ready'`), each once even when
Finish is retried. The setup step says so in one line
(`areas.js#firstRunAreasLine(areas, { kept })`, `SetupStep`'s `areaLine`).
Then the Morning and Evening `times` check-ins with `createCheckin` (or
`updateCheckin` on a replay) and this device's times with
`setCheckinDevice` (`utils/firstRun.js#checkinWrites`, `deviceTimesWrite`),
then `completeOnboarding()`. Ideas: `utils/firstRunIdeas.js` (`IDEAS`,
`ideaGroups`, over `constants/onboardingPresets.js#PERSONAS` and `PRESETS`;
D-60: each of `IDEAS` is a catalogue preset, `presetId`, and says what it is
in a chip's second line, `utils/presetNotes.js#presetNote`; a goal for the
year is `utils/presetGoal.js#presetGoal` over `utils/yearGoal.js`, built when
the tracker is, in `trackerDraft.js#presetFields`; the setup step's line
under each pick is `trackerForm.js#ideaLine`).
Profile: `utils/firstRunProfile.js` (`probeBskyProfile`, `profileWrite`) with
`hooks/useProfileDraft.js#commitOnboardingProfile`. The gate's predicates:
`utils/onboarding.js#needsOnboarding(state, sync)`, `looksFirstRun(state)`.
`constants/onboardingPresets.js#buildPresetFields` and
`utils/onboarding.js#buildGroups` and `folderDefsFor` are still not called.

### 2.18 Referral

`state.pendingReferrer` (resolved in `load()`), `acceptReferral()` (writes
`referral/self` once; refuses yourself), `declineReferral()` (writes nothing),
`recordReferral(did, via)`. Capture: `services/referralService.js#captureRefFromUrl()`
in `main.jsx` before the router. Ladder: §3.6.

**Who invited you** (D-78) is asked through `hooks/useReferralInvite.js` in three
places: first run's first step (`onboarding/InvitedStep.jsx`), once more by
`app/effects/InviterPrompt.jsx` for an account up to 14 days old
(`utils/inviteTargets.js#shouldAskInviter`; `app/overlays.js#openReferral`), and
Settings' You were invited. Only an address nobody has (a 400 from the lookup)
discards an invite; a lookup that failed keeps it for the next load. A visitor's
name for it is `hooks/useInviter.js`, drawn by `invite/InvitedBy.jsx`.

### 2.19 Sharing to Bluesky

| Call | Does |
|---|---|
| `saveShareConfig(t, cfg)` | `share: { enabled, every, includeStreak, message, trigger }` |
| `setAutoShareEnabled(bool)`, `isAutoShareEnabled()` | account-wide switch |
| `previewTrackerShare(t, { share?, visibility? })` | builds a post and calls `openBskyCompose(payload)` (`state/uiStore.js`: queued until `app/OverlayHost.jsx` registers `app/overlays.js#composeHandler`, then drawn by `app/Composer.jsx` over `hooks/useBskyCompose.js`); `share` is the settings' draft (Message, Include the figure), so the preview is what those settings would post; the payload names the tracker in `subject` and carries the draft's `visibility`, so the composer's privacy sentence reads the choice on screen, saved or not |
| `markTrackerShared(trackerUri)` | the composer's hook calls it only after a first-run preview **posts**. Not now, Esc, the scrim and the close button skip that one post and record nothing, so the next one previews again (P6.14) |
| auto-share (private) | fires after a new number day, every time session, list entry, row, finished match and completed milestone. Stops when: share is off, the account switch is off, connected, archived, **in a space**. Until a tracker's first preview is posted on this device, each post opens the composer; after that they post silently (NET, not the outbox) and toast "Shared to Bluesky". One that fails for want of a connection waits (`sendWaitingShares`) for the next new log, the connection's return or the app's, on the day it was logged only, and goes with the words of that moment if it is still so (a tab that hasn't read the entry leaves it to the one that logged it); a milestone past its day stays due for the next log that finds it met. One the host refuses says so (§2.23) and isn't tried again. A goal reading a column that isn't public is never posted |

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
"shared before" flag, the once-per-milestone latches, the posts still due by
their entry, never their words); none of it syncs, so a
second device previews its first post again and restarts the count. The
first-run preview opens from inside the store mid-flow; during a check-in
`app/overlays.js#holdsCompose` holds it until the summary (decided in P6.14),
where it opens over D3.

### 2.20 Spaces (`state/spaceStore.js`)

`initSpaces(oauthClient, did)` (`app/effects/useBoot.js`),
`refreshSpaces({ force })` → `{ answered, listed }`,
`ensurePersonalSpace()` → uri \| null, `createGroupSteps(draft, resume?)` →
`{ uri, failed: null \| 'space' \| 'members' \| 'name', pending, named, error
}` (says where it stopped and carries on from there, never toasts;
`utils/spacesCreate.js`; New group and Start something together call it
through `utils/groupMaking.js`, which keeps what was made between presses),
`nameGroup(space, { name, description? })` → bool
(a group whose name was never written), `loadSpaceLabel(space)` → name \|
null (cached in `labelsBySpace`), `loadMembers(space)` → `[{ did, read, write
}]` (the authority asks `memberspace.listMembers`; anyone else reads the list
the memberspace publishes into the space, `spaceService.readPublishedMembers`;
`[]` when refused; `membersRead[space]` is true once they were read and
false when the read failed, for whoever must not take one for the other),
`addMember(space, did, access = { read: true, write:
true })` → bool, `removeMember(space, did)` → bool, `deleteGroup(space)` →
bool, `resetSpaces({ forgetCache })` (sign-out calls it). The writers and
loaders are NET and toast their own failures (§2.23); `allSpaceUris()`,
`getSpaceState()` and `subscribeSpaces(listener)` read memory.
Records go into a space through trackerStore (`createTracker(…, { space })`;
children follow the parent URI they name). Every space surface shows
`constants/spaces.js#SPACE_COPY.notEncrypted` verbatim (its wording is D-8's).
Gate every cross-reference with `utils/spaceUri.js#sameRepo(a, b)`.
The personal space also holds the private parts of public form rows
(`app.ethogram.entryPart`, P8.3): they follow no parent, so the store
names their destination (`privatePartSpace()`, §2.10), and nothing but
`ensurePersonalSpace` (a tracker's settings' Save and New tracker, when a
column first goes private; NET) ever makes the space for them.
Members are added one at a time, so a mid-way failure leaves a half-made
group, which the next press goes on with. The settings
page and a group's page read `utils/spacesView.js`.


### 2.20a Atmosphere Groups (`state/groupStore.js`)

`initGroups(oauthClient, did)` (`app/effects/useBoot.js`, after the
session's answer and the Spaces probe; `status: 'off'` with `reason: 'backend' | 'pds'` where they can't
work), `resetGroups({ forgetCache })`, `refreshGroups()` (your groups and
invites; makes your inbox once), `rereadGroups()` (the same for Groups as it
opens, unless they came within the last five seconds, as they have where a
launch opens there), `resolveGroupRef(handleOrDid)`,
`loadGroup(did, { force })`, `loadProfile`, `loadRoster`, `loadMembers`,
`loadSession(did)` → `{ signedIn, scope }` (one question for all who ask at
once: a launch does, and the group's page it may open on).

A group is read in two parts. `loadRoster` is what the group wrote in its
members space (roles, memberships, the space index, rules) and your own
confirmation: two hosts, read at launch for each of your groups, and enough
for your roles, for the waiting requests and for hearing that you were let in.
`loadMembers` is everyone's confirmations, one host for each member, read only
for a screen that shows them: a group's page (`loadGroup`) and Groups
(`loadMemberCounts`, the groups not read yet this launch, two at a time). So a
member's `confirmed` has three values: true, false, and null where nobody has
asked or their host didn't answer (`utils/atgroups.js#withConfirmations`).
Null never reads as not confirmed: Confirm and "hasn't confirmed yet" are said
on false alone. Ask `membersRead(entry)` before saying who is in a group, and
`memberCount(entry)` for how many: until everyone has answered it is the count
last read, kept on the device (`lastCount`), as far as it can still be true.

As the person: `joinGroup(did, { message, invite })` →
`'admitted' | 'pending' | false`, `withdrawRequest`, `confirmGroup`,
`leaveGroup`, `loadHost()`, `loadRoom()` → `state.room` (whether you may start
one on the app's own host, D-73: `BFF GET /groups/room`, asked each time New
group opens and again when a start is refused `NoGroupRoom`; null where the
server didn't say, which never means no; worded by `utils/groupRoom.js`),
`startGroup(draft)` → `{ did } | { error, code }`,
`askAddress(handle)` → `{ state: 'free' | 'taken' | 'refused', kept }` (whether a
new group there could have that address, D-83: `BFF GET /groups/address?handle=`,
asked by `hooks/useAddressCheck.js` 0.4 s after the last key; `kept` where only an
admin of ours could; null where nobody said, which is never a no; worded by
`atgroups.js#addressView`). Kept nowhere.
As the group: `signInAsGroup(did, returnTo)` (leaves the page),
`signOutOfGroup`, `saveGroupProfile(did, patch, file?)`, `setJoinPolicy`,
`loadRequests`, `admit`, `deny`, `setRoles(did, member, roles, before)`, `removeFromGroup`,
`invitePeople(did, dids, { message })` → how many were sent, `setUpTracking`
→ the tracker space's URI. Running it (Run the group's sheets,
`GroupAdminSheets.jsx`): `loadDetail` (group-host's `getGroup`: what you may
give), `saveRole(did, roleId, draft, opened?)`, `removeRole`, `saveRule(did, draft,
rkey?, opened?)`, `removeRule`, `setRuleOrder(did, rkeys)` (one save, a read and a put for each
rule whose `order` changes; stopped half way, the roster is read again),
`loadPolicy(did, space, { quiet })`, `setProfilePublic`,
`setTrackingRoles(did, space, roles, before)`, `loadDeclared` /
`setListed` (the declaration), `loadInvitesSent` / `revokeInviteSent`,
`deleteWholeGroup`; as the person, `declineGroupInvite`. Failures toast in
the host's words (`utils/atgroups.js#groupErrorWords`). Notifications:
`state.events` (being let in, noticed by `refreshGroups`), the invites and
each run group's waiting requests feed `utils/atgroups.js#groupNotifications`,
which `state/notificationStore.js` merges (`subscribeGroups`); at sign-in,
`registerInviteNotify` asks the backend to register for your inbox where
`capabilities.groupNotify`. Finding: `loadDiscover()` → `state.discover`
(`{ state, list }`, the AppView's declarations), then `loadFound(blocked)`, the
profiles of the newest twenty, in order and four at a time, until there are as
many rows as Find a group draws (`FOUND_SHOWN`). Hooks:
`hooks/useAtGroups.js` (`useAtGroups`, `useAtGroup(ref, { held })`, `useFindGroups`,
`useGroupAvatar`, `useTrackerSpaceGroup`). `useAtGroup` reads the group again
as its page opens, but not on Back to one read whole in the last two minutes,
nor with `held` (the pages of its members and of who is waiting), which reads
only what isn't held: a read asks every member's host. Members, in both kinds of group:
`utils/groupMembers.js` (pure: the order, the five a group's page shows, a
row's words, the search), `screens/groups/members.jsx` (the rows, their menu and
its two sheets) and `GroupMembers.jsx` (the whole list, over `useAtGroup` or
`useGroup(uri, now, { challenges: false })`). People waiting to join:
`groupMembers.js` again (`requestRow`, `fewRequests`, the three its page
shows), `requests.jsx` (`useRequests` over `loadRequests`, the rows, `admit`
and `deny`) and `GroupRequests.jsx` (the whole list; only with the group's
session and `abilities.admit`). Both lists are drawn in `PeoplePage.jsx`.
Screens: Groups'
`AtGroupsSection.jsx` (with Find a group), `AtGroupPage.jsx` and
`GroupAdminSheets.jsx`, New group's `NewAtGroupForm.jsx`, Notifications;
NewChallenge offers a group's tracker space; `useGroupRows` leaves those
tracker spaces out of the friends groups.

### 2.21 Dashboards (D-4: extra boards on Trackers)

`createDashboard(fields)`, `updateDashboard(d, fields)`, `deleteDashboard(d)`
(and its widgets), `createWidget(dashboardUri, fields)` (null and a toast for
a space tracker the board can't take), `updateWidget(w, fields)`, `deleteWidget(w)`,
`reorderWidgets(d, orderedUris)`, `widgetsForDashboard(uri)`,
`dashboardByUri(uri)`, `boardTakes(d, tracker)` → `'yes'`, `'moves'` or `'no'`.
OFF. A new board and its charts are kept in the personal space where this sign-in
can (D-50); a public one moves there whole when a private tracker is put on it
(`moveBoard`). Chart maths: `utils/analytics.js` and
`utils/charts.js`; the boards, their charts and the chart sheet's draft:
`utils/dashboard.js` (`widgetTile`, `goalRate`, `boardOptions`,
`draftFields`; `widgetTile` prints a workout's moving time as a duration,
through `workout.js#isMovingField` and `#movingUnitSeconds`), worked out
once a chart for the board by `hooks/useChartModels.js`;
which board a link names: `hooks/useDashboardBoard.js` (§6.5).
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
| Couldn’t share {name} to Bluesky. (an automatic post the host refused) | error |
| Brought in N days (, from your latest records only). / Nothing new to bring in. | success |
| Couldn't bring in past history. Try again. / Bringing in past history needs a connection. Try again when you're back online. | error |
| A change couldn't be saved and was reverted. / N changes couldn't be saved and were reverted. (one toast, the count running on while it is up) | error |
| A change that would have made private space data public wasn't saved. | error |
| Couldn't queue an offline change. | error |
| This clock's tracker is gone, so its session wasn't saved. / This clock's tracker hasn't loaded yet. Try again in a moment. | info, 4 s |
| Trackers in a private space can't be added to a dashboard yet. | error |
| A tracker in a group’s space can’t be in an area. / A project can only link to a private tracker kept in the same space. / A tracker in a private space can’t count for a challenge outside it. / Likes aren't available in a private space yet. / Replies aren't available in a private space yet. (the leak refusals, `LEAK_REFUSED`) | error |
| Trackers in a private space can't be in a check-in. | error |
| Resting pulse wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet. / …which isn’t available here. (`utils/areas.js#privateUnsavedWords`: a personal-space tracker an area edit couldn't keep, §2.6) | error |
| You can have up to 32 check-ins. | info |
| Your settings haven't loaded yet. Try again in a moment. / Your profile hasn't loaded yet. … / Your check-ins haven't loaded yet. … | info, 4 s |

`state/spaceStore.js` pushes its own, all `error`: "Couldn't create your
private space.", "Couldn't create the group space.", "Couldn't name the
group.", "Couldn't delete the space.", and the server's message (else
"Couldn't add that member." / "Couldn't remove that member.") from
`addMember`/`removeMember`. Toasts outside the stores: a stopped or switched
clock ("Logged 1h 06m of Reading", `hooks/useTrackerClock.js` and
`screens/home/HomeToday.jsx`), a post
("Shared to Bluesky" with View, `hooks/useBskyCompose.js`, which opens it through
`app/bluesky.js#openOnBluesky`), a copied app's link ("Deer link copied",
`screens/bluesky/AppSheet.jsx`), a level-up and a
double-stop (§5.3), an area's edits ("Removed Run from Body." and "Deleted
the Body area. Its trackers are still here.", each with Undo,
`hooks/useArea.js`), a completion (`effects/Celebration.jsx`), an overlay that
couldn't open (`app/OverlayHost.jsx`), and sign-out's clock warning
(`hooks/useAuth.js`).

Haptics: `tapToggle`, `stepCounter`, `toggleMilestone`, `likeSubject` call
`utils/haptics.js#haptic()`, enabled by `setHapticsEnabled(preferences.haptics !== false)`
from the preferences sync effect (§5.3).

### 2.24 Books, films and coffee (`state/libraryStore.js`; D-31, P10; D-82, P56)

A Books, Films or Coffee tracker is a connected number tracker (§2.13) whose
connection is fixed (`utils/library.js#libraryConnection`, read back by
`libraryOf`); its records are Bookhive's, Popfeed's and Arabica's, read and written
here over the network, never the outbox or the snapshot (rule 16).

| Call | Mode |
|---|---|
| `useLibrary(id, { load })` → `{ status: 'idle'\|'loading'\|'ready'\|'error'\|'offline', records: { [collection]: [{ uri, cid, value }] }, capped, error, loadedAt }`, `id` `'books'`, `'films'` or `'coffee'`; `load` reads them when the page or sheet opens, and again when the connection comes back | NET |
| `useBooksUnderWay(tracker, { load })` → `{ count, share, percent }` or null (P10.4): `utils/library.js#booksUnderWay` over your own shelf once `useLibrary('books')` has read it, for a Books tracker only; `load: false` reads nothing | NET |
| `loadLibrary(id, { force })`: every collection the library names, read whole (`libraryService.listAll`, at most `MAX_PAGES` pages each), one read in flight per account and library, shared but by `force`, whose read always starts its own, and only the newest read for the account signed in keeps what it read; then the count of every Books (or Films) tracker that isn't archived or in a space, from those records (`trackerStore#syncLibraryCount`) | NET |
| `saveLibrary(id, ops)` → `{ ok, error }`: `libraryService.runOps` (creates, puts and deletes in order, each with `swapRecord`, or in one commit where all are creates; a failed write takes back the creates before it), then what landed laid over the records held (`utils/library.js#withWritten`), from the host's own answers (each record as sent, under the cid it gave), and the days that changes counted; `loadLibrary` force runs behind it and replaces that. Waited for as well where the plan failed (an edit that landed shows at once all the same), an answer carries no cid or no records were held; after a switch of account nothing is applied or read | NET |
| `trackerStore#syncLibraryCount(tracker, records, { capped, began, was })`: the connected sync (`syncConnectedTracker`) over the records' values (never the rows), history when the tracker has `backfilledAt`. With `was`, the records as they were before a save, only the days the save changed are counted, and only where they still count what `was` makes of them. Asked for while a sync of that tracker is asking or reading, it is made when that one ends: the days a save changed, and a whole read unless it began (`began`) before that sync did; neither where that sync's own read began later and came back, which has both | OFF write |
| `trackerStore#networkAccount()` → `{ agent, did }` or null | — |
| `resetLibraries()` on sign-out (`useAuth#signOut`; a switch reloads) | — |

The sheet runs through `hooks/useLibrarySheet.js` (the tracker, its record,
`useWriteAccess` over the library's collections, `run(plan, toast)`, the
overlay held busy while it saves) and `hooks/useCatalogSearch.js` (350 ms
debounce, aborted when the words change; it runs on under the form, so Back
has its results). Screens: `screens/library/`
(rule 16); the overlay `library` (`app/overlays.js#openLibrarySheet(trackerUri,
{ uri, film, add })`: `add: 'bean'` is Coffee's Add a bag, and a coffee `uri`
opens the brew's, the bag's or the gear's sheet by its collection); the page's `LibraryParts` in `TrackerBody.jsx`; the
foot's and a row's Add or Log (`trackerPage.js#mainAction`'s `library`,
`oneTap.js`'s `library`); settings' `LibrarySection` in From another app's
place.

---

### 2.25 Feedback (`state/feedbackStore.js`; D-61, P35)

The feedback board's records are userinput.app's (`app.userinput.*`,
`constants/feedback.js#USERINPUT`), read and written here over the network,
never the outbox, the snapshot or any storage on the device (rule 25). One
entry per account, in memory, let go at a switch of account; every read and
write asks `deletionStore.js#mayWrite` and `trackerStore.js#networkAccount`.

| Job | Through |
|---|---|
| The board | `loadFeedback({ force })` → the entry: `status` (`idle`, `loading`, `ready`, `error`, `offline`), `space` (null once its owner's host says there is none; undefined while not known), `mod` (members, moderators, statuses, pins, hides, locks), `own` (your discussions, replies, votes), `indexed` (other people's discussions), `counts`, `overlay` (a count this device just moved, two minutes), `cursor`, `partial`, `loadedAt`. One read at a time, shared while it runs; a board already read is answered from memory until `force` |
| More of it, one piece by its address, a thread | `loadMoreFeedback()`, `loadFeedbackItem(did, rkey)` (`extra[uri]`: `ready` or `missing`), `loadThread(uri)` (`threads[uri]`: `records`, `partial`, `capped`) |
| What the screens draw | `hooks/useFeedback.js`: `useFeedback()` (the entry joined by `utils/feedback.js#boardOf`: `items`, `kinds`, `role`, `isOwner`, `isModerator`, `moderation`, `members`; it loads on mount and on coming back online, and reads again behind what it shows when that is over a minute old) and `useFeedbackItem(did, rkey)` (`item`, `replies` by `threadOf`, the thread's status) |
| Send, edit, delete | `sendFeedback(draft)` (the discussion, then your own vote at the same key), `saveFeedback(uri, draft)` (over your own record, keeping what this app doesn't show), `deleteFeedback(uri)` (and your vote) |
| Vote | `toggleVote(uri)`: shown at once, put back on a failure, a second press while one is out ignored; the vote's key is the discussion's |
| Reply | `sendReply(uri, body)`, `deleteReply(uri)` → `{ record }`, `restoreReply(record)` (Undo: the same record at the same key) |
| A moderator's | `setStatus(uri, state, note)` → `{ uri }`, `takeBackStatus(statusUri)` (Undo), `setMark('pin' \| 'hide' \| 'lock', uri, on)`: each refuses with `NOT_MODERATOR` for anyone else, before anything is sent |
| The owner's | `setUpBoard()` (the board's record at `FEEDBACK_SPACE_RKEY`), `addModerator(did)`, `removeModerator(did)`: `NOT_OWNER` for anyone else |
| Everything resolves | `{ ok: true, … }` or `{ ok: false, error }` (`error.code`: `OFFLINE`, `OAUTH_SESSION_MISSING`, `SCOPE_MISSING`, `NOT_MODERATOR`, `NOT_OWNER`); nothing is queued for later |

Permission to write is not part of sign-in (`backend/lib/scopes.js`'
`INTEGRATIONS.userinput`): `screens/feedback/parts.jsx#useAllowGate(role)`
asks `useWriteAccess(FEEDBACK_WRITES[…])` and opens the Allow sheet before
the first write.

### 2.26 Updates (`state/newsStore.js`, `state/newsWriter.js`; D-68, P42)

The news about the app: standard.site's records (`constants/news.js#STANDARD`)
in the app's own account (`NEWS_OWNER_DID`), the same for everyone, so the
store isn't keyed by the account in use (rule 27). Reads need no sign-in.

| Job | Through |
|---|---|
| The updates | `useNews()` → `status` (`idle`, `loading`, `ready`, `error`, `offline`), `updates` (`utils/news.js#updateOf`, newest first), `cursor` (undefined before a whole page was read, null at the end), `stale` (a read failed with something held), `missing`, `publication`. `refreshNews({ maxAge, few })`, `loadMoreNews()`, `loadNewsItem(rkey)` |
| What the screens draw | `hooks/useNews.js`: `useNewsList()`, `useNewsItem(rkey)` (`status`: `ready`, `loading`, `missing`, `error`, `offline`), `useNewsWriter()` → null, or `{ self, me, signers }` where the app's account is signed in on this device |
| On the device | the newest ten, at most about 60 kB (`tracker-news-v1`), and what is being written (`tracker-news-draft`, by update, `new` for a new one); both the device's, not an account's |
| For everyone's Notifications | `app/effects/NewsSync.jsx`: five seconds after a launch and as the app comes back to the screen, `refreshNews({ maxAge: 1 h, few: true })`; `notificationStore.js#setNewsSince` says from when (`utils/news.js#newsSince`: `onboardedAt`, null until known), and `newsRows` makes the rows |
| Publish, save, delete | `newsWriter.js`: `publishUpdate(client, draft, { cover })`, `saveUpdate(client, update, draft, { cover })` (reads the record again first and refuses over one that changed), `deleteUpdate(client, rkey)`, `setUpNews(client)`, `loadPublication()`; each `{ ok, … }` or `{ ok: false, error }` (`OFFLINE`, `OAUTH_SESSION_MISSING`, `FRONTEND_SESSION_INVALID`, `SCOPE_MISSING`, `InvalidSwap`, `RecordNotFound`) |
| A draft | `draftFor(key)`, `keepDraft(key, draft, cid)`, `dropDraft(key)` |

They write with `oauthClient.agentFor(NEWS_OWNER_DID)`: the agent of an account
signed in on this device, whichever is in use, with that account's own token.
Permission isn't part of sign-in (`INTEGRATIONS.standard`):
`screens/news/parts.jsx#useNewsGate` opens the Allow sheet, or from another
account the switch to the app's.

### 2.27 Community challenges (`state/communityStore.js`; D-81, P55)

The public challenges in the app's own account (`constants/community.js`'
`COMMUNITY_OWNER_DID`), the same for everyone, so the store isn't keyed by the
account in use. Nothing here writes: joining and making one are §2.14's.

| Job | Through |
|---|---|
| The challenges | `useCommunity({ maxAge })` → `status` (`loading`, `ready`, `error`, `offline`), `challenges` (`{ uri, cid, value }`, newest made first), `stale` (a read failed with some held), `retry`, `shut` (you blocked the account that hosts them: none, and nobody is asked). In the app's own account they are the store's own challenges, so a new one shows at once |
| The read | `services/communityService.js#readCommunity()`: one page of a hundred from that account's host, no sign-in, nothing about who asks. A failed read keeps what was held and is never none (rule 9) |
| On the device | the newest thirty, at most about 60 kB (`tracker-community-v1`), the device's, not an account's |
| For everyone's Notifications | `app/effects/NewsSync.jsx` reads them beside the updates, once an hour at most; `notificationStore.js` adds `utils/community.js#communityRows` (made since `onboardedAt`, not over, none for the app's account nor for someone who blocked it) |
| Who can start one | `useCommunityHost()` → null, or `{ self }` where the app's account is signed in on this device; from another account `switchAccount(COMMUNITY_OWNER_DID, { to: NEW_CHALLENGE_PATH })` |
| Their boards | any public challenge's: `useChallengeStandings`, `loadChallengePeople` (§2.14, §3.17) |

## 3. Services screens call directly

Own-repo data never comes from a service in a screen (rule 1). Screens call
services directly only for AppView reads, other people's records, Bluesky,
and BFF extras.

### 3.1 Channels

| Channel | Config | Offline | AppView dark |
|---|---|---|---|
| BFF XRPC proxy (`oauthClient.agent`): every write, every space, and whatever your own host didn't answer plainly | `VITE_BACKEND_URL` + `/oauth/proxy` | throws (`err.status` undefined) | n/a |
| Your own PDS, your public records only, no sign-in (`services/ownRepo.js#ownReads`) | `pds` in this session's `/oauth/session` answer, never kept on the device; a launch on the saved session waits for it (§1.1); without one (launched offline) the row above | throws | n/a |
| BFF extras (`/spaces/read`, `/spaces/blob` (a photo on a private entry, `oauthClient.spaceBlob` behind `services/privatePhotos.js`), `/oauth/upload-blob`, `/moderation/report`, `/api/stripe/*`, `/push/*`) | `VITE_BACKEND_URL` | throws or `null`s | n/a |
| Supabase AppView | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, schema `trackerapp` | caught, empty | empty |
| Public Bluesky AppView | `utils/appViewService.js#getAppViewUrl()` (default `https://public.api.bsky.app`) | `[]`, empty Map, null | n/a |
| Finding people by name or handle | `utils/appViewService.js#peopleSearchHosts()`: `https://typeahead.waow.tech`, then the row above (§3.7) | the next host, then `[]` and `onError` | n/a |
| PLC directory | `utils/plcDirectoryService.js#getPlcDirectoryUrl()` | throws | n/a |
| Someone's PDS | from their DID doc | throws | n/a |

Off your own PDS a list of entries or check-in occurrences longer than a page
is read in ranges side by side (`ownRepo.js#listInRanges`), only while every
page proves that a cursor there is the record key to go on below and each range
runs down to the row the next one started with; otherwise it is walked a page
at a time, as it is through the proxy.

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
yet". The feeds and `loadEngagement` read the blocks beside their own rows,
with `blockedDids` and `localOutgoing` from `ownBlockRead()` (§1.3), and give
nothing back, nor ask anything about the rows, until the blocks have answered;
a block read that failed fails the read it guards, since it can't say whom to
leave out. The blocks are kept in memory for two minutes (`blocks`,
`utils/blockMemory.js`), one answer for every screen, feed, thread and
Notifications; `again: true` (a Try again, a pull) asks whatever is held, and a
failure is never held.

| Call | Returns | Dark |
|---|---|---|
| `loadGlobalFeed({ viewerDid, blockedDids = [], localOutgoing, limit = 40, before = null, again, onError })` | `FeedItem[]`, public ones of public trackers (all three feeds read `trackerapp_feed_entries`, `sql/033`), non-backfill, newest `indexed_at` first (then by address, so several indexed in one moment have an order), blocked authors removed | `[]` |
| `loadFollowingFeed({ did, followees = null, blockedDids = [], localOutgoing, limit = 40, before = null, again, strip, onError })` | `{ items, followingCount }` (pass `graph.follows`; `strip`, Home's: no likes, replies or supporters) | `{ items: [], followingCount: followees.length }` |
| `loadUserFeed({ did, viewerDid, blockedDids, localOutgoing, limit = 30, before, again, onError })` | `FeedItem[]` (`[]` if blocked either way) | `[]` |
| `loadEngagement(subjectUri, viewerDid, blockedDids, { localOutgoing, again, onError })` | `{ likeCount, likedByMe, comments: [{ uri, did, handle, text, createdAt }] }` | zeros |
| `loadEngagementCounts(uris, viewerDid, blockedDids, { localOutgoing, onError })` | `Map(uri → { likeCount, likedByMe, commentCount })`, all of them in one read of the likes and one of the replies (`hooks/useFriendsCounts.js`) | a `Map` of zeros; `null` when a read failed |
| `beginEngagement(uri, viewerDid, blocks)`, `readEngagement(uri, viewerDid, blocks, { again })` | the same read begun by a page while its record is still being read (returns what lets go of it), and its answer, with `failed` (§6.9) | nothing begun; zeros |
| `loadRelationship(viewerDid, ownerDid)` | `{ viewerFollowsOwner, ownerFollowsViewer }` (bool \| null) | both null (deny) |
| `loadRecentEntries({ did, since, viewerDid, blockedDids, localOutgoing, onError })` | `{ items, partial }`: their public entries back past `since`, newest first, a hundred at a time, with only what a tile draws (no names, likes, replies or pictures) | `{ items: [], partial: false }` |
| `loadFollowCounts(did, { without, onError })` | `{ followers, following, any }`: nobody in `without` counted (the accounts either side of a block with you); `any` whether there was anybody before that | `{ 0, 0, false }`: show "Not available yet" rather than a false 0 |
| `loadFollowerDids(did, limit = 200, { onError })`, `loadFollowingDids(did, { onError })` | DID[] | `[]` |
| `loadPublicTrackers(did, limit = 30, { onError })` | discovery rows (§3.15) | `[]` |
| `loadSupporterSet(dids)` | `Set<did>` | empty Set |
| `blocks.read(half, viewerDid, { again })`, `blocks.now(…)`, `blocks.last(…)`, `blocks.unblocked(did)` | a Set of DIDs: who blocked you (`'incoming'`) or whom you blocked (`'outgoing'`). `read` rejects when it couldn't be read; `now` is what is held, or null; `last` the same whatever its age; an Unblock calls `unblocked`, so the AppView's row of it stops counting at once | an empty Set |
| `keepFollowing(key, items)`, `keptFollowing(key)` | the last first page of Following read, `{ items, at }`, in memory; null for another viewer, or other follows or blocks (`hooks/useFeed`) | |
| `forgetPeople()` | forgets what was read of other people: a sign-out, an account leaving this device | |
| `loadBlockExclusion(viewerDid, extra = [], { localOutgoing = false, again, onError })` | `Set<did>` (blocks both ways; with `localOutgoing` only who blocked you, since your own come from the store and an Unblock must count at once; until the store's blocks are known the AppView's outgoing rows count too). `hooks/useChallengeBlocks(viewerDid)` → `{ blocked, known, failed, busy, retry }` is that set for a list of people from the index, which names nobody until `known` and hasn't loaded when `failed`; `useBlockedBy(viewerDid, owner)` → `{ known, blocked, iBlocked, failed, busy, retry }` is one account's side of it (`blocked`: they blocked you; `iBlocked`: the AppView's row of your block, counted only while the store's aren't known; `busy` while the read runs, a Try again after a failure included). A screen about someone else (their profile and its people lists, their tracker, their check-in) shows nothing of theirs until `known`, and fails closed when `failed` (owner, 2026-10-20) | `Set(extra)` |
| `FEED_SUBJECT_COLLECTION` | `TRACKER_COLLECTIONS.entry` | |

Paging: page size N; `hasMore = page.length >= N`; next
`before = items.at(-1)`, the last item itself (its `indexedAt` and `uri` are
the cursor); dedupe appended items by `id`. Always pass
`...ownBlockRead()` (the store's blocks, and whether they are the whole of
them). A long list goes in several reads: the Following feed asks 150
followees at a time and takes the newest of all, and a page that leaves out
more blocked accounts than one URL names drops the rest and reads on until it
is full. Follows and blocks are read from `trackerapp_follow_edges` and
`trackerapp_block_edges` (`sql/032`: both sources, one row a pair), or, on an
AppView without them, from this app's own tables.

### 3.3 `services/levelingService.js` (AV)

`loadLevel(did, { onError })` → `{ did, handle, xp, equippedBadge } | null`;
`loadLeaderboard({ limit = 50, onError })` →
level rows by XP (xp > 0 only), dark `[]`. Join names with `getProfiles`.
Paging is client-side over the 50.

### 3.4 `services/discoveryService.js` (AV; **throws**)

`isDiscoveryConfigured()` = `!!supabase`.
`loadDiscoverTrackers({ kind = 'all', search = '', sort = 'popular' | 'recent', limit = 60 })`
→ `{ configured, items }`; **throws on a PostgREST error**, so catch it and show
an error state. Save one with `screens/friends/trackToo.js#trackThisToo(item)`
(OFF): it holds until `useOwnRecords()` is `known` (`TRACK_TOO_WAITS`), then
`copyTracker(item.kind, foreignCopy(item.record), { uri, did, handle }, {
visibility: getDefaultVisibility() })` (§2.4), after asking who can see a
health one (`app/overlays.js#askWhoCanSee`, D-35: null, and nothing is
copied, when it is closed). Saved state is read from the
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
(stores `tracker-pending-ref`, and strips `?ref=` or goes on from an invite's
own address to what it is to). `getPendingRef()`, `getPendingInvite()` → `{ ref,
to } \| null`, `getPendingVia()`, `pendingAsked()`, `markPendingAsked()`;
store-only: `clearPendingRef()`. Links: a page's own
address, `utils/appLink.js#buildAppLink({ ref: handle || did, path })`, and an
invite's, `buildInviteLink({ handle, did, to })` over
`utils/inviteLink.js#invitePath({ ref, to })` (D-78); a profile's Share carries no code
(`friends/share.js#profileLink`). The ladder and
the invites page's model: `utils/referrals.js` (`invitesModel`; D-23: only
rewards that exist).

### 3.7 `services/bskyService.js` (PDS; never throws)

`searchActorsTypeahead(query, limit = 8, { onError })` → `[{ did, handle, displayName, avatar }]`
(empty query → `[]`). The hosts are asked in turn
(`utils/appViewService.js#peopleSearchHosts`): `typeahead.waow.tech`, a
community-run index of every Atmosphere account that answers Bluesky's own
method ([its docs](https://typeahead.waow.tech/docs): no key, 60 questions a
minute from one person, hidden and taken-down accounts left out), then the
public AppView where that fails, hasn't answered in two seconds or finds
nobody. One that failed is left alone for a minute, so the next letter doesn't
wait for it again. `onError` hears it only when no host answered. An AppView
chosen on this device (`tracker-appview-url`) is the only one asked.
`getProfiles(dids)` → `Map<did, { did, handle, displayName, avatar, description }>` (the Bluesky bio, the per-field fallback for `effectiveProfile`; 25 to a
question, side by side; an answer is remembered for five minutes
(`utils/briefMemory.js`) and a question on its way is shared for three
seconds, so one nobody answers holds up nobody else; someone it doesn't know,
or a question that failed, is asked about again; `{ fresh: true }`, a Try
again, always asks). Wrap the typeahead in
`hooks/useActorSearch.js` (debounced 220 ms, stale-safe, excludes chosen);
several profiles for a screen: `hooks/useProfiles.js`.

### 3.8 `utils/didResolver.js` (PDS)

| Call | Returns | Notes |
|---|---|---|
| `getRecordFromPds(handleOrDid, collection, rkey)` | `{ did, pdsEndpoint, uri, cid, value }` | throws (`err.status` set); through `fromTheirHost`, so one round trip where their host is remembered; `own: true` (your own record) always asks the directory. Never for space records |
| `listRecordsFromPds(pdsEndpoint, did, collection, { cursor, limit = 100 })` | one raw `listRecords` page `{ records, cursor }` | throws (`err.status` set); one page per call, page with `cursor` yourself. The reader for someone else's whole collection (their check-in occurrences, §3.15). Inside `fromTheirHost`, which hands it `pdsEndpoint` |
| `resolveDidToHandle(did)` | handle \| null | via the public Bluesky AppView's `getProfile`; caches null forever, even for a transient failure |
| `resolveHandleToDid(handle)` | DID | via the public Bluesky AppView's `resolveHandle`; throws |
| `resolvePdsEndpoint(handleOrDid)` | `{ did, pdsEndpoint, didDoc }` | throws; always asks the directory; asked together, it is one question (shared for three seconds, as `getProfiles`') |
| `fromTheirHost(did, read, { fresh })` | what `read(pdsEndpoint)` answers | their host as remembered for five minutes, else the directory's word. Whatever a remembered host refuses, a missing record included, the directory is asked again before it is believed: someone who moved is read at their new host. A host that failed is forgotten |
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

### 3.10b Moderators: `services/moderationService.js` (BFF and AV, NET; D-66)

`docs/MODERATION.md` §4. Nothing here is kept on the device, and nothing
rides the outbox.

- **Is it taken down?** `loadModerated({ dids, uris })` → `{ dids: Set, uris:
  Set }`: which of the accounts named aren't shown and which of the records
  named are hidden, from the index's `rpc trackerapp_moderated` (a GET; a
  body only past 20 things). It **throws** when the read fails (rule 9: never
  "nothing is hidden"); with no index, or one without `sql/038`, nothing is
  (an index found without the probe is asked again five minutes on,
  `NO_PROBE_FOR_MS`).
  Through `hooks/useModerated.js`: `useModerated({ viewerDid, did, uris })` →
  `{ known, stopped, hidden, failed, busy, retry }`, answers kept ten minutes
  in memory. What it asks is `utils/moderator.js#probeKeys`: the account's
  DID and the public records' `at://<did>/…` addresses, never the viewer's
  own account nor a record of theirs, never a record in a space; given a
  handle it asks nothing and holds the page (`known: false`), so a route
  resolves a handle first (`app/RecordRoute.jsx#ShortRecordRoute` for
  `/challenge/…` and `/activity/…`). A moderator's own list is laid over the
  answers, and an answer asked before they last acted on that account
  (`useModerationState().touched`) is asked again. `withTaken(by, taken)`
  folds it into a page's missing state; `forgetModerated()` forgets every
  answer. A page read from someone's host (a tracker, a check-in, a
  challenge, a profile) asks it and draws `screens/moderation/TakenDown.jsx`.
  `useTakenDown(viewerDid, uris)` → the Set of those taken down, for a LIST
  read from other people's hosts: the challenges you joined
  (`useChallengeList`, whose item is then `state: 'down'` with no challenge;
  `useJoinedChallenge` and `useFriendsGroups`, which leave it out). One it
  can't say about stays in the list; its page asks again.
- **The queue and the actions** (a moderator only): `loadQueue(oauthClient)`
  → `{ reports, standing, log, excerpts }` (GET `/moderation/review`),
  `moderate(oauthClient, body)` → `{ action, already }` (POST; `{ action:
  'hide' | 'limit' | 'stop' | 'dismiss', subject, note? }` or `{ action:
  'lift', id, reopen? }`). Both throw with `status` and `code`
  (`not_moderator`, `protected`, `not_found`, `not_configured`), worded by
  `utils/moderator.js#moderationFailure`.
- **The state**: `state/moderationStore.js` (in memory, per DID, reset at
  sign-out): `ensureModeration`, `refreshModeration`, `applyChoice(client,
  did, choice, target)`, `liftAction(client, did, id, { reopen })`,
  `useModerationState()` → `{ did, status, error, loadedAt, reports,
  standing, log, excerpts, index, touched }` (`status` idle, loading, ready
  or error; a failed read keeps what was held; `touched` a Map of when this
  moderator last acted on each account); each asks `mayWrite` before and after
  its call. `hooks/useModerator.js`: `useModerator({ load })` → `{ moderator,
  did, client, index, state }`, all false and empty for anyone else.
- **The screens' side**: `screens/moderation/moderate.js` (`runChoice`,
  `runLift`, `runDismiss`: the call, the toast and its Undo; an answer of
  `already` toasts `alreadyWords` with no Undo),
  `items.jsx#moderatorItems(mod, target, options)` (a menu's items),
  `ModerateSheet.jsx` (`openModerate`, the `moderate` overlay).
- **The model**: `utils/moderator.js` (pure): `canModerateTarget`, `canHide`
  (a report may be about a record that can't be hidden), `probeKeys`,
  `moderationSubject`, `standingIndex`, `targetState`, `moderatorChoices`,
  `confirmWords`, `doneWords`, `alreadyWords`, `standingWords`, `itemsShown`, `trackersShown`
  (a moderator's own actions leave a list at once), `reportGroups`,
  `groupRow`, `reportLine`, `standingLists`, `logRow`, `MOD_WORDS`,
  `MOD_EMPTY`, `MOD_NOTE`, `REASON_WORDS`.

**Which view a read asks** (`sql/038`): the feeds `trackerapp_feed_entries`,
Discover `trackerapp_tracker_discovery`, Starting soon
`trackerapp_challenge_discovery` and the leaderboard
`trackerapp_xp_leaderboard` leave out accounts kept off feeds; a profile's
Check-ins `trackerapp_profile_entries` and its tiles
`trackerapp_profile_trackers` keep them; a challenge's board reads
`trackerapp_challenge_standings` (the leaderboard itself is closed to the
app's key once `sql/038` is in). `services/views.js#onView(view, fallback,
ask)` asks the new name and, where the index answers that there is no such
view, the older one; the new name is asked for again five minutes on
(`MISSING_FOR_MS`), and at once where the older name refuses the app's key.

### 3.10a `services/accountDeletionRunner.js` and `accountDeletionService.js` (Delete account, D-32)

The contract is `docs/design/account-deletion.md`; its §9.1 has the endpoint
and every answer. The run is `accountDeletionRunner.js`, loaded with the pages
that draw it; what this device does is `accountDeletionService.js`, in the app's
first file, so that a launch never waits for it or goes on without it.
`beginDeletion({ did, client, billing, spaces, still })`
asks the server afresh, writes the flag, holds the store still and starts the
run; `deletionOf(did, client)` is the run of an account on this page
(`subscribe`, `open`, `start`, `again`, `leaveRest`, `withoutSpaces`, `stop`),
one tab at a time through a Web Lock; `pauseDeletion()` stops it for a switch
of account. The run: the records
(`agent.com.atproto.repo.applyWrites`, 200 deletes at a time, in
`utils/accountDeletion.js#DELETION_STEPS`' order), the spaces,
`oauthClient.deleteAccount(did)` (`POST /account/delete`), then
`eraseAccountOnDevice(did, { client })`, which Forget uses too.
`finishClearing(client)` finishes a device's part before a launch draws
anything; `heardDeleted(did, client)` does it for an account that was deleted
elsewhere (`oauthClient.onDataDeleted`, on the server's `DATA_DELETED`).

`utils/accountDeletion.js` is pure and has the lists, what follows a failure
and every word. `state/deletionStore.js` has the flag
(`tracker-deleting-<did>`), the done note (`tracker-deleted`) and
**`mayWrite(did)`**, which the store asks (`mayWriteHere`) before it writes,
queues, sends or reads anything of an account.

### 3.11 `services/supporterService.js` (BFF)

`PATREON_URL`, `stripeEnabled`, `startCheckout(oauthClient, plan: 'monthly' | 'yearly')`
(form POST of the plan and the session token, navigates away once a launch has
heard its session stands; rejects signed out or with the session over),
`openBillingPortal(oauthClient)` (the same, of the session token alone),
`fetchSupportInfo(oauthClient)` → `{ ok, supporter: { active, tier, source, sources, endedAt } | null,
stripeConfigured: bool | null, limits: { trackers, boards } | null, groups: { free, supporters } | null, prices: { monthly?, yearly? } | null }`
(never throws; `ok: false` with both unknown
when it couldn't ask; `hooks/useSupportInfo.js`, whose two trips to Stripe go
on `useAuth().mayLeave()`: §2.1). `prices` (D-47) is what the two plans cost,
read from Stripe by the backend and kept there ten minutes: only the plans
that have a price id are keys, each `{ amount (minor units), currency,
interval, count, taxIncluded }`, or null for one Stripe didn't answer for or
that can't be said in a few words; the whole is null where Stripe can't take
a payment. A failed read keeps the prices last heard. `groups` is how many groups
one may have on the app's own host without and with support (D-73), null where
there is no host. `supporter` is the union of
every provider (`sql/027`, `sql/037`, `docs/SUPPORTERS.md`): `source` the newest that
counts (`stripe`, `apple` or `patreon`; `anisota` or `grant`, D-55, only where none
of those does; `invites`, D-78, likewise), `sources` all that count now. The
answer's `invites` (`{ steps, days, joined, counted, given, until, waiting, granted,
friends }`, null where the server has nothing to say) is read through
`utils/invites.js#cleanInvites`, kept with the rest of the reading
(`state/limitsStore.js`) and given to screens by `hooks/useInvites.js#useInvites()`
→ `{ invites, kept }`, which asks the server nothing. The answer's `admin` (true only from
a read that said so, never kept on the device) says whether Settings draws People
with full access.
Show Stripe when `stripeEnabled && stripeConfigured !== false`. What the
Support sheet offers a supporter is `hooks/useSupportInfo.js#supportSheetChoice`,
checked in this order: one whose newest support is Patreon gets Manage on
Patreon when `PATREON_URL` is set, unless a Stripe plan counts too and Stripe
is offered (then Manage your support, so the plan can be cancelled from
Settings); else one whose `sources` has `apple` and not `stripe` gets no Manage
your support (what counts is changed with Apple, not in Stripe's portal) but
"You support the app through the App Store. You can change it in your Apple
Account settings."; else one whose `sources` has `stripe`, while Stripe is
offered, gets Manage your support; anyone else only Done (the portal is
offered only while a Stripe plan counts and Stripe is offered). With no `sources` (an older backend), `source`
alone says what counts. Stripe returns
to `/settings?support=success&session_id=…` or `?support=cancelled`:
`hooks/useSupportReturn.js`, mounted by `screens/settings/Settings.jsx`,
toasts it, strips the params and, after a success, reads your status again a
few times (the webhook can land after the first read).
`limits` and `supporter.endedAt` are what the free limits go by (D-43):
`app/effects/LimitsWatcher.jsx` asks at launch, on coming back to the front and
after a return from Stripe, `state/limitsStore.js` keeps the answer on the
device, and the store's `useRoom()` (also `useTrackers().room`) says what is
left: `{ limits, trackers, boards, past }`, `trackers` and `boards` how many
more can be made (null for no limit) and `past` how many trackers are over.
`utils/limits.js` has the rules and the words, `screens/shared/LimitNote.jsx`
draws one with Support the app beside it, and `app/overlays.js#openSupport`
opens the sheet (`screens/settings/SupportSheet.jsx`). While `past` is more
than none, both Trackers views say so once over their trackers
(`screens/trackers/TrackersTop.jsx#PastLimitNote`, `limits.js#pastLimitWords`).
Where support is offered and what its pitch says (D-47) is
`utils/supportPitch.js` (pure; `check-support`): `plansOffered`,
`amountWords` ("$5"), `priceWords`, `planButtons` (a button for each plan,
the sheet's foot: its words, what a year saves, which is the primary),
`supportButtonWords`, `checkoutNote`, `usageOf` and `usageWords` (the trackers and boards in use
against the limits), `supportPoints`, `supportCard`, `supportPlaces` (`{
supporter, card, row }`: who is shown the card and the sidebar's link, who
the row) and `supporterSheetWords` (the sheet behind a supporter badge).
`hooks/useSupportInfo.js#useSupportReading()` is the shared reading with no
read of its own, for what is drawn on every page; `hooks/useSupportPitch.js`
has `useSupportPlaces()` over it (the shell's link, the settings rows, the
badge's sheet: no request, nothing from the tracker store) and
`useSupportPitch()` (the card and the sheet: the reading, the kept limits,
the usage and the prices). `screens/you/SupportCard.jsx` is the card on You
and Settings, `screens/shared/TrackerSlots.jsx` its row of slots, and
`app/overlays.js#openSupporter({ name, own })` opens
`screens/you/SupporterSheet.jsx` from a press on the supporter mark
(`screens/you/SupporterBadge.jsx`), signed out too.
`readSupporterSet(dids)` → `Set<did>` \| null (from the public
`trackerapp_supporters` view, `did` and `status` only; null: couldn't ask; the badge
beside names reads it through `hooks/useSupporters.js`;
`feedService.loadSupporterSet` is the lenient twin feed enrichment uses).

`services/usageService.js` (BFF; D-71): `fetchUsage(oauthClient)` reads `GET
/api/admin/usage` and answers `{ ok: true, usage }` or `{ ok: false, error }`.
`hooks/useUsage.js` has `{ status, usage, reload }` (`wait`, `ready`, `denied`,
`off` until `sql/040`, `failed`) for the two admins' pages, its last answer in
memory for a minute and never on the device, asking `mayWrite` before and after.
`utils/usage.js` (pure; `check-usage`) has the measures, the periods and every
word: `usageTiles`, `usageHead`, `usageTrend` (the model
`screens/tracker/Trends.jsx#TrendsSection` draws), `topPeople`. The server's figures
are shown as they are: people counted in a day are never added up into a week.

`services/accessService.js` (BFF; D-55): `fetchAccess(oauthClient)` and
`saveAccess(oauthClient, did, role)` (`'admin'`, `'member'`, or null to take it
away) → `{ ok: true, people: [{ did, role }], anisota: n | null }` or `{ ok:
false, error }` (`NOT_ADMIN`, `LAST_ADMIN`, `SIGNED_OUT`, `NETWORK`, …), over `GET`
and `POST /api/admin/access`. Never throws; an answer that isn't a whole list is a
failure, not an empty one. `hooks/useFullAccess.js` → `{ status: 'wait' | 'ready'
| 'denied' | 'failed', people, anisota, reload, set(did, role) }` for
`screens/settings/Access.jsx`: in memory only, `mayWrite` asked before and after
each call, a read begun before a change dropped, and your own support read again
when the change was to you. `utils/fullAccess.js` (pure; `check-full-access`) has
the order, the only admin and every word. Which of the two someone who doesn't pay
has is `utils/supportPitch.js#supportVia`, kept in the limits' reading as `via` so
the words survive a launch with no answer.

`services/hostedGroupsService.js` (BFF; D-70): `fetchHostedGroups(oauthClient)` →
`{ ok: true, counts: 'ready' | 'unset' | 'failed', at, people, groups: [{ did, address,
since, members, state, named }] }` or `{ ok: false, error }` (`NOT_STAFF`, `NO_HOST`,
`SIGNED_OUT`, `NETWORK`, …), over `GET /api/admin/groups`. A figure that wasn't counted is
null, never 0. `hooks/useHostedGroups.js` → `{ status: 'wait' | 'ready' | 'denied' |
'elsewhere' | 'failed', view, reload }` for `screens/settings/HostedGroups.jsx`: in memory
only, `mayWrite` asked before and after, a failed read over a shown list leaving it. The
names and pictures come apart, for the rows drawn and only of groups that let anyone read
them (`state/groupStore.js#loadProfiles`, as this person). `utils/hostedGroups.js` (pure;
`check-group-census`) has the order, the figures and every word, and `hostedRowShown`, which
asks the session's `capabilities.hostsGroups` (`useAuth().hostsGroups`) with moderator or
admin.

### 3.12 `services/connectionService.js`

Called through the store (§2.13); don't call it from a screen. Exports
`listForeignRecords(agent, did, collection, { maxPages = 40 })` →
`{ records, capped, pages, listed }` (100 a page, so at most about 4,000
records, from your own host as the store's load reads, §3.1; `listed` is which
records they were), `sourceMark(agent, collection)` and `readMark(read)` (has
it changed since: §2.13), `listRepoCollections`, `previewConnection`, `fetchSampleFields`.
`listLinkedRecords(did, connection, { maxPages, since, now })` is the same for
records that name the account (§2.13), `readSource(agent, did, connection, opts)`
whichever the connection counts, and `listOtherLinks(did)` what else names it.
`listPublications(agent, did, connection, { picked })` and `namePublications(uris)`
read what Which publications lists (§2.13).
`readOtherApps` (§2.13) reads with `maxPages` 1 to 3, so a suggestion costs
at most 300 records a collection.

### 3.13 `services/spaceService.js`

Called through `spaceStore` (§2.20), the store's `load()`
(`loadSpaceBundle`) and the group hooks (`useSpaceField`,
`useGroupsChallenges`, `useChallengeNotes`, `useSpaceRecord`); don't call it
from a screen.
`loadSpaceBundle(agent, did, space, { held })` reads a space in one listing
of everything the account keeps there (400 a page), or a collection at a time
for the rest of the session once the host fails a page of that; `held` is the
collections the store holds records of in it, each asked about by itself when
the listing had none of it. `failed` names the collections that weren't read.
It also returns `parts` (the
`entryPart` records, `{ uri, cid, rkey, space, value }`, taken only from a
space whose type declares the collection, the personal space; `[]`
elsewhere), as their own list, never through the entries' grouping.
`loadSpaceChallengeField(oauthClient, space, substrate)` is the group
standings source; `readAcrossMembers` (BFF `/spaces/read`) reads other
members' repos; `probeSupport`/`resetSupportCache` own the cached capability
probe (`tracker-spaces-support-<did>`, one for each account; a "no" is only an answer that says the
method is unknown, and expires after 24 h). Pure and safe
anywhere: `isOwnSpace(spaceUri, did)`.

### 3.13a `services/groupService.js` (Atmosphere Groups, NET)

Called through `groupStore` (§2.20a); `docs/GROUPS.md`. As the person:
`myGroupDids(agent)` (`listSpaces` of `org.atgrp.members`), `ensureInbox`,
`loadInvites`, `loadProfile` (meta space, the group's repo only),
`loadRoster` (the members space: the group's repo and yours; a group's repo
read in part is a failed read), `loadConfirmations` (the same space, every
member's), `loadOwnRoster` (the group's repo alone: what a write as the group
goes over), `requestJoin`,
`cancelJoinRequest`, `myJoinRequest` (group-host's own method; `undefined`
when unknown), `confirmMembership` / `removeConfirmation`, `leaveGroup`,
`createGroup` (group-host's `org.atgrp.internal.createGroup`). As the group
(`oauthClient.asGroup`, a per-person session): `saveAbout`,
`saveJoinPolicy`, `listJoinRequests`, `denyJoinRequest`, `putMembership`,
`removeMembership`, `sendInvite`, `revokeInvite`, `createTrackerSpace`,
`uploadGroupAvatar`, `putRole`, `deleteRole`, `putRule`, `deleteRule`,
`getSpacePolicy`, `setSpacePolicy`, `getDeclaration`, `setDeclaration` (the
one public-repo record); group-host's own `groupDetail`, `invitesSent`,
`declineInvite`, `hostInvites`, `deleteGroup`; `groupAvatarUrl` reads a
picture through the backend. AppView: `loadDeclaredGroups()` (Supabase,
`trackerapp_group_declarations`; null with no AppView). Backend:
`registerInviteNotify` (`POST /groups/notify`). Pure shapes:
`utils/atgroups.js` (`check-atgroups.mjs`).

### 3.14 Images (`utils/images.js`, NET)

`uploadEntryImages(oauthClient, [{ file, alt }])`, `uploadBlobImage(oauthClient, file)`,
`resolveImageUrl(did, img)` (async; PDS cached per DID, a lookup that failed asked again), `imageCid(img)`,
`prepareImage(file)` (§2.9), `MAX_ENTRY_IMAGES`. Uploading is online and
signed in only; gate on `useOnline()` and `oauthClient.agent?.uploadBlob`.

A picture shown once is kept by the service worker (§5.5), so looked at again
it isn't fetched, and it shows offline: where its host can't be found,
`resolveImageUrl` gives the address of the kept one
(`utils/keptPictures.js#keptPictureUrl`), else null, as before.

A host gives only the whole file, so a cover in a list
(`screens/library/Cover.jsx`'s `thumbnail`) whose owner is on one of Bluesky's
own hosts asks Bluesky's picture host for a small copy first
(`utils/bskyPictures.js#smallPicture`, null for any other host: no one new
learns what is read there), then the host. `ui/usePicture.js` goes down the
addresses as each fails. The browser keeps those small copies; the worker
keeps only what came from a host. So where the whole picture is wanted (a
sheet's cover, a face over 44 px) and doesn't draw, as with no connection, the
small copy the list or a small face drew is tried last.

### 3.15 Shapes services return

`FeedItem` (from `feedService`, also produced by `utils/feedItem.js#myFeedItems`
and the cold activity mapper `feedItemFromRecords`):

```js
{ id, uri /* entry at-uri = like and reply subject */, actorDid, actorHandle, actorName, actorAvatar,
  actorSupporter, trackerUri, trackerRecord /* the tracker's own public record, whole, or null (D-62); yours is `tracker.value` */, engagement /* null = everyone (the tracker sets none) */,
  substrate, inputMethod, fieldSchema, fields, name, icon, color, unit, scale, dimension?, unitOverride?, precision? /* a measured amount's, D-24, D-54 */,
  goal, rating /* the tracker's, from its record */, date, value,
  title, note, choice, startedAt, endedAt, images, createdAt, indexedAt /* with uri, the cursor */,
  likeCount, likedByMe, commentCount,
  route? /* a workout's PUBLIC route's polyline only (P8.6): fieldPrivacy.js#broadcastRoute over the entry's record */ }
// myFeedItems adds: result, type ('entry'|'milestone'), rkey, total, mine: true, tracker, entry
// runningItem: { id: `${uri}:live`, live: true, ... } (no record: no like, no reply; no caller)
```

A measured item's `dimension`, `unitOverride` and `precision` come from the tracker's
`record` jsonb, which `enrichEntries` already selects: it adds no select
column, so the read keeps working before `sql/025` is applied (a connected
tracker's are dropped). Read an item's figures through
`utils/figureHelpers.js#itemTracker(item)` (§4.6), which carries the
author's DID so their pin reads only for them, and what a tracker that counts
itself counts (off `trackerRecord`), so its unit is
`connection.js#unitFor(itemTracker(item), n)`: "1 post". Never print
`item.unit` as it is.

Spec §5 `FeedCard` groups items by check-in ("Evening check-in · 20:12"), but
check-in occurrences are consumer-ignored (D-2), so the AppView knows nothing
about them. Cards group by check-in: yours from the store's occurrence
records, anyone else's read off their PDS (`hooks/useFriendsOccurrences.js`,
`utils/friendsOccurrences.js`); until those land, or for someone with no
check-ins, by sitting ("Run · 20:12"): one day's entries, each at most 15
minutes after the one before (`SESSION_GAP_MIN`, D-59). A yes or no said twice,
same day and note, is one item (`foldRepeats`). An automatic figure's `createdAt` is its
day's noon in UTC, not a time (`dates.js#isDayOnly`): it is when it was last
counted, its `indexedAt` while that is within its day (`countedAt`), in a card's
words, its place in the feed and Home's rows. Past that day, a card says the day
alone ("Songs · Yesterday") and comes at its end (`dayEnd`); with no `indexedAt`
(your own not yet indexed, one read from its host) the day alone, at noon UTC.
What was counted for someone in a day is one card, apart from what was logged by
hand (spec §10.75).
`utils/friendsFeed.js` builds the cards
(`clusterItems`, `cardWords`, `cardGate`), and what a press on one opens
(D-62): `chipIdOf(card, id)` and `routeChipOf(card, now)` say which chip a note
or the route belongs to, and `cardLog(card, chipId, now)` everything the card
holds of that tracker, `{ id, item, trackerUri, substrate, name, color, when,
figure, lines: [{ id, head, text }], route?, others, record }`.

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
`trackerapp_challenge_leaderboard` view (`sql/036`, D-57, and `sql/039`, D-67;
its `measure`, asked for only where a board needs it, says what a `total` is: a
sum, an average, a form's rows, one column, a project's steps, or for one won
on days `run`, the longest, or `periods`, how many count; while the database
has an older view such a board answers as not online,
`utils/groups.js#boardSays`) and the indexed challenge
and participant rows. Each answers empty when the AppView is dark and says
whether it answered, so a screen can tell "nobody yet" from "not on yet" and
from "couldn't read it": `loadChallengeStandings(uri, { viewerDid, least, limit =
200 })` → `{ rows, of, place, answered, failed }` (the top of the board by the
view's own score, `least` the lowest first; `of`, how many the whole of it
ranks; and where `viewerDid` is on it past the ones read, their row last with
`place`, its rank, both put to use by `utils/groups.js#rankPage`), `countChallengePeople(uri)` → `{ count,
answered, failed }`, `beginChallengeReads(uri, viewerDid)` (those two, begun by
the challenge's page while its record is read, §6.11, the board highest first:
one that ranks the lowest first is asked for by the page itself; returns what
lets go of them), `loadOpenChallenges({ exclude, blocked, viewerDid,
limit = 6, page = 24, now })` → `{ items, answered, failed }` (the public
challenges you could join), `loadChallengeTotal(uri)` → `{ total, answered,
failed }` (what everyone in one has added up, for a target reached together,
D-81 §14: `sql/043`'s `trackerapp_challenge_together`, everything asked for at
once in one request; an index without it reads as not online), `firstFollowedIn(uri, dids)` → did \| null,
`challengeReadsConfigured()` (`!!supabase`). A challenge in a space always
answers as dark (its board comes from the members' repos, §2.14). Through
`hooks/useChallengeStandings.js`, `useChallengeBoard.js`,
`useChallengePeople.js`, `useChallengeDiscovery.js` and
`useFeaturedChallenge.js`.

`loadChallengeDays(uri, dids, { start, end, max = 4000 })` → `{ rows,
answered, failed, cut }` (D-51, a challenge's lines): the tracker each of
`dids` counts the challenge with (their newest participant record, as the
board's view picks it), then those trackers' indexed entries from `start` to
`end` (day keys), oldest first, `rows` as `[{ did, entry_date, value }]` in
stored integers. `cut` when there were more than `max`: a caller then draws
nothing, never a line that stops short. Asked only for the people the board
already shows, through `hooks/useChallengeLines.js`.

### 3.18 `services/friendsService.js` (PDS and AV; never throws)

Two reads (D-56). `loadPublicTrackerNames(dids)` → `{ byDid: Map<did,
[{ name, createdAt }]>, answered }`: what the people Friends lists track
("Tracks climbing, sleep"), from the app's AppView; `answered` false is
asked again on the next visit. `loadAccountHere(did)` → `true | false |
null`: whether an account has ever kept anything of this app's, from its own
host's list of the collections in its repo (`com.atproto.repo.describeRepo`,
no sign-in, through `didResolver.js#fromTheirHost`); records from before the
rename count; null is no answer and is never read as not here (rule 9).

"You follow them on Bluesky" on Friends is `hooks/useFriendsBluesky.js`
→ `{ offer, people, read }`: your whole Bluesky follow list and who of them
is here through `hooks/useBskyGraph.js` (§3.18a; once in half an hour here,
or the store's own lists while they count here), `utils/friendsBluesky.js`
(`blueskyHere` → `{ total, here, dids, on }`, `blueskySuggestions`, the
words), their names through `useProfiles`. Follow all is
`screens/friends/followAll.js#followAll(on, read)` → `setBskyGraph({ follows,
blocks }, read)` (D-36's setting; it writes `…preferences` and nothing
else). A profile's `here` is `hooks/useUserProfile.js` (`here`, `hereAsked`)
over `loadAccountHere`, read by `friendsBluesky.js#notHere`.

### 3.18a `services/bskyGraphService.js` (PDS and AV; D-36)

`readBskyList(did, 'follow' | 'block')` → DIDs, newest first, off your own PDS
(at most 10,000; **throws** when any page didn't come back) and
`accountsHere(dids)` → those of them who are here, or null when the AppView
can't say, which is also "don't offer this" (`rpc/trackerapp_accounts_here`,
`sql/032`: null until the consumer has written a settings row). Screens go
through `hooks/useBskyGraph.js`: `useBskyGraph(active)` → `{ status:
'checking' | 'found' | 'none' | 'failed' | 'unavailable', read, retry }`, and
`useGraphOffered(active)`.

### 3.19 Books and films: `services/catalogService.js` and `services/libraryService.js` (NET; D-31)

`catalogService`: `searchBooks(q, { signal })` (Bookhive's
`buzz.bookhive.searchBooks` at `BOOKHIVE_URL`, CORS open) → `catalogBook`[];
`searchFilms(q, { signal })` (Wikidata's SPARQL, `filmQuery`, films with a
TMDB id, `filmsFromSparql`) → `catalogFilm`[]; both under `MIN_QUERY` (2)
letters return [] and throw on a failed read (the hook says "The search
didn’t answer."). `libraryService`: `listAll(agent, did, collection)` →
`{ records: [{ uri, cid, value }], capped }`, from your own host (§3.1);
`runOps(agent, did, ops)`, through the backend, new records alone as one
`applyWrites` (all land or none; one at a time where the host refuses it);
`uploadCover(agent, url, { thumbnail })` (a book's cover from the catalogue
as the record's blob, best effort: asked for at 800 px tall where the
catalogue's small address says how, `sizedCovers`, else as it is); `writeWords(error, app)` (a refused swap,
a missing grant, offline). Only `state/libraryStore.js` and the sheets'
hooks call them.

---

### 3.20 Feedback: `services/feedbackService.js` (NET; D-61)

Every read and write of the board's records. A read throws or says what it
couldn't read (`missed`, `partial`); only a host's own "no such record" is
an absence (rule 9).

| Call | Reads or writes |
|---|---|
| `readSpace()` | the board's record from its owner's host (`FEEDBACK_OWNER_DID`, `FEEDBACK_SPACE_RKEY`); null when that host says there is none |
| `readModeration({ agent, me, spaceUri })` | the owner's member records, then each moderator's statuses, pins, hides and locks from their own repos (your own from your own host); `partial` when a moderator's host didn't answer |
| `readOwn(agent, did)` | your discussions, replies and votes, from your own host (`ownRepo.js#ownReads`) |
| `readBoardPage(spaceUri, { cursor, skip })` | the discussions that name the board, from the link index (`services/linkIndex.js`, Microcosm's Constellation), each record from the cache (`FEEDBACK_RECORDS_URL`, Slingshot); `{ records, cursor, total, missed }`, `skip` your own DID |
| `readCounts(uris)` | each discussion's votes and replies from the index, counted by distinct account; `{ counts, missed }` |
| `readReplies(uri, { skip })` | a discussion's replies, the same two steps; `{ records, missed, capped }` |
| `readDiscussion(did, rkey)` | one discussion from its author's host; null when it isn't there |
| `writeRecord(agent, did, { collection, rkey, record })`, `removeRecord(agent, did, uri)` | `putRecord` and `deleteRecord` through the backend, which answers `SCOPE_MISSING` until the account allowed it |

The index and the cache are asked with plain GETs, nothing of the session,
eight at once and twelve seconds each. Another person's record is held to
what a record can say before anything reads it (`utils/foreign.js`).

## 4. Pure utils

### 4.1 KEEP (import as is)

| Module | Key exports | Notes |
|---|---|---|
| `utils/scale.js` | `toStored`, `fromStored`, `typedNumber(typed, { locale, places })` (every number field reads what is typed through it), `typedText`, `typedDigits`, `latinDigits`, `plainFigure(n, places)` (what a field is filled with: a point, no grouping) | scale clamped 0..6 |
| `utils/duration.js` | `formatDuration`, `formatDurationPadded` (`1h 06m`, §2.8), `formatClock`, `hoursMins` (`0:42`), `hoursSpaced` (the legacy goal voice), `hmsToSeconds` | nothing outside the file calls `hoursMins` or `hoursSpaced` |
| `utils/format.js` | `relativeTime`, `dayLabel`, `viewerLocale`, `dateInWords(date, options, locale)` (a day as `toLocaleDateString` writes it, its formatter kept), `formatNum`, `formatPlaces(n, places, { trim })` and `formatFixed` (a figure at set places, in the reader's signs: no screen prints `toFixed`), `forOthers(write)` (the figures of a post, written once for others, in American English), `formatCompact`, `formatReading(real, unit)`, `pluralize`, `namesWords(names)` ("A, B and C", "A, B, C and 2 more"; `spacesView.js` re-exports it) | a tracker's reading is `utils/readings.js#trackerReading` |
| `utils/dates.js` | `dayKey`, `parseDayKey`, `dayName`, `weekdayName`, `isoWeek`, `weekWindow`, `shiftWeek`, `weekDays`, `dateToIso`, `isoToDate`, `plusDays`, `shortDate`, `groupByDay`, `routeDayWords(date, now)` (a route's day in its name: "today", "Saturday", "12 Oct"; `friendsFeed.js` re-exports it), `dayStamp(day)` and `stampDay(iso)` (a goal's day stored as its noon UTC, the same day in every zone, and read back; an older local-midnight stamp reads as its day), `isDayStamp(iso, day)` and `isDayOnly(item)` (a stamp that is only its day's noon in UTC, as an automatic figure's is: no time to print), `countedAt(item)` and `dayEnd(day)` (when the index last heard of one, within its day, else null; a local day's last ms) | local days, Monday weeks (D-18) |
| `utils/labels.js` | `LABELS`, `LABEL_IDS`, `labelOf`, `isCustomLabel`, `labelName` | screens go through `utils/trackerGlyph.js#colorIdOf` (§1.4); the UI applies `data-label="<id>"` and `tokens.css` maps it to the `--l-*` roles (architecture rule 3); `labelName` of a hex is the hex |
| `utils/customColor.js` | `customRoles(hex)` → `{ light, dark, nudged }`, `customCss`, `normalizeHex`, `isCustomColor`, `contrast`, `hexToHsv`, `hsvToHex`, `ROLE_NAMES`, `TOKEN_MIRROR`, `TINT_SHOWS` | D-37, spec §3.3: a hex's fifteen roles in both themes. Imports nothing (`api/og.js` bundles it for the edge). `TOKEN_MIRROR` copies the neutrals it measures against; `check-tokens.mjs` fails when they drift from `tokens.css` |
| `utils/labelStyles.js` | `ensureLabelStyle(hex)`, `setPreviewLabelStyle(hex)`, `PREVIEW_LABEL` | writes a hex's rule once into `<style data-custom-labels>`; called by `labelOf` and `ui/labels.js#labelAttr`, so no screen calls it but the colour sheet's preview |
| `utils/exportData.js` | `downloadFile`, `trackerCsv`, `exportTrackerCsv`, `exportTrackerJson`, `exportDocument(state)`, `exportAllJson(state)` | a game's rows are scored with `gameSessionTotal`; `exportDocument` covers every record kind, check-ins included |
| `utils/goals.js` | `deriveGoalStatus`, `goalSeriesDays`, `countFromDay(goal, agg, tracker)` | the one goal engine; a total or a count counting from its start (`goal.countFrom: 'start'`, D-30 §8) leaves out what was logged before the start day |
| `utils/metrics.js` | `habitStreak`, `longestStreak`, `forgivingStreak`, `successCount`, `loggedPeriodCount`, `periodData`, `periodProgress`, `lastNPeriods` (streak boxes), `lastNDays`, `heatmapDays`, `todayState`, `todayValueScaled`, `valuesByDate`, `recentValues`, `targetCurrentScaled`, `meanScaled`, `habitPeriod`, `habitTarget`, `habitRate`, `habitMultiPerDay`, `habitPerDayMax`, `PERIOD_LABEL`, `PERIOD_THIS`, `goalReached`, `allTimeMaxScaled`, `streakMilestone`, `STREAK_MILESTONES` (3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000), `entriesInScope` | Monday weeks; real clock (§4.4); no imports |
| `utils/analytics.js` | `localKey`, `parseDay`, `dailyItemCounts` (alias `dailyCountEntries`), `dailyDurationTotals`, `withinRange`, `series`, `fillDays`, `buckets`, `fillBuckets`, `bucketLabel`, `calendarCells`, `maxValue`, `distributionByChoice`, `durationByCategory`, `sessionsForDay` (→ `[{ rkey, startedAt, endedAt, seconds, category, note, entry }]`), `findSessionConflicts`, `fieldSeries`, `rollupSeries`, `parseRollupExpr`, `evalRollup`, game helpers (§2.11) | real numbers out, local-day buckets |
| `utils/leveling.js` | `XP`, `XP_CAPS`, `WEEK_DAYS`, `LATE_DAYS`, `dayXp`, `cumulativeXpForLevel`, `levelForXp`, `levelProgress`, `TITLES`, `titleForLevel`, `titleUnlockedBetween`, `schemesUnlockedBetween`, `nextSchemeUnlock`, `BADGES`, `BADGES_BY_ID`, `deriveStats`, `scoredDay`, `computeXp`, `levelingFromXp`, `deriveLeveling`, `ownLeveling`, `checkinXp(state, { uris, rkeys, since, until })` (what a check-in earned: your XP with its answers less your XP without) | XP weights are a parity contract with `trackerapp_levels` SQL (`check-leveling` runs both over the same records); check-in records must not score (D-2): their streaks earn badges, as any tracker's with a streak goal does, for the longest there has been, in days; a badge of a `family` stands for the ones before it; imports `constants/schemes.js` for the scheme unlocks |
| `utils/reached.js` | `reachedOf(tracker)`, `canWriteReached(tracker, trackers)`, `reachedChanges(before, after, trackers, entriesByTracker, now)` → `[{ uri, reached }]` | what a tracker reached, written down as it happens on its own record (`reached`, D-46): a goal that builds over time, its checkpoints, a finished project. `before` and `after` are `completions.js#completionSnapshot`s; `check-reached` |
| `utils/challenge.js` | `rankDescriptor`, `challengeProgressFor`, `rankParticipants`, `TEMPLATE_KEYS`, `CHALLENGE_SUBSTRATES`, `templateFromTracker`, `templateFromDraft` (no caller), `buildTemplate`, `metricFor`, `goalAggregation`, `compatibleTrackers` | §2.14 |
| `utils/connection.js` | `hasConnection`, `getByPath`, `recordLocalDate`, `localDateOf`, `FILTER_OPS`, `matchesFilters`, `flattenPaths`, `deriveEntries`, `cleanConnection`, `summarizeEntries`, `summarizePreview`, `looksLikeNsid`, `previewWindowStart` | the form's rules are `utils/connectionForm.js` (P6.9): `KNOWN_SOURCES` (from `connection.js`, with `knownSource`, `usualDateField`, `countsRecords`, `unitFor`), `sourceOf`, `sourceChoices`, `typedError` and `hiddenWhy` (never this app's own or one-per-account records), `namePlaceholderFor`, `metricOptions`, `metricTitle`, `fieldChoices`, `dateChoices`, `editableConnection`, `chooseSource`, `chooseMetric`, the condition editors, `connectionBlocker`, `readyConnection`, `followUnit`, `withSource`, `withMetric`, `previewFacts`, `previewWords`, `last7Label`, and for a tracker's settings `connectOffer` (nothing logged yet, not a rating), `sourceLocked` (once it has counted), `definitionChanged`, `recountWords`, `checkinStopWords`, `summaryRows` (`scripts/check-connection.mjs`) |
| `utils/publications.js` | `PUBLICATION_SOURCES`, `publicationSource`, `pickedPublications`, `otherConditions`, `withoutPublications`, `publicationChoices`, `isPicked`, `withPublication`, `choiceLine`, `publicationsValue`, `PUBLICATION_COPY` | which publications an articles tracker counts, and its words (D-79, §2.13); the draft's edit is `connectionForm.js#pickPublications`; `check-connection` |
| `utils/linkSources.js` | `LINK_SOURCES`, `isLinked`, `sourceKey`, `sourceFromKey`, `knownLink`, `pathsOf`, `linkRecord`, `stopsAtADay`, `otherLinks`, `isHiddenLink` | records that name you (D-69, §2.13); its only import `tid.js`; `check-links` |
| `utils/spaceUri.js` | `buildSpaceUri`, `buildSpaceRecordUri`, `isSpaceUri`, `parseSpaceUri`, `spaceOfUri`, `rkeyOfUri`, `shortSpaceLabel`, `sameRepo` | parse space URIs only with this |
| `utils/tid.js` | `generateTid`, `generateRkey`, `deterministicEntryRkey` (async), `deterministicRkey` (async) | `crypto.subtle`: HTTPS or localhost only. Over a LAN IP on http, number logging breaks, and so do follow, like, block and joining a challenge (their rkeys come from `deterministicRkey`) |
| `utils/guardrails.js` | `checkGuardrail(entry, finalScaled, scale, unit, tracker)`, `hasGuardrail` | the store enforces on the stored integers; the UI shows hints; with the tracker, a measured bound prints in the reader's units (§4.6) |
| `utils/engagement.js` | §2.15, plus `ENGAGEMENT_MODES`, `DEFAULT_ENGAGEMENT` (`'everyone'`), `needsViewerEdge`, `FOLLOWS_UNKNOWN`, `FOLLOW_WAITS`, `likeCountWithLocal` | |
| `utils/profile.js` | `effectiveProfile`, `DISPLAY_NAME_MAX`, `BIO_MAX` | |
| `utils/images.js` | §3.14 | NET |
| `utils/keptPictures.js` | `keptPictureUrl(did, cid)`, `forgetPictures()`, `makeRoom()`, `makeRoomForBuild()` | the pictures the service worker keeps (§5.5); the name of its cache and its keys are `public/sw-pictures.js`'s too (`check-build`) |
| `utils/bskyPictures.js` | §3.14 | `smallFace(url)`, `ui/Avatar`'s: a Bluesky avatar at 128 px, first up to 44 px, last above |
| `utils/undrawnPictures.js` | `noteUndrawn(url)`, `isUndrawn(url)`, `onUndrawn(fn)` → off | the addresses of pictures that didn't draw since the page opened, whole or small, in memory: `useAvatarUrl` then gives the same picture's address on its owner's host |
| `utils/richtext.js` | `utf8Len`, `buildRichText`, `externalEmbed`, `clampPostText`, `POST_MAX_GRAPHEMES`, `postBudget`, `hostOf` | the composer's budget (300 graphemes less the mention line) |
| `utils/og.js` | `ogImageUrl(params)`, `ogRouteParam(polyline)` | the picture on a composed post; the function may not be deployed; `hue` is accepted from older links and ignored |
| `utils/appLink.js` | `appOrigin()`, `buildAppLink({ ref, path, params })` | every link the app gives: a page's own address, with who shared it (`docs/OG.md`, "The links the app gives") |
| `utils/pagePreview.js` | `previewTarget(address)`, `canonicalPath`, `homeCard`, `profileCard`, `trackerCard`, `challengeCard`, `entryCard`, `groupCard`, `newsCard`, `updateCard`, `feedbackCard`, `feedbackItemCard`, `feedbackLeaders`, `plainCard`, `shareCard`, `entriesFromRows`, `previewTile`, `weekChart`, `dayWords`, `windowWords` | pure; no screen imports it: the link-preview functions do (`og/read.js`, `api/og.js`; `docs/OG.md`, D-44). A preview is a broadcast surface, so every card goes through `feedItem.js#broadcastItemFields` and `entryOnProfile`; `check-link-previews` |
| `utils/appLink.js` | `appOrigin`, `buildAppLink` | |
| `utils/pace.js` | `daysBetween`, `projectPace` | a project's pace (its steps against the finish-by date); a goal's pace is `goalPace.js` (P9.2) |
| `utils/goalPace.js` | `buildsOverTime`, `hasPlan`, `goalPlan(tracker, entries, { now })`, `paceNote`, `paceLine`, `paceShort`, `paceRows`, `checkpointRow`, `paceMark`, `endText`, `dayText`, `challengePaceWords`, `restartedGoal`, `startAgainGoal`, `startAgainWords`, `canStartAgain`, `mapGoalFigures`, `checkpointIssuesFor`, `checkpointProblem`, `MAX_CHECKPOINTS` | pure (P9.2, D-30; `check-goal-pace`): a reach goal's plan from `goal.startDate` through its dated checkpoints (a missed one through where the goal stood) to `goal.deadline`, or to the last dated checkpoint, over `goals.js#goalSeriesDays`; Start again's goal and words; the words take the page's figure formatter (`trackerPage.js#goalFigureWords`) |
| `utils/cricket.js` | §2.11, plus `CRICKET_TARGETS`, `faceValue`, `cricketDecided` | |
| `utils/emojiSearch.js` | `searchEmojis(query, limit = SEARCH_LIMIT)` → `{ emojis, total }`, `suggestEmojis(text)`, `SEARCH_LIMIT` | over `constants/emojis.js` (every emoji with its names and keywords, `npm run build:emojis`) |
| `utils/trackerMark.js` | `wordMark(name)` → `{ emoji, color }` or null, `colourForEmoji(emoji)`, `suggestFor(name, limit)`, `wornMark(draft, name)`, `wearMark(draft, name)`, `pickMark(draft, { icon, color })` | pure (D-77; `check-tracker-mark`): what a name's words mean, over `constants/trackerWords.js` (ours, never the search's keywords) and `constants/emojiColours.js` (written by `scripts/build-emoji-colours.mjs`), and whose pick wins |
| `utils/feed.js` | `buildFeed(trackers, entriesByTracker)` → `[{ date, items }]` | excludes backfill but not unlisted |
| `utils/haptics.js` (`haptic(kind)`, `setHapticsEnabled`, `isHapticsSupported`), `utils/geom.js` (`prefersReducedMotion`; `haptics.js` imports it), `utils/device.js` (`isTouchDevice`, `isWakeLockSupported`), `utils/mobileAutofocus.js` (`initMobileAutofocusGuard`, `autoFocusedField(node, active)`, `sheetFocus(field, panel?, touch?)`, `opensKeyboard(el)`) | | haptics exist only where the Vibration API does (not iOS). The guard (`main.jsx`, touch devices only) blurs a field that arrives on the page already focused and would open the on-screen keyboard (a text input, a textarea, a contenteditable), so the keyboard opens only on a tap. It leaves alone a field a tap brought into being, which carries `data-tap-focus` or sits in a wrapper that does (AmountInput's typing field, Find people's search, a condition Add a condition just made, what each tap adds after Change), and an input that opens no keyboard (radio, checkbox, button-like, range, colour, file, hidden) or a picker (time, date, datetime-local, month, week). In a sheet, focus goes to the sheet and not to `<body>`. `sheetFocus` is what a sheet gives focus to as it opens (`ui/Sheet.jsx`, its `initialFocus`) and as one of its steps is drawn (the log sheet's picker, Accounts, a book's or film's Back): the field, or on a touch device the sheet where the field would bring the keyboard up over it (spec §8, §10.96); Search and commands' field alone is marked to keep it. The decisions are pure over fake elements, asserted by check-shell, which also holds the list of files that may mark a field |
| `utils/versionService.js` | `init`, `onUpdate`, `getVersionInfo`, `checkForUpdates`, `setBusy`, `hasPendingReload`, `reloadForUpdate`, `applyPendingReload`, `reloadOnlyWhen`, `deferNextUpdate` | busy flag: §5.5 |
| `utils/updateGate.js` | `startUpdateGate`, `isUpdateHeld`, `isUpdateAnnounced`, `wantsUpdateReveal`, `updateGateState`, `subscribeUpdateGate`, `sealUpdateGate`, `UPDATE_GATE_TIMINGS`, `UPDATE_CHECK_SCRIPT` | the launch update gate and its hand-off to the app: §5.5 |
| `utils/agentInstructions.js` | `loggableTrackers`, `spaceTrackersLeftOut`, `buildAgentInstructions`, `buildSkillFile` | excludes game, archived and connected trackers, and any in a space (the leak rule: an agent writes public entries) |
| `utils/foreign.js` (`foreign`, `foreignFetch`) | §3.8 | What someone else wrote, held to what a record can say: 200 characters on one line, 3,000 for a note, a description or a reply, 500 in a list, 32 levels deep, 8 marks on a letter. Every read of someone else's passes it (`didResolver`, `spaceService#readAcrossMembers`, the Supabase client, Bluesky's profiles); your own records never do, since they are written back whole. iOS holds them to the same (`JSONValue+Foreign.swift`) |
| `utils/didResolver.js`, `plcDirectoryService.js` (`getPlcDirectoryUrl`, `setPlcDirectoryUrl`, `buildPlcDirectoryUrl`, `fetchFromPlcDirectory`), `appViewService.js` (`getAppViewUrl`, `setAppViewUrl`, `buildXrpcUrl`, `getAppViewProxyHeader`) | §3.8 | `getAppViewProxyHeader()` is hardcoded to Bluesky; the two setters write `tracker-appview-url` / `tracker-plc-directory-url` and no screen calls them (no settings row exists) |
| `utils/landingSample.js`, `utils/landingModel.js` | `buildLandingWeek(now)`, `landingMoment(now)`, `LANDING_WEEK_DID`, `LANDING_TIME`; `landingModel(now)` (`LANDING_TILES`, `LANDING_CHALLENGE`) | `dayKey` comes from `dates.js` |
| `utils/landingPlay.js` | the landing's board, pressed (pure): `startPlay(nowMs)`, `playRoom(model)`, `pressPlay(play, key, room, nowMs)`, `clockSeconds(play, nowMs)`, `playedLanding(model, play, nowMs)` → `{ tiles: [{ tracker, model, press, clock }], challenge }`, `pressLanding(model, play, key, nowMs)` → `{ play, said }`, `playedChallenge(play, room)`, `PLAY_KEYS`, `CLOCK_HEAD_START` | over `landingModel.js` and `boardTiles.js#tileModel`; `landingModel.js` and `landingSample.js` are untouched by it (the iOS fixtures read those two) |
| `constants/kinds.js` | `SUBSTRATES` (`NUMBER` … `PROJECT`), `SUBSTRATE_ORDER` (six, game included), `SUBSTRATE_META`, `INPUT_METHODS`, `INPUT_METHOD_META`, `GOAL_TYPES`, `GOALS_FOR_INPUT`, `REACH_AGG_FOR_INPUT`, `PRESET_CATALOG`, `substrateOf`, `inputMethodOf`, `goalOf`, `hasActiveGoal`, `usesDayRkey`, `usesTidRkey`, `isConnectable`, `isChallengeEligible`, `canAttachImages`, `goalsForInput` | `PRESET_CATALOG` has no list-note preset (it is `utils/trackerDraft.js#NOTE_PRESET`); `isChallengeEligible` admits `game`, which the challenge lexicons don't (§2.14); `goalsForInput('project')` is `[]`, and an unknown pair is `['none']` |
| `constants/onboardingPresets.js` | `PERSONAS` (23 groups, each with the `starter` few an area template ticks, D-60), `ESSENTIALS`, `PRESETS` (161; a goal may be `{ perYear }`, a goal for the year), `SEARCH_PRESETS` (New tracker's ideas: every preset but the workout templates and `cycling-maintenance`), `getPersona(id)`, `getPreset(id)`, `buildPresetFields(preset)` | `PERSONAS` and `PRESETS` feed `utils/firstRunIdeas.js`; `buildPresetFields` is superseded by `trackerDraft.js#draftFromPreset` and no longer called by the app (§2.17); check-tracker-models keeps it as the parity reference, units included |
| `constants/app.js` | `APP_NAME` (`'Ethogram'`, D-14), `APP_SHORT_NAME`, `APP_TAGLINE`, `APP_DESCRIPTION`, `APP_ORIGIN` (where the app is served, for the default `og:image`; a build's `VITE_APP_URL` wins) | no imports, plain values: the manifest (`vite.config.js`), `index.html`'s title, description, default link-preview tags and `apple-mobile-web-app-title` (the `appWords` plugin fills `%APP_NAME%`, `%APP_DESCRIPTION%` and `%APP_ORIGIN%`), `og/board.js`, `og/tags.js`, `utils/pagePreview.js` and `api/share.js` import it; `app/Shell.jsx` passes it to the sidebar; screens read the name through `screens/auth/Brand.jsx`, and `screens/auth/authWords.js` (for `app/nav.js`) and `utils/shareText.js` re-export it. Naming the app is an edit here |
| `constants/spaces.js` | `SPACE_TYPES`, `PERSONAL_SKEY`, `SPACE_COLLECTIONS`, `spaceAcceptsCollection`, `POLICY`, `APP_ACCESS`, `policyLabel`, `DESTINATION`, `SPACE_COPY` | must match the two space lexicons byte for byte |
| `constants/gamePresets.js` | `GAME_TEMPLATES`, `toDraftRoundFields` | emits the legacy field-builder draft row (`dataset.js#newField` keeps that shape); New tracker and `settings/GameEditor.jsx` start from it |
| `constants/schemes.js`, `features.js`, `emojis.js` | | schemes are visually inert and nothing shows them: D-23 took the scheme rung off the invites ladder (`utils/referrals.js#OMITTED_REWARDS`), and `leveling.js#schemesUnlockedBetween` and `nextSchemeUnlock` have no caller; the ids stay for the `preferences.scheme` enum. (`uiStyles.js` was deleted at the swap: its one importer, the legacy `utils/theme.js`, is gone, and the `preferences.uiStyle` ids live on in the lexicon enum only; `PreferencesSync` drops the field, D-12.) |
| `config/pdsHosts.js` | `PDS_HOSTS [{ id, name, host, domain, region, recommended? }]` | Create an account |
| `services/trackerService.js` constants | `NS`, `TRACKER_COLLECTIONS`, `TRACKER_SUBSTRATES` (`TRACKER_KINDS` is a deprecated alias), `todayLocalDate(d = new Date())`, `buildAtUri`, `byEntryTime` | the loaders (`loadAllTrackers` over `loadTrackersOfKind`, `loadEntriesByTracker`, `loadFolders`, `loadChallenges`, `loadParticipations`, `loadFollows`, `loadLikes`, `loadBlocks`, `loadDashboards`, `loadDashboardWidgets`, the six singleton loaders (`loadPreferences`, `loadCheckins`, `loadRunningTimer`, `loadProgress`, `loadReferral`, `loadProfile`), `loadCheckinRecords` and `loadBskyProfileRecord`) are store-only; `byOccurrence` is the occurrence sort the store shares; `loadEntries` and the writers (`createTracker`, `updateTracker`, `deleteTracker`, `logNumber`, `appendEntry`, `deleteEntry`, `deleteEntryForDate`, `mutateProject`, `toggleMilestone`, `projectPercent`) are dead: nothing calls them (other importers take only the constants) |

### 4.2 Kept, with a known issue

| Module | Issue |
|---|---|
| `utils/shareText.js` | exports `APP_NAME` (re-exported from `constants/app.js`), `logPostText`, `logCardEmbed`, `accountabilityPost` (the store's auto-share), `challengeInviteText`, `challengeCardEmbed`, `challengeInvitePayload`, `referralInviteText`, `inviteCardEmbed`, `referralInvitePayload`, `widgetPostText`, `widgetCardEmbed`, `widgetSharePayload`, `reportSharePayload`, `checkinSummaryPayload`, `shareableTracker`, `shareableAnswer`, `fitPostLines`, `cleanMentions`, `recordSharePath`, `challengeSharePath`, `profileSharePath`, `inSpace`. `challengeInviteText` and `challengeCardEmbed` say "league"; spec says "challenge" |
| `utils/quicklog.js` | the store imports it; Mark is gone (§2.22) |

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
- **Deadlines.** The goal form and a challenge write noon UTC of the day
  (`dates.js#dayStamp`, `groups.js#dayIso`), the same date in every zone;
  `stampDay` reads one back, and an older local midnight as its local day.
- **Week boundary.** Monday weeks everywhere (D-18): `metrics`, a `count` per
  week check-in and the one-rest-day rule.

### 4.5 Screen models (pure, one area each)

Each screen reads its words and figures from a pure model under `src/utils/`
(no React, runs under plain Node, checked by a `scripts/check-*.mjs`), usually
through a hook of the same area.

| Area | Modules |
|---|---|
| Home, one tap | `homeModel.js` (through `hooks/useHomeModel.js`: `homeCheckins`, `todayTrackers`, `nothingByHand`, `soFarToday`, `newWeekReadings`, `weekLedger` over `kept.js#ledgerRows`; `friendsToday` for `useHomeFriends`), `homeLetGo.js`, `oneTap.js`, `kept.js` (`ledgerRows`, `weekSummary`, `keptOnDate`), `readings.js` (`trackerReading`) |
| The check-in, its summary, setup | `checkin.js`, `checkinFlow.js` (`hooks/useCheckinFlow.js`), `checkinFlowMerge.js`, `checkinSetup.js` (`hooks/useCheckinSetup.js`), `reminders.js` |
| A tracker's page, History, the log sheet | `trackerPage.js` (`heroModel`, `mainAction`, `missingState`, `askedIn`, `weekStats`, `monthModel` (`withoutTotal`), `rowWords`, `goalRowWords`, `historyItems`, `dayWords`, `foreignCopy`; P8.2's `figureSpec`, `repeatsFigure`, `metricTiles`, `metricNothingWords`, `metricYields`; P8.5's `workoutWeek`, `workoutRowWords`, `workoutBestRows`), `trackerPageLog.js` (`amountPlan`, `numberWrite`, `presetWrite`, `refusalFor`, `logKindOf`), `entryActions.js` |
| New tracker and its settings | `trackerForm.js` (`createBlocker`, `settingsBlocker`, `stepForPath`, `keepRowIds`, `draftFromTracker`, `settingsPatch`, `removedParts`), `trackerDraft.js` (`buildFields`, `draftFromPreset`, `NOTE_PRESET`), `trackerSettings.js` (`lockNote`, `goalEquals`, `goalPeriods`), `goalForm.js`, `goalText.js`, `connectionForm.js`, `metricForm.js` (the Metrics editor: `metricsSectionOffered`, `addMetric`, `moveMetric`, `removeMetric`, `restoreMetric`, `labelFollows`, `editMetric`, `targetOf`, `setMetricTarget`, `startTarget`, `metricProblemWords`, `metricRowMeta`, `metricsOnInputSwitch`); a workout's (P8.5) `trackerForm.js#pickSport`, `setSport`, `workoutColumnChoices`, `setWorkoutColumn` |
| Trackers and boards | `trackerOrder.js` (`positionOf`, `byPosition`, `movedTo`, `positionsFor`: the trackers in no group in their owner's order, D-80), `tileDrag.js` (where a tile being dragged would land), `boardGroups.js` (`checkinGroups`, `folderGroups` by area, `DEFAULT_GROUP`, `GROUP_CHOICES`, `groupFrom` and `groupQuery`: by area unless the address says `?group=checkin`, D-53; `filterGroups`, and the old folder sheet's `folderPickList`, `folderMembersToSave` and `moveMember`, which only `check-trackers` calls since the area page took the editing; `hooks/useTrackerGroups.js`), `boardTiles.js` (`rowReading`, `tileModel`, `goalTile`, `outlastsWeek`, `boardWeek`, `metricLines`, and `workoutRowWords` re-exported from `trackerPage.js`), `tileViews.js` (`TILE_VIEWS`, `tileViewOf`, `drawnTile`, `tileViewOptions`, `pickedView`: the picture its owner picked, D-58), `trackers.js` (`matchesQuery`, `archivedTracks`, `isSpaceDescriptor`), `dashboard.js`, `charts.js` |
| Trends and Insights (P26, D-51) | `trend.js`, `insights.js`, `challengeLines.js` (§4.12; `scripts/check-insights.mjs`) |
| A tracker's metrics (P8.2, D-26) | `trackerMetrics.js`, frozen with `units.js` and `figures.js` (`scripts/check-metrics.mjs`): `metricsOf`, `offersMetrics`, `deriveMetric`, `deriveMetrics`, `metricProblem`, `isBrokenMetric`, `metricKind`, `metricWindow`, the targets (`metricTargetScale`, `metricTargetSpec`, `metricTargetToDisplay`, `metricTargetToStored`, `metricTargetText`, `parsePace`), the editor's vocabulary (`metricOptions`, `metricCategories`, `withMetricOption`, `suggestedLabel`, `newMetric`, `PERIOD_OPTIONS`, `AGGREGATION_OPTIONS`, `MAX_METRICS`) and `cleanMetrics` (what a save writes) |
| The substrates | `journal.js` (list), `dataset.js` (a workout's moving time too: `movingError`), `workout.js` (a form's workout mode, §4.9), `game.js` and `gameScorecard.js`, `project.js` and `projectSteps.js`, `timeTracking.js` and `timeEntry.js` (time) |
| Friends and profiles | `friendsFeed.js` (the cards), `friendsOccurrences.js`, `friendsProfile.js`, `friendsGroups.js` (the strip and the featured card, `featuredFromDiscovery`), `friendsBluesky.js`, `feedItem.js` (`myFeedItems`, `feedItemFromRecords`) |
| Groups, challenges, spaces | `groups.js` (`gapWords`, `challengeColor`, `challengeFields`), `groupsNotes.js`, `challengeEdit.js`, `challengeView.js`, `challenge.js`, `spacesView.js`, `spacesCreate.js` |
| You, settings, social | `youSettings.js` (`levelCardProps`, `badgeGallery`, `earnedWords`, `agentSpaceWords`), `youNotifications.js`, `notifications.js`, `levelText.js`, `referrals.js`, `moderation.js` (`reportSubject`, `reportFailure`, `personWords`, `blockWords`), `shareCompose.js`, `shareBoard.js`, `shareLog.js`, `shareTriggers.js`, `bskyApps.js` (D-72: the pick, `bskyAppOf`, and every word of the list and its setting; `takenText`, a draft as another app gets it) and `bskyLinks.js` (an app's address for a profile, a post or a draft; loaded only when asked for) |
| First run, the landing | `firstRun.js`, `firstRunIdeas.js`, `appSuggestions.js` (what the account's other apps suggest, D-45; `scripts/check-app-suggestions.mjs`), `firstRunProfile.js`, `onboarding.js` (`needsOnboarding`, `looksFirstRun`), `landingModel.js`, `landingSample.js`, `landingPlay.js` |
| Every screen's emoji and colour | `trackerGlyph.js` (§1.4, `scripts/check-glyphs.mjs`) |
| Search and commands, and the keys (P24, D-49) | `palette.js` (`paletteItems`, `paletteHome`, `searchPalette`, `scoreItem`, `tokensOf`, `paletteGroups`, `flatten`, `moveIndex`, `isPeopleQuery`, `peopleQuery`, `peopleOffer`, `peopleGroup`, `onlyTheOffer`, `statusWords`, `emptyWords`, `PALETTE_WORDS`, `GROUP_LABELS`) and `shortcuts.js` (`shortcutGroups`, `GO_KEYS`, `goKeysFor`, `TRACKER_KEYS`, `paletteKeys`, `isApplePlatform`, `keysSpoken`, `SEQUENCE_MS`, `SHORTCUT_WORDS`, `PALETTE_NAME`, `PALETTE_BUTTON`); `scripts/check-palette.mjs`. Neither is imported by the shell but for `shortcuts.js`'s few words and keys (rule 20) |
| The sheet behind the plus (P50, D-76) | `addSheet.js` (`addTiles`, `shownTiles`, `logsAtOnce`, `opensSheet`, `loggedWords`, `undoFor`, `startItems`, `ADD_WORDS`) over `oneTap.js` (what the press does) and `homeModel.js#inCheckinOrder` (the order); `scripts/check-add-sheet.mjs` |

### 4.6 Units: the figures adapter (P8.1, D-24, D-25)

The data stays in base units (§1.4) and every computation (goals, sums,
streaks, analytics series, standings, guardrails) runs on the stored numbers
as before. Only printing and typing convert, and only through these. Each
returns `null` (or the number unchanged) for a free-text tracker, and the
caller keeps its old path for it, so nothing a free-text tracker printed
changes: `const m = measuredFigure(t, real, opts); return m ?? <the old code>`.

| Module | Key exports | Notes |
|---|---|---|
| `utils/units.js` | `SYSTEMS`, `SYSTEM_WORDS`, `UNITS`, `DIMENSIONS`, `DIMENSION_ORDER`, `isDimension`, `isUnitOf`, `unitsForDimension`, `setUnitsViewer`, `viewerSystem`, `viewerDid`, `defaultSystem`, `resolveSystem`, `systemFromPreference`, `measureOf`, `measureOfSpec`, `displayUnit`, `toDisplay`, `toBase`, `storedToDisplay`, `displayToStored`, `storedToBase`, `decimalsFor`, `stepFor`, `unitWords`, `formatNumberIn`, `formatMeasure`, `formatStoredMeasure`, `paceUnit`, `formatPace`, `formatSpeed`, `measureFields`, `pickedUnit`, `recogniseUnit` | the model: dimensions, units and their factors, whose unit a reader sees (`displayUnit`: the owner's pin for the owner, its counterpart for everyone else), what a save writes (`measureFields(dimension, picked, system)`), and the offer behind "Measure as …" (`recogniseUnit`, never applied). Pure but for the viewer registry, which the store fills (§2.16). Source of truth for two parity copies: the dimension set in `jetstream-consumer/src/collections.js` and the factor table in `mcp/src/units.js` |
| `utils/timeOfDay.js` | `TIME_FORMATS`, `DEFAULT_TIME_FORMAT`, `setTimeFormatViewer`, `timeFormat`, `clockTime(x, format?)` (a Date, an ISO string, milliseconds or a stored `'HH:MM'`; '' for no time), `clockSpan(a, b, format?)` → `{ from, to }` | every time of day in words, on the device's clock: "4:47 PM" or "16:47" as the account picked (D-64). Pure but for the reader's format, which the store fills (§2.16). Not `utils/clock.js`, the running clock |
| `utils/figures.js` | `measureFor`, `isMeasured`, `recordScale`, `figureUnit`, `figureDecimals`, `figureStep`, `recordToDisplay`, `displayToRecord`, `storedToDisplayNumber`, `displayToStoredNumber`, `measuredFigure`, `measuredFigureStored`, `displayNumberText` | the one adapter every screen and model uses. Three kinds of number, never mixed: stored (the record's integer), record (stored / 10^scale: the base unit when measured) and display (km or mi). `opts`: `{ field, system, owner, trim, bare }`; `field` names a dataset column key or `{ rollup: key }`. Ownership comes from the record's `uri`, so pass the record, not its `value`; a draft has no uri, so draft code passes `{ owner: true }`. `displayToStoredNumber` is the one way a typed figure enters a record |
| `utils/figureHelpers.js` | `measuredOf`, `measuredChange`, `itemTracker`, `goalFigureOpts`, `statusFigureOpts`, `goalStoredScale`, `goalFigure`, `goalTyped`, `inputText`, `typedToStored`, `storedDelta` | the shapes several screens share over `figures.js`: "14.10 of 20 km", a change, a feed item's tracker (`itemTracker`), a goal's figures at its own stored scale (a rollup goal stays at scale 0), an input's text and a typed figure back to stored |
| `utils/measureRecord.js` | `cleanMeasure(substrate, value)` | the store's backstop on every create and update (§2.4); returns the same object for free text |

Who prints and types through them, one line per area:

| Area | Through |
|---|---|
| Home, the Trackers list and board, kept weeks, boards and charts (values, axes, tooltips) | `homeModel.js`, `boardTiles.js`, `kept.js`, `charts.js`, `dashboard.js` over `measuredFigure*` and `recordToDisplay` |
| A tracker's page, History, goal words | `readings.js`, `trackerPage.js`, `goalText.js`, `goals.js`'s status figures, `entryActions.js` over `figureHelpers.js` |
| The log sheet, the check-in's cards and summary, the workout card | `trackerPageLog.js#amountPlan` (display numbers for a measured tracker), `checkinFlow.js`; `ui/AmountInput` and `ui/Stepper` take a `decimals` prop (`figureDecimals`); a typed figure goes in through `typedToStored` / `displayToStoredNumber` |
| New tracker, How you log it, goals, quick picks, guardrails | `trackerForm.js` (`draftMeasure`, `columnMeasure`, `setMeasure`, `setMeasureUnit`, `setColumnMeasure`, `locksFor`), `goalForm.js`, `trackerDraft.js#buildFields(draft, { system })` (writes `units.measureFields`), §6.7 and §6.8 |
| Form rows and columns | `dataset.js` (`fieldDisplay`, `fieldFigure`, `fieldHead`, `rowLine`, `rowToDraft`, `draftToFields`, each with `{ tracker }`; `inferRollupDimension`) |
| Friends, profiles, public tiles, someone else's tracker | `feedItem.js`, `friendsFeed.js`, `friendsProfile.js`, `friendsGroups.js` over `itemTracker(item)` |
| Challenges, groups, standings, New challenge | `challenge.js`, `groups.js` (`challengeUnit`, `metricTarget`), `challengeView.js#readingFormat`; a challenge's figures read through its template (no uri: the viewer's system, never a pin) |
| Posts, OG params, share text, invites | `shareText.js`, `shareLog.js`: composed once, in the composing viewer's units (the adapter's default) |
| Exports, Agent access | `exportData.js#trackerCsv` (the exporter's units, the unit in each column head; JSON raw), `agentInstructions.js` (a measured tracker is stored in its base unit at its scale) |
| A tracker's metrics (P8.2) | `trackerMetrics.js` prints each figure and target through `figures.js` (`metricFigureOpts`: `{}`, `{ field }` or `{ field: { rollup } }`), seconds through `duration.js`, pace and speed through `units.formatPace` and `formatSpeed` in the viewer's system; `metricForm.js` reads and types a target with `owner: true` (a settings draft has only its owner) through `metricTargetToDisplay` and `metricTargetToStored` |

### 4.7 Private fields: who sees a column (P8.3, D-26)

`utils/fieldPrivacy.js` holds every rule (pure, frozen with `units.js`,
`figures.js` and `trackerMetrics.js`; `scripts/check-private-fields.mjs`).
The store only routes (§2.10); screens and models read these. A tracker with
no column visibility and no part gets the same arrays and objects back, so
nothing it writes or draws changes.

| Group | Exports | Notes |
|---|---|---|
| Words | `FIELD_VISIBILITIES`, `FIELD_VISIBILITY_WORDS`, `FIELD_VISIBILITY_READING`, `FIELD_PRIVACY_NOTES`, `PRIVATE_LOCK_WORDS`, `PART_COLLECTION` | the three values, the tracker's words (Public, Off your profile, A private space), the same mid-sentence, the one line beside a column that isn't public, the two lock reasons, the part's collection |
| Who sees a column | `trackerVisibility`, `ownFieldVisibility`, `fieldVisibility`, `hasFieldVisibility`, `privateFieldKeys`, `hasPrivateColumns`, `visibilityChoicesFor(t, { spacesWork, field })`, `fieldShownToOthers`, `fieldOnBroadcast` | `fieldVisibility` is the rule (never more visible than the tracker); `visibilityChoicesFor` is `[]` where the control isn't offered (a space, or one choice) |
| Splitting and edits | `splitRow(t, fields, { partKeys })`, `partKeysOf(row)`, `resplitRow(t, fields, row, { writable })` | `resplitRow`'s `part`: `put`, `delete`, `keep` or `none`; without `writable` nothing private moves |
| The part | `isPersonalSpaceUri(uri, did?)`, `partRecordUri(personal, did, rkey)`, `partFor(entry, partFields, { did, trackerUri, now, prior })`, `isPartRow(part, { did })` | a part names only public records, in a personal space, with its entry's rkey |
| Joining | `publicValueOf(row)`, `publicRow(row)`, `unjoinRow(row)`, `joinPart(entry, part, t?)`, `joinEntryParts(entriesByTracker, parts, { did, trackers })` | every re-put and every broadcast starts from `publicValueOf` or `unjoinRow` |
| Audiences | `broadcastFields(t, fields)`, `broadcastValue(t, row)`, `broadcastRows(t, rows)`, `viewerFields(t, fields, { owner })`, `viewerRows(t, rows, { owner })` | broadcast: only columns whose own visibility is public, from the public value; others: never a private column's values |
| Totals, metrics, goals | `rollupInputs`, `metricInputs`, `goalInputs`, `rollupVisibility`, `metricVisibility`, `goalVisibility`, `metricReadsPrivate`, `goalReadsPrivate`, `metricShownToOthers`, `metricOnBroadcast`, `goalOnBroadcast`, `metricVisibilityWords(t, metric, name?)` | as private as the most private input; `metricVisibilityWords` is the editor's reading line ("Pace uses Distance and Moving time, and both are public") or `''` |
| Challenges, records, inputs | `challengeCountProblem(t, goal)` → null or `{ code: 'private', key, label }`, `canCountForChallenge`, `stripForTemplate(fields)`, `cleanFieldPrivacy(substrate, record, { inSpace })`, `privateInputLocks(t, { writable, loaded, row })` → `{ [key]: words }`, `privatePartsHold(t, entries, { read, reachable })` → null, `'loading'` or `'unavailable'` | `cleanFieldPrivacy` only deletes keys (the store's backstop); `privateInputLocks` is one frozen `{}` when nothing locks; `privatePartsHold` is null with nothing to wait for (no private column, the parts read whole, or a row carrying its part) |

Beside it: `utils/rowLocks.js` (pure, `check-checkin-flow`) applies a row's
locks: `lockedKeys`, `unlockedDefs` (the required check and "anything to
save" skip a locked column), `withoutLocked` (a new row logs nothing of it),
`heldDraft` and `seedWith` (a locked input shows what the row holds; one that
unlocks takes the row's value back), `lockedOnce` (several new rows at once:
the locked values stay in the first, so the store's toast is said once).
`hooks/usePrivateInputLocks.js#usePrivateInputLocks(t, row?)` binds
`privateInputLocks` to the stores: writable is `privatePartSpace()`, loaded
is `state.partsAt` or the row's own `part`. Its `usePrivatePartsHold(t,
entries)` binds `privatePartsHold` to the store's one copy of what it
knows: `trackerStore#usePartsState()` (`getPartsState()`, a stable frozen
`{ read, reachable }`: read is `state.partsAt`, reachable is
`privatePartSpace()` unless the space store knows spaces don't work here,
`unsupported` with a reason, or lists no personal space). The store also
exports `goalHeld(tracker)`, `utils/project.js#goalPartsHold` over its rows
and `getPartsState()`.

Who reads them, one line per area:

| Area | Through |
|---|---|
| A tracker's settings and New tracker: a column's Who can see it | `trackerForm.js#COLUMN_VISIBILITY`, `columnVisibilityChoice(row, privacy)`, `withColumnVisibility`, `pickColumnVisibility`, `privateColumns(draft)` over `visibilityChoicesFor` and `fieldVisibility`; written by `dataset.js#serializeFields(rows, { withVisibility })` through `trackerDraft.js#buildFields` |
| The metric editor's reading line | `metricForm.js#metricPrivacyLine(spec, metric, name)` over `hasFieldVisibility` and `metricVisibilityWords` |
| The log sheet, History's edit, the workout card, Log the same again | `usePrivateInputLocks`, `rowLocks.js`; `useCheckinFlow.js` and `TrackerFoot.jsx` call `privateInputLocks` with `privatePartSpace()` and `lockedOnce`; the workout card answered again passes its stored rows (`WorkoutForm.jsx`: the row without its part decides), so a private input reads "…which hasn’t loaded yet." as the log sheet's edit does. The sheet's (and History's edit's) one privacy line names a form's own columns after the tracker sentence: `trackerPageLog.js#privacyFor` over `fieldPrivacy.js#hasFieldVisibility`, `fieldVisibility` and `trackerVisibility`, adding `SPACE_COPY.notEncrypted` when a column is private |
| Your tracker's page | `TrackerBody.jsx`: `usePrivatePartsHold`, `metricReadsPrivate` (a private metric's tile waits while the parts may still be read, `trackerPage.js#metricTiles`'s `wait`, and says "Kept in your private space, which isn’t available here." where they can't be, its `unavailable`); the one line under About's Who can see it naming the columns that aren't as visible as the tracker, `trackerPageLog.js#columnPrivacyNote` (a lock and the not-encrypted sentence when one is private) |
| History (`History.jsx`, and `FullHistory` at `…/history`) | `usePrivatePartsHold`, `trackerPage.js#privateHistoryNote`; on the page the line is skipped while a non-broken metric reading a private column draws its tile (`metricReadsPrivate`, `isBrokenMetric`) |
| A board chart and the chart sheet's preview (`WidgetTile.jsx`) | `usePrivatePartsHold`, `dashboard.js#widgetReadsPrivate` (over `fieldVisibility`, `rollupVisibility`, `leadStat`, `goalReadsPrivate`), `PRIVATE_LOCK_WORDS.unavailable` |
| Goals, linked steps and completions | `project.js#goalPartsHold(tracker, entries, partsState)`: `resolveMilestones(…, { partsState })` marks a step `held` ('loading' or 'unavailable', indeterminate, never done; `linkedNote` and `projectSteps.js#stepNote` say which), `projectSteps(…, ctx)` and `projectProgress(…, { partsState })` pass it through; every `{ trackers, entriesByTracker }` ctx a screen builds carries `partsState: usePartsState()` (Tracker, TrackerBody, TrackerFoot, LogSheet, Challenge, HomeToday, Board, Trackers, the settings preview, `useHomeModel`, StepsEditor); `completions.js#completionSnapshot(…, { partsState, prev })` keeps a held goal's or project's last value (GoalWatcher), so reading the parts never celebrates |
| Sharing (`SharingSection.jsx`) and New tracker's When and who (`Steps.jsx#ColumnsFollowNote`) | `trackerForm.js#columnsFollowingTracker` and `columnsFollowWords` ("Calories will be public too.") |
| The Trackers list and a tracker's settings preview | `TrackerListRow.jsx`, `hooks/useTrackerSettingsPreview.js`: `usePrivatePartsHold`, `metricReadsPrivate` (a private metric's line is left out until the parts are read: `boardTiles.js#metricLines`'s `wait`) |
| Someone else's tracker, the public page | `RemoteTracker.jsx`: `viewerRows`, `metricShownToOthers` (`metricTiles`'s `hide`); `trackerPage.js#foreignCopy` strips visibility for Track this too |
| Friends, Activity, profiles and their tiles | `feedItem.js#broadcastItemFields`, `broadcastValue` (your own items); `friendsFeed.js#rowWords` over `fieldOnBroadcast` |
| Posts and OG params | `shareText.js#datasetShareLine` (the summary's form line), `shareBoard.js#chartHeldBack` and `broadcastRows` (boards and charts); `shareLog.js` posts no form figure |
| Challenges | `challenge.js#compatibleTrackers` and `challengeProgressFor` over `challengeCountProblem` (a stopped status), `challengeStoppedWords`, `stripForTemplate` in the template and the clone; `challengeView.js`, `groups.js`, `friendsGroups.js` read no figure from a stopped status |
| Settings → Private spaces, Agent access, exports | `spacesView.js#formsWithPrivateColumns` (the forms Just you lists, with `namesWords`, and a workout whose routes are private, `routes: true`, even with no private column) and `personalWords({ exists, count, columns, routes })` (`hooks/useSpaceSettings.js`; `routes` the workouts whose routes it keeps, so it never reads "Nothing in it yet" while it holds them), `agentInstructions.js` over `privateFieldKeys`, `exportData.js` over `publicValueOf`, `publicRow`, `unjoinRow`; a tracker's Export (`MoreSection.jsx`: `usePartsState` for its project's linked steps, `usePrivatePartsHold` for its own rows, and `usePrivateInputLocks.js#useRouteHold` for a workout's private routes on its imported rows, which holds Export JSON alone: the CSV carries no route) and Your data (`SettingsRows.jsx`: `exportData.js#accountPartsHold` and `accountExportNote` over `usePartsState`) wait while the parts may still be read and say which columns, or which workouts' routes, they leave out where they can't be |

### 4.8 Areas: a folder with a page (P8.4, D-27)

`utils/areas.js` holds every area rule (pure, frozen with `fieldPrivacy.js`,
`trackerMetrics.js`, `units.js` and `figures.js`; `scripts/check-areas.mjs`);
`constants/areaTemplates.js` the templates. The store only routes (§2.6). A
folder with no private member gets what it always had.

| Group | Exports | Notes |
|---|---|---|
| Words | `AREA_WORDS` (`one` Area, `many` Areas, `an` an area, `noun`, `nouns`, `none` In no area, `newArea` New area), `AREA_PRIVATE_WORDS` (the uncounted form: `unavailable` "Its private trackers aren’t available here.", `loading` "Its private trackers haven’t loaded yet."), `areaPrivateWords(count, reason)` (counted, what the screens print: "1 private tracker isn’t available here.", "N private trackers haven’t loaded yet."; '' for none) | the UI's nouns; the record stays `folder` |
| Which folders | `isAreaFolder(folder, { did })`, `areaFolders(folders, { did })`, `areaPath(folderOrUri)` | a public folder (in `did`'s repo when given); never a group's descriptor or any folder in a space; `areaPath` is null for anything else |
| The part | `isFolderPartRow(part, { did })`, `folderPartOf(parts, folder)`, `folderPartUri(partSpace, folder)`, `folderPartFor(folder, members, { now, prior })`, `partsOfGoneFolders(parts, folders, { did })` | a part lives in its folder owner's personal space with the folder's rkey and names its folder; `folderPartFor` is null when no member is private; the sweep is for a whole load only |
| The join | `joinedOrder(folder, part)`, `areaMembers(folder, part, { trackers, challenges, privateRead })`, `areasWith(uri, folders, parts)` | `areaMembers` → `{ members: [{ uri, kind, record, private }], order, missing, unavailable, partUnavailable, hasPart }`; archived trackers stay, every challenge stays |
| Editing | `canJoinArea(tracker, { partSpace })`, `areaCandidates(order, { trackers, challenges, partSpace, query })`, `splitMembers(order, { partSpace })` → `{ folderMembers, partMembers, part: 'put' \| 'delete' \| 'keep', dropped }`, `areaPartGate({ partSpace, held, read })` | never a group-space tracker; a personal-space one only with a `partSpace`; `folderMembers` never holds a space URI |
| The page's words | `areaReading(model)` ("5 trackers and 1 challenge", "No trackers yet", '' when only private trackers are set aside), `privateMembersLine(names, { description })`, `privateUnsavedWords(names, reason)` | the screen adds `SPACE_COPY.notEncrypted` after the lock line |
| Templates | `existingForPreset(preset, trackers)`, `templateDraft(templateOrId, { trackers })` → `[{ presetId, name, substrate, existing, checked, description }]`, `templateSeedItems(draft, { now, system })`, `templateFolderMembers(draft, created)` | a row you already have says "You have Water: it joins the area."; the fields come from `trackerDraft.js#presetFields`, the producer first run and New tracker use |
| First run | `presetIdOfIdea(idea)`, `firstRunAreas(kept)` → `[{ templateId, name, presetIds, ideaIds }]`, `firstRunAreasLine(areas, { kept })` | persona templates only; two of a template's own presets make an area; "They go in two areas: Training and Reading." |

Who reads them: the store (§2.6); `hooks/useArea.js` and `screens/area/`;
`utils/boardGroups.js#folderGroups` (Trackers and the board grouped by
area); `screens/trackers/NewArea.jsx`; `app/nav.js#openArea` over
`areaPath`; `utils/trackerForm.js#folderChoices` over `areaFolders` and
`canJoinArea` with `areaSpaceKind` and `AREA_CHOICE_NOTES` (a tracker's
settings, New tracker), `hooks/useTrackerSettings.js` over `areasWith`;
`utils/firstRun.js#areaWrites` and `screens/onboarding/FirstRun.jsx`.

### 4.9 Workouts: a form's workout mode (P8.5 and P8.7, D-28)

`utils/workout.js` holds the sports and every workout rule (pure; it imports
only `scale.js`, `format.js`, `duration.js`, `figures.js` and `units.js`;
`scripts/check-workouts.mjs`). It is frozen for screens and models with
`units.js`, `figures.js`, `trackerMetrics.js`, `fieldPrivacy.js` and
`areas.js`, and with the templates. A form that isn't a workout gets what it
always had: every function answers null (or its input) for one.

| Group | Exports | Notes |
|---|---|---|
| The vocabulary | `ENTRY_MODES`, `SPORTS`, `SPORT_IDS`, `WORKOUT_FALLBACK`, `isSport`, `getSport`, `countWords(n, sport)` | each sport's `id`, `label` (Run), `name` (Running), `noun`, `plural`, `past` (Ran), `question`, `none`, `figure` (`pace` or `speed`), `paceDistance`, `distanceDisplay`, `cadenceUnit`, `defaultColumns`, `weekly`; `WORKOUT_FALLBACK` (`known: false`) for a sport the app doesn't know; "3 runs", "2 workouts" |
| Which trackers | `isWorkout(t)`, `sportOf(t)`, `storedSportOf(t)` | `t` is a store record, a record value, a draft (`config.entryMode`) or a feed item's holder; any substrate but `dataset` is never one; `sportOf` is null for a tracker that isn't a workout |
| The columns | `WORKOUT_KEYS`, `WORKOUT_FIELDS`, `isWorkoutKey`, `columnsOffered(sport)`, `workoutField(key, sport)`, `workoutColumns(sport, keys?)`, `orderedColumns(t)` | fresh `#field` defs in `serializeFields`' key order (cadence takes the sport's unit; a swim offers none); `orderedColumns` the known ones in `WORKOUT_KEYS` order, then any other |
| Moving time | `isMovingField(t, field)`, `parseMoving(text)`, `movingText(seconds)`, `MAX_MOVING`, `timeUnitSeconds(word)` (seconds in a duration's unit word: "m" is minutes, case, spaces and a trailing "." ignored, null for a blank word or one that isn't a time unit; the one word table, which `trackerMetrics.js#durationUnitSeconds` reads), `movingUnitSeconds(col)` (a moving column's seconds per stored unit: its word's, else 1; what its row, its metrics, its chart and the log sheet read) | the one gate the form's typing and printing take; reads "52", "52.5", "5:30", "05:30", "52:10", "1:02:05", "1h 05m", "52 min", "45s"; refuses nothing, 0, a negative, ":60" and past 99:59:59 |
| Pace and speed | `paceDistanceFor(t, system)`, `paceUnitText(t, system)`, `paceOf(seconds, metres, { sport, system, bare })`, `speedOf(seconds, metres, { system, bare, trim })` | on record numbers; "5:07 /km", "8:14 /mi", "1:52 /100 m", "2:05 /500 m", "24.3 km/h", "15.1 mph" |
| A row | `rowReading(t, row, { system, owner })`, `rowFigure(t, row, opts)`, `workoutBests(t, entries, opts)` | `row` an entry, its value or a `fields` array; `rowFigure` "10.2 km · 52:10 · 5:07 /km", '' for an empty row, null for a tracker that isn't a workout (the caller keeps its own line); only what the row given holds is read, so a broadcast row without a private value prints no pace from it |
| Metrics and the goal | `defaultMetrics(sport)`, `metricsForSport(metrics, from, to)`, `weeklyDistanceGoal(sport, system)` | four metrics in `cleanMetrics` form (`this-weeks-distance`, `pace-this-month` or a ride's `speed-this-month`, `longest-<noun>`, `<plural>-this-week`); `metricsForSport` re-words only untouched defaults, keeping their keys (a default given a target is the owner's and stays as it is); the goal a weekly distance reach stored in metres at scale 3 |

Hooks the core added to the other frozen modules: `units.js`
(`SPORT_DISTANCE_UNITS`, the same table as `distanceDisplay`, which it keeps
rather than import `workout.js`; `measureOf` reads a swim's or a row's
distance in m or yd and trims it, `displayUnit` honours that read with the
owner's pin still first for the owner, `formatMeasure` trims, `formatPace`
takes a `count`), `figures.js#displayNumberText` (trim), `duration.js`
(`clockText`, `parseClock`), `trackerMetrics.js` (a pace per
`paceDistanceFor` in the printer and the targets, `parsePace` reading "/100
m" and "per 500 m", `suggestedLabel`'s workout words: "Longest run", "Runs
this week"), `figureHelpers.js#itemTracker` (carries `entryMode` and `sport`
for a workout's item) and `trackerDraft.js` (`buildFields` writes
`entryMode` and `sport` after `inputMethod`, only for a workout;
`draftFromPreset` puts them in `config` with the preset's metrics).
Templates: `constants/onboardingPresets.js` (`workout-run`, `workout-ride`,
`workout-swim`, `workout-walk`, `workout-hike`, `workout-row`, each with its
sport's default columns and metrics and no goal; `cycling-maintenance`, a
journal named Bike maintenance) and `constants/areaTemplates.js` (`running`
and `cycling`, after the persona templates, `persona: null`).

Who reads them, one line per area:

| Area | Through |
|---|---|
| New tracker and a workout's settings | `trackerForm.js` (`KINDS`' `workout`, `kindOf` by the mode, `pickSport`, `setSport`, `workoutColumnChoices`, `setWorkoutColumn`, `locksFor`'s `entryMode`, `defaultGoal`, `previewModel`, `questionFor`), `goalForm.js`; `screens/create/Steps.jsx#SportGrid`, `OnePage.jsx`, `NewTracker.jsx`; `settings/WorkoutEditor.jsx` (over `FieldsEditor.jsx#ColumnWho`), `DetailsFields.jsx#SportField`, `GoalFields.jsx#startGoal`, `InputFields.jsx#KindConfig`; `hooks/useTrackerSettings.js` (`storedFields`) |
| The page, History, someone else's | `trackerPage.js` (`heroModel`'s workout branch, `figureSpec`, `workoutWeek`, `monthModel`'s heading, `workoutBestRows`, `historyItems` over `rowFigure`, `mainAction`'s "Log a run"), `screens/tracker/WorkoutParts.jsx`, `TrackerBody.jsx`, `TrackerFoot.jsx`, `History.jsx`, `RemoteTracker.jsx` |
| The log sheet, the check-in's card | `dataset.js` (`rowToDraft`, `draftToFields`, `movingError`, `fieldDisplay`), `trackerPageLog.js#logLabel`, `screens/log/LogBodies.jsx#WorkoutBody`, `LogSheet.jsx`; `checkinFlow.js` (`questionFor`, `noLabelFor`, `footHintFor`, `sessionRows`, `cardMeta`, `answerReading`; `isLiftForm` keeps a form of lifts its own words), `screens/checkin/WorkoutForm.jsx`, `CardInput.jsx` |
| Trackers, the board, Home | `trackerPage.js#workoutRowWords` and `boardTiles.js` (`tileModel`'s workout branch), both over `trackerPage.js#workoutWeek`, `homeModel.js`, `kept.js` (`weekSummary`, the ledger's cells) |
| Friends, Activity, profiles | `feedService.enrichEntries` (carries `entryMode` and `sport`), `feedItem.js`, `friendsFeed.js`, `friendsProfile.js` (a profile's tile; Discover's `DISCOVER_KINDS`, A workout after A form, which no longer lists workouts, `matchesKind` by the mode and `kindWords`' "A workout"), over `figureHelpers.js#itemTracker` and `fieldPrivacy.js#broadcastFields`; `hooks/useFriendsDiscover.js`, `screens/friends/Discover.jsx` |
| Posts | `shareText.js#datasetShareLine` (a workout's line from public columns and each row's `broadcastValue`: "Ran 10.2 km in 52:10"); `shareLog.js` posts no workout figure |
| Challenges and copies | `challenge.js#templateFromTracker` (`entryMode` and `sport` after `inputMethod`), `trackerStore#joinChallengeByClone` (the sport's `defaultMetrics`, no `rollups`), `screens/groups/NewChallenge.jsx` ("A workout · km", a count typed in "runs"), `groups.js` (`metricOf` carries a workout's `entryMode` and `sport`, so the rules step reads them; `whatWords`, `standingFor`, `togetherWords`, `winOptions`: a count in the sport's nouns, "Most runs", "Reach 12 runs"; the `movingGoal` branch: a goal on `moving` reads as a time through `challengeUnit`, `fmtFor`, `targetWords`, `whatWords`, `boardNote` and `boardScope`, "Reach 5h", "Most time", "Under 1h a day", "Totals in hours and minutes", "your time") and `challengeEdit.js` (`targetField`'s "runs"; `movingTarget`: a moving-time target typed in hours, step 0.5, stored in whole seconds by `targetToStored`); `trackerGlyph.js#challengeAsTracker` gates the mode and sport as the clone does; `copyTracker` and `trackerPage.js#foreignCopy` keep both |
| Exports, Agent access, MCP | `exportData.js#trackerCsv` ("moving (seconds)"), `agentInstructions.js` (a workout's sport, `moving` in whole seconds), `mcp/src/server.js` and `atproto.js` (`list_trackers` reports a workout's `entryMode` and `sport`, and its moving column as `unit: s`; `log_row`'s whole seconds) |
| The emoji | `trackerGlyph.js#SPORT_EMOJI` (each sport's, seeded into `icon` when the sport is picked: `trackerForm.js#pickSport`; D-37), `draftAsTracker` and `challengeAsTracker` carry `entryMode` and `sport` |

### 4.10 Routes: a workout's line, and Import from a file (P8.6, D-28)

`utils/route.js` is the route model (pure, no DOM; its only import is
`tid.js`, so `api/og.js` can import it at the edge;
`scripts/check-routes.mjs`): the geometry, the stored line, the drawing
and the keys. `utils/routeParse.js` holds the GPX and FIT readers (pure;
its only import is `route.js`; `check-routes`, `check-workout-import`).
Both are frozen with `workout.js`, `fieldPrivacy.js`, `units.js`,
`figures.js` and `trackerMetrics.js`. Only `storedRoute` makes a route a
caller writes: never build one by hand.

| Group | Exports | Notes |
|---|---|---|
| Constants | `ROUTE_TRIM_METRES` (500), `ROUTE_TRIM_MARGIN`, `ROUTE_JITTER_METRES`, `ROUTE_SPIKE_SPEED`, `ROUTE_SPIKE_METRES`, `ROUTE_SPIKE_FACTOR`, `ROUTE_SPIKE_GAP`, `ROUTE_SPIKE_SHARE`, `ROUTE_END_POINTS` (10), `ROUTE_END_SECONDS` (30), `ROUTE_MAX_POINTS` (500), `ROUTE_MAX_CHARS` (7,200), `ROUTE_LEXICON_POINTS` (600), `ROUTE_PRECISION` (5), `OG_ROUTE_MAX_CHARS` (600), `OG_ROUTE_EXTRA_TRIM`, `IMPORT_BACKFILL_MS` (48 h), `IMPORT_ACCEPT`, `SAME_WORKOUT_SECONDS` (60), `SAME_WORKOUT_RATIO` (0.02) | the lexicon's `#route.polyline` maxLength is 7,200: 600 points at 12 characters each |
| Geometry | `positions`, `inTimeOrder(points)` (a file's segments read in time order), `haversine(a, b)`, `pathDistance(points)`, `simplify(points, { maxPoints, tolerance })` (Douglas-Peucker, the tolerance raised until it fits), `trimEnds(points, metres, { jitter })`, `despike(points)` (the bad fixes at either end dropped: a stale position, a fix before the GPS locked), `clearOfEnds(points, ends, metres)` | |
| The stored line | `storedRoute(points, visibility)` → `{ polyline, trimmed: 500 }` (`'public'`: read in time order, a 0,0 point taken as no position, the bad end fixes dropped (`despike`), cut 500 m along the path, then until 500 m as the crow flies from every point of the first and last 10 points and 30 s (`endMarks`), simplified, encoded, then checked again) \| `{ polyline }` (`'private'`, whole) \| null (off, too short, or no length); `encodePolyline`, `decodePolyline`, `isRouteShape`, `isPublicRoute` | |
| Drawing | `routeBounds(points)`, `projectRoute(points, { width, height, pad })` → `{ d, start, end, box, width, height, viewBox }` (equirectangular, cos(mid-latitude), aspect kept, north up); `coarseRoute(polyline, { maxPoints: 80, precision: 4, maxChars: 600 })` (the OG card's, from a stored public line, cut a little further) | |
| Keys and times | `hash32`, `importRkey(sourceId, startedAt)` (a TID: the start's microseconds and a 10-bit clock id from the source's hash, through `tid.js#tidFrom`); `importTimes(summary, { now })` → `{ date, startedAt, endedAt, createdAt (= startedAt), backfill }`; `sameDistance(a, b, ratio)`, `sameWorkout(a, b, { seconds: 60, ratio: 0.02 })` | the same workout always gets the same rkey; imports sort by start |

`utils/routeParse.js` (pure, its only import `route.js`; loaded only by the
import: its worker, the worker's fallback in `services/routeFiles.js`, and
`workoutImport.js` for a file's line):

| Group | Exports | Notes |
|---|---|---|
| Constants | `FIT_EPOCH`, `FILE_PROBLEMS` | |
| Files | `parseGpx(text)` (a tokenizer, not DOMParser: trk, trkseg, trkpt, rte, rtept, ele, time, Garmin's hr and cad, metadata), `parseFit(bytes)` (header and CRC, both endians, compressed timestamps, developer fields skipped; file_id, record, lap, session, activity; a session each a workout), `parseWorkoutFile(input)`, `sportFromFit(code)`, `fileProblemLine(name, code)` ("Couldn’t read morning.fit: it’s damaged or incomplete.") | |
| A workout | `summarise(track, { sport })` → `{ sport, sportNamed, startedAt, endedAt, distance, moving, elevation, hr, hrMax, cadence, cadenceUnit, calories, points }` in base units; `importProblem(summary)` (`'no-start'`, `'no-figures'`) | |
| Keys | `sourceIdOf(parsed, workout)` (FIT: manufacturer, serial number and time created, else the session's start; GPX: the metadata time and the first point's time and place, hashed) | |
| Previews | `previewWorkouts(parsed, { sport, routes })` → `[{ index, summary, sourceId, rkey, problem, route }]`, `route` in the stored shape for the tracker's setting; no point, time series or name in it | `encodeFitForTest` is for check scripts and the harness only, `gpxTokensForTest` (`parseGpx`'s tokenizer's matches) for `check-routes` only |

The route parts of the other frozen cores: `workout.js` (`ROUTE_VISIBILITIES`,
`routesOf`, `cleanRoutes`, `importFields(t, summary)`: a summary's figures as
the tracker's columns store them, only the columns it has on;
`importSportLine` "This is a ride."; `routeLabel(t, { day, distance })`
"Route of the run on Saturday, 10.2 km") and `fieldPrivacy.js`
(`routeVisibility`, `hasPrivateRoutes`, `writesParts`, `splitRow`'s `route`
option and its `entryRoute`, `partRoute` or `routeDropped`, `partFor`'s
`route`, `resplitRow` keeping a part that holds a route, `routeOf`,
`routeIsPrivate`, `broadcastRoute`, `viewerRoute`, `refusesEntryRoute`,
`routeHold`, `ROUTE_HOLD_WORDS`; the broadcast readers drop a route unless
it is public and trimmed).

The import's own model is `utils/workoutImport.js` (pure;
`scripts/check-workout-import.mjs`): `importCandidates(tracker, files, {
held, rows, trackersByUri, now })` → `{ found, problems }` (each found
workout, newest first: its day, its row's line, its one note: "Already in
Cycling.", the sport's line, "Already here." (its key, the same workout
from another source, or a row logged by hand that day within 2 %), or
"Also in pauses.gpx." (the same workout listed above it from another
file), and whether it starts checked),
`importRows(tracker, picked)` (the store's input, the route as the
tracker's routes say now), `importPrivacyNote` and `importPrivacyLine` (the
sheet's one sentence by `routeWriteState`), and the words (`importTitle`,
`foundWords`, `commitWords`, `readingWords`, `importedWords`,
`chooseWords`, `IMPORT_DESCRIPTION`, `IMPORT_WAITING_WORDS`,
`IMPORT_NOTHING_WORDS`, `workoutProblemLine`; a row's day is
`trackerPage.js#dayWords`, History's). The files
are read by `services/routeFiles.js#readWorkoutFiles(files, { sport,
routes, onFile })` (which a file is by its bytes, else its extension) in a
module Web Worker, `services/routeParse.worker.js` over the pure readers
in `utils/routeParse.js` (only previews come back; where there is no
Worker the same pure parser runs on the page, yielding between files, and
a file over `MAIN_THREAD_MAX_BYTES`, 6 MB of GPX or 1 MB of FIT, is
refused with a line naming it rather than freezing the page). The settings' words are `trackerForm.js`
(`ROUTE_CHOICES`, `routeTrimWords`, `routePublicWords`,
`ROUTE_PRIVATE_WORDS`, `ROUTES_UNAVAILABLE_NOTE`, `ROUTES_MOVED_NOTES`,
`routeChoice`, `setRoutes`, `routesMovedNote`).

Who reads them, one line per area:

| Area | Through |
|---|---|
| A workout's settings | `trackerForm.js#routeChoice`, `setRoutes`, `routesMovedNote`; `settings/WorkoutEditor.jsx` (in settings only), `WhoFields.jsx#RoutesChoice`; `hooks/useTrackerSettings.js` (`storedRoutes`, `routedCount`; a Save making routes private makes the personal space first) |
| The page, History, the board tile | `trackerPage.js#latestRoute`, `historyItems`' `route` (`{ polyline, label, private }`), `boardTiles.js#tileModel`'s `chart.route`; `TrackerBody.jsx#RouteHead` (`hooks/usePrivateInputLocks.js#useRouteHold`), `History.jsx` (no thumbnails in the inspector), `trackers/BoardTile.jsx` (the tile's kind stays `session`); all through `screens/shared/RouteFigure.jsx` (a fixed viewBox per size: sm 64×48, md 160×100, lg 320×180) over `ui/charts/RouteLine` (the start a ring, the end a dot, a whole loop's dot inside its ring; the ring's hole is `--route-hole` where a frame isn't the page). A workout's imported rows read "Imported" in History. `RouteHead` draws a Skeleton only while the hold is `'loading'` and the tracker has an imported row, nothing when `'unavailable'`, and never in the inspector. `RemoteTracker.jsx` draws no route |
| Import from a file | `app/overlays.js#openImportSheet`, `screens/tracker/workout/ImportSheet.jsx`, `hooks/useWorkoutImport.js` (`readWorkoutFiles`, `importCandidates`, `importRows`, `heldEntryRkeys`, `useRouteWriteState`, `importWorkouts`) |
| Friends, Activity | `feedService.enrichEntries` (an item's `route`, the polyline, from the entry's `record` through `broadcastRoute`), `feedItem.js` (the same for your own items), `friendsFeed.js#cardRoute`; `FriendCard.jsx` (FeedCard's `media`) |
| The check-in summary and its post | `CheckinDone.jsx` (an answer's route, `routeOf`; the post's from `broadcastRoute`), `shareText.js#checkinSummaryPayload` (`route` and `color` only when exactly one shown answer has a public route), `og.js#ogRouteParam` (`coarseRoute`), `api/og.js`, `api/share.js` |
| Exports, MCP | `exportData.js` (Your data's JSON: the entries' public routes, the parts' private ones; `accountPartsHold` waits for "Cycling’s routes"; a CSV is unchanged), `mcp/src/atproto.js` (`get_entries`' `route`, a public one's polyline as stored) |
| The AppView | `sql/026_routes.sql` (a nullable `route` text column on `trackerapp_entry_records`, the polyline only), `jetstream-consumer/src/collections.js` (`route: record?.route?.polyline` when it is a string, else null) |

### 4.11 Books and films: another app's records (P10, D-31)

`utils/library.js` (pure; its only import `connection.js`; `check-library`)
holds every rule: which trackers are Books or Films (`libraryOf`,
`libraryConnection`: Books counts `buzz.bookhive.book` with
`status = …#finished` on `finishedAt`, Films counts `social.popfeed.feed.log`
movies on `experiencedOn`), the shelf (`bookShelf`, `bookRow`,
`readingLine`, `readingProgress`), the diary and watchlist (`filmDiary`,
`filmWatchlist`), stars (`cleanStars`, `starWords`: 1 to 10, half stars),
the sheets' drafts and what stops a save (`bookForm`, `setBookStatus`,
`setBookMeasure` and `BOOK_MEASURES`, a place by percent or by page,
P10.4; `bookProblem`, `filmForm`, `filmProblem`), the books in progress
for a goal's head (`readingShare`, `booksUnderWay`, `underWayWords`), the
records written
(`bookRecord`; `planFilmSave`, `planFilmDelete`, `planUnwatchlist`,
`listRecord`), finding before creating (`findBook`, `sameWork`,
`watchlistItemFor`, `watchedItemFor`, `reviewFor`, `systemList`), what
a search hit already kept says (`onShelfWords`), and the
page's and rows' words (`libraryHero`, `libraryRowWords`, `libraryTile`,
`libraryApp`, `libraryOfflineWords`, `LIBRARY_WORDS`). `connection.js#recordLocalDate` reads a bare
`YYYY-MM-DD` (Popfeed's `experiencedOn`) as that local day.

| Area | Through |
|---|---|
| New tracker | `trackerForm.js#KINDS` (Books, Films after A game), `pickLibrary`, `logsItself`, `createBlocker` (never a space), `kindOf` (a connection set up by hand under From another app stays that kind while it is a draft: `connection.byHand`, never saved), `madeWords` (the toast); `screens/create/Steps.jsx`, `library/LibraryDraftFields.jsx`; `useCreateTracker.js` (no spaces, no check-ins) |
| The page | `trackerPage.js#heroModel` (`libraryHero` with no goal; `ctx.underWay`, the books in progress, from `libraryStore.js#useBooksUnderWay` in `Tracker.jsx`, and in `TrackerBody.jsx` for the inspector's figure with `load: false`: P10.4), `mainAction` (`library`); `TrackerBody.jsx` (`LibraryParts`, About's Kept in), `TrackerFoot.jsx` |
| Trackers, Home, the board | `boardTiles.js#rowReading`, `tileModel` (`libraryRowWords`, `libraryTile`), `homeModel.js#rowReading`, `trackerSubtitle` (never "automatic"), `oneTap.js` (`library`), `useOneTap.js`, `TrackerListRow.jsx`; settings' preview through the same (`trackerForm.js#previewModel` for a draft) |
| The log sheet, a challenge | `trackerPageLog.js#refusalFor` and `pickerItselfWords` (added on its page); `Challenge.jsx`’s foot opens the library’s sheet |
| Settings | `TrackerSettings.jsx` (`LibrarySection` for From another app; no Check-ins), `settings/InputFields.jsx` (no lock note), `DetailsFields.jsx` (no prompt) |

**Coffee** (D-82, P56) is the third, over Arabica's six collections
(`library.js#ARABICA`): its tracker counts every `social.arabica.alpha.brew` on
its `createdAt`. Whatever reads Books and Films by the year asks
`library.js#yearlyLibraryOf` ('books', 'films' or null); Coffee's head, row and
tile are an ordinary count's. What a brew, a bag and the gear are is two pure
modules (`check-coffee`), which the app's first file never holds:

| Module | What it has |
|---|---|
| `utils/coffee.js` | the page's: `coffeeBook(records)` (each kind by its address, the brews newest first, `uses` and `lastWith` for a bag, a brewer and a grinder), `brewRows`, `beanRows` (`{ open, finished }`), `gearRows`, `BREWER_KINDS`, `kindOfBrewer` (a brewer's type as Arabica reads it), and the words (`brewedWords`, `roastedWords`, `brewTimeWords`) |
| `utils/coffeeEdit.js` | the sheets': the drafts (`newBrewForm`, `brewForm`, `beanForm`, `gearForm`), picking (`pickBean`, `pickBrewer`, `pickRecipe`, never over what was typed), which fields a way of brewing has (`brewLayout`, `brewFields`), what stops a save (`brewProblem`, `beanProblem`, `gearProblem`), and the writes, each a list of ops for `saveLibrary` (`planBrewSave`, `planBeanSave`, `planGearSave`, `planRemove`) |

Arabica's figures: coffee and water in whole grams, an espresso's yield and a
recipe's two amounts in tenths, pressure in tenths of a bar, a temperature in
tenths of a degree with anything over 100 read as Fahrenheit, stars 1 to 10, a
time in whole seconds. The sheets are `BrewSheet.jsx`, `BeanSheet.jsx` and
`GearSheet.jsx` over `CoffeeFields.jsx#useCoffeeSheet`, which asks for the
account's permission before it draws an empty form.

---

### 4.12 Trends and Insights: what the charts draw (P26, D-51)

Three pure modules (`scripts/check-insights.mjs`), all derived, nothing
stored. They import the frozen utils and never change them.

`utils/trend.js`, one tracker over time:

| Job | Through |
|---|---|
| What a trend counts | `trendBasis(tracker, { viewer })` → `{ mode: 'sum' \| 'mean', … }` or null (a project); `viewer: true` is someone else's view, which never reads a private column (the rows are counted instead); `trendReadsPrivate(tracker, basis)` says the owner's basis needs the private parts |
| A day's figure | `dayTotals(tracker, entries, basis)` (a Map by local day of `{ total, n, note }`; `auto` and `backfill` rows count, a skip never), `dayValue`, `firstDayOf`, `windowOf(days, from, to, basis)` |
| Its words | `trendFigure(tracker, basis)` → `{ text, parts, axis, unit }` over `figures.js` (the viewer's units, a duration as a time); `changeWords(basis, fig, now, before)` ("10.7 km less", "0.4 lower", "About the same") |
| The ranges | `TREND_RANGES` (4 weeks by day, 3 months by week, 1 year and All by month), `trendRanges(firstDay, now)` (each only once it shows more than the one before), `defaultRange(ranges, basis)`, `TREND_MIN_DAYS` (2) |
| The chart | `trendModel(tracker, entries, { range, now, viewer, basis })` → `{ ready, ranges, range, kind: 'bars' \| 'line', buckets, axis, xTicks, guide, stats, pick, readout(i), valueText(i), label }`; `niceTicks`, `timeTicks`, `tickDuration`; `goalLineFor(tracker, basis, bucket)` (a goal only where its period is the bucket) |
| The weekdays | `weekdayModel(tracker, entries, { range, … })` → `{ days: [{ value, text, lead }], line, label }`, or null under four days |
| The month | `monthShades(tracker, entries, monthKey, { viewer, basis })` → `{ steps, shades[], texts[], legend }`, or null where every day holds the same (a yes or no) |
| Kept on a board | `trendChartDraft(model, basis)`: the draft `dashboard.js#draftFields` takes (a bar or a line, the range's days, the aggregation) |

`utils/insights.js`, everything at once:

| Job | Through |
|---|---|
| The period | `INSIGHT_PERIODS`, `insightPeriod(kind, at, now)` → `{ kind, key, from, to, days, current, label, said, prev: { from, to, label, by, than, nothing }, newWord }` (a period under way is held against the one before up to the same day), `shiftPeriod(period, delta, now)` |
| The scope | `insightTrackers(trackers)` (live, not a project), `insightScopes({ trackers, areas, checkins, isPrivate })` → Everything, each area and check-in holding one, Just you; `scopedTrackers(trackers, scope, query)` |
| The three figures | `daysLoggedTile(trackers, entriesByTracker, period, now)`; `goalsTile(trackers, entriesByTracker, { now, waits })` over `goalStanding` (`deriveGoalStatus` and `goalPace.js`); `checkinsTile(config, records, period, { deviceFor, now })` over `checkin.js` |
| What changed | `whatChanged(trackers, entriesByTracker, period, { basisOf, waits })` → rows `{ uri, name, figure, change, label, now[], before[], max, waiting }`, the biggest change first |
| Your week | `weekGrid(trackers, entriesByTracker, { now, weeks, basisOf, waits })` → `{ rows: [{ cells: [{ step, share, text }] }], since, sentence, label }`; `WEEK_GRID_WEEKS` (12), `WEEK_GRID_MIN_DAYS` (21: no fullest day from less, and none where no row shades the two days differently) |
| The foot | `insightsFootLine({ anyPrivate })`; `nameList(names)` |

`utils/challengeLines.js`, a challenge's people over its window:

| Job | Through |
|---|---|
| What is drawn | `linesMeasure(v, { space })` → `'total'`, `'run'`, `'periods'` (won on days, D-67) or null (an average, a limit, a range, a project) |
| A member's days | `memberDays(v, tracker, entries, measure)` (yours, on device), `indexDays(v, rows)` (the index's rows), `linesMembers(ranked, { max, of })` (`of`: the whole board, where only its top was read), `LINES_MAX` (8) |
| The chart | `challengeLines(v, members, { now, measure })` → `{ ready, slots, count, lines, axis, axisWords, xTicks, guide, legend, readout(i), valueText(i), label }` (`count`: the days so far, so a challenge under way stops part of the way across) |
| Against the pace | `paceStandings(v, members, { now, measure })` → a Map of id to words, by `goalPace.js#paceAlong` held where the pace stood when today began (the head's rule, `challengeView.js#paceLine`); into `groups.js#boardRows(…, { notes })` |
| Won on weeks or months | `periodGrid(v, members, { now, max = 8 })` → `{ rows, heads, names, corner, label, sentence, missing }`, null for anything else (`challengeLines` is then not `ready`) |
| A group's week | `togetherModel(v, members, { now, measure })` → `{ total, since, rows, sentence, label }` (`total` '' where days are what wins; `rows` [] once it is over) |

`utils/challengeStreaks.js`, a challenge won on days (D-67; `sql/039` has the
same rules, held together by `scripts/check-challenge-board.mjs`):

| Job | Through |
|---|---|
| How it is scored | `streakRule(v)` → `{ by: 'run' \| 'periods', freq, need }`, null for one that isn't; `streakWords(v)` |
| What someone has | `doneDays(v, entries)` → a Set of days (a No is none), `streakStatus(v, days, now)` in `deriveGoalStatus`'s shape with `streak` (`value`, `going`, `now`, `total`); through `challenge.js#challengeProgressFor`, so your own figure, a group's board and the head agree |
| Over time | `runningFigures(v, days, list)`, `periodColumns(v, { now, max })`, `daysWithin`, `periodsIn(v)` (0: its dates are too short) |
| Its words | `groups.js#streakFigure`, `streakReading`, `streakNote`, `periodRule`, `boardFormat` |

### 4.13 Feedback: the board's model (P35, D-61)

`utils/feedback.js` (pure; it imports `constants/feedback.js` alone;
`scripts/check-feedback.mjs`), the only place a feedback record is built
(rule 25) and where every word of the screens is.

| Job | Through |
|---|---|
| The records | `spaceRecord`, `discussionRecord(draft, { space, kinds })`, `editedDiscussion(held, draft)` (keeps the first date, the pictures and any tag that isn't a kind), `replyRecord`, `voteRecord`, `statusRecord`, `memberRecord`, `markRecord('pin' \| 'hide')`, `lockRecord`; each names what it is about by address and version |
| The statuses | `FEEDBACK_STATES` (the lexicon's nine: `value`, `label`, `said`, `resolved`), `stateLabel`, `isResolved`, `DEFAULT_STATE` |
| Who moderates, and what they decided | `moderatorsOf(ownerDid, members, spaceUri)`, `memberRows`, `roleOf`; `moderationOf(raw, { spaceUri, moderators })` → `{ status, pins, hides, locks }` keyed by subject, only moderators' records counted, the newest status by its own date; `lockedAtOf`, `markChoice` (`add`, `remove`, `theirs`) |
| The board | `feedbackItems({ space, indexed, own, me, counts, overlay, voted, moderation })` (each once, your own from your own repo), `boardView(items, { tab, kind, show, isModerator })`, `BOARD_TABS`, `kindOptions`, `showOptions`, `heldChoice`, `canSee`, `shownCounts`, `COUNT_GRACE_MS` |
| A thread | `threadView({ subjectUri, indexed, own, me, moderation, moderators, isModerator })`: oldest first, nothing written after replies closed, a hidden reply only for its author and the moderators |
| The store's entry as the screens read it | `boardOf(entry, { me, ownerDid })`, `threadOf(entry, board, uri, { me })` |
| The form | `draftProblem`, `sendWords`, `replyProblem`, `noteProblem`, `tooLong` (the lexicon's characters and bytes), `draftOf` |
| The words | `FEEDBACK_COPY`, `voteWords`, `replyWords`, `voteLabel`, `authorWords`, `statusWords`, `writeWords` |

### 4.14 Updates: the records and the text (P42, D-68)

`utils/news.js`, `utils/newsEdit.js` and `utils/markdown.js` (pure;
`scripts/check-news.mjs`).

| Job | Through |
|---|---|
| Which records are updates | `news.js#updateOf(record, { now })`: of this publication, with a title and a date that has come; `updatesOf` (each once, newest first); `newsUri`, `newsRkey`, `newsItemPath` |
| The records | `newsEdit.js#publicationRecord(held, { icon })`, `documentRecord(draft, { rkey, now, cover })`, `editedDocument(held, draft, { rkey, now, cover })` (over the host's record: what this app doesn't show stays) |
| The form | `blankDraft`, `cleanDraft`, `draftOfUpdate`, `sameDraft`, `draftProblem`, `publishWords`; limits in `constants/news.js#NEWS_LIMITS` |
| The words | `NEWS_COPY`, `excerpt`, `newsDay`, `bylineWords`, `writeWords` |
| The text | `markdown.js#markdownBlocks(source)` → blocks as data, `inlineOf`, `markdownText` (the plain words, a record's `textContent`), `safeHref` (http, https and mailto alone; `Markdown.jsx` opens the app's own address in the app) |

### 4.15 Community challenges: which are one, and the page's words (P55, D-81)

`utils/community.js` (in the app's first file, through Notifications) and
`utils/communityView.js` (with the screens alone); pure, `scripts/check-community.mjs`.

| Job | Through |
|---|---|
| Which are one | `community.js#isCommunity(challenge)`: in the app's own account, public, named, and with nobody invited; `isCommunityUri(uri)` by its address alone; `communityOf(records)` (each once, newest made first); `isOver(value, now)` |
| Notifications | `communityRows(challenges, { since, me, now })` |
| The page | `communityView.js#communitySections(challenges, now)` → `{ now, soon, ended }`; `emptyWords({ ended, host, signedOut })` |
| A card | `cardWords(value, now)` (`when`, `name`, `rule`, `about`), `cardPeople(count, friend)` |
| The words | `COMMUNITY_COPY`, New challenge's in the app's account included (`make`) |
| What is offered | `friendsGroups.js#joinableCommunity(list, joined, now)` (Groups and challenges, the strip), `featuredFromCommunity` (Friends' card) |

## 5. Bootstrap, global effects, routes

### 5.1 Boot order

| Step | Where | What |
|---|---|---|
| 1 | `index.html` | `<html data-app="booting">`; the two `theme-color` metas (light and dark page colours, as `rgb()`); the favicon and apple-touch icon; the iOS metas (`black-translucent`, `viewport-fit=cover`); the title, description and `apple-mobile-web-app-title`, filled from `constants/app.js` by `vite.config.js`'s `appWords` plugin; the update check's script, which asks for a new build before anything else (a copy of `utils/updateGate.js#UPDATE_CHECK_SCRIPT`, §5.5); the pre-paint script (a copy of `app/theme.js#PREPAINT_SCRIPT`, checked by `check-tokens.mjs`), which reads `ui-theme`, resolves System through `prefers-color-scheme` and sets `data-theme`, `color-scheme` and both metas before first paint; `app/earlyReads.js`'s script, which begins a public page's first reads for a visitor (§5.7). The type is self-hosted (`ui/fonts.css`) |
| 2 | `main.jsx` | `captureRefFromUrl()` first (before the router and before OAuth strips params) |
| 3 | `main.jsx` | `initTheme()` (the System listener), `initMobileAutofocusGuard()`, `versionService.init()`, `startUpdateGate()` (§5.5) |
| 4 | `main.jsx` | `createBrowserRouter(routes)` over `app/routes.jsx`, under StrictMode: every `init*` stays idempotent (StrictMode double effects) |
| 5 | `app/AppRoot.jsx` | the app-wide effects (§5.3), then the gate (§5.2) |

Import-time side effects: `trackerStore` subscribes to `spaceStore` and
reloads when the set of spaces changes (while a resync is out, its own load
reads them, and runs again only when it had looked at the old set already, or
failed);
`syncStore` seeds `online` from
`navigator.onLine` and listens to the browser's `online` and `offline` events
itself, signed in or out (§5.7).

### 5.2 The gate

`app/gate.js#gatePhase({ auth, store, sync, onboardingOpen, deletion })`
(`deletion`: `{ note, clearing, flag }` from `state/deletionStore.js`), written
on `<html data-app>` by `app/AppRoot.jsx` (the preview harness waits on it):

- **booting**: the session is resolving; or signed in with the first load
  still in flight (no snapshot); or signed in, online, with a snapshot that
  looks like first run and no load back yet this session
  (`awaitingFirstLoad`, so Home doesn't paint and then get pulled into first
  run). The hold ends when any load comes back (`settledAt`), or at once
  offline or with the backend unreachable (`auth.offline`). Offline with no
  snapshot it says why nothing loads. `gate.js#bootChrome` says what chrome
  the loading screen sits in. `'shell'`, all of it: while the session
  resolves for a device that had one (`hadSession()`), and signed in once
  the store holds a preferences record with `onboardedAt` (the load
  publishes that record the moment its one read lands, before the rest,
  while there is no snapshot; `onboardedAt` means first run never opens).
  `'side'`, the sidebar from 1000px and no tab bar (`<Shell booting
  tabs={false}>`): signed in before that, or while the session of a sign-in
  that has just come back is checked (`signingIn()`), so no tabs show before
  first run and the page still doesn't move on desktop when the app lands.
  `'bare'`: nobody known, or offline. The render between the session's
  answer and `useBoot` starting the store keeps what the wait drew. The
  loading screen itself is the page's
  own shape (`app/BootPlaces.jsx`, spec §10.5). AppRoot also holds booting
  while the launch update gate does (`utils/updateGate.js`, §5.5), whatever
  `gatePhase` says, and a moment past it while the boot screen the gate held
  gives way to the app (`app/useBootReveal.js` over `gate.js#drawnPhase`,
  §5.5): the phase drawn, and on `<html data-app>`, stays booting until the
  app is.
- **deleted**: this device has the done note of a deletion
  (`tracker-deleted`): Done, whoever is signed in, until it is pressed away
  (D-32).
- **deleting**: the account in use has a deletion begun, or any account's
  copies on this device couldn't be cleared at launch:
  `screens/settings/DeletingAccount.jsx`, in FocusLayout, on every address but
  the legal pages. In both, `useBoot` starts no store and the account's
  effects aren't mounted.
- **terms**: signed in, and the session check this launch waited for said the
  account has yet to accept this version of the terms (`utils/terms.js#termsDue`
  over `auth.termsAccepted`; D-40): `screens/terms/AcceptTerms.jsx`, in
  FocusLayout, on every address but the legal pages, which open in
  PublicLayout with no way in and lead back. Before the store's load is
  waited for and before first run; the store loads behind it. Unknown is
  never due.
- **signed-out**: nobody is signed in; `gate.js#signedOutView(pathname)` says
  what the address draws: `'landing'` at `/`, `'create-account'` at
  `/create-account`, `'public'` for a public page (`nav.js#publicPageOf`,
  §5.6), which the gate draws as `<Outlet/>` so the route itself renders
  (its params, `RecordRoute` and the screen's error boundary as signed in)
  and `Shell` frames it in `PublicLayout` (§5.7), and `'sign-in'` at
  `/sign-in` and every other address (it returns to the address). The phase
  stays `signed-out` for all four.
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
inside FocusLayout) once the session has resolved, or `hadSession()`, or
`signingIn()`, `'neutral'` (the splash) before that, `null` offline or for any other
address. First run's lazy fallback is `<Lazy bootShape="first-run">`
(spec §10.5).

The splash (spec §10.5 "Loading", §3.5) is BootScreen's `'neutral'`: the
gate's boot with nobody known (`bootChrome` `'bare'`, online), a flow's
address before anyone is known, and the lazy fallback of the landing, the
sign-in, Create an account, the terms step and a deletion's page. It is one
node outside React's root (`ui/splash.js#splashHtml`, the mark from
`brandMark.js` with its motion's hooks; `ui/splash.css`), written into
`index.html` by `vite.config.js#bootSplash` and switched by
`html[data-splash]` (`'on'`, or `'carried'`). `app/splash.js` is the switch:
`holdSplash()` (BootScreen's `SplashBoot` holds it in a layout effect; a
release and a hold in one commit leave it running), `setSplashWords()`
("Updating the app" while `isUpdateAnnounced()`), `endPrepaint()` (AppRoot's
first layout effect, and the root's error page) and `splashShowing()`.
`SPLASH_PREPAINT_SCRIPT`, copied into `index.html`, shows it before the
app's code unless this device holds the session hint
(`tracker-had-session`) or the address carries `signin=`, and as `'carried'`
(settled, saying the update's words) when the update gate's reload mark
(`tracker-update-reveal`) has its words up; it only reads both. Nothing new
is stored. `app/useBootReveal.js` asks `splashShowing()` once, as the gate
first leaves `booting`: when it is on the page and past its fade in, the
boot screen is held for the reveal below, as for an update, until
`sealUpdateGate()` (which now always tells its subscribers; `isUpdateSealed`).

### 5.3 App-wide effects

`app/AppRoot.jsx` mounts these above the gate, so they run on every page,
signed out and during first run included; homes follow `architecture.md`
(`src/app/effects/`, one file each).

| Effect | Does |
|---|---|
| `app/effects/RouterBridge.jsx` | registers `navigate` and `location` in `state/router.js` for non-component code |
| `ScrollRestoration`, `app/useRouteFocus.js` | scroll: top on a push, restored on Back. Focus (`useRouteFocus`, in Shell, FocusLayout, PublicLayout, the sign-in frame and the landing): after a route change focus moves to the new screen's `<main id="main">` unless the screen put it inside itself; Back to a page puts it on the control that opened the page you are leaving, else on `<main>`; the first page of a visit is left alone (the skip link) |
| `app/effects/PreferencesSync.jsx` | applies `preferences` to the page, skipping repeats: theme (`app/theme.js#setTheme`), haptics (`setHapticsEnabled`). Not units: the store sets the units viewer itself, before its listeners run (§2.16) |
| `app/effects/Toaster.jsx` + `ui/Toast` | `role="status" aria-live="polite"` in a region named "Messages", a close button and, on a touch screen, a swipe that takes it away (`useSwipeAway` over `utils/toastSwipe.js`: sideways or toward its edge, 48px or a flick, else it settles back; a drag from 8px, or from 16px where the touch went down on the action or the close button, so a press that shifts is still a press; never one that stands for a state), one action button (it runs, then the toast goes), error tone with an icon and words; a toast that goes with focus in it puts focus on `<main>` (an open sheet keeps it). Its timer waits while focus or the pointer is in it (`toastStore.holdToast`); one with an action lives at least 8s (`ACTION_TTL`). Above the tab bar on a phone (above a page's own foot, `--tabbar-h`, and a sticky Save), bottom right on desktop, in the band right of a column marked `data-column="main"` (`--toast-band`, at least 280px); at the top while a sheet is open on a phone; on the check-in's page, under its bar on a phone and top right beside its column on desktop. A toast pushed with `{ dismissible: false }` (`effects/useStateToast.js`: `SignInPrompt`, `LoadErrorPrompt`) has no close button and stays; while one is up the Toaster publishes their height plus the region's gap on `<html>` as `--toast-hold`, which moves the check-in's page (its sync line, then the card) down on a phone, and elsewhere `--toast-room` (from the window's bottom edge to its top, and a 16px gap; on desktop only while it reaches over the main column), which the shell's and FocusLayout's end and scroll padding take and a phone foot grows by (`--toast-foot-room`); a control focused under it is scrolled clear (`app/useFocusClear.js`) (spec §10.5) |
| `app/OverlayHost.jsx` | draws the app-wide overlays (`app/overlays.js` kinds `compose`, `log`, `report`, `import`, a workout's Import from a file, P8.6: `openImportSheet(trackerUri)`, `screens/tracker/workout/ImportSheet.jsx`, and `accounts`, P9.1: `openAccounts(intent?)`, `screens/accounts/AccountsSheet.jsx`, and `leave`, §2.1: `screens/accounts/LeaveSheet.jsx`) and registers the composer hand-off and `leave`'s question with `state/uiStore.js`; a held one (asked for during a check-in, or over another overlay) opens at the first moment nothing holds it. An error boundary (`OverlayBoundary`) closes a sheet that fails to load (its chunk not cached, offline) or throws while drawing, with a toast ("That needs a connection the first time. Try again when you're back online." offline, else "Couldn't open that. Try again."), rather than taking the screen under it to the route's error page. Signed out (`useSignedOut`) all five kinds need an account (`NEEDS_ACCOUNT`, from `overlays.js#OVERLAY_NEEDS_ACCOUNT`): one asked for is never drawn and is closed at once (held ones are released first, then closed), so it holds nothing else back |
| `app/effects/LevelWatcher.jsx` | waits 1500 ms for the level to settle, then does what `utils/levelClaim.js#claimStep` says, only after a complete load (`loadedAt`): a rise toasts `Level N · Title` with See it (Achievements), and the first level ever read is taken without a word. Two marks of the level said: the public record's (`markLevelClaimed`), never higher than the level other people see, and this device's (`markLevelSaid`, the snapshot's `levelSaid`), yours whole. Held during the check-in's cards |
| `app/effects/GoalWatcher.jsx` | celebrates goal met, project 100%, toggle streak milestones and a goal's checkpoint first reached (D-30 §11: "Halfway reached · Books"), only on a real false-to-true change (first observation is silent; a goal edited since the snapshot before, `goalSignature`, takes where it stands as its baseline, so a lower target or Start again's Undo celebrates nothing; what a load brings in is the baseline too, `completions.js#rebaseOnLoad` on each new `settledAt`, so a goal met on another device or in another app is never said here, while one made behind a hold before the load still is); the pure diff is `utils/completions.js` (`checkpointKey`, the `checkpoint` event); waits while celebrations are held. It also writes down what was reached (`utils/reached.js#reachedChanges` over the same snapshots, `trackerStore.recordReached`; D-46), held or not, at the first look after it happened |
| `app/effects/ReconcileTimerWatcher.jsx` | one toast per conflict key `trackerUri::startedAt` ("A timer was stopped on two devices", 8 s), action Resolve opens the tracker's page with `state.focus = 'reconcile'` (the "Stopped on two devices" card); held back while that page is open, which shows the card itself |
| `app/effects/Celebration.jsx` | `haptic('celebrate')` and a success toast (4 s), no overlay; a retracted completion takes its toast down |
| `app/effects/SignInPrompt.jsx` | a toast that stays while `needsSignIn` |
| `app/effects/LoadErrorPrompt.jsx` | a failed first load with nothing on the device: a toast that stays, with Try again (`refresh()`). It stands aside while a screen draws its own "didn't load" card (`state/loadErrorStore.js#useLoadErrorCard(shown)`), and that card is announced (`Empty live`). Cards built on `hooks/useLoadRetry` (Home, the check-in, its summary, the check-ins list and setup, the log sheet's picker, You's and Achievements' level card, Blocked accounts, Settings' Your data and Agent access) and `screens/shared/MissingRecord#TryAgainButton` show Try again busy while the store's `retrying` |
| `app/effects/useBoot.js` | the init calls (§5.2); notifications again on foreground, at most once a minute |
| `useForegroundResync()` | §1.3 |
| `hooks/useReminders.js#useAppReminders()` | keeps check-in reminders in step on every page and routes a pressed one in the app (P6.3) |
| `app/keyboard.js#installKeyboard` | the keyboard shortcuts (spec §8). A single key is switchable off on this device (`checkinDevice.setKeyboardShortcuts`, D-17), stops in a text field and under an open sheet; a chord (`'Mod+k'`: ⌘ on Apple's, Ctrl elsewhere, `chordName(e)`) fires from a text field and with the setting off, never over a sheet or while an IME composes; a binding that is a map is a sequence (`g: { h, t, … }`, the next key within `SEQUENCE_MS`, any other key going on as itself). Screens and layouts register their own keys (`useShortcuts`): `Mod+k`, `/`, `N`, `L`, `?` and `G` then a letter (`nav.js#goBindings`) are the app shell's, so signed out, in `PublicLayout`, and in a flow no key opens anything that writes; your own tracker's page adds `L`, `E` and `H` (`commands.js#trackerBindings`). The list every one is declared in is `utils/shortcuts.js` (rule 20) |
| `hooks/useAppUpdater({ firstRun, busy })` | `setBusy` while auth initialises, on a flow path, in first run or while an overlay holds a draft; `applyPendingReload()` on a path change (§5.5) |

Drawn by the shell rather than mounted at the root:

| Piece | Does |
|---|---|
| `app/RunningClock.jsx` (in Shell) | the running-clock strip: elapsed ticking, the category, Stop (`stopClockWithToast`), the name opens the tracker; a space clock says "Only on this device". It publishes its measured height on `<html>` while it shows (`--clock-h` at the bottom, which the page's end padding, the shell's scroll padding, toasts and sticky Saves add; `--sticky-top` when sticky on desktop), and scrolls a control that takes keyboard focus behind it clear (`useFocusClear`, below). Not drawn signed out (`PublicLayout` has none) |
| `app/useFocusClear.js` (`useFocusClear(boxes, on)`, `inFixed(el)`; in RunningClock and the Toaster) | while `on`, a control that takes keyboard focus (`:focus-visible`) under one of `boxes()` (the clock strip; the toasts that stay) is scrolled clear of it with a 24px gap, whatever scroll padding its page set (WCAG 2.4.11). A box in the top half of the window leaves the control below it, one in the bottom half above it; a control inside something fixed or sticky (the tab bar, a sticky foot, a sheet) is left alone (`inFixed`) |
| `app/SyncStatus.jsx` over `app/syncWords.js` | "Offline" / "Offline · 3 changes to sync", "Can’t reach the server" (`useAuth().offline`; with the same count), "Syncing" / "Syncing 3 changes", "3 changes to sync", nothing when synced; under the account in the sidebar; on a phone its own line under a tab page's title (in the back row on a sub-page), and under a flow's bar at both sizes. Those in-page placements draw offline and unreachable at once and the online words only once `waited`, so a write that lands never moves the page (spec §10.5). Signed out it draws nothing, wherever a screen places it: its words are about your changes |
| the notifications badge | `unreadCount` on the You tab (Shell; `ui/shell/navIcons.jsx#badgeText` caps it at `99+`; the link's name adds ", 5 new notifications", read with a space before the comma: spec §10.25), and on the Notifications row in settings |
| the lit tab | `app/nav.js#placeOf(location, me)` (Shell; `viewTransitions.js` hands it to `pageTransition.js#transitionFor` as `place`): the place a page is shown in, its address's (`tabForPath`) except a page under You that Home's own page opened, which stays in Home until you go back (spec §10.51). `nav.js#openerOf(location)` is the page that opened it, a `YOU_PARENTS` key (`home`, `you`, `settings`: each an address and a word), from the link's `state.from` while the app pushed the page (`isPushed`) |
| `hooks/useYouBack.js` (`useYouBack(fallback)`, `backParent(location, fallback)` → `{ parent, pushed, named }`, `FromHomeLink`, `FromYouLink`, `FromSettingsLink`, `BACK_WORD`) | the way back of a page under You (Notifications, Check-ins, Achievements, Blocked accounts, Private spaces, Invite friends, Delete account): `nav.js#useBack` to the parent, worded by where the page was opened. Pushed from a parent the link named: its word ("Home", "You", "Settings"), and Back pops. Pushed from anywhere else: "Back" (`plain`), and Back pops. Not pushed: the fallback parent's word, and that parent takes the page's place. The links that open these pages say where they are (`linkAs={FromHomeLink}` on Home's bell and its paused check-ins row, `FromYouLink` and `FromSettingsLink` on the rows); code asks `nav.js#fromHere()` (`openNotifications`, `openAchievements`, `openCheckins`, `openSpaces`, `openInvites`, `openBlockedAccounts`) |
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
   mark (D-42; P7.2), written by `scripts/icons/render-icons.mjs` from
   `ui/brandMark.js#markSvg` and the `--brand-*` tokens: `public/pwa-192.png`
   and `pwa-512.png` (the rounded tile, clear outside it),
   `pwa-maskable-512.png` (the stack at 0.81, inside any mask),
   `apple-touch-icon.png` (the full square), the notification badge
   `pwa-badge-96.png` (the sheet as a white silhouette) and
   `public/favicon.svg` (two sheets, to read at 16px; its tile lifts in a
   dark scheme), with `favicon.ico` (the same at 16, 32 and 48) for what
   can't draw an SVG icon or asks for that address without reading the page.
   A browser keeps a tab's icon by its address for a week or more, so
   `index.html`'s two links end in `?v=` and the SVG's hash
   (`vite.config.js#iconMark`): a new drawing is seen at the next visit.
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
- The worker is one file, `sw.js`: Workbox's code, and ahead of it the app's
  own parts, which the build puts there (`vite.config.js`, `oneWorker`):
  `public/sw-push.js` (the reminders' push and notificationclick handlers, and
  the message that lets a waiting build in), `public/sw-install.js` (an
  update's files asked for six at a time) and `public/sw-pictures.js` (the
  pictures it keeps, next). Nothing is imported (`importScripts`), because a
  browser looking for a new worker asks for each imported file after the one
  before, at every launch.
- The worker keeps the pictures it is asked for: an `<img>`'s request for a
  public blob (`com.atproto.sync.getBlob`: photos, covers, faces, banners)
  is answered from a cache of its own, `tracker-pictures-v1`, by DID and CID
  alone. The app's own `fetch` of one, a request with a range or an
  authorization, a video, and a picture in a space (which comes through the
  backend, as an object URL) go by untouched. Only what is checked is kept: a
  200 of an image type, at most 2 MB, not `no-store`, whose bytes hash to the
  CID, so an address in somebody's record can't stand in for another's
  picture. 30 days from when it was fetched, however much it is used, so what
  a host takes down is gone from here by then; about 200 pictures or 50 MB,
  the least recently used going first. It is emptied whole when an account
  signs out, is forgotten or is deleted, since every account here shares it
  (`utils/keptPictures.js#forgetPictures`), and whenever something else has no
  room: a change that won't store (`outbox.js`), a save of the snapshot
  (`deviceCopy.js`), a build that won't install
  (`versionService.js`, `makeRoomForBuild`). It doesn't keep a new
  build waiting: with one waiting, a picture whose host hasn't answered is
  sent back to the browser (a redirect to its own address), those asked for
  after it go by, and one still coming in two seconds later is cut short. A
  host that won't have CORS gets the same redirect, since its answers can't
  be read. A build from before 2027-01-01, if one is ever put back,
  neither shows nor empties it, so a sign-out then leaves what it holds until
  the build after.
- The build's files under `/assets/` have their hash in their name.
  `vercel.json` keeps them out of the rule that answers every other address
  with `index.html`, so one that is gone is a 404: a page open since long
  before a deploy reloads (`app/RouteError.jsx`), and a worker installing a
  build whose file is missing fails and tries again later, where the app's HTML
  would have been kept as that file. They may be used for ten minutes without
  asking (`max-age=600`), so the worker's first install takes what the page
  just fetched instead of asking for each again. No longer than that needs,
  since Vercel sends a 404 there with the same header, and a device that
  kept one can't install the build that has the file until it runs out: a tab
  open over a bad deploy that asks for a screen of the build before it would
  hold its device on the bad one, after it was taken back, for as long.
  Everything else, `/app.js`, `index.html` and `sw.js` with it, is checked
  with the server every time.
- A file's name under `/assets/` says what is in it, and the worker and the
  browser rely on that: they keep one by its name alone and never look again.
  Vite breaks it for a chunk that loads another lazily (`items-*.js`, which
  warms the report sheet): the list of files that will need is written into it
  after it has its name, and the entry's name never changes, so a change to the
  page's own stylesheet changed the list and not the chunk's name. A device that
  had the app kept the old list, and wherever a Report item was drawn asked for
  a stylesheet that was gone, after which no screen it hadn't loaded would open
  until a reload. So such a list never names the entry's files, which the page
  has (`vite.config.js#namesHold`). `check-build` changes the stylesheet and
  builds again: no file may have its name and other bytes.
- A deployment also carries the files under `/assets/` that the builds of up to
  two days before had and this one hasn't (`scripts/keep-files.mjs`, which `npm
  run build` runs after the build, on Vercel only; 60 MB at most, about 80
  deployments, those longest gone going first). Each deployment holds only what it was given, so a page
  opened before one used to get a 404 for every screen it hadn't loaded yet:
  "This page didn't load", or a reload, minutes after any merge that touched
  the screen. The names carry a hash, so files of many builds lie side by side
  and a page only ever asks for its own build's. They go from one build to the
  next in `node_modules/.cache`, which Vercel's build cache keeps; a build made
  with no cache begins again with its own, and two builds at once hand on what
  the last of them had. Neither the page nor the
  worker's list names them, since both are written before they are added, so no
  device fetches one it doesn't ask for. Only `/assets/`: `/app.js`, the page
  and the worker are always the newest. The build's log says how many it
  carried. `check-build` runs it over real builds and over every way the folder
  handed on can be spoiled.
- A lazy chunk's file that didn't come is asked for again before the screen
  gives up (`utils/chunkFiles.js#loadChunk`: every screen through
  `app/screens.jsx#loadScreen`, every app-wide sheet in `app/OverlayHost.jsx`,
  the report sheet warmed in `screens/moderation/items.jsx`). The build's
  loader (Vite's, in `/app.js`) asks for a chunk's stylesheets beside its
  module and never asks twice for a file on one page. So a stylesheet that
  failed once left two faults: a screen opened cold showed the error page,
  whose Reload got the browser's kept 404 again for the ten minutes above, and
  a screen loaded ahead (`preloadScreens`, which swallows a failure) was then
  drawn with none of its styles, its module resolving alone the second time.
  Now the stylesheet is fetched with `cache: 'reload'`, which goes to the
  server and replaces what the browser kept, then linked again beside the
  failed link (at a second address where that link fails too), and the import
  is made once more; a module the failure names (Chrome's and Firefox's words
  name it, Safari's name none) is fetched again the same way. A file the
  server no longer has, a 404 past the cache, rejects as before, and
  `RouteError` reloads into the new build. No chunk is taken while a
  stylesheet the page asked for is missing, since which chunks it belongs to
  isn't known at run time: each is tried again first, at most every five
  seconds, so nothing is drawn unstyled, and a page whose server lacks one of
  its files costs a reload at the next screen opened. `check-shell` runs it
  over the build's loader imitated, `check-build` holds the built `/app.js` to
  the words and the event it reads, and `scripts/preview/serve-built.mjs`
  plays both faults to a real build in a browser. Seen in Chromium only. The
  worker's own install still fails on a kept 404 until it runs out
  (`public/sw-install.js` asks with the browser's cache).
- The page and `/app.js` can be of two builds, and then the code brings its own
  stylesheet (`utils/chunkFiles.js#pageStyles`, before the first drawing:
  `main.jsx`). The old worker answers the page, the new one takes over before the
  page's first script runs, and `/app.js`, which has one name in every build, is
  the new one's. Nothing tells the page: the change of worker came before
  anything there could hear it, so neither the update gate nor `versionService`
  reloads. The old page's stylesheet still comes (a deployment carries it), and
  a CSS module's class names change with its file, so each part of the shell and
  of `ui/` whose styles the deploy had touched was drawn with none. So the build
  writes the name of its stylesheet into the entry (`vite.config.js#ownStyles`),
  and where the page hasn't got that one it is fetched, linked where the other
  was, and the other taken out; the first drawing waits for it, 4 s at most
  (`PAGE_STYLES_MS`; the new worker has it in its precache). A page that came
  whole waits for nothing. Such a page then is the new build but for what
  `index.html` itself holds, so Settings says the older commit until the next
  launch. What it costs: an edit to the page's stylesheet alone changes the
  entry too. `check-build` holds the entry to its page's stylesheet,
  `check-shell` the swap, and `serve-built.mjs --page <older build>` plays it.
- The files of the screen a visitor arrives at are asked for beside the entry
  instead of after it: the build writes their names into `index.html` with a
  line that adds them as `modulepreload` links (`vite.config.js`,
  `screenAhead`). The landing's only at `/`, on a device with no session known
  (`tracker-had-session`) and not on the way back from signing in; a public
  page's (a tracker, a challenge, a check-in, a profile) where the script
  above it has begun that page's reads (§5.7), with a connection to the
  AppView's host. `scripts/check-build.mjs` runs that line and holds each
  list to what the screen imports.
- The launch update gate (`utils/updateGate.js`, started in `main.jsx`): on
  a cold open the worker serves the last build this device saw, so
  `registration.update()` is forced from `index.html`'s head, by an inline
  script (`UPDATE_CHECK_SCRIPT`) before the app's code is here, and the gate
  goes on from what it heard. AppRoot keeps
  `html[data-app]` at booting while it asks (4s at most, and 100ms more once
  the check is over, in case the browser names the new worker a beat late) and
  while a new build it found installs (10s), then reloads behind the boot
  screen when that build takes control, at once if it already has; the old
  build is never drawn. It stands down at
  once with no worker, an uncontrolled page (a first visit or a hard reload),
  offline, on the OAuth trip's way back (`readCallbackQuery`), or within a
  minute of a reload it made (sessionStorage `tracker-update-reload`), and it
  is sealed once the app is drawn. A download that outlasts the budget draws
  the old build and `deferNextUpdate()` makes that update wait like a busy
  one. Workbox alone precaches one file at a time, a round trip for each file
  a deploy changed; in an update `public/sw-install.js` asks for the next six
  while Workbox keeps the one before, and holds each answer to being this
  build's file, the page by its `app-build` stamp, since they no longer come
  in order. Workbox is still the only one that writes to the cache: one bad
  answer fails the whole install, and the next one fetches only what is
  missing. A first install is still one at a time, beside the page that is
  loading. Two output options keep the files to fetch few
  (`vite.config.js`): the entry is always `/app.js`, so a change to it
  renames nothing that imports it, and exports keep their own names, so a new
  one doesn't rename the rest. The entry sits at the root, outside `assets/`,
  because vite-plugin-pwa gives no revision to a file there and an update
  would never be seen. One name for every build's entry also means a worker
  installing while another deploy goes out, or the one before is put back,
  could keep that one's file (or the HTML that answers a missing one) as its
  own and draw a blank page, so the precache entry carries the file's hash
  (`integrity`, `entryAsBuilt`): any other file fails the install, and the
  device stays on the build it has until the next check. An edit to one
  screen is then three files of the 230 (the page, the entry and the screen;
  130 before), which `scripts/check-build.mjs` holds. The hold starts when
  the new worker appears (`updatefound`), not when `update()` answers: the
  browser's own check on navigation is often running already, and `update()`
  queues behind it until that install is done. A small deploy is installed
  while the launch is still reading, and there Chromium often leaves the new
  worker waiting: a request that comes as it stops the old one starts that
  again, and the new one is let in once the old has had 30 seconds with
  nothing to do, after the old build is drawn. So the page asks one still
  waiting to ask again when no request has come back for a quarter of a
  second, or after 3 seconds, once, as Chromium takes no second ask
  (`versionService.js#letIn`; `public/sw-push.js` hears it). Once a hold
  has lasted 1.5s (`ANNOUNCE_MS`, through the reload too, which waits about a second on the
  worker activating) `isUpdateAnnounced()` is true: the sync words read
  "Updating the app" (`app/syncWords.js`, `SyncStatus`, signed out too) and
  BootScreen's status label says it. Signed out, a held boot is the splash
  (AppRoot's Gate), with the words under the name. The reload it makes leaves
  a mark for the build it loads (sessionStorage `tracker-update-reveal`:
  when, and whether the words were up), taken at start: that build's boot
  screen says the words from its first frame (`isUpdateAnnounced`, until
  sealed or `CARRY_MS`, 4s) and `wantsUpdateReveal()` holds until the app is
  drawn. Then `app/useBootReveal.js` keeps the boot screen while the words go
  (`html[data-reveal]`, SyncStatus.module.css: they fade and their line
  closes) and the next screen's code comes (`screens.jsx#whenScreenReady`,
  `viewTransitions.js#screenAtPath`; 2s at most), and
  `viewTransitions.js#revealTransition` crossfades the boot screen into the
  app (kind `reveal`, `base.css`: `<main>` named `page`, `--dur-reveal`),
  its state change `sealUpdateGate()` inside `flushSync`, so the app never
  draws the words. A hold that gave up wants the same for the old build.
  Without the View Transitions API or under reduced motion the app is drawn
  at once; AppRoot seals in a layout effect then, so carried words never
  paint in it. Harness: `--updating` and `--updating reload`.
- `versionService` reloads on a new worker unless busy. Busy
  (`hooks/useAppUpdater.js`): auth not ready, a flow path
  (`utils/permalinks.js#isFlowPath`: New tracker, a check-in and its summary,
  check-in setup, `/profile/edit`, New challenge, New group, a record's
  `/edit`), first run, or an overlay holding a draft (`app/overlays.js#overlaysBusy`).
  It waits too while a change is only in memory (`state/outbox.js#isStored`).
  The error page's own reload (`app/RouteError.jsx`, a page whose code didn't
  load) sends or stores such a change first, and when it can't, leaves the
  reload to the person.
  A deferred reload goes on a path change, when the app is put away or
  reopened (`visibilitychange`, `focus`), or once busy clears.
- `getVersionInfo()` (Settings → About): the version is a `define` constant
  (`__APP_VERSION__`), the commit and the build's time are in index.html
  (`<meta name="app-build">`, `vite.config.js#buildStamp`), so a build of the
  same code is the same files but that one. A merge that touches nothing the
  web app is built from makes no deployment at all (`vercel.json`'s
  `ignoreCommand`, `scripts/skip-build.sh`), so the commit shown is the last
  one that changed the app. `scripts/check-build.mjs` checks both.

### 5.6 Routes and public URLs

Routes (`app/routes.jsx`, every screen lazy through `app/screens.jsx`; spec §6):

| Path | Screen | Layout |
|---|---|---|
| `/` | Home | Shell |
| `/check-ins`, `/check-ins/:id` | check-in list and setup | Shell |
| `/check-in/:id`, `/check-in/:id/done` | the check-in and its summary | FocusLayout |
| `/trackers`, `/trackers/board` | Trackers list and board (a board by `?board=<rkey>`; both are grouped by area, D-53, and `?group=checkin` groups both by check-in: `utils/boardGroups.js#groupFrom`; `?group=folder`, which `AREAS_PATH` still says, is by area too). The place's own page is the board (D-39: `nav.js#TRACKERS_PATH` is `BOARD_PATH`, and the tab bar and sidebar link there); the list is `LIST_PATH`, where `AREAS_PATH` and the links to archived trackers go | Shell |
| `/trackers/new/*` | New tracker (`/details`, `/goal`, `/who`, `/all`) | FocusLayout |
| `/friends` | Friends | Shell |
| `/friends/groups` | Groups and challenges (a group's page is `?group=`) | Shell |
| `/friends/groups/members?group=` | Everyone in a group (`nav.js#groupMembersPath`) | Shell |
| `/friends/groups/requests?group=` | Everyone waiting to join an Atmosphere Group (`nav.js#groupRequestsPath`) | Shell |
| `/friends/groups/new`, `/friends/groups/new-group` | New challenge, New group | FocusLayout |
| `/challenge/:did/:rkey` | a challenge | Shell |
| `/activity/:did/:rkey` | one logged entry with its thread | Shell |
| `/profile` | You | Shell |
| `/profile/edit` | Edit profile | Shell |
| `/profile/:actor`, `/profile/:actor/:tab` | someone's profile (`:actor` is a DID or a handle; tabs in `utils/friendsProfile.js#PROFILE_TABS`, with `followers` and `following`) | Shell |
| `/profile/:actor/:nsid/:rkey/*` and `/space/:authority/:type/:skey/:did/:nsid/:rkey/*` | `app/RecordRoute.jsx` by `app/nav.js#recordTarget`: a tracker's page (`/history` its history, `/log` the page with the log sheet open, `/edit[/:section]` its settings), a challenge, an entry (the activity page), a folder (its area's page, `screens/area/Area.jsx`, D-27; someone else's opens their profile, and a folder with a suffix or in the `/space/…` form is not found), else not found; someone else's tracker read-only through `getRecordFromPds` | Shell |
| `/settings`, `/settings/blocked`, `/settings/spaces`, `/settings/invites`, `/settings/admin`, `/settings/admin/usage/:measure`, `/settings/moderation`, `/settings/access`, `/settings/groups`, `/settings/delete-account` | Settings and its pages | Shell |
| `/notifications`, `/achievements`, `/leaderboard` | the pages under You (shown in Home while Home's page opened them: `nav.js#placeOf`, spec §10.51) | Shell |
| `/sign-in`, `/create-account` | signed in, redirect to `/` (OAuth lands on the address sign-in started from) | |
| `/feedback`, `/feedback/:did/:rkey` (D-61) | Feedback, FeedbackItem | Shell; in the place it was opened from (`tabForPath` → You), signed out the sign-in |
| `/updates`, `/updates/:rkey`, `/updates/new`, `/updates/:rkey/edit` (D-68) | News, NewsItem, NewsEditor | Shell; in the place it was opened from (`tabForPath` → You). Signed out the first two are public pages (`publicPageOf` → `updates`, `update`), the others the sign-in; the last two are flows to the updater (`isFlowPath`) |
| `/community` (D-81) | Community | Shell; in Friends (`tabForPath`). Signed out a public page (`publicPageOf` → `community`) |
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
| `/updates`, and one update at `/updates/:rkey` (D-68; not `new` in any case, nor `/edit`) | `'updates'`, `'update'` |
| `/community` (D-81), nothing under it | `'community'` |
| `/profile`, `/profile/edit`, a tracker's `/log` (it opens the log sheet) and `/edit[/:section]`, an area (a folder's permalink: D-22, D-27), the `/space/…` form (a space read needs a session), any other lexicon, an unknown tab or suffix, an empty segment inside the path (`/profile//x`, `//profile/x`), a malformed escape in any segment, every other route | null (the sign-in, at that address) |

A trailing slash, the query and the hash don't change the answer.

Each layout's routes sit under a pathless `errorElement`
(`app/RouteError.jsx`), so a broken screen shows an error inside its layout.

`app/RecordRoute.jsx` hands every record screen `uri`, `uriStatus` and
`retryUri` (`useRecordUriState`, §1.3): a challenge or an activity whose
handle is missing, offline or failed renders
`screens/friends/UnresolvedLink.jsx`; a tracker and its settings read the
same state themselves, and so does an area (its own words: "No account has
that handle", "This area needs a connection", "This area didn’t load").

Legacy paths (`app/routes.jsx#REDIRECTS`) and the other public addresses:

| Path | Why it matters | What happens |
|---|---|---|
| `/feed`, `/feed/*` | was a tab | redirect `/friends` |
| `/challenges`, `/challenges/*` | `to=` target in published `/s` links | redirect `/friends/groups`; `/challenges/new` → `/friends/groups/new` |
| `/insights`, `/insights/*` | `to=` target in published `/s` links | redirect `/trackers/insights` (D-51; to the board until then, D-4) |
| `/folder/*` | in-app (the old folder screen) | redirect `/trackers`; an area's page is its folder's permalink (`app/nav.js#openArea`) |
| `/log`, `/log/*`, `/quick-log`, `/quick-log/*`, `/record` | in-app, no public links | redirect `/` |
| `/compose`, `/moderate`, `/report`, `/timer/reconcile`, `/settings/spaces/members`, `/settings/groups/new` | legacy hint-only pages | not found: compose and report are overlays (`app/overlays.js`), the double stop is a card on the tracker's page, members are managed on the group's page, New group is `/friends/groups/new-group` |
| `/settings` | Stripe success, cancel and portal return URL | Settings, which handles `?support=` (§3.11) |
| `/achievements` | the level-up toast's target | Achievements |
| `/s?kind&title&subtitle&value&unit&handle&ref&to` | Vercel rewrite to `api/share.js`: OG meta, then a redirect to `to` with `?ref=` (an off-site `to` lands on `/`; `session`, `did`, `signin` and `error` are dropped from it, so a share link never carries a session); the page follows the device's theme for the moment before the redirect | kept for the links made before 2027-01-01 (the app makes none since); the SW never answers it (§5.5) |
| `/api/og?kind&title&…` | a composed post's picture (the Bluesky thumb), and an old `/s` link's card, as a PNG: the Board look (the light canvas, an ink panel, the figure in a white tile; a route's tile in its tracker's colour; `docs/OG.md`, D-44) | kept, redrawn at P19.1; the params are as they were, and `hue` from older links is ignored |
| `/api/og?path=<address>` | a page's own card, from its public records (`og/read.js#cardFor`, `utils/pagePreview.js`): a profile, a tracker, a challenge, an entry, a group; the app's own card for anything else, anything not public and anything in a space | new at P19.1; the app never asks for it, link readers do |
| `/profile/…`, `/challenge/…`, `/activity/…`, `/friends/groups` with a link reader's `User-Agent` | Vercel rewrite to `api/page.js`: the app's shell with the page's title, description and `og:`/`twitter:` tags (`og/tags.js`), `og:image` the row above | new at P19.1; a person's browser gets `index.html` as before, and the SW is no part of it |
| any path `?ref=` | `captureRefFromUrl` | kept |
| any path `?signin=…&session=&did=` or `?error=` | OAuth callback: the session is taken only with a `signin` nonce this browser started (§5.7); the params come off the address either way | kept |

Storage keys (localStorage unless named): `tracker-had-session`,
`tracker-backend-did`, `tracker-backend-session-<did>`,
`tracker-backend-signin` (the sign-ins this browser started, their nonces;
sessionStorage when localStorage refuses, §5.7),
`tracker-backend-profile-<did>` (the last confirmed profile and capabilities,
and the terms last accepted, for a launch on the saved session, §1.1, and an
offline one), `tracker-pending-ref`, `ui-theme` (the theme cache),
`tracker-cache-v2-<did>` (the snapshot where it can't be in IndexedDB's
`tracker-snapshot-v1`, `state/deviceCopy.js`), `tracker-notif-seen-<did>`,
`tracker-spaces-<did>`, `tracker-spaces-support-<did>`, `tracker-groups-<did>`,
`tracker-bsky-graph-<did>`, `tracker-counted-<did>` (§2.13), `tracker-support-<did>` (whether you support the
app and the free limits, as last answered: `state/limitsStore.js`), `tracker-share-<did>`,
`tracker-appview-url`, `tracker-plc-directory-url`, `tracker-last-clock`, the
device check-in keys (`tracker-checkin-device-<did>`,
`tracker-checkin-later-<did>`, `tracker-home-letgo-<did>`,
`tracker-keyboard-shortcuts`, §2.7), `tracker-push-config` and
`tracker-push-sent-<did>` (`services/pushService.js`),
`tracker-deleting-<did>` and `tracker-deleted` (`state/deletionStore.js`, a
deletion begun and one done), `tracker-friends-scope`
(Friends' last scope), `tracker-news-v1` and `tracker-news-draft` (§2.26), `tracker-community-v1` (§2.27), `tracker-challenges-read-<did>`
(`hooks/useChallengeRecord.js`) and `tracker-challenge-notes-<did>`
(`hooks/useChallengeNotes.js`), both kept in `state/challengeDevice.js` and
forgotten when the account signs out; sessionStorage `tracker-erased` (what
the page before a reload wants said), `screen-error-reload` (the
route error page's one reload per path for a stale chunk, `app/RouteError.jsx`)
and `report-draft:<type>:<subject>` (an unsent report kept across a sign-in,
`utils/moderation.js#reportDraftKey`); IndexedDB `tracker-outbox-v2`/`ops`; Cache Storage
`tracker-pictures-v1` (§5.5). The legacy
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
  Ethogram?', link: true, href: '/', state: { from } }` (`ui/BackLink`'s
  text link), on desktop null. A hook: screens call it every render and use
  it while `useSignedOut()`.
- **`isPushed(location)` and `FIRST_OF_VISIT`** (`app/nav.js`). `isPushed` is
  true when the key isn't `'default'` and `state.firstOfVisit` isn't set;
  `canGoBack`, `goBack`, `useGoBack`, `leaveRecord`, `usePublicBack`,
  `hooks/useYouBack.js#backParent`, `screens/tracker/Tracker.jsx`,
  `screens/challenge/Challenge.jsx`, `screens/profile/ProfileHead.jsx#TabLink`
  and the three flows (`NewTracker`, `NewGroup`, `NewChallenge`) ask it.
  `FIRST_OF_VISIT` (`{ firstOfVisit: true }`) is the state a cold Back's
  replace carries, signed in too, so the parent it puts in place is still the
  visit's first page and its own Back follows the same rule rather than
  popping out of the app. Signed out a profile's tab press replaces the
  address too, carrying it when the page wasn't pushed
  (`screens/profile/ProfileHead.jsx#TabLink`). No such replace lands on a flow.
- **The tab's name.** `PublicLayout`'s `useHeadingTitle()` follows the h1
  until the page names itself: each public page signed out calls
  `hooks/useDocumentTitle` with "<h1> · Ethogram" (spec §6), which wins;
  `APP_NAME` comes from `constants/app.js` (re-exported by
  `screens/auth/authWords.js`, which `nav.js` can import in plain Node, and
  by `screens/auth/Brand.jsx`). Signed in the same pages pass null, and the
  shell's `useHeadingTitle()` names the tab from their h1 (§1.3).
- **The first reads are begun before the app is here.** `index.html` carries
  `app/earlyReads.js#EARLY_READS_SCRIPT` word for word, above the stylesheet.
  On a device that has had no account it asks, from the address alone, for the
  handle's DID, the DID document, the record (an entry's tracker after it) and
  whose it is on Bluesky, and leaves the answers in `window.__early`. The
  page's own reads (`resolveHandleToDid`, `fetchFromPlcDirectory`,
  `getRecordFromPds`, `getProfiles`) go through
  `utils/earlyFetch.js#earlyFetch`, which hands an answer begun for exactly
  that address over once. A refusal, an answer that never came or broke off, or
  one over a minute old is not handed over, and one still out after three
  seconds is asked for again beside it, so a page works the same without the
  script, and a Try again always asks. Once the page has taken one the script
  begins nothing more, so nothing is asked twice. Nothing for a device with an
  account, one being deleted or a sign-in coming back; a profile's tabs, a
  tracker's history and a did:web account wait for the app.
  `scripts/check-page-reads.mjs` holds the copy in `index.html`, the addresses
  to `publicPageOf` and what it asks to what the page asks.
- **Nothing writes.** The pages draw no control that writes (the "Signed
  out" rows in §6). Behind them:
  - `state/trackerStore.js#noAccount()` (no DID bound: `initTrackers` never
    ran) guards every mutation a page could reach, 49 in all, each before
    its optimistic `set()` and returning what its callers already take for a
    refusal (`{ ok: false }`, `null`, `[]` or nothing): follows, likes and
    blocks and their undos, `postComment`, joining and leaving a challenge,
    creating (and so copying), updating and deleting trackers, challenges,
    folders and areas (`createArea`, `seedArea`, `setAreaMembers`,
    `restoreArea`), dashboards and widgets, every log path, starting and restoring
    the clock, games, milestones, restoring an entry, setting an entry's
    visibility, and `seedOnboarding`. Without it `enqueue` would drop the op (no DID) and the
    page would show a write that never happened. `check-shell` calls each
    one with no account: no state change, no outbox op, no toast.
  - `state/syncStore.js` listens to the browser's `online` and `offline`
    events itself from load, so `useOnline()` is live signed out
    (before, only `initTrackers` attached the listeners); the tracker
    store's own `online` listener only resyncs, and only with an agent and a
    DID.
  - `SyncStatus` and `FollowButton` draw nothing, `OverlayHost` refuses
    `compose`, `log` and `report` (§5.3), `screens/profile/PublicTiles.jsx#PublicTile` has no
    action, its sheet (`screens/friends/DiscoverSheet.jsx`) neither, and `reportItem` returns null with no viewer.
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
- **Someone else's figures** (P8.2). A tracker's metrics need its entries,
  which no public page read before: `hooks/useRemoteEntries(did, uri, {
  space, enabled })` → `{ entries, status, busy, retry }`, status `idle`,
  `loading`, `ready`, `offline`, `failed` or `partial`. A public tracker's
  `…entry` records come off the owner's PDS with a plain fetch
  (`services/theirEntries.js#loadTheirEntries`, over
  `utils/didResolver.js#fromTheirHost`): the whole collection (a number
  entry's rkey is a hash, so no page order is date order), in ranges side by
  side as your own are (`ownRepo.js#readInRanges`, §3.1), else 100 a page;
  past about 100 pages it stops at `partial` rather than work a figure out of
  part of the history. What came back is every tracker's, and is kept in
  memory for the last person read: their next tracker, or the same one again,
  has its entries from the first render, asks nothing within a minute of the
  read, and after that reads again behind.
  One in a space reads that member's repo through the backend's space
  credential (`POST /spaces/read`, `spaceService#readAcrossMembers`; a
  member's server that didn't answer is `partial`), and signed out stays
  `idle` (no session holds a credential). `RemoteTracker` enables it only
  for a record carrying metrics (`trackerMetrics.metricsOf`) and never across
  a block: not until `useBlockedBy` is `known` (at once for your own and
  signed out), nor once either side has blocked, so no other public page
  reads more than it did. Until `ready` the
  tiles wait (`metricTiles` with entries `null`); `failed` and `partial` say
  the figures didn't load (Try again, `retry`, `busy` meanwhile), `offline`
  that they load once back online. What it read it keeps across a failed or
  offline re-read. Never read as none (architecture rule 9).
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
  one. With a change the browser wouldn't store and that can't be sent they
  say that it is lost instead (`accounts.js#pendingWords`).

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
| Trackers and none to log day by day (each counts itself, is Books or Films, is a project or is past the free limit; spec §10.57): every live one under Your trackers, each row with its own button, over the card Nothing to log each day yet and New tracker; no "Set up a check-in" | `homeModel.nothingByHand` (`home.standing`), `NOTHING_BY_HAND`; the rows are `HomeToday.jsx#TodayTrackers`' over `hooks/useOneTap.js` | OFF |
| A new week's readings | `homeModel.newWeekReadings` | OFF |
| Next morning: last night's check-in open until noon (D1b), or Let it go | `utils/checkin.js#catchUpFor`, `utils/homeLetGo.js`, `checkinDevice.setLetGo` | OFF |
| Week ledger (desktop): one row per tracker grouped by check-in, days across, This week column; the card's action is Insights, on this week (D-51; it read All trackers) | `homeModel.weekLedger` over `kept.js#ledgerRows`, `weekSummary`; `dates.weekWindow`; `app/nav.js#insightsPath({ period: 'week' })` | OFF |
| Friends strip (phone), Friends today (desktop) | `hooks/useHomeFriends.js` (`useFeed('following', { strip: true })`, `homeModel.friendsToday`): the last page of Following, kept in memory (`feedService.keptFollowing`), shown at once while who blocked you was asked no more than two minutes ago, and read again behind it | AV |
| Challenge rail (desktop): the public board's top three and the gap ("4.4 km to 2nd.", "Level with 1st"), then your pace on a challenge counting up to a target ("Behind the pace, 3.7 km a day reaches 100 km.", P9.2) | `screens/home/HomeChallenge.jsx`: `useJoinedChallenge`, `useChallengeBoard`, `challengeSelfProgress`, `homeModel.rankLine` (over `groups.js#gapWords`), `challengeView.js#paceLine(v, status, phase, now)` | OFF, AV, NET |
| Challenge rail: your tracker stopped counting (its column or total went private, P8.3): no figure, the note says why ("Heart rate is private now, so Ride doesn’t count here.") | `HomeChallenge.jsx`: `utils/challenge.js#challengeStoppedWords(status, name)` over `challengeSelfProgress`'s stopped status (`challengeProgressFor`, `stopped: { code, key, label }`, indeterminate) | OFF |
| Space press to start (`Space` key) | `app/keyboard.js` | |

### 6.2 The check-in (P3.4 to P3.7)

| Capability | Calls | Mode |
|---|---|---|
| Start or resume an occurrence | `hooks/useCheckinFlow.js` over `utils/checkinFlow.js`: `startOccurrence` | OFF |
| Card question | `tracker.value.prompt`, else a question worded from the name | |
| Rating card (5 buttons, tap logs and moves on) | `logNumber(t, toStored(n, scale))`, `answerOccurrence` | OFF |
| Amount card (drag or type, quick picks, the goal-reaching pick, "Log 5.9 km") | `logNumber` or `editDay`: the day's total (sum-goal rule, §2.2); `deriveGoalStatus` for "reaches 20"; `checkinFlow.js#amountPicks`, `amountStart` | OFF |
| Workout card ("Same as Thursday?", Log the same again, Change it first) | the last session from `entriesFor(uri)`; `addRow`; `dataset.js#rowToDraft`, `rowLine`, `missingRequired` (`screens/checkin/WorkoutForm.jsx`) | OFF |
| Workout card answered by an import (P8.6, D-19): a workout imported from a file that day answers the card when the check-in is opened, so it isn't asked again and the summary draws its route; one import answers one check-in | `hooks/useCheckinFlow.js`'s links over `utils/checkinFlow.js#importedRowsOn`: the tracker's `auto` rows of that day, never a `backfill`, that no other occurrence of the day lists, oldest first, then `answerOccurrence(occ, uri, { entryRkey })`; the card's Undo never deletes an import. The log sheet, the card and a manual log still never carry a route | OFF |
| Workout card with a private column (P8.3): where its value can't be written here, read only with its reason, the required check skipping it; a new row logs nothing of it, and Log the same again says once that it was kept out | `hooks/usePrivateInputLocks.js`, `utils/rowLocks.js` (`heldDraft`, `unlockedDefs`, `lockedKeys`) in `WorkoutForm.jsx`; `useCheckinFlow.js`: `privateInputLocks(t, { writable: !!privatePartSpace() })`, `lockedOnce`; `addRow` splits the row (§2.10) | OFF |
| Yes/no, count, note, clock cards (spec §10.3) | `logNumber(t, 1 \| 0)` (D-21); `stepCounter`; `addListEntry`; `startClock`/`stopClock`, and `restoreClock` to undo a clock it stopped | OFF |
| Real no ("No run today") | `skipOccurrence` (never an entry) | OFF |
| Later | `checkinDevice.setLater`, `laterFor` | device |
| Back | previous card; the answer stays | |
| Undo and Add a note in the undo strip | `restoreEntry`/`clearDay`/delete per §2.3 and `unanswerOccurrence`; note via `editDay(t, date, v, { note })` or `editListEntry`/`editRow`/`editTimeEntry` | OFF |
| Leave (keeps answers) | nothing to write; occurrence stays without `finishedAt` | |
| Summary: change any answer, what's public, streak, share (D3) | §2.3 edit calls on exactly the entry the occurrence lists (`entries`, D-19); `finishOccurrence`; Share to Bluesky with `shareText#checkinSummaryPayload` (public, non-space answers only) | OFF, NET |
| Summary, with private fields (P8.3): a form's line in the post names its rows by a public naming column, else counts them ("3 rows"); a challenge row whose tracker stopped counting says why, with no figure; the privacy line names a form's own off-your-profile and private columns ("Mood and Ride’s Calories are off your profile, and Ride’s Heart rate is kept in your private space. The rest is public."), then the not-encrypted sentence when a column is private | `shareText.js#datasetShareLine` (over `broadcastValue`, `fieldOnBroadcast`); `challenge.js#challengeStoppedWords` (`CheckinDone.jsx`); `checkinFlow.js#privacySentence` over `fieldVisibility`, adding `SPACE_COPY.notEncrypted` when a column is private | NET |
| Celebrations and the first auto-share preview during a check-in | held until the summary (`holdCelebrations`, `app/overlays.js#holdsCompose`, §2.19) | NET |

### 6.3 Check-in setup (P3.9)

| Capability | Calls | Mode |
|---|---|---|
| List check-ins, create, rename, delete | `hooks/useCheckinSetup.js` over `utils/checkinSetup.js`: `createCheckin`, `updateCheckin`, `deleteCheckin` | OFF |
| Their order on the list (Change the order: Move up, Move down; Trackers groups by it) | `reorderCheckins(orderedIds)`, the record's own array order (no new field) | OFF |
| Who can see it, Public or A private space (D-50) | `usePersonalKeeps('checkins', 'checkin')` offers it; `createCheckin`/`updateCheckin`'s `private`; `checkinSetup.js#privateMoveNote` says what it changes | OFF; the first private thing makes the space, NET |
| Trackers in a check-in and their order, each one's question | `updateCheckin` (its `trackers`), `setTrackerPrompt`; `checkinSetup.js#trackerChoices(…, apart)` says why one can't be added (`privateCheckins.js#mayAskAbout`: a private check-in also asks about your private space's) | OFF |
| Schedule kind and count, days | `updateCheckin` | OFF |
| The times or the window | `checkinDevice.setCheckinDevice`; the store carries them to the private settings (D-50) | device, OFF |
| Reminders on or off for this device (P6.3) | `hooks/useReminders.js#useCheckinReminder` → `services/pushService.js` (§3.16); the device key `remind`; `screens/checkins/Reminders.jsx` | NET: offline the switch keeps its state, disabled, with "You’re offline, so this can’t change now." |
| Pause one, pause all (`paused`, `pausedUntil`, `pauses`) | `updateCheckin(id, { paused })`; `pauseCheckins(until)`, `resumeCheckins()` (`screens/checkins/Checkins.jsx`, `screens/settings/PauseSheet.jsx`) | OFF |
| Say the occurrence records are public (D-2) | copy (`checkinSetup.js#PRIVACY_LINE`, `listPrivacyLine`) | |
| "Asked in" from a tracker page | `utils/trackerPage.js#askedIn`; changed in the tracker's settings (`toggleCheckinTracker` through `hooks/useTrackerSettings.js`) | OFF |

### 6.4 Logging outside a check-in (P3.8, the log sheet D4b)

| Capability | Calls | Mode |
|---|---|---|
| Log today, yesterday or a picked day, by substrate | §2.2 "Past day" column; `app/overlays.js#openLogSheet(trackerUri?, { date? })` opens `screens/log/LogSheet.jsx`, whose body is picked by substrate (`LogBodies.jsx`, `JournalBody.jsx`; `trackerPageLog.js#logKindOf`): number a day editor, time a session, list the composer, dataset the form, game a finished match | OFF |
| Day already logged: "saving rewrites it" | `editDay` vs `logNumber({ date })`; date ≤ today | OFF |
| Pick a tracker first (the sheet's picker, with its own "didn't load" card) | `trackerPageLog.js#loggableTrackers`: not archived, not connected, not projects (`refusalFor` says why for the rest, `pickerItselfWords` when they are all there is) | |
| From the tab bar's plus, on a phone (P50, D-76): a count goes up by its step, a yes or no is done, each with Undo; anything else opens its own sheet, clock or page; More is the log sheet's picker; Invite friends is `openInvite()` (D-78) | `openAddSheet()` → `screens/add/AddSheet.jsx`: `useTrackers`, `useCheckinConfig`, `useClock`, `useSpaces`; `hooks/logNow.js`: `stepCounter`, `tapToggle`, and for Undo `stepCounter` by the step back, `editDay`, or `clearDay(…, { own: true })` where the day held nothing | OFF |
| Time session entry: day, start, end (past midnight = start day), category, note | `addTimeEntry`, `editTimeEntry`; `utils/timeEntry.js` (`parseMin` accepts `7:30`, `730`, `7h30`; `sessionTimes`, `canSaveSession`); edit with untouched times saves category and note only | OFF |
| List composer: title, body, a word or None, up to 4 photos with alt text | `hooks/useImageDrafts.js`, `uploadEntryImages` (NET) then `addListEntry` or `editListEntry`; `utils/journal.js#composerBlocker` says why it can't save | NET for photos |
| Dataset form: one control per field type, note, photos, repeat from a row | `addRow`, `editRow`; `dataset.js#draftToFields`, `ratingOptions`, `missingRequired`; native select past 12 choices (`SELECT_AT`) | OFF |
| Dataset form with a private column (P8.3, also History's Edit): where its value can't be written here (spaces off: "…which isn’t available here."; an edit before this session read the parts: "…which hasn’t loaded yet.") its input is read only with the reason as its hint, skipped by the required check and "anything to save"; an edit shows the value it holds and keeps it where it is, a new row logs nothing of it. The edit is seeded from the joined row, so you see your private values | `usePrivateInputLocks(t, entry)`; `rowLocks.js` (`unlockedDefs`, `withoutLocked`, `heldDraft`, `seedWith`, `lockedKeys`); `FormBody`'s `locks` (`LogBodies.jsx`, its `LockedField`); `addRow` and `editRow` split (§2.10) | OFF |

### 6.5 Trackers: list and board (P4.1, P4.2)

| Capability | Calls | Mode |
|---|---|---|
| Group by area, the grouping both views open in (D-53), or by check-in (D-13, D-27; `?group=checkin`; `screens/trackers/useTrackersView.js` over `utils/boardGroups.js#groupFrom`, `groupQuery`, and `Trackers.jsx#GroupSelect` over `GROUP_CHOICES`), "In no area", "Not in a check-in" (no heading where it is the only group: no check-in asks a live tracker); an area's trackers in its joined order, so one kept in your personal space draws under it; an area holding only private trackers this device can't draw says why where "Nothing in it yet." goes | `hooks/useTrackerGroups.js` (with `state.folderParts` and `useAreaPartsState()`) over `utils/boardGroups.js#checkinGroups`, `folderGroups(trackers, folders, { withEmpty, parts, privateRead, partsLoading })`; `filterGroups`, `countTrackers` | OFF |
| Each area's heading links to its page (one stop, its own words; the list only, the board's headings stay plain) | `utils/areas.js#areaPath` | |
| One-tap action per tracker | `hooks/useOneTap.js` (§2.2) | OFF |
| Reading per tracker | `utils/boardTiles.js#rowReading`, the live clock's elapsed (`useLiveSeconds`) | OFF |
| A yes or no to do so many times a week, month or year (D-74): "1 of 4 this month" and a slot a time, on the tile, the page's head, the row, Home and the check-in's card (before its day) | `utils/timesGoal.js#timesReading` over `metrics.js#periodProgress`, its words (`timesFigure`, `timesWords`, `timesNote`, `timesStreak`, `timesInWeek`) and `timesSlots`; asked by `boardTiles.js`, `trackerPage.js#heroModel` and `weekStats`, `homeModel.js`, `checkinFlow.js#cardMeta` | OFF |
| Its metrics under the row (P8.2, D-26 B): up to three read-only lines (name, figure, target), then "and 2 more"; none that repeats the row's figure, is broken, or sits on an archived tracker, and none while the entries aren't loaded; on a form with a private column, none reading it until your private parts are read (P8.3, `wait`) | `utils/boardTiles.js#metricLines(t, entries, { now, running, liveSeconds, wait })` → `{ lines: [{ key, label, text, target }], more }` or null, over `trackerMetrics#deriveMetrics` and `trackerPage.js#figureSpec` (`where: 'row'`), `repeatsFigure`, `metricNothingWords`; drawn as `ui/TrackerRow`'s `details` (`screens/trackers/TrackerListRow.jsx`) | OFF |
| Search name and description, empty-search state | `utils/trackers.js#matchesQuery` | |
| Archived trackers reachable (collapsed) | `utils/trackers.js#archivedTracks` | |
| Board tiles and inspector (desktop): each tracker drawn to fit, its goal's progress where the goal runs longer than a week, or as its owner picked (D-58) | `utils/tileViews.js#drawnTile` over `utils/boardTiles.js#tileModel`, `goalTile`, `boardWeek`; `analytics.*`, `deriveGoalStatus`, `charts.js`, `trend.js` (a picture's days); drawn by `shared/TilePicture.jsx` | OFF |
| Edit on the board: every tile a button that opens its pictures, each the tracker's own tile; a pick applies at once (D-58) | `tileViews.js#tileViewOptions`, `pickedView`; `trackers/TileSheet.jsx`; `setTileView` | OFF |
| Dragging a tile to another place in its group while Edit is on, and Move earlier and Move later in its sheet (D-80) | `hooks/useTileDrag.js` over `tileDrag.js#slotsFor`, `nearestPlace`, `edgeScroll`; `trackers/moveTile.js` → `setAreaMembers`, `updateCheckin` or `arrangeTrackers`; `trackerOrder.js#byPosition` in `boardGroups.js` | OFF |
| Custom dashboards as extra boards (D-4); add, edit, reorder, delete charts. A linked board (`?board=<rkey>`) falls back to the default only after a whole load came back without it | §2.21; `utils/dashboard.js#widgetTile` over `charts.js#widgetModel`, `CHARTABLE`; `hooks/useDashboardBoard()` → `{ boards, dashboard, boardUri, setBoard, pending }`, `pending` the reason it isn't shown yet (`wait`, `offline`, `failed`) or null | OFF |
| Share a board or a chart to Bluesky (P6.14): a board from its ⋯ (the public charts' figures, landing on your profile; offered while one may be posted), a chart from its sheet (under the picture; waits while the sheet holds changes) | `openBskyCompose` with `utils/shareBoard.js#boardSharePayload` (composed on the press; `canShareBoard` says whether it is offered), `chartSharePayload`; `utils/og.js` | NET |
| A board's or a chart's post leaves out a chart whose figure reads a column (or a total, or a goal) that isn't public, or a row's private part (P8.3); a board's post names its tracker among those left out. The figure posted is worked out from the rows' public values | `shareBoard.js#chartHeldBack(widget, t, entries)`, `broadcastRows`; the OG card is built from the payload | NET |
| New area on the list grouped by area (`FolderTools.jsx#NewFolderButton`, the sheet `NewArea.jsx`): Start empty (a name) or a template, its trackers as a checklist, all ticked, one you already have joining instead ("You have Water: it joins the area."); Make the area, then its page, no toast. Renaming, the members and Delete are on the area's page (§6.5a) | §2.6; `constants/areaTemplates.js#AREA_TEMPLATES`, `utils/areas.js#templateDraft`; `createArea` or `seedArea`; `app/nav.js#openArea` | OFF |
| Pull to refresh | `refresh()` | NET |
| Empty: no trackers yet, with "Not sure" replaying first run | `openOnboarding()` | |
| Loading skeleton, error with retry, the out-of-date line after a refresh that failed (spec §10.5) | `status`, `error`, `refresh()`; `screens/shared/LoadNotice.jsx#loadNotice({ ...store, total, online, stale })` (`null` when there is nothing to say) | |
| Start the last clock (the legacy Record transport) | **gap**: no screen offers it; `utils/clock.js#armedClockTracker` (running → last used → only time tracker) and the unreferenced `hooks/useArmedClock.js` are kept for it (§7.4) | OFF |

### 6.5b Insights (P26.3, D-51)

`/trackers/insights` (`screens/trackers/Insights.jsx`), the place's third
view, under the same header, search and switch as the list and the board
(`TrackersTop.jsx`, `ViewSwitch.jsx`, `useTrackersView.js`). Everything is
§4.12's, over the store; it reads nothing of its own and writes nothing.

| Capability | Calls | Mode |
|---|---|---|
| The address: `?scope=` (`area:<rkey>`, `checkin:<id>`, `private`), `?period=` (`week`, `month`, `year`), `?at=` (a period gone by, its first day) | `useSearchParams`; `app/nav.js#INSIGHTS_PATH`, `insightsPath({ scope, period })` | |
| Show: Everything, each area, each check-in, Just you | `insights.js#insightScopes` over `useTrackers()`, `areaFolders`, `areaMembersOf` (the areas' private parts joined, `useAreaPartsState`), `useCheckinConfig()`; a personal-space tracker by `parseSpaceUri` and `SPACE_TYPES.personal` | OFF |
| Week, Month, Year, and the arrows | `insightPeriod`, `shiftPeriod`; `useMinute()` | |
| Days you logged, Goals on pace, Check-ins done | `daysLoggedTile`, `goalsTile`, `checkinsTile` over `useCheckinOccurrences()` and this device's times (`useCheckinDevice`, `deviceSettingsFor`) | OFF |
| What changed, a row a tracker, opening it | `whatChanged`; `ui/charts/SparkPair`; `trackerPath`; `TrackerGlyph`, `colorIdOf` | OFF |
| Your week | `weekGrid`; `ui/charts/WeekGrid` | OFF |
| A tracker that reads a private column (P8.3): it waits while your private parts load, and is charted from what this device can read where they can't be | `usePartsState()`, `fieldPrivacy.js#privatePartsHold`, `trend.js#trendReadsPrivate`, `trendBasis(t, { viewer: true })`; `goalHeld` | |
| The foot line, with `SPACE_COPY.notEncrypted` once where private trackers are shown | `insightsFootLine({ anyPrivate })` | |
| The header's search narrows the trackers | `useTrackersView()`; `scopedTrackers(…, query)` | |
| Found in Search and commands: "Insights" under Go to, by its name or trends, charts, stats or analytics (no key, and not listed before a search) | `utils/palette.js`' `PLACES` (`key: 'insights'`, `icon: 'trend'`); `app/nav.js#PLACE_PATHS.insights`; `check-palette` | |
| No trackers (Trackers' empty card), nothing logged yet, loading, a failed load with Try again | `Trackers.jsx#ListState`; `loadNotice`, `useLoadErrorCard`, `useOnline()` | |

### 6.5a An area (P8.4, D-27)

Your own folder's permalink, `/profile/:actor/app.ethogram.folder/:rkey`
(`app/RecordRoute.jsx`, `screens/area/Area.jsx`, `AreaSheets.jsx`); every
call is §2.6's.

| Capability | Calls | Mode |
|---|---|---|
| The head: the name (the h1), the description, one reading line ("5 trackers and 1 challenge"); Back to Trackers grouped by area | `hooks/useArea.js#useArea`; `utils/areas.js#areaReading`; `app/nav.js#useBack(AREAS_PATH, 'Trackers')` | OFF |
| Its trackers in the area's order, as Trackers draws them: the figure this week, the one-tap action, the metrics' lines, a project's progress, an archived one marked | the join (`useArea`'s `drawn`, over `areaMembers` and `useAreaPartsState`); `screens/trackers/TrackerListRow.jsx` with `useTrackerClock` and a ctx carrying `usePartsState()` | OFF |
| Its challenges with their standings, dark until the AppView answers (as Groups and challenges); one that can't be read is "A challenge you joined" or "A challenge that’s gone" | `hooks/useChallengeList.js` items; `screens/groups/ChallengeRow.jsx` (`useChallengeBoard`), `UnreadRow` | AV, PDS |
| Edit (the page's mode): Move up, Move down, Remove with Undo; Add trackers and challenges (a sheet with Trackers' search; a personal-space tracker only while its part can be written) | `useArea`'s `move` (`utils/folders.js#moveMember`), `remove`, `add`, `candidates` (`areas.js#areaCandidates`); `setAreaMembers` | OFF |
| More: Edit details (Name, Description), See insights (Insights on this area, D-51), Open on Trackers, Delete area (a confirm saying its trackers stay; Undo) | `useArea`'s `saveDetails` (`updateFolder`, `cleanDetails`), `deleteArea` (`deleteFolder`, `restoreArea`); `app/nav.js#insightsPath({ scope: 'area:<rkey>' })` | OFF |
| Empty: "Add trackers to this area" with Add | `useArea`'s `drawn`, `model.unavailable` | |
| Private trackers: drawn like the rest, with the lock line and `SPACE_COPY.notEncrypted`; those this device can't draw set aside with one counted line ("1 private tracker hasn’t loaded yet." or "2 private trackers aren’t available here.") | `areas.js#privateMembersLine`, `areas.js#areaPrivateWords`; `useAreaPartsState()` (`reachable && !privateRead`: still loading); `ui/PrivacyNote` | OFF |
| Missing, failed or not on this device yet (rule 9); someone else's folder opens their profile; a handle that didn't resolve | `utils/trackerPage.js#missingState`, `screens/shared/MissingRecord.jsx`, `useLoadErrorCard`; `screens/tracker/Tracker.jsx#isMine`; `useRecordUriState` | |
| A refresh that failed: "This area may be out of date." | `screens/shared/LoadNotice.jsx#loadNotice` | |

### 6.6 A tracker's page (P4.3; also P6.4 to P6.7 for the substrates)

| Capability | Calls | Mode |
|---|---|---|
| Head: glyph and colour, name, the big figure, goal sentence, the main action ("Log <name>") | `utils/trackerPage.js#heroModel`, `mainAction`, `goalRowWords`; `colorIdOf`, `TrackerGlyph` (§1.4) | OFF |
| Goal progress | `deriveGoalStatus`; `goalPeriods` | OFF |
| Log any day with an exact value; quick picks in the foot | §2.2; `openLogSheet`; `trackerPageLog.js#presetWrite` (`TrackerFoot.jsx`) | OFF |
| History: edit and delete past entries, Undo | `trackerPage.js#historyItems`; `entryActions.js#deleteEntry` (§2.3); an entry with photos asks first (`journal/DeletePhotosSheet.jsx`) | OFF |
| Which check-ins ask for it | `trackerPage.js#askedIn` over `useCheckinConfig()` | OFF |
| Number: this week (kept, average, total, best day, pace), the month, day lines with imported and auto flags | `trackerPage.js#weekStats`, `monthModel`, `rowWords` | OFF |
| Its metrics (P8.2, D-26 A): a tile each under the head, before the month (name, figure, period, target, a bar toward an at-least target); rows in the inspector (`compact`); nothing without metrics. One fact, one place: a tile repeating the head's figure is left out, and the month heading's total and the week's rows a tile prints yield to it | `screens/tracker/MetricTiles.jsx` over `trackerPage.js#metricTiles(t, entries, { now, live, skip })` (`trackerMetrics#deriveMetrics`; `skip` is `figureSpec(t, entries, { where: 'head' })`; `live` the running clock's seconds and category), `metricYields(t, tiles)` → `{ monthTotal, weekRows }` (`monthModel(…, { withoutTotal })`, `NumberWeek`'s rows filtered); `ui/Board`, `Tile`, `ProgressBar` (`tone="tint"`), `List`, `ListRow` | OFF |
| Its metrics on a form with a private column (P8.3): your page shows every column and metric; a tile reading a private column waits (a block for its figure) while this session hasn't read your private parts and no row carries one, and where they can't be read on this device it says so with no figure ("Kept in your private space, which isn’t available here.") | `TrackerBody.jsx`: `hooks/usePrivateInputLocks.js#usePrivatePartsHold` (over `fieldPrivacy.js#privatePartsHold`, `store.partsAt`, `privatePartSpace()`), `metricReadsPrivate`; `trackerPage.js#metricTiles(…, { wait, unavailable })` | OFF |
| Time: today's sessions, this week by category, the "Stopped on two devices" card | `utils/timeTracking.js` (`todaySessions`, `weekByCategory`, `liveConflicts`, `conflictChoice`), `useTimerConflicts`, `resolveTimerConflict` (`screens/tracker/time/ReconcileCard.jsx`) | OFF |
| List: entries newest first by day, paged, photos with a viewer | `screens/tracker/journal/Journal.jsx` over `utils/journal.js` (`journalDays`, `JOURNAL_PAGE`, `photoLabel`), `hooks/useJournalPhotos.js`, `resolveImageUrl` (NET) | OFF |
| Dataset: this week's volume vs last week, last session, best, rows by day | `dataset.js` (`lastSession`, `bestByName`, `bestPerField`, `weeklyVolume`, `rowRollup`, `namingField`) | OFF |
| Game: record (played, W-L-D, % won, best), head to head, results, new or resume match, scorecard (opponent, rounds per side, cricket grid, result, discard), wake lock | §2.11; `utils/game.js`, `utils/gameScorecard.js`, `hooks/useGameMatch.js`, `hooks/useCricketTurn.js`; `useWakeLock` | OFF |
| Pace toward a goal (P9.2, D-30): a number tracker's head says the pace in its note ("Since 9 Oct" as its label for a goal counting from a date) and marks the bar where the pace line stands today; after the metric tiles, Pace (At this rate where it agrees with the pace, To get there, Reached; Start again with what it would do, its Undo toast; Add a checkpoint when there are none) and Checkpoints (Reached, to go, Missed by; Add once none is ahead, to `…/edit/goal?add=checkpoint`), each with the goal's figure as its meta where the head doesn't print it (a metric tile printing it left out); the inspector compact; nothing on someone else's tracker or while the private parts are held | `trackerPage.js#heroModel` (`paceNote`, `paceMark`), `goalPlanSections(t, entries, { now })` (`{ pace: { meta, line, rows, again? }, checkpoints, restart, addNext }`), `planFigureSpec`, `goalFigureWords`, `headCarriesGoal`; `TrackerBody.jsx#GoalPlan` (skipped on `project.js#goalPartsHold`; `trackerPage.js#startAgainWrite(t, now)` (`{ goal, said }`, by the page's clock), `trackerStore#setGoal`, `pushToast` with Undo); `ui/SolidHero`'s `progress.mark`, `ProgressBar`'s `mark`, `Section`, `List`, `ListRow` | OFF |
| The pace in a few words (D-30 §10): Trackers' rows, the board's tiles this week, Home's tracker rows, the check-in's card (as before its day) and its summary's answer rows: "on pace", "3 books behind the pace", "past 31 Dec" | `goalPace.js#paceShort`; `trackerPage.js#paceClause`, `paceReading(t, entries, { now, partsState, carriesFigure })`; `boardTiles.js#rowReading`, `tileModel`; `homeModel.js#trackerSubtitle`; `checkinFlow.js#cardMeta`, `answerReading(…, { pace: true })` (`CheckinDone.jsx`) | OFF |
| Project: pace, steps (manual toggle, linked status line), add, rename, unlink, remove, reorder, link a step to a tracker | §2.12; `utils/projectSteps.js` (`stepsModel`, `paceLine`, `linkCandidates`, `linkedTitle`, `finishByWords`), `hooks/useProjectSteps.js` | OFF |
| Running clock: start, stop, category, discard, "running on another tracker: start here" | §2.8; `startClockWithToast`, `stopClockWithToast`, `timeTracking.js#clockModel` | OFF |
| Connected: "Tracked automatically from …", no log actions | `hasConnection` | |
| Archived: "Unarchive to log" | `toggleArchive` | OFF |
| Someone else's tracker (read-only) and Track this too | `hooks/useRemoteRecord` (`getRecordFromPds`, never for space records) → `{ record, status, busy, retry }`, status `idle`, `loading`, `ready`, `missing` (an answer of no), `offline` or `failed` (no answer; `retry` reads again, `busy` meanwhile); `useBlockedBy` holds the page until `known` and fails it closed when `failed` (§3.2); `copyTracker` over `utils/trackerPage.js#foreignCopy` (`screens/tracker/RemoteTracker.jsx`; a space tracker's copy stays in its space, and the copy keeps the metrics). Its metrics head the panel, read only in the viewer's units: `MetricTiles` over `metricTiles`, its entries from `hooks/useRemoteEntries` (§5.7: the owner's `…entry` records off their PDS through `didResolver#listRecordsFromPds`, every page, filtered by tracker, or `POST /spaces/read` in a space), read only when the record carries metrics and never across a block (not until `useBlockedBy` is `known`, nor once a block is); loading, failed, partial and offline each said (`hold`), never read as none. Track this too holds until `useOwnRecords()` is `known` (busy while `wait`; held with its reason, `screens/friends/trackToo.js#TRACK_TOO_WAITS`, when `failed` or `offline`); with a copy (`value.source.uri`) it is "Tracking it", which opens your copy | PDS, AV |
| Someone else's tracker's head: the figure its tile on their profile says ("This week", "32.1 km"), a notes tracker's latest note | `utils/friendsProfile.js#trackerHead` (over `trackerTile`) with `hooks/usePeopleWeek.js` (their public entries this week, `loadUserFeed`), only for a Public tracker outside a space; a project's steps from its record. Held while it loads, four seconds at most; no answer leaves the head as it was (`screens/tracker/RemoteTracker.jsx`) | AV |
| Someone else's form with private or off-your-profile columns (P8.3), and the public page: off-your-profile columns show (it is the tracker's page); a private column's values never, an old row's included; no tile for a metric reading a private input, and no entries read at all when every metric does. Track this too drops the columns' visibility | `RemoteTracker.jsx`: `viewerRows`, `metricShownToOthers` (`metricTiles`'s `hide`); `trackerPage.js#foreignCopy` (`stripForTemplate`) | PDS |
| Signed out (a public page): every tracker, the owner's own included, is someone else's tracker's page, and `/history` the same page. The eyebrow names the owner ("Mira Okafor’s tracker", the handle when there is no name, "Tracker" until the profile answers); no Track this too or its note, no More, no back-row actions, no block dialogs. Back is the owner's profile; a link whose handle no account has offers "What is Ethogram?" in its card unless the back slot is that link. The tab: "<name> · Ethogram" ("Tracker · Ethogram" until it shows) | `screens/tracker/Tracker.jsx#PublicTracker` sends it to `RemoteTracker` before anything asks the store (`AppTracker` is the signed-in page): `useRemoteRecord`, `getProfiles` and `personWords`; `usePublicBack({ href: profilePath(owner), label: 'Profile' })` (the link's actor while it resolves), or null when no account has the handle (`Unresolved`); `useDocumentTitle`; a space is never read (`useSpaceRecord` says `'signedout'`). Its metrics as signed in, through `hooks/useRemoteEntries` (§5.7), never with the owner's pin | PDS |
| Your tracker missing from the store: gone, didn't load, offline, or refused | `missingState(store, online)`; `wasRefused(uri)` (§1.2); `screens/shared/MissingRecord.jsx`, whose `useRefusedCard(uri, active)` claims the refusal (`useClaimRefused`) and dismisses the made toast that New tracker, Duplicate or Track this too passed as navigation state (`madeState(toastId)`) | OFF |
| Trends (P26.2, D-51): under the head and the metric tiles, the range's figures, the range switch, one chart with an axis against the goal, the limit or the average, and the picked bar in words; nothing for a project or under two days | `screens/tracker/Trends.jsx` (`useTrends`, `TrendsSection`) over `trend.js#trendBasis`, `trendModel`; `ui/charts/SeriesChart`; `useReader()`, `useIsMobile()` | OFF |
| The month shaded by how much each day held, the heading's total giving way to the picked day; a yes or no and the inspector keep the ticked month | `MonthSection.jsx` over `trend.js#monthShades`, `dayInWords`; `ui/charts/MonthHeat` | OFF |
| By day of the week | `Trends.jsx#WeekdaysSection` over `trend.js#weekdayModel`; `ui/charts/WeekdayBars` | OFF |
| Keep on a board (the one write): the trend as a chart on a board of yours, a sheet asking which when there are several, a board called Charts made when there is none; never for a tracker in a space | `screens/tracker/KeepOnBoard.jsx`: `trend.js#trendChartDraft`, `dashboard.js#defaultDraft`, `draftFields`, `liveBoards`, `boardCharts`, `BOARD_MAX_CHARTS`; `createDashboard`, `createWidget` (§2.21; the free limits may refuse a board); `boardPath(rkey)` | OFF |
| A trend reading a private column (P8.3): a block while your private parts load; where they can't be read here, what this device can read | `usePrivateInputLocks.js#usePrivatePartsHold`; `trend.js#trendReadsPrivate` | |
| Someone else's trends, signed out too: the same three from their public values (`viewer: true`: no private column, no off-profile value, no notes, no way on); a failed or short read says so with Try again, never an empty chart | `RemoteTracker.jsx` over `hooks/useRemoteEntries.js` (now read for any tracker with a trend, not only one with metrics); `MetricTiles.jsx#FiguresHold` | PDS |
| Keep awake on a live match | `useWakeLock` (`game/GameParts.jsx`); focus mode dropped | |

### 6.6a A workout (P8.5 and P8.7, D-28)

A form with `entryMode: 'workout'` and a `sport` (§1.4); every call is a
form's, through the §4.9 models. Spec §6 "Workouts" has the words.

| Capability | Calls | Mode |
|---|---|---|
| New tracker's tenth kind, A workout ("Runs, rides, swims"), then Sport in step 1 (the six; Next waits: "Pick a sport to continue"), seeding the sport's template (name, default columns, default metrics); the one page the same | `trackerForm.js#KINDS`, `kindOf`, `pickKind`, `pickSport`, `stepBlocker` over `constants/onboardingPresets.js` (`workout-<sport>`) and `trackerDraft.js#draftFromPreset`; `create/Steps.jsx#SportGrid`, `OnePage.jsx`; the typed ideas are `searchIdeas` over `onboardingPresets.js#SEARCH_PRESETS`, which leaves the six templates and `cycling-maintenance` out | |
| Columns: the known ones the sport offers, on and off, fixed words, a unit beside each, each one's Who can see it; no totals, no columns of its own; turning one off in New tracker takes the default metrics it breaks | `trackerForm.js#workoutColumnChoices`, `setWorkoutColumn`; `settings/WorkoutEditor.jsx` (`FieldsEditor.jsx#ColumnWho`) | |
| Counts, By when and Checkpoints under a reach goal that builds over time (P9.2, D-30): Counts (Everything, This year or From a date, a total in all or a count; From's date; This year, P9.4, is 1 January to 31 December with neither date shown, and leaving it puts back what the form held), the date (clearing it keeps the checkpoints' dates), a card per checkpoint (its figure, a date with or without By when, a name with a suggested one, Remove with Undo), Add a checkpoint from where the goal stands now (at most 12; added on open with `?add=checkpoint`), a checkpoint at or past the goal, dated after By when or before the plan's start, or not past one dated before it marked and blocking Save; an edit keeps the cadence and period it doesn't show | `settings/GoalPlanFields.jsx` (in `GoalFields.jsx`, also New tracker's goal step; `TrackerSettings.jsx` reads `?add=checkpoint`); `goalForm.js#formBuilds`, `formCanCountFrom`, `formCounts`, `countsPatch`, `formIsYearly`, `yearDays`, `formStartDay`, `checkpointIssues`, `nextCheckpoint`, `goalFromForm` (`keptShape`); `GoalFields.jsx#startGoal` starts Books' and Films' Reach as this year's (`goalForm.js#yearGoal`); `trackerForm.js#createBlocker`'s `CHECKPOINT_BLOCKER`, `stepBlocker`; `goalText.js#goalClause`, `goalSpan` and `trackerForm.js#goalLineFor` end with "by 31 Dec" or "from 1 Jan to 31 Dec" | OFF |
| Goal: none by default; Reach starts on a weekly distance; a count in the sport's nouns | `trackerForm.js#defaultGoal`, `workout.js#weeklyDistanceGoal`; `GoalFields.jsx#startGoal` | |
| Settings: Sport in Details (re-words untouched default metrics and a cadence not yet logged), "How it's logged" "A workout" (the mode fixed at create), the columns with the form's removal confirm | `trackerForm.js#setSport` (`workout.js#metricsForSport`), `locksFor`, `settingsPatch`; `DetailsFields.jsx#SportField`; `TrackerSettings.jsx`'s confirm over `removedParts`; `updateTracker` | OFF |
| The page: the week's distance and count in the head, the default tiles less those the head says, the month heading's distance and count, Best (Fastest; Longest when no tile shows it), History's one-line rows, "Log a run" and Same again | `trackerPage.js#heroModel`, `figureSpec`, `workoutWeek`, `metricTiles`, `monthModel`, `workoutBestRows`, `historyItems`, `mainAction`; `WorkoutParts.jsx`, `TrackerBody.jsx`, `TrackerFoot.jsx`, `History.jsx` | OFF |
| Someone else's workout and the public page: "What it tracks" in the sport's plural, all its metrics as tiles | `RemoteTracker.jsx` over `hooks/useRemoteEntries.js` | PDS |
| The log sheet ("Log a run" over "This week: 27.5 km"): the day, Distance, Moving time (h:mm:ss, mm:ss or minutes, with its error), the other columns, photos, the note; "Log the run" | `LogBodies.jsx#WorkoutBody`, `LogSheet.jsx`; `dataset.js#rowToDraft`, `draftToFields`, `movingError`; `trackerPageLog.js#logLabel`, `sheetHeading`; `addRow`, `editRow` (§2.10) | OFF |
| The check-in's card: the sport's question and no, the rows as one line each, Same again, Change it first, "Add another run", "Log 2 runs" | `checkinFlow.js` (`questionFor`, `noLabelFor`, `sessionRows`, `footHintFor`, `cardMeta`, `answerReading`), `WorkoutForm.jsx`, `CardInput.jsx`; `addRow` | OFF |
| Trackers' row, the board tile, Home's rows and So far today, the week ledger | `trackerPage.js#workoutRowWords`, `boardTiles.js#tileModel`; `homeModel.js`; `kept.js#weekSummary` | OFF |
| The Friends card, Activity and a profile's tile, from public columns only | `feedService.enrichEntries`; `feedItem.js`, `friendsFeed.js`, `friendsProfile.js` over `broadcastFields` | AV |
| The check-in summary's post line ("Ran 10.2 km in 52:10") | `shareText.js#datasetShareLine` | NET |
| A challenge from a workout clones a workout; Duplicate and Track this too keep the mode and sport | `challenge.js#templateFromTracker`, `joinChallengeByClone`; `copyTracker`, `trackerPage.js#foreignCopy` | OFF |
| Export CSV ("moving (seconds)"), Agent access (the sport), the MCP server (`list_trackers` reports a workout's `entryMode` and `sport`, and its moving column as `unit: s`; `log_row`'s moving seconds) | `exportData.js#trackerCsv`, `agentInstructions.js`, `mcp/src/server.js` | |
| Discover: A workout, its own kind after A form (which no longer lists workouts); a workout's tile line reads "A workout" | `friendsProfile.js#DISCOVER_KINDS`, `matchesKind`, `kindWords`; `hooks/useFriendsDiscover.js`, `screens/friends/Discover.jsx` | AV |
| New area's Running and Cycling templates, after the persona ones ("You have Running: it joins the area.") | `constants/areaTemplates.js`, `areas.js#templateDraft`, `existingForPreset`; `NewArea.jsx` | OFF |

**Routes and Import from a file** (P8.6, D-28; §4.10, spec §6
"Routes"). Anything that isn't a workout with routes reads and writes as
before.

| Capability | Calls | Mode |
|---|---|---|
| Routes in How you log it (settings only): Off, Public (the trim in the reader's units), A private space (where spaces work, with the not-encrypted sentence); the moved note and the unavailable note; not offered in a space or in New tracker | `trackerForm.js#routeChoice`, `setRoutes`, `routesMovedNote`, `routePublicWords`; `WorkoutEditor.jsx`, `WhoFields.jsx#RoutesChoice`; `useTrackerSettings` (`storedRoutes`, `routedCount`, `readyPrivateSpace`), `trackerDraft.js#buildFields`, `updateTracker` over `workout.js#cleanRoutes` | OFF (NET to make the personal space) |
| The page's newest route under the head; a skeleton only while the private parts load and the tracker has an imported row | `trackerPage.js#latestRoute`; `TrackerBody.jsx#RouteHead`, `usePrivateInputLocks.js#useRouteHold` (`fieldPrivacy.js#routeHold`); `RouteFigure` | OFF |
| History's small route on each routed row; an imported row reads "Imported" | `trackerPage.js#historyItems` (`route`, `flag`); `History.jsx` | OFF |
| The board tile's newest route in place of its rows (on a phone a half tile keeps its figure and draws no route, as it draws no rows) | `boardTiles.js#tileModel` (`chart.route`); `BoardTile.jsx` | OFF |
| Import in the head's back row (yours, not archived): the sheet, the files read in a worker, the workouts found with their notes, the one privacy sentence, "Import 3 runs" | `openImportSheet(trackerUri)`; `ImportSheet.jsx`, `useWorkoutImport.js`; `readWorkoutFiles`, `importCandidates`, `importRows`, `importPrivacyNote`; `heldEntryRkeys`, `useRouteWriteState`, `importWorkouts` | OFF |
| The Friends card's and Activity's public route, after the notes | `feedService.enrichEntries`, `feedItem.js`, `friendsFeed.js#cardRoute`; `FriendCard.jsx` (`media`) | AV |
| The summary's route under an answer's reading (yours, a private one too; an import that answered the card, D-19); the post's OG card's coarse line when exactly one shared answer has a public route | `CheckinDone.jsx` (`routeOf`, `broadcastRoute`), `shareText.js#checkinSummaryPayload`, `og.js#ogRouteParam`; `api/og.js` | OFF, NET |
| Your data's JSON (public routes in the entries, private ones in `entryParts`), the MCP server's `get_entries` (a public route's polyline) | `exportData.js`; `mcp/src/atproto.js` | |

### 6.7 Tracker settings (P4.5; the one-page create reuses the rows)

| Capability | Calls | Mode |
|---|---|---|
| Name (max 100), description (1000), emoji, colour, the check-in question | `updateTracker`; `trackerForm.js#questionFor`; the emoji sheet (`screens/shared/EmojiSheet.jsx` over `utils/emojiSearch.js#searchEmojis` and `trackerMark.js#suggestFor`; one press uses it) and the colour sheet (`screens/shared/ColourSheet.jsx` over `utils/customColor.js`), both in `settings/DetailsFields.jsx`; `settingsBlocker` never asks for an emoji (D-37) | OFF |
| Areas (D-27): a checkbox each and New area, ticked through the areas' parts too; none for a tracker in a group's space ("A tracker in a group’s space can’t be in an area."), and for one in your personal space only where its area's part can be written ("Your private space isn’t available here, so this tracker can’t join an area.") | `hooks/useTrackerSettings.js` over `trackerForm.js#folderChoices`, `areaSpaceKind`, `AREA_CHOICE_NOTES`, `areas.js#areasWith`, `canJoinArea` and `privatePartSpace()`; Save through `toggleFolderMember` (the store's split) and `createFolder` | OFF |
| How it's logged (read-only; fixed once you log) | `utils/trackerSettings.js#lockNote` | |
| Amount: unit (max 16), how precise (fixed once you log), quick picks | `updateTracker({ unit, scale, presets })` through `hooks/useTrackerSettings.js` (`trackerForm.js#settingsPatch`; `trackerDraft.js#serializePresets`, `deserializePresets`, `emptyPreset`) | OFF |
| Amount: Measures (Something else or a dimension) and its Unit select, in place of the free-text unit, with how precise beside it (D-54); "Measure as …" for a typed unit the app knows; what it measures fixed once you log, its unit open (spec §6 "Units") | `screens/tracker/settings/InputFields.jsx` (`FieldsEditor.jsx#MeasuresSelect`, `MeasuredUnit`, `MeasureOffer`): `trackerForm.js#draftMeasure`, `setMeasure`, `setMeasureUnit`, `locksFor` (`dimension`); `units.recogniseUnit`, `unitsForDimension`, `pickedUnit`, `DIMENSION_ORDER`; saved as `units.measureFields` (dimension, base unit and scale, a `unitOverride` only when the pick isn't the owner's system's) through `buildFields` and `settingsPatch`, the goal and picks moved with it; going back to Something else removes those keys | OFF |
| Count: unit, each tap, quick picks | `updateTracker({ entry: { ...entry, step } })` | OFF |
| Rating: range (fixed once you log, read as "1 to 5"), step names | `updateTracker({ rating })`; `trackerDraft.js#cleanRating` (at most 16 named steps) | OFF |
| Timer categories: add, rename, remove, reorder, this week's split | `updateTracker({ categories })`; the category rules in `utils/timeTracking.js` (`categoryIssues`, `renameCategory`, `moveCategory`) and `trackerDraft.js#cleanCategories`; `trackerSettings.js#categoryRows` | OFF |
| Choice words | `updateTracker({ vocabulary })` | OFF |
| Dataset fields and rollups (type and precision fixed once you log; at least one field; a number column's Measures and Unit, type and what it measures fixed once you log; a total's dimension inferred) | `updateTracker({ fields, rollups })`; `utils/dataset.js` (`serializeFields(rows, { system })`, `serializeRollups(rows, fieldKeys, fields)`, `inferRollupDimension(expr, fields)`, `FIELD_TYPES`); `trackerForm.js#columnMeasure`, `setColumnMeasure`. Reading the stored tracker again keeps the column rows' ids (`utils/trackerForm.js#keepRowIds`), so a stored change doesn't remount the rows or move focus (games' columns too) | OFF |
| Game settings: what it starts from, against someone, the score columns, the scored column, who wins, who decides the result (format, a cricket scorecard and the scored column fixed once matches exist) | `updateTracker`; `screens/tracker/settings/GameEditor.jsx` over `utils/gameScorecard.js` (`gameLocks`, `resultModes`, `scoreFieldOptions`) | OFF |
| Goal: add, change, remove; last periods; Save only when changed (a measured tracker's or column's target typed in your unit, stored in base) | §2.5; `utils/figureHelpers.js#goalFigure`, `goalTyped` (§4.6) | OFF |
| Metrics (P8.2, D-26 C; after Goal, for an amount or a count, time and a form): add (at most 8), name, what it counts, the category, how, over, a target (at least or at most, typed in your units, starting from the current reading), move up and down, remove with Undo; each row's reading now or why it is broken; a removal that breaks one names it in the confirm. At `/edit/metrics` on another tracker, a note, unless its record already holds metrics (from another app): then the section, each row "This tracker doesn’t take metrics", Remove and no Add (`metricForm.js#metricsSectionOffered`) | `updateTracker({ metrics })` through `hooks/useTrackerSettings.js` (`metrics`, `setMetrics`; `removed.metrics`; `trackerForm.js#settingsPatch` over `trackerDraft.js#buildFields`, which writes `cleanMetrics` with a blank name filled by `suggestedLabel`); `screens/tracker/settings/MetricsSection.jsx`, `MetricsEditor.jsx` over `utils/metricForm.js` and `utils/trackerMetrics.js` (§4.5); a precision, a measure, a column or a total that moves the main goal's figures moves the metrics' targets too (`trackerForm.js#setPrecision`, `setMeasure`, `setColumnMeasure`, `setColumns`, `setTotals`), and How it's logged changing to yes or no or a rating drops them (`metricsOnInputSwitch`); connecting re-writes a target on the amount out of its base unit (`hooks/useConnectionEditor.js`, `adoptConnection(c, fields)`) | OFF |
| A form column's Who can see it (P8.3, D-26; after Required in each column's card): Public, Off your profile and A private space, never more visible than the tracker (an unlisted tracker offers two; with one choice, or in a space, none), A private space only where spaces work and with the not-encrypted sentence; a changed column holding rows says where their values stay and what editing one does, by its direction ("The 15 rows already logged keep their Distance in the public record. Editing a row moves its Distance to your private space." into A private space; "… keep their Heart rate in your private space. Editing a row puts its Heart rate in the public record." out of it; "Rows already logged keep their values where they are." between Public and Off your profile); a private column where spaces don't work is marked unavailable. A Save that makes a column private first makes your private space | `settings/WhoFields.jsx#ColumnVisibility` in `FieldsEditor.jsx`'s `Column` (`privacy`, `storedVisibility`, `loggedRows`, passed by `InputFields.jsx#KindConfig`), its words from `trackerForm.js`: `columnChoiceWords(id, chosen)` (each card's), `columnMovedNote(from, to, { rows, name })` (its three sentences with `from` the column's stored visibility, FieldsEditor's `stored`, and `rows` its `loggedRows`, `locks.count`) and `COLUMN_UNAVAILABLE_NOTE`, asserted by `check-tracker-form`; `trackerForm.js#COLUMN_VISIBILITY`, `columnVisibilityChoice`, `pickColumnVisibility` (§4.7); `hooks/useTrackerSettings.js` (`form.privacy`, `form.storedVisibility`, `readyPrivateSpace` → `ensurePersonalSpace`); `updateTracker({ fields })` (`cleanFieldPrivacy`) | OFF, NET for the space |
| A metric's reading line (P8.3): on a form whose columns have a visibility, each open metric says what makes it public or private | `MetricsEditor.jsx` over `metricForm.js#metricPrivacyLine` (`fieldPrivacy.js#metricVisibilityWords`) | |
| Who can see it (Public, Off your profile; a space shows the not-encrypted sentence and locks it) | `setVisibility` | OFF |
| Who can like and reply ("Likes and replies from": one of the five modes, your default marked; choosing a narrower one says the likes and replies it has stay) | `updateTracker({ engagement: engagementToSave(mode) })` | OFF |
| Auto-share to Bluesky: on, trigger, every N (1 to 365), include the figure, message (max 200), preview; space and connected show why not | §2.19 | OFF write, NET post |
| Auto-tracking: source, counts, field, filters, suggest fields, preview, import past, backfill now, disconnect | §2.13; `hooks/useConnectionEditor.js`, `hooks/useConnectionForm.js` | NET |
| Spec text and copy spec | dropped with paste-a-spec (`utils/spec.js` is unreferenced, §7.4) | |
| Duplicate (stays in the same repo; keeps its metrics and its columns' visibility) | `copyTracker(substrate, value, undefined, { space: spaceOf(t) })`; a health one asks first outside a space (`askWhoCanSee`, D-35) | OFF |
| Archive, unarchive | `toggleArchive` | OFF |
| Export CSV or JSON (disabled with no entries; a measured CSV in the exporter's units, the unit in its column head; the JSON as stored). With private fields (P8.3) the CSV has every column (the joined rows) and the JSON lists each entry's public record, with the private parts in `parts` by rkey | `exportTrackerCsv`, `exportTrackerJson` (over `exportData.js#trackerJsonDocument`), `downloadFile` (`settings/MoreSection.jsx`) | |
| Delete, saying how many entries go with it (and their private parts, P8.3) | `deleteTracker` | OFF |
| Hidden or listed on Mark | dropped (Mark is gone) | |

### 6.8 New tracker (P4.4)

| Capability | Calls | Mode |
|---|---|---|
| Pick what it tracks (count, amount, yes or no, rating, timer, notes, pick a word, rows, a workout and its sport (§6.6a), scores, steps, from another app) | `utils/trackerForm.js` (`KINDS`, `kindOf`, `pickKind`, `searchIdeas`, `draftFromIdea`) over `PRESET_CATALOG` and `trackerDraft.js#NOTE_PRESET`; the typed ideas are `searchIdeas` over `constants/onboardingPresets.js#SEARCH_PRESETS` (every preset but the workout templates and `cycling-maintenance`); under the kind picked, that kind's ideas (D-60: `ideasForKind`, `kindIdeasTitle`, the first `IDEAS_SHOWN`, then `moreIdeasWords`), each row's line `ideaLine(preset, { now, kind: false })` | |
| Name with a placeholder per kind | `trackerDraft.js#namePlaceholder` (`connectionForm.js#namePlaceholderFor` for another app) | |
| From another app's details: From your other apps (D-45), a radio group above Where it counts from; a press fills the source, its condition, and the name, unit and emoji where untouched; Books and Films turn the draft into that kind | `settings/ConnectionFields.jsx#SuggestedSources` over `hooks/useAppSuggestions.js`; `appSuggestions.js#draftWithSuggestion(draft, s, before)`, `draftMatchesSuggestion`, `shownSuggestions`; `trackerForm.js#pickKind` | PDS |
| Build or break a habit (seeds the default goal) | `trackerForm.js#setPolarity`, `trackerDraft.js#withDefaultGoal` | |
| Per-kind setup (the §6.7 rows), game templates (darts, racket, cards, golf; cricket mode) | `constants/gamePresets.js#GAME_TEMPLATES` | |
| An amount's Measures and Unit, and a form column's, as in §6.7; a draft is measured by `config.dimension` + `config.unitPick` (a column row by `dimension` + `unitPick`), its free-text unit and scale kept hidden; a free-text draft gains no key | `trackerForm.js#draftMeasure`, `setMeasure`, `setMeasureUnit`, `setColumnMeasure` (a goal on the column moves with it, and so does a goal on a total whose inferred dimension it changes); written by `trackerDraft.js#buildFields(draft, { system })`. Presets and first-run ideas that measure (a run's distance, a weight, a harvest) name a dimension and a metric unit, and build in the owner's unit (`constants/onboardingPresets.js`, `utils/firstRunIdeas.js`) | |
| Project steps, linked steps, due date | `trackerDraft.js#serializeMilestones`, `projectSteps.js#linkCandidates`; linked targets need a goal and the same repo | |
| Emoji and colour, from the name until picked by hand (D-77) | `hooks/useCreateTracker.js` over `trackerMark.js#wearMark`, `hooks/useSettled.js`; `form.pickMark` from the same two sheets as settings (`settings/DetailsFields.jsx`). `createBlocker`'s `EMOJI_BLOCKER` can't come up here any more; the iOS app still asks by it | |
| Description, the check-in question | `settings/DetailsFields.jsx` | |
| Where it's saved (public or a space; fixed at create) | `useSpaces`, `ensurePersonalSpace` (NET) | |
| Who can see it, who can reply, its areas (as in settings: none headed for a group's space, one headed for your private space only where an area's part can be written), which check-ins ask for it | default from `getDefaultVisibility()`, none for a health tracker or a workout's heart rate (`healthData.js#isHealthDraft`, `askHeart`; `trackerForm.js#createBlocker`'s "Pick who can see it to continue", D-35); `trackerForm.js#VISIBILITY`, `folderChoices` with the destination's kind (`hooks/useCreateTracker.js`: `spaceKind`, `partWritable`) | |
| A form column's Who can see it (P8.3), as in §6.7, read against the tracker's Who can see it as chosen (nothing while it is A private space); Create makes your private space first when a column is private | `hooks/useCreateTracker.js` (`form.privacy`: `{ visibility, inSpace, privateOffered }`; `trackerForm.js#privateColumns(draft)`, `useTrackerSettings.js#readyPrivateSpace`); `buildFields` writes it through `serializeFields(rows, { withVisibility })` | NET for the space |
| Goal step | `utils/goalForm.js`, `hooks/useGoalForm.js` | |
| Auto-track a collection, with optional import | §2.13 | NET |
| Paste a spec | dropped (`utils/spec.js#parseSpec` and `trackerDraft.js#draftFromSpec` have no screen caller) | |
| Live previews and a summary line | `create/Preview.jsx`: `trackerForm.js#previewModel`, `autoPreviewTile`, `goalLineFor`; the glyph from `draftAsTracker(draft)`; a tracker's settings pass `live` (`hooks/useTrackerSettingsPreview.js`: `boardTiles.js#rowReading`, `metricLines`, `tileViews.js#drawnTile`), so the row carries its metric lines as the list does (P8.2, D-26 B) | |
| Why Create is disabled | `trackerForm.js#createBlocker`, `stepBlocker` (it asks `connectionForm.js#connectionBlocker`) | |
| Create, put it in its areas (`canJoinArea`), add to check-ins, refresh or import a connection | `hooks/useCreateTracker.js` over `useTrackerDraft`: `createTracker`, `toggleFolderMember`, `toggleCheckinTracker`, `refreshConnection` or `backfillWithFeedback` | OFF, then NET |
| "Set everything on one page" (`/trackers/new/all`, `create/OnePage.jsx`) | the §6.7 rows over a draft | |

### 6.9 Friends (P5.1)

| Capability | Calls | Mode |
|---|---|---|
| Following, All, Discover: the view last pressed, remembered on this device, and All for a Following with nothing logged in three days or nobody followed (D-65), never saved and never on a failed, offline or dark read | `hooks/useFriendsScope.js` (`tracker-friends-scope`) over `friendsFeed.js#quietFollowing`, `newestTime`, `standInWords` (`QUIET_DAYS`); known as the page opens from `useOwnGraph('follow')` and the page of Following Home kept (`feedService.keptFollowing`, `useFeed.js#followingKey`, five minutes), else told by Following's first read; `hooks/useFriendsFeed.js` over `useFeed` (`loadFollowingFeed`, `loadGlobalFeed`); `hooks/useFriendsDiscover.js` (`loadDiscoverTrackers`, caught) | AV |
| Card: who, check-in and time, logged items on their tints, notes on their tracker | `FeedItem`; `utils/friendsFeed.js` (`clusterItems`, `cardWords`); grouped by check-in, else by sitting, a line for each log of a tracker logged twice in one (§3.15) | AV, PDS |
| A form's row on a card prints only its public columns (P8.3): an off-your-profile or a private column is absent, whatever value the row holds | others' items through `feedService.js` (`feedItem.js#broadcastItemFields` over the tracker's `#field[]`); your own through `feedItem.js#myFeedItems` (`broadcastValue`); `friendsFeed.js#rowWords` (`fieldOnBroadcast`) | AV, OFF |
| Like and unlike with your tap counted at once | `likeSubject`, `unlikeSubject`, `likeCountWithLocal` | OFF |
| Replies (inline on desktop): read, post, keep yours until indexed | `readEngagement`, `postComment`; `hooks/useThread.js` | AV, OFF |
| A press on a chip, a note or a route opens what was logged as a sheet (spec §6 "What a friend logged", D-62): the log in full, the tracker (its week where that says more), the card's like and replies, Track this too; nothing that writes signed out | `screens/friends/LoggedSheet.jsx` over `friendsFeed.js#cardLog`, `friendsProfile.js#discoverDetails`, `weekAddsUp` and `trackerHead` (the week from `hooks/usePeopleWeek.js`, asked as it opens); `FeedThread` (`hooks/useThread.js`: the replies you post are heard by every thread of the same entry); `screens/friends/TrackTooFoot.jsx` → `trackToo.js#trackThisToo` | AV, OFF |
| Engagement gate and its reason | `canEngage`, `loadRelationship` when `needsOwnerEdge`; `friendsFeed.js#cardGate` | AV |
| Older activity | paging by `indexedAt`; `useFeed` and `useFriendsFeed` return `failed` (the first page) and `moreFailed` (an older one) | AV |
| Pull to refresh | refetch (`hooks/useFriendsPull.js`) | AV |
| You follow nobody: people search with Follow | `useActorSearch`, `followUser` | PDS, OFF |
| Discover: search, filter by kind, popular or recent, Track this too (held as on a tracker's page, §6.6), report; a tile's emoji, name and kind ("An amount"), and nothing of its goal, description or figures; a press on it opens its sheet (`screens/friends/DiscoverSheet.jsx`): the description, Kind, Goal, how it is set up, Whose it is (their profile) and Track this too | `loadDiscoverTrackers`, `utils/friendsProfile.js#discoverTile` (over `kindWords`) and `discoverDetails` (over `trackerPage.js#goalRowWords`), `screens/friends/trackToo.js#trackThisToo`, `openReport` | AV |
| Your own items while the AppView is dark | `hooks/useFriendsFeed.js#useOwnItems` over `feedItem.js#myFeedItems` (public, non-space entries; `includeUnlisted` keeps the rest), merged with `friendsFeed.js#mergeOwnItems` | OFF |
| Your own logged entry: Public or Off your profile (off says so with Undo), delete with Undo | `setEntryVisibility`, delete per §2.3 | OFF |
| An entry of yours deleted or taken off your profile leaves the feed at once, whatever the AppView still answers; Undo brings it back (spec §10.59) | `feedItem.js#ownRowGone` over the store's trackers and entries and `state/deletedHere.js` (`useDeletedHere`: the public records this page deleted this session and hasn't put back, told by `trackerStore#enqueueOps` through `noteWrites`; in memory only, cleared at a sign-out), applied to the AppView's rows in `hooks/useFriendsFeed.js` before `mergeOwnItems`, and to the card's other entries carried to the activity page | OFF |
| A card that leaves closes up and one that arrives among the cards shown, or comes back, opens; never the first draw, an older page or a card re-keyed over the same entries | `ui/Presence` and `usePresence` (`ready: feed.settled`, a card's parts its entries' URIs) over `utils/listPresence.js#presentRows`, `settleRow`; `screens/friends/useOlder.js` skips a row still closing | |
| Activity permalink `/activity/:did/:rkey` (cold: entry, its tracker, profile from the PDS; a form's row its public columns only, P8.3: `feedItemFromRecords` through `broadcastItemFields`) | `feedItem.js#feedItemFromRecords`, `hooks/useActivityItem.js` → `{ uri, item, loading, failed, busy, retry }`: a cold read tied to its entry, loading until it answers, `failed` (no answer: Try again, read again once back online) told apart from gone (`utils/trackerPage.js#remoteReadFailure`); `getRecordFromPds` ×2, `getProfiles` beside the first; the page asks for the thread's likes and replies beside it too (`hooks/useHeadStart.js`, `beginEngagement`), drawn only under the card | PDS, AV |
| Signed out, the activity page (a public page): the card and its replies read only, no Like, reply field, privacy sentence or More on the card or a reply; the replies are a figure there too, since the thread is always open; "No replies yet." only once the AppView has proven live. Back is the owner's profile (none when no account has the handle, and its card then offers "What is Ethogram?"). The tab: "<h1> · Ethogram" | `FriendCard` with `mod={null}` and `replies: { count, readOnly: true }`, `FeedThread` (its signed-out branch, `useFriendsAppView().live`); `usePublicBack({ href: profilePath(owner), label: 'Profile' })` (the permalink's actor until it resolves); `UnresolvedLink`'s `action`; `useDocumentTitle` | PDS, AV |
| Share one tracker or one log (P19.7), from its three dots: `screens/shared/shareItems.jsx` | `utils/recordShare.js` (which have a card, the words, `entryShareName`), `friends/share.js#trackerLink`, `entryLink`, `shareLink`; a card of several, `friends/ShareSheet.jsx` | |
| Invite: the Invite sheet (D-78) | `app/overlays.js#openInvite`; the link is `friends/share.js#inviteLink`, shared by `shareLink`, a not-here profile's Invite them too | |
| Dark state copy ("Not switched on yet") | `useFriendsAppView()` (§3.1): an empty answer is a fact only once the AppView is proven live | |
| "You follow them on Bluesky" (DD5, D-56): the rail card, a phone's row, their sheet, Follow all, and the line in a Following feed with nobody in it, or over the All that stands in for it; nobody left to offer while your Bluesky follows count here (D-36) | `hooks/useFriendsBluesky.js` (§3.18), `friends/BlueskyCard.jsx` (`BlueskyCard`, `BlueskyRow`, `BlueskyNone`), `friends/followAll.js` → `setBskyGraph` | PDS, AV, OFF |
| Groups and challenges strip, and the featured challenge ("214 people in, including Jonas") | `hooks/useFriendsGroups.js` (`useHomeChallenges`, `useFeaturedChallenge`, `utils/friendsGroups.js#challengeEntries`, `featuredFromDiscovery`); `friends/GroupsStrip.jsx` on `useChallengeBoard` | OFF, AV |
| A failed read says so, with Try again | `screens/friends/ReadFailed.jsx` (the feed, an older page, people search, a thread, notes, notifications, a challenge's board, a group's standings, challenges and members), `useRetryFocus` | AV |

### 6.10 Someone's profile (P5.2)

| Capability | Calls | Mode |
|---|---|---|
| Resolve `:actor`; a lookup nothing answered is "This profile didn’t load" with Try again, never an account that is gone | `hooks/useResolvedDid.js#useResolvedActor` (`resolveHandleToDid` for a handle), `MissingRecord` | PDS |
| Head: avatar, name, bio (custom profile wins field by field), level and flair, supporter badge | `getProfiles`, `getRecordFromPds(did, TRACKER_COLLECTIONS.profile, 'self')`, `effectiveProfile`, `useUserLevel`, `loadSupporterSet` | PDS, AV |
| Follow, followers and following counts and lists | `followUser`; `loadFollowCounts`, `loadFollowerDids`, `loadFollowingDids`, `getProfiles` (the counts leave out the accounts either side of a block with you, as the lists do, and a list is read only on its own page; your own following = `follows.length`) | AV |
| Activity, paged; cards grouped by check-in | `loadUserFeed`; `useFriendsOccurrences` (§3.15) | AV, PDS |
| Their week and check-in streak (the streak only when their `preferences.showStreak`) | `hooks/usePeopleWeek.js` (their week and a list's latest note from `loadRecentEntries`, AV), `hooks/usePeopleStreak.js` (their check-ins off their PDS); `utils/friendsProfile.js` (`trackerTile`, `bestStreak`, `streakWords`) | AV, PDS |
| Their form rows on the Check-ins tab and the tiles: public columns only (P8.3) | `loadUserFeed` and `loadRecentEntries` items through `feedItem.js#broadcastItemFields`, `entriesFromItems` | AV |
| Their public trackers, Track this too; a press on a tile opens Discover's sheet of what it tracks (§6.9), without Whose it is | `loadPublicTrackers`; `screens/profile/PublicTiles.jsx` over `screens/friends/trackToo.js#trackThisToo` (§3.4); `screens/friends/DiscoverSheet.jsx` (`showOwner={false}`) over `friendsProfile.js#discoverDetails` | AV, OFF |
| Invite to a challenge | the challenge create flow with the invitee | |
| Someone who isn't here yet (D-56): the head without level or counts, and one state in place of the tabs, with Invite them | `useUserProfile`'s `here` (`friendsService.loadAccountHere`, their own host's `describeRepo`; null says nothing), `utils/friendsBluesky.js#notHere`, `notHereWords`; `friends/share.js#inviteLink` | PDS |
| Report, block, unblock; blocked state hides everything. Someone who blocked you: "This profile isn't available", and nothing of theirs but who they are is read until the block read has answered; a block read that failed holds every part on its failed state, with Try again | `openReport`, `blockUser`, `unblockUser`, `blocks`; `useBlockedBy(viewerDid, owner)` (§3.2) | OFF, BFF, AV |
| Open on Bluesky, or Open in the app picked (the More menu; D-72) | `hooks/useBskyApp.js` for its words, `app/bluesky.js#openOnBluesky({ kind: 'profile', did, handle })` | |
| Load all of it in one place | `hooks/useUserProfile.js` (each part lands on its own: `waiting: { profile, counts, feed, trackers, people }` and `failed`, the same but the head; only what the tab or the list draws is read, and behind the tiles the first page of Check-ins, the next tab; `retry()` reads what failed, and the head; `olderFailed`), `hooks/useProfiles.js` | |
| Signed out (a public page): the same reads, with no viewer, so no block applies. No Follow in the head or on the people lists, no Track this too and no tile menus (the loading tiles take a bare tile's height), More holds only Open on Bluesky ("More for Mira Okafor: open on Bluesky"), and Share moves up beside it. The Check-ins cards read only: the likes a figure, Replies still opens the check-in on a phone and the read-only thread inline on desktop. A tab press replaces the address. Back pops when pushed; opened cold it is the landing's link on a phone and none on desktop. Your own DID or handle is just a profile. The tab: "Mira Okafor · Ethogram", "Followers · Mira Okafor · Ethogram", "Can’t find this account · Ethogram" | `useBlockedBy(null, owner)` (known at once); `FollowButton` draws nothing; `PublicTile` has no action, `.tileSkeletonsBare`; `FriendCard` with `mod={null}`; `TabLink` with `replace` (carrying `FIRST_OF_VISIT` when not pushed); `usePublicBack(null)`; no `isMe` without a session; `useDocumentTitle` | PDS, AV |

### 6.11 Groups and challenges (P5.3, P5.4, P6.10)

| Capability | Calls | Mode |
|---|---|---|
| List: all, mine, joined; lifecycle, what it ranks, goal, window, days left, your standing, your tracker | `hooks/useChallengeList.js`, `useGroupRows` and `useGroupBoard` (`hooks/useGroups.js`); `challenges`, `participations`, `getRecordFromPds` for joined, `rankDescriptor`, `challengeSelfProgress`; `challengeView.js`, `groups.js` | OFF, PDS |
| A challenge: head ("Public challenge · 214 people"), your standing and pace, the field | `useChallengeRecord`, `challengeSelfProgress`, `useChallengeBoard` (public standings §3.17, groups `useSpaceLeaderboard`), `useChallengePeople` | OFF, AV, NET |
| Join: your compatible tracker by default, or a copy (D-3); offered only once `useOwnRecords()` is `known` (else whether you're in it isn't known) | `joinChallenge`, `joinChallengeByClone`, `compatibleTrackers` | OFF |
| Private fields (P8.3): a tracker whose counted column or total is private isn't offered to join; one already counting whose column went private stops, with no figure and "Heart rate is private now, so Ride doesn’t count here."; Start something together counts a form's rows, never a column; a template never carries a column's visibility | `compatibleTrackers` over `fieldPrivacy.js#challengeCountProblem`; `challengeProgressFor`'s stopped status and `challengeStoppedWords` (`Challenge.jsx`); `challengeView.js#heroReading`, `groups.js#standingFor`, `boardSelfValue` and `friendsGroups.js` read no figure from it; `stripForTemplate` in `challenge.js#buildTemplate` and the store's `joinChallengeByClone` | OFF |
| How it’s going (P26.4, D-51), above the standings once it has started: everyone's running total against the pace, the picked day read out; yours from this device, a public challenge's leaders from the index, a group's from its members' repos; you alone while the others can't be read, said so | `screens/challenge/HowItsGoing.jsx` over `hooks/useChallengeLines.js` (`challengeLines.js#linesMeasure`, `memberDays`, `indexDays`, `linesMembers`; `challengeService.loadChallengeDays`, §3.17; a group's rows carry `days` from `useSpaceLeaderboard`) and `challengeLines.js#challengeLines`; `ui/charts/LinesChart`; `friends/ReadFailed.jsx` | OFF, AV, BFF |
| Against the pace, under each standings figure | `challengeLines.js#paceStandings` → `groups.js#boardRows(…, { notes })` → `ui/Standings`' `note` | OFF |
| Together, on a group's challenge: the total between you, who logged each day this week | `challengeLines.js#togetherModel`; `ui/charts/WeekGrid` | BFF |
| A yes or no won on days counts with any other tracker of yours (D-67): Another of your trackers, a card holding a Select | `challenge.js#dayTrackers`; `groups.js#joinModel`, `countModel` (`OTHER`, `pickedTracker`, `cardOf`, `pickOn`); `screens/challenge/DayTrackers.jsx` | OFF |
| Once it has ended (D-67): Final standings, who won, your line; Do it again, for whoever was in it or made it, where a challenge can still be started there | `groups.js#resultNotes`, `resultLine`, `gapWords(…, { over })`; `screens/challenge/AgainSheet.jsx` over `utils/challengeAgain.js`, `hooks/useStartGroups.js`; `createChallenge`, `joinChallenge`, `joinChallengeByClone` | OFF |
| Leave, edit (owner), delete (owner) | `leaveChallenge`, `updateChallenge`, `deleteChallenge`; `utils/challengeEdit.js` (`editModel`, `editFields`, `leaveModel`, `othersJoined`) | OFF |
| Invite on Bluesky (public) or add members (space) | `shareText#challengeInvitePayload`, `resolveDidToHandle`, `openBskyCompose`; `addMember` | NET |
| Invited people with their level | `resolveDidToHandle`, `useUserLevel` | PDS, AV |
| Notes on a challenge | `hooks/useChallengeNotes.js`: everyone's from the AppView (`readEngagement`, public; begun with the board and the count while the challenge's record is read, `hooks/useHeadStart.js`) or across the group (`readAcrossMembers`, space), yours at once (`postComment({ subjectCollection: TRACKER_COLLECTIONS.challenge })`); `utils/groupsNotes.js` | OFF, AV, BFF |
| Report a challenge | `openReport` | BFF |
| Create from a tracker or from scratch; name, emoji, description, dates, where it runs, invitees, visibility; then compose the invite | `groups/NewChallenge.jsx`: `utils/groups.js#challengeFields` (over `challenge.js#templateFromTracker`), `draftBlocker`; won on days, `winPatch` (its dates too), `draftStreak`, `datesNote`, `tooShort` (D-67); `createChallenge`; `useActorSearch` | OFF |
| Units: a scratch amount's Measures (no Unit, no precision; the target typed in your unit); a template carries `dimension` (copied from a measured tracker), never a pin; every figure in the viewer's units | `groups.js#challengeUnit`, `metricTarget`, `challengeView.js#readingFormat`; `units.recogniseUnit` for the offer; `compatibleTrackers` matches on dimension (§2.14) | OFF |
| Groups: New group (`/friends/groups/new-group`, `createGroupSteps`); a group's page (`?group=`): members add and remove, delete the group, name one never named, the group total without a target (D-9) | §2.20; `groups/GroupPage.jsx` (the whole list in `GroupMembers.jsx`) over `hooks/useGroups.js#useGroup`, `useGroupBoard`, `addMember`, `removeMember`, `deleteGroup`, `nameGroup`, `utils/spacesView.js` | NET |
| Bound tracker not public: making it public doesn't publish its past entries | §2.3 note | |
| Signed out (a public page, both addresses): the hero, Standings (honest while the AppView is dark), the people it invites and the invite-only line, the notes read only (no field, no per-note More, no line under them). No Share, More, sync words, foot, Invite or "Join it to add a note.", and none of its sheets. On a phone the page no longer fills the screen (the public foot follows it); on desktop a rail holding only Invited takes that card's heading as its name. A challenge that can't be shown offers "What is Ethogram?" (left out where the back slot is that link) in a visitor's words, never Remove; one in a space says it can't be shown. The tab: "<name> · Ethogram" ("Challenge · Ethogram" until it shows) | `useChallengeBoard`; `Notes` (`poster` false); `JoinSheet`, `InviteSheet`, `EditSheet` and the confirm sheet not mounted; the maker's `useProfiles` read (only for Report's words) skipped, and the loading test doesn't wait on the store; `.screen` dropped; `usePublicBack(null)` handed to `SolidHero` as it comes; `Unavailable`, `UnresolvedLink`; `useChallengeRecord`'s `members`; `useDocumentTitle` | PDS, AV |

### 6.12 You and settings (P5.5 and Phase 6)

| Capability | Calls | Mode |
|---|---|---|
| Profile head, edit profile (picture, name, About you, import from Bluesky) | `effectiveProfile`, `saveProfile`, `uploadBlobImage` (NET), `importBskyProfile` (NET); `hooks/useProfileDraft.js` (`you/EditProfile.jsx`) | OFF, NET |
| Your own supporter badge beside your name (a mark; a press opens what it means, `openSupporter`) | `hooks/useSupporters.js#useIsSupporter`, `useSupportInfo` | AV, BFF |
| You's head (D-63): a profile's own, with your level (private spaces included), your streak only when you show it, Edit profile, Share, and Settings and Notifications beside the picture; the tab is a query (`app/nav.js#youPath`) | `screens/profile/ProfileHead.jsx`; `useLeveling`, `friendsProfile.js#levelChip`, `streakWords`, `friends/share.js`, `useUnreadCount` | OFF, AV |
| You's Trackers: your public trackers as a profile's tiles, each opening its page, and how many aren't shown and why | `friendsProfile.js#ownPublicTrackers`, `trackerTile`, `notShownWords`; `screens/profile/PublicTiles.jsx` (`href`) | OFF |
| You's Check-ins: your public check-ins from the store, at once and offline; likes, replies and a check-in from another device from the index; Show older by count | `hooks/useYouFeed.js` over `useFeed('own')` (`loadUserFeed`), `feedItem.js#ownRowGone`, `friendsFeed.js#ownWindow`, `OWN_PAGE`; `screens/profile/CheckinList.jsx` | OFF, AV |
| You's Badges: the level card with your check-in streak (said once: not here when the head says it), badges, the badge you wear | `useLeveling`, `hooks/useYouStreak.js`; `utils/youSettings.js#levelCardProps`, `badgeGallery`, `streakNote`, `wornBadge` | OFF |
| The check-in summary: what it earned ("36 XP", "140 to level 8"), under the streak; nothing when it earned nothing (D-46) | `CheckinDone.jsx`: `leveling.js#checkinXp`, `youSettings.js#earnedWords`, `useLeveling` |
| Achievements: level, XP to next, badges, equip, how XP was earned | `useLeveling`, `youSettings.js` (`levelCardProps`, `badgeGallery(earnedIds, equipped, stats)`, `xpRows`, `reachedCut`, `xpDifferenceWords`), `equipBadge`, `BADGES`; someone else's level words `levelText.js#levelWords` | OFF |
| Followers and following, under the name and handle, each linking to `/profile/<you>/followers` or `/following` | `hooks/useYouFollows()`: following is `follows.length` (a 0 only once `useOwnRecords()` is `known`); followers is `loadFollowCounts` less `loadFollowerDids` in the block set, printed only once the AppView is proven live or the count is above 0, else the bare noun | OFF, AV |
| Notifications: list by day, mark all read, open the subject, unread badge (P6.11) | §3.5; `utils/notifications.js` (`targetFor`, `groupByDay`), `utils/youNotifications.js` | AV |
| Leaderboard (P6.16) | `hooks/useLeaderboard.js` (`loadLeaderboard`, `getProfiles`; `failed`, `settled`) | AV |
| Check-ins · N (spec §10.9), pause check-ins | §6.3 | OFF |
| Default visibility (D-6) | `setDefaultVisibility` | OFF |
| Who can like and reply by default; apply to all | `setDefaultEngagement`, `applyEngagementToAll` | OFF |
| Show my streak on my profile (D-10) | `setShowStreak` (`preferences.showStreak`, D-16) | OFF |
| Keyboard shortcuts on or off (spec §8) | `checkinDevice.setKeyboardShortcuts` (this device, D-17) | device |
| Theme: System, Light, Dark | `hooks/useSettingsTheme.js`: `setTheme`, `savePreferences({ theme })` | OFF |
| Units: Metric (km, kg, °C) or Imperial (mi, lb, °F); the device's region selected until chosen, nothing written until then (D-24, spec §10.15) | `settings/SettingsRows.jsx#UnitsSheet` (ChoiceSheet's look; until chosen, a press on the shown default, by click or Space, writes it): `utils/youSettings.js#unitsOf(preferences)`, `unitsWord(system)`, `unitsChoices()`; `setUnits(system)` (`preferences.units`, §2.16) | OFF |
| Time format: 12-hour ("8:30 PM") or 24-hour ("20:30"); 12-hour until chosen (D-64, spec §10.74) | `settings/SettingsRows.jsx` (ChoiceSheet): `utils/youSettings.js#timeFormatOf(settings)`, `timeFormatWord(format)`, `timeFormatChoices()`; `setTimeFormat(format)` (§2.16) | OFF |
| Bluesky app: Ask each time, or one of the list (D-72, spec §10.84) | `app/overlays.js#openBskyApps()` → `screens/bluesky/AppSheet.jsx`; `utils/bskyApps.js#bskyAppWord`, `bskyAppChoices()`; `setBskyApp(id)` (§2.16) | OFF |
| Haptics (where supported) | `setHaptics`, `isHapticsSupported` | OFF |
| Blocked accounts (a row's shape while a snapshot's load is on its way and it holds no blocks; "Your blocks didn't load" after a failed load) | `graph.blocks`, `getProfiles`, `unblockAccount`, `useOwnGraph('block')`; `bskyGraph.js#blockedElsewhere` counts those you block on Bluesky who aren't here | OFF |
| Bluesky follows and blocks (Settings only, once the AppView can count them; D-36) | `settings/BskyGraphSheet.jsx`, `shared/BskyGraphChoice.jsx`, `hooks/useBskyGraph.js` (§3.18a), `setBskyGraph` (§2.15), `bskyGraph.js#graphWord` | PDS, AV, OFF |
| Private spaces and groups (`/settings/spaces`: which gate failed, check again, your personal space and its trackers, and the forms whose private columns it keeps, each opening its tracker (Ride, "Heart rate"; P8.3), or a workout's private routes (Cycling, "Routes"; P8.6), counted in the head "2 trackers and 3 columns", "Routes of 1 workout", your groups) | §2.20; `settings/Spaces.jsx`, `hooks/useSpaceSettings.js`, `utils/spacesView.js` (`personalWords({ exists, count, columns, routes })`, `formsWithPrivateColumns`, `namesWords`, from `format.js`) | NET |
| Auto-share switch for every tracker | `setAutoShareEnabled` | OFF |
| Supporters: monthly or yearly checkout, manage, Patreon, status, return toast (P6.15); the Support card at the foot of You and first on Settings, the sidebar's link and the sheet's pitch with Stripe's prices (P18.8, D-47) | §3.11; `hooks/useSupportInfo.js`, `useSupportPitch.js`, `useSupportReturn`; `utils/supportPitch.js` | BFF |
| Invites (`/settings/invites`): share or copy your link, post the invite, how many joined, the ladder; accept or decline an invite (P6.15) | `settings/Invites.jsx`: `hooks/useReferralStats.js` (`readReferralCount`), `utils/referrals.js#invitesModel`, `shareText#referralInvitePayload`, `openBskyCompose`, `screens/friends/share.js`; the invite prompt `hooks/useReferralInvite.js` (`settings/ReferralSheet.jsx`, first run's profile step): `acceptReferral`, `declineReferral`, `followUser` | AV, NET, OFF |
| Feedback (P35, D-61): the board, one piece of feedback, Send feedback; a moderator's status, pin, hide and close replies; the owner's Set up feedback and Moderators | §2.25, §3.20, §4.13; `screens/feedback/` (`Feedback.jsx`, `FeedbackItem.jsx`, `FeedbackSheet.jsx` through `openFeedbackForm({ uri })`, `ModeratorSheets.jsx`, `parts.jsx`); people's names through `useProfiles`; Report through `reportItem` | NET |
| Updates (P42, D-68): the page, one update, Write an update, Edit and Delete, Set up updates; their rows in Notifications | §2.26, §4.14; `screens/news/` (`News.jsx`, `NewsItem.jsx`, `NewsEditor.jsx`, `Markdown.jsx`, `parts.jsx`), `app/effects/NewsSync.jsx`; Share through `shareLink`, Share to Bluesky through `openBskyCompose` | NET |
| Community challenges (P55, D-81): the page, the section on Groups and challenges, Friends' card and strip, their line in Notifications, starting one | §2.27, §4.15, §2.14; `screens/community/` (`Community.jsx`, `CommunitySection.jsx`, `CommunityCard.jsx`), `hooks/useIncluding.js` (one person you follow who is in it) | NET, AV |
| Download my data (P6.17) | `exportAllJson(state)` over `exportDocument` (every record kind; each entry its public record, the private parts in `entryParts`, P8.3), `downloadFile` | |
| Agent access, a row on the Settings page opening `screens/settings/AgentSheet.jsx`: copy the instructions, download `SKILL.md`, how many trackers they name (never one in a space; the note says how many are left out); a form's private columns are named, with "leave them out" (P8.3) | `buildAgentInstructions`, `buildSkillFile` through `downloadFile`, `loggableTrackers`, `spaceTrackersLeftOut` with `utils/youSettings.js#agentSpaceWords`; `resolvePdsEndpoint` best effort, capped at 4 s (without it the file says how to resolve the PDS); `agentInstructions.js#privateColumns(t)` over `fieldPrivacy.js#privateFieldKeys` | PDS |
| About: that the app is in beta, version, updated, check for a new version | `APP_STAGE_LINE` (`constants/app.js`), `getVersionInfo`, `relativeTime`, `checkForUpdates` | |
| Replay first run | `openOnboarding()` | |
| Accounts row ("2 signed in" once more than one is signed in here; P9.1) | `accounts`, `utils/accounts.js#accountsRowValue`, `app/overlays.js#openAccounts` (§6.14) | |
| Signed in as, sign out ("You’ll carry on as @…" when another account is signed in here) | `session`, `accounts`, `logout` (it resets the stores itself, §1.1; `settings/SignOut.jsx`, `youSettings.js#signOutMessage`); a change the browser wouldn't store is sent first, and when it can't be the question says it is lost: `logout({ unkept })` refuses with `reason: 'unkept'` when more would be than was accepted | |
| Colour schemes, handedness, tab order | dropped (D-12; D-23 dropped schemes as an invite reward too, §4.1) | |

### 6.13 First run (P6.2)

`screens/onboarding/FirstRun.jsx`, three steps in its own state (Back and Next
never lose an answer):

| Capability | Calls | Mode |
|---|---|---|
| 1. Ideas (D0a): what to keep track of, from the ideas or typed. Each chip has a second line (D-60); More ideas is the groups as chips, one open at a time, each saying how many of its ideas are picked | `onboarding/IdeasStep.jsx` over `utils/firstRunIdeas.js` (`IDEAS`, `ideaGroups`, an idea's `note`); a typed one `customIdea`, `findIdea` | |
| The same step: From your other apps (D-45), the trackers the account's other apps suggest, none ticked, three rows then Show n more; above the ideas, or under the typed field when picking had begun; nothing while the read is out, failed or offline | `hooks/useAppSuggestions.js` (`readOtherApps`, kept in memory 5 minutes per account) → `utils/appSuggestions.js`: `suggestionsFrom(reads, { now })`, `trackedSuggestion`, `shownSuggestions`, `SUGGESTIONS_TITLE`, `SUGGESTIONS_NOTE`, `moreSuggestionsWords`; `firstRunIdeas.js#ideaIndex(custom, suggested)`; `firstRun.js#alreadyTracking` | PDS |
| 2. You: how friends see you (use Bluesky, import and edit, or start fresh), and a pending invite (accept, with an optional follow, or decline); left out on a replay that already has a profile and no invite | `onboarding/ProfileStep.jsx` with `hooks/useReferralInvite.js` (`pendingReferrer`, `acceptReferral`, `declineReferral`, `getProfiles`); `FirstRun.jsx` reads `firstRunProfile.js#probeBskyProfile` (NET) and holds the draft (`useProfileDraft`) | OFF, NET |
| The same step: your Bluesky follows and blocks, when there are any and the AppView can count them (D-36); Finish writes the choice with `setBskyGraph`, Skip writes nothing | `hooks/useBskyGraph.js` (§3.18a), `shared/BskyGraphChoice.jsx` | PDS, AV |
| 3. Setup (D0b): when to check in, and who sees each one; when the picks make areas, one line under the times ("They go in two areas: Training and Reading."); the line about what others see of check-ins only while the step makes one or adds to one | `onboarding/SetupStep.jsx` (`firstRun.js#CHECKIN_TIMES`, `areaLine`); `FirstRun.jsx`'s `firstRun.js#planCheckins(ideas, times, { inSpace, privateOk, config, chosen })`, `checkinsLine(plan)` (over `checkinSetup.js#listPrivacyLine`; '' with no check-in), `startTimes`, `visibilityFor` (over `startVisibility`), `stillToPick`, `areas.js#firstRunAreas`, `firstRunAreasLine` | |
| The same step, where spaces work: A private space as each pick's third choice (never Books or Films), one lock line with the not-encrypted sentence under the step's words, and, where this sign-in can keep one, the check-in a private pick joins made private (D-50), else such picks left out of the check-ins, said last in the sentence under the times | `spaceStore.js#useSpaces().supported` → `firstRun.js#whoChoices(idea, { spaces })`, `spaceOffered`, `SPACE_MEANS`; `ui/PrivacyNote` (`kind="space"`, `SPACE_COPY.notEncrypted`); `planCheckins`' `apart`, `joinSentence(plan)` | |
| The same step, where this sign-in can keep a private check-in (D-50): a row for each check-in the step makes, first in the list, Public or A private space; fixed, with a lock and no menu, when a private pick decides it; none for a check-in the account already has. One said private where it can no longer be kept waits for an answer | `usePersonalKeeps('checkins', 'checkin')` → `planCheckins`' `privateOk`; each planned check-in's `who` (`'public'`, `'space'`, null = asked again) and `choices`; `firstRun.js#checkinRows(plan)`, `checkinsToPick(plan)` (with `stillToPick` through `healthData.js#pickEachWords`), `spaceMeans({ trackers, checkins })`; `FirstRun.jsx`'s `checkinVis` (`chosen`) | |
| The same step, where spaces work: why Books and Films have two words, one line under the list | `firstRun.js#libraryLockLine(ideas, { spaces })` | |
| The same step: how far back the picked suggestions start, one line under Who can see each one; with nothing a check-in can ask, the sentence that they stay on Trackers | `appSuggestions.js#pastLine(ideas)`, `firstRun.js#joinSentence(plan)` | |
| Finish ("First check-in", "Not now", or "Done" with no check-in): the profile, the trackers, the areas, the Morning and Evening `times` check-ins with this device's times, then done | `commitOnboardingProfile` with `profileWrite`; `seedOnboarding([item], [])` for each of `seedItemsFor(…)`, one at a time, skipping ideas already tracked or seeded by an earlier try; each area once (`firstRun.js#areaWrites`: `createArea(…, { quiet: true })`, or a replay's area of the same name extended by `setAreaMembers`, §2.17); `createCheckin` (or `updateCheckin` on a replay), `setCheckinDevice` (`checkinWrites`, `deviceTimesWrite`); `completeOnboarding()`; it opens the check-in, Home, or the shared link first run opened on | OFF |
| Finish, with a pick for a private space or a check-in said private: the personal space first, over the network, before anything is written (offline, or when it can't be made, the step stays and nothing is made); then that tracker into the space, its past days with it, its area's private part holding it, and no check-in naming it | `spaceStore.js#getSpaceState().personal`, else `ensurePersonalSpace()` (`PRIVATE_SPACE_OFFLINE` from `hooks/useTrackerSettings.js`); `seedItemsFor(ideas, visibility, { now, skip, space })` (an item's `space`; a pick for a space with none to write to is left out, never made public) → `seedOnboarding` → `createTracker(substrate, fields, { space })`; `areaWrites` (§2.17's split); `checkinWrites` (only `at://` URIs) | NET, then OFF |
| Finish, for a suggestion: the tracker, then its past, quietly: everything for Books and Films, the last 30 days for the others | `firstRun.js#seedItemsFor` (each item's `past`, from `appSuggestions.js#pastFor`) → `seedOnboarding`: `backfillConnectedTracker` or `importPastFrom`, else `refreshConnection` | OFF write, then NET |
| Who sees what: D0b's "Who can see each one", no more (no "How your data works" disclosure: that is the landing's, `screens/landing/DataLevels.jsx`); the not-encrypted sentence only where a menu offers a space | copy | |
| Stays open while trackers seed | latch with `openOnboarding()` on mount; `closeOnboarding()` at the end | |

### 6.14 Landing, sign-in and accounts (P2.10, P6.1, P9.1)

| Capability | Calls | Mode |
|---|---|---|
| Handle field with suggestions (2+ characters, 220 ms) | `useActorSearch` over `searchActorsTypeahead(q, 6)` (§3.7: `typeahead.waow.tech`, then Bluesky) | NET |
| Sign in; empty submit focuses the field; show `authError` | `login(handle, { redirectPath })`, the path from `returnPathFor` (§5.2) | NET |
| Look the account up before leaving (P9.1): Continue → "Is this you?" (its face, "Continue at bsky.social"); no such handle under the field, only when the answer says so; a lookup that failed offers Continue anyway | `screens/accounts/useIdentityLookup.js` over `services/identityService.js#resolveSignInIdentity` (the public AppView's `getProfile`, else `resolveHandle`; the DID document through `utils/plcDirectoryService.js`; the PDS's `/.well-known/oauth-protected-resource`); words `utils/signInIdentity.js`; then `login(signInIdOf(identity), { redirectPath })` | NET |
| Welcome back: the accounts this device has signed in with, a press signing back in (or switching, when one is still signed in here), Edit's Forget, Use another account | `useAuth()`: `accounts`, `switchAccount(did, { to })`, `signOutAccount`, `forgetAccount`; `screens/accounts/AccountFace.jsx#AccountRow` | NET |
| Accounts (signed in, from You's and Settings' Accounts row, "2 signed in"): switch, Add an account (the same lookup), Edit's Sign out or Forget, the confirm before leaving unsynced changes | `app/overlays.js#openAccounts`, `screens/accounts/AccountsSheet.jsx`; `useAuth()` as above plus `changesLeft`, `checkAccounts`; signed-out faces refreshed through `identityService.loadAccountProfiles` and `oauthClient.updateProfiles` | NET |
| Create an account: pick a host | `PDS_HOSTS`, `login(host.host, { redirectPath })` | NET |
| Sample week (P6.1), drawn at the Sunday evening on or before the visit, as a board (P7.5): the headline's tile, the tiles in `LANDING_TILES` order (`utils/boardTiles.js#tileModel`) and the challenge's standings (`LANDING_CHALLENGE`) | `landingModel(now)` over `buildLandingWeek(landingMoment(now))` → `{ moment, sample, tiles, challenge }` | |
| The board takes presses (2026-12-31): six tiles (Run, Water, Stretch, Mood, Reading, Kitchen reno) log into the sample as the store would write it and are drawn again by `tileModel`; Reading's clock runs from the page's open (a 1 s tick only while it runs); the standings rank tonight's run; a status line says each change. The presses are a value the screen holds: nothing is stored, queued or sent, and a reload forgets them | `hooks/useLandingPlay.js#useLandingPlay(model)` → `{ tiles, challenge, press(key), said }` over `utils/landingPlay.js` (`playedLanding`, `pressLanding`); `ui/Tile`'s `onSelect`, `linkLabel`, `pressed` | |
| Landing words: the headline, "Sign in with Bluesky, or any Atmosphere account.", the Sample line, How your data works (`screens/landing/DataLevels`), Coming soon to iPhone and iPad (`screens/landing/IosSoon`; both lists drawn by `WordRows`) | copy, typed in `screens/landing/Landing.jsx`: the headline is the same words as `constants/app.js#APP_TAGLINE`, but it isn't imported, so a new tagline is two edits | |
| Landing: the headline's second line and What else it does (`screens/landing/Features`: three cards with sample rows, four shorter items through `WordRows`) | `utils/landingFeatures.js`: `HERO_SUB_LINES` (and `HERO_SUB`, the two joined), `FEATURES_TITLE`, `FEATURE_CARDS`, `FEATURE_NOTES`, `sourceWords` (a source as From another app names it, `utils/connection.js#knownSource`, else its collection); the groups' words from `constants/groups.js#GROUP_COPY`. Samples, not data: nothing is read | P7.7 |
| The public pages' bar (P6.19): Create an account and Sign in, links carrying the page (`state.from`), the foot on a phone and a banner with the brand on desktop | `app/PublicBar.jsx` in `app/PublicLayout.jsx` (§5.7); `returnPathFor` | |
| What a signed-out address draws: the landing, Create an account, a public page, else the sign-in at that address, which returns there | `app/gate.js#signedOutView`, `app/nav.js#publicPageOf` (§5.2, §5.6) | |
| Create an account's own Sign in: always `/sign-in`, carrying `from` (a public page draws itself at its address, not the sign-in) | `screens/auth/CreateAccount.jsx` | |
| A link carrying `?session=&did=` without this browser's nonce signs nobody in | `oauth-client-backend.js#initialize` (§5.7) | |

### 6.15 App-wide

| Capability | Calls | Mode |
|---|---|---|
| Running clock anywhere: elapsed, the category, Stop, open its tracker (P6.4) | `app/RunningClock.jsx`: `useClock`, `useTrackers` (its tracker), `stopClockWithToast`, `setClockCategory`; one that can't sync says "Only on this device" (`isLocalClock`) | OFF |
| Double-stop toast and resolve | `useTimerConflicts` (§5.3), `resolveTimerConflict` on the tracker's page | OFF |
| Level-up toast | §5.3 | OFF |
| Goal-met and streak celebrations | §5.3 | |
| Sync status | `useSync`, `app/SyncStatus.jsx` over `app/syncWords.js` (§5.3) | |
| A moderator's controls (D-66; for an account the server lists, §3.10b): Hide for everyone, Keep off feeds, Stop showing this account and their undos in every More menu that carries Report; the Moderation page; a taken-down page's state for everyone else | `useModerator`, `moderatorItems`, `openModerate`, `runChoice`, `runLift`, `runDismiss`; `useModerated`, `TakenDown.jsx`; `utils/moderator.js` | BFF, AV |
| Report and block from any person, tracker, entry, reply, note or challenge (P6.12; never signed out, where `reportItem` has no viewer, §5.7) | `openReport` target `{ type: 'account' \| 'tracker' \| 'entry' \| 'comment' \| 'challenge', did, uri?, collection?, handle?, name?, label?, noun? }` (`noun: 'note'` for a note on a challenge; menus build it with `screens/moderation/items.jsx#reportItem`), `submitReport`; Block through `screens/moderation/block.js#blockWithUndo` (`blockUser`, Undo, focus to the toast's Undo), its words `utils/moderation.js#blockWords`, a person named by `personWords` | BFF, OFF |
| Bluesky composer: edit message, remove mentions, link card, copy link, open it in another Bluesky app (`openOnBluesky({ kind: 'compose', text })`, D-72; not in a first auto-share's preview), post, skip on first run (skips that one post only; only a post marks the tracker shared) (P6.14) | `app/Composer.jsx` over `hooks/useBskyCompose.js`: `sendComposedPost`, `markTrackerShared`; `richtext.js#postBudget`, `hostOf`; `utils/shareCompose.js` | NET |
| Empty, loading, error, offline, syncing states (P6.18) | `status`, `retrying`, `loadedAt`/`settledAt` (`trackerPage.js#missingState`, `screens/shared/LoadNotice.jsx`, `screens/shared/MissingRecord.jsx`), `refused` (`wasRefused`, `useClaimRefused`), `useOwnRecords`, `useLoadRetry`, `useLoadErrorCard`, `useRetryFocus`, `screens/friends/ReadFailed.jsx`, `useFriendsAppView`, `useSync` and `app/syncWords.js` | |
| An overlay that can't open (offline, its code not cached) | `app/OverlayHost.jsx`'s error boundary closes it with a toast (§5.3) | |
| Focus after a route change, and back to the opener on Back | `app/useRouteFocus.js` (§5.3) | |
| Search and commands (P24, D-49): `⌘K` or `Ctrl K`, the sidebar's Search, `/` where the page has no search | `openPalette({ query })` → `screens/palette/Palette.jsx` over `hooks/usePalette.js(query)` → `{ groups, options, status, retry }`: `useTrackers` (trackers, folders, dashboards), `useClock`, `useCheckinConfig`, `useNextCheckin`, `useHomeChallenges`, `useSpaces` with `loadSpaceLabel`, `useGroupStore`, `useSettingsTheme`, `useMinute`, `useOnline`, all from what the device holds; `utils/palette.js#paletteItems`, `paletteGroups`, `flatten`, `moveIndex`, `statusWords`, `emptyWords`. A row runs through `app/commands.js#runCommand(run)`: `{ go }` a path, `{ overlay }` the log sheet, a library sheet, New area, New board, Keyboard shortcuts or Accounts, `{ clock }` `startClockWithToast` or `stopClockWithToast`, `{ theme }` `setTheme` and `savePreferences({ theme })`, `{ profile }` `openProfile` | OFF |
| People in Search and commands, only for a search that begins with `@` or after "Find “x” on Bluesky" is picked (`palette.js#isPeopleQuery`, `peopleOffer`) | `useActorSearch(peopleQuery(q), { limit: 5, minLength: 2 })` (§3.7's search, as Find people); failed or offline is said, never read as no one | NET |
| Keyboard shortcuts, every key by where it works (`?`, the palette, Settings' row) | `openShortcuts()` → `screens/palette/ShortcutsSheet.jsx`: `utils/shortcuts.js#shortcutGroups({ apple })`, `keysSpoken`; `useCheckinDevice().keyboardShortcuts`, `setKeyboardShortcuts(true)` from "Turn them on" | OFF |
| New area and New board from anywhere | `openNewArea()`, `openNewBoard()` → the sheets Trackers and the board draw (`screens/trackers/NewArea.jsx`, `screens/boards/BoardSheets.jsx#BoardNameSheet`), the new board opened at `nav.js#boardPath(rkey)`; both ask `useRoom()` as they do there | OFF |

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
| `dates.js` | `dayKey`, `parseDayKey`, `dayName`, `isoWeek`, `weekWindow` (the week branch of `windowFor`: `{ start, end, cols: [{ key, label, long, short, today, future }] }`), `shiftWeek` (from `shiftAnchor`), `weekDays(now)`, `dateToIso`, `isoToDate`, `plusDays`, `shortDate`, `groupByDay` | `timeline.js`, `soloView.js`, `soloBodyView.js`, `CreateChallengeSheet.jsx`, `CreateTrackerSheet.jsx` |
| `duration.js` (existing) | `hoursMins` (`0:42`), `hoursSpaced` | `timeline.js` |
| `readings.js` | `trackerReading` (was `timeline.formatReading`: `3 of 8 today`, `14.2 of 20 km`; rename), `entryText` (export it), `runningTotal`, `notYetToday`, `soloFigure`, `figureFor`, `weekNumberFigures`, `quickInputFor` (was `laneInputFor`), `fmtReal`, `fmtShort`, `itemReading` (AppView item) | `timeline.js`, `homeView.js`, `soloView.js`, `NumberDetail.jsx`, `NumberEntryBar.jsx`, `profileView.js`. Several have no screen caller now (`notYetToday`, `soloFigure`, `quickInputFor`): the screen models in §4.5 replaced them |
| `kept.js` | `paceFor`, `keptOnDate` (fix: a project with linked steps reads `m.done`, which linked rows never carry; use `projectMilestoneStatus`), `keptOn`, `ledgerRows` (transpose to one row per tracker; keep the hidden per-cell text) | `timeline.js` |
| `trackers.js` | `groupTracks`, `archivedTracks`, `matchesQuery`, `folderWords`, and the group-descriptor filter made explicit (`isSpaceDescriptor`, `trackerFolders`, §1.2) | `homeView.js` |
| `goalText.js` | `goalLine(goal, scale, substrate)`, `goalClause`, `specLine`, `runOut`, `goalWords`, `readTarget` | `mt/spec.js`, `soloView.js`, `trackSettingsView.js` |
| `goalForm.js` | `goalFormFrom(goal, ctx)` and `goalFromForm(form, ctx)` (was `initForm`/`build`: time h:m to seconds, scaled targets, sum period and scope, mean period and rolling window, start value, deadline as noon UTC of its day, streak cadence and forgiving rate, limit), `reachAggFor`, `defaultAgg`, `PER_DAY`, `resolveBinding`, effective scale/unit/bounds, `bindingOptions`, kind labels | `GoalParamsForm.jsx`, `GoalPicker.jsx`, `GoalFieldBinding.jsx` |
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
| `challengeView.js` | `clamp01`, `heroReading`, `readingText`, `paceLine` (P9.2: `(v, status, lifecycle, now)`, drawn under your figure on the challenge and on Home's card), `valueFormatter`, `challengeCount` (was `leagueCount`; copy says league) | `leaguesView.js` |
| `challenge.js` (existing) | `templateFromDraft`, `templateFromTracker`, template keys, `metricFor` (scale clamped 0..6), `compatibleTrackers` (new for D-3) | `CreateChallengeSheet.jsx`, `ChallengeDetailSheet.jsx` |
| `feedItem.js` | `myFeedItems` (exclude unlisted), `runningItem`, `feedEntryText`, `whoOf`, `trackOf`, `isTextPayload`, `isNotes`, `feedItemFromRecords(entry, tracker, profile)`, one `feedItemFor` (drop the duplicate `logItemFor`), `engagementWord` (says "noted"), the AppView-item-to-entry reshape from `publicTracks` | `feedTimeline.js`, `ActivityDetailSheet.jsx`, `homeView.js`, `soloBodyView.js`, `profileView.js`, `FeedView.jsx` |
| `levelText.js` | `levelWords({ level, title, progress })` → `{ head, xp, pct, into, span }` | `profileView.js` |
| `notifications.js` | `TYPE_WORD`, `textFor(n)`, `targetFor(n)` (was `navigate`; return `{ kind, uri \| did }` and let the router decide), `groupByDay` | `NotificationsSheet.jsx` |
| `shareTriggers.js` | `TRIGGERS`, `triggersFor(tracker)`, `every` clamp 1..365, unit words | `ShareSettings.jsx` |
| `shareText.js` (existing) | `challengeInvitePayload({ challenge, mentions, session })`, report and widget share payloads | `ChallengeDetailSheet.jsx`, `CreateChallengeSheet.jsx`, `InsightsView.jsx`, `DashboardWidget.jsx` |
| `richtext.js` (existing) | grapheme budget (300 minus the mention line), `hostOf` | `BskyComposeSheet.jsx` |
| `engagement.js` (existing) | `likeCountWithLocal(item, likes)` | `FeedView.jsx`, `FeedInspector.jsx` |
| `connection.js` (existing) | `summarizePreview` (past days before `connectedAt` or today), `looksLikeNsid` | `ConnectionForm.jsx`, `LexiconPicker.jsx` |
| `onboarding.js` | `buildGroups(selectedIds, essentials)`, folder defs (2+ enabled), `needsOnboarding(state, sync)` | `Onboarding.jsx`, `Layout.jsx` |
| `folders.js` (imported since P8.4, §7.4) | member reorder that keeps hidden (archived) slots; keep challenge URIs | `FolderSheet.jsx` |
| `completions.js` | the goal-met, project-complete, streak-milestone and checkpoint-reached diff (an edited goal is a new baseline, `goalSignature`) | `GoalWatcher.jsx` |
| `num.js` (unreferenced, §7.4) | `clamp`, `snapToStep`, `ratio`, `pct`, `pctStr`, `initials` | `components/mt/num.js` |
| `permalinks.js` | `splitAtUri`, `recordUri`, `recordPathForUri`, `parseRecordRoute`, `composerForCollection`, `isFlowPath` (rewritten for the new flows) | `sheetRoutes.js` |
| `presetShape.js` (unreferenced, §7.4) | `shapeOf(preset)`, `personaShape(persona)` | `onboarding/MiniLane.jsx` |
| `services/reportService.js` (existing) | `SUBJECT_LABEL` (renamed: `league` to challenge, `mark` to entry) | `ModerationSheet.jsx`, `ReportSheet.jsx` |

### 7.2 Hooks (`src/hooks/`)

| Hook | Does | From |
|---|---|---|
| `useActorSearch(query, { limit, minLength, exclude })` → `{ results, loading, settled }` | debounced 220 ms, drops stale answers, excludes chosen | `HandleTypeahead.jsx`, `PeopleSearch.jsx`, `landing/SignInForm.jsx` (the last has no stale guard) |
| `useFeed(scope)`: `global`, `following` or `own` | paging, dedupe, `hasMore`, following count, blocked list in the refetch key | `FeedView.jsx` |
| `useThread(uri, item)` | `readEngagement`, the owner edge when needed, the gate, optimistic replies, like reconciliation | `FeedInspector.jsx` |
| `useHeadStart(key, begin)` | the reads a page's address allows, begun while its record is read and let go of when the page goes (`utils/headStart.js`) | none |
| `useActivityItem(did, rkey)` | own entry from the store (offline) or the cold PDS read | `ActivityDetailSheet.jsx` |
| `useUserProfile(did)`, `useProfiles(dids)` | the reads side by side, each landing by itself, older paging, the count rules, the custom profile, whether they are here (D-56) | `UserProfileBody.jsx` |
| `useProfileDraft()` | avatar draft (`File`, `'remove'`, unchanged), preview URL lifecycle, upload on save, then `saveProfile` with null clears; whether there is a Bluesky profile to import, or that it wasn't read (Edit profile then says so, with Try again) | `EditProfileSheet.jsx`, `onboarding/ProfileStep.jsx` |
| `useImageDrafts()` | `image/*` filter, cap 4 with a toast, object URLs created and revoked, alt text, online and agent gate | `LogComposerSheet.jsx`, `FormComposerSheet.jsx` |
| `useSupportReturn()`, `useSupportInfo()` | `?support=` toast and strip; status with a 3 s re-check (`useSupportReading()`: the same reading, no read) | `SupporterSection.jsx` |
| `useRemoteRecord(did, nsid, rkey)` | someone else's record, idle/loading/ready/missing/offline/failed with `retry` and `busy` (§6.6), never for spaces (`useSpaceRecord(uri)` has `retry` and `busy` too) | `RecordView.jsx` |
| `useChallengeRecord(uri)` | local or `getRecordFromPds` | `ChallengeDetailSheet.jsx`, `ChallengesView.jsx` |
| `useLeaderboard()` | `loadLeaderboard` and `getProfiles`; returns `failed` and `settled` | `LeaderboardView.jsx` |
| `useBskyCompose(payload)` | budget, mention removal, `sendComposedPost`, then `markTrackerShared` | `BskyComposeSheet.jsx` |
| `useTrackerDraft()` | patch, patchConfig, pickPreset, startConnect, submit (folder filing by `sameRepo`, refresh vs import) | `CreateTrackerSheet.jsx` |
| `useGoalForm(ctx)` | re-init on `type`, `basis`, `key`, `scale`; every edit emits a whole goal | `GoalParamsForm.jsx` |
| `useArmedClock()` (unreferenced, §7.4) | running, else last used, else the only time tracker | `TracksTransport.jsx`, `ClockBar.jsx`, `ChooserPage.jsx` |
| `useConnectionEditor(tracker, { onSaved, entryCount })` | connecting a measured amount patches `dimension`/`unitOverride`/`precision` away and converts its goal, quick picks and `entry` min/max out of the base unit, and one at another precision moves the same to it (`trackerForm.js#rescaleAmount`) (the goal also rides `onSaved`'s `fields.goal`, which `useTrackerSettings.adoptConnection` follows); `editableConnection` on begin, `connectOffer`/`sourceLocked`, `connectionBlocker` (`blocker`), `cleanConnection`, `updateTracker` (a first connection's input method, unit and precision), `connectTracker`, then `backfillWithFeedback`; `useConnectionForm({ connection, scale, connectedAt })` is the form's reads (repo collections, sample fields, the debounced preview) | `TrackerSettings.jsx` |
| `useCricketTurn(session)` | pending marks to field values, thrower swap | `CricketGrid.jsx` |
| `useStableRowIds(list)` | stable row ids for string arrays | `VocabularyEditor.jsx`, `CategoryEditor` |
| `useElementWidth(ref)` | ResizeObserver width | `charts/useChartWidth.js` |
| `useMinute()` | minute tick, the turn of the day, and the clock read again as the page is seen after a minute or in another time zone | `profile/useMinute.js` |
| `useReader()` | who reads the figures and the times (units, pins, locale, time format) as one string, for the dependencies of a memo that words them: a load keeps the records it held, so the units can change with nothing else moving | `screens/tracker/History.jsx` |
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
`utils/folders.js` and `utils/spec.js` and bundles `useArmedClock`;
`scripts/check-social-models.mjs` imports `utils/presetShape.js` and bundles
the rest through its `SALVAGE` array. Take a module off once a screen imports
it, or delete it with its checks.

| Module | Why it's kept |
|---|---|
| `constants/features.js` | the profile banner flag (`SHOW_PROFILE_BANNER`, false: the banner is hidden in the view and the editor) |
| `hooks/useEscapeClose.js` | a capture-phase Escape; fold into `Sheet`/`Dialog` or delete |
| `hooks/useKeyboardInset.js` | `--kb` on `<html>`, if a screen needs cards above a phone keyboard |
| `hooks/useArmedClock.js` (and `utils/clock.js#armedClockTracker`) | "Start the last clock" (§6.5, a gap) |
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
(`utils/projectSteps.js`), `utils/agentInstructions.js`
(`settings/AgentSheet.jsx`), and since P8.4 `utils/folders.js`
(`hooks/useArea.js`'s `moveMember`, `utils/areas.js`'s `isChallengeUri`). `check-social-models.mjs`'s `SALVAGE` array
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
`hooks/useOwnRecords.js#ownRecordsNow` (a service importing a hook module);
`state/trackerStore.js` subscribes to `spaceStore` and imports `shareStore`,
`syncStore`, `toastStore`, `outbox`, `checkinDevice` and `uiStore`;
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
| `openFolder(uri = null)` | `/folder/new`, or the folder's permalink | `uri` | TrackersView, TrackerSettings | `app/nav.js#openArea(folderOrUri, { replace })`: the area's page, its folder's permalink (`utils/areas.js#areaPath`), else Trackers grouped by area (§2.6); New area is a sheet on Trackers (`trackers/NewArea.jsx`) |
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

### 9.2 `app.ethogram.checkins` (singleton, D-1 and D-11)

File: `lexicons/app.ethogram.checkins.json`. The draft below; the shipped
file adds `pauses: #pause[]` (at most 64, oldest first, a `#pause` being `{
start, end? }`) on the record and on each `#checkin`, so the days inside a
pause stay out of streaks after it ends, and its defs are `main`, `checkin`,
`pause`, `schedule`.

```json
{
  "lexicon": 1,
  "id": "app.ethogram.checkins",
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
          "description": "Stable id, unique within this record, never reused. It is the prefix of every app.ethogram.checkin occurrence rkey (<id>-<YYYY-MM-DD>-<n>), so it must be record-key safe: lowercase a-z, 0-9 and '-', starting with a letter or digit (e.g. 'morning', 'evening', or a TID for user-created ones). Renaming a check-in changes `name`, never `id`."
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

### 9.3 `app.ethogram.checkin` (one per occurrence, D-2)

File: `lexicons/app.ethogram.checkin.json`. The draft below; the shipped
file adds `entries: at-uri[]` (at most 128): the entries this occurrence wrote
for time, list, dataset and game answers, so the summary can edit or delete
exactly that one (D-19; a number answer is found by its day rkey).

```json
{
  "lexicon": 1,
  "id": "app.ethogram.checkin",
  "defs": {
    "main": {
      "type": "record",
      "description": "One occurrence of a check-in (decision D-2): which trackers were answered and which got a real no ('No run today'). Streaks and 'done' read from these records; entries, aggregations, XP and feeds are untouched, because the answers themselves are ordinary app.ethogram.entry records and a skip is never an entry. The rkey is deterministic, '<checkinId>-<YYYY-MM-DD>-<n>', so two devices starting the same occurrence write the same record and the later write wins (nothing logged is lost: answers are entries). 'Later' is device-local and never stored. Public like every PDS record: it shows when the user checked in and what they said no to. Personal record: the AppView/consumer ignores this collection.",
      "key": "any",
      "record": {
        "type": "object",
        "required": ["checkin", "date", "n", "startedAt", "createdAt"],
        "properties": {
          "checkin": {
            "type": "string",
            "maxLength": 32,
            "description": "The #checkin.id (in the app.ethogram.checkins singleton) this is an occurrence of. Not a URI. An occurrence whose check-in no longer exists is kept as history."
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

### 9.4 `preferences.defaultVisibility` (D-6, D-35) and the `theme` description (D-5)

Shipped in P1.4. The draft, after `defaultEngagement` in
`app.ethogram.preferences` (the shipped description also says copies
follow it, D-20). D-35 changed its `default` to `public` and says so in the
description, with health trackers left out of it; the JSON here is as it is
now:

```json
"defaultVisibility": {
  "type": "string",
  "enum": ["public", "unlisted"],
  "default": "public",
  "description": "Account-wide default visibility stamped onto NEW trackers when the create flow doesn't set one (decision D-6), like defaultEngagement; copies ('Track this too', Duplicate) follow it too (D-20). Absent = public (D-35; it was unlisted before 2026-12-27). A tracker about the owner's health (named for sleep, mood, weight, heart rate and the like, or linked to Apple Health) never takes a default: an app asks who can see it, and writes unlisted if it couldn't ask. A space is chosen per tracker, never as a default; a tracker created in a space is always unlisted. Personal UI setting; the consumer ignores this record."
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
filter, so the store reads all of them at load, in ranges by check-in and age as
entries are (§3.1); they are a row of
their own in the snapshot, written only when one changes.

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
`/oauth/proxy`, `/oauth/upload-blob`, `/spaces/read`, Stripe and moderation
stubs), the in-memory fake PDS (a new collection needs no harness change:
add rows to `fixture.records`), the account's own host serving the same repo
(the session answer's `pds`, §3.1), the space fakes (`--spaces`), the off-origin
stubs (images as a 1×1 GIF, other DIDs resolve to nothing, and Supabase
unset so every AV read is empty unless `--social` lights a fake AppView
built from the consumer's own mapper), session and snapshot seeding, the
failure checks (any `console.error`, `pageerror`, the Vite overlay, an empty
`#root`, a failed step, a page that scrolls sideways), and the steps and
flags its README lists: the `--click`, `--type`, `--press`, `choose:`,
`--goto`, `--upload` (P8.6: files put on a file input, the import sheet's: a
path, or `fixture:<name>`, a sample from `scripts/preview/fixtures/` built
for the run's `--now` and `--tz`) and `--absent` (a control that must not
show: an exact name, `~part` or `re:<pattern>`) steps; `--size
phone|desktop|both|wide`, `--theme`, `--os`, `--now`, `--clock`, `--tz`,
`--variant`, `--all`, `--expect`, `--expect-path` (the address a target must
end at, compared decoded), `--list` (print the names, paths and screen keys
without shooting), `--tag`, `--out`, `--keep`, `--verbose`; `--units
metric|imperial|device:<s>` (P8.1: the system figures are read in, §10.3);
and state flags such as `--logged-out`, `--booting`, `--updating` (a new
build installing behind the boot screen), `--offline`, `--preload`,
`--cold`, `--first-load`, `--appview`, `--pds error|hold[:<who>]` (the
people's PDS failing or held), `--fail-writes`, `--writes`
(`<out>/writes.jsonl`: every PDS write whole, `public: false` for a write
into a space), `--report`, `--stripe`, `--referral`, `--referrals`,
`--share`, `--bsky-profile`, `--unread`, `--spaces` and `--social`.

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
expects (`ready`, or `onboarding`, `terms` under `--terms due`, `signed-out`,
`booting`), exactly one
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
`--units metric|imperial` beside it (P8.1: the fixture account's
`preferences.units`; `device:metric` or `device:imperial` leaves it unset and
sets only `navigator.language`, so the device's region decides; the file
name ends `-units-<s>` or `-units-device-<s>`),
`--size wide` (1440×960 full page, as the DD renders), `--social`,
`--spaces off` (P8.3: no spaces served, and said so, for a device where they
don't work; the file name ends `-spaces-off`), and the no-horizontal-scroll
check. `--tz` sets the time zone for the fixture and the
browser context alike.

### 10.4 The Concept D fixture (P1.5)

The moment: **Sunday 18 October 2026, 20:20 local** (D1, DD1: Mira checked in
at 20:12, the evening check-in asks at 20:30). The week is Mon 12 to Sun 18
Oct. D1b is Monday 19 Oct before noon; D3 is Sunday after the evening check-in,
finished at 21:14.

Account: **Alex Rivera**, `@alexrivera.bsky.social`, initials avatar. The
artboards draw Level 9 "Committed" with "340 XP to 10". Under D-46's scoring the
same records come to **2870** XP, Level 8 "Committed" with 280 XP to 9, and the
fixture is left to say so: more trackers or weeks to reach 9 would change every
other screen. `check-preview-social` holds the figure. "Blocked accounts 2" means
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

Variants (the first seven; `scripts/preview/README.md` "Variants" lists the rest: `depth`, `double-stop`, `journal`, `dashboards`, `connected`, `no-trackers`, `all-archived`, `reminders-off`, `measured`, `metrics`, `private-fields`, `areas`, `workouts`, `routes`):

| Variant | Records | Shoots |
|---|---|---|
| `artboard` (default) | as above, no running clock, no Cribbage | D1, DD1, D4, D5, DD3, D6, D16 |
| `evening:<k>` | tonight's evening occurrence started 20:31 with the first k answered, no `finishedAt` | DD2 (k = 2), D2b (k = 3), D2c (k = 4) |
| `evening:done` | five answered, finished 21:14, Later holds Garden log | D3; with `--clock 2026-10-19T07:30`, D1b |
| `no-checkins` | no check-ins record, no occurrences | Home with no check-ins (P3.2) |
| `random-due`, `count` | mood unpaused with one waiting; a "Weigh in, twice a week" count check-in | P3.2 |
| `first-run` | no `onboardedAt`, no trackers, no check-ins | D0a, D0b |
| `only:<names>` | only the trackers named (joined by `+`) and their entries; folders, boards, challenges, occurrences and the clock go, and each check-in keeps only the ones left. Refused with `first-run`, `no-trackers`, `evening:<k>` and a name the account doesn't have | Home with trackers and none to log day by day (spec §10.57): `library,only:Books`, `connected,only:Posts+Kitchen reno`, `only:Kitchen reno` |
| `legacy-extra` | plus Cribbage and a running clock on Reading | P6.4, P6.6 |
| `measured` | Run and Weight measure (distance in metres at scale 3, mass in grams at scale 1), Strength's weight column and its volume total measure mass, and the km challenges' templates measure distance, with every figure converted to base units (no `unitOverride` anywhere); names, notes and pick labels stay as written. Applied after every other variant's builder, so it combines with them, and with `--social` and `--spaces` | P8.1, with `--units`: on metric it matches the default but for the unit's own places (km at two: "14.10 of 20 km"; "80.0 kg"), thousands grouping and a tile's figure size; on imperial it reads miles and pounds |
| `metrics` | metrics on Run ("This month"; "Longest day", at least 10 km), Strength ("This week’s volume", "Heaviest") and Reading ("Fiction this week"), plus Ride, a dataset (a distance column in metres, a moving time in minutes, five weeks of rows) with four: "This week’s distance" (at least 60 km), "Longest ride", "Speed" (all time, at least 25 km/h) and "Pace" (this month, at most 2:30 /km). With `--social` Mira's Run carries two, with `--spaces` Crew km. Combines with `measured` (the targets convert with their tracker) and `legacy-extra` (the running clock) | P8.2: a tracker's tiles (`detail:Ride`), the list's lines, the inspector, someone else's and the public page, settings' Metrics (`settings:Run/metrics`) |
| `areas` | with `--spaces`, Body (an area) also holds Resting pulse, the personal space's tracker, after Weight: the public folder can't name it, so Body's whole order is its private part, an `app.ethogram.folderPart` with Body's rkey in the personal space, served and in the snapshot; with `--spaces off` only the snapshot holds it (no space served: "1 private tracker isn’t available here."); with neither the variant changes nothing. No public record changes. `area:Body` opens the page; combines with the rest (`areas,private-fields`) | P8.4: the area page with a private member and its lock line, Trackers grouped by area with Resting pulse under Body, Resting pulse's settings with Body ticked |
| `private-fields` | brings `metrics`, and needs `--spaces` (or `--spaces off`). Ride gains a private Heart rate column (bpm; its values only in each row's part, an `app.ethogram.entryPart` with the entry's rkey in the personal space) and an off-your-profile Calories column, with "Average heart rate" and "Calories this week"; Ride joins the evening check-in last. Strength gains an off-your-profile RPE column. "Easy rides", a public challenge Ride joined, reads Heart rate, so Ride has stopped counting there (`challenge:Easy rides`). The snapshot holds the parts and the joined rows, none under `--spaces off`. With `--social` Mira has a form, Swim (`detail:Mira/Swim`): a private Heart rate (no part served: it would be in her space) and an off-her-profile Calories | P8.3: settings' Who can see it (`settings:Ride/input`), the locked input (`--spaces off`), the metric's reading line, the tracker's page, a friend's view and the Friends feed with no private or off-your-profile value on a broadcast surface, the summary's share and the stopped challenge |
| `workouts` | three public workouts (D-28), each a dataset with `entryMode: 'workout'`, a `sport` and the sport's default columns and metrics from `utils/workout.js`, in base units with no pin and no prompt: Running (`run`; twelve runs over the last month, two on one day, none today), Cycling (`ride`, with cadence) and Pool swims (`swim`). Running joins the evening check-in last (`evening:6` leaves its card to do, `evening:done` answers it). `detail:Running`, `detail:Cycling`, `"detail:Pool swims"`; New area's Running template finds Running | P8.5, P8.7: a workout's page, its log sheet and card, its settings, Trackers and Home, metric and imperial (`--units imperial`) |
| `routes` | brings `workouts` (D-28). Running's routes are Public and Cycling's in A private space; Pool swims keeps none. Their newest rows before today become imports (Running's five, Cycling's three), each from a synthetic GPX track read back by the app's own readers (`routeParse.js#parseGpx`, `sourceIdOf`; `route.js#importRkey`, `importTimes`, `storedRoute`), with the same figures ("27.5 km", "4 runs"). A Running import's entry carries its route trimmed 500 m at both ends; a Cycling import's route is only in its private part (an `app.ethogram.entryPart` in the personal space) with `--spaces`, and nowhere with `--spaces off` or neither. Yesterday's evening check-in answers Running with a routed run. With `--social` Mira has a public Running with three imported runs (`detail:Mira/Running`). `scripts/preview/fixtures/` holds the sample files for `--upload`. Combines with `private-fields` and `measured` | P8.6: a workout's route on its page, History and the summary (`done:evening`), the private routes (`--spaces --variant routes detail:Cycling`), Import from a file (`--upload`, `--writes`), a friend's public route |

The fixture keeps `preferences.autoShareEnabled: false` and
`progress.claimedLevel: 99` (keeps the level-up toast off shots), and carries
`defaultVisibility: 'unlisted'` and `defaultEngagement: 'following'` (D16).
Under `--spaces` the personal space holds "Resting pulse" (not "Weight", which
clashes with the public one) and the group is D12's Morning run crew.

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
`check-add-sheet.mjs`,
`check-tracker-form.mjs`, `check-tracker-models.mjs`, `check-timeprojgame.mjs`,
`check-journalboard.mjs`, `check-connection.mjs`, `check-friends.mjs`,
`check-groups.mjs`, `check-spaces.mjs`, `check-sync.mjs` (the store and its
outbox against a fake host, IndexedDB and clock), `check-moderation.mjs`,
`check-sharing.mjs`, `check-referrals.mjs`, `check-reminders.mjs`,
`check-welcome.mjs`, `check-you.mjs`, `check-glyphs.mjs`,
`check-social-models.mjs`, `check-bsky-graph.mjs` (Bluesky's follows and
blocks, D-36), `check-preview-social.mjs`, `check-shell.mjs`,
`check-units.mjs` (P8.1: `utils/units.js` and the `utils/figures.js`
adapter, free text untouched, and the parity copies in `mcp/src/units.js`,
the consumer and `sql/025`), `check-metrics.mjs` (P8.2:
`utils/trackerMetrics.js`, every basis, aggregation and period, targets,
pace and speed on both systems, broken metrics, `cleanMetrics`, and the
lexicons' `#metric` parity), `check-private-fields.mjs` (P8.3:
`utils/fieldPrivacy.js`, a column's effective visibility, the split into an
entry and its part, edits, the owner's join, what each audience reads, a
metric's and a total's most private input, and the lexicons' `entryPart`),
`check-areas.mjs` (P8.4: `utils/areas.js` and `constants/areaTemplates.js`:
which folders are areas, the part, the join, the split and the gate, the
words, the templates and first run's areas), `check-workouts.mjs` (P8.5 and
P8.7: `utils/workout.js`, the sports and their words, the columns, moving
time, a pace per sport, a row's figure, the default metrics, the lexicons'
`entryMode` and `sport`, the workout presets and the Running and Cycling
areas, a plain form untouched), `check-routes.mjs` (P8.6: `utils/route.js`
and `utils/routeParse.js`, the polyline, the trim measured on the decoded
route, the stored route, the coarse line, the GPX and FIT readers, the
import's rkey, and `utils/workout.js`'s route parts),
`check-workout-import.mjs` (P8.6: `utils/workoutImport.js`, the import
sheet's rows and words, Already here, what it writes per the tracker's
routes, and `services/routeFiles.js`'s main-thread path),
`check-library.mjs` (P10: `utils/library.js`, which trackers are Books or
Films, the shelf and diary, stars, the drafts and problems, every record
written keeping the fields it doesn't own, a film's plan in order, the
catalogue as read, Popfeed's bare dates, the count read from values, the
row, tile and one tap),
`check-health-data.mjs` (D-35: `utils/healthData.js`, which names, units and
records are about health, a workout's heart rate, what a new tracker starts
as, what a copy asks),
and
`scripts/design/check-tokens.mjs` (contrast of every token pair in both
themes, no hex outside `tokens.css`, the pre-paint script in step),
`check-selectors.mjs` (no `:has()` rule that restyles the whole page) and
`check-controls.mjs` (keyboard, focus and targets in the gallery). There is
no npm script that runs them all; run the ones covering what you touched.

`scripts/design/shoot-artboards.mjs` renders the light-only reference
artboards (D* at 390×844 @1x, DD* at 1440×960 full page plus a phone shot).
There is no dark reference: check dark shots against spec §3.3a tokens.
