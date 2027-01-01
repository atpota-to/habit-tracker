# Levels and XP

**Decided 2026-12-31 (D-46)** and built: the score and the curve (P21.2), XP for
goals (P21.3) and the badges (P21.4). `src/utils/leveling.js`,
`sql/035_level_scoring.sql` and the iOS app's `Leveling.swift` hold the same
numbers and are changed together.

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
  had no XP.
- **Badges ran out.** One habit kept every day earned its last one on day 100.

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
| A goal reached, or a project finished | 100 | 0 |
| A goal's checkpoint reached | 25 | 0 |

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

- **What was reached earns once a month on each tracker**, the best of it, and
  three times a month in all. Trackers aren't limited, so without the second a
  goal set to 1 on tracker after tracker would earn 100 each time. All of it
  still counts for badges.

## What counts as reached

A goal that builds up: a total, a count, or a reading to get to (100 km, 24 books,
70 kg), and each of its checkpoints. A project, when its last step is done. A goal
that starts again each day, week or month is kept, not reached, and so is a
streak, a range or a limit: the days themselves earn for those.

It is written down when it happens, in one new optional field on the tracker,
`reached`: what, when, the figure, and the plan's start. Everything else about a
goal is worked out and never stored. This can't be worked out later, because
raising a target or starting again would take it back. `src/utils/reached.js` has
the rules:

- **Only what happens while the app is watching.** A goal already met when it was
  set, or met by editing it, isn't reached. Neither is one the first look at an
  account finds met.
- **The log that got there has to earn something.** Imported history and a log
  more than a week late write nothing down.
- **Taken back the same day, it comes off.** That covers an Undo and a mistyped
  figure. From the next day on it stays.
- **Another target, or a plan begun again, is another goal.** The same one is
  never written twice.
- **Nothing private is given away.** The list is in the tracker's record, so for a
  public tracker it is public. A goal that reads a private column writes nothing,
  nor does a project with a step linked to one. A tracker in a private space keeps
  its list there. On iOS a goal that only Apple Health's figures on the device have
  met writes nothing either.
- **A copy starts with none**, and a challenge's template never carries it.

The consumer already keeps each tracker's record whole, so the levels view reads
the list from there: no new column and no consumer change. The six lexicons gained
the field, and have to be published again before anyone else's software can know
what it is.

The tracker's page doesn't show the goals it has met. The list would allow it.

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
| 100 more, as before D-46 | 54 days | 43,500 XP, 59 months |

It is one number, `LEVEL_RISE` in `leveling.js` (`rise` in `Leveling.swift`), and the
server doesn't know it: the index keeps XP, never a level. Changing it is a web
release and an iOS one, no migration.

Titles stay at levels 1, 3, 6, 10, 15, 20 and 30.

## A year under each

| | XP before | now | Level before | now | Days a level, before | now | Badges before | now | Last one on day, before | now |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| One habit, every day | 5,860 | 8,910 | 11 | 17 | 60 | 30 | 5 | 11 | 100 | 365 |
| Three habits, 70% of days | 11,072 | 12,644 | 15 | 21 | 44 | 24 | 4 | 7 | 48 | 203 |
| Three habits in a check-in | 9,636 | 10,930 | 14 | 19 | 46 | 25 | 5 | 8 | 63 | 248 |
| Twelve daily toggles | 46,136 | 16,290 | 30 | 25 | 21 | 20 | 4 | 8 | 30 | 365 |
| Journal, every day | 5,860 | 8,910 | 11 | 17 | 60 | 30 | 5 | 14 | 100 | 365 |
| Runs by hand, 4 a week | 3,348 | 5,710 | 8 | 13 | 77 | 41 | 5 | 12 | 175 | 350 |
| Runs imported, 4 a week | 1,476 | 3,630 | 5 | 9 | none | 56 | 1 | 7 | 53 | 350 |
| Deep work, 4 sessions a weekday | 4,196 | 6,800 | 9 | 14 | 70 | 36 | 3 | 9 | 138 | 278 |
| 24 books through Bookhive | 188 | 360 | 2 | 3 | none | none | 0 | 2 | none | 360 |
| 24 books by hand, a goal and checkpoints | 436 | 715 | 3 | 4 | none | none | 1 | 3 | 14 | 336 |
| Gym twice a week | 1,684 | 2,100 | 6 | 7 | 109 | 95 | 5 | 8 | 348 | 348 |
| A 12-step project | 380 | 480 | 3 | 3 | none | none | 1 | 2 | 31 | 361 |
| Three private trackers and one follow | 10,858 | 12,484 | 15 | 21 | 42 | 23 | 4 | 7 | 46 | 206 |
| Mostly likes and follows | 1,474 | 1,400 | 5 | 5 | none | none | 3 | 4 | 204 | 204 |
| Farming, all on day one | 4,804 | 460 | 10 | 3 | none | none | 4 | 4 | 1 | 1 |
| A year filled in on day one | 5,860 | 240 | 11 | 2 | none | none | 3 | 7 | 1 | 1 |

