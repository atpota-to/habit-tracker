# Books and films in other apps: a feasibility study

Can a tracker here write the records that the Atmosphere's book and film apps
read, so that a book logged here shows up on your Bookhive shelf and a film
logged here shows up in your Popfeed diary? Studied 17 December 2026. The
owner took it up the same day: what was decided is D-31 in
`design/decisions.md`, what was built is P10.1 to P10.3 in `design/plan.md`,
and how it looks is spec §6 "Books and films". Where this study and those
differ, they win (TMDB, for one, was left out: Wikidata finds the films).
Coffee followed by the same rules on 2 January 2027, kept in Arabica: D-82, P56,
spec §6 "Coffee".

**Short answer: yes, and it's a good fit.** Both apps pick up records from the
network whatever app wrote them, both publish their schemas, and this app
already has most of the plumbing: reading another app's collection
(`utils/connection.js`) and asking for write access to one when it's needed
(`hooks/useWriteAccess.js`, `backend/api/oauth/step-up.js`). The new work is a
catalog search, careful record writing, and a page that shows a shelf.

## 1. The apps worth writing to

Activity over the 30 days to 16 December 2026, from the Atmosphere's
lexicon index (creates, then distinct accounts):

| App | Collection | What one record is | 30 days |
| --- | --- | --- | --- |
| **Bookhive** | `buzz.bookhive.book` | one book in your library: `status` (want to read, reading, finished, abandoned), `stars` 1 to 10, `review`, `startedAt`, `finishedAt`, `bookProgress` (pages, chapters, percent) | 26,141 · 333 |
| **Popfeed** | `social.popfeed.feed.listItem` | one work (film, show, book, game, album) on one of your lists | 38,064 · 375 |
| Popfeed | `social.popfeed.feed.review` | a rating 0 to 10, with optional text | 13,229 · 263 |
| Popfeed | `social.popfeed.feed.log` | one dated experience ("watched on 16 Dec"), the diary; new on 5 Dec 2026 | 4,656 · 130 |
| Popfeed | `social.popfeed.feed.list` | a list; system lists are found by `listType` | – |
| Skylights | `my.skylights.rel` | a rating or note on a book, film or show | 0 · (85 deletes) |

Skylights is retired: it moved its people to Popfeed (its legacy repo has a
"Migrate to Popfeed" card, and its iOS app syncs Popfeed records). Nothing else
for books or films comes close: Cinebluster, Foyerr, Shelfwise and OpnShelf
each have a few dozen accounts at most. So the two to aim at are **Bookhive
for books** and **Popfeed for films and TV**, and Popfeed for books too, since
some people keep their reading there.

### Do they show records another app wrote?

- **Bookhive: yes, verified in its source** (open source,
  `nperez0111/bookhive`, `src/bsky/ingester.ts`). It subscribes to Jetstream by
  collection with no filter on who wrote the record, validates each
  `buzz.bookhive.book` against its lexicon, and stores it. A DID it hasn't seen
  before also gets its whole repo backfilled. **The one condition:** the
  record's `hiveId` must already be in Bookhive's catalog. A record with an
  unknown `hiveId` is dropped (Bookhive starts a search by title, but drops
  that event). Bookhive also reads Popfeed's `list` and `listItem` records for
  books, matching them to its catalog by ISBN, so it is already
  interoperating.
