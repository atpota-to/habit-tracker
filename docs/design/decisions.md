# Concept D: open decisions

Product questions the design raises that the current app doesn't answer. Each
has options, a recommendation and the plan items it blocks. To decide one,
write the answer under **Decision**, set **Status** to `decided`, add the date,
and update `spec.md` if it changes the design. Lexicon changes must stay
additive (new optional fields or new collections), because existing records
and other apps keep reading the old shape.

Status key: `open` · `decided` · `deferred`.

| ID | Question | Blocks | Status |
|---|---|---|---|
| D-1 | Where check-in setup lives | Phase 1 | open |
| D-2 | How "No X today" and check-in completion are stored | Phase 1 | open |
| D-3 | Joining a challenge: your tracker or a copy | Join (Phase 5) | open |
| D-4 | Where Charts/dashboards and the Log go | Trackers views (Phase 4) | open |
| D-5 | Dark mode | Cutover (Phase 7) | open |
| D-6 | A default-visibility preference | Create flow, You | open |
| D-7 | Cutover: parallel switch or hard swap | Phase 2 | open |
| D-8 | Wording of the not-encrypted sentence | Spaces surfaces | open |
| D-9 | Group shared targets ("268 of 400 km together") | Groups | open |
| D-10 | Hiding the check-in streak | You settings | open |
| D-11 | How many check-ins, and their names | Phase 1 | open |
| D-12 | Tab order and handedness settings | Shell (Phase 2) | open |
| D-13 | Folders | Trackers list (Phase 4) | open |
| D-14 | App name | Nothing yet | deferred |

---

## D-1 · Where check-in setup lives

