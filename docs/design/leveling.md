# Levels and XP

**Decided 2026-12-31 (D-43).** The score and the curve are built (P18.2):
`src/utils/leveling.js`, `sql/035_level_scoring.sql` and the iOS app's
`Leveling.swift`, which hold the same numbers and are changed together. XP for
goals and the new badges are agreed and still to build (P18.3, P18.4).

`node scripts/leveling/simulate.mjs` gives the figures here. It runs a year of 16
made-up people through the old rules and these. They compare the rules; they
don't say how people will use the app. The index held two accounts when this
was decided, both on their first levels, so the change cost almost nobody
anything.

## What was wrong

- **It paid for how many trackers you had.** Twelve daily toggles earned 46,136
  XP in a year. One habit kept every single day earned 5,860.
- **Levels slowed down too fast.** Each cost 100 XP more than the last, so by the
  second half of the year someone with one daily habit waited 60 days for the
  next.
- **How you logged mattered more than what you did.** The same runs earned 3,348
  XP typed in and 1,476 imported from a file.
- **A day's work could buy months.** Making a hundred junk trackers and following
  and liking everyone reached level 10 in one sitting. Filling in last year in
  one evening reached level 11.
- **Finishing something earned nothing.** A goal reached or a checkpoint passed
  has no XP. (Still so, until P18.3.)
- **Badges run out.** One habit kept every day earns its last one on day 100.
  (Still so, until P18.4.)

## What earns XP

| What | XP | Before |
|---|---|---|
| The first tracker you log in a day | 20 | 12, and 4 for the day |
| The second, third and fourth | 10, 6, 4 | 12 each |
| Any after that | 0 | 12 each |
| One only another app logged for you, or an import | half of those | 3 |
| A week, Monday to Sunday, with four days logged | 30 | 0 |
| A project's step ticked by hand | 30, the first three of a day | 30 |
| Trackers, areas | 20 and 8 each, the first five of each | every one |
| Challenges started, joined | 50 and 30 each, the first five and ten | every one |
| Follows, likes | 6 and 2 each, the first 20 and 100 | every one |
| Someone you brought in | 100 | 100 |
| *To come:* a goal reached, or a project finished | 100 | 0 |
| *To come:* a checkpoint reached | 25 | 0 |

The rules that go with it:

- **However many rows a tracker has in a day, it counts once**, and as by hand
  when any of them was.
- **A log written more than seven days after its day earns nothing.** It still
  counts for goals, charts, streaks and badges. The entry's own `createdAt`
  says when it was written, so logging a past day again keeps that
  (`trackerStore.js#logNumber`); a day ahead of UTC is let through, as somebody's
  time zone.
- **Imported history (`backfill`) earns nothing**, as before.
- **A step counts on the day it was ticked** (`doneAt`, in UTC). The draft had
  the first 20 of each project, which left the door open to making project after
  project; three a day is more than most real days hold.
- **A missed week costs nothing.** You go without that week's 30 and keep the
  rest. Streaks still earn badges only.
- **Areas and named groups share the five**, areas first.

Still to be settled when goals are built: a tracker earns one goal or checkpoint a
calendar month, so a goal set to 1 can't be reached over and over. Trackers
aren't limited, so goals need a limit a day as well.

## What a level costs

100, 200, 300, 400 and 500 XP for the first five, then 25 more each time: 525,
550, 575. A level always asks more than the last, and never so much more that
they stop coming.

The draft had them level off at 500. The owner asked for levels to go on asking
for more over time, and 25 is the size of step that does it without bringing back
the long waits. For one habit kept every day, how long a level takes at the end of
the first year, and when Legendary (level 30) comes:

| Each level costs | A level at one year | Level 30 |
|---|---|---|
| the same 500 | 20 days | 13,500 XP, 18 months |
| 10 more | 25 days | 16,500 XP, 22 months |
| **25 more** | **33 days** | **21,000 XP, 28 months** |
| 50 more | 41 days | 28,500 XP, 39 months |
| 100 more, as before D-43 | 54 days | 43,500 XP, 59 months |

It is one number, `LEVEL_RISE` in `leveling.js` (`rise` in `Leveling.swift`), and the
server doesn't know it: the index keeps XP, never a level. Changing it is a web
release and an iOS one, no migration.

Titles stay at levels 1, 3, 6, 10, 15, 20 and 30.

## A year under each

"With goals" adds the XP still to come.