"Days a level" is the average wait between levels in the second half of the
year; "none" is fewer than two levels in it. The last two columns are the day the
year's last badge came. Most of these people bring nobody in and
join no challenge, so they don't have those badges.

Three habits kept 70% of the time earn about 40% more than one kept perfectly;
before, they earned 90% more. Twelve toggles earn a third of what they did.
Someone who reads a couple of books a month stays low in either. A level is about
showing up, so that seems right, and it is why badges for what you track matter.

## Badges

There are 38, and 13 of them were there before. They are worked out on the device
and need nothing from the server.

| For | At |
|---|---|
| A streak, on a tracker or a check-in | 7, 30, 100 and 365 days |
| Days logged in all, whatever the gaps | 10, 30, 100, 200 and 365 |
| Coming back | seven days logged within 30, after more than two weeks away |
| Goals reached | 1 and 5 |
| Projects | the first step, the first one finished |
| Workouts | 10, 50 and 150 days |
| A journal | 10, 50 and 150 days |
| Hours on the clock | 10, 100 and 500 |
| Books, and films | 1, 12 and 24 |
| The first log, 100 logs, 5 trackers, 5 follows, a challenge, a board, friends brought in | as before |

- **A streak is counted in days.** A weekly goal's weeks are seven days each and a
  monthly one's months thirty, from the second on, so a gym habit has the 30-day
  badge after five weeks. It took thirty of them before.
- **"Days logged in all" only goes up**, which matters most for people who miss
  days.
- **A journal is a list you write in.** One you only pick from doesn't count.
- **Dedicated and Unstoppable have new names**, "30 days in" and "A month
  straight", since both are also titles. The ids are the same, so whoever wears one
  still does.

One habit kept every day now earns its last badge of the first year on day 365.
After that, what is left for it is goals and other kinds of tracker.

## Seeing it

- **The check-in's summary** says what the check-in earned and what is left: "36
  XP", "140 to level 8". It is your XP with these answers less your XP without
  them, so a second check-in the same day earns less, and one that earned nothing
  says nothing.
- **Achievements** offers the furthest badge of each kind to wear, and the one you
  wear. Still to earn has the next of each, the nearest first with how far along it
  is ("24 of 30"), and a bar on the first.
- **A log from Trackers says nothing about XP.** Every tap would be too often.

## Check-ins: badges, not XP

Every answer in a check-in is already a log and already scores. Extra XP would
pay people who use check-ins more than people who log the same things from
Trackers, and D-15 says neither is the lesser way. It would also mean indexing
when everyone checked in, which D-2 chose not to do.

## Going live

`sql/035` was applied to the live project on 2026-12-31, as the web app was
merged. The lexicons are still to be published with `reached`
(`.github/workflows/lexicons.yml`, once its secret is set; `docs/SETUP.md`'s status), which
holds nothing up. The iOS app isn't out yet.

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
