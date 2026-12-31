# Levels and XP: proposed scoring

**A proposal, not applied (2026-12-31).** Decision D-43 in `decisions.md`
waits on the owner. Until then the app scores by the `XP` table in
`src/utils/leveling.js` and the view in `sql/023_game_substrate.sql`.

The figures come from `node scripts/leveling/simulate.mjs`, which runs both sets
of rules over a year of 16 made-up people. They compare the rules; they don't
say how people will use the app. The index held two accounts
when this was written, both on their first levels, so a change now costs almost
nobody anything.

## What is wrong with the scoring now

- **It pays for how many trackers you have.** Twelve daily toggles earn 46,136
  XP in a year. One habit kept every single day earns 5,860.
- **Levels slow down for good.** Each costs 100 XP more than the last, so by the
  second half of the year someone with one daily habit waits 60 days for the
  next.
- **How you log matters more than what you did.** The same runs earn 3,348 XP
  typed in and 1,476 imported from a file.
- **A day's work can buy months.** Making a hundred junk trackers and following
  and liking everyone reaches level 10 in one sitting. Filling in last year in
  one evening reaches level 11.
- **Finishing something earns nothing.** A goal reached or a checkpoint passed
  has no XP.
- **Badges run out.** One habit kept every day earns its last one on day 100.
- **Two names mean two things.** "Dedicated" and "Unstoppable" are each a title
  and a badge.

## Proposed: what earns XP

| What | XP | Now |
|---|---|---|
| The first tracker you log in a day | 20 | 12, and 4 for the day |
| The second, third and fourth | 10, 6, 4 | 12 each |
| Any after that | 0 | 12 each |
| One another app logged for you, or an import | half of those | 3 |
| A week with four days logged | 30 | 0 |
| A goal reached, or a project finished | 100 | 0 |
| A checkpoint reached | 25 | 0 |
| A project's step | 30, the first 20 of a project | 30 |
| Trackers, areas | 20 and 8 each, the first five of each | every one |
| Challenges started, joined | 50 and 30 each, the first five and ten | every one |
| Follows, likes | 6 and 2 each, the first 20 and 100 | every one |
| Someone you brought in | 100 | 100 |

Three rules go with it:

- **A log written more than seven days after its day earns nothing.** It still
  counts for goals, charts and streaks.
- **A tracker earns one goal or checkpoint a calendar month**, so a goal set to
  1 can't be reached over and over.
- **A missed week costs nothing.** You go without that week's 30 and keep the
  rest. Streaks still earn badges only.

## Proposed: how much a level costs

100, 200, 300, 400, then 500 for every level after. The start is as it is now
and the later levels stop drifting away.

Titles stay at levels 1, 3, 6, 10, 15, 20 and 30. Legendary, at 30, is 13,500 XP:
about 13 months for three habits kept most days, and 18 for one kept every day.

## Proposed: badges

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

Names to settle: the badges called Dedicated and Unstoppable need new ones,
since the titles keep theirs. "30 days in" and "A month straight" would do.

## Proposed: seeing it

- The check-in's summary says what the check-in earned and what is left:
  "36 XP. 140 to level 8."
- Achievements shows the nearest badge not yet earned and how far along it is.
- A log from Trackers says nothing about XP. Every tap would be too often.

## A year under each

| | XP now | XP proposed | Level now | Level proposed | Days a level, now | proposed |
|---|---:|---:|---:|---:|---:|---:|
| One habit, every day | 5,860 | 8,910 | 11 | 20 | 60 | 21 |
| Three habits, 70% of days | 11,072 | 12,644 | 15 | 28 | 44 | 15 |
| Three habits in a check-in | 9,636 | 10,930 | 14 | 24 | 46 | 17 |
| Twelve daily toggles | 46,136 | 16,290 | 30 | 35 | 21 | 11 |
| Journal, every day | 5,860 | 8,910 | 11 | 20 | 60 | 21 |
| Runs by hand, 4 a week | 3,348 | 5,710 | 8 | 14 | 77 | 32 |
| Runs imported, 4 a week | 1,476 | 3,630 | 5 | 10 | none | 51 |
| Deep work, 4 sessions a weekday | 4,196 | 6,800 | 9 | 16 | 70 | 27 |
| 24 books through Bookhive | 188 | 360 | 2 | 3 | none | none |
| 24 books by hand, a goal and checkpoints | 436 | 715 | 3 | 4 | none | none |
| Gym twice a week | 1,684 | 2,100 | 6 | 7 | 109 | 88 |
| A 12-step project | 380 | 480 | 3 | 3 | none | none |
| Three private trackers and one follow | 10,858 | 12,484 | 15 | 27 | 42 | 14 |
| Mostly likes and follows | 1,474 | 1,400 | 5 | 5 | none | none |
| Farming, all on day one | 4,804 | 460 | 10 | 3 | none | none |
| A year filled in on day one | 5,860 | 240 | 11 | 2 | none | none |

"Days a level" is the average wait between levels in the second half of the
year; "none" is fewer than two levels in it.

Under the proposal three habits kept 70% of the time earn about 40% more than one
kept perfectly; now they earn 90% more. Twelve toggles earn a third of the XP they
do now and still reach a higher level, because later levels cost less. Someone who
reads a couple of books a month stays low in either. A level is about showing up,
so that seems right, and it is why badges for what you track matter.

## Check-ins: badges, not XP

I first suggested XP for finishing a check-in, and I'd now leave it out. Every
answer in one is already a log and already scores. Extra XP would pay people who
use check-ins more than people who log the same things from Trackers, and D-15
says neither is the lesser way. It would also mean indexing when everyone
checked in, which D-2 chose not to do.

If you want it anyway: 10 XP for the first check-in finished each day, a new
table in the index, and D-2 amended.

## What building it takes

1. **The score and the curve.** `leveling.js`, the SQL view in a new migration,
   and `Leveling.swift`, changed together. The index already holds everything
   but goals: I ran the proposed sums as SQL over the same 16 people and the
   totals matched the JavaScript for all of them.
2. **Goals and checkpoints.** These need one new optional field on a tracker, a
   list of what was reached and when. It has to be written down, not worked out:
   raising a target or starting again would otherwise take the XP back. A
   private tracker's list stays in its private space with it. The tracker's page
   could then show the goals it has met.
3. **Badges, names, the summary line.** On the device, web and iOS. The badges
   for goals wait for step 2.

Each can go in alone, in that order. The migration has to go in at the same time
as the web app, or a level can read differently to its owner and to everyone
else for that long.

## Not sure

- Whether 20, 10, 6 and 4 feel right. They are a guess that a day's first log is
  the hard one. Real use will say more than the simulation can.
- Whether an import should be worth half or the same as a log by hand. A run is
  a run; half is there because a connected app can log every day without you.
- What comes after Legendary. The busiest person here passes level 30 before the
  year is out, and there is no title above it.
- Whether four days is the right week. It suits the runner here and misses
  anyone who trains three times a week.
