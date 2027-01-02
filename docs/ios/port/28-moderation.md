# 28 · What a moderator can do

The web's D-66 (plan Phase 40; this file is P40.3, the iOS app), carried on
1 January 2027 in a Linux session. The rules, the server and the SQL are the
web's and are not repeated here: `docs/MODERATION.md` §4 is the contract,
`docs/design/spec.md` §6 "Moderators" and §10.78 the screens and what they
leave open, `docs/SETUP.md` §9b how it is turned on. This file says where
each part lives in the app and what the app does its own way. `00` wins
where the two disagree (C-325 to C-329).

**Carried again the same day**, after a review changed the web and
`sql/038`: what can be hidden (`canHide`), the toast for what had been done
already, what a page may ask the index (`probeKeys`), the page gate's rule
(§4), the challenges you joined (§5), the five-minute memory of an index
from before `sql/038` (§3), and the fake's rules (§8).

**On since 2027-01-02** (`docs/SETUP.md` §9b): `sql/038` is applied and two
moderators are named. Against an index without it the app draws nothing of
this: nobody's session says `moderator`, the five reads fall back to the
older views, and the probe's missing function reads as nothing hidden, each
asked for again five minutes on.

**What was checked.** TrackerKit was built and its tests run on Linux (the
README's log has the counts). The app's Swift was only parsed (`swiftc
-frontend -parse`): never built, never run, never seen. The first Mac
session builds it and looks at every screen named in §9.

## 1. The rule in one paragraph

A moderator is an account the backend's `MODERATOR_DIDS` names. They can
**hide** one record for everyone (a check-in, a reply or a challenge's note,
a tracker, a challenge), **keep an account off feeds** (its profile and its
links still open) or **stop showing it** (nothing of theirs is shown to
anyone else), and **dismiss** the reports about a thing. Each is undone the
same way. **The person isn't told**: no notification, nothing on their own
screens, and the app never asks the index about the viewer's own things.
The server checks the account at every call; `capabilities.moderator` only
decides what is drawn.

**Deleting your data** is the server's and changes nothing in the app: what
was lifted and what was dismissed about the account goes, and **whatever
still stands is kept**, a hide as well as a limit or a stop, as one mark
each (the account, the action, a hidden record's address, who took it and
when), its note and its count of reports cleared. Otherwise a person could
lift a moderator's action by deleting and coming back
(`docs/MODERATION.md`, "When an account is deleted").

## 2. The pure model

`Util/Social/Moderator.swift` is `src/utils/moderator.js`, every word the
same: who may be acted on (`canModerateTarget`), what the server is sent
(`moderationSubject`), what stands (`standingIndex`, `targetState`), a
menu's choices (`moderatorChoices`), the confirm's words (`confirmWords`,
ending "They aren’t told."), what a toast says and what undoes it
(`doneWords`, `undoOf`), a refusal's words (`moderationFailure`), what a
list keeps (`isShown`, `itemsShown`, `trackersShown`), and the Moderation
page's words (`views`, `reportGroups`, `groupRow`, `reportLine`,
`standingLists`, `liftWords`, `logRow`, `empty`, `note`, `row`). And four
more since the review:

- `canHide(_:)`: only a public record of its owner's can be hidden, an
  `at://<did>/<collection>/<rkey>` address whose DID is the subject's. A
  record in a space, or an address that names none, can't be. Nor can
  another app's record (`indexedPrefix`: the index holds only
  `app.ethogram.*`), which is what a report about feedback names (web D-61:
  userinput.app's records, reported through the web's same sheet);
  `canModerateTarget` refuses it too, and the backend answers a hide of one
  with 400 `not_indexed`, which `moderationFailure` says in words.
