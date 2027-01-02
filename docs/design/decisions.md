# Concept D: decisions

Product questions the design raises that the current app didn't answer. Each
has the options considered, what was decided and the plan items it affects.
To decide or change one, edit its **Decision**, set **Status**, add the date,
and update `spec.md` and `plan.md` if they change. Lexicon changes must stay
additive (new optional fields or new collections), because existing records
and other apps keep reading the old shape.

Status key: `open` · `decided` · `deferred`.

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
| D-14 | App name | P6.1, P7.2 | decided |
| D-15 | Is the check-in required? | Phases 3 and 4 | decided |
| D-16 | Where "show my streak on my profile" is stored | P5.5 | decided (rec) |
| D-17 | Keyboard shortcuts setting: synced or per device | P2.8 | decided (rec) |
| D-18 | Week boundary for weekly counts and the rest day | P1.2 | decided (rec) |
| D-19 | How the summary finds a list, time or dataset answer to change | P1.1, P3.7 | decided (rec) |
| D-20 | Do copies follow the default visibility | P1.4 | decided (rec) |
| D-21 | What "No" on a yes/no card writes | P3.6 | decided (rec) |
| D-22 | What a signed-out visitor sees on a shared link | P6.14, P6.19, P7.3 | decided |
| D-23 | What referral rewards promise | P6.15 | decided |
| D-24 | Measurement system: km or miles, kg or lb | P8.1 | decided |
| D-25 | Whose units a shared figure is shown in | P8.1 | decided |
| D-26 | Many figures on one tracker, and showing some but not others | P8.2, P8.3 | decided |
| D-27 | Areas: a folder with a page of its own | P8.4 | decided |
| D-28 | Workouts: runs, rides and swims with routes | P8.5 to P8.7 | decided |
| D-29 | Signing in: look the account up first, and several accounts on one device | P9.1 | decided |
| D-30 | Pace toward a goal: a date to reach it by, checkpoints, and challenges | P9.2 | decided |
| D-31 | Books and films kept in Bookhive and Popfeed | P10.1 to P10.3 | decided |
| D-32 | Deleting an account | P11.1 to P11.4 | decided |
| D-33 | What a sign-in asks for | the backend's scopes | decided |
| D-34 | Atmosphere Groups: how they relate to private groups, and what they do here | Groups, New group, a group's page | decided |
| D-35 | New trackers start Public, and health ones ask | P12.1 to P12.3 | decided |
| D-36 | Your Bluesky follows and blocks here | P13.1, P13.2, P13.4 | decided; the details are defaults |
| D-37 | A tracker's mark is an emoji, and its colour can be any colour | every screen that draws a tracker, New tracker, a tracker's settings | decided |
| D-38 | Old check-ins follow their tracker off the profile | the feeds, profiles, a check-in's More, a tracker's settings | decided |
| D-39 | Trackers opens on the board | the tab bar, the sidebar, every plain way to Trackers | decided |
| D-40 | Accepting the terms: everyone, once per version | the gate, first run, the legal pages, the backend | decided |
| D-41 | The account's email address: everyone's, for notices; the newsletter and email notifications only by choice | sign-in, the terms step, Settings, the backend, the privacy policy | decided |
| D-42 | The app's mark: its icon and logo | P7.2 | decided |
| D-43 | What is free, and what supporting unlocks: active trackers and custom boards | the store, every screen that logs or makes a tracker or a board, the Support sheet, the Terms | decided; the details are defaults, group size open |
| D-44 | What a pasted link shows | P19.1 to P19.3, `docs/OG.md` | decided |
| D-45 | Trackers suggested from the other apps an account already uses | first run's ideas step, New tracker's From another app | decided, from a mock-up; the numbered details are defaults |
| D-46 | What earns XP, what a level costs, and the badges | Achievements, You, the check-in's summary, the leaderboard, the levels view | **decided** 2026-12-31; built |
| D-47 | Support the app: where it is, its price and what its sheet says | You, Settings, the sidebar, the Support sheet, the backend's status | asked for by the owner; the numbered details are defaults |
| D-48 | What a group may not be called under our domain | New group, a group's edit, `group-host/`, the backend | asked for 2027-01-01; the rules and numbers are defaults |
| D-49 | Search and commands, and a fuller set of keys | the shell, the sidebar, a tracker's page, Settings' Keyboard shortcuts | decided by the owner's ask 2027-01-01; the numbered details are defaults |
| D-51 | Insights: trends on every tracker, a third view in Trackers, and a challenge's lines | a tracker's page, Trackers, a challenge's page, Home, an area | **decided** 2027-01-01, from a mock-up; built on the web; the numbered details are defaults |
| D-52 | Counting visits with Vercel Web Analytics | the web app's boot, the privacy policy | **decided** 2027-01-01 (the owner: add it, and change the policy's no-analytics line); built on the web; the numbered details are defaults |
| D-53 | Trackers is grouped by area until you choose | Trackers' list and board, the Group by select, the iOS app | **decided** 2027-01-01; built; the numbered details are defaults |
| D-54 | How precise a measured tracker is | New tracker, a tracker's settings, every figure of it, the number and dataset lexicons | asked for by the owner 2027-01-01; built on the web; the numbered details are defaults |
| D-55 | Full access without paying: a list admins keep, and Anisota's members | Settings, a page for admins, the Support sheet, the badge, the privacy policy, `sql/037` | **decided** 2027-01-01 (the owner); built; the numbered details are defaults |
| D-56 | The people you follow on Bluesky, from Friends, and a profile that isn't here yet | Friends, someone's profile | asked for by the owner 2027-01-01; built on the web; the numbered details are defaults |
| D-57 | A challenge counts nearly everything a tracker can, with the trackers you have | Start something together, joining, a challenge's More, groups' boards, `sql/036` | **asked for** by the owner 2027-01-01, the design left open; built on the web; the numbered details are defaults |
| D-58 | How a tracker's tile on the board is drawn is its owner's to pick | Trackers' board, New tracker's preview, the six tracker lexicons | asked for by the owner 2027-01-01; built on the web; the numbered details are defaults |
| D-59 | A friend's card is one sitting, with a line for each log | Friends, profiles, a check-in's page, clearing a day, the MCP server, the iOS app | **decided** 2027-01-01 (the owner: "build all four"); built; the numbered details are defaults |
| D-60 | The ideas: a bigger catalogue, goals for the year, and a chip that says what it is | first run's ideas step, New tracker | built as defaults 2027-01-01, for the owner to change |
| D-61 | Feedback: a public board for bugs and suggestions, in userinput.app's records | Settings' Feedback row, `/feedback`, the backend's scopes, the privacy policy | asked for by the owner 2027-01-01; built on the web; the numbered details are defaults |
| D-62 | A press on what a friend logged opens it as a sheet | Friends, profiles, a check-in's page | **decided** 2027-01-01 (the owner's ask); built on the web; the numbered details are defaults |
| D-63 | You is your profile, with Settings a press away | You, Settings, someone's profile | **asked for** by the owner 2027-01-01, the design left open; built on the web; the numbered details are defaults |
| D-64 | Times read 12-hour, and the account can pick 24-hour | every time of day on the web, Settings, the preferences and private settings lexicons | asked for by the owner 2027-01-01; built on the web; the numbered details are defaults |
| D-65 | Friends opens on All when Following has nothing new | Friends | asked for by the owner 2027-01-02; built on the web; what counts as nothing new and the other numbered details are defaults |
| D-66 | Moderators act on reports in the app, on our own server; the person isn't told | every More menu with Report, Settings, the index's read rules, the backend, link previews | **decided** 2027-01-01; the numbered details are defaults |
| D-67 | A challenge can be won by the longest streak, or by the most weeks or months; who won, and doing it again | Start something together, joining, a challenge, groups' boards, the challenge lexicon, `sql/039` | asked for by the owner 2027-01-02, the design left open; built on the web; the numbered details are defaults |
| D-68 | Updates: the news about the app, written in it, in standard.site's records | `/updates`, Notifications, Settings, the landing's foot, the backend's scopes, link previews, the privacy policy | asked for by the owner 2027-01-02, the design left open; built on the web; the numbered details are defaults |
| D-69 | A tracker can count records that name you: new followers, mentions | From another app in New tracker and a tracker's settings, the ideas, the number and challenge lexicons, the privacy policy | asked for by the owner 2027-01-02, the design left open; built on the web; the numbered details are defaults |
| D-70 | The people who look after our group host see which groups are on it and how many people are in each, and never who | Settings, the group host, the backend, the privacy policy | asked for by the owner 2027-01-02, how far it goes left open; built on the host, the server and the web; the numbered details are defaults |
| D-71 | Admin: one page for the app's own side, and how much the app is used | Settings, Moderation, People with full access, the server's database (`sql/040`), the privacy policy | asked for by the owner 2027-01-02, the design left open; built on the web; the numbered details are defaults |
| D-72 | Bluesky things open in the Bluesky app you pick, from a list we keep | a profile's More, a post's View, the composer, Settings, the preferences and private settings lexicons, the privacy policy | asked for by the owner 2027-01-02; built on the web; which apps are listed and the other numbered details are defaults |
| D-73 | One group on our own host after logging on seven days; five at a time for supporters | New group, the Support sheet, the backend, the group host's gate, `sql/041` | the rule and its numbers **decided** 2027-01-02; the numbered details are defaults |
| D-74 | A yes or no to do so many times a month shows this month, a slot for each time | Trackers' board and list, a tracker's page, Home, the check-in's card, New tracker's preview | asked for by the owner 2027-01-02, the design left open; built on the web; the numbered details are defaults |
| D-76 | A plus in the middle of the tab bar: log or start something from anywhere | the phone's tab bar in both apps, a new sheet, Home's and Trackers' headers | **decided** by the owner 2027-01-02, from drawings; built on the web and written for the iOS app; the numbered details are defaults |
| D-77 | A new tracker's emoji and colour follow its name, until they are picked by hand | New tracker, first run, the emoji sheet | asked for by the owner 2027-01-02, the design left open; built on the web; the numbered details are defaults |
| D-78 | Inviting friends is in easy reach, an invite can be to the app, a challenge or a group, each with its own card, and bringing friends who use the app earns months as a supporter: 3 for 3 friends, a year for 10 | The invite sheet and its links, Friends, You, the sidebar, Settings, Support, first run, the server, SQL, the privacy policy | decided by the owner 2027-01-02, in two messages; built on the server and the web; the numbered details are defaults |
| D-79 | A tracker of your articles can count only the publications you pick, one or several | From another app in New tracker and a tracker's settings, the number and challenge lexicons, the iOS app's core | asked for by the owner 2027-01-02, the design left open; built on the web; the numbered details are defaults |
| D-80 | Trackers are dragged into your own order on the board | Trackers' board and list, an area, a check-in, the six tracker lexicons | asked for by the owner 2027-01-02; built on the web; the numbered details are defaults |
| D-81 | Community challenges: ones the app itself hosts, that anyone on it can join, on a page of their own, with a section on Groups and challenges, a place on Friends and a line in everyone's notifications; and a target everyone in a challenge reaches together | The community page, Groups and challenges, Friends, Notifications, making a challenge, a challenge's page, the challenge lexicon, SQL, link cards, the privacy policy | asked for by the owner 2027-01-02, the design left open; the shared target decided by the owner the same day; built on the web; the numbered details are defaults |
| D-82 | Coffee kept in Arabica: brews with their beans, recipe and rating | New tracker, a tracker's page, new sheets, suggestions, the ideas, the sign-in's scopes, the privacy policy | asked for by the owner 2027-01-02, as Books and Films are; built on the web; the numbered details are defaults |
| D-83 | New group says as you type whether an address can be had, with a check or a cross, and an admin may use a name kept for us | New group, the fields, the server's groups endpoints | asked for by the owner 2027-01-02, with a phone shot; built on the server and the web; the numbered details are defaults |
| D-84 | The two kinds of group have two names: a group is an Atmosphere Group, a private group on someone's account is a circle | Everywhere a group is named | **decided** 2027-01-02, the owner saying yes to the word and the New group words; the numbered details are defaults |

