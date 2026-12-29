# 27 · Your Bluesky follows and blocks, counted here

The web's D-36 (`docs/design/decisions.md`, built there as P13.1 and P13.2),
carried on 2026-12-28 at the owner's asking. An account can count whom it
follows and blocks on Bluesky here, read live from its own repo: nothing is
copied, no Bluesky record is ever written, and undoing one here is an exception
in the account's preferences. It is one setting for every device and for the
web, so what is turned on in one shows in the other.

This file has all of it, and is binding over 01, 02, 03, 06, 11 and 13 where they
differ (their update logs point here). The web's files are the source: a change
there comes here first. Its ruling is 00 C-284. Code names are those of `ios/`;
words in `code` are exact.

## 1. The rules (`Util/Social/BskyGraph.swift`; `src/utils/bskyGraph.js`)

- The setting is `bskyGraph` on `app.ethogram.preferences`: `{ follows, blocks,
  unfollowed?, unblocked? }`, the last two lists of DIDs, newest first, at most
  2,000 each, never written empty. Absent means never asked (`Settings.asked`).
  `PreferencesValue.bskyGraph` is its lens.
- `follows` = your follows here ∪ (Bluesky's − `unfollowed`) − `blocks`;
  `blocks` = your blocks here ∪ (Bluesky's − `unblocked`). A block wins.
- `People` answers two kinds of question. `follows` and `blocks` are those known
  to use the app, your own records' first: a count, a list, a feed. `allFollows`
  and `allBlocks` are anyone: a button on one person's page. Until the AppView
  has said who is here, nobody from Bluesky is said to be.
- An exception is kept only for someone Bluesky's list names while that list
  counts, and goes once Bluesky's no longer does (`pruned`); a list that wasn't
  read keeps its own.
- `state(_:own:settings:held:isRead:failed:online:fresh:)` says how far a list
  is whole: your own records', then Bluesky's when it counts. What this device
  kept from another day is enough, except with `fresh`, where a block made on
  Bluesky since would be missed (whatever hides someone asks with `fresh`).

**Three things read your own records alone**, the store's `follows` and
`blocks`: XP (`LevelingModel`), the account's file (`ExportData`) and Delete
account. Everything else reads the store's `graph`, `isFollowing`, `isBlocked`
and `ownGraph(_:fresh:)`.

## 2. The reads (`Services/BskyGraphService.swift`)

- `readList(did, kind)`: `app.bsky.graph.follow` or `…block` off the account's
  own host, 100 a page, at most 100 pages, no sign-in needed. Any page that
  doesn't come back throws: part of a list is no list.
- `accountsHere(dids)`: `trackerapp_accounts_here` (sql/032) by POST, 1,000 a
  question (`AppViewClient.rpc`). nil when the AppView can't say, which also
  means "don't offer it": it can't without sql/032, nor until the consumer that
  indexes other people's Bluesky blocks runs. An empty question asks only that.
- `StoreServices` has both, as `readBskyList(did:kind:)` and `accountsHere(_:)`.

**`FeedService`** reads who follows and blocks whom from the views
`trackerapp_follow_edges` and `trackerapp_block_edges`, and from this app's own
two tables where the AppView has no such view (`PGRST205`, `42P01`, or a count
asked for by HEAD that answers neither count nor error), remembered for as long
as the app runs. The two sides of a block are read apart, 1,000 rows a page and
at most 10 pages, so a long list of yours never crowds out who blocked you.
An address names at most 150 accounts: a feed that leaves out more drops the
rest as they come and reads on, up to 8 rounds, so a page is short only at the
end; Following is read 150 people at a time and merged.

## 3. The store (`Store/TrackerStore+BskyGraph.swift`)

- `graph`, `graphSettings` (worked out whenever `follows`, `blocks`,
  `preferences` or `bsky` change), `bsky` (the lists as last read), `bskyAt`,
  `bskyFailed`, `isGraphOffered`.
- `syncBskyGraph(force:)` reads the lists that count, after a load and never in
  its way; again at a load 30 minutes on. A read that fails keeps what was held
  and sets `bskyFailed`; an AppView that can't say keeps who was here. One that
  comes back after the account changed is dropped.
- The lists are on the device under `tracker-bsky-graph-<did>`, not in the
  snapshot, which is written whole at every change. A sign-out that forgets the
  account, Forget on another one and Delete account remove them.
- `findBskyGraph()` reads both lists for the two screens that ask, asking the
  AppView first, and keeps the answer five minutes. `askGraphOffered()` is only
  the last question: may Settings show its row.
- `setBskyGraph(follows:blocks:read:)` writes the setting through the outbox and
  takes the lists the screen just read, so it counts at once.
- `followUser`, `unfollowUser`, `blockUser` and `unblockUser` go through the
  exceptions: undoing one that Bluesky has writes an exception, and a delete
  only when there is a record of this app's too; doing it again takes the
  exception back.
- `blueskyHas(_:_:)` is asked **before** undoing, for the toast.
  `unfollowHere(_:who:)` is Following's press: it says so, then unfollows.

## 4. The screens

`BskyGraphModel` (`Store/Social/`) is both screens' model, one for each time
they are up; `BskyGraphChoices` (`Screens/Shared/`) draws the switches: a
`CheckboxList` with `Follow who you follow there` and `Block who you block
there`, each with its count (`212 accounts, 14 here so far`, `none here so far`;
nothing before the list is read). A list with nobody in it has no switch unless
it is on. Under them, with either on, `A change on Bluesky shows here too. A
change here stays here.`, and with follows on ` People you follow who are here
are told, as with any follow.`

### 4.1 First run's profile step (11 §9.2)

Read from the first step on, once the store is ready. After the profile's parts
and before the invite: `Checking who you follow and block on Bluesky` while it
is read (not beside `Checking for your Bluesky profile`), then the heading `Your
Bluesky follows and blocks` over the switches. Both start on for a list with
someone in it, or as the account already has them. A failure, nobody, or an
AppView that can't count them shows nothing. It never adds the step by itself:
an account with a profile of its own and no invite goes past it. Finish writes
the choice after the profile and before the trackers, only when the step showed
the switches and they change something; Skip writes nothing.

### 4.2 Settings (13 §11.2, §12)

`Bluesky follows and blocks`, on the Settings page only, never on You, after
Blocked accounts: `On`, `Follows`, `Blocks` or `Off`. The row is there once the
AppView has said it can count them, or while one is on
(`SettingsRowsViewModel.askGraph`, asked as the page opens and when the device
is back online). Its sheet (`BskyGraphSheet`) applies each switch at once and
says `Couldn’t change that. Try again.` when it couldn't. While it reads with
nothing on, two skeleton rows; with nobody there, `You don’t follow or block
anyone on Bluesky.`; when it can't read, `Couldn’t check who you follow and
block on Bluesky.` with Try again, or `You’re offline. Your Bluesky follows and
blocks load when you’re back online.`, under a switch that is on, which can
still be turned off. `Your settings are public, and they list anyone you
unfollow or unblock only here.` closes it once there is something to set.

### 4.3 Blocked accounts (13 §17)

The list is `graph.blocks`. Under it, when Bluesky's blocks name more people
than are here, `12 accounts you block on Bluesky aren’t here so far.`; with
nobody listed the title is `No one here is blocked` over `None of the 12
accounts you block on Bluesky are here so far.` (`blockedElsewhere`).

### 4.4 Undoing one that Bluesky still has

`Unfollowed Mira here. You still follow them on Bluesky.` from the Follow button
and its swipe; `Unblocked Mira here. You still block them on Bluesky.` in place
of `Unblocked Mira.` on their profile and in Blocked accounts, with Undo as
before, and by itself on a check-in's page and someone else's tracker, which
have no toast of their own (`BlocksModel.unblock(_:who:)`).

"You follow them on Bluesky" on Friends isn't shown while Bluesky's follows
count: they are in Following.

### 4.5 In groups, private or of the Atmosphere (13 §6)

A block counts there as this app's own does, and no further:

- Find a group leaves out a group whose account you block, and adding people or
  inviting them leaves out anyone either side of a block. Both follow the setting
  while they are open.
- Notes on a group's challenge lose the notes of whom you block at once, and have
  them again once you don't (at the next read, when they were read while you did).
- A group's members, who asks to join it, who asks you in, its standings, its rows
  in Notifications and Friends' strip show everyone, as on the web.

Whom you follow on Bluesky changes nothing in a group.

## 5. The previews and the suites

`-fixture bluesky -social` is the account that counts both; `-fixture
first-run,bluesky -social` has the profile step offer them; `-sheet
setting:bskyGraph` opens the sheet. The preview's AppView has the two views, the
function and the settings (`PreviewAppView.accountsHere`), held to the web's by
the world digests (`PreviewWorldTests`).

TrackerKit: `BskyGraphTests` (the rules and the words, the cases of the web's
`check-bsky-graph.mjs`), `BskyGraphServiceTests` and `FeedEdgesTests`,
`BskyGraphStoreTests`, `BskyGraphModelTests`, `SettingsRowsTests`,
`RemoteTrackerModelTests`, and §4.5's `BskyBlocksInGroupsTests`. The app:
`SettingsTests.yourBlueskyFollowsAndBlocks`,
`FirstRunViewModelTests.blueskyFollowsAndBlocks`, and in the simulator
`BskyGraphUITests` (each switch, Unfollow, Unblock and Undo, offline, first run,
and the system's audit in both themes at the usual and the largest text).

## 6. As built (2026-12-28)

- One fault found in the web while carrying it, mended there: Try again in the
  settings sheet did nothing when the AppView couldn't say.
- Written in a cloud session with no Mac, then built and run in Xcode the same day.
  Two names stopped the build, one in `BlockedAccountsView` and one in a test. The
  screens needed nothing mended after that. `BskyGraphUITests` was written then, and
  your follower count puts both block lists together once now, not once for each
  follower. §5's suites pass on an
  iPhone 17 and an iPad Air 11, and §4's screens were looked at beside the web's on
  both, in both themes and at the largest text. No real account has used it, and no
  real VoiceOver has been heard on it.
- Opened where Bluesky's blocks were never read and can't be now, Blocked accounts
  lists this app's own and doesn't say that some are missing, as on the web
  (`../web-faults.md`, AS).
- Nothing offers it until sql/032 and the consumer that knows it are deployed
  (`docs/SETUP.md` §1). Until then the app reads the two tables, as before.
- Mutes and moderation lists aren't read, as on the web.