- `feedbackSubject(_:)` and `feedbackElsewhere`: whether a report's subject
  is on the feedback board (a piece of feedback or a reply, by its
  address's own collection), and the one line its sheet then says, "To hide
  it, use the feedback board’s own Hide." `subjectTitle` calls it "Feedback
  by …" or "Feedback reply by …".
- `alreadyWords(_:_:_:)`: what the toast says when the server answers
  `already: true`. A limit asked where a stop stands is answered with the
  stop: "Ben Okafor is already not shown to anyone."
- `probeKeys(viewerDid:did:uris:)` → `ProbeKeys(keys:held:)` and
  `probeOwner(_:)`: what a page may ask the index. Never the viewer's own
  account nor a record of theirs, never a record in a space, and `held`
  (the page waits and asks nothing) when given a handle or an address under
  a handle. The page gate goes through it (§4).

It is held to the JS by `Fixtures/moderator.json`, which
`ios/Tools/export-trackerkit-data.mjs` writes from `src/utils/moderator.js`
itself (`moderatorModel()`), and `ModeratorTests` reads. Change the JS, run
the exporter, run the tests.

`Util/Social/TakenDown.swift` holds what a page that was taken down says
(`title(_:)`, `line(stopped:)`), what stands against a target and what
undoes it (`standing`, `undo`), and the typed forms of the two list filters
(`[FeedItem]`, `[DiscoveryRow]`).

## 3. The session and the services

- `BFFCapabilities.moderator` and `AuthSession.moderator`: false when the
  backend doesn't say it.
- `Services/ModerationService.swift`:
  - `loadModerated(dids:uris:)`, the probe: the index's `rpc
    trackerapp_moderated` with `p_dids` and `p_uris`, at most 200 of each. A
    GET for 20 things or fewer (`?p_dids={a,b}&p_uris={…}`), a POST body for
    more, as the web's. An index without the function (`PGRST202`, `42883`)
    is nothing hidden, remembered for five minutes and then asked for
    again (the web's `NO_PROBE_FOR_MS`); an answer forgets it. **Any other
    failure throws, a refusal too: it is never "not hidden"** (architecture
    rule 9).
  - `loadQueue(as:)`: `GET {backend}/moderation/review` with the session's
    token; `{ reports, standing, log, excerpts }`.
  - `moderate(as:_:)`: `POST` the same address with `{ action, subject,
    note? }` or `{ action: "lift", id, reopen? }`; the answer is `{ success,
    already, action }`, `already` when it had been done (a limit asked where
    a stop stands is answered with the stop: a limit never lowers a stop). A
    refusal is an `XRPCError` with the server's `code` (`not_configured`,
    `not_moderator`, `protected`, `not_found`, `invalid`), said in
    `moderationFailure`'s words.
- **Five reads ask the new view first** and the older name where the index
  has no such view (`PGRST205`, `42P01`), remembered for five minutes
  (`AppViewClient.missingFor`, the web's `MISSING_FOR_MS`) and then asked
  for again (`AppViewClient.execute(_:onView:)`; the web's
  `services/views.js#onView`). **A refusal is an answer**: a view that
  answers permission denied is there, and no older name is tried. And
  inside the five minutes, an older name that answers permission denied
  (`42501`: `sql/038` closes the leaderboard to the app's key) means the
  index has been brought up to date since, so the view is asked at once:

  | Read | View | Else |
  | --- | --- | --- |
  | A profile's check-ins | `trackerapp_profile_entries` | `trackerapp_feed_entries` |
  | A profile's trackers | `trackerapp_profile_trackers` | `trackerapp_tracker_discovery` |
  | The leaderboard | `trackerapp_xp_leaderboard` | `trackerapp_levels` |
  | Starting soon | `trackerapp_challenge_discovery` | `trackerapp_challenge_records` |
  | A public challenge's board | `trackerapp_challenge_standings` | `trackerapp_challenge_leaderboard` |

  A hide and a stop need no switch: the index's read rules leave those rows
  out of every table for every client. `trackerapp_challenge_leaderboard` is
  asked by name nowhere else: once `sql/038` is in it is closed to the app's
  key, and the board is read only through `trackerapp_challenge_standings`,
  which also leaves out a stopped account's challenge and the place of
  anyone counting with a hidden tracker.

## 4. The stores

- `Store/Social/ModeratorStore.swift` (`state/moderationStore.js`): a
  moderator's queue, what stands and the log, **in memory only**. `ensure`
  reads it once a session, `refresh` again; a failed read keeps what was
  held and says so (`error`); `act` and `lift` lay the server's answer over
  at once, and note when this moderator last acted on that account
  (`touched`, as the web's store); every call asks `mayWrite` before and
  after. One per account: the caches are cleared at a change of account,
  and the queue with them.
- `Store/Social/ModeratorActions.swift` (`screens/moderation/moderate.js`):
  does a choice and says so in a toast with Undo. An action's Undo lifts it
  and reopens its reports; a lift's Undo does the action again. **What had
  been done already** (`already: true`) is said in `alreadyWords` with NO
  Undo: an Undo would lift another moderator's action. A failure is a toast
  in the server's words, and nothing changes.
- `Store/Social/ModeratedReads.swift` and `TakenDownModel.swift`
  (`hooks/useModerated.js`): the page gate, the web's rule (C-325):
  1. what stands in this moderator's own list is down without asking;
  2. an answer ASKED before this moderator last acted on the account that
     owns the key (`touched`) is stale and asked for again, since what they
     did may reach further than the one record (a tracker's check-ins); an
     answer is stamped with when it was asked, not when it landed;
  3. otherwise an answer is good for ten minutes.

  What is asked is `Moderator.probeKeys`': never your own things, never a
  record in a space, and a handle holds the page and asks nothing. An
  account only kept off feeds reads as nothing (its pages open). Two askers
  of one question at once share one read.
- `TakenDownList` (`useModerated.js#useTakenDown`), in the same file: the
  same question for a LIST of other people's records read from their hosts,
  the challenges you joined (§5). `down` is those hidden, or of an account
  that isn't shown; one it can't say about is NOT in it, so the list keeps
  it.
- The app reads the queue for a moderator whatever is on screen
  (`AppEffects`' `ModeratorQueueLoader`; after a launch that was refused or
offline, once the account is signed in and online), so every menu knows what stands
  and Settings' row has its count. Nothing is asked for anyone else.

## 5. A page that was taken down

The gate is in the page models, so a screen can't forget it (C-326):

| Page | Model | State | Says |
| --- | --- | --- | --- |
| Someone else's tracker | `RemoteTrackerModel` | `.takenDown(stopped:)` | "This tracker isn’t available" |
| A check-in | `ActivityPageModel` | `.takenDown(stopped:)` | "This check-in isn’t available" |
| A challenge | `ChallengePageModel` | `.takenDown(stopped:)` | "This challenge isn’t available" |
| A profile | `ProfileModel` | `blocks.down` | "This profile isn’t available" |

Under it, "It was hidden by a moderator.", or "This account was hidden by a
moderator." when the account is stopped. `Screens/Moderation/TakenDownView`
draws it, with the button that undoes it for a moderator ("Show again",
"Show this account again") and a page's own button before it (`extra`, the
web's). The page waits for the index's answer as it waits for the block
read; a failed answer is "didn't load" with Try again, never the page. A
tracker in a space is never asked about: nothing in a space reaches the
index.

**A link that carries a handle.** The index is asked by an account's DID
and a record's `at://<did>/…` address and no other way. In the web two short
addresses once reached the probe with a handle (`/challenge/<handle>/<rkey>`,
`/activity/<handle>/<rkey>`), which never matches; the app never could: every
record page, from a tap, a deep link or a universal link, goes through
`RecordPage` → `ActorReader` → `RecordUriRule.facts(route, lookup:)`
(`App/RecordRoute.swift`), whose `uri` is nil until the handle has resolved
to a DID, and the page models are built only then, with the DID; a profile's
model is built by `ActorReader` the same way. `probeKeys`' `held` is the
backstop under it: given a handle, the gate says nothing is known and asks
nothing (`ModeratorStoreTests.aHandleHoldsThePageAndAsksNothing`,
`aLinkUnderAHandleHasNoAddressUntilItResolves`).

**The challenges you joined** are read from their makers' hosts, so no rule
of the index reaches them. Three list models ask `TakenDownList` (C-329):

| List | Model | A taken-down one |
| --- | --- | --- |
| Groups and challenges, an area's page | `ChallengeListModel` | its item's `state` is `.down` and it carries no challenge; its row reads "A challenge that isn’t shown", "It was hidden by a moderator. Open it to take it off your list." (`GroupPage.unread(gone:down:online:)`) |
| Home's rail, the check-in summary | `JoinedChallengeModel` | never the one picked |
| Friends' strip | `FriendsGroupsModel` | left out |

The challenge's taken-down page gives someone who joined it **Remove it
from your list** (`ChallengePageModel.hasPlace`, `removeTakenDown()`; the
toast "It’s off your list." with Undo, which joins again with the same
tracker; then back, to Groups where there is nowhere to go back to), beside
the moderator's "Show again" when both apply (`ChallengeView`'s
`OffYourList`, the web's). Never for a visitor.

**A stopped account's profile has no name, face or handle** for anyone but
a moderator (`ProfileModel.isNameless`, `ProfilePage.handleLine(…nameless:)`):
the head says "An account" and nothing else, never the DID. A moderator sees
whose it is, since they have to, to undo it. **An account kept off feeds**
shows "Kept off feeds" under the handle to a moderator alone
(`ProfileModel.standingLine`).

The lists drop what a moderator's own queue says is hidden before the index
is read again (`Moderator.itemsShown`, `trackersShown`): the Friends feeds
and Discover with `feed: true`, a profile's Check-ins and tiles with `feed:
false` (a limited account's own profile keeps them). A hidden check-in
leaves the feed; no card says it was hidden.

## 6. A moderator's items

`Screens/Moderation/ModeratorHandle.swift`: `@AsModerator private var
staff` is the viewer as a moderator, nil for everyone else, so nothing of
this is drawn for them. `staff.items(target, account:named:label:separated:)`
are the menu's items, after Report and Block, in every menu that has
Report:

| Menu | File | Target |
| --- | --- | --- |
| A check-in's card | `Friends/FriendCardView` | each check-in (`account: false`), then the account (`named: true`) |
| A reply | `Friends/FeedThreadView` | the reply |
| A challenge's note | `Challenge/ChallengeNotesView` | the note |
| A profile's head | `Profile/ProfileHeader` | the account, before Open on Bluesky |
| A profile's tracker tile | `Profile/ProfileTrackersTab` | the tracker (`account: false`) |
| Discover's tile | `Friends/DiscoverSection` | the tracker |
| Someone else's tracker | `Tracker/RemoteTrackerView` | the tracker; none in a space |
| A challenge | `Challenge/ChallengePageView` | someone else's public challenge |

A hide, and every undo, is one press with Undo in its toast. Keep off feeds
and Stop showing ask first: `router.overlays.openModerate(target, choice)`
opens `ModerateSheet`, an app overlay (C-327), whose words are
`confirmWords`. Never for your own things, and a moderator can't be acted
on (the server answers `protected`: "A moderator can’t be moderated here.").

## 7. The Moderation page

`Screens/Settings/ModerationView.swift`, at `/settings/moderation`
(`AppRoute.moderation`, `Paths.moderationPath`), from a **Moderation** row
in Settings drawn only for a moderator, after Blocked accounts
(`SettingsRows.RowID.moderation`, C-328): its value is "4 reports" or "No
reports" once the queue is read, nothing before.

- **Reports** ("Reports 4": how many reports wait, the figure the row
  says, not how many rows they make). Open reports grouped by what they are
  about. A row opens the group's sheet: who reported what and when, the
  record's few words, the choices for the record and for its account, Open
  it, and Dismiss 3 reports. The record's own Hide is offered only where
  `Moderator.canHide`: a report about a record in a space (or about an
  address that names no record, or another app's record) still groups,
  still offers Dismiss and the account's two levels, and its text link is
  "Open their profile", to the account. A report about feedback says under
  the choices where it is hidden (`feedbackElsewhere`); the feedback board
  isn't in this app (00's I-161), so its link is the profile's too.
- **Hidden**. Accounts, then Hidden for everyone, each with its undo.
- **Log**. What moderators did, newest first.

States: "Loading the reports"; "The reports didn’t load" with Try again
(offline, "They load when you’re back online." and no button); "Moderation
isn’t set up yet" where the server has nowhere to keep it; a later read that
failed keeps what was held and says it isn't fresh; "This page is for
moderators" for anyone who reaches the address another way. The page's foot
says who sees it and that nobody is told.

## 8. Preview

A Debug build takes the harness's flags: `-moderator` (the sample account is
a moderator, with sample reports) and `-moderated <marks>` (what a moderator
did before the page opened: `stop:Jonas`, `limit:Sam`,
`hide:detail:Mira/Run`, `hide:activity:Mira`, `hide:challenge:<Name>`, comma
separated; alone, the viewer is anyone else). Either brings `-social`.
`Store/Preview/PreviewModeration.swift` is the fake: sql/038's read rules
over the sample index, the probe, the views and `/moderation/review`, as
the harness's `scripts/preview/moderation.mjs` has them:

- **sixteen tables** under the rule (`columns`, the harness's
  `MODERATED_COLUMNS`): a row isn't served when it is a stopped account's,
  a hidden record, points at a hidden record, or when one of its record
  columns other than its own `uri` names a record OF a stopped account (a
  reply under their check-in, a like on it, a place in their challenge, a
  notification about it);
- **a hidden tracker's check-ins are hidden with it**: the probe answers
  hidden for the check-in's own address;
- **the leaderboard is closed** (`closed`, the harness's
  `MODERATED_CLOSED`): with the fake on, a read of
  `trackerapp_challenge_leaderboard` is refused (401, `42501`), and the
  board comes through `trackerapp_challenge_standings`, less a stopped
  account's challenge and the place of anyone counting with a hidden
  tracker;
- `trackerapp_referrals` reads through the referral table's rule (a stopped
  account has no count);
- **a limit never lowers a stop**: asked where a stop stands, it does
  nothing and answers the stop with `already: true`.

`PreviewModerationTests` holds it to those rules.

## 9. To look at on a Mac

Nothing here has been built or seen. In order:

1. The app builds: three `switch model.state` sites handle `.takenDown`
   (`RemoteTrackerView`, `ActivityView`, `ChallengeView`), and the new files
   need no project change (the app's folders are synchronized, `project.yml`).
2. `-fixture default -moderator`: the Moderation row in Settings with its
   count; the page's three views, a group's sheet, Dismiss, an undo; the
   items in each menu of §6; the confirm sheet; the toast and its Undo, and
   the toast with no Undo for what had been done already.
3. `-fixture default -moderated stop:Jonas,hide:detail:Mira/Run`: a stopped
   profile with no name or face, a hidden tracker's page, the feeds without
   them. With `-moderator` too: the same pages with their undo, and "Kept
   off feeds" on a limited profile.
4. `-moderated hide:challenge:<Name>` for a challenge the sample account
   joined: its row on Groups ("A challenge that isn’t shown"), Home's rail
   and Friends' strip without it, and its page's Remove it from your list
   (`TakenDownView` is generic over its `extra` now: the call sites that
   pass none use the `EmptyView` initialiser).
5. Both themes, a phone and an iPad, the largest text, VoiceOver's order in
   the group's sheet.

## 10. Not built

As the web: telling the person, an appeal, a push or a badge when a report
arrives, moderation inside a space or an Atmosphere Group (its host's).
