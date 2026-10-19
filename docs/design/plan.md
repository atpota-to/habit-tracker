# Concept D: build plan

The plan for replacing the Multitrack UI with Concept D (`docs/design/spec.md`).
It is meant to be picked up by any session, so keep it current.

## How to use this plan

1. Read `spec.md`, then `decisions.md`, then this file.
2. Take the first unchecked item whose **Needs** are met. If it needs an open
   decision, ask the owner instead of guessing.
3. One PR per item, or a few small related items. Keep each PR shippable.
4. In the same PR: tick the box, add the PR number after the item
   (`(#160)`), and add a line to the session log at the bottom. If you
   changed the design, update `spec.md`; if you settled a question, update
   `decisions.md`.
5. If an item turns out bigger than it looks, split it here before starting.

**Done means** (for any item with UI):
- Shot with the preview harness (`scripts/preview/shoot.mjs`) at phone and
  desktop sizes, and compared with the artboard render
  (`docs/design/artboards/png/`, or `node scripts/design/shoot-artboards.mjs`).
  Note any deliberate difference in `spec.md`.
- No horizontal scroll at 390px wide.
- Works with the keyboard alone: visible focus, sensible order, Esc closes.
- Text alternatives on visual-only marks; correct roles and `aria-current`.
- Works offline for anything that worked offline before (the store and outbox
  are unchanged, so this is mostly about not adding network-only paths).

**Rules for the new code**
- New UI never imports from `src/components/mt/`, legacy screens or
  `src/styles/main/`. Shared logic moves to `src/utils/` or `src/hooks/` if a
  legacy file holds something worth keeping.
- Primitives in `src/ui/` are presentational: no imports from `src/state/` or
  `src/services/`.
- Screens call the existing store (`state/trackerStore.js`) and services. They
  don't change data behaviour unless an item says so.

---

## Phase 0 · Foundation docs

- [x] **P0.1** Artboards in `docs/design/artboards/` with PNG renders and
  `scripts/design/shoot-artboards.mjs`.
- [x] **P0.2** `spec.md`, `plan.md`, `decisions.md`.
- [x] **P0.3** CLAUDE.md points at the new spec; Multitrack marked legacy.
- [ ] **P0.4** Owner answers the blocking decisions: D-1, D-2, D-7, D-11
  (Phase 1 and 2), then D-3, D-4, D-6 (later phases).

## Phase 1 · Check-in data (needs D-1, D-2, D-11)

- [ ] **P1.1** Lexicons: optional `prompt` on the tracker lexicons; the
  check-in setup record (D-1); the per-day check-in record (D-2). Run
  `npm run lint:lexicons`. Add the new NSIDs to `TRACKER_COLLECTIONS`.
- [ ] **P1.2** `utils/checkin.js` (pure): the queue for a check-in right now
  (what's still to ask, in order), done state, the catch-up window (a check-in
  not finished last night stays open until noon), Later, and the check-in
  streak with one rest day a week. `scripts/check-checkin.mjs` asserts it, like
  `check-timeline.mjs` does for the timeline engine.
- [ ] **P1.3** Store: load and save the setup; record answers, skips and the
  per-day record through the outbox; Later stays device-local. Times are
  device-local if D-1 says so.
- [ ] **P1.4** `preferences.defaultVisibility` (D-6) stamped onto new trackers.
- [ ] **P1.5** Preview fixture (`scripts/preview/fixture.mjs`) gains a morning
  and evening check-in and a week of check-in records, matching the artboards'
  sample week (Alex Rivera, Run 14.1 of 20 km, and so on).
- [ ] **P1.6** If the consumer should index anything new, add it to the registry
  and SQL (probably nothing: the setup is personal, like `preferences`).

## Phase 2 · Foundation UI (needs D-7, D-12)

- [ ] **P2.1** Stylesheets that never overlap. Today `index.html` links
  `/theme.css` and `/main.css` for every page. Move those links into the
  legacy root (or a loader in `main.jsx` keyed on the switch) so the new UI
  loads only its own CSS. Same for the inline pre-paint theme script.
- [ ] **P2.2** The switch between old and new roots (D-7), readable in the
  preview harness (`shoot.mjs --ui next` or a query param).
- [ ] **P2.3** Tokens (`src/ui/tokens.css`) from spec §3, including the
  contrast fix for field outlines (§10.1).
- [ ] **P2.4** Fonts: self-host Gabarito and Rethink Sans (confirm their
  licences; both are on Google Fonts) so the offline PWA keeps its type; teach
  `scripts/preview/fetch-fonts.mjs` to cache them.
- [ ] **P2.5** CSS approach. Proposal: CSS Modules next to each component
  (Vite supports them without a dependency) plus the global tokens file.
  Record the choice in `spec.md`.
- [ ] **P2.6** Primitives, part 1: `Button`, `IconButton`, `Pick`, `Segmented`,
  `ChoiceCard`, `Checkbox`, `Swatches`, `ChipToggle`, `Field`, `Avatar`, `Kbd`.
- [ ] **P2.7** Primitives, part 2: `ListRow`, `TrackerRow`, `Tile` (all seven
  drawings), `Ledger`, `Standings`, `LevelCard`, `Progress`, `UndoStrip`.
- [ ] **P2.8** Overlays: `Sheet` (phone) and `Dialog` (desktop) with focus
  handling, `inert` background and Esc; `Toast`.
- [ ] **P2.9** A dev-only gallery route that renders every primitive and state,
  so primitives can be shot and reviewed before screens use them.
- [ ] **P2.10** The shell: `TabBar` under 1000px, `Sidebar` above, `FocusBar`
  for flows, a slot for the sync status, and the keyboard-shortcut layer with
  its on/off setting.