| | XP before | XP now | Level before | Level now | Days a level, before | now | With goals: XP | level |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| One habit, every day | 5,860 | 8,910 | 11 | 17 | 60 | 30 | 8,910 | 17 |
| Three habits, 70% of days | 11,072 | 12,644 | 15 | 21 | 44 | 24 | 12,644 | 21 |
| Three habits in a check-in | 9,636 | 10,930 | 14 | 19 | 46 | 25 | 10,930 | 19 |
| Twelve daily toggles | 46,136 | 16,290 | 30 | 25 | 21 | 20 | 16,290 | 25 |
| Journal, every day | 5,860 | 8,910 | 11 | 17 | 60 | 30 | 8,910 | 17 |
| Runs by hand, 4 a week | 3,348 | 5,710 | 8 | 13 | 77 | 41 | 5,710 | 13 |
| Runs imported, 4 a week | 1,476 | 3,630 | 5 | 9 | none | 56 | 3,630 | 9 |
| Deep work, 4 sessions a weekday | 4,196 | 6,800 | 9 | 14 | 70 | 36 | 6,800 | 14 |
| 24 books through Bookhive | 188 | 260 | 2 | 2 | none | none | 360 | 3 |
| 24 books by hand, a goal and checkpoints | 436 | 540 | 3 | 3 | none | none | 715 | 4 |
| Gym twice a week | 1,684 | 2,100 | 6 | 7 | 109 | 95 | 2,100 | 7 |
| A 12-step project | 380 | 380 | 3 | 3 | none | none | 480 | 3 |
| Three private trackers and one follow | 10,858 | 12,484 | 15 | 21 | 42 | 23 | 12,484 | 21 |
| Mostly likes and follows | 1,474 | 1,400 | 5 | 5 | none | none | 1,400 | 5 |
| Farming, all on day one | 4,804 | 460 | 10 | 3 | none | none | 460 | 3 |
| A year filled in on day one | 5,860 | 240 | 11 | 2 | none | none | 240 | 2 |

"Days a level" is the average wait between levels in the second half of the
year; "none" is fewer than two levels in it.

Three habits kept 70% of the time earn about 40% more than one kept perfectly;
before, they earned 90% more. Twelve toggles earn a third of what they did.
Someone who reads a couple of books a month stays low in either. A level is about
showing up, so that seems right, and it is why badges for what you track matter.

## Badges, to come (P18.4)

Badges are worked out on the device and need nothing from the server. Every
badge there is now stays, under these or its own name.

| For | At |
|---|---|
| A streak, on a tracker or a check-in | 7, 30, 100 and 365 days |
| Days logged in all, whatever the gaps | 10, 30, 100, 200 and 365 |
| Coming back | seven days logged in a month, after two weeks or more away |
| Goals reached | 1 and 5 |
| Projects | the first step, the first one finished |
| Workouts | 10, 50 and 150 days |
| A journal | 10, 50 and 150 days |
| Hours on the clock | 10, 100 and 500 |
| Books, and films | 1, 12 and 24 |
| The first log, 100 logs, trackers, follows, a challenge, a board, friends brought in | as now |

A weekly goal's streak would count its days, from its second week, so a gym
habit reaches the 30-day badge after five weeks. Today the 7-day badge takes it
seven weeks.

"Days logged in all" matters most for people who miss days: it only goes up.

The badges called Dedicated and Unstoppable share their names with titles and
need new ones: "30 days in" and "A month straight" would do.

## Seeing it, to come (P18.4)

- The check-in's summary says what the check-in earned and what is left:
  "36 XP. 140 to level 8."
- Achievements shows the nearest badge not yet earned and how far along it is.
- A log from Trackers says nothing about XP. Every tap would be too often.

## Goals, to come (P18.3)

They need one new optional field on a tracker, a list of what was reached and
when. It has to be written down, not worked out: raising a target or starting
again would otherwise take the XP back. A private tracker's list stays in its
private space with it. The tracker's page could then show the goals it has met.
It means a lexicon change, a column in the index and the consumer, and the view
again.

## Check-ins: badges, not XP

Every answer in a check-in is already a log and already scores. Extra XP would
pay people who use check-ins more than people who log the same things from
Trackers, and D-15 says neither is the lesser way. It would also mean indexing
when everyone checked in, which D-2 chose not to do.

## Going live

`sql/035` and the web app go out together. Between the two, your own level and
the one other people see can differ; nothing breaks in either order. The iOS app
isn't out yet.

A level that was said before (`claimedLevel`, and the device's `levelSaid`) can be
higher than the new one. Nothing announces a drop; the next toast comes when the
level passes the one last said (`utils/levelClaim.js`).

## Not sure

- Whether 20, 10, 6 and 4 feel right. They are a guess that a day's first log is
  the hard one. Real use will say more than the simulation can.
- Whether an import should be worth half or the same as a log by hand. A run is
  a run; half is there because a connected app can log every day without you.
- What comes after Legendary. Levels go on past 30, and there is no title above
  it.
- Whether four days is the right week. It suits the runner here and misses
  anyone who trains three times a week.
