# tracker (working title)

A social habit, goal, and general-data tracker built on the **AT Protocol** — a
mix of quantified-self, habit tracking, and Strava-like public accountability,
for *arbitrary* data. You track things; the records live in **your own PDS** as
custom lexicons; you can follow others, join challenges, and hold yourself
publicly accountable (reading other people's activity waits on the AppView
consumer, see Status).

> **No final name yet** (decision D-14). Everything is intentionally generic.
> The lexicon namespace is a placeholder, `to.atpota.tracker.*`, chosen so it can
> be renamed before launch (no real records exist yet).

## The tracker types

A tracker's type is its **substrate**, what an entry is; how you log it is its
**input method**; a goal is optional (`src/constants/kinds.js`,
`docs/tracker-framework.md`).

| Type | What it is |
|------|-----------|
| **number** | A number a day: yes or no, a count, an amount or a rating. |
| **time** | Start/stop clock sessions, each in a category. |
| **list** | A running log: quick notes, journal entries with photos, or picks from a fixed list. |
| **dataset** | Rows of typed fields (a workout: exercise, sets, reps, weight), with computed rollups. |
| **game** | Scorecards: matches and their scores. |
| **project** | Steps to a finish line, with an optional finish-by date. |

Every type but project can carry a goal (streak, reach, range or limit, as the
input allows). Entries are shared `to.atpota.tracker.entry` records; project
steps are embedded in the project record (as `milestones`).

## Architecture

```
.                      Vite + React PWA frontend (this repo root)        → Vercel
backend/               BFF: confidential OAuth client (@atproto/oauth-client-node) → Vercel
jetstream-consumer/    firehose → Supabase AppView worker (social; deploy later)   → long-running host
lexicons/              to.atpota.tracker.* record schemas (source of truth)
sql/                   Supabase migrations (BFF session tables + AppView tables)
docs/SETUP.md          how to deploy + configure everything
docs/design/spec.md    THE DESIGN CONTRACT (binding): Concept D; plan.md, decisions.md, artboards/
src/app/, src/screens/ the shell and the screens; src/ui/ the primitives (src/ui/README.md)
```

- **Auth** uses the **BFF (Backend-for-Frontend)** pattern: the browser never
  holds OAuth tokens. It talks to `backend/`, a confidential OAuth client that
  stores sessions in Supabase and proxies authenticated XRPC. (Modeled on the
  `anisota` + `anisota-cocoon` pair.)
- **Writes** go to the signed-in user's PDS via `com.atproto.repo.*`.
- **Personal reads** come straight from the user's PDS. The Supabase **AppView**
  (firehose consumer) only powers *social* reads of other people's public data.

## Data-model notes

- **Numbers are scaled integers.** ATProto has no float type, so a value is stored
  as `round(real * 10^scale)` with `scale` on the tracker (`utils/scale.js`).
- **Number entries upsert per day.** A number entry's rkey is derived
  deterministically from `(trackerUri, date)`, so re-logging a day overwrites
  instead of duplicating. Time, list, dataset and game entries append with
  fresh TID rkeys, many a day.
- **Tracker references are durable `at-uri` strings**, not version-pinned
  strongRefs (trackers are mutable).

## Privacy — read this

**Anything you track is stored in your public AT Protocol repo and is technically
world-readable.** Every record on a PDS can be fetched unauthenticated and is
broadcast on the firehose the moment it's written. A tracker's `visibility` can be
`public` or `unlisted` (**Off your profile** in the app): `unlisted` keeps it off
*this app's* feeds and your profile, but the AppView still indexes it, **and it
is not encryption and not hidden from someone determined to read your repo. Do
not track anything you'd consider a secret.**

A tracker can instead go in a **private space** (atproto Spaces, alpha; see
[docs/SPACES.md](docs/SPACES.md)), which keeps it off the firehose so no relay
or AppView sees it. That is access control, not encryption: your PDS and every
app a member signs in to read it in clear.

## Quick start

```bash
npm install
npm run dev      # starts Vite on :3000
```

Auth needs the backend deployed (or tunneled) so the PDS can fetch the client
metadata over HTTPS — see **[docs/SETUP.md](docs/SETUP.md)** for the full setup
(Supabase tables, OAuth keys, the two Vercel projects, env vars).

```bash
npm run lint:lexicons                  # sanity-check the lexicon JSON
node scripts/check-checkin.mjs         # the check-in engine (utils/checkin.js)
node scripts/check-shell.mjs           # the shell's pure parts (nav, gate, sync words)
node scripts/check-tracker-models.mjs  # tracker models and kept utils
node scripts/check-social-models.mjs   # social models, hooks and import rules
node scripts/design/check-tokens.mjs   # contrast and the no-hex rule
node scripts/design/check-controls.mjs # the primitives' interaction checks
node scripts/preview/shoot.mjs --all   # screenshot every route with fixture data
```

## Install & offline

It's an installable PWA (manifest + icons + service worker). On mobile, "Add to
Home Screen" gives a standalone app; on desktop Chrome/Edge, use the install icon
in the address bar.

**Offline-first.** Tracking works with no connection: every change applies
instantly, is saved to a durable IndexedDB outbox, and **syncs to your PDS
automatically when you're back online**. The sync status (in the sidebar on
desktop, under the page title on a phone) shows `Offline · N changes to sync`
while changes are queued and `Syncing` while they flush. The app shell is precached so
it launches offline, and your data is read from a local cache.

**Thumb-first.** On a phone the tabs sit at the bottom, and a flow (a check-in,
New tracker), a tracker's page and every sheet keep their main action in a bar
at the foot, so it's easy to reach one-handed (spec §4.1, §6).

## Status

**Done:** lexicons (data model), BFF OAuth backend, Supabase schema (session +
AppView), Jetstream consumer (authored), the offline-first data layer, and the
Concept D UI (`docs/design/plan.md` tracks what's left). Check-in reminders by
web push are built and env-gated (`docs/SETUP.md` §8).

**Deferred:** deploying the consumer (the social surfaces that read the AppView
stay dark until then: Friends' feeds, the public leaderboards, notifications
from other people); the final name and brand (decision D-14).
