# Concept D: decisions

Product questions the design raises that the current app didn't answer. Each
has the options considered, what was decided and the plan items it affects.
To decide or change one, edit its **Decision**, set **Status**, add the date,
and update `spec.md` and `plan.md` if they change. Lexicon changes must stay
additive (new optional fields or new collections), because existing records
and other apps keep reading the old shape.

Status key: `open` · `decided` · `deferred` · `default` (what the code does
now, chosen by Claude while building; the owner hasn't decided it).

| ID | Question | Affects | Status |
|---|---|---|---|
| D-1 | Where check-in setup lives | P1.1, P1.3 | decided |
| D-2 | How "No X today" and check-in completion are stored | P1.1, P1.2 | decided |
| D-3 | Joining a challenge: your tracker or a copy | P5.4 | decided |
| D-4 | Where Charts/dashboards and the Log go | P4.2, P6.8 | decided |
| D-5 | Dark mode (required from the start) | P2.1, every screen | decided |
| D-6 | A default-visibility preference | P1.4, P5.5 | decided |
| D-7 | Cutover: parallel switch or hard swap | Phase 2 | decided |
| D-8 | Wording of the not-encrypted sentence | P6.10 | decided |
| D-9 | Group shared targets | P5.3 | decided |
| D-10 | Hiding the check-in streak | P5.5 | decided |
| D-11 | How many check-ins, and how they're scheduled | P1.1, P1.2, P3.9 | decided |
| D-12 | Tab order and handedness settings | P2.8 | decided |
| D-13 | Folders | P4.1 | decided |
| D-14 | App name | P6.1, P7.2 | deferred |
| D-15 | Is the check-in required? | Phases 3 and 4 | decided |
| D-16 | Where "show my streak on my profile" is stored | P5.5 | decided (rec) |
| D-17 | Keyboard shortcuts setting: synced or per device | P2.8 | decided (rec) |
| D-18 | Week boundary for weekly counts and the rest day | P1.2 | decided (rec) |
| D-19 | How the summary finds a list, time or dataset answer to change | P1.1, P3.7 | decided (rec) |
| D-20 | Do copies follow the default visibility | P1.4 | decided (rec) |
| D-21 | What "No" on a yes/no card writes | P3.6 | decided (rec) |
| D-22 | What a signed-out visitor sees on a shared link | P6.14, P6.19, P7.3 | decided |
| D-23 | What referral rewards promise | P6.15 | decided |
| D-24 | The app's own groups, Open Social groups, or both | P6.10, P6.20 | decided |
| D-25 | What keeps the iOS port current | docs/ios, P7.7 | decided |
| D-26 | What a group closed to you does to your records and writes | P6.20 | default |
| D-27 | Opening a link into a group that isn't yours | P6.20 | default |
| D-28 | Your records in a space this device can't read now | P6.20, P7.6 | default |
| D-29 | Logging to a tracker in a group opened to anyone | P6.20 | default |
| D-30 | Asking a group host which groups you're in | P6.20 | default |

The owner accepted the recommendations on 2026-10-19, with the changes noted
under D-7, D-11 and D-15, and decided D-8, D-22 and D-23 on 2026-10-20 (each
to its recommendation), and D-24 and D-25 on 2026-10-31. D-26 to D-30 came
out of building P6.20 and P7.6 (2026-11-01): each is the default the code
ships with, and none is the owner's decision yet.

---

## D-1 · Where check-in setup lives

**Question.** Each check-in has a name, a schedule, and an ordered list of
trackers; each tracker has the question a check-in asks ("How far did you
run?"). Where are these stored?

**Why it matters.** Every PDS record is world-readable. A record holding
"07:00 and 20:30" publishes your daily routine to anyone who looks.

**Options considered.** (a) Fields on each tracker plus times in
`preferences`, all public. (b) One singleton record, public, times included.
(c) The same record in your personal space: private, but Spaces is alpha and
env-gated. (d) Device-local only: private, doesn't sync.

**Decision (2026-10-19, decided).** (b), without clock times. A singleton
`to.atpota.tracker.checkins` (rkey `self`) holds every check-in's id, name,
ordered trackers and the *shape* of its schedule (D-11). Clock times, random
windows and reminder choices stay on each device; a second device asks when to
remind you there. Each tracker gets an optional `prompt` string (the question;
public is fine). Move times into the personal space once Spaces is stable.

**Note (2026-10-19, reminders, P6.3).** A reminder has to be sent by a server
while the app is closed, so the server has to know when. Turning reminders on
for a check-in on a device sends that check-in's times (or its random window),
days and the device's time zone to the app's backend, never to the PDS: they
sit in two private, service-role-only tables (`sql/024_push_reminders.sql`)
until the device turns the reminder off or signs out. Times stay on the device
for everyone who leaves reminders off. The switch says this in one sentence
("Turning this on sends this check-in's times and time zone to this app's
server, not to your public records."). Design: `docs/design/reminders.md`.

Sketch (P1.1 finalises names):

```
to.atpota.tracker.checkins   rkey "self"
{
  checkins: [
    { id: "evening", name: "Evening",
      trackers: [ "at://…/to.atpota.tracker.number/…", … ],   // in order
      schedule: { kind: "times", count: 1, days: [1,2,3,4,5,6,7] },
      paused: false }
  ],
  pausedUntil?: datetime,     // "Pause check-ins"
  updatedAt: datetime
}
```

## D-2 · How "No X today" and check-in completion are stored

**Question.** "No run today" is a real answer, and streaks need to know when
you checked in. How are these recorded?

**Why it matters.** Logging a 0 would corrupt averages, sums and leaderboards.
A skip stored as an entry would earn XP unless excluded in both
`utils/leveling.js` and the `trackerapp_levels` view (last re-cut in
`sql/025`), and would need excluding from feeds. Working the streak out from
entries alone breaks when a check-in's trackers change.

**Options considered.** (a) An entry with `skipped: true` and no value.
(b) One record per check-in occurrence. (c) Local only.

**Decision (2026-10-19, decided).** (b). One `to.atpota.tracker.checkin`
record per occurrence lists which trackers were answered and which were
skipped. Streaks and "done" read from these records; entries, aggregations,
XP and feeds are untouched. The consumer ignores the collection. These records
are public like everything else (they show when you checked in and what you
said no to); say so where check-ins are set up. "Later" stays on the device.

Sketch (P1.1 finalises names):

```
to.atpota.tracker.checkin   rkey "<checkinId>-<YYYY-MM-DD>-<n>"
{
  checkin: "evening",
  date: "2026-10-18",        // local day
  n: 1,                      // occurrence number within that day
  answered: [ at-uri, … ],
  skipped: [ at-uri, … ],
  startedAt: datetime,
  finishedAt?: datetime
}
```

`n` is 1 for a check-in that runs once a day. A weekly `count` check-in still
keys by the day it happened; its week's progress counts that week's records.
Two devices starting the same occurrence at the same moment write the same
rkey and the later write wins; the answers themselves are entries, so nothing
logged is lost.

## D-3 · Joining a challenge: your tracker or a copy

**Decision (2026-10-19, decided).** Default to your existing tracker when it
is compatible (same substrate, unit, scale and aggregation, and public);
otherwise default to a copy (`joinChallengeByClone`). The other option is
always one tap away. This reverses the shipped clone-first default.

## D-4 · Where Charts/dashboards and the Log go

**Decision (2026-10-19, decided).** The Board on Trackers is your default
dashboard; custom dashboards appear as extra boards you can switch to there,
backed by the existing `dashboard` and `dashboard.widget` records. The Log's
job is covered by Home's week ledger and each tracker's history.

## D-5 · Dark mode

**Decision (2026-10-19, changed by the owner).** Dark mode is a necessity: it
ships with the new UI from the start, not after. Every token has a light and
a dark value (spec §3.3a), every screen is checked in both themes, and the
theme is System, Light or Dark. In dark the check-in stands out by being the
one raised surface instead of the one dark surface.

## D-6 · A default-visibility preference

**Decision (2026-10-19, decided).** Add `preferences.defaultVisibility`
(optional, `public` | `unlisted`; absent means `unlisted`), stamped onto new
trackers like `defaultEngagement`. A space is chosen per tracker, never as a
default.

## D-7 · Cutover: parallel switch or hard swap

**Decision (2026-10-19, decided).** Hard swap. There are no users yet, so the
new shell replaces the old root outright and the legacy UI is deleted in the
same PR (P2.11), after salvaging the logic worth keeping. Features come back as
they're rebuilt. No switch, no parallel tree.

## D-8 · Wording of the not-encrypted sentence

**Shipped** (`SPACE_COPY.notEncrypted` in `src/constants/spaces.js`):
"A space limits who can ask for the data — it is not encryption. Your PDS, and
any app you sign in to, can still read it."

**Proposed in D12:** "A space limits who can ask for the data. It isn't
encrypted: the server that hosts your account, and any app you sign in to, can
still read it."

**Recommendation.** The proposed wording: same facts, no jargon ("PDS"), no em
dash. Either way there's one constant and every space surface shows it
verbatim.

**Decision.** The proposed wording (owner, 2026-10-20). `SPACE_COPY.notEncrypted`
now reads: "A space limits who can ask for the data. It isn’t encrypted: the
server that hosts your account, and any app you sign in to, can still read it."

## D-9 · Group shared targets

**Decision (2026-10-19, decided).** Show a group's combined total without a
target ("268 km together") for now. Add an optional shared-target field on
challenges later if groups use it.

## D-10 · Hiding the check-in streak

**Decision (2026-10-19, decided).** The setting reads "Show my streak on my
profile · Off" and hides it on this app's surfaces only. Its row says in one
line that the check-in records are public, so the streak can still be worked
out by anyone who reads them.

## D-11 · How many check-ins, and how they're scheduled

**Decision (2026-10-19, decided by the owner).** As many check-ins as you
like, each with one of four schedule kinds:

| Kind | What it means | Example | Stored in the record | On the device |
|---|---|---|---|---|
| `anytime` | No schedule; start it yourself | "Weekend review" | kind | nothing |
| `times` | At set times on chosen days | Morning 07:00, Evening 20:30 | kind, `count` per day, `days` | the times |
| `random` | `count` times a day at random within a window | Mood, 3 times between 10:00 and 20:00 | kind, `count`, `days` | the window |
| `count` | `count` times per `period` (day or week), whenever you like | Weigh in, twice a week | kind, `count`, `period` | nothing |

First run creates a Morning and an Evening `times` check-in from D0b's answers.
A tracker can be in several check-ins, or in none.

**Caveat.** Until reminders exist (P6.3, web push from the backend), a `times`
or `random` check-in only shows up when you open the app. That mostly defeats
random sampling, so P6.3 matters more with this decision.

## D-12 · Tab order and handedness

**Decision (2026-10-19, decided).** Drop both from the new UI. The preference
fields stay in the lexicon (old records remain valid). Revisit handedness if
the check-in's bottom actions prove hard to reach one-handed.

## D-13 · Folders

**Decision (2026-10-19, decided).** Keep folders as a second grouping on
Trackers ("Group by: Check-in | Folder"), with no folder screen of its own.

## D-14 · App name

The sidebar shows "[App name]". Nothing depends on it until the landing page
and PWA manifest.

**Decision.** _(deferred)_

## D-15 · Is the check-in required?

**Decision (2026-10-19, decided by the owner).** No. The check-in is one way to
use the app; Trackers is the other, for direct and more granular control
without a guided flow. Anything a check-in does can be done from Trackers:
log any tracker in one tap from the list, or open its page to log any day with
an exact value, edit history and change every setting. Someone with no
check-ins has a complete app, and Home shows today's trackers instead of a
hero. Creating a tracker offers the four steps or one page with every setting.

---

The six below came out of mapping the code (`data-map.md` §9.6). Claude
decided them on its recommendation while building, since the owner had
accepted the earlier recommendations; the owner can change any of them.

## D-16 · Where "show my streak on my profile" is stored

Other people's clients must read it, so it needs a public record. **Decision:**
an optional `preferences.showStreak` boolean (absent means off). It hides the
streak on this app's surfaces only (D-10).

## D-17 · Keyboard shortcuts: synced or per device

**Decision:** per device (local storage). Whether single-key shortcuts suit
you depends on the keyboard and assistive tech in front of you, not on the
account. Default on, switchable off in You (spec §8).

## D-18 · Week boundary

**Decision:** Monday, matching `utils/metrics.js`, for weekly `count`
check-ins and for "one rest day a week". Revisit with locale support.

## D-19 · How the summary finds a list, time or dataset answer to change

Those substrates append entries with fresh rkeys, so a tracker URI alone
doesn't say which entry the check-in wrote. **Decision:** add an optional
`entries: at-uri[]` to the occurrence record (additive), built from the DID,
collection and rkey when the answer is written, so the summary can edit or
delete exactly that entry.

## D-20 · Do copies follow the default visibility

**Decision:** yes. "Track this too" and Duplicate create the copy with
`preferences.defaultVisibility` (absent means off your profile), the same as a
new tracker.

## D-21 · What "No" on a yes/no card writes

**Decision:** a recorded miss (`logNumber(t, 0)`), as the legacy "No" did, and
the tracker counts as answered on the occurrence. For a yes/no tracker "no" is
the value, not a skip. "No run today" on an amount, count or other card is a
skip on the occurrence and writes no entry (D-2).

## D-22 · What a signed-out visitor sees on a shared link

Shared posts and invites link to public pages: a profile, a tracker, a board,
a challenge. On Bluesky the link unfurls as a card (`/s` and `api/og.js`), but
opening it signed out shows the sign-in page first; after signing in you land
on the page. Everything those pages show is already public on the network.

**Options.**
1. Keep it: sign in first, then the page. Nothing to build; a stranger who
   isn't on the app yet meets a wall.
2. Read-only public pages for signed-out visitors: the profile, a tracker, a
   challenge and an activity page render without a session (they read the
   public AppView and PDS, which needs no sign-in), with one bar offering
   Sign in or Create an account and nothing that writes. The gate gains a
   signed-out branch for those routes.
3. Only the challenge page is public (the invite case), the rest asks to sign in.

**Recommendation.** Option 2. The growth loop sends people to these pages,
the data is public either way, and the pages already degrade when the AppView
is dark. It costs a signed-out mode for four screens and a gate change.

**Decision.** Option 2, read-only public pages (owner, 2026-10-20). Plan item
P6.19 builds it: the profile, a tracker, a challenge and an activity page render
signed out, with one bar offering Sign in or Create an account and nothing that
writes.

**Note (2026-10-20, built, P6.19).** The four pages are public
(`app/nav.js#publicPageOf`): a profile and its tabs, a tracker's permalink and
its `/history`, and a challenge and a check-in at either address
(`/challenge/…` or `/activity/…`, or the record's permalink); a board, a
folder, a tracker's `/log` and `/edit`, `/profile` and anything in a space
still show the sign-in. The gate keeps its
`signed-out` phase and lets those routes render; `Shell` frames them in
`app/PublicLayout.jsx` with the bar (`app/PublicBar.jsx`: the foot on a phone,
a banner with the brand on desktop), whose two links carry the page so OAuth
returns to it. Each screen drops what writes on `hooks/useSignedOut.js`, the
store refuses every mutation with no account behind that, likes and replies
show as figures, and Back on a cold visit goes to the owner's profile (a
tracker, a check-in) or, on a phone, to the landing ("What is [App name]?":
a profile, a challenge). Its review found an older hole that shared links
make easy to reach: a link carrying `?session=&did=` signed its visitor into
that account. Now a session is taken only from a sign-in the same browser
started (`oauth-client-backend.js`, its `?signin=` nonce), and `/s` drops
those params. What it leaves open: spec §10.24.

## D-23 · What referral rewards promise

The legacy referral ladder unlocked premium colour schemes at 3 referrals and
supporter perks at 10. Concept D has only System, Light and Dark, so a colour
scheme unlocks nothing visible, and supporter perks are described as coming
soon.

**Options.** Show only rewards that exist (referral XP, the recruiter,
evangelist and ambassador badges, the tier name) and drop the scheme and perk
rungs; or keep the rungs and build what they unlock; or remove the ladder and
keep only the count.

**Recommendation.** Show only what exists, and add rungs back when there is
something real behind them.

**Decision.** Show only what exists (owner, 2026-10-20): referral XP, the
recruiter, evangelist and ambassador badges and the tier name. Rungs come back
when there is something real behind them. The invites page (P6.15) is built
this way.

## D-24 · The app's own groups, Open Social groups, or both

A group here has been a `to.atpota.tracker.group` space anchored on the
account of the person who made it (P6.10). Open Social groups work another
way: a group is an account of its own on a group host (opensocial.fyi is the
reference host), and apps keep their records in the group's spaces, as
atmosphere-online's Rainshare does.

**Options.** Keep only the app's own groups, ported to the current spaces
alpha; replace them with Open Social groups, so every new group is made on a
group host; or offer both.

**Recommendation.** Both. The app's own groups need nothing beyond a PDS that
serves spaces; Open Social groups bring the groups people already belong to.

**Decision.** Both, side by side (owner, 2026-10-31). The app's own groups move
to the October 29 spaces alpha, and the Open Social groups you are in can hold
a challenge, its people and standings in a space of the group's.

**Note (2026-11-01, built, P6.20).** An app-made group is a `…group`
memberspace (its skey a TID) under the account of whoever made it: they add
and remove people, the member list is published as
`com.atproto.memberspace.member` records, and someone added joins by writing
`to.atpota.tracker.membership` (rkey `self`), because a PDS lists a space only
once you have written into it. The alpha has no Leave. An Open Social group's
space is `…hostedGroup` (skey `self`) under the group's own DID: a member who
holds `space.create` adds the app (Add [App name] to this group), the group's
admins decide who reads it, up to anyone, and the host keeps a copy
(`SPACE_COPY.hostedLead`). The backend asks a group host only through
`/groups/host`, and only the hosts in `GROUP_HOSTS` (opensocial.fyi when it is
unset, none when it is `off`). The app never adds people to an Open Social
group or deletes one, and never joins or leaves one: the group's own site does
those. A challenge, its people and its standings work in both kinds; a
group's board is put together from its members' repos through
`/spaces/read`. The defaults this raised are D-26 to D-30.

## D-25 · What keeps the iOS port current

The iOS app is specs only (`docs/ios/`), written from the web app as of
2026-10-19 on `claude/ios-swiftui-port`, and the web app has moved since.

**Options.** Refresh the specs on the working branch; write a drift report and
leave the specs alone; or update the spec branch in place.

**Decision.** Refresh the specs on the working branch (owner, 2026-10-31):
`docs/ios/` now lives on main's line, and a change to the web app that a spec
describes updates that spec in the same change.

---

The five below came out of building P6.20 and P7.6 (2026-11-01). Each is
what the code does now, chosen by Claude while building; none is the owner's
decision yet, and the owner can change any of them.

## D-26 · What a group closed to you does to your records and writes

**Question.** A group can close to you: you were taken out, it was deleted or
switched off, it stopped letting this app in, or it sits on a host this app
doesn't know. What happens to what you wrote there, and to anything new?

**Why it matters.** Your PDS still takes a write into the group's space, but
nobody else will ever read it, so a change that looks saved goes nowhere. What
you wrote there is still yours, and deleting it is the only tidying left.

**Options.** (a) Let writes through as before. (b) Refuse new writes, keep the
records, let deletions go. (c) Refuse deletions too. (d) Drop the records from
this device.

**Default (2026-11-01, pending the owner).** (b). The codes that close a group
are `CLOSED_SPACE_CODES` (`src/constants/spaces.js`), learnt from a read this
session, the refusal this device cached or the group host's word
(`spaceStore#isSpaceClosed`). A new write into the group is refused before
anything changes, with a toast ("This group was deleted. That change wasn’t
saved."); one already queued stays in the outbox, held, until a read says the
group is open again; a deletion still goes. The tracker's page says why in one
line and keeps its controls in reach but switched off. Two things still work:
Stop on a clock that was already running (the session stays on this device),
and More's Delete. The group's page offers Delete what I wrote for every one
of those codes, where this sign-in covers the group's type
(`spaceStore#deleteMyData`, the alpha's `clearRecords` on your own PDS, which
asks nothing of the group's authority or host), and it also discards what is
queued for the group. A challenge in such a group offers no Join, no Invite
and no "Join it to add a note.", says once that the group is closed, and,
when you count it with a tracker there, its foot offers only Stop on a
running clock. History, the journal and the board's inspector
hide an entry's Edit and Delete there, though the store would let that
deletion through. Open: whether deletions should still go (c), and whether
History should offer an entry's Delete in a closed group. Delete what I wrote
across tabs is in `plan.md`.

## D-27 · Opening a link into a group that isn't yours

**Question.** A shared link can lead to a group's page, or to a tracker, a
check-in or a challenge kept in a group. Should the app read it straight away?

**Why it matters.** Reading a group means the backend asks the group's
authority for a credential in your name, and a group host hears from your
account, so opening a link tells whoever runs the group who you are.

**Default (2026-11-01, pending the owner).** Ask first. For a group that is
none of yours (not one you made, one your PDS lists, one the group host lists
you in, or one you opened this session), the page shows "Open this group?"
with the group's address and `SPACE_COPY.openUnknown` ("Opening it tells
whoever runs the group who you are.") and reads nothing until Open it
(`spaceStore#spaceLinkState` 'confirm', `screens/shared/SpaceLinkConfirm.jsx`).
Open it holds for the rest of the session (`confirmSpaceLink`). On an account
where private spaces don't work, the link says it can't be opened here and
never asks. The other option is to read at once, as a public page does.

## D-28 · Your records in a space this device can't read now

**Question.** When a space's read fails, or is refused, what becomes of the
trackers and entries this device already holds from it?

**Why it matters.** A failed read is not an absence (architecture rule 9): an
empty answer taken at its word would wipe someone's private trackers off the
screen and out of the snapshot, and a closed group's records are what Delete
what I wrote has to count.

**Default (2026-11-01, pending the owner).** Keep them, marked `held`, and
never say they are gone (`trackerStore#mergeSpaceData`, `heldCodeFor`):
- the spaces check says no for the account (spaces off, the sign-in doesn't
  cover them, the host doesn't serve them): kept, marked with that reason;
- a space type this sign-in doesn't cover: not read at all, marked
  `not-granted`;
- a read that fails for now (a 5xx, a timeout, the network): kept, marked
  `unreachable` ("May be out of date"), and the load stays partial for as long
  as it lasts;
- a read of your own records refused for good while the space is still in
  your list (a closed group's code, or the alpha's `SpaceNotFound`): kept,
  marked with the group's closed code (`unreachable` in your private space).
  The load stays partial for the first two such loads in a row and takes the
  refusal as its answer from the third (`SPACE_FAIL_LIMIT`), but the records
  stay.

Only a space that leaves your list of spaces takes its records with it. Open:
whether records refused for good should go after some number of loads instead
of staying for as long as the space is listed.

## D-29 · Logging to a tracker in a group opened to anyone

**Question.** An Open Social group's admins can open its space to anyone. What
does that do to a tracker of yours already in it?

**Why it matters.** "A private group" stops being true: anyone can read what
you log there. The alpha still lets a member write into such a space (a
memberspace's `publicRead` doesn't stop a member's write), and an Open
Social host decides who writes by `writableBy`, not `readableBy`.

**Options.** (a) Keep taking your logs, and say plainly that they are public.
(b) Refuse new writes into it, as for a closed group, and hold Log with the
`hostedOpen` line.

**Default (2026-11-01, pending the owner).** (a). A group opened to anyone is
never offered as a place for a new tracker or challenge
(`spaceStore#writableGroups` offers a group host's group only while it keeps
it private), and More's Duplicate makes no copy there: it stays in reach
with "Its group is open to anyone, so a copy can’t go in it."
(`utils/spacesView.js#copyLockOf`), since a copy stays in the repo it came
from; Join doesn't offer a new tracker for a challenge there; and the store
refuses a new tracker in a group host's group it doesn't offer, with a toast
("This group is open to anyone, so a new tracker can’t go in it.",
`trackerStore#createTracker`). A tracker already there reads "Open to
anyone" under Who can see it and in a challenge's Counted with, its rows say
"open to anyone", and the log sheet says "{name}’s group is
open to anyone, so anyone can read this entry and its note." with
`SPACE_COPY.notEncrypted` (`utils/trackerPageLog.js#privacyFor`). Open:
whether (b) is wanted after all.

## D-30 · Asking a group host which groups you're in

**Question.** Should the app ask a group host (opensocial.fyi) which of its
groups you belong to?

**Why it matters.** Each question is made with service auth your PDS mints,
so the host learns your account. With the lookup off, the Open Social groups
you belong to but have never used here don't show.

**Options.** On by default; off by default; ask the first time Groups opens.

**Default (2026-11-01, pending the owner).** Off on each device until you
turn it on: Look them up on Groups and challenges, or "Look up my groups on
opensocial.fyi" on Private spaces, each beside `SPACE_COPY.hostedLookUp`
("This asks opensocial.fyi which groups you’re in."; `spaceStore#setHostedLookup`,
kept per account on this device). While it is off the app asks a host only
about a group your PDS already lists (you wrote into its space) or one whose
link you chose to open (D-27).
