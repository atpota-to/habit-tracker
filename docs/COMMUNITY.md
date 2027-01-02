# Community challenges

The challenges Ethogram hosts for everyone on it (D-81; spec §6 "Community
challenges"). This file is for whoever runs them: how to start one, change it
and end it, and where people see it.

## What one is

A challenge in the repo of the app's own account (`ethogram.app`,
`src/constants/community.js`) that is public, listed, and open to anyone. That
is the whole rule (`src/utils/community.js#isCommunity`):

- Nothing in the record says so, and there is no list to keep. A challenge in
  any other account is never one, whatever it says about itself.
- One that account makes for named people, or keeps to its link, is an
  ordinary challenge.
- There is no lexicon, table or server of its own. Joining, the standings, the
  notes, how many are in and a target reached together are what every public
  challenge has.

## Starting one

1. Sign in as `@ethogram.app`, or have it signed in on this device beside your
   own account (Settings → Accounts).
2. Open **Community challenges** (Friends → Groups and challenges → See all, or
   Search and commands) and press **Start a community challenge**. From another
   account the button switches to `@ethogram.app` first. Nobody else sees it.
3. Make it as any challenge. Two things differ in that account:
   - **What it’s about** is worth filling in: it is shown on the challenge's
     page and on the card people join from (up to 1,500 characters).
   - **Take part** starts off, so the app isn't a name on its own board. Turn
     it on if it should be.
4. Invite nobody. Once anyone is invited, only the people invited can join, and
   it isn't a community challenge.

What works best with a crowd is something nearly anyone can do on any day: a
yes or no won by the longest streak or by how many days or weeks count, which
people can count with a tracker they already have (D-67).

## One target for everyone

Under How it's won, **Reach a target together** makes one target everyone adds to
("Reach 10,000 km together"), where the others have people counting on their own.
It is there for whatever adds up: an amount, a count, time, days of a yes or no,
entries, workouts.

- The page opens on the total, with a bar, a mark where an even pace would be, and
  "On pace" or "Behind the pace". Under it is what each person added, and nobody
  wins. Once it is over it says "Reached together." or how far short it ended.
- **Pick a target you can change your mind about.** It can be edited only until
  somebody joins. A few people a day for a month add up to less than you would
  think: ten people running 5 km twice a week is 430 km in a month.
- **A yes or no adds up in days done**: each person adds 1 for every day they do
  it, so ten people for 30 days is 300 at most. The line under the target says how
  many people it takes, every day, as you type it.
- The total is everyone who joined, and grows as the index hears of each log,
  usually within a few minutes.

## Changing or ending one

They are the owner's controls in More on the challenge's own page, in the app's
account. **Edit the challenge** changes its name and what it's about at any time;
once someone has joined, its start and its target are fixed and its last day can
only move later, so nobody loses days they were counting on. What it counts never
changes. **Delete the challenge** takes it off the community page and out of
everyone's notifications; whoever joined keeps their tracker and everything they
logged. One whose last day has gone moves to **Ended** by itself, and its page
says who won.

## Where people see it

| Where | What |
|---|---|
| Community challenges (`/community`) | On now, Coming up, Ended. Public: a link to it opens signed out, and a pasted link has a card of its own |
| Groups and challenges | A Community section under your own challenges: the newest two you aren't in, and See all |
| Friends | The featured card on a computer, and the first tile in the strip on a phone, while there is one to join |
| Notifications | "Ethogram started a community challenge", for everyone who was already here when it was made, until it ends |
| The challenge's page and its link card | "Community challenge" where others say "Public challenge" |

Nothing is pushed and no email goes out. A device asks the account's host for
them when the app opens, about once an hour (`app/effects/NewsSync.jsx`, beside
the updates), and keeps the newest thirty, so they are there offline.

## What to know

- **The board and the people counts come from our index**, as every public
  challenge's do. While the index can't be reached the challenges still show and
  can be joined, and the figures say they are coming.
- **Everyone who joins is public.** Their name is on the board, and what they
  count it with has to be public for the board to read it.
- **Moderation is the usual one** (`docs/MODERATION.md`): hide a note, limit or
  stop an account.
- **Blocking `@ethogram.app`** hides them, and the page says so.
- **Another account can host them in a build** with
  `VITE_COMMUNITY_OWNER_DID` (a preview, or a fork).

## Not built

A notification as one begins, is about to end or reaches its target; the total so
far on a link's card, which says the rule; featuring a challenge someone else
made; anything on Home before you have joined; the iOS app, which opens one as the
public challenge it is, and one with a shared target as a race for the most (iOS
spec 00, I-183).

## Checking it

`node scripts/check-community.mjs`; the harness's `--community [mode]`
(`scripts/preview/README.md`).
