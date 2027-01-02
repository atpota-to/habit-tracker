# The iOS app (SwiftUI, iOS 27)

A complete native port of the web app (Concept D) to iPhone and iPad, plus
five things only the native app has:

- **Apple Health**, synced both ways with trackers (20-healthkit.md), behind
  a clear opt-in flow: figures stay on the device unless you copy a
  tracker's figures into your account, and sensitive types never leave it
  (25-health-opt-in.md). You choose how far back a tracker is filled in, and
  tick the past workouts to bring in (26-health-history.md).
- **App Intents**: Shortcuts, Siri phrases, Spotlight, three Control Center
  controls, home-screen widgets and a Live Activity for the running timer
  (21-appintents-siri.md).
- **Apple Intelligence** through the on-device Foundation Models framework,
  always as suggestions you confirm (22-foundation-models.md): shaping a typed
  idea into a tracker, suggesting a check-in question, logging in your own words,
  and Your week on You.
- **Check-in reminders** as local notifications, so check-in times never
  leave the device (decision A5).
- **Supporting the app** with an App Store subscription through StoreKit
  (24-supporters-storekit.md). The web keeps Stripe and Patreon.

**What came on 1 January 2027 has never been built on a Mac**: see [Next
session](#next-session-start-here). Everything under this was true before it.

**Status (2026-12-30): the app is built.** Every item of the
[build plan](#build-plan) is done but the parts only the owner can do: the
https sign-in callback on a real host (S0.6, I-61, I-100), universal links
(I-7) and App Store Connect with its sandbox and TestFlight (F7.4). What
that leaves, in order, is in [Yours to do](#yours-to-do-in-order).

- **What there is.** `ios/`: the package (TrackerKit, TrackerIntents,
  TrackerIntelligence), the app, the widgets with three controls and the
  Live Activity, and their tests, built between 21 and 26 December 2026 on a
  Mac with Xcode 27.2, over the package's first half, built on Linux on 17
  and 18 December. Private spaces in their new form and Atmosphere Groups were
  built on 27 and 28 December. Two changes written that week in cloud sessions
  with no Mac, your Bluesky follows and blocks and emoji and any colour, were
  built with Xcode for the first time on 28 December.
- **Tests.** The last whole run, on 30 December 2026, over `349a8a6d` with D-38 and
  that day's fixes on top. The package: 6,063 tests in 499 suites, all passing on
  macOS. `TrackerTests`: 1,029 in 117, none failed: 1,026 passed on an
  iPhone 17 and 1,020 on an iPad Air 11, and the rest were skipped (3 need the real
  language model, and 6 more are for a phone). `TrackerUITests`: 349, in 38
  classes, none failed: 341 passed on each, and 8 are for the other and were skipped.
  The Friends feed's last fixes came after that run of `TrackerUITests`: `FriendsUITests`
  (9, one of them for a phone) passed again over them on both, as did the
  package's tests and `TrackerTests`.
  Someone else's tracker's tile came on 31 December, from the web's `e49254e4`,
  and the same day a Discover tile was cut to its kind and given a sheet. None
  was followed by a whole run: after the last `TrackerTests` (1,032 in 117)
  passed, and of `TrackerUITests` the five classes that draw the tile and the
  gallery's tiles audit, on both (the session log has which).
  The board first, the boot screen's sidebar and two widgets came that day too:
  the package (6,076 in 500) and `TrackerTests` (1,036 in 117, on both) ran
  whole over them, and fifteen classes of `TrackerUITests` (the session log has
  which, and on what). That evening `main` was merged in twice and the branch
  into `main`: after it the package (6,158 in 505) and `TrackerTests` (1,037 in
  117 on both over the first merge, 1,037 in 117 on the iPhone over the second) ran
  whole, with six classes of `TrackerUITests` on the iPhone and four on the iPad
  (the session log's last entry).
  The app compiles without a warning. The tests don't: the ones in
  `SheetDetentsTests` and `SheetRoomTests` that are for one device ask
  `UIDevice` in their `.enabled(if:)`, and the compiler says so.
- **The release build**, 1.0 (1), made from the same code on 30 December with the
  real addresses, unsigned, passes `ios/Tools/check-release.mjs` (36.4 MB, and the
  widgets 19.4 MB; no warnings, and none of Debug's types, fixtures or paths).
  Nothing has been signed or uploaded.
- **Since that run**, on 31 December, in cloud sessions with no Mac: the tagline and the cards' last
  sentence, the free limits (web D-43, C-304), `FeedWords.detailText` removed with the web's
  `feedDetailText`, which nothing called, and a challenge's rule for a window inside one month
  where the month is written first (web-faults AX). The package builds on Linux with them and
  its tests pass, but for the six checks the log's last entries name; the app has
  not been compiled with any of it.
- **The plus in the tab bar (web D-76, C-335; `port/11` §2.20), on 2 January 2027, in a cloud
  session with no Mac**: between Trackers and Friends, a disc that opens one sheet to log a
  tracker or start something. Its core is built and tested on Linux; **its screens were only
  parsed, never built, run or seen**.
- **A group or a circle (web D-84, C-336), on 2 January 2027, in a cloud session with no
  Mac**: a private group is called a circle on every screen that names one. Its core is built
  and tested on Linux; **its screens were only parsed, never built, run or seen**.
- **Moderators' controls (web D-66, `port/28`, C-325 to C-329), on 1 January 2027, in a cloud
  session with no Mac**: an account the server names can hide a record for everyone, keep an
  account off feeds or stop showing it, from the menus that carry Report and from a Moderation
  page in Settings, and nobody is told. Carried twice that day: as first written, then again
  after a review changed the web and `sql/038`. **Only TrackerKit was built and tested, on Linux. The
  app's Swift was only parsed, never built, run or seen**: the first Mac session builds it and
  looks at it (28 §9). On the server it is on since 2027-01-02 (`docs/SETUP.md` §9b), so a
  moderator signed in to this app is drawn all of it.
- **It follows the web at `349a8a6d`** (`main` on 30 December 2026): with
  what came after `d56a583` (#179), the commit most specs name, so the fixes of 25
  and 26 December, new trackers starting Public (web D-35, C-282), your Bluesky
  follows and blocks (D-36, C-284, `port/27`), a tracker's emoji and any colour
  (D-37, C-285 to C-289), private spaces in their new form (C-290, below),
  Atmosphere Groups (D-34, C-291 to C-302, 13 §6.10) and a tracker's old check-ins
  leaving the feeds with it (D-38, 13 §2). What a sign-in asks for
  (D-33) is the backend's to decide. Where the app means to differ, 00 §7 or §8
  says so.
- **Seen only in simulators**: an iPhone 17 (upright and on its side) and an
  iPad Air 11 (upright, and in windows of every width), iOS 27.2, against the
  web's harness and the artboards; the largest iPhone only as a window of its
  size. Apple Health was tried with samples put in there. **Never on a
  device**: see [what a device must show](#what-a-device-must-show). Nobody
  has signed in to a real account with it, and nothing has been bought. Private
  spaces and Atmosphere Groups have met no host but the tests' and the previews'.
- **Delete account** was built on 25 and 26 December in both apps and on the
  server ([account-deletion.md](../design/account-deletion.md)). It is on in the
  web app since 27 December, and the consumer's part is live since 29 December.
  It has met no real host, payment or device: steps 6 to 8 of the owner's list.
- The web's own faults found on the way were mended in both apps on 25 and 26
  December, in three rounds; [web-faults.md](web-faults.md) says what is still
  open, and why, and what was mended. What App Review needs is in
  [app-review.md](app-review.md).

## Next session: start here

**First, on a Mac: build what was written on Linux on 1 January 2027** (PR #223;
the session log's last entry has each part, and 00 §7 C-311 to C-317 the rulings).
TrackerKit builds there and its tests pass; every screen, widget and intent file was
only parsed, so expect the compiler to have something to say. Then run
`TrackerTests` and `TrackerUITests`, and look at, in light and dark, on a phone and
an iPad:

1. The splash on a first launch (slow the network), and it giving way to the landing.
2. The landing under its board, next to the web's.
3. The terms step (`-terms due -email kept`), each policy page opened under it, and
   Settings' two email rows.
4. First run with other apps (`-fixture first-run,other-apps`) and with `-spaces`: the
   suggested rows, a pick kept in a private space, the last step's sentences.
5. New tracker, From another app: a suggestion pressed, then another.
6. A toast swiped away on a phone and an iPad, one pressed, one over a sheet.
7. Log in your own words, and Your week, **with the real model**: no model has
   answered either. Read what it writes before a release.
8. Shortcuts: Log a Form, with a form that has a private column.
9. Trackers, grouped by area until you choose (web D-53, C-320; the same day,
   another Linux session): a new scene's list and board by area, Group by with
   Area first, By check-in kept by the scene, and `/trackers?group=checkin`
   opened as a link. `TrackersTests`, `TrackerPageTests` and `ShellTests` were
   changed blind: the ones written against the check-in grouping now open
   `?group=checkin`, and `testAreas` a plain `/trackers`. By check-in, in an
   account whose check-ins ask no live tracker (no fixture is one: the
   exporter leaves the harness's `only:<names>` out), the list and the board
   have no `Not in a check-in` heading (C-323): only the core changed for it.
10. A launch signed in, twice (the first after this update still waits for the server):
   the app is up at once, on a slow network too, and the trackers are read behind it.
   In airplane mode it says it is offline only once it has asked. With the session ended
   meanwhile, the page stays, with the sign-in toast.
11. On a device, with a tracker reading Apple Health that isn't copied: the app ended by
   the phone, not swiped away, then a walk or a workout saved, and the app left closed.
   The tracker has it at the next opening, in airplane mode too. The account is read when
   the app comes into view, once.

**Then a group or a circle** (web D-84, C-336), words changed on Linux on 2 January 2027 and
only parsed. Build it, run `TrackerTests`, then `GroupsUITests`, `AtGroupsUITests`,
`ChallengeUITests`, `FriendsUITests`, `RemoteTrackerTests` and `DeleteAccountUITests`, and
look at New group (`-groups`, and with `-spaces` alone: `What are you making?` and no such
question), Groups and challenges with both sections, the last step of Start something
together, and a challenge in each kind on its page, on Friends and on Home.

**Then the plus in the tab bar** (web D-76, C-335; `port/11` §2.20), written on Linux on
2 January 2027 and only parsed. Build it, run `WindowSizeTests`, `AppRouterTests` and
`OverlayTests`, then `AddSheetUITests`, `HomeUITests` and `PhoneSideUITests`, and look at:

1. The disc in the system's glass bar, in light and dark, upright and on its side, with
   Increase Contrast and at the largest text size: its size (36 pt was worked out, never
   seen), that it is centred with no word under it, and that the bar tints it like a place
   that isn't the one you're in.
2. A press on it: the sheet comes up and the lit place doesn't move, on a page further in
   and on one that asks before it is left (a check-in's setup).
3. The sheet (`-sheet add`): eight tiles, one, none; the corner marks; a glass of water
   logged by the press, its toast and Undo; Invite friends' share sheet over it.
4. The five items while the app loads, and nothing moving when it lands.

**The first TestFlight build waits on the owner**: 12, the record alone of
13, then 15 [below](#yours-to-do-in-order). That is the app's ids with their
Apple team, the record in App Store Connect and the upload. 11, the backend's
setting for sign-in, is live since 31 December 2026. On 1 January 2027 a Debug
build with the real addresses went as far as a sign-in can without an account's
password, on an iPhone simulator: the handle's suggestions, "Is this you?" with
Bluesky's own face and name, and then iOS's sheet, "“Ethogram” Wants to Use
“bsky.social” to Sign In", which comes only once the backend has taken
`app.ethogram://oauth/callback` and answered with the host's address. Cancelled
there, the page said "Sign-in was cancelled. Try again when you’re ready."
**Nobody has yet typed a password on the host's page and come back into the
app**: that is the first thing to do in the TestFlight build, or before it on a
simulator.

**A moderator's controls were written on 1 January 2027, on Linux (web D-66,
`port/28-moderation.md`), and the app has not been compiled since.** The
package builds and its tests pass there; every app file touched or added
was parsed (`swiftc -frontend -parse`), which proves only that it is Swift.
So the first thing a Mac session does is build the app and mend what the
compiler says: the files most likely to need it are the new ones
(`Screens/Moderation/`, `Screens/Settings/ModerationView.swift`) and the
eight menus that gained a moderator's items. Three `switch`es over a page's
state had to learn `.takenDown` (`RemoteTrackerView`, `ActivityView`,
`ChallengeView`), and two tests over `AppRoute` its new case. Since the
review the same day, `TakenDownView` is generic over a button of the page's
own (its four call sites, one with `OffYourList`), and `ChallengeListItem`'s
state has `.down`, which no `switch` in the app names today (the rows ask
`== .missing`, `== .loading`, `== .down`). Then run both
test targets and look at 28 §9's screens with `-moderator` and `-moderated`.
It is on since 2027-01-02, with two moderators named (`docs/SETUP.md` §9b),
so a moderator signed in sees it in any build made from now on.

**The app's mark changed on 31 December 2026 (D-42)**, the web's and this
app's at once: the icon, and the mark beside the name, are a tilted sheet on
two sheets of paper where the white dot was (10 §3.6). The images and the
Swift that draws them were written on Linux. They were first built on a Mac
the same day, when `claude/discover-tiles` was merged with `main`, and looked
at on an iPad simulator in light: the mark in the sidebar and in the
landing's bar, and the icon in the Dock, each as drawn. The rest was looked
at on 1 January 2027, on an iPhone simulator: the icon on the home screen in
light and in dark, and in dark the landing, the sign-in, first run and a
public page's bar, each as drawn.

The app took its name, Ethogram, on 27 December 2026, and Apple's identities
followed the same day (D-14): nothing says
`to.atpota.tracker` any more but the history. The bundle ids, the App Group,
the URL scheme, the App Store product ids, the background task, widget and
control ids, the Keychain service, the log subsystem and the Health sync prefix
are `app.ethogram…`; the Handoff types are `app.ethogram.activity.viewTracker`
and `.checkin`, and the Health metadata keys `app.ethogram.health.tracker` and
`.entry`, so that neither is ever a record's name. **They begin as the lexicons
do, so never find and replace `app.ethogram` blindly.** Delete an app built before
this from a simulator or a phone: it is another app to iOS now, with its own
container, and what it wrote to Apple Health is not recognised as this one's.

**Private spaces changed on the web on 2026-12-27, and this app speaks the new
form too (C-290).** Its addresses are
`at:space/{authority}/{type}/{skey}[/…]`, and so is every value worked out from
one (a space tracker's day key among them). Spaces are made and changed through
`com.atproto.space.*` with a policy, their members through
`com.atproto.memberspace.*`, and every listing names its type (03 §2.8.2, 02
§2.23). **None of it has met a real host**: the tests' and the previews' hosts
answer as `scripts/preview/shoot.mjs`'s does. Spaces are on in production since
that day, and so they are here, for an account that signed in since and whose host
serves them. The gate that kept them off in this app until then (C-283) is gone,
and its words with it. Groups that are accounts of their own came with them
(`/groups/*`, `docs/GROUPS.md`; here 13 §6.10).

What to do:

1. If the owner has answered something, build from the answer: 00 §8 says for
   each question what the app does now and what the other choices change.
   The owner's list is [below](#yours-to-do-in-order).
2. If the web has moved on, run `git diff 349a8a6d origin/main -- src lexicons
   backend scripts` (with the commit the specs name, 00's Web baseline). Carry each
   change into its spec first, then the Swift, then rerun the exporters
   (`ios/Tools/README.md`): a fixture that changes says which suites to read.
   S0.9 and S0.10 are how it was done before. All before that commit is here.
3. Read `port/00-conventions.md` §0 to §3 and §5 to §7 before changing
   anything. It is **binding**: where any other spec disagrees, it wins. It
   holds the layout, the targets, the core types, the renames (§5), the
   concurrency rules (§6) and 338 rulings (§7, C-1 to C-339, 337 free). §4 says where
   every file is; §8 has the owner's questions. A new ruling takes the next
   free number, C-337, and a new question I-192.
4. Each spec ends with an "as built" log (2026-12-25): what the build found
   wrong in it, corrected in place, and where its code blocks and the files
   differ. Where a code block and a file disagree, read the file.
5. Build, test and look at it as [below](#how-to-build-test-and-shoot-it),
   and keep to [How each item is built](#how-each-item-is-built).

**Bluesky follows and blocks (D-36) are offered since 2026-12-29**, when the
consumer that knows `sql/032` went live (4 below). To look at them with the
sample account:
`-fixture first-run,bluesky -social` (the profile step), `-fixture bluesky
-social -route /settings -sheet setting:bskyGraph`, and `-fixture bluesky -social
-route /settings/blocked`. `-fixture colours` has seven trackers in colours of
their own (D-37).

**Known and left**, none of them a wrong figure:

- The first opening of most pages takes 0.3 to 0.6 s of the main thread in a
  simulator with 300 trackers and 20,000 entries, a tracker's settings 0.7 to
  1.1 s. Nearly all of it is SwiftUI making the page, and it is much the same
  with 10 trackers. No device has been timed.
- One sight with no way found to repeat it: the accessibility audit waiting
  on the Accounts sheet, once, on an iPad. (Another, the system's tab bar over
  an iPad page, was a flash at most launches; it is put away before the first
  frame now, and 30 filmed launches show none.)
- In a sheet, SwiftUI's own way of handing VoiceOver on does nothing (iOS 27.2's
  simulator; a bare sheet of one text and one button shows it). The sheets that run
  an Atmosphere Group go through UIKit since (10 §9.7, `takesVoiceOver(_:)`); the
  app's others still ask SwiftUI, so after a press that takes its own button away,
  or a turn to another page (the log sheet, a book's, a film's, Apple Health's),
  VoiceOver goes to what is nearest, or to the grabber, where it also starts when
  a sheet opens on a phone. When one closes it goes to the page's first control,
  not back to what opened it (heard for Who can join, saved and cancelled). Nobody
  has heard any of this on a device.
- The Live Activity draws a stopwatch in the tracker's colour, and Shortcuts'
  pickers keep the system's symbols, where the rest of the app draws the tracker's
  emoji: a picture there is a symbol or image data, and an emoji wasn't tried.
- Not settled: whether Full Keyboard Access reaches Any colour's circle, after the
  six swatches. Its name is "Any colour, #C2267A chosen"; nobody has heard it.
- A half-typed sheet is lost when iOS ends the app while it is away (I-120);
  the page under it comes back.
- After a tracker's range is narrowed and widened again, the box offers to copy
  days that are copied already; ticking it ends at once and doubles nothing.
- Take a photo, once camera access was refused, opens a camera with a black
  picture and says nothing (read in the code and in Apple's header, not seen:
  a simulator has no camera). Choose photos goes on working. To mend it, ask
  before the camera is shown, and take `AVCaptureDevice` off `check-release.mjs`'s
  list in the same change.
- This app doesn't have the web's motion of 2026-12-29 where a view, a figure or
  a check-in's card changes in place (00, "From the web's polish").
- At the largest text size a pace can break before its unit ("5:08 /", "km"),
  in the list of past workouts and in the import's.

**Left for later** (I-17): chart readings, alt text, note starters, journal tags
and Log in your own words as an intent are specified in 22 and not built.

## Yours to do, in order

Everything only the owner can do. The build takes no key, address, team or
name from the repository, so none of it needs a change to the code but where
it says so.

**Delete account: 1 to 5 are done, 6 to 8 are left.** It is built in both apps
and on the server ([account-deletion.md](../design/account-deletion.md)), and
since 2026-12-27 it is on in the web app. It comes first because App Review
looks for it (5.1.1(v)); a TestFlight build for your own team doesn't wait for
it.

1. **Ask the live database five things.** ✅ Done on 2026-12-27; the answers are
   in [SETUP.md](../SETUP.md) §1. Supabase → the project → SQL Editor →
   New query. Run each by itself; each only reads.

   ```sql
   -- 1. a table an unmerged branch left there, which nothing in this repository uses
   select table_name, column_name, data_type from information_schema.columns
    where table_schema = 'trackerapp' and table_name = 'trackerapp_inactive_accounts';
   -- 2. every function there: look for one that names that table
   select p.proname, pg_get_functiondef(p.oid) from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'trackerapp';
   -- 3. what runs on a schedule: does a job call that function?
   select jobname, schedule, command from cron.job;
   -- 4. tables the server may not clear: should list nothing
   select tablename, missing from pg_tables, unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE']) as missing
    where schemaname = 'trackerapp'
      and not has_table_privilege('service_role', format('%I.%I', schemaname, tablename), missing);
   -- 5. supporters from before 027 whose subscription isn't known (step 8, Stripe)
   select count(*) from trackerapp.trackerapp_supporter_entitlements
    where provider = 'stripe' and external_id like 'legacy:%';
   ```

   The table is there, empty, and stays with its purge function: an unmerged
   branch uses both (SETUP.md §1). Don't drop them.
2. **Run `sql/028_account_deletion.sql`**, the whole file, in the same editor.
   ✅ Done on 2026-12-27.
   What runs now goes on as before with it: it adds, and the one function it
   replaces (`trackerapp_apply_entitlement`, which the Stripe webhook and the
   App Store check call) takes and answers the same. If `sql/027` is ever run
   again, run `028`, then `031`, then `032`, after it, always.
3. **The backend** (the Vercel project whose Root Directory is `backend/`).
   ✅ Released on 2026-12-27 (#183). Its 120 seconds were read in
   `backend/vercel.json`, not looked at in Vercel: do that before 6.
   Open the deployment there and look at how long `api/account/delete` may run:
   it must be 120 seconds, not 30. At 30, the last part of the server's work,
   which begins after 32 seconds, would never run. No new settings;
   `CRON_SECRET` and the call of `/push/send` every five minutes must go on,
   since they cancel what Stripe refused the first time.
4. **`sql/032_bluesky_graph.sql`, then the consumer.** ✅ Done: 032 on
   2026-12-28, the consumer and its backfill on 2026-12-29 (SETUP.md §6). A push
   to `main` that touches it now deploys it (`jetstream-consumer/README.md`,
   "Deploy"); don't copy files to the server by hand, or the next deploy stops
   at them. After any new Supabase key, restart it: until then it waits, and
   loses nothing.
5. **The privacy policy's lines about deleting.** ✅ Written on 2026-12-29 and
   live: <https://ethogram.app/privacy> opened signed out on 30 December, "Effective
   December 29, 2026". What the app and the server do was in
   `src/constants/legal.js` already; now what only the consumer does is too: a
   silent host, a whole account that is gone, paused or taken down, the 90
   days, and old sign-in steps gone within a day (`check-you` takes all of them
   or none). The iOS app's own lines (I-48, I-74: what it
   keeps and where, and what Apple Health's figures do) are in the same file since
   27 December, and live with it. That had to come before a build goes to App
   Review or to testers outside your team, since the app opens the live page
   ([app-review.md](app-review.md#lines-the-privacy-policy-needs)).
6. **Try it whole, with accounts made for it.** None of this has met a real
   host, Stripe or Apple.
   - A throwaway account with some records, a photo, a private space, a group
     with a second account in it, a reminder, and signed in on a second
     device. Both accounts need a host that serves private spaces, and the group
     can be made in this app. First look at it as the second account: its page
     must list who is in it. Then Settings → Delete account → Delete my data,
     whose page must name the group. It must end at "Your data is deleted", the
     second device must be cleared, and the group must be gone from the second
     account.
   - Another one deactivated at its host, then a third deleted there: follow
     each with `ssh root@HOST 'journalctl -u tracker-jetstream -f'`.
   - Stripe, in its test mode: a plan cancelled by a deletion; a Checkout page
     opened before a deletion and paid after it; a renewal of an account the
     network says is gone. First set it up with test keys
     ([SUPPORTERS.md](../SUPPORTERS.md), "Setup"): `STRIPE_SECRET_KEY`,
     `STRIPE_WEBHOOK_SECRET`, `STRIPE_PRICE_MONTHLY` and `STRIPE_PRICE_YEARLY`
     on the backend, a webhook at
     `https://<backend-domain>/api/stripe/webhooks` for the three
     `customer.subscription` events, then redeploy the backend. If Stripe is
     live there by then, don't put test keys over the live ones.
7. **Look at Bluesky's own page.** Open `https://bsky.social/account` and
   `https://bsky.social/account/u/<your DID>/manage` three times: signed out,
   signed in as that account, and signed in as another. If the second leads to
   Delete account all three times, give bsky.social
   `accountPath: '/account/u/<did>/manage'` in `src/config/pdsHosts.js`, and
   the same in `PDSHosts.swift`; `<did>` stays as it is written here. Until
   then both apps open the first, two presses away. Apple asks for a link
   directly to the page.
8. **Answer Delete account's defaults** (the contract's §19). Each is what the
   build does until you say otherwise:
   - a deletion that cancels Stripe support gives no refund, and says so first;
   - reports the person sent are deleted, open ones too;
   - the periods: a year (the mark that tells other devices), 90 days (an
     account paused at its host), 7 (gone without a notice), 30 (a silent
     host);
   - `ENABLE_SPACES`, once on, stays on: off, nobody's private spaces can be
     found to be deleted. It has been on in production since 27 December
     (SETUP.md);
   - records from before launch in your own accounts (`habit`, `target`,
     `average`, `logbook`) can't be deleted by the app; its done page names
     them;
   - the supporters the fifth question counted have no subscription we know, so
     a deletion can't cancel theirs: it goes at its next event, after one
     charge at most;
   - `trackerapp_supporters_016`, 016's old table, can be dropped when you no
     longer want it;
   - the company that hosts the consumer isn't named under "Services we rely
     on" in the policy;
   - a very large account needs the app open, or opened again, until it is
     done.

**The app itself: 9 to 17.** For a first TestFlight build for your own team: 11,
12, the record alone of 13, then 15. The rest of 13, and 14, can wait.

9. **The name** (D-14, I-2): done. Ethogram, in all four places that say it
   (`src/constants/app.js`, `backend/lib/config.js`, `AppInfo.swift`,
   `ios/Config/Base.xcconfig`), and Apple's identities with it: `app.ethogram`,
   which 12 registers with your team. They can't change once a build is
   uploaded.
10. **Keys and addresses**: done on your Mac on 27 December, the team of 12
    included. On another, copy `ios/Config/Local.xcconfig.example` to
    `Local.xcconfig` (git ignores it) and set the backend, Supabase and its
    anon key, the web app's address and host, and
    `TRACKER_PRIVACY_POLICY_URL` ([Mac setup](#mac-setup)). A Release build
    stops without the web address or the policy's, and `check-release.mjs` says
    so if the backend's is missing. `TRACKER_TERMS_URL` is
    Apple's standard licence until you set another (I-48, I-74).
11. **On the deployed backend**, for sign-in: set
    `NATIVE_REDIRECT_URIS` to `app.ethogram://oauth/callback`, character for
    character, then redeploy the backend: a setting reaches only a new
    deployment. ✅ Done on 2026-12-31. Asked on 1 January 2027, the live
    backend began a sign-in for that address (200, with bsky.social's address
    to go to) and turned another path of the same scheme away ("Invalid
    redirect_uri"); the app itself reached iOS's sign-in sheet through it
    ("Next session", above). Step 14 takes its place later.
    What Atmosphere Groups' sign-in needs of the backend (`/groups/login`
    answering with its `redirect_uri`) is on `main` since #195, 29 December: see
    that the deployment you redeploy is of `70c486f0` or later. Then, on the web, open
    a group you run and choose Sign in as the group, once; then once more in the
    TestFlight build (15). The backend now turns away a host that doesn't say who
    approved. group-host's own code does say it, in 0.15.0, which canopy.site
    ran on 29 December 2026 (`token_response`'s `member`; read in its public
    source, not tried by signing in). If yours is turned away ("The
    group’s host doesn’t say who approved this sign-in, so it can’t be used
    here."), nobody can run a group from either app until its host does. Say
    so here and leave the backend as it is: everything else works, and a rollback
    would go to a deployment without the setting, so nobody could sign in from
    the app.
12. **The team.** `DEVELOPMENT_TEAM` is in `Local.xcconfig` (10), and the
    project signs automatically. In Xcode › Settings › Accounts, sign in with
    the Apple Account of that team. On 1 January 2027 Xcode on your Mac held
    none (its list of accounts was empty, and `xcodebuild` answered "No
    Accounts"), so no signed archive could be made for you, and nothing is
    registered with the team yet.
    **Then one command does the rest of 12 and the archive of 15**:
    `ios/Tools/archive-release.sh`. It looks for strays, archives from the
    commit that is checked out into Xcode's Archives folder, lets Xcode
    register what the app needs with the team, and reads the archive with
    `check-release.mjs`; it uploads nothing. By hand, it is what follows.
    **Archive from a folder with no strays.** In it, run
    `git status --porcelain --untracked-files=all -- ios`: it must print nothing.
    Xcode compiles every file under `ios/`, whether git knows it or not, and iCloud
    Drive leaves copies there (`CustomColor 2.swift`; 111 of them on 30 December
    2026, each one a version git has), which stop the build with `invalid
    redeclaration`. `git clean -n -- ios` lists them; when each is such a copy and
    none is work of yours, `git clean -f -- ios` deletes them (it leaves
    `Local.xcconfig`, which git ignores). Once you have built in Xcode it may also
    print ` M ios/Tracker/Resources/Localizable.xcstrings`. That is no stray: Xcode
    writes the words it finds in the code there. Put it back with
    `git checkout -- ios/Tracker/Resources/Localizable.xcstrings`. Or clone outside
    iCloud Drive, which makes none, and copy `ios/Config/Local.xcconfig` into the
    clone.
    Then choose Any iOS Device as the destination (a simulator can't be archived
    for) and archive once (Product › Archive). If Xcode says the team has no
    devices, connect your iPhone once, or add it under Devices at
    developer.apple.com. Xcode registers what the app needs with the team:
    `app.ethogram` with HealthKit and its background delivery,
    `app.ethogram.widgets`, and the App Group `group.app.ethogram` for both. App
    Store Connect offers a bundle id for 13's record only once it is registered.
13. **App Store Connect** (F7.4, 24 §9.1): the record, for `app.ethogram`. A
    build for your own team needs no more. For supporters and App Review: the
    Paid Apps agreement, the `Supporter` group and both products, Billing Grace Period,
    the server notification addresses (Version 2), the In-App Purchase key,
    then the backend's `APPSTORE_*` settings (24 §5.2) and a redeploy of it,
    sandbox testers and 24 §10.4's run-through. The privacy answers, the age rating (I-113) and the
    review notes are written out in [app-review.md](app-review.md).
14. **The callback host** (I-61, I-100): the https address the sign-in comes
    back to (by default `https://<the web app's host>/oauth/native`); its
    `apple-app-site-association` file with the team id, served by that host at
    `/.well-known/apple-app-site-association` (for the web app's host, a new
    file in `public/.well-known/` and a release of the web); the same address,
    character for character, in the backend's `NATIVE_HTTPS_REDIRECTS` (then
    redeploy it) and in `TRACKER_OAUTH_CALLBACK_URL`; and then
    `com.apple.developer.associated-domains` with `webcredentials:<host>` in
    `ios/project.yml`'s entitlements, `xcodegen generate`, and commit what it
    writes. Once the build people have uses it, take `NATIVE_REDIRECT_URIS` off
    the backend and redeploy. S0.6's
    check that it reaches the app is still to be made. Until then every
    sign-in goes through the app's own scheme and shows the host's consent
    page each time. The same file can carry universal links (I-7), which
    nothing opens today; never list the callback's own path there, under
    `applinks`.
15. **TestFlight**: from the commit that ships, run
    `ios/Tools/archive-release.sh` (12), or archive in Xcode (Product ›
    Archive) with your team and `Local.xcconfig` in place, after 12's look for
    strays again. The command in
    [app-review.md](app-review.md#the-release-build) is for the check alone: it
    signs nothing and names example addresses. Read your own archive with
    `node ios/Tools/check-release.mjs <the .xcarchive>`, then upload it from the
    Organizer. Never sign or upload one it calls `NOT SIGNED`: it would go
    without Apple Health and the App Group. When App Store Connect has taken the
    build in: TestFlight › Internal Testing, make a group, add yourself, and
    install it from the TestFlight app. Apple wants a higher build number for each upload
    (`CURRENT_PROJECT_VERSION` in `ios/project.yml`, 1 today, then
    `xcodegen generate`). Then [what a device must show](#what-a-device-must-show).
    App Review needs two demo accounts: one to use, and one to delete.
16. **Words to read.** The app needed a few the web has none for. They are
    listed [below](#words-to-read).
17. **Read the change to `CLAUDE.md`** that comes with private spaces and
    Atmosphere Groups: what is built and was last run, and `sql/032` after
    `031`. The older words not put in yet are [below](#words-for-claudemd).

### What a device must show

None of this can be seen in a simulator, or was: VoiceOver by ear; Apple
Health's real data, a locked phone and a wake in the background, a Watch's
workouts (20 §12, 25 §12); years of it read back and copied, against a real
host (26 §6.5: how long the step takes to come, a slice of a Watch's sleep,
thousands of workouts, memory, an hour of copying with a log made in the
middle); Siri by voice, Spotlight's results, a Focus and Handoff (21); the
Lock Screen and the island on a phone; background refresh; Apple Intelligence
on a phone's own model and its "turned off" and "still downloading" states
(22); Apple's own purchase, Restore and Manage sheets (24); how long anything
takes; and the web's Privacy and Contact pages opened from the app with a real
address.

And Delete account, with throwaway accounts: one deletion from Settings to the
done page, then the widgets, the Live Activity, Spotlight and the Lock Screen
looked at for anything left; one with a private group; one with the app closed
half-way, which must ask "Go on deleting?" when it is opened; one left in the
background; Restore on another account after a sandbox supporter was deleted;
and what is in Apple Health, which must still be there.

### Words to read

- Apple Health: "Not read here", "Reading Apple Health", "This version of the
  app can’t fill it in from Apple Health.", and the lines of
  `HealthWords.holdsMore` and `notSaved`.
- Apple Health's past (26 §1): the step's title "How far back?" and its cards, from
  "From today" to "Everything Apple Health shares"; "12 earlier days leave Steps on
  this iPhone. Apple Health keeps them."; the box, "Also copy the 214 runs" and
  "From 3 Feb 2019. Left off, they stay on this iPhone. They’re copied while the
  app is open."; in the list "Already here." and "You deleted it here."; in a
  tracker's settings "Stop copying earlier days" and "1,250 earlier days left to
  copy in. Your host limits how much can be saved at a time. It goes on at about
  15:40 if Ethogram is still open."
- Waiting: "Loading your trackers", "Waiting on this iPhone", "Your trackers
  haven’t loaded yet. Try again in a moment.", "This clock’s tracker hasn’t
  loaded yet. Try again in a moment."
- Apple Intelligence: "Suggested by Apple Intelligence on this iPhone. Check
  it before you keep it.", "Shaping it", "Suggesting", "Couldn’t shape
  that.", "Couldn’t suggest a question."
- Refusals: "That image couldn’t be read. Try another.", "A note takes up to
  3,000 characters.", "A title takes up to 200 characters.", and Siri's
  "Reading takes Fiction or Non-fiction." for a category that isn't there.
- Three sentences of 25's that don't fit every tracker (I-124).
- The week's table while a Focus shows one area, for VoiceOver alone: "This
  area’s trackers, Monday to Sunday", and "This area’s trackers outside
  spaces, Monday to Sunday" when one in a private space is left out.
- New with the fixes of 25 and 26 December, the same on the web: "Couldn’t
  share Run to Bluesky." ("your log" for a tracker with no name); "The target
  is a whole number, 1 or more."; "Books is kept in Bookhive. Add a book on
  its page." and "Films is kept in Popfeed. Log a film on its page."; and in
  Log's empty picker, "Your books and films are added on their own pages, so
  there’s nothing to log here." and "Your trackers log themselves, or are kept
  on their own pages, so there’s nothing to log here." On the web alone: "This
  profile didn’t load" and "That image couldn’t be read. Try another."
- New with the second round, the same on the web: in Edit profile, "Your
  Bluesky profile didn’t load."; under a past match's score, "A number, like
  12 or 7.5"; and at Sign out or a switch, with changes this device couldn't
  store, "2 changes haven’t synced yet. This device can’t keep them, and
  signing back in won’t bring them back." ("coming back as Alice" at a
  switch; on the web's error page "reloading"), or, after what is kept, "This
  device can’t keep one more, and …".
- New trackers start Public (D-35), the same on the web: "Pick who can see it to
  continue", "Pick who can see average heart rate to continue", "Pick who can
  see Mood to go on." ("Sleep and Mood", then "each one"), "Choose", "Who can see
  Sleep?", "Who can see Running’s heart rate?", "Who can see its heart rate"; in
  Settings, "Copies start this way too, unless your original is off your
  profile. Health trackers always ask."; on the welcome page and at Sign in,
  "New trackers start here, except health ones, which ask you first." and "New
  trackers start Public, except health ones, which ask you first."
- Log in your own words and Your week, which have no web words behind them: 22 §14
  has them all, and `IntelligenceWords.swift`.
- Atmosphere Groups, where the web says something else or nothing: on a
  challenge in one, "Group · 3 people"; on its page "Report the group", and
  "Couldn’t ask to join."; to someone who runs it, when another admin was
  quicker, "They aren’t in the group any more.", "That role is gone.", "That rule
  is gone." and "The group’s details are gone. Save again to write them anew."; in
  New group "Asking the group host" and "Couldn’t reach the group host."; and in
  Delete account, under "This stays", "Atmosphere Groups you started or joined,
  and your place in them. Leave or delete a group on its page first."
- Delete account: every word of both apps is in
  [account-deletion.md](../design/account-deletion.md) §13; none has been read
  by you. The first to read are the page and its confirmation (§13.1, §13.2),
  "Your data is deleted" and "Most of your data is deleted" (§13.5), and
  "Deleting isn’t finished" in Accounts.

### Words for CLAUDE.md

Two sets are here: the app's own, and Delete account's. The rest, for the bugs
mended in both apps, for Apple Health's past, for new trackers starting
Public, and for private spaces and Atmosphere Groups, are in
[claude-md-words.md](claude-md-words.md).

**The app's own set is in CLAUDE.md since 2026-12-28**, at the owner's word
and in fuller words than the block below: its `ios/` and `docs/ios/` bullets,
the iOS line under Commands, Supporters' "the app and its backend are built",
and a paragraph of its own in Status, "The iOS app" (what is built, what is
only the owner's, what was last run on a Mac and what has only been parsed
since). When that changes, change CLAUDE.md with it. The block is kept as
what was proposed. Delete account's set was written before `main`'s
CLAUDE.md had its own paragraph on Delete account (D-32): read each item
against that before using it.

What was proposed for "Repository layout", in place of the `docs/ios/` and
`ios/` bullets:

```md
- `ios/`: the native iOS app (SwiftUI, iOS 27, Swift 6). `project.yml` is the
  source of `Tracker.xcodeproj` (`cd ios && xcodegen generate`; never edit the
  project by hand); `Packages/TrackerKit` the core (models, utils, network,
  store), `TrackerIntents` and `TrackerIntelligence`; `Tracker/` the app,
  `TrackerWidgets/` and `TrackerGlance/` the widgets, `Tools/` the exporters
  that make its fixtures and tokens from this repo's JS. Test the core with
  `swift test --package-path ios/Packages/TrackerKit`, the app with
  `xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker … test`; shoot a
  Debug build with `-fixture <variant> -route <path> -now <iso>`
  (`docs/ios/README.md`, "How to build, test and shoot it").
- `docs/ios/`: `README.md` (start here: status, what is left, the owner's
  list), `port/00-conventions.md` (binding over the other specs), `port/01` to
  `26`, `app-review.md` (review notes, the privacy label, the release build)
  and `web-faults.md` (the web's faults: what is open, what was mended). A web change that alters
  behaviour or copy a spec quotes should be carried into that spec and the
  Swift, and the exporters run again.
```

For Delete account (web D-32), where each goes in bold. CLAUDE.md has had the other
items, and what a sign-in asks for (web D-33), in words of its own since #190 and
#191; these four keep their numbers.

**3. "Repository layout", `jetstream-consumer/`.**
Now: `(registry-driven,
  `src/collections.js`). Not Vercel: a server of the owner's, as `tracker-jetstream`.`
In its place:
```md
(registry-driven,
  `src/collections.js`; each account's events in order, `order.js` and
  `router.js`; accounts that leave their host, `accounts.js`, `hosts.js`,
  `ingest.js`; its memory, `pressure.js`). `npm run check` in it. Not Vercel: a
  server of the owner's, as `tracker-jetstream`; deploy all of `src/`, never one file.
```

**5. "Repository layout", `docs/design/`.** After `companion-app.md`:
```md
`account-deletion.md` (Delete account on the web, the server and iOS,
  binding: D-32),
```

**11. "Status", First run and signing in.** "forget a signed-out one (`forgetAccount`)" becomes:
```md
forget a signed-out
one (`forgetAccount`: everything it left on this device goes, its unsent
changes too, after a second press that says how many)
```

**13. "Status", Supporters.** `{ active, tier, source, sources }` becomes `{ active, tier, source, sources, billing }`, and after it: "a purchase whose account deleted its data is claimed only by Restore (`claim: true`)."

## How to build, test and shoot it

From the repo root, on a Mac set up as [below](#mac-setup):

```sh
# the project, after changing ios/project.yml; commit what it writes. Its two groups named Tracker change places
# from run to run: if that is all git diff shows, git checkout ios/Tracker.xcodeproj
(cd ios && xcodegen generate)

# the package
swift test --package-path ios/Packages/TrackerKit                      # all of it; --filter 'GoalPaceTests/' for one suite

# the app, the widgets and their tests. No CODE_SIGNING_ALLOWED=NO: without a signature
# the app has no App Group and no Apple Health
xcrun simctl list devices available
sim='platform=iOS Simulator,name=iPhone 17'
xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -destination "$sim" -derivedDataPath <folder> build
xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -destination "$sim" -derivedDataPath <folder> \
  -only-testing:TrackerTests test                                      # -only-testing:TrackerUITests/HomeUITests, …

# a picture: the sample account, a page, a moment
xcrun simctl boot 'iPhone 17'; open -a Simulator    # once; with several booted, its udid in place of booted
xcrun simctl install booted <folder>/Build/Products/Debug-iphonesimulator/Tracker.app
xcrun simctl ui booted appearance dark                                 # or light; content_size for the text's
xcrun simctl launch --terminate-running-process booted app.ethogram \
  -fixture workouts -route detail:Running -now 2026-10-18T20:20
xcrun simctl io booted screenshot <folder>/running.png
```

On an iPad a UI test may wait 60 s before every step from some `typeText` on
("App animations complete notification not received, will attempt to
continue"), until the app is ended. The app is idle; XCTest's count is wrong.
It adds one when a UIKit animation starts and takes one off when it stops.
`typeText` is a hardware keyboard to the app, so the iPad puts its own away,
and an animation of that keyboard can be reported as started twice and stopped
once. That is rare, unless a window of the app's own is put away as it opens:
then it is about one time in fourteen. So if it comes often, look for a window
made more than once: SwiftUI makes the root's `UIViewRepresentable` views again
as the first screens change, and what must outlast them goes in the root's
`@State` (`ToastHost.swift`, `LargeTextWindow.swift`). Where it still costs a
test, type with `app.tapKeys("…")` (`TrackerUITests/OnScreenKeys.swift`). The
same wait with no typing before it, or on an iPhone, has another cause: look
for it.

If a UI test fails once, run it again by itself before looking for a fault in
the app. These were followed to their end, and aren't the app's:

- **A tap that does nothing.** While a sheet rises (about 0.6 s) UIKit hands
  the window no touch, in any app. Tap once it stands still: `settled()` in
  `TrackerUITests`.
- **The system's save sheet without the file's name**, about 1 opening in 40
  here and 4 of 42 in an app with none of this code. Save still works. The test
  asks again when the name is missing, and never passes over a tap after which
  nothing came.
- **Letters lost on an iPad.** The system put its on-screen keyboard away in
  the moment XCTest plugged in its own. Seen once in about 120 typings.
- **An app that comes up signed out.** A clock's Live Activity, left running by a
  test before, is ended by the system when the app is next installed, and the
  system starts the app to say so: just before the test does, whose arguments
  then never reach it. Seen twice, both on an iPad and both right after
  `testStartingTheUsualTimer`, which stops its own clock now. A test that starts
  one through an intent has to stop it.
- **StoreKitTest that never forgets the last purchase**, on a very busy Mac:
  `AppStoreSupportTests` asks it again every five seconds.

A Debug build with no `Local.xcconfig` runs: it says sign-in isn't set up.
Most launch arguments are the web harness's flags under the same names
(`-fixture` is its `--variant`, `-social hold` its `--appview hold`); Apple
Health, Apple Intelligence, the gallery and `-glance` are the app's own.
They exist only in Debug:

| Argument | What it opens |
|---|---|
| `-fixture <variant>` | the sample account, or one of `scripts/preview/fixture.mjs`'s variants (`evening`, `first-run`, `areas`, `workouts`, `routes`, `metrics`, `library`, `pace`, …); `signed-out` for the landing |
| `-route <path>` | a web path, or a shortcut (`detail:Run`, `settings:Run/goal`, `area:Body`, `person:Mira`, `group:longrun`) |
| `-now <iso>` | the moment, local; left out, the artboards' |
| `-units metric\|imperial\|device:<s>`, `-region <locale>` | the account's units; how the phone writes figures and dates (`de_DE`, `ar_EG`; left out, `en_GB`) |
| `-social [hold\|error\|empty]`, `-spaces [off\|member\|member-closed]`, `-pds …`, `-offline [<seconds>\|told]`, `-first-load hold\|fail`, `-cold`, `-booting`, `-accounts` | everyone else, private spaces (`member`: the group is somebody else's and lists who is in it; `member-closed`: it doesn't), and what can go wrong (`-offline told`: online until `xcrun simctl spawn booted notifyutil -p app.ethogram.preview.offline`, which is how a UI test takes the network away once a page is up) |
| `-groups [hold\|error]`, `-group-session [denied]` | the web's five Atmosphere Groups on a host kept in memory, and private spaces with them: Saturday Long Run (`longrun`, which you run), Riverside Walkers (`walkers`, which invited you), Lido Early Swimmers (`swimmers`) and Members Only Rowing (`closed`), found with `-social`, and Tuesday Track Club (`track`, which asks people in); signed in as Long Run already, or every sign-in as a group turned down; and what only its running sheets read never comes, or fails |
| `-sheet group:<name>/<sheet>` | over `-route group:<name>`, one of a group's sheets: `details`, `visibility`, `policy`, `rules`, `roles`, `tracking`, `listing`, `invite`, `sent`, `delete`, `leave`, `ask`; the app's other sheets are at the head of `PreviewSheet.swift` |
| `-health …`, `-stripe …`, `-limits 5/1`, `-support-state …`, `-intelligence …` | Apple Health, supporters, the free limits (trackers, then boards) and Apple Intelligence, each in a state |
| `-deletes <state>`, `-deleting [<state>]`, `-keep <new\|on>` | Delete account: one begun by hand that comes to a state (`records`, `spaces`, `server`, `offline`, `limit`, `silent`, `refused`, `deactivated`, `barred`, `scope`, `signed-out`, `busy`, `no-spaces`, `no-server`, `device`, `done`, `left`); one that had begun when the app last closed; and this device's values kept from one launch to the next |
| `-gallery <page>` | every primitive: `tokens`, `lists`, `checkin`, … |
| `-glance` | the sample account on the simulator's own widgets, controls and Live Activity |

The whole list is at the head of
`ios/Packages/TrackerKit/Sources/TrackerKit/Store/Preview/PreviewArguments.swift`
and in `ios/Tracker/App/Preview/`; the gallery's pages are at the head of
`ios/Tracker/DesignSystem/Gallery/DesignGallery.swift`. For the web's picture of the same thing,
give `scripts/preview/shoot.mjs` the same route, variant and moment (it needs
`npm install` at the repo root, and Playwright: `scripts/preview/README.md`).

## The specs

| File | What it covers |
|---|---|
| `port/00-conventions.md` | **Binding.** Layout, targets, entitlements, core types, file ownership, renames, concurrency rules, cross-spec rulings, owner decisions |
| `port/01-model.md` | Every lexicon as raw-JSON records with typed lens views; rkeys, TIDs, SHA-256/base32, scale, local days, spaces URIs, JS number and date semantics |
| `port/02-store.md` | `trackerStore.js` and the other stores: state, every action, the outbox, snapshots, load and flush, the running clock, spaces, connections, auto-share |
| `port/03-services.md` | The BFF client and sign-in state machine, several accounts on one device, write access, every service, PostgREST queries, public Bluesky calls, the native sign-in backend change as built (S0.5), local reminders |
| `port/04-utils-core.md` | Check-ins (schedules, seeded random moments, flow, merge), goals and the pace toward them (P9.2, P9.3), metrics, analytics, rollups, leveling, time, datasets, projects, games, journal |
| `port/05-utils-trackers.md` | Tracker drafts and forms, settings, the spec parser, presets, glyphs, Home model, boards and tiles, charts, connections, export, first run, You |
| `port/06-utils-social.md` | Feed, friends, groups, spaces, challenges, engagement, moderation, notifications, profile, referrals, rich text facets, share text, OG links, permalinks |
| `port/07-utils-units-metrics.md` | Units, figures and measured records (P8.1); metrics on a tracker and their editor's model (P8.2) |
| `port/08-utils-privacy-areas.md` | Private form columns and their parts, the row locks (P8.3); Areas, their private parts and the area templates (P8.4, P8.7) |
| `port/09-utils-workouts-routes.md` | Workouts (P8.5, P8.7), routes, reading GPX and FIT files, and the import's model (P8.6) |
| `port/10-design-system.md` | Tokens in light and dark, the seven labels, type, shape, motion, layout, the scroll edges, icons, accessibility, every primitive as a SwiftUI view |
| `port/11-screens-home-checkin.md` | Shell, gate and router; Home; the check-in and its summary; check-ins and reminders; the log sheet; first run; landing; sign in and the Accounts sheet; the legal pages |
| `port/12-screens-trackers.md` | Trackers list and board, areas and an area's page, custom boards, a tracker's page and each substrate's parts (a workout's route and its import from a file), settings, New tracker |
| `port/13-screens-social-you.md` | Friends, profiles, moderation, notifications, groups (private, and Atmosphere Groups, §6.10) and challenges, leaderboard, achievements, You, Settings and its sheets |
| `port/14-books-and-films.md` | Books and films (P10, D-31; owner 14): `library.js`'s model, the catalogue and library services, the library store, the sheets' models, the shelf and the diary on a Books or Films tracker's page, the book and film sheets, the cover, and the rules for writing Bookhive's and Popfeed's own records |
| `port/20-healthkit.md` | HealthKit on iOS 27, the two-way sync engine (echo-proof), the type mapping, workouts from Apple Health, privacy and App Review |
| `port/21-appintents-siri.md` | App Intents on iOS 27, entities, the intent set, App Shortcuts and Siri phrases, Spotlight, widgets, controls, the Live Activity |
| `port/22-foundation-models.md` | Foundation Models on iOS 27, the features, schemas and tools, errors, fallbacks when the model is unavailable |
| `port/23-swiftui-xcode27.md` | Xcode 27 / Swift 6.4 facts, the XcodeGen `project.yml`, Swift 6 pitfalls, the SwiftUI APIs the port uses |
| `port/24-supporters-storekit.md` | I-6 decided: supporting the app through StoreKit 2 subscriptions; App Review 3.1.x; the backend as built (S0.7), `sql/027` and App Store Server Notifications V2; the TrackerKit halves and the Support sheet's exact copy; App Store Connect and the sandbox run-through |
| `port/25-health-opt-in.md` | I-12 decided: the Apple Health opt-in flow; where figures go, sensitive types, every entry point and its exact copy, the consent gate (`HealthGate`) and device file, App Review, privacy label and manifest |
| `port/26-health-history.md` | How far back Apple Health fills a tracker in, and which past workouts: the step, what is kept, reading and copying years; amends 20 and 25; settles I-105 |
| `port/27-bluesky-graph.md` | Your Bluesky follows and blocks counted here, live (web D-36): the rules, the reads, the store, the screens and their exact words; amends 01, 02, 03, 06, 11 and 13 |
| `port/28-moderation.md` | What a moderator can do (web D-66): the pure model and its fixture, the session's capability, the probe, the queue and the actions, the five reads that ask a new view first, the page gate, the menus' items, the confirm, the Moderation page, the preview flags; amends 02, 03, 06, 11, 12 and 13 |

Beside them: [app-review.md](app-review.md) (the review notes, the privacy
label, the lines the policy needs, the release build) and
[web-faults.md](web-faults.md) (the web's faults: what is open, what was mended).

Each screen spec quotes every user-visible string verbatim and lists the
store actions and utils a screen calls. Each spec ends with its update logs,
the last of them "as built" (2026-12-25).

**Test vectors** (computed by running the JS) are in 01 §6, 02 §5, 03 §5,
04 §5, 05 §5 (fixtures in §5.0), 06 §5 (environment in §5.0), 07 §5,
08 §5, 09 §5, 10 §3.7 and §13, and 14 §5 (environment in §5.0);
24 §6.8 and §10, 25 §9.6 and 26 §3, §4 and §6.1 have their own.
Test suites and their folders are listed in 00 §4.6. JSON fixtures come only
from `ios/Tools/export-trackerkit-data.mjs`, written into
`Tests/TrackerKitTests/Fixtures/` (C-57); the route and workout-file
fixtures come from its routes part (S0.8; C-149, C-178). Every suite pins
`Europe/London` and `en_US` unless a vector names another (00 §4.6); 14's
library suites pin `America/Los_Angeles`, check-library's own zone (14
§5.0).
`LexiconFixtureTests` reads `<repo>/lexicons/` in place (C-51, which
overrides 01 §6.14's copy), and `SourceLintTests` finds `Sources/` by the
same walk up from `#filePath` (C-117).

**How they were made.** The specs were first written from the source at
`80b1978` (2026-10-19), brought up to `71efad6` (main after PR #164) on
2026-11-22, to `ddecb23` (PRs #163 and #166 to #169: Phase 8, write access,
motion, the legal pages) on 2026-12-16, to `2ac5180` (main after #173's
P9.1, the sign-in and several accounts, and #172) on 2026-12-17 with what
the build found, and to `7ad3c23` the same day: the merge of `42a9fe7`
brought #177's own edits to 01, 04, 05 and 06 and #175's fixes in 03, 09 and
10, and then the rest of #177 ([S0.9](#phase-0--setup)) and all of #176
(S0.10) were carried, with a new spec, 14; and to `d56a583` on 2026-12-18,
the merge of #179 carried into 09, the one spec that reads its files.

Phase 8 brought three new specs, 07, 08 and 09, and Phase 10 one, 14 (Books
and films). Every spec ends with update logs saying what changed, which web
files it now follows and which vectors were recomputed; each log's "For 00
and the README" list was folded into 00 and this file: for `7ad3c23` on
2026-12-17, with what K2.2's wave 1 found folded in the same pass, and last
for what K2.2's wave 3 found, on 2026-12-18.

The first pass: the specs were written from the web app's source in full,
then each one was checked against that source (and against Apple's
documentation for the research files) and corrected in place: about 5,600
claims checked and about 250 corrections. 24 and 25, written the same day
for the owner's two decisions (I-6, I-12), each had a second, adversarial
pass: 254 more claims checked, 79 corrections. Every spec ends with its own
verification log.

## Architecture in one page

Fixed in `00-conventions.md` §0 (A1 to A6):

```
ios/
  project.yml                 XcodeGen spec (source of truth) -> Tracker.xcodeproj (committed)
  Config/                     xcconfigs (backend URL, Supabase URL + anon key, web origin, terms and privacy URLs),
                              plists, entitlements, the StoreKit test configuration
  Tools/                      Node generators: tokens, the collation tables, icons, presets/emoji JSON, test and preview
                              fixtures; and check-release.mjs, which reads an archive
  Packages/TrackerKit/        one SwiftPM package
    TrackerKit                the core: models, utils, network, services, store. Foundation,
                              FoundationNetworking, Observation and Synchronization (Mutex only,
                              C-78), so it builds and tests on Linux too
    TrackerIntents            App Intents, entities, snippets, Live Activity attributes
    TrackerIntelligence       Foundation Models types, tools, sessions
  Tracker/                    the app: App/ DesignSystem/ Screens/ Platform/ Resources/
  TrackerWidgets/             the extension: widgets, the three controls, the Live Activity
  TrackerGlance/              the widgets' faces, compiled into the extension and, in Debug, the app (so tests draw them)
  TrackerTests/ TrackerUITests/   Xcode-only test targets (App Intents tests, evals, accessibility audits)
```

- **Records** are stored as raw JSON with typed views over them, so fields
  the web app writes and the iOS app doesn't know survive a round trip.
- **The store** is one `@MainActor @Observable TrackerStore` with the web
  store's action names and the same outbox keys (`did::collection::rkey`, or
  `did::space::collection::rkey` for a record in a space; 02 §2.3). It keeps
  the same retry and drop rules, and a JSON snapshot for an instant cold
  launch. Offline works exactly as on the web.
- **Sign-in goes through the existing BFF.** The app first calls
  `GET /oauth/login?handle=…&redirect_uri=<the callback>` with
  `Accept: application/json` to get the `authUrl`, so errors show in the
  app. `ASWebAuthenticationSession` then opens that `authUrl`. The BFF
  callback ends at `<the callback>?session=…&did=…` (03 §2.5, §3.4). The
  callback is a claimed https address in a release build (I-61, once the
  owner sets it) and `app.ethogram://oauth/callback` otherwise: the
  Debug default and the fallback, with the account's consent page forced
  (C-135). Each account's session token is kept in the Keychain under the
  App Group access group, so intents and widgets can call the API. The app
  never holds OAuth tokens.
- **Several accounts on one device** (P9.1, D-29; 03 §2.2a). One account is
  active. A switch rebinds the same stores to the other account in process,
  where the web reloads (C-127), and one hub tells every module of the
  change (`Tracker/App/AccountChangeHub.swift`, C-129).
- **Books and Films** (P10, D-31; 14) keep their records in Bookhive's and
  Popfeed's own collections in the account's repo. The app reads them
  when a page or a sheet opens, and writes them over the network, never
  the outbox, changing only what the sheet edits, keeping every field it
  doesn't know and naming the version it replaces (`swapRecord`), after
  asking for those collections' write access (C-132). The searches go
  from the device to Bookhive and Wikidata, never through the backend.
- **Two server changes, nothing else.** The lexicons, the AppView tables
  and every endpoint are reused as they are, except the native redirect and
  App Store supporters (below; every file is in 00 §4.7). Apple Health needs
  no server change, and Books and Films none of their own (the backend's
  scopes for Bookhive's and Popfeed's collections came with #176).
- Bundle id `app.ethogram`, widgets `app.ethogram.widgets`, App
  Group `group.app.ethogram`. The display name reads
  `$(TRACKER_DISPLAY_NAME)`, Ethogram (I-2, D-14).

### The two backend changes

Both are built (PR #174), checked, and deployed with #174's merge on
2026-12-17; each still waits on settings only the owner can give (below).

**The native redirect (S0.5, built).** An app's address has no web origin,
so `isAllowedFrontend` never matches one; `backend/lib/config.js`'s
`nativeRedirectKind` lists native addresses instead, matched as exact
strings (03 §2.5). There are two kinds. `NATIVE_HTTPS_REDIRECTS`, a claimed
https address on a domain the app holds as an associated domain, is the one
to use. `NATIVE_REDIRECT_URIS`, the private-use scheme
`app.ethogram://oauth/callback`, is the fallback, off unless set: any
app can claim a scheme, so a scheme sign-in forces the account's consent
page (`prompt=consent`) and is refused with 400
`NATIVE_CONSENT_UNSUPPORTED` when the account's server can't show one.
`login.js`, `callback.js` and `step-up.js` take both kinds (step-up for
03's write access), and their redirects are 307s (`res.redirect`).
`backend/scripts/check-native-auth.mjs` has 262 checks (03 §5.15). The
app's half is built (A4.4, A5.17) and tested against a fake of it, not
against the deployed one. Left for the owner: the environment variables on
the deployed backend, and the https address with its
`apple-app-site-association` file (I-61, I-100).

**App Store supporters (S0.7, built).** 24 §5: `sql/027_supporters_apple.sql`
keeps every subscription as a private entitlement row and turns
`trackerapp_supporters` into a public view of current supporters only
(`did`, `status`), so Stripe and the App Store both light the badge (it
also stops anon reading Stripe customer ids); three `/api/appstore/*`
endpoints verify purchases and take App Store Server Notifications V2; the
Stripe webhook moves onto the same table, and checkout is bound to the
session's DID. `backend/scripts/check-appstore.mjs` has 219 checks (184 as first built).
Deployed with #174's merge on 2026-12-17, and `sql/027` applied minutes
after the backend went live (its BEFORE APPLYING query listed nothing);
never run the backend from before 027 again (24 §5.11: the old backend
after 027 loses Stripe events). Left for the owner before F7.4's sandbox
run: the `APPSTORE_*` settings (24 §5.2).

## Mac setup

Requirements (23 §2): **Xcode 27.1 or later** on Apple silicon, with the iOS
27 simulator runtime. The app was built with Xcode 27.2 (27B52), Swift 6.4.2,
the iOS 27.2 simulators and macOS 27.0. The package declares `.macOS(.v27)`,
so `swift test` on the Mac needs a macOS 27 host; on Tahoe 26.6+, run the
package's tests on a simulator instead (below).

```sh
sudo xcode-select --switch /Applications/Xcode.app && sudo xcodebuild -license accept && xcodebuild -runFirstLaunch   # 23 §2.2
xcodebuild -downloadPlatform iOS
xcrun swift --version            # expect Swift 6.4.x
brew install xcodegen            # 2.48.0 made the committed project; another version may write it a little differently
brew install node@22 fonttools   # Node 22: the specs' vectors and fixtures were generated with it
export PATH="$(brew --prefix node@22)/bin:$PATH"
npm install                      # at the repo root: export-icons.mjs and the web's harness need the web's packages
```

A cloud session can't reach a simulator; a local one can build, launch, tap
through and screenshot the app.

**Fonts.** iOS needs static TrueType files (10 §4.1). They are in the
repository with their licences; they were made from the variable fonts in
`google/fonts`, and this makes them again:

```sh
(mkdir -p ios/Tracker/Resources/Fonts ios/Tracker/Resources/Licenses && cd ios/Tracker/Resources/Fonts || exit
base=https://raw.githubusercontent.com/google/fonts/main/ofl
curl -fsSLo Gabarito-VF.ttf "$base/gabarito/Gabarito%5Bwght%5D.ttf"
curl -fsSLo RethinkSans-VF.ttf "$base/rethinksans/RethinkSans%5Bwght%5D.ttf"
curl -fsSLo ../Licenses/OFL-Gabarito.txt "$base/gabarito/OFL.txt"
curl -fsSLo ../Licenses/OFL-RethinkSans.txt "$base/rethinksans/OFL.txt"
for w in 700:Bold 800:ExtraBold; do
  fonttools varLib.instancer Gabarito-VF.ttf wght=${w%%:*} --update-name-table -q -o Gabarito-${w##*:}.ttf; done
for w in 400:Regular 500:Medium 600:SemiBold 700:Bold 800:ExtraBold; do
  fonttools varLib.instancer RethinkSans-VF.ttf wght=${w%%:*} --update-name-table -q -o RethinkSans-${w##*:}.ttf; done
rm *-VF.ttf)
```

The PostScript names come out as `Gabarito-Bold`, `Gabarito-ExtraBold`, `RethinkSans-Regular`,
`-Medium`, `-SemiBold`, `-Bold`, `-ExtraBold`, matching 10 §4.1. The licence
names are the ones `AcknowledgementsView` reads (C-79). Rethink Sans's digits
are already fixed-width (the file has no `tnum`). Gabarito's are
proportional, but the font has `tnum`, so big numbers in Gabarito need
`.monospacedDigit()`. A Debug build stops at launch if a face is missing.

**Config.** A Debug build runs with none of this: it says sign-in isn't set
up and that the social pages are coming online. To sign in, or to make a
Release build, copy `ios/Config/Local.xcconfig.example` to `Local.xcconfig`
(gitignored) and set:

- `TRACKER_BACKEND_URL`, the same value as the web's `VITE_BACKEND_URL`.
- `TRACKER_SUPABASE_URL` and `TRACKER_SUPABASE_ANON_KEY`, the same values as
  `VITE_SUPABASE_*`.
- `TRACKER_WEB_APP_URL`, the web app's deployed origin (the backend's
  `FRONTEND_URL`), and `TRACKER_WEB_HOST`, its host. A Release build fails
  without the first (C-35).
- `TRACKER_PRIVACY_POLICY_URL`, the privacy policy page the owner publishes
  (I-48's default: `{TRACKER_WEB_APP_URL}/privacy`). A Release build fails
  without it (24 §9.2). `TRACKER_TERMS_URL` already defaults to Apple's
  standard EULA; change it only if I-48 says so.
- `DEVELOPMENT_TEAM`, your team id, which device builds need (00 §1.3
  edit 2).
- `TRACKER_OAUTH_CALLBACK_URL`, the sign-in's callback (00 §1.4). It
  defaults to the scheme `app.ethogram:/$()/oauth/callback`. A release
  build sets the https address once I-61 is answered, character for
  character the backend's `NATIVE_HTTPS_REDIRECTS` entry (C-135).
- Optional: `TRACKER_BOOKHIVE_URL` and `TRACKER_WIKIDATA_SPARQL_URL`, the
  web's `VITE_BOOKHIVE_URL` and `VITE_WIKIDATA_SPARQL_URL`. Unset or empty,
  they read as `https://bookhive.buzz` and
  `https://query.wikidata.org/sparql` (03 §3.2).

In an xcconfig, `//` starts a comment, so write URLs as `https:/$()/host`
(00 §1.4).

## TrackerKit on Linux

The whole package builds and its tests run on Linux with the Swift 6.4.1
toolchain (Ubuntu 24.04), last on 28 December 2026, with nothing mended for it.
A first build is slow (the largest test file alone takes 4 GB of memory); the
tests then take about three minutes.

**Four checks fail on Linux only**, all in
`TypedNumberTests#groupedAsItsLanguageGroups`: `12,34,567`, `12,34,567.25` and
`1,00,000` in Hindi, and `१२,३४,५६७.५` in Nepali. Linux's `NumberFormatter`
groups every language in threes (its `secondaryGroupingSize` is 0, and it writes
`1,234,567` for `hi-IN`), and `JSLocaleNumber` learns a language's grouping from
it. Apple's has the Indian grouping, and they pass there.

**Install** (or put these two lines in the cloud environment's setup
script):

```sh
curl -fsSL https://download.swift.org/swift-6.4.1-release/ubuntu2404/swift-6.4.1-RELEASE/swift-6.4.1-RELEASE-ubuntu24.04.tar.gz | tar xz -C /opt
ln -sf /opt/swift-6.4.1-RELEASE-ubuntu24.04/usr/bin/* /usr/local/bin/
swift --version                  # expect Swift version 6.4.1
```

From a Mac, run the same tests in Docker:

```sh
docker run --rm -v "$PWD":/w -w /w swift:6.4.1 swift test --package-path ios/Packages/TrackerKit --scratch-path /tmp/tk
```

**Run**, from the repo root:

```sh
swift test --package-path ios/Packages/TrackerKit          # 5,579 tests in 464 suites on Linux (2026-12-28), 4 issues, all in one test (above)

# a clean build has no warnings: prints nothing
rm -rf /tmp/tk && swift build --package-path ios/Packages/TrackerKit --scratch-path /tmp/tk --build-tests 2>&1 \
  | sed 's/\x1b\[[0-9;]*m//g' | grep -E ' (warning|error): '

# the exporters (Node 22; export-icons.mjs needs npm install at the repo root): a second run says "0 written"
node ios/Tools/export-trackerkit-data.mjs
node ios/Tools/export-tokens.mjs
node ios/Tools/export-icons.mjs
```

Re-run an exporter when a JS module it reads changes, and commit what it
writes (`ios/Tools/README.md` lists each tool's inputs). The collation
tables come from the running Node's ICU. The committed ones are ICU 78.3's
(`JSCollation.swift`'s header says so); Node 22.22 has 77.1 and writes older
ones, so don't commit what it writes there.

**Zone data.** Swift 6.4.1's Foundation on Linux bundles tzdata 2025b,
where Node 22 carries 2026e, so an instant after a zone's rules changed
in between reads a different offset, and so perhaps a different local
day, on Linux than in Node. An hourly sweep of Foundation's 443 zone
ids, 1900 to 2030, finds (00 §4.6): `Africa/Casablanca` and `El_Aaiun`
from 2026-09-20 (Node +00, Foundation +01), `America/Vancouver`,
`Edmonton`, `Inuvik` and `Winnipeg` each winter from 2026-11-01 (04
§2.12.1), `Europe/Chisinau` for an hour at each clock change from 2022,
`Europe/Dublin` from 1925-09-20 to 1925-10-04, `Asia/Tehran` on 26 and
27 May 1979, `America/Bogota` on 2 and 3 May 1992, `America/Tijuana` in
1953 and 1961 to 1975, and the links to them (`America/Yellowknife`,
`Rainy_River`, `Santa_Isabel`). A suite pins those zones and dates only
by `TimeZone.timeZoneDataVersion`, as `DatesTests.stampDayRows` does; what a
differential run against Node finds there is zone data, not
code. On a device the zone data is the system's. Also on Linux,
`DateFormatter` traps (SIGILL) for a backward-link zone id such as
`America/Godthab` or `Asia/Calcutta`; `DateWords` no longer hands it a zone
(K1.1).

**What needs a Mac:** everything but the package: the app, the widgets and
their tests, the simulator, App Intents' metadata, StoreKit and HealthKit.

## How each item is built

The same method as the web build (`docs/design/plan.md`). For each item:

1. A builder writes it.
2. Two reviewers read the code and the simulator screenshots: one for looks
   and accessibility, one for behaviour and data.
3. A fixer applies what they found.
4. A verifier checks the result.

Commit and push after every item.

**Done means:**

- It builds with **no warnings** under Swift 6 strict concurrency. The app
  and widget targets default to `MainActor` isolation (00 §6).
- TrackerKit's tests pass, with the item's vectors ported from its spec.
- A screen has been run in the simulator on an iPhone and an iPad, in light
  and dark. It has been compared with its artboard PNG, using the DEBUG
  `-fixture` launch argument (A4.3), and any deliberate difference is noted
  in its spec.
- VoiceOver reads it sensibly, it holds up at the largest Dynamic Type sizes,
  and its touch targets are at least 44pt (10 §8). Offline behaviour matches
  the web.
- The box below is ticked, with what was built and a line in the session log.

**The checks** (00 §1.1–1.2), beside the builds and tests
[above](#how-to-build-test-and-shoot-it):

```sh
# the package's tests on the iOS runtime
(cd ios/Packages/TrackerKit && xcodebuild -scheme TrackerKit-Package -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath <folder> test)

# file names are unique per target: prints nothing
for d in ios/Packages/TrackerKit/Sources/{TrackerKit,TrackerIntents,TrackerIntelligence} ios/Packages/TrackerKit/Tests/TrackerKitTests ios/Tracker ios/TrackerGlance ios/TrackerWidgets ios/TrackerTests ios/TrackerUITests; do
  find "$d" -name '*.swift' -exec basename {} \; | sort | uniq -d; done

# no app or widget type shadows a TrackerKit type (C-25): prints Radius, Size and Space, which are nested ones there
comm -12 \
  <(grep -rhoE 'public (final )?(struct|enum|class|actor|protocol|typealias) [A-Za-z_]+' ios/Packages/TrackerKit/Sources/TrackerKit | awk '{print $NF}' | sort -u) \
  <(grep -rhoE '^(public |final |private |fileprivate |nonisolated )*(struct|enum|class|actor|protocol|typealias) [A-Za-z_]+' --include='*.swift' ios/Tracker ios/TrackerGlance ios/TrackerWidgets | awk '{print $NF}' | sort -u)

# no `.none` compared with an optional in the app targets (C-117, 23 §2.2; TrackerKit's half is SourceLintTests): prints nothing
grep -rnE '[!=]= \.none|case \.none?' --include='*.swift' ios/Tracker ios/TrackerGlance ios/TrackerWidgets \
  | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//'

# nothing the exporters write is stale: each says "0 written" (export-icons.mjs needs npm install at the repo root; leave out export-collation.mjs, which depends on Node's ICU)
for t in trackerkit-data tokens icons; do node ios/Tools/export-$t.mjs; done

# the backend's own (check-native-auth and check-appstore need its packages: npm install there first)
(cd backend && npm run check)
```

## Build plan

Order: the core first (it is testable without a simulator), then the shell,
then screens, then the native-only features. Every item is built but S0.6's
https callback and F7.4, which need the owner's host and Apple account.

Each entry keeps what it asked for, then says when it was built and which
suites hold it, with the tests in each on 2026-12-25 ("among them" where
there are more); the date is when they first went in, and reviews went on to
the 25th. A suite's name says where the behaviour is tested, not that
every clause of the entry has a test of its own. What was only read in the
code, or seen only in a simulator, is said at the top of this file and in
[What a device must show](#what-a-device-must-show).

### Phase 0 · Setup

- [x] **S0.1** Mac setup above; confirm `xcrun swift --version` is 6.4.
  **Done** on 21 December 2026: Xcode 27.2 (27B52), Swift 6.4.2, the iOS
  27.2 simulators, XcodeGen 2.48.0.
- [x] **S0.2** Scaffold `ios/` as 00 §1 describes. **The package half is
  built** (PR #174): `Package.swift` (§1.2); one stub file per package
  target, because SwiftPM rejects empty targets
  (`Sources/TrackerKit/TrackerKit.swift`, one guarded file each in
  `TrackerIntents` and `TrackerIntelligence`); `PackageTests` (3 tests);
  and the `.gitignore` additions. It builds and tests on Linux. The Mac's half was built on
  21 December 2026:
  - `project.yml` (23 §4.3 with §1.3's edits; edit 10, the StoreKit
    configuration, came with N6.5) and `Config/` (§1.4). `xcodegen generate`
    writes the plists, the entitlements (§2) and the project, which are
    committed; never hand-edit them.
  - Both asset catalogs: the app's `AppIcon` (then from the web's
    `scripts/icons/icon-apple.svg`; since D-42 the mark, written by
    `ios/Tools/export-mark.mjs`, 10 §3.6), `AccentColor` and
    `LaunchBackground` (the page colour per appearance, I-50); the widgets'
    `WidgetBackground`, `AccentColor` and `Paper` (00 §4.3–4.4).
  - `AppBundleTests` (7) and `PrivacyManifestTests` (5) read the built app's
    plist and manifests.
- [x] **S0.3** Fonts and licences (above), and the DEBUG launch check of the
  PostScript names and `tnum` (10 §4.1, C-62). `UIAppFonts` is already in
  `project.yml` (00 §1.3 edit 7).
  **Done** on 22 December 2026: `FontTests` (5) registers every face by its
  PostScript name and checks `tnum`; `FontCheck` stops a Debug launch when
  one is missing.
- [x] **S0.4** `ios/Tools/`, **the data half** (PR #174; `ios/Tools/README.md`):
  `export-trackerkit-data.mjs` (05 §4.2 step 0, C-57) with
  `models-fixture.mjs`, and its committed outputs (the emoji and
  onboarding-preset resources, the test fixtures and
  `Tracker/Resources/Preview/fixture-snapshot.json`); `export-tokens.mjs`
  (10 §3.2–3.3, built with K1.4); and `export-collation.mjs` (01 §4.14,
  built with K1.1). The routes part is S0.8. On a Mac came
  `export-icons.mjs` (10 §7; 21 glyphs) with its committed image sets,
  `preview-fixtures.mjs` (the sample account of A4.3's `-fixture`),
  `large-account.mjs` (a large account to time the app with) and
  `check-release.mjs` (what an archive holds, F7.3). Run again on 2026-12-25,
  the data, token and icon exporters write nothing; the collation tables are
  ICU 78.3's, and an older Node writes older ones.
- [x] **S0.5** Backend: the native sign-in redirect (03 §2.5, §5.15;
  [above](#the-two-backend-changes)). Built (PR #174):
  `backend/lib/{config,oauth-client}.js`,
  `backend/api/oauth/{login,callback,step-up}.js`, `env.example`,
  `backend/README.md` and `backend/scripts/check-native-auth.mjs` (262
  checks). Check with `cd backend && npm install && npm run check`
  (check-push, check-native-auth and check-appstore). Left for the owner:
  the environment variables on the deployed backend, without which the app
  can't sign in, and the https address with its `apple-app-site-association`
  file (I-61, I-100).
- [ ] **S0.6** First-Mac-build checks. Answered on 21 and 22 December 2026
  but for the https callback, which needs the owner's host and team:
  - **Signing.** The simulator build doesn't need `CODE_SIGNING_ALLOWED=NO`
    and must not have it: Xcode signs ad hoc and asks for no team, and
    without a signature the app has no App Group and no Apple Health. An
    unsigned archive for a device builds with it.
  - **Release** holds none of the sample accounts
    (`Tracker/Resources/Preview/`), in a simulator build and in an archive
    (`check-release.mjs` looks, F7.3), and stops with "TRACKER_WEB_APP_URL is empty" and
    "TRACKER_PRIVACY_POLICY_URL is empty" when they are.
  - **App Intents from the package** are found, so C-40's fallback isn't
    needed. An `AppShortcutsProvider` in the package is dropped with no
    warning: it has to be in the app target (C-67), where Shortcuts shows it.
  - **The package's tests pass on the iOS 27.2 simulator**: 875 tests in 66
    suites, all there were on 22 December. Since then they have run on macOS.
  - **Picking `.gpx` and `.fit` files** works in the simulator's Files, three
    at once, with other files greyed out and no other app declaring the types
    (23 §8 items 10 and 11). Files up to 100 MB are read (item 13, I-70).
  - **Left:** that an `ASWebAuthenticationSession` with `callback:
    .https(host:path:)` reaches the app through the associated domain and the
    `apple-app-site-association` file I-61 names, before the
    `webcredentials:` entitlement is added (03 §2.5, 23 §8 item 7, I-100; the
    backend's O4).
- [x] **S0.7** Backend: App Store supporters (24 §5; files in 00 §4.7;
  [above](#the-two-backend-changes)). Built (PR #174):
  `sql/027_supporters_apple.sql`,
  `backend/lib/{supporters,appstore,appstore-db,apple-roots}.js`,
  `backend/api/appstore/{account-token,verify,notifications}.js`, Stripe
  moved onto entitlements and `/api/stripe/status` with `sources` and
  `appStoreConfigured` (§5.8), `create-checkout-session.js` bound to the
  session, the web's App Store supporter line
  (`src/services/supporterService.js`, `src/constants/legal.js`) and its
  `scripts/check-referrals.mjs` case (§5.9), the harness's `--stripe
  appstore`, `package.json` and `env.example` (§5.1–§5.2), and
  `docs/SUPPORTERS.md`, `docs/SETUP.md`, `backend/README.md`,
  `docs/design/data-map.md` §3.11 and CLAUDE.md (§11.3). Check with
  `cd backend && npm install && npm run check` (check-appstore's 219
  checks, 184 as first built) and the web's `node scripts/check-referrals.mjs`
  (22).
  Deployed with #174's merge on 2026-12-17, and 027 applied minutes after
  the backend went live (its BEFORE APPLYING query listed nothing); the
  backend from before 027 never runs again (§5.11: it would lose Stripe
  events). The `APPSTORE_*` settings are left for F7.4's sandbox run.
- [x] **S0.8** The export tool's routes part (C-178, C-149; 05 §4.2 step 0,
  09 §5), built 2026-12-17: `ios/Tools/routes-fixture.mjs` and
  `workout-import-fixture.mjs` (verbatim copies of the benches' builders,
  each block found by its first line and the line after it, checked on
  every run) and `route-walks.mjs` (09 §5.1.12's 40 walks, seed 42); the
  routes part of `export-trackerkit-data.mjs` (the workout files handed
  over as base64, `FIXTURE_NOTES` by folder, the stale-file sweep
  recursive under `WorkoutFiles/` and never following a link); and its
  committed outputs: 69 workout files under
  `Tests/TrackerKitTests/Fixtures/WorkoutFiles/` (`samples/` 4, `encoded/`
  61, `import/` 4), `workout-files.json`, `route-tracks.json` (3.7 MB)
  and `workout-import.json`. Run again, it writes nothing, at `d56a583`
  too (#179 changed `check-routes.mjs` outside the copied blocks, which
  still match, and gave `parseGpx` a tokenizer that finds the same
  matches); 60,503 numbers decode exactly through `TrackerJSON`; 45 of
  45 polylines are Node's.
  `PackageTests` gains 2 (the files bundled, with the samples' and 09
  §5.2.3's bytes; the route fixtures decode exactly). Porting
  `encodeFitForTest` to Swift stays optional (C-178); K3.3a reads these
  fixtures too.
- [x] **S0.9** Carry the rest of #177 (P9.2 and P9.3, D-30: pace toward a
  goal) into the specs, after the merge of `42a9fe7` had brought #177's
  own edits to 01, 04, 05 and 06. Spec work, done on 2026-12-17 with Node
  22 vectors from #177's bench groups; each spec's "Update (2026-12-17:
  web 7ad3c23, …)" log says what:
  - 04: `goalPace.js` (§1.19, §2.21, §3.12: `GoalPace` and
    `GoalFigureFormatter`; §5.20, `GoalPaceTests`), `goalSeriesDays`
    (§2.6.9), `GoalText`'s P9.2 words and the check-in's pace in Swift
    (§3.5, §3.11), and the plan groups of check-checkin-flow,
    check-timeprojgame and check-tracker-form (§5.4, §5.8, §5.12, §5.14,
    §5.17); C-237, the one new ruling (an unreadable day key).
  - 05: the goal's figures moving with its precision and checkpoints, the
    checkpoint blockers, `goalLineFor`'s span, `goalEquals`, the page's
    pace (§2.5.14), `amountPlan`'s `countFrom`, the pace on rows, tiles and
    Home, and the presets' plan (§5.5.2, §5.13.7); what a spec text round
    trip keeps of a goal (§2.8.4, §5.4), I-109.
  - 01 (`#goal.checkpoints`' description, §2.11; `copyTracker`'s
    restart, §3.11), 02 (`maybeAutoShare`'s latch per start,
    `copyTracker`'s restart), 06 (`challengeProgressFor`,
    `logShareFigure`'s `since`), 07 (fact 23, a
    free amount kept at another precision), 10 (`ProgressBar`'s and
    `SolidHero`'s mark), 11 (`GoalWatcher`'s checkpoints; Home's, the
    check-in's and the challenge card's pace), 12 (§7.6, §7.14, §10.6,
    §10.11, §11.5), 13 (§7.4) and 22 (§11.2).
  - Its web faults are in [Web faults for the owner](#web-faults-for-the-owner).
- [x] **S0.10** Carry #176 (P10, D-31: Books and Films kept in Bookhive's
  and Popfeed's own records; and the scroll edges) into the specs. Spec
  work, done on 2026-12-17 with Node 22 vectors from check-library (119
  checks, pinned to `America/Los_Angeles`) and #176's groups of
  check-tracker-form, check-glyphs, check-shell and check-oauth-scopes:
  - 14, new: `library.js`, the catalogue and library services, the
    library store, the sheets' models, the shelf and the diary, the book
    and film sheets and the cover (§0 to §11).
  - 05 (the two kinds, `connection.js`'s bare day, the `film` glyph,
    `oneTap.js`, `boardTiles.js`, `homeModel.js`, `trackerPage.js`), 02
    (`syncLibraryCount`; the library store's reset at a sign-out and a
    switch), 03 (`allowedFor`, `hasWriteAccess` over a list, `AppConfig`'s
    two hosts), 10 (`StarRating`, `ScrollFoot`, `.scrollEdges`, §6.5), 11
    (the `.library` overlay, Home's one tap, the legal pages' new words),
    12 (New tracker's Books and Films, the page's and settings' library
    slots), 13 (the feet's scroll edges, a library tracker's challenge
    foot), 22 (§11.1: Log in words never logs a Books or Films tracker;
    §11.2: no shaped idea is one), 23 (§6.6: the APIs 10's scroll edges
    rest on, to check on the Mac), and 01, 20, 21, 24 and 25 (a line or
    a section each).
  - The data exporter's presets fixture predated #176: rerun at `7ad3c23`
    it rewrites only `preset-fields-london-2026-10-18T2020.json`
    (`film-log` and `film-count` wear `film`), committed with K2.2's wave
    1 (`cbf4c1d3`).
    `export-tokens.mjs` and `export-collation.mjs` write nothing.

### Phase 1 · TrackerKit foundation

Built on Linux (PR #174): with S0.2's 3, 259 tests in 30 suites, no
warnings. The counts below are each item's suites (`swift test list`).

- [x] **K1.1** `Util/Core`, the JS-semantics helpers: `JSCalendar`,
  `JSDate`/`LocalDay`/`ISOTime`, `jsRound`, `jsToFixed`, `jsNumberString`,
  `JSLocaleNumber`, `JSText`, `URIComponent`/`FormURLEncoding` (with the
  query values of `Net/HTTPTransport.swift`), `jsLocaleCompare` with
  `export-collation.mjs`'s tables, `JSFormat`'s number formats and
  `namesWords`, the date words, and `LogSink` (00 §3.10, §3.11; 01 §3.6,
  §4.11, §4.13–4.14; 04 §2.0, §3.2; 06 §3.2; vectors 01 §6.5–6.6, §6.10,
  04 §5.1, 06 §5.1); 04's steps 1 and 2 (`DayValue`). Its 2026-12-17
  follow-up (C-115, C-116): `JSDate.parseMs`, `JSDate.Forms` (`.gpx`, the
  GPX date forms) and `ISOTime.string(ms:)`, so an import's instants keep
  their milliseconds and V8's extended year reads as V8 reads it. 78 tests
  in 9 suites, the follow-up's 6 among them. What was left then is
  done (22 December 2026): `DateWords` reads every date in the Gregorian
  calendar, before 1582 too, and is handed the wall time in GMT, so no zone
  id reaches `DateFormatter`; `JSEpoch` clamps past JS's own range and never
  traps. In `en_GB` Node prints "Sept" where Foundation and Safari print
  "Sep" (00 §6.4 pitfall 12). `JSCalendar` clamps near JS's first date
  (`-271821-04-20` and `-21`), where the JS gives an Invalid Date (its
  documentation accepts it).
- [x] **K1.2** Model (373e2af): `JSONValue` and `OrderedJSON`, lenses,
  `RepoRecord`, `RecordPatch`, enums, defs, records, kinds, spaces,
  collections, the record builders and order, `FeatureFlags`, `AppInfo`,
  `Util/AtURI.swift` (owner 01), `Util/Core/JSCoercion.swift` (the
  `jsNumber` rows) and `Scale.clamp(JSONValue?)` (00 §3.1–3.4; 01 §4,
  §4.17), with the lexicon round-trip tests (01 §6, C-51). The `HealthLink`
  lens carries 20 §10's seven aggregations and `HealthCategoryMap` (the
  2026-12-17 follow-up; K3.7 no longer needs it). Then `SourceLintTests`,
  the `.none` lint over `Sources/` (C-117). 114 tests in 11 suites plus its
  rows in `ScaleTests` and `LabelsTests`, and `SourceLintTests`' 2. K2.2's
  wave 3 fold added `OrderedJSONTests.negativeZeroReadsAsZero` (01 §4.2:
  `-0`, `-0.0` and `-0e5` read as `.int(0)` through `TrackerJSON.decode`
  and `TrackerJSON.decoder`, where `JSON.parse` keeps -0, and
  `encode(.double(-0.0))` writes `0`; no stored record holds a -0), and
  `JSONCoding.swift`'s header names the difference.
- [x] **K1.3** Ids and scale: SHA-256, base32, TID (with `TID.from` and
  `tidFrom`, 09's import rkey), deterministic rkeys, `Scale`, and
  `SpaceURI` (the URI functions only) (01 §3.3–3.5, §4.10–4.12; vectors 01
  §6.1–6.4, §6.7). The leak-rule helpers are `Store/Pure/LeakRule.swift`
  (C-28), in K3.3. 37 tests in 6 suites.
- [x] **K1.4** `TrackerLabel` (`Util/Labels.swift`, 04 §3.3, C-23), `RGBA`,
  `ThemedColor`, `Contrast`; the generated tokens and `TokenOracle` from
  `ios/Tools/export-tokens.mjs` (10 §3.2–3.3), and the contrast tests (10
  §3.7, §13) with the iOS-only `--l-mark` on `--sunken` pair. 25 tests in 2
  suites; the asset half of the launch-colour check is A4.1's.

### Phase 2 · TrackerKit utils

Pure ports, each with its spec's test vectors. Port in dependency order
across the specs, not spec by spec (04 §4 "Depends on (other specs)",
05 §4.1, 06 §4, and 07, 08 and 09 §4). For example, Readings waits for 05's
`Kept` and `Connections` and 06's `FeedItem`; Project and CheckinSetup need
05's `TrackerPage` helpers. Phase 8 (07, 08, 09) threads through 04's order
in four waves (04 §4), and P10's model (14) came after 05's `Connections`
and before the library lines of K2.5 and K2.6. Each measured branch
is `measuredFigure(...) ?? <the old code>`, so the free-text vectors pass as
soon as 07's functions exist.

Built on Linux (2026-12-17): K2.1 to K2.1c, 219 tests in 15 suites; with
Phase 1, S0.2 and S0.8, 480 tests in 45 suites, no warnings. The merge of
main (#177) the same day added 7 (`Dates.dayStamp` and `stampDay` in
`DatesTests`, the goal plan in `LensRoundTripTests`): 487 tests in 45
suites. K2.2's wave 1 (2026-12-18, `cbf4c1d3`) added 116 tests in 4
suites: 603 tests in 49 suites, no warnings. Its wave 3 (2026-12-18,
`8075ecc8`) added 134 tests and 5 suites (one of the tests in
`FigureHelpersTests`): 737 tests in 54 suites, no warnings. Its docs
fold the same day added `OrderedJSONTests.negativeZeroReadsAsZero` (01
§4.2; K1.2) and pinned `canStartAgain` false in
`GoalPaceTests.aTodayThatDoesNotParse` (04 §2.21.6, C-237; still 32
tests): 738 tests in 54 suites, no warnings. Each item
was checked by a second agent against the JS with Node 22 (differential
runs over the ported functions), then by a critic pass.

- [x] **K2.1** Dates, `DurationText` (with `clockText` and `parseClock`),
  `NumMath`, `Schemes` and `Dates.routeDayWords` (04 §4 step 3's remainder
  and step 4; wave 1): `Util/Dates.swift`, `Util/Duration.swift`,
  `Util/NumMath.swift` and `Model/Schemes.swift` (04 §2.12, §3.3, §3.7;
  vectors 04 §5.12 and §5.13's Schemes rows). A day key reads as V8 reads
  `${key}T00:00:00` (the date-only forms and their range checks), and
  `initials` cuts UTF-16 code units (C-60). The number formats and
  `JSFormat.namesWords` are built (K1.1). 04's wave 1 ended with K2.2,
  which built steps 5 to 7. 53 tests in 4 suites; 58 after the merge of
  `42a9fe7` built `Dates.dayStamp` and `stampDay` (04 §2.12.1, §5.12).
- [x] **K2.1a** Units and figures (07, first half): `Util/Measure/Units.swift`,
  `Measure.swift`, `Figures.swift`, `FigureHelpers.swift` and
  `MeasureRecord.swift`, with 07 §5.1 to §5.4, `UnitsParityTests` included
  (wave 2). `defaultSystem` reads a tag as `Intl.Locale` does (its
  validity, the region and language aliases) and `deviceSystem` reads a
  region present against the table (C-158); a differential run of
  501,691 cases over 54 functions. 43 tests in 5 suites.
  `FigureHelpers.statusFigureOpts`' two `GoalStatus` overloads (07 §3.4),
  one line each over the `(type, unit)` form built here, are K2.2's
  (built with its wave 3, with one more `FigureHelpersTests` test).
- [x] **K2.1b** Workouts and routes, the core (09 §3.2, §3.6):
  `Workout.swift` (steps W1 and W2) and `WorkoutRoute.swift` (R1 to R3),
  and the declarations `TrackPoint`, `CadenceUnit` and `WorkoutSummary` in
  `WorkoutFile.swift`, which K2.1c extends, with 09 §5.1 and §5.5
  (`workout` is wave 2). Its route tests read S0.8's fixtures (all 45
  tracks); the polyline codec works on `Double`, as the JS does; a
  differential run of 59,085 cases. 66 tests in 2 suites. With K2.4a came
  09 §5.5.8's "With 07" rows (the default metrics over the bench's runs),
  which need `TrackerMetrics` and K2.2's goals.
- [x] **K2.1c** Workout files (09 §3.3 to §3.5): `GpxReader`, `FitDecoder`,
  `WorkoutFile` and `Services/WorkoutFileReader.swift` (R4 to R7; the
  package's `Services/` folder is new), exactly as 09 declares them, with
  09 §5.2 to §5.4. The GPX tokenizer is linear on unmatched `<`, as the
  web's is (#179's scanner, `d56a583`; 09 §2.2.2); `benchRunIsFitRun`
  checks K2.1b's FIT literal against the decoder. 57 tests in 4 suites. Not
  ported, as 09 §2.2.7 accepts: V8's merge order for 64 or more FIT
  sessions with mixed starts.
- [x] **K2.2** Goals, metrics, analytics, the rollup parser (04 §4 steps 5
  to 10), in two waves. **Wave 1** (2026-12-18, `cbf4c1d3`): steps 5 to 7,
  `Util/Metrics.swift` (`MetricsTests`, 39), `Util/Analytics/Rollup.swift`
  (`RollupTests`, 21), `Util/Analytics/Analytics.swift` (`AnalyticsTests`,
  42) and `Util/Analytics/GameAnalytics.swift` (`GameAnalyticsTests`, 14),
  116 tests in 4 suites. Each was compared with the JS under Node 22 in
  many zones (2,040,000 checks for `Metrics` alone, and a critic's probes
  over two million more): no mismatch outside 04's recorded differences,
  among them C-238 (a `habitStreak` target below 1 reads as 1, where the
  JS walk never ends), C-239 (a day key V8's legacy parser still reads
  past the added time, a parenthesised comment or a NUL, reads as no
  day; K2.1's `Dates.parseDayKey`) and a 00 §6.4 pitfall (an `indirect
  enum` tree's depth is capped: `Rollup.maxDepth`, 512, the
  `#rollup.expr` maxLength). **Wave 3** (2026-12-18, `8075ecc8`): steps
  8 to 10, `Util/Goals/GoalEngine.swift` (`GoalEngine` with
  `goalSeriesDays`, 04 §2.6; `GoalEngineTests`, 25),
  `Util/Goals/GoalPace.swift` (`GoalPace` with `GoalFigureFormatter`, 04
  §2.21, §3.12; `GoalPaceTests`, 32, which makes its own figure
  formatter), `Util/Pace.swift` (04 §2.15; `PaceTests`, 7),
  `Util/Goals/GoalText.swift` (with `countNouns`, `countText` and
  `goalSpan`, 04 §2.10, §3.5; `GoalTextTests`, 31) and
  `Util/Goals/GoalForm.swift` (`GoalFormModel`, 04 §2.9; `GoalFormTests`,
  38), and 07 §3.4's two `FigureHelpers.statusFigureOpts` overloads over
  `GoalStatus` (one more `FigureHelpersTests` test): 134 tests and 5
  suites. `GoalEngine` was compared with the JS under Node 22 in 35,000
  random cases across 7 zones and 6,000 realistic ones in each of 5
  zones, each other file in a differential run of its own, and a critic
  ran its own across 9 zones (about 9,300 cases in the five 2026-heavy
  zones, some 55,000 compared fields in London alone, and 5,700 to 7,000
  in each of the other four): 0 mismatches outside the differences 04
  and 00 record, among them C-237 (a plan whose origin, end or today's
  key doesn't parse draws no line and has no pace at all, `met` and
  `past` included, so a By when gone by unmet offers no Start again,
  pinned at the docs fold in `GoalPaceTests.aTodayThatDoesNotParse`; the
  head reads the goal's own status), C-179 (the goal code's tables read
  own keys), 04 §2.12.1's legacy date forms, and 00 §6.4's pitfalls 60
  (V8's powers of ten, kept in `GoalFormModel.nextCheckpoint`) and 81
  (JS `toLowerCase()`'s Final_Sigma, `GoalText.jsLowerCase`). Not
  ported, as 04 §3.12 accepts: V8's merge order for 64 or more
  checkpoints whose values don't read as numbers (the lexicon caps them
  at 12). What was left
  for other items came with them: `GoalStatus.stopped` and `Readings.fmtShort`
  with K2.4a, `goalEquals`, `goalMeasure` and `goalFigureWords` with K2.5,
  `challengeFigure` with K2.8, the form's reducer with K2.9. The Final_Sigma
  audit (00 §6.4 pitfall 81) was done over all of TrackerKit on 22 December
  2026, and the missing pins were added (`GoalPaceTests`,
  `GpxReaderTests.unmatchedTextIsLinear`).

  Step 8 is what 05's pace (K2.5, K2.6), the check-in's pace (K2.4a),
  06's `ChallengeReadings.paceLine`, `Groups.challengeFigure` and
  `ShareLog.logShareFigure` (K2.8), and the store's copy and auto-share
  (K3.5, K3.6) read.
- [x] **K2.3** The check-in model, merge, setup, and the reminder planner
  (04 §4 steps 18, 19 and 21; 03's local reminders). The flow,
  `CheckinFlow` (step 20), is K2.4a's: it prints through `Readings`'
  `fmtReal` and `fmtShort` and reads 08's `fieldVisibility` (04 §4,
  wave 4).
  **Built** on 22 December 2026. Among its suites: `CheckinModelTests` (43),
  `CheckinFlowMergeTests` (10), `CheckinSetupTests` (26),
  `ReminderPlannerTests` (8).
- [x] **K2.4** Leveling, time and clock, datasets (`DatasetSchema`'s units,
  columns and moving time, wave 3), games, journal (04 §4 steps 13 to 17:
  steps 13 and 15, `Leveling` and `LevelText`; `Dataset`, are the rest of
  wave 3, built with 14, 16 and 17), taken after K2.3 (04 §4). Projects
  move to K2.4a.
  **Built** from 21 to 22 December 2026. Among its suites: `LevelingTests`
  (27), `LevelTextTests` (5), `TimeTrackingTests` (14), `DatasetTests` (45),
  `GameTests` (8), `CricketTests` (7), `JournalTests` (12).
- [x] **K2.4a** Wave 4 (04 §4 steps 11, 12 and 20 with 08's
  `FieldPrivacy` and 07's `TrackerMetrics`), written and tested together,
  since their JS imports one another in a ring (04 §4; in Swift, one
  module, the ring is harmless):
  - 07's second half, `Util/Measure/TrackerMetrics.swift` with 07 §5.5,
    and 09 §5.5.8's "With 07" rows (in its suite or in `WorkoutTests`);
  - 08's private fields, `FieldPrivacy`, `RowLocks` and `PrivateInputs`
    (the pure half) with 08 §5.1 to §5.3 (`metricVisibilityWords` last);
  - 04's `Readings`, `ProjectModel`, `ProjectSteps` and `Completions`
    (steps 11 and 12); then `CheckinFlow` (04 §4 step 20,
    with `privacySentence`, the measured and workout cards and
    `importedRowsOn`), after `Readings` and `FieldPrivacy`. Its P9.2 pace
    (what `cardMeta` puts first, and `answerReading`'s; 04 §3.11) lands
    once 05's `TrackerPage.paceReading` and `paceClause` are built (K2.5,
    05 §2.5.14), with 04 §5.4's `pace:` rows; 5.4's other rows pass
    before it.

  After K2.1a, K2.1b, K2.2 (built), K2.4's `DatasetSchema` and
  05's `Connections.unitFor`; before K2.5, whose `TrackerDraft.buildFields`
  calls `cleanMetrics`. Then `Util/Measure/MetricForm.swift` with 07 §5.6,
  after 05's `TrackerPage.figureSpec` and `repeatsFigure`.

  **Built** on 22 December 2026. Among its suites: `CheckinFlowTests` (36),
  `FieldPrivacyTests` (31), `TrackerMetricsTests` (38), `MetricFormTests`
  (19), `ReadingsTests` (18).
- [x] **K2.4b** Books and films' model (P10, D-31; 14 §4's L1 to L4):
  `Util/Trackers/Library.swift`, `LibraryBooks.swift` and
  `LibraryFilms.swift` (one `enum Library`; 14 §3.1 to §3.6), with
  `LibraryTests` (14 §5.1, every row in `America/Los_Angeles`, 14 §5.0).
  L1 first, then L2 and L3, then L4 (the head, the row and the tile;
  §5.1.17's rows 1 to 3 once all three files are in). After 01's
  `JSONValue` and `RepoRecord`, and 05's `Connections` (`getByPath`,
  `recordLocalDate` with the bare day, 05 §2.21.2): port `Connections`
  from K2.7 first, with 05 §5.15's bare-day rows green, and `GlyphName`
  with `.book` and `.film` ahead of the rest of K2.5's `TrackerGlyph`
  (the enum alone; 05 §4.2 step 1). Rows 3 and 4 of §5.1.16 go through
  `Connections.deriveEntries`. 05's six readers of `Library`
  (`TrackerGlyph`, `OneTap`, `TrackerForm`, `TrackerPage`, `BoardTiles`,
  `HomeModel`) come after it.
  **Built** on 22 December 2026. Among its suites: `LibraryTests` (39).
- [x] **K2.5** Tracker drafts, forms, settings, the spec parser, presets,
  glyphs; `TrackerPage`'s `missingState` and `remoteReadFailure` and
  `OwnRecords` (05 §2.5.8, §2.36), which K2.8 needs. `TrackerDraft`,
  `TrackerForm`, `Spec`, `TrackerSettings` and `Kept` wait on K2.1a,
  K2.1b (through `WorkoutSubject`, C-183) and K2.4a; land `TrackerPage`'s
  Phase 8 functions (`figureSpec`, `repeatsFigure`, `metricTiles`,
  `workoutWeek`, `workoutRowWords`) before K2.6's `BoardTiles.metricLines`
  and `HomeModel`. Presets (with their regenerated resource) can land after
  K2.1a; `TrackerGlyphTests` reads the presets fixture as rerun at
  `7ad3c23` (`film-log` and `film-count` draw `film`), committed with
  K2.2's wave 1 (`cbf4c1d3`, S0.10).
  Since P9.2 the goal's movers and blockers (`TrackerDraft`,
  `TrackerForm`: `mapGoalFigures`, `checkpointProblemCount`,
  `countFromDay`, `goalSpan`) and `TrackerPage`'s pace (05 §2.5.14, with
  05 §5.5.2 green before K2.6's `BoardTiles` and `HomeModel`) come after
  K2.2's step 8 and GoalText (built; 05 §4.2 steps 4 and 5). Since P10
  `TrackerGlyph`, `OneTap`'s library action, `TrackerForm` (`kindOf`,
  `pickLibrary`, `inputWords`, the blocker, `logsItself`) and
  `TrackerPage`'s library head wait on K2.4b.
  **Built** on 22 December 2026. Among its suites: `TrackerDraftTests` (32),
  `TrackerFormTests` (33), `SpecTests` (15), `OnboardingPresetsTests` (10),
  `TrackerGlyphTests` (19), `TrackerPageTests` (14), `OwnRecordsTests` (5).
- [x] **K2.6** The Home model, boards, tiles, charts, dashboards, one-tap,
  quick log, guardrails (05). `HomeModel.rankLine` needs 06's
  `Groups.gapWords` (C-108): port `Groups` from K2.8 first. 10's
  `TrackerRowDetails` (`DesignTokens/A11yText.swift`) lands with or before
  `BoardTiles.metricLines`, which returns it (C-193). The pace in a few
  words on the rows, the tiles and Home (`paceClause`; 05 §5.5.2) waits on
  K2.5's `TrackerPage` pace, and the library row, tile and Home lines
  (`libraryRowWords`, `libraryTile`) on K2.4b.
  **Built** on 22 December 2026. Among its suites: `HomeModelTests` (57),
  `BoardGroupsTests` (14), `BoardTilesTests` (16), `ChartModelsTests` (16),
  `DashboardTests` (32), `OneTapTests` (8), `QuickLogTests` (8),
  `EntryGuardrailsTests` (5).
- [x] **K2.7** Connections, export, folders, images, emoji search, first run,
  the landing (now the board's tiles only), You, Agent instructions (space
  trackers left out) (05). `Connections` is a leaf and lands first, ahead
  of K2.4b (05 §4.2 step 1). `ExportData` and `AgentInstructions` wait on
  K2.1a, K2.1b and K2.4a; `FirstRun.areaWrites` on K2.7a; `YouSettings`'
  Units row on K2.1a. `YouSettings.signOutMessage` gains `hasHealth:`
  (C-236) and needs 03's pure `Util/Auth/AccountList.swift` (`AccountEntry`,
  `carryOnWords`, with 03 §5.2a's `AccountListTests`), which lands with or
  before it.
  **Built** on 22 December 2026. Among its suites: `ConnectionTests` (26),
  `ExportDataTests` (28), `FolderMembersTests` (5), `EmojiSearchTests` (9),
  `FirstRunTests` (17), `LandingTests` (12), `YouTests` (12),
  `AgentInstructionsTests` (14).
- [x] **K2.7a** Areas (08, P8.4 and P8.7): `AreaTemplates` and `Areas`, with
  08 §5.4 and §5.5. After 05's `OnboardingPresets`, `TrackerList`,
  `FolderMembers` and `Drafts.presetFields`, and 06's `Permalinks` (port it
  from K2.8 first). 05's `BoardGroups`, `FirstRun.areaWrites` and
  `TrackerForm.folderChoices` read it, so they are finished after it.
  **Built** on 22 December 2026. Among its suites: `AreasTests` (31),
  `AreaTemplatesTests` (5).
- [x] **K2.8** Social: feed, friends, groups, spaces, challenges, engagement,
  moderation, notifications, profile, referrals, rich text, share, OG and
  `AppLinks.shareDestination`, permalinks (06). `FriendsFeed` and
  `Engagement` read 05's `OwnRecordsState`. After K2.1a, K2.4a's
  `FieldPrivacy` and K2.1b (the workout branches; `AppLinks.ogRouteParam`
  after `WorkoutRoute.coarseRoute`, both built). `ShareBoard` takes 05's `Dashboard`.
  Since P9.2 `ChallengeReadings.paceLine`, `Groups.challengeFigure` and
  `ShareLog.logShareFigure` come after K2.2's step 8 (built; 06 §2.19,
  §2.23, §2.25). Its tests go in
  their sources' subfolders of `Tests/TrackerKitTests/Util/` (00 §4.6).
  **Built** on 22 December 2026. Among its suites: `FeedItemTests` (23),
  `FriendsFeedTests` (39), `GroupsTests` (27), `SpacesTests` (7),
  `ChallengeTests` (22), `EngagementTests` (10), `ModerationTests` (10),
  `ReferralsTests` (7), `RichTextTests` (10), `ShareTextTests` (22),
  `OGTests` (6), `PermalinksTests` (6).
- [x] **K2.9** The screen specs' TrackerKit halves (10 §13, 11 §16, 12 §13,
  13 §20): `GatePhase`, `SyncWords`, `Paths`/`RouteParser`, `OverlayQueue`,
  `KeyboardRules`, `Theme`, `CheckinFlowEngine`, `ChartGeometry`,
  `A11yText`, `StepValue`, `PageTransition`, `publicPageOf`, `LoadNotice`
  and the rest, at 00 §4.1's paths with 00 §4.6's
  suites. Since Phase 8 and P9.1 also: `DesignMetrics` (A4.1 reads it);
  `RouteLineLayout` and `AmountFit`; `StepValue`'s `decimals` rounding and
  `stepText`; `A11yText`'s TrackerRow words (`detailLineText`,
  `trackerRowSpokenName`); 12's `NewAreaDraft`, `AreaEdit` (after K2.7a)
  and `LineBreaks` (`FolderSheetDraft` is dropped); `SettingsWords`
  (C-204) and the Phase 8 exports of `TrackerForm` and `GoalForm`, after
  07's, 08's and 09's ports; and 11's `SignInIdentity`. Since `7ad3c23`
  also: 10's `ScrollEdgeState` (`DesignTokens/ScrollEdgeState.swift`, with
  `ScrollEdgeStateTests`), `StarSteps` (in `StepValue`),
  `A11yText.starText`, `ProgressBarGeometry` (in `ChartGeometry`) and
  `DesignMetrics.fadeEdge` and `fadeFoot` (10 §13); 12's `GoalFormState`
  plan helpers (`timeHours`, `goalUnit`, `planLook`, `currentFigure`,
  `checkpointNameExample`; 12 §13, with `GoalFormStateTests`), after
  K2.2's step 8 and GoalText (built); and `OverlayQueue`'s `.library`
  kind (11 §2.8, check-shell L602 and L606 to L609). The store-backed
  models (`LevelingModel`, `Store/Social/*`) come after K3.5.
  **Built** on 22 December 2026. Among its suites: `GatePhaseTests` (7),
  `SyncWordsTests` (3), `PathsTests` (13), `OverlayQueueTests` (4),
  `KeyboardRulesTests` (5), `CheckinFlowEngineTests` (43),
  `ChartGeometryTests` (32), `A11yTextTests` (31). `FolderSheetDraft` was
  never needed.
- [x] **K2.10** The Health opt-in core (25 §2, §9.4, §9.6; 20 §4, §9, §11):
  `HealthPolicy`, `HealthConsent`, `HealthGate`, `HealthAccess`,
  `HealthLinkFlow`, `HealthJoinConsent`, `HealthReview`, `HealthWords` and
  `HealthCopyScope`, with
  25 §9.6's vectors (P1–P29, S1–S8, R1–R9, T1–T12, F1–F18, W1–W22, D1–D10,
  Q1–Q2) in `HealthConsentTests`. Also 20's pure files, so the gate is
  tested on Linux: `HealthMetric` ids with `isWritable` and the new
  `HealthMapping` (20 §9's table as data), `HealthSyncID`, `Intervals`,
  `MoodMapping`, `HealthDayValue`. After K2.9, and after K2.4a and K2.1b,
  whose `privateFieldKeys`, `routeVisibility`, `orderedColumns`,
  `storedSportOf` and `countWords` the new vectors read.
  **Built** on 22 December 2026. Among its suites: `HealthGateMatrixTests`
  (3), `HealthLinkFlowTests` (20), `HealthWordsTests` (17),
  `HealthLogicTests` (14).

### Phase 3 · Network, services, store

- [x] **K3.1** Net: transport, encoding, `BFFClient`, the `AuthSession`
  state machine, the repo agent, the PostgREST AppView client, public
  Bluesky, the identity resolver (its errors keep the HTTP status, C-107),
  `CallbackQuery` (03 §3), with fake-HTTP tests (03 §5). Since #166 and
  P9.1 also:
  - write access: `WriteAccess` and its value types first, then
    `BFFClient`'s `grants`, `hasWriteAccess` and `requestAccess`, the
    `SCOPE_MISSING` tagging (C-130), then `AuthSession`'s (03 §5.2 rows 22
    to 31, §5.17's `WriteAccessTests`); since P10 with `allowedFor` and
    the list form of `hasWriteAccess` (03 §3.4), and the caller is 14's
    book and film sheets (C-132);
  - several accounts (03 §2.2a): `AccountList` (§5.2a, if K2.7 hasn't
    brought it), the token store's per-account members, `BFFClient`'s
    accounts (§5.2 rows 32 to 34), `AuthSession`'s accounts over a fake
    coordinator (row 35), and the calls `as did` and `agent(as:)` (row 36;
    a write goes out as its own account, C-128);
  - `WebAuthenticator.authenticate(url:callback:)` with `NativeCallback`
    (C-135), and `resolveAuthURL`'s failure keeping its code, so S0.5's
    `NATIVE_CONSENT_UNSUPPORTED` reaches the words (C-137);
  - since P10, `AppConfig`'s `bookhiveURL` and `wikidataSparqlURL` (03
    §3.2; the Info.plist keys `TrackerBookhiveURL` and
    `TrackerWikidataSparqlURL`).

  **Built** on 22 December 2026. Among its suites: `HTTPTransportTests`
  (16), `BFFClientTests` (34), `AuthSessionTests` (25), `RepoAgentTests`
  (7), `AppViewClientTests` (20), `IdentityServiceTests` (20),
  `CallbackQueryTests` (5). Against a scripted host, not the deployed
  backend.
- [x] **K3.2** Services and `LiveStoreServices` (03 §3): every social read
  takes `onError:` and `localOutgoing:`, and block reads fail closed (C-99).
  Also `SpaceService.loadSpaceBundle`'s parts (§5.6) and
  `FeedService.enrichEntries`' Phase 8 keys (§5.10), after K2.8's
  `FeedItem`; `IdentityService` (§5.13a, the sign-in lookup) after K2.9's
  `SignInIdentity`; and `LiveStoreServices`' writes through
  `client.agent(as: did)` (C-128), which K3.6 needs. Since P10 also 14's
  `CatalogService`, `LibraryService` and `LibraryWriteWords` (14 §4's L5,
  §3.7, §3.8), with `CatalogServiceTests` and `LibraryServiceTests` (14
  §5.2, §5.3) over fake HTTP, after K2.4b and K3.1's `RepoAgent`,
  `HTTPTransport`, `AppConfig` and errors.
  **Built** on 22 December 2026. Among its suites: `TrackerServiceTests`
  (24), `FeedServiceTests` (29), `ChallengeServiceTests` (16),
  `SpaceServiceTests` (22), `LiveStoreServicesTests` (7).
- [x] **K3.3** Store foundations: leaf stores (with `ToastCenter`'s
  `actionTTL` and `hold`, `SyncStatus.waited`, `CelebrationCenter.retract`),
  the outbox and its JSONL log, snapshots, the pure store logic including
  `LeakRule` (02 §4 steps 1–5). Since Phase 8 and P9.1 also:
  `OutboxOp.since` and `versions` and the `{"puts"}` batch line; the pure
  `DrainOrder`, `PartVersions` and `WriteLedger` with 02 §5.27 to §5.30;
  `ToastCenter`'s `leaving` and `leaveInterval` (C-125) and `clear`, and
  `ComposeRequests.clear`; and `Store/Core/StoreTypes.swift`'s plain types,
  the import's included (`ImportWorkout`, `ImportResult`, `ImportSkip`,
  `ImportSkipReason`, `ImportRoutes`, `RouteWriteState`).
  **Built** from 21 to 22 December 2026. Among its suites:
  `SmallStoresTests` (14), `OutboxTests` (16), `OutboxLogTests` (17),
  `SnapshotTests` (20), `LeakRuleTests` (6).
- [x] **K3.3a** The import's model (09 §3.7 and §3.8):
  `WorkoutImport.swift` and `WorkoutImportState.swift` (W3 and W4), with
  09 §5.6 and §5.7. After K2.1c, K2.4a (`routeVisibility`), K2.5
  (`TrackerForm`'s route words and `TrackerPage.dayWords`) and K3.3's
  import types.
  **Built** on 22 December 2026. Among its suites: `WorkoutImportTests`
  (34), `WorkoutImportStateTests` (13).
- [x] **K3.4** `TrackerStore` core and the entry actions (02 §4 steps 6–7),
  with the `noAccount` guard first in every mutation, refused writes and the
  one dropped-write toast, `retrying`, the early preferences publish, and
  `loadFacts`, `ownRecords` and `ownBlockRead` (00 §3.18, C-97 to C-100).
  Also, after K2.1a, `unitsViewer`, `localeChanged` and the app's locale
  glue (02 §4 step 6, §3.9) with 02 §5.34.
  **Built** on 22 December 2026. Among its suites: `StoreCoreTests` (20),
  `EntryActionsTests` (10), `RefusedWritesTests` (5), `DrainOrderTests` (3).
- [x] **K3.5** Trackers, projects, folders, challenges, social, dashboards,
  singletons, check-ins (02 §4 steps 8–10). Also the create, update, copy
  and clone backstops (07's `cleanMeasure`, 08's `cleanFieldPrivacy`, 09's
  `cleanRoutes`), the `entryMode` lock and the workout clone, with 02
  §5.33, and `setUnits` with the singletons. Since P9.2 the copy's
  restart (`restartedGoal`, `startDate` re-stamped; 02 §4 step 8, §5.33)
  comes after K2.2's step 8 (built).
  **Built** on 22 December 2026. Among its suites: `TrackerWritesTests`
  (18), `ProjectStoreTests` (9), `FolderStoreTests` (6),
  `ChallengeStoreTests` (8), `SocialStoreTests` (6), `DashboardStoreTests`
  (5), `SingletonTests` (13), `CheckinStoreTests` (15).
- [x] **K3.5a** Books and films' store and sheet models (14 §4's L6 and
  L7): `Store/LibraryStore.swift` (`LibraryStatus`, `LibraryEntry`,
  `LibraryAccount`, `LibraryStoreEnvironment`; 14 §2.10, §3.9) with
  `LibraryStoreTests` (14 §5.4) over a fake environment, so the count
  (02's `syncLibraryCount`) is a fake until K3.6; then
  `CatalogSearchState`, `LibrarySheetState` and `LibraryPartsWords` (14
  §3.7, §3.10) with `CatalogSearchStateTests` and `LibrarySheetStateTests`
  (14 §5.5). After K3.2's library services, K3.3's `StoreClock` and
  `ConnectivityProvider`, K3.4's `did`, and K3.1's
  `RequestAccessOutcome` and `AccessWords`. 02 §3.10's sign-out calls the
  store's `reset()` (K3.6).
  **Built** on 22 December 2026. Among its suites: `LibraryStoreTests` (15),
  `LibrarySheetStateTests` (15).
- [x] **K3.6** Spaces, connections, auto-share, notifications (02 §4 steps
  11–13). Since P9.2 and P10: the connections take
  `syncLibraryCount` and `records:`/`capped:` (02 §2.11, §5.20; the live
  half of K3.5a's environment), and the auto-share goal latch keys on a
  goal counting from its start (02 §2.12, §5.15), after K2.2's step 8
  (built). Then, each with its tests:
  - the private parts (step 11a, 02 §5.31 and §5.32), after K2.4a's
    `FieldPrivacy` and K3.2's `loadSpaceBundle` parts;
  - the area selectors and writers (step 11b, 02 §5.35 and §5.32's area
    rows), after K2.7a;
  - the import, `importWorkouts` with `routeWriteState` and
    `heldEntryRkeys` (step 11c, 02 §5.36 and §5.32's import rows), after
    K2.1b and K3.3a;
  - several accounts (step 14a, 02 §5.37), after K3.1's accounts and
    K3.2's writes as their own account: `changesLeft` and
    `unkeptChanges` (one `unsyncedChanges` until 26 December),
    `deviceClock(of:)`, `forgetAccountOnDevice`, `SnapshotCache.json` and
    `remove`, `SpaceStore.forgetCache(of:)`, `NotificationStore.reset`,
    `StoreSignOut`'s switch and forget with `leaving` and `arrived` (and,
    since P10, `libraries:`, step 14b: 02 §3.10, §5.37),
    `CelebrationCenter.reset()` and the `AccountChangeHandler` protocol.
    The app's `AccountChangeHub` (C-129) is wired in A4.3; each module's
    handler joins it with that module.

  **Built** from 21 to 22 December 2026. Among its suites: `SpaceStoreTests`
  (15), `PartsStoreTests` (22), `PartsRefusalTests` (30), `AreasStoreTests`
  (38), `ConnectedSyncTests` (15), `SharingStoreTests` (21),
  `AccountsStoreTests` (12), `NotificationStoreTests` (9).
- [x] **K3.7** The widget snapshot, the intent inbox and the Health overlay
  (00 §3.17), with 25's consent half (25 §9.2, §9.5): `HealthDeviceStore`
  over an injected `HealthDeviceFile` (a read that throws holds writes until
  `reload()`, another version is moved aside, `update` says whether it
  reached disk); the gated `TrackerStore+Health` path (overlay always, outbox
  only on `.publish`); the merge rule (a stored manual day wins) and
  `glanceEntriesByTracker`, with its workout rule (C-209); the drain
  re-check of `auto` puts, the `origin: "health"` re-check and the purge
  with their part ops (C-210); *Delete them* by the ledger's `copied`;
  `Outbox.removeQueued(where:)` and the purge on stop;
  `HealthOverlay.removeAll(did:)` (C-216); `IntentInbox`'s
  `InboxRequest.did` (C-223); and the Health clean-up through the
  account-change hub (C-47). After K2.10 and K3.6's several-accounts step.
  **Built** on 22 December 2026. Among its suites: `WidgetSnapshotTests`
  (11), `IntentInboxTests` (10), `HealthDeviceStoreTests` (9),
  `HealthOverlayTests` (7), `HealthPassTests` (27).
- [x] **K3.7b** The Health workouts core (20 §7.6): `HealthWorkouts`,
  `HealthWorkoutLedger`, `HealthWorkoutLedgerStore` and
  `TrackerStore+HealthWorkouts` (the pass against a fake `HealthSource`),
  C-209's view and C-210's marked ops, with `HealthWorkoutTests` (20 §11).
  After K3.7, K2.1b, K2.1c, K3.3a and K3.6 (the import and the
  several-accounts step, for C-216).
  **Built** on 22 December 2026. Among its suites: `HealthWorkoutPassTests`
  (28), `HealthWorkoutVectorTests` (6). `HealthWorkoutLedgerFileStore` was
  not written: `HealthDeviceFileStore` is the one file code.
- [x] **K3.8** Supporters in TrackerKit (24 §6): `SupportPlans`,
  `AppStoreSubscription` and the readings, `SupportSheetModel` (with
  `isMine`), `SupportWords`; `SupporterService`'s `appAccountToken` and
  `verifyAppStore` and `SupporterInfo.sources`; `AppConfig`'s `termsURL` and
  `privacyPolicyURL`; `SupportModel`'s App Store inputs (the token also
  loads when `storeChanged` reports a tokened subscription) and its account
  change, `accountChanged(to:)` and `forgetToken(of:)` (24 §6.7). Suites:
  `SupportSheetModelTests` (24 §6.8), the new `SupportModelTests` and
  `SocialServicesTests`' cases (24 §10.1, its P9.1 rows included). After
  K3.2 and K3.5.
  **Built** on 22 December 2026. Among its suites: `SupportModelTests` (26),
  `SupportSheetModelTests` (27).

### Phase 4 · App shell and design system

- [x] **A4.1** Tokens in SwiftUI: colours through a `nonisolated` dynamic
  provider (00 §6.4), type with Dynamic Type, metrics, shapes (10 §3–5).
  Also the asset half of the launch-colour check: `LaunchBackground`
  equals `NeutralTokens.page` (moved from K1.4).
  **Built** on 22 December 2026. Among its suites: `ColourTokenTests` (9),
  `FontTests` (5), `TypographyTests` (9), `LayoutTests` (12).
- [x] **A4.2** Every primitive, the page-structure primitives and
  `ConceptIcon`, plus a DEBUG gallery screen (10 §6–7, §9–11). Since Phase
  8 also `RouteLine` (no basemap, C-198), `.justDone`, ProgressBar's
  `.tint` tone and moving fill, TrackerRow's `details`, Tile's
  `valuePending`, AmountInput's and Stepper's `decimals` and fitted
  figure, ListRow's `density` and lit-row rules (10 §9.6), `RowIcon` 36,
  Disclosure's row alone, FeedCard's `media`, the toast's and UndoStrip's
  motion, and gallery pages matching the web gallery's sections 20 to 23.
  Since `7ad3c23` also `StarRating` (10 §9.4, with its UI test),
  `ScrollFoot` and `.scrollFoot(…)` (10 §6.5, §9.2), `.scrollEdges(_:)` (a
  drawn mask over `onScrollGeometryChange`) on `SheetScaffold`'s body (10
  §9.7), `InspectorPanel`'s (10 §9.2) and the Ledger's sideways scroller
  (10 §9.9), ProgressBar's `mark` (10 §9.8) and `SolidHero`'s
  `progress.mark` (10 §9.6), the `film` glyph asset (10 §7); ListRow's
  second initialiser, with `subtitle` and `value` as drawn views and an
  `a11yValue` (10 §9.6); DayPicker bound to TrackerKit's `DayChoice` with
  `range: PartialRangeThrough<Date>` (10 §9.4; after K2.5's
  `TrackerPageLog`, where 05 declares `DayChoice`); `ConceptTextArea`'s
  cap, a browser's `maxLength` in UTF-16 units (10 §9.5); `SheetScaffold`'s
  head with and without a leading, and the rule for a foot `Close` beside
  the ×, both kept, the foot's carrying `.cancelAction` (10 §9.7); and
  their gallery specimens (10 §11), with one each for a sheet with a
  leading and a row with drawn slots. After K2.9's `ScrollEdgeState`,
  `StarSteps` and `ProgressBarGeometry`. Check on a device what 10 §6.5
  and §12 item 16 mark unverified (23 §6.6's checks, 23 §8 item 14; Known
  risks).
  **Built** from 22 to 24 December 2026. Among its suites: `PrimitivesTests`
  (20), `ChoosingTests` (14), `FieldTests` (13), `ListTests` (22),
  `ChartTests` (17), `GalleryAuditTests` (11), `ReleaseSourceTests` (3). The
  gallery opens with `-gallery <page>`, in Debug only.
- [x] **A4.3** The app:
  - `TrackerApp` and `AppContainer` (00 §3.15, C-41).
  - The gate, the phone `TabView` and iPad `NavigationSplitView`, the router
    and deep links (00 §3.14; every received URL per C-96), toasts (C-105),
    sync status, the running-clock accessory, theme (11 §1–2).
  - Each page's own loading shape (`BootPlaces`), `LoadErrorCenter` and
    `LoadRetry`, focus back to the opener (`RouteFocus`), `RecordUriState`,
    and 10 §5.5's motion through `PageTransition` (11 §2.1, §2.16–2.18).
  - The app glue (02 §3.9, 02 §4 step 14): connectivity, foreground resync,
    boot and sign-out; and `Tracker/App/AccountChangeHub.swift`, the one
    hub for every account change (C-129), set by `AppContainer.live()`.
  - The `app.ethogram.refresh` background task
    (`Platform/Background/BackgroundTasks.swift`, C-44).
  - Since `7ad3c23`: the `hardwareKeyboard` environment set at the scene
    root from `GCKeyboard.coalesced` (whatever the Keyboard shortcuts
    setting says; 10 §6.5, 11 §2.3), the `.library` overlay (11 §2.8;
    the sheet itself is A5.10a's), and `AppConfig`'s two Info.plist keys
    for the catalogue (03 §3.2).
  - A DEBUG `-fixture <variant>` launch argument that boots
    `AppContainer.preview` with a fixed clock at the fixture's moment: the
    iOS counterpart of `scripts/preview/shoot.mjs`, which every screen
    comparison uses.

  **Built** from 22 to 24 December 2026. Among its suites: `AppRouterTests`
  (54), `AppContainerTests` (22), `DeepLinkTests` (5), `ShellTests` (13),
  `PadShellTests` (2), `ShortcutTests` (6), `OverlayTests` (12). One shell
  stands in for the two the spec had, so crossing the width keeps the page
  (C-14). The pages open in each place come back after iOS ends the app
  (`KeptPlaces`, 11 §2.8); a flow or a sheet doesn't (I-120).
- [x] **A4.4** Sign in, create an account, the landing, not found, and the
  Keychain token store (11 §10–12; 03 §3). The sign-in is steps since P9.1
  (Welcome back, the handle, "Is this you?"); Welcome back can ship before
  the Accounts sheet (A5.17). Needs S0.5 deployed, and K3.1 and K3.2 (the
  accounts and the sign-in lookup). The landing is a board of real tiles
  since P7.5, so it also needs K2.7's `LandingModel` and A4.2's `Tile`; its
  legal links (and Settings' About rows) need 24 §9.2's `TrackerTermsURL`
  and `TrackerPrivacyPolicyURL` and a published `/privacy` page with the
  iOS facts (I-48, I-74) before a build goes to App Review or to testers
  outside the owner's team.
  **Built** from 21 to 22 December 2026. Among its suites: `SignInFlowTests`
  (10), `AuthScreensTests` (6), `KeychainTokenStoreTests` (5), `LaunchTests`
  (1). Its https callback is S0.6's last check. Nobody has signed in to a
  real host with it.

### Phase 5 · Screens

- [x] **A5.1** Home (11 §3).
  **Built** on 22 December 2026. Among its suites: `HomeTests` (12),
  `HomeUITests` (8).
- [x] **A5.2** The check-in and its summary (11 §4–5), with
  `WorkoutFormView`'s rewrite and the measured amount card (after K2.1a,
  K2.4a's locks and K2.1b), and the imported-workout linking: an imported
  `auto` row answers that day's card (after K3.6's import).
  **Built** on 22 December 2026. Among its suites:
  `CheckinSessionViewModelTests` (5), `CheckinCardsTests` (15),
  `CheckinUITests` (12), `CheckinHealthTests` (7).
- [x] **A5.3** Check-ins, one check-in's setup, local reminders (11 §6–7).
  Reminders follow the active account: a change removes the last
  account's and plans the next one's (C-197).
  **Built** on 22 December 2026. Among its suites: `CheckinsPageTests` (4),
  `CheckinSetupViewModelTests` (10), `ReminderCenterTests` (11),
  `CheckinsUITests` (5). Reminders were seen in a simulator.
- [x] **A5.4** The log sheet and the journal composer (11 §8), with
  `WorkoutLogBody` (§8.4) and the measured inputs, after the same ports as
  A5.2's workout card.
  **Built** on 22 December 2026. Among its suites: `LogSheetViewModelTests`
  (23), `LogSheetTests` (8), `EntryPhotosTests` (4).
- [x] **A5.5** First run (11 §9).
  **Built** on 22 December 2026. Among its suites: `FirstRunViewModelTests`
  (22), `FirstRunBarTests` (3), `FirstRunProfileTests` (5).
- [x] **A5.6** Trackers list, areas on the list, New area, board (12 §2–4,
  §3.1 and §3.2, without §4.6). Build 12 §1.5's shared cards first
  (`LoadNotice`, `MissingRecordView`). After K2.7a and K3.6's area writers
  (`setAreaMembers`, `seedArea`, `createArea`).
  **Built** on 22 December 2026. Among its suites: `TrackersViewModelTests`
  (12), `TrackersTests` (14), `NewAreaViewModelTests` (3).
- [x] **A5.7** Custom boards and charts (12 §5–6).
  **Built** on 22 December 2026. Among its suites: `DashboardViewModelTests`
  (13), `BoardsTests` (7), `ChartSheetStateTests` (8).
- [x] **A5.8** A tracker's page, the iPad board inspector, each substrate's
  parts, someone else's tracker (12 §4.6, §7–9). Since Phase 8 also the
  metric tiles (§7.11), a workout's route head and parts (§7.12, §8.7),
  the private holds (§7.3, §8.3) and someone else's tiles (§9.1, §9.3),
  after K2.4a and K2.1b; and Import from a file (§7.13) with 09's
  `WorkoutImportViewModel` (W5), after K3.6's import, K2.1c and K3.3a, 23's
  `PickedFiles` (returning `WorkoutFileBytes`) and `WorkoutFileTypes`, 00
  §1.3's proposed edit 11 (the GPX type declaration, 23 §6.18) and 11's
  `.import` overlay. Since P9.2 the head's pace note and the bar's mark
  (§7.6) and Pace and Checkpoints with Start again and Add (§7.14), after
  K2.5's `TrackerPage` pace and A4.2's ProgressBar `mark`; Pace and
  Checkpoints (`GoalPlanView`) also read 04's `ProjectModel.goalPartsHold`
  (04 §4 step 11, wave 4), so they wait on K2.4a (K2.2's wave 3 is
  built); since P10 the
  foot pinned through `.scrollFoot` (§7.4) and a library tracker's head,
  foot and body slots (§7.3, §7.4, §7.6), whose parts are A5.10a's.
  **Built** on 22 December 2026. Among its suites:
  `TrackerPageViewModelTests` (38), `TrackerPageTests` (8),
  `RemoteTrackerTests` (4), `TrackerPartsUITests` (8), `ImportSheetTests`
  (4). The import sheet reads files up to 100 MB (I-70).
- [x] **A5.9** Tracker settings (12 §10), with Measures, Sport, Areas, a
  column's Who can see it, the workout editor and Routes, Metrics and the
  export notes: after K2.4a's `MetricForm`, K2.7a, K2.1b, and K3.6's
  `privatePartSpace`, `ensurePersonalSpace`, `partsState` and
  `toggleFolderMember`. Since P9.2 the goal's plan, Counts, By when and
  Checkpoints with their blockers, `?add=checkpoint` (§10.6, §10.11), after
  K2.9's `GoalFormState` plan helpers; since P10 a library tracker's How
  you log it, Check-ins and From another app (§10.5, §10.7, §10.9: 14's
  `LibrarySectionView` in place of the connection's fields).
  **Built** on 22 December 2026. Among its suites:
  `TrackerSettingsViewModelTests` (14), `TrackerSettingsTests` (10),
  `CategoryListEditorTests` (6).
- [x] **A5.10** New tracker: the four steps and the one page, with A
  workout and its sport, Measures, a column's Who can see it and areas
  (12 §11): after A5.9's ports. Since P9.2 the goal step's plan (§11.5);
  since P10 Books and Films after A game (§11.3, 14's
  `LibraryDraftFields`) and the steps' foot through `.scrollFoot(hint:)`.
  **Built** on 22 December 2026. Among its suites:
  `NewTrackerViewModelTests` (11), `NewTrackerTests` (12),
  `CreateColumnsTests` (7).
- [x] **A5.10a** Books and films' screens (P10, D-31; 14 §6 to §10):
  `LibrarySheetViewModel`, the book and film sheets with their search,
  `LibraryPartsView` (the shelf, the diary and the watchlist),
  `LibrarySectionView`, `CoverView` and `LibraryDraftFields`, in the
  slots A5.8, A5.9 and A5.10 leave. After K3.5a, A4.2's `SheetScaffold`,
  `ConceptSearchField`, `StarRating`, `DayPicker` and `LoadingRegion`,
  A4.3's `.library` overlay and 13's `ConfirmSheet` (C-39); the step-up
  through K3.1's `requestAccess` (C-132). Its shots are 14 §10.8's
  (F7.2).
  **Built** on 22 December 2026. Among its suites:
  `LibrarySheetViewModelTests` (19), `LibraryUITests` (8).
- [x] **A5.11** Friends, the activity page, people search, Discover (13 §2),
  with the card's route (after 12's `RouteFigureView` and K2.1b).
  **Built** on 22 December 2026. Among its suites: `FriendsPageTests` (5),
  `FriendCardTests` (8), `ActivityPageTests` (7), `DiscoverPageTests` (4),
  `FriendsUITests` (8).
- [x] **A5.12** Profiles, report and block, notifications (13 §3–5).
  **Built** on 22 December 2026. Among its suites: `ProfilePageTests` (15),
  `ModerationTests` (6), `NotificationsTests` (6).
- [x] **A5.13** Groups, challenges, Start something together, leaderboard
  (13 §6–9). The stopped challenge (§7.6) after K2.4a's
  `challengeCountProblem` and K2.8's `challengeProgressFor`; `ChallengeRow`
  and `UnreadRow` with `compact:`, before A5.13a. Since P9.2 the pace
  under your figure and on Home's card (§7.4), after K2.8's `paceLine`;
  since P10 a library tracker's foot on the challenge opens its sheet
  (§7.7), after A5.10a.
  **Built** on 22 December 2026. Among its suites: `GroupPageTests` (17),
  `ChallengePageTests` (16), `ChallengeSheetsTests` (10), `GroupsUITests`
  (5), `ChallengeUITests` (8).
- [x] **A5.13a** An area's page (12 §3.3 to §3.7; the `.area` route of
  00 §3.14): it draws A5.6's tracker rows and A5.13's `ChallengeRow`.
  After A5.6, A5.8 and A5.13.
  **Built** on 22 December 2026. Among its suites: `AreaViewModelTests`
  (12), `AreaUITests` (8).
- [x] **A5.14** You, achievements, edit profile (13 §10, §13, §15).
  **Built** on 22 December 2026. Among its suites: `YouTests` (12),
  `YouUITests` (11), `InviteAndProfileDraftTests` (11).
- [x] **A5.15** Settings and its sheets, invites and referrals, private
  spaces, blocked accounts, Agent access (I-39) (13 §11–12, §14, §16–17),
  with the Units row and sheet (after K2.1a and K3.5's `setUnits`), Your
  data's parts hold (after K2.7's `accountPartsHold`) and the legal rows,
  which open the Safari sheet (C-206, I-74). The Support row's
  sheet is N6.5's, the Apple Health row and screen N6.3b's.
  **Built** on 22 December 2026. Among its suites: `SettingsTests` (21),
  `SettingsRowsTests` (11), `PauseCheckinsViewModelTests` (2),
  `SpacesCreateTests` (4).
- [x] **A5.16** The signed-out public pages (D-22, 00 §8 I-3): the router's
  public routes, `PublicBar` and Back on a cold visit (11 §2.15, C-102), then
  the read-only variants of a tracker and its history (12 §9.4) and of a
  profile, a challenge and a check-in (13 §1.5), with 10's read-only
  primitive forms (FeedCard's figures); public pages carry no App Intents
  entity (21 §9). Reached only through a link the app
  receives, so it waits for I-7's universal links to matter; drop it if the
  owner keeps iOS sign-in-first. After A5.8, A5.12 and A5.13.
  **Built** on 22 December 2026. Among its suites: `PublicPagesUITests` (8),
  `RemoteTrackerPageTests` (4). Reached only by a link the app is handed
  until I-7.
- [x] **A5.17** Accounts on this device (P9.1, D-29): the Accounts sheet
  (11 §11.3), the `.accounts` overlay, the Accounts row in You and
  Settings, Sign out's carry-on (13 §12.10), and the in-process swap
  (C-197, C-127, C-129). After K3.6's several-accounts step, A4.4, A5.9,
  A5.14 and A5.15. Its test drives a switch with a held composer request,
  a check-in cover open, a Live Activity running and reminders planned,
  and checks none survives into the next account; that Trackers comes
  back as the list grouped by check-in, with no board or selection (12
  §1.6); and that a tracker's settings with unsaved changes asks first
  (I-79, settled).
  **Built** on 22 December 2026. Among its suites: `AccountSwitchTests`
  (14), `AccountsFlowTests` (13), `AccountsOnADeviceTests` (7),
  `AccountsUITests` (8).

### Phase 6 · Native only

Every item here also needs K3.6's several-accounts step: each module's
clean-up is its row of the account-change hub (C-129).

- [x] **N6.1** Built on 21 §3–4, C-16 and C-73; decisions I-21 and I-22.
  Owners follow 00 §4.4.
  - Widgets: Today (21 §10.1), Next check-in (11 §3.9), Challenge standing
    (13 §18).
  - The three controls: timer and mark done (21 §10.2), start a check-in
    (11 §14).
  - The Live Activity for the running timer (21 §11), following 21 §11.2's
    account rule.

  Every figure a widget prints follows 21 §10.3. Needs K3.7's `IntentInbox`
  with `InboxRequest.did` (C-223).

  **Built** from 22 to 24 December 2026. Among its suites:
  `GlanceSurfacesTests` (11), `GlanceTimelineTests` (6), `WidgetGlanceTests`
  (7). Placed on the Home and Lock Screens of a simulator and pressed there;
  not on a device.
- [x] **N6.2** App Intents and entities, App Shortcuts and Siri phrases,
  Spotlight, onscreen awareness, the focus filter (21 §5–9, §12–15),
  including signed out (C-97, I-53) and the account-change clean-up (C-103,
  C-222, C-223). Since Phase 8 also `IntentUnit` and the unit on
  `LogValueIntent`, `WorkoutTrackerEntity` and `LogWorkoutIntent`, areas in
  `FolderQuery`, the Focus filter's and the Today widget's configuration,
  and the export's parts wait (21 §3.6, §6.3, §7.1, §7.12, §12, §13). After
  the K2 ports of 05 (`ExportData`), 07, 08 and 09; TrackerKit's
  `IntentLogging` and its Linux suite (§7.1, §7.12 vectors) can land with
  those K2 items.
  **Built** from 22 to 24 December 2026. Among its suites:
  `IntentServiceTests` (23), `InboxIntentServiceTests` (6),
  `IntentFacadeTests` (2), `TrackerIntentsTests` (7). `LogRowIntent`
  came on 1 January 2027 (§7.9). Siri by voice, Spotlight's results, a Focus and
  Handoff were not seen.
- [x] **N6.3a** The HealthKit engine behind `HealthGate`: authorization,
  Health to tracker, tracker to Health, the sync engine and background
  delivery (20 §2–9, §11), reading only on `.read`, saving only on `.save`,
  publishing only on `.publish` (C-84); plus `Platform/Health/`
  `HealthAccessProbe` and `HealthDeviceFileStore` (25 §9.7). Decisions
  I-12 (decided) to I-16. Not 20 §10: I-13 and C-8 keep the off-lexicon
  `health` key (+ `publishFrom`). After K3.7.
  **Built** on 22 December 2026. Among its suites: `HealthEngineTests` (8),
  `HealthObserversTests` (21), `HealthReadTests` (19), `HealthWriteTests`
  (17). Tried with samples typed into Apple Health on a simulator; not with
  real data, a locked phone or a background wake (20 §12).
- [x] **N6.3b** The Apple Health opt-in screens (25 §2–§8): the link sheet
  (choose, stop, copy confirmation, the one-button explainer, Apple's sheet,
  the outcome); a tracker's Apple Health section; the Apple Health review
  screen with *Stop everything* and its Settings and You rows; New tracker's
  *From Apple Health* kind with the sensitive-preset rules and step 4's
  *Where its figures go*; the first-run step; the challenge Join consent
  box; and 25 §7's other surfaces. Since Phase 8 also the workout presets,
  the copy confirmation's workout lines, origin `.scope` and its Save hook,
  and the `widened` and `otherReader` states. Both themes, iPhone and iPad,
  VoiceOver per 25 §8; log 25 §12's device checks here (items 1 to 11),
  and with two accounts signed in, that a switch keeps both accounts'
  links, that Apple's sheet doesn't ask the second account again for a
  type the first allowed, and that signing one out leaves the other's
  observers running. After A5.5, A5.9, A5.10, A5.13, A5.15 and N6.3a.
  **Built** on 24 December 2026. Among its suites: `HealthLinkModelTests`
  (14), `HealthNewTrackerTests` (9), `HealthUITests` (7). 25 §12 says which
  of its checks a simulator answered and which wait for a device.
- [x] **N6.3c** HealthKit workout import (20 §7.6): `HealthSync+Workouts`,
  `HealthWorkoutLedgerFileStore`, the workouts and route observers and the
  per-column read requests; a workout tracker's link sheet and words come
  with N6.3b. Log 20 §12 items 16 to 19, checked on a device. After N6.3a
  and K3.7b.
  **Built** from 22 to 25 December 2026. Among its suites:
  `HealthWorkoutPassTests` (28), `HealthEngineTests` (8),
  `ManyWorkoutsTests` (2). 60 varied workouts saved to and read back from
  HealthKit on a simulator got the web's own keys, times and routes. A
  Watch's have not been seen.
- [x] **N6.4** Foundation Models: the availability gate and service
  (22 §10.2, §12). Then only I-17's default set:
  - idea shaping in New tracker and first run (22 §11.2), following C-225
    (Phase 8's measures, workouts, metrics, columns and areas);
  - the check-in question `Suggest` button (11 §7, `CheckinQuestion`), with
    the reader's unit and a workout's sport (22 §11.4).

  English only, hidden when the model is unavailable (22 §11.0, §13–16;
  decisions I-17 to I-20). Log in words and the weekly reflection came on 1
  January 2027 (C-316); note starters, chart readings and alt text wait. Needs the K2 ports
  of 05 and 07.

  **Built** on 24 December 2026. Among its suites:
  `IntelligenceServiceTests` (11), `SuggestionTests` (12),
  `SuggestionsUITests` (6), `FirstRunShapeTests` (4). With the Mac's model,
  borrowed by the simulator, 40 of the evaluation's 48 sentences came out
  right in every part (22 §16). No phone's own model has answered.
- [x] **N6.5** Support the app with StoreKit (24 §7–§8):
  `Platform/Store/AppStoreSupport.swift` and `StoreKitMapping.swift`, the
  rewritten `Screens/Settings/SupportSheet.swift` (every state's copy, 24
  §8.3), `AppContainer` wiring (`support`, `appStore`, `start()` at launch),
  `SupportModel`'s row of the account-change hub (24 §6.7: C-229),
  `Config/Tracker.storekit` made in Xcode and the scheme (00 §1.3 edit 10,
  24 §9.3, §9.6), the `PurchaseHistory` entry in `PrivacyInfo.xcprivacy`
  (24 §9.5), `TrackerTests/Store/AppStoreSupportTests.swift` (24 §10.3) and
  the DEBUG `-support-state` shots (24 §8.7). After A5.15 and K3.8; S0.7
  deployed for a purchase end to end.
  **Built** on 24 December 2026. Among its suites: `AppStoreSupportTests`
  (24), `SupportTests` (4). Driven with Xcode's local App Store; Apple's own
  sheets and the sandbox are F7.4's.

- [x] **N6.6a** Apple Health's past, TrackerKit (26 §3 to §5, §6.2; C-276 to
  C-279, I-105): `HealthPast` and `HealthPast+Workouts`, the consent's and the
  device entry's new keys, `HealthGate.publish(rkey:)`, the flow's step and its
  words, the overlay's `readFrom` and `readFor`, the view made per tracker, the
  job that reads a year at a time and copies 50 at a time, and the drain that
  leaves past copies out and pauses for the host's limit. After N6.3c.
  **Built** on 26 December 2026. Among its suites: `HealthPastTests` (18),
  `HealthPastWorkoutTests` (6), `HealthPastPassTests` (34),
  `HealthPastPicksTests` (20), `HealthPastDrainTests` (17),
  `HealthPastKeptTests` (16). Beside them, thousands of random runs of the
  job against fake hosts that fail, and 460 scripted sessions compared with the
  build before it: whoever changes nothing sees and copies the same.
- [x] **N6.6b** Apple Health's past, the screens and HealthKit (26 §1, §6.3,
  §6.4): `HealthHistoryStep`, the link sheet and its model, the section's
  `History` row and actions, `firstDay` and `events(until:)`, the preview's ten
  years (`-health history`). After N6.6a's contract commit.
  **Built** on 26 December 2026. Among its suites: `HealthLinkModelTests` (26),
  `HealthNewTrackerTests` (10), `HealthReadTests` (25), `HealthObserversTests`
  (22), `HealthUITests` (11). Walked on an iPhone and an iPad simulator with ten
  years of steps and weight, 900 nights and 400 runs in the real Apple Health
  there. Not seen: a real phone with years of its own data, and a real host's
  limit coming back (26 §6.5).

### Phase 7 · Finish

- [x] **F7.1** Accessibility: a VoiceOver pass, the largest Dynamic Type
  sizes, `performAccessibilityAudit` on every screen, reduced motion, and the
  web's P7.3 rules as 10 §8 maps them (names start with their visible words,
  nothing drawn over a focused control, focus after sheets and steps)
  (10 §8, §11).
  **Done** on 24 and 25 December 2026, in three passes over every screen:
  names, their order, targets, the largest text, contrast (Increase Contrast
  now strengthens words and outlines, `ColourTokenTests`), reduced motion
  and keys. The UI tests run Apple's audit over the screens in both themes.
  VoiceOver was read from the accessibility tree, never heard, and where its
  focus lands after a sheet was read in the code. The audit stalled once on
  the Accounts sheet, on an iPad, and wasn't seen to again.
- [x] **F7.2** Shots of every screen on iPhone and iPad in light and dark,
  compared with the artboards. Also the offline, "coming online" (AppView
  dark) and spaces states, and the Phase 8 screens with no artboard,
  against the web harness's variants (C-200). Since `7ad3c23` also P9.2's
  pace and the goal plan against `--variant pace` (C-200, C-203), and
  Books and Films against `--variant library` (14 §10.8; never run with
  `pace`, whose Books and Films share the names).
  **Done** on 24 and 25 December 2026, in three passes: every screen on an
  iPhone 17 and an iPad Air 11 beside the web's own shot of the same route,
  variant and moment, in light, and in dark for the main ones and the
  sheets, with the offline, failing, dark-AppView and spaces states. A
  fourth pass (f75) took an iPhone on its side and iPad windows from the
  narrowest to full (`WindowSizeTests`).
- [x] **F7.3** App Store readiness: privacy manifests (the app's
  `NSPrivacyCollectedDataTypes` of 25 §10.4 and 24 §9.5, 00 §2), the purpose
  strings of 25 §10.6 (its new one included), an entitlements review, a
  check that the owner's privacy policy page (I-48) has its Apple Health
  section (25 §10.5, a web change with `POLICY_DATE` moved on) and
  supporter lines (24 §9.5) and is set as `TRACKER_PRIVACY_POLICY_URL` (the
  web's `/privacy` exists now),
  Precise Location on the label and in the manifest once a build can write
  a route (A5.8's Import from a file or N6.3c's copying; I-106), App
  Review notes for HealthKit (25 §10.3, replacing
  20 §8's, with the workout paragraph) and supporters (24 §3.4), a
  TestFlight build. Since P10 also: Search History on the label and in the
  manifest once the owner confirms I-12's third item (default: declare it,
  not linked; C-80, 14 §2.8, 25 §10.4), and the policy's Books and films
  lines (the searches go to Bookhive and Wikidata; I-48).
  **Done** on 24 and 25 December 2026 but for the TestFlight build, which is
  F7.4's and the owner's: both manifests with every type on its default
  (C-80; Search History and Precise Location included), the purpose strings,
  the entitlements read against the code, and [app-review.md](app-review.md)
  with the notes, the label's answers, the policy's lines and how the
  release archive is made and read. `PrivacyManifestTests` (5),
  `AppBundleTests` (7), `ReleaseSourceTests` (3). The policy's lines are
  in `src/constants/legal.js` since 27 December 2026, and live (I-48); I-12's confirmations are the owner's still.
- [ ] **F7.4** In-App Purchase in App Store Connect and the sandbox
  run-through (24 §9.1, §10.4): the Paid Apps agreement, the `Supporter`
  group and both products (plan B's created, not submitted, I-47), Billing
  Grace Period, both server notification URLs (Version 2), the In-App
  Purchase key, sandbox testers, the review screenshot and notes, App
  Privacy; then Request a Test Notification against the deployed endpoint
  and 24 §10.4's eight sandbox steps, logged here. After F7.3; needs S0.7
  deployed and N6.5.

- [ ] **F7.5** Moderators' controls (web D-66; `port/28-moderation.md`, 00's
  C-325 to C-329). **Written on 1 January 2027 on Linux, and again after
  the web's review that day; not built.**
  TrackerKit is done and tested there: `Moderator` (held to
  `src/utils/moderator.js` by `Fixtures/moderator.json`), `TakenDown`,
  `ModerationService`, the five reads' new views, `ModeratorStore`,
  `ModeratorActions`, `ModeratedReads`, `TakenDownModel` and
  `TakenDownList`, the page models' `.takenDown` states, the three lists of
  challenges you joined, Settings' row, and the preview's fakes. The app's
  part is written and parsed only: `Screens/Moderation/` (`ModeratorHandle`
  with `@AsModerator`, `ModerateSheet`, `TakenDownView`),
  `Screens/Settings/ModerationView.swift`, the route and the overlay, the
  queue's loader in `AppEffects`, and the items in eight menus. What is
  left is a Mac's: build it (the app's folders are synchronized, so the new
  files need no project change), run `TrackerTests` and `TrackerUITests`,
  open every screen of 28 §9 with `-moderator` and `-moderated`, in both
  themes and sizes, and add UI tests for the menus, the page, and a
  taken-down challenge's row and its Remove it from your list. The
  server's part is on since 2027-01-02 (`docs/SETUP.md` §9b).

## Decisions for the owner

`00-conventions.md` §8 lists 163 (I-1 to I-162, and I-166), each with its options, the
default the app was built on and what another answer changes. I-6 and I-12
were decided on 2026-10-20; the owner's web decisions settled I-1 (D-8), I-3
(D-22), I-4 (D-23) and I-34, and later ones I-58, I-60, I-76, I-77 and I-79;
you settled I-105 (how far back) on 2026-12-26, and on 2026-12-31 I-137 (the
Trackers tab opens on the board, as the web's, C-307) and I-138 (an iPad's
loading screen keeps its sidebar, C-308) by asking for both, and on 2027-01-01
I-139, I-140, I-142 and I-143 (the web's landing, suggestions, splash and first
run's private space) and I-17, I-18, I-20 and I-96 (the Apple Intelligence extras),
C-311 to C-316, the same way. Everything else
stands on its default until you answer. These matter most:

- **I-150 What the web's consistency pass changed in how things are drawn**
  (web plan P7.10, 2027-01-01): an audit of the web's screens, and twelve
  drawings changed there that the app doesn't have: a yes/no's row button,
  the tracker's emoji in Home's chips, the week's rows, the iPad check-in's
  queue, first run's picks and board tiles, titles sized by how far in a
  page is, a sunken card's hairline, one label per button size, the minus
  and plus and the quick picks, filled and outlined cards, the running
  clock's strip on a page with its own foot, the scroll arrow, someone
  else's tracker's head, the not-encrypted sentence a press away where a
  space is only shown, and Read only on a board's tiles with one sentence
  over Trackers. Not carried: each is a view's drawing, to be built and
  seen on a Mac. What it changed in rules and words is carried, in the
  package.
- **I-160 What the consistency pass's Low findings changed in how things
  are drawn** (web plan P7.11, 2027-01-01): the audit's 22 Low findings,
  mended on the web. Thirteen drawings the app doesn't have, among them
  first run's top row and foot on a phone, `No category` in the log sheet's
  category picks, a tracker foot's second action as a pick in its colour,
  Track this too in the page's foot, no tab bar on pages further in, and a
  bar under every badge still to earn. Not carried: each is a view's
  drawing, to be built and seen on a Mac.
- **I-162 A press on what a friend logged** (web D-62, 2027-01-01): you asked
  for it to open a sheet, and on the web it does: the log, the tracker, the
  replies and Track this too. Not carried: it is a sheet to be built and seen
  on a Mac.
- **I-166 You as your profile** (web D-63, 2027-01-01): you asked for the
  web's You to show your profile and feed in place of settings, and it does.
  The app's You is still a head, the level card, Your week and the settings
  rows. Not carried: it is a screen to be built and seen on a Mac.
- **I-200 New artists and New albums under From your other apps** (web
  D-45's 11, plan P20.7, 2027-01-01): on the web an account with recent
  teal.fm plays or Rocksky scrobbles is offered two more trackers, which
  count the artists' and the albums' names in those plays the first time
  each shows up. Not carried: the app offers the six it had. A tracker made
  from either on the web is an ordinary connected one, which the app counts
  and shows. To be carried with the web's other changes and seen on a Mac.
- **I-154 Your own check-in deleted, or taken off your profile, in the
  feed** (web plan P7.13, web spec §10.59, 2027-01-01): on the web the
  card leaves Friends' feed at once, whatever the index still answers,
  closing up as the cards under it move up, and Undo brings it back. Not
  carried: the app's feed drops the rows of a tracker that is gone or off
  your profile, not a deleted entry's, so its card should stand until the
  feed is read again (not run). Left so until the rule and the motion can
  be built and seen together on a Mac.
- **I-155 How precise, on a tracker that measures** (web D-54, plan P8.8,
  2027-01-01): on the web a measured tracker has How precise beside its Unit,
  so water can be kept in whole fl oz. Not carried: the app reads such a
  tracker at its unit's own places ("13.0 fl oz"), and editing a form's
  columns in the app should lose a column's choice (by reading, not run).
- **I-177 So many times a month** (web plan P48, web D-74, 2027-01-02): a yes or no
  to do 4 times a month says "0 of 4 this month" on the web, over a slot for each time.
  This app says "0 month streak" over the week's days, as both did; the web's is to
  be carried here once it can be built and seen on a Mac.
- **I-183 Community challenges** (web plan P55, web D-81, 2027-01-02): on the web
  the challenges the app itself hosts have a page, a section on Groups and
  challenges, a place on Friends and a line in Notifications. This app opens and
  joins one as the public challenge it is; its default is to wait until the
  web's first one has been run.
- **I-180 Inviting friends** (web plan P52, web D-78, 2027-01-02): one sheet for
  invites to the app, a challenge or a group, and months as a supporter for
  bringing friends. Default: the app keeps its `?ref=` links and its question,
  and only says rightly how someone earned their support (C-338).
- **I-174 Admin, and how much the app is used** (web plan P45, web D-71,
  2027-01-02): the web's Settings has one Admin row in place of Moderation and
  People with full access, and its page shows an admin how much the app is used. This
  app keeps its Moderation row and shows no figures; its opens are counted, by the
  session check it already makes.
- **I-176 Who may start a group** (web plan P47, web D-73, 2027-01-02): on the
  app's own host one group after logging on seven different days, five for a
  supporter. The server holds this app to it, and the app says the server's
  words when it refuses. The web also shows the days so far in place of New
  group's form, and five groups among what support gives. Not carried until it
  can be seen on a Mac.
- **I-171 The news about the app** (web plan P42, web D-68, 2027-01-02): the
  web has a page of updates at `/updates` and a row for each in Notifications.
  This app has neither; its default is to wait until the web's has been used,
  then show them here, with writing left to the web.
- **I-179 The emoji and colour follow the name** (web plan P51, web D-77,
  2027-01-02): on the web a new tracker takes its emoji and its colour from
  the words of its name as it is typed, until you pick either, and the
  emoji sheet takes one press. Here only first run's typed ideas do; New
  tracker still asks for an emoji. Left so until it can be built and seen on a
  Mac.
- **I-181 Trackers dragged into your own order** (web plan P54, web D-80,
  2027-01-02): on the web's board a tile can be dragged to another place in its
  group. An order made there for an area or a check-in shows here too; one made for
  the trackers in neither doesn't yet, and nothing here is dragged.
- **I-185 What each tap of a count adds** (web plan P7.23, web spec §10.95,
  2027-01-02): on the web a count's details say "Each tap adds 1" as a sentence
  with Change, after somebody typed their goal there, and its plus says what it
  added, with Undo, wherever it is. Here the details have the stepper and the
  plus logs in silence but for the sheet behind the tab bar's. Worth doing at the
  next session that touches the app, the Undo first.
- **I-186 A sheet opens with the keyboard down** (web plan P7.24, web spec §10.96,
  2027-01-02): on the web no sheet takes keyboard focus as it opens on a touch
  device, since the keyboard covered it. Here the system moves a sheet above the
  keyboard, so New board's name, a note's words and New area's name still take it.
  Left so until you have seen them on a phone.
- **I-187 A check or a cross by a group's address** (web plan P57, web D-83,
  2027-01-02): on the web New group says as you type whether the address can be
  had. Here it says so once Make is pressed. An admin starting a group with a name
  kept for us works here too, since the server decides. Worth doing at the next
  session on a Mac.
- **I-188 Sharing one tracker or one log** (web plan P19.7, web D-44, 2027-01-02):
  on the web the three dots on a log, a tracker and a public tile begin with Share,
  its own page's link. Here those menus have none. Worth doing at the next session
  on a Mac.
- **I-189 Names and pictures where they were missing** (web plan P7.25, 2027-01-02):
  on the web replies, notes, standings and Home's strip now draw people's pictures,
  the strip says who, and someone else's tracker is headed by its owner. Here they
  are still initials and `Someone else's tracker`. Worth doing at the next session on
  a Mac.
- **I-190 Personal care among the ideas** (web plan P34.7, 2027-01-02): on the web
  a group of eight ideas for teeth, showers, hair, skin and nails. Here it is left
  out. Worth doing at the next session that can build the package.
- **I-191 Feedback behind the plus** (web plan P50.5, 2027-01-02): on the web the plus
  can start Send feedback too. Here it can't, since the app has no feedback board; it
  goes with I-161 below.
- **I-161 The feedback board** (web plan P35, web D-61, 2027-01-01): the
  web has a public board at `/feedback`, from a `Feedback` row in
  Settings, where people send bugs and suggestions, vote and reply, in
  userinput.app's records. Not carried: the app has no such row or screen.
  Left so until the web's has met real use; a row that opens the web's
  board in the browser is the small version.
- **I-151 This year in a goal's Counts** (web plan P9.4, D-30's 14,
  2027-01-01): on the web a goal's Counts reads `Everything` · `This year` ·
  `From a date`, and This year is a yearly goal with no date to pick, from
  1 January to reach by 31 December; Books' and Films' Reach starts on it.
  Not carried: the app's Counts is the two, and a year's goal there is From
  a date with its two dates picked. Left so until three segments can be
  built and seen on a Mac.
- **I-153 Who can see the check-in first run makes** (web spec §10.48,
  2027-01-01): on the web, where a private check-in can be kept, first run's
  last step has a row for each check-in it makes, Public or A private space.
  Not carried: the app has no private check-ins (I-148), so it can't be.
  The row is a default on the web you haven't reviewed; if it goes there,
  this goes with it.
- **I-157 The people you follow on Bluesky, from Friends, and a profile
  that isn't here yet** (web plan P29.1 to P29.3, D-56, 2027-01-01): on the
  web Friends' "You follow them on Bluesky" reads your whole Bluesky follow
  list, lists whoever is here (a public tracker or not), shows on a phone as
  a row that opens a sheet and has Follow all, which turns on the Bluesky
  follows setting; and a profile of an account that has never used the app
  says it isn't on Ethogram yet, with Invite them. Not carried: the app's
  card is the earlier one (iPad rail, the newest 200 follows, three people
  with a public tracker), and such a profile draws three empty tabs. Left so
  until it can be built and seen on a Mac.
- **I-146 The Support card, the sheet's pitch and a badge that is a mark**
  (web plan P18.8, D-47, 2027-01-01): on the web someone who isn't a
  supporter has a Support card on You and Settings, the sheet shows what is
  free, what support gives and the two prices, and the supporter badge is a
  mark with no word that opens a short sheet. Not carried: the app keeps its
  row, its StoreKit sheet and the heart chip. The other choice is the port,
  the badge first, once it can be built and seen on a Mac.
- **I-148 What else the private space keeps** (web D-50, 2027-01-01): on the web
  check-ins can be private, and set times, a few settings, a private tracker's clock,
  boards and photos go to the private space. Not carried but for the words and a
  holdback: where the web has moved the settings, the app posts nothing by itself and
  starts a tracker off your profile until you set either here. The port is its own
  piece of work on a Mac.
- **I-145 Notifications from Home's bell goes back to Home** (web plan
  P7.9, 2027-01-01): on the web a page under You goes back to where it was
  opened, and one opened from Home stays in Home with its tab lit. Not
  carried: the app's bell changes to the You tab and pushes Notifications
  there, so its back button shows You. The other choice is the port, a page
  opened from Home pushed on Home's stack, once it can be built and run on
  a Mac.
- **I-144 The badge you wear, beside your name** (web, 2027-01-01): on the
  web the badge now ends the name's last line, where under a long name it
  took a line of its own. Not carried: the app's head can still leave the
  badge alone on a line under a name that fills its column. The other
  choice is the port, once it can be built and seen on a Mac.
- **I-141 A count logged from a widget** without opening the app. Built on
  the default: a yes or no is ticked on the widget, anything else opens its
  log sheet. The other choice is a counter's +1 in place.
- **I-136 (settled 2026-12-31 as (b)) The landing that takes presses** (web
  P7.6). Built: six of the sample board's tiles log when pressed, nothing
  saved (00, C-310; 11 §10.1a).

- **I-110 (decided 2026-12-25) Deleting an account**: one Delete account page
  in both apps ([account-deletion.md](../design/account-deletion.md)). Built;
  what is yours is [steps 6 to 8](#yours-to-do-in-order).
- **I-12 (decided 2026-10-20) Apple Health: a clear opt-in flow (25).**
  Figures from Apple Health stay on the device unless you copy a tracker's
  figures into your account, confirmed for that tracker on that device;
  copied figures are written Off your profile; sensitive types (reproductive
  health, state of mind, heart and blood pressure, alcohol) are read-only
  and never leave the device; stopping keeps your data unless you delete it.
  I-13's default follows: the `health` key on the record for everyday types,
  on the device for sensitive ones. Still open: I-42 (which types are
  sensitive) to I-46 (a sensitive tracker's public shape), and three
  confirmations inside I-12 (the user-content types on the privacy label from
  the first release; the App Review fallback; Search History for the book and
  film searches, not linked). The label and the manifest have both on their
  defaults; [app-review.md](app-review.md#put-in-on-a-default) says how to
  take one out.
- **I-6 (decided 2026-10-20) Supporting the app on iOS: in-app
  subscriptions through StoreKit (24).** Monthly and yearly, the badge only,
  no Stripe, Patreon or web link on iOS. Still open: I-47 (plan B if App
  Review rejects), I-48 (Terms and Privacy policy), I-49 (a US-only web
  link).
- **I-17 (settled 2027-01-01) Which Apple Intelligence features ship.** Shaping
  an idea, suggesting a question, logging in your own words and Your week (C-316).
- **I-2 The app name** (D-14) is settled: Ethogram, and Apple's identities are
  `app.ethogram`.
- **I-3 Signed-out public pages** (D-22) are built (A5.16) and wait for
  universal links (I-7) to be reached.
- **I-50 to I-53**, raised by the 2026-11-22 update: the launch screen's
  colour, the web's two taglines, which tapped fields take focus, and the
  iOS-only signed-out words for Siri.
- **I-135 Picking any colour** (D-37): the system's colour picker inside our
  sheet, as built, or the web's own hue and shade field.
- **I-61 and I-100 The https sign-in callback** (S0.5). Its address
  (default: a path on the web app's own host, such as
  `https://<frontend>/oauth/native`, never an `applinks` path), its
  `apple-app-site-association` file and Team ID, and the associated domain
  in the project. Until it is set, every build signs in through the scheme
  fallback with its forced consent page.
- **I-74 and I-75 The legal pages on iOS.** Default: the web's `/privacy`,
  `/terms` and `/contact` in an in-app Safari sheet, and Apple's standard
  EULA as the Terms until `TRACKER_TERMS_URL` is set. Before submission
  the web policy must say what the iOS app keeps and where (I-48).
- **I-54 to I-109**, raised by the 2026-12-16 and 2026-12-17 updates
  (Phase 8, P9.1, P9.2 and what the build found), by heading in 00 §8:
  - Apple Health and workouts: I-81 to I-86, I-101 to I-104 and I-106 (heart
    rate, a copied workout's visibility and route, what a consent covers,
    Precise Location on the label); with several accounts, I-107 and
    I-108.
  - The store on the device (I-55 to I-59), workout files (I-70, I-97 to
    I-99), Siri and Shortcuts
    after Phase 8 (I-87 to I-93), Foundation Models (I-94 to I-96), iOS's
    Measurement System setting (I-66), the share card (I-63) and the done
    check (I-73).
  - Five are the web's questions too (I-54, I-64, I-68, I-71, I-109;
    I-80 was a sixth, closed on 2026-12-31 when the owner took the goal off
    Discover's tiles), and two of the build's (I-119, I-127): an answer other
    than the default changes both apps together.
  - Settled by the fixes of 25 and 26 December 2026, in both apps: I-38 (a
    challenge's days, in Groups' words everywhere), I-51 (one tagline), I-122
    (two devices answering one check-in, `swapRecord`), I-41's first point
    (a check-in's record holds 128 entries) and the signs in I-28 (a figure is
    written as its reader writes it, C-274); its digits are still yours.
  - I-78 is settled (D-35, 2026-12-27): a workout's heart rate has no
    default, its owner picks.
  - I-79 is settled: an account change over a tracker's settings with
    unsaved changes asks first. I-60 is settled by P10: the book and film
    sheets ask for write access to Bookhive's and Popfeed's records
    (C-132). I-62 was withdrawn; I-65, I-67, I-69 and I-72 name no
    question.
- **I-110 to I-129**, raised by the build (2026-12-22 to 25): App Review and
  the label (I-110 to I-113), what stays on the device or shows over it
  (I-114 to I-117), drafts and places (I-118 to I-122), Apple Health (I-123
  to I-125) and words and layout (I-126 to I-129).
- **I-130 to I-134 Apple Health's past** (26 §8), each built on its default:
  - I-130: thousands of copies weigh on every load, here and on the web, and are
    public for good. One tracker of ten years adds 37 requests to each load.
    Default: allowed, with the box off. The other answer: offer the box for the
    last 12 months only.
  - I-131: a past workout that reaches Apple Health later waits in the list,
    unticked. Default: yes. The other: a range that takes in what comes.
  - I-132: first run doesn't ask how far back. Default: 12 months for each.
  - I-133: copies of the past aren't in the sync words and don't hold up a
    sign-out, which ends them. Default: only the tracker's Apple Health settings
    say what is left.
  - I-134: more days can finish a goal or lengthen a streak on this device.
    Default: left so.
- **I-25 The tab bar.** Built on the default: the iOS 27 glass tab bar and
  toolbars, with Concept D's flat look for the content.

**Points with no number**, each built as the web has it but the one on Apple
Health, which the web hasn't:

- **Someone else's Books or Films tracker** reads as a connected amount
  ("What it tracks", "An amount"), with no "Kept in" row and no shelf or
  diary; Track this too copies the connection, so the copy counts your own
  shelf or diary from now (14 §11 item 1, 12 §12.4).
- **Home's `+ Log` picker** leaves Books and Films out, and Today shows one
  with no goal only once something counts today (14 §11 item 2, 11 §3.5,
  §8.1).
- **A hand-built connection that matches a library's** keeps From another
  app's form in New tracker; once made it is a Books or Films tracker, and its
  settings lose Disconnect (14 §11 item 3, 12 §10.9, C-256).
- **The flow's hint arrow** above a foot isn't drawn; the scroll indicators
  flash when a step opens (10 §6.5).
- **What Siri says** for a library tracker reached by a stale id: 21's
  `IntentFailure.connected` line (14 §11 item 4, 21 §7.1).
- **Copies of Apple Health's past** (26 §8): what was deleted by hand is
  remembered by the device that did it, so a second phone given its own agreement
  copies it again; and a past copy never goes over an entry, so one with an older
  figure keeps it.
- **Posters and TMDB.** No poster, the glyph on its tint, until you pick a
  source (14 §11 item 5; the web's own question, spec §10.34). 14 §11 items
  6 to 10 follow the web's other choices.

## Web faults for the owner

The list of 25 December, and what was met while mending it, were mended in the
web app and here on 25 and 26 December 2026, in three rounds.
[web-faults.md](web-faults.md) has what is still a fault first, each with why it
is left. Three wait for you: A (a field in the lexicon), D (a host at another
port) and P (which digits a region with its own should see, I-28). Then what
was mended, web and iOS.

**They are live**: #183 took them to `main` on 27 December, and both Vercel
projects deployed from it. The consumer's, the index's handles, is live since 29
December (step 4). Before you run the backend's checks on your Mac, `npm ci` in
`backend/`: a package has gone. Start the MCP server again where you run it. A
group with a member whose host answers on another port than 443 reads as partly
unread now (web-faults.md §1, D).

## Known risks

What the research could not confirm without Xcode, and what the build found:

- **App Intents from a Swift package:** they are found; the App Shortcuts
  provider has to be in the app (S0.6, C-67).
- **The https sign-in callback's associated domain:** open. Which service an
  `.https` callback needs comes from Apple's error text, not its docs
  (`webcredentials:`, the backend's O4). It takes the owner's host (I-100).
- **Picking workout files:** works in a simulator. Whether `.gpx` is greyed
  out beside another app that declares the type differently wasn't seen (23
  §8 item 11, I-98).
- **Apple Health on a phone:** background delivery, a locked phone, and years
  of real data were not seen (20 §12, 26 §6.5; ten years of samples put into a
  simulator were). 20 §5 and 26 §5 have what is read and how.
- **A host's limit.** The pause while copying the past rests on the `limit` the
  backend sends back from a real host, and "only as a new entry" on its refusing
  `swapRecord: null` over an entry, as the reference host does. Neither has met one.
- **The on-device model's context** is read at run time and every prompt is
  written for 4,096 tokens (22 §2); a phone with that size wasn't tried.
- **A closure written in `MainActor`-default code crashes if a framework calls
  it off the main thread** (23 §5.3; 00 §6.4 items 15 and 16). Every one
  found is `nonisolated`; a new delegate or provider must be too.
- **The scroll edges and the stars** (10 §6.5, §9.4) work in the simulators;
  the mask over a focus effect, and a Pencil's hover, weren't seen (23 §8
  item 14).
- **Pull to refresh.** Under a navigation bar iOS 27.2 keeps a page for as
  long as its refresh control lives; `pullsToRefresh`
  (`DesignSystem/Layout/PullToRefresh.swift`) stands in for `.refreshable`.
- **App Review and HealthKit on a public data store** (25 §10.2). The
  fallback is one flag, `FeatureFlags.healthCopying = false`, which removes
  copying everywhere.
- **App Review 3.1.2(a) for a badge-only subscription** (24 §3.4). Plan B, a
  non-renewing year, is specified and not in the code (I-47).
- **Two devices**: a clock started by a device whose time is ahead (I-127) is
  the web's own, kept. Two answering one check-in at the same moment is mended
  (I-122).

## Session log

- 2026-10-20 (Linux cloud session, no Xcode available):
  - Wrote the 14 port specs from the web app's source and research of the
    iOS 27 SDK.
  - Verified each against the source and Apple's docs: about 5,600 claims,
    about 250 corrections.
  - Reconciled them into `00-conventions.md`: two critics, 42 findings
    applied.
  - Checked that the font steps, XcodeGen and the `project.yml` sample run on
    Linux.
  - Wrote this plan and revised it after a cold-start critique (27 fixes).
  - No Swift code yet.
- 2026-10-20 (Linux cloud session, no Xcode), the owner's two decisions:
  - I-6: supporters subscribe in the app through StoreKit. I-12: Apple
    Health gets a clear opt-in flow.
  - Wrote `port/24-supporters-storekit.md` and `port/25-health-opt-in.md`,
    each with an author's pass and an adversarial pass (254 claims checked
    in the second passes, 79 corrections). 24's TrackerKit Swift ran 16
    tests on Swift 6.4.1; its backend code passed 84 checks; `sql/025` was
    applied twice in PGlite.
  - Folded both into `00-conventions.md` (I-6 and I-12 decided, I-42 to
    I-49, C-83 to C-95, pitfalls 41 and 42, §4.7 for the backend, SQL and
    web files) and into this plan (S0.7, K2.10, K3.7, K3.8, N6.3a, N6.3b,
    N6.5, F7.3, F7.4).
- 2026-11-22 (Linux cloud session, no Xcode), the specs brought up to the
  web at `71efad6`:
  - The web had moved 73 commits since `80b1978` (PRs #158 to #164: P6.18's
    states, P6.19's signed-out public pages and sign-in nonce, P7.1 to P7.5,
    the boot shapes, the landing as a board, the launch update gate).
    Lexicons and SQL had not changed.
  - Every spec was diffed against the web files it cites and updated in
    place, copy verbatim; changed vectors were recomputed with Node 22
    against `71efad6`, and new ones added for the new pure functions. Each
    spec's update log lists what it checked and what it could not (no Swift
    was compiled; no screen was shot).
  - Folded into `00-conventions.md`: §3.12, §3.14, a new §3.18, §4's new
    files and suites, §5's renames, C-96 to C-108, and §8 (I-1, I-3, I-4,
    I-34 to I-37 settled by the owner's web decisions; I-39's default
    changed; I-50 to I-53 raised). This plan gained A5.16 and the scope
    notes above.
  - Not ported, by design: the service-worker update gate, the View
    Transitions API (its kinds are mapped to native navigation), the
    iOS-PWA viewport fix, the preview harness's axe tooling.
  - No Swift code in `ios/` yet.
- 2026-12-16 and 2026-12-17 (Linux cloud session, no Xcode), PR #174: the
  specs to the web at `2ac5180`, the two backend changes, and TrackerKit
  begun:
  - The specs were brought to `ddecb23` (PRs #163 and #166 to #169: Phase
    8, write access, motion, the legal pages), with three new specs, 07,
    08 and 09, then to `2ac5180` (#173's P9.1, several accounts, and #172),
    with verification and reconcile passes and what the build found
    carried back in. Each spec's update logs say what was read and checked.
  - Built, not deployed: S0.5, the native sign-in redirect (the https kind
    and the scheme fallback; 262 checks), and S0.7, App Store supporters
    (`sql/027`; 184 checks, the web's check-referrals 21).
  - TrackerKit on Swift 6.4.1 (Linux): S0.2's package half, S0.4's data
    half, and K1.1 to K1.4 with their follow-ups (01's import dates,
    C-115 and C-116; `HealthLink`'s aggregations; the `.none` lint,
    C-117): 259 tests in 30 suites, no warnings; the three exporters
    write nothing on a second run.
  - Folded every spec's "For 00 and the README" list: 00 gained C-109 to
    C-236 and I-54 to I-108 (I-58, I-76, I-77 and I-79 settled, I-62
    withdrawn), and this file its status, the specs table, the backend
    changes as built, TrackerKit on Linux and the plan's new items (S0.8,
    K2.1a to K2.1c, K2.4a, K2.7a, K3.3a, K3.7b, A5.13a, A5.17, N6.3c).
  - No app code yet, and nothing has run on a Mac.
- 2026-12-17 (Linux cloud session, no Xcode): TrackerKit's routes fixtures
  and Phase 2's first items:
  - Built on Swift 6.4.1 (Linux): S0.8, the export tool's routes part (69
    workout files and three JSONs; a second run writes nothing); K2.1
    (`Dates`, `DurationText`, `NumMath`, `Schemes`; 53 tests); K2.1a
    (07's units and figures; 43 tests); K2.1b (09's `Workout` and
    `WorkoutRoute`; 66 tests); and K2.1c (the GPX and FIT readers and
    `WorkoutFileReader`; 57 tests). With `PackageTests`' 2 new: 480 tests
    in 45 suites, no warnings.
  - Each item was built, then checked by a second agent against the JS
    with Node 22 (differential runs: 501,691 cases for K2.1a, 59,085 for
    K2.1b, fuzzed GPX and FIT files for K2.1c), which fixed what it found
    in code and tests; then a critic pass and a fix pass.
  - What the build found went back into 01, 04, 05, 07 and 09 (each has a
    dated Build log) and into 00 (§1.1, §4.6, the tools table, pitfalls
    43 and 55, C-149, C-158, C-178 and C-180 amended; no new C or I).
    Notable: `TrackerJSON.decode` reads the large fixtures, the
    `decoder` being some 15 times slower under `swift test`; the GPX
    tokenizer is linear where the web's is quadratic on unmatched `<`;
    and K2.1's range in this plan was wrong (wave 1 ends with K2.2).
  - Left: 07's `GoalStatus` overloads (K2.2), 09 §5.5.8's "With 07" rows
    (K2.4a), and two K1.1 gaps (`DateWords` before 1582, `JSEpoch.localMs`
    clamping at ±10⁸; 04 §3.2). Still no app code, and nothing has run on a
    Mac.
- 2026-12-17 (Linux cloud session, no Xcode): main merged into this branch
  at `42a9fe7`:
  - #177 (P9.2 and P9.3, D-30: a goal's plan, its checkpoints and the
    pace) had edited 01, 04, 05 and 06, which conflicted; each was
    resolved, keeping this branch's text and carrying #177's into it, and
    checked by a second agent against main's JS with Node 22.
  - TrackerKit took #177's `#goal` (`startDate`, `countFrom`,
    `checkpoints`, `Checkpoint`) and 04's `Dates.dayStamp` and `stampDay`:
    487 tests in 45 suites, no warnings; the exporters write nothing.
  - #175's three web fixes are on main: the logout no longer logs part of
    a token, the import's tables read own keys (C-179 stays the port's
    rule; the web now gives the port's results), and `check-tokens.mjs`
    passes. 03, 09 and 10 now say so; 00 has the merge's review note.
  - Left: the rest of #177, listed as S0.9, before K2.2's wave 3; two web
    faults for the owner (S0.9's last lines). No new C or I. Still no app
    code, and nothing has run on a Mac.
- 2026-12-17 (Linux cloud session, no Xcode): the specs to the web at
  `7ad3c23`:
  - S0.9 carried the rest of #177 (P9.2 and P9.3, D-30) into 01, 02, 04,
    05, 06, 07, 10, 11, 12, 13 and 22; S0.10 carried #176 (P10, D-31:
    Books and Films in Bookhive's and Popfeed's records, and the scroll
    edges) into a new spec, 14 (Books and films), and into 01, 02, 03,
    05, 10, 11, 12, 13, 20, 21, 22, 23, 24 and 25. Each spec's dated
    update log says what it read and which vectors it computed (Node 22,
    at `7ad3c23`); a verification pass per spec, then a reconcile pass.
  - 00 gained one ruling, C-237 (an unreadable day key in `GoalPace` says
    nothing), and one owner question, I-109 (a goal's spec text round
    trip, 05 §2.8.4; default: the web's behaviour); I-60 is settled by
    P10's book and film sheets (C-132).
  - The data exporter's rerun rewrites one fixture, the presets' (Films'
    two glyphs), committed with K2.2's wave 1 (`cbf4c1d3`); the tokens
    and collation exporters write nothing.
  - This file: the status; the specs table (14); the architecture's Books
    and Films; Mac setup's catalogue keys; S0.9 and S0.10 ticked; K2.2's
    wave 3 and the check-in flow's place (04 §4, wave 4); P9.2's and P10's
    parts in K2.4a to K2.9, K3.1 to K3.6, A4.2, A4.3, A5.8 to A5.13, F7.2
    and F7.3; the new K2.4b, K3.5a and A5.10a (14 §4); the owner's open
    points in Next session's step 5, I-109 among them; Web faults for the
    owner (the spec text round trip's line restated, I-109); the scroll
    edges' risks, whose APIs 23 §6.6 now declares; and the backend
    changes' line now says they are deployed, as the status and S0.7's
    paragraph do. From the reconcile: A4.2 gained ListRow's drawn slots,
    DayPicker over `DayChoice`, `ConceptTextArea`'s cap, `SheetScaffold`'s
    head and the foot `Close` rule (10 §9.4 to §9.7), and cites
    `SheetScaffold` at 10 §9.7 and the Ledger at §9.9; A5.8's Pace and
    Checkpoints wait on K2.4a's `ProjectModel.goalPartsHold`; Next
    session's step 1 gives 00's reading as about 2,300 lines.
  - No K item changed state in this round's docs. Still no app code, and
    nothing has run on a Mac.
- 2026-12-18 (Linux cloud session, no Xcode): TrackerKit K2.2's waves 1
  and 3, and what each found folded into the specs:
  - Built on Swift 6.4.1 (Linux), `cbf4c1d3`: 04 §4 steps 5 to 7,
    `Metrics` (39 tests), `Rollup` (21), `Analytics` (42) and
    `GameAnalytics` (14): 603 tests in 49 suites, no warnings. With it,
    the presets fixture rerun for #176 (S0.10); a second run of each
    exporter writes nothing.
  - Each item was built, then checked by a second agent against the JS
    with Node 22 in many zones (2,040,000 checks for `Metrics` alone),
    which fixed what it found; then a critic pass (over two million more
    probes): no mismatch outside the differences 04 records.
  - Folded with the `7ad3c23` reconcile: into 04 (what was built, where
    it reads as the JS does and where it can't) and 00: C-238 (a
    `habitStreak` target below 1 reads as 1; the JS walk never ends),
    C-239 (a day key V8's legacy parser still reads past the added time
    reads as no day, beside C-180) and a §6.4 pitfall (an `indirect enum`
    tree's depth is capped, `Rollup.maxDepth` 512). This file: the
    status, the counts, Next session, K2.2, K1.1's Left (`DateWords`
    traps on Linux for a backward-link zone id) and the zone data note
    in TrackerKit on Linux. The next free numbers are 240 for a ruling
    and 110 for an owner question.
  - Critic (2026-12-18): this file after the round's critics. Search
    History is I-12's third confirmation, not an unnumbered point (Next
    session's step 5, Decisions for the owner, F7.3): declared once the
    owner confirms (default: declare it, not linked), its manifest
    dictionary meanwhile in 25 §10.4's XML comment. S0.9 and this log name
    01 among #177's specs, S0.10 and this log 22 and 23 among #176's.
    K1.1's Left gives the `gregorianStartDate` that matched V8
    (`Date.distantPast` is not early enough; Linux probe, Swift 6.4.1) and
    adds the `hi-IN` and `ru-RU` labels and `JSCalendar`'s clamp. The zone
    data note's Dublin runs 1925-09-20 to 1925-10-04 (Node 22's tzdata
    2026e against Foundation's 2025b, hour by hour), and the note takes
    00 §4.6's whole list from an hourly sweep of the 443 zone ids
    (`El_Aaiun`, `Chisinau`, `Bogota`, `Tijuana`, the links). Phase 2's
    intro puts K2.2's steps 5 to 7 after K2.1a and K2.1b, whose internal
    helpers they read (04 §4 wave 1). Web faults: the
    `goalText.js` entry names `goalWords` (L281, L282) as the reader of
    the clock that fails check-tracker-models L866 from 2027 (both benches
    rerun with the clock at 2027-01-05: 3 of 405 and 1 of 1631 fail); the
    sheets' offline foot is its own entry (`BookSheet.jsx`,
    `FilmSheet.jsx`), not `LibraryParts.jsx`'s; a hand-built connection
    that matches a library's has an entry; `icons.jsx`'s range is L13 to
    L15; the lead says a note no one can see stays in its spec's log.
  - Critic (2026-12-18), the second pass: Next session's step 5 (Search
    History) and F7.3 say that F7.3 settles I-12's label confirmations
    with the owner, and with no answer by then the commented dictionaries
    go in on their defaults (C-80), as every open question follows its
    default. Web faults' lead cites 03 §2.2 "Step-up" for `ask()`'s
    repeated collection, as 03 cites that block. Phase 2's intro says
    step 7 (`Analytics`, `GameAnalytics`) alone reads 07's and 09's
    internal helpers; steps 5 and 6 read nothing from 07, 08 or 09 (04 §4
    wave 1).
  - Critic (2026-12-18), the third pass: F7.3 puts Precise Location on
    the label and in the manifest once a build can write a route (A5.8's
    Import from a file, which ships first, or N6.3c's copying; I-106), as
    00 §2's privacy manifests row, C-80 and 25 §10.4 say; F7.3's fallback
    for I-12 does not cover it. Next session's step 5 says, as F7.3 does,
    that with no answer by F7.3 the dictionaries waiting on I-12 in 25
    §10.4's XML comment go in on their defaults (C-80), so Precise
    Location's, which waits there too, is not among them. This log's
    first-pass bullet gives that pass's Phase 2 intro, the second-pass
    bullet its own change to it.
  - Critic (2026-12-18), the fourth pass: 25 §10.4's manifest writes out,
    in its XML comments, every dictionary that waits: I-12's first item's
    four, Search History's, Precise Location's (once a build can write a
    route, on I-106's default) and Purchase History's (from N6.5, with 24
    §9.5's values; the lead-in names 24 §9.5 for its label row); its For
    00 and the README list gives Search History's F7.3 fallback (C-80) and
    Precise Location's trigger. 07 §3.2 declares
    `MeasureDimension.named(_:)`, `MeasureUnit.named(_:)` and
    `MeasureUnit.family`, Swift internal, with their readers, and §2.1.1
    resolves a unit id through `MeasureUnit.named(_:)`. 03's log row for
    the §2.2a move names the README's and 14's cites by their blocks, not
    line numbers, and three sentences in §2.2 and §2.2a state what is,
    with no was/now. 02 §3.8's `ToastCenter` declares `public init()`, as
    00 §3.12 does. 12 §10.6's checkpoint Remove toast is
    `ToastAction(label: "Undo", perform:)`. This file: Decisions for the
    owner's I-12 bullet gives I-12's first confirmation as the
    user-content types beside Health and Fitness, which C-80 declares
    from the first release, as 00 I-12 and 25 §12 say, and says that F7.3
    settles the two label confirmations, with no answer by then both
    going in on their defaults (C-80).
  - Critic (2026-12-18), the fifth pass: Search History's dictionary
    waits in an XML comment of its own in 25 §10.4's manifest, as the
    fragment has it, and step 5, 14 §0 fact 7 and 25's table row say so;
    25's log says §10.4 gives the app's whole `NSPrivacyCollectedDataTypes`
    (00 §2's row the manifest's other keys); 03 states the step-up's
    native return as what is in §1.1, §2.4.1, §2.4.13, §3.4 and §6, with
    no "since S0.5".
  - K2.2's wave 3, built on Swift 6.4.1 (Linux), `8075ecc8`: 04 §4 steps
    8 to 10, `GoalEngine` with `goalSeriesDays` (25 tests), `GoalPace`
    with `GoalFigureFormatter` (32), `Pace` (7), `GoalText` (31) and
    `GoalForm` (38), and 07 §3.4's two `statusFigureOpts` overloads over
    `GoalStatus` (one more `FigureHelpersTests` test): 134 tests and 5
    suites, so 737 tests in 54 suites, no warnings; a second run of each
    exporter writes nothing.
  - Each item was built, then checked by a verifier against the JS with
    Node 22 in many zones, which fixed what it found (`clamp01`'s -0;
    `reachAggOf` on an `aggregation` that isn't a string; a today's key
    `goalPlan` can't read, under C-237; `specLine`'s lowercasing, which
    follows JS `toLowerCase()`'s Final_Sigma through
    `GoalText.jsLowerCase`); then a critic pass.
    `GoalEngine`'s differential run: 35,000 random cases in 7 zones and
    6,000 realistic ones in each of 5 zones, 0 mismatches; the critic's
    own run across 9 zones (about 9,300 cases in the five 2026-heavy
    zones, some 55,000 compared fields in London alone, and 5,700 to
    7,000 in each of the other four), 0 mismatches outside the
    differences 04 and 00 record.
  - Folded on 2026-12-18 into the specs each correction belongs to (01
    §4.2; 04, with its "Update (2026-12-18: K2.2 wave 3 built)" log; 05;
    06; 07's §1.3, §3.4, §4 and §5.3; 09 §3.2's codec note; 12) and 00
    (its "The 2026-12-18 build (TrackerKit K2.2 wave 3)" paragraph,
    §3.16, §4.1, §4.6, §6.4 and §7): C-237 read as built (a plan whose
    origin, end or today's key doesn't parse draws no line and has no
    pace at all, `met` and `past` included), C-179's goal tables,
    pitfall 12's `en_GB` "Sept", pitfall 60's powers of ten and pitfall
    81 (Final_Sigma). This file: the status, the counts, Next session's
    step 2, the TrackerKit on Linux command, Phase 2's intro, K1.1's
    Left (`en_GB`'s "Sep" against "Sept"; the Julian `DateWords`'
    readers in `GoalPace` and `GoalText`), K2.1a's overloads, K2.2 ticked
    with its Left list, the later items' waits on it, and one web fault
    (a count goal on a measured number tracker reads "Reach 20 km"). No
    new ruling or owner question: the next free numbers stay 240 and 110.
  - Critic (2026-12-18, wave 3 fold): Web faults for the owner gains the
    goal code's prototype reads (`goals.js` L161, `goalText.js`'s word
    tables, `goalForm.js` L618; recomputed with Node 22), which 00's
    C-179 records and #175 fixed in the import; K2.2's Left says each
    entry is for the item that ports it (04 §4, 05, 06, 12) and calls
    the Final_Sigma audit a check, not an item.
  - Done at the fold, under `ios/` (not committed with `8075ecc8`): two
    pins and a comment. `GoalPaceTests.aTodayThatDoesNotParse` also
    expects `!GoalPace.canStartAgain(p)` (no pace, so no `past`: Start
    again is not offered, where the JS's `past` offers it; C-237, 04
    §2.21.6), still 32 tests; `OrderedJSONTests.negativeZeroReadsAsZero`
    is new (`-0`, `-0.0` and `-0e5` read as `.int(0)` through
    `TrackerJSON.decode` and `TrackerJSON.decoder`, `{"min":-0}` as
    `["min": .int(0)]`, and `encode(.double(-0.0))` writes `0`), so
    `OrderedJSONTests` holds 15; and `JSONCoding.swift`'s header names
    the negative zero (01 §4.2). The package passes 738 tests in 54
    suites (737 at `8075ecc8`), no warnings.
  - Update (2026-12-18, K2.2 wave 3): this file after the fold's pins.
    The status, Phase 2's intro and the TrackerKit on Linux command give
    738 tests in 54 suites (737 stays where it is the figure at
    `8075ecc8`); K1.2 names `OrderedJSONTests.negativeZeroReadsAsZero`
    and K2.2's C-237 the Start again pin; this entry's fold bullet lists
    every spec the corrections went to, as 00's wave 3 paragraph does,
    with 09 §3.2's codec note and 00's own sections. Next session's
    step 2, Phase 2's intro, K2.4 and K2.4a give 04 §4's steps and order:
    K2.3 (steps 18, 19 and 21) first, then K2.4 (steps 13 to 17, wave 3's
    13 and 15 among them), then K2.4a (wave 4: steps 11, 12 and 20 with
    `FieldPrivacy` and `TrackerMetrics`). No pin was in a Left list.
  - Left: K2.3, then K2.4, K2.4a, K2.4b and on through Phase 2; the
    Final_Sigma audit of TrackerKit's other `lowercased()` calls (00 §6.4
    pitfall 81). Still no app code, and nothing has run on a Mac.
- 2026-12-18 (Linux cloud session, no Xcode): main merged into this branch
  at `d56a583` (`88e10b91`):
  - #179 ("Read GPX in linear time: a scanner in place of parseGpx's
    expression", `d56a583`) changed only `src/utils/routeParse.js` (a
    module-private scanner, `gpxTokenizer`, that finds the matches of
    the old expression, which stays in its comment, and a TEST-ONLY
    export, `gpxTokensForTest(text)`), `scripts/check-routes.mjs` (995
    checks, 843 at `7ad3c23`: two new groups, the tokenizer's matches
    against the expression's and its linear time) and
    `docs/design/data-map.md` (`gpxTokensForTest` noted). Only 09 cites
    the parts that changed (`parseGpx`'s tokenizer, `gpxTokensForTest`,
    the two groups and §4.10's routes row); the other specs cite these
    files for other parts, which are as at `7ad3c23`. 05, 11, 12 and 13,
    which called `7ad3c23` main, name `d56a583` in a one-line merge block
    each.
  - Carried into 09 (its front matter, §1.2's `gpxTokensForTest` and
    §2.2.2's cost, the web's scanner linear as the port's, logged in its
    2026-12-18 Merge block for `d56a583`) and 00 (its "The 2026-12-18
    merge (main d56a583, #179)" paragraph and the front matter's web
    baseline). The port's reader and the web's agree on cost and on a
    tag whose attributes run to millions of characters, where the old
    expression threw a `RangeError` (answered as a damaged file) and
    the scanner, like the port's, reads on.
  - Checked on the merged tree with Node 22: check-routes 995 of 995,
    check-workout-import 172 of 172, and the three exporters write
    nothing (`export-trackerkit-data.mjs`: 86 files, 0 written; the
    copied check-routes blocks still match). No Swift changes.
  - This file: the status and the specs' history (`d56a583`), Next
    session's steps 2 and 3 (`git diff d56a583 main`), S0.8's exporter
    at `d56a583`, K2.1c's tokenizer line (linear, as the web's is), and
    Web faults for the owner's lead (the lines it cites hold on main at
    `d56a583`: #179 changed none of them; it has no GPX entry to mark
    fixed). No new C or I: the next free numbers stay 240 and 110.
    Still no app code, and nothing has run on a Mac.
  - Critic (2026-12-18, wave 3 fold): Next session's step 2 says which
    specs name `d56a583` (00 and 09) and that the others name `7ad3c23`,
    #179 changing nothing they read (00's Web baseline). The 2026-12-17
    entry's "the web's is quadratic on unmatched `<`" stays as written:
    it held at `7ad3c23` (Node 22, the old expression over 5,000 to
    40,000 unmatched `<a `: about four times as long each time the input
    doubles), and K2.1c's line in the build plan gives the cost at
    `d56a583`.
- 2026-12-21 to 25 (local sessions on a Mac: Xcode 27.2, Swift 6.4.2, the iOS
  27.2 simulators): **the app.** Each item had a builder, then reviews, and
  went into one branch through a script that merges, builds, runs every
  package test and the mechanical checks. Never pushed, never signed in to a
  real account, no server written to.
  - Built: S0.1, S0.2's Mac half, S0.3, S0.4's icons, S0.6 but for its last
    check, K1.1's and K2.2's leavings, K2.3 to K3.8, A4.1 to A5.17, N6.1 to
    N6.5, F7.1 to F7.3. The plan's boxes have each one's suites.
  - Reviewed after building, area by area: the way in and the shell, Home,
    check-ins, Trackers, logging, Friends, groups, Apple Health, supporters
    and the rest, then F7.1's and F7.2's passes.
  - Then, outside the plan: the size of an iPhone on its side and of iPad
    windows (one shell in place of two, C-14); speed and memory with 300
    trackers and 20,000 entries, and a run under the Thread Sanitizer with no
    warning; whether what was logged can be lost (midnight in the log sheet,
    a full disk, a widget's request, a space that can't be read); what a
    stranger's record, link or file can do (C-240, C-241); whether anything
    private leaves the device (two suites mark what is private and search
    every request, file and notification for it, `PrivacyMarksTests` and
    `PrivacyExitsTests`); the code itself; the web's features and words, one
    by one; and this plan against the code.
  - Not done: F7.4, S0.6's https callback, I-7, and everything in
    [What a device must show](#what-a-device-must-show). Which figures were
    compared with the JS, and over what, is in each spec's log.
  - Docs, 2026-12-25: every spec corrected where the build found it wrong,
    with an "as built" log; rulings C-240 to C-247 and questions I-110 to
    I-129 in 00; `app-review.md` and `web-faults.md` new; this file's status,
    list for the owner, "How to build, test and shoot it" and boxes. The next
    free numbers are 248 and 130.
- 2026-12-25 and 26: **the web's faults, mended in both apps**, at the owner's
  word. Built in five parts, then read again in three by others, each landing
  the web and iOS in separate commits (subjects "Web: " and "iOS: "). Still
  nothing pushed, no server written to, no real account.
  - Every entry of `web-faults.md` but two halves of one is mended; what was
    met on the way and left is that file's first section. Rulings C-248 to
    C-257; I-51, I-122 and I-41 (a) settled; the specs corrected where they
    quoted what the web did before.
  - `claude/web-faults`: the round's 29 web commits picked onto `main`
    (`a39f2b7d`) without the account deletion's. 25 went on as they were; four
    (the resolver, the space service, the store, the library sheets) were
    written side by side with others and were put together by hand. On it 36
    check scripts, the lexicon lint, the build, the backend's `check-push` and
    `check-appstore` pass; `check-native-auth` wasn't run there, since the
    OAuth client isn't installed. With the account deletion's web commits on
    top, its tree is the app branch's.
  - The next free numbers are 258 and 130.
- 2026-12-25 and 26: **Delete account** (I-110, web D-32), on the server, the
  web and iOS: designed, built in three parts, then checked by others as one
  whole, for what guards it, and as a person meets it. The contract is
  [account-deletion.md](../design/account-deletion.md); §21 there says what
  has only met fakes, which is every server. Nothing is deployed. Ruling C-258;
  I-110 settled; the logs of 02, 03, 11, 13, 24 and 25. The next free numbers
  are 259 and 130.
- 2026-12-26: **the web's faults, the second round**: what the first had met and
  left. Built in three parts, then read and attacked by two others, the web
  and iOS in separate commits as before.
  Nothing pushed, no server written to, no real account.
  - Entries 3 to 22 of what `web-faults.md` listed then, a pick in °F and the
    tools' leftovers are mended; A to E there stay, with why, and F to R were
    met on the way. Rulings C-259 to C-272; I-38 settled; C-136, C-242, C-250
    and C-254 amended; 00 to 05, 13 and 14 corrected where they quoted what
    the web did before.
  - Mended with them, from the small faults of the same day: a double click
    that answered the question it had opened, the landing's toasts over its
    links, and a sheet's last row whose focus ring was cut off (the web).
  - `claude/web-faults`: 28 commits on the 29, without the account deletion's.
    Five were put together by hand (`fd5c0f55`, `91b7f6b3`, `d00c801e`,
    `112b13a7` and `f7e16c71` here), where a line stood beside one of account
    deletion's. On it every check script, the lexicon lint, the build, the
    gallery's `check-controls` and the backend's `npm run check` pass, with
    `check-native-auth` over the real OAuth client this time.
  - The next free numbers are 273 and 130.
- 2026-12-26: **the web's faults, the last round**: F to R, which nobody had
  decided on, and the small faults of the day. Built in five parts, web, iOS
  and the index apart, and read again by two others. Nothing pushed, no server
  written to, no real account.
  - All but K, and rare halves of F, H, L, O, Q and R, are mended; S to U are
    new and small. Rulings C-273 (a stopped clock stays stopped), C-274 (a
    figure in its reader's signs, a post in American English, a clock in 0 to 9)
    and C-275 (a press answers only words that could be read); the first half
    of I-28 settled; twelve rulings amended, and 01 to 07, 09 to 14 and 25
    corrected where the web or a signature changed.
  - New words, in both apps: "Fill in your score too"; "Weight needs a number,
    like 12 or 7.5.", for two "Reps and Weight need a number, like 12 or 7.5.",
    and in a check-in "Bench: Sets needs a number, like 12 or 7.5.". On the web,
    the question before a trip to another site is the sign-out's, titled "Leave
    the app?". Agent access has a sentence on `swapRecord`.
  - `claude/web-faults`: 22 commits on the 57, without the account deletion's or
    the index's. Four were put together by hand (`d600aeb0`, `5b05e2e4`,
    `efd9ff92` and `a1c17818` here), and of `70c51c85` only the part in
    `scripts/design/check-controls.mjs` went over. On it every check script, the
    lexicon lint, the build, `check-controls` and the backend's `npm run check`
    pass, and the harness's `--all` shoots every route in both sizes and themes.
  - The next free numbers are 276 and 130.
- 2026-12-26: **Apple Health's past** (I-105, which you decided that day): how
  far back Apple Health fills a tracker in, and a list of past workouts to tick.
  Designed in `port/26-health-history.md`, built in two parts (N6.6a, N6.6b),
  read again by three others (what is kept and sent, everything that isn't this,
  and a person's walk through it) and carried into 00, 02, 12, 20 and 25. No
  lexicon, web or server change; nothing pushed, no server written to.
  - A link that finds earlier days asks "How far back?"; a tracker's settings
    have `Change how far back`. Left as it is, it's what it was: 12 months of
    days on this device, a workout tracker from its first day, and copies from
    the day someone agrees to them.
  - Rulings C-276 (how far back is this device's to say), C-277 (a past workout
    comes in by its own key), C-278 (how the past is read, copied and sent) and
    C-279 (the entries people see are made for each tracker). Questions I-130 to
    I-134, each built on its default.
  - Changed for everyone: Apple Health's counts are in the reader's own signs, a
    day of another year has its year, and a run logged by hand hides Apple
    Health's row of it at once.
  - Not seen working: years of real data on a phone, and a real host's limit
    (26 §6.5).
  - The next free numbers are 280 and 135.
- 2026-12-26: **the last checks**: Apple Health's past read once more, only for
  ways it could harm what someone wrote, then everything run on both devices.
  - Eight such ways were found by reading and by seeded random walks, and mended
    with a test each (`HealthPastKeptTests`): among them a past copy put over a
    day logged by hand elsewhere, a figure deleted in Apple Health still sent, a
    copy someone deleted made again, and a note on a copied session lost. 26 §3
    and 25 say what holds now.
  - Download (Your data, Agent access, Delete account) asks with the system's
    picker itself (13 §12.9): SwiftUI's `fileExporter` left the whole account in
    the app's temporary folder after every Cancel. The file is the picker's, so
    closing the sheet while it is made no longer leaves a Save that does nothing,
    and the toast says the name the file was kept under.
  - Nothing else of a person's is left where nobody looks (C-280): the container
    was listed before and after each file feature, a sign-out, a switch and a
    deletion. A launch now empties the temporary folder and clears half-written
    files, and Delete account takes the account out of a queue set aside.
  - In a small iPad window, saving a file from a sheet could freeze the app, twice
    in two tries: the sheet's height went by where it stood (C-281).
  - Three tests that failed about one time in ten did so by themselves: the
    preview's device learned it was offline a moment late, StoreKitTest didn't
    forget a purchase, and a tap fell while a sheet was rising. "If a UI test
    fails once", above, has the ones still about.
- 2026-12-27: **everything run once more**, at `a7bb4e98`, on both devices, and a
  release build made and opened. The two tests that failed were at fault
  themselves, and the numbers are under "Tests", above.
  - A page test found the app signed out for the second time, so it was followed
    to its end in the system's own log. Repeated on the iPad as the runs had it
    (the timer's test, then the page's after a new install), it failed 4 times in
    6; with the timer's test stopping its own clock, none in 6.
  - Starting a timer and stopping it within a second, from a shortcut, stops it,
    logs nothing and says `No timer is running.` The words are 21's; left.
- 2026-12-27: **the Ethogram rename, in the package and the specs**, from a
  cloud session with no Mac, so the app is not built or tested since.
  - The 45 expected values that still held the old names were worked out by
    running the web's own JS over the new addresses (`tid.js`, `groups.js`,
    `agentInstructions.js`, `shareText.js`), and the queue's new order by the
    outbox's own sort. The same scripts over the old addresses gave the old
    values. Swift agreed with every one; none was a fault in the app.
  - Sixteen old keys in `port/` were found by hashing every address in the docs,
    tests and scripts under the old names. The lines that said "until D-14" now
    say Ethogram.
  - The package's second half ran on Linux for the first time: four checks fail
    there only (Indian digit grouping, "TrackerKit on Linux", above).
  - The lexicons' space declarations have a `title`, as the protocol's spec
    says, where they had `name`; `LexiconFixtureTests` reads it.
- 2026-12-27: **Apple's identities are `app.ethogram`** (the owner's answer to
  D-14's last question), 312 places in 65 files: the app, the package, the
  specs, the backend's product ids and its examples of the sign-in address.
  The Handoff types and the Health keys got a word of their own (`activity`,
  `health`), as `app.ethogram.checkin` and `app.ethogram.entry` are records.
  Checked on Linux (the package's tests, the backend's); not built with Xcode.
- 2026-12-27: **new trackers start Public, and health ones ask** (web D-35,
  00's C-282; it answers I-78), from a cloud session with no Mac, so **the app
  is not built or tested since**.
  - TrackerKit: `HealthData` and `WhoCanSeeAsk`, the store's default and copies,
    the drafts of New tracker, first run and New area.
    On Linux, 5,536 tests: all pass but `TypedNumberTests`'
    `groupedAsItsLanguageGroups`, which fails there without this change too, and
    `HealthPastPassTests`' `heldThenStopped`, which failed once in a loaded run,
    then passed 20 times alone and twice with its part of the run.
  - The app: `WhoCanSeeSheet`, `SelectMenu`'s `placeholder`, and the pages that
    ask. Its tests are changed to match, and all of it was only parsed
    (`swiftc -frontend -parse`). First on a Mac: build it, then `FriendsTests`,
    `FirstRunViewModelTests`, `HealthNewTrackerTests`, `NewTrackerViewModelTests`,
    `NewAreaViewModelTests`, `TrackerSettingsViewModelTests`, `ChoosingTests`,
    `FirstRunTests` and `HealthUITests`, then the rest.
  - `first-run-writes.json` and `new-tracker-writes.json` hold what the web
    writes now. Every run this changes was pressed through again: three of first
    run's and two of New tracker's.
  - From `main`'s D-33: `LexiconFixtureTests` knows the 28th lexicon,
    `authFull`, a permission set; it failed there without this.
  - The next free numbers are C-283 and I-135.
- 2026-12-27: **ready for a first TestFlight build**, on a Mac, over `6321b7e3`
  (the merge of #191): the first Xcode build since the rename, Apple's
  identities and D-35.
  - The name was finished: the product is called Ethogram, so the Home Screen,
    the widgets' gallery and the Focus filter say it, while the module, the
    executable and `Tracker.app` keep their names. `AppBundleTests` checks
    the name; `check-release.mjs` reads the addresses and a signature's
    entitlements, and says when an archive isn't signed.
  - The privacy policy has what the app does with Apple Health.
  - One test failed on both devices: `first-run-writes.json` still wanted
    `defaultVisibility: unlisted` in three of first run's saves, which the web
    stopped writing with D-35. The web's own code settled it; the app was right.
  - The web's private spaces moved to the form the network launched, and went on
    in production, the same day. The app would have asked for them in the alpha's,
    so it keeps its own off (C-283), says so where it offered them, and Delete
    account says what it can't reach.
  - The whole of the tests passed on both devices. A review of the change then
    found three sentences that still spoke as if private spaces worked here; what
    they touch was run again. The unsigned release archive passes its check. The
    numbers are under "Status".
  - The next free numbers are C-284 and I-135.
- 2026-12-28: **your Bluesky follows and blocks** (web D-36, 00's C-284,
  `port/27-bluesky-graph.md`, new), from a cloud session with no Mac, so **the
  app is not built or tested since**.
  - TrackerKit: `BskyGraph`, `BskyGraphService`, `TrackerStore+BskyGraph`,
    `BskyGraphModel`; whom you follow and block is read from the store's `graph`
    everywhere but in XP, the account's file and Delete account; `FeedService`
    reads sql/032's two views, or the two tables where there are none.
    On Linux, 5,579 tests: all pass but `TypedNumberTests`'
    `groupedAsItsLanguageGroups`, which only passes on Apple's.
  - The app: first run's profile step, the Settings row and `BskyGraphSheet`,
    Blocked accounts, and the toasts that say Bluesky still has one. Only parsed
    (`swiftc -frontend -parse`), its two new tests too.
  - The preview has the web's `bluesky` variant, and `first-run,bluesky`.
  - `LocalOverlayTests` uses the suite's `cpuSeconds`: its own copy of it no
    longer compiled on Linux (`MemberImportVisibility`).
  - Nobody is offered it until `sql/032` and the consumer are deployed.
  - The next free numbers are C-285 and I-135.
- 2026-12-28: **a tracker's emoji and any colour** (web D-37, plan P14.4; 00's
  C-285 to C-289 and I-135), from a cloud session with no Mac, so **the app is
  not built or tested since**: "Next session: start here" has what to do
  first.
  - TrackerKit: `CustomColor` and `TrackerLabel` as a named id or a hex, the
    emoji tables and `TrackerGlyph.emoji(for:)`, the form's emoji blocker and
    seeded emoji, first run's, `Groups.challengeEmoji`, a hex in a written
    spec, `TrackerPickers.swift`. Two parity fixtures are new,
    `custom-colours.json` and `tracker-marks.json`. On Linux, 5,572 tests in
    462 suites: all pass but `TypedNumberTests`'
    `groupedAsItsLanguageGroups` (four issues), which fails there without
    this change too.
  - The app: `EmojiView`, `LeadMark`, `LabelPalette`'s custom palettes, the
    two sheets, New tracker's "Pick an emoji", and every screen and widget
    that draws a tracker. Only parsed (`swiftc -frontend -parse`).
  - The app's tests: `TrackerMarkTests` is new; `NewTrackerViewModelTests`,
    `HealthNewTrackerTests`, `NewTrackerTests`, `HealthUITests` and
    `PhoneSideUITests` pick an emoji where the app now asks; `-new-tracker`
    takes `emoji=`. Only parsed.
  - `new-tracker-writes.json` (9 runs) and `first-run-writes.json` (4) were
    pressed through the web again with its harness. Every tracker gained its
    `icon`; nothing else differed but first run's preferences, where the
    fixture had kept a `defaultVisibility` the web stopped writing at D-35,
    and a space address, which the fixture keeps in the alpha's form.
  - The web: the two sheets' words and rules moved into
    `src/utils/pickers.js`, so that one file is what `TrackerPickers.swift`
    is held to (`check-glyphs` asserts it). No behaviour changed.
  - Merged with `main` the same day (`f94fd34`: #192, the first release
    build, and #193, your Bluesky follows and blocks). Those had taken web
    D-36, plan Phase 13, spec §10.38 and 00's C-283 and C-284, so this was
    renumbered first: web D-37, Phase 14, spec §10.39, C-285 to C-289. I-135
    kept its number. Commits before the renumbering name the old ones.
  - After the merge, on Linux: 5,615 tests in 467 suites, all passing but the
    same four `TypedNumberTests` issues; the exporters write only the two
    preview fixtures both sides had changed (91 preview worlds now); every
    Swift file of the app and its tests parses (six only with regex literals
    on, as on `main`). **The two changes have never been compiled together
    in the app, or apart.** `LocalOverlayTests` is `main`'s: the Linux-only
    import this session had added went with the merge, since `main`'s
    `cpuSeconds` mends the same thing.
  - The next free numbers are C-290 and I-136.
- 2026-12-27: **private spaces in the live form, in the package** (C-290): the
  address, then the policies, the calls, the space store, a deletion's listings,
  and the hosts the previews and the tests stand in with. New: someone in a group
  they didn't make sees who else is in it, `-spaces member` and `member-closed`
  draw that, and whether spaces work is kept for each account.
  - What an earlier build kept in the alpha's form is dropped where it is read.
    One queued change in it took the public one beside it along, until a test
    found it.
  - TrackerKit's 5565 tests pass; the app and its tests compile, and weren't run.
    Nothing here has met a real host. C-283's gate is still shut.
  - The next free numbers are C-296 (C-291 to C-295 are kept for Atmosphere
    Groups) and I-135.
- 2026-12-27: **private spaces are on** (C-290): C-283's gate is out, and its
  words with it, so what the web says is what the app says: Friends' Start a
  challenge, Private spaces' reason, and Delete account's page, question and
  end. Where the backend has them switched off, a deletion still says none was
  looked for.
  - The UI tests now have someone in a group they didn't make, with its list and
    without, Private spaces on and off, a deletion with a group in it and one
    with spaces off, and Friends with nothing together yet.
  - `DeleteAccountTests` had to learn that whether spaces work is kept for each
    account, so it goes with one. Only the run on a phone could say so.
  - TrackerKit's 5565 tests pass, and on an iPhone 17 `TrackerTests` (1,009,
    those that ask the real language model skipped) and six classes of the UI
    tests (`GroupsUITests`, `SettingsTests`, `DeleteAccountUITests`,
    `FriendsUITests`, `AreaUITests`, `RemoteTrackerTests`: 47). The iPad wasn't
    run, nor the other UI tests.
  - The screens private spaces turn on were looked at in light, dark and the
    largest text. Nothing here has met a real host.
  - The next free numbers are still C-296 and I-135.
- 2026-12-28: **Atmosphere Groups, in the package** (C-291 to C-297): the
  network, a preview's group host, the store, and a model for every screen and
  sheet they need. No screen draws them yet.
  - Gone over again once it was whole. Of two people running a group, the last to
    save put back what the other had changed, as on the web; what is saved now
    goes over what the group says at that moment (C-297). `web-faults.md` AF to AJ
    are the web's own.
  - TrackerKit's 5,925 tests pass, and on an iPhone 17 `TrackerTests` (1,010,
    those that ask the real language model skipped) and six classes of the UI
    tests (`GroupsUITests`, `ChallengeUITests`, `FriendsUITests`, `SettingsTests`,
    `DeleteAccountUITests`, `NewTrackerTests`: 56, one of them for an iPad and
    skipped). The iPad wasn't run, nor the other UI tests.
  - Nothing here has met a real group host.
  - The next free numbers are C-298 and I-135.
- 2026-12-28: **Atmosphere Groups, drawn, and tested in the simulators** (C-298): the list,
  a group's page with its sheets, New group, a challenge in one, and where one is
  met on Friends and in Notifications (13 §6.10, §6.7, §8.4).
  - `AtGroupsUITests` has them all, 24 tests: joining, asking, running a group,
    making one, what happens offline and where a sign-in is refused, then how each
    page and sheet reads in both themes and at the largest text. It passed twice in
    a row on an iPhone 17 and on an iPad Air 11.
  - `-offline told` takes the network away when a test says so, so none has to
    guess how many seconds a page needs.
  - TrackerKit's 5,929 tests pass, and on the iPhone `TrackerTests` (1,013, those
    that ask the real language model skipped). `GroupsUITests` passed on both;
    `ProfileTests` and four tests that go offline, on the iPhone alone. The other UI
    tests weren't run over the whole of it.
  - Nothing here has met a real group host.
  - The next free numbers are C-299 and I-135.
- 2026-12-28: **Atmosphere Groups, gone over by others** (C-299, C-300): what three
  readers found in the store, the screens and with VoiceOver, each seen failing
  first.
  - What another app keeps in a group's records is kept; what a page read earlier
    decides nothing later; a list closed to you is no longer shown; a group you
    left, or that put you out, is no row of yours. `web-faults.md` AN to AQ are the
    web's own.
  - VoiceOver was driven in both simulators, and every hand-over written down: after
    joining, signing in as the group, letting someone in or turning them down,
    moving and removing a rule, taking an invite back, and between a sheet's pages.
    Toasts are heard to their end. In a sheet that takes UIKit (10 §9.7).
  - TrackerKit's 5,952 tests pass, and on the iPhone `TrackerTests` (1,013, the
    three that ask the real language model skipped). `AtGroupsUITests` and
    `GroupsUITests` (31) passed on both. On the iPhone alone so did
    `ChallengeUITests`, `FriendsUITests`, `NewTrackerTests`, `SettingsTests`,
    `CheckinUITests` and `YouUITests` (67, three of them for an iPad and skipped).
    The other UI tests weren't run over it.
  - The release build, unsigned and with placeholders, was made again and passes
    `check-release.mjs`.
  - Nothing here has met a real group host.
  - The next free numbers are C-301 and I-135.
- 2026-12-28: **`main` merged in, and gone over.** While the groups' screens were
  built, `main` took your Bluesky follows and blocks (#193, web D-36) and emoji
  and any colour (#194, web D-37), whose iOS halves no Mac had compiled.
  - Both had numbered their rulings C-284 to C-289, as this work had. This work's
    moved up by six, so what was C-284 to C-294 is C-290 to C-300, in the code, the
    specs and the entries above.
  - The first Xcode build of the two stopped twice: a test's call of
    `BlockWithUndo.unblock`, and a name in `BlockedAccountsView` that hid its model.
  - What building and looking at them found, each mended with a test: typing in
    Pick an emoji from far down its grid left the sheet blank, so the search and
    the groups stand above the grid now (10 §9.7); Return in a sheet opened from
    New tracker went on to its next step instead; the status bar over a pale colour
    of your own was white on white; and in a tinted Home Screen a widget drew an
    emoji as a blot (21 §10.1).
  - Where the two meet Atmosphere Groups: a block counts in a group as this app's
    own does (27 §4.5); a challenge in one no longer says "Private group" (C-301);
    Delete account says what of a group stays (C-302). Your follower count put
    both block lists together once for each follower, and does it once now.
  - Three of the app's tests hadn't followed D-37 or asked a phone for what only an
    iPad has (00's log, "The merge with `main`, gone over", names them).
  - The two blocks at "Next session: start here" that said neither had been built
    are gone. What they said to keep is in 00 (C-284 to C-289), 10, 12 and 27.
  - **Run on the finished tree**, on 28 and 29 December 2026: the package,
    `TrackerTests` and the whole of `TrackerUITests` on an iPhone 17 and an iPad
    Air 11 ("Status", at the top, has the counts); every web check, the lexicons, the
    tokens, the web's build and the backend's checks; an unsigned release archive
    with placeholder addresses through `check-release.mjs`. No fault of the app's
    came up. Three faults of the checks' own did:
    - `testAPastMatchIsCorrected` failed on the iPad. `typeText` puts an iPad's own
      keys away, and the next press brings them back, so the sheet moved up from
      under Save the round and closed unsaved. It types on the keys now, and one
      press has to save.
    - `testEveryWordOnTheSheetsIsRead` (the iPhone, the largest text) failed 1 time
      in 6: the system's audit reads a line of the page that stands whole in the
      strip above a sheet, and a swipe leaves the page a little elsewhere each time.
      It moves the page to a set place first. It has passed 7 times of 7 since.
    - `scripts/check-sync.mjs`' clock case failed when the Mac was slow, as it
      counted an hour from the wrong moment. It counts from the start now.
  - Still not done by anyone: a device, a real account, a real group host.
  - The next free numbers: C-303, I-136, and AV in web-faults.
- 2026-12-29: **A group's rules, and their order**, after the owner found that Move
  up, Move down and Remove, under every rule of an Atmosphere Group, didn't look like
  buttons, and stood in the wrong place. The web changed the same way at the same time.
  - The Rules sheet is three pages (13 §6.10): the list, whose rows only open;
    Change the order, with the check-ins' round buttons and a drag, saved once; and
    the editor, with Remove this rule. What another admin changes meanwhile is kept as
    before (`setRuleOrder`, 02 §2.23a).
  - VoiceOver was driven through it on the iPhone: it stays with the button that
    moved a rule, and starts at each page's title.
  - TrackerKit's 6,040 tests pass, `TrackerTests` on both simulators (1,026; 3 skipped
    on the iPhone, 9 on the iPad), and `AtGroupsUITests`, `CheckinsUITests` and
    `AreaUITests` (37) on both. The other UI tests weren't run over it.
  - The next free numbers are as they were.
- 2026-12-29: **A group's actions look like buttons**, on the web and here at once
  (13 §6.6, §6.10). Turn down, Take back, Sign out as the group and Delete the group
  are filled; a member's Change roles and Remove from group are in three dots on the
  row (`MoreMenu`), in either kind of group. "Remove from the group" broke over two
  lines in iOS's menu, which is of one width, so both say "Remove from group".
  - TrackerKit's 6,040 tests pass, `TrackerTests` on both simulators (1,026), and
    `AtGroupsUITests` and `GroupsUITests` (31) on both, with a member's menu pressed
    offline now. The other UI tests weren't run over it.
  - The next free numbers are as they were.
- 2026-12-29: **Rows that do one thing**, on the web and here at once (12 §8.3, §8.4,
  §10.5.1, §10.5.4; 11 §11), after the owner asked where else three dots would help.
  - A project's steps and a time tracker's categories are ordered behind Change the
    order (`Screens/Shared/OrderList.swift`, with a drag), so a field has the row and
    one control. The Rules sheet's rows are the same view now (`MovableRow`).
  - A match's Change and Discard are in three dots. Sign out, Forget and Remove
    picture are filled; Add trackers and challenges and Add a step linked to a tracker
    are outlined.
  - `moveStep` and `moveCategory` take the slot a row goes to, not -1 or 1 (04 §2),
    since a drag goes past more than one.
  - A step's name typed and not added is kept while the order is changed, and stays
    on its own project: a tracker's page has an identity of its own now
    (`RouteDestination`), as an area's and a challenge's had, so a link from one
    project to another no longer carries it over.
  - Run on the iPhone 17 and iPad Air simulators: the UI tests of every
    screen touched (134 on the iPhone, 133 on the iPad), then over the last fixes
    `TrackerTests` (1,027), `TrackerPartsUITests`, `TrackerSettingsTests` and
    `TrackerPageTests` again, with new tests for that name, for the two projects and
    for an order that waits for Save. TrackerKit: 6,044.
    The other UI tests weren't run over it, and it has not been on a device.
  - The next free numbers are as they were.
- 2026-12-30: **Ready for TestFlight, but for the owner's steps**, on
  `claude/testflight-ready`, over the web's `349a8a6d`.
  - A tracker's old check-ins leave the feeds and the profile with it (D-38, P15.2;
    13 §2, 03): the feeds name `trackerapp_feed_entries`, and your own items, the
    cards and Activity ask the web's rule (`FeedItem.entryOnProfile`).
  - Two rules of the web's polish of 29 December came too (00, "From the web's
    polish"): what a load brings in is never celebrated
    (`Completions.rebaseOnLoad`), and one confirmation shows at a time
    (`ToastCenter`'s `brief`), a line that tells of a loss never pushed off by one.
    The swipe that puts a toast away, and the motion in place, did not.
  - The Friends feed no longer says "Nothing here yet" while a page it can still
    read is waiting: a first page with nothing to draw reads the one before it, a
    failure of that one is a failure with Try again, and it asks again when the
    page comes back or the network does (`FriendsFeedModel.isSettled`,
    `hasFailed`, `readOnAgain`). A card of yours from this phone doesn't stand for
    that page: it hid friends' newer check-ins until Show older was pressed. A
    tracker this phone hasn't loaded yet keeps its cards; only one it has seen and
    lost takes them away.
  - Show older pressed while the feed was being read again left a gap in it: the
    page asked for from the old list is let go when the new one lands
    (`FeedModel.read`). The web does the same still (web-faults AV).
  - "Yours to do" 5, 11, 12 and 15 say what is live now, what is left, and how to
    make sure a checkout holds nothing that isn't in git before an archive: iCloud
    leaves copies named "… 2.swift" beside files it syncs, and Xcode's build takes
    them for sources and stops.
  - Two faults of tests' own, each failing once on the iPhone, the app not touched.
    `theOnlyAccount` (Delete account) looked as soon as the done page had its words,
    which are kept before the app is signed out behind it. `aStepBeingTypedStaysOnItsProject`
    took the address `/` for the app being up, and a mover does nothing before the gate
    (`AppRouter.go`; what comes from outside goes through `open(address:)`, which
    waits): a test that draws the whole app waits for `router.phase == .ready`. New:
    `theNextAccountIsSlow`, with the next account's check held open: the account that
    went is named nowhere by then.
  - Run: "Status", at the top, has the counts. Not done by anyone: a signed
    archive, an upload, a device, a real account, a real group host.
  - The next free numbers: C-303, I-136, and AW in web-faults.
- 2026-12-31: **A Discover tile's sheet**, on `claude/discover-tiles`, with the
  web's change of the same day (web spec §10.46), after the owner's word once a
  tile said only its kind: let it open in a sheet, to see the details first.
  - A press on a Discover tile opens its sheet (`Screens/Friends/
    DiscoverSheet.swift`; 13 §2.10): the tracker's emoji and name, its
    description, then Kind, Goal and how it is set up (a form's columns, a time
    tracker's categories, a list's choices, a project's count of steps), Whose
    it is, which opens their profile, what a copy takes, and Track this too, or
    Tracking it once you have your copy. `FriendsProfile.discoverDetails` builds
    it from the public record alone, as the web's `discoverDetails` does (06
    §2.5); its goal is `TrackerPage.goalRowWords`, the Goal row of someone
    else's tracker page. A private column is named: its name is public and
    comes with the copy. A profile's tiles open nothing, as before.
  - C-306 is new: the tile's button is named "Run by @jonasberg.bsky.social.
    See what it tracks" with its kind and owner as its value, and what a press
    in the sheet leads to is done once the sheet has closed. No question is new.
    (It was written as C-303, then as C-304: `main` used each of those numbers
    the same day, so it was renumbered each time `main` was merged in.)
  - Run, on a Mac with Xcode 27.2. Of the package, `FriendsProfileTests`
    and `DiscoverPageTests` (21 tests in 2 suites, two of them new); the whole
    of it was run after `main` came in (the next entry up). `TrackerTests`:
    1,032 in 117 on the iPad Air 11, and on the iPhone 17 all but one, a
    keyboard test (`SheetUnderAKeyboardTests`' `aShortStepAfterALongOneIsDrawn`)
    that failed while both simulators ran at once and passed when its suite was
    run alone. Of `TrackerUITests`, on both: `FriendsUITests` with the new
    `testADiscoverTilesSheet`, `PrimitivesTests`, `ProfileTests`,
    `PublicPagesUITests`, `RemoteTrackerTests` and `GalleryAuditTests`'
    `testTiles` (48: all passed on the iPhone, 46 on the iPad, where 2 are for
    a phone). Looked at: the sheet on the iPhone in both themes and on the
    iPad, Track this too from it, and Whose it is. Not done: the rest of
    `TrackerUITests`, a device, VoiceOver heard.
- 2026-12-31: **A Discover tile says only its kind**, on `claude/discover-tiles`,
  with the web's change of the same day (web spec §10.46), after the owner's word
  on Discover: a tile shouldn't show a tracker's description or the detail of how
  it is set up, just its type.
  - A tile on Discover is the tracker's emoji, its name, what kind of tracker it is
    ("An amount", "A form", "Notes"), whose it is and Track this too. It said the
    goal after the kind ("An amount · 20 km a week") and the description under it
    (06 §2.5, 10 §9.9, 13 §2.10). `FriendsProfile.discoverTile` builds it, as the
    web's `discoverTile` does; `DiscoverPage.byline` gives its foot. Every tile is
    202 high on a phone and 206 on an iPad, and the loading blocks with them. A
    profile's tiles are as they were.
  - Gone, since nothing else used them: `FriendsProfile.goalPhrase`, `discoverLine`
    and `discoverParts` (the web's too, but its `goalPhrase`, which `main`'s link
    previews took up the same day: it came back at the merge), `DiscoverPage.Words`, `PublicTile.notes`,
    and `TileNote` with `Tile`'s `notes` and the line broken between phrases that
    came this morning.
  - Owner question I-80 (a workout's count goal on Discover: "3 entries a week" or
    "3 runs a week") is closed: neither is printed. No ruling and no question is
    new; the next free numbers are as they were.
  - Run, on a Mac with Xcode 27.2. The package: 6,062 tests in 499 suites, all
    passing on macOS (five tests of what is gone, two new). `TrackerTests`: 1,032
    in 117, none failed, on the iPhone 17 and on the iPad Air 11. Of
    `TrackerUITests`, on both: `FriendsUITests`, `PrimitivesTests`, `ProfileTests`,
    `PublicPagesUITests`, `RemoteTrackerTests` and `GalleryAuditTests`' `testTiles`
    (47: all passed on the iPhone, 45 on the iPad, where 2 are for a phone). The
    rest of `TrackerUITests` wasn't run. Looked at: Discover on the iPhone in both
    themes and on the iPad in light. Not done: a device, VoiceOver heard.
- 2026-12-31: **Someone else's tracker's tile**, on `claude/discover-tiles`, from
  the web's `e49254e4` (web spec §10.46), after the owner's notes on Discover on a
  phone: no emoji, a small name, the three dots out of line.
  - A tile on Discover and on a profile's Trackers leads with the tracker's emoji
    on a chip, the dots level with it and ending where the tile's words do; the
    name is at a section's size; on Discover "An amount · 40 km a week" breaks
    between its phrases where the tile is narrow, and whose it is stands at the
    foot over Track this too, so a row of tiles lines up (10 §9.9, 13 §2.10 and
    §5.6). `Tile` has `emoji`, `titleSize`, `byline` and a note's `phrases`;
    `TrackerTile.emoji`, `FriendsProfile.discoverParts` and
    `DiscoverPage.Words.phrases` are the web's.
  - A tile is 30 taller with its action (212 on a phone) and 54 taller signed out
    (160): the loading tiles take those heights, and the boot screen's profile
    draws the chip, in both apps.
  - No ruling and no question: the two apps draw the same. The next free numbers
    are as they were.
  - At the largest text a long name was cut at its two lines: it takes every line
    it needs there now. The gallery's audit also calls the chip's 22-point emoji
    clipped text, whatever stands round it and however the chip is marked (10's
    update log has what was tried). It is drawn whole on both simulators, so
    `GalleryAuditTests` passes over it with that reason beside it.
  - Run, on a Mac with Xcode 27.2. The package: 6,065 tests in 499 suites, all
    passing on macOS. `TrackerTests`: 1,032 in 117, none failed, on the iPhone 17
    over the final code, and on the iPad Air 11 before the tile's last two changes,
    with `TileTests` (15) again on both after them. Of `TrackerUITests`, over the
    final code on both: `FriendsUITests`, `PrimitivesTests`, `ProfileTests`,
    `PublicPagesUITests` and `RemoteTrackerTests` (46: all passed on the iPhone, 44
    on the iPad, where 2 are for a phone) and `GalleryAuditTests`' `testTiles`.
    `testFindingPeople` failed once on the iPad in an earlier run and passed alone
    and in the last one (letters lost while typing: "If a UI test fails once",
    above). The rest of `TrackerUITests` wasn't run. Looked at: Discover on the
    iPhone in both themes and on the iPad in dark, a profile on both, signed out on
    the iPhone, the boot screen's profile, and the gallery's tiles at the largest
    text on both. The web after its boot shape: `check-tokens`, `check-shell`, the
    build, and the booting profile's picture on a phone. Not done: a device,
    VoiceOver heard.
- 2026-12-31 (Linux cloud session, no Swift toolchain): **The tagline**, the owner's words on the web and here at once:
  `Track anything in your life, alone or with friends.` (`APP_TAGLINE`; 00, "The tagline").
  - `AppInfo.tagline`, so `AppInfo.description`, the landing's headline and every card that ends on the tagline; the
    landing's scene title is `Track anything in your life` (`LandingView`).
  - The tests that quote them were edited to the new words: `AppInfoTests` (the lengths are 51 and 88, from node),
    `ShareTextTests` (the invite link's `subtitle`, from the web's `shareUrl`: the comma is `%2C`), `ShareBoardTests`,
    `SharingStoreTests`, `SharingBench`, and in `TrackerUITests` `PublicPagesUITests`, `ShellTests` and `AuthScreensTests`
    (its reading order now begins `Track anything`).
  - Not compiled and not run: this session had no Swift, so the package's tests and the app's are as they were on
    30 December but for these strings. Run them on a Mac before the next archive. The exporter wrote nothing new.
- 2026-12-31 (the same session, still no Swift toolchain): **The cards' last sentence, and a section the app leaves out.**
  - A card with no figure, and the invite's card, end `Your records stay in your own account.` on the web and here
    (`ShareText.yours`, `SharingBench.yours`; 06 §2.16 and its vectors, 13): `, not in the app` went, since the privacy
    page says the server keeps its own copy of public records.
  - The web's landing has a new section, `Coming soon to iPhone and iPad`, saying what this app adds (Apple Health,
    Shortcuts and Siri, widgets). The app's landing doesn't draw it: C-303 (00 §7, 11 §10). When the app is on the App
    Store, the web's section wants a link and new words.
  - Not compiled and not run, as above. The exporter wrote nothing new.
  - The next free numbers: C-304, I-137 (I-136 is the web's pressable landing's, merged in from `main` the same day),
    and AW in web-faults.
- 2026-12-31 (Linux cloud session; Swift 6.4.1 for the package, no Xcode): **The app's mark** (web D-42), carried in
  when the web's branch was merged with `main`.
  - `ios/Tools/export-mark.mjs` (new) writes `AppIcon.png` (the full-bleed tile at 1024, no alpha channel; byte for
    byte the brand kit's `icon-square-1024.png`) and `AppMark.imageset` (the stack alone at 34 points, 1x to 3x) from
    `src/ui/brandMark.js` and the `--brand-*` tokens. `AppMark` (`Screens/Auth/BrandMark.swift`) draws that image on
    its `checkin` tile in place of the dot; `Radius.sidebarMark` is 7.6 (22.37% of 34), was 11.
  - `export-tokens.mjs` run: ten `brand*` tokens in `NeutralTokens` (71 in all). `ContrastTests`' table has their rows,
    and `Palette` and the gallery's token lists have the ten colours, which `ColourTokenTests` asks for.
  - Run: the package's tests on Linux, 6,051 tests in 499 suites, 6 issues. Four are the Linux-only ones in
    `TypedNumberTests`. Two are in `DesignMetricsTests` (`everyLengthIsTheWebs`, `nothingInTheFileIsLeftOut`) and are
    not the mark's: the web's `--tabbar-h` became `calc(60px + var(--tabbar-inset))` the same day (the tab bar in a
    mobile browser), and `DesignMetrics` still has 84 and no number for `--tabbar-inset`. Left as found, for a session
    that can decide what the app's tab bar should do. `NotificationStoreTests` gained `import Observation`: without
    it the package's tests had not built on Linux since `f3291bc2`.
  - The app's three Swift files that changed (`BrandMark.swift`, `Color+Tokens.swift`, `GalleryTokens.swift`) and the
    package's `DesignMetrics.swift` parse (`swiftc -frontend -parse`).
  - Not built and not run: the app and its two test targets. Before the next archive, build it, run `ColourTokenTests`,
    and look at the icon and the mark as "Next session" says.
  - The next free numbers are as they were.
- 2026-12-31 (Linux cloud session, no Swift touched): **The web's landing under its board, recut**, and none of it
  carried.
  - On the web the headline has a second line (`You own the data. Other apps can use it too.`, the owner's pick), a
    section follows the board (`What else it does`: trackers that log themselves, challenges and groups as cards with
    sample rows, then four shorter items), and `How your data works` is three rows in a panel beside its heading
    where it was three cards. The words of `How your data works` did not change.
  - The app's landing is as it was: I-139 (00 §8; 11 §10.1 names the differences). `landingModel.js` and
    `landingSample.js` are unchanged and no exporter reads the new `landingFeatures.js`, so none was run.
  - No Swift changed, and nothing was compiled or run.
  - The next free numbers: C-304, I-140.
- 2026-12-31 (Linux cloud session, Swift 6.4.1 in Docker, no Mac): **The free limits** (web D-43, plan P18.5; C-304).
  Without supporting the app, so many active trackers and custom boards are in use, the oldest first, and the rest are
  read only. The numbers are the server's and it sends none yet, so nothing changes until the owner turns it on.
  - The rules and words are `Util/Limits/`, held to `src/utils/limits.js` by the new `Fixtures/limits.json` (the
    exporter's `freeLimits`). The store marks and refuses (`TrackerStore+Limits.swift`), `LimitsWatcher` reads the
    status, and Siri, the widgets and Apple Health go by the same mark.
  - The screens: `Screens/Shared/LimitNote.swift` in New tracker, the boards, New area, first run, a new challenge, Join,
    a challenge's page, the log sheet, a tracker's foot and its More section. The Support sheet says what there is
    without supporting (24 §8).
  - Run: the package's tests on Linux, 6,072 tests in 502 suites, 6 issues, the same six as before this: four
    Linux-only in `TypedNumberTests`, two in `DesignMetricsTests` from the web's `--tabbar-inset` and `--tabbar-h`.
  - **Not compiled**: everything under `ios/Tracker` and `ios/TrackerTests`, which only parses here. Build the app, run
    its tests, and look at each screen above with the limits on before the next archive. `-limits 5/1`
    sets them in a Debug build.
  - The next free numbers: C-305, I-140, and AW in web-faults.
- 2026-12-31 (Linux cloud session, with Swift 6.4.1): **Levels, four faults mended with the web** (web plan P21.1).
  - `Leveling.own` takes the higher of this device's public count and the AppView's, and adds what private spaces
    earned; `LevelingModel` asks once more after 5 s when the server's is the higher. Streak badges count every kind of
    tracker and check-ins, for the longest streak there has been (`Metrics.longestStreak`). `LevelClaim.step` and
    `StoreSnapshot.levelSaid` keep the level said on this device apart from the public record's.
  - Specs: 02 §2.7 and the snapshot, 04 §2.14.4 and §2.14.5a, 05's badges and XP note, 11 §2.11, 13 §10.2 to §10.4 and the
    leaderboard.
  - Run: the package's tests on Linux on the tree merged with `main`, 6,063 tests in 499 suites, 6 issues: the four
    Linux-only ones in `TypedNumberTests`, and the two in `DesignMetricsTests` the entry above leaves as found. The
    exporter wrote nothing new.
  - The app's five Swift files that changed (`AppWatchers`, `LevelWatcher`, `AchievementsView`, `LeaderboardView`,
    `AppEffectsTests`) parse. Not built and not run: the app and its two test targets.
- 2026-12-31 (the same session): **The new scoring** (web D-46, plan P21.2).
  - `Leveling.swift` has the web's new score and curve (04 §2.14): `XPWeights.day`, `.Cap`, `.weekDays`, `.lateDays`,
    the levels' `rise` of 25, six new counts in `LevelStats` and `XPSource.of`. `YouSettings.xpRows` says the caps and
    what a day earns, and Achievements prints `xpDayNote` under the rows. `TrackerStore.logNumber` keeps a past day's
    `createdAt` when it is logged again, as the web's does now.
  - The exporter wrote four files: the preview's people now stand at the XP their levels ask for under the new curve,
    and Alex, the preview's own account, is Level 8 with 280 XP to go. `GroupsUITests` and `YouUITests` read that.
    `PreviewAppView.levels` has the new rules too, written out again as the web's stand-in does.
  - Run: the package's tests on Linux, 6,071 tests in 499 suites, 6 issues, the same six as the two entries above.
  - Not built and not run: the app and its two test targets. `AchievementsView` and the two UI test files parse.
- 2026-12-31 (the same session): **Goals, checkpoints and badges** (web D-46, plan P21.3 and P21.4).
  - A tracker keeps what it reached (`reached`, `#reached` on the six tracker lexicons): `Reached` works out what is new
    between two looks (04 §2.22), and `ReachedRecorder` writes it, a window or none, from the stored entries only, so an
    Apple Health figure kept on the device never causes one (C-305). The model has `ReachedMark` and `ReachedKind`.
  - `Leveling` has the XP for it, 38 badges in families and `checkinXp`; `YouSettings.badgeGallery` the furthest of each
    family to wear and the next to earn, with how far along it is. On screen: Achievements, You's stack of badges, and
    the check-in summary's "36 XP".
  - Specs: 01 §2.2, 02 §2.24, 04 §2.14 and §2.22, 05 §2.31.3, 11 §5, 13 §10.3, 00 C-305.
  - Run: the package's tests on Linux, on the tree merged with `main`'s free limits, 6,118 tests in 504 suites, 6
    issues, the same six as the entries above. The
    device's count was also held to the web's over 22 made-up people at two dates each, in a scratch suite that isn't
    kept. The exporter wrote four files (the preview's pace and catalogue fixtures, and the two worlds' figures).
  - Not built and not run: the app and its two test targets. `AppContainer`, `AchievementsView`, `CheckinSummaryView`,
    `YouView` and `YouTests` parse. Look at Achievements and a check-in's summary the first time it is built: the bar
    under the nearest badge and the summary's line have never been drawn.
  - The next free numbers: C-306, I-141, and AW in web-faults.
- 2026-12-31 (Linux cloud session; Swift 6.4.1 for the package in Docker, no Xcode): **teal.fm's plays in both
  collections, and a path through a list** (web-faults AW), with the web in one change.
  - teal.fm writes plays to `fm.teal.feed.play` now; the older `fm.teal.alpha.feed.play` stays known. Checked against
    teal.fm's published lexicon and its repository before anything was changed (00, "teal.fm's plays, in both
    collections"; `docs/design/plan.md`'s row of the same day has what was found and what was not). A play carries no
    `createdAt`, so until now a count on the new collection counted nothing.
  - `Connections.knownSources` has eight sources, both of teal.fm's dated by `playedTime`; `ConnectionForm.examples`,
    `ConnectionWords.fieldExample` and the picker's play icon (`ConnectionFields.swift`, in the app) cover both. The two
    Music lover ideas name the new collection (the exporter's `onboarding-presets.json`).
  - `Connections.getByPath` reads through a list, as the web's does now (05 §2.21.2): a part that is not the list's own
    is read from each object or list it holds, so `artists.artistName` is every artist of a play. The idea
    "Discover 100 new artists" and the field's placeholder name that path.
  - A tracker already saved with `artistName` as its field (the owner said to update those): `Connections.fieldPath`
    reads that field as `artists.artistName` on either of teal.fm's collections. `deriveEntries` reads by it,
    `cleanConnection` stores it, and `ConnectionForm.editableConnection` and `summaryRows` open and word a connection
    by it, so the tracker counts on its next sync and its record takes the path when its connection is next saved.
    No record is rewritten by itself. `ConnectedSyncTests.aPlaysOldField` runs it through the store.
  - Specs first: 00's two Web-baseline paragraphs, 05 (§1.21, §2.21.1, §2.21.2, §2.22, the preset rows, §5.15's
    vectors, §6 question 7, two update logs), 12 §10.9. No ruling was needed: the two apps do the same.
  - `export-trackerkit-data.mjs` run with Node 22: four files written (`onboarding-presets.json`,
    `preset-fields-london-2026-10-18T2020.json`, `tracker-marks.json`, `fixture-connected.json`, whose plays are now
    shaped as real ones), none on a second run.
  - Run: the package's tests on Linux, 6,062 tests in 499 suites, 6 issues, the same six as the entries above (four in
    `TypedNumberTests`, two in `DesignMetricsTests`); with `--filter Connect`, 134 tests in 13 suites, all passing.
    Eleven tests are new, and `AreasStoreTests.seedAreaCounts` puts its plays in the collection the idea counts now.
  - Then merged with `main` (the free limits, levels, link previews, suggested trackers): 6,129 tests in 504 suites,
    the same 6 issues, and the exporter writes nothing. The web's list of sources has ten now, the app's eight: the
    two D-45 added are I-140's. `PreviewWorldTests.thereAreChecks` counted 91 worlds where `main`'s fixture has had 92
    since D-45's `other-apps`, whose session ran no Swift: the count is corrected here, and that world passes
    `PreviewWorldTests` and `PreviewStoreTests`, run for the first time.
  - `ios/Tracker/Screens/TrackerSettings/ConnectionFields.swift` parses (`swiftc -frontend -parse`). Not built and not
    run: the app and its two test targets. On a Mac, run `TrackerTests` and look at From another app with
    `-fixture connected`.
  - The next free numbers: C-306, I-141, and AX in web-faults.
- 2026-12-31 (Linux cloud session, Swift 6.4.1 in Docker, no Mac): **A helper nothing called, removed.** The web's
  `feedItem.js#feedDetailText` printed a form's number column that has a `scale` and no `dimension` as the integer it
  is stored as (`Bench · 5 · 5 · 550` for 55 kg), and `FeedWords.detailText` did the same. Neither app called either
  (the whole of `ios/` and the web's `src/`, `api/`, `mcp/` and `backend/` were searched), so both are gone:
  [web-faults.md](web-faults.md) §2, 00's Web baseline, 06's last update log.
  - `FeedItemTests` lost `detailText` and the rows that asked it. Two now ask `entryText`, as check-friends asks
    `feedEntryText`: an item with no schema is printed as it came, and a schema with no visibility reads as before.
  - `export-trackerkit-data.mjs` run: 133 files, 0 written.
  - Run: the package's tests on Linux. Before `main` was merged in: 6,071 tests in 502 suites (one fewer, the test
    removed), 6 issues, the same six as before. A first run, made while the web's build ran beside it, had two more:
    `FriendsFeedTests`' `manyLikes` and `manyOccurrences` ran past their limit of 60 seconds. Alone they take half a
    second, and a second whole run had the six.
  - With `main` merged in, three times as it moved (link previews, suggested trackers and the levels; the link
    previews' fixes; teal.fm's plays, the entry above): 6,128 tests in 504 suites on the last, one fewer than the
    entry above counts, and the same six issues. The first of those merges had a seventh, which was `main`'s:
    `PreviewWorldTests.thereAreChecks` asked for 91 checks where the fixtures hold 92. It was set to 92 here, and
    the teal.fm session had made the same change on its own, so the two merged as one line.
  - Not compiled: the app, its tests and the widgets. Nothing under them changed, and none of them names
    `detailText`.
  - The next free numbers are as they were.
- 2026-12-31 (Linux cloud session; Swift 6.4.1 for the package, no Xcode): **A challenge's window inside one month**
  (web-faults AX), a fault of the web's that the port had copied. `ruleLine` joined the start's bare day number to the
  end's whole date, so en-US read "Reach 100 km between 1 and November 20"; en-GB, the artboards' locale and nearly
  every test's, read as designed.
  - The web: `groups.js#dayRange` (new) says the month once, on the side the reader's locale writes it ("between
    November 1 and 30"), the short day cut from the whole date's own `formatToParts`. `check-groups.mjs` runs that
    group again in processes started in en-US, ja-JP and fa-IR.
  - Here: `Groups.dayRange`, over `DateWords.parts` and `DatePart` (new), which read the pieces from the localized
    pattern, `DateFormatter` having no `formatToParts`. `Groups.ruleLine`'s signature is as it was, so no screen, intent
    or widget changed. 04 §2.0.3 and §3.2, 06 §1.8, §2.8, §3.7 and §5.13, and 00's front matter have it.
  - Five new tests (`GroupsTests`' three `oneMonthWindows…`, `JSFormatTests`' `dateWordsInTheirParts` and
    `patternPieces`), their expected words printed by Node in each locale. Two expectations in `ChallengeSpokenTests`
    had the fault written into them ("Reach 100 km between 1 and October 31", in en-US): they now ask for what the web
    says, "between October 1 and 31".
  - Run: the package's tests on Linux, 6,077 tests in 502 suites, 6 issues, the same six as before this (four
    Linux-only in `TypedNumberTests`, two in `DesignMetricsTests`). `export-trackerkit-data.mjs`: 133 files, 0 written.
  - **Not compiled**: the app and its two test targets. None of their files changed. On a Mac, `DateWords.parts` has
    not run: Darwin's ICU may punctuate a pattern differently (00 §6.4 pitfall 12), which `parts` reads as it is
    given, so run `JSFormatTests` and `GroupsTests` there before the next archive.
  - Then merged with `main`, twice as it moved (levels, link previews, suggested trackers and teal.fm's plays; then
    `feedDetailText` removed, the entry above): nine conflicts, all in logs and specs, both sides kept. `main` had
    given AW to a path through a list the same day, so this fault is AX. On the last merged tree: 6,133 tests in
    504 suites (6,134 before the second merge, which took a test away), the same 6 issues, and the exporter writes
    nothing (134 files).
  - The next free numbers: C-306 and I-141 as `main` left them, and AY in web-faults.
- 2026-12-31: **The board first, the boot screen's sidebar, the tab bar's height,
  and two widgets**, on `claude/discover-tiles` with `main` merged in (`2b1fc737`:
  the board first, the tagline, the pressable landing, our group host), on a Mac
  with Xcode 27.2. The owner asked for what the web's sessions left open for this
  app to be carried, and for widgets of a single tracker and for logging.
  - **I-137, settled as C-307.** The Trackers tab opens on the board:
    `TrackersViewState()` starts there, `Paths.trackersPath` is `Paths.boardPath`
    and the list is `Paths.listPath`, `PageTransition`'s places follow, and the
    router's `openTrackers()` opens the board, `openList()` the list (12 §1.3).
  - **I-138, settled as C-308.** The loading screen keeps as much of the shell as
    is known: `GatePhase.bootChrome` is the web's `gate.js#bootChrome` (`shell`,
    `side`, `bare`), `AuthSession.hadSessionAtLaunch` what the web reads from its
    stored session, and `BootingShell` draws the sidebar without the tab bar for
    `side` (11 §2.1).
  - **The tab bar's height** is the web's token of `616b1224`:
    `DesignMetrics.tabbarRow`, `tabbarInset(safeBottom:)` and
    `tabbarH(safeBottom:)`, held to the stylesheet's words by `DesignMetricsTests`.
  - **A tracker's own widget and the Log widget** (C-309, I-141; 21 §10.4 and
    §10.5; kinds `app.ethogram.widget.tracker` and `.log`). One tracker, chosen
    in the widget's setup, says what its page's head says (`GlanceFigure` over
    `TrackerPage.heroModel`), for now and for each day, month and year that
    turns in the coming week, so it is right on a morning the app wasn't opened.
    Small and medium on the Home Screen, the Lock Screen's three. Its one button
    is the board tile's round one: a yes or no is ticked where it stands,
    anything else has a plus that opens its log sheet (`OpenLogSheetIntent`, a
    foreground intent). A medium one draws the last seven days beside the words
    (`WidgetSnapshot.loggedDays`, `GlanceDay`). The Log widget is a grid of
    trackers, 4 on a small one and 8 on a medium, each a button: a tick, or the
    log sheet. No figure for a tracker whose figures show only in the app (C-85).
  - **Seen on the iPhone simulator's Home Screen**, the sample account's snapshot
    written by a Debug build launched with `-glance`: both widgets in the
    system's gallery, the setup card and its picker of ten trackers, a yes or no
    ticked in the Log widget, a plus bringing the app forward on Run's log
    sheet, light and dark. What was seen changed the drawing three times (21's
    update log): a note is whole or absent, the action is a button and not a
    `Link`, and the medium widget's empty half took the week. The tests changed
    it once more: with the name given a line of its own, a small widget at the
    largest text overflowed by up to 22 points, so what gives way is now chosen
    for the whole widget at once (21 §10.4, "What gives way").
  - The next free numbers are C-310 and I-142. (`main` took C-304, C-305,
    I-139 and I-140 while this was built, so what is here was renumbered
    before `main` was merged in again: these rulings were written as C-305 to
    C-307 and the question as I-139.) I-136, the landing that takes presses,
    is still open and not built.
  - Run. The package: 6,076 tests in 500 suites, all passing on macOS (it was
    6,064 in 499 after the merge, the first run over `main`'s Swift of that
    day, which a session with no toolchain had edited).
    `TrackerTests`: 1,036 in 117, none failed, on the iPhone 17 and on the iPad
    Air 11, over the final code. Of `TrackerUITests`, on the iPhone over the
    final code: `AreaUITests`, `AuthScreensTests`, `BoardsTests`,
    `ChoosingTests`, `FirstRunTests`, `FriendsUITests`, `HomeUITests`,
    `LaunchTests`, `NewTrackerTests`, `PhoneSideUITests`, `PublicPagesUITests`,
    `ShellTests`, `TrackerIntentsTests`, `TrackerSettingsTests` and
    `TrackersTests` (136: 132 passed, 4 are for an iPad). On the iPad the same
    but `PhoneSideUITests` (134: 4 skipped), over a build with the board first
    and the boot's sidebar in it and the widgets as first drawn: 129 passed, and
    `testNewArea` failed once, at a typing step while a release archive was
    compiling beside it, and passed alone over the final code ("If a UI test
    fails once", above). `TrackerIntentsTests` (8, with the new
    `testAWidgetsButtonOpensTheLogSheet`) ran again on the iPad over the final
    code. An unsigned release archive with placeholder addresses passes
    `check-release.mjs` (36.6 MB, the widgets 19.6 MB). Looked at: the Trackers
    tab on the iPhone, the iPad's loading screen with its first load held, and
    the widgets as above.
    Not done: a device, where the App Group is a signed one; the Lock Screen's
    families anywhere but the tests' drawing; a tinted or clear Home Screen;
    VoiceOver heard; the rest of `TrackerUITests`.
- 2026-12-31: **`main` merged in again, and this branch into `main`**, on `claude/discover-tiles`, on a Mac with
  Xcode 27.2. The owner said to merge. `main` had moved 67 commits on since the morning's merge (the terms and
  email, the free limits, link previews, suggested trackers, levels, the app's mark), and 17 more while that
  was being checked (teal.fm's plays, link previews' first deploy, `feedDetailText`, a challenge's window).
  - Renumbered before merging, since `main` had taken the same numbers that day: the Discover sheet's ruling is
    C-306, the board first, the boot's sidebar and the widgets are C-307 to C-309, a count logged from a widget
    is I-141, and someone else's tracker's tile is web spec §10.46. The next free numbers are C-310 and I-142.
  - One conflict in code, `WidgetSnapshot.build`: `main`'s filter (nothing archived or past the free limit takes
    a log, C-304) met the week of logged days, and both are in. So a tracker past the free limit isn't in the
    widgets' snapshot, and a widget set to one says "This tracker is archived or gone. Edit the widget to choose
    another." (21 §10.4). Those words were written before the limits and don't name them; whether they should
    is the owner's, and has not been asked.
  - A break no conflict showed: this branch had removed the web's `goalPhrase` when a Discover tile stopped
    saying a goal, and `main`'s link previews (D-44) import it. It is back as `main` has it, with its checks.
    TrackerKit still has none: this app draws no link preview (06's log).
  - Two of `main`'s tests were stale on a Mac, where its sessions couldn't run them. `PreviewWorldTests` counted
    91 worlds where the fixtures hold 92 since the `other-apps` account (`main` mended it the same hour).
    `DeleteAccountTests`' list of what an account keeps on the device lacked `tracker-support-<did>`, the free
    limits' copy of what the server last said: the deletion takes it, and `account-deletion.md` names it.
  - **First built on a Mac**: `main`'s Swift of that day, written on Linux (the mark, the free limits' screens,
    the levels' screens, the connection form's fields). It compiles as written. The mark was looked at on the
    iPad simulator in light: the sidebar, the landing's bar and the icon in the Dock ("Next session", above, has
    what is left). The limits' and the levels' screens were not opened.
  - Run over the first merge (`main` at `4c841abb`): the web's 45 check scripts, `check-tokens`, the lexicons'
    lint and `npm run build`; the exporters, which wrote nothing; the package, 6,143 tests in 505 suites;
    `TrackerTests`, 1,037 in 117, whole on the iPad, and on the iPhone whole but for the stale list, then
    `DeleteAccountTests` again (14). Of `TrackerUITests`, on the iPhone `TrackerIntentsTests`, `ShellTests`,
    `LaunchTests`, `TrackersTests`, `FriendsUITests` and `HomeUITests` (55: 52 passed, 3 are for an iPad), and
    on the iPad the first four of those (37: 36 passed, 1 is for a phone). Over the second (`main` at
    `8ff67146`): the web's checks and build again, the exporters, the package (6,158 in 505) and `TrackerTests`
    on the iPhone (1,037 in 117). The web's Discover page and a tile's sheet were shot from the merged
    code, the page in both sizes and themes.
  - Not run after the merges: the other classes of `TrackerUITests`, the release archive, and anything on a
    device.
- 2026-12-31 (a Mac, Xcode 27.2; branch `claude/laughing-cori-dea4b8`): **The landing takes presses** (web P7.6; I-136
  settled as (b), C-310). Six of the sample week's tiles log when pressed and Reading's clock runs from the landing's
  open; nothing is saved or sent.
  - The core: `Util/Landing/LandingPlay.swift` (`LandingPlayRules`), the port of `src/utils/landingPlay.js`, held to it by
    the new `Fixtures/landing-play-london.json` (the exporter's "landing play" part: how it opens at four moments, 28
    presses in order with the board after each, an empty room, the standings at four runs). `LandingPlayTests`, 5 tests.
  - The app: `Tile` takes `pressed` and `noteSpoken` (10 §9.9); `LandingSampleTile` and `LandingView` (11 §10.1a).
    The sample line has the web's second sentence.
  - Run: `swift test --package-path ios/Packages/TrackerKit`, 6089 tests in 503 suites, 2 issues, both in
    `DesignMetricsTests` and neither from this work (the web's `tokens.css` has `--tabbar-inset` and a `calc()` for
    `--tabbar-h` that `DesignMetrics` doesn't know). `TrackerTests` on iPhone 17 and on iPad Air 11-inch (M4): 1029
    tests in 117 suites, 1 issue on each, `DeleteAccountTests.nothingOfItIsLeftHere`, not from this work either (the
    free limits' `tracker-support-<did>`, C-304, is not in the test's list; that work had never run on a Mac).
    `TrackerUITests/AuthScreensTests` on both: 7 tests, 0 failures, `testTheLandingsTilesTakeAPress` among them.
    The exporter with Node 22, twice: 2 files written, then none.
  - Looked at, signed out, on both simulators: light and dark as it opens, all six tiles pressed on the iPad in light,
    and the largest text size in light (the phone scrolled through, Water pressed).
  - Not done: the rest of `TrackerUITests` was not run; Reduce Motion was not looked at and VoiceOver was not listened
    to (the accessibility tree was read on the phone); pressed tiles were not looked at in dark; no device.
  - Left for another session: the two failures above (`DesignMetrics` and the tab bar's tokens; Delete account and
    `tracker-support-<did>`).
  - Merged with `main` (D-44 to D-46, 35 commits) the same day: three conflicts, all in logs and specs, both sides
    kept. The ruling was written as C-308 and renumbered C-310 once `main` had given 308 to the boot screen's chrome.
  - Merged with `main` again after `claude/discover-tiles` went in (`a03bb448`): four conflicts, three in logs and
    specs (both sides kept) and `Tile.swift`, which keeps `main`'s `byline`, emoji and title size with this work's
    `pressed` and `noteSpoken`. On the merged tree: the package, 6,163 tests in 506 suites, all passing (`main`
    had mended the three failures above); `TrackerTests` on iPhone 17, 1,037 in 117 suites, all passing;
    `AuthScreensTests` there, 7 tests, 0 failures; `export-trackerkit-data.mjs` and `export-tokens.mjs` write nothing
    (135 files). Not run again after the merge: the iPad, and the looks in light, dark and the largest text.
    The next free numbers: C-311 and I-142.
- 2027-01-01 (Linux cloud session, no Xcode), the web's splash (web plan P7.8):
  - The web's loading screen where nobody is known to be signed in is now the splash, the mark in motion with the
    app's name under it. Not carried: `00-conventions.md`'s front matter says what changed, and I-142 is the owner's
    question (default: left as it is). `gate.js#bootChrome` and `flowBootShape` answer as they did, so no vector
    changed.
  - No Swift changed, nothing was compiled or run, and no exporter was run (none reads the new files; the mark's
    drawing, `brandMark.js`, is unchanged).
  - The next free numbers: C-311 and I-143.
- 2027-01-01 (Linux cloud session, no Xcode), a profile's Follow row (web spec §10.47):
  - On a phone the web's Follow and Share row now starts at the 16 pt gutter, with the tabs and tiles under it,
    where it started 22 pt in with the head's words. Carried: `ProfileHeader`'s actions and `ProfileBoot`'s step
    out to the gutter as the tabs do (13 §5.3 item 4; `00-conventions.md`'s front matter).
  - The two Swift files were only parsed (`swiftc -frontend -parse`): not built, not run, not seen. To look at on
    a Mac: someone's profile on an iPhone, the Follow row's left edge against the tabs'.
  - No exporter was run (none reads a stylesheet). The next free numbers: C-311 and I-143.
- 2027-01-01 (Linux cloud session, no Xcode), a private space in the web's first run:
  - On the web, first run's last step offers A private space for each pick where spaces work (web spec §6
    "Health trackers ask", §10.48). Not carried: `00-conventions.md`'s front matter says what changed in
    `firstRun.js` (`planCheckins`' `inSpace` and `apart`, `joinSentence`'s last sentence, `seedItemsFor`'s
    `space`, and four new exports), and I-143 is the owner's question (default: left as it is).
  - `export-trackerkit-data.mjs` was run and wrote nothing (135 files): called as the app's ports are, the web's
    functions answer as they did, so no fixture changed.
  - No Swift changed, and nothing was compiled or run.
  - The next free numbers: C-311 and I-144.
- 2027-01-01 (Linux cloud session, no Xcode), a profile's tile opens its sheet (web spec §10.46):
  - The owner: on a profile, Track this too should work as it does on Discover, where a tile opens a sheet of its
    details. Carried with the web's change: `ProfileTrackersTab` presents `DiscoverSheet` through a new
    `View.discoverSheet(_:showsOwner:)`, which `DiscoverSection` uses in place of its own code; Whose it is is left
    out on a profile; signed out the sheet has no foot and no line about a copy (13 §2.10, §5.5, §5.6).
  - New tests: `ProfileTests.testATilesSheet`, and a step in `PublicPagesUITests.testAProfile`.
  - The six Swift files were only parsed (`swiftc -frontend -parse`): not built, not run, not seen. First on a Mac:
    build, then `ProfileTests`, `PublicPagesUITests` and `FriendsUITests` (its `testADiscoverTilesSheet` covers the
    code that moved), and look at the sheet signed out, which has no foot.
  - TrackerKit is unchanged and no exporter was run. The next free numbers: C-311 and I-144.
- 2027-01-01 (Linux cloud session, no Xcode), one-line settings rows, a choice card with a title alone, and the
  badge beside your name (web spec §10.49, §10.50):
  - The owner, from phone shots of the web: the badge worn on You sat on a line of its own under a long name; a
    settings row should be one line, with nothing under its title; and New group's Who can join cards had empty
    room under their titles.
  - Carried: a settings row has no subtitle (`SettingsRows.Row`, `YouSettings.engagementScope` and `streakHonesty`
    gone, `SettingsRowsView`; 05's table, 13 §11.2 and §11.3), and a choice card with a title and no description is
    50 pt with its mark and title centred (`ChoiceFace`; 10's row layout).
  - Not carried: the badge ending the name's last line. `YouHead` still lays the name and the badge out in a
    `FlowLayout`, so under a name that fills its column the badge can stand alone on the next line: I-144 is the
    owner's question (default: left so until it can be built and seen on a Mac).
  - Checked on Linux: `swift test --filter 'SettingsRowsTests|YouSettingsTests'`, 48 tests in 2 suites, all
    passing. `ChoiceCard.swift` and `SettingsRowsView.swift` were only parsed (`swiftc -frontend -parse`): not
    built, not run, not seen. To look at on a Mac: Settings and You (no row taller than 50 pt, the sheets of Who
    can like and reply and Show my streak on my profile still saying their lines), and cards with a title alone
    (New group's Who can join, `NewAtGroupForm`) beside cards with a description (Theme's sheet), which are as
    they were.
  - `export-trackerkit-data.mjs` was run and wrote nothing (135 files). The next free numbers: C-311 and I-145.
- 2027-01-01 (Linux cloud session, no Xcode), the web's pages under You go back to where they were opened (web
  plan P7.9, web spec §10.51):
  - The owner's recording of the web on a phone: Home's bell opened Notifications on the You tab, and Back went to
    You. On the web such a page now goes back to the page that opened it and names it (`Home`, `You`, `Settings`,
    else `Back`), and one opened from Home stays in Home, its tab lit (`hooks/useYouBack.js`, `nav.js#placeOf`).
  - Not carried: the app does what the web did (`go(.notifications)` sets the You tab and pushes on its stack).
    `00-conventions.md`'s front matter says what changed in `nav.js`, `useYouBack.js` and `pageTransition.js`, 11
    §1.2 and §6 and 13 §1.2 and §4.1 say it where they quote the web, and I-145 is the owner's question (default:
    left as it is, until the router can be built and run on a Mac).
  - `tabForPath` and `transitionFor` answer as they did for the app's calls, so no vector changed. No exporter
    reads those files, so none was run.
  - No Swift changed, and nothing was compiled or run.
  - The next free numbers: C-311 and I-146.
- 2027-01-01 (Linux cloud session, no Xcode), what else the private space keeps (web D-50, web spec §10.54):
  - Carried: the sentence under a check-in's times; the model (`privateSettings`, the personal space's six new
    collections, `order`, `inPrivateSpace`); the holdback (C-319); a chart kept where its board is.
  - Not carried: everything a person would see of it (I-148).
  - The package was built and its whole suite run on Linux (only `TypedNumberTests`' four known Linux checks fail).
    No file of the app itself changed. The exporters wrote nothing.
  - The next free numbers, once it met first run's private space (C-315, whose sentence it reworded): C-320 and I-149.
- 2027-01-01 (Linux cloud session, no Xcode), Support the app on the web (web plan P18.8, D-47, web spec §10.52):
  - The owner, from a phone shot of the web's Support sheet: the way to it was buried in Settings, and it had no
    price and little to look at; then that the badge should be a badge with no word, with a sheet behind it. On the
    web someone who isn't a supporter now has a Support card on You and Settings (and a link in the sidebar), the
    sheet is a pitch with Stripe's two prices, and the supporter badge is a mark that opens a sheet.
  - Not carried: the app keeps its Support row, its StoreKit sheet and the chip. `00-conventions.md`'s front matter
    says what changed (`utils/supportPitch.js`, the status's `prices`, `SupporterBadge.jsx`), 13 §10.4 and §11.2 and
    24 §5.1 and §8.3 say it where they quote the web, and I-146 is the owner's question (default: left as it is,
    until it can be built and seen on a Mac).
  - `utils/limits.js` answers as it did, so `Fixtures/limits.json` holds: `export-trackerkit-data.mjs` was run and
    wrote nothing (135 files).
  - No Swift changed, and nothing was compiled or run.
  - The next free numbers: C-311 and I-147.
- 2027-01-01 (Linux cloud session, no Xcode), what a group may not be called under our domain (web D-48):
  - Carried: three more of the host's refusals have words (`AtGroups.errorWords`), and making a group goes back to
    the name when it is the name that was refused, as it does to the address (`NewAtGroupState.Landing.refused(Field?)`,
    `NewAtGroupModel`). The rules are the server's; the app holds none (13 §6.7, `00-conventions.md`'s front matter).
  - Checked on Linux: `swift test --filter 'AtGroup|PreviewGroup'`, 350 tests in 29 suites, all passing. No file of
    the app itself changed. Nothing was built with Xcode, run or seen.
  - `export-trackerkit-data.mjs` was run and wrote nothing (135 files). The next free numbers: C-311 and I-147.
- 2027-01-01 (Linux cloud session, no Xcode), the web's Support sheet has a button for each plan (web plan P18.9, D-47's 7 and 8):
  - On the owner's phone the yearly plan sat under the fold of the web's sheet, so its plans are now two buttons in
    the sheet's foot, each saying its price, where there was a radio group over one button. Not carried, and no new
    question: the app's sheet is StoreKit's, and I-146 stands as it was. `00-conventions.md`'s front matter and 24
    §8.3's note say it where they quote the web.
  - No exporter reads `utils/supportPitch.js`, so none was run. No Swift changed, and nothing was compiled or run.
- 2027-01-01 (Linux cloud session, no Xcode), what the web had and this app didn't, the Apple Intelligence extras, and
  the faults noted and left (PR #223; 00 C-311 to C-317). The owner asked for all of it.
  - **The terms and the account's email** (C-311; 11 §2.19, 13 §11.2): the step before first run, the newsletter's
    tick, the legal pages over it, and Settings' two rows with their sheets. Email Address is in the privacy manifest,
    for the app to work and for the newsletter, and in the App Store answers ([app-review.md](app-review.md)).
  - **The splash** (C-312; 11 §2.1a), **the landing** under its board (C-313; 11 §10.1b, §10.2), **trackers suggested
    from the account's other apps** (C-314; 05 §2.28a, 11 §9.1, 12 §10.9), **a private space on first run's last step**
    (C-315; 11 §9.3), and **a toast that swipes away** (11 §2.10).
  - **Log in your own words**, a step of the log sheet, and **Your week** on You (C-316; 22 §11.1 and §11.3, 13
    §13.2a), and **`LogRowIntent`**, Log a Form (21 §7.9).
  - **The outbox tries again by itself** (C-317; 02 §2.3).
  - **Faults**: a load never deletes a private part another device made while it was out (web-faults AY); a
    challenge's board past 200 people is read best first, with your own place (03 §2.4.3); a saved book or film stays on
    the shelf when the read after it fails (14 §2.10); two people running one group each keep what the other changed.
  - **Checked on Linux**, over the merge with `main`: TrackerKit builds and its whole suite ran, 6,255 tests in 519
    suites; only the four checks of `TypedNumberTests` that fail on Linux alone did. The exporters were run (140 files; `terms`, `first-run`, `splash` and `landing-features` are new, and a preview of first
    run with other apps). TrackerIntelligence and the log sheet's and Your week's models were type-checked against
    stand-ins for Apple's frameworks.
  - **Not checked**: no screen, widget or intent was compiled, run or seen, only parsed, and neither were
    `TrackerTests`' and `TrackerUITests`' new cases. What to look at is at the top of [Next
    session](#next-session-start-here).
  - Not in this: the badge beside your name (I-144) and Notifications from Home's bell (I-145), which are still the
    owner's to ask for.
  - The next free numbers, with what `main` had taken meanwhile: C-320 and I-150.
- 2027-01-01 (Linux cloud session, no Xcode), the web's consistency pass (web plan P7.10, web spec §10.56):
  - The owner asked for a design audit of the web across its screens, then for its High and Medium findings to be
    mended. 19 were, on the web.
  - Carried, in TrackerKit: a custom colour too near the page is drawn a shade off it in that theme
    (`CustomColor.swift`, rule 6, with `heldLight` and `heldDark`; `custom-colours.json`); a finished check-in's
    group on Trackers reads `Done 07:12` in the board as in the list (`TrackersBoard`); Home's row button takes
    `OneTap.sheetWord`'s word, as Trackers' does (`HomeTodaySections.swift`, `OneTapButton.swift`); and
    `LimitsWords.pastLimit(_:)`, the sentence the web says over Trackers past the free limit, held by a new
    `pastLimit` row of `limits.json`. Nothing in the app draws that sentence yet.
  - Ported as numbers alone, after `ContrastTests` and `DesignMetricsTests` caught them missing from the tables:
    `NeutralTokens.sunkenEdge` (`--sunken-edge`), `DesignMetrics.Space.subMax` (`--sub-max`) and
    `DesignMetrics.hintW`, `hintH` (`--hint-w`, `--hint-h`). No view reads them.
  - Not carried: twelve drawings, listed in I-150 (default: left as they are until they can be built and seen on a
    Mac). 11 §2.7 says the web's strip no longer goes to the top on a page with its own foot; 10 has the three
    tokens' rows.
  - Checked on Linux: `swift test --package-path ios/Packages/TrackerKit`, the whole suite, passing but the four
    `TypedNumberTests` checks that fail on Linux only. `OneTapButton.swift`, `HomeTodaySections.swift` and
    `GalleryTiles.swift` were only parsed (`swiftc -frontend -parse`): not built, not run, not seen. To look at on a
    Mac: Home's rows for a rating and a notes tracker (the button says Rate, Note, and is named "Rate Mood"), a
    counter that adds 250 (`+250`), and the board's group heading once a check-in is done.
  - `export-trackerkit-data.mjs` and `export-tokens.mjs` were run (`limits.json`, `custom-colours.json`,
    `NeutralTokens.swift` written). The next free numbers: C-320 and I-151.
- 2027-01-01 (Linux cloud session, no Xcode), This year in a goal's Counts on the web (web plan P9.4, D-30's 14):
  - The owner, from a phone shot of the web's New tracker for Films, its goal step showing two date pickers on
    1 January: a yearly goal should be easy to set without picking dates. On the web Counts now reads `Everything` ·
    `This year` · `From a date`; This year counts from 1 January to reach by 31 December with no date shown, and
    Books' and Films' Reach starts on it, at 12.
  - Not carried: the app's Counts is `Everything` · `From a date`, and a goal the web made with This year should read
    there as From a date with its two dates (by 12 §10.6; not run). `00-conventions.md`'s front matter says what
    changed in `goalForm.js`, `GoalPlanFields.jsx` and `GoalFields.jsx`, 04 §2.9 and 12 §10.6 and §13 say it where
    they quote the web, and I-151 is the owner's question (default: left so, until three segments can be built and
    seen on a Mac).
  - `export-trackerkit-data.mjs` was run and wrote nothing (135 files; again over the merge with `main`, 140 files).
  - No Swift changed, and nothing was compiled or run.
  - The next free numbers, with what `main` had taken meanwhile (I-150, the consistency pass): C-320 and I-152.
- 2027-01-01 (Linux cloud session, no Xcode), Trackers grouped by area until you choose (web D-53, web plan Phase 28):
  - The owner asked that the web's Trackers not be grouped by check-in by default. On the web the list and the board
    are now by area unless the address says `?group=checkin` (`utils/boardGroups.js#groupFrom`, `groupQuery`,
    `GROUP_CHOICES`).
  - Carried (C-320; 12 §1.2, §1.3, §2.2): `TrackersViewState.Grouping` starts by area (`start`), reads an address as
    the web does (`init(address:)`, `query`) and gives the select its order and words (`choices`, `label`, `phrase`);
    `DeepLink` reads through it; `GroupSelect` draws `choices`; the preview journey's two grouping steps swapped. A
    scene still keeps the grouping it last showed.
  - `export-trackerkit-data.mjs` reads `boardGroups.js` since and writes `Fixtures/trackers-grouping.json`; it and
    the fixtures' README are all the exporters wrote (141 files, 2 written).
  - Checked on Linux: `swift test --package-path ios/Packages/TrackerKit`, the whole suite, 6,256 tests in 519 suites,
    passing but the four `TypedNumberTests` checks that fail on Linux only; `TrackersViewStateTests` has the new
    case, `groupedByAreaUntilYouChoose`, over the fixture.
  - Not checked: the app was never built. `DeepLink.swift`, `GroupSelect.swift`, `PreviewJourney.swift`,
    `DeepLinkTests`, `AppRouterTests`, `TrackersViewModelTests` and the UI tests `TrackersTests`, `TrackerPageTests`
    and `ShellTests` were only parsed (`swiftc -frontend -parse`): not built, not run, not seen. The UI tests that
    were written against the check-in grouping now open `?group=checkin`; `testAreas` opens a plain `/trackers`. What
    to look at on a Mac is item 9 of [Next session](#next-session-start-here).
  - The next free numbers, with what `main` had taken meanwhile (I-151, This year; I-152, Home with none to log by hand):
    C-321 and I-153.
- 2027-01-01 (Linux cloud session, no Xcode), a challenge from a tracker that fills itself in (carried from the web,
  the same day):
  - `Groups.sourceTrackers` no longer leaves out connected number trackers, so Books, Films and From another app can
    start a challenge, as they could always join one. `Groups.sourceNote` says under the picked one that anyone who
    joins with a new tracker logs it by hand, `takePartWords` says the same of your own copy, `sourceWords` names
    where Books and Films are kept, and `actionWords` leaves "Add a book" and "Log a film" as they are. 06 and 13 have
    the words.
  - Checked on Linux: TrackerKit's suites for groups and New challenge. No app file changed, and nothing was seen on
    a Mac.
- 2027-01-01 (Linux cloud session, no Xcode), who can see a check-in on first run's last step:
  - The owner, from a phone shot of the web's step with Books alone: it said check-ins are public though no check-in
    was made, and Books' menu had two words with no reason. The app had both faults.
  - Carried (C-321): the line about what others see of check-ins is said only while the step makes a check-in or
    adds to one (`FirstRun.checkinsLine`, where `SetupStepView` said it whenever a time was on), and Books and Films
    say once why they have no private space, where spaces work (`FirstRun.libraryLockLine`). Both are held to the
    web by `first-run.json` (`joins`' `line`, `locks`), which `export-trackerkit-data.mjs` wrote again with the
    fixtures' `README.md` (140 files, 2 written). 11 §9.3 says both.
  - Not carried (I-153): the web's row for the check-in itself, Public or A private space. It needs private
    check-ins (I-148).
  - Checked: the package's first-run suites on Linux (`FirstRunTests`, `FirstRunStateTests`, `AppSuggestionsTests`,
    `CheckinSetupTests`). `SetupStepView.swift` was only parsed (`swiftc -frontend -parse`): not built, not run,
    not seen. To look at on a Mac: `-fixture first-run,other-apps -spaces`, Books alone (no line about check-ins,
    Books' reason under its row), then Books with Mood (the line back, both notes under the rows).
  - The next free numbers, with what `main` had taken meanwhile (I-152, Home with none to log by hand; C-320,
    Trackers grouped by area): C-322 and I-154.
- 2027-01-01 (Linux cloud session, no Xcode), a card that leaves the web's feed (web plan P7.13, web spec §10.59):
  - The owner, with two phone shots of the web's Friends feed: a check-in deleted from its card's More stayed in the
    feed under "Entry deleted". The index's row of it stood on after the store had let go of the entry. On the web your
    own rows now ask the store (`feedItem.js#ownRowGone` over `state/deletedHere.js`), so one deleted here or taken off
    your profile leaves at once, its card closes up (`ui/Presence`) and Undo brings it back.
  - Not carried: the app's `FriendsFeedModel.goneFromProfile` goes by the tracker alone, so a deleted entry's card
    should stand there until the feed is read again (not run), and a check-in taken off by itself keeps its card.
    `00-conventions.md`'s front matter says what changed, 13's More menu on your own card says it where it quotes the
    web, and I-154 is the owner's question (default: left so, until the rule and the motion can be built and seen
    together on a Mac).
  - `export-trackerkit-data.mjs` was run and wrote nothing.
  - No Swift changed, and nothing was compiled or run.
  - The next free numbers, with what `main` had taken meanwhile (I-151, This year; I-152, Home with none to log by
    hand; C-320, Trackers grouped by area; I-153 and C-321, first run's check-in row): C-322 and I-155.
- 2027-01-01 (Linux cloud session, no Xcode), today on a board tile (web spec §10.60):
  - The owner, from a phone shot of the web's board: "0 days running" read as a tracker for running, a name of two
    lines was set too far apart, and the dashed box for today had about four dashes. The app had all three, its
    dashes a fixed 4 and 3.
  - Carried, as `00-conventions.md`'s front matter says: `5 day streak` by the goal's cadence
    (`TrackerPage.streakPeriod`), a tile's name on 17pt lines, and a counted, finer "still to come" outline
    (`DashedOutlineGeometry`, `dashedOutline(_:in:)`).
  - Checked: the package's whole suite on Linux (the four `TypedNumberTests` checks fail there, as they always do,
    and nothing else). `Tile.swift`, `MiniLine.swift`, `Shapes.swift`, the gallery's two files and
    `PrimitivesTests.swift` were only parsed (`swiftc -frontend -parse`): not built, not run, not seen. To look at
    on a Mac: the gallery's Data and Tiles sections, and `/trackers/board` with a yes or no whose name takes two
    lines, in both themes.
  - The next free numbers are still C-322 and I-155.
- 2027-01-01 (Linux cloud session, no Xcode), how precise a measured tracker is, and whole numbers, on the web (web D-54,
  web plan P8.8 and P7.15):
  - The owner, from a phone shot of the web's New tracker (Water, fl oz, "0.0"): a way to keep it in whole fl oz. On the
    web a measured amount or column has How precise beside its Unit, in the record as `precision: { unit, places }`.
    And the web's store and queue refuse a number atproto can't hold.
  - Not carried: `00-conventions.md`'s front matter says what changed and what the app should do with such a record (by
    reading its code, not run), and I-155 is the owner's question (default: left so until a session takes it up; the
    part that keeps a column's choice through a save can be built on Linux).
  - `export-trackerkit-data.mjs` was run and wrote nothing. No Swift changed, and nothing was compiled or run.
  - The next free numbers, with what `main` had taken meanwhile (I-152 to I-154, C-320 and C-321): C-322 and I-156.
- 2027-01-01 (Linux cloud session, no Xcode), full access without paying (web D-55, plan Phase 30):
  - The owner asked for a list of people with everything supporters have, and for Anisota's members to have it by
    themselves. Both are the server's, so the app's limits and badge follow with no change.
  - Carried (C-322): the Support sheet says how someone who doesn't pay came by it, where it would have said "You
    support the app on the web"; what ended is said by name (`SupportReading.via`, `LimitsWords.ended`), held to the web
    by `limits.json`, whose exporter has five more readings. `Terms.policyDate` is January 3, 2027, as the web's (January 4 since D-71).
  - Not carried (I-156): the admin's page.
  - Checked: TrackerKit's suite on Linux. No file of the app's own changed, so nothing was left to parse; the sheet has
    not been seen on a Mac with either source.
  - The next free numbers, with what `main` had taken meanwhile (I-155, how precise): C-324 and I-157.
- 2027-01-01 (Linux cloud session, no Xcode), Bluesky follows from Friends and a profile that isn't here yet on the
  web (web plan P29.1 to P29.3, D-56):
  - The owner asked for an easier way, from Friends, to bring in your Bluesky follows or find who of them is already
    here, and for a sign on the profile of an account that has never used the app. On the web the card now reads the
    whole follow list and who is here (as 27's setting does), shows on a phone, and has Follow all; such a profile
    says `{Name} isn’t on Ethogram yet` in place of its tabs.
  - Not carried: the app's card is 13 §2.11's, and a profile that isn't here draws three empty tabs.
    `00-conventions.md`'s front matter says what changed (`friendsService.loadBskyFollows` is gone from the web;
    `utils/friendsBluesky.js` keeps what `FriendsBluesky.swift` ports), and I-157 is the owner's question (default:
    left so, until it can be built and seen on a Mac).
  - `export-trackerkit-data.mjs` was run (141 files, 4 written): the harness gained someone on Bluesky who isn't
    here (Greta Lindqvist) and the variant `no-follows`, so `fixture-people.json` lists her, `fixture-no-follows.json`
    is new, and `fixture-default.json` and `preview-worlds-london.json` name the variant. Run again over the merge
    with `main` (142 files), it wrote nothing.
  - One Swift line changed: `PreviewWorldTests.thereAreChecks` counts the worlds (94, with `no-follows` in London).
    The package's whole suite was run on Linux (6,255 tests; 6,257 over the merge with `main`): it passes but for
    the same four `TypedNumberTests` issues. Nothing of the app was compiled or run.
  - The next free numbers, with what `main` had taken meanwhile (C-320 and C-321; I-152, Home with none to log by
    hand; I-153, first run's check-in row; I-154, a card that leaves the feed; I-155, how precise a tracker is;
    C-322 and I-156, full access without paying): C-324 and I-158.
- 2027-01-01 (Linux cloud session, no Xcode), the web's challenges of nearly any kind (web D-57, web plan Phase 31):
  - Not carried (I-158): the twelve kinds, Count it with, and a joiner's new tracker that fills itself in.
    `00-conventions.md`'s front matter says what a challenge made that way on the web does in the app.
  - Carried: `PreviewAppView` computes the public board as `sql/036` does (averages, a form's rows or one column, a
    project's steps, and `measure`). `export-trackerkit-data.mjs` wrote `preview-worlds-london.json`,
    `preview-worlds-new-york.json`, `models-fixture.json` and `fixture-catalogues.json`.
    `ChallengeTemplate.connection` reads the lexicon's new key, so a template keeps it; nothing acts on it.
  - Checked on Linux: TrackerKit's whole suite. Nothing was seen on a Mac.
  - The next free numbers: C-324 and I-159.
- 2027-01-01 (Linux cloud session, no Xcode), the consistency pass's Low findings on the web (web plan P7.11, web
  spec §10.66):
  - The owner asked for the audit's 22 Low findings to be mended after its High and Medium ones. They are, on the web.
  - Not carried: all of it is how the web draws things. `00-conventions.md`'s front matter says what the specs quote
    that changed there (first run's phone top row and foot, the log sheet's category picks, a tracker foot's second
    action, Track this too, the tab bar on pages further in), 11 §9 says it where it describes the row, and I-160 is
    the owner's question with thirteen drawings (default: left so until they can be built and seen on a Mac).
  - One token is new on the web, `--checkin-ring`; no Swift table reads its group. `export-tokens.mjs`,
    `export-trackerkit-data.mjs` and `export-collation.mjs` were run and wrote nothing.
  - Checked on Linux: `swift test --package-path ios/Packages/TrackerKit`, the whole suite (its result is in the web
    plan's session log). `FirstRunBar.swift`, where a comment changed, was only parsed (`swiftc -frontend -parse`):
    nothing of the app was built, run or seen.
  - The next free numbers, with what `main` had taken meanwhile (I-153 and C-321, first run's check-in row; I-154, a
    card leaving the feed; I-155, how precise a measured tracker is; C-320, Trackers grouped by area; C-322 and I-156,
    full access without paying; I-157, Friends and Bluesky follows; I-158, challenges of nearly any kind; I-159, how a
    tile is drawn): C-324 and I-161.
- 2027-01-01 (Linux cloud session, no Xcode), a friend's card is one sitting (web D-59, web plan P33.2):
  - The owner, from a phone shot of a friend's profile on the web: one line of reading had become two. The friend's repo
    held two records of one yes, the second another app's. The app had the same rules, so the same card.
  - Carried, as `00-conventions.md`'s front matter says: cards close after 15 quiet minutes, a line with its time for each
    log of a tracker logged more than once, the same yes once, and `clearDay` taking every record of a day, with Undo for
    each.
  - Checked: the package's whole suite on Linux (6,269 tests). The four `TypedNumberTests` checks fail there, as they
    always do, and so do four lexicon tests (`item11EveryKeyThroughItsLens`, `item13EnumsEqualTheirLists`,
    `requiredListsAsDocumented`, `item14EveryLexiconExample`), which are `main`'s since #245 and #249: the web's lexicons
    have `precision` (D-54, I-155) and `tile` (D-58, I-159), and the model knows neither. Nothing else fails. No view
    changed; the app, its widgets and its tests were only parsed (`swiftc -frontend -parse`): not built, not run, not
    seen. To look at on a Mac: Friends and a profile with two sessions of one timer a few minutes apart.
  - The next free numbers are still C-324 and I-161.
- 2027-01-01 (Linux cloud session, no Xcode), finding people asks an index of every account first (web data-map §3.7):
  - `BskyService.searchActorsTypeahead` asks `typeahead.waow.tech`, then Bluesky where that fails, is late (2 s) or
    finds nobody, and leaves a host that failed alone for a minute. `HostSettings.peopleSearchHosts()` says whom; an
    AppView chosen on the device is asked alone. `00-conventions.md`'s front matter and 03 §2.8.5 have the rules.
  - `export-trackerkit-data.mjs` was run and wrote nothing but the policy's date (`terms.json`), which is `main`'s too.
  - No file of the app's target changed. The package was built and its whole suite run on Linux, twice:
    before `main` was merged in, only the four `TypedNumberTests` checks that fail there did. Over `main` at
    `cd81957f`, `LexiconFixtureTests` and `LensRoundTripTests` fail too: the lexicons' new `tile`, `places`,
    `precision` and the challenge's `connection` aren't in the Swift lenses or `Kinds.allowedKeys` yet. This change
    touches neither. #252, merged in after that, was not built with it.
  - For a Mac: type a handle at the sign-in and a name in Find people over a real connection, then with
    `typeahead.waow.tech` blocked.
- 2027-01-01 (Linux cloud session, no Xcode), “Not in a check-in” alone has no heading (web spec §10.68, web plan P28.4):
  - The owner, from a phone shot of the web's board by check-in with every tracker under that one heading, asked
    whether it needs one. On the web `boardGroups.js#checkinGroups` now titles the trackers no check-in asks only
    under another group.
  - Carried (C-323; 05's `checkinGroups`, 12 §1.3): `BoardGroups.checkinGroups` gives that group no title where it is
    the only one, as it did with no check-ins; the list and the board already draw an untitled group with no heading.
  - No exporter reads `checkinGroups`: `export-trackerkit-data.mjs` was run and wrote nothing (144 files).
  - Checked on Linux: `swift test --package-path ios/Packages/TrackerKit`, the whole suite, 6,258 tests in 519 suites,
    passing but the four `TypedNumberTests` checks that fail on Linux only; `BoardGroupsTests` has the new case,
    `theRestAloneIsUntitled`.
  - **`main`'s core tests fail since, and not for this**: with `main` merged in, the suite has 30 more issues, all in
    `LexiconFixtureTests` and `LensRoundTripTests`, and they fail the same with `main`'s own copies of the two files
    this changed. It is what the entry above this one found: the lexicons' new keys (`precision`, `tile` and the
    others it names) have no place in the Swift lenses or `Kinds.allowedKeys` yet. Not mended here.
  - Not checked: the app was never built. No file of the app changed, so nothing was parsed either; what to look at
    on a Mac is in item 9 of [Next session](#next-session-start-here).
  - Not carried, and nothing to carry: the web's repair of a screen's file that didn't come (web spec §10.69). It is
    about the web's build and its loader.
  - The next free numbers, with what `main` had taken meanwhile (C-322, full access without paying; I-154 to I-160):
    C-324 and I-161.
- 2027-01-01 (Linux cloud session, no Xcode), the ideas (web D-60, web plan Phase 34; C-324):
  - The owner asked for the tracker ideas to be reworked on first run and in New tracker: more of them in more groups,
    showing what the app can do, many starting with a goal for the year, and a chip that says what it is. Built on the
    web and carried here the same day. Every detail is a default the owner hasn't reviewed (web D-60).
  - The core, tested on Linux. New: `Util/Goals/YearGoal.swift` and `PresetGoal.swift` (a goal for the year, built on
    the day the tracker is made), `Util/FirstRun/PresetNotes.swift` (a chip's second line). Changed: the catalogue
    (`onboarding-presets.json`: 159 presets, 23 groups, each with a `starter`), `FirstRunIdeas` (the fifteen chips are
    catalogue presets), `TrackerForm` (`ideaLine`, `ideasForKind`, `kindIdeasTitle`, the kinds' examples),
    `AreaTemplates` and `Areas+Templates` (25 templates, the starter few ticked, a chip counting toward an area),
    `HealthData` (therapy, vitamins and smoking words), `FirstRunState` (`topIdeas`). 05 §2.33.0 has the rules.
  - `export-trackerkit-data.mjs` writes one new fixture, `ideas.json` (the web's `yearGoal.js`, `presetGoal.js`,
    `presetNotes.js`, `firstRunIdeas.js`, `firstRun.js#seedItemsFor`, `trackerForm.js` and `areas.js` over the new
    catalogue), and wrote `onboarding-presets.json`, `preset-fields-london-2026-10-18T2020.json`, `first-run.json` and
    `tracker-marks.json` again. Every expectation in the tests that changed came from a fixture or from a run of the
    web's modules, never from what Swift printed.
  - The app, written and only parsed (`swiftc -frontend -parse`, 15 files, no failures): `ChipToggle`'s `sub` and
    `tall`, `ChipRadio`'s emoji and spoken name, `IdeasStepView`'s More ideas as group chips, `FirstRunViewModel`'s
    `note` and `line`, `SetupStepView`'s line under each pick, `NewTrackerViewModel`'s `kindIdeas` and
    `NewTrackerSteps`' `IdeaRow` and `KindIdeas`, the gallery and the two previews. None of it has been built, run
    or seen.
  - `ios/TrackerTests/Fixtures/first-run-writes.json` (4 runs) and `new-tracker-writes.json` (9 runs) were pressed
    through the web's harness again: first run's picks are the new chips, New tracker's yes or no run is named Dishes
    (Vitamins is a health word now), and its searched Sleep is the new one.
  - The typed idea in the tests and the previews is "Language drills": "Language practice" is one of the catalogue's
    now, so typing it presses that chip.
  - Checked on Linux: TrackerKit's whole suite. Before `main` was merged in, 6268 tests with the four
    `TypedNumberTests` issues Linux always has and no other. Over `main` merged in, 6274 tests with 34 issues: those
    four, and 30 that `main` brought and this change has no part in, all in `LexiconFixtureTests` and
    `LensRoundTripTests`. 13 are about `precision`, the key the web's D-54 added to the number and dataset lexicons
    with no Swift beside it (I-155; that session's entry above says nothing was compiled or run), and 17 about
    `tile`, the key the web's D-58 added to the six tracker lexicons the same way (I-159). `main` was merged in twice
    more after that (a friend's card as one sitting, finding people, speed), and the suite was not run over those:
    the run begun over the third was stopped when the fourth arrived. Whoever takes I-155 or
    I-159 up mends them: the lens needs `precision` on a number tracker and on a form's `#field` with its
    `#precision` def, and `tile` on every tracker with its list of values.
  - **First on a Mac:** build the app, run `FirstRunViewModelTests`, `NewTrackerViewModelTests`, `ChoosingTests`,
    `SuggestionTests`, `IntelligenceServiceTests` and `SuggestionsUITests`, then look at first run (the chips' second
    line in both themes and at the largest text size, More ideas on iPhone and iPad, the last step's lines) and New
    tracker's first step with a kind picked.
  - The next free numbers: C-325 and I-161.
- 2027-01-01 (Linux cloud session, no Xcode), the web's feedback board (web plan P35, web D-61, web spec §10.71):
  - The owner asked for a feedback, bug reporting and suggestions area on the web, as Anisota has, in userinput.app's
    records. It is a public board at `/feedback` from a `Feedback` row in Settings: send, vote, reply, and for the
    owner and moderators a status, pin, hide and close replies.
  - Not carried (I-161; default: left so). `00-conventions.md`'s front matter says what the specs quote that changed:
    Settings' new row, the web's "This stays" line on Delete account, the privacy policy's lines, and nine
    collections the backend declares for the web's step-up (the app's sign-in is unchanged).
  - `export-trackerkit-data.mjs` was run and wrote nothing.
  - No Swift changed, and nothing was compiled or run.
  - The next free numbers: C-325 and I-162.
- 2027-01-01 (Linux cloud session, no Xcode), You is your profile on the web (web D-63, web plan P37.1):
  - The owner asked for the web's You to show your profile and feed rather than settings. It is a profile pointed at
    yourself now, and the settings rows are on Settings alone.
  - Not carried: I-166 is the owner's question. No Swift changed; the three exporters were run and wrote nothing.
  - The next free numbers: C-325 and I-167 (I-162 to I-165 are the open branches' to take).
- 2027-01-01 (Linux cloud session, no Xcode), Share on a profile gives the profile's own address (web D-44, web plan P19.4):
  - `ShareActions.profileLink(_:)` is `/profile/<handle>` on the web app, with no `/s` and no referral code (13 §1.4);
    `ShareActionsTests.theLinks` and `withNoWebApp` say so. Parsed only: neither has been built or run.
  - Then every other link (web plan P19.5): `AppLinks.shareURL` is gone and each is `buildAppLink(ref:path:)`, a page's own
    address with `ref` alone (`ShareText`, `ShareBoard`, `ShareActions.inviteLink`), a challenge's `/challenge/<did>/<rkey>`.
    A `/s` link the app receives is still read (`shareDestination`). I-7's paths gain `/challenge/*`. 06 and 13 say so.
  - Checked on Linux: TrackerKit built and its whole suite run, 6288 tests with 40 issues: the four `TypedNumberTests` ones
    Linux always has, and 36 in `LexiconFixtureTests` and `LensRoundTripTests` about lexicon keys `main` has with no Swift
    beside them (`tile`, `precision`, `timeFormat` and more, the entries above; I-155, I-158, I-159, I-163). Every
    sharing suite passes. The app's own files and tests (`ShareActions`, `PreviewSheet`, `ComposerTests`,
    `ShortcutTests`) were only parsed: a Mac has still to build them.
- 2027-01-01 (Linux cloud session, no Xcode), when an automatic figure was (web spec §10.75, web plan P33.4):
  - The owner, from two phone shots of the web's Friends: some cards had no time, and the order looked off. An entry a
    tracker counted by itself is stamped with its day alone, and its card was placed at that noon UTC. The app had the
    same rules, so the same fault.
  - Carried, as `00-conventions.md`'s front matter says (C-246 amended, no new ruling): such an entry is when the index
    last heard of it, within its own day (`Dates.countedAt`, `dayEnd`), in Friends, on a profile and on Home; what was
    counted for someone in a day is a card of its own, its lead the same entry whichever was counted last. And one of
    them is singular where it is someone else's: "Bluesky posts 1 post", not "1 posts" (`FeedItem.connection`,
    `Connections.unitFor(value:_:)`; C-160's fields gained the one). Every unit the app writes has its singular now
    (articles, links, episodes, replies, Rocksky's plays), on your own screens too.
  - Checked: the package's whole suite on Linux (6,294 tests, over `main` at `c4fb8810`). Only the four
    `TypedNumberTests` checks and the four lexicon tests named in the entries above fail, as they do on `main`. No view
    changed and no exporter reads any of it. The app was not built, run or seen. To look at on a Mac: Friends, where
    someone's songs or posts counted today should have a time and sit among today's cards.
  - The next free numbers are still C-325 and I-167.
- 2027-01-02 (Linux cloud session, no Xcode), Friends opens on All on the web (web D-65, web plan P39.1):
  - The owner, from a phone shot of the web's Friends: the button at the top right made no sense, and an empty or quiet
    Following might show All. The web's button says Invite and opens the share sheet; Friends opens on All where nobody
    you follow has logged anything for three days, or you follow nobody, and says so in a line over the feed.
  - Not carried: I-167 is the owner's question, and `00-conventions.md`'s front matter says what 13 §2 quotes that
    changed. No Swift changed; the three exporters were run and wrote nothing.
  - The next free numbers: C-325 and I-170 (I-164, I-165 and I-168 are the open branches' to take).
- 2027-01-01 (Linux cloud session, no Xcode), **what a moderator can do** (web D-66, plan Phase 40: this is
  P40.3; `port/28-moderation.md`, new; 00's C-325 to C-329). **Only TrackerKit was built and tested. The app
  was only parsed: it has not been built, run or seen with any of this.** Written in two passes the same day,
  the second after the web's review changed the web and `sql/038` under it.
  - TrackerKit, new: `Util/Social/Moderator.swift` (the port of `src/utils/moderator.js`, every word) and
    `TakenDown.swift`; `Services/ModerationService.swift` (the probe `rpc trackerapp_moderated`, a GET for 20
    things or fewer; the queue and the actions at `/moderation/review`); `Store/Social/ModeratorStore.swift`,
    `ModeratorActions.swift`, `ModeratedReads.swift`, `TakenDownModel.swift`;
    `Store/Preview/PreviewModeration.swift`. Changed: `BFFCapabilities.moderator` and `AuthSession.moderator`;
    `AppViewClient.execute(_:onView:)` and the five reads that ask sql/038's views first (`FeedService`,
    `LevelingService`, `ChallengeService`); `.takenDown(stopped:)` on `RemoteTrackerPage`, `ActivityPage` and
    `ChallengePageModel`, `down` on `ProfilePage.Blocks`, and their models' gates; the feeds', a profile's and
    Discover's lists through `itemsShown` and `trackersShown`; `OverlayQueue.Kind.moderate`;
    `SettingsRows.RowID.moderation`; `Paths.moderationPath`; the preview's `-moderator` and `-moderated`.
  - The app, written and parsed only: `Screens/Moderation/ModeratorHandle.swift` (`@AsModerator`),
    `ModerateSheet.swift`, `TakenDownView.swift`; `Screens/Settings/ModerationView.swift`; `AppRoute.moderation`
    with its deep link and mover; `OverlayPayload.moderate`; the queue's loader in `AppEffects`; Settings' row;
    a moderator's items in eight menus (a check-in's card, a reply, a challenge's note, a profile's head and its
    tracker tiles, Discover's tile, someone else's tracker, a challenge); the taken-down state on a tracker, a
    check-in, a challenge and a profile; a stopped profile's head with no name or face for anyone but a
    moderator; "Kept off feeds" on a limited profile for a moderator alone.
  - `export-trackerkit-data.mjs` was run with Node 22: it wrote `Fixtures/moderator.json` (from
    `src/utils/moderator.js`), its line in the fixtures' `README.md`, both `preview-worlds-*.json` and
    `Tracker/Resources/Preview/fixture-catalogues.json`; run again at the end, 136 files, 0 written.
  - The second pass, after the review: what can be hidden (`Moderator.canHide`: never a record in a space, so
    the report sheet offers only the account's actions and Dismiss for one); what a page may ask the index
    (`probeOwner`, `probeKeys`: by DID and `at://<did>/…` only, never the viewer's own); the toast for what
    another moderator had done already, with no Undo (`alreadyWords`); an index from before `sql/038` asked
    again after five minutes (`AppViewClient.missingFor`, the five reads and the probe), and at once where the
    older name refuses the app's key; the challenges you joined (`TakenDownList` in `ChallengeListModel`,
    `JoinedChallengeModel` and `FriendsGroupsModel`, and Remove it from your list on a taken-down challenge's
    page, `ChallengePageModel.removeTakenDown()`; C-329); the page gate by the web's rewritten rule (C-325
    reworded); the preview's fake index held to `sql/038` as the harness's is (sixteen tables, what points at a
    hidden record, a hidden tracker's check-ins, the leaderboard closed to the app's key, a limit over a stop
    answering `already`).
  - Checked on Linux (Swift 6.4.1), at the end: `swift test --package-path ios/Packages/TrackerKit`, **6,225
    tests in 512 suites; all pass but `TypedNumberTests.groupedAsItsLanguageGroups`, 4 issues, Linux's own**.
    Of them the six new suites are 69 tests: `ModeratorTests` (the fixture), `ModerationProbeTests`,
    `ModeratedViewsTests`, `ModerationReviewTests`, `ModeratorStoreTests` and `PreviewModerationTests`; four
    more are in `ChallengeListModelTests`, `JoinedChallengeModelTests`, `GroupRowsModelTests` and
    `ChallengePageModelTests` (a taken-down challenge in each list, and the page's Remove with its Undo). Six
    older tests in `FeedServiceTests` and `ChallengeServiceTests` named the views a profile and a challenge
    read before sql/038; they name the new ones now, and `ModeratedViewsTests` holds the fall back to the old.
  - Run again over the merges with `main` (its ranked challenge board, whose two reads go through the board's
    view, `ChallengeService.standings`; its terms and email beside `moderator` in the session's capabilities;
    its two email rows beside Moderation in Settings): **6,329 tests in 525 suites, the same 4 issues alone**.
    The exporter wrote `preview-worlds-london.json` again, then nothing. And once more over the merge that
    brought Trackers grouped by area (C-320): **6,330 tests in 525 suites, the same 4 issues**, the exporter
    writing nothing (142 files). And over the one that brought first run's check-in line (C-321): **6,331
    tests in 525 suites, the same 4 issues**, the exporter again writing nothing. And over the one that brought
    full access (C-322), challenges of any kind and the tile's picture: **6,335 tests in 525 suites, 34 issues**,
    the same 4 and 30 that `main` has by itself at `6dabc01a` (run there too, in a worktree: `LexiconFixtureTests`
    27, `LensRoundTripTests` 3). They are the web's `tile` (D-58) and `precision` (D-54) on the lexicons with no
    place in `Kinds.allowedKeys` or the lens tables; nothing of this work's, and left for whoever carries I-155
    and I-159. The exporter wrote the two `preview-worlds` files again, then nothing (144 files). And over the one
    that brought the ideas (C-324) and a card per sitting: **6,362 tests in 526 suites, the same 34 issues**
    (`main`'s own log says of the 30 that they are its lexicons', not a change's), the exporter writing
    `preview-worlds-london.json` once more (146 files).
  - Parsed with `swiftc -frontend -parse`, 28 files, none with a word from the compiler: the 22 app files
    changed, the 4 added, and `TrackerTests/App/DeepLinkTests.swift` and `AppRouterTests.swift`, which learned
    the new route. A parse proves only that a file is Swift: names, types and calls are unchecked. No file name
    is twice in a target, and no app type has a TrackerKit type's name (C-25).
  - The Xcode project needs no change: `project.yml` gives the app's folders as synchronized
    (`type: syncedFolder`), so a file under `ios/Tracker/` is in the target as it stands. `xcodegen` isn't
    installed in this session and wasn't run.
  - Not done: no test was added to `TrackerTests` or `TrackerUITests` for the menus, the sheet or the page
    (none could be run here); nothing was shot. F7.5 in the build plan says what a Mac is to do.
  - Web faults found, all mended on the web the same day, before anything was released (web-faults.md): AZ (a
    moderator's page could go by the older of two answers; the web's hook was rewritten and both apps go by
    one rule now, C-325), a short address that skipped the probe, and a list's filter that compared a record
    with a word.
  - **Feedback** (web D-61, which reached `main` while this was open; the board isn't in this app, I-161). The web
    reports feedback through the same private sheet, so a report about it is in this queue too, and its record is
    userinput.app's, which the index never holds. `Moderator.canHide` and `canModerateTarget` now take only one of
    this app's own records (`indexedPrefix`), `feedbackSubject` and `feedbackElsewhere` are ported,
    `subjectTitle` says "Feedback by …", and `moderationFailure` words the backend's new 400 `not_indexed`.
    `moderator.json` gained those rows (another app's records among what may be moderated, hidden and titled, and
    `feedback`), `ModeratorTests` a test. The queue's sheet says the one line under its choices
    (`ModerationView`, parsed only). Over that merge: **6,363 tests in 526 suites, the same 34 issues**. Over the
    next, which brought the web's D-64 (times of day; not in this app, I-163): 40 issues, the six new ones
    `LexiconFixtureTests`' too, for `timeFormat` on `preferences` and `privateSettings`, lexicons this branch
    doesn't touch (the lens tables don't know the key yet, as with `tile` and `precision`).
  - The next free numbers: C-330 and I-170. `main` took C-311 to C-324 and I-147 to I-169 while this was written, and D-49 to D-65 on the web, so what is here was renumbered before `main` was merged in again, fourteen times in all: the rulings were written as C-311 to C-315, then C-320 to C-324, then C-321 to C-325, then C-322 to C-326, then C-323 to C-327, and are C-325 to C-329 now; the web's decision as D-49 (plan Phase 24, spec §10.53), then D-52 (Phase 27, §10.56), then D-53 (Phase 28, §10.58), then D-54 (with §10.59, §10.60 and §10.61 in turn), then D-55 (Phase 29, §10.62), then D-59 (Phase 33, §10.66), then D-61 (Phase 35, §10.71), then D-64 (Phase 38, §10.74), then D-65 (Phase 39, §10.75 and §10.76); it is D-66, Phase 40 and §10.78 now, and its migration, written as `sql/036`, is `sql/038`. No question was added.
- 2027-01-01 (Linux cloud session, no Xcode), how fast an account is read and kept, after the web's own (`c8fe5884`).
  - **The account read once, straight from its host** (C-330; 02 §2.5, §2.10; 03 §3.5a). Your own public records come
    from your host itself, the entries and the check-ins' occurrences in ranges side by side, and a launch reads them
    once where an account with a private space read them twice. Measured over a pretend host that answers after 60 ms,
    in its time and not a phone's: 3.7 s before and 0.8 s now with three years of entries
    (236 requests before and 128 now where there is a private space).
  - **What this device keeps, written quicker and not for nothing** (01 §4.2; 02 §3.6). The snapshot is written as
    bytes by a writer of its own, byte for byte what it was over the preview's snapshot, every fixture and made-up
    values: 10 ms at three years of entries where it took 73 (a release build on this machine). And a load that
    brought nothing the file doesn't already say writes nothing; a change made here always does.
  - **A launch's other reads** (C-331; 02 §2.11, §2.23a). A source in your repo is read once for every tracker that
    counts it: three over one of 1,950 records ask for 21 pages of it where they asked for 63. A count asked for while another runs is made after it, and a book or film saved over records read
    hours ago changes only its own days. Who is in an Atmosphere Group is read by the screens that show it; a launch
    reads the group's own repo and your own confirmation, and nobody is said to have not confirmed before their host
    was asked.
- 2027-01-01 (Linux cloud session, no Xcode), the launch, and what the system starts the app for. On top of PR #223.
  - **A launch on the saved session** (C-332; 03 §2.2 "Opening ahead", 02 §2.4 and §3.9, 11 §2.1): where no answer
    could have drawn another page, the app opens on this phone's copy while `/oauth/session` is asked beside it, as the
    web does since `c8fe5884`. Nothing with the token leaves before the answer, nor in a launch that stays on its
    loading screen until it comes. Over the tests' transport, with that
    answer held back, the app was up with its trackers and only that one request had been made; before, it showed the
    loading screen for as long as the answer took, 8 s at most. The same 28 requests made up that launch before and
    after, what was queued still sent before the account's records are read.
  - **A start for Apple Health** (C-333; 20 §5.4, 02 §3.9) paints this phone's copy and doesn't read the account, unless
    what changed is copied to it. Six trackers logged each day for 1, 3 and 5 years, over the
    package's fake server: 46, 90 and 134 requests a wake before (58, 102 and 146 with a private space), 3 now.
  - A group of yours whose member list isn't in yet is spoken of as yours on its page (C-294), as on the web; and someone
    let in before everyone in it was asked isn't held as not having confirmed.
  - The app target's part, parsed and not compiled: `App/AppContainer.swift`, `App/Effects/AppEffects.swift`,
    `Platform/Background/BackgroundTasks.swift`, `Screens/Groups/AtGroupRoleSheets.swift`,
    `Screens/Moderation/ReportSheet.swift` and `Screens/Trackers/TrackersViewModel.swift`; in its tests, `Platform/HealthEngineTests.swift#startedByAChange`.
  - `PrecisionDef`, `TilePicture` and `TimeFormat` (01 §2.2, §2.3, §2.7): the model reads the web's `precision` (D-54),
    `tile` (D-58) and `timeFormat` (D-64) and does nothing with any of them (I-155, I-159, I-163). The tests over
    `lexicons/` that the entries above found failing on `main` pass since.
    Someone else's `tile` no longer comes with Track this too, nor a column's `precision` with a challenge, as on the web.
  - Merged over `main`'s moderators' controls, which took C-325 to C-329 the same day, so these rulings, written as
    C-325 to C-328, are C-330 to C-333. Its queue and its actions ask `BFFClient.token(for:)` for the session, so a
    launch that opens ahead holds them like any other call. Who is a moderator is what the last check said until this
    one answers; a launch then refused, or offline, reads the queue once it is signed in and online (`ModeratorQueueLoader`).
  - The package, over `main` at `8ae8cde5`: 6,406 tests in 531 suites, all passing but the four `TypedNumberTests`
    checks that fail on Linux only. The exporters wrote nothing (145 files).
  - Over the merge with the moderators' controls: 6,481 tests in 537 suites, the same four alone failing. One of the feed's tests
    (`FriendsFeedModelTests.oneOfYoursOverAPageThatDidntCome`) failed now and then, on `main` too by its reading: it pressed
    Show older while the model was asking for that page again by itself. It waits for that now.
  - The next free numbers: C-334 and I-170.
- 2027-01-02 (Linux cloud session, no Xcode), the web's Updates (web plan P42, web D-68, web spec §10.80):
  - The owner asked for a way to announce new features from inside the app. On the web it is a page at `/updates`, kept as
    standard.site's records in the app's own account, and a row in everyone's Notifications. Not carried (I-171, new); 00's
    front matter says what the specs quote that changed. No Swift changed and nothing was compiled.
  - The next free numbers: C-334 and I-172.
- 2027-01-02 (Linux cloud session, no Xcode), the web's trackers that count records naming you (web D-69).
  - The app counts none of them, and must not take one for your own records: New followers and New follows name the same
    collection (C-334; `Connections.isLinked`, `LinkedConnectionTests`). Its days show as the web counted them, its
    settings say it catches up in a browser, and it can be disconnected there.
  - The two ideas that make one are left out of the app's catalogue by the exporter (`presetsHere()`), and the harness's
    `followers` variant out of its sample accounts. `Terms.policyDate` is January 4, 2027.
  - The app target's part, parsed and not compiled: `Screens/Tracker/TrackerPageViewModel.swift` and
    `Screens/TrackerSettings/ConnectionSection.swift`.
  - The package: 6,487 tests in 538 suites, all passing but the four `TypedNumberTests` checks that fail on Linux only. The exporters
    wrote the presets, their fields, the marks and the terms.
  - The next free numbers: C-335 and I-174.
- 2027-01-02 (Linux cloud session, no Xcode), the Bluesky app things open in on the web (web D-72, web plan P46).
  - Not carried (I-175, new): the app still opens bsky.app. The model reads and keeps the account's pick, `bskyApp`, on
    the preferences and the private settings, and nothing acts on it; 00's front matter says what the specs quote that changed.
  - The package: 6,487 tests in 538 suites, all passing but the four `TypedNumberTests` checks that fail on Linux only.
  - No file of the app target changed.
  - The next free numbers: C-335 and I-176.
- 2027-01-02 (Linux cloud session, no Xcode), with the web's D-73: who may start a group on the app's host.
  - The server decides, so this app is held to it with no screen changed. A refused start says the server's own words,
    how many days there are so far among them (`AtGroups.errorWords`, `NoGroupRoom`), and one that couldn't be checked
    says so. New group here shows its form first and the refusal after it; the web shows the days in its place (I-176).
  - `Util/Social/AtGroups/AtGroupWords.swift` is the one file changed, with its test. Before the entries above were
    merged in, the package was 6,482 tests in 537 suites, all passing but the four `TypedNumberTests` checks that fail on
    Linux only. The exporters wrote `fixture-catalogues.json` (`sql/041`).
  - The next free numbers: C-335 and I-177.
- 2027-01-02 (Linux cloud session, no Xcode), the web's yes or nos to do so many times a month (web D-74, web plan P48).
  - Not carried (I-177, new); 00's front matter says what the specs quote that changed. No Swift changed and nothing was
    compiled. The exporters wrote nothing, and the harness's `times` variant is left out of the sample accounts.
  - The next free numbers: C-335 and I-178.
- 2027-01-02 (Linux cloud session, no Xcode), a tracker's emoji and colour from its name (web plan P51, web D-77, web
  spec §10.89):
  - On the web a new tracker takes both from its name as it is typed. Carried here in the core alone, for first run's
    typed ideas, whose fixture is the web's own answer: `TrackerMark` over `Resources/tracker-words.json`, and
    `FirstRun.ideaMark`. A typed idea has a colour now, where it had none, and `SetupStepView` draws it (parsed, not
    compiled). `EmojiSearch.emojiForWords` is gone with the web's. New tracker and the one-press sheet are I-179 (new).
  - The package: 6,490 tests in 538 suites, all passing but the four `TypedNumberTests` checks that fail on Linux only.
  - The next free numbers: C-335 and I-180.
- 2027-01-02 (Linux cloud session, no Xcode), the web's inviting friends (web plan P52, web D-78, web spec §10.90).
  - Not carried (I-180, new) but for one thing: whoever earned what supporters have by bringing friends was told "You support
    the app on the web. You can change it there." `SupportReading.Via.invites` has the web's words for it (C-338, new).
  - `Terms.policyDate` is January 5, 2027. The exporters wrote `limits.json`, `terms.json` and the preview's table catalogue.
  - The core alone changed, and no app file.
  - The next free numbers: C-335 and I-181 (C-338 was taken clear of the open pull requests).
- 2027-01-02 (Linux cloud session, no Xcode), the plus in the tab bar (web D-76, its P50.1 and P50.2; C-335, 11 §2.20).
  - **What it is**: a disc between Trackers and Friends that opens one sheet, your trackers as tiles and then New tracker,
    New challenge, New group and Invite friends. A count goes up by its step and a yes or no is done by the press itself, with
    Undo; anything else opens its own sheet, its clock or its page. Home's Log and Trackers' New are gone from a phone; an
    iPad is as it was. With no trackers, Trackers' empty card has New tracker on a phone too.
  - **The core**, built and tested here: `Util/Trackers/AddSheet.swift`, held to the web's `utils/addSheet.js` by
    `Fixtures/add-sheet.json` (`export-trackerkit-data.mjs`), and `Store/TrackerStore+AddSheet.swift` (`logNow`, and what its
    Undo writes). `OverlayQueue.Kind.add` needs an account, as the rest do.
  - **The app, parsed and not compiled**: `App/PlaceTabs.swift` (`BarItem`), `App/TabPressGuard.swift`, `App/AppRouter.swift`,
    `App/BootPlaces.swift`, `App/Overlays/OverlayCenter.swift` and `OverlayHost.swift`, `App/Preview/PreviewSheet.swift`
    (`-sheet add`), `Screens/Add/AddSheetView.swift` (new), `Screens/Home/HomeHeader.swift`,
    `Screens/Trackers/TrackersHeader.swift` and `TrackersStateViews.swift`; in its tests `AppRouterTests`, `WindowSizeTests`, `OverlayTests`,
    `HomeUITests`, `PhoneSideUITests` and the new `AddSheetUITests`.
  - **To look at first on a Mac**: the disc's size and place in the system's bar. It is a picture, since the system draws a
    tab's symbol at its own size, and nobody has seen it there.
  - The package: 6,502 tests in 540 suites, all passing but the four `TypedNumberTests` checks that fail on Linux only. The
    exporters wrote nothing more on a second run (148 files).
  - The next free numbers: C-336 and I-181.
- 2027-01-02 (Linux cloud session, no Xcode), the publications a tracker of your articles counts (web plan P53, web D-79, web spec §10.91).
  - The count is carried (C-339, new): a condition may have more values than one (`orEquals`), which the core reads, keeps
    and counts by, so the two apps write the same days. A tracker's settings say "Only in · 2 publications"; Track this
    too leaves the pick behind. New: `Util/Connections/Publications.swift`, `PublicationsTests`.
  - Picking them is not (I-182, new).
  - The app target's part, parsed and not compiled: `Screens/TrackerSettings/ConnectionFields.swift`, which says a
    condition's other values under its field.
  - The package, before #283 came in: 6,498 tests in 539 suites, all passing but the four `TypedNumberTests` checks that fail on Linux only. The
    exporters wrote nothing.
  - The next free numbers: C-336 (338 and 339 are taken) and I-181 (182 is).
- 2027-01-02 (Linux cloud session, no Xcode), the web's trackers dragged into your own order (web D-80, web plan P54, web
  spec §10.92):
  - Not carried (I-181, new): nothing is dragged here. An order made on the web for an area or a check-in shows, since both
    were always read; one made for the trackers in neither doesn't yet.
  - The model reads and keeps the new `position` on all six trackers (`TrackerValue.position`, `Kinds.allowedKeys`), and a
    copy leaves it out (`copyTracker`). A new field of a tracker goes into the tests' table too (`Support/Lexicons.swift`):
    without it `LexiconFixtureTests` and `LensRoundTripTests` fail, as they did here at first.
  - The package: 6,510 tests in 541 suites, all passing but the four `TypedNumberTests` checks that fail on Linux only. The
    exporters wrote nothing. No file of the app target changed.
  - The next free numbers: C-336 (338 and 339 are taken) and I-183.
- 2027-01-02 (Linux cloud session, no Xcode), the web's community challenges (web plan P55, web D-81, web spec §10.93).
  - Not carried (I-183, new): a community challenge is an ordinary public one, which the app already opens, joins and ranks.
  - `Terms.policyDate` is January 6, 2027, and the exporter wrote `terms.json`. `ChallengeValue` keeps the new `sharedTarget`
    (a target everyone reaches together, web D-81 §14), with its lens in the tests' table (`Support/Lexicons.swift`).
  - The package: 6,510 tests in 541 suites, all passing but the four `TypedNumberTests` checks that fail on Linux only. No file
    of the app target changed.
  - The next free numbers: C-336 (338 and 339 are taken) and I-186.
- 2027-01-02 (Linux cloud session, no Xcode), the web's Coffee, kept in Arabica (web plan P56, web D-82, web spec §10.94).
  - Not carried (I-184, new). The exporters leave it out (`ios/Tools/export-trackerkit-data.mjs`, `preview-fixtures.mjs`), and were
    run: one more name in `tracker-marks.json`, whose mark comes from a word the list had. No Swift changed or was compiled.
  - The next free numbers: C-336 (338 and 339 are taken) and I-186.
- 2027-01-01 (Linux cloud session, no Xcode), New artists and New albums on the web (web D-45's 11, plan P20.7):
  - The owner asked whether the teal.fm and Rocksky detection could track unique artists or albums, and said to build
    the two suggestions. They are on the web, two more rows under From your other apps.
  - Not carried: `00-conventions.md`'s front matter says what changed on the web (a metric on a catalogue entry, a
    field on a source, `trackedSuggestion` by the way of counting, `sameIdea`), and I-200 is the owner's question
    (default: carried when a session next carries the web's changes).
  - `export-trackerkit-data.mjs` was run and wrote nothing (143 files): the first-run oracle's plays name no artist
    or album, so `Fixtures/first-run.json` and `AppSuggestionsTests` stand. No Swift changed, and nothing of the
    package or the app was compiled or run.
  - I-200 was taken clear of the open pull requests, so the next free numbers are `main`'s.
