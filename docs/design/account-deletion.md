# Deleting an account

The binding contract for Delete account: the web app, the iOS app, the
backend, the SQL and the Jetstream consumer. Designed on 25 December 2026,
built and checked by 26 December, and read that day against the code (commit
`f7ea540e`), a sentence at a time. The SQL, the backend and the web are live since
27 December 2026; the consumer and the iOS build are not (§17). No real account
has been deleted with it yet: §21 names what is unproven. Whoever changes the
code changes this file with it.

Where this file and another disagree about deleting an account, this one
wins. Words in quotes are the exact words on screen; `[App name]` is
`APP_NAME` (`src/constants/app.js`, `AppInfo.name` on iOS), and `bsky.social`
stands for the person's own host.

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

- **R1. Never say it is done when it isn't.** Whatever is left is named, and
  then the page says "Most of your data is deleted", never "Your data is
  deleted".
- **R2. Nothing outside this device changes before it has to.** Until the one
  call at the end (§9), the person's other devices, their reminders and the
  server's copy are as they were. So Stop is always honest, and stopping
  costs nothing but the records already gone.
- **R3. Records first, the server's part last.** The server holds the only
  way to write to the account (the OAuth tokens). Deleted first, the records
  could never be.
- **R4. Every step can be done again.** What is left is always asked for (the
  host, the server, the device's storage), never remembered.
- **R5. Only this account.** Another account on the device keeps everything,
  and can be used at any time.
- **R6. Deleting never begins, or begins again, by itself.** A new launch or
  a reload asks first.
- **R7. Nobody is held.** Every state but the last few seconds has Stop and
  Accounts, and what a host won't let go never keeps the server's part from
  being deleted.

## 2. Where it is

Three parts, which meet only in the shapes of §9.1 and §9.2. The words are
§13's, on both platforms.

**Server** (`backend/`, `sql/`):

| File | What |
|---|---|
| `sql/028_account_deletion.sql` | §10 |
| `api/account/delete.js`, `lib/account-delete.js` | the endpoint, and its rules (§9.1) |
| `lib/host-answer.js`, `lib/unclear-answer.js` | what the proxy says of a host's limit and of its errors (§9.2) |
| `scripts/account-tables.mjs` | §3.2 as data |
| `scripts/check-account-delete.mjs`, `scripts/check-account-sql.mjs` | §16 |

**Consumer** (`jetstream-consumer/`, §11): `src/order.js` (one account's
events after another, the newest change of each record), `router.js` (from an
event to a row), `accounts.js` (who has left), `hosts.js` (the questions to a
host), `ingest.js` (reading an account again), `pressure.js` (how much waits
in memory); `scripts/check-accounts.mjs`, `scripts/measure.mjs`.

**Web:**

| File | What |
|---|---|
| `src/utils/accountDeletion.js` | pure: the orders, the tables, the flag, what follows a failure, every word |
| `src/state/deletionStore.js` | the flag, `mayWrite`, the done note; it imports no other store |
| `src/services/accountDeletionRunner.js` | the runner; it comes with the pages that draw a deletion |
| `src/services/accountDeletionService.js` | this device's part, `eraseAccountOnDevice`, which any launch may need: always in the app's first file, so no load that fails can stand in its way |
| `src/screens/settings/DeleteAccount.jsx`, `DeletingAccount.jsx` | the page; what is drawn meanwhile, and Done |
| `src/hooks/useBeginDeletion.js`, `useSignInHost.js` | the confirmation's presses; the host the account signs in at |
| `src/screens/accounts/useForget.js` | Forget's two presses |
| `scripts/check-account-deletion.mjs` over `scripts/deletion-world.mjs`; `scripts/preview/deletion.mjs` | the checks over a fake host, server and device; every state of §13 for the harness |

**iOS.** §14 has its files.

What else each part touched: `git log --grep='(delete account)'`. The web and
iOS are harmless without the server's part: the button says "Our server isn’t
answering, so nothing is deleted yet." (§4.3).

## 3. What is deleted, what stays

### 3.1 Records in the public repo

Everything under `app.ethogram.`, deleted by the app in this order:

| Step | Collections (`app.ethogram.…`) | What it means for other people |
|---|---|---|
| 1 | `checkin`, `entry` | gone from feeds, profiles and standings once the index hears |
| 2 | `comment`, `like`, `challengeParticipant`, `follow`, `referral` | they leave the threads, counts, boards and the inviter's count |
| 3 | `dashboard.widget`, `dashboard`, `folder`, `timer`, `checkins` | nothing |
| 4 | `number`, `time`, `list`, `dataset`, `game`, `project`, `challenge`, then any name the app doesn't know | a challenge ends for everyone; the trackers people joined with stay theirs |
| 5 | `block`, `progress`, `profile`, `preferences` | a block holds until the end; `preferences` is last, so a stop never opens first run |

The 23 names are `APP_COLLECTIONS` (`backend/lib/scopes.js`),
`TRACKER_COLLECTIONS` and `TrackerCollection`. Entries go before the trackers
they name, so a stop never leaves entries whose tracker is gone.

A collection outside those 23 (`habit`, `target`, `average` and `logbook`
from before launch, or something an agent wrote) may be one our sign-in can't
delete. It is tried once, and if the answer is `SCOPE_MISSING` with
`base: false` the runner goes on without it and the done page names it. (A
collection added to the app needs its place in this order:
`check-account-deletion` fails until it has one.)

### 3.2 The server's tables (`trackerapp`)

By `trackerapp_delete_account` (§10), through `trackerapp_forget_index` and
`trackerapp_forget_private`. "Index" is the copy of public records. The list is
kept as data in `backend/scripts/account-tables.mjs`.

| Table | Rows of the account | Rule |
|---|---|---|
| `…_tracker_records`, `…_entry_records`, `…_challenge_records`, `…_challenge_participant_records`, `…_folder_records`, `…_comment_records`, `…_follow_records`, `…_like_records`, `…_block_records`, `…_progress_records`, `…_referral_records`, `…_group_declarations` (sql/030: a group's own account) | `did` | deleted (index) |
| `…_graph_settings`, `…_bsky_follow_records`, `…_bsky_block_records` (sql/032: the Bluesky follows and blocks it counts here) | `did` | deleted (index); the records themselves are Bluesky's and stay |
| `…_notifications` | `recipient_did`, `actor_did` | deleted, both ways (for an account that is only away, §11.2, those it caused) |
| `…_challenge_leaderboard` (materialized view) | | worked out again when they were on it |
| `…_oauth_sessions` | `sub`; also `group:<person>::<group>`, the app signed in as a group (`docs/GROUPS.md`), of either | deleted, after the tokens are revoked at the host, and at the groups' |
| `…_oauth_state` | the DID as a value in `state_data` (not inside an address: someone else may be signing in from their page) | deleted |
| `…_oauth_locks` | `key` ends with the DID | deleted |
| `…_frontend_sessions` | `user_did` | the DID is taken out and the row marked `data_deleted` for a year: it is how the person's other devices learn it (§9.3) |
| `…_push_subscriptions`, `…_push_schedules`, `…_oauth_wanted`, `…_appstore_accounts`, `…_space_notify` (sql/029) | `did` | deleted |
| `…_oauth_collections` | `requested_by` | the kind of record stays (every sign-in's scopes are checked against it), who asked becomes `deleted` |
| `…_group_starts` (sql/041: who started which group on our host, D-73) | `did`; also `group_did`, a group's own account | deleted. The group itself stays (§6) |
| `…_reports` | `reporter_did` | deleted: reports they **sent** |
| `…_moderation_actions` (sql/038: what moderators did, D-66) | `subject_did`; `actor_did`, `lifted_by` | about them: what was lifted and every dismissal is deleted, **but whatever still stands is kept** (a hide, a limit or a stop), as the DID, the action, a hide's record address, who took it and when (its note and its count of reports cleared), so deleting and coming back doesn't lift it, and nor does a deletion that keeps the records (`recordsKept`). By them, as a moderator: the rows stay and their DID becomes `deleted` |
| `…_supporter_entitlements` | `did` | Stripe and the App Store: the account and the customer are taken off and the row stays; Patreon, 016's `legacy:<did>` rows and full access given by an admin (sql/037, D-55): deleted. What inviting friends earned (sql/042, D-78): deleted. §9.5, §9.6 |
| `…_invited_friends` (sql/042: who has counted for whom, D-78) | `referrer_did`; `friend_did` | friends **they** brought: deleted. Where they were the friend: the row stays, for the person who invited them, with who it was taken off |
| `…_supporters` (view) | | the badge goes with the above; an Anisota member's goes as the account is no longer here |
| `…_anisota_members` (view, sql/037) | | nothing of ours: it reads Anisota's table, which stays Anisota's |
| `…_supporters_016` (016's old table) | `did` | deleted |
| `…_appstore_notifications` | none | kept: Apple's log names a purchase, never an account |
| `…_away_accounts` (§11) | `did` | deleted |
| `…_terms_acceptances` (sql/034: that they accepted the terms, D-40), `…_account_emails` (sql/027_account_email, 028_email_sending and 034: the account's email address, its two email choices, how far the digest has got, and the mark that an address isn't to be kept, D-41) | `did` | deleted |
| `…_account_seen` (sql/040: the first and the last day the account opened the app, D-71) | `did` | deleted |
| `…_usage_opened` (sql/040: how many accounts opened the app in a day, a week, a month) | none | kept: numbers that name nobody |

A table added later and not listed here fails `check-account-delete` (§16).

Private spaces are §6, and this device's copies §8.

### 3.3 What stays

§13.1 has the list as it is said. Three of them by their names: books in
Bookhive (`buzz.bookhive.book`), films in Popfeed (`social.popfeed.feed.*`) and
coffee in Arabica (`social.arabica.alpha.*`, D-82)
are the person's own records in other apps, and stay as they do when such a
tracker is deleted (D-31).

So does feedback (D-61): what the person sent to the app's feedback board, and
their votes and replies there, are records in userinput.app's collections
(`app.userinput.*`) in their repo, public and shown by any app that reads
them. A piece of feedback or a reply is deleted from its own page, and the
owner's and moderators' records (the board itself, who moderates, statuses,
pins) are never deleted by a deletion of the brand account's Ethogram data
either: they are not `app.ethogram.*`.

## 4. The flow

### 4.1 The flag

One key on the device, `tracker-deleting-<did>` (`localStorage`; the App
Group's defaults on iOS):

```js
{ v: 1, handle, deleted: 0, total: 1316, spaces: ['at:space/…'], billing: [],
  plan: null, device: null }
```

- `spaces`: every space of theirs this device knew when they confirmed (the
  spaces cache and the snapshot), so none can be forgotten (§6).
- `billing`: what the status said of their support then (§9.2), for the done
  page when the answer is lost. `null` when it couldn't be read.
- `total`: null when no whole load had come back; then no total is said.
- `plan`: null until the one call to the server, then what it was made with:
  `{ host, spacesOff, left }`, the parts of the note only this device knows.
  Written before the call goes out, so that an answer that was lost still has
  its done page, and "it never went out" can be told from "it was lost"
  (§4.6). Gone again when the call was refused, or when the runner goes back
  to Records.
- `device`: null until the server has done its part, then the done page's note
  (below): only this device's copies are left.

**Only Confirm makes one.** Every later write (the count, `plan`, `device`) reads the
key first and does nothing when it is gone. An unreadable one counts as a
flag. If the key can't be stored, deleting doesn't begin (§13.4).

A second key, `tracker-deleted` (one for the device), is the done page's
note (§13.5), so the page survives the reload that signs the account out. It
is written from the flag's `device` once this device is clear, never before.
Done removes it.

```js
{ v: 1, handle, host: 'bsky.social', billing: [], stripe: 'cancelled' | 'pending' | null,
  spacesOff: false,   // §6's 'backend' row
  left: { records: null | 'refused' | 'deactivated' | 'barred' | 'silent' | 'signin' | 'busy',
          count: 0, spaces: null | 'known' | 'perhaps', other: [] } }
```

### 4.2 The gate

Two new phases, in `src/app/gate.js#GATE_PHASES` and `GatePhase.swift`:

```
booting → deleted → signed-out → deleting → terms → (booting) → onboarding → ready
```

(`terms`, D-40, is the step that asks an account to accept the terms. A
deletion comes before it, so an account on its way out is never asked, and
`acceptTerms` asks `mayWrite(did)` first.)

- `deleted`: there is a `tracker-deleted` note, whoever is signed in.
- `deleting`: signed in as a DID with a flag; or, whoever is signed in, a
  flag's `device` part couldn't be finished at this launch. Before the store
  loads, before first run, on every other address.

Both draw in `FocusLayout`, with no tabs and no sidebar; the legal pages open
in either, in `PublicLayout`, with a way back that says Back. While either
holds, `useBoot` doesn't start the tracker store, and what `AppRoot` runs for
the account isn't there (the foreground resync, reminders, the level, goal and
double-stop watchers, preferences sync, the sign-in and failed-load prompts,
the keyboard layer). `AppRoot` hands `useAppUpdater` `busy`, so an app update
never reloads the page under it.

**Before the gate is asked anything**, at every launch, each flag with a
`device` part is finished (`finishClearing()`, awaited in `main.jsx` and by
`AppContainer`): the session is gone by then, so the gate would never come to
it. It needs no network.

### 4.3 The states

| State | On screen (§13) | What it does | Next |
|---|---|---|---|
| **Page** | both ways | nothing | Confirm |
| **Confirm** | the sheet | "Delete it all" first asks `/oauth/session` afresh, not a cache: `authenticated` and `capabilities.accountDeletion: true`. Anything else and nothing has begun: "Our server isn’t answering, so nothing is deleted yet." Then the flag, then this device is held still (§7). A press answers for the account the sheet asked about: once the app has gone on as another one, nothing begins. A page that was left before the answer begins nothing; nor does a press in the sheet’s first 0.6 s, the end of a double press on what opened it (on the web the button is `data-final` too, so a busy page that hears that press late goes by when it was made) | Records |
| **Question** | "Go on deleting?" | where every launch, reload and sign-in with a flag begins | Go on: Records. Stop |
| **Records** | the bar, "640 of 1,316 deleted" | §5: rounds, until the host lists nothing of ours | Spaces |
| **Spaces** | "Deleting your private spaces." | §6 | Server |
| **Server** | "Deleting what our server keeps. This takes about half a minute." | the one call (§9.1). `RECORDS_LEFT` goes back to Records | Device |
| **Device** | "Clearing this device." | the flag's `device`, then §8, then the note, and the flag last | Done |
| **Done** | "Your data is deleted" | Done removes the note | the next account, or the landing |

What each does when it can't go on is §5.4, §6 and §9.1; what it says is
§13.4.

### 4.4 Going on, stopping, and leaving it

- **The same open page or app goes on by itself** after a wait (offline, the
  host's limit). A new launch or a reload asks: "Go on deleting?" (R6). So
  does coming back from a sign-in: whoever signs in is asked.
- **Stop** is offered in every state but Device, and in Server only while it
  waits for a connection or once it has given up. It asks once, then tells the
  runner to stop, waits for the request that is out, removes the flag, and
  reloads (iOS: starts the stores). What was waiting to be sent is still there
  and is sent. If the call had worked and only its answer was lost, that launch
  hears it from the server (§4.6). On iOS a Stop that comes just after the
  server's yes ends in Done.
- **Accounts** opens the app's own sheet, wherever there is a Stop, and in the
  tab of §4.5. Switching stops the runner, on both platforms: deleting goes on
  only while
  the person is in that account, and the words say so. A sign-in that is given
  up (the host's page never opens, the browser's Back) leaves the page at the
  question. In Accounts and in
  Welcome back the account reads "Deleting isn’t finished". Coming back to it
  begins at the question.
- **A sign-in that ended** (`OAUTH_SESSION_MISSING`, `FRONTEND_SESSION_INVALID`):
  "Sign in again to go on.", through
  `oauthClient.signIn(did, { redirectPath: '/' })`. **The DID, never the
  handle**: a handle can have changed hands while a deletion waited. The
  sign-ins from Accounts, from the Welcome back rows and from the sign-in
  prompt go by the DID too.

### 4.5 Tabs

The runner holds a Web Lock, `tracker-deleting-<did>` (`navigator.locks`,
`ifAvailable: true`). A tab that can't have it says "It’s going on in another
tab.", has no buttons but Accounts, and waits for the lock: when it gets it,
the question. Without `navigator.locks` it runs anyway: every step is safe
twice. Every tab listens for the flag (`storage`)
and reloads when it appears or goes.

### 4.6 The person's other devices, and a lost answer

Until the server's call they notice nothing. What one of them saves meanwhile
is found by the next listing, or by the server's own look, and deleted too.

The call marks every session of the account (§9.3). From then on
`/oauth/session` answers 401 `DATA_DELETED` to those tokens, for a year. **It
is the only place that says so, and the only one an app believes**: a host's
own error passes through the proxy and `/spaces/read`, so a host could say it
there.

One function in each client reads every refusal of `/oauth/session`, for
whichever account was asked about, **before the token is dropped**: in
`initialize`, `revalidate`, `switchTo` and `checkAccounts`
(`oauth-client-backend.js`; the same four in `BFFClient.swift`). An answer
that doesn't say `authenticated`, true or false (a page of HTML with a 200, a
wrong turn of a proxy), is no answer: nobody is signed out by it and nothing
is cleared. A launch of the web app may have opened on the saved session before
the answer comes (never with a deletion held on this device); then it is read
in `revalidate`, as on a running page, and no call carrying the token has gone
before it. On `DATA_DELETED`:

- if the token kept for that DID is no longer the refused one, nothing: a
  sign-in came between;
- **with a flag** for that DID that has a `plan`, this device's own call had
  worked and its answer was lost: the Device state, then Done, with `support`
  unknown;
- **with none, or one whose call was never made** (another device finished
  first: what is left at the host isn't known here, so no done page is
  shown), `eraseAccountOnDevice(did)` (§8), then a toast (§13.6), kept
  in `sessionStorage` (`tracker-erased`) when the page reloads for it. No call
  to `/oauth/logout`: there is nothing left to end.

So that a device hears it soon: a 401 with either session code
(`FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING`) from any other call asks
`/oauth/session` once (`revalidate()`) before the app asks for a sign-in, and
`checkAccounts` also runs once at each launch online, for the accounts that
aren't in use, not only when the sheet opens.

**A device that was signed out before** has no session to mark, and may keep
a queue (a sign-out keeps it on purpose). So the first drain after a sign-in
(the launch that took the token from the address), when anything is queued,
asks `describeRepo` first. When it lists nothing of ours, and the queue holds
no `preferences` put (a first run that never synced has one waiting), the
account was emptied since: the queue is dropped, with a toast that counts it.
No answer waits, as offline does. (On iOS the question outlives the app, as
`tracker-first-drain-<did>`: it may close before the host answers.)

## 5. Deleting the records

The runner is `accountDeletionRunner.js` over the pure `accountDeletion.js`;
on iOS `AccountDeletionRunner` over `AccountDeletion`. It is made for one DID
and reaches nothing that belongs to whichever account is in use (§6, §14).

### 5.1 One round

1. `describeRepo(did)`: the collections present, those starting with
   `app.ethogram.`, in §3.1's order. Nothing else in the account is ever
   touched. An answer without a list of collections is no answer.
2. If one of the 23 is in `/oauth/session`'s `grants.missingAppCollections`,
   stop with "Sign in again first" (§5.4): one collection the sign-in doesn't
   cover refuses its whole batch.
3. For each collection: list up to 200 records (`listRecords`, two pages of
   100, always **from the start**: a cursor over a list being deleted from
   skips), delete them in one `applyWrites`, list again, until the list is
   empty. On iOS collections of under 100 records share a batch. One that goes
   on getting new records after it was read to its end is left, after three or
   four times, to the next round, which counts it (§5.4).

   ```js
   applyWrites({ repo: did, writes: [{ $type: 'com.atproto.repo.applyWrites#delete', collection, rkey }] })
   ```

4. When the last is empty, 1 again. Done when `describeRepo` names nothing of
   ours but what §3.1 lets the runner leave.

The call is the agent's `applyWrites` (`oauth-client-backend.js#_buildAgent`;
`applyDeletes` in `RepoAgent.swift`), which also hands back the host's limit
(§9.2). A round that deletes nothing while the host still names a collection
waits 2 s: the host is catching up with itself.

### 5.2 The host's limits

Read in the reference server's source: 200 writes in one `applyWrites`; a
delete costs 1 point of the account's 5,000 an hour and 35,000 a day, every
app together. So an account of 4,500 records takes about a minute, and one of
30,000 about seven hours.

**The app leaves room for the person's other apps.** The proxy says where the
limit stands (§9.2): the runner waits when `remaining` is under a tenth of
`limit`, for `resetIn` seconds. After a 429 it waits `retryAfter`, doubling to
15 minutes at most while 429s go on. The wait runs on `performance.now()`
(`ContinuousClock` on iOS), so no clock is trusted; the clock is read once, to
print "about 15:40".

### 5.3 What `total` is

`accountCounts(state)` (`accountDeletion.js`; `DeletionCounts` on iOS) at
Confirm, over the store as a whole load left it: trackers and entries for the sheet, every
record of §3.1 the store holds for the bar. While `deleted <= total`: "640 of
1,316 deleted". Past it, or with no total: "1,340 deleted".

### 5.4 When it can't go on

`afterFailure` (`accountDeletion.js`, `AccountDeletion.swift`):

| The answer | What it does |
|---|---|
| no connection while the device says it is offline | waits for `online`, then a new round |
| no connection or a timeout while it says it is online | as a 5xx: a server that is down looks the same, and "You’re offline" would be untrue |
| 429 | waits, §5.2 |
| 401 `FRONTEND_SESSION_INVALID` | §4.4: Sign in |
| 401 `OAUTH_SESSION_MISSING` | the same, and **Leave the rest** (below): they may no longer be able to sign in there, and our own session is still good |
| 403 `SCOPE_MISSING`, `base: true` | "Sign in again first": the same sign-in, which asks for every collection of ours |
| 403 `SCOPE_MISSING`, `base: false` | goes on without that collection (§3.1) |
| the host says the account is **deactivated, suspended, taken down or gone**: `RepoDeactivated`, `RepoSuspended`, `RepoTakendown`, `RepoNotFound`, `AccountDeactivated`, `AccountTakedown` | no app can delete its records now. Says so, with Open bsky.social and **Leave the rest**, at once |
| 5xx, or an answer that can't be read, or a 4xx that isn't the host's own word (`HOST_UNCLEAR`, §9.2, or no name on one that isn't about the request itself, `src/utils/unclearAnswer.js`: a server in front of it) | lists and tries again after 2, 8 and 30 s; then "bsky.social isn’t answering." with Try again and **Leave the rest** |
| any other 4xx, or a batch that failed three times | that page one record at a time with `deleteRecord`, then a new round |
| records that still can't be deleted | goes on with the others (once 20 of a collection are refused one by one and none let go, the rest of it is only counted); a record that gets no answer time after time, from a host that answers everything else, counts as refused; then "bsky.social refused to delete 3 records." with Try again and **Leave the rest** |
| three more rounds, after the first, that still find records (its own, or the server's `RECORDS_LEFT`) | "Something else is still saving [App name] records in this account…" with Try again and **Leave the rest** |
| `RECORDS_LEFT` names collections that the next `describeRepo` doesn't | the account has moved to another host since this sign-in: §4.4's Sign in. The web asks our server once more first, in case a record came and went between the two |

A batch naming a record that is already gone fails **whole** on the reference
host (a 500), which is why every batch comes from a list just read, and why
the fallback is `deleteRecord`, which doesn't mind.

**Leave the rest** ("Delete what our server keeps and leave the rest") tries
Spaces once, going on whatever it hears, and calls the server with
`recordsKept: true`. The done page then names what is still at the host and
how to delete it. This is what keeps R7: a host that is gone or refusing never
keeps our own copy alive.

## 6. Private spaces and groups

After the public records, always: this state is never skipped by a guess.

The runner binds the space store itself on a relaunch (the tracker store
hasn't started), then `refreshSpaces({ force: true })`. "Known" is what the
flag's `spaces`, the spaces cache or the snapshot names.

| What it hears | What it does |
|---|---|
| `listed: true` | deletes, below. A known space it doesn't list is asked for by its own address too |
| no spaces at this host (`'pds'`), **answered now**, and none known | nothing to do |
| our server has spaces off (`'backend'`), and none known | nothing to do; the done page has a line (§13.5) |
| anything else: no answer, `idle`, `checking`, no reason, or a no while one is known | "Your private spaces didn’t load, so they aren’t deleted yet." Try again; after three tries also **Go on without them**, and the done page says they are left (`'known'`, or `'perhaps'` when none was known) |

1. **Groups they are in**: what they added goes. For each collection in
   `SPACE_COLLECTIONS[group]`, list their own records
   (`listSpaceRecords(agent, space, did, collection)`) and delete each with
   `deleteSpaceRecord`, entries first. There is no call to leave a space: they
   stay a member until its owner removes them.
2. **Groups they made**, for everyone in them, then **the personal space**
   (trackers, entries, areas, check-ins, boards, a clock, `entryPart`, `folderPart`,
   `privateSettings`):
   `spaceService.deleteSpace(agent, space)`. The host deletes the records with
   it.
3. `refreshSpaces({ force: true })` again. Done when it lists none of theirs;
   for a known space it never listed, a 4xx that names why (but 401, 408,
   429, `SCOPE_MISSING` and §5.4's words about the account) says it is gone,
   and anything else that it couldn't be reached. A space that refuses
   doesn't keep the others: the rest are done first, then it is said.

After **Go on without them** it still asks once, and goes on if they don't load.
If something else stops it later, Try again keeps to what was chosen, for as
long as the page (on iOS the screen) is open.

**Never another account's.** Before `deleteSpace` the URI is parsed
(`spaceUri.js`) and its authority must be the flag's DID; before
`deleteSpaceRecord` the repo must be. On iOS the runner has its own
`SpaceService(did)`, whose `ownSpaces(did:)` is the two listings
`refreshSpaces` makes (a host answers only one that names its type), and never
touches `SpaceStore`, which follows the account in use (§14).

**Why groups they made are deleted.** A space belongs to the account that made
it and can't be handed over. Left standing, it would keep the person's name,
challenges and entries. The page and the confirmation name **every** group of
theirs: "Crew km (4 people)", or "Crew km (we couldn’t see who’s in it)" when
the members weren't read. Only one whose members were read this session, and
are the owner alone, isn't named. So `spaceStore.loadMembers` tells a failed
read from an empty one (`membersRead[space]`). While a group is still being
read the page leaves it out for a moment; the confirmation names it all the
same.

**An Atmosphere Group is an account of its own** ([GROUPS.md](../GROUPS.md)), so
its space is one they are in, never one they made: what they added there goes,
and the group and their place in it stay, whoever started it. That holds on the
group host we run too (`groups.ethogram.app`, `group-host/`, since 2026-12-31):
what it keeps of a person is their place in a group, which Leave ends, and a
deletion calls no group host. The policy says to leave or delete a group first
(§15.1). Whether a deletion should do it for them there is the owner's to
decide.

## 7. Holding this device still

One question, asked everywhere: `mayWrite(did)` (`src/state/deletionStore.js`;
`DeletionFlags.mayWrite(_:)` in TrackerKit, over the App Group, so the widget
and the intents can ask it). It is false when

- the DID has a flag;
- (web) this page is erasing the account; or
- (web) `localStorage` held a session token for the DID when this page
  started with it, and doesn't now: this tab missed something. Storage that
  can't be read answers true. (A session that ran out keeps its token until
  the next launch, so logging offline goes on as before.)

| Asked by | When false |
|---|---|
| `trackerStore`: `enqueue`, `enqueueBatch`, `persist`, `flush`, `load` and what follows it (`syncAllConnections`) | nothing is written, queued, sent or read, and any page but the one deleting reloads, since what it shows is no longer so. Every mutation goes through them |
| `spaceStore`, `spaceService` and `groupStore`, before they keep what they know on the device | nothing is kept: a tab on its way out may still hear the end of something it asked |
| `oauth-client-backend.js`, of the token itself (`_leftHere`), as an answer about a session lands | the profile, the list's entry and the pointer stay as the other tab left them, and a launch that waited for the answer begins again as whoever the device opens as now |
| a tab about to reload because its account's token is gone (`deletionStore#takeBack`) | the profile, the spaces, whether they work, the groups, the support answer and the check-in times (a load brings those from the private space, D-50) are removed once more: a browser tells each tab a moment late what another changed, so this one may have written them after that tab had cleared. The profile alone where the list says the session ended by itself (`utils/accounts.js`' `ended`): nobody signed out, and two of the others hold what no host gives back: an invite turned down and a request to join, and which check-ins remind on this device |
| a tab, on `pageshow` (kept in the back/forward cache) and `visibilitychange` | everything in memory is dropped and the page reloads: such a page hears no `storage` event |
| **iOS**: also Apple Health copying, `ReminderSync`, the inbox's writer in the widget and the intents | §14 |

At Confirm, once the flag is written: `closeForDeletion()` (it bumps
`sessionGen`, so an answer still under way is dropped), then `await` the drain
that is running, for 10 seconds at most: a request that never comes back
can't keep the deletion from beginning, and what it still saves is found by
the listing. The queue is **kept, closed**, until the Device state: a Stop
gives it back. An open composer closes with the overlays. A clock only this
device holds is never logged: on the web it goes with the device's copies, on
iOS already here, so a Stop doesn't bring it back.

## 8. The device's copies

`eraseAccountOnDevice(did)`: one function, for three callers.

1. The Device state.
2. `DATA_DELETED` (§4.6).
3. **Forget** in Accounts, which used to leave the queue and more behind. When
   changes were never sent it asks by a second press, as Sign out does for a
   clock (one made after the words had been up for 0.6 s: a double press loses
   nothing): "@b has 3 changes that were never sent. Forget it again to lose
   them." With a flag: "Deleting @b isn’t finished. Forget it again to leave
   the rest in the account." With a clock only this device holds: "@b has a
   clock running only on this device. Forget it again to discard the clock."

**Then it reads back.** `outbox.countStored(did)` must answer 0, the copy's
rows must be gone (`deviceCopy.js#emptyRows` deletes them and counts what is
left in one transaction), the cache of pictures too
(`keptPictures.js#forgetPictures`) and every key
of the table must be absent. A failure in one doesn't stop the
others. **The session token goes after all of them, the account's entry in the
list just before it** (a page closed between the two would otherwise leave an
account listed that nothing clears again); with a flag, the flag after that. So whatever stops it, the
next launch tries again: the flag's `device` is finished before the gate, a
token that is still there hears `DATA_DELETED` again (the app is signed out
meanwhile), and an account that couldn't be forgotten is still listed. The
words are "This device wouldn’t let go of everything. Close other tabs and try
again."

### 8.1 Web

`accountDeletion.js#DEVICE_KEYS` is this table.

| Key | What it is | At a sign-out | Here |
|---|---|---|---|
| `tracker-backend-session-<did>`, `tracker-backend-profile-<did>` | the session token, the public profile | removed | removed |
| `tracker-backend-did` | which account is in | moves on | moves on, when it was this one |
| `tracker-accounts` | the device's list | the entry stays, signed out | the entry goes |
| IndexedDB `tracker-snapshot-v1`, the rows whose key begins `<did>\|` | the snapshot (`src/state/deviceCopy.js`) | removed | removed |
| `tracker-cache-v2-<did>` | the snapshot where there is no IndexedDB, or it took no write, and from a build before it was kept there. Empty: rows that couldn't be removed are no copy, and go at the next launch | removed | removed |
| `tracker-only-here-<did>` | what only this device knows: a clock on a private tracker, what still has to be counted again | removed | removed |
| `tracker-checkin-device-<did>`, `tracker-checkin-later-<did>`, `tracker-home-letgo-<did>` | check-in times, Later, Let go | removed | removed |
| `tracker-spaces-<did>`, `tracker-spaces-support-<did>` | the spaces, and whether they work | removed | removed |
| `tracker-groups-<did>` | the Atmosphere Groups they are in, with each one's profile and how many members it last had (`docs/GROUPS.md`) | removed | removed |
| `tracker-bsky-graph-<did>` | who they follow and block on Bluesky, as last read, while that counts here (D-36) | removed | removed |
| `tracker-counted-<did>` | for each long collection a connected tracker counts, marks of what was last read there: no record and no text of one (`src/state/countedSources.js`) | removed | removed |
| `tracker-support-<did>` | whether they support the app, and the free limits, as last answered (D-43) | removed | removed |
| `tracker-push-sent-<did>` | what the server was told of reminders | removed | removed |
| `tracker-challenge-notes-<did>`, `tracker-challenges-read-<did>` | challenges' notes and what was read | removed | removed |
| `tracker-notif-seen-<did>`, `tracker-share-<did>` | when notifications were last read; what was shared | **stay** | removed |
| `tracker-last-clock` | one map for all accounts | **stays** | the account's entry goes |
| IndexedDB `tracker-outbox-v2` | unsent changes | **stay** (on purpose) | `outbox.deleteAll(did)`: every op of the DID in one transaction, and what `held` and `lastRead` keep in memory |
| Cache Storage `tracker-pictures-v1` | the public pictures this device showed in the last 30 days (photos, covers, faces, banners), each named for the account whose it is (`public/sw-pictures.js`, `src/utils/keptPictures.js`). One for every account here: nothing says who looked at what, and a switch leaves it | **removed whole**: the accounts still here fetch what they look at again | the same |
| report drafts (`reportDraftKey`, session storage; `by` names who wrote it) | an unsent report | the tab's life | removed, theirs only |
| the push subscription | reminders | dropped when nobody else here uses it | the same (`forgetPushAccount(did)`) |
| `tracker-deleting-<did>` | the flag | | removed **last** |
| the device's own: `tracker-deleted`, `tracker-erased`, `tracker-backend-signin`, `tracker-had-session`, `tracker-push-config`, `tracker-pending-ref`, `tracker-keyboard-shortcuts`, `tracker-friends-scope`, `tracker-news-v1` and `tracker-news-draft` (the news about the app, and an update being written; D-68), `tracker-community-v1` (the community challenges; D-81), `tracker-appview-url`, `tracker-plc-directory-url`, `ui-theme`, `tracker-update-*`, `screen-error-reload`, `tracker-group-setup:*` (names a group, for as long as its sign-in takes), and `tracker-spaces-support` from before that was kept per account | no account in them | | kept |

When it was the account in use, it ends as `signOutEverywhere` does: the
stores reset, the next account if one is signed in here, and
`location.replace('/')`.

### 8.2 iOS

| Where | What | At a sign-out | Here |
|---|---|---|---|
| Keychain `app.ethogram.bff-session`, account = DID | the token | removed | removed; `active` moves on |
| `snapshots/<did>.json` | the snapshot | removed | removed |
| `outbox/outbox.jsonl` | unsent changes | **stay** | `removeQueued(where: { $0.did == did })`, then `forgetSent(of: did)`, which says whether the log was written anew: one that wasn't still names the account, and nothing is said to be gone |
| `inbox/intents.jsonl` | what Siri and the widgets asked | drained (sent) | this account's lines dropped, never drained |
| `widgets/widget-snapshot.json` | the widgets' copy | `writer.clear(did)` | the same, then every kind reloaded |
| App Group defaults with the web's names | as 8.1 | as 8.1 | as 8.1; the clock's entry by `ClockMemory.forget(did:)` |
| `tracker-accounts` | the list | the entry stays | the entry goes (`BFFClient.forgetAccount`) |
| in memory only | the pictures of the Atmosphere Groups it read (`AtGroupPictures`) | dropped | the same |
| `tracker-places` (`KeptPlaces`) | where each tab was | stays | removed when they are this account's |
| `runningClock` mirror, Live Activity | the clock | removed | the same |
| `tracker-first-drain-<did>` | that a queue was here when it signed in (§4.6) | | removed, as every value named for the account is |
| `health-device.json`, `health-overlay.json`, `health-workouts.json` | links, figures, what was agreed | removed (`forgetHealth(did:)`) | the same |
| `health-hashes.plist` | what was saved to Apple Health | only when nobody links anything | the rows whose tracker's URI is this DID's: `HealthSync.forgetSaved(ofAccount:isAlone:)` |
| `*.unreadable.json`, `*.unreadable.plist` beside them | the only copy of a file that couldn't be read, perhaps another account's | stays | removed only when no other account is signed in or listed here. Otherwise read once more: if it reads, this DID's rows go; if not, it stays |
| `outbox/outbox.unread-<time>.jsonl` | unsent changes in a queue that couldn't be read | stays | removed when no other account is signed in or listed here. Otherwise read once more: this DID's changes go, and one nobody can read stays (`StoreFiles.eraseSetAside`) |
| `exports/` in the temporary folder | shared exports | `ExportFile.clearSent()` | the same. Every ordinary launch empties the whole temporary folder too |
| Notifications `checkin.<id>.<date>.<n>`, the Spotlight index, donations | | removed | the same |
| `tracker-deleting-<did>` | the flag | | removed last |
| `health-anchors.plist`, `focus-filter`, `tracker-siri-tip`, `ui-theme`, `tracker-deleted` | the device's own | | as at a sign-out |

## 9. The server

### 9.1 `POST /account/delete`

The one call, made once the host lists nothing of ours. Nothing is deleted at
the host by the server, ever.

```http
POST /account/delete
Authorization: Bearer <the app's session token>
Content-Type: application/json

{ "did": "did:plc:…", "recordsKept": true }
```

`recordsKept` is sent only after Leave the rest (§5.4). The answer comes after
about 35 seconds, 80 at most: both clients wait 120.

```json
{ "success": true, "again": false,
  "recordsLeft": [],
  "support": { "stripe": "cancelled", "billing": [{ "provider": "stripe", "renews": true, "until": null }] } }
```

- `recordsLeft`: our collections the host still listed at the end, something
  saved while this finished. `[]` with `recordsKept`, and when the host didn't
  answer that last look, since the first one found none.
- `support.stripe`: `"cancelled"`, `"pending"` (it couldn't be cancelled yet
  and the server goes on trying, §9.5), or `null` (none was live).
- `support.billing`: what was live, in §9.2's shape. `support` is `null` when
  `again` is true.
- `again`: this session's call had already worked.

| Status, code | When | The app |
|---|---|---|
| 200 | the server holds nothing under this account | Device |
| 400 `BAD_REQUEST`, 405 `METHOD_NOT_ALLOWED`, 415 `UNSUPPORTED_MEDIA_TYPE` | no `did`, not a POST, not JSON | §13.4's line for our server, and Try again |
| 401 `FRONTEND_SESSION_INVALID` | no session, or one that ran out | §4.4 |
| 409 `WRONG_ACCOUNT` | the session is another account's | reloads: the flow is for the account in its flag |
| 409 `RECORDS_LEFT` `{ collections }` | the host still lists some | back to Records, with these names added to the list |
| 409 `HOST_REFUSES` `{ reason }` | the host says the account is deactivated (`"deactivated"`), or suspended, taken down or gone (`"barred"`) | §5.4's row |
| 503 `HOST_UNREACHABLE` | no answer from the host | §5.4's row for 5xx |
| 503 `VALIDATION_TRANSIENT_ERROR`, `not_configured`; 500 `SERVER_DELETE_FAILED`; no answer at all | | asks again after 2, 8 and 30 s; then its line and Try again |

`backend/api/account/delete.js` is `handleAccountDelete(req, res, deps)` with
`liveDeps()`, the shape of `api/appstore/account-token.js`, so a script can
drive it with no Supabase; its rules are in `lib/account-delete.js`:

1. **The session, from the table**, never the 60-second cache. A row marked
   `data_deleted` means this call worked before: go to 5.
2. Unless `recordsKept`: **what the host still lists**. `describeRepo`, no
   sign-in, at the host in a **fresh** DID document (`pdsFor(did, { fresh: true })`;
   its cache is 10 minutes, and an account may have just moved), through
   `lib/hosts.js#ownHostFetch`: https to a public address, no redirects, 1 MB,
   8 s with the document. Only a JSON object with an array `collections`, and
   no other account's `did`, is an answer. Any of `APP_COLLECTIONS` in it is
   `RECORDS_LEFT`. `RepoDeactivated` or `AccountDeactivated` in a JSON error
   that isn't a 5xx is `"deactivated"`; `RepoSuspended`, `RepoTakendown`,
   `AccountTakedown`, `RepoNotFound`, or a 410 from the directory, `"barred"`.
3. **The tokens are revoked** at the host with what is stored, no refresh
   (`restore(did, false)`, then `signOut()`), 5 s, best effort. A refresh
   already under way is waited for, or the host would keep the tokens it
   gives out (`lib/refresh-lock.js`). Nobody is told whether it worked, since
   the library doesn't say.
4. **`trackerapp_delete_account(did, token)`** (§10): everything, in one
   transaction, or nothing. `NULL` means the session had ended meanwhile:
   back to 1, once. Its `support` rows, less their `id`, are the answer's
   `billing`; the Stripe ids are what 5 cancels.
5. At the same time: cancel Stripe (§9.5, 8 s); `trackerapp_refresh_leaderboard()`
   when 4 said `board` (26 s; a failure of either is logged and changes no answer);
   and **wait until 32 s after 4**. With the OAuth row gone nobody can write to
   the account through us, whatever a copy of this server still has cached: the
   library reads that row for every request. Only a request already under way
   can, and a function runs for 30 s at most. After the wait,
   `trackerapp_forget_private(did, true)` takes what one of those still wrote
   to our own tables (a purchase being checked with Apple, a reminder being
   set), unless they have signed in again.
6. Unless `recordsKept`: **the host is asked once more**, for `recordsLeft`.

A second call takes the same path from 5: the row's `expires_at` less 365 days
is when 4 ran, so its wait is only what is left of the 32 s. It cancels
nothing (`/push/send` does), and in the first hour works the standings out
again, since the first call may not have got that far (after that the consumer
does, every day, and a marked session is good for a year of asking). A marked
session no longer says whose it
was, so nothing of the `did` in the body is touched.

`backend/vercel.json` has the rewrite, a headers block for `/account/(.*)` as
`/push/(.*)` has it, and `"api/account/delete.js": { "maxDuration": 120 }`
before the glob of 30 (which of the two Vercel takes is to be seen on a preview
deployment: §21). `/account/delete` logs the code and the counts, never the
token.

**Who may.** Only the holder of a live session, for that session's account:

| The danger | What stops it |
|---|---|
| a link someone sends | the page only *shows* two ways. No query, fragment or deep link begins or confirms |
| another site posting | there is no cookie to ride on. The token is read from the `Authorization` header and nowhere else; anything but `application/json` is 415 |
| the wrong account on a device with several | 409 `WRONG_ACCOUNT`, nothing done |
| a call when the records aren't gone | `RECORDS_LEFT`, unless the person chose to leave them |
| a stolen session token | it can delete every record already, through the proxy, and sign every device out. This adds what the server keeps. Asking for a fresh sign-in was turned down: it stops no one who holds the token, and Apple's rule is against making it harder |

### 9.2 What the other answers gain

| Endpoint | Gains |
|---|---|
| `/oauth/session` | `capabilities.accountDeletion`: `true` once 028 has been run (the session's row has its column), `false` before: an app would delete every record, and then our part would fail for good; `issuer` (the token's `iss`; §12), beside which it says `pds` (the token's `aud`, where the account's records are; nothing here reads it); 401 `DATA_DELETED` with `authenticated: false` for a marked session (an older app reads it as one that ran out) |
| `/oauth/proxy` | on every repo or space write, beside `data` or `error`: `"limit": { "limit": 5000, "remaining": 612, "resetIn": 1840 }`, from the host's `RateLimit-*` headers. `resetIn` is seconds, `RateLimit-Reset` less the same answer's `Date`, so no clock is trusted. A 429 also has `retryAfter` (seconds, from `Retry-After`, else `resetIn`, else 60) |
| `/api/stripe/status` | `billing`: every row not over, **in any environment** (a reviewer's Sandbox purchase too), `[{ "provider": "stripe" \| "apple" \| "patreon", "renews": true \| false \| null, "until": "2027-03-03T…" \| null }]`. Not over: `active`, `grace` or `billing_retry`, and no more than 60 days past its date |
| `/api/appstore/verify` | takes `claim: true`; answers `unclaimed: true` (§9.6) |
| `/oauth/proxy`, `/spaces/read` | a host's own error name that is one of ours (`DATA_DELETED`, `FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING`, `SCOPE_MISSING`) becomes `HOST_ERROR`: before, a host could sign someone out of the app with one |
| `/oauth/proxy` | a write to the public repo answered with a 4xx with no error name is `HOST_UNCLEAR`, its status kept, but for 429 and the ones about the request itself (400, 413, 414, 415, 422, 431): a server in front of the host said it, so nothing was refused (`backend/lib/unclear-answer.js`). A write into a space passes as the host answered it, and the apps read a nameless one the same way |

On the web `proxyCall` puts `limit` and `retryAfter` on the error, and the
agent's `applyWrites` returns `{ data, limit }`; the same on iOS.

### 9.3 Sessions

- `trackerapp_frontend_sessions` gains `data_deleted`. A marked row has no
  account on it (`user_did` is `''`) and runs out a year after the deletion,
  whenever the sign-in was: a session's own date is fixed at sign-in, and
  could be tomorrow.
- **The cache is for the calls that go to a host.** `validateWithDetails`
  takes `{ cached: true }`, passed by `/oauth/proxy`, `/oauth/upload-blob`,
  `/spaces/read` and `/spaces/blob` alone, which can do nothing without the OAuth row. Everything
  that writes our own tables (reminders, reports, the App Store ID, the wanted
  scopes, logout) reads the session from the table, so a device whose session
  has just ended can't put a row back. It also means `/oauth/logout` with an
  ended token does nothing to the account.
- `validateWithDetails` answers `{ userDid: null, dataDeleted: true }` for a
  marked row, which only `/oauth/session` and `/account/delete` look at.

### 9.4 The tokens can't come back

A refresh that was under way when the row was deleted would put it back
(`SupabaseSessionStore.set` is an upsert). So only `client.callback()` may
create a row: it runs inside an `AsyncLocalStorage` mark. Anywhere else `set`
is an `UPDATE … WHERE sub`, and throws when it finds none; the library then
revokes the tokens it couldn't store.

Nor may an old sign-in's copy outlive a new one: the callback waits for a
refresh of the old one to end before it writes its own row
(`lib/refresh-lock.js`), a finished sign-in lets go of the session this server
kept from the one before, and when a host answers a call with `invalid_token`
the proxy reads the row again and tries once more with the new tokens. With no
row left, that is `OAUTH_SESSION_MISSING`.

### 9.5 Stripe

**Stripe never holds up a deletion.** 028 takes the account off its Stripe
rows and leaves a live one's `state` as it is. So **a live Stripe row with no
account is the list of what is still to cancel**; nothing else makes one.

`lib/stripe.js#cancelUnowned({ ids, limit })` cancels each, at once, with no
refund and no last invoice (`subscriptions.cancel(id, { invoice_now: false,
prorate: false })`), and sets it `inactive`; already cancelled or missing is
done, but not "exists in live mode, but a test mode key was used": that one goes
on being charged. Five go at a time, 6 s each, and never one of 016's
`legacy:` rows, which names no subscription. It is called

- in the endpoint, for this account's (8 s; what isn't done is `"pending"`);
- by `/push/send`, every five minutes, after the secret is checked and
  **before** it asks whether reminders are set up, for the 20 longest waiting
  and 20 s, beside the reminders so that a slow Stripe holds up nobody's. With
  Stripe not set up it logs the ids, for the owner.

A row that never said its plan (one of 016's) is looked up first: on no
supporter price it is another product's, so it is set `inactive` here and left
alone at Stripe.

**The webhook**, before anything is written:

| The subscription | |
|---|---|
| has a row with no account | theirs has ended: 200, the account never looked up (`resolveUserDid` isn't called), and cancelled if it is live |
| has no row, and its DID isn't in `trackerapp_account_dids` (we hold nothing of that account) | on a supporter price: the row is written with no account, and cancelled. It is a Checkout page paid, or an event delivered, after the deletion. On any other price: nothing is written or cancelled, since the Stripe account may sell something else to people this app has never met. Nor for a subscription that is over already |
| anything else | as it always was |

And in the database, so that a webhook that read the row a moment before the
deletion can't undo it: `trackerapp_apply_entitlement` never gives an existing
Stripe row with no account one, or a customer (§10; its twin
`supporters.js#mergeEntitlement` the same).

`create-checkout-session` sets `expires_at` to 31 minutes (Stripe's least is
30), so an open payment page doesn't outlive a deletion by a day.

### 9.6 The App Store

We can't cancel it, and Apple goes on billing. Both apps say so before and
after, with the way to stop it. The random ID is deleted and the purchase's
row is left with no account, to be claimed by Restore.

**Only by Restore.** `verify` used to give a purchase nobody holds to whoever
is signed in, and the iOS app hands every renewal over by itself: the next
account on the phone would have got a public badge nobody asked for. So:

- a purchase that carries a random ID we don't know, held by nobody, with no
  `claim`: 200 with the caller's own `supporter`, and `unclaimed: true`. It is
  not claimed;
- the same with `claim: true` (sent by Restore alone): claimed, and Set App
  Account Token gives it the caller's own random ID, as `verify.js` does for a
  purchase with none. Then the app's own comparison of the two IDs is right
  again;
- a purchase with no random ID at all: claimed, as it always was.

## 10. The SQL

`sql/028_account_deletion.sql`, whole. It is proven in PGlite (PostgreSQL 18)
over `001` to `027` with Supabase's roles, twice in a row, never on the live
project: `backend/scripts/check-account-sql.mjs`, which says so and passes
where PGlite isn't installed.

Run `027` again after it and the old `trackerapp_apply_entitlement` is back:
run `028`, then `031`, then `032`, then `034` once those are in, after it,
always (`034` makes `trackerapp_forget_private` and `trackerapp_account_dids`
again, knowing the terms' table and the email table).

**Before applying**, ask the live project what `trackerapp_025_review_fixes`
left there (it came from a branch that was never merged; `docs/SETUP.md` §1):

```sql
select table_name, column_name, data_type from information_schema.columns
 where table_schema = 'trackerapp' and table_name = 'trackerapp_inactive_accounts';
select p.proname, pg_get_functiondef(p.oid) from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'trackerapp';
select jobname, schedule, command from cron.job;
```

Nothing in this repository writes or reads that table. Drop it and its purge
function once you have read that function and nothing calls it; if you keep
them, add the table to `trackerapp_delete_account` and to §3.2.

```sql
-- ============================================================================
-- 028_account_deletion.sql: deleting an account (trackerapp schema)
-- docs/design/account-deletion.md §10. Run after 027, BEFORE the backend and
-- the consumer that call it. Idempotent: safe to run again.
-- ============================================================================

-- ── 1. Sessions of an account whose data was deleted ────────────────────────
-- user_did is NOT NULL, so a marked row holds '' in its place: no account is
-- left on it, and its device is told why the session ended.
ALTER TABLE trackerapp.trackerapp_frontend_sessions
  ADD COLUMN IF NOT EXISTS data_deleted BOOLEAN NOT NULL DEFAULT FALSE;
COMMENT ON COLUMN trackerapp.trackerapp_frontend_sessions.data_deleted
  IS 'the person deleted this account''s data: user_did is empty, and expires_at is a year after it (trackerapp_delete_account)';

-- ── 2. Finding an account's notifications, and the reports it sent ──────────
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_actor
  ON trackerapp.trackerapp_notifications(actor_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_reason
  ON trackerapp.trackerapp_notifications(reason_uri);
CREATE INDEX IF NOT EXISTS idx_trackerapp_reports_reporter
  ON trackerapp.trackerapp_reports(reporter_did);

-- ── 3. Accounts that aren't at their host now (PRIVATE) ─────────────────────
-- said: 'paused' (the host shows it to nobody), 'gone' (it has no such
-- account) or 'silent' (it doesn't answer). since: when that was first said.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_away_accounts (
  did        TEXT PRIMARY KEY,
  said       TEXT NOT NULL CHECK (said IN ('paused', 'gone', 'silent')),
  since      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE trackerapp.trackerapp_away_accounts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_away_accounts FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_away_accounts TO service_role;

-- ── 4. Every account we hold something of (PRIVATE) ─────────────────────────
-- For the consumer (is an account in a notice ours, and the weekly look) and
-- the Stripe webhook (is this someone we still know).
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
  UNION ALL SELECT did FROM trackerapp.trackerapp_oauth_wanted
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_subscriptions
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_schedules
  UNION ALL SELECT reporter_did FROM trackerapp.trackerapp_reports
  UNION ALL SELECT did FROM trackerapp.trackerapp_supporter_entitlements WHERE did IS NOT NULL
  UNION ALL SELECT did FROM trackerapp.trackerapp_appstore_accounts
  UNION ALL SELECT did FROM trackerapp.trackerapp_account_emails;
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- The accounts after p_after, in order, a page at a time.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_next_dids(p_after TEXT, p_limit INTEGER)
RETURNS SETOF TEXT
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT DISTINCT a.did FROM trackerapp.trackerapp_account_dids a
   WHERE a.did > COALESCE(p_after, '')
   ORDER BY a.did
   LIMIT LEAST(GREATEST(COALESCE(p_limit, 500), 1), 1000);
$$;

-- ── 5. The index's copy of one account ──────────────────────────────────────
-- What the account wrote, and the notifications to it and from it. What other
-- people wrote (their follows, replies, invitations naming it) is theirs.
-- p_received FALSE: the notifications to it stay, for an account that may come
-- back: they are of other people's records, and nothing reads them again.
-- Returns { rows, board }: board when it was on a challenge's standings.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_forget_index(p_did TEXT, p_received BOOLEAN DEFAULT TRUE)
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
    SELECT 1 FROM trackerapp.trackerapp_challenge_leaderboard b
     WHERE b.participant_did = p_did
        OR starts_with(b.challenge_uri, 'at://' || p_did || '/')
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
   WHERE actor_did = p_did OR (p_received AND recipient_did = p_did);

  RETURN jsonb_build_object('rows', v_total, 'board', v_board);
END;
$$;

-- ── 6. The standings, worked out again ──────────────────────────────────────
-- Only a materialized view's owner may refresh it, so this one runs as its
-- owner. It takes nothing and answers nothing. A call of its own: a slow one
-- must not undo a deletion.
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

-- ── 7. What only the server holds of an account, but for its sign-in ────────
-- Returns the support that was live: [{ provider, id, renews, until }].
-- p_late: once more, half a minute after a deletion, for what a request that
-- was under way then still wrote (a purchase being checked, a reminder being
-- set); not once they have signed in again (NULL): from then on it is theirs.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_forget_private(p_did TEXT, p_late BOOLEAN DEFAULT FALSE)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_support JSONB;
BEGIN
  IF p_late AND (
    EXISTS (SELECT 1 FROM trackerapp.trackerapp_oauth_sessions WHERE sub = p_did)
    OR EXISTS (SELECT 1 FROM trackerapp.trackerapp_frontend_sessions WHERE user_did = p_did)
  ) THEN
    RETURN NULL;
  END IF;

  DELETE FROM trackerapp.trackerapp_oauth_wanted WHERE did = p_did;
  UPDATE trackerapp.trackerapp_oauth_collections
     SET requested_by = 'deleted' WHERE requested_by = p_did;

  -- Reminders, and the reports they sent. One about them is someone else's.
  DELETE FROM trackerapp.trackerapp_push_schedules WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_push_subscriptions WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_reports WHERE reporter_did = p_did;

  -- The account's email address and its email choices (027_account_email).
  DELETE FROM trackerapp.trackerapp_account_emails WHERE did = p_did;

  -- Support: what is live is answered, then the account comes off it. A live
  -- Stripe row keeps its state: with no account on it, it is still to cancel
  -- (backend/lib/stripe.js). 016's 'legacy:<did>' rows name no subscription.
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'provider', e.provider, 'id', e.external_id,
           'renews', e.will_renew, 'until', e.expires_at)), '[]'::JSONB)
    INTO v_support
    FROM trackerapp.trackerapp_supporter_entitlements e
   WHERE e.did = p_did AND e.state IN ('active', 'grace', 'billing_retry')
     AND (e.expires_at IS NULL OR e.expires_at > NOW() - INTERVAL '60 days');
  DELETE FROM trackerapp.trackerapp_supporter_entitlements
   WHERE did = p_did AND (provider = 'patreon' OR starts_with(external_id, 'legacy:'));
  UPDATE trackerapp.trackerapp_supporter_entitlements
     SET did = NULL, customer_ref = NULL, updated_at = NOW()
   WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_appstore_accounts WHERE did = p_did;
  IF to_regclass('trackerapp.trackerapp_supporters_016') IS NOT NULL THEN
    EXECUTE 'DELETE FROM trackerapp.trackerapp_supporters_016 WHERE did = $1' USING p_did;
  END IF;

  RETURN v_support;
END;
$$;

-- ── 8. Everything the server keeps about one account ────────────────────────
-- One transaction. With p_token: the person asked, from that session, which
-- must be live and theirs (else NULL, and nothing is changed); every session
-- of the account is marked. Without it: the consumer, for an account that is
-- gone from the network; its sessions are deleted.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_delete_account(p_did TEXT, p_token TEXT DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '25s'
AS $$
DECLARE
  v_index   JSONB;
  v_support JSONB;
BEGIN
  IF p_token IS NOT NULL THEN
    PERFORM 1 FROM trackerapp.trackerapp_frontend_sessions s
      WHERE s.token = p_token AND s.user_did = p_did AND s.expires_at > NOW()
      FOR UPDATE;
    IF NOT FOUND THEN
      RETURN NULL;
    END IF;
  END IF;

  -- The index's copy (and the check that p_did is a DID).
  v_index := trackerapp.trackerapp_forget_index(p_did);

  -- Signing in.
  IF p_token IS NULL THEN
    DELETE FROM trackerapp.trackerapp_frontend_sessions WHERE user_did = p_did;
  ELSE
    UPDATE trackerapp.trackerapp_frontend_sessions
       SET user_did = '', data_deleted = TRUE, expires_at = NOW() + INTERVAL '365 days'
     WHERE user_did = p_did;
  END IF;
  DELETE FROM trackerapp.trackerapp_oauth_sessions WHERE sub = p_did;
  -- A sign-in under way: the DID as a value of its own, not inside an address
  -- (someone else signing in from this account's page).
  DELETE FROM trackerapp.trackerapp_oauth_state
   WHERE position('"' || p_did || '"' IN replace(state_data::TEXT, '\"', '"')) > 0;
  DELETE FROM trackerapp.trackerapp_oauth_locks
   WHERE key = '@atproto-oauth-client-' || p_did;
  v_support := trackerapp.trackerapp_forget_private(p_did);
  DELETE FROM trackerapp.trackerapp_away_accounts WHERE did = p_did;

  RETURN jsonb_build_object('board', v_index->'board', 'rows', v_index->'rows', 'support', v_support);
END;
$$;

-- ── 9. An account that isn't at its host ────────────────────────────────────
-- 'silent' never takes the place of another word. For the other two the
-- index's copy goes, but for the notifications to it, and reminders stop, at once.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_set_away(p_did TEXT, p_said TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '25s'
AS $$
DECLARE
  v_said  TEXT;
  v_since TIMESTAMPTZ;
  v_index JSONB := '{}'::JSONB;
BEGIN
  INSERT INTO trackerapp.trackerapp_away_accounts AS a (did, said)
  VALUES (p_did, p_said)
  ON CONFLICT (did) DO UPDATE SET
    since      = CASE WHEN EXCLUDED.said IN (a.said, 'silent') THEN a.since ELSE NOW() END,
    said       = CASE WHEN EXCLUDED.said = 'silent' THEN a.said ELSE EXCLUDED.said END,
    checked_at = NOW()
  RETURNING a.said, a.since INTO v_said, v_since;

  IF v_said <> 'silent' OR v_since < NOW() - INTERVAL '30 days' THEN
    v_index := trackerapp.trackerapp_forget_index(p_did, FALSE);
  END IF;
  IF v_said <> 'silent' THEN
    DELETE FROM trackerapp.trackerapp_push_schedules WHERE did = p_did;
    DELETE FROM trackerapp.trackerapp_push_subscriptions WHERE did = p_did;
  END IF;
  RETURN v_index || jsonb_build_object('said', v_said, 'since', v_since);
END;
$$;

-- ── 10. Sessions that have run out ──────────────────────────────────────────
-- Once a day. An OAuth row that no session of ours can use any more goes too.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_sweep_sessions()
RETURNS VOID
LANGUAGE sql
SET search_path = ''
AS $$
  DELETE FROM trackerapp.trackerapp_frontend_sessions WHERE expires_at < NOW();
  DELETE FROM trackerapp.trackerapp_oauth_state WHERE expires_at < NOW();
  DELETE FROM trackerapp.trackerapp_oauth_sessions o
   WHERE o.updated_at < NOW() - INTERVAL '1 hour'
     AND NOT EXISTS (
       SELECT 1 FROM trackerapp.trackerapp_frontend_sessions s WHERE s.user_did = o.sub
     );
$$;

-- ── 11. A Stripe row with no account never gets one ─────────────────────────
-- 027's function with two lines changed: did, and customer_ref, which goes with
-- it. JS twin: backend/lib/supporters.js#mergeEntitlement.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_apply_entitlement(
  p_provider TEXT, p_external_id TEXT, p_did TEXT, p_state TEXT, p_tier TEXT,
  p_product_id TEXT, p_environment TEXT, p_counts BOOLEAN, p_expires_at TIMESTAMPTZ,
  p_grace_expires_at TIMESTAMPTZ, p_will_renew BOOLEAN, p_customer_ref TEXT, p_signed_at TIMESTAMPTZ
) RETURNS SETOF trackerapp.trackerapp_supporter_entitlements
LANGUAGE sql
SET search_path = trackerapp, pg_temp
AS $$
  INSERT INTO trackerapp.trackerapp_supporter_entitlements AS e
    (provider, external_id, did, state, tier, product_id, environment, counts,
     expires_at, grace_expires_at, will_renew, customer_ref, signed_at)
  VALUES
    (p_provider, p_external_id, p_did, p_state, p_tier, p_product_id, p_environment, COALESCE(p_counts, TRUE),
     p_expires_at, p_grace_expires_at, p_will_renew, p_customer_ref,
     CASE WHEN p_signed_at IS NULL THEN NULL ELSE LEAST(p_signed_at, NOW() + INTERVAL '5 minutes') END)
  ON CONFLICT (provider, external_id) DO UPDATE SET
    did              = CASE WHEN e.provider = 'stripe' AND e.did IS NULL THEN NULL ELSE COALESCE(EXCLUDED.did, e.did) END,
    state            = EXCLUDED.state,
    tier             = COALESCE(EXCLUDED.tier, e.tier),
    product_id       = COALESCE(EXCLUDED.product_id, e.product_id),
    environment      = COALESCE(EXCLUDED.environment, e.environment),
    counts           = EXCLUDED.counts,
    expires_at       = EXCLUDED.expires_at,
    grace_expires_at = EXCLUDED.grace_expires_at,
    will_renew       = EXCLUDED.will_renew,
    customer_ref     = CASE WHEN e.provider = 'stripe' AND e.did IS NULL THEN NULL ELSE COALESCE(EXCLUDED.customer_ref, e.customer_ref) END,
    signed_at        = COALESCE(EXCLUDED.signed_at, e.signed_at),
    updated_at       = NOW()
  WHERE e.signed_at IS NULL OR EXCLUDED.signed_at IS NULL OR EXCLUDED.signed_at >= e.signed_at
  RETURNING e.*;
$$;

-- ── 12. Grants ──────────────────────────────────────────────────────────────
-- The server's key only. Never a signed-in or signed-out browser. (11 keeps
-- the grants 027 gave it.)
REVOKE ALL ON FUNCTION trackerapp.trackerapp_next_dids(TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_forget_index(TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_refresh_leaderboard() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_forget_private(TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_delete_account(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_set_away(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_sweep_sessions() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_next_dids(TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_forget_index(TEXT, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_refresh_leaderboard() TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_forget_private(TEXT, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_delete_account(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_set_away(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_sweep_sessions() TO service_role;
GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO service_role;

NOTIFY pgrst, 'reload schema';
```

What the proof can't show, since it has no PostgREST and no project:

- `SET statement_timeout` on a function takes effect only because PostgREST
  lifts it onto the transaction (12 and later). On an older one the role's own
  limit holds (8 s for Supabase's API roles by default). 50,000 entries go in
  well under a second and the standings are worked out again in about one, in
  PGlite;
- the live project's own version of Postgres, its default privileges, and what
  was made there by hand.

A sign-in under way for a longer DID that begins with this one goes too
(`position`): that person presses Sign in again.

## 11. The consumer

Jetstream sends every account's `account` events whatever collections are
asked for. `src/router.js` hands them to `accounts.js`; before, they were
dropped.

```json
{ "did": "did:plc:…", "time_us": 0, "kind": "account",
  "account": { "active": false, "did": "did:plc:…", "seq": 0, "status": "deleted", "time": "…" } }
```

### 11.1 Events in order

Before, a record deleted at its host could stay in the index for ever: a create
waited for the handle while its delete didn't, and with two hosts the slower
one's create put the row back and its delete was dropped as a repeat. (The live
index holds some of these: §18.) So:

- **every event of one DID goes one after another**, commits, identities and
  accounts, from both hosts: a chain of promises per DID, dropped when it is
  empty. Of the changes of handle that wait in it only the newest is made;
- the newest `commit.rev` of each record is kept in
  memory (the last 50,000 records at least, 100,000 at most), and an event that
  isn't newer is ignored. `rev` is the repo's own, the same from both hosts,
  and a delete carries it;
- in one batch the deletes go before the upserts. The second host's copy no
  longer writes a row twice, so a write the database didn't answer is tried
  again after 1 s and after 5 s, and while it answers nothing at all, is
  overrun (429, or a 5xx past 500) or doesn't take our key (401) the writer
  waits for it, asking every 15 s: a delete that came in those minutes would
  never be heard again. What one record does (a date that is none, an address too long for its
  index, a value nested too deep to be sent) costs that record, not its batch,
  which holds other people's;
- over 16 MB, as they weigh in memory, of records that aren't written yet, both
  sockets wait until they are (`src/pressure.js`). 300 records of 900 KB from one
  stranger ended the process, and again at each start, since it began again
  before them;
- the cursor is saved at the oldest event that isn't written yet, not at the
  newest received: one that waits for a handle, or for the look at its
  account, would be lost at a restart. The file is replaced whole: one cut off
  half way reads as none, and everything while the consumer was down is lost;
- a delete in a collection that notifies also deletes the notification it
  caused (`reason_uri`), which holds a copy of the record and used to be left
  behind.

### 11.2 An account's notice

`src/accounts.js#onAccount(event)`:

1. **Is it ours?** One look at `trackerapp_account_dids`, shared by the notices
   that come together (a wave of takedowns), and none for the other host's copy
   of a notice; with `active: true` only an account in
   `trackerapp_away_accounts` matters (kept in memory). Almost every event ends
   here.
2. **Is it true?** The event is what one server said, and after a move that
   may be the *old* host. Ask the present one: `com.atproto.sync.getRepoStatus`
   at the host in a fresh DID document.
3. **Act on what the host said**, not on the event:

| The answer | Said | At once | Then |
|---|---|---|---|
| active | | if it was away: read it all again (§11.4), then its row goes | |
| not active, whatever the reason | `paused` | the index's copy goes, reminders stop | `trackerapp_delete_account(did)` after 90 days |
| exactly `RepoNotFound`, in JSON; or the directory answers 410 for the DID | `gone` | the same | `trackerapp_delete_account(did)`: at once when the network's notice said `deleted`, else when it is still so 7 days on, or after 90 days. (A DID the directory has closed can be opened again by its owner for three days, as when someone else closed it) |
| nothing, a page of HTML, any other error, a `did:web` whose document can't be had | | asked again after 1, 5, 30 and 120 minutes | then `paused`, if the notice said it wasn't active |

`trackerapp_set_away` does the "at once" and answers `since`. One wrong word
from a host (one restored from an empty backup says `RepoNotFound` for
everyone) costs a copy that is read again, never what only we hold. What
others sent the account (their follows, replies and invitations) isn't read
again, so it stays until the account is deleted (`p_received`, §10).

A host that answers `getRepoStatus` with something else (it may not know the
question) is asked `describeRepo`: the repo shown there is `active`, and
nothing else in it counts.

**Only we may be unable to reach a host** (it turns our server away, or is
down for us). So a commit, or a notice that says `active`, that the network
brings 10 minutes or more after an account was called away is a sign of it,
and with no answer from the host its days begin again each time: 90 days end
in a deletion only when they brought neither an answer nor a sign.

The index's copy goes for a paused account because its records can't be read
at the host either. A filter in every view and query instead was turned down:
one forgotten read shows someone who hid themselves.

Before `set_away` or `delete_account` is called, the DID goes in an in-memory
set whose creates and updates are dropped (deletes still go), and `db.js`'s
writer is drained to the end (`flush()` returns a promise of that): a row it
held would come back. The set is read from the table at launch, before the
first event. The DID leaves it when its records are about to be read again, a
day after it was deleted, or when its row is gone from the table because its
owner came back and deleted it.

### 11.3 Once a day, and once a week

**Once a day**, and a minute after launch: `trackerapp_sweep_sessions()`; then
each away account is asked about again and the table above followed (10 s
each); then `trackerapp_refresh_leaderboard()`, which nothing called before.
The 7 days need that day's own answer; after 90, anything but an active
account is enough, so a host that has gone quiet doesn't keep a row for ever.
A notice still being asked about when the consumer stops is lost, and the
weekly look has it.

**Once a week**, one account a second over `trackerapp_next_dids`, for what
was missed while the consumer was down (the place is kept in
`tracker-looks.json` beside the cursor, so a restart goes on from there): the
table above, except that

- **no answer** is `silent`: after 30 days without a sign of the account
  (§11.2) the index's copy goes, and what our server keeps never does;
- an **active** account whose `describeRepo` lists none of our collections, and
  whose host then has no record in any of them (`listRecords`, one each), gets
  `trackerapp_forget_index`, without what others sent it (someone invited who
  hasn't made a record yet): the last guard for a delete that was missed. Both
  are asked because what goes here isn't read again: a host that lists no
  collections for anyone would cost everyone on it their copy;
- an **active** account whose host has records of ours has its handle looked up
  again, in every row and notification (`resolver.js#renewHandle`); and where
  the index lacks its oldest record of some kind (`listRecords` with
  `reverse`, one each) all of them are read (§11.4): it was new, or was
  deleted and came back, while the consumer was down.

The place is saved before each look, so a look that ends the process isn't the
first one after it.

The leaderboard is worked out again when a call said `board`, at most once in
10 minutes for all accounts together.

### 11.4 Reading an account again

`src/ingest.js` does it, and `src/hosts.js` asks a host its questions;
`backfill.js` uses both. A host is a stranger's, so: at most 50,000 records, 100 MB and 10 minutes for one
account; a cursor seen before ends it; only `https` to a public address, by
name, without redirects; 256 KB an answer, 5 MB and 300,000 values a page of
records (10 MB of `{},` take 225 MB once read, and the process has 256); a queue
of its own, two at a time, apart from the looks; once a day (20 hours) for one
account, so one that switches itself on and off stays away until the next look.
Every account's DID document is asked for the same way for its handle, and the
handle is stored only when it leads back to that account (`hosts.js#askHandle`):
anyone can write any handle in their own document. When an event names another
handle than the one found, the directory may not have the change yet: it is
asked again after 1, 5, 30 and 120 minutes, and no more.

Its events go on being written from its first page on, and win over what is
read; those that came while it waited its turn are read with the rest. A
host that stops half way leaves the row, and the next day's look reads it
again; one that never ends counts as read. The 7 and the 90 days are days in a
row: an active answer sets `since` to now, even when the reading then fails. It writes no notifications: they
would light everyone's bell again for old likes. `backfill.js` skips accounts
that are away. `DRY_RUN` logs all of this and writes none.

## 12. The host's page

`https://<authorization server>/account`, in a new tab (`rel="noopener"`); on
iOS in Safari (`openURL`), never a sheet of ours: they type their password
there.

- **Which server**: `issuer` from `/oauth/session` (§9.2), else
  `identityService.js#resolveSignInHost(did)` (the same on iOS). For
  `*.host.bsky.network` that is `bsky.social`. With neither, the button is off
  with "Your host didn’t answer. Try again.", its last two words a button (on
  iOS a button beside it).
- **Which path**: `config/pdsHosts.js` (and `PDSHosts.swift`) may give a host
  an `accountPath`, `/account/u/<did>/manage` with the DID filled in: the page
  with Delete account on it, for **this** account. For the rest `/account`.
  The deeper one matters: `/account` opens whichever account the browser is
  signed in to there, and that can be another of theirs. It is in the
  reference host's source since August 2026; §19.4 is to see it work before a
  host is given one. None has one yet.
- **The words name the account**, whichever path: "Make sure it says @b
  there."
- When the host deletes the account the network tells our index, and the
  server's part goes too (§11).

## 13. The words

Pure functions in `src/utils/accountDeletion.js` and
`TrackerKit/Util/You/AccountDeletion.swift`, held to each other by the Swift
tests' copies. iOS differs only where a row says so. Figures go through
`format.js#formatNum`; "1 tracker", "1 entry", "1 record".

### 13.1 The page: `/settings/delete-account`

The row is last in **Your account** in Settings, not on You: "Delete account",
no value, no colour of its own. The page is
`screens/settings/DeleteAccount.jsx`, `<main data-screen="delete-account">`,
Back to Settings. Signed out, the address is the sign-in, which returns to it.

h1 **Delete account**

Under it, **what goes on billing whichever way they choose**, each only when
it is so (`billing`, §9.2; on iOS StoreKit's own reading wins for the App
Store, `SupportModel.store`, in any environment):

| Line | When |
|---|---|
| "Apple goes on billing your support until you cancel it." with **Manage subscription** | the App Store's is live and `renews` is true or null |
| "Your App Store support ends on 3 March. Apple won’t bill it again." (no date known: "is ending") | live, `renews: false` |
| "Patreon goes on billing until you cancel there." | Patreon's is live |
| "If you pay for support through the App Store or Patreon, it goes on billing until you cancel it there." with Manage subscription on iOS | the status couldn't be read; on iOS also beside a line of StoreKit's, since Patreon may still be theirs |

No line before the status has been asked for. Manage subscription is
`AppStoreSupport.manage()` on iOS and
`https://apps.apple.com/account/subscriptions` on the web.

**Delete my [App name] data** (Section)

> Your Atmosphere account stays, with everything other apps keep in it. This
> goes:

| Line | When |
|---|---|
| "11 trackers, 1,204 entries, your photos, and your check-ins, areas, boards and challenges" | a whole load came back; else "Your trackers, entries and photos, check-ins, areas, boards and challenges" |
| "Your follows, likes, replies and blocks, your [App name] profile and your settings" | always |
| "Your private space, and what you added to groups and circles" | they have either |
| "What our server keeps under your account: sign-ins, reminders, reports you sent and supporter status" | always |
| "What’s on this device" | always |
| "2 circles you made, for everyone in them: Crew km (4 people), Sunday swims (we couldn’t see who’s in it)." (one: "1 circle you made, for everyone in it: …"; without a name: "A circle") | §6 |
| "Challenges you made end for everyone. The trackers people joined with stay theirs." | they made one |
| "You stay on the member list of circles you’re in until their owners remove you." | they are in someone else's circle (D-84; an Atmosphere Group is under This stays) |
| "Your support through Stripe ends. The days left aren’t refunded." | Stripe's is live |
| "Support through Stripe, if you pay that way, ends. The days left aren’t refunded." | the status couldn't be read |

> Every other device is signed out when it finishes, and what it hasn’t sent
> is lost. This can’t be undone.

Over 4,500 records: "bsky.social may only let an app delete about 5,000
records an hour, so this can take about 3 hours. It isn’t finished until this
page says so: keep [App name] on this device until then." The host is named
wherever it is known, here and below, since few people have heard of a "host";
"Your host" only until it is. Hours are total ÷ 4,500,
rounded up; over 31,500, "about 2 days" (÷ 31,500).

**This stays** (a List)

- "Posts you shared to Bluesky"
- "Books in Bookhive and films in Popfeed" (with a tracker of either)
- Web: "Brews, beans and gear in Arabica" (with a Coffee tracker, D-82; not in
  the iOS app, 00 I-184)
- Web: "Feedback you sent, and your votes and replies there" (D-61: the
  feedback board's records are userinput.app's, `app.userinput.*`, in the
  account; each piece is deleted from its own page. The iOS app has no
  feedback board, 00 I-161)
- iOS, when something is saved to it: "What [App name] saved to Apple Health"
- When they are in an Atmosphere Group or their groups couldn't be read:
  "Atmosphere Groups you started or joined, and your place in them. Leave or
  delete a group on its page first." (the iOS app's since 00 C-302, the web's since
  D-84)
- "Copies others already made"
- "What others wrote to you, and reports others sent about you, so they can be looked into"
- "A record of past payments, without your account, so a late notice from Stripe or Apple can’t bring your support back" (when any support is or was theirs, or it couldn't be read)
- "Server logs and backups, until they run out"

A link, "Privacy policy" (`/privacy`).

**Download your data** (`secondary`; `exportAllJson`, with `accountPartsHold`
and its note as in Your data; not `YOUR_DATA_WORDS`, which says the account
keeps it all). Under it: "Your photos and replies aren’t in the
file. Save the ones you want first."

**Delete my data** (`secondary`, so Download isn't the weaker of the two).
Offline it is off: "You’re offline."

**Delete my whole account** (Section)

> This deletes the account itself: your Bluesky, and what every other
> Atmosphere app keeps in it. It’s done on bsky.social’s own page, with your
> password and a code by email. Make sure it says @b there, then choose
> Delete account. Once it’s gone, we delete what our server keeps.

With Stripe live: "Your support through Stripe goes on billing unless you
delete your [App name] data first." With the status unread: "If you pay for
support through Stripe, it goes on billing unless you delete your [App name]
data first."

**Open bsky.social** (`secondary`, the link-out arrow). Under it: "No such
page? Ask bsky.social."

### 13.2 The confirmation

`ResponsiveSheet` as `SignOut.jsx` has it; `ConfirmSheet` on iOS. One step,
nothing to type.

> **Delete your [App name] data?**
> 11 trackers and 1,204 entries, and everything else [App name] keeps in
> this account. This can’t be undone.

With no whole load: "Everything [App name] keeps in this account." With
nothing in it: "This account has nothing in it yet. What our server and this
device keep goes too." Their groups are said again here, by name, as on the
page.

**Keep it** (`secondary`) · **Delete it all** (`primary`; busy: "Checking")

After "Our server isn’t answering, so nothing is deleted yet." the button reads
**Try again**. Offline the sheet says "You’re offline." While it checks, nothing
closes it; Back leaves the page all the same, and then nothing begins.

### 13.3 While it goes on

`DeletingAccount.jsx`, `data-screen="deleting"`. h1 **Deleting your data**,
`@handle` under it, one line, the bar in Records, and the buttons.

| When | Line | Buttons |
|---|---|---|
| Question | h1 "Go on deleting?" "You started deleting this account’s [App name] data. 640 records are gone." (not at 0) "Everything [App name] keeps in this account now goes too, also what you saved since." | **Go on deleting** (`primary`) · Stop · Accounts |
| Records | "640 of 1,316 deleted", or "640 deleted" | Stop · Accounts |
| Spaces | "Deleting your private spaces." | Stop · Accounts |
| Server | "Deleting what our server keeps. This takes about half a minute." | |
| Device | "Clearing this device." | |
| under Records and Spaces | web: "Keep this page open." iOS: "Keep [App name] open." | |
| another tab | "It’s going on in another tab." | Accounts |

**Stop** asks: "Stop deleting?" "What’s gone stays gone. The rest stays in
your account, and you can start again from Settings." **Go on deleting** ·
**Stop**. After it, a toast: "Stopped. 640 records were deleted."

**Accounts** has a line above it while it waits: "Deleting waits while you use
another account."

The screen is kept on while batches are sent, not while it waits
(`useWakeLock`; `keepsAwake`). **For a screen reader**: a change of state is
announced at once (`role="status"`); the figure isn't in that line, and is
announced at most every 30 seconds or every tenth, whichever is later. The
h1 takes focus when Deleting begins, at each question and at Done. The same
on iOS.

### 13.4 When it can't go on

The first two are in the confirmation, before anything has begun. Stop and
Accounts are on every row after them but the last. "Leave the rest" is
**Delete what our server keeps and leave the rest**.

| When | Line | Also |
|---|---|---|
| nowhere to keep the flag | "This browser won’t let [App name] save anything, so it couldn’t go on after a stop. Try another browser." (iOS: "This device won’t let [App name] save anything, so it couldn’t go on after a stop.") | |
| our server, before it begins | "Our server isn’t answering, so nothing is deleted yet." | Try again |
| offline | "You’re offline. It goes on when you’re back." | |
| the host's limit | "bsky.social limits how much can be deleted at a time. It goes on at about 15:40 if this page is still open." (another day: "tomorrow at about 09:10", "on Sunday at about 09:10"; iOS: "if [App name] is still open") | |
| the host doesn't answer | "bsky.social isn’t answering." | Try again · Leave the rest |
| the host refused some | "bsky.social refused to delete 3 records." | Try again · Leave the rest |
| deactivated | "Your account is deactivated at bsky.social, so its records can’t be deleted now. Reactivate it and come back, or delete the whole account there." | Open bsky.social · Try again · Leave the rest |
| suspended, taken down, gone | "bsky.social doesn’t let any app change this account now." | Open bsky.social · Try again · Leave the rest |
| a sign-in that covers too little | "Sign in again first, so [App name] may delete everything it saved." | Sign in |
| the sign-in ended | "Sign in again to go on." | Sign in · Leave the rest (only for `OAUTH_SESSION_MISSING`) |
| something writes meanwhile | "Something else is still saving [App name] records in this account, such as another device or an agent. Close it there, then try again." | Try again · Leave the rest |
| spaces | "Your private spaces didn’t load, so they aren’t deleted yet." | Try again · Go on without them (after three) |
| our server, at the end | "Our server isn’t answering, so what it keeps isn’t deleted yet." | Try again |
| this device | "This device wouldn’t let go of everything. Close other tabs and try again." (iOS: "Try again.") | Try again · Not now (it is tried at the next launch; on the web Accounts instead, for someone who has signed in as that account again) |

After three tries the host's, the spaces' and the server's rows also say "If
it keeps failing, write to contact@atpota.to." (`CONTACT_EMAIL`): something to
do that isn't the only way.

### 13.5 Done

`data-screen="deleted"`. With nothing left:

> h1 **Your data is deleted**
>
> Your [App name] records, what our server kept under your account and what
> was on this device are gone. Your Atmosphere account is still yours.

With anything in the note's `left` (§4.1):

> h1 **Most of your data is deleted**
>
> What our server kept under your account and what was on this device are
> gone. This is left:

| `left` | Line |
|---|---|
| `records: 'refused'`, a count | "3 records bsky.social refused to delete. They’re still in your account." (no count: "Some records …") |
| `records: 'deactivated'` | "Your records, because your account is deactivated at bsky.social. Reactivate it, sign in here and choose Delete account again, or delete the whole account there." |
| `records: 'barred'` | "Your records, because bsky.social doesn’t let any app change this account now. Only bsky.social can delete them." |
| `records: 'silent'` | "Perhaps your records: bsky.social didn’t answer. When it does, sign in here and choose Delete account again." |
| `records: 'signin'` or `'busy'`, or the answer's `recordsLeft` | "Some records in your account. Sign in here and choose Delete account again." |
| `spaces` | "Your private spaces: they couldn’t be reached. Sign in here later and choose Delete account again." (`'perhaps'`: "Any private spaces you have: …") |
| `other: ['habit', …]` | "Records from an early version, which this app can’t delete: habit, target." |

Then, in either case, each only when it is so:

- `stripe`: "Your support through Stripe is cancelled." (`"cancelled"`); "Your
  support through Stripe isn’t cancelled yet. We keep trying until it is. If
  you’re charged again, write to contact@atpota.to." (`"pending"`, which is
  also what the note says when `support` is unknown and the flag's `billing`
  had a Stripe row)
- `billing`: the App Store's and Patreon's lines of §13.1, from the answer,
  else the flag's; on iOS from StoreKit first
- `spacesOff`: "Private spaces are switched off here at the moment, so none
  was looked for."
- "If bsky.social still lists [App name] as a connected app, you can remove it
  there."
- another account here: "You’ll carry on as @x." (`carryOnWords`)

**Done** goes to Home as the next account, or to the landing.

### 13.6 Elsewhere

| Where | Words |
|---|---|
| a device that hears `DATA_DELETED` (a toast) | "@b’s [App name] data was deleted, so it’s signed out and cleared here." and, when a queue went with it, "5 changes that were never sent are gone." |
| the first drain after a sign-in finds the account emptied (§4.6) | "This account’s [App name] data was deleted, so 5 changes waiting here weren’t sent." |
| Accounts, a flagged account | "Deleting isn’t finished" |
| Welcome back, the same | "Deleting isn’t finished. Sign in to go on." |
| Forget, first press | §8 |
| Forget, a clock only on this device | §8 |
| iOS, an intent or a control meanwhile | "You’re deleting this account’s data." |
| iOS, Support the app, `unclaimed` | "This Apple Account pays for support that isn’t linked to an account. Restore it to this one?" with **Restore** |

### 13.7 Small words

Said here once, since they come up wherever they are needed:

- **One of a thing:** "1 record is gone", "1 record was deleted", "It’s still in
  your account", "1 change that was never sent is gone", "1 change waiting here
  wasn’t sent", "Forget it again to lose it".
- **Nothing deleted yet when it is stopped:** "Stopped. No records were deleted."
- **What isn't known:** "Your host" and "your host" for the host, "your handle"
  and "This account’s" for the account.
- **While a button works:** "Stopping"; on iOS "Looking for your host".
- **For a screen reader:** "Deleting your records." as Records begins; on iOS
  the page's first list is named "What goes".

## 14. iOS

The same contract. What is the platform's own:

- **Its files.** In TrackerKit `Util/You/AccountDeletion.swift` (the model and
  the shapes) and `AccountDeletionWords.swift` (§13's words),
  `Services/AccountDeletionRunner.swift` (an actor made for one DID),
  `Store/DeletionFlag.swift`, `Store/AccountDeletionModel.swift` (what the
  screens press), `Store/TrackerStore+Deletion.swift` (the store held still,
  and emptied) and `Util/Auth/AskedAgain.swift` (a press answers only words
  that were up for 0.6 s); in the app `Screens/Settings/DeleteAccountView.swift`,
  `DeleteAccountViewModel.swift` and `DeletingAccountView.swift`.
- **The runner belongs to a DID, not to whoever is in.** It sends through
  `BFFClient.agent(as: did)` and a `SpaceService` of its own over it, and never
  touches `SpaceStore` or `TrackerStore`: those are bound again to the next
  account in the same process, and a runner that woke then would delete
  **that** account's groups. Before the app leaves an account
  (`AuthSession.beforeLeaving`) it is told to stop, and the request that is out
  is waited for, never cancelled.
- **Leaving.** `StoreSignOut.Leaving.erased(inUse:)` is sent by the Device
  state, by `DATA_DELETED` and by Forget (`.forgotten` is for signing out of
  another account). `StoreSignOut.eraseAccountOnDevice(_:inUse:)` sends it,
  then does §8.2's rows, then reads back, each handler's own part too
  (`stillHolds`); the app then goes on as after a sign-out.

  | Handler | `.erased` |
  |---|---|
  | `InboxAccountHandler` | drops this account's lines; never drains |
  | `ShellAccountHandler` | forgets the places kept when they are this account's; starts over when it is the account in use |
  | `HealthAccountHandler` | `eraseHealth(did:isAlone:)`, `forgetSaved(ofAccount:isAlone:)`: §8.2's rule for the unreadable copies |
  | `SupportAccountHandler` | `forgetToken(of:)` |
  | the others | as for a sign-out |

- **Holding still** (§7) also covers `reconcileRecentDays`, `healthChanged`
  and the health refresh task. An intent or a control for this account answers
  "You’re deleting this account’s data." and writes nothing. Reminders already
  planned stay until the Device state, as they do on the web.
- **In the background.** Each request that is out is finished in time of its
  own (`BackgroundTasks.finishing`), and the rest waits for the app. A
  background task never deletes.
- **Try again after our server** (§13.4) asks our server alone, which looks at
  the host itself; the web starts again from the records.
- **Subscriptions.** The App Store's line comes from `SupportModel.store`
  (StoreKit): subscribed, in grace or in billing retry, whatever account it is
  linked to, in any environment. Restore sends `claim: true`; an `unclaimed`
  answer is a state of `SupportSheetModel` of its own, drawn before
  `isLinkedElsewhere` (§9.6, §13.6).
- **An App Store subscription that has run out** has no line: Apple bills
  nothing any more.
- **A sample account** (`-fixture`) has the page, and deletes against the
  fixtures' fake server (`Store/Preview/PreviewDeletion.swift`; the launch
  arguments `-deleting`, `-deletes` and `-keep`, `docs/ios/README.md`, "How to build, test and shoot it").

## 15. What else says it

### 15.1 The policy (`src/constants/legal.js`)

The privacy policy and the terms say all of this in their own words, and
`check-you` holds their periods to these. The consumer's own lines went in on
29 December 2026, the day it was deployed (§17's step 3). A policy mustn't promise
what isn't there. What each promise rests on, at the longest:

| It says | What keeps it |
|---|---|
| a record or an account deleted: "once the network tells us, or within about six weeks if your account host stops answering us and the network has nothing new from your account" | a silent host is found within 8 days (the weekly look starts on a day's), then 30 days and a day |
| "if your account host tells us it no longer has your account, we delete what our server keeps under it, within about two weeks" | `gone` (§11.2); with no notice heard, found within 8 days, then 7 and one. A host that still lists the account, as `deleted`, is `paused`: the 90 days |
| deactivated, suspended or taken down: "check with your host once a day, and delete the rest after 90 days" | §11.2, §11.3 |
| "Sign-in steps in progress are deleted within about a day" | a step's hour, then the day's sweep |
| "keep a mark that they ended for a year" | §9.3 |
| "The App Store random ID: until you delete your [App name] data" | §3.2 |
| the reports you sent go; those others sent about you stay | §3.2 |
| "What still stands (a post still hidden, your account still kept off our feeds or not shown) we keep as one mark each, with your account’s ID and a hidden post’s address, after you delete your data" | §3.2: `sql/038`'s `trackerapp_forget_private` keeps a standing hide, limit or stop and clears its note and count |
| "Deleting your [App name] data doesn’t take you out of a group or delete a group you started" | §6: an Atmosphere Group is an account of its own, and a deletion calls no group host, ours included |
| "The group host keeps its own logs of requests for up to 30 days" | group-host keeps no line longer (`logs.sqlite`), and `group-host/setup.sh` holds the droplet's journal to 30 days in a day's files |
| "its backups are kept for up to three weeks" | `group-host/backup.sh` keeps 14 days of snapshots, and each sits in DigitalOcean's daily backup of the droplet for 7 more |
| a sign-in at the group host: "until it has gone unused for up to 90 days" | group-host: a grant lapses 90 days unrefreshed for a confidential client, 14 for a public one |

### 15.2 App Review

`docs/ios/app-review.md`: the paragraph DELETING AN ACCOUNT in the notes, a
second demo account to delete, and what is left of the risk (§19.4).

### 15.3 The rest

| File | What it has |
|---|---|
| `docs/design/decisions.md` | D-32 · Deleting an account |
| `docs/design/spec.md` | §6 "Delete account", §10.36 |
| `docs/design/data-map.md`, `architecture.md` | the page, the two phases, the endpoint; the rules for whoever adds a store, a key, a collection or a table |
| `docs/design/plan.md` | Phase 11, with §17 as its steps |
| `docs/SETUP.md` | 028 and its place in the order; the consumer's daily and weekly looks |
| `docs/MODERATION.md`, `docs/SUPPORTERS.md`, `docs/SPACES.md` | a report goes with whoever sent it; a payment's row with no account; what a deletion does to a space |
| `docs/ios/port/00`, `02`, `03`, `11`, `13`, `24`, `25` | the ruling and the paths; the store held still and emptied; the endpoint; the gate; the row and the page; Restore's `claim`; Apple Health |
| `docs/ios/README.md` | the owner's steps, with the commands |

## 16. The checks

| Where | Name | What must fail it |
|---|---|---|
| web | `scripts/check-account-deletion.mjs`, part `lists` | **a collection** in `lexicons/`, `TRACKER_COLLECTIONS`, `SPACE_ONLY_COLLECTIONS` or `SPACE_COLLECTIONS` that §3's order hasn't, or the other way; **a storage key** (what `src/` and `oauth-client-backend.js` hand to `localStorage`, `sessionStorage` and `indexedDB`) that §8.1's table hasn't; a space type in `lexicons/` with no rule |
| | part `model` | every row of §4.3, §5.4, §6 and §9.1; "Your data is deleted" with anything in `left`; a flag written once it is gone; every word of §13, singular and plural |
| | part `runs`: the app's own client, stores, runner and gate over a fake host and server (`scripts/deletion-world.mjs`) | at EVERY call in turn: the connection dropped before and after the host did it, a 429, a 500, a page of HTML, each refusal, a Stop, a switch of account; the page closed between any two effects; 0, 1, 200, 201 and 30,000 records; an unreadable flag begun without a question; a collection the sign-in doesn't cover, once and not for ever; anything outside `app.ethogram.` sent; a clock a day out changing a wait; Done shown before the rest is cleared; another account's records, ops or keys touched |
| | part `device` | with a flag, or with no token: an op queued, a drain, a load; `DATA_DELETED` at each of the four places, with and without a flag, and from a proxy (nothing happens); a sign-in between the question and its answer; the first drain after a sign-in with the account emptied, with a first run waiting, and with no answer |
| | part `presses` | a double press that answers words nobody has read; Back while it asks our server; a question that comes back by itself; an account that changed under an open sheet |
| | `check-shell`, `check-you`, `check-spaces` | the two phases; the row last in Your account, on Settings only; the policy's lines and periods; groups of theirs, others' and none, members unread, `listed: false` |
| | `scripts/preview/shoot.mjs` | `/settings/delete-account` in `--all`; `--variant deleting:<state>` for each line of §13.3 and §13.4, and `deleted:<left>`; both themes and sizes, `--axe`, `--focus-walk` |
| backend | `scripts/check-account-delete.mjs`, in `npm run check` | every row of §9.1 with fake dependencies; **a table** in any `CREATE TABLE` of `sql/*.sql` that §3.2's list (`scripts/account-tables.mjs`) hasn't, or that 028 doesn't name where the list says it goes; a second call that isn't 200; a token in a query, a form, a body or a cookie; `limit` from the host's headers; one of our codes from a host; `set` outside a callback making a row; each endpoint of §9.3 on the cache it may use; `accountDeletion` said before 028 is applied |
| | the same, Stripe | each row of §9.5's table; a cancel that fails is tried again by `/push/send`, with reminders not set up; a `legacy:` row never sent to Stripe; a wrong or a test key taken for "already over" |
| | `check-appstore` | reads `apply` from 028, with its `did` line; `claim` and `unclaimed` |
| SQL | `backend/scripts/check-account-sql.mjs`, in `npm run check`: PGlite over 001 to 028 (without PGlite it says so and passes) | two accounts' rows in every table, one deleted, the other's untouched; NULL and nothing changed for a session that ended; run twice; anon and authenticated can call nothing; `set_away` through every pair of words; §10's list; someone else's sign-in under way from a page that names the account |
| consumer | `jetstream-consumer/scripts/check-accounts.mjs`, `npm run check`; `npm run measure`, events a second | each row of §11.2 with a fake host; `RepoNotFound` in HTML, or with no notice, deletes nothing that day; an event for a stranger costs one read; a create still waiting when its delete comes; the second host's late create; a row in the writer when the account goes; `active` reads again with no notification; a repo that never ends; a restart that loses an event which waited, or a row in the writer; a cursor cut off half way; a record nobody can write that costs the others of its batch; a database away for minutes; more held than the process can; a host silent to us alone; a host that lists no collections for anyone |
| iOS | `AccountDeletionTests`, `AccountDeletionRunnerTests` (TrackerKitTests) | the model and the words beside the web's; the rounds over a fake host (`DeletionHost`); **a switch while it waits: nothing of the other account's is deleted**; `TrackerCollection.allCases` in the order |
| | `DeletionOnADeviceTests`, `AuthSessionTests`, `BFFClientTests`, `StoreSignOutTests`, `AskedAgainTests` | the web's `device` and `presses` rows: the store held still, a switch at every request, a device that won't let go of a value, `DATA_DELETED` at the four places |
| | `DeleteAccountTests` (TrackerTests), `DeleteAccountUITests` | each handler's `.erased`; every App Group key and file of §8.2 gone, the other account's there (its unreadable copies too); an intent while it goes on; Settings to Done, closed halfway and asked, at the largest text |

## 17. Order of deployment

Steps 1, 2 and 4 were done on 27 December 2026, and 3, with step 4's policy
lines that are the consumer's work alone, on 29 December, but for the tries with
throwaway accounts in 2 and 3; 5 is still to do. The commands are in `docs/ios/README.md`,
"Yours to do, in order".

1. **`sql/028`**, after §10's questions to the live database. Nothing calls it
   yet, and what runs now doesn't mind its column.
2. **The backend.** Before 028 it signs people in as ever (it reads the whole
   session row) and tells no app that it can delete (§9.2), so none begins; a
   call all the same answers `SERVER_DELETE_FAILED`, and Stripe's webhook a 500
   for a payment it hasn't seen before. Look at its 120 s on a preview (§21),
   and try `/account/delete` with a throwaway account. `CRON_SECRET` and the
   five-minute call of `/push/send`, which reminders use already, must go on:
   they cancel what Stripe refused the first time.
3. **The consumer**, all of `src/`: it has new files. In its first days it looks
   at every account, one a second. Watch one deletion and one deactivation of a
   throwaway account come through. After a new Supabase key it must be started
   again; until then it waits, and nothing is lost.
4. **The web app**, with the policy's lines and `POLICY_DATE` in the same
   release. Three of those lines are the consumer's work alone: the six weeks
   for a host that is silent, the accounts that are gone, and the day for
   sign-in steps.
5. **The iOS build**, with the notes for App Review.

4 and 5 are harmless before 2, since the app asks for the capability before
it deletes anything, but the page would only ever say our server isn't
answering, and the policy would promise what isn't there. Were 4 to go before
3, deleting would work whole (the index's copy goes by `/account/delete`), but
those three lines would have to wait for 3.

Going back: each of 3, 4 and 5 by itself. A backend from before step 2 works
on the new column, and reads a marked session as signed out.

## 18. What it costs, and what it can't do

- **It takes as long as the host's limit says**, with the app open: 30,000
  records are about seven hours, over as many days as the person likes.
- **A device they signed out of** isn't told. Its queue is dropped when they
  sign in there again (§4.6), unless they have used the app anew elsewhere
  since, or a changed setting waits in it: then it is sent. Forget in Accounts
  clears it, as the policy says. A device that doesn't connect for a year is
  in the same place.
- **A tab still running a build from before this one** knows nothing of the
  flag and can save a record while it is deleted. The rounds and the server's
  two looks find it; after that it has no session to save with.
- **An agent with its own app password** (the MCP server, Agent access)
  writes without us. During the deletion the page says so; afterwards what it
  writes is a new record in the person's own account.
- **The index may be behind** while the consumer catches up, and can show
  what it is about to delete.
- **Records deleted at their host before this** may still be in the live
  index (§11.1). The weekly look takes them for an account with nothing of ours
  left; for one that still has some, only a comparison with its host's list
  would find them, and nothing makes one.
- **Someone who pays on a Stripe page left open** after deleting is charged
  once, then cancelled, by a rule that can't tell them from someone who paid,
  signed out and has no public record at all, all before Stripe's event
  reached us.
- **An account back after more than 90 days away**, or after a week as
  "gone", is new to us: its old records come back to the index with the first
  weekly look after it makes a new one, or when `backfill.js` is run.
- **If they can't sign in at their host any more and our own session has run
  out**, the app can prove nothing about who they are. The network's notice
  or the weekly look does the server's part for a host that is gone; for one
  that merely refuses there is the contact page.
- **Someone who comes back** starts with first run. Nothing of what they were
  is kept to give back.

## 19. For the owner

Each with what the build does until told otherwise.

1. **A refund when a deletion cancels Stripe support.** None, and the page
   says so first.
2. **Reports they sent**, still open or not: deleted. The case against:
   someone could report, delete, and leave you half a case. The other way is
   to keep the report and take their account off it.
3. **The periods**: a year for the marks, 90 days for a paused account, 7 for
   one that is gone without a notice, 30 for a host that is silent.
4. **The host's page.** Look at `https://bsky.social/account` and
   `https://bsky.social/account/u/<your DID>/manage` yourself: signed out,
   signed in as that account, and signed in as another. Apple asks for a link
   directly to the page. If the second one leads to Delete account in all
   three, it goes in `pdsHosts.js` for that host; until then the first is
   used, which is two presses away.
5. **The consumer** is yours to deploy (`docs/ios/README.md`, "Yours to do, in
   order", step 4). 028 and the backend are live, the questions to the live
   database asked first (docs/SETUP.md §1).
6. **Stripe in test mode**: a plan cancelled by a deletion, a Checkout page
   paid after one, and a renewal of someone the network says is gone. Rows from
   016 named `legacy:…` hold no subscription, so a deletion can't cancel one
   that is still live: it goes at its next event, after one charge at most.
7. **`ENABLE_SPACES`**: once it has been on, leave it on. Off, nobody's
   private spaces can be found to be deleted, and the page can only say it
   didn't look.
8. **Collections from before launch** (`habit`, `target`, `average`,
   `logbook`) in your own accounts: no sign-in of ours may delete them any
   more. The done page will name them. Other people have none.
9. **`trackerapp_supporters_016`**, 016's old table with handles in it. A
   deletion clears its row; the table can go when you no longer want it.
10. **The policy's lines and its date** (§15.1), and the name (D-14), which
    every line here prints.
11. **A second demo account** for App Review, made to be deleted.
12. **Very large accounts**: the app must be open, or come back. A server
    that goes on alone is a later piece of work.
13. **The company that hosts the consumer** isn't named under "Services we rely
    on" in the policy. It sees everything the index does.

## 20. Turned down

So that nobody adds them back:

- **A first call that ends the other devices' sessions and stops reminders.**
  It lost what they hadn't sent even when the person pressed Stop, left an
  account half deleted when they never came back, and let whoever holds a
  stolen token lock the owner out. One call at the end needs none of it.
- **The server deleting the records**: the tokens would have to outlive the
  app being closed, for a job of hours.
- **A list of deleted accounts**, to refuse a late webhook or an old queue: it
  is a record of the people who asked to be forgotten. The marks and the rows
  with no account do the same and name nobody.
- **Waiting for Stripe** before the rest goes: a key taken off would hold
  someone's data for ever.
- **Finding and expiring open Checkout pages** at Stripe: the webhook's rule
  and a shorter page do it with nothing more to go wrong.
- **Typing a handle, or signing in again, to confirm**: Apple counts steps
  that make it harder.
- **`BGContinuedProcessingTask`** on iOS: the limit is the host's, not the
  phone's.

## 21. What is not proven

As of 26 December 2026. All of it ran only against fakes, and against its own
other half: the real backend handlers over one PGlite with `001` to `028`, with
the web's runner and the iOS one driven through them, two accounts side by side,
and a made-up host.

- **A real host.** `applyWrites` of 200 deletes, its `RateLimit-*` headers, the
  names it gives an account that is away, spaces' `deleteSpace`: all read in
  the reference server's source, never seen.
- **Stripe, Apple, PostgREST, Supabase, Vercel.** No call of §9.5 and §9.6 was
  made. `SET statement_timeout` needs PostgREST 12 or later. The SQL ran on
  PostgreSQL 18; the live version, its privileges and what was made there by
  hand aren't known here. Which `maxDuration` Vercel takes for
  `api/account/delete.js`, 120 or the glob's 30, is to be looked at on a preview
  (with 30 the second half of §9.1's step 5 would never run).
- **The network's notices.** Jetstream's documentation says `account` events
  reach a subscription that asks for some collections only. The consumer hasn't
  run on the server since: its memory was tried with a heap of 256 MB on a Mac,
  not under systemd's limit.
- **Browsers.** Chromium only. Safari's and Firefox's Web Lock, back/forward
  cache and refused storage were driven in fakes.
- **Phones.** The simulator only: time in the background, the Keychain, the
  search index, the Live Activity, the widgets and Apple Health on a device were
  not seen, and VoiceOver's words were read, not heard.

Small things known and left:

- The web can stay blank for up to 40 seconds at a launch that has a device's
  part to finish, if the browser's own database is stuck.
- Another tab shows "Go on deleting?" for a moment before "It’s going on in
  another tab."
- Two readings of a returning account at a time, 10 minutes each at most: a
  thousand that come back at once delay each other by days. Nothing is lost.
- A pause at the host removes that account's reminders. They are set again only
  by the person.