**Question.** Each check-in has a name, a time, and an ordered list of
trackers; each tracker has the question the check-in asks ("How far did you
run?"). Where are these stored?

**Why it matters.** Every PDS record is world-readable. A record holding
"07:00 and 20:30" publishes your daily routine to anyone who looks.

**Options.**
- (a) A field on each tracker (`checkin: "evening"`, `checkinOrder`) plus
  times in `preferences`. Simple; everything public, including the times.
- (b) One singleton record (`to.atpota.tracker.checkins`, rkey `self`) holding
  `[{ id, name, time, trackers: [uri…] }]`. Syncs across devices; public,
  including the times.
- (c) The same record in your personal space. Private, but Spaces is alpha
  and env-gated (`ENABLE_SPACES`), so many accounts can't use it yet.
- (d) Device-local only. Private; doesn't sync, so a second device starts empty.

**Recommendation.** (b) for names, membership and order, with **times kept on
the device** (reminders are device-local anyway, since web push isn't built).
Move times into the personal space once Spaces is stable. Store each tracker's
question as a new optional `prompt` string on the tracker lexicons (public is
fine; it's just the question).

**Decision.** _(open)_

## D-2 · How "No X today" and check-in completion are stored

**Question.** "No run today" is a real answer, and the check-in streak needs to
know which days you checked in. How are these recorded?

**Why it matters.** Logging a 0 would corrupt averages, sums and leaderboards.
A skip stored as an entry would earn XP unless excluded in both
`utils/leveling.js` and the `trackerapp_levels` view (last re-cut in
`sql/023`), and would need excluding from feeds. Working
the streak out from entries alone breaks when check-in membership changes
(adding a tracker today would make past days look incomplete).

**Options.**
- (a) An entry with a new `skipped: true` flag and no value. Needs exclusions in
  aggregations, XP (both JS and SQL), feeds and goals.
- (b) One record per check-in per day (`to.atpota.tracker.checkin`, rkey
  `<checkinId>-<YYYY-MM-DD>`, upserted) listing which trackers were answered,
  skipped or left for later. Streaks and "done" read from it; entries,
  aggregations and XP are untouched. The consumer can ignore it. Public: it
  shows when you checked in and what you said no to.
- (c) Local only. Streak and skips don't sync across devices.

**Recommendation.** (b). It records what happened at the time, leaves every
existing aggregation alone, and is one additive collection. Say in the UI that
check-ins are saved like entries. "Later" stays device-local in either case.

**Decision.** _(open)_

## D-3 · Joining a challenge: your tracker or a copy

**Question.** D14 defaults to counting your existing Run tracker. The shipped
app joins clone-first (`joinChallengeByClone`), so everyone competes on an
identical metric, with bind-an-existing as a fallback.

**Options.**
- (a) Default to your existing tracker when it is compatible (same substrate,
  unit, scale and aggregation, and public); otherwise default to a copy.
- (b) Keep clone-first and offer your existing tracker second.

**Recommendation.** (a). You log once instead of twice, and the compatibility
check keeps the leaderboard fair. The copy remains one tap away.

**Decision.** _(open)_

## D-4 · Where Charts/dashboards and the Log go

**Question.** Today's five tabs include Charts (custom dashboards) and a Log
reading. Concept D has four tabs and neither.

**Options.**
- (a) The Board on Trackers becomes your default dashboard; custom dashboards
  appear as extra boards you can switch to there. The Log's job is covered by
  Home's week ledger and each tracker's history.
- (b) Dashboards move under You.
- (c) Drop custom dashboards from the new UI for now; keep the records.

**Recommendation.** (a). Board tiles and dashboard widgets are already the same
idea, and the `dashboard` / `dashboard.widget` records can back them unchanged.

**Decision.** _(open)_

## D-5 · Dark mode

**Question.** The app has Day/Night today. Concept D was only drawn in light
(with one dark surface for the check-in).

**Options.** (a) Draw a dark theme before cutover. (b) Ship light only at
cutover and add dark after. (c) Follow the system setting from day one with an
undrawn, token-derived dark theme.

**Recommendation.** (a) if current users rely on Night, otherwise (b). The
tokens are structured so a dark set can be added without touching components.
In a dark theme the check-in needs a different way to stand out than being
the one dark surface; that is the real design question.

**Decision.** _(open)_

## D-6 · A default-visibility preference

**Question.** D16 shows "New trackers start as · Off your profile". There's
`preferences.defaultEngagement` but no default visibility.

**Recommendation.** Add `preferences.defaultVisibility` (optional,
`public` | `unlisted`, absent means `unlisted`), stamped onto new trackers like
`defaultEngagement`. A space is chosen per tracker, never as a default.

**Decision.** _(open)_

## D-7 · Cutover: parallel switch or hard swap

**Question.** Build the new UI beside the old one behind a switch, or replace it
outright?

**Options.**
- (a) Parallel. The new tree lives on main behind a switch (`?ui=next` saved to
  local storage, or a build flag); the old UI stays the default until Home, the
  check-in, Trackers and logging work; then flip and delete.
- (b) Hard swap. Delete the old UI first; features come back as they're rebuilt.

**Recommendation.** (a) if people use the deployed app day to day; (b) if not.
Either way the old and new stylesheets must never load together (plan, Phase 2).

**Decision.** _(open)_

## D-8 · Wording of the not-encrypted sentence

**Shipped** (`SPACE_COPY.notEncrypted` in `src/constants/spaces.js`):
"A space limits who can ask for the data — it is not encryption. Your PDS, and
any app you sign in to, can still read it."

**Proposed in D12:** "A space limits who can ask for the data. It isn't
encrypted: the server that hosts your account, and any app you sign in to, can
still read it."

The proposal drops the em dash and says "the server that hosts your account"
instead of "PDS". Either way there's one constant and every space surface
shows it verbatim.

**Decision.** _(open)_

## D-9 · Group shared targets

**Question.** D11 and D12 show "268 of 400 km together" for a private group.
Challenges have a `goal`, but nothing says the target is shared across members.

**Options.** (a) An optional challenge field for a shared target summed across
participants. (b) Show the group's total without a target. (c) Drop it.

**Recommendation.** (b) now, (a) later if groups use it.

**Decision.** _(open)_

## D-10 · Hiding the check-in streak

**Question.** D16 has "Show my check-in streak · Only me". Under D-2 (b) the
check-in records are public, so anyone could work the streak out.

**Recommendation.** Keep the setting but word it for what it does: "Show my
streak on my profile · Off". It hides the streak on this app's surfaces only,
and the settings row should say so in one line.

**Decision.** _(open)_

## D-11 · How many check-ins, and their names

**Options.** (a) Exactly two, Morning and Evening. (b) Up to three, renameable,
each with its own time, plus "Not in a check-in". (c) Any number.

**Recommendation.** (b). Two by default, named Morning and Evening, which is
what every artboard shows.

**Decision.** _(open)_

## D-12 · Tab order and handedness

**Question.** The current app lets you reorder five tabs (`preferences.navOrder`)
and mirrors the action row for left-handed use. Concept D has four fixed tabs
and no handedness.

**Recommendation.** Drop both from the new UI; leave the preference fields in
the lexicon (old records stay valid). Revisit handedness if the check-in's
bottom actions prove hard to reach one-handed.

**Decision.** _(open)_

## D-13 · Folders

**Question.** Trackers are grouped by check-in in Concept D. Folders
(`to.atpota.tracker.folder`) exist today.

**Recommendation.** Keep folders as a second grouping on Trackers ("Group by:
Check-in | Folder"), with no folder screen of its own.

**Decision.** _(open)_

## D-14 · App name

The sidebar shows "[App name]". Nothing depends on it until the landing page
and PWA manifest (Phase 6 and 7).

**Decision.** _(deferred)_
