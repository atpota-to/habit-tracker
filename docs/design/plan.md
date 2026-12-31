# Concept D: build plan

The plan for replacing the Multitrack UI with Concept D (`docs/design/spec.md`).
It is meant to be picked up by any session, so keep it current.

There are no users yet, so the new UI **replaces the old one outright**
(decision D-7): no switch, no parallel tree. The legacy UI is deleted once the
new shell and sign-in exist (P2.11), and features come back as they're rebuilt.

## Next session: start here

Where the build stands (2026-11-05). Phases 1 to 8 are done. **Phase 8**
(units, metrics on a tracker, private fields, Areas, workouts, routes and
templates; D-24 to D-28, all decided) is built: P8.1 to P8.7, each verified,
then a final review of the whole of it (the session log's 2026-11-05 row).
Its open questions for the owner are spec §10.26 to §10.31 and the Known
gaps below. **Phase 9** (2026-12-16) is P9.1, the sign-in and several
accounts on anisota's pattern (D-29), and P9.2 and P9.3 (2026-12-17), pace
toward a goal: a date to reach it by, checkpoints, counting from a date and
Start again (D-30); what they leave open is spec §10.32 and §10.33.
**Phase 10** (2026-12-17) is P10.1 to P10.3, Books and Films kept in
Bookhive and Popfeed (D-31); what it leaves open is spec §10.34 (TMDB's
terms and posters first). **Phase 11** (2026-12-26) is Delete account on the
web, iOS and the server (D-32): on in the web app since 2026-12-27, tried on
no real account yet. What is left of its deployment, P11.4, is the owner's.
**Phase 12** (2026-12-27) is D-35: new trackers start Public, and a health one
asks who can see it. Built in both apps, the iOS app built and tested on a Mac the
same day; the preferences lexicon has to be published again (P12.3).
**Phase 13** (2026-12-27) is Bluesky's follows and blocks counted here (D-36):
built in both apps, and offered to nobody until `sql/032` and the consumer are
deployed (P13.3).
**Phase 14** (2026-12-28) is emoji and any colour (D-37): a tracker's mark is
its emoji on every screen, picked from all of them and asked for when a
tracker is made, and its colour can be any colour. Built on the web (P14.1 to
P14.3; what it leaves open is spec §10.39) and in the iOS app (P14.4).
**Phase 15** (2026-12-29) is D-38: a tracker's old check-ins follow it off the
profile. Built on the web (P15.1) and in the iOS app (P15.2).
**Phase 16** (2026-12-31) is D-39: the Trackers place opens on the board. Built
on the web (P16.1; what it leaves open is spec §10.40); the iOS app still opens
the list first, and whether it should follow is the owner's (P16.2, iOS spec
00's I-137).
**Phase 17** (2026-12-31) is D-40 and D-41: every account is asked once to
accept the terms, and the server can keep the email address an account's host
gives at sign-in, with the newsletter and email notifications only for those
who turn them on. Built on the server and the web (P17.1, P17.2), on top of
the email branch (#170), and live since that day: `sql/034` is applied, #204
is merged and deployed, and `ENABLE_EMAIL` is on in production
(`docs/SETUP.md`'s status has what was checked). The iOS app has neither yet
(P17.3). Reading the policy's words, one sign-in to look at the host's page,
and connecting Resend are the owner's (P17.4, `docs/EMAIL.md`); a sender for
notices to everyone and onboarding mail aren't built (P17.5).
**Phase 18** is D-43: 10 active trackers and 2 custom boards free, more for
supporters. Decided and built 2026-12-31 on the server, the web and iOS (P18.1
to P18.5; the iOS app's screens not yet compiled). It changes nothing until
Stripe is set up and the numbers are in the backend's environment (P18.7);
group size (P18.6) waits for the owner.
**Phase 20** is D-45: trackers suggested from the other apps an account
already uses (teal.fm, Rocksky, Bookhive, Popfeed, Semble, standard.site), in
first run's first step and in New tracker's From another app. Built 2026-12-31
on the web (P20.1 to P20.3). Not in the iOS app (P20.4), and nothing has been
run against a real account yet (P20.5).
**The app's mark** (2026-12-31, D-42) replaced P7.2's dot everywhere the web
draws it, and `brand/` holds the kit; the artboards still draw the dot (spec
§10.42). The iOS app has the same icon and mark, written on Linux and not yet
built or seen in a simulator (iOS spec 10 §3.6).
**Phase 19** (2026-12-31) is D-44: a pasted link to a profile, a tracker, a
challenge, an entry or a group shows a preview on the page's own address, in
the Board look, and the share links' cards are redrawn to match (P19.1). It
is deployed, and asked from outside it works; the deploy showed two faults
(every face was initials, a bio of handles ran off its tile), mended since
and not yet seen deployed. Left for the owner: a real paste into each
service (P19.2, `docs/OG.md`, "What only a deployment can show").
**Phase 21** (2026-12-31) is levels (D-46, `docs/design/leveling.md`): four faults
mended (P21.1), the new scoring (P21.2), XP for goals, checkpoints and finished
projects (P21.3) and badges in families (P21.4), on the web, in SQL and in
TrackerKit. `sql/035` is applied (2026-12-31), and the web app went out by merging
the same day. Still to do: publish the lexicons, since a tracker gained
`reached` (the owner's, `docs/SETUP.md`), and build the iOS app's screens for it,
which were written on Linux.
Besides Phase 8, what is left is not code
the plan can schedule:

1. **The iOS app's first TestFlight build** (`docs/ios/README.md`, "Yours to
   do, in order"): the owner's. The app has the name, the lexicons' and Apple's
   identities since 2026-12-27 (D-14), and private spaces and Atmosphere Groups
   (D-34) since 2026-12-28.
2. **Deploy steps nothing in the code can do** (the SQL through
   `sql/026_routes.sql` is applied: `docs/SETUP.md` §1): set the VAPID
   keys and `CRON_SECRET` (and Supabase) for reminders (a `*/5` cron
   needs a paid Vercel plan, or an external scheduler: `docs/SETUP.md`); `ENABLE_SPACES` for private spaces and
   `ENABLE_GROUPS` (with `GROUP_HOST_URL` to start groups) for Atmosphere Groups
   (`docs/GROUPS.md`; what is on in production: `docs/SETUP.md`'s status),
   `sql/029` to `031`, then a first real run against a host that serves spaces
   and against a group host, which nothing here has had (the backend's checks
   run its signatures through `@atproto/space`'s verifier, and the harness fakes
   a group host, but neither is a real host);
   deploy the Jetstream consumer so the social surfaces leave their "coming
   online" state; redeploy the backend for the OAuth callback's error
   redirect (`callback.js#withError`). Check on a real deploy that the OG
   card's fonts load (it falls back to the bundled sans if Vercel's edge
   bundle leaves the `@fontsource` files out: `docs/OG.md`).
3. **Owner questions the work raised** (each is recorded where it lives):
   the dark
   manifest splash on a light device (spec §10.6); the store writes `share`
   on every tracker kind and `preferences.autoShareEnabled`, but only the
   time, game and project lexicons declare `share` (without `trigger`) and
   `preferences` declares neither; the 8 modules data-map §7.4 lists with no importer (keep or
   delete) and whether to archive `docs/tracker-framework*.md`; spec §10.20
   (the current-tab pill's fill under 3:1); the desktop toast band's 280px
   floor, which lets a brief toast reach over the main column between 1000
   and about 1240px; a review of the metric tiles, lines and editor, which
   no artboard draws, and the words of a form's duration Unit (min, h, s:
   spec §10.27).

**Known gaps** (none blocks a user; each is noted where it lives):
- P6.18's: the harness can't end a session, fail one page or one
  collection, hold the store's own retry, push another device's edit or hold
  a Bluesky post, so those states were checked by reading the code; after a
  refresh that fails, Home and Friends show the cache without a word; folders
  can't be ordered among themselves and D12's "Start any day" needs a rolling
  window (both need a lexicon field); the neutral boot for a flow address
  relies on this device's session hint.
- P6.19's (spec §10): a failed OAuth lands on the bare origin and loses the
  link (the backend returns errors to `FRONTEND_URL`); the link rides router
  state, so reloading `/sign-in` loses it; a device with a stale session hint
  flashes the app's chrome before a public page.
- The update gate's: a deploy changes about 100 of the 175 precached files
  (every chunk imports the entry chunk by its hashed name) and Workbox fetches
  them one at a time, so on a slow connection the hold runs out and the old
  build is drawn (the update then waits for a calm moment). An unhashed entry
  chunk would stop the cascade, but under `assets/` vite-plugin-pwa gives it
  no revision and updates stop reaching anyone: it needs its own
  `dontCacheBustURLsMatching` or a name outside `assets/`. Not yet checked on
  an installed iPhone.
- P7.3's (spec §10.25): axe's "needs review" items left are false positives
  (the ledger's `th-has-data-cells`, contrast it can't judge on a key hint or
  a ring); a few names contain their visible words without starting with
  them (the people picker's matches, the presets and +1); the tab bar's badge
  name reads "You , 5 new notifications" (not voiced); the check-in summary
  has no scroll padding for its sticky Done (no walk found a covered stop).
- P8.2's (spec §10.27): a metric repeating the head or the row shows only
  in settings; the per-period series each metric works out is drawn nowhere
  yet (the area page draws rows and metric lines, not the series); someone else's figures read all of the
  owner's entries, 100 a page, and past 100 pages say they didn't load.
  Removing a time category a metric reads has no confirm naming the metrics
  that stop counting, as removing a column or a total has (the category has
  Undo, and once saved the metric's row in settings says its category is
  gone).
- P8.3's (spec §10.28): the column controls, the repeated not-encrypted
  sentence, the exact words, columns following their tracker to Public, Track
  this too dropping a column's visibility and an off-your-profile column in a
  public challenge wait on the owner. Older, seen while verifying it: a form
  with no text column reads "Row 1" on a check-in's card and in its summary
  (`checkinFlow.js#sessionRows`); the Totals note under How you log it lists
  column keys, not names; a form's "Last session" repeats History's first
  row; axe notes heading-order (a column's h3 under the page's h1) on How
  you log it. Kept on purpose (never lose a private value): a row deleted on
  a device that doesn't hold its private part (spaces off there, or the
  parts not read yet) leaves the part in the personal space, private and
  read by nothing (no sweep deletes it); deleting the tracker removes it
  where the parts are read.
- P8.4's (spec §10.29): no artboard draws the area page, New area or a
  tracker's Areas choice, so they and their words wait on an owner review,
  as do a template's matching rule (the same kind and the same name, never
  a tracker in a space) and whether someone else's area becomes a page
  (D-27). Four more questions the build raised: the part's record key
  (`any`, as `entryPart`'s, though a folder's rkey is always a TID); the
  sentences the core added to the folder lexicon's description (its schema
  is unchanged); whether an area's heading on Trackers needs a mark at rest
  (its words are the link, underlined only on hover); and the group
  descriptor folders' XP (each still scores `XP.folder` on this device, now
  as its own "Groups you named" line, though the levels view never sees a
  space record and space activity otherwise earns none). Left as built: a
  reorder made where the part can't be read is lost where it can be
  (`docs/SPACES.md` "Areas"), and first run on a replay puts its picks in
  the area that already has the template's name. Delete area where the
  part isn't read yet keeps the part, and another device's whole load
  meanwhile may sweep it (its folder gone): the area's Undo then brings it
  back with its public members, and its private members would need adding
  again.
- Phase 8's final review (private parts across rows, routes and areas;
  `docs/SPACES.md` "Writes"): three things can still lose a private value,
  each named there: a second tab on the same outbox whose pass took an op
  this page queued, an outbox the browser evicts, and a part's own write
  refused for good (said by the dropped-write toast). Accepted costs: a
  stale or orphaned part (a row deleted where its part isn't held keeps the
  part, private and read by nothing), a part merged column by column after
  a write whose answer never came, no hard cap on a part op's versions, and
  a refused removal or add of an area's private member that sticks.

**How the build was run.** Each item was one group with file ownership: a
builder (or a few, each owning its files), then reviewers by lens (looks and
accessibility; behaviour and data; an adversarial pass for writes, hangs and
leaks; a signed-in regression diff against the previous main), a fixer, and
a verifier, with a second round when the verifier found leftovers. Every
screen is checked by shooting it with the harness in both sizes and themes
and reading the PNGs against its artboard; `--axe`, `--aria` and
`--focus-walk` (P7.3) check what a screen reader and a keyboard get. Commit
and push after each area: container restarts lose uncommitted work.

## How to use this plan

1. Read `spec.md`, then `decisions.md`, then this file.
2. Take the first unchecked item whose **Needs** are met. If it needs an open
   decision, ask the owner instead of guessing.
3. One PR per item, or a few small related items. Keep each PR shippable: the
   app builds and runs after every merge, even if parts of it are missing.
4. In the same PR: tick the box, add the PR number after the item (`(#160)`),
   and add a line to the session log at the bottom. If you changed the design,
   update `spec.md`; if you settled a question, update `decisions.md`.
5. If an item turns out bigger than it looks, split it here before starting.

**Done means** (for any item with UI):
- Shot with the preview harness (`scripts/preview/shoot.mjs`) at phone and
  desktop sizes, in light and dark, and compared with the artboard render
  (`docs/design/artboards/png/`, or `node scripts/design/shoot-artboards.mjs`).
  Note any deliberate difference in `spec.md`.
- No horizontal scroll at 390px wide.
- Works with the keyboard alone: visible focus, sensible order, Esc closes.
- Text alternatives on visual-only marks; correct roles and `aria-current`.
- Works offline for anything the store already handles offline (the store and
  outbox carry over, so this is mostly about not adding network-only paths).

**Rules for the new code**
- Never import from `src/components/mt/`, legacy screens or `src/styles/main/`
  (they're going away). If a legacy file holds logic worth keeping, move it to
  `src/utils/` or `src/hooks/` first (P2.11 lists the known cases).
- Primitives in `src/ui/` are presentational: no imports from `src/state/` or
  `src/services/`.
- Screens call the existing store (`state/trackerStore.js`) and services. They
  don't change data behaviour unless an item says so.
- Both paths stay complete: anything the check-in does can also be done from
  Trackers (spec §1, principle 9).

---

## Phase 0 · Foundation docs

- [x] **P0.1** (#155) Artboards in `docs/design/artboards/` with PNG renders and
  `scripts/design/shoot-artboards.mjs`.
- [x] **P0.2** `spec.md`, `plan.md`, `decisions.md`.
- [x] **P0.3** CLAUDE.md points at the new spec; Multitrack marked legacy.
- [x] **P0.4** Owner answers the blocking decisions. All decided except D-8
  (doesn't block until P6.10) and D-14 (deferred then; Ethogram since
  2026-12-27).

## Phase 1 · Check-in data (D-1, D-2, D-11 decided)

- [x] **P1.1** Lexicons (additive): an optional `prompt` on the tracker
  lexicons; `app.ethogram.checkins` (singleton, rkey `self`: each
  check-in's id, name, ordered trackers and schedule shape, never clock times);
  `app.ethogram.checkin` (one record per check-in occurrence, rkey
  `<checkinId>-<YYYY-MM-DD>-<n>`). Shapes in `decisions.md` D-1, D-2, D-11.
  Run `npm run lint:lexicons`; add the NSIDs to `TRACKER_COLLECTIONS`.
- [x] **P1.2** `utils/checkin.js` (pure), with `scripts/check-checkin.mjs`
  asserting it (like `check-timeline.mjs`):
  - occurrences for a day or week from a schedule (`anytime`, `times`,
    `random`, `count`) plus this device's times and windows;
  - random times drawn deterministically (seeded by check-in id and date) so a
    reload doesn't reshuffle them;
  - what's due, waiting or done now; the queue for an occurrence (what's still
    to ask, in order); Later;
  - the catch-up window (a `times` check-in not finished last night stays open
    until noon);
  - the streak per schedule period: daily check-ins allow one missed day a
    week; `count` check-ins count periods that met the count.
- [x] **P1.3** Store: load and save the check-ins record; this device's times,
  windows and reminder choices in local storage (keyed by DID); occurrence
  records, answers and skips through the outbox. Later stays on the device.
- [x] **P1.4** `preferences.defaultVisibility` (D-6), stamped onto new trackers.
- [x] **P1.5** Preview fixture (`scripts/preview/fixture.mjs`): morning and
  evening `times` check-ins, a `random` mood check-in, and a week of occurrence
  records matching the artboards' sample week (Alex Rivera, Run 14.1 of 20 km,
  and so on).
- [x] **P1.6** Consumer: make sure both new collections are ignored (they're
  personal, like `preferences`); no SQL.
- [x] **P1.7** Fix the space leaks the mapping found (`data-map.md`, store
  risks): project milestone edits on a space project are written to the
  public repo; the running-timer singleton stores a space tracker's URI in
  public; likes and comments on space entries land in public with the space
  URI. Each write must follow its subject into the space, or be refused.
- [x] **P1.8** Auth and sync robustness the new shell relies on
  (`data-map.md` §5.2): an offline cold launch with a saved session stays
  signed in and paints the snapshot; session expiry prompts sign-in instead of
  dropping the outbox; sign-out resets the stores; the onboarding gate waits
  for a successful online load; resync when the app comes back to the
  foreground.

## Phase 2 · Foundation UI and the swap (D-7, D-12 decided)

- [x] **P2.1** Tokens (`src/ui/tokens.css`) from spec §3 in light and dark
  (§3.3a), including the field-outline fix (§10.1); a script that checks every
  text pair for AA in both themes and that no hex appears outside the tokens
  file; the theme setting (System, Light, Dark) applied before first paint.
- [x] **P2.2** Fonts: self-host Gabarito and Rethink Sans (confirm their
  licences; both are on Google Fonts) so the offline PWA keeps its type; teach
  `scripts/preview/fetch-fonts.mjs` to cache them.
- [x] **P2.3** CSS approach. Proposal: CSS Modules next to each component
  (Vite supports them without a dependency) plus the global tokens file.
  Record the choice in `spec.md`.
- [x] **P2.4** Primitives, part 1: `Button`, `IconButton`, `Pick`, `Segmented`,
  `ChoiceCard`, `Checkbox`, `Swatches`, `ChipToggle`, `Field`, `Avatar`, `Kbd`.
- [x] **P2.5** Primitives, part 2: `ListRow`, `TrackerRow`, `Tile` (all seven
  drawings), `Ledger`, `Standings`, `LevelCard`, `Progress`, `UndoStrip`.
- [x] **P2.6** Overlays: `Sheet` (phone) and `Dialog` (desktop) with focus
  handling, `inert` background and Esc; `Toast`.
- [x] **P2.7** A dev-only gallery route that renders every primitive and state,
  so primitives can be shot and reviewed before screens use them.
- [x] **P2.8** The shell: `TabBar` under 1000px, `Sidebar` above, `FocusBar`
  for flows, a slot for the sync status, and the keyboard-shortcut layer with
  its on/off setting.
- [x] **P2.9** Routes (spec §6): keep every public permalink, redirect `/feed`
  and `/challenges`, and replace the `open*` helpers in `state/uiStore.js`.
  Tabs not built yet show a plain placeholder.
- [x] **P2.10** A minimal sign-in (handle field, Sign in, Create an account
  through the existing `login()`), so the app stays usable after the swap. The
  full landing page is P6.1.
- [x] **P2.11** The swap. Make the new shell the app's root and delete the
  legacy UI in the same PR. First move out anything still needed:
  - pure logic inside legacy components (field building in
    `CreateTrackerSheet.jsx`, goal parameter checks in `GoalParamsForm.jsx`,
    connection form state, the image upload flow, the Bluesky handle
    typeahead);
  - view-model utils worth keeping (read `homeView`, `soloView`, `profileView`,
    `leaguesView`, `createView`, `trackSettingsView` before deleting them).

  Then delete `src/components/mt/` and the legacy screens, `src/styles/main/`,
  `scripts/build-main-css.js` (and the npm scripts that call it),
  `public/theme.css`, the two stylesheet links and the pre-paint theme script
  in `index.html`, `chromeStore`, `useChrome`, `PageFrame`, `sheetRoutes`,
  `timelineStore`, and the timeline engine with `scripts/check-timeline.mjs`
  unless something reuses them. Update the preview harness targets so it still
  shoots the app.

## Phase 3 · The daily loop

- [x] **P3.1** Home on phone (D1) and desktop (DD1, with the week ledger and
  the friends and challenge rails).
- [x] **P3.2** Home's other states (not drawn; spec §6): no check-in due, a
  random or count check-in ("2 of 3 today", "One is waiting"), and no
  check-ins at all (today's trackers, each logged in one tap).
- [x] **P3.3** The next-morning state (D1b).
- [x] **P3.4** The check-in flow: progress, Back, Later, the real no, Leave
  (keeps answers), the undo strip, the next card peeking, and the keyboard
  model (DD2).
- [x] **P3.5** Cards: rating (D2), amount with quick picks and the
  goal-reaching pick (D2b), workout repeat (D2c).
- [x] **P3.6** Cards not drawn: yes/no, count, note, clock (spec §10.3). Add
  an artboard first if the result needs review.
- [x] **P3.7** The summary (D3): change any answer, what's public, streak.
- [x] **P3.8** Logging outside a check-in (D4b), including a past day.
- [x] **P3.9** Check-in setup (not drawn): list your check-ins; create and
  edit one (name, trackers and their order, schedule kind and count, this
  device's times or window, reminders on or off); delete. Reached from You and
  from a tracker's page ("Asked in").

## Phase 4 · Trackers, the direct path (D-4, D-13 decided)

- [x] **P4.1** List (D4): grouped by check-in or folder, one-tap actions, "Not
  in a check-in", search, archived trackers reachable.
- [x] **P4.2** Board (D5, DD3) with the inspector on desktop; custom
  dashboards as extra boards (D-4).
- [x] **P4.3** A tracker's page (D6) at the existing permalink, as the place
  for full control: log any day with an exact value, history, edit and delete
  past entries, goal progress, which check-ins ask for it.
- [x] **P4.4** New tracker: the four steps (D7–D10, DD4) with live previews,
  plus "Set everything on one page" for people who'd rather skip the steps.
  Cover every substrate the store supports (number, time, list, dataset, game,
  project).
- [x] **P4.5** Tracker settings (not drawn): rows for everything settable at
  create, goal edit, the locked fields with their reason, archive, export,
  delete (with the entry count). The one-page create (P4.4) reuses these rows.

## Phase 5 · Friends and You (D-3, D-9, D-10 decided)

- [x] **P5.1** Friends feed (D11, DD5): Following, All, Discover; likes;
  replies inline on desktop; paging.
- [x] **P5.2** Someone's profile (D15) with Track this too (`copyTracker`),
  follow, followers and following.
- [x] **P5.3** Groups and challenges (D12) and a challenge (D13) with
  standings.
- [x] **P5.4** Joining (D14): your tracker when compatible, else a copy;
  leaving; inviting from Bluesky.
- [x] **P5.5** You (D16): profile edit, level and badges, and settings rows
  (check-ins, pause, default visibility, who can like and reply, streak on
  profile, keyboard shortcuts, blocked accounts, your data).

## Phase 6 · Surfaces not drawn yet

Each one: draw it first (add artboards to `docs/design/artboards/`) or build it
straight from the primitives if it's just rows. Note which in the PR.

- [x] **P6.1** Logged-out landing page and create account (replacing P2.10's
  minimal sign-in).
- [x] **P6.2** First run (D0a, D0b) wired to the onboarding presets, plus the
  profile step. D0b's Mornings and Evenings become `times` check-ins.
- [x] **P6.3** Reminders: web push from the backend, so scheduled and random
  check-ins reach you when the app is closed. Until this lands, a due check-in
  only shows when you open the app (random check-ins suffer most).
- [x] **P6.4** Time tracking: the running clock anywhere in the app,
  categories, the cross-device timer, and reconciling double stops.
- [x] **P6.5** Projects and milestones, including linked milestones.
- [x] **P6.6** Games and scorecards.
- [x] **P6.7** Lists and journals: the composer with images.
- [x] **P6.8** Charts inside boards and dashboards (D-4). Sharing a board or
  a chart to Bluesky waits for the composer (P6.14).
- [x] **P6.9** Auto-tracking: connecting a collection, filters, preview,
  backfill.
- [x] **P6.10** Private spaces and groups: destination choice, members, the
  space leaderboard, the not-encrypted sentence (needs D-8).
- [x] **P6.11** Notifications.
- [x] **P6.12** Moderation: report, block, who can like and reply.
- [x] **P6.13** Achievements, badges and the level-up toast.
- [x] **P6.14** Sharing to Bluesky: the composer, auto-share settings, invites.
  Includes D3's "Share to Bluesky" beside Done on the check-in summary
  (left out of P3.7 until the composer exists).
- [x] **P6.15** Supporters and referrals.
- [x] **P6.16** Leaderboard.
- [x] **P6.17** Export and "Download my data".
- [x] **P6.18** (#158) Empty, loading, error, offline and syncing states everywhere.
- [x] **P6.19** (#159) Read-only public pages for signed-out visitors (D-22): a
  profile, a tracker, a challenge and an activity page render without a
  session from the public AppView and PDS, with one bar offering Sign in or
  Create an account and nothing that writes; the gate gains a signed-out
  branch for those routes, and signing in from the bar lands back on the page.
  Needs: P6.18.

## Phase 7 · Cleanup

- [x] **P7.1** (#159) Delete or archive `docs/multitrack.md`, `docs/multitrack/`,
  `docs/grain*` and `docs/observatory.md`; rewrite CLAUDE.md's design and
  status sections for the new UI.
- [x] **P7.2** (#159) PWA manifest colours and icons, the theme colour in
  `vite.config.js`, and the OG card (`api/og.js`) in the new look. The
  splash is the check-in ink (`#17161D`, a manifest takes one value), so a
  dark device no longer flashes white; the in-page `theme-color` meta follows
  the theme and the check-in's dark page (`app/theme.js#setChromeColor`).
- [x] **P7.3** (#159) A full accessibility pass (keyboard, screen reader spot checks,
  contrast) and a full set of phone and desktop shots.
- [x] **P7.4** (#160) Owner feedback from the installed app: the tab bar floated
  above the bottom edge on launch until the first scroll (iOS 26's
  short viewport, WebKit 301108; `ui/base.css`), and motion between pages,
  sheets and a flow's steps (spec §3.5: `app/pageTransition.js`,
  `app/viewTransitions.js`, the sheet's rise and scrim handoff).
- [x] **P7.5** (#162) Owner feedback: a more minimal landing that shows more than
  it says. Five directions were drawn (try a card, one week, a story, a
  board, a day as a sentence) and the owner picked the board: the headline
  as the board's first tile, the sample week's tiles and the challenge
  around it, and How your data works the one section of words left
  (spec §10, "Landing").
- [x] **P7.6** (claude/charming-archimedes-3huvtm) Owner feedback: the
  landing's board takes presses. Six of its sample tiles log when pressed and
  their figures add up, each press coming back to where it began, and
  Reading's clock is running when the page opens (`utils/landingPlay.js`,
  `hooks/useLandingPlay.js`; spec §6, "Landing"). Nothing is saved. Web only:
  whether the iOS landing takes them too is the owner's (iOS spec 00, I-136).
- [x] **P7.7** (claude/inspiring-turing-xs4dda) Owner feedback: the words
  under the landing's board quieter, and more of what the app does shown. A
  second line under the headline ("You own the data. Other apps can use it
  too.", the owner's pick), a
  new section, What else it does (trackers that log themselves from another
  app, challenges, groups, then four shorter items; `utils/landingFeatures.js`,
  `screens/landing/Features.jsx`), and How your data works and Coming soon to
  iPhone and iPad each a heading beside one panel of rows, where each was
  three cards (`screens/landing/WordRows.jsx`; spec §6, "Landing"). Web only:
  whether the iOS landing takes any of it is the owner's (iOS spec 00, I-139).

## Phase 8 · Units, metrics, Areas and workouts (D-24 to D-28)

From the owner's question (2026-11-02) about templates for runs and rides with
a map. Each item writes its record changes into the lexicons first (additive
only), then `spec.md`'s screens and words, then builds;
`docs/tracker-framework-build-spec.md` follows any change to the tracker model.

- [x] **P8.1** (#163) Units (D-24, D-25). `utils/units.js`: the dimensions, base
  units, conversion, parsing, formatting and the default system from the
  device's region, asserted by a new `scripts/check-units.mjs`. Lexicons:
  `preferences.units`; `dimension` and `unitOverride` on number trackers and
  on the dataset's `#field`. A Units row in settings. Every printed figure
  through the units module (the log sheet and `ui/AmountInput`, history, tiles
  and charts, feed cards, profiles, challenges and standings, check-in cards,
  share text, the OG card, exports) and every typed one converted on the way
  in. Challenge matching by dimension (`utils/challenge.js#compatibleTrackers`),
  the consumer promoting `dimension`, dimensions on the presets that measure
  something, and a unit for the MCP `log` tool and the Agent access
  instructions. Needs: nothing.
- [x] **P8.2** (#163) Metrics on a tracker (D-26): `metrics[]` (at most 8,
  the `#metric` def on the number, time and dataset lexicons), derived by
  `utils/trackerMetrics.js` and asserted by `scripts/check-metrics.mjs`; the
  Metrics section and its editor in a tracker's settings, the tiles on its
  page, the lines under its row in Trackers, a target per metric. Forms,
  number and time were built together. Needs: D-26.
- [x] **P8.3** (#163) Private fields (D-26): a visibility per field in settings and
  New tracker, the private part in the personal space (the lexicon, the
  space's declaration, the outbox, the owner's joins, delete), and the words
  beside a private field. Needs: D-26, P8.2.
- [x] **P8.4** (#163) Areas (D-27): a folder's page at its permalink, the members'
  figures and metrics, editing members there, the word Area wherever the UI
  said folder, area templates from the personas, first run making an area,
  and the private part for members in a space. Needs: P8.2.
- [x] **P8.5** (#163) Workouts (D-28): the form kind's `entryMode: "workout"` and
  `sport`, the workout fields with their dimensions, the workout's log body,
  check-in card and page (this week's distance, pace or speed, the longest,
  from P8.2's metrics), and New tracker's Workout choice. No new collection or
  SQL. Needs: P8.1, P8.2.
- [x] **P8.6** (#163) Routes (D-28): routes off until turned on in a workout's
  settings, then Public (the start and end trimmed before writing) or A
  private space (P8.3); the simplified line in the entry; the route drawn as
  an SVG line on cards, tiles, a workout's page and the OG card, no basemap;
  GPX and FIT import keyed by the source's id; `docs/design/companion-app.md`
  for the native app planned later. Needs: P8.3, P8.5.
- [x] **P8.7** (#163) Templates: Running, Cycling, Swimming, Walking, Hiking
  and Rowing workouts (`workout-run` to `workout-row`; Rowing's words are
  spec §10.30), and Running and Cycling areas. Needs: P8.4, P8.5.

Not scheduled: the native companion app itself (D-28, decision 4); its design: `docs/design/companion-app.md`.

## Phase 9 · Signing in, accounts and pace (D-29, D-30)

- [x] **P9.1** Sign in as anisota does (D-29): the handle looked up before
  the trip ("Is this you?", "Continue at bsky.social"; `utils/signInIdentity.js`,
  `services/identityService.js`), Welcome back with the accounts this device
  has signed in with, and the Accounts sheet (switch, Add an account, sign out
  of or forget another; `screens/accounts/`) over the BFF client's several
  accounts (`oauth-client-backend.js`, `utils/accounts.js`, `useAuth`).
  Spec §6 "Sign in and accounts", §10.32. Needs: nothing server side.
- [x] **P9.2** Pace toward a goal (D-30): By when and Checkpoints in a reach
  goal's settings (New tracker too), the pace model
  (`utils/goalPace.js`, asserted by `scripts/check-goal-pace.mjs`), a
  number tracker's head (the bar's mark and the pace note), the Pace and
  Checkpoints sections on a tracker's page, the Goal row's date, and the
  challenge's pace on its page and Home's card. Lexicons: `startDate` and
  `checkpoints` (`#checkpoint`) on the shared `#goal`. Spec §6 "Pace
  toward a goal", §10.33. Needs: nothing server side.
- [x] **P9.3** Pace toward a goal, the follow-up (D-30 §8 to §13): a total
  or a count counting from a date (`goal.countFrom`, read by the goal
  engine), Start again (with Undo), checkpoints dated without By when and
  added from the page as they come, a toast when one is reached, the pace
  in a few words on Trackers' rows, the board's tiles, Home's rows and the
  check-in, and the goal form keeping a reach's cadence. Lexicons:
  `countFrom` on the shared `#goal`. Spec §6 "Pace toward a goal", §7
  "Pace words", §10.33. Needs: nothing server side.

## Phase 10 · Books and films (D-31)

- [x] **P10.1** The ground: `utils/library.js` (which trackers are Books or
  Films, the shelf and the diary, stars, the sheets' drafts and what stops a
  save, every record they write, the plan of a film's writes; pure,
  `check-library`), `services/catalogService.js` (Bookhive's search,
  Wikidata's films), `services/libraryService.js` (read whole, write in
  order with `swapRecord`, roll back), `state/libraryStore.js` (the records
  read, shared, the count synced from them), the Bookhive and Popfeed
  integrations in `backend/lib/scopes.js`, a bare `YYYY-MM-DD` read as the
  day it names (`connection.js#recordLocalDate`), and the two kinds in New
  tracker (`trackerForm.js#KINDS`, `pickLibrary`, `logsItself`).
- [x] **P10.2** Books: the shelf on the page (`screens/library/LibraryParts.jsx`),
  the book sheet (`BookSheet.jsx`: Bookhive's search, the shelf, dates,
  progress, stars, review, owned), the settings section in From another
  app's place (`LibrarySection.jsx`), `ui/StarRating`.
- [x] **P10.3** Films: the diary and watchlist on the page, the film sheet
  (`FilmSheet.jsx`: Wikidata's search, watched or want to watch, the day,
  stars, review, spoilers, a rewatch, off the watchlist), and the row, the
  tile and the one tap for both (`library.js#libraryRowWords`,
  `libraryTile`, `oneTap.js`'s `library`). Spec §6 "Books and films",
  §10.34. Needs: nothing server side (the step-up registers the NSIDs).

## Phase 11 · Delete account (D-32)

The contract is `docs/design/account-deletion.md`.

- [x] **P11.1** The server and the consumer: `sql/028_account_deletion.sql`,
  `POST /account/delete`, a session that remembers its data was deleted
  (`DATA_DELETED`), Stripe cancelled, an App Store purchase that belongs to
  nobody claimed by Restore alone, one account's events in order in the
  consumer, and what it does when an account leaves the network.
- [x] **P11.2** The web: the page, the held app and Done
  (`utils/accountDeletion.js`, `state/deletionStore.js`,
  `services/accountDeletionService.js`, `screens/settings/DeleteAccount.jsx`,
  `DeletingAccount.jsx`), Forget taking an account off the device whole, the
  policy's words. `check-account-deletion`.
- [x] **P11.3** iOS: the same (`docs/ios/port/00` §7 and `13`).
- [ ] **P11.4** Deploy it, in this order (contract §17; the owner's commands
  are in `docs/ios/README.md` "Yours to do, in order"): the five questions to
  the live database, then `sql/028`; the backend; the consumer; the web with
  the policy's lines and `POLICY_DATE` on that day; the iOS build with the notes
  for App Review. Each works with those before it and does no harm without the
  ones after. What nobody has seen yet is the contract's §21.

## Phase 13 · Bluesky follows and blocks (D-36)

- [x] **P13.1** The server: `sql/032_bluesky_graph.sql` (who counts what, the
  index of their Bluesky records, the views over both sources,
  `trackerapp_accounts_here`, the settling and its notifications), and the
  consumer's preferences entry and `graph.js` (a reading of each list, then a
  subscription for those accounts alone).
- [x] **P13.2** The web: `utils/bskyGraph.js` and the store's `graph`, first
  run's profile step, Settings' row and sheet, every reader of who you follow
  and block, the feeds' long lists in several reads. `check-bsky-graph`.
  Spec §10.38.
- [ ] **P13.3** Deploy it: `sql/032`, then the consumer (`docs/SETUP.md` §6).
  The web can go before or after: it offers nothing until both are there.
- [x] **P13.4** iOS: the same, over the same setting
  (`docs/ios/port/27-bluesky-graph.md`). Written in a cloud session, then built
  with Xcode and tested on an iPhone and an iPad simulator on 2026-12-28.

---

## Phase 12 · New trackers start Public (D-35)

- [x] **P12.1** The web: `utils/healthData.js` (what counts as health, what a
  new tracker starts as, what a copy asks), the store's default and its copies,
  New tracker, first run, New area, Track this too and Duplicate
  (`screens/shared/WhoCanSeeSheet.jsx`), a workout's heart rate column, the
  setting's words, the landing, the sign-in and the policy. `check-health-data`.
  Spec §6 "Health trackers ask", §10.37.
- [x] **P12.2** iOS: the same (`Util/Health/HealthData.swift`,
  `WhoCanSeeAsk.swift`, `Screens/Shared/WhoCanSeeSheet.swift`; 00's C-282).
  Built and tested on a Mac on 2026-12-27 (`docs/ios/README.md`, the session log).
- [ ] **P12.3** Left for the owner: publish the preferences lexicon again
  (`scripts/publish-lexicons.mjs`: only its `default` and description changed);
  read the policy's two sentences (`constants/legal.js`); and have someone
  qualified look at a Public default against data protection law (D-35).

## Phase 14 · Emoji and any colour (D-37)

No artboard: built from a mock-up the owner approved (spec §3.3 "A colour of
your own", §6 "One emoji and colour per tracker" and "Emoji and colour",
§10.39).

- [x] **P14.1** Any colour. `utils/customColor.js` works a hex out to the
  fifteen `--l-*` roles in both themes, to the labels' contrast rules;
  `utils/labelStyles.js` writes them once per colour, so `data-label` carries
  the hex and no component changes. `check-tokens.mjs` sweeps 7,102 colours
  through every pair it asserts for a label. `ui/ColorField`, `Swatches`'
  Any colour, the colour sheet (`screens/shared/ColourSheet.jsx`), the share
  card's route in a custom colour.
- [x] **P14.2** The emoji is the mark. `utils/trackerGlyph.js#emojiFor` and
  `screens/shared/TrackerGlyph.jsx` draw a tracker's emoji everywhere a line
  glyph was (rows, tiles, the check-in card, heads, Home, Friends, charts'
  sheets, challenges); a tracker without one wears a stand-in. `ui/Emoji`.
- [x] **P14.3** Picking one. The emoji sheet (`screens/shared/EmojiSheet.jsx`:
  every emoji, searched; nine groups; suggestions from the name) in New
  tracker's Details and a tracker's settings; an emoji asked for at create
  (`trackerForm.js#createBlocker`), seeded for a workout, Books and Films,
  written by first run for every idea. `--variant colours` in the harness.
- [x] **P14.4** iOS. Written on 2026-12-28 in a cloud session, then built with
  Xcode the same day and tested on an iPhone and an iPad simulator, with what
  that found mended (`docs/ios/README.md`, the session log). It draws the emoji
  and a hex's own colour everywhere, asks for an emoji in New tracker, and has
  both pickers; the colour sheet is the system's picker (iOS spec 00, C-287 and
  I-135).

## Phase 15 · Old check-ins follow their tracker (D-38)

- [x] **P15.1** The web. The feeds and profiles read `trackerapp_feed_entries`
  (`sql/033`) in place of the entry table; `utils/feedItem.js#entryOnProfile`
  says the same of your own; a check-in's More offers who can see it only while
  its tracker is public; the note in a tracker's settings.
- [x] **P15.2** iOS. TrackerKit's `FeedService.entries` names the view;
  `FeedItem.entryOnProfile` is the web's rule, which your own items,
  `FriendCard.ownEntry` and `ActivityPage` ask; the card's menu leaves the choice
  out (`FriendCard.choosable`); `WhoWords.loggedBefore` takes the web's note;
  `PreviewAppView` answers the view, and the exporters ran again.

## Phase 16 · Trackers opens on the board (D-39)

- [x] **P16.1** The web. `app/nav.js#TRACKERS_PATH` is `BOARD_PATH`
  (`/trackers/board`), so the tab bar, the sidebar (`ui/shell/navIcons.jsx`,
  held to it by `check-shell`) and every plain way to Trackers open the board.
  The list keeps `/trackers` as `LIST_PATH`, where the switch, the links to
  archived trackers and `AREAS_PATH` go. Both views are the place's own page to
  a page transition and to the boot screen's shapes.
- [ ] **P16.2** iOS. Not built, and not the plan's to schedule until the owner
  says (iOS spec 00, I-137): the app opens Trackers on the list the first time
  and on the view the scene last showed after that
  (`TrackersViewState`), and a change to it wants a Mac to build and run it on.

## Phase 17 · The terms step and the account's email (D-40, D-41)

`docs/EMAIL.md` has how both work and what is unverified.

- [x] **P17.1** The server, on top of the email branch (#170: the address
  table in `sql/027_account_email.sql` and `028_email_sending.sql`,
  `lib/account-email.js`, `/account/email`, sending through Resend).
  `sql/034_terms_and_email.sql`: the private `trackerapp_terms_acceptances`,
  the `withheld` mark on `trackerapp_account_emails` with its trigger, and
  `trackerapp_account_dids` and `trackerapp_forget_private` again, so Delete
  account and an account that is gone take both tables.
  `backend/lib/account-terms.js` and `api/account/terms.js`
  (`/account/terms`, with the newsletter's tick); the `account:email` scope
  behind `ENABLE_EMAIL` (`lib/scopes.js`, `lib/config.js`, the fallback
  ladders in `api/oauth/login.js` and `step-up.js`); the callback reads the
  address, for four seconds at most, before it hands the session over;
  `/oauth/session` says `terms` and `email: { held }`, never the address.
  `check-account-terms`, and 034 run for real in `check-account-sql`.
- [x] **P17.2** The web. The gate's `terms` phase (`app/gate.js`,
  `AppRoot.jsx`), `screens/terms/AcceptTerms.jsx`, the legal pages open under
  it and lead back; Settings' Email newsletter and Email notifications rows
  (`hooks/useEmailChoices.js`, Settings only, asking `mayWrite`); the step's
  words in `utils/terms.js`, the sheets' in `utils/youSettings.js`; the
  client's `acceptTerms`; the policy's and the terms' lines, `TERMS_VERSION`
  and `POLICY_DATE`. `check-terms`; the harness's `--terms` and `--email`.
- [ ] **P17.3** iOS. The step before first run (the gate's phase in
  `GatePhase.swift`), the two email rows and their sheets, the words through
  an exporter, and Email Address in `PrivacyInfo.xcprivacy` and the App Store
  answers (`docs/ios/app-review.md`). Needs a Mac. Until then an account that
  signs in on iOS first meets the step on the web.
- [ ] **P17.4** The owner's. Read the policy's lines (ideally with someone
  qualified); sign in once and look at the host's page and at Settings (the
  switch is on since 2026-12-31, and no sign-in has been finished with it).
  To send anything: verify `updates.ethogram.app` in Resend, then
  `RESEND_API_KEY` and `EMAIL_FROM` (`docs/SETUP.md` §9a).
- [ ] **P17.5** Not built: a sender for notices to every kept address (a
  change to the terms), an onboarding sequence for people who ticked the
  newsletter, and bounces and complaints fed back from Resend
  (`docs/EMAIL.md`, "What sending still lacks").

## Phase 18 · Free limits, lifted by supporting (D-43)

Everything stays off until P18.7 (`limits: null` limits nothing), so
each item can merge on its own.

- [x] **P18.1** The rule and where it comes from. `utils/limits.js`, pure: which
  trackers count, which stay usable (the oldest first), the same for boards,
  the 30 days after support ends, and the words. The numbers come from
  `/api/stripe/status` as `limits: { trackers, boards } | null`, set by the
  backend's environment, with when support ended. The last answer is kept on
  the device by DID (a new key in `utils/accountDeletion.js#DEVICE_KEYS`).
  `check-limits` asserts it, unknown and offline included.
- [x] **P18.2** Trackers. The store refuses a new or unarchived tracker past the
  cap (`createTracker`, `toggleArchive`), and every write of an entry to one
  that is read only, a connection's sync and an import with them; joining a
  challenge is let through. Each screen that treats an archived tracker as read
  only does the same for these, through one predicate in place of its own
  `archivedAt` test. New tracker, Duplicate, Track this too, New area's
  templates and first run say how many are left before anything is filled in.
- [x] **P18.3** Boards. New board past the cap, and editing or arranging one
  that is read only.
- [x] **P18.4** Words. The Support sheet ("Nothing you track depends on it." was
  no longer true), the Terms ("Supporters get a public badge."), the privacy
  policy if the status keeps anything new, with `POLICY_DATE`,
  `docs/SUPPORTERS.md`, and spec §6.
- [x] **P18.5** iOS. The rule ported to TrackerKit against fixtures from
  `utils/limits.js`, the store's refusals, the screens, the Support sheet, and
  the review notes (`docs/ios/app-review.md`): more than a badge is a better
  answer to guideline 3.1.2(a), "ongoing value". Shortcuts, widgets and Health
  sync log too, so they ask the same rule (iOS spec 00, C-304). Written with no
  Mac: TrackerKit is built and tested on Linux, the app's own files are only
  parsed, so building the app and seeing its screens is still to do.
- [ ] **P18.6** Group size, on groups at our own host. Waits for the owner (D-43,
  "Open"). An outsider asking to join may not be able to read `memberCount`, so
  the backend needs a way to count that doesn't depend on who is asking.
- [ ] **P18.7** Turning it on, the owner's: Stripe's prices, keys and webhook
  (`docs/SUPPORTERS.md`, "Setup"), the App Store products approved, one real
  purchase on each, then the limits in the backend's environment.

## Phase 19 · Link previews (D-44)

`docs/OG.md` has how it works, its limits and what is unverified.

- [x] **P19.1** A page's own address shows a preview. `src/utils/pagePreview.js`
  (pure: which card an address gets, each card as a model, the privacy
  rules), `og/read.js` (the public reads, with the host rule and the limits),
  `og/board.js` (the Board look), `og/tags.js` and `api/page.js` (the shell
  with a page's tags, for link readers), `api/og.js` (`?path=`, and the share
  links' cards in the same look), `vercel.json` (the readers' rewrites),
  `index.html`'s default tags, `APP_ORIGIN`. `scripts/check-link-previews.mjs`.
- [ ] **P19.2** After the first deploy. **Seen** on 2026-12-31, asked from
  outside with `curl` (`docs/OG.md`, "What the first deploy showed"): the
  build fits the edge size limit, the routing rule with seven readers' and
  two browsers' `User-Agent`, a group's address, the shell fetch, the emoji
  and the index at the edge, and cards for real profiles, trackers, entries
  and a group. **Mended after it**: a face is asked for as a JPEG (Bluesky's
  picture host answers a WebP, which the renderer can't draw, so every face
  was initials), and a text with a word led by `@`, `#` or `-` is laid out
  word by word (the renderer never starts a line with one, so a bio of
  handles ran off its tile). **Left**, the owner's: a real paste into
  Bluesky, Slack, Discord and iMessage; the two mends seen deployed; a
  challenge's card, a route and a custom colour from real records, once
  there are some.
- [ ] **P19.3** Not built, each the owner's to ask for: a Share button on a
  tracker's page; the app's own share links pointing at real addresses
  instead of `/s`; a share link's card in its tracker's colour and emoji; a
  group's card saying more than its handle (needs groups to publish a public
  profile).

## Phase 20 · Trackers suggested from your other apps (D-45)

- [x] **P20.1** The model and the read. `utils/appSuggestions.js`, pure: the
  catalogue of six, which collections to read and how deep, a suggestion by
  the dates inside the records, teal.fm's two collections and Rocksky as one,
  what is already tracked, three rows and Show n more, the words, how far back
  each starts. `trackerStore#readOtherApps` (`describeRepo`, then a few pages
  of each collection the account holds from the list) behind
  `hooks/useAppSuggestions.js`, which keeps the answer in memory for five
  minutes; `importPastFrom`, a history import of only the days from one on.
  `check-app-suggestions` asserts the model, `check-sync` the store over a
  fake host.
- [x] **P20.2** First run. From your other apps on the ideas step, none
  ticked; a suggestion in the setup step's list with the line saying how far
  back it starts, and the sentence for picks no check-in can ask about; Finish
  makes the tracker and brings in its past quietly (everything for Books and
  Films, 30 days for the rest).
- [x] **P20.3** New tracker. The same rows open From another app's details;
  a press fills the draft. A tracker's From another app says "The days
  before · From 1 Dec" after a part import. The privacy policy says what is
  read.
- [ ] **P20.4** iOS. Not built (iOS spec 00, I-140): the suggestions, the part
  import, the setup step's two lines, Rocksky and Semble in the form's known
  sources, and "From 1 Dec" in a tracker's settings. It wants a Mac to build
  and see.
- [ ] **P20.5** A real account. Everything was checked against fakes. One
  sign-in with an account that has teal.fm plays, a Bookhive shelf and a
  Popfeed diary would show whether the figures, the 30 days and the two reads
  through the BFF hold on a real host, and how long the first step waits for
  them.
- [ ] **P20.6** After the teal.fm fix lands (another session's work):
  `fm.teal.feed.play` gets its name in the form's known sources there, which
  turns New tracker's preview from "records" to "plays" for a tracker
  suggested from it. Then whether to suggest a tracker of distinct artists
  (D-45, "What this doesn't settle").

---

## Phase 21 · Levels (D-46)

- [x] **P21.1** Four faults, on the web and in TrackerKit. A log counts at once:
  your own total is the higher of this device's count and the server's, which
  was always one log behind (`leveling.js#ownLeveling`, `hooks/useLeveling.js`).
  What private spaces earn is added on top and counts for you alone, said on
  Achievements and over the leaderboard; before, one public record was enough to
  drop your level to what the server could see. Streak badges count every kind
  of tracker and check-ins, and are for the longest streak there has been, so a
  streak that ends takes none back (`metrics.js#longestStreak`). The level said
  is kept on the device beside the public one (`utils/levelClaim.js`, the
  snapshot's `levelSaid`), so the public record never holds a level private
  spaces lifted. `check-leveling`.
- [x] **P21.2** New scoring and a new curve (D-46, `docs/design/leveling.md`):
  `utils/leveling.js`, `sql/035_level_scoring.sql` and `Leveling.swift`,
  together. Achievements' XP rows say the caps ("The first 5 of 10 trackers ×
  20 XP") and what a day earns. A past day logged again keeps its `createdAt`
  (`trackerStore.js#logNumber`), which is how a late log is told from one made
  on the day. `check-leveling` runs both counts over the same people, the edges
  of every rule among them.
- [x] **P21.3** What a tracker reached (`utils/reached.js`): a goal, a checkpoint or a
  finished project is written into the tracker's own `reached` list as it happens
  (`#reached`, the six tracker lexicons; `app/effects/GoalWatcher.jsx`,
  `trackerStore.js#recordReached`), and comes off again if it is undone the same
  day. 100 XP for a goal or a project, 25 for a checkpoint; the best one a month on
  each tracker, and three a month in all, the limit the item asked for. The view
  reads the list from the tracker's record, which the consumer already keeps whole,
  so nothing changed there. A goal over a private column is never written down: the
  record is public (D-26). `check-reached`, `check-leveling`.
- [x] **P21.4** 38 badges, most of them in families (a streak of 7, 30, 100 and 365
  days; days logged; goals; workouts, journal days, timer hours, books and films),
  coming back after two weeks away, and `unstoppable` and `dedicated` renamed, since
  both were titles too. A streak is counted in days, so five weeks of a weekly goal
  is 35. Achievements shows the next badge of each family with how far along it is,
  nearest first; You and Achievements offer the furthest of each to wear. The
  check-in's summary says what it earned ("36 XP", "140 to level 8":
  `leveling.js#checkinXp`). `check-leveling`, `check-you`.

## Session log

Newest first. One line per session or PR: date, PR, items, anything the next
session should know.

| Date | PR | Items | Notes |
|---|---|---|---|
| 2026-12-31 | claude/wizardly-einstein-vp95oa | A fault: `feedItem.js#feedDetailText`, removed | Met while link previews were built: the helper printed a form's number column that has a `scale` and no `dimension` as the integer it is stored as, "Bench · 5 · 5 · 550" for 55 kg over the harness's Strength tracker. The Friends card was never wrong: it reads a row through `friendsFeed.js#rowWords` ("Bench · 5 × 5 · 55 kg"). Nothing in `src/`, `api/`, `mcp/` or `backend/` called the helper, and nothing in `ios/` called its port, so both are gone rather than mended, with their assertions (`check-friends`, `check-social-models`, `FeedItemTests`), the rows that named them in data-map §7.1 and iOS spec 06, and a note in `docs/ios/web-faults.md` §2. Two of `check-friends`' assertions now ask `feedEntryText` what they asked the helper (no schema, no visibility). **Checked**: `check-friends` 80, `check-social-models` 495 (three fewer), `check-private-fields`, `check-workouts`, `check-routes`, `check-units`, `check-preview-social`, `check-sharing`, `check-you`, `check-bsky-graph`, the build; every check script and the build again on the tree merged with `main` (link previews, suggested trackers, the levels, none of which calls the helper); TrackerKit's 6,117 tests on Linux on that tree with the six failures it had before and no others, once a guard `main` had left stale was mended (`PreviewWorldTests` asked for 91 checks where D-45's new `other-apps` vector makes 92; the vector itself passes); the exporter wrote nothing. **Not checked**: the iOS app, which only a Mac compiles; nothing under `ios/Tracker` changed. |
| 2026-12-31 | claude/fervent-brown-gqqmb2 | P19.2 (D-44): the first deploy | The owner said to merge; P19.1 went to `main` and both Vercel projects deployed. **Asked from outside** with `curl` under seven link readers' and two browsers' `User-Agent`: the routing rule, a group's address, the shell, the emoji, the index at the edge, and cards for two real accounts, three of their trackers, three entries and a declared group all work (`docs/OG.md`, "What the first deploy showed"). **Two faults found there and mended.** Every face was initials: Bluesky's picture host answers a WebP whatever is accepted, the address it gives has no format at its end, and the renderer can't draw a WebP, so `og/read.js#drawable` asks such an address for its `@jpeg`. A bio of handles ran off its tile to the card's edge: Satori never starts a line with a word led by `@`, `#`, `-` and a few more, so `og/board.js#flow` lays such a text out word by word and cuts it by the two faces' real widths (`ADVANCES`). The checks missed both because the sample picture host answered a JPEG for anything and no sample text had such a word at a line's end; they now ask an address of Bluesky's shape on a host that answers as it does, draw a card of handles and look for ink past a box's edge, and hold the widths to the font files (29 checks; each mend put back fails one). **Not seen**: the mends deployed; a link pasted into any real service; a challenge, a route or a custom colour from a real record (the index has none). The session's network was moved from the Default environment to this repository's own, with the live site, the emoji host and Bluesky's two hosts allowed there. |
| 2026-12-31 | claude/festive-cannon-jqq64j | D-46 live | "Apply and merge". **Found before applying**: the live levels view wasn't `sql/023`'s but one from `trackerapp_025_review_fixes`, a branch never merged, which counts each follow and like once, leaves out self-referrals and reads one account at a time. `sql/035` as drafted would have undone that, so it was written again to keep it: the same XP for everyone, and one account's level in about 5 ms over 160,000 made-up entries where the draft took 300. `check-leveling` asserts the first two. **Applied**, and the live definition matches the file's. **Left**: the lexicons to publish. |
| 2026-12-31 | claude/festive-cannon-jqq64j | P21.3, P21.4 | "Build badges & goals". **Built** as `docs/design/leveling.md` had it, on the web, in `sql/035` (still not applied, so amended in place), in TrackerKit, and in the iOS app's three screens. **Changed from the draft**: what was reached scores three a month across the account, where the draft had one a tracker and nothing over all of them, which more trackers would get round. **Decided on the way**: a goal met by editing it, by imported history or by a log over a week late isn't written down; a private column's goal never is; an Apple Health figure kept on the device never causes one (iOS C-305). **To go live**: publish the lexicons, then `sql/035` with the web app. **Checked**: every `scripts/check-*.mjs`, the levels view in PGlite against the device's count over the same people, `/achievements` and both check-in summaries in the browser, TrackerKit's tests on Linux (`docs/ios/README.md`, the session log). Not checked: the iOS app, which this session can only parse, and anything against the live index. |
| 2026-12-31 | claude/festive-cannon-jqq64j | P21.2; D-46 decided | The owner took the draft with one change, that levels go on asking for more XP over time. **Built**: a day's first four trackers 20, 10, 6 and 4, an app's worth half, full weeks, caps on what can be made in one sitting, nothing for a log over a week late, and a level that costs 25 more than the last after the fifth (`LEVEL_RISE`); in `utils/leveling.js`, `sql/035` and `Leveling.swift`, and in both previews' stand-in servers. **Changed from the draft**: steps count three a day, not 20 a project, which more projects would get round. **On the way**: a past day logged again lost its `createdAt`, so it would have read as late; it keeps it now, on the web and in TrackerKit. Replacing the levels view would have dropped the live one's `security_invoker`; 035 states it and `check-leveling` holds it. **Checked**: every `scripts/check-*.mjs` (the SQL half in PGlite), `check-tokens`, `validate-lexicons` and the build; Achievements, the leaderboard and You shot in both themes and sizes; TrackerKit's tests on Linux. **Not done**: `sql/035` isn't applied, and the iOS app was only parsed. Next: P21.3 (goals' XP) and P21.4 (badges, the summary's line) |
| 2026-12-31 | claude/festive-cannon-jqq64j | P21.1; D-46 drafted | The owner asked how levels work and whether they feel rich and fun, then for the four faults found to be fixed and new scoring drafted. **Found** by running a year of made-up people (`scripts/leveling/people.mjs`) through the web's count and the real SQL view: the two agree on everything public, but the screens took the server's figure over the device's, so a level-up came one log late and a private tracker's XP vanished once anything public existed; list, form, game and check-in streaks earned no badge, and a badge went when its streak did. **On the way**: `checkin.js#streak` worked the longest run out again for every day, about 80 ms a check-in over three years; it is one pass now, as the iOS port already was, the same on 6,000 random cases. **Drafted**: `docs/design/leveling.md`, with nothing applied. The weights, the SQL and the consumer are untouched. **Checked**: all 41 `scripts/check-*.mjs` with `check-leveling` new among them (its SQL half run in PGlite), `check-tokens`, `validate-lexicons` and the build, on the tree merged with `main`; the level toast coming on the right log, in a browser against the fake backend; Achievements, the leaderboard and You shot. Not seen against the live index. TrackerKit has the same and its tests ran on Linux; the iOS app was only parsed (`docs/ios/README.md`) |
| 2026-12-31 | claude/keen-brown-u3tvsg | P20.1 to P20.3 (D-45), web | **Trackers suggested from the account's other apps.** The owner asked whether first run could look at an account's collections and recent activity and suggest trackers (teal.fm, Rocksky, Popfeed, Semble), saw a mock-up of the first step, and said to build it all, adding that teal.fm's current format is being mended in another session and should be supported. **Built**: `utils/appSuggestions.js` (six suggestions: Songs played, Books, Films, Episodes watched, Links saved, Articles published; each by the dates inside the records, so a collection that is merely there suggests nothing), `readOtherApps` and `importPastFrom` in the store, `hooks/useAppSuggestions.js`, the section in first run's ideas step and its two lines on the setup step, the rows in New tracker's From another app, "The days before · From 1 Dec" in a tracker's settings, Rocksky and Semble in the form's known sources, the `other-apps` preview variant, one line in the privacy policy (`POLICY_DATE` was already this day's). The music suggestion reads `fm.teal.feed.play` first, then the alpha collection, then Rocksky, and counts plays only, so it doesn't depend on the other session's fix. **Renumbered on the way**: this was written as D-43 until main brought the free limits under that number; it is D-45, Phase 20 and spec §10.45, since link previews took D-44, Phase 19 and §10.44 on main the same day. **A clash found after merging main**: the landing's new sample card (P7.7) shows `site.standard.document` by its NSID as the one source the form doesn't know, and `check-welcome` holds it to that, so standard.site's documents were taken back out of the known sources; a tracker suggested from them is named by the suggestion and its source reads as the NSID. **Checked** (after merging main at `0d13f908`): `check-app-suggestions` 193, `check-sync` 75 (six new cases: the 30 days each marked as past, days before them left alone, a non-day refused, Books with everything, made offline, a failed read never none), `check-welcome` 632, `check-connection` 172, `check-tracker-form` 1549, `check-tracker-models`, `check-shell`, `check-account-deletion`, `check-library`, `check-checkin-flow`, `check-home`, `check-you`, `check-terms`, `check-limits`, `check-glyphs`, `check-preview-social`, `check-tokens`, `lint:lexicons`, the build. In the harness (`--variant first-run,other-apps`): the ideas step at both sizes in both themes, Show 2 more, the setup step's lines, Finish with `--writes` (the trackers picked, the 30 days of Songs played marked `backfill`, Books with `backfilledAt`), Home afterwards, the tracker's settings row, and New tracker's rows with Links saved, Books and Songs played pressed; after the merge the ideas step, a Finish and New tracker's rows again, with axe (0 violations on either screen; it leaves six contrast items to review where the longer page runs under the foot's fade, which it can't measure) and a Tab walk (no problems). `export-trackerkit-data.mjs` was run for the new variant (three files). Main was merged once more at `2270de3e` (link previews, D-44), and the check scripts above, `check-link-previews`, `check-sharing`, `check-friends`, `check-groups` and the build were run again there; the harness was not. **Not checked**: no real account or host; the section arriving after picking had begun (its place under the typed field is from reading the code, not a shot); no Swift: the iOS app is unchanged, and the exporter's new vector has not been through TrackerKit's tests, since this session could not fetch a toolchain. **Next**: P20.5 (one real sign-in), P20.6 once the teal.fm fix is in, P20.4 (iOS, on a Mac). |
| 2026-12-31 | claude/fervent-brown-gqqmb2 | P19.1 (D-44): link previews | The owner asked whether pages had dynamic share images. They didn't: only links made by the app's share buttons (`/s?…`) got a card, and a page's own address, copied from the browser, got none. Three looks were drawn (a sheet, a board, a card) and the owner picked **the Board**: the light canvas, an ink panel saying who or what it is, the record as the app's board tiles in the tracker's colour. **Built**: `src/utils/pagePreview.js` (pure: an address to its card, the cards as models, the privacy rules), `og/read.js` (what a card reads with no session: the account's host, Bluesky's AppView, this app's index; https to a name only, no redirect followed, a size and a time on every read), `og/board.js` (the look), `og/tags.js` and `api/page.js` (the app's shell with the page's tags, handed to link readers by `vercel.json`'s `User-Agent` rewrites; a person still gets `index.html`), `api/og.js` (`?path=<address>`; the share links' cards redrawn in the same look, their params unchanged), default tags in `index.html`, `APP_ORIGIN`. **Held to the broadcast rules**: a tracker off its owner's profile, an entry moved off it (D-38), anything in a space, an undeclared group and an address that names nothing all get the app's own card byte for byte; a form's private and off-profile columns never reach a card. **A finding**: a group's name, about and members are not public, so its card says its handle only, not the "24 members" the drawn option showed. **A fix on the way**: an entry's card first printed a form's stored integer ("550" for 55 kg) by using `feedItem.js#feedDetailText`; it uses the Friends card's `rowWords` now. `feedDetailText` still does that, and no web screen calls it. **Checked**: `check-link-previews` (26 checks, over the harness's fakes, in UTC and en-US; three deliberate breakages each failed it), `check-sharing` 40, `check-tokens`, `check-shell` 1003, the build; cards looked at as PNGs, with their emoji once the owner allowed the emoji host from the build machine. After seeing them, a measurement's week (a weight) became a line between its own low and high, as the board draws a trend, where bars from zero said nothing. **Not checked**: anything on Vercel (the rewrite's rule, the address the function is handed, the shell fetch, `redirect: 'manual'` at the edge, whether `api/og.js`, about 50 KB gzipped larger, still fits the plan's edge size limit), and no real service has fetched a page: P19.2. The iOS app is untouched (it shares the same links; no spec quotes the card's look). **Numbers**: written as D-43 and Phase 18, then renumbered D-44, Phase 19 and spec §10.44 when main's free limits took those the same day; brought onto main at `0d13f908` and the checks run again there. |
| 2026-12-31 | claude/brave-darwin-nmj9pq | P18.5 (D-43), iOS | **The free limits in the iOS app**, the web's rules and words held to `utils/limits.js` by a fixture the exporter writes (iOS spec 00, C-304). The store marks and refuses, the screens say why and offer Support, and Siri, the widgets and Apple Health go by the same mark. Written with no Mac. TrackerKit's 6,072 tests ran on Linux, with the six failures it had before and no others. The app's own files are only parsed, so compiling them, running their tests and looking at the screens (`-limits 5/1` in a Debug build) is left for a Mac. |
| 2026-12-31 | claude/brave-darwin-nmj9pq | P18.1 to P18.4 (D-43), server and web | **The free limits.** The numbers come from the backend (`FREE_TRACKERS`, `FREE_BOARDS`, `lib/limits.js`) with the supporter status, and only while Stripe can take a payment, so nothing changes until P18.7. `utils/limits.js` (pure) has the rules and the words; the store marks what is past a limit in `set()` and refuses a log, a new tracker, an unarchive and a board's edit; `isReadOnly` took the place of `archivedAt` where a screen means "takes no log". The Support sheet became an app overlay, since every place a limit is met opens it. **A fault found on the way, before anyone had subscribed**: the Stripe account is shared with Anisota, whose webhook ends a membership on any cancelled subscription with a `user_did`, which is what this app stamped too. It stamps `ethogram_did` now, its webhook skips what isn't ours, and the billing portal takes a configuration of its own (`docs/SUPPORTERS.md`). **Checked**: `check-limits` (109, the store run over a fake host), every other check script and `check-tokens`, the build, the backend's `check-appstore`, `check-account-delete`, `check-account-terms`, `check-native-auth`, `check-spaces`, `check-push`, `check-groups` and `check-hosts`; the harness's new `--limits` at 5/1, 11/1 and 12/1 over the list, the board, tracker pages, New tracker, first run, New area, a challenge and the Support sheet, with axe and a focus walk on three. **Not checked**: a payment, a real webhook, `check-account-sql`'s SQL run (PGlite isn't installed here). |
| 2026-12-31 | claude/brave-darwin-nmj9pq | D-43 and Phase 18, written, not built | The owner chose limits over paid features: 10 active trackers and 1 custom board free, more for supporters, held by the app on what it lets you use rather than only on what it lets you make. Group size on our own host is left open: group-host has no member limit (read at `df9a0ee`), and joins from its console or another app don't pass through our backend. Checked the same day: no Stripe, App Store or Patreon settings in production, and no supporters, so nothing can be sold yet (P18.7). |
| 2026-12-31 | claude/inspiring-turing-xs4dda | P7.7: the landing under its board | The owner asked for the informational parts below the fold to be nicer and more minimal, for the page to sell more of what the app does (connecting any app's records to a tracker, challenges, Atmosphere Groups), and for a short line on the headline's card about owning the data and other apps reading it. **The headline's second line**: "You own the data. Other apps can use it too." (`utils/landingFeatures.js#HERO_SUB_LINES`), under the h1 on `--checkin-dim`. Three wordings were shot in place and the owner picked this one, asking that it not wrap badly on a phone: each sentence is one piece (`.subLine`, an inline block), so the line is one on desktop and breaks between the two on a phone (shot at 320, 360, 390, 1000 and 1280). The hero's padding and gap came in so the board still ends inside a 1280 by 800 window. **What else it does** (new, `screens/landing/Features.jsx`): three cards, each a sentence and three sample rows drawn as the app draws a row, Trackers that log themselves (Posts, New artists, Writing, each with the source it counts in From another app's own words; the one the form has no name for shows its collection, `site.standard.document`, which the public index shows about 4,700 accounts writing in a week), Challenges and Groups (tagged Beta, `GROUP_COPY`'s words), then Check-ins, Books and films, Workouts and routes and Agent access as short items. Reminders are left out: production has no scheduler to send one. Every sample is made up and nothing in the section is a control. **The two word sections**: How your data works and Coming soon to iPhone and iPad were an h2, a lede and three boxed cards each; each is now the h2 and lede beside one panel of three hairline rows from 1000px, and the rows on the page itself on a phone (`screens/landing/WordRows.jsx`, was `WordCards.jsx`; a `dl` of `div > dt + dd`). Their words did not change. **Checked**: `check-welcome` (632, one new group holding the new words to spec §7: no em dash or exclamation mark, the Atmosphere and never the protocol's words, nothing called private, sources as the form names them, the Beta tag, no reminders), `check-tokens`, the build; the landing shot signed out, the whole page, at 320, 390, 1000, 1280 and 1440 wide in light and at 390 and 1280 in dark, and read; `--axe` (no violation; what it leaves for review is on the board's tiles, as before), `--aria` and `--focus-walk` (52 stops, none with a problem; the new sections add no stop). **Not checked**: a real phone, a screen reader, `check-controls` (the gallery; no primitive changed). **Not carried to iOS**: its landing is as it was (iOS spec 00, I-139; 11 §10.1 names the differences); no Swift changed and nothing of it was compiled. **Found on the way, not fixed**: teal.fm's plays are now mostly written as `fm.teal.feed.play`, and From another app only knows `fm.teal.alpha.feed.play` (`utils/connection.js#KNOWN_SOURCES`); the landing names teal.fm in words only. |
| 2026-12-31 | claude/sleepy-cori-19gb0u | D-42 (the app's mark), P7.2's icons again | The owner chose the app's mark from drawn options: a tilted sheet of days on two sheets of paper, on the ink tile, its filled cells an E ("Paper"). **One drawing**: `src/ui/brandMark.js` (geometry, no colour; `markSvg(paints, opts)` builds the file form) and ten `--brand-*` tokens, the same in both themes. `ui/BrandMark.jsx` draws it in the Sidebar and `screens/auth/Brand.jsx` (the dot's CSS in `Sidebar.module.css` and `Brand.module.css` is gone; the tile's radius is 22.37%, was a third). `scripts/icons/render-icons.mjs` now generates everything in `public/` from it, the favicon too (two sheets, larger, since three run together under 24px; its tile lifts in a dark scheme), and the badge as a white silhouette with the E cut out; the four SVG masters in `scripts/icons/` are deleted, and `scripts/icons/lib.mjs` reads the paints from `tokens.css` so no script types a colour. `api/og.js` draws the mark as an image of its SVG (Satori has no filters of its own; the renderer draws the SVG's), `api/share.js` shows `/favicon.svg`. **`brand/`** is the kit for use outside the app (icons, profile pictures, five banners, a README), from `scripts/brand/render-brand.mjs` and `banners.mjs`; the banners copy the landing's sample week by hand, so a change to `landingSample.js` doesn't reach them. iOS: `NeutralTokens.swift` regenerated (71 tokens), `ContrastTests`' table and 10 §3.2, §3.6, §9.12 carried. **At the merge with `main`**, which had gained 1,832 commits: the decision is D-42 and its spec note §10.42 (it was written as D-32 and §10.36, numbers `main` had since given to Delete account, and D-40 and §10.41 went to the terms step, #204, while this was being checked); the tokens are `--brand-*`, not `--mark-*`, since a tracker's mark is now its emoji (D-37) and each label has a `mark` colour; the two banners with a headline say the new tagline; and the iOS app, built on `main` by then, has the mark too: `ios/Tools/export-mark.mjs` (new) writes its `AppIcon.png` and the `AppMark` image, `AppMark` draws it, `Palette` has the ten colours. **Checked** after the merge: the build, all 40 check scripts, `check-tokens`, `check-controls`, the lexicon lint, the sidebar, landing, sign-in, first run and boot screen shot in both themes, a share card rendered locally, and TrackerKit's tests on Linux (6,051 tests, 6 issues: the four known Linux-only ones, and two in `DesignMetricsTests` that come from the tab bar's `--tabbar-h` change, not from the mark). Not done: the artboards (spec §10.42), a trademark search (D-42), and a build of the iOS app, whose Swift was only parsed on Linux. |
| 2026-12-31 | claude/elegant-pascal-m72ww3 (after #204) | P17: live | The owner asked for it all merged and turned on. **Done, in this order**: `sql/034` applied to the live project (before the merge, checked in a rolled-back transaction); #204 merged as `20e07f7` (GitHub then marked #170 merged, its commits being in main); both Vercel projects deployed it; `ENABLE_EMAIL=true` set on the backend's production environment and the backend redeployed. **Checked on production, with no account**: before the merge the new addresses answered 404; after it `/account/terms` 401 with no session and 405 to a GET, `/account/email` 401, `/email/notify` and `/email/newsletter` 401 without their secrets, the client metadata unchanged (45 scope words, no `account:email`); `ethogram.app/privacy` and `/terms` carry the December 31 lines, no page errors. After the switch: the metadata has 46 words, the one added `account:email`; a sign-in started at `bsky.social` and at `pds.atpota.to` came back with each host's authorize address, the email word in the first request (the logs show no refusal); the public database key is refused on both private tables (42501), read and write. The only errors in the backend's logs since the deploy were this session's own three test calls (a host address is not a handle, so the scope registry's lookup fails and the base scope is used, as written). **Not checked**: no sign-in was finished, so the host's page with its email line, an address reaching the table and the terms step in front of a real account have not been seen; both tables were empty after the switch. **Left**: P17.4 (the owner's: one sign-in to look, a read of the policy, Resend), P17.3 (iOS, and the App Store label before any build goes out), P17.5. |
| 2026-12-31 | #204 (claude/elegant-pascal-m72ww3, with #170's commits) | P17.1, P17.2; D-40, D-41 | The owner asked for a step where people accept the terms, and for the account's email address at sign-in so there is a list of the people who use the app. Two questions, both answered the same day: everyone is asked once (D-40), and everyone's address is kept for notices, with anything else only for those who say yes (D-41). **A miss, found before anything was merged**: this session first built the email half a second time, not having found the owner's open draft #170 (two rows below), whose table was already in the live project. The owner chose to keep #170, so its branch was merged into this one and the duplicate removed (`account-contact.js`, the Email sheet, `useEmailSettings`). **What this adds to #170**: the `ENABLE_EMAIL` switch (the email word is an extra, never in the base scope), the ladder that asks a refusing host again without it, a four-second limit on the host read, `sql/034` (the private `trackerapp_terms_acceptances`; `withheld` with its trigger, for someone who asks that their address not be kept; the deletion functions with both tables, so 028, 031 and 032 need no re-run), `/account/terms`, the gate's `terms` phase and its page with the newsletter's tick where an address is held, `mayWrite` in `useEmailChoices`, the two email rows on Settings only, one policy from both branches (`POLICY_DATE` December 31, `TERMS_VERSION` 1). **Checked**: `cd backend && npm run check` whole (`check-account-terms` 135, `check-account-sql` 741 with 027_account_email, 028_email_sending and 034 run in PGlite); `check-oauth-scopes` 142 (#170's, moved to the switch; a failed send's reason now never repeats an address); `check-terms` 238, `check-shell`, `check-you`, `check-account-deletion`, `check-welcome`, `check-sharing`, `check-spaces`, `check-bsky-graph`, `check-social-models`, `check-tokens`, `check-preview-social`; the build; the terms page and the newsletter sheet at both sizes in both themes with axe (0 violations) and a focus walk (0 problems); `--all` with `--terms accepted --email kept`. `sql/034` was applied to the live project before the merge and checked there in a rolled-back transaction (`docs/SETUP.md`). **Not checked**: whether a host lets someone decline the email line; the words have had no legal review; no Swift ran (the iOS app is unchanged). What was applied and turned on, and what real hosts answered, is in `docs/SETUP.md`'s status. **Next**: P17.4 (the owner's: Resend, a read of the policy), P17.5 (notices to everyone, onboarding mail, bounces), P17.3 (iOS, needs a Mac; with the switch on an iOS sign-in's address is kept too, so the App Store privacy label must say so first, `docs/ios/app-review.md`). |
| 2026-12-31 | claude/gallant-allen-qqi42b | P16.1 (D-39); the boot screen's sidebar | **Trackers opens on the board** (the owner's ask, D-39): the place's own page is `/trackers/board` (`nav.js#TRACKERS_PATH = BOARD_PATH`); `/trackers` is still the list (`LIST_PATH`), so no address changed what it opens. What only the list does goes to it by name: "See archived trackers" (Home, the log sheet), the board's "See them in the list", an area's Back and Open on Trackers. The switch still reads List, Board. **The boot screen on desktop** (the owner's report: a skeleton with no sidebar when the app first loads): `gate.js#bootChrome` answered `'bare'` for a signed-in account whose preferences weren't read yet and for a sign-in that had just come back, so from 1000px the loading shapes spanned the window and jumped aside when the app landed. It has a third answer, `'side'`: the sidebar from 1000px and no tab bar (`<Shell booting tabs={false}>`), so a phone still shows no tabs before first run. Two more of the same kind mended: the one render between the session's answer and the store starting drew the bare page for everyone (`store.status === 'idle'` now keeps what the wait drew, so `hadSession()` is what the device knew as the page loaded), and a sign-in's return is known before the session check (`oauth-client-backend.js#isSignInReturn`, which only looks; `useAuth.js#signingIn`). The cost: a brand-new account sees the sidebar for the moment before first run takes the page on desktop. Checks: `check-shell` 984 (the three answers, the idle render, `isSignInReturn` against a stranger's link, the board as the place's page and its transitions); every other `check-*.mjs` (`check-services`' two stubs of the client gained the new export), `check-tokens` and `npm run build`; the harness's `--all` at both sizes (160 shots), the signed-out sign-in round trip at both sizes, and `--first-load hold --variant first-run` shot at both sizes and themes, where the desktop has the sidebar and the phone no tab bar. Seen while there, and left: the list keeps a 760px measure on desktop while the board takes the content's 1120px; no artboard draws the desktop list, so the measure is the build's, and the owner asked about it. Not done: the iOS app (P16.2; no Swift toolchain in this session, and its gate has no sidebar to draw), and a sign-in against a real host. |
| 2026-12-31 | claude/blissful-newton-2356u7 | The cards' last sentence; the landing's iPhone and iPad section | **The cards.** A card with no figure, and the invite's card, said "Your records stay in your own account, not in the app.", and the privacy page says the server keeps its own copy of public records: ", not in the app" is gone (`utils/shareText.js`, two places; the Swift's `ShareText.yours` and specs 06 and 13). **The landing** (the owner's ask): a second section of words under How your data works, "Coming soon to iPhone and iPad", in the same shape (an h2, a lede, three cards: Apple Health, Shortcuts and Siri, Widgets; `screens/landing/IosSoon.jsx`, spec §6 "Landing" has the words). Each card says only what the built app does (docs/ios/port/21, 25); nothing in it is a link while the app isn't on the App Store, so when it is, this section wants a link and new words. The card list moved to `screens/landing/WordCards.jsx`, which `DataLevels` and `IosSoon` both draw with. Shot signed out, the whole page, both sizes and themes, with `--axe` (no violations). The iOS app's landing doesn't draw the section (00 §7, C-303). Nothing of the Swift was compiled or run (Linux, no toolchain). |
| 2026-12-31 | claude/blissful-newton-2356u7 | The tagline | The owner's line, "Track anything in your life, alone or with friends.", in place of "Check in once or twice a day. Track anything." The owner also ruled out copy that explains the word ethogram or takes a naturalist's or field-notes voice (D-14). `APP_TAGLINE` (`src/constants/app.js`), so `APP_DESCRIPTION`, the manifest, `index.html`'s description, `/s` and the OG card's default line, and every card that ends on the tagline follow; the landing's h1 (typed in `Landing.jsx`) and its tab, now "Ethogram · Track anything in your life". The headline wraps to three lines at both sizes and the dark tile keeps its size (shot signed out, both sizes, both themes). `check-sharing`, `check-welcome` and `check-shell` pass. iOS: `AppInfo.tagline`, the landing's scene title, the tests and specs 00, 01, 05, 06, 11 and 13 carry the words; edited on Linux with no Swift toolchain, so nothing of the Swift was compiled or run. Open: the invite card still says "Your records stay in your own account, not in the app.", and the privacy page says the server keeps its own copy of public records. |
| 2026-12-31 | claude/charming-archimedes-3huvtm | P7.6: the landing takes presses | The owner asked for the signed-out landing to be a little interactive: tiles that track when pressed, figures that add up, one a live timer already running. Six of the board's tiles take a press now (Run, Water, Stretch, Mood, Reading, Kitchen reno); Weight and Garden log don't. A press is an entry in the sample as the store would write it, drawn again by the board's own `tileModel`, so nothing on the page is a mock-up: Run logs the 5.9 km its dashed bar waits for and the challenge ranks it ("Now 2nd. 4.8 km to 1st."), Water adds a glass to the day's 8, Stretch ticks today, Mood rates today, Kitchen reno ticks a step, and Reading's clock opens 12 minutes in and counts, Stop logging the session. Every press comes back to where it began, so there is no reset control. `utils/landingPlay.js` (pure) and `hooks/useLandingPlay.js` are new; `ui/Tile` takes `pressed` (a toggle's `aria-pressed`); `landingModel.js` and `landingSample.js` are untouched, so the iOS fixtures made from them hold and no exporter needs running. The sample line says "Press a tile to try it: nothing is saved." **Checked**: `check-welcome` (603, two new groups), `check-tokens`, `check-controls`, `check-shell`, `check-home`, `check-trackers`, the build; the landing shot signed out at both sizes in both themes, before and after seven presses, and read; `--axe` (no violation; the one more item it leaves for review on a phone is the clock's line under the sticky foot), `--aria` and `--focus-walk` (52 stops, none with a problem). The harness pins the clock, so the counting was read off the production build in a browser with a live one: "Running · 12:00", then "12:03" 3.2 s later, Stop logging the session. **Not checked**: a real phone or a screen reader. **Not carried to iOS**: its landing is as it was (iOS spec 00, I-136; 11's landing section says so). |
| 2026-12-31 | claude/group-host-live | New group starts groups on our own host (D-34) | The switch `group-host/README.md` left for last, both halves together. **The policy** (`src/constants/legal.js`, `POLICY_DATE` December 31, 2026): a group started in the app is kept by a host we run at `groups.ethogram.app`, under this policy, and any other group by its own host; a Groups we host line under What our server keeps (the group's account, members and roles, invites, requests to join and their words, reports to its moderators and who was removed, sign-ins for up to 90 days unused); the group host's logs, 30 days; DigitalOcean named under Services we rely on; backups kept up to three weeks; Your choices says a deletion leaves a person's groups, so leave or delete one first; the terms' Moderation says we can take down a group on our host. `account-deletion.md` §15.1 has what each period rests on, §6 that a deletion calls no group host, ours included. **The host**: `setup.sh` now holds the droplet's journal to 30 days in a day's files (it was pruned by size alone, so a line could outlast the 30 days the page names); sent and run on the droplet, no container restarted. **The setting**: `GROUP_HOST_URL=https://groups.ethogram.app` on the backend's Vercel project. No scope changed (`rpcScope` is `aud=*`), so nobody signs in again; groups started at `canopy.site` stay there. Left for the owner: whether Delete my Ethogram data should leave or delete a person's groups on our host for them. Checks: `check-you` 75, `check-account-deletion` 142, `check-atgroups` 25, the backend's `check-groups` 23 and `check-hosts` 177; `/privacy` and `/terms` shot signed out, both sizes and themes (the harness's only complaint was the web fonts not loading). Not run: the backend's `check-spaces` (`@atproto/space` isn't installed in this checkout) and `check-native-auth` (it hangs here, on `main` too); New group from the app with a real account. |
| 2026-12-31 | claude/group-host | A group host of our own (infra, D-34) | `group-host/`: what a droplet needs to run Bluesky's group-host 0.16.0 at `groups.ethogram.app`, so New group starts groups that live with us at `<name>.ethogram.app` (the owner's ask). Settings, a Caddy proxy that fetches a group's certificate on its first request (no DNS credentials on the droplet), and setup, upgrade and backup scripts; its `README.md` is the runbook. **Installed the same day** on a droplet of its own (`ethogram-groups`, 162.243.106.183, 1 CPU, 2 GB, 30 GB), with the `groups` and `*` records of `ethogram.app` pointing at it: the host answers at `https://groups.ethogram.app`. The first `setup.sh` run stopped before starting anything (group-host caps the host at 2 CPUs, which Docker refuses on a machine with one and compose's own check doesn't catch); `GROUP_HOST_CPUS` in `.env` mends it. **Checked** from outside: health over a Let's Encrypt certificate, `describeServer` (`.ethogram.app`, `inviteCodeRequired: false`), the console, the firehose websocket through the proxy, no certificate for a made-up name, the app's own names unchanged; on the droplet, one backup run. The owner then started the first group in its console, `community.ethogram.app`: its address fetched a certificate of its own on the first request, and the network resolves its handle. **Not done**: `GROUP_HOST_URL` is still `canopy.site`, so nothing has been started from the app; `upgrade.sh` and a restore have never run. **For the next session**: the README's "Pointing the app at it". The owner's choices are in the README (`GROUP_HOST_INVITE_REQUIRED=false`, since `createGroup` takes no invite code; the operator is the `ethogram.app` account). Going live also wants the privacy page's group-host words and `POLICY_DATE`, and a look at `account-deletion.md` §6, which says a person's place in a group stays, written when every host was someone else's. One rule from now on: nothing of ours sets a cookie for `.ethogram.app`. |
| 2026-12-31 | claude/tabbar-browser-inset | The tab bar in a mobile browser | Owner's screenshot (iOS 26 Safari): too much space under the tabs. The bar kept at least 24px for the home indicator, also where there is none: Safari reports no bottom inset while its own toolbar shows. The least is now 8px, as above the tabs, in one token (`--tabbar-inset`, `ui/tokens.css`) that the bar, the clock strip, the sticky Saves and the scroll padding read; `--tabbar-h` follows it (spec §4.1). **Checked**: `check-tokens`, `check-shell`, the build, and Home and a tracker's Goal shot before and after: with a 34px inset not a pixel moves. Not seen on a real iPhone. **Seen, not changed**: the tab bar's fade can dim the foot of a sticky Save that has nothing under it (a tracker's Goal, after a pick), and the feet with a floor of their own (30px) may look loose in Safari too. |
| 2026-12-30 | claude/testflight-ready | P15.2, D-38; the polish pass's two rules (iOS) | The iOS app level with the web again, and ready for a first TestFlight build but for the owner's steps (`docs/ios/README.md`, "Yours to do, in order": 11, 12, 13's record, 15). A tracker's old check-ins leave the feeds with it; what a load brings in is never celebrated; one confirmation shows at a time; and the Friends feed reads on, or offers Try again, where it used to say there was nothing. **Checked**: TrackerKit's 6,063 tests; `TrackerTests` and the whole of `TrackerUITests` on an iPhone and an iPad simulator, with `FriendsUITests` again over the feed's last fixes; an unsigned release archive with the real addresses through `check-release.mjs`. **Not checked**: a signed build, a device, a real account. Not carried: a toast's swipe, and the web's motion in place. |
| 2026-12-29 | claude/feeds-follow-tracker | P15.1, D-38 | A tracker taken off its owner's profile takes its old check-ins with it, in the feeds and on the profile, as the privacy policy already said. The app reads a view that was already in the shared project; `sql/033` makes it on a fresh one. **Checked**: the web's `check-*.mjs` but two, `check-account-delete`, `sql/033`'s own group of `check-account-sql`, and the feeds' query against the live view with the app's key. **Not checked**, for want of memory where it was built: `check-sync` (the store it tests compiles to the same code as before), `check-services` but for the three tests that load what changed, and the rest of `check-account-sql`. Nor the harness's screens (no Playwright there). Next: P15.2, iOS. |
| 2026-12-29 | claude/group-buttons | Rows that do one thing (web and iOS) | After the group's rows below the owner asked where else it helps. A project's steps (the page's Edit steps, settings, New tracker) and a time tracker's categories had two arrows and a menu or a × beside every field, so a name had half the row: a field has one control now, and Change the order (spec §6, "Putting a list in order") is a mode of its own, as on Check-ins. `screens/shared/OrderList.jsx` is Check-ins' list lifted out, with a moved row sliding to its place, and the Rules sheet's order page is it now too; iOS's `OrderList` drags too. A match's Change and Discard are in three dots. Sign out and Forget in the Accounts sheet's and Welcome back's Edit, and Remove beside a picture, are filled; Add trackers and challenges and Add a step linked to a tracker are outlined. Left as they are: an area's Edit, Arrange, metrics (no fields to crowd), and Remove on a settings card and Discard on the clock's card (a fill doesn't show on either). Checked: the pure checks of every screen touched, `check-tokens`, `check-controls`, the build, and each screen shot in both themes and sizes with `--axe` and `--focus-walk`; a row taken to each end of its list with motion on, on the project page, New tracker and Check-ins, its button never under the page's foot or a running clock's strip (the harness reduces motion unless `--motion` is given, so ordinary shots never slide a row). Not checked: Safari, a screen reader, Edit profile's and first run's Remove on screen. |
| 2026-12-29 | claude/group-buttons | D-34, a group's actions (web and iOS) | The bare words the Rules sheet's change left, which the owner asked to have look like buttons. In either kind of group, what is done to a member (Change roles, Remove from group) is in three dots on their row, `More for {name}`: filled buttons were tried first, two to a row, and the owner found they crowded the list. Turn down (an invite, a request), Take back, Sign out as the group and Delete the group are filled buttons (`secondary`). `ui/Menu` takes `describedBy`, the line that says why its items wait offline. **Checked**: `check-atgroups`, `check-groups`, `check-spaces`, `check-shell`, `check-friends`, `check-preview-social`, `check-tokens`, `check-controls`, the build; the harness on both pages in both themes and sizes, the menu shut and open, with axe, a Tab walk, a removal read from `--writes`, and offline; iOS: `docs/ios/README.md`. **Not checked**: a real group host. |
| 2026-12-29 | claude/policy-consumer-lines | P11.4 (part) | The privacy policy says what only the consumer does, now that it is live: a silent host (six weeks), an account that is gone (two weeks), one paused or taken down (90 days), and sign-in steps gone within a day; `POLICY_DATE` moved. "If your account host deletes your account" became "tells us it no longer has your account": a host that still lists it, as `deleted`, is `paused` to the consumer, and takes the 90 days (contract §15.1). **Checked**: `check-you`, `check-account-deletion`, `check-shell`, `check-tokens`, the build. Next: `docs/ios/README.md`, "Yours to do, in order", 6. |
| 2026-12-29 | claude/polish-pass | Polish and motion (web) | After the owner's notes on the phone: the tab bar's current tab is one shape under the icon and the word (spec §4.1; D1's 60×30 pill is gone); toasts go with a swipe, have a bigger close button, are as wide as their words on a phone, and a new confirmation replaces the last (`toastStore`'s `brief`); a goal, streak or checkpoint is no longer celebrated for what a load brings in (`completions.js#rebaseOnLoad`, `GoalWatcher` on `settledAt`: it used to fire at launch for entries logged on another device); the checkbox is drawn, not native (`ui/Checkbox`, shared by ChoiceCard and the check-in's workout card). Motion (spec §3.5): in a check-in the answered card leaves as the next comes in (`ui/CheckinCard`'s ghost; the way is `checkinFlow.js#cardEnter`, known in the render that draws the card, and `useCheckinFlow`'s late `enter` state is gone); one screen's other view crossfades (`pageTransition.js`' `swap`: Trackers and Board, a profile's views, settings sections); `ui/Swap` (Friends' scope) and `ui/Tick` (a row's line, a tile's number, a head's value after a log); a disclosure's content eases in; the like's heart springs. The harness has `--swipe`. **Checked**: `check-shell` (953), `check-checkin-flow` (448), `check-timeprojgame` (223), `check-checkin`, `check-home`, `check-trackers`, `check-friends`, `check-controls` (322), `npm run build`; shots and `--motion` frames on a phone in both themes. `check-tokens` fails only on `src/constants/schemes 2.js`, an untracked duplicate the sync made. **Not checked**: an iPhone itself (the swipe and the springs were seen only in headless Chromium), desktop frames of the leaving card, the iOS app (unchanged: its tab bar is the system's). |
| 2026-12-29 | claude/rules-sheet | D-34, the Rules sheet (web) | An Atmosphere Group's Rules sheet, after the owner found its Move up, Move down and Remove were bare words that didn't look like buttons. It is three pages now: the rules, each row opening its editor with nothing under it; Change the order, a button under two rules or more, with Check-ins' round up and down buttons, whose moves stay on the device until one Save; and the editor, which holds Remove this rule. `groupStore.js#setRuleOrder` over `atgroups.js#orderRules` takes the place of `moveRule` and `reorderRules`: a put for each rule whose number changes, and the roster read again when a save stops half way, which Save can then finish. The harness's `--writes` lists what is written as a group too. **Checked**: `check-atgroups` (the new store action against a fake host), `check-groups`, `check-spaces`, `check-shell`, `check-preview-social`, `check-tokens`, the build; the harness on every page in both themes and sizes with axe, a Tab walk of the order page, four rules with a title at its 64 characters, twelve rules, a 360px phone, a short window and text at twice its size, a save refused at each of its writes and pressed again, rules changing under each page, and a save read from `--writes`. **Not checked**: a real group host. Left for the owner: the other bare words in Run the group (Members' Roles and Remove, Sign out as the group, Take back). |
| 2026-12-28 | claude/ios-spaces-groups | P13.4, P14.4 (built and run), D-34 on iOS | The iOS app on `acf0bef2`: private spaces in the live form and Atmosphere Groups (iOS spec 13 §6.10; rulings C-290 to C-302), and the first Xcode build of D-36 and D-37, with what it found mended (the emoji sheet's search, Return in a sheet over New tracker, the status bar over a pale colour, emoji in a tinted widget). **Checked**, on 28 and 29 December 2026: the package (6,035 tests), `TrackerTests` (1,026) and `TrackerUITests` (347) on an iPhone 17 and an iPad Air 11, where one interface test failed by its own typing and was mended; every web check; an unsigned release archive. **Not checked**: a device, a real account, a real group host. On the web, `check-sync`'s clock case no longer depends on how fast it runs, and `docs/ios/web-faults.md` has what the port found and left (AA to AU). Next: the owner's list in `docs/ios/README.md`. |
| 2026-12-28 | claude/friendly-hypatia-bmkxxo | P14.4 (written, not built) | Emoji and any colour in the iOS app. TrackerKit: a hex's roles (`CustomColor`, held to `customColor.js` by `custom-colours.json`), the emoji tables and rules (`tracker-marks.json`), the form's and first run's emoji; 5,572 tests on Linux, all passing but the four Linux-only `TypedNumberTests` checks. The app (every row, tile, card and widget, the two sheets, New tracker's "Pick an emoji") and its tests were only parsed: nothing was built with Xcode, so P14.4 stays unticked. The web's two sheets now take their words and rules from `src/utils/pickers.js` (no behaviour changed; `check-glyphs` asserts it), which is what the Swift is held to. The iOS app's two web-writes fixtures were pressed through the harness again. iOS rulings C-285 to C-289, owner question I-135 (the system colour picker or a field of our own). CLAUDE.md's `ios/` and `docs/ios/` bullets now describe the app as built. **Merged with main** (#192 and #193) the same day: Bluesky follows and blocks had taken D-36, Phase 13, spec §10.38 and iOS rulings C-283 and C-284, so this was renumbered first to D-37, Phase 14, §10.39 and C-285 to C-289 (commits before that name the old numbers). After the merge: the 39 check scripts, the token check, the lexicon lint and the build pass; the harness's `colours` and `bluesky` variants draw; TrackerKit has 5,615 tests on Linux, all passing but the four Linux-only ones; the app was only parsed. |
| 2026-12-28 | claude/friendly-hypatia-bmkxxo | P14.1 to P14.3, D-37 | Emoji and any colour, from the owner's mock-up. A tracker's mark is its emoji everywhere (a stand-in from its name or kind until one is picked; nothing written for old trackers, and settings never ask); New tracker asks for one ("Pick an emoji"). A colour can be a hex in `color` (no lexicon change): its roles are derived and checked over a 7,102-colour sweep in both themes, and about a quarter of colours are drawn a shade darker or lighter so words read. A legacy hex now draws as itself, not its nearest label. Found on the way: a form submitted in a sheet also submitted the page's form behind it (React carries submit through a portal), fixed in `ui/Sheet`; a caller's `kind` could beat a project's substrate when picking a glyph, fixed in `glyphNameFor`. Verified: every check script, `check-tokens`, `check-controls`, the build, the harness in both themes and sizes (`--variant colours`), axe and a Tab walk on both sheets, a create and a save read from `--writes`. TrackerKit's tests on Linux: the token and preview-world tests are green again; `LexiconFixtureTests#item1EveryFile` fails as it did before this work (it expects 27 lexicon files; there are 28 since the spaces change of 2026-12-27) and `TypedNumberTests#groupedAsItsLanguageGroups` is the documented Linux-only one. Not done: the iOS port (P14.4), skin tones, and no artboard exists for any of it (spec §10.39). |
| 2026-12-28 | claude/happy-hypatia-j40z0q | P13.4 (D-36) | iOS counts your Bluesky follows and blocks too, over the same setting: first run's profile step, the Settings row and sheet, Blocked accounts, the toasts, and the AppView reads through sql/032's views. A spec of its own, `docs/ios/port/27-bluesky-graph.md`. **Checked** on Linux: TrackerKit's tests, and the preview's worlds against the web's. **Not checked**: the app target, only parsed, over a `main` whose app was built and tested on a Mac the day before (#192). In the web, Try again in the settings sheet asks again when the AppView couldn't say (`useBskyGraph.js`): it did nothing. Next: P13.3. |
| 2026-12-27 | claude/happy-hypatia-j40z0q | P13.1, P13.2 (D-36) | Your Bluesky follows and blocks count here, read live, once you say so in first run or Settings. **Built** as D-36 says; no new collection and no new scope. **Checked**: `check-bsky-graph` (new), the consumer's bench, `sql/032` in PGlite over `001` to `031`, the harness's `bluesky` variant in both themes and sizes with `--axe`, and the subscription by account against two live Jetstream hosts (nothing before the hello; one quiet account brought nothing; an empty list is everyone, so the consumer never sends one). **Not checked**: the consumer against the real database, and a real account's lists end to end. Next: P13.3, then P13.4. |
| 2026-12-27 | claude/keen-hawking-zpb19n | D-35, P12.1, P12.2 | New trackers start Public, and a health one (named for sleep, mood, weight and the like, in bpm or mmHg, or linked to Apple Health) has no default: whatever makes one asks. The account's default is read through `healthData.js#startsAs`; a stored record with no `visibility` still reads as Off your profile, so don't "fix" those reads. iOS's `first-run-writes.json` and `new-tracker-writes.json` hold what the web writes now: every run this changes was pressed through again (three of first run's, two of New tracker's). A web copy no longer carries another app's Apple Health link. Next: P12.3. CLAUDE.md was left alone; the words for it are in `docs/ios/claude-md-words.md`. |
| 2026-12-27 | claude/beautiful-sagan-gknrg3 | A sheet over the iOS keyboard | Owner's report (iOS 26 Safari, Add a book): with a sheet's field focused the page showed, undimmed, between the sheet and the keys. Cause, read in WebKit's source: the keyboard never resizes the layout viewport, the sheet's fixed layer ends where the keyboard's cover begins, and with the content inset fill on (iOS 26) `RenderLayerCompositor::viewportConstrainedSublayers` gives every fixed layer a clipping layer at that edge while the page is drawn on under the glass (keyboard, its bar, Safari's pill). So nothing fixed can cover it, a bleed on the sheet included. Fix: a fill beside the layer in the sheet's portal, `position: absolute` (page content), kept where the layer ends (`ui/useKeyboardFill.js`, rules in `utils/keyboardFill.js`, `ui/Sheet.module.css`): the scrim's dimness across the page, the sheet's surface under the sheet, on from the moment a keyboard field takes focus, a screen tall, past the page's end (a screen at most) only once the keyboard is measured up; iOS only (`@supports (-webkit-touch-callout: none)`), a Dialog has none. Checks: `check-shell` (the fill's rules), `check-tokens`, the build, and `check-controls` 322, which now simulates that keyboard on the gallery's sheet (the layer pushed up 340px and clipped, a faked `visualViewport`, the iOS-only rules copied out of their `@supports`: on at focus with the page no longer, where the layer ends and down to the screen's bottom, following a scroll, a screen past the page's end at the most, gone with the keyboard and on close; never on off iOS or under a dialog; with the fill switched off, 8 of them fail); shot before and after in both themes and at a tablet's width, and the harness's Add a book unchanged in both themes. **Not run on iOS**: what WebKit paints, and the timing of `visualViewport`'s events as the keyboard rises, need an iPhone (Safari and the home-screen app, a long page and a short one, both themes). Open: on iOS the scroll lock doesn't hold with the keyboard up, and at a page's end the fill gives the page behind up to a screen more to drag; `hooks/useKeyboardInset.js` is still unused. |
| 2026-12-27 | claude/pensive-hamilton-9jkfgd | D-33 | A sign-in asks for the published permission set `app.ethogram.authFull` in place of 23 collections (word by word again when a host refuses it, `scopes.askInTurn`), and for Bookhive's and Popfeed's records, so a first book or film needs no second trip. |
| 2026-12-27 | #183, claude/pensive-hamilton-9jkfgd | P11.4 (part) | The iOS branch merged into `main` (the web and the backend deployed with it), then `sql/028` on the live database after its five questions (`docs/SETUP.md` §1). The policy says what the app and the server delete; the consumer's four lines wait for the consumer. Next: `docs/ios/README.md`, "Yours to do, in order", 4 and 6. |
| 2026-12-27 | claude/pensive-hamilton-9jkfgd | D-34 | Private spaces and Atmosphere Groups brought from `claude/wonderful-pascal-hkl3yd` onto main, as `app.ethogram.*`, with what main had gained since. **Backend**: every read of someone else's host goes through `lib/hosts.js` (public https only) with a time limit; a sign-in as a group is kept by its own sign-in alone (`sessionStore.whileSigningIn`) and given back on sign-out and on Delete account; sign-in asks for the published set `org.atgrp.authParticipate`, with a plain form to fall back on; `sql/031` teaches account deletion and the sweep about 029's and 030's tables. **Web**: `listSpaces` is asked per type (the reference server refuses one of every type), an old build's alpha addresses are dropped from the cache, and a device forgets an account's groups with the account. **Checked**: every bench (the fakes speak the live format now), the published `org.atgrp.*` definitions compared with what the app sends, and pds.atpota.to and bsky.social both answering the spaces methods. **Not checked**: a private space or a group with a real signed-in account; the iOS app, which still speaks the alpha (its exporter reads the sample account in that form). |
| 2026-12-27 | claude/ios-app-build | D-14 | The iOS app's Apple identities moved from `to.atpota.tracker` to `app.ethogram` before anything was registered (the owner): the bundle ids, App Group, URL scheme, product ids (`backend/lib/appstore.js` too), Handoff types and Health keys. Next: the README's Mac step, and `NATIVE_REDIRECT_URIS=app.ethogram://oauth/callback` when the app's sign-in is turned on. |
| 2026-12-27 | claude/ios-app-build | D-14 | The rename finished in TrackerKit's tests and the iOS specs, each new value worked out by the web's JS (`docs/ios/README.md`, the session log); `DeleteAccount.jsx`'s comment says Ethogram. The lexicons are as they are to be published: the space declarations have a `title` where they had `name`, the descriptions lose their dashes, and `scripts/publish-lexicons.mjs` writes them to the brand account. TrackerKit runs on Linux with 4 issues in 5,516 tests, all of them Linux's own. All 36 check scripts, the backend's and the consumer's, the lexicon lint and `check-tokens` pass, and the iOS exporters write nothing. Next: build the iOS app on a Mac and run its tests, which nothing has done since the rename. |
| 2026-12-27 | claude/pensive-hamilton-9jkfgd | D-14 | The owner named the app: **Ethogram**, at ethogram.app. `constants/app.js#APP_NAME`, the backend's `client_name`, `Sidebar.jsx`'s default, the check scripts and the docs that quoted the placeholder. `POLICY_DATE` moved on, since the legal pages say the name. The lexicons moved from `to.atpota.tracker.*` to `app.ethogram.*` with no migration (no users yet); a deterministic rkey hashes the record's address, so every one changed, and `check-preview-social`'s digests were re-taken after checking the fakes differ only in the names, those hashes and the order they sort in. `api.ethogram.app` is the backend (`docs/SETUP.md` "The domain"). Left for the iOS build's branch: `ios/` and `docs/ios/`. The Apple bundle id, App Group, URL scheme and product ids stay `to.atpota.tracker`. |
| 2026-12-26 | claude/ios-app-build | P11.1 to P11.3 | Delete account on the web, iOS, the backend, `sql/028` and the consumer (D-32), checked against fakes only: nothing of it is deployed. Next: P11.4, the owner's. For whoever adds a collection, a storage key or a table: architecture rule 17. |
| 2026-12-17 | #176, claude/charming-mendel-3ce2m9 | Scroll edges (spec §5, §10.35) | Owner's ask: where a page runs on under a bar or a box scrolls, content stopped at a hard cut and nothing said there was more (New tracker's kinds under Create it, the first sighting). `ui/ScrollFoot.jsx` (a bar the page runs on under: a 32px fade rising from its top edge in its own background while content is hidden under it, measured from the element before it; with `hint`, the arrow: a 44px round button that rises half a second after a step opens with more than 16px hidden, bobs twice, goes at the first scroll and scrolls the page on when pressed) on New tracker, Start something together and first run (with the arrow, keyed to the step), the check-in summary, Edit profile, a tracker's and a challenge's foot, Groups' Start, the sticky Saves of a check-in's setup and a tracker's settings, the landing's foot and the public bar. `ui/scrollEdges.js` (measured, written only when the answer changes): `useScrollEdges` puts a mask on a box that scrolls itself (base.css, `--edge-start`/`--edge-end` registered so they ease) on every Sheet's body (ReportSheet's own fade and hairline retired for it), the Inspector's, Ledger, the Friends groups row and a game's scorecards; TabBar fades `<main>` into its top edge (above the running clock) unless a page's own bar is fading. Tokens `--fade-edge` 24px, `--fade-foot` 32px. Every fade and the arrow lift while keyboard focus is on the page (§8). Gallery: Shell's Scroll edges. Checks: every `check-*.mjs` passes, check-controls 277, check-tokens (only the two `#747` street-address hits in `constants/legal.js`, there before), the build; the harness in both sizes and themes (New tracker both pages, a check-in's setup, Edit profile, a tracker's page and settings, Friends, the log sheet, a book's sheet, first run, Start something together), `--axe --focus-walk` on six of them clean (0 WCAG, no covered stop; axe's color-contrast "to review" on text under a bar, as before); in a browser, the arrow's press scrolled its box by 60% without taking focus, a box at its end dropped its fade, a row scrolled sideways gained its start fade. Open: the sidebar and the drop-down popups don't fade (a mask would cut what they draw outside themselves). |
| 2026-12-17 | #176, claude/charming-mendel-3ce2m9 | D-31, P10.1 to P10.3 | Written as D-30 and §10.33, renumbered D-31 and §10.34 when P9.2 (#177) landed first with both; the harness's `library` and `pace` variants each make a Books and a Films, so `library` refuses `pace`, and a tracker named Films (pace's, 🎬) now wears the film glyph. Owner: track books and films in the apps people keep them in, "separate book and movie trackers ... with a nicely designed form", no TMDB at first. The study is `docs/books-and-films.md`. **Books** keeps the shelf in Bookhive (`buzz.bookhive.book`), **Films** the diary and watchlist in Popfeed (`social.popfeed.feed.log`, `…review`, `…listItem`, `…list`): each a connected number tracker whose connection is fixed, so goals, streaks, metrics, challenges and XP are any connected tracker's, and no lexicon, SQL or consumer change. Their records are written over the network (never the outbox): read, change only what the sheet edits, keep every field this app doesn't know, `swapRecord`, roll back a create when a later write fails; find before create; never an invented `hiveId`. A film is found through Wikidata's SPARQL (TMDB and IMDb ids, no key), so no posters. Fixed on the way: the count after a read was handed whole rows (`{ uri, cid, value }`) and counted nothing, so it took every day away (`syncLibraryCount` maps to values; `check-library` asserts it); a bare `YYYY-MM-DD` was read as UTC midnight, a day early west of Greenwich; the sheet's scroll padding (`ui/Sheet.module.css`) so a ring under focus clears the foot, for every sheet. Harness: `--variant library` (a shelf of 12, a diary of 9 and a watchlist of 3; `detail:Books`, `detail:Films`), Bookhive's search and Wikidata answered by fakes. Checks: check-library 119, check-controls 277 (the stars), every other `check-*.mjs` passes (check-glyphs and check-preview-social learned the two trackers and the lazy sheet), check-tokens but for `legal.js`'s street number, which was there before; axe and the focus walk clean on both pages and both sheets in both themes and sizes. Open: spec §10.34. |
| 2026-12-17 | claude/friendly-cori-dbd6al | P9.3, D-30 | The owner's follow-up to P9.2: "fix these things and test the new system … sometimes you don't know all the checkpoints up front". **Fixed**: the goal form keeps a reach's `cadence` while it reads the same (`goalForm.js#keptShape`, `reachShape`; Water's daily cadence survives an edit). **Counting from a date**: `goal.countFrom` (`'start'` or absent, on the five `#goal` copies) on a total or a count with a plan; the engine counts from the plan's start (`goals.js#countFromDay`), the head says "Since 9 Oct", settings' Counts (Everything, From a date). **Start again** on a plan whose date has gone by, or a total or a count met: the same plan moved on (`goalPace.js#restartedGoal`, `startAgainGoal`: from the day after its date when that went by within the month, whole months kept, a checkpoint never past the date), counting from the new start, saved at once with Undo, the dates it would run between beside it (`startAgainWords`). **Checkpoints as you go**: dated without By when (the line runs to the last), Add from the page once none is ahead (`?add=checkpoint`, used once), a missed one re-anchoring the line, marked when before the start or out of order. **A checkpoint reached toasts** (`completions.js`' `checkpoint` events; an edit to the goal is a new baseline, `goalSignature`, so Undo of Start again or a lower target celebrates nothing). **Pace in a few words** on Trackers' rows, board tiles, Home's rows, the check-in's card and its summary (`paceShort`, `paceReading`'s `line`: "past 31 Dec" alone only after "of 24 books"). Also: At this rate shown only where it agrees with the pace's words; a challenge on pace whose rate falls short says just "On pace."; a count's rate keeps its place ("1.1 runs a day", `groups.js#challengeFigure`); the lot reads in weeks or months ("4 books in 6 months"); the auto-share latch keys on a start only when the goal counts from it; a time limit's hours cap by its Each; `kept.js#paceFor` spreads a count as a sum, none for a count in all; the presets due in a year are a plan from today ("Read 24 books in a year"), Run 100 km a month's total. Harness: `--variant pace` adds Films (counting from its start, its date gone by), Books and Sketchbook in the evening check-in. Verified by a workflow (two test writers, an adversarial review, a verifier; 8 of 9 findings real and fixed, the ninth specified wording). The harness caught `CheckinDone.jsx` reading `partsState` out of scope (the summary crashed), fixed. Checks: check-goal-pace 405, check-trackers 848, check-tracker-form 1436, check-tracker-models 1631, check-checkin-flow 415, check-social-models 470, check-timeprojgame 203, check-home 60, check-glyphs 32, check-preview-social 96, and every other check script passes; `--all --variant pace` and `--all` land every route. Left: "1 books" (a free-text unit is never singular, older than this); the board tile's title can break mid-word (`Tile.module.css`, older). |
| 2026-12-17 | claude/friendly-cori-dbd6al | P9.2, D-30 | Pace toward a goal, asked for as "see projections, see if you're on target" with "a way to add a milestone towards your goal that might help impact the projections". **The record**: the shared `#goal` gains `startDate` and `checkpoints` (at most 12 `#checkpoint`: `value`, `date?`, `name?`), byte-identical on the five copies (`validate-lexicons.js` checks it, and that the challenge's `#goal` carries none). **The model** (`utils/goalPace.js`, pure; `check-goal-pace` 165): which reach goals build over time (a total in all, a count, a latest reading; not an average, a total per period, a per-day reading unless it comes down, a workout's moving time), the plan from where the goal stood on its start day through the dated checkpoints to the deadline (`goals.js#goalSeriesDays`), on pace or behind by how much, At this rate once a tenth of the plan has gone, To get there, each checkpoint's state, the bar's mark, the challenge's words; `mapGoalFigures` moves the checkpoints with the goal's other figures (a connection, a measure). **Settings**: By when and Checkpoints under the amount (`settings/GoalPlanFields.jsx`; New tracker's goal step too), Add a checkpoint starting halfway, Remove with Undo, a checkpoint past the goal or after By when marked and blocking Save ("Fix the marked checkpoint to save"); the goal's words end "by 27 Dec". **The page**: a number tracker's head says "9 books to go, on pace for 27 Dec." and marks the bar (`ProgressBar`'s `mark`, through `SolidHero`); Pace and Checkpoints after the metric tiles, the inspector too (`TrackerBody.jsx#GoalPlan`, `trackerPage.js#goalPlanSections`). **Challenges**: the dead `challengeView.js#paceLine` is rewritten and drawn under your figure and on Home's card ("Behind the pace, 3.7 km a day reaches 100 km."); `pace.js`'s unused `targetPace` and `targetPaceForTracker` are gone. Harness: `--variant pace` (Books, Sketchbook, Autumn kilometres with a target), named shots. Checks: check-goal-pace, check-social-models, check-tracker-form, check-tracker-models, check-trackers, check-home, check-checkin, check-checkin-flow, check-metrics, check-units, check-groups and the rest pass; `--all --variant pace` lands every route; check-controls 268; axe clean on the new screens in both themes and sizes. check-tokens' two failures are older (`constants/legal.js`). Found, not fixed (older than this): `goalForm.js#goalFromForm` drops a reach goal's `cadence`, so editing such a goal in settings loses it (a counter's daily cadence, Water's); a counter's reading never takes a date, whatever its cadence. Open: spec §10.33. |
| 2026-12-16 | claude/relaxed-mayer-tzi771 | Boot reveal after an update (spec §3.5, §10.5) | The launch update gate's reload no longer shows: the old build leaves a mark (`tracker-update-reveal`: when, and whether "Updating the app" was up), and the build it loads takes it at start, says the words from its first frame (until sealed, `CARRY_MS` 4s) and wants a reveal (`updateGate.js#wantsUpdateReveal`; a hold that gives up wants one too, without the words). `app/useBootReveal.js` keeps the drawn phase booting (`gate.js#drawnPhase`) while the words fade and their line closes (`html[data-reveal]`, `SyncStatus.module.css`) and the next screen's code loads (`screens.jsx#whenScreenReady`, 2s at most), then `viewTransitions.js#revealTransition` (kind `reveal`) crossfades the boot screen into the app as it settles 8px over `--dur-reveal` (480ms), the seal inside `flushSync`, the tab bar and sidebar holding still; `mix-blend-mode: plus-lighter` keeps a shape both share solid mid-fade. Reduced motion or no View Transitions: the app at once, sealed in a layout effect so carried words never paint. Harness: `--updating reload` (the fake worker takes control, the run fails if the app still says the words; `-carried-` and, with `--motion`, `-reveal-<ms>ms-` frames). `check-shell` 870 after merging main (+26). Shot: Home, Trackers, You and a tracker on both sizes and themes, and the landing signed out. `check-tokens` fails twice on `#747` in `constants/legal.js`, as on main. Not tried on an installed iPhone or Android app. |
| 2026-12-16 | claude/nifty-goldberg-sf439k | P9.1, D-29 | Sign-in and accounts on anisota's pattern. **Sign in** is steps (`screens/auth/SignIn.jsx`, `AuthFrame`'s `step`: each step's h1 takes the focus, the steps slide): Welcome back (the device's accounts, a press signing back in at its host or switching to one still signed in here, Edit's Forget, Use another account), the handle (Continue looks it up: `services/identityService.js#resolveSignInIdentity` over the public AppView, the DID document and the PDS's protected-resource metadata; no such handle under the field; a failed lookup offers Continue anyway), Is this you? (the face, "Continue at bsky.social" with an arrow, "You sign in on bsky.social’s own page, then come straight back.", Not you?), signing in by the DID. **Accounts** sheet (`screens/accounts/`, `app/overlays.js#openAccounts`, the Accounts row in You and Settings, "2 signed in"): the account you're in, the others signed in here (a press switches and reloads; changes that couldn't sync ask first), Signed out (sign back in), Add an account (the same lookup; "Switch to @…" for one signed in here), Edit's Sign out (another account: its snapshot, check-in times and spaces cache go; a clock only this device has asks twice) and Forget. **Client**: a token per DID with the active pointer as before, plus the device's list (`utils/accounts.js`, `tracker-accounts`, public fields only, twelve kept), `accounts()`, `switchTo`, `checkAccounts`, `signOutAccount`, `forgetAccount`, `updateProfiles`, `nextAccount`; `signOut()` carries on as the next account signed in here (Sign out's question says "You’ll carry on as @…", and the push subscription stays); a session refused at launch stays listed, signed out, and isn't the current account. No backend change (the BFF already kept sessions per DID; its login takes a DID). The privacy page's On your device names the list (`POLICY_DATE` December 16, 2026); the iOS specs (03 §2.2a, 11 §11.1, 13 §11.2 and §12.10) carry the change. Harness: `--accounts` (Mira signed in, Jonas signed out; a switch's document stays hers), the round trip's Continue at bsky.social, `socialNet` answers the PDS's protected-resource metadata. Checks: check-shell 844 (the identity and accounts models, the client's several accounts against a fake backend, the Accounts overlay), check-you, check-welcome, check-preview-social (the fifth lazy module), check-controls 268, axe and the focus walk clean on every new step. check-tokens' two failures are older (a postal address's "#747" in `constants/legal.js`). Open: spec §10.32. |
| 2026-12-16 | claude/nifty-goldberg-sf439k | P9.1 review | The owner's notes on P9.1. **The Atmosphere**: the interface calls the network the Atmosphere and an account on it an Atmosphere account, never atproto or AT Protocol (spec §7): the sign-in's lede ("Use your Bluesky account, or any Atmosphere account.") and "New to the Atmosphere?", Create an account, the landing, the spaces' alpha line, the share cards and invite (`shareText.js`, `shareBoard.js`'s tagline) and the legal pages, which name the protocol once; Agent access's instructions, written for an agent, keep the protocol's words. The iOS specs (00, 01, 06, 11, 13, 25) carry the quotes. **A lit row**: `ui/ListRow`'s rules give way either side of the current row, the hovered one and the focused one, so a rounded fill or ring never meets a straight line (the Accounts sheet's account you're in, the leaderboard's You, Settings' focus). Checks: check-social-models, check-sharing, check-shell, check-welcome, check-spaces, check-you, check-controls 268. |
| 2026-12-14 | claude/account-email-scope | Email through Resend | The backend sends through Resend's HTTP API with no package (`backend/lib/email-send.js`: config, composing with footer, postal address and RFC 8058 one-click unsubscribe headers, HMAC-signed unsubscribe links, only our own links clickable). `lib/email-runs.js`: a daily digest of in-app notifications per opted-in, confirmed account (`/email/notify`, a daily `crons` entry at 14:00 UTC; leaves out blocked accounts; `notify_sent_until` from `sql/028_email_sending.sql` so nothing is sent twice) and a hand-run newsletter (`/email/newsletter`, `EMAIL_ADMIN_SECRET`, dry run by default, idempotent per issue). `/email/unsubscribe` shows a button, then turns the choice off. Privacy policy names Resend and the daily digest. `check-oauth-scopes.mjs` 112 checks. `sql/028` applied Dec 14; two email secrets set on Vercel. **Was on hold** for the name and domain; with Ethogram and ethogram.app (Dec 27) it sends from `updates.ethogram.app`, and the Resend key and From address are left (docs/SETUP.md §9a). |
| 2026-12-14 | claude/account-email-scope | Sign-in asks for the account's email | `account:email` (read only) joins the base scope (`backend/lib/scopes.js#EMAIL_SCOPE`, `allowsEmail`, `describeGrant().email`). The callback reads the address and `emailConfirmed` from `getSession` and keeps it in `trackerapp_account_emails` (`sql/027_account_email.sql`, private; `lib/account-email.js`, fails soft). Two opt-ins beside it, the newsletter and email notifications, both off until chosen: Settings rows "Email newsletter" and "Email notifications" (shown only once an address is kept; `hooks/useEmailChoices.js`, `services/emailService.js`, `GET`/`POST /account/email`). Privacy policy updated (what's kept, why, the opt-ins, how long, deleting it). `check-oauth-scopes.mjs` 76 checks. Open: `sql/027` to apply; nothing sends email yet (no sender chosen). |
| 2026-12-14 | claude/vigilant-volta-dyvqc9 | SQL applied | The leaderboard's rebuild, section 3 of `sql/025_units.sql`, is applied on the shared project (migration `trackerapp_025_units_leaderboard`), so every AppView migration through `026` is in place. Checked live: the dimension rule, the newest-participant dedupe, the allowlist and `score`; the four indexes; SELECT for anon and authenticated; nothing depends on the matview. Docs only. |
| 2026-12-14 | claude/completion-motion | Motion polish (spec §3.5) | A one-tap toggle on a row (`ui/TrackerRow`) or a tile (`ui/Tile`) turning done pops and draws its check in, once (`ui/useJustDone.js`; nothing on first draw, reload or undo). `ui/ProgressBar`'s fill moves to a new value. A dismissed toast fades out over `--dur-fade` before it is taken out (`toastStore.js#LEAVE_MS`, inert meanwhile; `toastShowing` is false at once). Reduced motion: no pop, the check fades, the fill jumps. `check-shell.mjs` covers the leaving toast. Not shot in the harness here (no browser in this environment): check on a device. A menu fades out as it closes (`ui/Menu.jsx` LEAVE_MS, inert and `aria-expanded` false at once), and the check-in's undo strip settles each new answer in (keyed by its words) with its buttons fading in. Open: a project step's native checkbox has no tick animation. |
| 2026-12-13 | #163, claude/vigilant-volta-dyvqc9 | merge main; SQL applied | Merged main (#165's iOS specs, #166's granular scopes) into #163. `…entryPart` and `…folderPart` are record lexicons written only into the personal space, so the base scope never asks a `repo:` grant for them: `backend/lib/scopes.js#SPACE_ONLY_COLLECTIONS`, and `check-oauth-scopes` asserts the two lists cover the record lexicons between them, that the personal space declares both and no group space does, and that neither the base, the metadata nor a step-up grants them. Applied on the shared project: `025_units.sql`'s columns (`trackerapp_025_units_columns`) and `026_routes.sql`. The leaderboard's rebuild, section 3 of `025_units.sql`, is not: it was rewritten over the live board (`trackerapp_025_review_fixes`, from a branch never merged: the newest-participant dedupe, the allowlist and `score`) and passed a rolled-back dry run, but its DROP waits on an approval this session couldn't get, so it is run in the SQL editor. `026` re-creates `trackerapp_feed_entries` so it carries `route`; the harness's fake board carries `score`. `docs/SETUP.md` §1 says what is applied. |
| 2026-12-13 | claude/narrow-oauth-scopes | Granular OAuth scopes, step-up access | Sign-in drops `transition:generic` for `repo:<nsid>` per record lexicon, `blob:image/*` and Bluesky posts (create and update) (`backend/lib/scopes.js`). Writing another app's lexicon is asked for when needed (`POST /oauth/step-up`, `hooks/useWriteAccess.js`); new NSIDs are registered (`sql/025`, `lib/scope-registry.js`) so the per-request client metadata declares them. `/oauth/session` returns `grants` and reads the profile from the public AppView; the proxy and upload answer 403 `SCOPE_MISSING`. `check-oauth-scopes.mjs`. Open: no screen writes another app's records yet, so nothing calls `useWriteAccess`; a "disconnect" for connected collections (`sql/025_oauth_scopes.sql` is applied). |
| 2026-11-05 | #163, claude/vigilant-volta-dyvqc9 | Phase 8 final review | A review of the whole PR after each item's own verification, then a hardening of the private parts it turned up, each step a workflow with adversarial skeptics running the real store against a fake PDS with two devices. The review (five lenses: features together, the leak rule across all three parts, the docs, code health and size, deploy readiness; each finding reproduced by a skeptic) confirmed 16 findings, fixed: a workout's clone takes only the metrics its columns can read; Private spaces and a tracker's Export count private routes; three one-function imports no longer pull lazy screens' models into the entry chunk (920 to 883 kB); one table of duration unit words; dead code; SETUP's order and spaces steps; the docs. Its own fix for an orphaned part (a sweep deleting a part whose entry a read found gone) lost values, so the private-part writes were rebuilt until no probe or fuzz sequence could lose one: no sweep of rows' parts and no blind part delete (a part is deleted only where it is held; an orphan is kept, Known gaps); the drain sends a part only after its entry's, tracker's or folder's queued writes (`drainOrder`); each entry or folder op and its part op queued in one outbox transaction under one per-tab lock with the drain's snapshot; a part op keeps `versions` tagged by the write each rode with, so a refusal removes only its own (`partDecision`); a write that may have landed (not queued by this page, or unanswered) is never undone as if it hadn't (`mayHaveLanded`); after a refusal nothing is written from a part this device can't see (`partsAt` cleared, `holdSentPart`, `_partsDecidedAway`, `unholdDroppedPart`, `_partsDropped`); the area sweep counts a folder with a queued delete as present and keeps the part of an area deleted here for its Undo. `check-spaces` 255 to 357, every case for a probe that once lost a value, each fix mutation-tested. Verified: every check, check-tokens, check-controls, the backend's check, the consumer and MCP sources; the whole route table (304) and the spaces shots (29) identical at a678ba6, the phone light table (76) identical at dd148d8; a fuzz of 7200 sequences (edits, clears, flips of two private columns, deletes and Undo, area moves, relaunches, sign-outs, closes mid-request, lost replies, 503s and refusals) lost one value, traced and fixed, then 2628 sequences (that seed, the 26 an earlier round lost, 2600 fresh) lost none. Open: Known gaps (Phase 8's final review) and spec §10.26 to §10.31. |
| 2026-11-04 | #163, claude/vigilant-volta-dyvqc9 | P8.6 | Routes, built as one workflow (the core in four steps after two container restarts stopped it, then seven builders on disjoint files: the store, settings, drawing, import, broadcast and the server, the harness, the docs; an integration pass, five reviews by lens, four fixers, then two rounds of four read-only verifiers). The core: `routes` (`#routeSettings`) on the dataset lexicon, `route` (`#route`) on the entry and the part, `tid.js#tidFrom`, the pure `utils/route.js` (`check-routes`) and the route split in `fieldPrivacy.js`. Then the Routes choice in a workout's settings, `trackerStore#importWorkouts`, `RouteLine` and `RouteFigure`, the import sheet over a Web Worker (`check-workout-import`), public routes on the Friends card, Activity and the summary's OG card, `sql/026_routes.sql` and the consumer's mapping, `--variant routes` and `--upload`, and `docs/design/companion-app.md`. An integration pass applied the builders' handoffs (a workout found in a file of another sport reads its own pace or speed; yesterday's evening check-in in `--variant routes` answers Running with its routed run, so the summary and its post's card are shot). Fixes after the reviews (14 findings, 4 major or worse): the public trim no longer trusts the file's first and last points (points at 0,0 dropped, points read in time order, a stray fix cut off by an impossible hop at either end dropped before the trim, and the check after it tested against the first and last ten points and thirty seconds, not one fix; on the reviewer's commute files the stored lines now start 591 m from the door, not 0 m and 408 m); two imported workouts sharing a start are no longer read as a clock's double stop (`analytics.js#findSessionConflicts` skips form rows); a file that can't be read is announced; an imported workout answers that day's check-in, so its route reaches the summary and its post's OG card; the main-thread fallback refuses a file too big to parse without a worker. After the verifiers: re-importing a workout after its tracker's routes setting changed keeps the route where it was saved; the settings preview's board tile draws the route as the board does. Verified: the whole route table (304 shots) and the 29 spaces shots byte-identical to the P8.5 baseline (a workout without routes and every other tracker untouched); the privacy proof run with `--writes` (four sample files into Running, Public: every route `{ polyline, trimmed: 500 }`, decoded and measured 590 to 617 m from the original start and end; into Cycling, A private space: no route key in any public entry, the routes only in the parts; re-importing the same files writes the same rkeys and no new entries; `--spaces off` writes no route and says why; a friend's and a visitor's views carry public routes only; the OG URL carries the coarse public route and none for a private one); axe and a focus walk on settings, the import sheet and the page; every check (`check-routes` 817, `check-workout-import` 168, `check-private-fields` 2938, `check-spaces` 255), check-tokens, check-controls, the backend's check, the consumer and MCP sources. Deploy: `sql/026_routes.sql` before the consumer (`docs/SETUP.md`). Open: spec §10.31 (the 500 m trim and the 48-hour backfill rule were chosen in the build, and the words). |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.5, P8.7 | Workouts and their templates, built as one workflow ahead of P8.6, since P8.7 needs only P8.4 and P8.5 and its workout templates are what New tracker's sport step offers (the core first, then seven builders on disjoint files: New tracker and settings, the page, logging, the surfaces, the store and agents, the harness, the docs; an integration pass, four reviews by lens, four fixers, then two rounds of four read-only verifiers). The core: `entryMode` (generic, workout) and `sport` (run, ride, swim, walk, hike, row) on the dataset lexicon and the challenge's `#template`, the pure `utils/workout.js` (`check-workouts`), its hooks in `units.js`, `figures.js`, `duration.js` and `trackerMetrics.js`, the six workout presets, Bike maintenance and the Running and Cycling area templates. Spec §6 "Workouts", §7 "Workout words", §10.30; data-map §4.9 and §6.6a; the build spec §10; harness `--variant workouts`. Fixes after the reviews (10 findings, 5 major): a workout challenge matches only workouts of its sport; a sport change keeps a default metric the owner gave a target; a new workout's page and row say there is nothing yet once, not three times; a goal on Moving time is typed and printed as a time; New tracker's typed idea search reads as before for everything but a workout (`SEARCH_PRESETS`). After the verifiers: Start something together counts a workout in its sport's nouns, `check-journalboard` builds its rows the new way, the docs name Discover's tenth kind and a challenge's time words, and a Field in error with keyboard focus draws the focus outline beside its error ring (`ui/Field.module.css`; the moving-time error was the first to show it, an older gap in the primitive). Verified: the whole route table (304 shots) against the P8.4 baseline, 300 identical and the 4 that differ only New tracker's What kind (the tenth kind, the form's "Lifts, meals"), then the phone light half again after the Field fix; the data proof run with `--writes` (a run, a ride and a swim made through New tracker; 10.2 km and 52:10 stored as 10200000 and 3130; 6.34 mi and 8:14 /mi, yd and /100 yd on imperial; Duplicate and a challenge's clone keep `entryMode` and `sport`; the MCP server's `list_trackers` and `log_row`); axe and a focus walk on New tracker's workout steps, the log sheet and settings; every check (`check-workouts` 661, `check-metrics` 1040, `check-tracker-form` 1171), check-tokens, check-controls, the backend's check. Open: spec §10.30 (whether heart rate defaults private, and the words). |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.4 | Areas, built as one workflow (the core first, then seven builders on disjoint files: the store, the area page, Trackers and the word, a tracker's area choice, first run, the harness, the docs; an integration pass, four reviews by lens, four fixers, then two rounds of four read-only verifiers). The core: the new `to.atpota.tracker.folderPart` (`{ folder, members, createdAt, updatedAt? }`, the folder's rkey, `members` the area's whole order; it names its folder, never the reverse) declared in the personal space only, `constants/areaTemplates.js` (one template per first-run persona but Essentials, named for what it holds: Training to Games) and the pure `utils/areas.js` (`check-areas` 292: the join, the split by `privatePartSpace()`, the part's gate, the words, the templates' checklist, first run's areas). The UI says Area wherever it said folder; the record, the code, `?group=folder` and `/folder/*` keep "folder". Your own folder's permalink is the area page (`screens/area/`, through `RecordRoute`, a page further in from Trackers): the head and its reading line ("5 trackers and 1 challenge"), the trackers as Trackers draws them, the challenges with their standings, Edit (Move up, Move down, Remove with Undo, Add with Trackers' search), More (Edit details, Open on Trackers, Delete area with Undo), the empty state, and the lock line with `notEncrypted` for trackers kept in the personal space; someone else's opens their profile, and signed out it is the sign-in (D-22). Trackers grouped by area links each heading to its page; New area starts empty or from a template ("You have Water: it joins the area.") and opens the new area's page; first run makes one area per template two of its picks come from and says so in one line. Every members write goes through `setAreaMembers`' split (the folder gets the public members, the part the whole order when any is private); deleting an area deletes its part; enqueue refuses a folder naming a space URI and a part bound anywhere but the personal space. XP never counts a part. Nothing server side. Harness: `--variant areas` (with `--spaces`, Body holds Resting pulse through its part) and `area:<Name>`. Fixes after the reviews (20 findings, 5 major): Move up and Move down where the part is held but can't be read here; a tracker in your personal space offered the areas it may join, with its own line, and a group-space tracker refused with its reason; New area's Start from choices taking a tap; deleting or leaving a challenge taking it out of its areas; an area of challenges only no longer reading empty on Trackers; XP and Achievements counting areas, not a group's descriptor; the docs left P8.4 unticked until verified. Verified: the whole route table (304 shots) against the P8.3 baseline, 278 identical and the 14 that differ only the intended ones (the folder permalink drawing the area page, "Areas" in Achievements' XP line and a tracker's settings, Resting pulse's settings offering its areas); the data proof run with `--writes` (adding a space tracker writes only the part in the personal space with the area's rkey, a mixed add writes the folder without any space URI and then the part, removing it deletes the part, Delete area deletes both and Undo puts both back, a template writes its new trackers then the folder in the template's order, first run makes Training from two of its picks); axe and a focus walk on the area page, Edit and New area; every check, check-tokens, check-controls, the backend's check. Round one's leftovers were docs only (the part's delete rule, the plain area's raw write, the first-run gate counting a group's name). Open: Known gaps (P8.4's) and spec §10.29. |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.3 | Private fields, built as one workflow (the core first, then eight builders on disjoint files: the store, settings, logging, the broadcast surfaces, someone else's view and challenges, the MCP server and exports, the harness, the docs; an integration pass, five reviews by lens, five fixers, then two rounds of four read-only verifiers). The core: `#field.visibility` on the dataset lexicon (public, unlisted, private; absent = public), the new `to.atpota.tracker.entryPart` (same rkey as its entry, naming it, never the reverse) declared in the personal space only, and the pure `utils/fieldPrivacy.js` (`check-private-fields` 2698). A row with private values is two writes through the outbox: the public entry without them and the part in the personal space (`privatePartSpace()`); the owner's load joins them by rkey, so their screens, metrics, goals, exports and History read whole rows; deleting a row or a tracker deletes its parts; enqueue refuses a part bound anywhere but the personal space and an entry gaining a private value. Off your profile keeps a value in the public entry but off the broadcast surfaces (the Friends feeds and cards, Activity, public profiles, Bluesky posts, OG cards); a metric or a total is as private as its most private input, and a challenge can't count a private column (a joined one stops, with Join again). Where spaces don't work a private column's input is locked with its reason and nothing is written public. Goals, linked steps, celebrations, Export and Your data wait for the parts rather than read a row without them (`getPartsState`, `usePartsState`, `goalPartsHold`, `completionSnapshot`, `accountPartsHold`). Settings: Who can see it ends each column's card (only the chosen card speaks; A private space always carries `notEncrypted`), the moved notes ("The 15 rows already logged keep their …"), a metric's reading line, Sharing's line for columns that follow their tracker to Public, Private spaces listing the columns it keeps. The MCP server refuses a private column (`mcp/src/privacy.js`) and Agent access names it so an agent leaves it out. Nothing server side. Verified: the whole route table (292 shots) and the 29 spaces shots byte-identical to the P8.2 baseline; the privacy proof run, not read (every write path in `--writes`: 60 writes, no private value or space URI in any public one; the feed, a friend's view, a visitor's pages and posts carry none; `--spaces off` locks the input); axe 0 violations and the focus walk 0 problems over 558 stops; every check, check-tokens, check-controls, the backend's check. After the verifiers: the check-in summary's line carries `notEncrypted` when a column is kept; the column helpers moved from `WhoFields.jsx` into `trackerForm.js` (asserted); a locked input on the workout card takes the whole line on desktop too. Open: spec §10.28 (owner decisions) and Known gaps. |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.2 | Metrics on a tracker, built as one workflow: the core first (the `#metric` def, byte-identical on the number, time and dataset lexicons, which `validate-lexicons.js` now checks with `#goal` and `#cadence`; `utils/trackerMetrics.js`, frozen with `units.js` and `figures.js` once it was in), then builders on disjoint files, an integration pass, reviews by lens and fixers. A metric reads the value, a column, a total, a count of entries or a ratio of two columns (pace and speed: the total over the total, never a mean of ratios) over today, the Monday-start week, the month, the year or all time, with an optional target of its own, computed on record numbers and printed in the viewer's units; derived, never stored, and the main `goal` stays the only one Home, check-ins, challenges, linked steps and auto-share read. Tiles under a tracker's head (`MetricTiles.jsx` over `trackerPage.js#metricTiles`; someone else's and the public page read the owner's entries through `useRemoteEntries`), lines under a row in Trackers (`boardTiles.js#metricLines`, `ui/TrackerRow`'s `details`, and the settings preview's row draws them from the draft), and the Metrics section after Goal (`MetricsSection.jsx`, `MetricsEditor.jsx`, `utils/metricForm.js`, through the one Save). One fact, one place: a tile or a line repeating the head's or the row's figure is left out, and the page's own figures yield to a tile printing the same one. A metric whose column, total or category is gone is broken and kept; removing a column or a total names the metrics that stop counting. Duplicate and Track this too keep metrics, a challenge's template carries none, and connecting re-writes their targets on the amount. Nothing server side. A tracker with no metrics is untouched (the default fixture has none). The harness's `--variant metrics` (Run, Strength, Reading and a new form, Ride). Fixes after the reviews: the harness names only the trackers the metrics variant adds (Ride), so older variants' shots keep their `<collection>-<rkey>` names (checked against aa30204 over 13 variants × 16 targets: identical); a form's Best yields a column's line to a "most, all time" tile on that column (`trackerPage.js#formBests`, wired in `TrackerBody`), so Ride's Best reads only its moving time beside Longest ride; a form's duration column has a Unit select (min, h, s) in `FieldsEditor`, so Pace and Speed are offered on forms made in the app; a temperature never totals (no Total offered, a stored one broken: "A temperature doesn’t add up"); a target at or below zero fills its bar once met; How from a count to a Total (or back) drops a target typed for the other figure; Add a metric takes the next period or option rather than repeat the head, the row or a metric already in the list; the settings preview's row draws its metric lines; a tap on a row's lines opens it (no new focus stop). Verified in two rounds of four read-only verifiers (the whole route table against the aa30204 baseline, the metric shots on metric and imperial, axe and a focus walk on the editor, someone else's tracker and the public page, and every check): round one found P8.2 ticked before it was verified and someone else's entries read before the block answer came back (now `useRemoteEntries` waits for `useBlockedBy` to be known); round two only that the spec left out the section shown on another kind already holding metrics, the temperature rule and the harness's signed-out names carrying no variant, all now written down. `check-metrics` 718. Open: spec §10.27 and the category removal (Known gaps). Three container restarts stopped the workflow; each time the tree was committed and the run resumed from its journal. |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.1 | Units, built as one workflow (a map of every figure the app prints or takes, eleven builders on disjoint files, an integration pass, four reviews: data, coverage, the screens and a regression against a baseline of the whole route table, then fixes and a verifier). `utils/units.js` (seven dimensions, base units at fixed scales, Metric or Imperial from the device's region, a pin per tracker for its owner) and `utils/figures.js` + `figureHelpers.js`, the one adapter: every print is `measuredFigure(...) ?? <the old code>`, so a free-text tracker is untouched (the default route table is pixel-identical but for the new Units row). The Units row (`setUnits`); Measures and Unit in New tracker and How you log it, "Measure as …" offered from a typed unit, locked once logged; form columns and totals (`inferRollupDimension`); `cleanMeasure` on every create and update; challenges match on dimension and Track this too drops a pin; `sql/025_units.sql`, the consumer, `mcp/src/units.js` and the MCP `log`/`log_row` `unit`; CSV in the exporter's units; the harness's `--units` and `--variant measured`. After the verifier: a quick pick on a measured tracker reads its figure, since a stored label that is only a figure ("5 km") read kilometres to an imperial owner whose chips said miles (`figures.js#pickName`; a named pick keeps its name), and the How it will look preview reads pick names as the real card does. `check-units` 671. A container restart stopped the workflow in its verify step; it resumed from its journal. |
| 2026-11-02 | #163, claude/vigilant-volta-dyvqc9 | D-24 to D-28, Phase 8 | Docs only. The owner asked what tracker templates exist and for runs and rides with a map. Today there are 70 presets in 15 personas (42 number, 10 project, 9 form, 5 time, 3 notes, 1 game), first run's 15 ideas and the game scorecards; fitness is a daily km figure, there is no cycling, and nothing holds a place. Decided: D-24 (physical quantities stored in base units, Metric or Imperial per account, a unit pinned per tracker), D-25 (each viewer's units) and D-27 (every folder a system with a page; its name open). Written up for the owner: D-26 (one tracker with many figures; a visibility per field, private fields in a private part in the personal space) and D-28 (a workout kind with routes and a map; four questions). D-13 superseded in part. Phase 8 schedules them; P8.1 needs no open decision. |
| 2026-12-01 | claude/wonderful-pascal-hkl3yd | Atmosphere Groups: running a group, notifications, finding groups (D-34 follow-up) | **Run the group** is a list of rows, each a sheet (`screens/groups/GroupAdminSheets.jsx`): Roles (make, change and remove `org.atgrp.role` records; `utils/atgroups.js#ROLE_CAPABILITIES` names four permission sets and four narrow grants, other permissions kept; what you may give from group-host's `getGroup` where it answers; a held role and `member` can't go), Rules (add, edit, move, remove), Who can see it (the meta space's `publicRead`), Who can find it (the group's `org.atgrp.declaration`, the one public-repo write, allowed only for that record in `/groups/act` and asked as `repo:org.atgrp.declaration`), Who takes part in tracking (the tracker space's policy), Invites waiting with Take back, Delete the group; Turn down for an invite. **Notifications**: in-app rows for an invite, being let in and people waiting (`groupNotifications`, merged in `state/notificationStore.js`; no AppView needed), and invites by web push through the spaces beta's `notify` registration on your inbox (`backend/lib/space-notify.js`, `api/space-notify.js` at `/xrpc/*`, `sql/029`). **Finding groups**: the consumer indexes `org.atgrp.declaration` (`sql/030`), and Groups and challenges shows Find a group (`findGroupRows`). Also: checkbox rows pad a wrapped description; a role's holders count confirmed members only. Harness: the admin sheets work against the fake host, two declared groups (one with a members-only profile), declarations indexed under `--social`. Checks: every `check-*.mjs` passes (check-atgroups 24, check-you 33, check-shell 708, check-social-models 355), backend checks (push 38604, spaces 12, groups 7, three of them playing the PDS's side of the notify registration), check-tokens 520, check-controls 268, lexicons 25, the build, `--all` in both sizes and themes (288 shots, every route on its screen), the group screens with `--groups --group-session --social` in both sizes and themes (28 shots, no WCAG violations); axe clean on every new sheet, Notifications and Find a group in the shots taken (phone and desktop, light and dark); driven in the harness: make a role, add and move a rule, list the group, open a found group. Open: nothing ran against a real PDS or group host; the push reaches only browsers with a reminder subscription; whether a host grants `repo:org.atgrp.declaration` to a group session is unsettled; moderation stays out (D-34). |
| 2026-12-01 | claude/wonderful-pascal-hkl3yd | Spaces beta, Atmosphere Groups (D-34) | **Spaces beta** (`docs/SPACES.md`, "From the alpha"): URIs are `at:space/{authority}/{type}/{skey}[/…]` (`utils/spaceUri.js`, `isAtUri`; the backend's parser, the report endpoint, `nav.js` and `moderation.js` follow); the declarations say `title`; spaces are made and changed through `com.atproto.space.{createSpace,updateSpace,deleteSpace,getSpace}` with a policy (`personalspace` for the personal space, a `memberspace` that publishes its policy and members for a friends group, so a member who isn't the owner sees the roster); members through `com.atproto.memberspace.*`; the backend's credential flow is `authorizeSpaceSync` with a P-256 `did:key` and RFC 9421 signatures (Node `crypto`, checked against `@atproto/space`'s verifier in `backend/scripts/check-spaces.mjs`), `listWriters`, one credential per read, and the authority's `!takedown` labels honoured. **Atmosphere Groups** (D-34, `docs/GROUPS.md`): a group of its own beside the private groups. Backend: the member-side scopes and the group-session scopes (`ENABLE_GROUPS`, `GROUP_HOST_URL`), per-person group sessions (`lib/group-oauth.js`: one client per person, namespaced keys, the approving member checked), `/groups/*` (`api/groups/[action].js`: resolve, login, callback, session, logout, act, upload, rpc, host, blob); `backend/scripts/check-groups.mjs`. Frontend: `constants/groups.js`, `utils/atgroups.js` (`check-atgroups.mjs`, 17), `services/groupService.js`, `state/groupStore.js`, `hooks/useAtGroups.js`; Groups' Groups section with invites and Join a group, a group's page (`AtGroupPage.jsx`: join states, challenges in its tracker space, members and roles, rules, requests, Run the group with Sign in as the group, Leave), New group asking which kind (`NewAtGroupForm.jsx`), Start something together offering a group's tracker space. Harness: `--groups`, `--group-session`, `group:longrun|walkers` (`scripts/preview/groups.mjs`, a fake group host); the beta methods under `--spaces`. Checked: every `check-*.mjs` passes (check-spaces 59, check-groups 39, check-shell 708, check-moderation 29, check-you 32), backend checks (push 38604, spaces 12, groups 4), check-tokens 520, lexicons 25, the build, `--all` on a phone (72 routes), axe and a focus walk on the group screens in both sizes and themes (no violations). Driven in the harness: join an open group from its invite, the sign-in-as-group round trip, let someone in, make a group, set up tracking. Open: no run against a real PDS on the Spaces beta or a real group host yet; group-host starts groups through its own `org.atgrp.internal.createGroup` (the spec's `prompt=create` isn't one it takes); the iOS specs still describe the alpha's spaces and have no groups. |
| 2026-11-02 | #164, claude/clever-galileo-y3ptzm | "Updating the app" | Owner: the hold should say it is updating, as anisota's splash does. A hold that lasts 1.5s (`updateGate.js#isUpdateAnnounced`) reads "Updating the app" where the sync words go (`syncWords.js`, `SyncStatus`, signed out too), in the shell's sidebar on desktop, under the title on a phone, in a flow's bar, and in the loading shapes of You, a profile and a tracker's hero (`BootPlaces.jsx`, where their pages draw it); the plain page centres it; the status label says it for a screen reader. Signed out, a held boot is now the plain page (it drew Home's signed-in skeleton). Two fixes from real builds with a service worker: the hold starts at `updatefound` (`update()` queued behind the browser's own navigation check and answered only once that install was done, so the hold began about 1.2s late), and the words' clock runs on through the reload, which waits about a second on the worker activating (8 of 8 fast runs: the words at about 1.7s, the new build at 2.9 to 3.4s; at 150ms a response the words at 2.1s until the hold gives up at 10.6s). Harness: `--updating` (a fake worker whose install never ends; README). Checks: check-shell 708 (+14), every `check-*.mjs`, check-tokens 520, the build; `--all` both sizes lands every route; `--updating --axe` on Home, Trackers, a tracker, a check-in, You, a profile and signed out, both sizes and themes: no violations. |
| 2026-11-02 | #164, claude/clever-galileo-y3ptzm | launch update gate | Owner: anisota updates people who open it with an old cache; the tracker should too. The tracker already reloaded when a new worker took control (`versionService`, a port of anisota's), but on a cold open the old build was drawn first: against two real builds with the service worker, the old landing at 0.36s and a reload under it at 4.9s, and at 150ms a response the old build still in use 15s later. `utils/updateGate.js` (anisota's `splashUpdateGate`) forces `registration.update()` in `main.jsx` beside the session check; AppRoot holds `booting` while it asks and while a found build installs, then reloads behind the boot screen when it takes control (sealed once the app is drawn). Same runs after: the old build is never drawn, the new one at 3.3s; at 150ms a response the hold gives up at 10s, the old build is drawn, and the update waits for a calm moment (`versionService#deferNextUpdate`) instead of reloading under the user. Checks: check-shell 694 (+39: the gate over a fake worker, mutation-tested), every `check-*.mjs`, check-tokens 520, the build; `--all` lands every route. Open: see Known gaps (the chunk cascade, a device check). |
| 2026-10-30 | #162, claude/gifted-heisenberg-2qxdd5 | P7.5 | The landing recut as a board (owner's pick of five directions drawn on a design canvas): the headline is a tile on the check-in ink with the way in, then Run, Water, Stretch, Mood, Reading, Kitchen reno, Weight and Garden log as the real tiles (`LANDING_TILES`) and the Autumn kilometres standings two by two; a phone shows six tiles and the challenge. The check-in hero, the Mood card, the week ledger and the three sections of words are gone, and `landingModel` is now `{ moment, sample, tiles, challenge }`. How your data works stays under the board (the honest visibility words and `notEncrypted`). Shot at phone, 1024, 1280 and 1440 in both themes; axe and a focus walk clean. Checks: check-welcome 455, check-shell 647, check-tokens 520; the build passes. Open: nothing on the page now shows a check-in itself, only the headline names it. |
| 2026-10-29 | #161, claude/optimistic-planck-61fo1n | boot screen | The loading screen after a sign-in (owner: slow, and a generic skeleton that didn't fit the app) is now each page's own shape at both sizes (`app/BootPlaces.jsx`): Home's real date, greeting and head buttons over the ink hero and today's rows, on desktop the wide hero, the week's ledger card and the rail; Trackers and its board; Friends; You; someone's profile; a tracker's or a challenge's page; any other page in the 680px column. Signed in with no snapshot, the store publishes the preferences record as soon as its one read lands (`trackerStore.load`), and the gate draws the shell around the loading screen once `onboardedAt` says first run won't open (`gate.js#bootChrome`); before that, and for an account that looks new, it stays bare as before. Signed out, the landing, the sign-in and Create an account load on a plain page (the address's shape would be the signed-in app's). Checks: check-shell 655 (+10, `bootChrome`), check-tokens 520, check-tracker-models 892, check-social-models 355, check-checkin 501, check-welcome 525, check-home 46; `--all` both sizes lands every route; `--axe` on the boot shapes (32 shots, both themes) finds nothing. Open: the first load itself is unchanged (about 17 reads through the BFF, all entries paged, painted only when every read lands); an account that looks new still boots on Home's shape before first run replaces it. |
| 2026-10-21 | #160, claude/motion-ios-viewport | P7.4 | **The floating tab bar** (owner's screenshots, an installed app on iOS 26): with `viewport-fit=cover` and the translucent status bar, iOS sizes the viewport short by the status bar's height while the page is shorter than the screen, so `position: fixed; bottom: 0` sat 62px up until a scroll. `ui/base.css` keeps `html` at least the screen's height in `display-mode: standalone` (`min(100lvh, calc(100% + env(safe-area-inset-top)))`, the fix frappe-ui shipped for the same bug); not reproducible headless, so it waits on a device check. **Motion** (spec §3.5): route changes are view transitions through React Router's `viewTransition`, asked for by `app/viewTransitions.js#withPageTransitions` (it wraps `router.navigate` and hears popstate first) with the kind from the pure `app/pageTransition.js#transitionFor` (`check-shell` +38): on a phone an iOS push and pop, a flow rising and falling, a crossfade between places, New tracker's steps sliding; desktop shifts and crossfades; the same screen never moves. The tab bar, sidebar (its paint moved to the sticky inner column), clock strip and toasts hold still. A screen whose code isn't in would be captured as its loading frame (and the transition then skipped when the tab bar disappears), so such a navigation changes at once, every screen loads once idle after boot (`screens.jsx#preloadScreens`), and a loaded screen's `lazy()` draws in the same render. First run and Start something together step through `stepTransition` (`[data-step]`, a fade-through). Sheets rise solid on `--ease-settle` (420ms in, 280ms out), and one opened as another goes takes its scrim over (`data-handoff`). Harness: `--motion <ms,...>` and `--motion-rate` shoot frames mid-transition (README). Checks: check-shell 647, check-welcome 525, check-controls 268 (the responsive sheet is measured once risen), check-tokens 520, lexicons 25; before/after shots of eight screens in both sizes and themes are pixel-identical but the desktop sidebar (anti-aliasing, at most 3/255). Open: the iOS fix and Safari's view transitions need a device check; drag-to-dismiss on sheets isn't built. |
| 2026-10-21 | #159, claude/p619-public-pages | P6.19, P7.1, P7.2, P7.3 | **P6.19** (D-22): a profile, a tracker, a challenge and a check-in render signed out (`nav.js#publicPageOf`, `gate.js#signedOutView`, `app/PublicLayout.jsx` and `PublicBar.jsx`: a foot on a phone, a banner with the brand on desktop; `hooks/useSignedOut.js`, `nav.js#usePublicBack`); nothing writes (49 `noAccount()` guards in the store before any optimistic change, the log/report/compose overlays closed, Follow/Like/reply/Track this too/Join/Share/Report/Block absent, likes and replies as figures); sign-in returns to the page. Review fixes: a cold Back's replace is marked (`nav.js#isPushed`, signed in too), crafted addresses (`/profile/Edit`, empty segments, malformed escapes) never reach the wrong screen or crash the root, a link carrying `?session=&did=` no longer signs anyone in (a one-time sign-in nonce; `/s` drops those params). Harness: signed-out public shots (`public-<name>`), any signed-out write fails the run, the sign-in round trip, `--expect-path`, `--absent`, `--list`, `--pds`. **P7.1**: the Multitrack, GRAIN and Observatory docs deleted and every citation reworded; CLAUDE.md's layout, commands and Status rewritten for Concept D; data-map, spec §6/§10, architecture and the ui README brought up to date; the SALVAGE list trimmed. **P7.2**: the icon, maskable, Apple and badge icons and the favicon are the Concept D mark (`scripts/icons/`); the splash is the check-in ink; the OG card and share page in the new look; the app's name and tagline in `src/constants/app.js`, read by every surface (D-14 is one edit). **P7.3**: `--axe`, `--aria`, `--focus-walk` and `a11y-report.mjs` in the harness; the sweep (--all both sizes and themes, --social, --offline, --spaces, --first-load fail, signed out) went from 110 WCAG violations in 94 shots and 24 covered focus stops to none (288 + 144 shots strict, 6,100 focus stops). Fixed on the way: typing an amount or a time on a touch device, focus under the tab bar, a sticky foot or a staying toast, names that didn't start with their visible words, page titles, pausing action toasts, focus after sheets and flow steps, unannounced statuses. Checks: every `check-*.mjs` passes (check-shell 609, check-social-models 355, check-tracker-models 892, check-checkin 501), check-tokens 520, check-controls 268, lexicons 25. Open: see "Next session: start here". |
| 2026-10-20 | #158, claude/p618-states | P6.18, owner decisions | P6.18 finished: the 47 findings in the (now retired) `docs/design/p618-findings.md`, the builders' follow-ups and a states audit of the Trackers area, run as five area rounds (fix, two reviews, fix, verify) and a cross-area round, every screen shot in both sizes and themes. The parked `claude/p618-fixes-wip` round was finished here. What changed, by kind: a failed load is never read as none or gone (`utils/trackerPage.js#missingState`, `utils/ownRecords.js`; Join, Follow, likes, blocks, Track this too and "No challenges yet" wait until the store's lists are known); one card says a failed first load and the app's toast stands aside (`state/loadErrorStore.js#useLoadErrorCard`, `hooks/useLoadRetry.js`), a Try again stays busy through the store's own retry (`retrying`), and refused tracker writes are a store fact (`state.refused`, `claimRefused`); failed AppView reads say so with Try again (leaderboard, profile tabs, follower counts, older pages; `screens/friends/ReadFailed.jsx`); offline words never offer an action that can only fail; Back returns focus to the control that opened the page (`app/useRouteFocus.js`); flows boot as flows; a toast that stays never hides the check-in card's head on a phone; a blocked-you profile, check-in or people list is unavailable, and a failed block read fails closed. Also: Home's rail ranks via `groups.js#gapWords` ("Level with 1st" for a shared 1st, days on streak boards), reminders are promised only when push can reach the device (`hooks/useRemindersLive.js`), followers and following on You (`hooks/useYouFollows.js`), Agent access in Settings (`screens/settings/AgentSheet.jsx`), deep links survive the landing and first run, an entry with photos is never deleted without asking (`utils/entryActions.js`). Harness: `--variant no-trackers|all-archived|reminders-off`, `--goto`, `--preload` (on with `--offline`), `--cold`, `--first-load fail|hold`, friends' evening check-ins under `--social`. Owner decisions: D-8, D-22 (P6.19), D-23, amounts, the main action, the reply row, the ledger's 37px targets, toasts in a check-in, failing closed on blocks. Checks: every `check-*.mjs` passes (check-shell 255, check-home 46, check-social-models 344, check-tracker-models 892), check-tokens 520, check-controls 268, lexicons 25. Open: see "Known gaps P6.18 left" above; failing closed was extended from a tracker and a profile to someone's check-in and their people lists. |
| 2026-10-20 | #156, claude/concept-d-build | P6.18 (partial), handoff | PR #156 merged Phases 1 to 6 into main. The P6.18 states audit was built for all four areas and is on main; its fix rounds were cut short by container restarts, so the review findings are listed, unfixed, in `docs/design/p618-findings.md`, and a partial fix round for Home and the check-in is parked on `claude/p618-fixes-wip`. `check-controls` now counts a focus ring drawn on `::before`/`::after`. See "Next session: start here" at the top of this file. |
| 2026-10-19 | claude/concept-d-build | cohesion | One tracker glyph and colour everywhere: `utils/trackerGlyph.js#glyphNameFor`/`colorIdOf` (emoji, then name words, then how it's logged, then substrate) and `screens/shared/TrackerGlyph.jsx`; the three old tables and six colour helpers are gone; challenge icons go through `ChallengeIcon`; New tracker's preview reads the draft as a tracker. `check-glyphs.mjs`. Every --all shot is pixel-identical before and after except a connected tracker on Home, which now wears its plug as it does elsewhere. Open: name words for cycling, swimming and walking (the emoji already map to the run glyph); a challenge's colour comes from two rules (the counted tracker on Home and Friends, `groups.js#challengeColor` elsewhere). |
| 2026-10-19 | claude/concept-d-build | P6.15 | Invites at `/settings/invites`: share or copy your link, post the invite on Bluesky, how many joined (AppView-backed, never a made-up figure), and a ladder that shows only rewards that exist (referral XP, the Recruiter, Evangelist and Ambassador badges, the ranks; decision D-23 is open on the scheme and perk rungs). One invite prompt for first run and settings (`hooks/useReferralInvite.js`), supporter badges beside names on You, feed cards, replies and the leaderboard, the Support sheet's honest copy and re-checks after checkout (`utils/referrals.js`, `check-referrals.mjs`). App-wide sheets sit inside an error boundary in `OverlayHost`, so one that can't load closes with a toast. Open: `FirstRun.jsx` still keeps a now-unused invite state and profile read; `backend/api/stripe/status.js` passes a null supporter through when the Supabase read errors; a `--referrals <n>` harness flag would let the ladder's reached states be shot. |
| 2026-10-19 | claude/concept-d-build | P6.12, review fixes | The one report sheet (`screens/moderation/ReportSheet.jsx`, opened with `app/overlays.js#openReport` from every person, tracker, check-in, reply, note and challenge; the privacy sentence sits in the sheet's head so it is never cut; a lapsed sign-in offers Sign in and keeps the draft; busy while it holds one), Block with Undo that hands focus to the toast's Undo and then the screen (`screens/moderation/block.js`), one way of naming a person and one honest block line (`utils/moderation.js#personWords`, `blockWords`: blocks are public records), someone's tracker page honours blocks both ways, who can like and reply named by its visible words, the account default worded as what new trackers start with. Backend: not set up (no Supabase, or no table) answers 503 not_configured before the session check, the reporter is the session alone, repeats answer with the open report, 20 an hour. `check-moderation.mjs` (27). Second round: the privacy sentence is a PrivacyNote (eye-slash) in the head; a lapsed sign-in turns Send into Sign in; every state fits a 390x844 phone whole, and a fade and a hairline show when the body scrolls (the 1280x800 dialog with a state's line); `shoot.mjs --report <mode>` shoots each backend answer, `--click` presses an aria-disabled control, and the social fixture has someone else's note (Jonas on 100 km in November). Open: CLAUDE.md's Moderation paragraph still says a tracker without `engagement` inherits the account default (viewers read it as everyone); the You and Settings row "Who can like and reply · People you follow" (D16's words) reads as account-wide though the default only reaches new trackers, which needs an owner decision (docs/MODERATION.md §2). |
| 2026-10-19 | claude/concept-d-build | P6.10, harness | Private spaces at `/settings/spaces` (which gate failed, Check again, your personal space and its trackers, your groups), a Private spaces row in settings, New group as a flow (`/friends/groups/new-group`; a half-made group is reported), standings on a group page, another member's space tracker read-only, the who step's space choice with reasons (`utils/spacesView.js`, `check-spaces.mjs`). Harness: `--social` lights a fake AppView built from the consumer's own mapper (`scripts/preview/appview.mjs`, `socialFixture.mjs`, `socialNet.mjs`; the artboards' people and figures), plus `--referral`, `--stripe`, `--bsky-profile`, `--offline`, `choose:` steps, `board:` targets and variant-aware shortcuts; default output byte-identical; `check-preview-social.mjs`. Open: D-8 (the not-encrypted wording; the constant still has an em dash and "PDS"); `createGroup` writes the group's name last, so a half-made group has no name; NewChallenge's own new-group path doesn't detect a half-made group; challenges have no rolling window ("Start any day" in D12 needs a lexicon field). |
| 2026-10-19 | claude/concept-d-build | P6.18 (harness part), review fixes | The preview harness's `--social` mode (`scripts/preview/appview.mjs`, `socialFixture.mjs`, `socialNet.mjs`, `flags.mjs`): a fake AppView indexed by the consumer's own registry and mapper, as strict about columns as PostgREST, the people of D11 to D16, and `--appview hold/error/empty`, `--unread`, `--fail-writes`, `--referral`, `--stripe`, `--bsky-profile`, `--offline`; `check-preview-social.mjs` drives the app's own feed and notification services over it. Fixed in the app where the lit AppView showed the screens falling short of their artboards: a time tile with a mean goal reads the average day (D15 "7h 20m · average this week", `utils/friendsProfile.js`); Friends' card and rail row read the same board as Groups ("3rd of 6", `GroupsStrip.jsx` on `useChallengeBoard`, the rail with the challenge's own glyph); DD5's featured card falls back to the soonest public challenge from the AppView with "214 people in, including Jonas" (`hooks/useFeaturedChallenge.js`, `utils/friendsGroups.js#featuredFromDiscovery`); Home's rail draws the public board's top three and "4.4 km to 2nd." (`HomeChallenge.jsx`); a challenge's head counts the people in it ("Public challenge · 214 people", `hooks/useChallengePeople.js`) and, online with an empty board, says the standings start when it does. `person:blocked-one` shoots as `profile-blocked-one`. Open (README "Known gaps"): D12's "Start any day" needs a rolling window the challenge lexicon can't hold (start and end are required); Friends cards print the time without "Evening check-in ·"; DD5's "You follow them on Bluesky" isn't built; Notifications names people by handle; You differs from D16 (the longest streak, 24, not the evening's 23; 7 badges; "Check-ins · 3"; the Show my streak row's words; the extra settings rows); the app doesn't read time boards (Read every day shows your own figure); DD1's bell dot needs `--unread`. |
| 2026-10-19 | claude/concept-d-build | P6.14 | The real Bluesky composer (`app/Composer.jsx` on `hooks/useBskyCompose.js`): editable message with the 300-grapheme budget, removable mentions (handles looked up), the link card, Copy link, Post with a View link, offline and space refusals, a first-run preview whose Not now records nothing (the next post asks again, with a Turn off action). Share to Bluesky beside Done on the check-in summary (public, non-space answers only: `shareText#checkinSummaryPayload`), on a custom board and a saved chart (public trackers only), challenge invites with correct mention facets; `referralInvitePayload` for the invites page. postService: the mention reserve matches the budget, mention facets cover exactly `@handle`, the OG thumb waits at most 5 s. `check-sharing.mjs`. Open: a signed-out reader of a shared board, chart or challenge link meets sign-in first (the gate); `api/share.js` copy and colours (P7.2). |
| 2026-10-19 | claude/concept-d-build | P6.14 | The Bluesky composer (`app/Composer.jsx`, `hooks/useBskyCompose.js`, `utils/shareCompose.js`): the message with its budget ("167 left, mentions included"), removable mentions that say who when a handle can't be found, the link card, Copy link, Post (never natively disabled: it keeps focus while it posts and after a failure, and reads why it waits, announced once). Entry points: D3's "Share to Bluesky" (public answers only; a dataset posts its rows' names; the check-in alone when nothing public was answered), a board's ⋯ and a chart's sheet (`utils/shareBoard.js`; the public charts' figures; a chart's Share waits while the sheet holds changes), a challenge's share and invite, a tracker's "Preview a post" (built from the settings on screen). Auto-share's figure is `utils/shareLog.js#logShareFigure` (a summed goal in its window: "Run this week: 14.1 of 20 km"); Include the figure off keeps every figure out of the text, the card and the OG image. Decided here: a first-run preview is consent only when posted (Not now, Esc, the scrim and the close button skip that one post, so the next asks again); a preview held during a check-in opens on the summary; every shared link is public (a permalink or your profile, never the Board); a post about a tracker off your profile says it is public on Bluesky anyway. Shared: `ui/Sheet.jsx` (a sheet opened from a closing sheet gives focus back to that sheet's opener; `closeDisabled`; `data-overlay="closing"`), `ui/Toast.module.css` (toasts at the top on a phone while a sheet is open), `ui/Chip` (`removeDisabled`, the remove ring inside the chip), `state/trackerStore.js` (`logShareContent` and the milestone share use the pure builders; `previewTrackerShare(t, { share })`). `check-sharing.mjs`. Open: NewChallenge (groups) still says "Share on Bluesky"; the harness can't drive a slow or failed post, offline, or a DID-only mention (a scratch driver did). |
| 2026-10-19 | claude/concept-d-build | P6.1–P6.9 | Landing at signed-out `/` built from a live sample week (`utils/landingSample.js#buildLandingWeek`, `utils/landingModel.js`), sign-in with a handle typeahead, create account; first run in three steps (ideas, how friends see you with the referral invite, when and who) seeding trackers and `times` check-ins (`utils/firstRun*.js`, `check-welcome.mjs`). Reminders by web push, env-gated (`docs/design/reminders.md`, `sql/024_push_reminders.sql`, `backend/api/push/*`, `public/sw-push.js`, `check-reminders.mjs`, `backend/scripts/check-push.mjs`); turning one on sends that check-in's times to the app's server, noted under D-1. Time (running clock, categories, double-stop reconcile), projects (steps, linked steps, reorder), games (matches, rounds, cricket, the record, an editor after create) (`check-timeprojgame.mjs`). Journals with photos and dashboards on the Board (`check-journalboard.mjs`). Auto-tracking from another app (`utils/connectionForm.js`, `check-connection.mjs`). Fixture variants `depth`, `double-stop`, `journal`, `dashboards`, `connected`. Open: deploy steps for reminders (apply `sql/024`, VAPID keys, a cron: `*/5` needs a paid Vercel plan); `useReminderSync` runs only on check-in pages; `metrics.habitStreak` reads the real clock instead of `now`; delete the unused `buildLandingSample` and `LogBodies.jsx` ListBody once nothing pins them; boards inside a space; the landing keeps `data-screen="sign-in"`; `[App name]` waits on D-14. |
| 2026-10-19 | claude/concept-d-build | P6.7, P6.8 | Journals: a list tracker's page draws its entries by day with photos, a viewer (Previous, Next, a live line), Edit through the log sheet, Delete with Undo (an entry with photos asks first, no Undo: the PDS drops the blobs); the composer keeps, removes and adds photos up to four, None lets a pick go, Log it says why it can't save, no photos in a private space (`docs/SPACES.md`). Boards (D-4): the Board Select, New board, Rename, Delete, charts as tiles (calendar on a soft-to-mark ramp), Add a chart, Arrange, search narrows a board; "Days the goal was met" is judged per period by the goal engine (`utils/dashboard.js#goalRate`) and only offered with a per-period goal. `utils/journal.js`, `utils/dashboard.js`, `check-journalboard.mjs`; fixture variants `journal`, `dashboards`. No delete of an entry with photos offers Undo anywhere (`utils/entryActions.js#deleteEntry`; its toast names the photos), and History asks first for a dataset row with photos as the journal does. Open: sharing a board or chart (P6.14); your own card in Friends (and the activity page, your profile's check-ins) deletes an entry with photos without asking first (`FriendCard.jsx` passes no `confirm`); on a phone with no boards yet, New board is at the end of the board (D5's tool row has no room). |
| 2026-10-19 | claude/concept-d-build | P5.1–P5.5, P6.11, P6.13, P6.16, P6.17 | Friends (Following, All, Discover; grouped cards, likes, replies inline on desktop, the Activity page, people search, Invite), someone's profile with tabs, followers and following pages, Track this too, Follow, the More menu (a minimal Report and Block); Groups and challenges (`utils/groups.js`, `check-groups.mjs`): the list, a challenge with standings, joining with your tracker or a copy, leaving, Start something together; You (profile edit, level and badges, every settings row), Notifications, Achievements, the leaderboard, Blocked accounts, export (`utils/exportData.js#exportDocument` now covers every record kind). `check-friends.mjs`, `check-groups.mjs`. Open: no screen for a private group itself (members, delete group; members are added from the challenge); owner edit of a challenge beyond name; leaving doesn't offer to delete the cloned tracker; a challenge `color` field (lexicon, additive); the harness keeps the AppView dark, so notifications with rows, others' notes and live engagement counts are unshot (a `--social` fixture mode would cover them); the Bluesky composer is still the preview (P6.14); P6.12 and P6.15 are partial. |
| 2026-10-19 | claude/concept-d-build | P2.11 (deletion half), review fixes | Deleted the legacy UI: `src/components/` (incl. `mt/`), `src/styles/main/`, `src/App.jsx`, `public/theme.css`, `dev/`, `scripts/build-main-css.js` (and the `build:main-css` prefix on `dev`/`build`: both are plain `vite` now), `scripts/check-timeline.mjs`, `scripts/preview/fetch-fonts.mjs`, `chromeStore`, `timelineStore`, `screenStore`, `clockStore`, `useChrome`, `useClosePage`, `sheetRoutes`, `utils/timeline.js`, the view-model utils and `constants/uiStyles.js`. `check-tokens.mjs` bans any import of a legacy path from `src/app`, `src/screens` and `src/main.jsx`. The harness targets the new routes (`shoot.mjs --all`) and spawns vite directly, killing its process group on exit. Review fixes: an empty snapshot waits on the loading screen for this session's first load (`store.settledAt`, `gate.js#awaitingFirstLoad`), signed in with nothing to show the boot screen is bare (no tabs before first run) and says when the device is offline; a failed first load with no snapshot raises a Try again toast (`effects/LoadErrorPrompt`); the signed-out toast can't be dismissed and comes back (`effects/useStateToast`); the sync status reads `useAuth().offline` ("Can’t reach the server"), sits on its own line on a phone and under the FocusBar in flows; opening Notifications marks them read; a flow's route error has Leave, no raw exception, and a failed chunk reloads once; Checkin preloads CheckinDone; the sidebar is an `aside`, the clock strip a region; `tabForPath` knows your handle; the check-in page sets the theme-color meta; the List/Board switch keeps focus; sign-in errors are plain words, a back/forward-cache restore unlocks the sign-in buttons, and Create an account returns to the deep link it came from. Unreferenced salvage is listed in data-map §7.4 and bundled by `check-social-models`. Checks: check-tracker-models 881 (`CHECK_WITHOUT_LEGACY=1` too), check-social-models 332, check-checkin 549, check-shell 187, check-tokens 520, check-controls 268. CLAUDE.md still describes the legacy tree and commands: its rewrite needs the owner (P7.1). |
| 2026-10-19 | claude/concept-d-build | P2.8–P2.10, P2.11 (boot half) | `index.html` boots the new app: `src/main.jsx` (ref capture, theme, data router over `app/routes.jsx`), `app/AppRoot.jsx` (effects above the gate; `html[data-app]`), `Shell`/`FocusLayout`, `nav.js`, `overlays.js` (the composer placeholder, held during a check-in), `keyboard.js`, `SyncStatus`, `RunningClock`, every route as a lazy placeholder screen under `src/screens/`, the minimal sign-in. `state/uiStore.js` is the composer registry only. Legacy files are still on disk but unreachable; deleting them is the rest of P2.11. `check-tokens.mjs` now also checks `src/app`, `src/screens` and the `index.html` pre-paint script. |
| 2026-10-19 | claude/concept-d-build | P3.1–P3.7, P3.9 | Home (`utils/homeModel.js`, `check-home.mjs`) with the ledger, rails and every undrawn state; the check-in flow and summary (`utils/checkinFlow.js`, `check-checkin-flow.mjs`); check-in setup (`utils/checkinSetup.js`). Open: "Let it go" on an unfinished catch-up is not yet respected by the check-in route; a challenge rank source for "Now 2nd in …"; reordering check-ins; fixture variants for no trackers and running-clock catch-ups. |
| 2026-10-19 | claude/concept-d-build | P3.8, P4.1–P4.5 | Trackers list and board with the desktop inspector, a tracker's page with history, the log sheet, New tracker (four steps and one page) and tracker settings. `check-trackers.mjs` (108). Open: folder editing (D-13 gap), game editor after create, linked project steps in create, the connecting UI (P6.9), a fixture with dashboards. |
| 2026-10-19 | claude/concept-d-build | P2.8–P2.11 | The swap: new boot, gate, global effects, Shell/FocusLayout, lazy routes with placeholders, sign-in, harness rewritten for the new UI (`--all`, both themes), legacy UI deleted; `check-shell.mjs` (187). Pre-registered for the screen groups: the `log` overlay (`openLogSheet`) and `/friends/groups/new`. CLAUDE.md updated for the new layout. |
| 2026-10-19 | claude/concept-d-build | P2.1–P2.7, salvage | `src/ui/` (tokens light and dark, self-hosted fonts, about 60 primitives with a gallery at `ui-gallery.html`; `check-tokens.mjs` 520 pairs, `check-controls.mjs` 268 checks, `shoot-gallery.mjs` 44 shots). Salvage modules and hooks for P2.11 with `check-tracker-models.mjs` (2758) and `check-social-models.mjs` (990). CSS Modules chosen (P2.3). |
| 2026-10-19 | claude/concept-d-build | P1.1–P1.8 | Check-in records, store actions, `utils/checkin.js` (491 assertions), leak fixes, offline and session robustness, fixture. Left for the shell: mount `useForegroundResync`, show `useAuth().needsSignIn`, gate first run with `utils/onboarding.js#needsOnboarding`. Open edge: a transient space read failure can make a space clock look orphaned (`localClockOrphaned`). |
| 2026-10-19 | #155 | P0.4 | Owner accepted the recommendations, with changes: hard swap (no users yet), any number of check-ins with four schedule kinds, Trackers kept as a complete direct path, a one-page create. D-8 still open. |
| 2026-10-19 | #155 | P0.1–P0.3 | Design docs, artboards and renderer committed; CLAUDE.md updated. |