- **Popfeed: yes, by strong evidence** (its AppView isn't open source).
  Several third-party tools write Popfeed records and rely on Popfeed showing
  them: the importers `trakt-to-popfeed`, `hardcover_popfeed` and
  `simkl_popfeed`, `jellyfin_popfeed_scrobbler`, flo-bit's `atmo-watch`,
  Skylights, and Bookhive's own shelves.

### How a work is identified

- **Bookhive** requires `hiveId`, its own catalog ID (`bk_…`), beside
  `title`, `authors` and `createdAt`; its own records also carry
  `hiveBookUri`, the catalog record on `@bookhive.buzz`. It has a public query
  that needs no sign-in, `buzz.bookhive.searchBooks` (`q`, `id`, `limit`), which
  returns the `hiveId` with ISBN-10, ISBN-13, the Goodreads ID, page count and
  cover. A test search for "Piranesi" from this container answered at once.
- **Popfeed** requires `identifiers` and `creativeWorkType`. Films and shows
  use `tmdbId` (and `imdbId`), books `isbn13`/`isbn10`. Popfeed publishes no
  search query, so **films need a catalog of our own: TMDB**, which is what
  Popfeed and the film bridges above use, for both the ID and the poster. TMDB
  needs an API key (kept on the backend), and its terms, as we read them, allow
  free use for non-commercial apps that credit TMDB. Whether paid supporters make this app
  commercial in TMDB's eyes is a question for TMDB (open question 2).
  Open Library (free, no key) is a fallback for books by ISBN.

## 2. What this app already has

- **Reading another app's records:** a connected `number` tracker
  (`utils/connection.js`, `trackerStore.syncConnectedTracker`) counts another
  collection's records per local day, with AND-ed filters, and materializes
  real `…entry` records (`auto: true`) that goals, streaks, challenges, XP and
  the feed already understand.
- **Writing another app's records:** `useWriteAccess(nsid)` sends the account
  through a step-up sign-in for `repo:<nsid>`; the backend registers a new NSID
  so the client metadata declares it (`lib/scope-registry.js`), and the proxy
  answers a write the grant doesn't cover with 403 `SCOPE_MISSING`. No screen
  uses `useWriteAccess` yet, so this feature would be its first real use.
- **Known integrations:** `backend/lib/scopes.js#INTEGRATIONS` declares other
  apps' collections in the client metadata up front (today only Bluesky posts),
  which avoids the ~10-minute `SCOPE_PENDING` wait a newly registered NSID can
  hit.
- **Images:** the base grant already has `blob:image/*`, so a cover or a poster
  can be uploaded as a blob the way Bookhive and Popfeed now prefer.

## 3. The shape we'd suggest

**The other app's record is the record of truth; the tracker is a lens on it and
a way to write it.** In data terms, a book or film tracker is a connected
`number` tracker that can also write:

- Logging ("Finished Piranesi", "Watched Arrival on Saturday, 4 stars") writes
  the partner record: Bookhive's `book`, or Popfeed's `log` plus its `listItem`
  (and a `review` when there's a rating or text).
- The connection's sync then reads that collection and materializes the day's
  count as an `auto` entry, so "Read 24 books this year" (a reach on a sum),
  streaks, challenges, check-ins, XP and the feed all work unchanged.
- An edit made in Bookhive or Popfeed flows back on the next load, because the
  tracker reads their records rather than a copy.
- The tracker's page reads the partner records directly to draw the shelf:
  Reading now, Want to read and Read (or Watchlist and Watched), with covers,
  ratings and dates.

Why not the alternatives:

- **A new substrate with its own collection** (`app.ethogram.shelf`) would
  need a lexicon, a SQL table, consumer and MCP changes, and would still have to
  write the partner records, leaving two copies to drift apart.
- **Writing both** (a `list` entry here and the partner record) duplicates every
  book, and an edit in Bookhive would never come back without a sync anyway.

What this shape gives up: a materialized entry is a count per day, so a feed
card says "1 book" rather than "Finished Piranesi". Naming the book means the
entry carries a reference to the partner record (a new optional `subject`
AT-URI on `…entry`, read by `feedService.enrichEntries`), or the consumer
indexes the partner collections. That's a second step, not needed for the
first.

## 4. Rules for writing someone else's records

These come from reading what the existing bridges do, and from where they went
wrong:

1. **Never invent an ID.** Bookhive drops a book whose `hiveId` isn't in its
   catalog; take it from `searchBooks`. Films take TMDB's `tmdbId`.
2. **Find before you create.** One Bookhive record per book per person
   (matched by `hiveId`, then ISBN), one Popfeed system-list item per work
   (matched by `identifiers`). Creating a second makes a duplicate on their
   shelf. That means reading the whole collection first (a heavy Bookhive
   reader has thousands of books, about 20 pages of `listRecords`), cached in
   the store.
3. **Keep every field you don't own.** Read, change only your fields, write
   back the rest untouched: the cover blob, `bookProgress`, and fields newer
   than the published schema (Bookhive's code already reads `previousReads`,
   which its published lexicon doesn't list yet). atmo-watch does exactly this.
4. **Don't overwrite the other app's edit.** Write with `swapRecord` (the CID
   read) and, on a swap failure, read again and reapply. The outbox's
   last-write-wins puts are right for this app's own records but wrong here: a
   partner write wants to be a patch that is re-read and reapplied at drain
   time.
5. **Use the rkeys the lexicon says.** Both apps key these collections by TID.
   (One bridge uses readable rkeys like `b.s.bk.123`; that works on today's PDS
   but isn't what the lexicon says.) Moving a book between Popfeed lists
   rewrites `listUri` on the same record, which is what the Hardcover bridge
   does, rather than deleting and creating.
6. **Find or make Popfeed's system lists by `listType`:** `to_read_books`,
   `currently_reading_books` and `read_books`; `movie_watchlist` and
   `watched_movies`; `currently_watching_tv_shows` and the like. Popfeed makes
   them lazily, so a new account may have none.
7. **A calendar date is local.** Popfeed's `experiencedOn` is `YYYY-MM-DD`.
   `utils/connection.js#recordLocalDate` passes it to `new Date()`, which reads
   it as UTC midnight, so anyone west of UTC would see each film counted a day
   early. A bare date should be taken as the local day as it stands. This is
   worth fixing even before any of the rest, since a connection on
   `social.popfeed.feed.log` can be made today.
8. **Use the partner's own words for status.** Bookhive's status is a token
   (`buzz.bookhive.defs#finished`), Popfeed's list item status
   `#finished`/`#in_progress`/`#backlog`/`#abandoned`. Bookhive's `stars` are
   1 to 10, shown as five stars; Popfeed's `rating` is 0 to 10 on a review (0
   for a written review with no rating) and 1 to 10 on a log.

## 5. What building it would touch

- **Backend:** add `bookhive` and `popfeed` to `INTEGRATIONS` in
  `lib/scopes.js` (declared up front, asked for through the step-up when
  someone makes their first such tracker; `check-oauth-scopes.mjs` follows).
  A small `api/catalog/tmdb.js` that holds the TMDB key, caches, and returns
  only what a record needs.
- **Services:** `services/catalog.js` (Bookhive's `searchBooks`, Open Library by
  ISBN, the TMDB proxy), debounced, network only.
- **Pure models** with a check script, as `route.js` and `workout.js` have:
  `utils/partners/bookhive.js` and `utils/partners/popfeed.js` to build a
  record from a work and a patch, keep unknown fields, map statuses, match an
  existing record, and name the system lists.
- **Store:** `logWork(tracker, work, { status, rating, review, on })` and
  `setWorkStatus(...)`, through the outbox as a partner patch op (rule 4). A
  write refused with `SCOPE_MISSING` for a partner collection is kept and asks
  for the step-up; today any non-base 4xx is dropped.
- **Screens:** New tracker gains A reading list and A film diary (or one "Books
  and films" kind with a choice), each asking which app it lives in; a
  shelf body on the tracker page; a search-and-pick sheet in place of the log
  sheet; a check-in card ("Finished a book?" or "What page are you on?",
  which writes `bookProgress`).
- **Nothing on the consumer, SQL or MCP** for the first step: the materialized
  entries already flow through them. Indexing the partner collections, for
  feed cards that name the work, is the second step.
- **Docs:** this file becomes the design; the legal pages name Bookhive, Popfeed
  and TMDB as services the app sends data to or fetches from.

The first step is smaller than workouts and routes were (P8.5 to P8.7).
Books with Bookhive alone is the smallest useful slice: Bookhive's search
needs no key, and its record is one collection.

## 6. Risks

- **Their lexicons are theirs.** Popfeed's `log` is twelve days old; its
  `posterUrl` is being replaced by a `poster` blob; Bookhive's code is ahead of
  its published schema. Keeping unknown fields (rule 3) protects their data; a
  check that compares the published schemas with a pinned copy would say when
  ours fall behind.
- **Privacy words.** These records are public in their app whatever this app
  says: "Off your profile" can't hide a Bookhive book, and A private space
  can't hold one, because neither app reads spaces. Such a tracker is Public
  only, and the page has to say so once (spec §7's public-record sentence).
- **Third parties.** Searching sends the query to Bookhive or (through our
  backend) TMDB; drawing a poster fetches it from TMDB's image host unless it
  was copied into a blob. Those belong in `/privacy`.
- **Offline.** Search needs the network; a status change to a book already on
  the shelf can wait in the outbox.
- **Etiquette.** Both developers are reachable, and Bookhive's `AGENTS.md`
  describes its ingest in detail. Telling them before shipping is cheap and
  could catch a rule we'd otherwise learn by breaking it.

## 7. Questions for the owner

1. **Which apps, and in what order?** Books with Bookhive first, then films and
   TV with Popfeed? Should a book tracker be able to write to both Bookhive and
   Popfeed (Bookhive already shows Popfeed book lists, so writing both could
   show a book twice there)?
2. **TMDB:** is the app's use non-commercial in TMDB's terms, given paid
   supporters? If not, films need a commercial TMDB agreement, or a keyless
   catalog such as Wikidata, which has TMDB and IMDb IDs but no posters.
3. **One kind or two** in New tracker, and their names.
4. **Feed cards naming the work** in the first step (a lexicon field on
   `…entry`), or later?

## 8. What works today, with no code

A **From another app** tracker can count finished books from Bookhive now:
collection `buzz.bookhive.book`, filter `status` is
`buzz.bookhive.defs#finished`, date field `finishedAt`, a Reach goal on the
sum ("24 books this year"). Films from Popfeed's diary work the same way
(collection `social.popfeed.feed.log`, filter `creativeWorkType` is `movie`,
date field `experiencedOn`), but count a day early west of UTC until rule 7's
fix lands. Both are read only: logging still happens in Bookhive or Popfeed.

## Sources

- Published schemas (`com.atproto.lexicon.schema` records): `buzz.bookhive.book`,
  `buzz.bookhive.defs`, `buzz.bookhive.catalogBook`, `buzz.bookhive.searchBooks`
  on `@bookhive.buzz`; `social.popfeed.feed.list`, `listItem`, `review`, `log`,
  `social.popfeed.defs` on `@popfeed.social`. `my.skylights.rel` publishes none.
- Bookhive's source: `src/bsky/ingester.ts`, `src/bsky/jetstream.ts`, `AGENTS.md`.
- How the bridges write: `metruzanca/trakt-to-popfeed` (`src/lib/atproto/config.ts`:
  its least-privilege scope), `lguerard/hardcover_popfeed` (`popfeed.py`: system
  lists, one item per book, moving by `listUri`), `flo-bit/atmo-watch`
  (`src/lib/server/log-records.ts`: keeping unknown fields), Skylights'
  legacy repo (`MigrateToPopFeedCard.tsx`).
- Activity: the Atmosphere lexicon index, 30-day windows to 16 December 2026.