- [ ] **P2.11** Routes for the new root (spec §6): keep every public permalink,
  redirect `/feed` and `/challenges`, and wire the `open*` helpers in
  `state/uiStore.js` (or replacements) to the new routes.

## Phase 3 · The daily loop

- [ ] **P3.1** Home on phone (D1) and desktop (DD1, including the week ledger
  and the friends and challenge rails).
- [ ] **P3.2** The next-morning state (D1b).
- [ ] **P3.3** The check-in flow: progress, Back, Later, the real no, Leave
  (keeps answers), the undo strip, the next card peeking, and the keyboard
  model (DD2).
- [ ] **P3.4** Cards: rating (D2), amount with quick picks and the
  goal-reaching pick (D2b), workout repeat (D2c).
- [ ] **P3.5** Cards not drawn: yes/no, count, note, clock (spec §10.3). Add
  an artboard first if the result needs review.
- [ ] **P3.6** The summary (D3): change any answer, what's public, streak.
- [ ] **P3.7** Logging outside a check-in (D4b), including a past day.

## Phase 4 · Trackers (needs D-4, D-13)

- [ ] **P4.1** List (D4): grouped by check-in, one-tap actions, "Not in a
  check-in", archived trackers reachable.
- [ ] **P4.2** Board (D5, DD3) with the inspector on desktop.
- [ ] **P4.3** A tracker's page (D6) at the existing permalink, including
  history and editing past entries.
- [ ] **P4.4** New tracker, four steps (D7–D10, DD4) with the live previews,
  covering every substrate the store supports (number, time, list, dataset,
  game, project).
- [ ] **P4.5** Tracker settings (not drawn): rows for everything settable at
  create, goal edit, the locked fields with their reason, archive, export,
  delete (with the entry count).
- [ ] **P4.6** Search and grouping (check-in or folder, per D-13).

## Phase 5 · Friends and You (needs D-3, D-8, D-9, D-10)

- [ ] **P5.1** Friends feed (D11, DD5): Following, All, Discover; likes;
  replies inline on desktop; paging.
- [ ] **P5.2** Someone's profile (D15) with Track this too (`copyTracker`),
  follow, followers and following.
- [ ] **P5.3** Groups and challenges (D12) and a challenge (D13) with standings.
- [ ] **P5.4** Joining (D14) per D-3; leaving; inviting from Bluesky.
- [ ] **P5.5** You (D16): profile edit, level and badges, and settings rows
  (check-in times, pause, default visibility, who can like and reply, streak
  visibility, keyboard shortcuts, blocked accounts, your data).

## Phase 6 · Surfaces not drawn yet

Each one: draw it first (add artboards to `docs/design/artboards/`) or build it
straight from the primitives if it's just rows. Note which in the PR.

- [ ] **P6.1** Logged-out landing, sign-in and create account.
- [ ] **P6.2** First run (D0a, D0b) wired to the onboarding presets, plus the
  profile step.
- [ ] **P6.3** Time tracking: the running clock anywhere in the app,
  categories, the cross-device timer, and reconciling double stops.
- [ ] **P6.4** Projects and milestones, including linked milestones.
- [ ] **P6.5** Games and scorecards.
- [ ] **P6.6** Lists and journals: the composer with images.
- [ ] **P6.7** Charts and dashboards (per D-4).
- [ ] **P6.8** Auto-tracking: connecting a collection, filters, preview,
  backfill.
- [ ] **P6.9** Private spaces and groups: destination choice, members, the
  space leaderboard, the not-encrypted sentence (D-8).
- [ ] **P6.10** Notifications.
- [ ] **P6.11** Moderation: report, block, who can like and reply.
- [ ] **P6.12** Achievements, badges and the level-up toast.
- [ ] **P6.13** Sharing to Bluesky: the composer, auto-share settings, invites.
- [ ] **P6.14** Supporters and referrals.
- [ ] **P6.15** Leaderboard.
- [ ] **P6.16** Export and "Download my data".
- [ ] **P6.17** Empty, loading, error, offline and syncing states everywhere.
- [ ] **P6.18** Dark mode (per D-5).

## Phase 7 · Cutover and cleanup

- [ ] **P7.1** Make the new UI the default.
- [ ] **P7.2** Delete the legacy UI: `src/components/mt/`, legacy screens,
  `src/styles/main/`, `scripts/build-main-css.js`, `public/theme.css`, the
  timeline engine and `scripts/check-timeline.mjs` (keep anything the new UI
  reuses), `chromeStore`, `useChrome`, `PageFrame`, `sheetRoutes`,
  `timelineStore`.
- [ ] **P7.3** Delete or archive `docs/multitrack.md`, `docs/multitrack/`,
  `docs/grain*`, `docs/observatory.md`; rewrite CLAUDE.md's design and status
  sections for the new UI.
- [ ] **P7.4** PWA manifest colours and icons, the theme colour in
  `vite.config.js`, and the OG card (`api/og.js`) in the new look.
- [ ] **P7.5** Preview harness: default to the new routes; remove the switch.
- [ ] **P7.6** A full accessibility pass (keyboard, screen reader spot checks,
  contrast) and a full set of phone and desktop shots.

---

## Session log

Newest first. One line per session or PR: date, PR, items, anything the next
session should know.

| Date | PR | Items | Notes |
|---|---|---|---|
| 2026-10-19 | branch `claude/design-spec-plan` | P0.1–P0.3 | Design docs, artboards and renderer committed; CLAUDE.md updated. Waiting on the owner for P0.4. |
