# Deleting an account

The binding contract for Delete account: the web app, the iOS app, the
backend, the SQL and the Jetstream consumer. Written 25 December 2026 against
the tree at `f25b2430`. Nothing in it is built yet.

Where this file and another disagree about deleting an account, this one
wins. Words in quotes are the exact words on screen; `[App name]` is
`APP_NAME` (`src/constants/app.js`, `AppInfo.name` on iOS).

- [1. What was decided](#1-what-was-decided)
- [2. Look at these again before you build](#2-look-at-these-again-before-you-build)
- [3. What is deleted, what stays](#3-what-is-deleted-what-stays)
- [4. The flow](#4-the-flow)
- [5. Deleting the records](#5-deleting-the-records)
- [6. Private spaces and groups](#6-private-spaces-and-groups)
- [7. Holding everything else still](#7-holding-everything-else-still)
- [8. The device's copies](#8-the-devices-copies)
- [9. The endpoint](#9-the-endpoint)
- [10. The SQL](#10-the-sql)
- [11. Support that is paid for](#11-support-that-is-paid-for)
- [12. The consumer's account events](#12-the-consumers-account-events)
- [13. The host's page](#13-the-hosts-page)
- [14. The words](#14-the-words)
- [15. iOS](#15-ios)
- [16. Other documents that change](#16-other-documents-that-change)
- [17. Checks to write](#17-checks-to-write)
- [18. Order of deployment](#18-order-of-deployment)
- [19. What it costs, and what it can't do](#19-what-it-costs-and-what-it-cant-do)
- [20. For the owner](#20-for-the-owner)

## 1. What was decided

The owner chose (25 December 2026) one page in Settings, Delete account, on
the web and in the iOS app, with two ways:

1. **Delete my [App name] data.** The app deletes every record it keeps in
   the person's account, then the server deletes what it keeps about them,
   then the device clears its copies and signs out.
2. **Delete my whole account.** Opens the account host's own page, with a
   warning that it takes Bluesky and every other Atmosphere app's data too.
   No app can do this for them: the reference host refuses an app's sign-in
   on `com.atproto.server.requestAccountDelete` ("OAuth credentials are not
   supported for this endpoint"), and `deleteAccount` needs the password and
   an emailed code. We never ask for a password.

And the index acts on the network's notice that an account is gone.

The rules everything below follows:

- **R1. Never say it is done when it isn't.** The done page is drawn only
  after the server answered that it holds nothing, or that it already
  deleted everything.
- **R2. Every step can be done again.** A crash, a closed tab, a lost
  connection or a refusal leaves a flag on the device and an account that
  can be gone on with. No step depends on the one before having been
  *remembered*, only on what the host and the server answer now.
- **R3. Records first, the server's part last.** The server holds the only
  way to write to the account (the OAuth tokens). Deleted first, the records
  could never be.
- **R4. Nothing is written meanwhile.** Not by this device, not by the
  person's others.
- **R5. Only this account.** Another account signed in on the device keeps
  everything.
- **R6. No clock is trusted.** Waits are lengths of time counted by the
  server or the host, run on a timer that doesn't read the clock.

## 2. Look at these again before you build

A round of fixes from `docs/ios/web-faults.md` was landing in this branch
while this was written. Read each of these as it is on the day, and keep to
what it does then:

| What | Where | Why it matters here |
|---|---|---|
| `enqueue`, `addStamped`, `_drainOutbox`, `flush`, `load`, `resetTrackers`, `forgetAccountOnDevice` | `src/state/trackerStore.js` | §7 puts one gate in front of them; the fixes touch the drain, the refusals and what a sign-out removes |
| Which local storage keys a sign-out removes | `trackerStore.js`, `useAuth.js#signOutEverywhere`, `oauth-client-backend.js` | §8's last column was read before the fixes |
| `/oauth/logout` (it says success whatever happened), `/oauth/proxy`, `/oauth/session` | `backend/api/oauth/` | §9 adds codes and a field to two of them |
| `spaceStore.js#createGroup`, `deleteGroup`, `refreshSpaces` | `src/state/spaceStore.js` | §6 calls them |
| The names of the spaces methods | `src/services/spaceService.js`, `backend/lib/spaces.js` | upstream has renamed `com.atproto.simplespace.*` to `com.atproto.space.*` and `memberspace`; the app still calls the alpha names. Call the app's functions, never an NSID of your own |
| `stripe.subscriptions.search`, `.cancel`, `.update` | `backend/package.json` says `^18.4.0` | §11; the names were not run |
| `trackerapp_inactive_accounts` and a purge function | the live database only | they came from a branch that was never merged (`trackerapp_025_review_fixes`, `docs/SETUP.md` §1). No branch or file here defines them. §10 says what to ask the database first |
| What each account status means | atproto's account lifecycle guide | §12 is written from the event's schema and the reference server's source, and the guide itself was not opened |

`docs/ios/port/` numbers: the next free ruling is C-248 and the next free
question for the owner I-130. Check both before you use them.

## 3. What is deleted, what stays

### 3.1 Records in the public repo

Every collection in `TRACKER_COLLECTIONS` (`src/services/trackerService.js`,
`TrackerCollection` on iOS) but the two that live only in a space. The app
deletes them, in this order (the reasons are in §5.1):

| Step | Collections (`to.atpota.tracker.…`) | What it means for other people |
|---|---|---|
| 1 | `checkin`, `entry` | gone from feeds, profiles and standings once the index hears |
| 2 | `comment`, `like`, `challengeParticipant`, `follow`, `referral` | they leave the threads, counts, boards and the inviter's count |
| 3 | `dashboard.widget`, `dashboard`, `folder`, `timer`, `checkins` | nothing |
| 4 | `number`, `time`, `list`, `dataset`, `game`, `project`, `challenge` | a challenge ends for everyone; the trackers people joined with stay theirs |
| 5 | `block`, `progress`, `profile`, `preferences` | a block holds until the end; `preferences` is last, so a stop never opens first run |

23 collections: `APP_COLLECTIONS` in `backend/lib/scopes.js`. The list is
never typed again: `accountDeletion.js` holds the *order*, and
`check-account-deletion` fails when `lexicons/`, `TRACKER_COLLECTIONS`,
`APP_COLLECTIONS` or the Swift enum has a collection the order hasn't.

### 3.2 Private spaces

| Space | What happens | By |
|---|---|---|
| `…personal` (skey `self`) | the whole space is deleted: trackers, entries, areas, `entryPart`, `folderPart` | the app, `spaceService.deleteSpace` |
| `…group` they made | the whole group is deleted, for everyone in it | the app, `spaceStore.deleteGroup` |
| `…group` they are in | what they added is deleted; they stay a member until the owner removes them | the app, `spaceService.deleteSpaceRecord` |

### 3.3 The server's tables (`trackerapp`)

By `trackerapp_delete_account` (§10) unless it says otherwise. "Index" is
the copy of public records.

| Table | Rows of the account | Rule |
|---|---|---|
| `…_tracker_records`, `…_entry_records`, `…_challenge_records`, `…_challenge_participant_records`, `…_folder_records`, `…_comment_records`, `…_follow_records`, `…_like_records`, `…_block_records`, `…_progress_records`, `…_referral_records` | `did` | deleted (index) |
| `…_notifications` | `recipient_did`, `actor_did` | deleted, both ways |
| `…_challenge_leaderboard` (materialized view) | `participant_did`, and boards of their challenges | rebuilt right after, when they were on it |
| `…_oauth_sessions` | `sub` | deleted, after the tokens are revoked at the host |
| `…_oauth_state` | the DID anywhere in `state_data` | deleted, with every expired row |
| `…_oauth_locks` | `key` ends with the DID | deleted |
| `…_frontend_sessions` | `user_did` | the DID is taken out and the row marked ended, until it runs out (30 days at most): it is how the person's other devices learn it |
| `…_push_subscriptions`, `…_push_schedules` | `did` | deleted at the **start** (§9.3) and again at the end |
| `…_oauth_wanted` | `did` | deleted |
| `…_oauth_collections` | `requested_by` | the kind of record stays (the sign-in needs it), who asked becomes `deleted` |
| `…_reports` | `reporter_did` | deleted: reports they **sent** |
| `…_supporter_entitlements` | `did` | Stripe: cancelled, then the row stays with no account on it. Apple: the account is taken out. Patreon: deleted. §11 |
| `…_supporters` (view) | | the badge goes with the above |
| `…_supporters_016` (016's old table) | `did` | deleted |
| `…_appstore_accounts` | `did` | deleted: the random ID |
| `…_appstore_notifications` | none | kept: Apple's log names a purchase, never an account |
| `…_paused_accounts` (new, §12) | `did` | deleted |

A table added later and not listed fails `check-account-deletion` (§17).

### 3.4 What stays

Said once on the page (§14.1), and nowhere else:

- posts shared to Bluesky (`app.bsky.feed.post`);
- books in Bookhive (`buzz.bookhive.book`) and films in Popfeed
  (`social.popfeed.feed.*`): the person's own records in other apps, kept
  as deleting a Books or Films tracker keeps them (D-31);
- what the iOS app saved to Apple Health;
- copies others already made;
- what others wrote to them or about them: replies, follows, a challenge's
  invitation, a report someone else sent. These are other people's records.

## 4. The flow

### 4.1 The flag

One key on the device, `tracker-deleting-<did>` (`localStorage`; the App
Group's defaults on iOS), written **before anything else happens** and
removed last:

```js
{ v: 1, phase: 'start', deleted: 0, total: 1316, signIn: false, skipSpaces: false }
```

- `phase`: `start` · `records` · `spaces` · `check` · `server` · `device`.
  It only says what to draw first and whether Stop is still offered. The
  work always begins again from what the host lists (R2), except `device`,
  which touches no network.
- `deleted`, `total`: for the progress line. `total` is null when no whole
  load had come back (`state.loadedAt`), and then no total is said.
- `signIn`: a sign-in happened since: ask before going on (§4.4).
- `skipSpaces`: the person chose to go on without them (§6).

An unreadable flag reads as `{ phase: 'start' }`. Never as no flag.

A second key, `tracker-deleted` (one for the device), is the done page's
note: `{ v: 1, handle, support, revoked, spacesLeft }`. It is there so the
page survives the reload that signs the account out. Done removes it.

### 4.2 The gate

Two new phases, in `src/app/gate.js#GATE_PHASES` and `GatePhase.swift`:

```
booting → deleted → signed-out → deleting → (booting) → onboarding → ready
```

- `deleted`: there is a `tracker-deleted` note. Drawn once the session has
  resolved, whoever is signed in.
- `deleting`: signed in as a DID with a flag. Before the store loads, before
  first run, on any address.
- **Before the gate is asked anything**, at every launch, each flag whose
  phase is `device` is finished (`finishClearing()`, called in `main.jsx`
  and by `AppContainer`): the session may already be gone by then, so the
  gate would never come to it, and the done page must not be drawn over
  copies that are still there. It needs no network.

Both draw in `FocusLayout`, as first run does, with no tabs and no sidebar.
While the phase is `deleting`, `AppRoot`'s effects that read or write the
account are not mounted: the foreground resync, reminders, the level, goal
and double-stop watchers, preferences sync, the failed-load prompt and the
keyboard layer. `isFlowPath` answers true (`busy`), so an app update never
reloads the page under it.

### 4.3 The states

"Next" is where success leads. Every state can be left by closing the app;
opening it again leads back in by the gate.

| State | On screen (§14) | What is written or deleted, where | Kept to go on | Next | Refused | No connection | A limit | Session ended |
|---|---|---|---|---|---|---|---|---|
| **Page** | the page, both ways | nothing | | Confirm | | the button stays off: "You’re offline." | | the app's usual sign-in |
| **Confirm** | the sheet | nothing | | Start | | | | |
| **Start** | "Signing out your other devices." | the flag; the store and the outbox closed (§7); the server ends the person's other sessions and deletes the reminders (§9.3); then the outbox is emptied | flag `start` | Records | "Our server isn’t answering, so nothing is deleted yet." Try again, Stop | waits, goes on by itself | | §4.4 |
| **Records** | the bar, "640 of 1,316 deleted" | records deleted at the host, up to 200 at a time (§5) | flag `records`, `deleted` | Spaces | the host's refusal, by kind: §5.4 | waits, goes on by itself | "It goes on at about 15:40.", then by itself | §4.4 |
| **Spaces** | "Deleting your private spaces." | §6 | flag `spaces` | Check | "Your private spaces didn’t load, so they aren’t deleted yet." Try again; after three tries also Go on without them | waits | as Records | §4.4 |
| **Check** | "Checking that nothing is left." | the host is listed again; whatever is found is deleted. Then the server's wait runs out (§9.3) | flag `check` | Server | back to Records | waits | as Records | §4.4 |
| **Server** | "Deleting what our server keeps." No Stop | Stripe cancelled, tokens revoked, the tables cleared (§9.4) | flag `server` | Device | by code: §9.4 | "Your records are gone. What our server keeps isn’t deleted yet." Goes on by itself | | `DATA_DELETED` means it had worked: Device. Otherwise §4.4 |
| **Device** | "Clearing this device." | the note written, then §8's keys removed, the flag last | flag `device` | Done | cannot be | needs none | | needs none |
| **Done** | "Your data is deleted" | Done removes the note | the note | the next account, or the landing | | | | |

### 4.4 Going on after a stop

- **Opened again with a live session**: it goes on by itself, from `start`
  (which is safe to call again, §9.3), and says so in one line.
- **The session ended meanwhile.** Two kinds, as everywhere in the app:
  - `OAUTH_SESSION_MISSING` (the host ended it): the page stays, "Sign in
    again to go on." with Sign in, through
    `oauthClient.signIn(handle, { redirectPath: '/settings/delete-account' })`.
  - The app's own session is gone (30 days, or a sign-out meanwhile):
    the gate draws Sign in, whose Welcome back row for the account reads
    "Deleting stopped part-way. Sign in to go on."
- **After any new sign-in** the page asks before it goes on: "Go on
  deleting?" with Go on deleting and Stop. A sign-in is a fresh start for
  whoever did it; deleting never begins by itself because of one.
  Taking a sign-in's token (`initialize()` with its `?signin=`; the iOS
  client's `completeSignIn`) sets `signIn: true` on the flag, and Go on
  clears it.
- **Stop** is offered until the Server state. It asks once ("Stop
  deleting?"), then removes the flag, opens the store again, loads, and
  lands on Settings (or in first run, when even the preferences were
  gone). Reminders were deleted at the start, so it also calls
  the reminders' own sync (`hooks/useReminders.js#syncReminders`;
  `ReminderSync` on iOS) to put this device's back.

### 4.5 Two tabs, two devices

- The work runs under a Web Lock, `tracker-deleting-<did>`
  (`navigator.locks`; nothing else in the app uses one). A tab that can't
  have it shows "It’s going on in another tab." and waits on the lock, so
  it takes over when the first is closed. Without `navigator.locks` the tab
  runs anyway: every step is safe twice.
- Every tab listens for the flag (`storage`): a tab open on Home changes to
  the `deleting` phase, and reloads to `/` when the flag goes.
- **Another device** gets 401 `DATA_DELETING` at its next request (§9.5),
  clears that account's copies and its outbox (§8), and signs it out there
  with "You chose to delete this account’s [App name] data on another
  device, so it’s signed out here." Nothing it had queued is sent.
- Two devices deleting at once: the second `start` ends the first one's
  session, and the first then clears itself as above.

## 5. Deleting the records

`src/services/accountDeletionService.js#deleteRecords`, over the pure
`src/utils/accountDeletion.js`. On iOS `AccountDeletionRunner` over
`AccountDeletion` (§15).

### 5.1 The order

As §3.1. Entries go before the trackers they name, so a stop never leaves
entries whose tracker is gone. Blocks go late: until the rest is gone, they
still hide what they hid. `profile` and `preferences` go last:
`preferences.onboardedAt` is what keeps an account from being taken for a
new one.

### 5.2 One round

1. `describeRepo(did)`: the collections present. Keep those starting with
   `to.atpota.tracker.`; order them by `recordOrder(present, fromServer)`,
   where `fromServer` is the list `start` returned (a newer app may write a
   collection this one doesn't know). Nothing outside the namespace is ever
   deleted, whatever the server says.
2. If one of them is in `/oauth/session`'s `grants.missingAppCollections`,
   stop with "Sign in again first" (§5.4): one collection the sign-in
   doesn't cover refuses its whole batch.
3. For each collection: list up to 200 records (`listRecords`, two pages of
   100, always **from the start**: a cursor over a list being deleted from
   skips), delete them in one `applyWrites`, list again, until the list is
   empty.

   ```js
   applyWrites({ repo: did, writes: [{ $type: 'com.atproto.repo.applyWrites#delete', collection, rkey }] })
   ```

   Two or more small collections may share a batch.
4. When the last is empty, do 1 again. Done when `describeRepo` names none
   of ours.

`applyWrites` is not in the app's agent yet. Add it to
`oauth-client-backend.js#_buildAgent` and `RepoAgent.swift`. The backend's
proxy passes it already, and `scopes.js#repoWritesOf` already reads its
writes.

### 5.3 The host's limits

Read in the reference server's source:

| | |
|---|---|
| writes in one `applyWrites` | 200 at most |
| what a write costs | create 3, update 2, delete 1 |
| each account, every app together | 5,000 points an hour, 35,000 a day |
| each address, all requests | 3,000 in 5 minutes (our server's, shared by everyone using the app) |

So 200 deletes cost 200 points, an account of 4,500 records takes about a
minute, and one of 30,000 about seven hours.

**The proxy says where the limit stands.** On every repo or space write
`/oauth/proxy` adds a field beside `data`, or beside `error`:

```json
{ "success": true, "data": {}, "limit": { "limit": 5000, "remaining": 612, "resetIn": 1840 } }
```

from the host's `RateLimit-Limit`, `-Remaining` and `-Reset`. `resetIn` is
seconds, worked out on the server as `RateLimit-Reset` less the same
answer's `Date`, so neither the person's clock nor ours is in it. A 429
also carries `retryAfter` (seconds, from `Retry-After`; else `resetIn`; else
60). No header needs exposing to the browser. `proxyCall` puts it on the
error (`err.limit`, `err.retryAfter`), and the agent's `applyWrites`
returns `{ data, limit }`.

**The app leaves room for the person's other apps**: it waits when
`remaining` is under a tenth of `limit`, for `resetIn` seconds. After a
429 it waits `retryAfter`, doubling from there to 15 minutes at most while
429s go on. The wait runs on `performance.now()` (`ContinuousClock` on
iOS). The clock is read once, to print "about 15:40", which is then right
by the clock the person is looking at.

### 5.4 When a batch fails

`afterFailure(error, tries)`:

| The answer | What it does |
|---|---|
| no connection, `net::`, a timeout | waits for `online`, then a new round |
| 429 | waits, §5.3 |
| 401 `OAUTH_SESSION_MISSING` / `FRONTEND_SESSION_INVALID` | §4.4 |
| 401 `DATA_DELETING` | another device has taken over: this one clears itself and is signed out (§4.5). Never the done page |
| 403 `SCOPE_MISSING` | "Sign in again first": the same `signIn` as in §4.4. An ordinary sign-in asks for every collection of ours |
| 500, 502, 503, 504 | lists again and tries again after 2, 8 and 30 s |
| any other 4xx, or a 5xx three times | that page one record at a time with `deleteRecord`; then a new round |
| a record that still can't be deleted | goes on with the rest; at the end "Your host refused to delete 3 records." with Try again. The Server state isn't reached |

A batch with a record that is already gone fails **whole** on the reference
host (a 500), which is why every batch comes from a list just read, and why
the fallback is `deleteRecord`, which doesn't mind.

**Something else keeps writing.** When three rounds in a row end with new
records to delete, the page says so: "Something else is still saving [App
name] records in this account, such as an agent. Stop it, then try again."

### 5.5 What `total` is

`accountCounts(state)` over the store as a whole load left it: trackers and
entries for the confirmation; every record of §3.1 the store holds for the
bar. While `deleted <= total`: "640 of 1,316 deleted". Past it, or with no
total: "1,340 deleted". The bar is `ProgressBar`, and without a total the
busy state of the page's own button does.

## 6. Private spaces and groups

After the public records, when `getSpaceState()` says spaces work here.
`refreshSpaces()` first, and only `listed: true` counts as having been told:
an empty answer that isn't is a failure, never "none" (architecture rule 9).

1. **Groups they are in** (`mine: false`): for each collection in
   `SPACE_COLLECTIONS[group]`, list their own records
   (`listSpaceRecords(agent, space, did, collection)`) and delete each with
   `deleteSpaceRecord`, entries first. There is no call to leave a space, so
   they stay on the member list until the owner removes them, and the page
   says so (§14.1).
2. **Groups they made** (`mine: true`): `deleteGroup(space)`. It ends the
   group for everyone. What others kept stays in those people's own
   accounts, in a space nobody can open.
3. **The personal space**: `deleteSpace(personal)`. The host deletes its
   records with it. Someone who comes back gets a new one the usual way.
4. `refreshSpaces()` again: none of theirs listed. A space already gone
   (`SpaceNotFound`) counts as deleted.

**Why groups they made are deleted.** A space belongs to the account that
made it and can't be handed over. Left standing, it would keep the person's
name, challenges and entries after "delete everything". So it goes, and the
confirmation names each group with others in it, with how many people, in
the words the app already uses for deleting one
(`utils/spacesView.js#deleteGroupWords`). Turned down: refusing to go on
until they delete their groups themselves (Apple: not "unnecessarily
difficult"), and leaving the groups with a note.

**Where spaces don't work:**

| `reason` | What the app does |
|---|---|
| `'pds'` | the host has none: skip the state |
| `'backend'` | our server has them off. Skip it, unless this device's cache (`tracker-spaces-<did>`) or snapshot names a space of theirs: then as a failure |
| listed, then failing | "Your private spaces didn’t load, so they aren’t deleted yet." Try again. After three tries also **Go on without them**, which sets `skipSpaces`, and the done page says "Your private spaces weren’t deleted. [App name] couldn’t reach them." |

Nobody is held in the flow for ever by a host that won't answer, and nobody
is told their spaces are gone when they aren't.

## 7. Holding everything else still

One question, asked everywhere: `isDeleting(did)`
(`src/state/deletionStore.js`, over the flag; `DeletionFlag.isOn(did)` in
TrackerKit, readable by the widget and the intents through the App Group).

At the start, in this order: the flag; the store closed
(`closeForDeletion()`: it bumps `sessionGen`, so an answer still under way
is dropped); `await` the drain that is running; the server's `start`; and
only once that has answered, `outbox.deleteAll(did)`. Until then nothing is
gone, and a Stop gives back what was waiting to be sent.

| What could write | Held by |
|---|---|
| every mutation | `trackerStore#enqueue` and `enqueueBatch` refuse, as `noAccount()` does signed out |
| the outbox | `flush()` returns at once, from the flag on |
| a load, and the connections' sync after it (`syncAllConnections`) | `load()` returns at once |
| the running clock | the account's clock is a record and is deleted; a clock only this device has is dropped, not logged |
| auto-share, the first post's preview | both start in the store's writers, which refuse |
| Bluesky posts under way | the composer is closed with the overlays |
| reminders | the server's rows go at `start`; `useAppReminders` isn't mounted |
| other tabs | §4.5 |
| other devices | their sessions are ended at `start` |
| **iOS**: Apple Health copying (`reconcileRecentDays`, `healthChanged`, the health refresh task), local notifications, widgets, controls, App Intents, the intent inbox | §15 |

The person may go to another account while this one waits: Accounts is one
press away on the page while it waits for a limit. The flag is per account,
so the other works as always, and coming back leads back in.

## 8. The device's copies

### 8.1 Web

`accountDeletion.js#DEVICE_KEYS` is this table, and
`accountDeletionService.js#clearDevice(did)` walks it. "At sign-out" is what
the code removed when this was written (§2).

| Key | What it is | Removed at sign-out | Here |
|---|---|---|---|
| `tracker-backend-session-<did>`, `tracker-backend-profile-<did>` | the session token, the public profile | yes | removed |
| `tracker-backend-did` | which account is in | moves on | moves on |
| `tracker-accounts` | the device's list | the entry stays, signed out | **the entry goes** (`utils/accounts.js`'s Forget) |
| `tracker-cache-v2-<did>` | the snapshot | yes | removed |
| `tracker-checkin-device-<did>`, `tracker-checkin-later-<did>`, `tracker-home-letgo-<did>` | check-in times, Later, Let go | yes | removed |
| `tracker-spaces-<did>` | the spaces' cache | yes | removed |
| `tracker-push-sent-<did>` | what the server was told of reminders | yes | removed |
| `tracker-notif-seen-<did>` | when notifications were last read | **no** | removed |
| `tracker-share-<did>` | what was shared, and milestones fired | **no** | removed |
| `tracker-challenge-notes-<did>`, `tracker-challenges-read-<did>` | challenges' notes and what was read | **no** | removed |
| `tracker-last-clock` | one map for all accounts | **no** | the account's entry goes |
| IndexedDB `tracker-outbox-v2`, store `ops` | unsent changes | **no** (kept on purpose) | every op of the DID, in one transaction: `outbox.deleteAll(did)`, new |
| report drafts (`reportDraftKey`, session storage) | an unsent report | no (the tab's life) | removed |
| the push subscription | reminders | `dropDeviceSubscription` when nobody else here uses it | the same (`forgetPushAccount(did)`) |
| `tracker-deleting-<did>` | the flag | | removed **last** |
| `tracker-deleted` | the done page's note (§4.1) | | written first; Done removes it |
| `tracker-backend-signin`, `tracker-had-session`, `tracker-spaces-support`, `tracker-push-config`, `tracker-pending-ref`, `tracker-keyboard-shortcuts`, `tracker-friends-scope`, `tracker-appview-url`, `tracker-plc-directory-url`, `ui-theme`, `tracker-update-*`, `screen-error-reload` | the device's own, no account in them | | kept |
| Cache Storage | the app's files | | kept |

Then, as `signOutEverywhere` ends: `resetTrackers`, `resetSpaces`,
`resetLibraries`, the next account if one is signed in here
(`client.nextAccount`), `location.replace('/')`. Not
`client.signOut()`: the session is already gone, and `/oauth/logout` has
nothing left to end.

A failure in one key never stops the others. Storage that can't be written
at all (a full disk, a private window) can't hold the flag either: then the
flow doesn't begin, with "This browser won’t let [App name] save anything,
so it couldn’t go on after a stop. Try another browser."

### 8.2 iOS

| Where | What | At sign-out | Here |
|---|---|---|---|
| Keychain `to.atpota.tracker.bff-session`, account = DID | the token | yes | removed; `active` moves on |
| `snapshots/<did>.json` | the snapshot | yes | removed (`snapshots.remove(did:)`) |
| `outbox/outbox.jsonl` | unsent changes | **no** | `removeQueued(where: { $0.did == did })`, then `forgetSent(of: did)` |
| `inbox/intents.jsonl` | what Siri and the widgets asked | drained (sent) | **dropped, never drained** |
| `widgets/widget-snapshot.json` | the widgets' copy | `writer.clear(did)` | the same, then every kind reloaded |
| App Group defaults with the web's names (check-in times, Later, Let go, spaces) | as 8.1 | yes | removed |
| `tracker-share-<did>` (`ShareLedger`), `tracker-notif-seen-<did>` | as 8.1 | **no** | removed |
| `tracker-last-clock` (`ClockMemory`) | as 8.1 | **no**, and nothing can | the entry goes: a new `ClockMemory.forget(did)` |
| `tracker-accounts` | the list | the entry stays | the entry goes (`BFFClient.forgetAccount`) |
| `tracker-places` (`KeptPlaces`) | where each tab was | no | `keep(nil)` when it was this account's |
| `runningClock` mirror, Live Activity | the clock | yes | the same |
| `health-device.json`, `health-overlay.json`, `health-workouts.json` | links, figures, what was agreed | yes (`forgetHealth(did:)`) | the same |
| `health-hashes.plist` | what was saved to Apple Health, by tracker | only when nobody links anything | the account's trackers' rows: `HealthSync.forgetSaved(of:)` |
| `health-anchors.plist` | how far Apple Health was read, for the device | when nothing is linked | the same |
| `*.unreadable.json` beside them | a copy of a file that couldn't be read | **no** | removed: whose it was can't be told |
| `exports/` in the temporary folder | shared exports | `ExportFile.clearSent()` | the same |
| Notifications `checkin.<id>.<date>.<n>` | reminders, waiting and shown | yes | the same |
| Spotlight index `to.atpota.tracker.trackers`, donations | names for search and Siri | yes | the same |
| `focus-filter`, `tracker-siri-tip`, `ui-theme` | the device's own | | kept |
| Background tasks `…refresh`, `…health-refresh` | | asked for again for whoever is in | the same; cancelled with nobody left |
| `tracker-deleting-<did>`, `tracker-deleted` | the flag, the done page's note | | as 8.1 |

## 9. The endpoint

`POST /account/delete` → `backend/api/account/delete.js`
(`handleAccountDelete(req, res, deps)` and `liveDeps()`, the shape of
`api/appstore/account-token.js`, so a script can drive it without Supabase),
its rules in `backend/lib/account-delete.js`. `backend/vercel.json` gets the
rewrite, a headers block for `/account/(.*)` as `/push/(.*)` has it (`POST,
OPTIONS`), and 60 s for this one function (`maxDuration`, its own key before
the glob: check on a preview deployment that it wins).

### 9.1 Asking

```http
POST /account/delete
Authorization: Bearer <the app's session token>
Content-Type: application/json

{ "did": "did:plc:…", "step": "start" }
```

`step` is `start` or `finish`. Nothing else is read.

### 9.2 Who may

Only the holder of a live session, and only for the account it is for.

| The danger | What stops it |
|---|---|
| a link someone sends | the page only *shows* two ways. Starting needs its button and a confirmation; no query, no fragment and no deep link starts or confirms. The endpoint answers POST only |
| another site posting (CSRF) | there is no cookie to ride on. The token is read from the `Authorization` header and nowhere else, never from a query, a form or a body; anything but `application/json` is 415 |
| a sign-in link carrying a session | `initialize()` already refuses one this browser didn't ask for (`?signin=`) |
| the wrong account on a device with several | `did` must be the session's: 409 `WRONG_ACCOUNT`, nothing done |
| a replay of `start` | does the same again, for the same account |
| a replay of `finish` | the session is over: 401 `DATA_DELETED` |
| a stolen session token | it can delete every record already, one at a time, through the proxy. This adds what the server keeps. Asking for a fresh sign-in was turned down: it stops no one who holds the token at the proxy, and Apple's rule is against making it harder |
| a call when the records aren't gone | the server asks the host itself (`RECORDS_LEFT`) |

The endpoint logs the step, the code and the counts, never the token, and
the DID no more than the other handlers do. It needs no limiter of its own:
it only ever deletes the caller's rows, and doing it twice is nothing.

### 9.3 `start`

Nothing is deleted at the host by the server, ever. `start`:

1. reads the session **from the table**, not the 60-second cache
   (`tokenDidCache`), and drops the account's entries from that cache;
2. calls `trackerapp_start_account_deletion(did, token)`: every **other**
   session of the account is ended (`user_did` emptied, `ended_for =
   'data_deleting'`), the reminders are deleted, and the caller's row gets
   `delete_after`;
3. answers.

```json
{ "success": true, "others": 2, "wait": 65,
  "collections": ["to.atpota.tracker.number", "…"], "issuer": "https://bsky.social" }
```

`wait` is how many seconds before `finish` is taken. Another copy of our
server may still know an ended session for 60 seconds, and could pass on one
last write; so it is 65 when a session was ended, else 0. The app counts it
from when the answer came. Most deletions take longer anyway.

Called again (every time the app is opened again), it does the same,
ending whatever has signed in since.

### 9.4 `finish`

In this order, stopping at the first that fails:

1. The session, from the table. It must have `delete_after`, and no other
   live session may exist: else 409 `NOT_STARTED`, and the app calls `start`
   again. Not yet time: 409 `TOO_SOON` with `retryAfter`.
2. The host is asked, without a sign-in (`describeRepo` at
   `lib/push.js#pdsFor(did)`, 8 s): any of `APP_COLLECTIONS` present is 409
   `RECORDS_LEFT` with `collections`. An account the host says is gone,
   deactivated, suspended or taken down has nothing we can be asked to
   leave: go on. No answer is 503 `HOST_UNREACHABLE`.
3. Stripe (§11.1). A failure is 502 `SUPPORT_NOT_CANCELLED`, with nothing on
   the server deleted yet.
4. The tokens are revoked at the host (`oauthClient.revokeSession(did)`,
   5 s). It never stops the rest: `revoked` is `true`, `false`, or `null`
   when there was no session to revoke, as on a second try.
5. `trackerapp_delete_account(did, 'data_deleted')` (§10), one transaction.
   A failure is 500 `SERVER_DELETE_FAILED`; trying again does the whole
   thing again.
6. When the answer says `board`, `trackerapp_refresh_leaderboard()`. It
   never fails the request.

```json
{ "success": true, "revoked": true, "support": { "stripe": 1, "apple": 0, "patreon": 0 } }
```

An answer that is lost is asked for again, and that is 401 `DATA_DELETED`,
which only a `finish` that worked leaves on the session that asked for it:
the app takes it as success, with `revoked` and `support` unknown (the page
kept what `supporterService.js#fetchSupportInfo` said before it began, and
uses that).

| Status, code | When | The app |
|---|---|---|
| 400 `BAD_REQUEST` | no `did`, or a `step` it doesn't know | a fault of ours: "Our server isn’t answering." Try again |
| 401 `FRONTEND_SESSION_INVALID` | no session, or one run out | §4.4 |
| 401 `DATA_DELETED` | this session's `finish` has worked | done: Device |
| 401 `DATA_DELETING` | another device's `start` ended it | §4.5 |
| 401 `ACCOUNT_DELETED` | ended because the host deleted the account (§12) | clears this device, as §4.5 |
| 405, 415 | not a POST, not JSON | |
| 409 `WRONG_ACCOUNT` | | reads the session again; the flow is for the account in its flag |
| 409 `NOT_STARTED` | | `start` again |
| 409 `TOO_SOON` `{ retryAfter }` | | waits, without a word of its own |
| 409 `RECORDS_LEFT` `{ collections }` | | back to Records |
| 502 `SUPPORT_NOT_CANCELLED` | | its line, Try again |
| 503 `HOST_UNREACHABLE` | | "Your host isn’t answering." Goes on by itself |
| 503 `VALIDATION_TRANSIENT_ERROR`, `not_configured` | the session store failed, or isn't set up | Try again |
| 500 `SERVER_DELETE_FAILED` | | its line, Try again |

### 9.5 The other endpoints

- `frontendSessionStore.validateWithDetails` also reads `ended_for` (so 028
  must be applied **before** this backend is deployed). An ended row answers
  no DID and `ended`. `/oauth/session`, `/oauth/proxy` and
  `/account/delete` then answer 401 with `DATA_DELETED`, `DATA_DELETING` or
  `ACCOUNT_DELETED`; the others keep their plain 401.
  Each also carries `authenticated: false`, which an app from before this
  reads as a session that ran out.
- `SIGN_IN_CODES` (`oauth-client-backend.js`) and `BFFClient.failure` learn
  the three codes. `DATA_DELETING` and `ACCOUNT_DELETED` clear the account's
  copies on this device (§8), where a session that ran out only signs it
  out. `DATA_DELETED` is the answer to a `finish` asked twice (§9.4).
- `/oauth/session` also returns `issuer` (from the token's `iss`; §13).
- `/oauth/proxy` returns `limit` and `retryAfter` (§5.3).

### 9.6 Turned down

- **The server deletes the records** (a queue, a schedule). It would go on
  with the app closed, but needs the tokens kept for hours after someone
  asked for them to go, a new kind of server for this one thing, and hides a
  refusal the person could act on. For an account of tens of thousands it
  would be kinder: §20.
- **One call, no `start`.** Another device would write records back while
  this one deletes.
- **A list of deleted accounts**, to keep them out for good. It is itself a
  record of them. The ended sessions cover the 30 days they could matter.

## 10. The SQL

`sql/028_account_deletion.sql`, whole. **It has not been run**: there was no
Postgres on this machine and nothing could be downloaded. Prove it as 027
was, in PGlite over `001` to `027` with Supabase's roles, twice in a row,
before it goes near the live project.

**Before applying**, on the live project, because of what
`trackerapp_025_review_fixes` left there:

```sql
select table_name, column_name, data_type from information_schema.columns
 where table_schema = 'trackerapp' and table_name = 'trackerapp_inactive_accounts';
select p.proname, pg_get_functiondef(p.oid) from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'trackerapp';
select jobname, schedule, command from cron.job;
```

If the table is there: nothing in this repository writes or reads it. Drop
it and its purge function once you have read that function and nothing calls
it; if you keep them, add the table to `trackerapp_delete_account` and to
§3.3.

```sql
-- ============================================================================
-- 028_account_deletion.sql: deleting an account (trackerapp schema)
-- docs/design/account-deletion.md §10. Run after 027, BEFORE the backend and
-- the consumer that call it. Idempotent: safe to run again.
-- ============================================================================

-- ── 1. Sessions a deletion has ended ────────────────────────────────────────
-- user_did is NOT NULL, so an ended row holds '' in its place: no account is
-- left on it, and its device is told why until the token runs out.
ALTER TABLE trackerapp.trackerapp_frontend_sessions ADD COLUMN IF NOT EXISTS ended_for TEXT;
ALTER TABLE trackerapp.trackerapp_frontend_sessions ADD COLUMN IF NOT EXISTS delete_after TIMESTAMPTZ;

COMMENT ON COLUMN trackerapp.trackerapp_frontend_sessions.ended_for
  IS 'why a deletion ended this session: data_deleting (another device began one), data_deleted (this one finished it) or account_deleted (the network said so); NULL while it is live';
COMMENT ON COLUMN trackerapp.trackerapp_frontend_sessions.delete_after
  IS 'set by trackerapp_start_account_deletion on the session that is deleting: when finish is taken';

-- ── 2. Finding an account's notifications ───────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_actor
  ON trackerapp.trackerapp_notifications(actor_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_reason
  ON trackerapp.trackerapp_notifications(reason_uri);

-- ── 3. Accounts the network says are not there now (PRIVATE) ────────────────
-- Their index rows are deleted; this row is how the consumer knows to read
-- them again if they come back.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_paused_accounts (
  did        TEXT PRIMARY KEY,
  status     TEXT NOT NULL,
  since      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE trackerapp.trackerapp_paused_accounts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_paused_accounts FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_paused_accounts TO service_role;

-- ── 4. Every account we hold something of (PRIVATE) ─────────────────────────
-- For the consumer: is an account in a notice ours, and the weekly look.
CREATE OR REPLACE VIEW trackerapp.trackerapp_account_dids
WITH (security_invoker = true) AS
            SELECT did FROM trackerapp.trackerapp_tracker_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_entry_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_challenge_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_challenge_participant_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_folder_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_comment_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_follow_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_like_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_block_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_progress_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_referral_records
  UNION ALL SELECT sub FROM trackerapp.trackerapp_oauth_sessions
  UNION ALL SELECT user_did FROM trackerapp.trackerapp_frontend_sessions WHERE user_did <> ''
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_subscriptions
  UNION ALL SELECT reporter_did FROM trackerapp.trackerapp_reports
  UNION ALL SELECT did FROM trackerapp.trackerapp_supporter_entitlements WHERE did IS NOT NULL
  UNION ALL SELECT did FROM trackerapp.trackerapp_appstore_accounts;
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- The accounts after p_after, in order, a page at a time.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_next_dids(p_after TEXT, p_limit INTEGER)
RETURNS SETOF TEXT
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT DISTINCT did FROM trackerapp.trackerapp_account_dids
   WHERE did > COALESCE(p_after, '')
   ORDER BY did
   LIMIT LEAST(GREATEST(COALESCE(p_limit, 500), 1), 1000);
$$;

-- ── 5. The index's copy of one account ──────────────────────────────────────
-- What the account wrote, and the notifications to it and from it. What other
-- people wrote (their follows, replies, invitations naming it) is theirs.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_forget_index(p_did TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '25s'
AS $$
DECLARE
  v_table TEXT;
  v_rows  BIGINT;
  v_total BIGINT := 0;
  v_board BOOLEAN;
BEGIN
  IF p_did IS NULL OR p_did !~ '^did:[a-z0-9]+:.+$' THEN
    RAISE EXCEPTION 'trackerapp_forget_index: not a DID' USING ERRCODE = '22023';
  END IF;

  -- Asked first: afterwards nothing says they were on it.
  SELECT EXISTS (
    SELECT 1 FROM trackerapp.trackerapp_challenge_leaderboard
     WHERE participant_did = p_did
        OR starts_with(challenge_uri, 'at://' || p_did || '/')
  ) INTO v_board;

  FOREACH v_table IN ARRAY ARRAY[
    'trackerapp_entry_records',
    'trackerapp_tracker_records',
    'trackerapp_challenge_records',
    'trackerapp_challenge_participant_records',
    'trackerapp_folder_records',
    'trackerapp_comment_records',
    'trackerapp_follow_records',
    'trackerapp_like_records',
    'trackerapp_block_records',
    'trackerapp_progress_records',
    'trackerapp_referral_records'
  ] LOOP
    EXECUTE format('DELETE FROM trackerapp.%I WHERE did = $1', v_table) USING p_did;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    v_total := v_total + v_rows;
  END LOOP;

  DELETE FROM trackerapp.trackerapp_notifications
   WHERE recipient_did = p_did OR actor_did = p_did;
  GET DIAGNOSTICS v_rows = ROW_COUNT;

  RETURN jsonb_build_object('rows', v_total, 'notifications', v_rows, 'board', v_board);
END;
$$;

-- ── 6. The standings, worked out again ──────────────────────────────────────
-- Only a materialized view's owner may refresh it, so this one runs as its
-- owner. It takes nothing and answers nothing.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_refresh_leaderboard()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET statement_timeout = '25s'
AS $$
BEGIN
  REFRESH MATERIALIZED VIEW CONCURRENTLY trackerapp.trackerapp_challenge_leaderboard;
END;
$$;

-- ── 7. The start ────────────────────────────────────────────────────────────
-- NULL when p_token isn't a live session of p_did.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_start_account_deletion(p_did TEXT, p_token TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_after  TIMESTAMPTZ;
  v_others BIGINT;
BEGIN
  -- Two devices at once: one after the other.
  PERFORM pg_advisory_xact_lock(hashtextextended('trackerapp_delete:' || p_did, 0));

  SELECT s.delete_after INTO v_after
    FROM trackerapp.trackerapp_frontend_sessions s
   WHERE s.token = p_token AND s.user_did = p_did AND s.expires_at > NOW();
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  UPDATE trackerapp.trackerapp_frontend_sessions
     SET user_did = '', ended_for = 'data_deleting', delete_after = NULL
   WHERE user_did = p_did AND token <> p_token;
  GET DIAGNOSTICS v_others = ROW_COUNT;

  DELETE FROM trackerapp.trackerapp_push_schedules WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_push_subscriptions WHERE did = p_did;

  -- 65 s: a copy of the backend may know an ended session for 60 s more.
  v_after := GREATEST(
    COALESCE(v_after, NOW()),
    CASE WHEN v_others > 0 THEN NOW() + INTERVAL '65 seconds' ELSE NOW() END
  );
  UPDATE trackerapp.trackerapp_frontend_sessions
     SET delete_after = v_after
   WHERE token = p_token;

  RETURN jsonb_build_object(
    'others', v_others,
    'wait', GREATEST(0, CEIL(EXTRACT(EPOCH FROM (v_after - NOW()))))::INTEGER
  );
END;
$$;

-- ── 8. Everything the server keeps about one account ────────────────────────
-- One transaction. p_ended: 'data_deleted' (the person asked, in the app) or
-- 'account_deleted' (the network said the account is gone).
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_delete_account(p_did TEXT, p_ended TEXT DEFAULT 'data_deleted')
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '25s'
AS $$
DECLARE
  v_index   JSONB;
  v_reports BIGINT;
  v_stripe  BIGINT;
  v_live    JSONB;
  v_apple   BIGINT;
  v_patreon BIGINT;
BEGIN
  IF p_ended IS NULL OR p_ended NOT IN ('data_deleted', 'account_deleted') THEN
    RAISE EXCEPTION 'trackerapp_delete_account: unknown reason' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('trackerapp_delete:' || p_did, 0));

  -- The index's copy (and the check that p_did is a DID).
  v_index := trackerapp.trackerapp_forget_index(p_did);

  -- Signing in. Rows that have run out, anyone's, are swept with it: nothing
  -- else does, and an ended row must not stay for ever.
  UPDATE trackerapp.trackerapp_frontend_sessions
     SET user_did = '', ended_for = p_ended, delete_after = NULL
   WHERE user_did = p_did;
  DELETE FROM trackerapp.trackerapp_frontend_sessions WHERE expires_at < NOW();
  DELETE FROM trackerapp.trackerapp_oauth_sessions WHERE sub = p_did;
  DELETE FROM trackerapp.trackerapp_oauth_state
   WHERE expires_at < NOW() OR position(p_did IN state_data::TEXT) > 0;
  DELETE FROM trackerapp.trackerapp_oauth_locks
   WHERE key = '@atproto-oauth-client-' || p_did;
  DELETE FROM trackerapp.trackerapp_oauth_wanted WHERE did = p_did;
  -- The kinds of record stay: every sign-in's scopes are checked against them.
  UPDATE trackerapp.trackerapp_oauth_collections
     SET requested_by = 'deleted' WHERE requested_by = p_did;

  -- Reminders.
  DELETE FROM trackerapp.trackerapp_push_schedules WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_push_subscriptions WHERE did = p_did;

  -- Reports they sent. One about them is someone else's.
  DELETE FROM trackerapp.trackerapp_reports WHERE reporter_did = p_did;
  GET DIAGNOSTICS v_reports = ROW_COUNT;

  -- Support. A Stripe row stays with no account on it, so that a late event
  -- finds it and stops there (backend/api/stripe/webhooks.js); an App Store
  -- row stays as Apple's own purchase, for whoever restores it.
  SELECT COALESCE(jsonb_agg(e.external_id), '[]'::JSONB) INTO v_live
    FROM trackerapp.trackerapp_supporter_entitlements e
   WHERE e.did = p_did AND e.provider = 'stripe'
     AND e.state IN ('active', 'grace', 'billing_retry');
  UPDATE trackerapp.trackerapp_supporter_entitlements
     SET did = NULL, state = 'inactive', tier = NULL, product_id = NULL,
         customer_ref = NULL, will_renew = FALSE, updated_at = NOW()
   WHERE did = p_did AND provider = 'stripe';
  GET DIAGNOSTICS v_stripe = ROW_COUNT;
  UPDATE trackerapp.trackerapp_supporter_entitlements
     SET did = NULL, customer_ref = NULL, updated_at = NOW()
   WHERE did = p_did AND provider = 'apple';
  GET DIAGNOSTICS v_apple = ROW_COUNT;
  DELETE FROM trackerapp.trackerapp_supporter_entitlements
   WHERE did = p_did AND provider = 'patreon';
  GET DIAGNOSTICS v_patreon = ROW_COUNT;
  DELETE FROM trackerapp.trackerapp_appstore_accounts WHERE did = p_did;
  IF to_regclass('trackerapp.trackerapp_supporters_016') IS NOT NULL THEN
    EXECUTE 'DELETE FROM trackerapp.trackerapp_supporters_016 WHERE did = $1' USING p_did;
  END IF;

  DELETE FROM trackerapp.trackerapp_paused_accounts WHERE did = p_did;

  RETURN jsonb_build_object(
    'index', v_index,
    'reports', v_reports,
    'support', jsonb_build_object('stripe', v_stripe, 'apple', v_apple, 'patreon', v_patreon),
    'stripe_live', v_live
  );
END;
$$;

-- ── 9. Grants ───────────────────────────────────────────────────────────────
-- The server's key only. Never a signed-in or signed-out browser.
REVOKE ALL ON FUNCTION trackerapp.trackerapp_next_dids(TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_forget_index(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_refresh_leaderboard() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_start_account_deletion(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_delete_account(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_next_dids(TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_forget_index(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_refresh_leaderboard() TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_start_account_deletion(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_delete_account(TEXT, TEXT) TO service_role;
GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO service_role;

NOTIFY pgrst, 'reload schema';
```

Things to prove, since they were reasoned and not run:

- every function but the refresh runs with the caller's rights. The backend
  and the consumer use the service key, which passes row security;
- `SET statement_timeout` on a function takes effect only because PostgREST
  lifts it onto the transaction (12 and later). On an older one the role's
  own limit holds (8 s for Supabase's API roles by default);
- `REFRESH … CONCURRENTLY` inside a function, with the unique index
  `idx_trackerapp_challenge_leaderboard_unique` in place, and the function's
  owner being the view's;
- the refresh is its own call on purpose: a slow one must not undo a
  deletion;
- a `did:web` that is another's prefix can take that other's sign-in in
  progress with it (`position`). They press Sign in again.

## 11. Support that is paid for

### 11.1 Stripe

In `finish`, before anything is deleted (`backend/lib/stripe.js`, a new
`endSupport(did)`):

1. The subscriptions: the account's Stripe rows, and
   `stripe.subscriptions.search({ query: "metadata['user_did']:'<did>'" })`
   for one whose webhook never reached us. Search runs a little behind, so
   the rows are what counts; the search is best effort. The DID is checked
   against `^did:[a-z0-9]+:[A-Za-z0-9._:%-]+$` before it goes in a query.
2. Each that isn't already over is cancelled now, with no refund and no last
   invoice (`cancel(id, { invoice_now: false, prorate: false })`). Already
   cancelled or missing is done.
3. For each, `store.apply({ provider: 'stripe', externalId, did, state:
   'inactive' })`, so that one the search found has a row to leave behind.
4. The DID and handle are taken out of the metadata of the subscription and
   the customer. Best effort: the row is what stops a late event.

Stripe not set up (`getStripe()` null) with a live Stripe row is
`SUPPORT_NOT_CANCELLED`, never "fine".

**The webhook's new rule** (`api/stripe/webhooks.js`, before
`resolveUserDid`): a Stripe row that exists with no DID is one a deletion
ended. Answer 200, never look its account up, and if the event says the
subscription is still live, cancel it. That second half is what ends the
billing of someone who deleted their account at the host and never used our
page: at the subscription's next event, which is its renewal at the latest.
**To see in Stripe's test mode**: that the invoice a renewal has just
drafted isn't then collected. The consumer logs the ids it left live
(`stripe_live`), and the owner can cancel them by hand the same day.

### 11.2 The App Store

We can't cancel it, and Apple goes on billing. Both apps say so before and
after, with the way to stop it: the subscriptions sheet in the iOS app
(`AppStoreSupport.manage()`), and
`https://apps.apple.com/account/subscriptions` on the web.

The random ID is deleted and the purchase is left with no account. It can
be claimed again by Restore, by whoever is signed in and holds that Apple
Account's purchase: the person coming back, or carrying on as another of
their accounts.

But only by Restore. Today `verify` gives an unclaimed purchase to whoever
is signed in, and the iOS app hands every renewal over by itself
(`AppStoreSupport.settle`): the next account on the phone would get a public
supporter badge nobody asked for. So `POST /appstore/verify` takes
`claim: true`, sent by Restore alone. A purchase that carries a random ID we
no longer know, with no `claim`, is answered 200 with the caller's own
support and left unclaimed. A purchase with no random ID at all is claimed
as today.

### 11.3 Patreon

The row was written by hand and is deleted. Patreon goes on billing, and the
page says so.

## 12. The consumer's account events

Jetstream sends every account's `account` events whatever collections are
asked for:

```json
{ "did": "did:plc:…", "time_us": 0, "kind": "account",
  "account": { "active": false, "did": "did:plc:…", "seq": 0, "status": "deleted", "time": "…" } }
```

`index.js#onEvent` gets a branch for them before the commit test, calling a
new `src/accounts.js` (`onAccount(event)`), which:

1. **Is it ours?** With `active: true`, only a DID in the paused set matters
   (read from `trackerapp_paused_accounts` at launch, kept in memory).
   Otherwise one look at `trackerapp_account_dids` for the DID. Almost every
   event ends here.
2. **Is it true?** The event is what one server said, and after a move it
   may be the *old* host's. Ask the account's present host, from its DID
   document: `com.atproto.sync.getRepoStatus`. A document that is itself
   gone from the directory (410) is a deleted account. A `did:web` whose
   document can't be had is only no answer: a web server has bad days.
3. **Act on what the host said**, not on the event:

| The host says | What we do | Why |
|---|---|---|
| deleted, or it has no such account | `trackerapp_delete_account(did, 'account_deleted')` | the original is gone, and so is whoever our server kept the rest for |
| deactivated | `trackerapp_forget_index(did)`, and a row in `…_paused_accounts` | the person hid their account; its records can't be read at the host, so neither should they be here. Signing in and support are left: they may be back tomorrow |
| suspended, taken down | the same | the host no longer shows it, so we don't |
| `desynchronized`, `throttled` | nothing | the servers' own trouble, not the account's |
| not active, with no reason or one we don't know | as deactivated | |
| active, and it was paused | read it all again from the host, then delete the row | |
| active, and it wasn't | nothing | an old host's notice after a move |
| no answer | ask again after 1, 5, 30 and 120 minutes; then as deactivated, with status `unreachable` | a copy deleted by mistake is read again; one kept by mistake breaks the policy |

4. When `forget_index` or `delete_account` says `board`, call
   `trackerapp_refresh_leaderboard()`.

**Against its own buffer.** `db.js` holds rows for a second before it writes
them, and one held for the account would come back after the purge. A new
`forgetBuffered(did)` drops every held row and delete of the DID (and
notifications to it or from it) and waits for a flush under way; it runs
just before the function is called. Events of one DID go one after another.
Both Jetstream hosts deliver each event, and a restart rewinds five seconds:
doing any of this twice is nothing.

**Coming back.** `backfill.js`'s `ingest`, `resolvePds` and `listRecords`
move to `src/ingest.js`, used by both. A re-read upserts, but it doesn't
write notifications: they would light everyone's bell again for old likes.

**Once a day** (and a minute after launch): each account in
`…_paused_accounts` is asked about again, and the table above is followed.
The sessions that have run out are deleted (`expires_at` passed), which
nothing does today, so that an ended one's mark goes within its 30 days.
**Once a week**, one account a second: every account in
`trackerapp_next_dids`, so that a notice missed while the consumer was down
is caught. Here no answer isn't news: it only writes a row with status
`unreachable`, and the index's copy goes when that row is 30 days old. A
host that is only silent never has the server's own part deleted. Both looks
also call the refresh, which nothing has been doing.

**One record deleted.** Today deleting a like, a follow, a reply, a join, an
invitation or a referral leaves the notification it caused, which holds a
copy of the record. On a delete in a collection with `notify`, also delete
`trackerapp_notifications` where `reason_uri` is the record's:
`enqueueDelete({ table, uri, column: 'reason_uri' })`.

`DRY_RUN` logs all of it and writes none. `backfill.js` skips accounts that
are paused or gone.

**Turned down**: hiding a paused account's rows with a filter in every
view, policy and query. There are dozens of reads, and one forgotten shows
someone who hid themselves.

## 13. The host's page

`https://<authorization server>/account`. For an account on
`*.host.bsky.network` that is `https://bsky.social/account`: the page is on
the server that signs people in, not the one that keeps their records.

- **Which server**: `issuer` from `/oauth/session` (the `iss` of the token
  we hold), else `services/identityService.js#resolveSignInHost(did)` (the
  same on iOS). With neither, the button is off with "Your host didn’t
  answer. Try again."
- **Which path**: `/account`. The reference host has answered there since
  its account pages exist; Delete account has been on it since June 2026.
  `config/pdsHosts.js` may name another for a host (`accountPath`), for one
  found to differ.
- **There**, the person signs in to their host if they haven't, chooses
  Account, then Delete account, gets a code by email and gives it with their
  password. We say the two steps and no more: the page is the host's to
  change.
- A plain link in a new tab (`rel="noopener"`), and Safari on iOS
  (`openURL`), not a sheet of ours: they type their password there.
- When the host deletes the account, the network tells our index (§12), and
  the server's part goes too. The page says so.

A deeper address exists on newer reference hosts
(`/account/u/<did>/manage`). Not used: an older or another host may have
nothing there, and signed out it leads to the same sign-in.

## 14. The words

Pure functions in `src/utils/accountDeletion.js` and
`TrackerKit/Util/You/AccountDeletion.swift`, held to each other by the
Swift tests' copies. iOS differs only where a row below says so. Figures go
through `format.js#formatNum`; "1 tracker", "1 entry", "1 record".

### 14.1 The page: `/settings/delete-account`

The row in Settings, last in **Your account** (`SettingsRows.jsx`,
`SettingsRows.swift` after `agent`), on Settings only, not on You:
"Delete account", with no value and no colour of its own. The page is
`screens/settings/DeleteAccount.jsx`, `<main data-screen="delete-account">`,
Back to Settings (`useYouBack('settings')`). Signed out, the address is the
sign-in, which returns to it.

h1 **Delete account**

**Delete my [App name] data** (Section)

> Your Atmosphere account stays, with everything other apps keep in it. This
> goes:

| Line | When |
|---|---|
| "11 trackers, 1,204 entries, and your check-ins, areas, boards and challenges" | a whole load came back; else "Your trackers and entries, check-ins, areas, boards and challenges" |
| "Your follows, likes, replies and blocks, your [App name] profile and your settings" | always |
| "Your private space, and what you added to groups" | they have either |
| "What our server keeps about you: sign-ins, reminders, reports you sent and supporter status" | always |
| "What’s on this device" | always |

Then, each only when it is so:

| Line | When |
|---|---|
| "2 groups you made go for everyone in them: Crew km (4 people), Sunday swims (2 people)." | a group they made has others in it |
| "You stay on the member list of groups you’re in until their owners remove you." | they are in someone else's |
| "Challenges you made end for everyone. The trackers people joined with stay theirs." | they made one |
| "Your support through Stripe ends. The days left aren’t refunded." | Stripe is live |
| "Apple goes on billing your support until you cancel it." with **Manage subscription** | the App Store's is live |
| "Patreon goes on billing until you cancel there." | Patreon's is live |
| "Your host may only let an app delete about 5,000 records an hour, so this can take about 3 hours. You can close [App name] and go on later." | over 4,500 records; hours are total ÷ 4,500, rounded up; over 31,500, "about 2 days" (÷ 31,500) |

> Every other device is signed out.

**This stays** (a List):

- "Posts you shared to Bluesky"
- "Books in Bookhive and films in Popfeed" (when they have a tracker of
  either)
- iOS, when something is saved to it: "What [App name] saved to Apple Health"
- "Copies others already made"
- "What others wrote to you, and any report they sent"

Buttons: **Download your data** (secondary; the row's own `exportAllJson`,
with `accountPartsHold` and its note as in Your data) and **Delete my data**
(danger).

**Delete my whole account** (Section)

> This deletes the account itself: your Bluesky, and what every other
> Atmosphere app keeps in it. It’s done on bsky.social’s own page, with your
> password and a code by email. Choose Account there, then Delete account.
>
> Once it’s gone, we delete what our server keeps.

When Stripe is live: "Delete your [App name] data first, so your support
through Stripe stops."

Button: **Open bsky.social** (secondary, with the link-out arrow). Under it:
"No such page? Ask your host."

### 14.2 The confirmation

`ResponsiveSheet` as `SignOut.jsx` has it; `ConfirmSheet` on iOS. One step.
Nothing to type (turned down: a typed handle guards a button that already
asks once, says how much goes, and offers the download first).

> **Delete your [App name] data?**
> 11 trackers and 1,204 entries, and everything else [App name] keeps in
> this account. This can’t be undone.

With no whole load: "Everything [App name] keeps in this account." With
nothing in it: "This account has nothing in it yet. What our server and this
device keep goes too." Groups with others in them are said again here, by
name.

**Keep it** · **Delete it all** (danger; busy: "Deleting")

### 14.3 While it goes on

h1 **Deleting your data**, and `@handle` under it.

| When | Line | Buttons |
|---|---|---|
| Start | "Signing out your other devices." | Stop |
| Records | the bar; "640 of 1,316 deleted" or "640 deleted" | Stop |
| Spaces | "Deleting your private spaces." | Stop |
| Check | "Checking that nothing is left." | Stop |
| Server | "Deleting what our server keeps." | |
| Device | "Clearing this device." | |
| under all but the last two | web: "Keep this page open. If it closes, it goes on when you come back." iOS: "Keep [App name] open. If you leave, it goes on when you come back." | |
| gone on with by itself | "Going on where it stopped." | Stop |
| after a sign-in | h1 "Go on deleting?" "You started deleting this account’s [App name] data. 640 records are gone." | **Go on deleting** (danger) · Stop |
| another tab | "It’s going on in another tab." | |

The line is a `role="status"`; the bar has the figure as its value. The page
has no other way out: no Esc, no Back. Accounts is offered while it waits
for a limit ("Use another account meanwhile"). The screen is kept on while
batches are being sent, not while it waits (`hooks/useWakeLock.js`;
`keepsAwake` on iOS).

**Stop** asks: "Stop deleting?" "What’s gone stays gone. The rest stays in
your account, and you can start again from Settings." **Go on deleting** ·
**Stop**. After it, a toast: "Stopped. 640 records were deleted."

### 14.4 When it can't go on

| When | Line | Buttons |
|---|---|---|
| offline | "You’re offline. It goes on when you’re back." | Stop |
| the host's limit | "Your host limits how much can be deleted at a time. It goes on at about 15:40." (another day: "tomorrow at about 09:10") | Use another account meanwhile · Stop |
| the host doesn't answer | "Your host isn’t answering." | Try again · Stop |
| the host refused some | "Your host refused to delete 3 records." | Try again · Stop |
| a sign-in that covers too little | "Sign in again first, so [App name] may delete everything it saved." | Sign in · Stop |
| the host ended the sign-in | "Sign in again to go on." | Sign in · Stop |
| something writes meanwhile | "Something else is still saving [App name] records in this account, such as an agent. Stop it, then try again." | Try again · Stop |
| spaces | "Your private spaces didn’t load, so they aren’t deleted yet." | Try again · Go on without them (after three) · Stop |
| our server, at the start | "Our server isn’t answering, so nothing is deleted yet." | Try again · Stop |
| the same, going on after a stop | "Our server isn’t answering." (some of it is gone by then) | Try again · Stop |
| our server, at the end | "Your records are gone. What our server keeps isn’t deleted yet." | Try again |
| Stripe | "Your support through Stripe couldn’t be cancelled, so what our server keeps isn’t deleted yet." | Try again |
| no storage | "This browser won’t let [App name] save anything, so it couldn’t go on after a stop. Try another browser." | |

"At the end" and Stripe also carry, after three tries, "If it keeps failing,
write to contact@atpota.to." (`CONTACT_EMAIL`): something to do that isn't
the only way.

### 14.5 Done

h1 **Your data is deleted**

> Your [App name] records, what our server kept and what was on this device
> are gone. Your Atmosphere account is still yours.

Then, each only when it is so:

- "Your support through Stripe is cancelled."
- "Apple goes on billing your support until you cancel it." **Manage
  subscription**
- "Patreon goes on billing until you cancel there."
- "Your private spaces weren’t deleted. [App name] couldn’t reach them."
- `revoked: false`: "Your host may still list [App name] as a connected app.
  You can remove it there."
- another account here: "You’ll carry on as @x." (`carryOnWords`)

**Done**. It goes to Home as the next account, or to the landing.

### 14.6 Elsewhere

| Where | Words |
|---|---|
| another device, `DATA_DELETING` | "You chose to delete this account’s [App name] data on another device, so it’s signed out here." (a toast on the web, `ToastCenter` on iOS) |
| any device, `ACCOUNT_DELETED` | "This account was deleted at its host, so it’s signed out here." |
| Welcome back | "Deleting stopped part-way. Sign in to go on." |
| iOS, an intent or a control meanwhile | "You’re deleting this account’s data." |
| iOS widgets | as signed out |

## 15. iOS

The same contract. What is the platform's own:

- **Files.** `TrackerKit/Util/You/AccountDeletion.swift` (the pure model, the
  words), `TrackerKit/Services/AccountDeletionRunner.swift` (an actor over
  `RepoAgent`), `TrackerKit/Store/DeletionFlag.swift` (the App Group's key),
  `Tracker/Screens/Settings/DeleteAccountView.swift` and
  `DeletingAccountView.swift`. `RowID.deleteAccount` last in `.account`
  (`Util/You/SettingsRows.swift`), opening a page.
- **The gate.** `GatePhase` gains `.deleting` and `.deleted`;
  `AppRootView`'s Gate draws them. `GatePhase` is `CaseIterable`: the tests
  that walk it will ask for both.
- **Leaving.** `StoreSignOut.Leaving` gains `.deleted`, and `StoreSignOut` a
  `accountDeleted()`: `leaving(did, .deleted)`, the queue emptied, then as
  `resetAfterSignOut`. Every place in `AccountChangeHub` does what it does
  for `.signedOut`, except:

  | Handler | `.deleted` |
  |---|---|
  | `InboxAccountHandler` | drops the lines of this account; never drains |
  | `HealthAccountHandler` | also `HealthSync.forgetSaved(of:)` for its trackers, and the unreadable copies |
  | `SupportAccountHandler` | `forgetToken(of:)`, as now |
  | `ShellAccountHandler` | also `KeptPlaces.keep(nil)` |

  `DATA_DELETING` and `ACCOUNT_DELETED` from any call go the same way, not
  through `sessionEnded()`, which keeps everything.
- **Holding still.** `DeletionFlag.isOn(did)` is asked by
  `TrackerStore.enqueue`, `flush`, `load`, `syncAllConnections`,
  `reconcileRecentDays` and `healthChanged`; by the inbox's writer in the
  widget and in the app's intents (they answer "You’re deleting this
  account’s data."); by `ReminderSync`. Notifications waiting are removed at
  the start. Nothing is written to Apple Health meanwhile, and what is there
  stays.
- **In the background.** The batch in flight is finished under
  `withBackgroundTime`. After that the refresh task (`…refresh`) does one
  round when the system gives it one, and the rest waits for the app. Turned
  down: `BGContinuedProcessingTask`, whose progress must move or it is
  ended, and a limit is an hour's wait.
- **When it finishes in the background**, the done page is there at the next
  launch (the note). No notification: the app may not be allowed one.
- **The host's page** opens in Safari (`openURL`), never `SFSafariView` nor
  the sign-in's web session.
- **Subscriptions**: `AppStoreSupport.manage()`; Restore sends `claim: true`
  (§11.2).
- **A sample account** (`-fixture`) has the page, and its Delete my data runs
  against the fixtures' fake server.

## 16. Other documents that change

### 16.1 `src/constants/legal.js`

`POLICY_DATE` moves to the day it ships. Never before §18's step 4: a policy
mustn't promise what isn't there.

```js
// PRIVACY, 'What you save in your account', the Deleting item becomes
'**Deleting:** you can delete a tracker, an entry, or everything {app} keeps in your account (Settings, Delete account). Copies other services already made may remain.',

// PRIVACY, 'What our server keeps': the end of the Reports item becomes
'… We keep a report as long as we need it to review and act on it. Deleting your {app} data deletes the reports you sent.',

// PRIVACY, 'What our server keeps': the end of the Index item becomes
'… When a record is deleted from an account, or the account itself is deleted, deactivated or taken down, we remove our copy once the network tells us.',

// PRIVACY, 'On your device': the end of the first paragraph becomes
'Signing out removes the session token. Deleting your {app} data removes everything kept for that account on the device you delete it from, and on your other devices the next time they connect. Clearing your browser’s data for {app} removes the rest.',

// PRIVACY, 'Your choices': the first item becomes two
'Delete any tracker or entry in the app, or delete records with your account host.',
'Delete everything {app} keeps about you in Settings, under Delete account: your records, what our server keeps, and the copy on your device. The same page opens your account host’s own, where you can delete the whole account.',

// PRIVACY, 'Your choices': the last item becomes
'Ask us what we hold about you, or to delete any one thing we keep, through the [[Contact page|/contact]].',

// PRIVACY, 'How long we keep data'
'**Our index of public records:** we keep a copy only while the original exists. When you delete a record or your account, we remove our copy once the network tells us.',
'**Sign-in sessions:** until you sign out, or 30 days for a session token. When you delete your {app} data, we take your account ID off your sessions and keep only a mark that they ended, for up to 30 days, so your other devices can clear themselves.',
'**Supporter records:** we keep them after your support ends, marked as ended, along with the log of updates for App Store support. When you delete your {app} data, we take your account ID off them. Stripe, Apple and Patreon keep their own billing records.',
'**The App Store random ID:** until you delete your {app} data, whether or not you went on to support {app}, because a purchase made with it later must still find your account.',
'**Reports:** as long as we need them to review and act on them, or until you delete your {app} data.',

// TERMS, 'Ending': the first sentence becomes
'You can stop using {app} at any time: sign out, or delete your data in Settings under Delete account. Support bought through the App Store or Patreon goes on until you cancel it there.',
```

"Settings, Delete account" may be a link: `[[Delete account|/settings/delete-account]]`.

### 16.2 `docs/ios/app-review.md`

- **Yours to do**, item 1: answered. Point to this file. The demo account
  (item 6) needs a second one, to delete.
- **What review may object to**, Account deletion: the options (a), (b), (c)
  go; what is left is the risk in §20.4.
- **Lines the privacy policy needs**: "how an account is deleted" is written.
- **Notes for App Review**, in the second part (both parts must still fit
  4,000 characters together, so count):

```text
DELETING AN ACCOUNT (5.1.1(v)): You, then All settings, then Delete account. "Delete my [App name] data" deletes everything this app keeps in the account, on our server and on the device, in the app, and says when it is done. A subscriber is told that Apple goes on billing, with a button to manage the subscription. The account itself belongs to the person's account host (for example Bluesky) and works in other apps, so "Delete my whole account" opens that host's own account page in Safari: no app can delete it for them. To try it, use the second account in the sign-in notes.
```

### 16.3 The rest

| File | Change |
|---|---|
| `docs/design/decisions.md` | D-32 · Deleting an account |
| `docs/design/spec.md` | §6 Settings: the row and the page; §10.36, not drawn |
| `docs/design/data-map.md` | the page, the two phases, the endpoint; the list of routes |
| `docs/design/plan.md` | a phase for this, with §18 as its steps |
| `docs/SETUP.md` | §1: 028 in the table and its place in the order; the consumer's daily and weekly looks |
| `docs/MODERATION.md` | §1: a report goes with whoever sent it |
| `docs/SUPPORTERS.md` | §11 here: a row with no account; `claim` |
| `docs/SPACES.md` | what a deletion does to a space |
| `docs/design/reminders.md` | `start` deletes them |
| `docs/ios/port/00` | the ruling (C-248 or the next free); §4.7's list of files outside `ios/` |
| `docs/ios/port/03` | the endpoint, `limit`, the three codes, `applyWrites` |
| `docs/ios/port/11`, `13` | the gate's phases; §11.2 and §12 of 13, the row and the page |
| `docs/ios/port/24`, `25` | Restore's `claim`; what is forgotten of Apple Health |
| `docs/ios/README.md` | its owner decisions |
| `CLAUDE.md` | for whoever coordinates, not the builders: the SQL's range, the endpoint, the check scripts, the Status paragraph |

## 17. Checks to write

| Where | Name | What must fail it |
|---|---|---|
| web | `scripts/check-account-deletion.mjs`, new | **a collection** in `lexicons/` (record type), `TRACKER_COLLECTIONS`, `APP_COLLECTIONS`, `SPACE_ONLY_COLLECTIONS` or `SPACE_COLLECTIONS` that §3's order hasn't, or the other way; **a table** in any `CREATE TABLE` of `sql/*.sql` that its own list hasn't, or that 028's functions don't name where the list says deleted; **a storage key** (what the constants handed to `localStorage`, `sessionStorage` and `indexedDB` hold, in `src/` and `oauth-client-backend.js`) that `DEVICE_KEYS` hasn't; a space type in `lexicons/` with no rule |
| | the same, the model | the states' next steps, each answer of §9.4 and §5.4; the done page never after anything but a `finish` that worked or `DATA_DELETED`; a round over a fake host that loses the connection, answers 429 or 500 or refuses a record at any call and still ends with nothing left; 0, 1, 200, 201 and 30,000 records; a record that is gone when its batch is sent; nothing outside the namespace ever sent; a clock a day out in either direction changes no wait; every word of §14, singular and plural |
| | the same, the store bundled | with the flag on: no op queued, no drain, no load; a `start` that fails and a Stop leave the queue as it was; a launch after a stop between any two keys of the Device state clears the rest before the done page; another account's ops and keys untouched by `clearDevice` |
| | `check-shell` | the two phases, before first run and before a load; `isFlowPath` busy |
| | `check-you` | the row last in Your account, on Settings only; the policy's lines, `POLICY_DATE` |
| | `check-spaces` | groups of theirs, others' and none; `listed: false` isn't none |
| | `scripts/preview/shoot.mjs` | `/settings/delete-account` (`--all`), and `--variant deleting:<state>` for each state and `deleted`; both themes and sizes, `--axe`, `--focus-walk`; the fake server answers `/account/delete`, `--fail-writes 429` |
| backend | `backend/scripts/check-account-delete.mjs`, new, in `npm run check` | every row of §9.2 and §9.4 with fake dependencies; the order: nothing deleted before Stripe answered; `finish` twice; two live sessions; a token in a query, a form, a body or a cookie is no token; an ended row's codes at `/oauth/session` and `/oauth/proxy`; `limit` from the host's headers and `Date` |
| | `check-appstore` | `claim`; a purchase whose random ID is gone isn't claimed by itself; 028's text beside 027's (`deleted` rows give no badge) |
| | the same script, Stripe | a row with no DID: 200, cancelled when live, its account never looked up |
| SQL | PGlite over 001 to 028 | §10's list; two accounts' rows in every table, one deleted, the other's untouched; run twice; anon and authenticated can call nothing |
| consumer | `jetstream-consumer/scripts/check-accounts.mjs`, new, `npm run check` | each row of §12's table with a fake host; an event for a stranger costs one read; a row in the buffer doesn't come back; both hosts, twice; `active` for a paused account reads it again without a notification; one record's delete takes its notification |
| iOS | `AccountDeletionTests` (TrackerKitTests) | the model and the words beside the web's; `TrackerCollection.allCases` in the order |
| | `AccountDeletionRunnerTests` | the web's rounds over the fake host |
| | `OutboxTests`, `StoreSignOutTests` | `.deleted` empties one account's queue and leaves the other's |
| | `AccountDeletionTests` (TrackerTests; another name if `bin/checks` objects) | each handler's `.deleted`; every App Group key and file of §8.2 is gone, the other account's there; an intent and a widget while it goes on |
| | the gate's, Settings rows' and `PrivacyExitsTests`'s own | the two phases, the row, the host's address |

## 18. Order of deployment

1. **`sql/028`**, proven first. Nothing calls it yet, and nothing before it
   minds its columns.
2. **The backend.** It reads `ended_for`: before 028 every request would
   fail. Try `start` and `finish` with a throwaway account.
3. **The consumer.** Watch one deletion and one deactivation of a throwaway
   account come through.
4. **The web app**, with the policy's lines and `POLICY_DATE` in the same
   release.
5. **The iOS build**, with the notes for App Review.

Never 4 or 5 before 2: the app would delete the records and find no server
to finish with. The app also asks: a 404 from `/account/delete` at `start`
is "Our server isn’t answering, so nothing is deleted yet."

Going back: 3, 4 and 5 can be taken back by themselves. A backend from
before step 2 works on the new columns, but reads an ended session as
signed out, not as deleted.

## 19. What it costs, and what it can't do

- **It takes as long as the host's limit says**, with the app open: 30,000
  records are about seven hours, over as many days as the person likes.
- **A device that is offline for more than 30 days** after the deletion has
  lost its mark, and is asked to sign in as after any long absence. What it
  had queued is sent if someone does.
- **An agent with its own app password** (the MCP server, Agent access)
  writes without us. During the deletion the page notices; afterwards what
  it writes is a new record in the person's own account.
- **For up to 60 seconds** after `start`, another device's request may still
  pass. The last check runs after that.
- **The index may be behind** the deletion while the consumer catches up,
  and then deletes each record as it reads its delete. Backups and logs run
  out in their own time, as the policy says.
- **Someone who comes back** is a new account to us, with first run. A copy
  of what they were is nowhere.

## 20. For the owner

Each with what the build does until told otherwise.

1. **A refund when Stripe support is cancelled by a deletion.** None. The
   page says so before they confirm.
2. **Reports they sent**, still open or not. Deleted, as you chose. The case
   against: someone could report, delete, and leave you a half-read case.
   The other way is to keep the report and take their account off it.
3. **Very large accounts.** The app must be open, or come back. A server that
   goes on alone (§9.6) is a later piece of work.
4. **The host's page.** Sign in to `https://bsky.social/account` yourself and
   see that Delete account is where §14.1 says, before the build goes to
   review. Apple asks for a link "directly to the page"; ours leads to the
   host's account page, two presses away. If a deeper address works signed
   out and in, put it in `pdsHosts.js`.
5. **028, the backend and the consumer** are yours to deploy, and the three
   questions to the live database (§10) to ask first.
6. **Stripe's test mode**: a cancelled plan, and a renewal of someone whose
   account the host deleted (§11.1).
7. **`trackerapp_supporters_016`**, 016's old table with handles in it. A
   deletion clears its row; the table can go when you no longer want it.
8. **Collections from before launch** (`habit`, `target`, `average`,
   `logbook`) in your own accounts: no sign-in of ours may delete them any
   more. Other people have none.
9. **The policy's lines and its date** (§16.1), and the name (D-14), which
   every line here prints.
10. **A second demo account** for App Review, made to be deleted.