The owner accepted the recommendations on 2026-10-19, with the changes noted
under D-7, D-11 and D-15, and decided D-8, D-22 and D-23 on 2026-10-20 (each
to its recommendation). On 2026-11-02 the owner decided D-24 to D-28: D-24,
D-25 and D-26 to their recommendations, D-27 named Areas, and D-28 with the
four answers recorded there; D-27 supersedes part of D-13. On 2026-12-16 the
owner asked for D-29 (anisota's sign-in and account switching). D-34 (groups) was
decided on 2026-12-01, on a branch merged on 2026-12-27. D-36 (Bluesky's follows
and blocks) is the owner's of 2026-12-27; its numbered details aren't. D-37
(emoji and any colour) was asked for by the owner on 2026-12-27, from a
mock-up. D-38 (old check-ins follow their tracker) is the owner's of 2026-12-29,
and D-39 (Trackers opens on the board) the owner's of 2026-12-31.
D-40 and D-41 (the terms, and the account's email address) are the owner's of
2026-12-31, each to one question; their numbered details are defaults chosen
while building. D-41 stands on the owner's earlier email branch (#170: the
address at sign-in, two opt-ins, sending through Resend), which the owner
chose to keep the same day.
D-43 (the free limits) is the owner's of the same day, its two boards too; ten
trackers and the numbered details are defaults, and group size is still theirs to decide.
D-44 (what a pasted link shows) is the owner's of the same day: they picked
the Board from three drawn options; its numbered details are defaults chosen
while building.
D-45 (trackers suggested from an account's other apps) is the owner's of the
same day, from a mock-up; its numbered details are defaults chosen while
building.
D-46 (levels) is the owner's of the same day too, drafted for them and taken with
one change.
D-47 (Support the app, more prominent, with its price) was asked for by the owner
on 2027-01-01 in one message over a phone shot; where it went and every word are
defaults chosen while building.
D-48 (group names under our domain) was asked for by the owner on 2027-01-01; what
it refuses, and the five a day, are defaults chosen while building.
D-49 (Search and commands, and the keys) is the owner's ask of 2027-01-01, in
one message and with no mock-up; every numbered detail is a default chosen
while building, none yet reviewed.
D-53 (Trackers grouped by area) is the owner's of 2027-01-01, in one sentence;
its numbered details are defaults chosen while building.
D-54 (how precise a measured tracker is) is the owner's of the same day, from a
phone shot; its numbered details are defaults chosen while building.
D-55 (full access without paying) was asked for by the owner on 2027-01-01 in
one message; its numbered details are defaults chosen while building.
D-57 (more kinds of challenge, counted with the trackers you have) is the
owner's ask of the same day; how it works was left to the build, so every
numbered detail is a default, none yet reviewed.
D-58 (how a tracker's tile is drawn) is the owner's of the same day too, from
another; which pictures there are, which goals start as their progress and
the numbered details are defaults chosen while building.
D-59 (a card per sitting) is the owner's of the same day, from a phone shot and
four proposals they took whole; its numbered details are defaults.
D-62 (what a friend logged opens as a sheet) is the owner's of the same day;
they named what the sheet might hold, and its numbered details are defaults,
none yet reviewed.
D-63 (You is your profile) is the owner's of the same day, in one sentence; its
numbered details are defaults chosen while building.
D-65 (Friends opens on All) is the owner's of 2027-01-02, put as a question; its
numbered details are defaults, the three days first.
D-66 (moderators' controls) is the owner's of 2027-01-01: in the app on our own
server, the person not told in this first pass, the controls on the web and in
the iOS app. Its numbered details are defaults chosen while building.
D-68 (Updates) is the owner's of 2027-01-02, in one message that named the
pieces (written in the app, from their account or the brand's, in everyone's
notifications, a page of its own, standard.site); how each works is a default
chosen while building, none yet reviewed.
D-69 (trackers that count records naming you) is the owner's of 2027-01-02: new
Bluesky followers, with a goal, out of Microcosm's index. The rest is a default
chosen while building, none yet reviewed.
D-70 (Groups we host) is the owner's of 2027-01-02, in one message that named what
they want to see and that it not go too far; its numbered details are defaults
chosen while building.
D-72 (which Bluesky app things open in) is the owner's of 2027-01-02, in one
message that named Aturi's waypoints package, a list we curate and a setting for a
default; which apps are on the list and how it works are defaults chosen while
building, none yet reviewed.
D-74 (a yes or no to do so many times a month) is the owner's of 2027-01-02, with
three phone shots; what it looks like is a default chosen while building.
D-77 (the emoji and colour follow the name) is the owner's of 2027-01-02, in one
message that said what it should feel like; its numbered details are defaults
chosen while building.
D-78 (inviting friends) is the owner's of 2027-01-02: what is earned, that only a
friend who uses the app counts, that it be easier to find, and that an invite
may be to a challenge or a group with a card of its own. How each works is a
default chosen while building, put to them before it was built.
D-79 (which publications count) is the owner's of 2027-01-02, one publication or
several; how it is picked and stored is a default chosen while building, none yet
reviewed.
D-80 (dragging trackers into your own order) is the owner's of 2027-01-02, and so is
the word "displayed"; where an order is kept and how the drag feels are defaults
chosen while building, none yet reviewed.
D-81 (community challenges) is the owner's of 2027-01-02, in one message that said
what it should be and left how open ("maybe there's like a community section or
something"); its numbered details are defaults chosen while building. Asked the
same day whether everyone should be able to reach one target together, the
owner said "yes!" (§14).
D-82 (coffee) is the owner's of 2027-01-02, in one sentence that named Arabica
and Books as the model; its numbered details are defaults chosen while building.
D-83 (an address checked as it is typed, and reserved names for admins) is the
owner's of 2027-01-02, in two sentences with a phone shot; its numbered details
are defaults chosen while building.
D-84 (a group or a circle) began as the owner's note of 2027-01-02 and was decided
the same day from a proposal; its numbered details are defaults.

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
`app.ethogram.checkins` (rkey `self`) holds every check-in's id, name,
ordered trackers and the *shape* of its schedule (D-11). Clock times, random
windows and reminder choices stay on each device; a second device asks when to
remind you there. Each tracker gets an optional `prompt` string (the question;
public is fine). Move times into the personal space once Spaces is stable.

**Since D-50 (2027-01-01)** the times are also kept in the personal space, where the
account has one, and a check-in itself can be private.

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
app.ethogram.checkins   rkey "self"
{
  checkins: [
    { id: "evening", name: "Evening",
      trackers: [ "at://…/app.ethogram.number/…", … ],   // in order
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
`sql/023`), and would need excluding from feeds. Working the streak out from
entries alone breaks when a check-in's trackers change.

**Options considered.** (a) An entry with `skipped: true` and no value.
(b) One record per check-in occurrence. (c) Local only.

**Decision (2026-10-19, decided).** (b). One `app.ethogram.checkin`
record per occurrence lists which trackers were answered and which were
skipped. Streaks and "done" read from these records; entries, aggregations,
XP and feeds are untouched. The consumer ignores the collection. These records
are public like everything else (they show when you checked in and what you
said no to); say so where check-ins are set up. "Later" stays on the device.
Since D-50 a check-in can be private, and then so are its occurrences.

Sketch (P1.1 finalises names):

```
app.ethogram.checkin   rkey "<checkinId>-<YYYY-MM-DD>-<n>"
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

**Changed by D-35 (2026-12-27):** absent now means `public`, and a health
tracker takes no default at all.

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
challenges later if groups use it. (It was added on 2027-01-02, for every
challenge, a group's too: D-81 §14.)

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

**Superseded in part (2026-11-02) by D-27.** A folder gets a page of its own
and becomes a system. The group-by on Trackers stays, as
"Group by: Check-in | Area" since D-27 named them Areas (built in P8.4).

## D-14 · App name

The sidebar showed "[App name]" until there was one. Nothing depended on it
until the landing page and PWA manifest.

**Decision (2026-12-27, decided by the owner).** **Ethogram**, at
**ethogram.app**. An ethogram is a term from ethology, the study of animal
behaviour: the catalogue of an animal's behaviours that observations are
recorded against.

The name is `src/constants/app.js#APP_NAME`, with two copies that can't import
it: the backend's OAuth `client_name` (`backend/lib/config.js`) and the iOS
app's `AppInfo.swift`. The code's own identifiers keep the working title
"tracker" (the `trackerapp` schema, package names, storage keys).

**Copy (2026-12-31, decided by the owner).** The app's own words don't
explain the name or take a naturalist's or field-notes voice. The tagline
(`APP_TAGLINE`) is "Track anything in your life, alone or with friends."

**The lexicons (2026-12-27, decided by the owner)** moved from
`to.atpota.tracker.*` to `app.ethogram.*`, before launch and with no migration:
records under the old names are read by nothing. The iOS app's Apple identity
followed the same day, also the owner's decision, before anything was
registered with Apple: the bundle id is `app.ethogram`, the App Group
`group.app.ethogram`, the URL scheme `app.ethogram`, the App Store products
`app.ethogram.supporter.monthly` and `.yearly`. They can't change once a build
is uploaded. They are not lexicons, though they begin the same way: a Handoff
type is `app.ethogram.activity.…` and a Health key `app.ethogram.health.…`, so
none is ever the name of a record.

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

Note (P8.6): what happened elsewhere that day is linked the same way when
the check-in is opened, a clock started on a card and stopped anywhere, a
game played on its page, and a workout imported from a file (an `auto`
row, never a backfill; one import answers one check-in), so the card isn't
asked again and the summary draws the import's route.

## D-20 · Do copies follow the default visibility

**Decision:** yes. "Track this too" and Duplicate create the copy with
`preferences.defaultVisibility` (absent means off your profile), the same as a
new tracker.

**Changed by D-35 (2026-12-27):** absent means Public. Copying a health tracker
asks who can see it; any other duplicate is never more visible than its
original.

## D-21 · What "No" on a yes/no card writes

**Decision:** a recorded miss (`logNumber(t, 0)`), as the legacy "No" did, and
the tracker counts as answered on the occurrence. For a yes/no tracker "no" is
the value, not a skip. "No run today" on an amount, count or other card is a
skip on the occurrence and writes no entry (D-2).

## D-22 · What a signed-out visitor sees on a shared link

Shared posts and invites link to public pages: a profile, a tracker, a board,
a challenge. On Bluesky the link unfurls as a card (`/s` and `api/og.js` then; D-44 since), but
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
tracker, a check-in) or, on a phone, to the landing ("What is Ethogram?":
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


## D-24 · Measurement system

**Question.** A runner in Ohio thinks in miles and pounds, one in Lyon in
kilometres and kilograms. How does the app know which, and does it hold across
every tracker?

**How it works now.** A tracker's `unit` is a free-text label (32 characters)
and its number is stored in whatever unit was typed. Nothing converts it. A
challenge only accepts trackers whose unit text matches its own
(`utils/challenge.js#compatibleTrackers`), so a tracker in miles can't join a
challenge in km, and a friend's run reads "5 km" to everyone.

**Options considered.** (a) Keep free text and convert on display by
recognising unit words ("km", "Km", "kms"): no record change, but fragile,
lossy at low precision, and the leaderboard SQL would need a factor per row.
(b) Store physical quantities in one base unit and convert only at the edges
(typing and showing), with the system as a preference. (c) A preference that
only picks the unit new trackers start with: nothing converts.

**Decision (2026-11-02, decided by the owner).** (b).

- A tracker that measures a physical quantity names its `dimension`, and so
  does a form's column (`#field`). For those, the stored value is a base unit
  at a fixed scale per dimension (distance in metres, mass in grams), and
  `unit` and `scale` hold that base unit and scale. A reader that knows
  nothing about `dimension` (another app, an agent following Agent access, an
  older build) still reads a true figure: "5230 m".
- Everything else keeps its free-text unit, as now: glasses, pages, words,
  books, money. Currency is not a measurement system and never converts.
- `preferences.units` is `metric` or `imperial`. Absent, it follows the
  device's region (imperial for the US, Liberia and Myanmar, metric
  elsewhere). A Units row in settings changes it.
- A tracker or a column can pin the owner's unit (`unitOverride`): a swimmer in
  a yards pool in a metric country types and reads yards on that tracker. It
  changes only what the owner sees and types; viewers get their own system
  (D-25).
- Conversion happens at the edges only: a typed figure converts to the base
  unit on the way in, and every printed figure converts on the way out. Goals,
  comparisons, sums and challenge totals all work in base units, so rounding
  never decides whether a goal is met.
- A dimension locks once entries exist (`utils/trackerForm.js#locksFor`), as
  `scale` does.

The dimensions (P8.1 finalises the list and each stored scale):

| Dimension | Stored as | Metric | Imperial |
|---|---|---|---|
| distance | metres | km | mi |
| short distance (pool, track) | metres | m | yd |
| elevation | metres | m | ft |
| length (height, waist, rainfall) | metres at scale 4 | cm, mm | in |
| mass | grams | kg | lb |
| volume | millilitres | ml, L | fl oz |
| temperature | hundredths of a °C | °C | °F |
| speed | metres a second, scaled | km/h | mph |
| pace | worked out, never stored | min/km | min/mi |

**Against it.** No strong argument. What it costs: a tracker made before P8.1
has no dimension and stays free text (there are no users yet, so this is test
data); for a dimensioned tracker the stored scale is no longer the shown
precision, so P8.1 picks the decimals per unit (5.23 km, 3.25 mi, 82.4 kg);
and every place that prints a figure goes through one units module.

**Known limit.** Two systems don't fit everyone. In the UK road distances are
in miles and body weight often in stone, with metric otherwise: a UK runner
pins miles on their running tracker, but friends' runs still read in km.
Per-dimension overrides on `preferences.units` would be an additive change if
that matters.

Sketch (P8.1 finalises names):

```
app.ethogram.number   (and the dataset's #field)
{
  dimension?: "distance",   // absent: a free-text unit, as now
  unit: "m", scale: 0,      // with a dimension: the stored base unit
  unitOverride?: "yd",      // the owner's unit on this tracker
  …
}

app.ethogram.preferences
{ units?: "metric" | "imperial", … }
```

## D-25 · Whose units a shared figure is shown in

**Question.** Looking at a friend's run, a challenge's standings or a feed
card, whose units do I see?

**Decision (2026-11-02, decided by the owner).** Each viewer's own. A 5 km run
reads "3.1 mi" to someone on imperial; a challenge set at 100 miles reads
"160.9 km" to someone on metric, and so do its standings.

- What a person wrote stays as written: a challenge called "100 mile
  November" keeps its name, and a note that says "easy 5k" isn't rewritten.
  Only figures convert.
- A pinned unit (D-24's `unitOverride`) is the owner's; a viewer gets their own
  system's unit of the same kind (yards read as metres on metric).
- Text written once for everyone is in the writer's units: a Bluesky post and
  its OG card (the share link carries the sharer's system), the check-in
  summary's share, an invite.
- An export is in the exporter's units and names the unit in each column head;
  the JSON export is the raw records.
- The leaderboard SQL converts nothing: every participant's figures are
  already in base units. The consumer promotes `dimension`, so the standings
  can leave out a tracker whose dimension doesn't match the challenge's.

## D-26 · Many figures on one tracker, and showing some but not others

**Question.** A run has a distance, a time, a pace, a heart rate, an elevation
and a route, and a watch records all of them. A tracker with one figure and
one goal can't hold that. Should each figure be a tracker of its own
("sub-trackers"), or should one tracker carry them all? And with one tracker,
how does someone show their distance but keep their heart rate to themselves?

**Why it matters.** Every PDS record is world-readable and on the firehose. A
figure's privacy is decided by where it is stored, not by where the app shows
it: a heart rate hidden on your profile while it sits in the public record is
hidden from nobody who reads the record. A route can show where someone lives.

**Options considered.**
(a) Sub-trackers: a tracker per figure, each with its own visibility. One run
becomes five or six records that must stay in step; a feed card stitches them
back together; a check-in asks six questions about one run; deleting a run
deletes six records.
(b) One tracker: its figures are fields of each entry and the summaries over
them are metrics, everything as visible as the tracker. Simple, but all or
nothing.
(c) As (b), plus a visibility per field. Public and off-your-profile fields
stay in the entry; private fields go into a private part of the entry in your
private space.
(d) As (b), plus a switch per metric that only changes what this app shows.
Honest only if it says the figures stay public; it hides nothing from anyone
reading the record.

**Recommendation.** (c). It keeps the ease of one tracker (one entry per run,
one question in a check-in, one card) and gives a really private figure where
spaces work:

- A field takes the same three words a tracker does: Public, Off your profile,
  A private space. Off your profile keeps the value in the entry but out of
  the feed, the profile, posts and OG cards, as `unlisted` does for a tracker;
  the screen says the value is still in the public record.
- A field is never more visible than its tracker (a tracker in a space is
  already wholly private).
- A metric is as private as its most private input, and the editor says which
  input makes it public ("Pace uses Distance and Time, and both are public").
  A metric can't be hidden on its own while its inputs are public: anyone can
  work it out.
- An entry with private fields is two records: the entry (its public and
  off-your-profile fields) and its private part in the personal space, with
  the same rkey, naming the entry. A private record may name a public one,
  never the reverse (the leak rule, `utils/spaceUri.js#sameRepo`). Both ride
  the outbox, each keyed to its own repo; the owner's reads join them by rkey;
  deleting the entry deletes its part. Everyone else, and the AppView, only
  ever see the entry.
- Names and goals are not private: fields, metrics and their goals are defined
  in the tracker record, so "Heart rate" and its target are as visible as the
  tracker even when the values are private. Settings say so beside a private
  field. Private definitions could come later.
- A challenge can't count a private field, as a space tracker can't join a
  public challenge.
- Where spaces don't work (`ENABLE_SPACES` off, or the host doesn't support
  them) the third word isn't offered, as for trackers today.
- A tracker with no private field is unchanged: one record per entry.

**Metrics.** A tracker carries `metrics[]` in its own record, the way a form
carries `rollups[]` (a rollup works within one row, as reps × weight; a metric
summarises entries over time). A metric names what it reads (a field, a rollup,
the value or the count), an aggregation (sum, mean, max, min, latest, count)
and a period (day, week, month, all time). It is derived, never stored, through
the series code goals already use (`utils/goals.js`'s `resolveSeries`,
`utils/analytics.js`). Each metric can carry its own goal and shows as its own
row under the tracker and its own tile on the tracker's page. The tracker's
`goal` stays its main goal: the one Home, check-ins, challenges and linked
milestones read. Metrics start on forms and workouts (D-28), then number
(the week's total, the longest day) and time (per category).

Sketch (P8.2 and P8.3 finalise names):

```
a tracker (a form first; later number, time, workout)
{
  fields: [ { key: "hr", label: "Heart rate", type: "number",
              visibility?: "public" | "unlisted" | "private" }, … ],
  metrics?: [ { key: "week-km", label: "This week", basis: "field",
                field: "distance", aggregation: "sum", period: "week",
                goal?: { …#goal } } ],
  …
}

app.ethogram.entryPart   in the personal space, rkey = the entry's rkey
{ entry: "at://did:…/app.ethogram.entry/3k…", fields: [ … ], route?: … }
```

The personal space's declaration gains the new collection (additive).

**Decision (2026-11-02, decided by the owner).** (c), the recommendation: one
tracker, a visibility per field, and private fields in a private part of the
entry in the personal space.

## D-27 · Areas: a folder with a page of its own

**Question.** Running is more than one tracker: the runs, a resting heart
rate, a VO2 max, a race plan and the challenges you're in. Where do they come
together? The app groups trackers by when (check-ins) and for looking at
(boards). Folders group them by what, but D-13 kept them as a group-by on
Trackers with no page.

**Options considered.** (a) Leave D-13 as it is. (b) Every folder gets a page
and becomes a system. (c) A new kind of record beside folders. (d) Parent and
child trackers: D-26's option (a), and every per-tracker rule (check-ins,
challenges, likes, privacy, the leak rule) would need one for children.

**Decision (2026-11-02, decided by the owner).** (b). It supersedes D-13's "no
folder screen of its own".

- The record stays `app.ethogram.folder`: its `members` already hold
  trackers and challenges in order. Every folder is a system; there aren't two
  kinds.
- The page is the folder's permalink (`/profile/:actor/app.ethogram.folder/:rkey`,
  through `app/RecordRoute.jsx`): each member's figure this week, the
  trackers' metrics (D-26), the challenges' standings, a project's progress,
  and editing the members. Trackers keeps its group-by.
- A template can make a whole system at once: its trackers, the folder and
  their order. First run's personas become system templates (today first run
  makes their trackers one at a time with no folder, so the bundle is lost
  after setup).
- A public folder can't name a space tracker (the leak rule). A system that
  mixes public trackers with private ones (a resting heart rate in your
  private space) lists the private ones in a private part in the personal
  space, the same pattern as D-26.
- Signed out, a folder still shows the sign-in (D-22). Whether someone else's
  public system becomes a public page is a later question.

**The name (2026-11-02, decided by the owner): Areas.** "Groups" and "Spaces"
were taken (private groups and private spaces) and "Sets" collides with sets
and reps. The UI says Area and Areas; the record and the code keep `folder`.
Below, "system" is the working word this decision was written with.

## D-28 · Workouts: runs, rides and swims with routes

**Question.** Runs, rides, swims, walks and hikes have a distance, a time, a
heart rate, an elevation and often a route, and watches record all of it.
Today Running is one km figure a day (two runs on one day are added by hand),
there is no cycling template, and nothing in the data model holds a place.

**Options put to the owner.** A seventh kind (`app.ethogram.workout`,
distance as its `value`, so public standings and XP sum it) or a mode of the
form kind; routes private by default, public and trimmed, or off unless turned
on; map tiles from OpenFreeMap, self-hosted Protomaps, or no basemap; and
whether a native companion app (HealthKit, Health Connect) is part of it.

**Decision (2026-11-02, decided by the owner).**

1. **A mode of the form kind**, as Cricket is a mode of games. A workout
   tracker is an `app.ethogram.dataset` with `entryMode: "workout"` and a
   `sport` (run, ride, swim, walk, hike, row): its columns are the known
   workout fields (distance, moving time, elevation gain, average and maximum
   heart rate, cadence, calories), each optional, distance and elevation with
   D-24's dimensions. No new collection, no SQL migration, no consumer change.
   The cost the owner accepted: a form's entries omit `value`, so a workout
   has no public challenge standings (challenges on it are on-device
   self-progress, as for every form) and earns XP per active day, as forms do.
   Its figures, goals and summaries come from D-26's metrics (this week's
   distance, pace or speed, the longest, the count).
2. **Routes are off unless turned on.** A workout tracker keeps no route until
   its owner turns routes on in its settings, and then picks where they go:
   Public, with the start and end trimmed before the route is written (once
   written, it is on the firehose for good), or A private space (D-26's private
   part), offered only where spaces work. The route is a simplified line in the
   entry (an encoded polyline of a few hundred points, a few KB). The full
   track is never stored.
3. **No basemap.** The route is drawn as a line in the tracker's colour, an SVG
   like the charts, on cards, tiles, a workout's page and the OG card. No map
   tiles, no map library, nothing fetched from a third party, and no street
   names under the line.
4. **A native companion app is planned for later**, not built now. Workouts
   come in through GPX and FIT import in the browser (almost every watch
   exports them). An import keys each workout by the source's own id (a
   deterministic rkey), so importing the same file twice, or the companion app
   later, never duplicates a workout; imported entries are marked as
   connected entries are (`auto`), so manual logs stay apart. The companion
   app's design (how it signs in, which records it writes, how it keys them) is
   written down in `docs/design/companion-app.md`. Not Strava: its API terms
   since late 2024 let an app show a user's Strava data only to that user,
   which rules out the social side (reported, not read from Strava's own text).

Templates: Running, Cycling, Swimming, Walking and Hiking workouts, and
Running and Cycling areas (D-27).

---

## D-29 · Signing in: look the account up first, and several accounts on one device

**Question.** The sign-in sent a typed handle straight to the backend, which
redirected to whatever host the handle resolved to: nobody saw whose account
it was or where they were going until the host's page loaded. And a device
held one account: signing in as a second replaced the first.

**Decision (2026-12-16, asked for by the owner: "more like the pattern we use
in Anisota").**

1. **Look the account up, then go.** Continue resolves the handle (the public
   profile, the DID document's PDS, and the authorization server the PDS
   names) and asks "Is this you?" with the account's face, name and handle,
   then "Continue at bsky.social": the host's own name on the button. It signs
   in by the DID. A host's address skips the lookup; a lookup that can't ask
   offers Continue anyway.
2. **Several accounts on one device.** The BFF already kept a session per DID;
   the device now lists the accounts it has signed in with (public fields
   only), keeps a token for each signed in, and moves one active pointer.
   Welcome back opens the sign-in when the list isn't empty. Signed in, the
   Accounts sheet (from You's and Settings' Accounts row) switches (a reload
   into the other account), adds one through the same lookup, and signs out
   of or forgets another. Signing out of the account you're in carries on as
   the next one signed in here. No backend change.

What it leaves open is spec §10.32 (reminders reach one account per browser,
another account's queued writes kept on sign-out, a switch reloads). Built as
P9.1.

## D-30 · Pace toward a goal: a date to reach it by, and checkpoints

**Question.** A reach goal could carry a `deadline` since the substrate
recut, and the presets wrote one ("Read 24 books this year"), but nothing
set it, read it or showed it: a goal said how far there was to go, never
whether you would get there in time. `utils/pace.js#targetPace` and the
challenge's `challengeView.js#paceLine` worked the projection out and
nothing drew either. Should a goal say whether you're on pace, and can a
goal have stepping stones that shape that pace?

**Decision (2026-12-17, asked for by the owner: "let people have trackers
that calculate or project momentum towards something, see projections, see
if you're on target", and "an arbitrary way to add a milestone towards your
goal that might help impact the projections").**

1. **Which goals.** A reach goal that builds over time: a total over all
   time ("in all"), a count (a journal's entries, a game's matches, a
   form's rows) or a latest reading (a weight to come down to). A goal
   that starts again each day, week or month (a total or an average over a
   period, a per-day benchmark, a counter's reading, which is the day's)
   already says how far there is to go in its period, and takes neither a
   date nor checkpoints. Streaks, ranges, limits and a workout's moving
   time (typed in hours, stored in seconds) take neither.
2. **By when.** The goal's optional date (`deadline`, as stored, the
   day's noon UTC so it is the same day in every zone). Setting one stamps
   the goal's new `startDate` (today); the plan runs from there. A goal
   without one (a preset's, another app's) reads from the tracker's
   `createdAt`. What the goal counts does not change unless its owner
   says so (8): a total is still the total over all time, so the plan
   starts from the figure the goal stood at on its start day (the last
   reading on or before it, for a reading).
3. **The pace.** A straight line from the start to the target on the date,
   bent through any dated checkpoints. You're on pace while your figure is
   at or past where the line stood at the start of today (a count compares
   whole numbers). Words: "17 books to go, on pace for 31 Dec.", "17
   books to go, 3 books behind the pace for 31 Dec.", "3 books to go,
   past 31 Dec." At this rate (the rate since the start, carried to the
   date, a count in whole numbers) shows once a tenth of the plan, at
   least 3 days and at most 14, has gone, and only where it agrees with
   the pace. To get there is what is left over the days left, per day, week
   or month, whichever first reads 1 or more, else the lot over the time
   left ("1 book in 15 days", "3 books in 5 weeks", "4 books in 6
   months"); a reading's is per week, per day in its last
   week.
4. **Checkpoints.** Up to 12 stepping stones on the goal (`checkpoints`),
   each a figure short of the target, an optional name and an optional
   date of its own, on or after the plan's start and on or before the
   goal's date. A dated checkpoint bends the pace line: a plan that starts
   slow and speeds up says you're on pace while you follow it; with no
   date on the goal, the line runs to the last dated checkpoint. One
   whose day passed short of it bends the line through where the goal
   stood that day instead, so the pace from then on is judged from there.
   Each reads Reached (the day the goal's figure first got there), the
   next one its figure to go, and a dated one whose day passed short of it
   "Missed by 2". They are part of the goal: no record of their own,
   derived like the goal's status, never stored as reached.
5. **Where it shows.** A number tracker's head (its bar gets a mark where
   the line is today, and its note the pace); a Pace section and a
   Checkpoints section on the tracker's page, which carry the goal's
   figure and the pace when the head doesn't (a journal's head is its
   week); the Goal row says the date ("24 books in all by 31 Dec").
   Trackers' rows, the board's tiles, Home's rows and the check-in say
   the pace in a few words (10); someone else's tracker doesn't.
6. **Challenges.** A challenge with a target that adds up gets the same
   pace over its own dates, from nothing at its start: "On pace, 462 km
   at this rate." or "Behind the pace, 13.3 km a day gets you there."
   ("… reaches 400 km." on Home's card, which doesn't print the target),
   on its page under your figure and on Home's challenge card. A challenge's
   goal takes no checkpoints, and a template never carries a tracker's
   goal.
7. **Copies.** Duplicate and Track this too keep the date and the
   checkpoints and start the plan again from the day of the copy, as
   Start again does (9).

**Amended (2026-12-17, the owner's follow-up: "fix these things … and
smaller enhancements that would make things more flexible and better …
sometimes you don't know all the checkpoints up front", on spec §10.33's
open questions).**

8. **Counting from a date.** A total in all or a count may count only
   what is logged from the plan's start (`countFrom: 'start'`; absent or
   `'all'`, everything, as before): settings ask what it **Counts**,
   Everything or From a date (with the date). The goal engine itself
   reads it (`goals.js#countFromDay`), so the goal's status, its
   celebration, a linked project step, auto-share's goal trigger and every
   figure agree; the head's label is "Since 9 Oct" and the goal's words
   "24 books from 1 Jan to 31 Dec". It is the owner's choice: a preset's
   dated goal counts everything, so back-dated logs count.
9. **Start again.** Once a plan's date has gone by, or a total or a count
   is met before it, the page offers Start again: the same plan from
   today, or from the day after its date when that went by within the
   month (renewed on 3 Jan, "by 31 Dec" runs 1 Jan to 31 Dec), a date a
   whole number of months from the start staying so (31 Dec stays the
   year's end), others moving by as many days but never past the date; a
   total or a count counts from the new start. It saves at once, with
   Undo, and says beside it which dates it would run between. A goal
   shared to Bluesky as it is reached posts again for the new start (it
   counts from it), never for a date or a checkpoint added to a goal
   counting everything.
10. **Pace in a few words** on Trackers' rows, the board's tiles (this
   week), Home's tracker rows, the check-in's card (as it stood before
   the check-in's day) and the summary: "on pace", "3 books behind the
   pace", "past 31 Dec" after the goal's figure ("3 books to go, past 31
   Dec" where the line prints none); nothing on a plan's first
   day, when every plan is on pace, nor once met.
11. **A checkpoint reached toasts** as a goal met does, once ("Halfway
   reached · Books", "Checkpoint reached · Books"); the furthest when a
   log passes two, only "Goal reached" when it meets the goal too, and
   nothing for an edit to the goal (a lower target, Start again and its
   Undo): the goal as edited is where the next toast counts from.
12. **Checkpoints as you go.** A checkpoint may be dated without a date
   on the goal (8 and 4); the page's Checkpoints (or Pace, with none)
   offers Add once none is still ahead, opening the Goal section with one
   added from where the goal stands now. A checkpoint dated before the
   plan's start, or not past one dated before it, is marked and stops
   Save, as one at or past the target or after the date already did.
13. **The goal form keeps what it doesn't show**: a reach's cadence ("8
   glasses a day") and a reading's period survive an edit while the
   amount's shape is unchanged (before, saving any edit dropped them).

**Amended (2027-01-01, the owner, from a phone shot of New tracker's goal
step on New Year's Day, a Films goal being set by hand, From and By when
each a date to pick: "we need to make yearly goals be easy to set without
picking dates").** The ask is the owner's; the details below are defaults.

14. **This year.** Counts has a third choice between the two, **This
   year**: the goal counting from 1 January to reach by 31 December of the
   year it is picked in, with no date to pick, and From and By when not
   shown while it is picked (the goal's line says both: "12 films from 1
   Jan to 31 Dec"). It is the goal 8 already stores (`countFrom: 'start'`,
   `startDate`, `deadline`), so there is no lexicon change and every
   reader knows it: the pace, checkpoints, the head's "Since 1 Jan" and
   Start again (9), which is how it runs again next year. It is not a
   period beside a day, a week and a month: the shared `#goal`'s `period`
   is a closed list with no year, a total a week starts again by itself
   and this does not, and five choices do not fit that row on a phone.
   Leaving This year puts back what the form held before it. A goal whose
   two dates are this year's ends reads back as This year; last year's
   reads as the dates it has. Books and Films, whose pages read by the
   year, start their Reach as this year's, at 12. A reading ("75 kg") has
   By when alone, as before.

The lexicon change is additive: `startDate` and `checkpoints` (`#checkpoint`:
`value`, `date`, `name`) and, with the amendment, `countFrom` (knownValues
`all`, `start`) on the shared `#goal` of the number, time, list, dataset
and game records; the challenge's `#goal` is unchanged. Nothing server
side. What it leaves open is spec §10.33. Built as P9.2 and its
follow-up, P9.3; 14 as P9.4.

## D-31 · Books and films kept in Bookhive and Popfeed

**Question.** People keep their reading in Bookhive and their films in Popfeed,
the two apps on the Atmosphere for each (`docs/books-and-films.md`, the
feasibility study, has the numbers and the evidence). A tracker here could
count those records already (From another app), but not add to them: logging
a book still meant going to Bookhive. Could a tracker here be the place you
log a book or a film, with the record landing where those apps read it?

**Decision (2026-12-17, asked for by the owner: "separate book and movie
trackers ... with a nicely designed form for entering that data").**

1. **Two kinds, Books and Films.** New tracker offers them after A game:
   Books keeps your shelf in Bookhive (`buzz.bookhive.book`), Films your
   diary and watchlist in Popfeed (`social.popfeed.feed.log`,
   `…listItem`, `…list`, `…review`). TV, books in Popfeed and the other
   kinds of work Popfeed holds are not in this decision.
2. **Their record is the record of truth.** A book or film tracker is a
   connected number tracker whose connection is fixed at create: Books
   counts finished books on the day `finishedAt` names, Films counts
   Popfeed diary entries for films on `experiencedOn`. So goals ("24 books
   this year"), streaks, metrics, challenges and XP work as for any
   connected tracker, and an edit made in Bookhive or Popfeed comes back on
   the next load. No new collection, no lexicon change, no SQL, no
   consumer change.
3. **A form of its own.** The tracker's page draws the shelf (Reading, Want
   to read, Finished, Didn't finish) or the diary and watchlist, and its
   sheet finds the work (Bookhive's own search for a book; Wikidata for a
   film) and writes it: where it is, the dates, progress, stars and a
   review. Stars are half stars, 1 to 10 in the record, as both apps
   store them.
4. **Written as their apps write.** Over the network, not through the
   outbox: read the record, change only what the sheet edits, keep every
   field this app doesn't know, write back with `swapRecord`. Never an
   invented ID (Bookhive drops a book whose `hiveId` isn't in its
   catalog). Find before create: one record per book, one list item per
   film per list. Write access to their collections is asked for the first
   time it is needed (the step-up), declared in the client metadata as
   integrations.
5. **No TMDB at first.** Wikidata gives a film's TMDB and IMDb IDs, which is
   what Popfeed keys films by, with no key and no fee; what it can't give is
   a poster, so a film draws without one here. TMDB's commercial terms are
   an open question (spec §10.34).
6. **Public, and said once.** A book or film is public in its app whatever
   this tracker's Who can see it says, so these trackers are Public or Off
   your profile, never in a space, and the sheet says where it is saved.

7. **A place by percent, and books in progress on the goal (2027-01-01,
   asked for by the owner: book tracking "more compatible with not
   specifying necessarily a current page number. You could do pages, but I
   think also maybe defaulting to percentages", raised as you read, and
   "those percentages for in progress books could maybe somehow display on
   the tracker's progress visually somehow, because currently I've started
   reading a book and my goal tracker says 0 of 24").** The sheet keeps
   your place by percent or by page, percent first; a percent is
   Bookhive's own `bookProgress.percent`, so nothing of ours is added to
   its record and no book is migrated. The head of a Books tracker keeps
   the books finished as its figure (what the goal, a challenge and XP
   count), draws what is read of the books in progress as a lighter
   stretch after the bar's fill, and says it in words. These are defaults
   the owner may change: the figure could count part books instead, and
   the words could name the book. Not decided: a log entry for each
   update (the owner's "that would create a new entry in your log or
   something"). Bookhive keeps only the latest place, so a history needs a
   record of this app's own (plan P10.6).

Built as P10.1 to P10.3, and §7 as P10.4. What it leaves open is spec
§10.34, and P10.5 and P10.6.

## D-32 · Deleting an account

**Question.** The iOS app offers Create an account, so Apple asks that an
account can be deleted in it (5.1.1(v)), and nothing on either platform did.
The account belongs to the person's host and works in every other Atmosphere
app: no permission we ask for lets us delete it. What can Delete account be?

**Decision (2026-12-25, chosen by the owner).** Of the three choices put to
him (a page in the app, no Create an account on iOS, or submitting as it was
and arguing), the first: one Delete account page in Settings, on the web and
on iOS. The rest was settled in the design, and §19 of the contract lists what
is still his to change.

1. **Two things, each said for what it is.** *Delete my [App name] data*: every
   `app.ethogram.*` record in the repo and in the private spaces, all that
   our server keeps, and this device's copies. *Delete my whole account*: the
   host's own page, in the browser.
2. **Told first, asked once.** The page counts what goes and says what stays:
   posts and photos that are other apps' too, copies elsewhere, comments by
   other people. The confirmation names the groups that go for everybody.
3. **The app does it, with the person watching.** No server deletes in the
   background. Closed half way it asks at the next launch, never by itself, and
   Stop keeps what is left.
4. **It never says more than it did.** "Your data is deleted" stands only when
   nothing is left; else each thing that is left is named, with why.
5. **Nothing comes back.** While it goes on nothing of the account is written
   from this device; another device hears it from the server and empties itself.
6. **The network's own word counts too.** The consumer deletes an account's
   copy when its host says it is gone, and after 90 days when it is only paused.

The whole contract is `docs/design/account-deletion.md`: built as P11.1 to
P11.3, on in the web app since 2026-12-27; the consumer's part and the iOS
build are left (P11.4). What it leaves for the owner is its §19.

## D-33 · What a sign-in asks for
**Question.** The consent page listed 24 record types by their technical
names, and a first book or film still needed a second trip to the account's
host ("Let Ethogram save to Bookhive"). What should signing in ask for?

**Decision (2026-12-27, the owner's ask).**

1. **Ethogram's own records as one line.** The published permission set
   `app.ethogram.authFull` ("Full Ethogram access"), in place of the 23. If
   the host can't look it up, the sign-in asks again with the list.
2. **Bookhive's and Popfeed's records too**, so Books and Films save at once.
   The cost: everyone's consent page names them, whether or not they track
   books or films. A session from before still gets them through the step-up.
3. Any other app's records are asked for when they are connected, as before.

## D-34 · Atmosphere Groups

[Atmosphere Groups](https://www.atmospheregroups.org/) (the `org.atgrp.*`
spec, beta) makes a group an account of its own (a DID) on a group host, with
roles, a join policy and its own spaces, the same in every app that supports
the spec. The app already had private groups: a space anchored on its
creator's account with a member list, its name in a folder record. Four
questions, asked of the owner with the spec, its lexicons and group-host read
(`docs/GROUPS.md`).

**How the two relate.** Options: replace private groups with Atmosphere
Groups; keep both; join only. **Decision: keep both** (owner, 2026-12-01). New
group asks which kind; a group of its own and a private group on your account
sit in their own sections on Groups and challenges. (Since D-84 the private one is
called a circle on screen.)

**Where new groups start.** Options: a host set in config; opensocial.fyi (the
reference host, whose `fyi.opensocial.*` names differ from the spec's); no
creating. **Decision: set in config** (`GROUP_HOST_URL`, e.g. your own deploy of
group-host). Groups on any host that speaks `org.atgrp.*` can be joined and run.

**What a group does here.** Of challenges and trackers, join/invite/leave,
admin in the app, and moderation: **the first three** (owner, 2026-12-01).
Moderation (reports to a group, a queue, labels) is left to the host's own
tools; the app does respect a group's `!takedown` labels when it reads.

**Acting as the group.** Options: a per-person session (each admin signs the
app in as the group; the host narrows it to their roles); one shared session
an admin authorizes, with the app checking roles itself; console only.
**Decision: per-person** (owner, 2026-12-01).

Built as `docs/GROUPS.md` describes. Where the work met something the spec
doesn't settle, it says so there: group-host starts groups through its own
`org.atgrp.internal.createGroup`, not the spec's `prompt=create`, and the app
asks its `getJoinRequest` for a waiting request.

**Later the same day, the rest of admin, finding and notifications** (owner,
2026-12-01: "editing roles and groups and discovering groups and
notifications, or at least getting things ready"). Admin in the app now
covers making, changing and removing roles, rules, who can see the group, who
takes part in tracking, listing it for finding, invites sent, and deleting the
group. Groups that publish a declaration show in Find a group once the
consumer indexes them. Notifications: in-app rows for an invite, being let in
and people waiting, and invites by push through the spaces beta's notify
registration (ready, untested against a real PDS). Moderation stays out, as
decided above.

## D-35 · New trackers start Public, and health ones ask

**Question.** Every new tracker started Off your profile (D-6), so most of
what people track would never reach a friend unless they changed it. Should
trackers start Public, and what about the ones that say something about
someone's health?

**Decision (2026-12-27, the owner's).** New trackers start Public. A health
tracker has no default: it can't be made until who can see it is picked. Both
apps do the same.

1. **What counts as health.** Anything linked to Apple Health; and, logged by
   hand, weight, sleep, mood, heart rate, blood pressure, cycle, symptoms,
   medication and alcohol. Water, steps and workouts logged by hand are
   ordinary trackers.
2. **A name is matched by words.** `utils/healthData.js` reads a tracker's name
   (and a unit of bpm or mmHg) against an English list. It will miss some: a
   name in another language, or a word that isn't in the list ("Fibro"). Those
   start Public like any other tracker. It asks about a few that aren't health
   ("Cycle to work"), since asking costs a press and a miss can publish
   something. A form's own columns aren't read.
3. **Nothing is chosen for you.** New tracker and first run show Public and Off
   your profile with neither picked, and Create, Done and First check-in wait.
   "New trackers start as" still sets the start of every other tracker, and
   never a health one's. New area asks for each health tracker it would make.
4. **Copies ask too.** Track this too and Duplicate were one press. For a health
   tracker they ask who can see the copy first, and the answer is what it gets.
   Any other duplicate of a tracker that is off your profile stays off it.
5. **A workout's heart rate** was Public with its workout (spec §10.30 left it
   open). That column now has no default either, wherever a workout is made. A
   challenge's clone has nobody to ask, so its heart rate starts Off your
   profile, unless heart rate is what the challenge counts.
6. **What exists stays as it is.** No tracker already made changes, on either
   app, and neither does an account that chose what its trackers start as. An
   account that never chose now starts them Public.
7. **On iOS**, where a figure from Apple Health is kept is a separate question
   with its own default, Only on this iPhone, and copied figures are still
   written Off your profile, even into a Public tracker (I-44).
8. **Not known, so not Public.** Until the account's preferences have been read,
   a new tracker starts Off your profile: it can be made Public later, and a
   record on the firehose can't be taken back.

**The words stay honest.** Off your profile is still a public record, and the
question says so wherever it is asked (`trackerForm.js#VISIBILITY_MEANS`). Only
a private space keeps a tracker off the firehose, and an unanswered question
never offers more than that.

**For someone qualified to check.** Article 25(2) of the GDPR asks that, by
default, personal data isn't made accessible to an indefinite number of people
without the person's intervention. A Public start for ordinary trackers may sit
badly with that, and data about health has rules of its own (Article 9). This
decision was not reviewed by a lawyer, and nothing here is legal advice.

## D-36 · Your Bluesky follows and blocks here

**Question.** First run offers your Bluesky profile. Most people arriving also
have follows and blocks on Bluesky, and start here following nobody and with
nobody blocked. Should they be offered those too, and how?

**Options.** Copy them once into this app's own follows and blocks; or read
them live, the way Use Bluesky reads the profile.

**Decision: live, from the records that are already there** (the owner,
2026-12-27: "Live from Bluesky", and "just support and use the existing
follower records"). `app.bsky.graph.follow` and `app.bsky.graph.block` count
here for an account that says so. Nothing is copied into this app's records,
and this app never writes or deletes a Bluesky one.

What follows from that, chosen while building it and open to change:

1. **The setting** is `bskyGraph` in the preferences record:
   `{ follows, blocks, unfollowed?, unblocked? }`. Follows and blocks are
   separate. First run asks in the profile step, both on at the start, and
   only Finish writes it; Settings has it as Bluesky follows and blocks.
2. **Undoing one here** can't touch Bluesky's record, so it is an exception,
   kept in the same public record (at most 2,000 of each), and the toast says
   Bluesky still has it. Following them again here takes the exception away.
3. **A block wins over a follow**, wherever each came from.
4. **Who is here.** Most people on such a list don't use this app. Counts,
   lists and the feed have only those who do; a button on someone's page
   knows them all.
5. **Both ways.** Other people's follows and blocks have to count too, or a
   Bluesky block would hide you from nobody. So the consumer keeps an index of
   the two lists for the accounts that turned this on, for as long as it is
   on, and the app offers nothing until that index is there.
6. **Being followed** this way is told once, as any follow is, when the
   person followed is here. A block never is.
7. **No XP** for a Bluesky follow: it was made elsewhere, and a list of
   thousands would be a level for nothing. Your data's file and Delete
   account have this app's own records only.
8. **Left out**: mutes, which Bluesky keeps private; blocks through a
   moderation list; and past the newest 10,000 of either list.
9. **iOS** has the same, over the same setting
   (`docs/ios/port/27-bluesky-graph.md`).

## D-37 · A tracker's mark is an emoji, and its colour can be any colour

Until now a tracker had one of seven colours, and its emoji (`icon`, offered
only as suggestions from its name) was never drawn: it and the name picked
one of 21 line glyphs. The owner asked what choosing an emoji and a colour
would be like, then for a mock-up that puts emoji first, and then, from the
mock-up, to build it (2026-12-27).

**The mark.** Options: keep the line glyphs; emoji beside the glyphs; emoji
as the mark. **Decision: the emoji is the mark**, on every screen that draws
a tracker. The line glyphs stay for what is not a tracker (New tracker's
kinds, navigation, actions).

**Which emoji.** Options: a short suggested list; a full search. **Decision:
every emoji, searched**, with suggestions from the tracker's name first.

**Required.** **Decision: an emoji is picked when a tracker is made** (the
owner: "you have to pick an emoji"). How that was built, and where it is
looser than the words:

- New tracker asks after the name; the step's button reads "Pick an emoji".
  (Since D-77 it takes one from the name and never asks.)
- A workout, Books and Films start with their own, replaceable.
- First run, where nobody is asked field by field, writes one for each idea.
- A tracker made before this is not asked and nothing is written for it: it
  wears a stand-in from its name or kind until its owner picks. Saving its
  settings never requires one. This is the builder's reading of "when
  making", so existing trackers are never blocked; say if every tracker
  should be asked.

**The colour.** Options: more swatches; a hue slider over fixed lightness; any
colour. **Decision: any colour**, kept as a hex in the existing `color` field
(the lexicons already allow one, so there is no lexicon change and no SQL),
with the six named colours still one tap away. Every colour has to stay
readable in both themes, so about one in four is drawn a shade darker or
lighter than picked (spec §3.3); the record keeps what was picked and the
sheet says when it happens.

**Where an emoji sits.** On the colour's tint in lists and tiles, on a white
tile on a solid (a check-in card, a tracker's head): an emoji carries its own
colours, so it is never drawn white on the solid as the glyphs were.

Built as spec §3.3 "A colour of your own", §6 "One emoji and colour per
tracker" and "Emoji and colour", and §10.39 (what it leaves open: emoji
differ by platform, no skin tones, readers that know only the six names).
The iOS app has it too (plan P14.4; `docs/ios/README.md`). Where it means to
differ is iOS spec 00's C-285 to C-289, and its one question for the owner
I-135 (the system's colour picker, or a field like the web's).

---

## D-38 · Old check-ins follow their tracker off the profile

A check-in is saved with its tracker's visibility of that moment, and the feeds
and profiles went by that alone. So a tracker switched to Off your profile kept
its old check-ins in both. Its settings said so ("What you logged before keeps
the visibility it was logged with."), but the privacy policy says a tracker set
that way stays out of the feeds and off your profile.

Options: hide the old ones too; keep them and say so in the policy; leave both
as they were. **Decision (2026-12-29): hide them too.** A check-in shows in the
feeds and on a profile only while its tracker is public **and** it is itself.

- No record is rewritten. The app reads the view `trackerapp_feed_entries`
  (`sql/033`), which asks the tracker each time, so it takes effect as soon as
  the tracker's record is indexed. Your own items ask the same of the store
  (`utils/feedItem.js#entryOnProfile`).
- Back to Public, the check-ins that were public return. What was logged while
  it was off stays off: making a tracker public never publishes its history.
- One check-in of a tracker that is off your profile can no longer be made
  public by itself, so its More doesn't offer it. One of a public tracker can
  still be taken off.
- Levels, challenges and the check-in's own page don't change: they never went
  by this, and a record that is off your profile can still be looked up.

The iOS app does the same (plan P15.2).

---

## D-39 · Trackers opens on the board

Trackers has two views, the list (D4) and the board (D5, DD3). The tab bar and
the sidebar opened the list, and the board was one press further.

**Decision (2026-12-31, the owner: "the board should be the default view of
trackers rather than list"): the Trackers place opens on the board.**

- The tab bar, the sidebar and every plain way to Trackers (Back from a
  tracker opened cold, "Your trackers", Home's "All trackers", Cancel in New
  tracker) go to the board: `app/nav.js#TRACKERS_PATH` is `BOARD_PATH`.
- **Both views keep their addresses**: `/trackers/board` is the board and
  `/trackers` the list (`LIST_PATH`), so a link made before this opens what it
  opened, and the iOS app, which reads the same addresses, agrees with the web
  about each. The other reading, the board at `/trackers` and the list at a new
  address, was left: it changes what every old `/trackers` link opens and
  needs a redirect kept for good. Say if the address should move.
- What only the list does still goes to the list: archived trackers ("See
  archived trackers", "See them in the list") and areas (an area's Back and
  Open on Trackers, `AREAS_PATH`; New area).
- The switch still reads List | Board, as drawn; only what is chosen when you
  arrive changed.
- D-15 stands: everything can be done from Trackers. The board's tiles take
  the same one-tap actions, and the list is one press away.

The iOS app follows since the same day: it opens Trackers on the board the
first time, and on the view its scene last showed after that (iOS spec 00,
C-307).

---

## D-40 · Accepting the terms

**Question.** The terms and the privacy policy were pages a person could read
(the landing's foot, Settings' About, the host's sign-in page), and "By using
it, you agree" was the whole of the agreement. Nothing recorded that anyone had
seen them, so the 30 days the arbitration opt-out counts "from first accepting
these terms" had no first day. Who is asked to accept, and when?

**Options.** New accounts only, as a step of first run; everyone, once; nobody
(leave it as it was).

**Decision (the owner, 2026-12-31): everyone, once.** A new account meets the
step before first run. The few accounts that already exist meet it once, at
their next launch. The server keeps each acceptance with the terms' version and
date, so a material change later can ask again.

Chosen while building, and open to change:

1. **A step of the gate, not a route** (`app/gate.js`'s `terms`, after a
   deletion, before first run and the app): one page in the sign-in pages'
   column, at every address but the legal pages, which open beside it so they
   can be read and lead back. The way out is Sign out.
2. **One press agrees.** "Agree and continue", under a line that says what the
   press means and the age the terms ask for. No box to tick first: the button
   is the act, and a box that only unlocks a button is one more thing to miss.
3. **The server keeps it, not the account's records** (`sql/034`,
   `trackerapp_terms_acceptances`: the account, the version, the date the pages
   carried, which app, when). An acceptance in the public repo would publish it
   and could be written by any app. The first acceptance of a version stands.
4. **Versions.** `TERMS_VERSION` (`src/constants/legal.js`) is what is asked
   for. Raise it only for a change people must agree to again; a rewording moves
   `POLICY_DATE` alone. Someone who accepted an earlier version reads "Updated
   terms and privacy" and the date.
5. **It fails open.** The gate asks only on what this launch's own session
   check said. Offline, with a backend that has nowhere to keep acceptances
   (before `sql/034`), or on a failed read, nobody is held and nothing comes up
   over a page already drawn. So the step can't lock anyone out of their own
   data, and it is not a security control.
6. **The app goes on loading behind it.** The store loads and syncs while the
   page is up, so agreeing opens the app at once. An account that existed
   before is not held still the way a deletion holds it.
7. **Delete account deletes the acceptances** with everything else the server
   keeps (`docs/design/account-deletion.md` §3.2).
8. **iOS** has the same step since 2027-01-01 (plan P17.3; iOS spec 00, C-311),
   not in a build yet.

## D-41 · The account's email address

**Question.** The app knew no way to reach anyone: no address, no list. The
owner asked for the address on each account, read with the account's
permission at sign-in, to have a list of the people who use the app, for
notices now and perhaps notifications and onboarding by email later. Whose
address is kept, and what may be sent to it?

**Options.** Only those who ask (an opt-in in Settings, the permission asked
for then); everyone's, at sign-in.

**Decision (the owner, 2026-12-31): everyone's.** Sign-in asks the account's
host for permission to read the address (`account:email`, its own line on the
host's page), and the server keeps it for every account whose host gives it.
It may be used for notices about the account, security and changes to the
terms. Anything else by email (tips, onboarding, news) goes only to someone
who said yes to that, separately: permission to read an address at sign-in is
not consent to marketing mail in the EU, the UK or Canada.

Chosen while building, and open to change:

1. **Off until switched on.** `ENABLE_EMAIL=true` on the backend, after
   `sql/034` is applied and the policy's words are live. Off, sign-in asks for
   nothing new and nothing is kept.
2. **From the host, and nowhere else.** The backend reads
   `com.atproto.server.getSession` with the account's own sign-in, at each
   sign-in. Nothing a browser sends is ever kept as an address, and there is
   no field to type one in. A sign-in whose host gives none removes the row.
3. **Never stored on the device, never in a record.** The session answer says
   only whether an address is kept. Settings reads the address when it opens,
   to say where the two choices send to, and holds it in memory.
4. **A host that says no still signs in.** A host that refuses the new
   permission is asked again without it (`scopes.askInTurn`), as for spaces.
   Whether a host lets a person untick that one line is the host's to decide,
   and has not been seen.
5. **People already signed in** have no such permission on their sign-in. The
   address comes with their next one (sessions last 30 days); until then
   Settings shows no email rows for them.
6. **Two separate yeses, each off to begin with.** The newsletter (tips,
   onboarding and news) and email notifications (at most one message a day
   listing what the app's own notifications hold). Both are rows in Settings,
   shown only where an address is kept; the newsletter is also a box on the
   terms step ("Also email me the newsletter: tips and news about Ethogram"),
   drawn only where an address is kept. Each is kept with when it was last
   changed, and sent only to an address the host says is confirmed.
7. **Sending is built and not connected.** Mail goes through Resend
   (`backend/lib/email-send.js`), with an unsubscribe link signed per account
   in every message and the company's postal address in its foot. Nothing
   sends until `RESEND_API_KEY` and `EMAIL_FROM` are set (`docs/SETUP.md`
   §9a). There is no sender yet for a notice to everyone, and no onboarding
   sequence (`docs/EMAIL.md`).
8. **Stopping.** Delete account deletes the address. Someone who only wants
   the address gone asks through Contact, and the owner sets `withheld` on
   their row (`sql/034`): the address and both choices are cleared and no
   later sign-in keeps it again. There is no switch for that in the app, by
   the decision above.
9. **The policy** names the address, what it is for, where it comes from, who
   sends the mail and how long it is kept (`src/constants/legal.js`, effective
   2026-12-31). It was written from the code, and nobody qualified has read it
   against data protection law.
10. **iOS** signs in through the same backend, so with the switch on an
    account that signs in there is asked for the same permission and its
    address is kept. The App Store privacy label has to say so before a build
    goes to review (`docs/ios/app-review.md`).

## D-42 · The app's mark: its icon and logo

**Question.** The app had a placeholder for a mark: the check-in's ink tile
with a white dot and its halo (P7.2, artboard D0a), drawn before the app had
a name. With the name decided (D-14), what is the mark?

**Decision (2026-12-31, chosen by the owner from drawn options).** A sheet
of days, tilted, on two sheets of paper, on the ink tile ("Paper"). Each row
of the sheet is a tracker in one of the label colours and each cell a day; the
filled cells spell an E. It says what an ethogram is, a record kept against a
catalogue, in the app's own parts: the ledger's cells, the labels' colours,
the check-in's ink.

1. **One drawing.** `src/ui/brandMark.js` holds the geometry and no colour;
   `src/ui/BrandMark.jsx` draws it in the app, and `markSvg` builds the same
   drawing as a file for the icons (`scripts/icons/render-icons.mjs`), the
   brand kit (`scripts/brand/render-brand.mjs`) and the share card
   (`api/og.js`). Nothing draws the mark from numbers of its own.
2. **A picture, not a surface.** Its colours are the `--brand-*` tokens, the
   same in light and dark. The rows are the label solids as they were on the
   day it was drawn, and stay if a label's colour is ever changed. Its tile
   is `--checkin`, so in dark it lifts off the page with the ring every
   solid gets there.
3. **Where each form goes.** The full square for a store or a home screen
   that rounds the icon itself (`apple-touch-icon.png`); rounded with clear
   corners for the installed app's icon; the stack at 0.81 for a maskable
   icon and 0.87 for a profile picture a site cuts to a circle. The tile's
   corner radius is 22.37% of its side wherever the mark rounds itself (the
   app drew a third before).
4. **Small.** Under about 24px the three sheets run together, so the
   favicon draws the two nearest sheets a little larger. The notification
   badge, which a phone draws as a silhouette, is the sheet in white with
   the E cut out of it and the paper fainter behind.
5. **The name beside it.** In the app the mark never stands alone: the name
   sits beside it in Gabarito at 800, as before. The wordmark that begins
   with the mark's E in cells is drawn only on a banner, not in the app.

The brand kit (`brand/`: icons, profile pictures, five banners, and which
file goes where) is generated from the same drawing. Not checked: whether
the mark resembles an existing trademark; that search is the owner's to
make before it is registered or relied on. The artboards still draw the
dot (spec §10.42). The iOS app draws the same picture: its icon and the
mark beside its name are written from this drawing by
`ios/Tools/export-mark.mjs` (`docs/ios/port/10-design-system.md` §3.6). That
was done on Linux, where the app can't be built, so nobody has seen either
in a simulator yet.

## D-43 · What is free, and what supporting unlocks

Until now supporting the app gave a badge and nothing else
(`docs/SUPPORTERS.md`), and nothing in the app was limited. The owner asked for
something simple to charge for, then chose limits over paid features
(2026-12-31): "Let's start by capping active trackers and custom boards. No
charge for specific features though".

**Decided by the owner.**

- Active trackers and custom boards are capped, and supporting lifts both.
- **No feature is paid.** Metrics, From another app, workout import, colours
  and the rest work the same for everyone.
- **The app enforces the caps on use, not only on making.** What is in your
  repo doesn't matter: a tracker made by another app or an agent counts, and
  past the cap this app doesn't let you use it. A cap on New tracker alone
  would be walked around by writing the record some other way.

**The numbers: 10 active trackers and 2 custom boards.** Ten was proposed and
not objected to; the owner made one board two (2026-12-31). One area template adds 3 to 7 trackers, so a
cap of 3 or 4, common in habit apps, would break first run. There is no usage
to go by yet (two accounts in the index, 4 trackers at most), so they are a
guess, and they live in one place on the server so they can be raised without
an app release.

**Defaults, for the owner to change.**

1. **What counts**: every tracker of yours that isn't archived, wherever it is
   kept and whoever wrote it. Not one made by joining someone else's challenge
   (`joinedVia: 'clone'`), while that challenge runs.
2. **Past the cap, the extra ones are read only**, as an archived tracker is:
   you see them, their history and their figures, and can export, archive or
   delete them; you can't log to them, a check-in doesn't ask about them, and
   a connected one stops counting. Nothing is ever deleted or hidden.
3. **Which ones stay usable**: the oldest 10. Archiving one lets the next in,
   so archiving is how you choose, with no new record and the same answer on
   every device.
4. **The same rule when support ends**, after 30 days. The other way, letting
   everything made while supporting go on working, would make one month's
   support a lifetime's.
5. **Boards**: the board at `/trackers/board` is always free. Past the cap the
   oldest custom board can be edited and the others only looked at.
6. **When the app can't tell** whether you are a supporter (offline, the
   status failing), it goes by the last answer this device had, and with none
   it limits nothing.
7. **Never limited**: logging to a tracker you can use, history, export,
   privacy, deleting, blocking and reporting, joining a challenge or a group.
8. **Off until it can be paid for.** The caps are switched on by the server,
   once Stripe works on the web and the App Store products are approved.

**How far it holds.** For anyone using this app, on the web or iOS, it holds
whatever is in their repo. The rule runs on their device, since the app works
offline, so a modified copy of the app could skip it. The server doesn't
refuse the writes instead: the outbox drops a write that is refused for good,
so a mistake there would lose what somebody logged.

**Open: groups of more than 5 on our host.** The owner: "maybe also you can't
have groups on our server of more than 5 people in size?" It can be done, with
three things to settle first.

- group-host has no setting for it (0.16.0; read at `df9a0ee`). People join
  through our backend from this app, which can refuse the sixth, but the
  host's own console and other apps ask the host directly. Holding it for them
  takes a check in front of the host, or a change to group-host.
- So, as with trackers, the cap would be on use: past 5 people, with nobody
  who runs the group supporting the app, its challenges here are read only,
  however the sixth got in.
- Who pays is whoever runs the group, but who is turned away is the sixth
  person, who may be new to the app. That is a reason for a higher number
  (10), or for leaving it until groups are in use.

It would reach only Atmosphere Groups at `groups.ethogram.app`. A private group
is kept on its creator's own host, and a group on another host isn't ours.

Built on the server and the web the same day (Phase 18), and off until Stripe can
take a payment and the two numbers are in the backend's environment.

## D-44 · What a pasted link shows

**Question.** A link to the app got a preview only when the app's own share
buttons made it (`/s?…`, P7.2's card). A page's own address, copied from the
browser, got none: the shell has no tags of its own and link readers don't
run the app. Which pages get a preview, what does it look like, and what may
it say?

**Decision (2026-12-31).** The owner chose the look from three drawn
directions (a sheet, a board, a card): **the Board**. The rest follows the
app's existing rules and is recorded here so they are not re-argued.

1. **The look.** The light canvas, an ink panel on the left saying who or
   what the link is (the mark and the name, then a face and a name, or a
   label and a title), and on the right the record as the app's own board
   tiles in the tracker's colour, its emoji on a white tile, the week drawn
   under the figure. One look for every card, the share links' included, so
   P7.2's ink-on-white card is gone.
2. **Which pages.** The five a visitor can open signed out (D-22): a
   profile, a tracker, a challenge, an entry and a group. Every other
   address gets the app's own card and words. (Since 2027-01-02 also the
   updates, D-68, the feedback board and each piece of feedback, and the
   plain public pages: below.)
3. **On the page's own address.** A link reader that asks for one of those
   pages is handed the app's shell with the page's tags; a person gets the
   app, as before. Nothing redirects, and no address changes.
4. **A preview is a broadcast surface**, held to what the feeds and public
   profiles are held to. A tracker that is Off your profile, an entry moved
   off it (D-38), anything in a space, and a form's private or off-profile
   columns never reach a card or a page's words. Each gets the app's own
   card, the same as an address that names nothing, so a preview never says
   whether something private is there.
5. **A group says its handle only**, and only when it published a
   declaration. Its name, about and members are kept in its space and are
   not public, so "24 members", drawn on the option the owner was shown,
   can't be said. This is a finding, not a choice: if groups publish a
   public profile one day, the card can carry it.
6. **A card is a snapshot.** It says dates as dates, never time left, and
   figures in the owner's saved units, else metric. A page's card is kept an
   hour; services that show previews keep their own copies for longer, and
   that can't be undone from here. Setting a tracker to Off your profile
   stops new previews; it doesn't recall old ones, as with any public
   record.
7. **Stand-ins rather than failures.** No picture, or one that isn't a JPEG
   or a PNG: initials. Emoji that can't be fetched: the card without them.
   The index not answering: the page's card without a figure, kept a minute.
   The account's host not answering: the app's own card, kept a minute.

**Share on a profile (the owner, 2027-01-01).** It gives the profile's own
address, `ethogram.app/profile/dame.is`, and nothing after it. It gave a `/s`
link, which was long, and whose card knew a name and no trackers. The referral
code went with it.

**Every other link too (the owner, the same day: "lets update all links").**
None goes through `/s` now: an invite is `ethogram.app/?ref=dame.is`, a
challenge is its page (`/challenge/…`), a chart is its tracker's page, a board
and a check-in's summary are your profile. They keep `?ref=`, so they still
credit you. Two defaults in it. A pasted invite shows the app's own card, not
"Join @dame.is on Ethogram". And where a link opens is what it was: a tracker's
own post still opens Home. Links already sent keep working (`api/share.js`).

**Feedback and the plain pages too (the owner, 2027-01-02: the feedback board
"does not have an OG image yet. And its routes probably need it as well, like
dynamic to reflect the content").** `/feedback` shows the top four of the
board with their votes and statuses, and a piece of feedback what it says, who
sent it, its status and its votes. The defaults in it: what is finished or
hidden isn't on the board's card, as on the page's Active; the board's card
names nobody; when something can't be read it says what the board is for and
never that there is no feedback. `/privacy`, `/terms`, `/contact` and
`/create-account` show their own heading and a line. The leaderboard keeps the
app's card: it names people, and only someone signed in sees it.

**Share behind the three dots (the owner, 2027-01-02: "you should be able to
tap 3 dots on entries and trackers and stuff to share a link to that specific
entry, log, or tracker").** Each menu that has one begins with Share: the
page's own address, with who shared it in `?ref=`. The defaults in it: it is
there only where the link has a card of its own, so never for what is off a
profile or in a space; anyone's public tracker or log can be shared, not only
yours; the address is by DID, which outlives a handle; a card of several logs
asks which, since each has a page and the card has none; notes, replies and
area pages have none, having no card of their own.

**Not done, and the owner's to ask for.** A post's card in its tracker's colour and emoji (its params don't
carry them); an area's page (someone else's opens their profile, so it gets
the profile's card).

**Checked, and not.** Deployed on 2026-12-31 and asked from outside with
`curl` under link readers' and browsers' `User-Agent`: Vercel's routing, the
shell, the emoji, the index at the edge and cards for real profiles,
trackers, entries and a group work (`docs/OG.md`, "What the first deploy
showed"). It showed two faults, mended since: every face was initials
(Bluesky's picture host answers a WebP, which the renderer can't draw), and
a bio of handles ran off its tile (the renderer never starts a line with a
word led by `@`, `#` or `-`). Not checked: the two mends deployed, and what
a real service makes of a page, since no link has been pasted into one
(`docs/OG.md`, "What only a deployment can show"). The iOS app is
untouched: it shares the same links.

## D-45 · Trackers suggested from your other apps

An Atmosphere account's repo holds every app's records side by side, and From
another app can already count any of them. First run offered only its fixed
ideas, so someone who arrives with a year of teal.fm plays or a Bookhive shelf
was shown "Bluesky posts" and nothing about the rest, unless they knew to look
under New tracker. The owner asked (2026-12-31) whether first run could look at
the account's collections and recent activity and suggest trackers, naming
teal.fm, Rocksky, Popfeed and Semble.

**Decided by the owner (2026-12-31), from a mock-up of first run's first
step:** "okay yes lets build this fully, i like it". The same suggestions in
New tracker's From another app were part of what was proposed and agreed. The
owner added that teal.fm's current format is being mended in another session,
and that the suggestions should support it.

Built the same day on the web (Phase 20), and in the iOS app on 2027-01-01 (iOS
spec 00, C-314). New artists and New albums (§11) were added on the web on
2027-01-01, at the owner's word, and are not in the iOS app (iOS spec 00,
I-200).

**Defaults, for the owner to change.**

1. **What is suggested** (`utils/appSuggestions.js#APP_SUGGESTIONS`), these
   six and §11's two, each an ordinary tracker that counts itself:
   - **Songs played**: teal.fm's plays (`fm.teal.feed.play`, what its
     scrobblers write now, and the older `fm.teal.alpha.feed.play`) or
     Rocksky's scrobbles (`app.rocksky.scrobble`). One suggestion for the
     three, since Rocksky usually writes a teal.fm play beside its own
     scrobble and two trackers counting the same listening would be noise. It
     counts plays, one per record.
   - **Books**: the Books tracker (D-31), over Bookhive.
   - **Films**: the Films tracker (D-31), over Popfeed's film logs.
   - **Episodes watched**: Popfeed's logs of a TV episode.
   - **Links saved**: Semble's cards that are a link (`network.cosmik.card`,
     `type` `URL`), not its notes.
   - **Articles published**: `site.standard.document`, by `publishedAt`.
2. **By the dates inside the records**, never by a collection being in the
   repo or by when a record was written. Accounts try an app once, and an
   import writes years of old records in a day. Each suggestion reads over a
   window (plays 7 days, else 30; episodes and links 30, else 90; articles 90,
   else a year; books and films a year) and one with nothing in its longest
   window isn't offered.
3. **Never ticked for you.** A suggestion is picked like any idea. The row
   says what it found ("154 in the last 7 days · teal.fm"), so the figure is
   the reason to pick it.
4. **Three rows, then "Show n more".** One already ticked is always shown.
5. **Where it goes.** Above the ideas when the read comes back before
   anything is picked or typed; under the typed field when picking has begun,
   so the page under a finger doesn't move. Decided once per visit.
6. **A failed read shows nothing**, and so does being offline: no "couldn't
   read your other apps" line. The fixed ideas are all still there.
7. **What is already tracked isn't suggested.** A live tracker that counts
   the same records (one of the suggestion's collections, counted the same
   way, under the same conditions) takes the suggestion away; an archived
   one doesn't. Songs played doesn't take New artists away, nor the other
   way round: they read the same plays and count different things (§11).
8. **How far back one made in first run starts.** Songs played, Episodes
   watched, Links saved and Articles published start with the last 30 days;
   Books and Films with everything, as the Books tracker made by hand does
   (D-31). Each past
   day is a record written to the account, public like any entry, marked
   `backfill` (no XP, off the feeds). The setup step says so in one line, and
   the tracker's settings read "The days before · From 1 Dec", with Bring in
   past history still there for the rest.
9. **New tracker.** From another app's details open with the same rows, one
   press filling in the source, its condition, a name, a unit and an emoji;
   Books and Films turn the draft into that kind. There the past is the
   form's own Bring in past history, off unless ticked, as for any source.
   standard.site's documents keep their NSID as the source's name: the
   landing's sample card shows that collection as the one the form doesn't
   know (P7.7).
10. **What it costs.** One `describeRepo` through the BFF, then at most three
    pages (300 records) of each collection the account holds from the list,
    read as any connection's read is (straight from the account's host,
    `services/ownRepo.js`), kept in memory for five minutes and nowhere else. An account with only Bluesky costs the one request.
11. **New artists and New albums** (2027-01-01, web). The owner asked whether
    the teal.fm and Rocksky detection "could that suggest or work easily
    with tracking unique artists listened to? or albums? and such?", and to
    the answer
    (the counter already counts new values; only the rows were missing):
    "Build it".
    - **Two more rows**, read from the same plays as Songs played and from
      no other request: **New artists** (🎧, `artists`) and **New albums**
      (💿, `albums`). Each is a number tracker whose connection counts "How
      many new ones" (`metric: 'distinct'`): a name counts on the first day
      it shows up among the plays read, and never again. So it is a count of
      first listens, which a reach goal adds up ("100 new artists"). It is
      not how many different artists a week held: see below.
    - **The field is a name.** teal.fm's plays, in both collections:
      `artists.artistName` (a play's artists are a list, and each counts)
      and `releaseName`. Rocksky's scrobbles: `artist` (one text, so two
      artists written "A, B" are one name) and `album`. Not MusicBrainz ids:
      of the 400 newest plays on the owner's account on 2027-01-01, 57
      carried neither an artist's nor a release's id (a play the scrobbler
      couldn't match), and Rocksky's scrobbles carry an artist's id only
      sometimes and an album's never. By name, two editions of an album are
      one album, and two albums of the same name by different artists are
      one too.
    - **The row's figure is what was played, not what was new**: "12 played
      in the last 7 days · teal.fm", the different names in the window. The
      three pages read for a suggestion can't say which of them were heard
      before; the tracker, which reads up to 40, can.
    - **Last in the list.** What another app holds (books, films, links) is
      offered before a second way of counting the same plays. An account
      with only music sees all three rows; one with more finds these under
      "Show n more".
    - **New to what was read.** The tracker reads at most 40 pages (about
      4,000 plays), newest first, so for a heavy listener "new" means not
      among the last 4,000 or so plays. A count made while the read still
      reached further back is kept (`trackerStore.js#toWrite`).
    - **Already counted.** A tracker counting new values of the same field
      over any of the three collections takes the row away, one made from
      the catalogue's own idea of new artists among them (`music-artists`:
      "Discover 100 new artists" until D-60 named it "New artists"; a
      play's old `artistName` read as `artists.artistName`). Among first
      run's ideas that one is left out while New artists is suggested
      (`appSuggestions.js#sameIdea`, by what it counts and not only by its
      name), as Songs played already was: the suggestion reads the
      collection the account really writes. The idea carries a goal of 100
      in the year and the suggestion none; a goal is one step away in the
      tracker's settings.
    - **One reads in the singular**, "1 artist", "1 album", as every unit
      the app writes does (`connection.js#unitFor`, which takes a count of
      new values too, for a unit in the source's `units`).
    - **In first run** each starts with its last 30 days, as Songs played
      does: the days in them on which a name first showed up.

**What this doesn't settle.**

- **Whether to suggest apps the account doesn't use.** It doesn't: nothing is
  an advert for teal.fm or Bookhive.
- **Genres, and how varied a week was.** §11 counts first listens. "How
  many different artists this week" is another figure: a day's different
  artists can't be added up into a week's (a name played on Monday and
  Tuesday would count twice), so it needs a way of counting the connection
  doesn't have, in the lexicon and in both apps. teal.fm's plays carry no
  genre; Rocksky's lexicon has a field for one, empty in the scrobbles
  read.
- **Rocksky's own lists.** Rocksky also keeps `app.rocksky.artist` and
  `app.rocksky.album` records in the account, which look like one for each
  artist and album ever scrobbled. If that holds, counting them would be
  New artists with no 4,000-play horizon. Seen on one account only, so not
  used.
- **Ids where a play has them.** A tracker keyed by MusicBrainz id would
  tell two albums of one name apart, and drop every play without an id.
  Names were chosen (§11).
- **More apps.** The list is the four the owner named plus standard.site. Each
  new one is an entry in `APP_SUGGESTIONS` and a line in the form's known
  sources.
- **A heavy listener's 30 days.** The first import reads at most 40 pages
  (about 4,000 records), so someone with more plays than that in a month
  starts with fewer than 30 whole days. The settings' row then names the
  first day it reached.

**What was and wasn't checked.** The record shapes were read from records on
the live network on 2026-12-31; the model, the store over a fake host and the
screens in the preview harness were checked (plan, session log). Nothing was
run against a real account, so no real repo's suggestions have been seen.
For §11 the counting code itself (`deriveEntries`) was run over the owner's
400 newest teal.fm plays (23 November 2026 to 1 January 2027, read from the
public network), by name and by id, and the suggestions over the newest 300
of them, where Songs played's figure was the one the owner's phone showed.
Rocksky's shape was read
from its published lexicon and about thirty scrobbles of three other
accounts; the owner's has none. The rows were not seen in a browser.

---

## D-46 · What earns XP, what a level costs, and the badges

**Question.** The owner asked for levels to feel rich, meaningful and fun, and
for new scoring to be drafted for approval. Which rules?

**Decided (2026-12-31).** As drafted, with one change of the owner's: a level goes
on asking for more over time, where the draft levelled off at 500 XP. The first
five cost 100 to 500 and each after that 25 more. `docs/design/leveling.md` has
the rules, a year under both sets for sixteen made-up people
(`scripts/leveling/simulate.mjs`) and the other curves looked at. In short: the
first tracker logged in a day earns the most and the fifth nothing; a week with
four days logged earns XP; what can be made in one sitting is capped; a log
written more than a week late earns none. Check-ins themselves stay out of XP,
as D-2 has it.

Built: the score and the curve (P21.2), XP for goals, finished projects and
checkpoints (P21.3), and the badges and the check-in summary's line (P21.4). Two
rules changed while building. The draft counted the first 20 steps of each project,
which making more projects gets round, so it is three steps a day instead. And it
asked for a limit a day on goals besides one a month on each tracker; that is three
a month across the account, which holds against the same trick and is easier to
say. Goals reached needed no change to the consumer after all, only the view.

## D-47 · Support the app: where it is, its price and what its sheet says

The owner, 2027-01-01, over a phone shot of the Support sheet: "i think we need
to put the support the app link someplace more prominent than burried under
settings? and it needs the real price and a more compelling/visual sales pitch
than this basic sheet gives". Then, on the first shots: the price should read
"$5", not "US$5"; and the badge preview on the sheet sat awkwardly, and "the
badge shouldn't have the word in it but rather be more like a badge and when
you hover or tap on a badge it brings up a sheet with the details".

**Asked for by the owner.**

- Support the app is somewhere more prominent than a row in the settings list.
- The sheet says the real price.
- The sheet makes its case, and shows it, where it had a paragraph and two
  buttons.
- An amount reads with the plain symbol, "$5".
- The supporter badge is a badge, with no word on it, and pressing it says
  what it is.
- The words never make "no ads" sound like something support buys.

**Defaults, for the owner to change.**

1. **Where.** A Support card on You, under the level and the badges (in the
   rail on desktop), and the same card first on Settings. On desktop, a quiet
   "Support the app" link with the heart over the account in the sidebar, on
   every page. The row in the settings list is a supporter's alone, where
   Manage is.
2. **Not on Home, and no fifth thing in the tab bar.** D-43 has nothing said
   while there is room, and Home is for the day's check-in. The limit's own
   sentences, where a limit is met, still carry Support the app.
3. **For whom.** Everyone who isn't a supporter, where Stripe or Patreon is
   set up, once their status is known. A supporter sees no card and no link.
   Nothing dismisses the card.
4. **The price is read from Stripe** by the backend, from the two prices it
   is already set to, and sent with the supporter status: no price is written
   into the app, so changing one in Stripe changes the sheet within ten
   minutes. A price that couldn't be read is left to Checkout, as it was.
5. **The pitch is the account's own.** The free trackers as slots filled with
   the person's own trackers, so what is free and how much of it is used is
   seen at a glance; what support gives as two ticked lines; the supporter
   badge previewed beside their own name. No feature list, since no feature
   is paid (D-43).
6. **The first words** say how the app is paid for, for everyone: "Ethogram is
   paid for by the people who use it, not by ads or by selling your data."
   The first draft opened on "No ads", and the owner said it read as if
   supporting removed ads; nobody is shown one, so ads are never up front and
   never among what support gives. The promise is the privacy policy's, and a
   check holds the two together.
7. **A button for each plan, each naming its price**, in the sheet's foot:
   "Support for $5 a month", the primary, and under it "Support for $50 a
   year", which says what a year saves ("2 months free", "Save 14%") only
   where it does. A press goes straight to Checkout. The first build had the
   plans as a radio group over one button; on the owner's phone the yearly
   plan sat under the fold of the sheet and was never seen, and the owner
   asked for two buttons instead (2027-01-01).
8. **Monthly is the primary**, the smaller ask, and there is no Not now: the
   sheet closes by its X, as every sheet does.
9. **The plain symbol for every reader** ("$5" in the UK too), since the plans
   have one price in one currency and Checkout names it before anyone pays.
10. **The badge's mark** is a seal with a heart cut out of it, in ink (people
    are never coloured), after the name: in a profile's head too, where it was
    a chip among the level's.
11. **Its sheet** says whose badge it is and the Support sheet's first words,
    and offers Support the app only to someone signed in who isn't a
    supporter. Your own thanks you and leads to your support.
12. **A hover says the word and a press opens the sheet.** A sheet on hover
    would open whenever the pointer crossed a feed.
13. **Web only.** The iOS app sells through the App Store and shows StoreKit's
    prices; its row, sheet and badge stay as they were (iOS spec 00, I-146).

Built on the server and the web the same day (P18.8). What it leaves open is
spec §10.52.

---

## D-48 · What a group may not be called under our domain

**Question.** Anyone with an Atmosphere account may start a group on our host, and
its address is ours: `<name>.ethogram.app`. The host refused only about 125 exact
words. The owner (2027-01-01): "We should probably put into some place some more
limitations and safeguards on people creating group names with our domain. I think
there's still plenty of ways in which people create, offensive usernames or scammy
things." Which names, and where is it held?

**Where.** In front of the host itself. A group can be started from our app, from
the host's console or from any other app that speaks `org.atgrp.*`, so a rule in our
app or backend alone is one an abuser walks round. group-host 0.16.0 has no setting
for it, and changing its source would mean building and keeping a fork. So a small
gate of ours reads the calls that name a group and passes on the rest
(`group-host/gate.cjs`). The backend holds the same rules for a quicker answer.

**The rules** (defaults; `group-host/README.md`, "Names nobody may take", has the
table):

1. **An address is stricter than a name.** It is a place of ours to whoever reads
   it. A name is the group's own words, shown inside an app.
2. **Refused in both**: slurs, sexual content, abuse of children,
   pro-eating-disorder words (a habit tracker draws them), and passing for us or for
   any company's support desk.
3. **Refused in an address only**: swearing, `ethogram` anywhere, a company's name
   alone, and the words of a sign-in page beside anything. So
   `password-free` and `official-birders` are refused too; the address is one word to
   change, and the name can still say it.
4. **Groups about a company are fine** with any other word (`strava-runners`), and
   so are groups for getting through something ("Quit Porn").
5. **Five new groups a day for one person.** Enough for anyone; it is what stops
   someone taking a hundred good names.
6. **The refusal never says which word.** "That address can’t be used here. Try
   another."
7. **Operators are exempt** where they sign the call themselves (`atgrp`), so names
   of ours stay ours to take. In our app, so are admins (D-83).
8. **Nothing is taken back.** A group already here keeps its address and name.

**What this doesn't settle.**

- **What gets through.** The lists are English and plain, and a determined person
  gets past any list. Taking a group down (`atgrp admin group takedown`) is for that,
  and the terms allow it.
- **Hearing about one.** A group's page has no Report. The backend would already take
  one; it is a row in a menu and a place to look at them.
- **Approving groups by hand.** `GROUP_HOST_INVITE_REQUIRED=true` lets only people the
  operators admit start one. It is the strongest answer and closes New group to
  everyone else; worth it only if the gate proves too little.
- **Challenge, area and profile names.** They are records in people's own repos, not
  under our domain, and are held to nothing but reports.

---

## D-49 · Search and commands, and a fuller set of keys

The app answered to a handful of keys (`N`, `/`, Space on Home, the
check-in's) and had no way to reach a tracker, a page or an action without
walking to it. The owner asked (2027-01-01) for "a command center or command
palette that can be invoked on desktop easily", that works with keyboard
shortcuts, lets you search things and "easily jump into creating things", and
for "a much richer set of features and user experience for keyboard users".

**Decided by the owner's ask (2027-01-01):** build it. Nothing more was
specified, and no mock-up was shown first, so what follows are defaults.

Built the same day on the web (Phase 24). Not in the iOS app (iOS spec 00,
I-147).

**Defaults, for the owner to change.**

1. **Its name is Search and commands**, and the sidebar's button says Search.
   "Command palette" is a developer's word; the field says what it is for
   ("Search, or type what to do").
2. **It opens with `⌘K` on Apple's keyboards and `Ctrl K` elsewhere**, with
   the sidebar's Search button (which shows the keys), and with `/` on a page
   that has no search of its own (`/` still focuses Trackers', Friends' and
   New tracker's). Only the platform's own modifier opens it, so `Ctrl K` on
   a Mac stays the text field's "delete to the end of the line".
3. **Signed in only, and not in a flow.** A check-in, New tracker, first run
   and the terms step keep their own keys and nothing else. Signed out there
   is nothing of yours to find.
4. **No button for it on a phone.** The owner asked for the desktop. Under
   1000px the chord still opens it (a tablet with a keyboard), as a bottom
   sheet. Whether a phone gets a way in, and where, is open (spec §10.53).
5. **What it lists.** Before a search: what this page offers (on your own
   tracker: log it, its clock, its history, its settings), what is suggested
   now (the check-in that is due, the running clock, Log something), what can
   be made, then the places. A search finds trackers (each also as "Log …"),
   check-ins, areas, boards, challenges, groups, what can be made (each kind
   of tracker too), pages, and a few actions (the theme, the keys, Switch
   account). Make something comes before Go to because the sidebar already
   lists the places and nothing else lists everything that can be made.
6. **Nothing destructive is a command.** No Delete, Archive, Sign out or
   Leave: each stays on the page that says what it costs. "Delete account"
   is listed only as a page to go to.
7. **People are searched only when asked.** The palette's field takes
   tracker names and commands; sending every keystroke to Bluesky's search
   would tell Bluesky what someone tracks. So a search that begins with `@`
   is a search for people, and any other ends with one row that offers it.
   Nothing new leaves the device unasked, so the privacy policy is unchanged
   (it already says profiles are looked up through Bluesky's public
   services).
8. **The keys.** `G` then a letter for the places (`H`, `T`, `F`, `Y`, `C`,
   `G`, `N`, `S`), `L` to log (the picker, or this tracker on its page), `?`
   for the list, and on your own tracker's page `E` for its settings and `H`
   for its history. All are single characters, so D-17's setting turns them
   off (WCAG 2.1.4); the chord stays, and the palette reaches everything the
   keys do. No `J` and `K` through lists yet.
9. **`G` then `T` goes to the board**, where Trackers opens (D-39).
10. **One list of keys.** `utils/shortcuts.js` is what the bindings, the
    palette's hints and the Keyboard shortcuts sheet all read, so a key can't
    be bound and left off the sheet. Settings' row keeps D-17's switch and
    gains "See every shortcut".
11. **New area and New board open from anywhere** as app sheets, so the
    palette can make them without going to Trackers first; `New tracker: A
    count` opens New tracker on that kind's details (`?kind=<id>`, which the
    flow now takes for every kind).

**What was and wasn't checked.** The model, the key layer and the shell's
paths are asserted by `check-palette` and `check-shell`; both sheets, every
command and the new keys were run in the preview harness at phone and desktop
sizes in both themes, with axe and a Tab walk (plan, session log). It has not
been used on a real account, on a Mac (the `⌘` path is asserted, not seen),
in Safari or Firefox, or with a screen reader.

## D-50 · What else the private space keeps

**Question.** The owner read the line under a check-in's times ("Anyone can look
up when you checked in and what you said no to, but the times stay on this
device"), asked whether it was true, and what else should be in a private space or
allowed there.

**Decided (2027-01-01).** The words say less ("Anyone can see when you check in and
what you skip. The times you set aren’t public."), and everything on the list goes:

1. **The times set for a check-in** (D-1's clock times and random windows) go to
   the personal space, so every browser the account signs in on has them. Later,
   Let go and whether a device reminds you stay on the device.
2. **Settings nobody else needs** go with them: the theme (and, since D-64,
   the time format), haptics, what new trackers start as, who can like and
   reply, and Post to Bluesky as you log
   (`utils/privateSettings.js#PRIVATE_KEYS`), in one new record,
   `app.ethogram.privateSettings`. Public for good: `units` (a link preview's
   figures), `showStreak` and `bskyGraph` (others read them) and `onboardedAt`
   (first run is decided before a space is read).
3. **Private check-ins.** A check-in can be Public or in A private space, when it
   is made or later. A private one is off the public network with its days, and
   may ask about the trackers in your private space; a public one never can (the
   leak rule). Its streak and badges are yours alone.
4. **The running clock** of a tracker in your private space is kept there, so it
   follows you to another device. A group's stays on the device.
5. **Boards.** A new board is kept in the private space, so it can chart
   anything of yours there. One that is public moves whole the first time a private
   tracker is put on it, and the sheet says so first.
6. **Photos on a private entry**, shown through the backend
   (`GET /spaces/blob`), since nothing public serves them.

**Rules that hold it together.**

- **Nothing changes until it can.** Each kind is written to the space only where
  spaces work and this sign-in's permission lists its collection
  (`spaceStore.personalKeeps`), which a host adds by itself within about a day of
  the lexicons being published. Until then the app does what it did.
- **What is moved is never lost.** A move writes the private copy before the public
  one is deleted, and where both are held the later word wins
  (`joinSettings`, `joinCheckins`, `reconcileTimes`).
- **A setting that can't be read is not a default.** The public preferences say
  `inPrivateSpace: true` once the five are kept privately. A device, or the iOS app,
  that can't read them posts nothing by itself and starts a tracker off your
  profile (`trackerStore.settingsSettled`, `healthData.startsAs`).
- **What was public was public.** The firehose keeps nothing for us to take back:
  moving a setting or a check-in deletes the public record, and a check-in's past
  days stay where they were done.

**What this doesn't settle.** The iOS app has none of it but the holdback
(iOS spec 00, I-148). The words have had no owner review. A group's trackers still
have no check-in, clock or board. No XP comes from a private check-in, which never
earned any, nor from private trackers on the board others see (D-46).

**First run asks too (2027-01-01, later that day; a default the owner hasn't
reviewed).** Item 3 says "when it is made", and first run made its check-ins public
without asking, under a line saying check-ins are public even when it made none (the
owner's phone shot: Books alone). Its last step now says that line only for the
check-ins it really makes, and where a private check-in can be kept each one it
makes has a row of its own, Public or A private space, Public to start (spec §6
"First run, who can see a check-in", §10.48). If the owner would rather first run
didn't ask, the row goes and the line's fix stays.

---

## D-51 · Insights: trends on every tracker, a third view in Trackers, and a challenge's lines

**Question.** The owner asked what the app had for insights and analytics
(2027-01-01). The answer was little: board tiles with a week's small chart,
custom boards of five chart types, a tracker's month of ticks, and `/insights`
redirecting to the board. No chart had an axis, nothing compared one period
with another, and nothing read across trackers. Where should richer charts
live, and how are they reached, given that they must hold for public
trackers, private ones, groups, challenges and spaces?

A mock-up drew three places (the tracker's own page, a view of everything,
and a challenge or group) on seven boards, and the owner picked from it.

**Decided (2027-01-01, the owner: "go with the third view in trackers. Trends
on someone else's tracker page is good, and seen together is good.").**

1. **Trends on every tracker's page.** Under the head: the figures for a
   range (4 weeks, 3 months, 1 year, All, each offered once it shows more
   than the one before), one chart with an axis (bars for what adds up, a
   line for readings) against the goal, a limit or the average as one dashed
   line, and the picked bar or point in words. The month's calendar is
   shaded by how much each day held, and the days of the week are set
   against each other. A project has steps, not days, and draws none.
2. **On someone else's tracker too**, from what that person made public:
   never a private column, never a value kept off their profile.
3. **Insights is a third view in Trackers**, List · Board · Insights, at
   `/trackers/insights`. Not a fifth place: the tab bar stays four. The old
   `/insights` address, which went to the board, goes there.
4. **What Insights holds.** A period (week, month or year, and the ones
   before it) and a scope (Everything, an area, a check-in, or Just you: the
   trackers in your private space). Three figures (days you logged, goals on
   pace, check-ins done), **What changed** (each tracker against the period
   before, up to the same day, with the two running lines) and **Your
   week** (how often each weekday held something, the last 12 weeks).
5. **Seen together is out for now** (the owner, 2027-01-01, once it was
   built: "lets remove seen together for now"). It set one tracker's days
   against days with and without another, always saying that they move
   together, never that one causes the other, and nothing until each side
   had 5 days. Insights doesn't have it and nothing links to it; bringing
   it back is plan P26.8.
6. **A challenge says how it's going.** Everyone's running total since its
   first day, yours in its colour and the others in grey, against the even
   pace to the target. The standings say where each row stands against that
   pace. A private group's challenge also says what the totals come to and
   who logged on each day this week.
7. **Nothing is stored and nothing new is sent.** Every figure is worked out
   on the device from records it already reads: no lexicon, no collection,
   no SQL, no consumer change. Only you see Insights. Your private trackers
   and private columns count there, marked with the lock. Someone else's
   trend and a public challenge's lines read public values only; a group's
   lines are its members'. A read that failed is never drawn as a zero or a
   flat line. Wherever a space is mentioned, the not-encrypted sentence
   (D-8) is there once.

**Details that are defaults** (built this way; say if one should change):

- The scope is a Select on both sizes (the mock-up drew chips on desktop),
  since areas and check-ins can be many.
- Home's This week card links to Insights on this week, where it said All
  trackers (the tab bar already goes there).
- An area's insights are in its More menu, See insights.
- A tracker's Trends has one way on, for your own tracker: **Keep on a
  board** (the one step that writes: the trend as a chart on a board, D-4).
  Compare in Insights, which opened Seen together on that tracker, went
  with it.
- A public challenge draws you and its seven leaders, and says how many more
  are in the standings. Lines are drawn for a total and for a streak in days,
  in a group too; one won on weeks or months has a grid (D-67). An average, a
  limit, a range and a project draw none.
- A weekday is named the fullest or the thinnest only once there are three
  weeks to go by, and only where the grid shades the two differently.

**Not decided here.** The iOS app doesn't carry any of this yet (iOS spec 00,
I-149). Insights for someone else's whole profile, and a group's own page of
charts beyond its challenges, were not asked for and are not built.

Built on the web as P26.1 to P26.5; spec §6 "Trends and Insights", §10.55.

## D-52 · Counting visits with Vercel Web Analytics

**Question.** The owner asked for Vercel Analytics (2027-01-01). Nothing
counted visits, and the privacy policy's short version said "We don’t sell
your data, show ads, or use analytics or advertising trackers." Adding it
means saying something else there, and the app's addresses name people,
records and private spaces, so what is sent had to be decided too.

**Decided (2027-01-01, the owner: "We should just update the privacy
policies, no analytics line to better reflect Vercel's analytics or whatnot.
Then merge").** Visits to the web app are counted with Vercel Web Analytics,
and the policy says so in place of the no-analytics line.

**Details that are defaults** (built this way; say if one should change):

1. **The kind of page, never the address.** What is sent is the route an
   address matched, as the route table writes it: `/profile/[actor]`,
   `/settings/spaces`, and `/[...]` for an address no route matches. No
   handle, DID, record key or private space, no query and no fragment
   (`utils/visits.js`). So the count says how many opened a profile, never
   whose. A change to the query alone (a board picked, a period stepped) is
   not a second visit.
2. **Only at the app's own address** (`https://ethogram.app`): a preview
   deployment, the dev server and the harness load nothing and send nothing.
3. **After the page has loaded**, when the browser is idle. Nothing waits on
   it, and a blocked or failed script is nothing.
4. **No custom events.** Only page views. An event of our own (a sign-up, a
   log) would carry words we choose to Vercel, so it is a change to the
   policy first.
5. **Only the site is named as the referrer**, to this site too
   (`referrer: strict-origin` on `index.html` and the share page), so no
   request the app makes carries an address of the app's.
6. **No campaign tags.** `utm_*` is dropped with the rest of the query.
7. **The iOS app counts nothing.**
8. **`TERMS_VERSION` stays 1**, so nobody is asked to accept again, and
   `POLICY_DATE` stays January 2, 2027, which it already was. The policy's
   Changes section says a change to how data is used is told in the app or
   by email first; whether this one is told, and how, is the owner's.

**Not decided here.** Speed Insights (another Vercel product, which sends
timings), the backend project, and the paid Web Analytics Plus add-on were
not asked for and are not on. What the browser sends was read in Vercel's
script as deployed (the address our filter gives back, the script's
versions, and on the first view the referrer when it is another site's; no
cookie, and no id kept, unless the app asks, which it never does). What
Vercel then keeps (a visitor told apart by a code from the request that
lasts a day at most, a rough place from the IP address) is by Vercel's own
published description. The policy's words have had no legal review.

Built on the web as P27.1; on for the `habit-tracker` project on Vercel
since 2027-01-01.

---

## D-53 · Trackers is grouped by area until you choose

Trackers' list and board group their trackers one of two ways: by the
check-in that asks for each, or by area (D-13, D-27). Both opened by
check-in, as D4, D5 and DD3 draw them, and by area was a press on the Group
by select, or `?group=folder` on the address, at every visit.

**Decision (2027-01-01, the owner: "the trackers page should be grouped by
area by default, or like it shouldn't be grouped by check-in by default"):
Trackers is grouped by area until you choose by check-in.**

- **Both views**: the board, where the place opens (D-39), and the list.
- **By area** is each area with its trackers in the area's order, then "In no
  area". Someone with no areas gets one plain list with no heading, which is
  the second half of the owner's sentence: not by check-in either way.
- **By check-in is one choice away**, as it was drawn: the Group by select
  ("Area | Check-in", the default first) and `?group=checkin` on the
  address, which the List | Board | Insights switch carries.
- **Addresses made before still say what they said** where they named a
  grouping: `/trackers?group=folder` is by area, which `AREAS_PATH` still
  writes, so an area's Back and Open on Trackers land on areas whatever the
  default is. A plain `/trackers` or `/trackers/board` now opens by area
  where it opened by check-in: the one thing an older link shows differently.
- **Home is untouched.** Its week is by check-in because check-ins are what
  Home is about. Insights has scopes, not groups.
- **The iOS app follows** (iOS spec 00, C-320): a new scene, another account
  and a plain address are by area there too.

**Details that are defaults** (built this way; say if one should change):

1. **The choice isn't kept on the web.** It is a word on the address, so
   each arrival from the tab bar or the sidebar is by area again, as each
   was by check-in before. The iOS app keeps the grouping its scene last
   showed. Keeping the last choice on the device would be a small addition.
2. **With no areas, no heading.** The list is plain rather than everything
   under "In no area", and New area is in view on the list without choosing
   a grouping first.
3. **A finished check-in's fold** (D4's "Morning check-in · Done 07:12 · 2")
   is seen only when grouped by check-in.
4. **`?group=` takes one word.** Only `checkin` groups by check-in; no
   value, `folder` or anything else is by area
   (`utils/boardGroups.js#groupFrom`).

---

## D-54 · How precise a measured tracker is

With D-24 a tracker that measures (a volume, a distance) took its places from
its unit: fl oz a tenth, km a hundredth. How precise, which a typed unit has,
was left out of the form.

**The owner, 2027-01-01**, from a phone shot of New tracker (Water, Volume,
fl oz, the card reading "0.0 fl oz"): "I also need to be able to like control
precision of logging entries for things like if I wanted to track water by
fluid ounces and volume, but didn't want to allow for granularity there."

**Decision: a measured amount, and a form's measured column, has How precise
beside its Unit**, the control a typed unit has: 5, 5.2 or 5.25.

**The record**: an optional `precision: { unit, places }` on
`app.ethogram.number` and on the dataset's `#field`, absent for the unit's own
places. What is stored stays in the dimension's base unit at its fixed scale
(D-24), so nothing that computes, no other app and no older build is touched
by it.

**Details that are defaults** (built this way; say if one should change):

1. **It is for reading and typing, never for what is stored.** So it stays
   open once a tracker has entries, where a typed unit's is fixed, and no
   logged figure changes: 12.4 logged before reads "12" after, and is 12.4
   again if you go back.
2. **It names the unit it was chosen in.** Whole fl oz says nothing about ml,
   so a reader on the other system, a follower or a challenge's member sees
   their unit's own places. It is kept through a change of unit, and dropped
   when what it measures changes.
3. **Fewer places round what you set.** The goal, its checkpoints, a metric's
   target and the quick picks, in the form, before Save; one that would read
   0 stays at the smallest figure it can show. A goal that already reads
   whole keeps the very number it had.
4. **Never finer than what is stored.** ml, g, mm and °F offer 5 and 5.2;
   the rest offer all three.
5. **Duplicate and Track this too keep it; a challenge doesn't carry it**, as
   it carries no unit of its own.
6. **No control on a total, a workout's column or a game's.** Spec §10.61
   has what else it leaves open.
7. **Agent access says it** ("Round what I say to a whole fl oz first"). The
   MCP server's `log` doesn't round: what it is given is stored, and read at
   the places chosen.

## D-55 · Full access without paying: a list admins keep, and Anisota's members

**Decision (2027-01-01, the owner: "can we make it so that … we can easily add
like admins, so like my own account to that list, and anyone else that I want
to add, and then also be able to … automatically have all active current
subscribers to Anisota paid membership given free access to Ethogram?"):**
everything a supporter has (D-43: no limit on active trackers and boards, and
the badge) also goes, without paying, to

- **anyone on a list that admins keep** in the app, at Settings → People with
  full access. An admin is someone on that list who can change it;
- **every current member of Anisota**, for as long as they are one, with
  nothing to do in either app.

**How it holds together.** Support is one union already (`sql/027`), so these
are two more sources in it: `grant`, a row of
`trackerapp_supporter_entitlements` per person, and `anisota`, read live from
Anisota's own `public.membership_tiers`, which is in the same Supabase project.
Nothing of Anisota's is copied, written or changed, and the two never drift: a
membership counts here the moment Stripe's webhook has reached Anisota's server
and stops with it. `docs/SUPPORTERS.md`, "Full access without paying".

**Details that are defaults** (say if one should change):

1. **Two roles**: Full access, and Admin, which is the same and can add and
   remove people. The server checks the role on every call; the app's flag only
   decides whether the row is drawn.
2. **The first admin is made by hand**, one statement in the SQL editor. After
   that, admins make admins. The only admin can't be taken off or changed to
   Full access, so the list always has someone who can change it.
3. **Who counts as an Anisota member** is what Anisota's own server says:
   Cocoon, Moth, Lepidopterist and its team, paid for through Stripe or put on
   one of its lists. A payment Stripe is still retrying keeps its tier there, and
   so its access here.
4. **The supporter badge shows** for both, as for anyone who pays, and never
   says which. It shows only for accounts that have used Ethogram, so the public
   list of supporters can't be read as a list of Anisota's members.
5. **When it ends**, the badge goes at once and the free limits come back after
   30 days, as when support ends. The app says what ended: "Your Anisota
   membership has ended.", "Your full access has ended."
6. **Nobody is told** they were added, and the add sheet says so.
7. **The page says how many Anisota members there are, never who.**
8. **Someone who pays too** is a supporter first: the sheet offers the
   subscription they can change.
9. **The web only** for the page that keeps the list. The iOS app lifts the
   limits and shows the badge by the same answer (iOS spec 00, C-322, I-156).

## D-56 · The people you follow on Bluesky, from Friends, and a profile that isn't here yet

**Question.** The owner asked (2027-01-01) for three things, saying the first
had no shape yet: an easier way, from Friends, to bring in your Bluesky
follows if you didn't in first run, or to find the people you follow there
who already use the app; counts that only count people who use the app; and
some sign, on the profile of an Atmosphere account that has never used the
app, that it isn't a user yet.

What was there: D-36's setting (first run's profile step, and a row in
Settings) and Friends' "You follow them on Bluesky" card, which was on
desktop only, listed three people, looked only at your newest 200 follows and
only found people with a public tracker, and went away once the setting was
on. A profile of someone who had never used the app drew three empty tabs,
each saying there was nothing yet.

**Decided (the owner's ask; how it works is this session's).**

1. **Friends looks at all of them.** The card reads your whole Bluesky follow
   list, as D-36 does, and asks the index which of them are here: someone
   here is listed whether or not they have a public tracker, each with what
   they track where that is known, and Follow. Nobody is listed on a guess:
   an index that can't say who is here, or a list that couldn't be read,
   shows nothing.
2. **On a phone too.** Over the Following feed, one row with the card's
   title, the first two by name and how many more; it opens a sheet with all
   of them. On desktop the card lists three and See all opens the same sheet.
3. **Follow all.** One button, in the card's foot and the sheet's: it turns
   on D-36's setting for follows, so it is live and nothing is copied, and
   your Bluesky blocks stay as they were set. It is a switch drawn as a
   button, as Follow is: pressed, it reads Following all, and pressing it
   again stops. The sheet says what the label can't: everyone you follow
   there who is here, the rest as they join, and a change there shows here.
4. **Nobody here yet is said once.** In a Following feed with nobody in it,
   when none of the accounts you follow on Bluesky is here: how many there
   are, and the same switch as Follow them as they join.
5. **Counts already count only people here** (D-36, 4): following and
   followers, on You and on a profile, never include someone you follow on
   Bluesky who isn't here, and the index's edges never do either. Checked
   in the preview, nothing changed.
6. **A profile that isn't here yet says so.** An account is not here when
   its own host lists nothing of this app's in its repo and nothing of
   theirs was found anywhere else. Its page then keeps the head (face, name,
   handle, bio, Follow, Share, More) and, in place of the tabs, the level
   and the counts, says "Greta isn't on Ethogram yet", what a follow does
   meanwhile, and Invite them, which shares your invite link. Signed out it
   says only that. A host that didn't answer says nothing: the page is then
   as it is for anyone (a failed read is never read as not here).

**Details that are defaults** (built this way; say if one should change):

- The card, the row and the people on them stay for the visit after a
  Follow or Follow all, their buttons turned, so nothing moves under a
  press; they are gone at the next visit. Neither can be dismissed.
- The sheet lists at most 100 people and says how many more there are.
- Your lists are read at most once in half an hour on Friends.
- With the setting already on, the card has nobody left to offer and is
  gone, as before; turning it off is in Settings (and the button, for the
  visit it was pressed in).
- Friends offers follows only. Blocks stay in Settings and first run.
- "Not here" counts records from before the rename (`to.atpota.tracker.*`)
  as having used the app, so nobody who has is told they haven't.
- A profile waits at most 2.5 s for the host's word before an empty tab
  says its own words; a later answer still changes the page.
- Find people's results and the followers lists don't mark who is here.

**Not decided here.** The iOS app keeps the earlier card and the three empty
tabs (iOS spec 00, I-157). Telling someone that an account they follow on
Bluesky has just joined (a notification) was not asked for and is not built.

Built on the web as P29.1 to P29.3; spec §6 "Friends", "Someone's profile",
§10.63.

---

## D-57 · A challenge counts nearly everything a tracker can

New tracker had grown to a dozen kinds while Start something together still
offered five from scratch (an amount, a count, yes or no, time, entries), and
a challenge built from Books or Films made everyone else a plain amount to log
by hand.

**Asked for (2027-01-01, the owner: "when you go to make a group tracker or
… challenge … you should be able to do that with more, I think, tracker types
… so that you can have, you can connect it … to existing trackers you have. Or
configure that maybe. I don't know how we need to handle that UX so that it
makes sense").** The design was left open.

**Built: a challenge says what is counted, and each person says which of their
trackers counts it.** The challenge never becomes a tracker and your tracker
never becomes the group's: nothing is converted, moved or copied unless you
ask for a new one.

- **Every kind but a game.** Something new offers twelve: the first five, then
  a rating, a workout, a form, a project, Books, Films and From another app,
  each set up in place with New tracker's own editors.
- **Filling itself in.** A challenge on Books, Films or another app says what
  it counts in its template (`#template.connection`), so a new tracker made by
  joining counts your own Bookhive shelf, not a number you type.
- **Count it with.** As you start one, as you join, and later from the
  challenge's More, you pick which tracker counts: any of yours that fits, or
  a new one.
- **The public board scores them all** (`sql/036`), by the app's own rules.

**Details that are defaults** (built this way; say if one should change):

1. **A game is left out.** The challenge lexicon's `substrate` is a closed
   list with no game, and a template has no scorecard; adding one is a change
   to the lexicon every reader has to know.
2. **A group takes your public trackers.** In a private group you can count
   with a tracker in the group or with one in your public repo. The record
   that says so is in the group's space and names the public tracker, never
   the reverse, so nothing outside says the group is there. The card says
   "It stays public, not only the group’s." A tracker in your own private
   space can't count for a group: its members couldn't read it.
3. **One off your profile is offered, never picked for you**, since a board
   shows what it adds up to.
4. **What is picked for you**: what the challenge is built from where it can
   count as it is, else a tracker of yours that counts the same records, else
   a new one. Joining picks the first of yours that fits, as before (D-3).
5. **Books and Films are never kept in a group's space** (D-31.6). A new one
   made for a group's challenge is yours, off your profile.
6. **A form or a workout says what it is raced on**: its rows ("Most runs"),
   or one column added up ("Most km"). A column its owner keeps private can't
   be (D-26), and a total worked out from several columns isn't offered.
7. **Heart rate is never on for everyone by itself** (D-35): picking a sport
   for a challenge leaves that column off until it is ticked.
8. **Switching keeps your place.** Counting it with another tracker rewrites
   the one record with the day you joined; what the other logged stays in it
   and no longer counts. It asks nothing and can be switched back.
9. **A project is the same steps for everyone.** The board counts the ones
   ticked by hand; a step another tracker ticks can't be worked out by it.
10. **Not in the iOS app** (iOS spec 00, I-158).

## D-58 · How a tracker's tile is drawn is its owner's to pick

A tile on the board is drawn to fit what it tracks (spec §5): bars for an
amount, a ring for a daily count, a line for a rating. Nothing could change
it, and an amount got the week's seven bars whatever its goal was.

**The owner, 2027-01-01**, with a phone shot of the board, Films and Books at
"0 of 24" over seven empty bars each: "on the tracker page, on any of the
views maybe, or like specifically the board view, you should be able to edit
what the default tracker visualization is … I don't think it really makes
sense to have the visualization show these Monday, Tuesday, Wednesday,
Thursday, Friday bars, especially because it's like a year-long goal and it
just started."

**Decision, in two parts.**

1. **A better start.** A tile whose goal adds up over longer than a week (a
   total for the month, a total in all, one by a date, a monthly limit)
   starts as the goal's progress where it would have drawn the week's days.
2. **A pick.** Edit on the board, then a tile, offers every picture the
   tracker can be drawn as: Progress, This week, Last 12 weeks, This year,
   Just the figure.

**The record**: an optional `tile` on each of the six tracker lexicons, one of
`progress`, `week`, `calendar`, `year`, `figure`. Absent is the picture that
fits. It is a word about a drawing: no figure, goal or streak reads it, and
nothing server side does. It is public with the rest of a public tracker's
record. The push to `main` publishes the lexicons.

**Details that are defaults** (built this way; say if one should change):

1. **The pick is kept on the tracker, so every device has it**, not on this
   device. Choosing doesn't count as an edit: `updatedAt` stays.
2. **Picking the default clears the pick**, so the tile follows the goal
   again when the goal changes.
3. **A pick that can't be drawn waits.** Progress with its goal taken away
   draws the default and comes back with the goal; a word from a newer build
   draws the default too.
4. **The figure stays, whatever the picture**, but Progress says the goal's.
5. **A measurement has no week, calendar or bars**: a weight's days don't add
   up. It has This month (its default), This year and the figure.
6. **Last week always draws its days.**
7. **Duplicate keeps the pick; Track this too and a challenge don't carry
   it.** It is how you like to see it, not what it is.
8. **Only the web** (iOS spec 00, I-159).

## D-59 · A friend's card is one sitting, with a line for each log

Friends, a profile's Check-ins and a check-in's own page draw the same cards.
What a check-in asked for is one card; anything else was grouped by the hour,
and a card printed a line per note with no time on it.

**The owner, 2027-01-01**, from a phone shot of a friend's profile whose
Reading card said the same line twice: "Is this a glitch? … maybe we need to
think through how we show new activity in a person's feed so that it's more
granular." The friend's repo held two records of one yes, 18 minutes apart,
the second made by another app of theirs.

**Decision (the same day, the owner: "yes, build all four"):**

- **One card per sitting.** A card closes after 15 quiet minutes, so a later
  log has its own card, like and replies.
- **A time on each log**, a line each, where a tracker was logged more than
  once in a sitting.
- **The same yes or no shows once**, at its first time.
- **Clearing a day removes every record of it**, whichever app wrote it.

Not every log a card of its own: three glasses of water would be three cards.

**Details that are defaults** (built this way; say if one should change):

1. **15 minutes is from one log to the next**, not from the first, and never
   across midnight. A check-in's answers stay one card however long it took,
   other people's too: theirs are read from their own records.
2. **Only a yes is folded**, and only with the same note. A count, a reading
   or a session twice may be two things.
3. **Which yes stands**: the one a check-in asked for, then the one already on
   the page, then the first.
4. **The chip keeps the total** where logs add up ("Guitar 45m"), else the
   tracker's name alone.
5. **Undo in a check-in** takes back only the record its answer wrote, never
   another app's.
6. **Agents clear a day whole too**: the MCP server's `clear_day` lists the
   day first, and deletes nothing when it can't.

Spec §10.67 has what it leaves open.

---

## D-60 · The ideas: a bigger catalogue, goals for the year, and a chip that says what it is

**Question.** The owner asked (2027-01-01) for the tracker ideas to be
reworked: the chips on first run and the ideas New tracker offers under each
kind. They should show what the app can do, be richer and make more sense,
come in more groups, and many should start with a goal for the year. The
owner also wondered, loosely, whether a chip could show a second line or a
preview of what picking it makes.

What there was: 77 presets in 15 groups written before workouts, forms with
metrics, pace goals, Books and Films and connected trackers existed. Most
were yes or no trackers or plain amounts, a few carried a target in their
name ("Run 100 km this month", "Plant 50 seedlings"), and five had a goal a
year from the day they were made. New tracker only found them by search.

**Status: built as defaults (2027-01-01), for the owner to change.** The
owner gave the direction above and no details; every numbered line below is
what was built so that there was something to look at. None has been
confirmed.

1. **The catalogue is 159 ideas in 23 groups** (`constants/onboardingPresets.js`):
   Fitness, Health and body, Mind, Reading, Film and TV, Listening, Writing,
   Art and making, Playing music, Learning, Work and focus, Money, Home,
   Family and friends, Garden, Farm and land, Kitchen, Food and drink,
   Outdoors, Pets, Games, Online and Cutting back, with Essentials over
   them. Between them they use every kind of tracker: 12 workouts, 18
   forms, 11 clocks, 16 journals and lists, 12 projects, 4 games, and 10
   that count another app's records, Books and Films as the Bookhive and
   Popfeed trackers (D-31) among them.
2. **A name never carries its target.** "Run 100 km this month" is "Distance
   run" with that goal; the figure is in the goal, where it can be changed.
3. **A goal for the year** (35 ideas: kilometres run, books, films, words
   written, hours of practice, savings, nights under canvas). It is D-30's
   pace goal, so the tracker says whether it is on pace from its first day:
   a total to reach by 31 December, planned from the day it is made
   (`utils/yearGoal.js`, `utils/presetGoal.js`).
   - The target is the year's figure times the share of the year that is
     left, today included, as a figure someone would set: whole, and from
     100 up two significant figures (`roundFigure`). Made on 1 July, "500 km
     a year" is 250 km by 31 December; on 1 January it is the whole 500.
   - In December the year is nearly over, so the plan runs to 31 December of
     next year for the whole figure.
   - A measured figure is rounded in the maker's own unit: 250 km, or 160 mi.
   - One that counts another app's records (Books, Films) counts from its
     start day, so last year's books aren't in this year's 24.
4. **The rest keep the goal that suits them**: 39 streaks (every day, or so
   many times a week), nine other totals and averages (8,000 steps a day,
   100 km a month), a range for sleep (7 to 9 hours), five limits (Cutting
   back), and 70 with no goal at all, since a journal or a weight has none.
5. **First run's fifteen chips each stand for a catalogue idea**, so what a
   chip makes and what More ideas makes are the same tracker: Running,
   Water, Mood, Books, Sleep, Meditation, Strength training, Steps, Weight,
   Journal, Reading, Films, Guitar practice, Coffee, Bluesky posts. Running
   is a workout (D-28) and Strength training a form.
6. **A chip has a second line** saying what it is in a few words
   (`utils/presetNotes.js`): "500 km a year", "8 a day", "1 to 5", "7 to 9
   hrs", "every day", "3 a week", "counts itself". It says the year's rate;
   the setup step, one step on, says under each pick what will really be
   made today ("A workout · 250 km in all by 31 Dec").
7. **More ideas is the groups as chips**, one open at a time, each showing
   its ideas whole and saying how many of them are picked. It replaces the
   fold that held every group at once.
8. **New tracker lists ideas under the kind picked**: five, then "Show n
   more", each with its line; picking one fills the draft. A workout asks
   its sport and Books and Films are one tracker each, so those list none.
   The search still covers them all (152; the workout templates and Bike
   maintenance stay out, as before).
9. **An area template ticks a few to begin with** (`starter`), not all of a
   group that may now hold ten. There is one template per group (23), and
   Running and Cycling.
10. **First run makes an area for chips too**: two picks from one group make
    its area whether they were chips or from More ideas
    (`utils/areas.js#presetIdOfIdea`).
11. **Three more health words** (D-35): a tracker whose name says therapy,
    vitamins or smoking asks who can see it before it is made, since the
    catalogue now offers all three.

**What this doesn't settle.**

- Which ideas, which groups and which figures. The lists are the part most
  worth the owner's eye; changing one is an edit to one line of
  `onboardingPresets.js`, and `check-presets` says at once if it no longer
  builds.
- A small yearly figure made late in the year comes to very little: 12
  outings a year, made on 20 November, is "1 outings in all by 31 Dec". The
  figure is right and never below 1; the unit is the tracker's own word,
  which the app never makes singular, for any goal of one. Starting such a
  goal on 1 January instead was considered and not done, since a tracker
  made today with a goal that begins in six weeks reads as broken.
- Whether a chip's second line should say the year's rate or today's real
  target. It says the rate so that the chips read the same all year.
- The artboard D0a draws one-line chips and a single More ideas fold; the
  spec's §10.70 records the departure.

**What was checked.** The web: `check-presets` (new: the year plan, the
rounding, every idea built on two days in both unit systems, the notes, the
lines, the kinds' ideas), the other check scripts, the build, and first run
and New tracker shot in both themes and sizes with axe and a Tab walk. The
iOS app carries it (iOS spec 00, C-324): its core is held to the web by a
fixture the web's code writes and passes its tests on Linux; its screens
were written on Linux and only parsed, never built or seen.

Built as P34.1 to P34.4; spec §6 "Ideas", §10.70.

---

## D-61 · Feedback: a public board for bugs and suggestions

There was no way to tell us something from inside the app but the contact
address on the legal pages, and no place to see what others had asked for.
Anisota has one: a board where people send bugs and suggestions, vote and
reply, kept in the `app.userinput.*` records of userinput.app.

**Decision (2027-01-01, the owner: "a user feedback and bug reporting area
and suggestions box … similar to what we have in Anisota, in that you can
use those lexicons to submit feedback and bugs and such, and upvote on
issues or leave comments, and I can go in and flag them and change the
status of them really easily"): a Feedback board in the app, in
userinput.app's records as they are.**

- **The records are userinput.app's, unchanged.** A piece of feedback is an
  `app.userinput.discussion`, a reply an `app.userinput.reply`, a vote an
  `app.userinput.upvote`, each in the repo of whoever made it; the board
  itself is one `app.userinput.space` in the repo of the app's own account,
  `ethogram.app`. No lexicon of ours, no table, no server of ours in
  between: what is sent here shows in userinput.app and any other app that
  reads these records, and the other way round.
- **It is public, and says so.** Feedback, votes and replies are public
  records under the sender's own name. The board says it once, the form
  says it, and the step that first asks the account's host says it.
- **Sign-in doesn't ask for it.** Writing another app's records needs the
  account's say, and most people will never send feedback, so the host is
  asked the first time someone sends, votes or replies (D-33's step-up),
  not at sign-in.
- **The owner and the moderators the owner names run it.** A status, a
  pin, a hidden item and closed replies are records in a moderator's own
  repo, and count only when that moderator is the board's owner or named
  by a member record in the owner's repo. Anyone can write such a record;
  one from anyone else is ignored.
- **Reached from Settings and from Search and commands.** A Feedback row
  beside Support the app, a Go to row and a "Send feedback" action. Not a
  fifth place, and not on a phone's tab bar. (Since later on 2027-01-02, by the
  owner's ask on the board, Send feedback is behind the bar's plus, D-76, and the
  form leads to the board: spec §10.101.)

**Details that are defaults** (built this way; say if one should change):

1. **Three kinds**: Bug, Suggestion, Question, which are the board's tags.
   The app's Set up feedback writes them with the board; the board the owner
   made at userinput.app (2027-01-01) has no tags, and the app then offers
   these three all the same.
2. **Votes are upvotes only**, one a person, and whoever sends a piece of
   feedback votes for it.
3. **Nine statuses, the lexicon's own**, under these words: Open, Under
   review, Backlog, Planned, In progress, Done, Declined, Duplicate,
   Closed. The newest status from a moderator stands. Done, Declined,
   Duplicate and Closed are resolved, and the board opens on **Active**,
   which leaves those out; Show has Everything and each status.
4. **Top, New, Yours.** Top is by votes, New by date, pinned ones first in
   both; Yours is everything you sent, whatever became of it.
5. **A moderator changes a status in one tap** from the board's own rows (a
   select on each), with Undo, or with a note from the item's More. Pin,
   Hide and Close replies are in the same menu. A mark another moderator
   made is theirs to take back.
6. **Hidden means hidden here**: a hidden item or reply is shown only to
   its author and the moderators, and stays a public record in its
   author's repo. Replies written after replies were closed aren't shown.
7. **Your own feedback can be edited and deleted**, a reply deleted with
   Undo. Deleting feedback asks first: others' votes and replies stay in
   their accounts and stop showing here.
8. **Anything can be reported** through the app's own private report sheet
   (`docs/MODERATION.md`), which goes to us and is not a record.
9. **Nothing is kept on the device.** The board is read each visit from a
   public index of the network (Microcosm's Constellation and Slingshot),
   your own records from your own host, and the moderators' from theirs;
   a count you just moved is shown as moved for two minutes while the
   index catches up.
10. **Signed out, `/feedback` is the sign-in**, not a public page.
11. **Delete my Ethogram data leaves it**, as it leaves Bluesky posts and
    Bookhive's books: the records are another app's, and the page that
    lists what stays says so.
12. **Left out for now**: pictures on feedback, banning someone from the
    board, naming what a duplicate is a duplicate of, a notification when
    your feedback gets a status or a reply, and the iOS app (iOS spec 00,
    I-161).

---

## D-62 · A press on what a friend logged opens it as a sheet

On a friend's card a chip says a tracker and its figure ("Run 8.4 km"), and a
press on it did nothing. Only the name, the like and Replies could be pressed.

**The owner, 2027-01-01:** "i think ideally when tapping on a tracker or log
in the friends feeds it would open as a sheet maybe with the tracker's
details? maybe also the comments and stuff and a track this too option?"

**Decision:** it does. The sheet holds what was logged, the tracker's details,
the like and the replies, and Track this too.

**Details that are defaults** (built this way; say if one should change):

1. **A sheet for each tracker on the card**, not one for the card: each chip
   opens its own. A press on a note or on a route opens its tracker's.
2. **What was logged first**, then About this tracker, then the replies. Track
   this too is always in view, in the sheet's foot.
3. **The like and the replies are the card's.** A card has one thread for
   everything on it, so a sheet over a card of four trackers says "Replies to
   this check-in".
4. **This week's figure** is there only where it says more than the log.
5. **The same on a profile's Check-ins, on You and on a check-in's page**;
   on that last the replies stay on the page.
6. **Your own card** opens one too, with the way to your tracker in place of
   Track this too.
7. **Replies still goes where it went**: inline on desktop, the check-in's
   page on a phone.

Spec §10.72 has what it leaves open.

---

## D-63 · You is your profile, with Settings a press away

You was drawn as D16: your head, a level card, your badges, then every setting
in one list. Settings grew to some twenty rows, so the page read as settings,
and no page showed you your own profile.

**The owner, 2027-01-01:** "currently when you click the you tab, you don't get
to see what your profile and feed looks like, it's mostly settings... i think
settings is accessible from there, but it should show your actual profile".

**Decision.** You shows your profile as others see it: the head, then your
public trackers, your check-ins and your badges, drawn with the pieces someone
else's profile is drawn with. Settings is a button at the top of it, and the
settings list is on `/settings` alone.

Nothing is stored, and nothing server side changed: no lexicon, SQL, consumer or
backend.

**Details that are defaults** (built this way; say if one should change):

1. **Three tabs, Trackers first**, as on everyone's profile.
2. **Only what is public is on it.** A line under the trackers counts what
   isn't: off your profile, or in a private space.
3. **Your check-ins come from the device**, so they are there at once and
   offline; the index adds likes and replies. Forty at first, then forty more.
4. **The level is yours whole**, private spaces included, where others see the
   public one. The streak shows only when Show my streak is on.
5. **Settings is a button with its word**, and the bell is beside it.
6. **The Support card stays** (D-47), at the foot of the page for someone who
   isn't a supporter.
7. **Check-ins opened by its address** goes up to Settings, where its row is.
8. **Only the web** (iOS spec 00, I-166).

---

## D-64 · Times read 12-hour, and the account can pick 24-hour

Every time of day the app printed was 24-hour, as the artboards draw it
("New · 16:47"), whoever read it and wherever they were.

**The owner, 2027-01-01**, with a phone shot of Notifications: "i think time
should default to be formatted in 12 hour time rather than 24. and be based on
their time zone and a setting to change this optionally".

**Decision (asked for in those words):** a time of day reads 12-hour
("4:47 PM") until the account picks otherwise; it is always the clock of the
time zone the device is in, as it was; and **Time format** (12-hour, 24-hour)
is a setting, under Units in Settings.

**Details that are defaults** (built this way; say if one should change):

1. **12-hour for everyone**, not by the device's region: the ask was a
   default, and a browser's language often isn't where its owner lives.
   Nothing is written until someone picks.
2. **The choice follows the account**, as the theme does: in the private
   space where this sign-in can keep it (D-50), else in the public
   preferences record.
3. **No setting for the time zone.** The device already knows it, and it
   moves with its owner. A day is the device's own day too, so a second zone
   here would put a log's time on a day it isn't on.
4. **Two times said together say AM or PM once** where both are in the same
   half of the day: "5:30 to 6:07 PM", "11:40 AM to 12:20 PM".
5. **The minutes are always there** ("7:00 AM"), so a column of times lines
   up; "noon" stays a word where a sentence already said it.
6. **A field that takes a time is the browser's own**, which writes it as
   the device does. The setting can't reach it.
7. **A CSV export keeps 24-hour times**, and so does everything stored: a
   spreadsheet sorts them, and another reader can't ask who picked what.

Web only: the iOS app prints 24-hour still (iOS spec 00, I-163). Spec §10.74
has what it leaves open.

---

## D-65 · Friends opens on All when Following has nothing new

Friends opened on Following each time, whatever was in it. With few people
followed, or none of them logging, that is "Nothing here yet" and a screen of
nothing, while All, a press away, had plenty.

**The owner, 2027-01-02**, with a phone shot of that page: "also if the
following tab is empty or nothing new maybe it defaults to showing All?"

**Decision (asked for in those words):** when Following is empty or has
nothing new, Friends opens on All.

**Details that are defaults** (built this way; say if one should change):

1. **Nothing new is three days** in which nobody you follow logged anything
   Following would show. It goes by the log, not by what you have already seen:
   the app doesn't keep what you have read.
2. **Following nobody counts too**, and All is where there are people to find.
3. **A line over the feed says so**: "Nothing new in Following, so this is
   everyone.", or "You don’t follow anyone yet, so this is everyone."
   Otherwise the switch would read All with no reason.
4. **It is asked again at each visit, and never saved.** The view kept on the
   device is the one you last pressed. Someone who pressed All or Discover
   keeps it, as before.
5. **A press on Following is kept to** until the app is closed: its older
   check-ins stay a press away, and coming back from a profile doesn't undo
   the press.
6. **The page never moves by itself once it has settled.** It is decided as it
   opens, or by Following's first read while the cards are still loading.
7. **Only on an answer.** Offline, or where the read failed, Friends stays on
   Following and says what happened: not knowing isn't nothing new.

Web only: the iOS app opens on Following still (iOS spec 00, I-167). Spec
§10.76 has what it leaves open.

---

## D-66 · Moderators act on reports in the app

**Question.** Reports went into a private table that moderators read in the
Supabase dashboard, and nothing could be done about one from the app. The
owner asked whether a queue in the app, seen by the brand account and admins
such as their own, with Hide on an item's three dots and a way to keep an
account off feeds, makes sense and is feasible, or whether the pipeline
should be set up another way.

**Options weighed.** (a) In the app, on our own server and index: a list of
moderators in the backend's settings, an endpoint that acts, the index
refusing to serve what was hidden. (b) A labeller (Ozone): the network's own
moderation service, whose labels other apps can read, with its own review
tool. It needs a service of its own to run, an account for it, and every
read surface taught to apply labels, and it publishes what was decided.
(c) Staying in the dashboard, with SQL by hand.

**Decided (2027-01-01).** (a), to the recommendation, with two answers of
the owner's that went against it: **the person isn't told** in this first
pass (no notification, nothing on their pages; a way for them to see it may
come later), and **the controls are on the web and in the iOS app**, not the
web alone. A labeller stays open for later: nothing here stands in its way.

The details, defaults chosen while building (`docs/MODERATION.md` §4 has the
whole of it):

1. **Who.** The DIDs in the backend's `MODERATOR_DIDS`. The session says so,
   to draw the controls; the server checks every call. A moderator can't be
   acted on.
2. **Three actions and a dismiss**, each undone the same way: hide one record
   for everyone (a check-in, a reply or a note, a tracker, a challenge); keep
   an account off feeds (All, Following, Discover, Starting soon, the
   leaderboard; its profile and links still open); stop showing an account
   (nothing of theirs shown to anyone else). One level per account.
3. **Enforced in the index**, in the tables' own read rules, so every client
   honours it, builds from before it too; kept off feeds in the feeds' views.
   The list of who is hidden is private: a client can ask only whether what
   it names is. What points at something taken down goes with it (the likes
   and replies under a hidden check-in, everyone's place in a stopped
   account's challenge), so other people's records stop showing too. A limit
   never lowers a stop.
4. **A page read from someone's host asks the index first**, and a failed
   answer is never read as "not hidden". Link previews ask too, and **fail
   closed**: while the index doesn't answer, a page previews as the app's own
   card. The owner may prefer previews to keep drawing then; it is one line
   (`og/read.js#standing`).
5. **Where the controls are**: every More menu that carries Report, and a
   Moderation page in Settings (reports grouped by subject, what is hidden,
   a log), drawn only for a moderator.
6. **Everyone else is told why** a taken-down page isn't available: "It was
   hidden by a moderator."
7. **Not told, but not hidden from them either.** Their own app looks the
   same. From outside it they could find out, and so they could from the
   replies and likes that stop showing under something hidden (§10.78).
8. **Deleting your data** deletes what moderators kept about anything since
   undone, but whatever still stands (a hide, a limit or a stop) is kept as
   one mark with the DID, so deleting and coming back doesn't lift it. The
   privacy policy says so. A moderator who deletes their data has their name
   taken off what they did.
9. **Acting closes the reports** about the thing; an undo from the toast
   opens them again. Who reported is never shown to the person, and the log
   keeps only counts by reason.
10. **Not in it**: anything in a space or a group (the index holds none of
    it), a note field, an appeal, labels other apps can read.
11. **Feedback is hidden on its own board** (D-61 reached `main` while this
    was built). A report about feedback comes through the same private
    sheet, so it is in the queue, named "Feedback by …": it can be dismissed
    and its account kept off feeds or stopped, but Hide for everyone isn't
    offered and the server refuses one, since the record is userinput.app's
    and the index never holds it. The sheet says so and opens the feedback,
    where the board's moderators (the owner's list, not `MODERATOR_DIDS`)
    have a Hide of their own.

Built 2027-01-01: the SQL (`sql/038`), the backend, the web and the iOS app
(P40.1 to P40.3). On since 2027-01-02 (P40.4, `docs/SETUP.md` §9b), with two
moderators, the brand account and the owner's. The owner, asked whether the
people with full access (D-55) should be the moderators: "two separate
lists".

## D-67 · Won by the longest streak, or by the weeks that count

A challenge of yes or no could be won by "Every day", which said "The longest
run of days wins." or by the most days. Someone who had just found the app
asked for more (Kai Jellinghaus, on Bluesky, 2027-01-01): "Yes/No but longest
streak/number of weeks wins - so you answer every day but the week(/month?) is
what gets counted. Could also work nicely with existing trackers people may
have."

**The owner, 2027-01-02**, with that post: "can we do this and other
engancements to challenges and groups?" The design, and which others, were left
open.

**Found while building it, and mended.** "Every day" didn't do what it said. A
public board ranked by the days logged, and a "No" counted as one. A private
group's board showed each person's run as it stood that day, so a broken run
lost its figure and everyone fell to 0 the day after the challenge ended.

**Built: what wins is the longest run, or how many count, of days, weeks or
months.** Everyone logs as they do now. A week or a month counts once enough of
its days are done.

- **The record says so.** The challenge's goal is the streak it already could
  hold (`cadence`: how long a period is, and how many days it takes), and a new
  optional field, `winBy`, says `run` or `periods`. Without it a challenge is a
  run, which is what every one made before this promised.
- **One set of rules**, `utils/challengeStreaks.js`, for your own figure, a
  group's board, the charts and the words; `sql/039` has the same rules for
  the public board, and `check-challenge-board` runs the two against each
  other.
- **When it is over** the page says who won, and Do it again starts the same
  one over.

**Details that are defaults** (built this way; say if one should change):

1. **A run never drops back.** It is the longest in the challenge's dates, not
   the one going now, so a miss costs the lead and not what was done.
2. **A "No" is not a day done**, and neither is a 0. A day logged twice is one
   day.
3. **Weeks run Monday to Sunday and months are the calendar's**, as everywhere
   in the app. A week that the dates cut short counts only if enough of its
   days are left.
4. **Three days a week and ten a month** to start with, and the dates offered
   are whole weeks or months.
5. **Any tracker can count a yes or no won on days**: a day counts when
   anything is logged in it. A project or a game can't. A tracker already set
   up as a yes or no is still the one offered first.
6. **A target has no single winner.** Whoever got there reads "Reached it";
   any other challenge has whoever is 1st, shared when they are level, and
   nobody where the best is nothing, or by a limit or a range.
7. **Anyone who was in it, or made it, can do it again**, wherever they can
   start a challenge (in a private group that is whoever made the group), for
   the same people: everyone in the group, or the people a public one counted.
   It is their own new record, and the description, emoji and setup go with it.
8. **Nothing is announced.** No notification says a challenge ended.
9. **Someone you blocked isn't on your board**, as before, so a challenge they
   won reads as won by whoever is 1st without them, you included.
10. **Not in the iOS app** (iOS spec 00, I-170).

**Not built:** one target a whole group reaches together (D-9's later step),
and days off that don't break a run. Spec §10.79 has what it leaves open.

## D-68 · Updates: the news about the app, written in it

Nothing told people what was new. A feature went out with a deploy, and the
only places to say so were a Bluesky post and the newsletter, which goes only
to those who asked for it.

**Asked for (2027-01-02, the owner): "some sort of system … by which I'm able
to send out announcements about new features and things added to the app …
create those and post them from my account or the brand account from within
the app itself … those things would appear maybe in everyone's notifications
… a section within the app that is basically a page for all app-related
updates and news, and we could use standard site for this".**

**Built: a page called Updates, written in the app, kept as standard.site
records in the brand account's repo, and a row in everyone's Notifications.**

- **The records are standard.site's, unchanged** (`docs/UPDATES.md`). One
  `site.standard.publication` and a `site.standard.document` for each update,
  its text in Markdown. No lexicon of ours, no table, no server in between,
  and any app that reads these documents can show them.
- **They all live in one account, `ethogram.app`.** A publication belongs to
  one repo, and readers find its documents there. So "from my account or the
  brand account" is who signs it: an update signed by a person names them in
  the record (`contributors`) and shows their face and name, and it is
  published by the brand account either way.
- **Whoever has that account signed in on their device can write.** From it,
  or from another account on the same device without switching: the app uses
  the brand account's own sign-in there. Nobody is listed anywhere.
- **Notifications are worked out on each device.** The app reads the newest
  few from the brand account's host and lists them among your notifications.
  Nothing is sent to anyone, and the server isn't involved.

**Details that are defaults** (built this way; say if one should change):

1. **It is called Updates**, at `/updates`, with a row in Settings, a link in
   the landing's foot and a row in Search and commands. Not a fifth place.
2. **The page and each update are public**, signed out too, with a link card
   of their own.
3. **"Ethogram posted an update"**, the title under it, the app's mark for a
   face, counted in the unread dot. Only what came out after an account
   finished first run: someone new doesn't arrive to a year of news.
4. **No push and no email.** Both reach people who didn't open the app, so
   each should be a choice of its own.
5. **Not tied to who moderates or has full access** (D-66, D-55): having the
   brand account on the device is the whole of it. Simple, but anyone given
   that account can do everything else with it too.
6. **From** starts as the account you are in.
7. **Permission is asked when the updates are set up**, not at sign-in (D-33's
   step-up): one account ever needs it.
8. **Published at once.** What you are writing is kept on the device; no
   drafts on the server, no scheduling.
9. **An edit notifies nobody**, and says "Edited" beside the date. A deleted
   one leaves everyone's notifications.
10. **One picture**, with no description, since the lexicon has nowhere for
    one: the form says to put it in words. The list shows no pictures.
11. **Sharing to Bluesky is offered after publishing**, never done for you,
    and the post isn't written back into the record.
12. **Nothing to like or reply to.** Feedback (D-61) is the place for that.
13. **Not in the iOS app** (iOS spec 00, I-171).

---

## D-69 · Trackers that count records naming you

A tracker that counts itself reads one kind of record in your own account:
the posts you write, the songs you play. New followers can't be counted that
way. A follow is a record in the account of whoever followed you, and all it
says about you is your address, in one place inside it.

**The owner, 2027-01-02:** "in addition to being able to … make a tracker that
is linked to a specific lexicon, we could probably also do this for backlinks
using microcosm or constellation … one that I think a lot of people would want
is the ability to track how many new followers that they get and have a goal for
new followers on Blue Sky." The design was left open, and so was which
"pre-built trackers" to add.

**Built: a connection can say where in other people's records you are named**,
and then it counts those.

- **New followers and Mentions** are ideas, made in one press like any other.
  New followers starts with a goal for the year, 100.
- **Anything else that names you** can be counted too. From another app lists
  Bluesky followers and Bluesky mentions under From other people, and See what
  else names you asks which other records do: starter packs, badges, someone's
  guestbook.
- **The tracker never says who.** It stores the kind of record and the place
  (`connection.linkPath`, new and optional), and counts whoever it belongs to,
  so a copy of it, or a challenge made from it, counts its new owner's.
- **Who is asked:** Constellation, Microcosm's public index of which records
  link to which, which the feedback board already asks (D-61). Each day is an
  ordinary entry marked automatic, so goals, pace, streaks, metrics, trends,
  challenges, XP and the free limits are what they are for any tracker that
  counts itself.

**Details that are defaults** (built this way; say if one should change):

1. **Someone who unfollows comes off the day they followed.** The count is of
   people who follow you still, by the day they began, and the picker says so.
   Days from before the tracker was connected stay as they were brought in.
2. **The day is the one in the record's own key**, which holds the moment it
   was made. So nothing is read out of anyone's account. Seen on real follows:
   three of four dates agreed with their keys to within seconds, and the
   fourth said January for a follow whose key and place in the index both say
   December.
3. **A record whose key holds no moment isn't counted**, nor one from before
   2022 or from the future. Nor are your own: a post where you mention
   yourself is nobody naming you.
4. **Followers are people and mentions are posts.** For anything else you pick:
   each record, or each new person.
5. **Starts from today**, with Bring in past history offered as for any source.
   Up to 4,000 records are read.
6. **An index that suddenly knows of nobody isn't believed** over days already
   counted: it has lost its place, and the days stay.
7. **Never offered:** who blocked, muted or listed you. They are public too, and
   nothing this app should put in front of someone as a figure to watch.
8. **Asked only when it is needed**: as the app opens with such a tracker
   connected, while one is being set up, and on that one press. The privacy
   policy says so (its date moved on; nobody is asked to agree again).
9. **Not suggested by itself.** First run has New followers under More ideas,
   Online. From your other apps (D-45) still looks only at your own account.
10. **Not in the iOS app** (iOS spec 00, I-172): one made on the web shows its
    days there and is left alone.

**What can't be counted this way.** Likes, reposts, quotes and replies you get.
Their records name your post and not you, so they would have to be asked for
one post at a time.

**What this doesn't settle.**

- **Your total of followers**, as a reading rather than a count of new ones. It
  is one more question to Bluesky, of another kind: nobody asked for it yet.
- **Other special trackers.** The owner asked for some "that we've created to
  help people track specific things". These two are the first; likes on one
  post, or visits to a site, would each be their own study.
- **How long Microcosm runs.** It is a free service somebody runs for everybody.
  If it stops, these trackers keep the days they have and count no more.

**What was and wasn't checked.** The index's answers for a real account were
read (2027-01-02): how it orders them, that a page can come back short with more
to come, how many it holds against Bluesky's own count (the same, 1,284), and
the four keys above. The app's own code ran over a fake index that answers in
the same way, in the check scripts and the harness. It has not asked the real
one from a signed-in account.

## D-70 · Groups we host: how many people, never who

**The owner, 2027-01-02:** "I think I need to have some sort of way to monitor
atmosphere groups that are created and hosted on our host … somewhere within
the admin side of the app for the brand account and any moderators or admins
maybe … the groups that we have, how many people are in the groups, while
still respecting their privacy, obviously. We don't want to go too far on
that side of things."

**What was already public, and what wasn't.** Any atproto host tells anyone
which accounts it holds, so which groups are on ours, and their addresses, were
never private. How many people are in one is: a group's member list is read by
its members alone. We hold that list, as the host, so showing it would have
been easy, and is what "too far" means here.

**Options weighed.** (a) Our server reads each group's member list as the host,
counts it, and shows the figure. It would have to hold a key that opens every
group's private data. (b) A moderator joins every group. (c) The host counts
for itself and hands over figures alone.

**Built: (c).** A script on the droplet counts the people in each group every 15
minutes with one query, and nothing but its answer leaves the machine. Settings
has a row, Groups we host, for a moderator or an admin: the groups, how many
people are in each, and how many people that is in all.

**Details that are defaults** (built this way; say if one should change):

1. **Who sees it.** Moderators (`MODERATOR_DIDS`, D-66) and admins (People with
   full access, D-55), either list being enough. The server checks at every
   call. Not members with full access who aren't admins.
2. **What it says of a group:** its address, the day it came to our host, how many
   people are in it, and whether it is running, switched off by its admins, taken
   down by us or still being moved here.
3. **Its name and picture only where the group lets anyone see them.** The app
   asks the group for those as the person looking, so one that keeps its
   profile to its members is listed by its address alone, to us as to anyone.
4. **What it never says:** who is in a group, who started or runs it, who asked
   to join, what is written or tracked there, or when it was last used. The
   last is nobody's name, but it is about what people do there; say if a quiet
   group should show as quiet.
5. **A small group's figure is shown as it is.** "1 member" is its starter
   alone, and says nothing that its address being there doesn't.
6. **Everyone is counted once** in "People in them", so it is less than the
   rows add up to.
7. **It changes nothing.** No take down, no message to a group's admins.
   Taking one down stays a command on the droplet (`group-host/README.md`,
   "Running it").
8. **Nothing is kept:** not on the device, and not by our server, which asks the
   host each time. So there is no history, and no chart of growth.
9. **The privacy policy says it**, under Groups we host, with `POLICY_DATE` moved
   on. Nobody is asked to agree again (`TERMS_VERSION` stands).
10. **Not in the iOS app** (iOS spec 00, I-173).

Until the count is turned on, on the droplet and the backend
(`group-host/README.md`, "Counting the groups"), the page lists the groups with no
figures and says so. Spec §10.82 has what it leaves open.

## D-71 · Admin: one page for the app's own side, and how much the app is used

Moderation (D-66), Groups we host (D-70) and People with full access (D-55)
each had a row of its own in Settings, among rows about the person's own
account. How many people use the app could only be
found by asking the database by hand.

**Asked for (2027-01-02, the owner): "improve the admin side of the app …
maybe it has different sections … a little dashboard of trackers that are
basically like internal trackers that are basically showing and tracking usage
of the app over time, so I can check it within the app … number of active users
over a given period, whether it's like day, week, month … chart visualizations
of those that are styled in the same way our trackers are … the number of
unique logs or entries that are being made, top users, that sort of thing".**

**Built: one Admin row in Settings, opening a page with a row for each part and,
for an admin, Usage: a tile for each thing counted, drawn as the board draws a
tracker, each opening a page drawn as a tracker's page is.**

- **They look like trackers and aren't any.** No record is written in
  anyone's repo and nothing is kept on the device: the server counts, and only
  an admin is answered.
- **Opening the app is counted apart from logging.** On 2 January 2027 more
  than half of the people who opened the app that day had logged nothing in
  public, so "who logged" alone would have said half of how many people use it.
  The server keeps the first and the last day each account opened the app, and a
  number for each day, week and month. That is all: which days someone opened it
  can't be read back.
- **Everything else is counted from the index**, which already has it, back to
  27 December 2026, when its records began under these names.

**Details that are defaults** (built this way; say if one should change):

1. **Eight tiles**: Active people (who opened the app), People logging, Logs
   (made by hand), Automatic logs (a connected app, Apple Health or a file;
   never past history brought in), New people, New trackers, Interactions
   (follows, likes, replies) and Challenges (made or joined).
2. **Day, Week or Month**, one switch for every tile, Week to start. A tile says
   this one and the one before ("112 last week"), with 7 days, 8 weeks or 6
   months of bars. Its page goes back 4 weeks, 3 months or a year.
3. **Weeks start on Monday, and days at midnight Eastern time** (the owner's word,
   2027-01-02). `USAGE_TIME_ZONE` on the backend moves that to another zone.
4. **Most logs**: who logged the most by hand in the period, five and then up to
   twenty, each opening their profile. It never says who only opened the app.
5. **Nothing from a private space is in it**: the server never sees any. The page
   says so once.
6. **A period from before something was counted isn't a zero.** Opens are counted
   from the day `sql/040` was applied (1 January 2027, Eastern time), and a chart says "Not counted then" before
   it.
7. **For admins, not moderators** (D-55's list, not D-66's). A moderator who isn't
   an admin sees Admin with Moderation and Groups we host alone.
8. **Everyone here is counted**, the brand account and whoever runs the app too.
9. **Web only** (iOS spec 00, I-174). The iOS app's opens are counted.

## D-72 · Which Bluesky app things open in

**The owner, 2027-01-02:** "Can we add the Aturi waypoints package and it's set
up for offering the user the ability to, when you tap to share something to Blue
Sky or post to Blue Sky or copy or like open in Blue Sky, it would offer a
pre-built list of client options that we curate, as well as a setting that would
allow someone to choose their default."

**Before.** A profile's Open on Bluesky and the View of a post just made went to
bsky.app, whichever app the person reads Bluesky in, and the composer posted
from here or not at all.

**Built.** A list of seven Bluesky apps, in an order we keep
(`src/constants/bskyApps.js`): Bluesky, Anisota, Blacksky, Deer, Mu, Northsky
and Witchsky. The addresses and the marks are Aturi's (`@aturi.to/waypoints`).
Settings has a row, Bluesky app, which is Ask each time until an app is picked.

**Details that are defaults** (built this way; say if one should change):

1. **Which apps.** Each opens a profile and a post, and starts a post with your
   words in it, by the package's own account of them. Left out: Impro drops the
   words, Red Dwarf and Lea can't start a post. Bluesky is first and the
   rest go by name.
2. **With an app picked, no list shows.** Everything goes straight there, and the
   control says so ("Open in Anisota"). Settings brings the list back (Ask each
   time). With none picked the control says what it always did, and the list
   opens.
3. **The list can set the default too:** Always use the one I pick, off each time.
4. **Posting stays here first.** Share to Bluesky and Post still open this app's
   composer, which posts to your account at once with the card, the people
   mentioned and what you wrote. Open in another app is beside Copy link there,
   and takes the words and the link; that app draws its own card. A picked
   default doesn't skip the composer, since a post made here is one press and one
   made there is a trip.
5. **Not in a tracker's first post as you log.** That sheet asks whether this app
   may post by itself, and a trip elsewhere is no answer to it. Posts made as you
   log are made here, always.
6. **Copying.** Each app in the list has a button that copies its own link to the
   profile or the post. Copy link everywhere else is this app's own
   address, as before.
7. **Signed out** the list opens each time, with nothing to remember.
8. **Where the pick is kept.** With the account (`bskyApp`), so every device has
   it: in the private space where the account can keep settings there (D-50), else
   in the public preferences. An app later taken off the list reads as Ask each
   time, and the record keeps what was picked.
9. **`@aturi.to/waypoints-react` isn't used.** It brings its own sheet and another
   icon set; the list is drawn from this app's own pieces.
10. **The privacy policy says it:** an app you take a post to gets its words.
    `POLICY_DATE` was already moving to the 4th; nobody is asked to agree again.
11. **Web only** (iOS spec 00, I-175).

Not checked: whether each of the seven sites is up and takes these addresses
today. The container this was built in can't reach most of them. Spec §10.84 has
what else it leaves open.

## D-73 · Who may start a group on our own host

**The owner, 2027-01-02**: "Could we investigate putting some sort of system in
place whereby if you're a free user, you have to earn a certain number of
experience points or something before you're able to create a group on our group
host? But if you're a paid member, you can create groups. Like you can create up
to 5 groups. And that would be like an additional incentive for paid members,
but it would also help us cut down on potential group spam."

Then, of what was proposed: "Yes, these numbers that you suggest are good for
me, and I would go ahead and get these implemented. ... We just need to make
sure that, yeah, someone can't easily generate groups arbitrarily on the host."

**Decided:**

- **Without support: one group at a time**, once they have logged on **seven
  different days**.
- **Supporting: up to five at a time**, with no wait.
- **Joining a group stays free**, and so does a private group on your own
  account.

**Days, not experience points.** XP is worked out from records in people's own
accounts, whose dates and figures are whatever their writer says: a script can
write a year of logs in a minute and reach any level. What can't be made up is
the day a log reached our index, by our clock. Seven of those take seven days.

**Where it holds.** Our app is only one way to ask the host for a group: its
console and any other app ask it too. So the host's gate (D-48) asks our server
before any of the five ways a group can get onto it, and with no answer no group
is started. group-host's own invite codes can't do this: a code lets someone
start any number, for good.

**Details that are defaults** (built this way; say if one should change):

1. **A group counts while it is on the host**, whoever runs it now: handing one
   over doesn't free the place, and deleting it does.
2. **When support ends nothing is taken away.** All five go on; they can start
   another once they have none. There are no 30 days' grace as D-43 has, since
   there is nothing to lose.
3. **Anisota's members and people with full access (D-55) count as
   supporting.**
4. **Logs in a private space don't count**, since the server never hears of
   them. New group says so to someone who keeps trackers in one. Days are UTC
   days, and history brought in from before counts for nothing.
5. **New group shows how far along you are** ("4 of 7 days") in place of the
   form, with Support the app under it, and a private group a press away.
6. **An account a moderator stopped (D-66) can't start one**, and reads only
   "You can’t start a group here."
7. **If our server doesn't answer, nobody starts a group** until it does.
8. **Five a day for one person stays** (D-48), over the rest.
9. **The numbers are the backend's** (`GROUP_DAYS`, `FREE_GROUPS`,
   `SUPPORTER_GROUPS`), so they can change with no release.
10. **Groups there before this** count for nobody: only what is started from
    now on is kept.

**What it doesn't stop:** someone patient with several accounts. It makes that
slow, and what is made that way can be taken down. `docs/GROUPS.md`, "Who may
start a group", has how it works; spec §10.85 what it leaves open.

## D-74 · So many times a month: the tile shows this month

**The owner, 2027-01-02**, with three phone shots of "Leave home without phone",
a yes or no with the goal 4 times a month: "the default visualization of the
tracker, should be better like reflect the current state of it. So like when I
have 0 … it needs to have some sort of visualization that feels more like that,
connected to it."

**Before.** Such a tracker said its streak of whole months everywhere: "0 months"
on its page, "0 month streak" on its tile over the week's seven days, four of them
outlined as missed, and "Days done 0 of 5" under it. So it read 0 through the
whole first month however often it was done, and its picture was of a week the
goal says nothing about.

**Built.** For a yes or no with a goal of so many times a week, a month or a year,
what is said first is this period's count, "0 of 4 this month", and its picture is
a slot for each time the goal asks for, filled as they are done: four empty slots
at 0, one filled at 1, all four once it is kept. The same count is on its page (with
"4 to go, 14 days left."), its row in the list, Home, and the check-in's card.

**Details that are defaults** (built this way; say if one should change):

1. **The streak is second**, beside the count, and only once there is a whole
   period behind this one: "3-month streak". The first month kept is no streak yet,
   so a 0 is never printed.
2. **Once a period is said in words**: "Not yet this week", "Done this week", over
   one slot.
3. **Up to ten slots are one row, up to twenty two rows**, and more than that is a
   bar ("2 of 25 this month").
4. **More than the goal asks for** fills the slots and keeps the true count: "5 of 4
   this month".
5. **Days left count today** until it is done today.
6. **The week's days are still a pick** (D-58: This week, in Edit on the board), and
   Last week always shows its days.
7. **The page drops "This week: Days done, Days missed"** for these goals. A day
   not done is no miss when four a month is the goal.
8. **Home's table of the week** says "0 of 4 in Oct" at the end of the row; its
   column is too narrow for "this month".
9. **Every day is as it was**: a daily goal keeps its streak and its week of days.
10. **Only a yes or no.** A count or an amount kept so many weeks or months, a
    journal, a form and a clock read as they did.
11. **Your own screens only.** Your profile, as others see it, and link cards still
    say how many days this week.
12. **Web only** (iOS spec 00, I-177).

---

## D-76 · A plus in the middle of the tab bar

**The owner, 2027-01-02:** "I wonder what it would look like if we updated
the nav bar, like the mobile nav bar in the iOS app and on the web app, so
that it actually has basically 5 buttons instead of the 4, and its 5th button
is added in the middle and is basically an action button, like a plus symbol",
to "quickly tap to create a new log, or like add data, or start a new tracker,
or start a new challenge, or create a group, or invite friends."

**Drawn first, then decided.** Three images: the web with the plus inside the
bar or raised over its edge, the iPhone's system bar with a disc or an
ordinary tab, and the sheet. The owner's answer: "Okay, let's go ahead and get
this fully added to the app. I think it's a great move. I think on the web it
should sit inside in the middle, and then on the iPhone I think it should be
in the middle as well. And yeah, tapping a simple tracker could log it right
away."

**Decision.**

1. **Home · Trackers · plus · Friends · You**, on a phone. The plus is an
   action and not a place: it opens a sheet over the page you are on, and the
   place you are in stays lit. It sits inside the bar in both apps.
2. **The sheet is your trackers, then what can be started.** A tracker that
   needs nothing typed is logged by the press itself.
3. **Home's + Log and Trackers' + New leave a phone's headers.** Two buttons
   for one thing, one of them a thumb away on every page.

**Details that are defaults** (built this way; say if one should change):

1. **A press does what the tracker's own button does in a row.** A count goes
   up by its step and a yes or no is done: the sheet closes, and a toast says
   what was logged and where the day stands, with Undo ("Added 1 to Water, 6
   glasses today"). An amount, a rating, a journal, a choice or a form opens
   the log sheet; a clock starts or stops; a book or a film opens its sheet; a
   game its page.
2. **A press never takes a log back.** A yes or no already done opens its
   sheet, where a row's button would untick it: here nobody was looking at it.
3. **The corner says what a press does at once** ("+1", a ring to tick, play),
   or that it is done for today (a filled check). No mark means it opens
   something.
4. **The order is the check-ins', then the order the trackers were made**, as
   Home lists them. What is done for today goes last. A count and a clock keep
   their place, since they are pressed again, and nothing moves while the
   sheet is up.
5. **Seven trackers and More.** More opens the log sheet's own list: every
   tracker, and another day, so a phone still reaches both.
6. **New tracker, New challenge, New group, Invite friends, Send feedback.** New
   group only where the account's host can hold one. Invite friends is D-78's
   sheet, Send feedback D-61's form (added the same day, spec §10.101). Drawn a word
   each, Tracker across the first row and the rest sharing the second, by the
   owner's ask later that day.
7. **Undo takes back its own press** and nothing logged since, and a day with
   nothing before it is left empty again.
8. **With nothing to log by hand** the sheet is titled Start something and has
   only those.
9. **No plus where there is no tab bar**: a tracker's page has its own Log
   button there, and its History, its Settings, Groups and a challenge have no
   bar of places. From 1000px and on iPad the sidebar stays as it was, with
   New tracker in it, and Home keeps Log something.

Spec §6 "The plus" and §10.88 have the rest, and what it leaves open.

## D-77 · A new tracker's emoji and colour follow its name

Since D-37 every new tracker needs an emoji, and New tracker stopped at Details
until one was picked: a sheet of every emoji, a press, then another on "Use 🎸".
The colour was a second choice, blue until someone changed it.

**The owner, 2027-01-02:** "I'd like the picking emoji flow to be a lot simpler
or smarter, as well as like the color. Like I think it would be neat if when
someone is typing in a tracker name, it maybe like auto picks an emoji for them
based on the keywords or something. And it picks a color that complements the
emoji automatically. And maybe that stuff is like subtly animated so it doesn't
feel super jarring. But then they can customize the emoji and the color if they
wanted to."

**Options for reading a name.** (a) The emoji set's own keywords, which the sheet
searches. They are made for searching, so they guess badly: they gave 26 of the
159 ideas the catalogue then held the emoji chosen for them by hand ("Water the plants"
was a wave). (b) A model, on a server or on the device: slower than typing, and
a name would leave the device. (c) Our own list of words.

**Built: (c).** About 1,500 words and phrases in `constants/trackerWords.js`,
read on the device. It gives 141 of those 159 the same emoji, and the rest a
sensible other one.

**Details that are defaults** (built this way; say if one should change):

1. **A pick by hand always wins**, for the emoji and the colour each on its own,
   and nothing changes it after.
2. **The colour goes with the emoji.** Change the emoji by hand and the colour
   follows, unless you picked the colour yourself.
3. **One of the six named colours**, never a hex: 🎸 is Plum, ☕ Kraft, 💧 Slate.
4. **An emoji is never asked for now.** Every tracker still gets one written
   (D-37's rule stands); a name that says nothing takes its kind's.
5. **One press in the sheet** uses an emoji and closes it.
6. **It waits a third of a second** after the last key, so it doesn't flicker
   through every word on the way.
7. **Only while a tracker is being made.** Renaming one that exists changes
   neither.
8. **An idea from the catalogue keeps its own** until its name is changed to
   something the list knows. A workout, Books and Films keep theirs whatever
   they are called.
9. **First run's typed ideas** go by the same list, and get a colour as well,
   where every one of them was grey.
10. **In the iOS app, only first run** (iOS spec 00, I-179).

Spec §10.89 has what it leaves open.

## D-78 · Inviting friends: what an invite is to, and what it earns

**The owner, 2027-01-02:** "I think I'd like to figure out a way to make the
invite, like referring and inviting friends loop more successful and front and
center, and make it so that you can unlock paid supporter status by inviting a
certain number of friends." Then, to what was proposed: "I'd say maybe we give
people a maximum of 3 months for 3 friends, or a year if they can get to 10 …
it only counts as a friend maybe if they, if the person uses the app, creates
tracker, uses it … let's make it easier to find, and maybe have an option for
when you invite someone, whether you want it to include a challenge or
something, or just a general invite … the invite flow from a challenge could
have a particular card … if it's a group invite, it's specific to that group,
and so forth."

**What was there.** One link, in Settings and behind a small button on Friends;
a card that said nothing of who was asking; and a question after sign-in that
came late and was easily missed. On the day this was decided the index held no
referral at all.

**Decided by the owner:** three months for three friends, a year at ten, and no
more than that; a friend counts only by using the app; Invite is easier to
find; an invite can be to the app, a challenge or a group, each with its card.

**Details that are defaults** (built this way; say if one should change):

1. **Who counts as a friend:** someone new to Ethogram, who said you invited
   them within two weeks of joining, made a tracker, and logged by hand on three
   different days, each log for its own day or one of the two before it. So two
   people already here can't invite each other, and a week typed in at once is
   one day.
2. **Who can't be counted:** a friend who tracks only in a private space, whose
   logs never reach our index, and one whose trackers only count themselves. The
   page says the first.
3. **The server counts and gives it**, when the person's app next asks whether
   they are a supporter, so the months begin when they can use them. Nobody
   claims anything. The numbers are the backend's (`backend/lib/invites.js`) and
   the app says whatever it answers; where it answers nothing, nothing is
   promised and an invite is only an invite.
4. **Each step once.** Ten gives a year from that day, not a year on top of what
   was left of three months. After ten there is nothing more to earn.
5. **Someone who already supports the app** (paying, or given it) earns it all
   the same, and it waits until that ends, so nobody's months run out beside a
   plan they pay for.
6. **It is support like any other:** the badge, no limit on trackers and boards,
   and the 30 days after it ends (D-43). Nobody's badge says how they came by it.
7. **Where Invite friends is:** the Invite button on Friends, a card there and on
   You with a place for each friend, a link in the sidebar, behind a phone's plus (D-76), a challenge's Share
   and its invite sheet, a group's page, after making a challenge, and, on a few
   days of a check-in streak (3, 7, 14, 30, 60, 100, 200, 365), a row under the
   summary. The Support sheet says "Or bring 3 friends for 3 months free". **Not
   on Home**, as Support the app isn't (D-47).
8. **One sheet for every invite:** Just the app, one of your challenges, or one
   of your groups, with the card its link shows. Never anything in a private
   space, which a link can't open, nor a challenge that counts only the people
   its maker names, unless it is opened from that challenge, which says so.
9. **Who is asking is said** on the card, on the page it opens, on the sign-in
   and in first run, whose first question is whether they invited you. Following
   them comes ticked, and can be unticked. Someone who skipped it is asked once
   more, in their first two weeks.
10. **A link names someone only where it may.** A card names an account only if it
    uses Ethogram and no moderator took it down, and beside a challenge only if
    it is in it. A group's card names nobody, since who is in a group isn't
    public, and one the group hasn't listed shows the app's own card.
11. **A count is kept when a friend leaves.** One who stops, or deletes their
    data, still counts for you, and we keep nothing that says who they were. So
    someone who deletes their data, comes back and is invited again could be
    counted twice; accepted.
12. **The privacy policy says it**, with `POLICY_DATE` moved on. Nobody is asked
    to agree again (`TERMS_VERSION` stands).
13. **Web first.** Not in the iOS app (iOS spec 00, I-180).

`sql/042` turns earning on (applied 2027-01-02); without it the sheet, the cards
and the links all work, and nothing about earning is said. `docs/SUPPORTERS.md`, "Earned by
inviting friends", has how it works, `docs/OG.md` the cards, and spec §10.90

## D-79 · Which publications an articles tracker counts

**The owner, 2027-01-02,** with a screenshot of Articles published's settings: "For
a tracker like standard site publication or like publications or blogs or
whatever, we need to be able to specify which publication entries count for. Like
for instance, I have a couple of different publications and I want my tracker to
only count blog posts that are for a specific publication. Or we could have it
also optionally allow people to have it be across multiple publications."

**Before.** A tracker counts every record of one collection, and all of a
person's articles are in one, whichever publication they are in. A condition
could pick one out (`site is at://…`) by whoever knew the field and had the
address to hand, and never two, since every condition has to pass.

**Built.** Which publications, in From another app: Every publication, or Only the
ones I pick, a list of them with how many articles are in each. Any number can be
ticked.

**Details that are defaults** (built this way; say if one should change):

1. **Every publication is where it starts,** for a new tracker and for every one
   there is. One started later counts too, without coming back here.
2. **Which sources have it.** standard.site's articles
   (`site.standard.document`) and Leaflet's older ones (`pub.leaflet.document`).
   Each article names its publication there. Offprint's and pckt's own records
   point at a standard.site one, and GreenGale's name only the article's own
   address, so those can't be told apart; their standard.site articles can.
3. **What is on the list.** Your publications, and any other your articles name:
   one in someone else's account that you write in, and articles with no
   publication, by their web address. One with no articles yet is on it too. The
   most written in is first.
4. **One publication, one row,** though some of its articles name it by its record
   and others by its web address.
5. **Changing it on a tracker that has counted** counts the days since it was
   connected again. The days brought in from before then change only with Bring in
   past history, as for any change to what it counts.
6. **It is a condition like any other, in the record:** `{ path: 'site', op: 'eq',
   equals, orEquals }`. `orEquals` is new and optional on the number and challenge
   lexicons: more values, any of which will do. Another app that reads the record
   and doesn't know it sees the first publication only.
7. **Yours stays yours.** Duplicate keeps the pick. Track this too, and a challenge
   made from the tracker, count every publication of whoever it then belongs to,
   since no article of theirs is in one of yours.
8. **The condition form** edits a condition's first value and says what stands
   beside it ("Or nl."). Typing several values for any other field was left out:
   nobody asked, and the publications need a list, not a text box.
9. **The iOS app counts by the pick** and says "Only in · 2 publications" in the
   settings. Picking is on the web only (iOS spec 00, C-339 and I-182).
10. **The privacy policy says** whose host is asked for the name of a publication in
    someone else's account. `POLICY_DATE` was already moving to the 5th; nobody is
    asked to agree again.

Not checked: a real account. The shapes of the records are from standard.site's
and Leaflet's lexicons and from records sampled off the network. Spec §10.91 has
what it leaves open.

## D-80 · Trackers are dragged into your own order on the board

The board drew an area's trackers in the area's order, a check-in's in the order
it asks, and the ones in neither by which was edited last. The first two could be
changed a place at a time, on the area's page and in the check-in's setup; the
last not at all.

**The owner, 2027-01-02**, with a phone shot of the sheet Edit on the board opens
(D-58), "How Books is drawn": "This should read “displayed” instead of drawn",
and "I'd like to be able to drag trackers to reorder on there also."

**Decision.** The words say displayed. With Edit on, holding a tile lifts it, and
it is dragged to another place among the tiles of its group.

**Where the order is kept.** Each kind of group had one place to keep it or none:

- An area's is its members, and its private part where it has one (D-27).
- A check-in's is the order it asks in.
- **The trackers in no area, or in no check-in**, get an optional `position` on
  each of the six tracker lexicons: a whole number, the lower the earlier. (a) One
  list of them in the preferences was the other way, and would have named private
  trackers in a public record (the leak rule). (b) This device alone would have
  lost it on the next one.

**Details that are defaults** (built this way; say if one should change):

1. **A tile moves within its own group.** Dragging one from Body to Home would
   change which area it is in, which the area's page and the tracker's settings
   do. To ask for, if it is missed.
2. **Grouped by check-in, a drag changes the order that check-in asks in.** The
   line over the board says so.
3. **The list follows the same order**, and has no dragging of its own.
4. **A new tracker goes first** among those in no area, as it did. So does a
   copy: `position` is left out of Duplicate, Track this too and a challenge.
5. **A mouse lifts a tile as soon as it moves; a finger holds for a fifth of a
   second**, so a swipe still scrolls and a press still opens the sheet.
6. **The same without dragging**: the tile's sheet says "2 of 3 in Home", with
   Move earlier and Move later.
7. **Not while a search is on**, since it hides some of the tiles.
8. **Moving one is not an edit**: `updatedAt` stays, so nothing else reorders.
9. **Only the web** (iOS spec 00, I-181), and not on a custom board, whose Arrange
   has arrows.

Spec §10.92 has what it leaves open.

## D-81 · Community challenges: ones the app hosts, for everyone

**The owner, 2027-01-02:** "I kind of like to be able to have a special kind of
challenge that is like a challenge that is app-wide that the entire community
could participate in and join if they want. So we would be able to have specific
challenges that we curate and host, and any of our users can join them and
participate. So maybe there's like a community section or something."

**What was there.** Any public challenge can be joined by anyone, and Groups and
challenges listed the public ones about to start, whoever made them. Nothing said
which were ours, nothing told people about one, and what a challenge is about was
never shown on its page, though its record could hold it.

**Decided by the owner:** the app hosts challenges of its own choosing; anyone on
it can join; they have a place of their own.

**Details that are defaults** (built this way; say if one should change):

1. **What makes one a community challenge is whose it is**: a public challenge,
   open to anyone, in the repo of the app's own account (`@ethogram.app`, which
   holds the updates too, D-68). Nothing in the record says it, so nobody else's
   can claim to be one, and there is no list for us to keep.
2. **Nothing new under it** but the shared target's one field and one function
   (§14): no table, consumer or backend change. Joining, counting with a
   tracker you have, the standings, notes, who won and doing it again are any
   public challenge's (D-3, D-57, D-67).
3. **Starting one is for whoever has the app's account signed in on the device**,
   from it or from another account there, as for the updates. Nobody else sees
   that there is such a button, and being a moderator or an admin has nothing to
   do with it.
4. **A page, Community challenges** (`/community`): On now and Coming up as
   cards, Ended as rows. Anyone can open it, signed in or not, and a pasted link
   to it has a card.
5. **A Community section on Groups and challenges**, under your own challenges:
   the newest two you aren't in, then See all. The ones you are in
   are among your challenges.
6. **On Friends** the featured card offers the newest one you aren't in, before a
   stranger's public challenge, and on a phone it is the strip's first tile. A
   challenge of yours that is about to start still comes first.
7. **A line in everyone's Notifications** when one is made, for accounts that
   were here by then, until the challenge is over. No push and no email.
8. **What it's about** can be written as a challenge is made, up to 1,500
   characters, and is shown on its page and on its card. Every challenge gets
   this, not only ours.
9. **The host isn't on the board** unless it says so: Take part starts off in the
   app's account.
10. **Everyone counts on their own, or toward one target together**, as the
    challenge says. The second is §14, which the owner asked for when this
    first stood here as the thing to add.
11. **Blocking `@ethogram.app` hides them**, and the page says why.
12. **The privacy policy says it**, with `POLICY_DATE` moved on. Nobody is asked
    to agree again (`TERMS_VERSION` stands).
13. **Web first.** The iOS app opens one as the public challenge it is, and has
    no page or line for them (iOS spec 00, I-183).
14. **A target everyone reaches together** ("Reach 10,000 km together"). Asked
    "do you want a shared total, like 'run 10,000 km together'?", the owner said
    "yes!" (2027-01-02); how is a default, each of these:
    - **For every challenge, not only ours**: a fifth way to win one, Reach a
      target together, for whatever adds up (an amount, a count, time, days of
      a yes or no, entries, a form's rows or one of its columns), in a group's
      challenge too. Not for a rating, an average, a streak or a project.
    - **One new field on the challenge record, `sharedTarget`.** Its goal stays
      the plain one of a challenge for the most of something, so an app that
      doesn't know the field shows it as that, "Most km", and never as a target
      each person has to reach alone.
    - **The page opens on the total**: "340 of 1,000 km", a bar with a mark where
      an even pace would be, and "On pace" or "Behind the pace". Your own part
      is under it. The total never says who is ahead and nobody wins: once it is
      over the page says "Reached together." or how far short it ended.
    - **The list under it is who added what**, most first, with no "12 km behind
      Mira". Cards (the community page, Friends, Home) say the total first and
      your part after it.
    - **It counts everyone who joined publicly**, someone you blocked too: it
      names nobody, as the number of people in it doesn't. Whoever a moderator
      stopped isn't in it.
    - **Never ahead of the truth**: a total is cut, not rounded up, so 9,999.96
      km never reads as 10,000. What you have just logged is in it at once.
    - **Its sum is the index's** (`sql/043`, one function over the board sql/038
      lets the app read), since a board shows only its first two hundred people.
      A group's is worked out on the device from everyone in it. Where the
      index can't say, the page says it is coming online and draws no figure.
    - **The target can change only until someone joins**, like any other.

`docs/COMMUNITY.md` is the how-to for whoever runs them, and spec §10.93 what it
leaves open. There is no community challenge yet: the first one is the owner's to
start.

## D-82 · Coffee kept in Arabica

**The owner, 2027-01-02:** "lets add nicer fuller support for tracking coffee via
the same framework and lexicons as @arabica.social, similar to our richer
integrations with" Bookhive "and such".

**Before.** Coffee was a count of cups, or a form (Coffee log) kept here alone.
Arabica ([arabica.social](https://arabica.social)) keeps a brew journal in your
own repo, a record for each brew, bag of beans, roaster, brewer, grinder and
recipe (`social.arabica.alpha.*`, six collections), and reads what any app writes
there. Counting its brews could be set up by hand under From another app.

**Built.** A third tracker that keeps its records in another app, by D-31's
rules: **Coffee**, a kind in New tracker after Films. Its page has your brews,
your beans and your gear, and Log a brew starts from the last one. What it writes
is what Arabica writes, so a brew logged here is in your Arabica journal, and one
logged there is here at the next load.

**Details that are defaults** (built this way; say if one should change):

1. **It is a count by the day,** not by the year as Books and Films are: "1 brew
   today, 8 this week", with the week's bars, Trends and the month. Nobody brews
   twelve coffees a year.
2. **No goal to begin with,** on the kind or on the idea: nobody is asked to drink
   more of it. Any goal can be given, a limit too.
3. **A new brew starts from the last:** its beans, brewer, grinder, recipe, dose
   and grind. Its time, stars and notes never carry over, being how that one came
   out. Another bag, or another brewer, goes on from the last brew made with it,
   never over what was typed.
4. **The form is the way of brewing's.** An espresso asks a yield where a pour-over
   asks water, a moka pot no time. The bloom, the filter, the pours, the pressure
   and the pre-infusion are under More details, which says what it holds while it
   is folded.
5. **Something new is named where it is used.** Add a bag, a brewer or a grinder
   inside the brew, and it is made with it in one commit. A roaster is typed by
   name; the same name as one you have is that one.
6. **Whole grams for a dose and water,** because that is what Arabica keeps. An
   espresso's yield takes a tenth. Temperatures are read and typed in your units;
   Arabica keeps both, and one you didn't touch is never converted.
7. **Permission is asked at the first save,** not at sign-in as Bookhive's and
   Popfeed's is (D-33): six more lines on everyone's consent page, for the few who
   keep a coffee tracker, is a poor trade. The sheet asks before anything is typed,
   since the way there reloads the page.
8. **What is in use can't be deleted.** A bag or a brewer that brews name stays,
   and its sheet says how many; a bag can be marked finished, which folds it away.
9. **Recipes are picked, not made here.** One made in Arabica fills the dose, the
   water and the pours.
10. **Someone else's brews aren't shown** on their tracker's page here, only the
    days and the count, as Books' shelf isn't.
11. **Public, always** (D-31.6): Coffee is never in a private space, and the page
    that saves one says where it is saved.
12. **A tracker already counting every brew in Arabica is a Coffee tracker now**,
    with the whole page. One that counts only some of them (a condition of its
    own) stays as it was.
13. **Suggested** to an account that has brews in Arabica from the last ninety days
    (D-45), starting with everything already there; and an idea, Coffee brews,
    under Food and drink.
14. **Web only** (iOS spec 00, I-184). The iOS app shows such a tracker as one that
    fills itself in.

Not checked: a real account. The records are built from Arabica's own lexicons and
its source, read on 2027-01-02, and held to its fields and limits by
`check-coffee`. Its collections are marked `alpha`, so they may yet change their
names, and every record here would then need the new one. Spec §10.94 has what it
leaves open.

## D-83 · A check or a cross by a group's address, and reserved names for admins

**The owner, 2027-01-02,** with a phone shot of New group: the name "Ethogram
Community", the address `community`, and in small grey words over the button "That
address can’t be used here. Try another." "1) i as an admin should be able to make a
group that's name is reserved like this. 2) the name checker or confirmation should
be more visual and have a check or x maybe if it's available?"

**Before.** Nobody was told anything until they pressed Make: the field said "Its
handle: community.ethogram.app" as if it could be had, and the refusal came back in
the foot, far from the field it was about. D-48's rules held everyone in our app, its
admins too; only the host's operators were past them, and only in the host's console.

**Built.** The address is asked about as it is typed, and the field ends in a filled
check or a ringed cross with the words under it. An admin (D-55) may start a group at
an address, or by a name, that is kept for us.

**Details that are defaults** (built this way; say if one should change):

1. **Who an admin is: People with full access' admins** (D-55), asked of the
   database at the moment a kept name comes up, never taken from the page. Not
   moderators (D-66), and not members on that list.
2. **What an admin may use**: whatever is refused for passing for us or for an
   official page. Nothing offensive, no address in another alphabet, and not the four
   that are somewhere of ours already (`www`, `api`, `groups`, `dashboard`), whose
   group would have an address that leads somewhere else.
3. **They are told it is reserved**: "support.ethogram.app is reserved. You can use
   it as an admin." Anyone else hears what they did before, "That address can’t be
   used here. Try another.", and never that it is kept, nor whether we have it.
4. **The host has the last word.** Its gate goes by its own operators
   (`GROUP_HOST_ADMINS`, on the droplet), so an admin who isn't one is refused there,
   and told which two settings decide it. The two lists stay apart on purpose: one
   is who looks after the app, the other who runs a server.
5. **Starting only.** A group renamed later is held to the rules whoever asks, since
   the gate can't see who is asking then. So one started as "Ethogram Support" can't
   have its name or about saved again until its DID is in `OWN_GROUPS`
   (`group-host/names.cjs`).
6. **A check and a cross by shape, never by colour** (spec §1): a filled ink disc and
   a ring. An arc while it is asked about, 0.4 seconds after the last key.
7. **No answer is never a cross.** Offline, with an older server or a host that is
   down, the field says only what the handle would be, and Make decides, as before.
8. **A refusal is said at its own field**, the name's under the name. The foot keeps
   what is about neither.
9. **Only the address has the mark.** A name isn't unique, so there is nothing to be
   available; one that can't be used is said when Make is pressed.
10. **Web only** (iOS spec 00, I-187), but for 1, which is the server's and so holds
    in the iOS app.

`community.ethogram.app` itself isn't only kept, it is taken: the operator started it
in the host's console on 2026-12-31. So the field says "is taken" there, to an admin
too. Spec §10.97 has what it leaves open.

## D-84 · A group or a circle

**The owner, 2027-01-02,** with a phone shot of New group, where "A group of its own"
stood over "A private group on your account": "I think it's confusing that both of
these things are called groups."

**Before.** Both kinds of D-34 were groups everywhere. New group told them apart by
whose account they were on, which means nothing to someone who has never heard of a
group host, and Friends, Home and a challenge's page mostly didn't tell them apart at
all.

**Options put to the owner.** Keep *group* for the Atmosphere ones, which every other
app that supports them calls groups too, and give the private kind a word of its own,
circle; or keep one word and explain better. **Decision: a group or a circle** ("Yes,
make this change so that it's a group or a circle.").

**What was agreed with it.** New group asks "What are you making?": "A group", "Has
its own name, members and roles. Other apps that support Atmosphere Groups show it
too.", or "A circle", "Just the people you add. Other group apps don’t show it." The
Groups and challenges page keeps its name, with Groups and Circles in it. Nothing
already made changes: a private group is a circle from that day.

**Details that are defaults** (built this way; say if one should change):

1. **Only words changed.** The collection (`app.ethogram.group`), the addresses
   (`/friends/groups/…`), the stored records and the code keep the older names, as
   areas did when folders became areas (D-27).
2. **Each place says the one it is**, "Circle challenge", "Group · 3 people", and a
   place for either says both: "A group or circle", "Groups and circles" in Search.
3. **The way in says what can be made**: New group or circle, and New circle where no
   group can be started.
4. **Which a space is** is told by whose account it is on: one of the Atmosphere
   Groups the app knows, else a circle (`utils/groupKind.js#spaceKind`). A group you
   left and no longer hold anything of could read as a circle until its page is opened.
5. **"Members"** is said of both.
6. **In both apps** (iOS spec 00, C-336), the iOS one written on Linux.

Spec §10.99 has the faults found on the way and what it leaves open.
