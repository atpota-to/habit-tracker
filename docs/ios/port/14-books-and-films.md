# iOS port spec 14: Books and films (Bookhive and Popfeed, P10)

Scope of this file: web `7ad3c23` (#176, main), P10.1 to P10.3, D-31,
written 2026-12-17. This spec follows `7ad3c23`. #177 (P9.2, P9.3)
touched none of its files; a Books or Films tracker with a goal reads the
pace as any number tracker does (05, 04's `GoalPace`), and the library
head, row and tile below apply only without a goal.

Owner 14 holds every file this spec names: the TrackerKit model, the two
services, the small store and the two sheet states (sections 1 to 5), and
the app target's library screens (sections 6 to 11).

- The model, read in full: `src/utils/library.js` (949 lines; imports only
  `getByPath` and `recordLocalDate` from `./connection.js`).
- The services, read in full: `src/services/catalogService.js` (105
  lines; imports `catalogBook`, `catalogFilm`) and
  `src/services/libraryService.js` (112 lines; imports `APP_NAME`).
- The store, read in full: `src/state/libraryStore.js` (125 lines).
- The hooks, read in full: `src/hooks/useLibrarySheet.js` (96 lines) and
  `src/hooks/useCatalogSearch.js` (47 lines).
- The screens, read in full for their rules (drawn in sections 6 to 11):
  `src/screens/library/LibrarySheet.jsx` (114), `BookSheet.jsx` (291),
  `FilmSheet.jsx` (307), `LibraryParts.jsx` (218), `LibrarySection.jsx`
  (58), `LibraryDraftFields.jsx` (29), `Cover.jsx` (26),
  `Library.module.css` (190).
- Read for context, ported by other specs: `src/ui/StarRating.jsx`
  (10, `StarRating`; its `starText` is 10's `A11yText.starText`);
  `src/utils/connection.js` (05,
  `Connections`: `getByPath`, `recordLocalDate`, the two known sources);
  `trackerForm.js` (05: the Books and Films kinds, `pickLibrary`,
  `createBlocker`, `previewModel`), `trackerPage.js` (05: `heroModel`,
  `mainAction`'s `library`), `boardTiles.js`, `homeModel.js`, `oneTap.js`,
  `trackerGlyph.js` (05: the `film` glyph); `src/state/trackerStore.js`
  (02: `syncLibraryCount`, `networkAccount`, `syncConnectedTracker`'s given
  records); `src/hooks/useWriteAccess.js`,
  `oauth-client-backend.js#grantAllowsWrite`, `backend/lib/scopes.js`'
  `INTEGRATIONS` (03); `app/overlays.js#openLibrarySheet` (11);
  `docs/design/spec.md` §6 "Books and films" and §10.34,
  `docs/design/architecture.md` rule 16, `docs/design/decisions.md` D-31,
  `docs/design/plan.md` P10.1 to P10.3, `docs/design/data-map.md` §2.24,
  `docs/books-and-films.md` (the study).
- Bench: `scripts/check-library.mjs` (119 checks; it pins
  `TZ=America/Los_Angeles` and fails 2 of 119 under Europe/London: 5.0).

Target: `ios/Packages/TrackerKit` for sections 1 to 5 (Foundation only,
built and tested on Linux), except 3.10's `LibrarySheetViewModel` and the
screens, which are the app target's (`ios/Tracker/`).

This spec builds on 00 (§3.3 `RepoRecord`, `TrackerRef`; §3.10
`JSCalendar`, `LocalDay`, `ISOTime`, `jsRound`, `jsNumberString`,
`jsTruthy`, `jsNumber`, `jsString`, `JSText`, `jsLocaleCompare`,
`FormURLEncoding`, `URIComponent`; C-25, C-31, C-128, C-132, C-186), 01
(`JSONValue`, `JSONObject`, `Array.stableSorted(by:)`, `AppInfo.name`,
`TID`, `BlobRef`, `EntryImage`), 02 (`TrackerStore.syncLibraryCount`,
`did`, `backfillWithFeedback`, `StoreSignOut`'s two resets, `ToastCenter`,
`ConnectivityProvider`, `StoreClock`, the small-store pattern), 03
(`RepoAgent`, `XRPCAgent`, `XRPCError`, `HTTPTransport`, `QueryItems`,
`QueryValue`, `HTTPStatusError`, `AppConfig.bookhiveURL` and `wikidataSparqlURL`,
`AuthSession.requestAccess`, `hasWriteAccess`, `RequestAccessOutcome`,
`AccessWords`), 04 (`TrackerLabels.colorIdOf`), 05
(`Connections.getByPath`, `Connections.recordLocalDate`, `GlyphName`,
`ImageService`, `DayChoice`), 10 (`StarRating`, and the primitives
sections 6 to 10 draw with: `SheetScaffold`, `ConceptSearchField`,
`ListRow`, `SectionBlock`, `EmptyState`, `LoadingRegion`, `DayPicker`,
`ChipRadioGroup`, the fields, the scroll edges), 11 (the overlay host,
`openLibrarySheet`), 12 (where the page, settings and New tracker place
the views; §1.4's minute clock), 13 (`ConfirmSheet`, C-39) and 23 (§6.14,
`AsyncImage`). Other specs cite this one as "14 `Library.libraryOf`", "14
`LibraryService.run`", "14 `LibraryStore`" and so on.

Every expected value in section 5 was produced by running the JS with
Node 22 (`/opt/node22/bin/node`) under `TZ=America/Los_Angeles`, the
bench's zone, default locale `en-US`, with the bench's NOW, `new
Date(2026, 11, 17, 18, 30)` (Thursday 17 December 2026, 18:30 local,
`2026-12-18T02:30:00.000Z`). Nothing in `library.js` reads the clock: every
function that needs the day takes `now` (on the web a default
`new Date()`, which the port drops: C-31). The words and readings in
sections 6 to 11 were computed the same way, from the same fixtures
(scratch `14b/screens.mjs`), and read the same under `Europe/London`.

---

## 0. The facts a builder must not get wrong

1. **Books and Films are connected number trackers, fixed at create.**
   Books counts `buzz.bookhive.book` records whose `status` is
   `buzz.bookhive.defs#finished`, one on the local day its `finishedAt`
   names; Films counts `social.popfeed.feed.log` records whose
   `creativeWorkType` is `movie`, one on the day its `experiencedOn`
   names. Goals, streaks, metrics, challenges and XP are any connected
   tracker's. A tracker is a library **only by its connection**
   (`Library.libraryOf`): a number tracker, a count, the library's collection and
   the library's condition among its conditions. There is no flag.
2. **The partner's record is the truth.** The page draws the shelf or the
   diary from Bookhive's or Popfeed's records, read each time the page or a
   sheet opens; the count follows from that read (02's
   `syncLibraryCount`). An edit made in Bookhive or Popfeed comes back on
   the next read.
3. **Writes go over the network, never the outbox** (architecture rule
   16). A record is built only in `Library` (`bookRecord`, `planFilmSave`,
   `planFilmDelete`, `planUnwatchlist`, `listRecord`), from the record as
   read, changing only what the sheet edits and keeping every field this
   app doesn't know (a cover, a tag, a field the app adds next year). It is
   written only through `LibraryService.run`, in order, each put and
   delete naming the version it replaces (`swapRecord`); a failure part way
   deletes the records this run created, newest first. Nothing about these
   records enters the outbox, the snapshot, `UserDefaults` or a file.
4. **Find before create.** A new book is written only after the shelf is
   read whole, and a catalogue book already on the shelf (by `hiveId`) is
   saved onto that record, never a second one. A new film is saved only
   after the diary and lists are read whole: one Watched Movies and one
   Movie Watchlist list, one list item per film per list.
5. **Never an invented id.** A book's `hiveId` comes from Bookhive's own
   search (`catalogBook` refuses a hit without one); a film's `tmdbId` and
   `imdbId` from Wikidata (`catalogFilm` refuses a hit without a TMDB id).
6. **Never in a space.** The records are public in their app whatever the
   tracker's Who can see it says. New tracker never offers `A private
   space` for Books or Films (its `spaces` is nil for a library, and a
   space chosen before reads as the account default, 12 §11.5); 05's
   `createBlocker` refuses one in a private space all the same ('Books
   and films can’t go in a private space'), a backstop; and the store
   counts no tracker in a space. Each sheet says where a book or film is
   saved (`LibraryWords.kept`).
7. **The searches are public hosts.** Books: Bookhive's
   `buzz.bookhive.searchBooks` at `AppConfig.bookhiveURL` (default
   `https://bookhive.buzz`). Films: one SPARQL query to Wikidata at
   `AppConfig.wikidataSparqlURL` (default
   `https://query.wikidata.org/sparql`), films with a TMDB id (`P4947`),
   their IMDb id (`P345`), first release (`P577`) and directors (`P57`).
   No account, no key, never through the backend. No TMDB, so a film has
   no poster (spec §10.34). The words typed leave the device, so the App
   Privacy label and the app's privacy manifest declare them as Search
   History, not linked (the request carries no account), App
   Functionality, not tracking: the default of I-12's third item, in the
   manifest as built (25 §10.4, C-80), the owner's to confirm.
8. **Writing needs the step-up.** Books writes `buzz.bookhive.book`;
   Films writes `social.popfeed.feed.log`, `…review`, `…listItem` and
   `…list`. The sheet asks for every collection of its library in one trip
   (03's `requestAccess`); a write refused with `SCOPE_MISSING` asks again.
   Since #184 (web D-33) every sign-in asks for these five, so only a session
   from before it meets the step-up.
9. **Stars are 1 to 10 in the record**, drawn as five stars in halves:
   `starWords(9)` is '4½ stars', `starWords(1)` '½ star'.
10. **Bare dates are the day they name, anywhere.** Popfeed stores
    `experiencedOn` as `YYYY-MM-DD`; 05's `recordLocalDate` reads a bare
    day as that local day (west of Greenwich too) and an instant as its
    local day. Bookhive stores instants: a day chosen in the sheet is
    written as noon that day, local, or now for today (`instantFor`).
11. **The store's reads keep to themselves** (5.4): a forced read never
    joins a read already running, and a read that lands after a reset
    writes nothing and counts nothing.
12. **`reviewFor` asks for the log's own `reviewUri` first**, and only then
    for a review that names the log, in list order.

---

## 1. Inventory

Callers are the importers at `7ad3c23` (`git grep`), with the spec that
ports each.

### 1.1 `src/utils/library.js` (949 lines; imports only `./connection.js#getByPath`, `#recordLocalDate`)

| Export | Kind | What | Callers (spec) |
|---|---|---|---|
| `BOOKHIVE_BOOK` | const `'buzz.bookhive.book'` | Bookhive's one collection | `BookSheet`, `LibraryParts` (14) |
| `POPFEED` | frozen `{ log, review, listItem, list }` | `social.popfeed.feed.log`, `….review`, `….listItem`, `….list` | `FilmSheet`, `LibraryParts` (14) |
| `LIBRARIES` | frozen `{ books, films }` | each library's app, words, glyph, collections, connection (2.1) | `libraryStore`, `useLibrarySheet`, `LibraryParts` (14) |
| `LIBRARY_IDS` | `['books', 'films']` | the order | `trackerForm.js` (05), `useCreateTracker`, `NewTracker`, `Steps`, `InputFields` (12) |
| `LIBRARY_WORDS` | frozen `{ books, films }` | each library's nine strings (2.1) | the sheets, `LibraryDraftFields`, `LibrarySection` (14), `trackerPage.js` (05) |
| `libraryById(id)` | fn | own key only, else null | `trackerForm.js`, `trackerGlyph.js` (05), `LibrarySection` (14), `DetailsFields` (12), here |
| `libraryConnection(id)` | fn | a fresh writable copy of the connection, no `connectedAt` | `trackerForm.js#pickLibrary` (05), the bench |
| `libraryOfConnection(conn)` | fn | `'books'`, `'films'` or null | here |
| `libraryOf(t)` | fn | a tracker's or a draft's library | `trackerPage.js`, `boardTiles.js`, `homeModel.js`, `oneTap.js`, `trackerGlyph.js`, `trackerForm.js` (05), `libraryStore`, `useLibrarySheet`, `LibrarySheet`, `LibraryParts`, `LibrarySection`, `LibraryDraftFields` (14), `TrackerBody`, `TrackerSettings`, `InputFields` (12) |
| `cleanStars(n)` | fn | a whole 1 to 10, or null | here |
| `starWords(n)` | fn | '4½ stars', '' for none | the sheets |
| `dayOf(d)` | fn | local `YYYY-MM-DD` | the sheets |
| `storedDay(raw)` | fn | the local day a stored date names, or '' | here |
| `isDay(s)` | fn | a real `YYYY-MM-DD` | here |
| `instantFor(day, prev, now)` | fn | the instant to store for a day | here |
| `dayWords(day, now)` | fn | '3 Dec', '3 Dec 2024' | here |
| `monthWords(month, now)` | fn | 'December', 'December 2024' | here |
| `graphemeCount(s)` | fn | graphemes (`Intl.Segmenter`) | here |
| `BOOK_REVIEW_MAX`, `FILM_REVIEW_MAX` | consts `15000` | a review's most graphemes | here, the sheets (`maxLength`) |
| `authorsList(authors)` | fn | Bookhive's tab-separated authors as a list | here, `BookSheet` |
| `namesText(list)` | fn | 'A', 'A and B', 'A, B and C' | here, `BookSheet` |
| `BOOK_STATUSES` | frozen list | the four shelves `{ id, label, heading }` | `BookSheet`, here |
| `bookStatusOf(value)` | fn | a record's shelf id or null | here |
| `bookStatusToken(id)` | fn | `'buzz.bookhive.defs#<id>'` or undefined | here |
| `catalogBook(hit)` | fn | a Bookhive search hit, or null | `catalogService.js` |
| `catalogBookLine(book)` | fn | 'Susanna Clarke · 2020 · 245 pages' | `BookSheet` |
| `findBook(records, hiveId)` | fn | the record held for a catalogue book | `BookSheet` |
| `bookForm(record, { pages })` | fn | the book sheet's draft | `BookSheet` |
| `setBookStatus(form, status, today)` | fn | choose a shelf | `BookSheet` |
| `bookProblem(form, { today })` | fn | what stops Save, or '' | `BookSheet` |
| `bookRecord(prev, form, { book, now, cover })` | fn | THE book record a save writes | `BookSheet` |
| `readingLine(value, now)` | fn | 'Page 120 of 245', 'Started 3 Dec' | here |
| `readingProgress(value)` | fn | `{ value, max }` for a bar, or null | here |
| `bookRow(record, now)` | fn | one shelf row | here |
| `bookShelf(records, now)` | fn | the shelf by status | `LibraryParts` |
| `catalogFilm(hit)` | fn | a Wikidata film, or null | `catalogService.js` |
| `catalogFilmLine(film)` | fn | '2016 · Denis Villeneuve' | `FilmSheet` |
| `filmIdentifiers(film)` | fn | `{ tmdbId, imdbId }`, each when known | here |
| `sameWork(a, b)` | fn | the same film | `FilmSheet` |
| `filmFromRecord(value)` | fn | a film as a log, review or item names it | `FilmSheet`, here |
| `FILM_LISTS` | frozen `{ watched, watchlist }` | Popfeed's two system lists | here |
| `systemList(lists, listType)` | fn | the oldest list of a type | here |
| `filmWatchlist(items, lists)` | fn | the watchlist rows | `LibraryParts` |
| `watchlistItemFor`, `watchedItemFor` | fns | a film's item in a list | `FilmSheet`, here |
| `reviewFor(log, reviews)` | fn | a log's review | `FilmSheet`, here |
| `filmDiary(logs, reviews, now)` | fn | the diary by month | `LibraryParts` |
| `filmForm({ log, review, onWatchlist, today })` | fn | the film sheet's draft | `FilmSheet` |
| `filmProblem(form, { today })` | fn | what stops Save, or '' | `FilmSheet` |
| `listRecord(kind, now)` | fn | a system list to make | here |
| `planFilmSave(state, form, film, { log, now, tid })` | fn | every write a film save makes, in order | `FilmSheet` |
| `planFilmDelete(state, log)` | fn | every write deleting a diary entry makes | `FilmSheet` |
| `planUnwatchlist(state, film)` | fn | taking a film off the watchlist | `FilmSheet` |
| `libraryHero(tracker, entries, now)` | fn | the head with no goal | `trackerPage.js#heroModel` (05) |
| `libraryRowWords(tracker, entries, now)` | fn | '5 books this year' | `boardTiles.js#rowReading`, `homeModel.js` (05) |
| `libraryTile(tracker, entries, now)` | fn | the board tile with no goal | `boardTiles.js#tileModel` (05) |
| `libraryApp(tracker)` | fn | 'Bookhive', 'Popfeed', '' | `TrackerBody`'s About (12) |

Module-private: `BOOK_STATUS_PREFIX` (`'buzz.bookhive.defs#'`),
`FINISHED_TOKEN`, `two`, `BARE_DAY` (`/^\d{4}-\d{2}-\d{2}$/`), `MONTHS`,
`MONTHS_SHORT`, `segmenter`, `graphemes`, `own` (own key), `rkeyOf` (the
last `/` segment), `atUri`, `BOOK_STATUS_IDS`, `wholeOrNull`, `isMovie`
(`value.creativeWorkType === 'movie'`), `posterUrlOf` (an `https://`
`posterUrl`), `itemIn`, `workFields`, `WORK_KEYS`, `workFrom`,
`withWork`, `libraryCounts`.

### 1.2 `src/services/catalogService.js` (105 lines; imports `library.js#catalogBook`, `#catalogFilm`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `BOOKHIVE_URL` | const | `VITE_BOOKHIVE_URL` or `'https://bookhive.buzz'`, trailing `/`s stripped | here, `BookSheet` (Open in Bookhive) |
| `WIKIDATA_SPARQL_URL` | const | `VITE_WIKIDATA_SPARQL_URL` or `'https://query.wikidata.org/sparql'`, as given | here |
| `MIN_QUERY` | const `2` | the shortest search sent | `useCatalogSearch` |
| `searchBooks(q, { signal, limit = 12 })` | async fn | Bookhive's catalogue | `useCatalogSearch` |
| `filmQuery(q, limit = 12)` | fn | the SPARQL text | here, the bench |
| `filmsFromSparql(data)` | fn | a SPARQL answer's films | here, the bench |
| `searchFilms(q, { signal, limit = 12 })` | async fn | Wikidata's films | `useCatalogSearch` |

Module-private: `env`, `getJson` (throws `Search failed (<status>)` with
`.status` on a non-2xx answer), `literal` (a SPARQL string literal).

### 1.3 `src/services/libraryService.js` (112 lines; imports `constants/app.js#APP_NAME`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `MAX_PAGES` | const `40` | the most pages read for one collection | here, `LibraryParts` (the capped note) |
| `listAll(agent, did, collection, { maxPages })` | async fn | every record, `{ records: [{ uri, cid, value }], capped }` | here |
| `listCollections(agent, did, collections)` | async fn | several at once, `{ [collection]: { records, capped } }` | `libraryStore` |
| `runOps(agent, did, ops)` | async fn | a plan's ops in order; undo this run's creates on a failure | `libraryStore#saveLibrary`, the bench |
| `uploadCover(agent, url, { signal })` | async fn | a catalogue cover as a blob, or null | `BookSheet` |
| `writeWords(error, app)` | fn | a failed write in words | `useLibrarySheet` |

Module-private: `PAGE` (`100`).

### 1.4 `src/state/libraryStore.js` (125 lines; imports `library.js`, `libraryService.js`, `trackerStore.js#getTrackerState`, `#networkAccount`, `#syncLibraryCount`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `loadLibrary(id, { force })` | fn | read a library's collections, then count | `useLibrary`, the sheets' Try again, `LibraryParts`' Try again |
| `saveLibrary(id, ops)` | async fn | `runOps`, what it wrote shown and counted, then a forced read | `useLibrarySheet` |
| `useLibrary(id, { load = true })` | hook | the entry for the account signed in; reads it when asked | `useLibrarySheet`, `LibraryParts` |
| `resetLibraries()` | fn | forget every read | `useAuth#signOutEverywhere` (03, 02) |

Module-private: `listeners`, `state` (`{ [did::id]: entry }`), `inflight`
(a `Map` of key to promise), `emit`, `subscribe`, `setEntry`, `EMPTY`
(frozen `{ status: 'idle', records: null, capped: false, error: null,
loadedAt: null }`), `isOnline` (`navigator.onLine !== false`), `keyFor`
(`` `${did}::${id}` ``), `entryFor`, `countAll`. `useLibrary` returns the
entry, with `loadedAt` and, once read, `refreshing`.

### 1.5 `src/hooks/useLibrarySheet.js` (96 lines)

| Export | What | Callers |
|---|---|---|
| `useLibrarySheet(trackerUri, { uri, onClose, dirty })` (and default) | `{ tracker, id, lib, entry, online, access, needsAccess, saving, error, setError, run }` | `BookSheet`, `FilmSheet` |

Module-private: `claimed`, `useSheetBusy` (the overlay busy claim, not
ported: C-186). It reads `useTrackers`, `useSync().online`,
`useLibrary(id)`, `useWriteAccess(lib.collections, { returnPath })`,
`saveLibrary`, `writeWords`, `pushToast`.

### 1.6 `src/hooks/useCatalogSearch.js` (47 lines)

| Export | What | Callers |
|---|---|---|
| `useCatalogSearch(kind, query)` (and default) | `{ status: 'idle' \| 'searching' \| 'done' \| 'error' \| 'offline', results, query }` | `BookSheet`, `FilmSheet` |

Module-private: `PAUSE_MS` (`350`), `IDLE` (`{ status: 'idle', results:
[], query: '' }`).

### 1.7 `src/screens/library/*`

| File | Default export and named exports | What | Spec |
|---|---|---|---|
| `LibrarySheet.jsx` | `LibrarySheet`; `GoneSheet`, `CatalogSearch`, `AccessLine`, `AccessButton` | the router (a book, a film, or gone), the search, the grant line and button | 2.11, 3.10; drawn in §9 |
| `BookSheet.jsx` | `BookSheet` (private `onShelfWords`) | Add a book, a book's form | 2.11, 3.10; §7 |
| `FilmSheet.jsx` | `FilmSheet` (private `dayChoice`, `yesterdayOf`) | Log a film, a film's form | 2.11, 3.10; §8 |
| `LibraryParts.jsx` | `LibraryParts` | the shelf, or the diary and watchlist, on the page | §6 |
| `LibrarySection.jsx` | `LibrarySection` | settings' Kept in and Counts, in From another app's place | §6 |
| `LibraryDraftFields.jsx` | `LibraryDraftFields` | New tracker's "Count the books you’ve already finished" and the privacy sentence | §9 |
| `Cover.jsx` | `Cover`; `didOfUri` | a book's cover from the record's blob or the catalogue URL, else the glyph; decorative | §6 |
| `Library.module.css` | | the sheets' and parts' layout | §6 to §9 |

### 1.8 Context: the callers in other specs

| Web file | What it takes from P10 | Spec |
|---|---|---|
| `utils/trackerForm.js` | the Books and Films kinds (after A game), `pickLibrary`, `logsItself`, `createBlocker`'s 'Books and films can’t go in a private space', `previewModel` | 05 §2.3 |
| `utils/trackerPage.js` | `heroModel` → `libraryHero` with no goal; `mainAction`'s `library` ('Add a book', 'Log a film') | 05 §2.5 |
| `utils/boardTiles.js` | `rowReading` and `tileModel` → `libraryRowWords`, `libraryTile` | 05 §2.13 |
| `utils/homeModel.js` | `rowReading`, `trackerSubtitle` → `libraryRowWords` | 05 §2.10 |
| `utils/oneTap.js` | the `library` action: 'Add' or 'Log', aria 'Add a book to {name}', 'Log a film in {name}' | 05 §2.17 |
| `utils/trackerGlyph.js` | Films' glyph `film` (Books uses `book`); since web D-37 the mark drawn is the emoji, and Books and Films start with theirs (📚, 🎬: `pickLibrary`'s `seededIcon(d, GLYPH_EMOJI[lib.glyph])`), which one the person picked replaces | 05 §1.7, §2.7, 2.7.5 |
| `utils/connection.js` | the two known sources; `recordLocalDate` reads a bare day as that local day | 05 §2.21 |
| `state/trackerStore.js` | `syncLibraryCount`, `networkAccount`, `syncConnectedTracker`'s given `records` and `capped` | 02 §1.6, §2.11, §3.4 |
| `hooks/useWriteAccess.js` | a list of collections, `allowedFor` | 03 §2.2, §3.4 |
| `oauth-client-backend.js` | `grantAllowsWrite` | 03 |
| `backend/lib/scopes.js` | `INTEGRATIONS` `bookhive` and `popfeed` | 03 |
| `app/overlays.js` | `openLibrarySheet(trackerUri, { uri, film })`, the overlay `library` | 11 |
| `app/useAuth.js` | `resetLibraries()` after `resetSpaces({ forgetCache: true })` | 02 §3.10, 03 |
| `screens/tracker/TrackerBody.jsx`, `Tracker.jsx`, `TrackerFoot.jsx`, settings `Sections.jsx`, `TrackerListRow.jsx` | draw `LibraryParts` in the history's place, `LibrarySection` in From another app's place, the foot's and a row's Add or Log | 12 |
| `ui/StarRating.jsx` | the half-star control; `starText` | 10 |

---

## 2. Semantics the port must preserve

Every rule below is the JS at `7ad3c23`. "Local" means the `JSCalendar`
passed in (C-31); every user-visible string is quoted byte for byte
(U+2019 in `’`, U+00BD in `½`, U+00B7 in `·`, U+2026 in `…`).

### 2.1 Libraries and their words (`LIBRARIES`, `LIBRARY_WORDS`)

The collections: `BOOKHIVE_BOOK = 'buzz.bookhive.book'`; `POPFEED` is
`{ log: 'social.popfeed.feed.log', review: 'social.popfeed.feed.review',
listItem: 'social.popfeed.feed.listItem', list: 'social.popfeed.feed.list' }`.
They are another app's NSIDs: not in 01's `TrackerCollection`, never in
the outbox, never in `APP_COLLECTIONS` (03's `INTEGRATIONS` step-up holds
their grant).

| Field | `books` | `films` |
|---|---|---|
| `id` | `'books'` | `'films'` |
| `app` | `'Bookhive'` | `'Popfeed'` |
| `appUrl` | `'https://bookhive.buzz'` | `'https://popfeed.social'` |
| `name` | `'Books'` | `'Films'` |
| `one`, `many` | `'book'`, `'books'` | `'film'`, `'films'` |
| `glyph` | `'book'` | `'film'` |
| `collection` (the counted one) | `buzz.bookhive.book` | `social.popfeed.feed.log` |
| `collections` (read and granted, in this order) | `[buzz.bookhive.book]` | `[social.popfeed.feed.log, social.popfeed.feed.review, social.popfeed.feed.listItem, social.popfeed.feed.list]` |
| `connection` | `{ collection: 'buzz.bookhive.book', metric: 'count', dateField: 'finishedAt', filters: [{ path: 'status', op: 'eq', equals: 'buzz.bookhive.defs#finished' }] }` | `{ collection: 'social.popfeed.feed.log', metric: 'count', dateField: 'experiencedOn', filters: [{ path: 'creativeWorkType', op: 'eq', equals: 'movie' }] }` |

`LIBRARY_IDS = ['books', 'films']` (the order `libraryOfConnection`
tries).

`LIBRARY_WORDS` (verbatim):

| Key | `books` | `films` |
|---|---|---|
| `importLabel` | `Count the books you’ve already finished` | `Count the films already in your diary` |
| `importNote` | `From your Bookhive shelf, each on the day you finished it.` | `From your Popfeed diary, each on the day you watched it.` |
| `kept` | `Books you add are saved to your Bookhive shelf, where anyone can see them.` | `Films you log are saved to your Popfeed diary, where anyone can see them.` |
| `add` | `Add a book` | `Log a film` |
| `find` | `Find a book` | `Find a film` |
| `findHint` | `Title, author or ISBN` | `A film’s title` |
| `empty` (the page's empty title, §6) | `Nothing on your shelf yet` | `Nothing in your diary yet` |
| `item` (an edit's title with no record) | `A book` | `A film` |
| `none` | `No books match.` | `No films match.` |
| `access` | `Saving to Bookhive needs your account’s say-so once.` | `Saving to Popfeed needs your account’s say-so once.` |

- `libraryById(id)`: the library only when `id` is an OWN key of
  `LIBRARIES` (`'toString'`, `'__proto__'`, `undefined` → null).
- `libraryConnection(id)`: a fresh, writable copy `{ collection, metric,
  dateField, filters }` (each filter copied), no `connectedAt` (05's draft
  builder stamps it); an unknown id → null. Changing the copy never
  changes the library's own (bench L54).
- `libraryOfConnection(conn)`, in order: `conn?.collection` falsy → null;
  `(conn.metric || 'count') !== 'count'` → null (a falsy metric is a
  count; any other value, `'sum'` or the number `1`, is not); then for
  `books`, then `films`: the collection must equal the library's exactly
  (`===`); `filters` is `conn.filters` when an array, else `[]`; the
  library's one condition must be matched by SOME filter `f` with `f`
  truthy, `f.path === w.path`, `(f.op || 'eq') === w.op` (a missing or
  empty `op` is `eq`) and `String(f.equals ?? '') === w.equals` (absent or
  null is `''`). The first library matched wins; none → null. Other
  filters beside it do not matter (Bookhive counted only for books you
  own is still Books).
- `libraryOf(t)`: `t` falsy → null; `substrate = t.substrate ??
  t.value?.substrate`; a truthy substrate other than `'number'` → null
  (an absent or empty one passes); then `libraryOfConnection(t.value?.
  connection ?? t.connection)` (a record's connection, else a New tracker
  draft's top-level one). There is no flag: a hand-built connection that
  happens to match is Books or Films everywhere (open question, §11).
- `libraryApp(t)`: the library's `app`, or `''`.

Swift reads raw JSON here, never 01's lens: a connection is matched on
what the record holds (`jsTruthy`, exact string equality, `jsString` for
`equals`), so a record the lens would clean still reads as the web reads
it.

### 2.2 Stars

Both apps store a rating as a whole number 1 to 10, drawn as five stars in
halves.

- `cleanStars(n)`: `v = Number(n)` (00 `jsNumber`: `'7'` → 7, `''` → 0,
  `true` → 1, `null` → 0, absent → NaN); not finite → null; `r =
  Math.round(v)` (00 `jsRound`: 4.5 → 5, 4.4 → 4, 0.5 → 1, 10.4 → 10);
  `1 <= r <= 10` → r, else null.
- `starWords(n)`: `v = cleanStars(n)`; null → `''`; else
  `` `${Math.floor(v / 2) || ''}${v % 2 === 1 ? '½' : ''} ${v <= 2 ? 'star' : 'stars'}` ``:
  1 `½ star`, 2 `1 star`, 3 `1½ stars`, 9 `4½ stars`, 10 `5 stars`.
  10's `A11yText.starText` (10 §13, the words 10 §9.4's `StarRating`
  reads) says the same for 1 to 10 and `No stars` for none (the
  duplicate is logged, report).

### 2.3 Dates

- `dayOf(d)`: the local `YYYY-MM-DD` of `d`.
- `storedDay(raw)`: `raw` falsy → `''`; else 05's
  `recordLocalDate({ d: raw }, 'd') || ''`: a bare `YYYY-MM-DD` (trimmed)
  is that day when it exists (`'2026-02-30'` → `''`), anything else is
  `new Date(raw)`'s local day (`'2026-12-04T03:00:00Z'` → `'2026-12-03'`
  in Los Angeles), invalid → `''`.
- `isDay(s)`: `String(s || '')` matches `/^\d{4}-\d{2}-\d{2}$/` AND
  `new Date(y, m - 1, d)` gives back the same year, month and day. JS maps
  a year 0 to 99 to 1900 + y, so `'0050-01-01'` and `'0000-01-01'` are
  false and `'0100-01-01'` true. Swift: 00 `LocalDay.isValid` plus that
  year rule (`y >= 100`), or `cal.make` and `cal.parts` round trip, which
  has the same 1900 rule.
- `instantFor(day, prev, now)`, the instant Bookhive stores for a day, in
  order: `!isDay(day)` → undefined; `prev` truthy and `storedDay(prev) ===
  day` → `prev` as stored (never rewritten for nothing; a bare
  `'2026-12-03'` stays bare); `day === dayOf(now)` → `now.toISOString()`;
  else noon local that day, `new Date(y, m - 1, d, 12, 0, 0).toISOString()`.
- `dayWords(day, now)`: `!isDay(day)` → `''`; else `` `${d} ${MONTHS_SHORT[m - 1]}` ``
  (`Jan` … `Dec`, the day without a leading zero), plus `` ` ${y}` `` when
  `y` is not now's local year: `3 Dec`, `1 Jun 2025`.
- `monthWords(month, now)`: `[y, m] = String(month || '').split('-').map(Number)`;
  `!y || !m` → `''`; else `MONTHS[m - 1]` (`January` … `December`), plus
  the year when not now's: `December`, `December 2025`. The diary only
  passes the first seven characters of a valid day; the port answers `''`
  for a month outside 1 to 12 (the web would print `undefined`, never
  reached).

`MONTHS` and `MONTHS_SHORT` are English, as every date word in the app is
(05's `dayWords`); they never follow the device's language.

### 2.4 Text and review caps

- `graphemeCount(s)`: grapheme clusters of `String(s ?? '')`
  (`Intl.Segmenter`, grapheme). Swift: `String.count`. A flag pair, a
  family emoji, a skin tone, `a` + U+0301 and `\r\n` are one each.
- `BOOK_REVIEW_MAX = 15000` (Bookhive's `review` maxGraphemes) and
  `FILM_REVIEW_MAX = 15000` (Popfeed's `text` is 100000 bytes; this keeps
  it under). The sheets' text areas cap at the same number (`maxLength`,
  UTF-16 units on the web and here, §9.6). The problem says
  `` `A review holds ${formatNum(15000)} characters at most.` `` = `A review
  holds 15,000 characters at most.` (`15.000` in German; 00 C-274).
- `authorsList(a)`: `String(a || '')` split on `\t`, each trimmed, empty
  ones dropped.
- `namesText(list)`: falsy items dropped; none → `''`; one → it; else
  `A, B and C` (`, ` between all but the last two, ` and ` before the
  last).
- Cuts: a new book's `title` is `String(book.title || '').slice(0, 512)`
  and `authors` `.slice(0, 2048)`; a film's `title` and `mainCredit`
  `.slice(0, 1000)`. UTF-16 units: `JSText.utf16Prefix`.

### 2.5 Books (Bookhive)

**Shelves.** `BOOK_STATUSES`, in the sheet's order:

| `id` | `label` | `heading` |
|---|---|---|
| `reading` | `Reading` | `Reading now` |
| `wantToRead` | `Want to read` | `Want to read` |
| `finished` | `Finished` | `Finished` |
| `abandoned` | `Didn’t finish` | `Didn’t finish` |

- `bookStatusOf(value)`: `raw = String(value?.status || '')`; the id is
  the part after the LAST `#` when there is one, else `raw` (so a bare
  `'reading'` reads Reading); a known id → it, else null (`owned` and any
  other Bookhive shelf → null).
- `bookStatusToken(id)`: a known id → `'buzz.bookhive.defs#' + id`, else
  undefined.

**The catalogue's book** (`catalogBook(hit)`, from Bookhive's
`searchBooks`):

1. `hit` not an object (null, a string, a number) → null. An array is an
   object here: it has no `id`, `title` or `authors`, so it is null below.
2. `hiveId = String(hit.id || hit.identifiers?.hiveId || '').trim()`;
   `title = String(hit.title || '').trim()`; an empty `hiveId`, an empty
   title, or `String(hit.authors || '').trim()` empty → null.
3. `identifiers = { hiveId }`, then `goodreadsId`, `isbn10`, `isbn13` in
   that order, each only when `hit.identifiers[k]` is a string non-empty
   once trimmed (kept trimmed); anything else in `hit.identifiers` is
   dropped.
4. `year = Number(hit.publicationYear)`, `pages = Number(hit.numPages)`:
   each kept when an integer > 0, else null (`'1999'` → 1999; `12.5`,
   `0` → null).
5. `cover`, `thumbnail`: kept when a string starting `https://` (case
   sensitive: `HTTPS://x` is null), else null.
6. The result: `{ hiveId, title, authors (trimmed), year, pages, cover,
   thumbnail, identifiers }`.

- `catalogBookLine(b)`: null → `''`; else `[namesText(authorsList(b.authors)),
  b.year, b.pages ? `${b.pages} pages` : null]`, falsy parts dropped,
  joined `' · '`: `Susanna Clarke · 2020 · 245 pages`.
- `findBook(records, hiveId)`: falsy `hiveId` → null; else the FIRST
  record whose `value.hiveId === hiveId`, else null.

**The book sheet's draft** (`bookForm(record, { pages })`): `v =
record?.value || null`, `p = v?.bookProgress || {}`:

| Field | Value |
|---|---|
| `status` | `(v && bookStatusOf(v)) \|\| (v ? '' : 'wantToRead')`: a record on a shelf this app doesn't know starts with none chosen |
| `started`, `finished` | `storedDay(v?.startedAt)`, `storedDay(v?.finishedAt)` |
| `stars` | `cleanStars(v?.stars)` |
| `review` | `v.review` when a string, else `''` |
| `owned` | `v?.owned === true` |
| `page` | `String(p.currentPage)` when an integer, else `''` |
| `pages` | `String(p.totalPages)` when an integer, else `String(pages)` when the catalogue's `pages` is truthy, else `''` |

"An integer" is `Number.isInteger`: an integral JSON number (01's `.int`,
or a `.double` with no fraction); a string `'50'` is not.

- `setBookStatus(form, status, today)`: an unknown status → the SAME
  form; else a copy with `status`, and `started = today` when choosing
  Reading with no start, `finished = today` when choosing Finished with no
  finish (each kept when already set).
- `wholeOrNull(s)` (private): `t = String(s ?? '').trim()`; `''` → null;
  `/^\d+$/` → `Number(t)`; else NaN.
- `bookProblem(form, { today })`, the first that holds:
  1. `form?.status` not a known id → `Choose a shelf for it.`
  2. `page` NaN or 0 → `The page is a whole number, 1 or more.`
  3. `pages` NaN or 0 → `The pages are a whole number, 1 or more.`
  4. both set and `page > pages` → `` `The page is past the last one, ${pages}.` ``
  5. `started` set and not `isDay` → `The day you started isn’t a date.`
  6. `finished` set and not `isDay` → `The day you finished isn’t a date.`
  7. `today` given and `started > today` (string order) → `The day you started is still to come.`
  8. `today` given, `status === 'finished'` and `finished > today` → `The day you finished is still to come.`
  9. `status === 'finished'`, both days set and `finished < started` → `It finishes before it starts.`
  10. `graphemeCount(review) > 15000` → `A review holds 15,000 characters at most.`
  11. else `''`.
  A finish in the future on a book still being read (step 8) is no
  problem: the field isn't shown for that shelf.

**The record a book save writes** (`bookRecord(prev, form, { book, now,
cover })`; architecture rule 16's only builder of a Bookhive record):

1. Base: a shallow copy of `prev` (every field kept). With no `prev`: `{
   $type: 'buzz.bookhive.book', title: <cut 512>, authors: <cut 2048>,
   hiveId: book?.hiveId, createdAt: <now's ISO string> }`, then
   `identifiers` (a shallow copy of `book.identifiers`) when that is
   truthy (always, for a `catalogBook` hit), then `cover` (the uploaded
   blob ref) when given. Neither `identifiers` nor `cover` is touched on
   an edit.
2. `$type = 'buzz.bookhive.book'`; `status = bookStatusToken(form.status)
   || <the stored status>`.
3. Reading, Finished or Didn't finish: `s = instantFor(form.started,
   prev?.startedAt, now)`; `s` → `startedAt = s`; else when `form.started`
   is empty, `startedAt` is deleted (an invalid non-empty one leaves it as
   it was; `bookProblem` stops that save anyway). Want to read leaves
   `startedAt` as it was.
4. Finished only: `finishedAt = instantFor(form.finished,
   prev?.finishedAt, now) || instantFor(dayOf(now), null, now)` (no valid
   day finishes now). Any other shelf leaves `finishedAt` as stored (a
   book read again keeps its old finish).
5. `stars = cleanStars(form.stars)`: set, or deleted when null.
   `review = String(form.review || '').trim()`: set, or deleted when
   empty. `owned`: `true` when `form.owned`; else `false` only when the
   record already has the key (own key), else absent.
6. Reading only, the progress: `page = wholeOrNull(form.page)`, `pages =
   wholeOrNull(form.pages)`; `prevP = prev.bookProgress` when it is an
   object, else null; `changed = !prevP || (page ?? null) !==
   (prevP.currentPage ?? null) || (pages ?? null) !== (prevP.totalPages ??
   null)`. Only when `page`, `pages` or `prevP` is non-null AND `changed`:
   `bookProgress = { ...prevP }` (its other keys, `currentChapter`,
   kept), `currentPage` set or deleted, `totalPages` set or deleted,
   `percent = min(100, max(0, Math.round(page / pages * 100)))` when both
   are set, else deleted, `updatedAt = now`. Unchanged progress keeps the
   stored object, `updatedAt` too.
7. `now` is written with `toISOString()` (00 `ISOTime.string`), the
   instant, in UTC with milliseconds.

Key order: JSON key order is not a contract (01's `JSONObject` is
unordered); tests compare objects.

**The shelf** (`readingLine`, `readingProgress`, `bookRow`, `bookShelf`):

- `readingLine(value, now)` with `p = value?.bookProgress || {}`, the
  first that holds: both `currentPage` and `totalPages` integers → `` `Page ${currentPage} of ${totalPages}` ``;
  `currentPage` an integer → `` `Page ${currentPage}` ``; `percent` an
  integer → `` `${percent}% read` `` (as stored: `-5% read`); `startedAt`'s
  stored day → `` `Started ${dayWords(day, now)}` ``; else `''`.
- `readingProgress(value)`: both integers and `totalPages > 0` → `{ value:
  min(currentPage, totalPages), max: totalPages }`; else `percent` an
  integer → `{ value: min(100, max(0, percent)), max: 100 }`; else null.
- `bookRow(record, now)`: `v = record?.value || {}`; `status =
  bookStatusOf(v)`; `finished = storedDay(v.finishedAt)`; `stars =
  starWords(v.stars)`. The line: Reading → `readingLine`; Finished →
  `[finished ? `Finished ${dayWords(finished, now)}` : 'Finished', stars]`
  joined `' · '` without the empty ones; Didn't finish → `['Didn’t finish',
  stars]` the same way; anything else → the star words. The row: `{ uri:
  record.uri || '', rkey: <the last '/' segment>, title:
  String(v.title || 'Untitled'), authors: namesText(authorsList(v.authors)),
  status, line, progress: <readingProgress, Reading only, else null>,
  finished, hiveId: <v.hiveId when a string, else ''>, cover: v.cover ||
  null }`.
- `bookShelf(records, now)`: rows for the records whose `value` is truthy.
  `stamp(r, ...keys)` is the first truthy `getByPath(value, key)` as a
  String, else `''`; `by(...keys)` sorts newest first by
  `stamp(b).localeCompare(stamp(a))`. The JS `Array#sort` is stable; Swift
  sorts with `stableSorted` and `jsLocaleCompare`.

| Part | Rows | Order |
|---|---|---|
| `reading` | status Reading | `by('bookProgress.updatedAt', 'startedAt', 'createdAt')` |
| `wantToRead` | Want to read | `by('createdAt')` |
| `finished` | Finished | `row.finished` newest first (`(b.finished \|\| '').localeCompare(a.finished \|\| '')`), then `by('createdAt')` |
| `finishedThisYear` | count of `finished` whose day starts with now's local year | |
| `abandoned` | Didn't finish | `by('finishedAt', 'createdAt')` |
| `other` | status null (none, or a shelf this app doesn't know) | `by('createdAt')` |
| `total` | every row | |

### 2.6 Films (Popfeed)

**The catalogue's film** (`catalogFilm(hit)`, from Wikidata):

1. `hit` not an object → null.
2. `tmdbId = String(hit.tmdbId || '').trim()` must match `/^\d+$/`
   (`'12a'` → null; the number `329865` → `'329865'`), and `title =
   String(hit.title || '').trim()` must be non-empty, else null.
3. `imdbId`: `String(hit.imdbId || '').trim()` when it matches
   `/^tt\d+$/` (lower-case `tt`), else null.
4. `year = Number(hit.year)`: an integer > 0, else null.
5. `directors`: when `hit.directors` is an array, each `String(d ||
   '').trim()`, empty ones dropped; else `[]`.
6. `releaseDate`: when `hit.releaseDate` is a string starting
   `/^\d{4}-\d{2}-\d{2}/`, its first ten characters plus
   `'T00:00:00.000Z'`; else null (`'2016-9-1'` → null).

- `catalogFilmLine(f)`: null → `''`; else `[f.year,
  namesText(f.directors)]`, falsy dropped, joined `' · '`: `2016 · Denis
  Villeneuve`.
- `filmIdentifiers(f)`: `{ tmdbId: String(f.tmdbId) }` when truthy, then
  `imdbId` as it is when truthy: never an empty one.
- `sameWork(a, b)`: `x = a?.identifiers || (a?.tmdbId ? a : {})` (a
  record's `identifiers`, else a film with a top-level `tmdbId`, else
  nothing); `y` the same for `b`. Both have a truthy `tmdbId` → equal as
  Strings (`1` and `'1'` are the same); else both have a truthy `imdbId`
  → equal as Strings; else false. A film with only an IMDb id and no
  `identifiers` is never the same as anything (its `x` is `{}`).
- `filmFromRecord(value)`: falsy → null; `ids = value.identifiers || {}`;
  `release = value.releaseDate` when a string, else `''`. Returns `{
  tmdbId: ids.tmdbId ? String(ids.tmdbId) : '', imdbId: ids.imdbId ||
  null, title: String(value.title || 'Untitled'), year: <Number of the
  first four characters when release starts with four digits, else
  null>, directors: <[mainCredit trimmed] when non-empty, else []>,
  releaseDate: release || null, poster: value.poster || null }`. The
  record's `imdbId` is kept raw (not checked against `tt\d+`); Popfeed's
  lexicon declares a string, and Swift keeps a string (`jsString` of
  whatever is there).

**Lists.** `FILM_LISTS`:

| Kind | `listType` | `name` | `description` |
|---|---|---|---|
| `watched` | `watched_movies` | `Watched Movies` | `A list of movies I have watched` |
| `watchlist` | `movie_watchlist` | `Movie Watchlist` | `A list of movies I want to watch` |

- `systemList(lists, listType)`: the lists whose `value.listType` is
  `listType`; none → null; else the first after sorting by
  `String(createdAt || '')` ascending (`localeCompare`), then by `uri`:
  the oldest.
- `itemIn(item, list, listType)` (private): when there is a `list` and the
  item has a `listUri`, `listUri === list.uri`; else `value.listType ===
  listType` (an item with no `listUri`, or no list read, goes by its type).
- `isMovie(r)` (private): `r.value.creativeWorkType === 'movie'`.
  `posterUrlOf(v)` (private): `v.posterUrl` when a string starting
  `https://`, else null.
- `filmWatchlist(items, lists)`: the watchlist is `systemList(lists,
  'movie_watchlist')`; items that are movies and `itemIn` it, sorted by
  `String(addedAt || '')` newest first (`localeCompare`, stable), each `{
  uri, rkey, title: film.title, line: catalogFilmLine(film), film:
  filmFromRecord(value), poster: value.poster || null, posterUrl }`.
- `watchlistItemFor(items, lists, film)` and `watchedItemFor(...)`: the
  first movie item in that system list (by `itemIn`) with `sameWork(item.value,
  film)`, else null.
- `reviewFor(log, reviews)`: `!log` → null; the review whose `uri` is the
  log's `reviewUri`, else the first in list order whose `logUri` is the log's
  uri, else null (fact 12).

**The diary** (`filmDiary(logs, reviews, now)`): logs that are movies AND
whose `experiencedOn` `isDay` (a log whose day is not a bare day is counted
by the connection, which reads instants too, but has no diary row); each
`{ uri, rkey, title: film.title, day: experiencedOn, dayWords:
dayWords(day, now), line: catalogFilmLine(film), stars:
cleanStars(v.rating ?? review?.value?.rating), revisit: v.isRevisit ===
true, reviewed: String(review?.value?.text || '').trim() !== '', poster:
v.poster || null, posterUrl }` with `film = filmFromRecord(v)` and `review
= reviewFor(log, reviews)`. Sorted by `day` newest first, then `uri`
descending (`localeCompare`), then grouped into months in that order: `{
month: day.slice(0, 7), label: monthWords(month, now), rows }`. Returns `{
months, total: rows.length }`.

**The film sheet's draft** (`filmForm({ log, review, onWatchlist, today
})`): `v = log?.value`, `r = review?.value`:

| Field | Value |
|---|---|
| `status` | `v ? 'watched' : onWatchlist ? 'watchlist' : 'watched'` |
| `day` | `v.experiencedOn` when it `isDay`, else `today \|\| ''` |
| `stars` | `cleanStars(v?.rating ?? r?.rating)` |
| `review` | `r.text` when a string, else `''` |
| `spoilers` | `r?.containsSpoilers === true` |
| `revisit` | `v?.isRevisit === true` |
| `unwatchlist` | `true` |

FilmSheet passes `onWatchlist` for a film opened from Want to watch, which
starts there; a film found by searching starts Watched (§2.11).

- `filmProblem(form, { today })`, the first that holds:
  1. `form?.status` neither `watched` nor `watchlist` → `Choose watched or want to watch.`
  2. `watchlist` → `''` (no day needed).
  3. `!isDay(form.day)` → `Choose the day you watched it.`
  4. `today` given and `day > today` → `That day is still to come.`
  5. `String(review || '').trim()` non-empty and `cleanStars(stars)` null → `Give it stars to keep a review: Popfeed keeps a review with its stars.`
  6. `graphemeCount(review) > 15000` → `A review holds 15,000 characters at most.`
  7. else `''`.

**The records a film save writes.** The work's fields as each Popfeed
record names it (`workFields(film)`, private): `{ creativeWorkType:
'movie', identifiers: filmIdentifiers(film), title: <String(film.title)
cut 1000> }`, then `mainCredit` (`namesText(directors)` cut 1000) and
`mainCreditRole: 'director'` when that is non-empty, then `releaseDate`
when truthy. `WORK_KEYS` = `creativeWorkType`, `identifiers`, `title`,
`mainCredit`, `mainCreditRole`, `releaseDate`, `genres`; `workFrom(value)`
copies those that are OWN keys of `value`. `withWork(prev, film, from)`:
a copy of `prev` when given (an edit keeps the work as stored), else
`workFrom(from)` when given (a review added to a log takes the log's own
work), else `workFields(film)`.

`listRecord(kind, now)`: `{ $type: 'social.popfeed.feed.list', name,
listType, description, ordered: false, tags: [], createdAt: now }`.

`planFilmSave(state, form, film, { log, now, tid })` (`state = { did,
logs, reviews, items, lists }`, each a list of `{ uri, cid, value }`;
`tid()` a fresh rkey; `iso = now.toISOString()`). An op is `{ op:
'create' | 'put' | 'delete', collection, rkey, record?, swap? }`.
`ensureList(kind)` works over a local copy of `lists`: the system list's
uri when there is one; else it draws `tid()`, pushes `create list` with
`listRecord(kind, now)`, adds it to the copy and returns
`at://<did>/social.popfeed.feed.list/<rkey>` (made at most once per plan).

- **Want to watch:** an edit (`log` given) → `[]` (a diary entry stays
  one). The film already on the watchlist (`watchlistItemFor(state.items,
  state.lists, film)`) → `[]`. Else `ensureList('watchlist')`, then
  `create listItem` (rkey `tid()`) `{ $type: listItem, ...workFields(film),
  listUri, listType: 'movie_watchlist', addedAt: iso }`.
- **Watched**, in this order (the `tid()` calls in this order too):
  1. `logRkey = log ? <the log's rkey> : tid()`; `logUri =
     at://<did>/social.popfeed.feed.log/<logRkey>`; `prevReview = log ?
     reviewFor(log, state.reviews) : null`; `stars = cleanStars(form.stars)`;
     `text = String(form.review || '').trim()`.
  2. With stars: the review's rkey is `prevReview`'s, else `tid()`;
     `record = withWork(prevReview?.value, film, log?.value)`, then `$type
     = review`, `rating = stars`, `createdAt ||= iso`, `logUri`,
     `isRevisit = form.revisit === true`, `text` set or deleted,
     `containsSpoilers = !!text && form.spoilers === true`. `put` with
     `swap: prevReview.cid` when there was one, else `create`.
  3. The log: `record = withWork(log?.value, film)`, then `$type = log`,
     `experiencedOn = form.day`, `isRevisit`, `createdAt ||= iso`,
     `rating` set (stars) or deleted, `reviewUri` set (a review written in
     step 2) or deleted, `updatedAt = iso` on an edit only. `put` with
     `swap: log.cid` on an edit, else `create`.
  4. An edit whose stars were cleared (`prevReview` and no stars): `delete
     review` with `swap: prevReview.cid` (Popfeed keeps no review without
     stars), after the log's put, so the log never names a review that is
     gone.
  5. A new log only: `watched = watchedItemFor(...)`, `queued =
     watchlistItemFor(...)` (on `state`'s lists, not the plan's copy).
     When there is no Watched item, there is a queued one, and
     `form.unwatchlist !== false`: `ensureList('watched')`, then `put` the
     queued item moved: `{ ...queued.value, listUri, listType:
     'watched_movies', completedAt: iso, sourceLogUri: logUri }` with
     `swap: queued.cid` (as Popfeed moves one; everything else kept,
     `addedAt` and `posterUrl` too). Otherwise: no Watched item →
     `ensureList('watched')` and `create listItem` `{ $type, ...workFields(film),
     listUri, listType: 'watched_movies', addedAt: iso, completedAt: iso,
     sourceLogUri: logUri }`; then, when queued and `unwatchlist !==
     false`, `delete listItem` the queued one with its swap. A film seen
     again whose Watched item exists keeps that item (its first).
- `planFilmDelete(state, log)`: `!log` → `[]`; `delete review` (via
  `reviewFor`) with its swap when there is one; `delete log` with its swap;
  then `delete listItem` for the film's Watched item, with its swap, only
  when its `sourceLogUri === log.uri` and no OTHER movie log of the same
  work (`sameWork`) is in `state.logs`.
- `planUnwatchlist(state, film)`: the watchlist item, deleted with its
  swap; none → `[]`.

### 2.7 The head, the row and the tile (with no goal)

These are what 05's `heroModel`, `rowReading`, `homeModel` and `tileModel`
call for a library tracker WITHOUT a goal (with one, they read the number
tracker's goal, and 04's pace). `libraryCounts(tracker, entries, now)`
(private): the library (`libraryById(libraryOf(tracker))`), none → null;
`year = String(now's local year)`, `month = year + '-' + <two-digit local
month>`; for each entry, `d = String(e.value.date || '')`, `n =
Number(e.value.value) || 0`; skip when `!d` or `n <= 0`; else `any =
true`, `y += n` when `d` starts with `year`, `m += n` when it starts with
`month`. `verb` is `finished` for Books and `watched` for Films. Entries
are the store's (02), backfilled ones included (the head counts every book
finished this year, whether or not it was before `connectedAt`).

- `libraryHero(tracker, entries, now)`: null for a non-library tracker;
  else `{ label: 'This year', value: String(y), unit: y === 1 ? one :
  many, progress: null, note }` with `note` = `` `Nothing ${verb} yet.` ``
  when nothing ever counted, else `` `${m} this month.` `` when `m`, else
  `` `None ${verb} this month.` ``.
- `libraryRowWords(tracker, entries, now)`: `''` for a non-library
  tracker; `y` → `` `${y} ${y === 1 ? one : many} this year` ``; else
  `any` → `` `None ${verb} this year` ``; else `` `Nothing ${verb} yet` ``.
- `libraryTile(tracker, entries, now)`: null for a non-library tracker;
  else `{ value: hero.value, unit: `${hero.unit} this year`, note:
  <hero.note without its final '.'>, summary: `${name || 'Untitled'},
  ${hero.value} ${hero.unit} this year. ${hero.note}` }` with `name =
  tracker.value.name`. The board's week (`weekOffset`) does not change it.

The figures are counts of entries' values, so `Number(e.value.value)` is
the stored value (a library count is scale 0). 05 owns the callers and
their rows (§5.6).

**The parts under the head** (`LibraryParts`, `LibrarySection`; the
model half of §6, which draws it). On your own tracker's page, in place
of a number tracker's month, week and history, when the page shows its
history, is not compact and is editable (12's `TrackerBody`), and in
the history's place in the page's desktop rail (`TrackerHistorySection`).

- While the entry is not `ready`, one section titled `Your shelf` or
  `Your diary` says, offline: the title `You’re offline` and `Your shelf
  loads once you’re back online.` (Films `Your diary loads …`;
  `libraryOfflineWords`); on `error`: the title `` `Your ${app} shelf
  didn’t load` `` (Books) or `` `Your ${app} diary didn’t load` `` (Films)
  and `` `${app} keeps it in your account, and it didn’t answer.` ``
  (Try again, busy `Loading again`, a forced read); else loading rows
  labelled `Loading your shelf` or `Loading your diary`.
- Books, read: no records → the section `Your shelf` with the empty
  state `Nothing on your shelf yet` and `Add a book you’re reading, or
  one you want to read.`; else one section per non-empty part, in this
  order and with these titles: `Reading now`, `Want to read`, `Finished`,
  `Didn’t finish`, `On your shelf` (the `other` part); each but Reading
  now carries its row count. A row: the title, the authors and the line
  (each its own line, either left out when empty), the bar for a book
  being read, its cover.
- Films, read: no diary rows and an empty watchlist → `Your diary`, `Nothing
  in your diary yet` and `Log a film you’ve watched, or one you want to
  watch.`; else `Want to watch` (when not empty, with its count; a row
  opens the sheet with its film), then a section per month (its label
  and count; the list named `` `Watched in ${label}` ``), the latest 3
  months first, then `Show the month before` (one left) or `Show earlier
  months`, each press 6 more. A diary row: its title, a line
  `[dayWords, 'Seen before' when a revisit, 'Reviewed' when reviewed]`
  joined `' · '`, then `catalogFilmLine` when not empty, its stars (read
  only) when it has some.
- A long section shows its first 6 rows, then `` `Show all ${n}` ``.
- `capped` → `` `Only your latest ${(40 * 100).toLocaleString()} show here.` ``
  = `Only your latest 4,000 show here.` (the web prints it in the reader's
  signs; iOS's `capped()` has the comma everywhere, `web-faults.md` §1, T).
- A cover: the record's blob (`cover`, `poster`) on its owner's PDS (the
  DID from the row's at:// URI), else the catalogue's or the record's
  `https` address (`thumbnail || cover`, `posterUrl`), else the library's
  glyph; decorative.
- Settings (`LibrarySection`, in From another app's place; its title the
  section's): `Kept in` with the app, `Counts` with `Books you finish` or
  `Films you watch`; until the past was brought in
  (`connection.backfilledAt` unset), the button `importLabel` (busy
  `Counting`, disabled offline) running 02's `backfillWithFeedback`, and
  offline `You’re offline. This needs a connection.` The connection is
  fixed: nothing to change or disconnect.
- New tracker (`LibraryDraftFields`): the checkbox `importLabel` with the
  note `importNote` (on at the start: 05's `pickLibrary` sets
  `connectionBackfill`), and the public privacy sentence `kept`.

### 2.8 The catalogue (`catalogService.js`, `useCatalogSearch.js`)

- `BOOKHIVE_URL`: `VITE_BOOKHIVE_URL` or `https://bookhive.buzz`, trailing
  `/`s stripped (03's `AppConfig.bookhiveURL`); `WIKIDATA_SPARQL_URL`:
  `VITE_WIKIDATA_SPARQL_URL` or `https://query.wikidata.org/sparql`, as
  given (`AppConfig.wikidataSparqlURL`). `MIN_QUERY = 2`.
- `getJson(url, { signal, headers })` (private): a `fetch` GET; not
  2xx → throws `Error(`Search failed (${status})`)` with `.status`; else
  the parsed JSON.
- `searchBooks(query, { signal, limit = 12 })`: `q =
  String(query || '').trim()`; `q.length < 2` (UTF-16 units) → `[]`, no
  request. Else GET `${BOOKHIVE_URL}/xrpc/buzz.bookhive.searchBooks?` +
  `new URLSearchParams({ q, limit: String(limit) })` (spaces as `+`,
  `&` as `%26`: 00 `FormURLEncoding.encode`), no headers. The answer's
  `books` when an array (else none), each through `catalogBook`, nulls
  dropped and later duplicates of a `hiveId` dropped, in Bookhive's order.
- `literal(s)` (private): `"` + `String(s)` with each run of `\r`, `\n`,
  `\t` replaced by one space, then `\` doubled, then `"` escaped as `\"` +
  `"`.
- `filmQuery(q, limit = 12)`: the exact text below, with `<q>` =
  `literal(q)` and `<n>` = `Math.max(1, Math.min(30, Number(limit) || 12))`
  (0 and NaN → 12, 50 → 30, -3 → 1). Line breaks are `\n`, the indent two
  spaces:

  ```
  SELECT ?item ?title ?tmdb (SAMPLE(?imdb0) AS ?imdb) (MIN(?date) AS ?released) (GROUP_CONCAT(DISTINCT ?dirName; separator="|") AS ?directors) (MIN(?ord) AS ?rank) WHERE {
    SERVICE wikibase:mwapi {
      bd:serviceParam wikibase:endpoint "www.wikidata.org"; wikibase:api "EntitySearch"; mwapi:search <q>; mwapi:language "en"; mwapi:limit "30".
      ?item wikibase:apiOutputItem mwapi:item.
      ?ord wikibase:apiOrdinal true.
    }
    ?item wdt:P4947 ?tmdb.
    OPTIONAL { ?item rdfs:label ?title. FILTER(LANG(?title) = "en") }
    OPTIONAL { ?item wdt:P345 ?imdb0 }
    OPTIONAL { ?item wdt:P577 ?date }
    OPTIONAL { ?item wdt:P57 ?dir. ?dir rdfs:label ?dirName. FILTER(LANG(?dirName) = "en") }
  }
  GROUP BY ?item ?title ?tmdb
  ORDER BY ?rank
  LIMIT <n>
  ```

  (The fence's two-space indent is this document's; the query's own lines
  start at column 0, the nested ones with 2 and 4 spaces.)
- `filmsFromSparql(data)`: for each of `data.results.bindings` (none when
  missing), `v(k)` = `String(b[k].value)` when that is not null or
  absent, else `''`; `released = v('released')`; the hit `{ tmdbId:
  v('tmdb'), imdbId: v('imdb'), title: v('title'), year: <Number of the
  first four characters when released starts with four digits, else
  null>, releaseDate: <released's first ten characters when it starts with
  a day, else null>, directors: <v('directors') split on '|' when
  non-empty, else []> }` through `catalogFilm`; nulls and later duplicates
  of a `tmdbId` dropped, in Wikidata's order (its search rank).
- `searchFilms(query, { signal, limit = 12 })`: the same `q` rule; GET
  `${WIKIDATA_SPARQL_URL}?` + `new URLSearchParams({ query: filmQuery(q,
  limit), format: 'json' })` with header `Accept:
  application/sparql-results+json`; `filmsFromSparql` of the answer.
- `useCatalogSearch(kind, query)`, the search as you type: `q =
  String(query || '').trim()`; on each change of `kind`, `q` or the
  connection: `q.length < 2` → `{ status: 'idle', results: [], query: ''
  }`; offline → `{ status: 'offline', results: [], query: q }`; else at
  once `{ status: 'searching', results: <the previous results>, query: q
  }`, and after 350 ms (`PAUSE_MS`) the search runs (Films' for `films`,
  else Books'): an answer → `{ status: 'done', results, query: q }`; a
  failure → `{ status: 'error', results: [], query: q }`. A change before
  the pause ends cancels the timer and aborts the request, and an aborted
  request writes nothing, so only the last search's answer lands. The
  sheets pass `''` once a work is chosen or an edit is open, which returns
  the search to idle.

### 2.9 Reading and writing another app's records (`libraryService.js`)

Network only, never the outbox: each put and delete names the version it
replaces (`swapRecord`), so it must be sent while that version is known.

- `listAll(agent, did, collection, { maxPages = 40 })`: up to 40 pages of
  `com.atproto.repo.listRecords({ repo: did, collection, limit: 100,
  cursor? })` (the cursor only from the second page). Each page's
  `records` (none when missing) are kept when both `uri` and `value` are
  truthy, as `{ uri, cid: cid || null, value }`. A falsy cursor or a page
  of fewer than 100 → `{ records, capped: false }`; 40 full pages → `{
  records, capped: true }` (at most 4,000 records). A failed page throws
  (nothing kept: rule 9's "a failed read is never none").
- `listCollections(agent, did, collections)`: every `listAll` at once;
  `{ [collection]: { records, capped } }`; any failure fails it.
- `runOps(agent, did, ops)`, in order:
  - `create` → `createRecord({ repo: did, collection, rkey, record })`;
    written `{ op, uri: <answer's uri> || at://did/collection/rkey, cid:
    <answer's cid> || null }`.
  - `put` → `putRecord({ repo, collection, rkey, record, swapRecord:
    swap })`, `swapRecord` only when `swap` is truthy; written as a create.
  - `delete` → `deleteRecord({ repo, collection, rkey, swapRecord? })`;
    written `{ op, uri: at://did/collection/rkey, cid: null }`.
  - Any other `op` is skipped.
  - The first failure stops the run: each `create` written in this run is
    deleted, newest first, with no `swapRecord`, each delete's own failure
    ignored; puts and deletes that landed stay (there is no old version to
    put back blind). The answer is `{ ok: false, error, done }`, `done` =
    how many puts and deletes landed before the failure. The error keeps
    its `code` (`InvalidSwap`: changed elsewhere meanwhile;
    `SCOPE_MISSING`; …).
  - No failure → `{ ok: true, written }`.
- `uploadCover(agent, url)`, best effort, never blocking a save: null
  unless `url` is truthy, the agent can upload blobs and `url` starts
  `https://`. GET `url`; not 2xx → null. The body's type must be exactly
  `image/png` or `image/jpeg` and its size at most 950,000 bytes, else
  null. Then `uploadBlob(bytes, { encoding: type })` → the answer's `blob`
  or null. Any throw → null.
- `writeWords(error, app)`, by `error.code`:

| Code | Words |
|---|---|
| `InvalidSwap` | `` `It changed in ${app} while this was open. Close it and try again.` `` |
| `SCOPE_MISSING` | `` `Let ${APP_NAME} save to ${app} first.` `` (`Let Ethogram save to Popfeed first.`) |
| `FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING` | `Sign in again first, then try once more.` |
| any other code, or none, offline (`navigator.onLine === false`) | `You’re offline. This needs a connection.` |
| any other code, or none, online | `That didn’t save. Check your connection and try again.` |

### 2.10 The library store (`libraryStore.js`)

The records of a library, read whole from your repo for a Books or Films
page or sheet. Network only, never persisted (not the snapshot, not
`UserDefaults`, not a file): a page reads them when it opens and keeps
them for the session. Keyed by account and library, `` `${did}::${id}` ``,
so a switch reads its own.

**The entry.** `{ status: 'idle', records: null, capped: false, error:
null, loadedAt: null }` until read; a read adds `refreshing` (true while
it runs). `status` is one of `idle`, `loading`, `ready`, `error`,
`offline`. `records`, once read, is `{ [collection]: [{ uri, cid, value
}] }` for every collection of the library (an empty list for one that has
none); `capped` is true when any collection stopped at 4,000 records. The
entry for the account signed in is read; signed out it is the empty entry.
**`loadLibrary(id, { force })`** at `7ad3c23`, in order:

1. No library for `id`, or signed out → resolves null, nothing read.
2. Not forced and the entry is `ready` → resolves the entry, nothing read.
3. Not forced and a read for the key already running → resolves THAT read
   (a forced one joined it too until 25 December 2026; 1 below).
4. Offline → the entry's status becomes `ready` when it holds records,
   else `offline` (its old `error` kept); nothing read.
5. The entry becomes `{ status: <ready when it holds records, else
   loading>, refreshing: true, error: null }`.
6. `listCollections` over every collection of the library.
7. Answered: `records` (each collection's, `[]` when missing), `capped`
   (any), `status: 'ready'`, `error: null`, `loadedAt: now`, `refreshing:
   false`; then every tracker of the library is counted (below), not
   awaited.
8. Failed: `status` = `ready` when the entry held records when this call
   began (a refresh that failed keeps what was read), else `error` when
   online, else `offline`; the error; `refreshing: false`. A failed read
   is never none (architecture rule 9).
9. Either way, a read removes only its own in-flight slot. One overtaken by
   a newer read, or begun before a reset or for another account, writes
   nothing, counts nothing and answers with what is held (2 below).

**The count after a read** (`countAll`): the counted collection's records
(`records[lib.collection]`: Bookhive's books, Popfeed's diary); for each
tracker the store holds that is not in a space, not archived, and whose
`libraryOf` is this library, 02's `syncLibraryCount(t, records, { capped
})`. That hands the sync the records' VALUES (02 §2.11: an item with a
truthy `value` and `uri` reads as its value): whole rows would count
nothing, since the connection's filter and date field are paths into the
value, and the sync would then take every counted day away (bench L345).

**`saveLibrary(id, ops)`**: signed out → `{ ok: false, error: <'Signed
out', code OAUTH_SESSION_MISSING> }`; no ops → `{ ok: true, written: []
}`, nothing sent or read; else `runOps`, then what landed is laid over the
records held (`library.js#withWritten`: a new one first, a changed one in its
place, a deleted one gone; nothing where none were read, since one record isn't a
library) and counted, then a forced read whatever happened (a failure part way may
have left a put), then `runOps`' answer. So a book saved stays on the shelf when
the read after it fails, and a read that began before the save can't land on top of
it.

**`useLibrary(id, { load = true })`**: the entry for the account signed
in, and a (not forced) read when the screen first asks with `load`.

**`resetLibraries()`**: every entry and the in-flight map forgotten.
Called on sign-out (02 §3.10, 03's `resetAfterSignOut`).

**Two rules the port had first** (02 §3.10 step 5), the web's too since 25
December 2026:

1. A FORCED read always starts its own, so a save's read after its writes
   never joins one that started before them; one that is not forced joins the
   one running.
2. Every read takes a token; a read writes its entry and counts only when, on
   landing, it is still the newest read for its key, no reset has happened
   since it began, and the store's account is still the one it read as.
   Otherwise it writes nothing and counts nothing. Only a read removes its
   own in-flight slot.

`reset()` also cancels the reads' tasks (best effort: an answer already
on its way is still dropped by the token rule).

### 2.11 The sheet's model (`useLibrarySheet.js`, `useWriteAccess`'s list form, the sheets' rules)

This is the part of the two sheets that is not drawing: what opens, what
the draft holds, what stops Save, what each button writes, and every word.
§7 to §9 draw it.

**Opening** (`openLibrarySheet(trackerUri, { uri, film })`, 11's overlay
`library`). The router (`LibrarySheet`): no tracker for `trackerUri`, a
tracker that is not a library, or an archived one → the gone sheet;
Books → the book sheet; Films → the film sheet (with `film`, a watchlist
row's work). The gone sheet: title `tracker ? (tracker.value.name ||
'This tracker') : 'This tracker'`, one line, and Close:

| Case | Line |
|---|---|
| no tracker | `This tracker is gone.` |
| archived | `This tracker is archived.` |
| not a library | `Only a Books or Films tracker keeps these.` |

**What every sheet shares** (`useLibrarySheet`): the tracker (from the
store), its library, the library's entry (`useLibrary`, which reads it
when the sheet opens), the connection state (02's sync store `online`),
the write access (`useWriteAccess(lib.collections)`: Bookhive's one
collection or Popfeed's four, in one trip), `saving`, `error` (words) and
`refusedScope`.

- `needsAccess = access.allowed === false || refusedScope`. `allowed` is
  03's `hasWriteAccess(collections)`: false when any collection's grant is
  refused, nil while unknown, true when all are granted. A write refused
  with `SCOPE_MISSING` sets `refusedScope`, whatever the session said.
- `run(plan, done)`: refused (answers false) when there is no library or a
  save is running. Else `saving = true`, `error = ''`; the ops are `plan`,
  or what an async `plan()` gives (a new book uploads its cover first);
  `saveLibrary(id, ops)`. Landed → the toast `done` (`success`, 2500 ms),
  the sheet closes, true. Refused → `refusedScope = true` when the code is
  `SCOPE_MISSING`, `error = writeWords(error, lib.app)`, false. A throw →
  `error = writeWords(e, lib.app || 'the app')`, false. `saving = false`
  at the end.
- The step-up (`access.ask()`, 03 §2.2): no collections → answers false,
  no request; else `asking = true`, the access error and `retryAfter`
  cleared, one `requestAccess(collections)` for the whole list in order.
  On the web `{ already }` → `asking = false`, true; a grant navigates
  away and comes back to the tracker's page (`returnPath`,
  `trackerPath(tracker.uri)`) with the sheet closed;
  a throw → `asking = false`, the error words (03 `AccessWords`) and
  `retryAfter`. **In the app** (C-132: the sheet stays open and what it
  does next is 14's): `.already` and `.granted` → `asking = false`,
  `refusedScope` cleared and `allowed` read again (the button gives way to
  Save; nothing is sent until Save is pressed again; on the web an
  `already` after a refused write leaves `refusedScope` set and the
  button showing, which the port does not keep); `.refused(words)` →
  `asking = false`, the access error = those words; `.cancelled` →
  `asking = false`, nothing else; `.failed(e)` → `asking = false`, the
  access error = `AccessWords.words(for: e)`, `retryAfter =
  e.retryAfter`.
- The access line reads `<the access error> || LIBRARY_WORDS[id].access`;
  the access button `` `Let ${APP_NAME} save to ${app}` `` (`Let [App
  name] save to Bookhive`), busy `Opening your account`, disabled offline.
- No overlay busy claim (C-186): the web marks the overlay busy while the
  sheet holds a draft or saves, so an app update waits; the app has no
  such claim.

**The search** (both sheets, while nothing is chosen): `useCatalogSearch`
(§2.8) over the typed words; its status words:

| Status | Words (a live status line) |
|---|---|
| `offline` | `You’re offline. Finding one needs a connection.` |
| `error` | `The search didn’t answer. Try again in a moment.` |
| `done`, no rows | the library's `none` (`No books match.`, `No films match.`) |
| `done` | `` `${rows.length} found.` `` (read to assistive tech only) |
| `idle`, `searching` | `''` |

While `searching` with no rows yet, a loading row labelled `Searching`. The
search sheet's title is `LIBRARY_WORDS[id].add`, its field's label `find`
and placeholder `findHint`, its one button `Cancel`.

**The book sheet** (`BookSheet`):

- Its states: searching (no `uri`, no book chosen); editing (`uri` given,
  or a hit found on the shelf: `pickedUri`); a new book (a catalogue hit
  not on the shelf: `book`).
- A hit's row: its title; the line `catalogBookLine(b)`, then ` · ` and
  the shelf words when the shelf (once read) holds it by `hiveId`; the
  cover `b.thumbnail || b.cover`. The shelf words
  (`library.js#onShelfWords`): `` `On your shelf · ${label}` `` with the label
  `bookStatusOf` reads from its status (a bare `reading` token too), else
  `On your shelf`.
- Choosing a hit: held on the shelf (`findBook`) → edit that record,
  `bookForm(held)`; else a new book, `bookForm(null, { pages: b.pages })`.
  Back (a new book only) returns to the search with the words kept.
- An edit whose record isn't in the entry: title `A book`, the buttons Try again (only when the entry is
  `error`; a forced read) and Close, and one line:

| Entry | Line |
|---|---|
| `ready` (the record is gone) | `This book isn’t on your shelf any more.` |
| `offline` | `Your shelf loads once you’re back online.` |
| `error` | `Your shelf didn’t load.` |
| else | `Loading your shelf…` |

- The form: `f` = the draft; `problem = bookProblem(f, { today })`;
  `shelfWait = <new> && entry.status !== 'ready'` (a new book needs the
  shelf read first, so it never lands twice); `blocked`:

| When | Words |
|---|---|
| offline | `You’re offline. Saving to Bookhive needs a connection.` |
| `shelfWait`, entry `error` | `Your shelf didn’t load, so this can’t be added yet.` |
| `shelfWait`, else | `Your shelf is still loading.` |
| else | `''` |

- Save (`tried = true`; nothing when `problem` or `blocked`):
  - editing → `put` `buzz.bookhive.book`, the record's rkey,
    `bookRecord(value, f, { now })`, `swap: record.cid`; toast `Saved.`
  - new, and the shelf (read meanwhile) holds the book → `put` onto that
    record the same way; toast `Saved.`
  - new → the cover uploaded first (`uploadCover` of `book.cover`, best
    effort, when signed in and the catalogue gave one), then `create`
    `buzz.bookhive.book`, rkey a fresh TID, `bookRecord(null, f, { book,
    now, cover })`; toast `` `${book.title} is on your shelf.` ``
- Remove (editing; after the confirm) → `delete` with `swap: record.cid`;
  toast `Removed from your shelf.` It is refused only while saving or
  while the grant is missing.
- The line under the form: `said = (tried && problem) || blocked ||
  error` (a problem shows only after a Save; `blocked` and a failed save
  at once).
- Words (verbatim; §7 places them): the sheet's title `value.title ||
  book.title || 'A book'`, its description the authors
  (`namesText(authorsList(...))`); `Shelf` (the four labels); `Started`
  and `Finished` (dates, at most today; `Started` noted `optional`;
  Started for Reading, Finished and Didn't finish, Finished for Finished);
  `On page` and `Pages` (Reading only, `optional`, digits only: anything
  else typed is dropped); `Your stars` (`optional`) with `Clear`, whose
  accessible name is `` `Clear your stars, ${starWords(stars)}` ``;
  `Review` (`optional`); `I own a copy`; `Open in Bookhive` (when there is
  a `hiveId`, to `` `${BOOKHIVE_URL}/books/${encodeURIComponent(hiveId)}` ``);
  the buttons `Back` (new), `Remove` (editing), the access button, or
  `Save` (editing) / `Add to your shelf` (new), busy `Saving`; the
  privacy sentence `LIBRARY_WORDS.books.kept` (public). The confirm:
  `` `Remove ${title} from your shelf?` ``, `It goes from Bookhive too,
  with its stars and review.`, `Keep it`, `Remove`.

**The film sheet** (`FilmSheet`):

- Its states: searching (no `uri`, no film); editing (`uri`, a diary
  entry); a new entry (a hit chosen, or `film` given by a watchlist row).
- A hit's row: its title; `catalogFilmLine(f)`, then ` · ` and `In your
  diary` when any movie log of the read diary is the same work
  (`sameWork`), else `On your watchlist` when the entry is `ready` and
  `watchlistItemFor` finds it; the glyph as its cover (no poster).
- Choosing a hit: the draft is `filmForm({ today })`, Watched. Opening with
  `film` (a row of Want to watch): `filmForm({ onWatchlist: true, today })`,
  Want to watch, which says it is on your watchlist and offers to take it
  off; Watched is one press away. Back returns
  to the search, only when the sheet was not opened with `film`.
- `onWatchlist` = a chosen film, the entry `ready`, and `watchlistItemFor`
  finds it.
- An edit whose log isn't in the entry: title `A film` (the book's `A
  book`), Try again (entry `error`) and Close, and one line:

| Entry | Line |
|---|---|
| `ready` (the log is gone) | `This entry isn’t in your diary any more.` |
| `offline` | `Your diary loads once you’re back online.` |
| `error` | `Your diary didn’t load.` |
| else | `Loading your diary…` |

- The form: `work` = `filmFromRecord(log.value)` when editing, else the
  film; `problem = filmProblem(f, { today })`; `watched = f.status ===
  'watched'`; `listsWait = <new> && entry.status !== 'ready'` (no list or
  item made twice); `blocked`:

| When | Words |
|---|---|
| offline | `You’re offline. Saving to Popfeed needs a connection.` |
| `listsWait`, entry `error` | `Your diary didn’t load, so this can’t be saved yet.` |
| `listsWait`, else | `Your diary is still loading.` |
| else | `''` |

- `queuedOnly = <new> && !watched && onWatchlist` (Want to watch, already
  on the watchlist: nothing to add, it can come off; the line `It’s on
  your watchlist.`).
- Save (`tried = true`; nothing when `problem`, `blocked`, `queuedOnly`,
  or no account): `planFilmSave(state, f, work, { log: <editing ? the log
  : null>, now, tid })` with `state` = `{ did, logs, reviews, items, lists
  }` from the entry. Toast: editing `Saved.`; Watched `` `${work.title} is
  in your diary.` ``; Want to watch `` `${work.title} is on your
  watchlist.` ``
- Take it off your watchlist (`queuedOnly`; nothing when `blocked` or no
  account): `planUnwatchlist(state, work)`; toast `` `${work.title} is off
  your watchlist.` ``
- Delete (editing; after the confirm; no account → nothing):
  `planFilmDelete(state, log)`; toast `Deleted from your diary.` Refused
  only while saving or while the grant is missing.
- The day: the choice is Today, Yesterday or a date (`dayChoice`: the
  draft's day equal to today → today, to the day before (local) →
  yesterday, else pick; once touched, the choice made). Today and
  Yesterday set the day; a date sets it from the date field (at most
  today).
- Words (verbatim): the title `work.title`, its description
  `catalogFilmLine(work)`; the status choice `Watched` / `Want to watch`
  (a new entry only; its hidden legend `Watched or want to watch`); `The
  day you watched it` (the day picker's legend and the date field's
  label); `Your stars` (`optional`), `Clear` (the same accessible name as
  the book's); `Review` (`optional`); `It has spoilers` (shown once the
  review has text); `I’d seen it before`; `Take it off your watchlist`
  (a checkbox, a new entry on the watchlist, on at the start); the
  buttons `Back`, `Delete` (editing), the access button, `Take it off your
  watchlist` (queuedOnly, disabled when blocked), or `Save` (editing) /
  `Log it` (Watched) / `Add to your watchlist` (Want to watch), busy
  `Saving`; the privacy sentence `LIBRARY_WORDS.films.kept`. The confirm:
  `` `Delete ${work.title} from your diary?` ``, `It goes from Popfeed
  too, with its stars and review.`, `Keep it`, `Delete`.

Both sheets read the day from a clock that moves each minute (`useMinute`)
and write with the save's own `now`.

### 2.12 The other apps' record shapes

Nothing in `lexicons/` describes these: they are Bookhive's and
Popfeed's. What this app reads and writes (every other field is kept as
read):

**`buzz.bookhive.book`** (one per book; rkey a TID this app makes for a
new one):

| Field | Read | Written |
|---|---|---|
| `$type` | | always `buzz.bookhive.book` |
| `title`, `authors` | the shelf, the sheet's head (`authors` tab separated) | new only, cut to 512 and 2048 UTF-16 units |
| `hiveId` | `findBook`, `Open in Bookhive` | new only, the catalogue's |
| `identifiers` | | new only: `hiveId`, `goodreadsId`, `isbn10`, `isbn13` |
| `cover` | the cover (a blob on your PDS) | new only, the uploaded blob ref |
| `createdAt` | the shelf's order | new only, now |
| `status` | the shelf (`buzz.bookhive.defs#<id>`) | the token of the shelf chosen |
| `startedAt`, `finishedAt` | the shelf's lines and order, the count (`finishedAt` of a finished book) | instants (§2.3's `instantFor`) |
| `stars` | 1 to 10 | set or removed |
| `review` | | set (trimmed) or removed |
| `owned` | | `true`, or `false` once the key exists |
| `bookProgress` | `currentPage`, `totalPages`, `percent`, `updatedAt` | Reading only, when changed: those four; other keys (`currentChapter`) kept |

**`social.popfeed.feed.log`** (one per watch): the work (`creativeWorkType:
'movie'`, `identifiers { tmdbId, imdbId }`, `title`, `mainCredit`,
`mainCreditRole: 'director'`, `releaseDate`; `genres` and `poster` kept;
`posterUrl` read), `experiencedOn` (a bare day), `isRevisit`, `rating`,
`reviewUri`, `createdAt`, `updatedAt` (an edit). The count reads
`experiencedOn` of a movie log.

**`social.popfeed.feed.review`** (one per log with stars): the work,
`rating`, `text`, `containsSpoilers`, `logUri`, `isRevisit`, `createdAt`;
`facets` and `tags` kept.

**`social.popfeed.feed.list`**: `name`, `listType`, `description`,
`ordered: false`, `tags: []`, `createdAt`; this app makes only the two
system lists, and only when there is none of that type.

**`social.popfeed.feed.listItem`** (one per film per list): the work,
`listUri`, `listType`, `addedAt`; in Watched Movies `completedAt` and
`sourceLogUri` too; `posterUrl` and anything else kept when moved.

---

## 3. Swift mapping

### 3.1 Files

All TrackerKit paths are under `ios/Packages/TrackerKit/Sources/TrackerKit/`,
Foundation only. The pure files sit in `Util/Trackers/` beside 05's
tracker modules; `library.js` is split into
`Library.swift`, `LibraryBooks.swift` and `LibraryFilms.swift` (one
namespace, `enum Library`, with an extension per file), since the one JS
file is 949 lines. The two services and the store sit where 03 and 02
list them. Basenames are unique in TrackerKit.

| Path | Ports | Main types |
|---|---|---|
| `Util/Trackers/Library.swift` | `library.js`: the collections, `LIBRARIES`, `LIBRARY_WORDS`, the lookups, stars, dates, text, the head, row and tile | `LibraryID`, `LibraryWords`, `LibraryInfo`, `LibraryRecord`, `LibraryOp`, `LibraryHero`, `LibraryTile`, `Library` |
| `Util/Trackers/LibraryBooks.swift` | `library.js`' books half | `BookStatus`, `CatalogBook`, `BookForm`, `ReadingProgress`, `BookRow`, `BookShelf`, `extension Library` |
| `Util/Trackers/LibraryFilms.swift` | `library.js`' films half | `FilmWork`, `WorkIDs`, `FilmListKind`, `FilmStatus`, `FilmForm`, `FilmDiaryRow`, `FilmMonth`, `FilmDiary`, `WatchlistRow`, `FilmState`, `extension Library` |
| `Util/Trackers/CatalogSearchState.swift` | `useCatalogSearch.js`' state and rules (no timer, no network) | `CatalogSearchStatus`, `CatalogSearchState` |
| `Util/Trackers/LibrarySheetState.swift` | `useLibrarySheet.js`' state and rules, the sheets' and the page parts' rules and words (§2.7's parts, §2.11) | `LibrarySheetState`, `LibrarySheetRoute`, `BookSave`, `LibraryPartsWords` (the film's day choice is 05's `DayChoice`) |
| `Services/CatalogService.swift` | `catalogService.js` | `CatalogService` |
| `Services/LibraryService.swift` | `libraryService.js` | `LibraryList`, `LibraryWritten`, `LibraryRunFailure`, `LibraryRunResult`, `LibraryWriteWords`, `LibraryService` |
| `Store/LibraryStore.swift` | `libraryStore.js` | `LibraryStatus`, `LibraryEntry`, `LibraryAccount`, `LibraryStoreEnvironment`, `LibraryStore` |

And the app target's folder `Tracker/Screens/Tracker/Library/` (owner
14; C-25, C-186). §3.10 owns the view model; §6 to §10
specify the views:

| Path (app target `Tracker/`) | Ports | Main types |
|---|---|---|
| `Screens/Tracker/Library/LibrarySheetViewModel.swift` | `useLibrarySheet.js`' wiring: the store's entry, the grant, the save, the search's timer and task, the toasts | `LibrarySheetViewModel` |
| `Screens/Tracker/Library/LibrarySheet.swift`, `BookSheet.swift`, `FilmSheet.swift`, `CatalogSearchView.swift` | the sheets (`LibrarySheet.jsx`, `BookSheet.jsx`, `FilmSheet.jsx`, the search part of `LibrarySheet.jsx`) | §7 to §9 |
| `Screens/Tracker/Library/LibraryPartsView.swift`, `LibrarySectionView.swift`, `CoverView.swift`, `LibraryDraftFields.swift` | `LibraryParts.jsx`, `LibrarySection.jsx`, `Cover.jsx`, `LibraryDraftFields.jsx` | §6, §9 |

**Dependency rules.** (1) `Library.swift`, `LibraryBooks.swift` and
`LibraryFilms.swift` call only 05's `Connections.getByPath` and
`Connections.recordLocalDate`, 00's helpers (`JSCalendar`, `LocalDay`,
`ISOTime`, `jsRound`, `jsNumber`, `jsTruthy`, `jsString`, `JSText`,
`jsLocaleCompare`), 01's `JSONValue`, `JSONObject`, `stableSorted`,
`RepoRecord` and 05's `GlyphName`; never the store, a service, the
network or the clock (C-31: `now` and `cal` are passed). 05's
`TrackerPage`, `BoardTiles`, `HomeModel`, `OneTap`, `TrackerGlyph` and
`TrackerForm` call them, never the reverse. (2) `CatalogService` calls
`Library.catalogBook` and `catalogFilm`, 03's `HTTPTransport` and
`AppConfig`, 00's `FormURLEncoding`. (3) `LibraryService` calls 03's
`RepoAgent` and `HTTPTransport`, and `AppInfo.name`. (4) `LibraryStore`
calls `LibraryService` only through its environment, and 02's
`syncLibraryCount` only through it. (5) `LibrarySheetState` and
`CatalogSearchState` hold no store, no agent, no clock and no task.

Types this spec takes from others: 00 §3.3 `RepoRecord` (`TrackerRef`,
`EntryRef`); 00 §3.10 `JSCalendar`, `LocalDay`, `ISOTime`, `jsRound`,
`jsNumberString`, `jsTruthy`, `jsNumber`, `jsString`, `JSText`,
`jsLocaleCompare`, `FormURLEncoding`; 01 `JSONValue`, `JSONObject`,
`stableSorted`, `AppInfo`, `TID`; 02 `TrackerStore.syncLibraryCount`,
`did`, `StoreClock`, `ConnectivityProvider`, `ToastCenter`; 03
`RepoAgent`, `XRPCError`, `HTTPTransport`, `HTTPRequest`, `HTTPResponse`,
`QueryItems`, `QueryValue`, `HTTPStatusError`, `AppConfig`, `AuthSession`, `RequestAccessOutcome`,
`AccessWords`; 05 `Connections`, `GlyphName`.

Tests: `Tests/TrackerKitTests/Util/Trackers/{LibraryTests,
CatalogSearchStateTests, LibrarySheetStateTests}.swift`,
`Tests/TrackerKitTests/Services/{CatalogServiceTests,
LibraryServiceTests}.swift`, `Tests/TrackerKitTests/Store/LibraryStoreTests.swift`
(§5). The app's view model has no unit test of its own: its rules are
`LibrarySheetState`'s and `CatalogSearchState`'s, and §10.8's shots
cover the sheets.

### 3.2 `Library`, `LibraryID`, `LibraryInfo`, `LibraryWords` (`library.js`' first half)

```swift
public enum LibraryID: String, Sendable, Hashable, CaseIterable { case books, films }   // allCases = LIBRARY_IDS

public struct LibraryWords: Sendable, Hashable {        // LIBRARY_WORDS[id], §2.1's table verbatim
  public let importLabel, importNote, kept, add, find, findHint, empty, none, access: String
  public init(importLabel: String, importNote: String, kept: String, add: String, find: String,
              findHint: String, empty: String, none: String, access: String)
}

public struct LibraryInfo: Sendable, Hashable {         // LIBRARIES[id]
  public let id: LibraryID
  public let app: String                 // "Bookhive" | "Popfeed"
  public let appURL: String              // "https://bookhive.buzz" | "https://popfeed.social"
  public let name, one, many: String     // "Books", "book", "books" | "Films", "film", "films"
  public let glyph: GlyphName            // .book | .film (05)
  public let collection: String          // the counted one
  public let collections: [String]       // read and granted, in §2.1's order
  public let connection: JSONObject      // §2.1's, no connectedAt
  public let words: LibraryWords
  public init(id: LibraryID, app: String, appURL: String, name: String, one: String, many: String,
              glyph: GlyphName, collection: String, collections: [String], connection: JSONObject,
              words: LibraryWords)
}

/// Another app's record as read whole: listRecords' { uri, cid, value } (03's ListedRecord's shape;
/// its own type so the model never imports Net).
public struct LibraryRecord: Sendable, Hashable {
  public var uri: String
  public var cid: String?
  public var value: JSONObject
  public init(uri: String, cid: String? = nil, value: JSONObject)
  public var rkey: String                // the last "/" segment ("" for none)
  public var json: JSONValue             // .object(["uri", "cid" (or .null), "value"]): what 02's syncLibraryCount takes
}

public struct LibraryHero: Sendable, Hashable {          // libraryHero; progress is always nil, 05 adds it
  public var label: String               // "This year"
  public var value: String
  public var unit: String
  public var note: String
  public init(label: String, value: String, unit: String, note: String)
}
public struct LibraryTile: Sendable, Hashable {
  public var value, unit, note, summary: String
  public init(value: String, unit: String, note: String, summary: String)
}

public enum Library {
  public static let bookhiveBook = "buzz.bookhive.book"
  public enum Popfeed {
    public static let log = "social.popfeed.feed.log"
    public static let review = "social.popfeed.feed.review"
    public static let listItem = "social.popfeed.feed.listItem"
    public static let list = "social.popfeed.feed.list"
  }
  public static let books: LibraryInfo
  public static let films: LibraryInfo
  public static func info(_ id: LibraryID) -> LibraryInfo
  public static func libraryById(_ id: String?) -> LibraryInfo?                  // LibraryID(rawValue:) only
  public static func libraryConnection(_ id: String?) -> JSONObject?             // a fresh copy
  public static func libraryOfConnection(_ conn: JSONValue?) -> LibraryID?       // §2.1, raw JSON
  public static func libraryOf(_ t: RepoRecord?) -> LibraryID?
      // substrate: t.substrate?.rawValue, else value["substrate"] as JS reads it; connection: value["connection"]
  public static func libraryOf(substrate: String?, connection: JSONValue?) -> LibraryID?   // a New tracker draft (05)
  public static func libraryApp(_ t: RepoRecord?) -> String                      // "" for none

  // Stars (§2.2)
  public static func cleanStars(_ n: JSONValue?) -> Int?
  public static func cleanStars(_ n: Int?) -> Int?                               // a form's stars
  public static func starWords(_ n: JSONValue?) -> String
  public static func starWords(_ n: Int?) -> String

  // Dates (§2.3)
  public static func dayOf(_ d: Date, cal: JSCalendar) -> String
  public static func storedDay(_ raw: JSONValue?, cal: JSCalendar) -> String     // over Connections.recordLocalDate
  public static func isDay(_ s: String?) -> Bool                                 // no zone: a day's existence is the same everywhere
  public static func instantFor(_ day: String, prev: JSONValue?, now: Date, cal: JSCalendar) -> JSONValue?
      // nil = undefined; .string(ISO) or prev unchanged
  public static func dayWords(_ day: String, now: Date, cal: JSCalendar) -> String
  public static func monthWords(_ month: String, now: Date, cal: JSCalendar) -> String

  // Text (§2.4)
  public static let bookReviewMax = 15000
  public static let filmReviewMax = 15000
  public static func graphemeCount(_ s: String?) -> Int                          // String.count; nil → 0
  public static func authorsList(_ authors: JSONValue?) -> [String]              // JS String(a || "") first
  public static func namesText(_ list: [String]) -> String

  // The head, the row and the tile (§2.7)
  public static func libraryHero(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar) -> LibraryHero?
  public static func libraryRowWords(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar) -> String
  public static func libraryTile(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar) -> LibraryTile?
}
```

Notes:

- The JS names are kept (as 09 keeps `route.js`' names), so 05's
  `Library.libraryOf` reads as cited.
- `libraryById` takes the string the JS takes; `LibraryID(rawValue:)` is
  an own-key test by construction (`"toString"` → nil).
- `libraryOfConnection` and `libraryOf` read raw JSON (§2.1's last
  paragraph): `collection` must be `.string` equal to the library's
  (`jsTruthy` first, so `""` is none); `metric` falsy (absent, null,
  `""`, `0`, `false`) is a count, `.string("count")` is a count, anything
  else is not; `filters` must be `.array`; a filter must be `.object`
  with `path` `.string` equal, `op` falsy or `.string` equal, and
  `equals` absent or `.null` read as `""`, else `jsString(equals)`.
- `libraryOf(_ t:)`'s substrate: JS `t.substrate ?? t.value.substrate`,
  then "a truthy one other than `number`". For a store record
  `t.substrate` is set; the value's key is read only when it is not.
- `cleanStars(_ n: JSONValue?)` is `jsNumber` then `isFinite` then
  `jsRound` then 1 to 10; `jsNumber(nil)` is NaN (absent → nil) and
  `jsNumber(.null)` is 0 (→ nil).
- `instantFor`'s `prev` is the stored JSON value (Bookhive writes a
  string), returned unchanged when it is that day already, so an edit
  that changes nothing writes back exactly what was read.
- `dayWords` and `monthWords` use the English month names of §2.3, never
  `DateFormatter`.
- `libraryHero` and its two siblings read `entry.value["date"]` with
  `jsString` (absent → `""`) and `entry.value["value"]` with `jsNumber`
  (NaN → 0). `name` in the tile is `jsTruthy(value["name"]) ?
  jsString(name) : "Untitled"`.

### 3.3 Books (`LibraryBooks.swift`)

```swift
public enum BookStatus: String, Sendable, Hashable, CaseIterable {   // BOOK_STATUSES, in order
  case reading, wantToRead, finished, abandoned
  public var label: String               // "Reading", "Want to read", "Finished", "Didn’t finish"
  public var heading: String             // "Reading now", "Want to read", "Finished", "Didn’t finish"
  public var token: String               // "buzz.bookhive.defs#" + rawValue
}

public struct CatalogBook: Sendable, Hashable {
  public var hiveId: String
  public var title: String
  public var authors: String             // tab separated, as Bookhive keeps them
  public var year: Int?
  public var pages: Int?
  public var cover: String?              // https only
  public var thumbnail: String?          // https only
  public var identifiers: [String: String]   // hiveId, then goodreadsId, isbn10, isbn13 when given
  public init(hiveId: String, title: String, authors: String, year: Int? = nil, pages: Int? = nil,
              cover: String? = nil, thumbnail: String? = nil, identifiers: [String: String])
}

public struct BookForm: Sendable, Hashable {
  public var status: BookStatus?         // nil = none chosen (the JS '')
  public var started: String             // "YYYY-MM-DD" or ""
  public var finished: String
  public var stars: Int?
  public var review: String
  public var owned: Bool
  public var page: String                // digits as typed
  public var pages: String
  public init(status: BookStatus?, started: String = "", finished: String = "", stars: Int? = nil,
              review: String = "", owned: Bool = false, page: String = "", pages: String = "")
}

public struct ReadingProgress: Sendable, Hashable { public var value: Int; public var max: Int
  public init(value: Int, max: Int) }

public struct BookRow: Sendable, Hashable {
  public var uri, rkey, title, authors: String
  public var status: BookStatus?
  public var line: String
  public var progress: ReadingProgress?
  public var finished: String            // the stored finish's local day, or ""
  public var hiveId: String
  public var cover: JSONValue?           // the blob ref as stored
}

public struct BookShelf: Sendable, Hashable {
  public var reading, wantToRead, finished, abandoned, other: [BookRow]
  public var finishedThisYear: Int
  public var total: Int
}

public extension Library {
  static func bookStatusOf(_ value: JSONObject?) -> BookStatus?
  static func bookStatusToken(_ id: String) -> String?
  static func catalogBook(_ hit: JSONValue?) -> CatalogBook?
  static func catalogBookLine(_ b: CatalogBook?) -> String
  static func findBook(_ records: [LibraryRecord], hiveId: String?) -> LibraryRecord?
  static func bookForm(_ value: JSONObject?, pages: Int? = nil, cal: JSCalendar) -> BookForm   // a record's value, or nil for a new book
  static func setBookStatus(_ form: BookForm, _ status: String, today: String) -> BookForm
  static func bookProblem(_ form: BookForm?, today: String?, locale: Locale) -> String
  static func bookRecord(prev: JSONObject?, form: BookForm, book: CatalogBook? = nil, cover: JSONValue? = nil,
                         now: Date, cal: JSCalendar) -> JSONObject
  static func readingLine(_ value: JSONObject?, now: Date, cal: JSCalendar) -> String
  static func readingProgress(_ value: JSONObject?) -> ReadingProgress?
  static func bookRow(_ record: LibraryRecord, now: Date, cal: JSCalendar) -> BookRow
  static func bookShelf(_ records: [LibraryRecord], now: Date, cal: JSCalendar) -> BookShelf
}
```

Notes:

- "An integer" (`Number.isInteger`) over JSON is `.int`, or `.double`
  with no fraction; never a string.
- `catalogBook`'s `Number(hit.numPages)` and `Number(hit.publicationYear)`
  are `jsNumber`, so `"300"` is 300 and `"1999"` 1999; `true` would be 1
  (as the JS reads it).
- `bookForm`'s `stars` is `cleanStars(value["stars"])`; its `status` is
  `value == nil ? .wantToRead : bookStatusOf(value)`.
- `setBookStatus` takes the string the chip gives; an unknown one returns
  the form unchanged (`==` the argument).
- `wholeOrNull` (private) is three-valued: `nil` (blank), `.some(n)`
  (digits), or not whole (the JS NaN); model it as an enum, not `Int?`.
  Digits beyond `Int` read as not whole (the JS keeps a lossy Double; the
  sheet's fields keep digits only and no book has 19-digit pages).
- `bookRecord`'s `percent` is `jsRound(Double(page) / Double(pages) *
  100)`, clamped 0 to 100; `now` written with `ISOTime.string(now)`.
- `bookShelf` sorts with `stableSorted` and `jsLocaleCompare`, as §2.5's
  table says.

### 3.4 Films (`LibraryFilms.swift`)

```swift
/// A film: from the catalogue (catalogFilm; poster nil) or as a record names it (filmFromRecord).
public struct FilmWork: Sendable, Hashable {
  public var tmdbId: String              // "" when a record has none
  public var imdbId: String?
  public var title: String
  public var year: Int?
  public var directors: [String]
  public var releaseDate: String?        // the catalogue's "YYYY-MM-DDT00:00:00.000Z", or the record's as stored
  public var poster: JSONValue?
  public init(tmdbId: String, imdbId: String? = nil, title: String, year: Int? = nil,
              directors: [String] = [], releaseDate: String? = nil, poster: JSONValue? = nil)
}

/// The ids sameWork compares: a record's `identifiers`, else a film with a tmdbId, else none.
public struct WorkIDs: Sendable, Hashable {
  public var tmdbId: JSONValue?
  public var imdbId: JSONValue?
  public static func of(_ value: JSONObject?) -> WorkIDs
  public static func of(_ film: FilmWork?) -> WorkIDs
}

public enum FilmListKind: String, Sendable, Hashable, CaseIterable {   // FILM_LISTS
  case watched, watchlist
  public var listType: String            // "watched_movies" | "movie_watchlist"
  public var name: String                // "Watched Movies" | "Movie Watchlist"
  public var description: String         // "A list of movies I have watched" | "A list of movies I want to watch"
}

public enum FilmStatus: String, Sendable, Hashable { case watched, watchlist }

public struct FilmForm: Sendable, Hashable {
  public var status: FilmStatus?
  public var day: String
  public var stars: Int?
  public var review: String
  public var spoilers: Bool
  public var revisit: Bool
  public var unwatchlist: Bool
  public init(status: FilmStatus?, day: String, stars: Int? = nil, review: String = "",
              spoilers: Bool = false, revisit: Bool = false, unwatchlist: Bool = true)
}

public struct FilmDiaryRow: Sendable, Hashable {
  public var uri, rkey, title, day, dayWords, line: String
  public var stars: Int?
  public var revisit: Bool
  public var reviewed: Bool
  public var poster: JSONValue?
  public var posterUrl: String?
}
public struct FilmMonth: Sendable, Hashable { public var month: String; public var label: String; public var rows: [FilmDiaryRow] }
public struct FilmDiary: Sendable, Hashable { public var months: [FilmMonth]; public var total: Int }
public struct WatchlistRow: Sendable, Hashable {
  public var uri, rkey, title, line: String
  public var film: FilmWork
  public var poster: JSONValue?
  public var posterUrl: String?
}

/// planFilmSave's and planFilmDelete's view of the entry.
public struct FilmState: Sendable, Hashable {
  public var did: String
  public var logs, reviews, items, lists: [LibraryRecord]
  public init(did: String, logs: [LibraryRecord] = [], reviews: [LibraryRecord] = [],
              items: [LibraryRecord] = [], lists: [LibraryRecord] = [])
}

public extension Library {
  static func catalogFilm(_ hit: JSONValue?) -> FilmWork?
  static func catalogFilmLine(_ f: FilmWork?) -> String
  static func filmIdentifiers(_ f: FilmWork) -> JSONObject      // tmdbId, imdbId: each only when non-empty
  static func sameWork(_ a: WorkIDs, _ b: WorkIDs) -> Bool
  static func filmFromRecord(_ value: JSONObject?) -> FilmWork?
  static func systemList(_ lists: [LibraryRecord], listType: String) -> LibraryRecord?
  static func filmWatchlist(items: [LibraryRecord], lists: [LibraryRecord]) -> [WatchlistRow]
  static func watchlistItemFor(items: [LibraryRecord], lists: [LibraryRecord], film: FilmWork) -> LibraryRecord?
  static func watchedItemFor(items: [LibraryRecord], lists: [LibraryRecord], film: FilmWork) -> LibraryRecord?
  static func reviewFor(_ log: LibraryRecord?, reviews: [LibraryRecord]) -> LibraryRecord?   // the log's own reviewUri first
  static func filmDiary(logs: [LibraryRecord], reviews: [LibraryRecord], now: Date, cal: JSCalendar) -> FilmDiary
  static func filmForm(log: LibraryRecord? = nil, review: LibraryRecord? = nil, onWatchlist: Bool = false,
                       today: String?) -> FilmForm
  static func filmProblem(_ form: FilmForm?, today: String?, locale: Locale) -> String
  static func listRecord(_ kind: FilmListKind, now: Date) -> JSONObject
  static func planFilmSave(_ state: FilmState, form: FilmForm, film: FilmWork, log: LibraryRecord? = nil,
                           now: Date, tid: () -> String) -> [LibraryOp]
  static func planFilmDelete(_ state: FilmState, log: LibraryRecord?) -> [LibraryOp]
  static func planUnwatchlist(_ state: FilmState, film: FilmWork) -> [LibraryOp]
}
```

Notes:

- `WorkIDs.of(_ value:)`: `identifiers` when it is JS-truthy (an object;
  any other truthy value reads no ids, as the JS member read of a string
  or number does), else the value itself when its `tmdbId` is truthy, else
  none. `WorkIDs.of(_ film:)`: the film's ids when `tmdbId` is non-empty,
  else none. `sameWork` compares `jsString`s when both `tmdbId`s are
  truthy, else both `imdbId`s, else false.
- `filmFromRecord`'s `imdbId` is `jsString(ids.imdbId)` when truthy.
- `planFilmSave` calls `tid()` exactly where §2.6 says, in that order, so
  a counting `tid` gives the bench's rkeys (§5.1.12). It needs no
  calendar: `experiencedOn` is the form's day as typed.
- The `LibraryOp`s compare as values: an op's `record` is the whole
  `JSONObject` (key order is not a contract).

### 3.5 `LibraryOp` (in `Library.swift`)

```swift
public struct LibraryOp: Sendable, Hashable {
  public enum Kind: String, Sendable, Hashable { case create, put, delete }
  public var op: Kind
  public var collection: String
  public var rkey: String
  public var record: JSONObject?         // create and put
  public var swap: String?               // put and delete: the cid replaced (swapRecord)
  public init(op: Kind, collection: String, rkey: String, record: JSONObject? = nil, swap: String? = nil)
}
```

Only `Library` builds ops (architecture rule 16); only `LibraryService.run`
sends them. The JS skips an op of any other kind; Swift's `Kind` has none.

### 3.6 `LibraryHero`, `LibraryRowWords`, `LibraryTile`

`LibraryHero` and `LibraryTile` are declared in 3.2; the row's words are a
`String` (`Library.libraryRowWords`). 05 maps them: `heroModel` builds its
own hero from `LibraryHero` with `progress: nil`; `rowReading`,
`HomeModel.rowReading` and `trackerSubtitle` take the row words (with the
visibility suffix that every row adds, never `automatic`); `tileModel`
spreads `LibraryTile` over its base tile with `chart: nil`. Each is read
only when the tracker has no goal (05's guard).

### 3.7 `CatalogService`, `CatalogSearchState`

```swift
public struct CatalogService: Sendable {
  public init(transport: any HTTPTransport, config: AppConfig)
  public static let minQuery = 2
  public static let defaultLimit = 12
  /// [] without a request when the trimmed query is under 2 UTF-16 units.
  public func searchBooks(_ query: String, limit: Int = 12) async throws -> [CatalogBook]
  public func searchFilms(_ query: String, limit: Int = 12) async throws -> [FilmWork]
  public static func filmQuery(_ q: String, limit: Int = 12) -> String      // §2.8's text exactly
  public static func filmsFromSparql(_ data: JSONValue?) -> [FilmWork]
  static func literal(_ s: String) -> String
}
```

- Requests: `GET`; books
  `"\(bookhiveURL)/xrpc/buzz.bookhive.searchBooks?" + FormURLEncoding.query(items: [("q", .string(q)), ("limit", .int(limit))])`
  with no extra headers; films `"\(wikidataSparqlURL)?" +
  FormURLEncoding.query(items: [("query", .string(CatalogService.filmQuery(q,
  limit: limit))), ("format", .string("json"))])` with `Accept:
  application/sparql-results+json`. `query(items:)` is 00 §3.10's
  `new URLSearchParams(params).toString()` over 03 §3.3's `QueryItems`
  (`QueryValue`'s `.int` is `String(limit)`). The URLs are
  03 §3.2's `AppConfig.bookhiveURL` (trailing `/`s stripped) and
  `wikidataSparqlURL` (as given), by default `https://bookhive.buzz` and
  `https://query.wikidata.org/sparql`; 03 §2.7's public hosts table has
  both rows.
- A non-2xx answer throws 03 §3.7's `HTTPStatusError(status: status,
  message: "Search failed (\(status))")`; a body that is not JSON throws the
  decoding error; no answer throws the transport's error. Cancellation of
  the calling task is the JS abort: it throws `CancellationError` (or the
  transport's cancellation), which the search state ignores.
- `filmQuery`'s limit: `limit == 0 ? 12 : min(30, max(1, limit))` (the
  JS `Number(limit) || 12`, for an `Int`).
- `literal`: runs of `\r`, `\n`, `\t` (one or more, mixed) become one
  space, then `\` → `\\`, then `"` → `\"`, wrapped in `"`.

```swift
public enum CatalogSearchStatus: String, Sendable, Hashable { case idle, searching, done, error, offline }

public struct CatalogSearchState<Hit: Sendable & Hashable>: Sendable, Hashable {
  public private(set) var status: CatalogSearchStatus     // .idle
  public private(set) var results: [Hit]                  // []
  public private(set) var query: String                   // ""
  public private(set) var ticket: Int                     // 0: bumped by every change that ends the last search
  public static var pause: Duration { get }               // .milliseconds(350), PAUSE_MS
  public enum Step: Sendable, Hashable { case none, start(ticket: Int, query: String) }
  public init()
  /// The hook's effect. The first call is always a change (the effect runs on mount).
  /// Unchanged (trimmed words, online) → .none and nothing changes.
  /// Changed: ticket += 1; under 2 → idle ([] , ""), .none; offline → offline ([], q), .none;
  /// else searching (results kept, q), .start: the caller waits `pause`, then searches.
  public mutating func update(query raw: String, online: Bool) -> Step
  public mutating func answer(_ hits: [Hit], ticket: Int)  // done; ignored unless ticket == self.ticket
  public mutating func failed(ticket: Int)                 // error, []; ignored unless current
  public func statusWords(none: String) -> String          // §2.11's table ("2 found." etc.)
}
```

The app's view model holds the task: on `.start(ticket, q)` it cancels the
last task and starts one that sleeps `pause`, then searches, then calls
`answer` or `failed` with that ticket (a cancellation calls neither). On
any other step it cancels the last task. The sheets pass `""` once a work
is chosen, which is a change to idle.

### 3.8 `LibraryService`, `LibraryRunResult`, `LibraryWriteWords`

```swift
public struct LibraryList: Sendable, Hashable { public var records: [LibraryRecord]; public var capped: Bool
  public init(records: [LibraryRecord], capped: Bool) }
public struct LibraryWritten: Sendable, Hashable { public var op: LibraryOp; public var uri: String; public var cid: String?
  public init(op: LibraryOp, uri: String, cid: String?) }
public struct LibraryRunFailure: Error, Sendable, Hashable {
  public var error: XRPCError            // a thrown non-XRPC error wrapped: 03's `XRPCError(error)`, its words the error's own
  public var written: [LibraryWritten]   // the puts and deletes that landed before the failure (the creates were undone)
  public var done: Int                   // how many those are
}
public enum LibraryRunResult: Sendable, Hashable {
  case ok(written: [LibraryWritten])
  case failed(LibraryRunFailure)
  public var written: [LibraryWritten]   // what is in the repo because of it, either way
}
public enum LibraryWriteWords {
  /// writeWords(error, app) by code (§2.9's table); `online` is navigator.onLine.
  public static func words(code: String?, app: String, online: Bool) -> String
}
public enum LibraryService {
  public static let maxPages = 40
  public static let pageSize = 100
  public static func listAll(_ agent: any RepoAgent, did: String, collection: String,
                             maxPages: Int = 40) async throws -> LibraryList
  public static func listCollections(_ agent: any RepoAgent, did: String,
                                     collections: [String]) async throws -> [String: LibraryList]
  public static func run(_ agent: any RepoAgent, did: String, ops: [LibraryOp]) async -> LibraryRunResult
  public static func uploadCover(_ agent: any RepoAgent, transport: any HTTPTransport, url: String?) async -> JSONValue?
}
```

- `listAll` reads raw JSON through `agent.query("com.atproto.repo.listRecords",
  params: [("repo", .string(did)), ("collection", .string(collection)),
  ("limit", .int(100)), ("cursor", cursor.map(QueryValue.string))],
  atprotoProxy: nil)` (03 §3.5's `query`, 03 §3.3's `QueryItems`;
  `cursor` is nil on the first page, so the pair is dropped, as the JS
  sends no `cursor`), so the JS keep rule applies exactly: a row is kept
  when its `uri` is a non-empty string and its `value` an object (JS:
  both truthy; a non-object truthy value or a non-string uri, which no
  PDS sends, is dropped here and logged as a port note), its `cid` a
  non-empty string or nil. The cursor is read as `jsTruthy` (an empty
  string ends it). Pages stop as §2.9 says.
- `listCollections` runs the reads in a throwing task group; the first
  failure cancels the rest and throws it.
- `run` sends each op through `agent.procedure`:
  `com.atproto.repo.createRecord` `{ repo, collection, rkey, record }`;
  `com.atproto.repo.putRecord` `{ repo, collection, rkey, record,
  swapRecord? }`; `com.atproto.repo.deleteRecord` `{ repo, collection,
  rkey, swapRecord? }` (`swapRecord` only when `swap` is non-empty). 03
  §3.5's typed `putRecord` and `deleteRecord` take no swap (no typed call
  does; this service is the one sender), so the raw procedure is used for
  all three (one path). A create's or put's written `uri` and
  `cid` are the answer's `uri` and `cid` when they are non-empty strings,
  else `at://<did>/<collection>/<rkey>` and nil; a delete's `cid` is nil.
  The undo deletes go through the same procedure with no `swapRecord`; a
  throw there is ignored.
- `uploadCover`: nil unless `url` starts `https://`. `transport.send(GET
  url)`; status outside 200 to 299 → nil. The type is the `content-type`
  header lowercased and trimmed, and must be exactly `image/png` or
  `image/jpeg` (a parameter such as `; charset=…` fails, as the Fetch
  blob's type keeps it); the body at most 950,000 bytes; then
  `agent.uploadBlob(body, encoding: type)` (03 §3.5's, through the BFF's
  `/oauth/upload-blob`, 03 §2.4.6) and the answer's `blob` (nil when
  missing). Any throw → nil, and the save goes on without a cover (03
  §2.7's row).
- `LibraryWriteWords.words(code:app:online:)` is §2.9's table, with
  `AppInfo.name` for `APP_NAME`. Callers pass `failure.error.code`, or for
  a thrown error its `XRPCError.code` (nil otherwise).
- The agent is `client.agent(as: did)` (03 §3.4's `BFFClient`, C-128)
  for 02's `TrackerStore.did`, which stands for the web's
  `networkAccount()` (Swift has none, 02 §3.4); `LibraryStore`'s live
  environment builds it.

### 3.9 `LibraryStore`, `LibraryEntry`, `LibraryStatus`

```swift
public enum LibraryStatus: String, Sendable, Hashable { case idle, loading, ready, error, offline }

public struct LibraryEntry: Sendable, Hashable {
  public var status: LibraryStatus
  public var records: [String: [LibraryRecord]]?   // by collection; nil until read
  public var capped: Bool
  public var error: XRPCError?                     // the last failed read's
  public var loadedAt: Date?
  public var refreshing: Bool?                     // nil until a read starts (the web adds the key then)
  public static let empty: LibraryEntry            // idle, nil, false, nil, nil, nil
  public func records(_ collection: String) -> [LibraryRecord]?
}

public struct LibraryAccount: Sendable { public var did: String; public var agent: any RepoAgent
  public init(did: String, agent: any RepoAgent) }

public struct LibraryStoreEnvironment: Sendable {
  public var account: @MainActor @Sendable () -> LibraryAccount?                        // 02's did + client.agent(as:)
  public var online: @MainActor @Sendable () -> Bool                                    // 02's ConnectivityProvider
  public var list: @Sendable (LibraryAccount, [String]) async throws -> [String: LibraryList]
  public var run: @Sendable (LibraryAccount, [LibraryOp]) async -> LibraryRunResult
  public var trackers: @MainActor @Sendable () -> [TrackerRef]                           // the store's trackers
  public var count: @MainActor @Sendable (TrackerRef, LibraryCount) async -> Void      // 02's syncLibraryCount
  public var now: @Sendable () -> Date                                                  // 02's StoreClock
  public init(account: …, online: …, list: …, run: …, trackers: …, count: …, now: …)
}

public struct LibraryCount: Sendable, Hashable {   // what it is counted from
  public var records: [JSONValue]; public var capped: Bool
  public var before: [JSONValue]?    // as they were, when a save has just changed the ones held (02 §2.11)
  public var began: Date?            // when the read they came by began; nil for a save's
}

@MainActor @Observable
public final class LibraryStore {
  public private(set) var entries: [String: LibraryEntry]   // "did::id"
  public init(environment: LibraryStoreEnvironment)
  public func entry(_ id: LibraryID) -> LibraryEntry        // .empty signed out
  @discardableResult public func load(_ id: LibraryID, force: Bool = false) async -> LibraryEntry?
  public func save(_ id: LibraryID, ops: [LibraryOp]) async -> LibraryRunResult
  public func reset()
}
```

`load(id, force:)`, the port of §2.10:

1. `account()` nil → nil. `key = "\(did)::\(id.rawValue)"`; `cur =
   entries[key]`.
2. Not forced and `cur?.status == .ready` → `cur`.
3. Not forced and a read for `key` is in flight → await it and return
   its result. A forced load never joins.
4. `!online()` → patch `status` (`.ready` when `cur` holds records, else
   `.offline`), return the entry.
5. Patch `{ status: <.ready when cur holds records, else .loading>,
   refreshing: true, error: nil }`.
6. Take a token (`latest[key] = token`), note the reset generation, and
   start `list(account, info(id).collections)` as the key's in-flight
   task.
7. On landing, the read is CURRENT when the generation is unchanged,
   `latest[key] == token`, and `account()?.did == did`. Not current →
   write nothing, count nothing, return `entry(id)`.
8. Current and answered: `records` (each collection, `[]` when missing),
   `capped` (any), `.ready`, `error: nil`, `loadedAt: now()`,
   `refreshing: false`. Then the count: for each `trackers()` element with
   no space, no `archivedAt`, and `Library.libraryOf(t) == id`, `await
   count(t, LibraryCount(records: records[info.collection].map(\.json), capped:
   capped, began: <when this read began>))`, checking the
   read is still current before each (a reset or switch mid-count stops
   it).
9. Current and failed: `status` = `.ready` when `cur` held records, else
   `.error` when `online()`, else `.offline`; `error` (an `XRPCError`, a
   thrown other error wrapped); `refreshing: false`.
10. The in-flight slot for `key` is removed only when it is still this
    read's.

Awaiting the count (the web does not) is the port's choice: the count
reads no network (the records are given), and `save` then returns with
the count done, which the tests can see.

`save(id, ops:)`: `account()` nil → `.failed(LibraryRunFailure(error:
XRPCError(status: nil, code: "OAUTH_SESSION_MISSING", message: "Signed
out"), done: 0))`; `ops` empty → `.ok(written: [])`, nothing read; else
`run(account, ops)`, then the result's `written` laid over the entry's
records (`LibraryEntry.lay(_:)`) and counted, its reads under way told they
are overtaken, then `await load(id, force: true)`, then the run's result.

`reset()`: entries cleared, `latest` cleared, the generation moved, every
in-flight task cancelled and forgotten, so a read landing after it
neither writes its entry nor counts (step 7). 02 calls it in
`resetAfterSignOut` (after `spaces.reset(forgetCache: true)`) and in
`switchStores(to:)` (step 5, before the next account is initialized; 02
§3.10), never at a forget.

It never persists: the entries live in memory only (no snapshot,
`UserDefaults` or file), as the web's module map, so a cold launch reads
again. `AppContainer.live()` builds it as the container's `libraries`
with the leaf stores, before `signOut` (the `StoreSignOut`), which takes
it as `libraries:` (00 §3.15, C-47, C-127).

`entry(id)` is what a view observes (`entries` is `@Observable`): the key
for the account signed in, else `.empty`.

The live environment (`static func live(...)`, owner 14, wired by 02's
glue): `account` = the tracker store's `did` with `client.agent(as:
did)` (no `networkAccount` in Swift: nil signed out gives the empty
entry, no read, and a save answering `Signed out`; 02 §3.4); `online` = 02's `ConnectivityProvider`; `list` and `run` =
`LibraryService.listCollections` and `run`; `trackers` = the store's
trackers; `count` = `store.syncLibraryCount(t, records:, capped:, before:, began:)`, its
result dropped; `now` = the store's clock.

### 3.10 `LibrarySheetState` and the app's `LibrarySheetViewModel`

```swift
public enum LibrarySheetRoute: Sendable, Hashable {
  case gone(title: String, line: String)   // §2.11's gone sheet
  case book
  case film
}
public enum BookSave: Sendable, Hashable {
  case put(LibraryOp, toast: String)       // an edit, or a new book found on the shelf
  case create(CatalogBook, toast: String)  // upload the cover, then bookCreateOp
}

public struct LibrarySheetState: Sendable, Hashable {
  public let library: LibraryID
  public var saving: Bool                  // false
  public var error: String                 // "": the failed save's words
  public var refusedScope: Bool            // false
  public var asking: Bool                  // false
  public var accessError: String           // ""
  public var retryAfter: Int?
  public init(library: LibraryID)

  public func needsAccess(allowed: Bool?) -> Bool          // allowed == false || refusedScope
  public mutating func beginSave() -> Bool                 // false while saving; else saving, error ""
  public mutating func finishSave(_ result: LibraryRunResult, online: Bool) -> Bool   // true: landed
  public mutating func saveThrew(code: String?, online: Bool)                        // 'the app' never needed: a sheet has its library
  public mutating func beginAsking(collections: [String]) -> Bool                   // false: none (no request)
  public mutating func accessAnswered(_ outcome: RequestAccessOutcome)              // §2.11's app rule
  public var accessLine: String                            // accessError, else words.access
  public var accessButton: String                          // "Let Ethogram save to Bookhive"
  public static let accessBusy = "Opening your account"

  public static func route(tracker: TrackerRef?) -> LibrarySheetRoute
  public static func onShelfWords(_ record: LibraryRecord) -> String
  public static func editWait(_ id: LibraryID, status: LibraryStatus) -> String     // §2.11's two tables
  public static func blocked(_ id: LibraryID, online: Bool, editing: Bool, status: LibraryStatus) -> String
  public static func said(tried: Bool, problem: String, blocked: String, error: String) -> String
  public static func searchMark(film: FilmWork, logs: [LibraryRecord], items: [LibraryRecord],
                                lists: [LibraryRecord], ready: Bool) -> String     // "In your diary", "On your watchlist", ""
  public static func bookSave(editing record: LibraryRecord?, book: CatalogBook?, form: BookForm,
                              shelf: [LibraryRecord], now: Date, cal: JSCalendar) -> BookSave?
  public static func bookCreateOp(book: CatalogBook, form: BookForm, cover: JSONValue?, rkey: String,
                                  now: Date, cal: JSCalendar) -> LibraryOp
  public static func bookRemoveOp(_ record: LibraryRecord) -> LibraryOp
  public static func queuedOnly(editing: Bool, form: FilmForm, onWatchlist: Bool) -> Bool
  public static func filmSaveToast(editing: Bool, form: FilmForm, title: String) -> String
  public static let bookRemovedToast = "Removed from your shelf."
  public static let filmDeletedToast = "Deleted from your diary."
  public static func unwatchlistToast(title: String) -> String     // "\(title) is off your watchlist."
  public static func dayChoice(_ day: String, now: Date, cal: JSCalendar) -> DayChoice   // 05's enum; "" → .pick (05's TrackerPageLog.dayChoice(for:) reads "" as .today)
  public static func yesterday(now: Date, cal: JSCalendar) -> String
}

public enum LibraryPartsWords {            // §2.7's parts, verbatim
  public static func didNotLoad(_ id: LibraryID) -> String        // "Your Bookhive shelf didn’t load"
  public static func notLoadedLine(_ id: LibraryID, offline: Bool) -> String
  public static func loading(_ id: LibraryID) -> String           // "Loading your shelf"
  public static func showAll(_ n: Int) -> String                  // "Show all 7"
  public static func capped() -> String                           // "Only your latest 4,000 show here."
  public static func filmRowLine(_ row: FilmDiaryRow) -> String   // "15 Dec · Seen before · Reviewed"
  public static func moreMonths(left: Int) -> String              // "Show the month before" | "Show earlier months"
  public static let firstRows = 6, firstMonths = 3, moreMonthsStep = 6
}
```

- `finishSave`: `.ok` → `saving = false`, true (the caller toasts and
  closes); `.failed(f)` → `refusedScope = true` when `f.error.code ==
  "SCOPE_MISSING"`, `error = LibraryWriteWords.words(code: f.error.code,
  app: info.app, online:)`, `saving = false`, false.
- `accessAnswered`: `.already`, `.granted` → `asking = false`,
  `refusedScope = false` (the caller reads `hasWriteAccess` again);
  `.refused(s)` → `asking = false`, `accessError = s`; `.cancelled` →
  `asking = false`; `.failed(e)` → `asking = false`, `accessError =
  AccessWords.words(for: e)`, `retryAfter = e.retryAfter`.
  `beginAsking` clears `accessError` and `retryAfter`.
- `bookSave`: editing → `.put(<put of bookRecord(prev: record.value,
  form:, now:)>, swap record.cid>, "Saved.")`; new with
  `findBook(shelf, hiveId: book.hiveId)` → the same onto it, `"Saved."`;
  else `.create(book, "\(book.title) is on your shelf.")`.

The app's view model (`Screens/Tracker/Library/LibrarySheetViewModel.swift`, C-25):

```swift
@MainActor @Observable
final class LibrarySheetViewModel {
  var state: LibrarySheetState
  var books = CatalogSearchState<CatalogBook>()
  var films = CatalogSearchState<FilmWork>()
  var allowed: Bool?                       // AuthSession.hasWriteAccess(info.collections), read on open and after a grant
  init(trackerURI: String, uri: String?, film: FilmWork?, store: TrackerStore, libraries: LibraryStore,
       auth: AuthSession, transport: any HTTPTransport, catalog: CatalogService,
       toasts: ToastCenter, ids: any IDSource, clock: any StoreClock)
  func open() async                        // libraries.load(id); allowed = await auth.hasWriteAccess(collections)
  func searchChanged(_ words: String, online: Bool)   // the search's step; the task as 3.7 says
  func run(_ ops: [LibraryOp], done: String) async -> Bool
  func runBookCreate(_ book: CatalogBook, form: BookForm) async -> Bool   // uploadCover, then bookCreateOp with ids.tid()
  @discardableResult func ask() async -> Bool   // beginAsking → auth.requestAccess(collections) → accessAnswered → allowed again
}
```

- `runBookCreate`: one save, as `run` (refused while saving; `saving`
  from the press). Inside it, the agent is `auth.client.agent(as: did)`
  for `store.did` (03 §3.4; the web's `networkAccount()?.agent`, which Swift
  reads as the store's `did`, 02 §3.4) and `cover = await
  LibraryService.uploadCover(agent, transport:, url: book.cover)`, nil
  with no `did`; then `libraries.save(id, ops: [bookCreateOp(book:,
  form:, cover:, rkey: ids.tid(), now: clock.now(), cal: clock.cal)])`,
  its `now` taken after the upload (the web's `new Date()` inside its
  async plan), and the result as `run`'s.
- `ask()`: false at once when `beginAsking` is (no collections, no
  request; the web's `if (!key) return false`); else one
  `auth.requestAccess(info.collections)`, `accessAnswered(outcome)`,
  `allowed` read again, and true for `.already` and `.granted`, false
  for `.refused`, `.cancelled` and `.failed` (the web resolves true for
  `already`, false for a throw, and never for a trip away). No caller
  reads it today: the sheet draws from `state` and `allowed`.

`run` follows §2.11: refused while saving; `libraries.save(id, ops:)`;
landed → `toasts.show(done, .success, 2.5 s)` and the sheet closes (the
caller dismisses); refused → `state.error`. The upload runs inside the
save's `saving` (the web's async plan), so the button is busy from the
press. The film sheet builds `FilmState(did: <the store's did>, …)` from
the entry; no `did` → nothing is sent (the web's `!st.did`). No overlay
busy claim (C-186).

---

## 4. Port order

Each step lands with its tests (§5) green on Linux. The app step comes
after the screens' primitives it uses (10's `StarRating`, 11's overlay
host) and draws what §6 to §10 specify.

| Step | What | Needs first | Tests |
|---|---|---|---|
| L1 | `Library.swift`: `LibraryID`, `LibraryWords`, `LibraryInfo`, `Library.books`/`films`, the lookups, `LibraryRecord`, `LibraryOp`, stars, dates, text | 00's helpers; 01's `JSONValue`, `RepoRecord`; 05's `Connections.getByPath`, `recordLocalDate` and `GlyphName` (`.book`, `.film`) | §5.1.1 to §5.1.4, §5.1.16 (rows 3 and 4 through 05's `Connections.deriveEntries`), §5.1.17 row 4 |
| L2 | `LibraryBooks.swift` | L1 | §5.1.5 to §5.1.8 |
| L3 | `LibraryFilms.swift` | L1 | §5.1.9 to §5.1.13 |
| L4 | The head, the row and the tile (`libraryHero`, `libraryRowWords`, `libraryTile`) | L1 | §5.1.14, §5.1.15, and §5.1.17 rows 1 to 3 once L2 and L3 are in (its words come from all three files); then 05 wires its callers (§5.6) |
| L5 | `CatalogService`, `LibraryService`, `LibraryWriteWords` | L2, L3; 03's `RepoAgent`, `HTTPTransport`, `AppConfig`, `XRPCError`, `HTTPStatusError` | §5.2, §5.3 |
| L6 | `LibraryStore` and its live environment | L5; 02's `did`, `syncLibraryCount`, `ConnectivityProvider`, `StoreClock`; 02 §3.10 calls `reset()` | §5.4 (and 02 §5.37's library rows) |
| L7 | `CatalogSearchState`, `LibrarySheetState`, `LibraryPartsWords` | L2 to L6 (`LibraryStatus` is the store's); 03's `RequestAccessOutcome`, `AccessWords` | §5.5 |
| App | `LibrarySheetViewModel` and the views (§6 to §10) | L6, L7; 03's `AuthSession` (its `client`) and `HTTPTransport`; 02's `ToastCenter`; 10's `StarRating`, `ListRow`'s drawn slots, `DayPicker`, `SheetScaffold`; 11's overlay `library` | §10.8's shots |

L1 lands in 05 §4.2's step 1, after `Connections` with 05 §5.15's
bare-day rows green and after `GlyphName` with `.film` (the enum alone,
ahead of the rest of `TrackerGlyph.swift`). 05's six readers of
`Library` (`TrackerGlyph`, `OneTap`, `TrackerForm`, `TrackerPage`,
`BoardTiles`, `HomeModel`) port after L1 and L4 (05 §4.2 steps 2 to 6).
02's `syncLibraryCount` ports with 02's connections step and is reached
here only through the store's environment, so L6 can test with a fake
before 02 lands.

---

## 5. Test vectors

### 5.0 Environment

- **The bench.** `node scripts/check-library.mjs` (Node 22) at `7ad3c23`:
  119/119. The bench pins its own zone (`process.env.TZ =
  'America/Los_Angeles'`) and `NOW = new Date(2026, 11, 17, 18, 30)`,
  Thursday 17 December 2026, 18:30 local, `2026-12-18T02:30:00.000Z`. Run
  with its zone line set to `Europe/London` (a scratch copy) it passes
  117/119: L68's `an instant is still its local day`
  (`2026-12-17T02:00:00.000Z` is the 17th in London) and `finished books
  counted on the local day finished` (`{"2026-12-10":1,"2026-12-11":1}`)
  fail. So every row below pins the zone; none reads the runner's.
- **The pins.** `let cal = JSCalendar(timeZone: TimeZone(identifier:
  "America/Los_Angeles")!)`; `NOW = cal.make(2026, 11, 17, 18, 30)`
  (`ISOTime.string(NOW) == "2026-12-18T02:30:00.000Z"`); `TODAY =
  "2026-12-17"`; `DID = "did:plc:reader"`. A row that says London uses
  `TimeZone(identifier: "Europe/London")` and `cal.make(2026, 11, 17, 18,
  30)` there (`2026-12-17T18:30:00.000Z`).
- **The fixtures** (the bench's, L51 to L52, L122, L195 to L198):
  - `BOOKS`: a `RepoRecord` at
    `at://did:plc:reader/app.ethogram.number/books`, value `{ name:
    "Books", inputMethod: "value", connection: <libraryConnection("books")
    + connectedAt "2026-12-01T10:00:00Z"> }`; `FILMS` the same with
    `films`, `"Films"`. (The bench's L54 to L325 objects carry no `uri`;
    the substrate is `number` either way.)
  - `book(rkey, value)`: `LibraryRecord(uri:
    "at://did:plc:reader/buzz.bookhive.book/<rkey>", cid: "cid-<rkey>",
    value: { $type: "buzz.bookhive.book", title: <rkey>, authors: "A",
    hiveId: "bk_<rkey>", createdAt: "2026-01-01T00:00:00Z" } merged with
    value)`.
  - `rec(collection, rkey, value)`: `LibraryRecord(uri:
    "at://did:plc:reader/<collection>/<rkey>", cid: "cid-<rkey>", value: {
    $type: <collection> } merged with value)`.
  - `WATCHLIST = rec(list, "wl", { name: "Movie Watchlist", listType:
    "movie_watchlist", createdAt: "2026-01-01T00:00:00Z" })`; `WATCHED =
    rec(list, "wd", { name: "Watched Movies", listType: "watched_movies",
    createdAt: "2026-01-01T00:00:00Z" })`.
  - `ARRIVAL = catalogFilm({ tmdbId: "329865", imdbId: "tt2543164", title:
    "Arrival", year: 2016, releaseDate: "2016-09-01", directors: ["Denis
    Villeneuve"] })` = `FilmWork(tmdbId: "329865", imdbId: "tt2543164",
    title: "Arrival", year: 2016, directors: ["Denis Villeneuve"],
    releaseDate: "2016-09-01T00:00:00.000Z")`.
  - `tid`: a counter, `"3tid" + <n, 9 digits zero padded>`, starting at 1;
    reset to 0 at §5.1.12's first row (the bench's L237), then never.
- **Comparing.** A JSON column is compared as a `JSONValue` decoded from
  the text shown (key order is not a contract). `"…"` in a string column
  is the literal character U+2026 only where the words have it.
- **Sources.** Rows marked with a bench line are check-library's
  assertions at that line, the group named. Rows marked "computed" are
  this spec's, computed with Node 22 from the web modules at `7ad3c23`
  under the same pins (scratch `14a/vectors.mjs`, `extra.mjs`, `svc.mjs`,
  `rows05.mjs`, `shelfwords.mjs`, `storeharness/`).

### 5.1 `LibraryTests` (`Tests/TrackerKitTests/Util/Trackers/LibraryTests.swift`)

#### 5.1.1 Which trackers are Books or Films (L54 `which trackers are Books or Films: by their connection`)

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `libraryOf(BOOKS)`, `libraryOf(FILMS)` | `.books`, `.films` | L55 `a tracker` |
| 2 | `libraryOf(substrate: "number", connection: <libraryConnection("films")>)` | `.films` | L56 `a New tracker draft` |
| 3 | number, `{ collection: "buzz.bookhive.book", metric: "count" }` (no filters) | nil | L57 `Bookhive counted without the finished condition is a plain connection` |
| 4 | number, Books' connection with `metric: "sum"` | nil | L58 `a sum is not` |
| 5 | number, `{ collection: "social.popfeed.feed.log", filters: [{ path: "creativeWorkType", op: "eq", equals: "tv_show" }] }` | nil | L59 `a diary of shows is not Films` |
| 6 | substrate `dataset`, Books' connection | nil | L60 `only a number tracker` |
| 7 | number, Books' filters plus `{ path: "owned", op: "eq", equals: "true" }` | `.books` | L62 `another condition beside it still counts finished books` |
| 8 | `var c = libraryConnection("books")!`, its first filter's `equals` set to `"x"` | `Library.books.connection`'s first filter's `equals` is still `"buzz.bookhive.defs#finished"` | L65 `a copy, never the frozen original` |
| 9 | `libraryConnection("books")` | `{"collection":"buzz.bookhive.book","metric":"count","dateField":"finishedAt","filters":[{"path":"status","op":"eq","equals":"buzz.bookhive.defs#finished"}]}` | computed |
| 10 | `libraryConnection("films")` | `{"collection":"social.popfeed.feed.log","metric":"count","dateField":"experiencedOn","filters":[{"path":"creativeWorkType","op":"eq","equals":"movie"}]}` | computed |
| 11 | `libraryConnection("x")`; `libraryById("toString")`, `("__proto__")`, `(nil)`; `libraryById("books")?.id` | nil; nil, nil, nil; `.books` | computed |
| 12 | `libraryOfConnection({ collection: "social.popfeed.feed.log", filters: [{ path: "creativeWorkType", equals: "movie" }] })` (no metric, no op) | `.films` | computed |
| 13 | the same with `op: "neq"` | nil | computed |
| 14 | Books' connection with `metric` `.int(1)`, `"count"`, `""` | nil, `.books`, `.books` | computed |
| 15 | Books' filter with `op: ""` | `.books` | computed |
| 16 | Books' connection with `filters: "x"` | nil | computed |
| 17 | `{ collection: "social.popfeed.feed.log", filters: [{ path: "creativeWorkType" }] }` (no `equals`) | nil | computed |
| 18 | `{ metric: "count" }` (no collection) | nil | computed |
| 19 | `libraryOf(nil)`; `libraryOf(substrate: nil, connection: <Books'>)`; `libraryOf(substrate: "", connection: <Books'>)`; `libraryOf(substrate: "time", connection: <Books'>)` | nil; `.books`; `.books`; nil | computed |
| 20 | a record whose `value.connection` is Books' and whose draft-level connection is Films' (the JS `t.value?.connection ?? t.connection`) | `.books` | computed |
| 21 | `libraryApp(FILMS)`, `libraryApp(BOOKS)`, `libraryApp(<number, no connection>)` | `"Popfeed"`, `"Bookhive"`, `""` | L336 (Films), computed |
| 22 | hand-built connections, through `libraryOfConnection` and `libraryOf(substrate: "number", connection:)` alike: Books' with `dateField: "createdAt"`; Books' with no `dateField`; Films' with `dateField: "createdAt"`; Films' with no `dateField`; Books' with `dateField: "startedAt"` and filters `[{ path: "owned", op: "exists" }, <Books' one>, { path: "stars", op: "neq", equals: "" }]`; Books' with its filter's `op: "contains"`; Films' with `metric: "distinct"` | `.books`; `.books`; `.films`; `.films`; `.books`; nil; nil (the date field and other conditions don't matter; §11 item 3) | computed (scratch `r14/handbuilt.mjs`) |

#### 5.1.2 Bare dates (L68 `bare dates are the day they name, west of Greenwich too`)

05's functions over the libraries' connections; the zone is LA.
`<Books'>` and `<Films'>` are `ConnectionConfig(raw:
Library.libraryConnection("books")!)` and the same for `"films"` (05's
`deriveEntries` takes 01's `ConnectionConfig`; 05 2.21.2), as in §5.1.16.

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `Connections.recordLocalDate({ experiencedOn: "2026-08-15" }, dateField: "experiencedOn", cal:)` | `"2026-08-15"` | L69 |
| 2 | the same with `"2026-02-30"` | nil | L70 `a day that does not exist is none` |
| 3 | `recordLocalDate({ finishedAt: "2026-12-17T02:00:00.000Z" }, dateField: "finishedAt")` | `"2026-12-16"` (London: `"2026-12-17"`) | L71 `an instant is still its local day` |
| 4 | `recordLocalDate({ d: " 2026-08-15 " }, dateField: "d")` | `"2026-08-15"` | computed |
| 5 | `Connections.deriveEntries(<four logs: movie 12-01, movie 12-01, tv_show 12-01, movie 12-03; createdAt the next day 01:00Z>, connection: <Films'>, scale: 0)` by date | `{"2026-12-01":2,"2026-12-03":1}` | L80 `films counted on the day watched, shows left out` |
| 6 | `deriveEntries(<finished 2026-12-10T20:00:00Z; reading started 2026-12-10T20:00:00Z; finished 2026-12-11T04:00:00Z>, connection: <Books'>, scale: 0)` by date | `{"2026-12-10":2}` (London: `{"2026-12-10":1,"2026-12-11":1}`) | L87 `finished books counted on the local day finished` |

#### 5.1.3 Stars (L90 `stars: 1 to 10, in halves`)

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `cleanStars` of `9`, `0`, `11`, `"7"`, `null` | `9`, nil, nil, `7`, nil | L91 `stored whole, 1 to 10` |
| 2 | `starWords` of `9`, `2`, `1`, `10`, `null` | `4½ stars`, `1 star`, `½ star`, `5 stars`, `""` | L92 `in words` |
| 3 | `cleanStars` of `4.5`, `4.4`, `0.5`, `10.4`, `"x"`, absent, `-1` | `5`, `4`, `1`, `10`, nil, nil, nil | computed |
| 4 | `starWords` of `3`, `4`, `0`, `11` | `1½ stars`, `2 stars`, `""`, `""` | computed |
| 5 | `starWords` of `"7"`, `6.5`, `true`; `cleanStars` of `true`, `""` | `3½ stars`, `3½ stars`, `½ star`; `1`, nil | computed (JS coercion kept) |

#### 5.1.4 Dates and text (no bench group; computed)

| # | Call | Expected |
|---|---|---|
| 1 | `dayOf(NOW, cal:)` | `"2026-12-17"` |
| 2 | `storedDay` of `""`, `null`, `"2026-12-03"`, `"2026-12-04T03:00:00Z"`, `"nope"` | `""`, `""`, `"2026-12-03"`, `"2026-12-03"` (London `"2026-12-04"`), `""` |
| 3 | `isDay` of `"2026-12-03"`, `"2026-02-30"`, `"2026-2-3"`, `""`, `"2026-12-03T00:00:00Z"` | true, false, false, false, false |
| 4 | `isDay` of `"0050-01-01"`, `"0000-01-01"`, `"0100-01-01"`, `"2024-02-29"`, `"2026-02-29"` | false, false, true, true, false |
| 5 | `instantFor("2026-12-03", prev: nil)` | `"2026-12-03T20:00:00.000Z"` (London `"2026-12-03T12:00:00.000Z"`) |
| 6 | `instantFor(TODAY, prev: nil)` | `"2026-12-18T02:30:00.000Z"` (NOW itself) |
| 7 | `instantFor("2026-12-03", prev: "2026-12-03T20:00:00Z")` | `"2026-12-03T20:00:00Z"` (prev, unchanged) |
| 8 | `instantFor("2026-12-03", prev: "2026-12-04T20:00:00Z")` | `"2026-12-03T20:00:00.000Z"` |
| 9 | `instantFor("bad", prev: nil)`; `instantFor("", prev: "2026-12-03T20:00:00Z")` | nil; nil |
| 10 | `instantFor("2026-12-03", prev: "2026-12-03")` | `"2026-12-03"` (a bare prev on that day is kept) |
| 11 | `dayWords` of `"2026-12-03"`, `"2025-06-01"`, `"x"`, `"2026-01-05"` | `3 Dec`, `1 Jun 2025`, `""`, `5 Jan` |
| 12 | `monthWords` of `"2026-12"`, `"2025-12"`, `""`, `"2026"`, `"2026-1"`, `"x-y"` | `December`, `December 2025`, `""`, `""`, `January`, `""` |
| 13 | `graphemeCount` of `"abc"`, `"👍🏽"`, `"é"`, `"👨‍👩‍👧"`, nil, `"🇬🇧🇫🇷"`, `"a\u{301}"`, `"\r\n"` | 3, 1, 1, 1, 0, 2, 1, 1 |
| 14 | `authorsList` of `"A\tB\t \tC"`, `""`, `" Susanna Clarke "` | `["A","B","C"]`, `[]`, `["Susanna Clarke"]` |
| 15 | `namesText` of `[]`, `["A"]`, `["A","B"]`, `["A","B","C"]`, `["A","","B"]`, `["A","B","C","D"]` | `""`, `A`, `A and B`, `A, B and C`, `A and B`, `A, B, C and D` |

#### 5.1.5 The catalogue as the sheets read it (L95 `the catalogue as the sheets read it`)

`hit` = `{ id: "bk_1", title: "Piranesi", authors: "Susanna Clarke",
numPages: 245, publicationYear: 2020, cover: "https://i.example/c.jpg",
thumbnail: "http://insecure/t.jpg", identifiers: { hiveId: "bk_1", isbn13:
"9781526622426", goodreadsId: "50202953", junk: 1 } }`. The SPARQL rows
are the bench's four (Q1 Arrival whole; Q2 Arrival again, the same TMDB
id; Q3 `Bad` with TMDB id `abc`; Q4 `The Arrival`, TMDB `12`, IMDb
`nope`, directors `A|B`).

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `catalogBook(hit)` | `CatalogBook(hiveId: "bk_1", title: "Piranesi", authors: "Susanna Clarke", year: 2020, pages: 245, cover: "https://i.example/c.jpg", thumbnail: nil, identifiers: ["hiveId": "bk_1", "goodreadsId": "50202953", "isbn13": "9781526622426"])` | L98 `a hit: its hiveId, pages, year, an https cover only`; L99 `only the identifiers Bookhive knows` |
| 2 | `catalogBook({ title: "No id", authors: "X" })`, `catalogBook({ id: "bk_2", title: "No author" })` | nil, nil | L100 `no hiveId or no author: not offered` |
| 3 | `catalogBookLine(catalogBook(hit))` | `Susanna Clarke · 2020 · 245 pages` | L101 `its line` |
| 4 | `namesText(authorsList("A\tB\tC"))` | `A, B and C` | L102 `tab separated authors in words` |
| 5 | `CatalogService.filmQuery("say \"hi\"\n\\", limit: 12)` | contains `mwapi:search "say \"hi\" \\"`, `LIMIT 12` and `wdt:P4947`; whole: §2.8's text with `<q>` = `"say \"hi\" \\"`, `<n>` = 12 | L105 `the search is one escaped literal, films with a TMDB id` |
| 6 | `filmsFromSparql(<the four rows>)` | `[FilmWork(tmdbId: "329865", imdbId: "tt2543164", title: "Arrival", year: 2016, directors: ["Denis Villeneuve"], releaseDate: "2016-09-01T00:00:00.000Z"), FilmWork(tmdbId: "12", imdbId: nil, title: "The Arrival", year: nil, directors: ["A","B"], releaseDate: nil)]` | L117 `Wikidata rows: one per TMDB id, a bad id dropped`; L118 `a bad IMDb id is none; directors split` |
| 7 | `catalogFilmLine(<row 6's first>)` | `2016 · Denis Villeneuve` | L119 `its line` |
| 8 | `catalogBook({ title: "T", authors: "A", identifiers: { hiveId: " bk_3 " }, numPages: "300", publicationYear: 0 })` | `hiveId "bk_3"`, `pages 300`, `year nil`, `cover nil`, `thumbnail nil`, `identifiers ["hiveId": "bk_3"]` | computed |
| 9 | `catalogBook([])`; `catalogBook({ id: "b", title: "T", authors: "A", cover: "HTTPS://x", numPages: 12.5, publicationYear: "1999" })` | nil; `year 1999`, `pages nil`, `cover nil` | computed |
| 10 | `catalogBookLine` of `{ authors: "A\tB" }` (no year, no pages) | `A and B` | computed |
| 11 | `filmQuery("x", limit:)` for 0, 50, -3, default | `LIMIT 12`, `LIMIT 30`, `LIMIT 1`, `LIMIT 12` | computed |
| 12 | `filmsFromSparql(nil)`, `filmsFromSparql({})` | `[]`, `[]` | computed |
| 13 | `catalogFilmLine` of row 6's second, of `{ year: nil, directors: [] }`, of nil | `A and B`, `""`, `""` | computed |
| 14 | `catalogFilm({ tmdbId: 329865, title: " Arrival ", imdbId: " tt2543164 ", year: "2016", releaseDate: "2016-09-01", directors: [" Denis Villeneuve ", "", null] })` | `ARRIVAL` | computed |
| 15 | `catalogFilm({ tmdbId: "12a", title: "x" })`; `catalogFilm({ tmdbId: "1", title: "" })` | nil; nil | computed |
| 16 | `catalogFilm({ tmdbId: " 12 ", title: "T", imdbId: "TT1", releaseDate: "2016-9-1" })` | `tmdbId "12"`, `imdbId nil`, `releaseDate nil`, `year nil`, `directors []` | computed |

#### 5.1.6 The shelf (L124 `the shelf`)

The shelf: `book("r1", { status: "…#reading", startedAt:
"2026-12-01T12:00:00Z", bookProgress: { currentPage: 120, totalPages: 245,
updatedAt: "2026-12-16T12:00:00Z" } })`, `book("r2", { status:
"…#reading", startedAt: "2026-12-10T12:00:00Z" })`, `book("w1", {
status: "…#wantToRead", createdAt: "2026-11-01T00:00:00Z" })`,
`book("w2", { status: "…#wantToRead", createdAt: "2026-12-01T00:00:00Z"
})`, `book("f1", { status: "…#finished", finishedAt:
"2026-12-03T20:00:00Z", stars: 9 })`, `book("f2", { status: "…#finished",
finishedAt: "2025-06-01T20:00:00Z" })`, `book("a1", { status:
"…#abandoned" })`, `book("o1", { status: "…#owned" })`, `book("o2", {})`
(`…` = `buzz.bookhive.defs`).

| # | Check | Expected | From |
|---|---|---|---|
| 1 | `reading` rkeys | `["r1","r2"]` | L139 `reading: newest progress first` |
| 2 | `reading[0]` | `line "Page 120 of 245"`, `progress (120, 245)` | L140 `page of pages, and the bar` |
| 3 | `reading[1]` | `line "Started 10 Dec"`, `progress nil` | L141 `no pages yet: when it started` |
| 4 | `wantToRead` rkeys | `["w2","w1"]` | L142 `want to read: newest added first` |
| 5 | `finished` rkeys; `finishedThisYear` | `["f1","f2"]`; 1 | L143 `finished: newest first; one this year` |
| 6 | `finished[0].line`, `finished[1].line` | `Finished 3 Dec · 4½ stars`, `Finished 1 Jun 2025`; their `finished` `"2026-12-03"`, `"2025-06-01"` | L144 `a finish in words, the year when not this one` |
| 7 | `abandoned[0].line`; `other` rkeys, sorted | `Didn’t finish`; `["o1","o2"]` | L145 `didn’t finish; a shelf this app doesn’t know waits aside` |
| 8 | `total` | 9 | L146 `every record counted` |
| 9 | `reading[0]` whole | `BookRow(uri: "at://did:plc:reader/buzz.bookhive.book/r1", rkey: "r1", title: "r1", authors: "A", status: .reading, line: "Page 120 of 245", progress: (120, 245), finished: "", hiveId: "bk_r1", cover: nil)` | computed |
| 10 | `bookRow(book("a2", { status: "…#abandoned", stars: 3 })).line`; `bookRow(book("o3", { stars: 4 })).line`; `bookRow(book("f3", { status: "…#finished" })).line` | `Didn’t finish · 1½ stars`; `2 stars`; `Finished` | computed |
| 11 | `bookRow(LibraryRecord(uri: "at://x/c/zz", value: { authors: "A\tB" }))` | `rkey "zz"`, `title "Untitled"`, `authors "A and B"`, `status nil`, `line ""`, `progress nil`, `finished ""`, `hiveId ""`, `cover nil` | computed |

#### 5.1.7 Statuses and progress (no bench group; computed)

| # | Call | Expected |
|---|---|---|
| 1 | `bookStatusOf` of `{ status: "…#finished" }`, `{ status: "wantToRead" }`, `{ status: "…#owned" }`, `{}`, nil, `{ status: "x#y#reading" }`, `{ status: "reading" }` | `.finished`, `.wantToRead`, nil, nil, nil, `.reading`, `.reading` |
| 2 | `bookStatusToken` of `reading`, `x`, `finished`, `abandoned`, `wantToRead` | `buzz.bookhive.defs#reading`, nil, `buzz.bookhive.defs#finished`, `buzz.bookhive.defs#abandoned`, `buzz.bookhive.defs#wantToRead` |
| 3 | `readingProgress` of `bookProgress` `{ currentPage: 300, totalPages: 272 }`, `{ currentPage: 120, totalPages: 272 }`, `{ percent: 140 }`, `{ currentPage: 120 }`, `{ totalPages: 0, currentPage: 3, percent: 40 }`, `{ percent: -5 }`; of `{}` | `(272, 272)`, `(120, 272)`, `(100, 100)`, nil, `(40, 100)`, `(0, 100)`; nil |
| 4 | `readingLine` of `bookProgress` `{ currentPage: 120, totalPages: 245 }`, `{ currentPage: 120 }`, `{ percent: 40 }`; of `{ startedAt: "2026-12-03T20:00:00Z" }`, `{ startedAt: "2025-12-03T20:00:00Z" }`, `{}`, `bookProgress { percent: -5 }` | `Page 120 of 245`, `Page 120`, `40% read`; `Started 3 Dec`, `Started 3 Dec 2025`, `""`, `-5% read` |

#### 5.1.8 The book sheet's draft and record (L149 `the book sheet: its draft and what stops a save`, L168 `a book’s record: only what the sheet owns changes`)

`f = bookForm(nil, pages: 245)`; `reading = setBookStatus(f, "reading",
today: TODAY)`; `done = setBookStatus(reading, "finished", today:
TODAY)`.

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `f` | `BookForm(status: .wantToRead, started: "", finished: "", stars: nil, review: "", owned: false, page: "", pages: "245")` | L151 `a new book: want to read, the catalogue’s pages` |
| 2 | `reading` | `status .reading`, `started "2026-12-17"`, `finished ""` | L153 `Reading starts today` |
| 3 | `done` | `status .finished`, `started "2026-12-17"`, `finished "2026-12-17"` | L155 `Finished finishes today, keeping the start` |
| 4 | `setBookStatus(<reading, started "2026-11-01">, "reading", today:).started` | `"2026-11-01"` | L156 `a start chosen stays` |
| 5 | `setBookStatus(f, "owned", today:)` | `== f` | computed |
| 6 | `bookProblem(<reading, page "300", pages "245">, today: TODAY)` | `The page is past the last one, 245.` | L157 |
| 7 | page `"1.5"` | `The page is a whole number, 1 or more.` | L158 `a whole page` |
| 8 | `<done, started "2026-12-10", finished "2026-12-01">` | `It finishes before it starts.` | L159 |
| 9 | `<done, finished "2026-12-20">` | `The day you finished is still to come.` | L160 `not in the future` |
| 10 | `<f, status nil>` | `Choose a shelf for it.` | L161 `a shelf to choose` |
| 11 | `done` | `""` | L162 `a good one saves` |
| 12 | page `"0"`; pages `"x"` | `The page is a whole number, 1 or more.`; `The pages are a whole number, 1 or more.` | computed |
| 13 | started `"2026-13-01"`; `<done, finished "2026-12-1">` | `The day you started isn’t a date.`; `The day you finished isn’t a date.` | computed |
| 14 | started `"2026-12-18"` | `The day you started is still to come.` | computed |
| 15 | `<done, review: 15,001 × "x">`; 15,000 × `"x"` | `A review holds 15,000 characters at most.`; `""` | computed |
| 16 | `<reading, finished "2026-12-20">` (Finished is not Reading's) | `""` | computed |
| 17 | `<reading, started "2026-12-18">`, `today: nil` | `""` | computed |
| 18 | `bookProblem(nil, today: nil)` | `Choose a shelf for it.` | computed |
| 19 | `bookForm(book("x", { status: "…#reading", startedAt: "2026-11-02T18:00:00Z", bookProgress: { currentPage: 50, totalPages: 300, currentChapter: 4, updatedAt: "2026-12-01T00:00:00Z" }, stars: 6, review: "Good", owned: true }).value)` | `BookForm(status: .reading, started: "2026-11-02", finished: "", stars: 6, review: "Good", owned: true, page: "50", pages: "300")` | L165 `a record back into the sheet` |
| 20 | `bookForm(book("o", { status: "…#owned" }).value)` | `BookForm(status: nil, started: "", finished: "", stars: nil, review: "", owned: false, page: "", pages: "")` | computed |

`cat = catalogBook({ id: "bk_9", title: "Piranesi", authors: "Susanna
Clarke", numPages: 245, identifiers: { isbn13: "9781526622426" } })` =
`CatalogBook(hiveId: "bk_9", title: "Piranesi", authors: "Susanna Clarke",
year: nil, pages: 245, identifiers: ["hiveId": "bk_9", "isbn13":
"9781526622426"])`. `prev` = `{ $type: "buzz.bookhive.book", title: "T",
authors: "A", hiveId: "bk_1", createdAt: "2026-01-01T00:00:00Z", status:
"buzz.bookhive.defs#reading", startedAt: "2026-11-02T18:00:00Z",
bookProgress: { currentPage: 50, totalPages: 300, currentChapter: 4,
updatedAt: "2026-12-01T00:00:00Z" }, cover: { ref: "keep" }, hiveBookUri:
"at://x", tags: ["mine"] }`; `form = bookForm(prev)` (`reading`,
`2026-11-02`, page `50`, pages `300`). Each `bookRecord` call passes `now:
NOW, cal:`.

| # | Call | Expected (JSON) | From |
|---|---|---|---|
| 21 | `bookRecord(prev: nil, form: reading-of-bookForm(nil, pages: 245), book: cat, cover: {"$type":"blob","ref":{"$link":"bafy"}})` | `{"$type":"buzz.bookhive.book","title":"Piranesi","authors":"Susanna Clarke","hiveId":"bk_9","createdAt":"2026-12-18T02:30:00.000Z","identifiers":{"hiveId":"bk_9","isbn13":"9781526622426"},"cover":{"$type":"blob","ref":{"$link":"bafy"}},"status":"buzz.bookhive.defs#reading","startedAt":"2026-12-18T02:30:00.000Z","bookProgress":{"totalPages":245,"updatedAt":"2026-12-18T02:30:00.000Z"}}` | L171 to L174 (`a new book: the catalogue’s, made now`; `reading, started now, its cover`; `its identifiers; nothing it wasn’t given`; `the pages from the catalogue`) |
| 22 | `bookRecord(prev:, form:)` | `prev` exactly | L179 `nothing changed: the start and the progress stay exactly as stored`; L180 `fields this app doesn’t own are kept` |
| 23 | `form` with page `"80"` | `prev` with `bookProgress {"currentPage":80,"totalPages":300,"currentChapter":4,"updatedAt":"2026-12-18T02:30:00.000Z","percent":27}` | L182 `a page read: progress, percent, the chapter kept` |
| 24 | `setBookStatus(form, "finished")`, stars 9, review `"  Loved it  "`, owned true | `prev` with `status "buzz.bookhive.defs#finished"`, `finishedAt "2026-12-18T02:30:00.000Z"`, `stars 9`, `review "Loved it"`, `owned true`; `startedAt` `"2026-11-02T18:00:00Z"` | L184 `finished today with stars, a review and a copy`; L185 `the start stays` |
| 25 | `setBookStatus(form, "finished")` with finished `"2026-12-03"` | `finishedAt "2026-12-03T20:00:00.000Z"` (London `…T12:00:00.000Z`); `storedDay(finishedAt) == "2026-12-03"` | L187 `a past finish reads back as that day` |
| 26 | `prev` + `stars 6, review "x", owned true`; form with stars nil, review `""`, owned false | no `stars`, no `review`, `owned false` | L189 `stars and a review cleared go; a copy no longer owned says so` |
| 27 | `prev` with status finished and `finishedAt "2026-03-01T12:00:00Z"`; form status `.reading` | `finishedAt "2026-03-01T12:00:00Z"`, `status "buzz.bookhive.defs#reading"` | L191 `read again: the old finish stays as it was` |
| 28 | `findBook([book("a"), book("b")], hiveId: "bk_b")?.uri`; `findBook([], hiveId: "bk_b")`; `findBook([book("a")], hiveId: "")` | ends `/b`; nil; nil | L192 `a catalogue book already on your shelf is found by its hiveId`; computed |
| 29 | `bookRecord(prev: nil, form: bookForm(nil), book: cat)` | `{"$type":"buzz.bookhive.book","title":"Piranesi","authors":"Susanna Clarke","hiveId":"bk_9","createdAt":"2026-12-18T02:30:00.000Z","identifiers":{"hiveId":"bk_9","isbn13":"9781526622426"},"status":"buzz.bookhive.defs#wantToRead"}` | computed |
| 30 | `form` with started `""` | `prev` without `startedAt` | computed |
| 31 | `form` with page `""` and pages `""` | `prev` with `bookProgress {"currentChapter":4,"updatedAt":"2026-12-18T02:30:00.000Z"}` | computed |

#### 5.1.9 The diary and the watchlist (L200 `the diary and the watchlist`)

Logs: `rec(log, "l1", { creativeWorkType: "movie", identifiers: { tmdbId:
"1" }, title: "One", experiencedOn: "2026-12-15", rating: 8, reviewUri:
"at://did:plc:reader/social.popfeed.feed.review/v1", releaseDate:
"2001-01-01T00:00:00.000Z", mainCredit: "D" })`, `l2` (`Two`, `2026-11-30`,
`isRevisit: true`, tmdb `2`), `l3` (`tv_show`, `Show`, `2026-12-16`),
`l4` (`Old`, `2025-12-31`, tmdb `4`); reviews `[rec(review, "v1", {
rating: 8, text: "Yes", identifiers: { tmdbId: "1" } })]`. Items: `i1`
(movie, tmdb `7`, `Seven`, in WATCHLIST, added `2026-12-01T00:00:00Z`),
`i2` (tmdb `8`, `Eight`, WATCHLIST, `2026-12-05T00:00:00Z`), `i3` (tmdb
`9`, `Nine`, WATCHED, `2026-12-05T00:00:00Z`), `i4` (`book`, `Book`,
WATCHLIST, `2026-12-06T00:00:00Z`).

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `filmDiary(logs:, reviews:, now: NOW, cal:)`: `total`; the month labels | 3; `["December","November","December 2025"]` (months `2026-12`, `2026-11`, `2025-12`) | L209 `films only, by month, newest first` |
| 2 | its first row | `FilmDiaryRow(uri: "at://did:plc:reader/social.popfeed.feed.log/l1", rkey: "l1", title: "One", day: "2026-12-15", dayWords: "15 Dec", line: "2001 · D", stars: 8, revisit: false, reviewed: true, poster: nil, posterUrl: nil)` | L211 `a row: the day, stars, a written review, year and director` |
| 3 | November's row; December 2025's | `l2`, `30 Nov`, `line ""`, `stars nil`, `revisit true`, `reviewed false`; `l4`, `31 Dec 2025` | L212 `seen before`; computed |
| 4 | `filmWatchlist(items:, lists: [WATCHLIST, WATCHED])` titles | `["Eight","Seven"]`; row 0 `film` = `FilmWork(tmdbId: "8", imdbId: nil, title: "Eight", year: nil, directors: [], releaseDate: nil, poster: nil)`, `line ""` | L220 `the watchlist: films in Movie Watchlist, newest first`; computed |
| 5 | `watchlistItemFor(items:, lists: [WATCHLIST], film: <tmdb 7>)?.uri`; `watchedItemFor(items:, lists: [WATCHED], film: <tmdb 9>)?.uri` | ends `/i1`; ends `/i3` | L221 `an item found by its film` |
| 6 | `watchlistItemFor(items:, lists: [WATCHLIST], film: <tmdb 9>)` | nil | computed |
| 7 | `watchlistItemFor(items: [rec(listItem, "iz", { creativeWorkType: "movie", identifiers: { tmdbId: "5" }, listType: "movie_watchlist" })], lists: [], film: <tmdb 5>)?.uri` | ends `/iz` (by its own `listType`, no list read) | computed |
| 8 | `systemList([WATCHLIST, older], listType: "movie_watchlist")` with `older = rec(list, "wl0", { listType: "movie_watchlist", createdAt: "2025-01-01T00:00:00Z" })`; `systemList([], …)` | `older`; nil | L223 `two lists of a type: the oldest`; computed |

#### 5.1.10 Films' works and reviews (no bench group; computed)

| # | Call | Expected |
|---|---|---|
| 1 | `sameWork(.of({ identifiers: { tmdbId: 1 } }), .of(<a film tmdb "1">))` | true |
| 2 | `{ identifiers: { imdbId: "tt1" } }` vs `{ identifiers: { tmdbId: "2", imdbId: "tt1" } }` | true |
| 3 | `{ identifiers: { tmdbId: "1", imdbId: "tt1" } }` vs `{ identifiers: { tmdbId: "2", imdbId: "tt1" } }` | false |
| 4 | `{}` vs `{}`; nil vs `{ tmdbId: "1" }` | false; false |
| 5 | `.of(filmFromRecord({ identifiers: { imdbId: "tt1" } }))` vs `.of({ identifiers: { imdbId: "tt1" } })` | false (the film has no tmdbId, so no ids) |
| 6 | `.of({ tmdbId: "5" })` (a top-level id) vs `.of({ identifiers: { tmdbId: 5 } })` | true |
| 7 | `filmIdentifiers(<tmdb "329865", imdb "tt2543164">)`; `filmIdentifiers(<tmdb "", imdb nil>)` | `{"tmdbId":"329865","imdbId":"tt2543164"}`; `{}` |
| 8 | `filmFromRecord({ creativeWorkType: "movie", identifiers: { tmdbId: 329865 }, title: "Arrival", releaseDate: "2016-11-11", mainCredit: " Denis Villeneuve " })` | `FilmWork(tmdbId: "329865", imdbId: nil, title: "Arrival", year: 2016, directors: ["Denis Villeneuve"], releaseDate: "2016-11-11", poster: nil)` |
| 9 | `filmFromRecord({})`; `filmFromRecord(nil)` | `FilmWork(tmdbId: "", imdbId: nil, title: "Untitled", year: nil, directors: [], releaseDate: nil, poster: nil)`; nil |
| 10 | `filmFromRecord({ identifiers: { tmdbId: 7, imdbId: "tt7" }, releaseDate: "1999-01-01T00:00:00Z", title: "" })` | `tmdbId "7"`, `imdbId "tt7"`, `title "Untitled"`, `year 1999`, `releaseDate "1999-01-01T00:00:00Z"` |
| 11 | `reviewFor(rlog, reviews: [r8, r9])` with `rlog = { uri: "at://d/social.popfeed.feed.log/lg", value: { reviewUri: "at://d/social.popfeed.feed.review/9" } }`, `r8 = { uri: "at://d/social.popfeed.feed.review/8", value: { logUri: "at://d/social.popfeed.feed.log/lg" } }`, `r9 = { uri: "at://d/social.popfeed.feed.review/9", value: {} }` | `r9` (the log's own `reviewUri` first; r8 names the log) |
| 12 | `reviewFor(<rlog without reviewUri>, reviews: [r8])`; `reviewFor(rlog, reviews: [r9, r8])` | `r8`; `r9` |
| 13 | `reviewFor(nil, reviews: [r8])`; `reviewFor(<uri "x", value {}>, reviews: [r9])` | nil; nil |

#### 5.1.11 The film sheet's draft (L226 `the film sheet: its draft and what stops a save`)

`ff = filmForm(today: TODAY)`.

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `ff` | `FilmForm(status: .watched, day: "2026-12-17", stars: nil, review: "", spoilers: false, revisit: false, unwatchlist: true)` | L228 `a new film: watched today` |
| 2 | `filmForm(onWatchlist: true, today: TODAY).status` | `.watchlist` | L229 `one on your watchlist starts there` |
| 3 | `filmProblem(<ff, review "Great">, today:)` | `Give it stars to keep a review: Popfeed keeps a review with its stars.` | L230 `a review needs stars, said why` |
| 4 | `<ff, day "2026-12-18">` | `That day is still to come.` | L231 `not tomorrow` |
| 5 | `<ff, stars 7, review "Great">` | `""` | L232 `a good one saves` |
| 6 | `<ff, status .watchlist, day "">` | `""` | L233 `want to watch needs no day` |
| 7 | `<ff, status nil>`; `filmProblem(nil, today: nil)` | `Choose watched or want to watch.` both | computed |
| 8 | `<ff, day "">` | `Choose the day you watched it.` | computed |
| 9 | `<ff, stars 7, review: 15,001 × "x">` | `A review holds 15,000 characters at most.` | computed |
| 10 | `<ff, review "   ">` (no stars) | `""` (a blank review is none) | computed |
| 11 | `filmForm(log: l1, review: v1, onWatchlist: true, today:)` | `status .watched`, `day "2026-12-15"`, `stars 8`, `review "Yes"`, the rest as `ff` | computed |
| 12 | `filmForm(today: nil)` | `day ""`, `status .watched` | computed |
| 13 | `listRecord(.watched, now: NOW)`; `listRecord(.watchlist, now: NOW)` | `{"$type":"social.popfeed.feed.list","name":"Watched Movies","listType":"watched_movies","description":"A list of movies I have watched","ordered":false,"tags":[],"createdAt":"2026-12-18T02:30:00.000Z"}`; `{"$type":"social.popfeed.feed.list","name":"Movie Watchlist","listType":"movie_watchlist","description":"A list of movies I want to watch","ordered":false,"tags":[],"createdAt":"2026-12-18T02:30:00.000Z"}` | computed |

#### 5.1.12 A film's writes, in order (L236 `a film’s writes, in order`)

`tid` reset to 0 here. `queued = rec(listItem, "q1", { creativeWorkType:
"movie", identifiers: { tmdbId: "329865" }, title: "Arrival", listUri:
WATCHLIST.uri, listType: "movie_watchlist", addedAt:
"2026-11-01T00:00:00Z", posterUrl: "https://keep" })`; `state =
FilmState(did: DID, items: [queued], lists: [WATCHLIST])`; `form = <ff,
stars 9, review "Big", spoilers true>`. Every call passes `now: NOW, tid:`.
`L`, `R`, `I`, `Li` below stand for `social.popfeed.feed.log`, `…review`,
`…listItem`, `…list`; `W` for `{"creativeWorkType":"movie","identifiers":{"tmdbId":"329865","imdbId":"tt2543164"},"title":"Arrival","mainCredit":"Denis Villeneuve","mainCreditRole":"director","releaseDate":"2016-09-01T00:00:00.000Z"}`
(ARRIVAL's work fields); `T` for `"2026-12-18T02:30:00.000Z"`.

| # | Call | Expected ops (in order) | From |
|---|---|---|---|
| 1 | `planFilmSave(state, form:, film: ARRIVAL)` | `create R 3tid000000002` `W + {"$type":R,"rating":9,"createdAt":T,"logUri":"at://did:plc:reader/social.popfeed.feed.log/3tid000000001","isRevisit":false,"text":"Big","containsSpoilers":true}`; `create L 3tid000000001` `W + {"$type":L,"experiencedOn":"2026-12-17","isRevisit":false,"createdAt":T,"rating":9,"reviewUri":"at://did:plc:reader/social.popfeed.feed.review/3tid000000002"}`; `create Li 3tid000000003` `listRecord(.watched)`; `put I q1` `{"$type":I,"creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","listUri":"at://did:plc:reader/social.popfeed.feed.list/3tid000000003","listType":"watched_movies","addedAt":"2026-11-01T00:00:00Z","posterUrl":"https://keep","completedAt":T,"sourceLogUri":"at://did:plc:reader/social.popfeed.feed.log/3tid000000001"}` swap `cid-q1` | L244 `review, log, the Watched list, the item moved`; L246 `each names the other`; L247 `the log: a movie, the day, the stars, its ids, its director`; L248 `the review: stars, text, spoilers`; L249 `the Watched Movies list, as Popfeed names it`; L250 `the item moved, everything else kept, naming the log` |
| 2 | `planFilmSave(<state, lists [WATCHLIST, WATCHED]>, form: <ff, unwatchlist false>, film: ARRIVAL)` | `create L 3tid000000004` `W + {"$type":L,"experiencedOn":"2026-12-17","isRevisit":false,"createdAt":T}` (no `rating`, no `reviewUri`); `create I 3tid000000005` `{"$type":I} + W + {"listUri":"at://did:plc:reader/social.popfeed.feed.list/wd","listType":"watched_movies","addedAt":T,"completedAt":T,"sourceLogUri":"at://did:plc:reader/social.popfeed.feed.log/3tid000000004"}` | L254 `no stars: no review; kept on the watchlist: a new Watched item`; L255 `no stars on the log` |
| 3 | `seen = rec(listItem, "s1", { creativeWorkType: "movie", identifiers: { tmdbId: "329865" }, listUri: WATCHED.uri, addedAt: "2025-01-01T00:00:00Z" })`; `planFilmSave(FilmState(did:, items: [seen], lists: [WATCHED]), form: <ff, revisit true>, film: ARRIVAL)` | `create L 3tid000000006` `W + {"$type":L,"experiencedOn":"2026-12-17","isRevisit":true,"createdAt":T}` only | L260 `a film seen again: one log, its first Watched item left alone` |
| 4 | `planFilmSave(FilmState(did:), form: <ff, status .watchlist>, film: ARRIVAL)` | `create Li 3tid000000007` `listRecord(.watchlist)`; `create I 3tid000000008` `{"$type":I} + W + {"listUri":"at://did:plc:reader/social.popfeed.feed.list/3tid000000007","listType":"movie_watchlist","addedAt":T}` | L264 `want to watch: Movie Watchlist made, the film in it` |
| 5 | `planFilmSave(state, form: <form, status .watchlist>, film: ARRIVAL)` | `[]` (no `tid` taken) | L265 `already on it: nothing` |
| 6 | `oldReview = rec(review, "rv", { creativeWorkType: "movie", identifiers: { tmdbId: "329865" }, rating: 6, text: "Ok", createdAt: "2026-12-01T00:00:00Z", facets: [], tags: ["x"] })`; `oldLog = rec(log, "lg", { creativeWorkType: "movie", identifiers: { tmdbId: "329865" }, title: "Arrival", experiencedOn: "2026-12-01", rating: 6, reviewUri: oldReview.uri, createdAt: "2026-12-01T00:00:00Z", poster: { ref: "p" }, genres: ["Sci-Fi"] })`; `st = FilmState(did:, logs: [oldLog], reviews: [oldReview])`; `filmForm(log: oldLog, review: oldReview, today:)`; `filmFromRecord(oldLog.value)` | `status .watched`, `day "2026-12-01"`, `stars 6`, `review "Ok"`; `FilmWork(tmdbId: "329865", imdbId: nil, title: "Arrival", year: nil, directors: [], releaseDate: nil, poster: {"ref":"p"})` | computed |
| 7 | `planFilmSave(st, form: <that form, stars 8, day "2026-12-02">, film: <row 6's>, log: oldLog)` | `put R rv` `{"$type":R,"creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"rating":8,"text":"Ok","createdAt":"2026-12-01T00:00:00Z","facets":[],"tags":["x"],"logUri":"at://did:plc:reader/social.popfeed.feed.log/lg","isRevisit":false,"containsSpoilers":false}` swap `cid-rv`; `put L lg` `{"$type":L,"creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","experiencedOn":"2026-12-02","rating":8,"reviewUri":"at://did:plc:reader/social.popfeed.feed.review/rv","createdAt":"2026-12-01T00:00:00Z","poster":{"ref":"p"},"genres":["Sci-Fi"],"isRevisit":false,"updatedAt":T}` swap `cid-lg` | L272 `an edit: the review and the log put over the versions read`; L273 `the log: the new day and stars, its poster and genres kept`; L274 `the review: text and tags kept, made when it was` |
| 8 | the same form with stars nil, review `""` | `put L lg` `{"$type":L,"creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","experiencedOn":"2026-12-01","createdAt":"2026-12-01T00:00:00Z","poster":{"ref":"p"},"genres":["Sci-Fi"],"isRevisit":false,"updatedAt":T}` swap `cid-lg`; `delete R rv` swap `cid-rv` | L276 `stars cleared: the log first, then the review goes` |
| 9 | `st` with its log's `rating` and `reviewUri` gone and no reviews; form `filmForm(log: oldLog, today:)` with stars 7; `log:` oldLog without `reviewUri` | `create R 3tid000000009` `{"creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","genres":["Sci-Fi"],"$type":R,"rating":7,"createdAt":T,"logUri":"at://did:plc:reader/social.popfeed.feed.log/lg","isRevisit":false,"containsSpoilers":false}`; `put L lg` `{"$type":L,"creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","experiencedOn":"2026-12-01","rating":7,"reviewUri":"at://did:plc:reader/social.popfeed.feed.review/3tid000000009","createdAt":"2026-12-01T00:00:00Z","poster":{"ref":"p"},"genres":["Sci-Fi"],"isRevisit":false,"updatedAt":T}` swap `cid-lg` | L278 `stars added later: a review with the log’s own work fields` |
| 10 | `planFilmSave(st, form: <filmForm(log: oldLog), status .watchlist>, film:, log: oldLog)` | `[]` | computed |
| 11 | `watchedByIt = rec(listItem, "wi", { creativeWorkType: "movie", identifiers: { tmdbId: "329865" }, listUri: WATCHED.uri, sourceLogUri: oldLog.uri })`; `planFilmDelete(<st, items [watchedByIt], lists [WATCHED]>, log: oldLog)` | `delete R rv` swap `cid-rv`; `delete L lg` swap `cid-lg`; `delete I wi` swap `cid-wi` | L283 `delete: review, log, its Watched item` |
| 12 | the same with `logs [oldLog, rec(log, "lg2", { creativeWorkType: "movie", identifiers: { tmdbId: "329865" }, experiencedOn: "2026-10-01" })]` | 2 ops (`delete R rv`, `delete L lg`) | L285 `seen on another day too: the Watched item stays` |
| 13 | `planFilmDelete(st, log: nil)` | `[]` | computed |
| 14 | `planUnwatchlist(FilmState(did:, items: [queued], lists: [WATCHLIST]), film: ARRIVAL)`; with no items and no lists | `delete I q1` swap `cid-q1`; `[]` | L286 `off the watchlist: its item goes`; computed |
| 15 | `planFilmSave(FilmState(did:, items: [seen, queued], lists: [WATCHED, WATCHLIST]), form: ff, film: ARRIVAL)` | `create L 3tid000000010` `W + {"$type":L,"experiencedOn":"2026-12-17","isRevisit":false,"createdAt":T}`; `delete I q1` swap `cid-q1` | computed |

#### 5.1.13 Running a plan's model half

L289 (`running a plan: in order, a failure undoes this run’s creates`)
runs `runOps`; its rows are `LibraryServiceTests`' (§5.3).

#### 5.1.14 The head with no goal (L325 `the head with no goal: this year, this month`)

`entries` = values `{ date: "2026-12-03", value: 1 }`, `{ "2026-12-10", 2
}`, `{ "2026-03-01", 1 }`, `{ "2025-12-31", 4 }` (as `EntryRef`s).

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `libraryHero(BOOKS, entries:)` | `LibraryHero(label: "This year", value: "4", unit: "books", note: "3 this month.")` | L333 `4 books this year, 3 this month` |
| 2 | `libraryHero(FILMS, entries: [])`; `libraryHero(FILMS, entries: [{ "2026-03-01", 1 }])` | `("This year", "0", "films", "Nothing watched yet.")`; `("This year", "1", "film", "None watched this month.")` | L334 `nothing yet; 1 film` |
| 3 | `libraryHero(BOOKS, entries: [{ "2026-03-01", 1 }])` | `("This year", "1", "book", "None finished this month.")` | L335 `none this month` |
| 4 | `libraryHero(<number, no connection>, entries: [])`; `libraryApp(FILMS)` | nil; `"Popfeed"` | L336 `only a library tracker; its app` |
| 5 | `libraryHero(BOOKS, entries: [{ "2026-12-03", 0 }])` | `("This year", "0", "books", "Nothing finished yet.")` (a zero never counts) | computed |

#### 5.1.15 The row and the tile (L360 `the row, the tile and the one tap read as the head does: this year, by hand`)

`read` = values `{ date: "2025-11-02", value: 1, auto: true }`, `{
"2026-10-07", 1, auto }`, `{ "2026-12-03", 1, auto }`. L360's `books` and
`films` are BOOKS and FILMS with `visibility: "public"`.

| # | Call | Expected | From |
|---|---|---|---|
| 1 | `libraryRowWords(books, entries: read)` | `2 books this year` | L365 `the row: this year’s count` |
| 2 | `libraryRowWords(books, entries: [<2026-03-01>])` | `1 book this year` | L366 `one book` |
| 3 | `libraryRowWords(films, entries: [<2025-06-01>])` | `None watched this year` | L367 `only last year’s` |
| 4 | `libraryRowWords(books, entries: [])` | `Nothing finished yet` | L368 `none at all` |
| 5 | `libraryRowWords(films, entries: [])`; `libraryRowWords(<number, no connection>, entries: [])` | `Nothing watched yet`; `""` | computed |
| 6 | `libraryRowWords(<books with goal reach sum 24 yearly>, entries: read)` | `2 books this year` (the goal's reading is 05's: §5.6 row 8) | L380 `a goal’s row is the goal’s reading` |
| 7 | `libraryTile(books, entries: read)` | `LibraryTile(value: "2", unit: "books this year", note: "1 this month", summary: "Books, 2 books this year. 1 this month.")` | L376 to L377 (through `tileModel`) |
| 8 | `libraryTile(FILMS, entries: [])` | `("0", "films this year", "Nothing watched yet", "Films, 0 films this year. Nothing watched yet.")` | computed |
| 9 | `libraryTile(<number, Films' connection, no name>, entries: [<2026-12-01>])` | `("1", "film this year", "1 this month", "Untitled, 1 film this year. 1 this month.")` | computed |
| 10 | `libraryTile(<number, no connection>, entries: [])` | nil | computed |

#### 5.1.16 Access and the count (L339 `access: the write grants each library asks for`; L345 `the count after a read: record values, never whole rows`)

| # | Check | Expected | From |
|---|---|---|---|
| 1 | `Library.films.collections` | `["social.popfeed.feed.log","social.popfeed.feed.review","social.popfeed.feed.listItem","social.popfeed.feed.list"]` | L342 `Films writes the diary, reviews and lists` |
| 2 | `Library.books.collections` | `["buzz.bookhive.book"]` | computed |
| 3 | `Connections.deriveEntries(<rows' values: finished 2026-10-07T19:00:00.000Z; reading started 2026-10-01T19:00:00.000Z>, connection: <Books'> (§5.1.2's `ConnectionConfig`), scale: 0)` | `[{ date: "2026-10-07", value: 1 }]` | L356 `the values count the finished book on its day` |
| 4 | the same over the whole rows (`{ uri, value }` objects) | `[]` | L357 `whole rows would count nothing (so the sync would take every day away)` |

L341 (`Bookhive granted, Popfeed not`, `grantAllowsWrite`) is 03's (03 §5.2 row 30, and 03
§5.17's `hasWriteAccess` list rows). L349's source check (`syncLibraryCount hands the sync the values of the rows the page read`) (the web's
`syncLibraryCount` maps rows to values) is 02's: its Swift form is that
`LibraryRecord.json` is `{uri, cid, value}` and 02's `syncLibraryCount`
reads an item with a truthy `value` and `uri` as its value (02 §5.20);
§5.4 row 3 pins what the store hands it.

#### 5.1.17 Words (L393 `words: sentence case, no em dash`)

| # | Check | Expected | From |
|---|---|---|---|
| 1 | the words: each `BookStatus`'s `label` and `heading`; `bookProblem(BookForm(status: nil), today: nil)`; `filmProblem(<watched, day TODAY, review "x">, today: nil)`; `libraryHero(BOOKS, entries: []).note`; `libraryRowWords(BOOKS, entries: [])`; `libraryTile(BOOKS, entries: []).note` | `Reading`, `Reading now`, `Want to read`, `Want to read`, `Finished`, `Finished`, `Didn’t finish`, `Didn’t finish`, `Choose a shelf for it.`, `Give it stars to keep a review: Popfeed keeps a review with its stars.`, `Nothing finished yet.`, `Nothing finished yet`, `Nothing finished yet` | computed (the list L394 builds) |
| 2 | none holds U+2014 | true | L402 `no em dash` |
| 3 | each starts with `A`…`Z`, `½` or a digit | true | L403 `each starts with a capital` |
| 4 | `LibraryWords` for both libraries, every field (§2.1's table) | none holds U+2014; each starts with a capital | computed (the same rule over the table) |

### 5.2 `CatalogServiceTests` (`Tests/TrackerKitTests/Services/CatalogServiceTests.swift`)

A fake `HTTPTransport` records each request and answers as the row says.
`AppConfig` with Bookhive `https://bookhive.buzz` and Wikidata
`https://query.wikidata.org/sparql`. Computed (svc.mjs); no bench group
(L95 covers `filmQuery` and `filmsFromSparql`, §5.1.5).

| # | Call, answer | Expected |
|---|---|---|
| 1 | `searchBooks("  Piranesi  ")`, 200 `{ books: [{ id: "bk_1", title: "Piranesi", authors: "Susanna Clarke" }, <the same again>, { id: "bk_2", title: "No author" }, { id: "bk_3", title: "Jonathan Strange", authors: "Susanna Clarke" }] }` | hiveIds `["bk_1","bk_3"]`; one GET `https://bookhive.buzz/xrpc/buzz.bookhive.searchBooks?q=Piranesi&limit=12`, no headers beyond the transport's |
| 2 | `searchBooks(" a ")` | `[]`, no request |
| 3 | `searchBooks("978-1 526&x")` | GET `https://bookhive.buzz/xrpc/buzz.bookhive.searchBooks?q=978-1+526%26x&limit=12` |
| 4 | `searchBooks("Piranesi")`, 200 `{ books: "nope" }` | `[]` |
| 5 | `searchBooks("Piranesi")`, 503 | throws `HTTPStatusError(status: 503, message: "Search failed (503)")` |
| 6 | `searchFilms("Arrival 2016")`, 200 `{ results: { bindings: [] } }` | `[]`; one GET whose URL starts `https://query.wikidata.org/sparql?query=SELECT+%3Fitem+%3Ftitle+%3Ftmdb+%28SAMPL` and ends `ORDER+BY+%3Frank%0ALIMIT+12&format=json`; its query items are `query` then `format`; `query` decodes to `filmQuery("Arrival 2016", limit: 12)`; header `Accept: application/sparql-results+json` |
| 7 | `searchFilms("x")` | `[]`, no request |
| 8 | the calling task cancelled while the transport waits | throws a cancellation; nothing returned |

### 5.3 `LibraryServiceTests` (`Tests/TrackerKitTests/Services/LibraryServiceTests.swift`)

A fake `RepoAgent` records each `procedure` and `query` call. For `run`:
create answers `{ uri: "at://did:plc:reader/<collection>/<rkey>", cid:
"c" }`, put answers the same with cid `c2`, delete answers `{}`, unless
the row says it throws. The ops are `[create a.b.c r1, create a.b.c r2,
put a.b.c r3 swap "old"]` unless said. A call is written `create r1`,
`put r3 old` (the `swapRecord` sent), `delete r2 -` (no `swapRecord`).

| # | Run | Expected | From |
|---|---|---|---|
| 1 | no failure | calls `create r1`, `create r2`, `put r3 old`; `.ok(written:)` with `(create, at://did:plc:reader/a.b.c/r1, "c")`, `(create, …/r2, "c")`, `(put, …/r3, "c2")` | L319 `in order, the put naming the version it replaces` |
| 2 | the third call (the put) throws `XRPCError` code `InvalidSwap` | calls `create r1`, `create r2`, `put r3 old`, `delete r2 -`, `delete r1 -`; `.failed(error.code "InvalidSwap", done 0)` | L322 `the put refused: the two creates undone, newest first` |
| 3 | the put throws `SCOPE_MISSING` | as row 2, code `SCOPE_MISSING` | computed |
| 4 | the first create throws `InvalidSwap` | calls `create r1`; `.failed(InvalidSwap, done 0)` | computed |
| 5 | the second create throws | calls `create r1`, `create r2`, `delete r1 -`; done 0 | computed |
| 6 | ops `[put p1 swap s1, create r1, delete d1 swap s2]`, the delete throws `InvalidSwap` | calls `put p1 s1`, `create r1`, `delete d1 s2`, `delete r1 -`; `.failed(InvalidSwap, done 1)` | computed |
| 7 | as row 3, and each undo delete throws too | the same calls and result (an undo's failure ignored) | computed |
| 8 | ops `[create r1, delete d1, put p1]`, the create and the delete answering `{}` | `.ok` with `(create, at://did:plc:reader/a.b.c/r1, nil)`, `(delete, …/d1, nil)`, `(put, …/p1, "c2")` (the fake's put still answers its cid); a put answering `{}` gives `(put, …/p1, nil)` (from the rule) | computed |
| 9 | `[]` | `.ok(written: [])`, no call | computed |
| 10 | a create's input | `{ repo: "did:plc:reader", collection, rkey, record }` through `com.atproto.repo.createRecord`; a put's adds `swapRecord` only when `swap` is non-empty; a delete's `{ repo, collection, rkey, swapRecord? }` | computed |

`listAll` (the fake's `query("com.atproto.repo.listRecords", …)` answers
the pages in turn; `recs(n, from)` = n rows `{ uri:
"at://did:plc:reader/a.b.c/<i>", cid: <i odd ? "c<i>" : absent>, value: {
i } }`):

| # | Pages | Expected |
|---|---|---|
| 11 | one: `recs(2)` plus `{ uri: "x" }`, `{ value: {} }`, `null`; cursor `c1` | one query with params `repo did:plc:reader`, `collection a.b.c`, `limit 100` (no cursor); records `(…/0, nil, {i:0})`, `(…/1, "c1", {i:1})`; `capped` false |
| 12 | `recs(100)` cursor `c1`, `recs(100, 100)` cursor `c2`, `recs(3, 200)` cursor `c3` | three queries, the second with `cursor c1`, the third `cursor c2`; 203 records; `capped` false |
| 13 | `recs(100)` cursor `c1`, `recs(100, 100)` cursor `""` | two queries; 200; false |
| 14 | `maxPages: 2`, two full pages with cursors | two queries; 200; `capped` true |
| 15 | `recs(100)` cursor `c1`, then a throw `boom` | throws (`boom`); nothing returned |
| 16 | one answer `{}` | `LibraryList(records: [], capped: false)` |
| 17 | `LibraryService.maxPages`, `pageSize` | 40, 100 |
| 18 | `listCollections(["x.a", "x.b"])`, each one row with no cid | `["x.a": ([…/x.a/1, nil, {}], false), "x.b": ([…/x.b/1, nil, {}], false)]` |

`uploadCover` (a fake transport for the GET; the fake agent's
`uploadBlob(bytes, encoding:)` answers `{ blob: { $type: "blob", ref: {
$link: "bafy" }, mimeType: <encoding>, size: <bytes.count> } }`):

| # | GET answer | Expected |
|---|---|---|
| 19 | `https://c/x.jpg`, 200, `content-type: image/jpeg`, 1,000 bytes | `{"$type":"blob","ref":{"$link":"bafy"},"mimeType":"image/jpeg","size":1000}` |
| 20 | `image/png`, 950,000 bytes | the blob, `size 950000` |
| 21 | `image/png`, 950,001 bytes; `image/gif`; status 404 | nil; nil; nil |
| 22 | url `http://c/x.jpg`; url nil or `""`; the GET throws | nil, no GET; nil; nil |
| 23 | `content-type: image/jpeg; charset=binary` | nil (computed from the rule; the web's `Blob.type` keeps the parameter) |

`LibraryWriteWords.words(code:app:online:)` (computed):

| # | Code, app, online | Words |
|---|---|---|
| 24 | `InvalidSwap`, Popfeed, true | `It changed in Popfeed while this was open. Close it and try again.` |
| 25 | `SCOPE_MISSING`, Popfeed, true | `Let Ethogram save to Popfeed first.` |
| 26 | `FRONTEND_SESSION_INVALID`; `OAUTH_SESSION_MISSING` | `Sign in again first, then try once more.` |
| 27 | `Other`, true; nil, true (Bookhive) | `That didn’t save. Check your connection and try again.` |
| 28 | `Other`, false | `You’re offline. This needs a connection.` |

### 5.4 `LibraryStoreTests` (`Tests/TrackerKitTests/Store/LibraryStoreTests.swift`)

A fake environment: `account` returns `LibraryAccount(did:
"did:plc:a", agent: <unused>)` or nil; `online` a flag; `list` records
each call's collections and answers when the test releases it (held
reads); `run` records the ops; `trackers` a list; `count` records `(uri,
records.count, capped)`; `now` a fixed date. Rows 1 to 12 are the web's
behaviour (computed: `libraryStore.js` at `7ad3c23` over stubs, scratch
`storeharness/`); rows 13 to 18 are the port's (the faults fixed, and 02's
design rows).

Books' records answered: `a` and `b`, both `{ status:
"buzz.bookhive.defs#finished", finishedAt: "2026-12-01T12:00:00Z" }`, cid
`c`. Trackers: `b1` (Books), `b2` (Books, archived), `b3` (Books, in the
personal space), `f1` (Films).

| # | Steps | Expected |
|---|---|---|
| 1 | `load(.books)`, then released | one `list` call with `["buzz.bookhive.book"]`; while held, the entry `{ status: loading, refreshing: true, error: nil }`; after: `status ready`, records `["buzz.bookhive.book": [a, b]]`, `capped false`, `error nil`, `loadedAt` the fake's now, `refreshing false` |
| 2 | (row 1) the counts | exactly `(b1, 2, false)`: `b2` (archived), `b3` (space) and `f1` (Films) not counted |
| 3 | (row 1) what `count` was handed | the records as `.object(["uri", "cid", "value"])`, in the read's order |
| 4 | `load(.books)` again, not forced | the same entry; no `list` call |
| 5 | `load(.books, force: true)`, answered with `[a]` and `capped` true | `status ready`, records `[a]`, `capped true` |
| 6 | `load(.books, force: true)`, the read throws `XRPCError(code: "X", message: "boom")` | `status ready` (records kept), `error` code `X`, `refreshing false`, `loadedAt` unchanged |
| 7 | `load(.films)`, the read throws `net`, online | one `list` call with Films' four collections in §2.1's order; then `{ status: error, records: nil, capped: false, error: net, loadedAt: nil, refreshing: false }` |
| 8 | offline, `load(.films)` (after row 7) | no `list` call; `status offline`, `error` still `net` |
| 9 | offline, `load(.books, force: true)` (after row 6) | no `list` call; `status ready` |
| 10 | online at the start, the read fails while `online()` answers false | `status offline` |
| 11 | signed out: `save(.books, ops: [x])`; `load(.books)`; `entry(.books)` | `.failed(code "OAUTH_SESSION_MISSING", message "Signed out", done 0)`, no `run`; nil, no `list`; `.empty` |
| 12 | `save(.books, ops: [])`; `save(.books, ops: [x])`, `run` answering `.ok([])` | `.ok(written: [])`, no `run`, no `list`; `run` once with `[x]`, then one forced `list`, then `.ok(written: [])` |
| 13 | port (fault 1): a read held; `load(.books, force: true)` | a SECOND `list` call starts; the first read's answer, landing later, writes nothing (it is no longer the newest); the second's answer is the entry |
| 14 | port: a read held; `load(.books)` (not forced) | no second `list` call; both callers get the one read's entry |
| 15 | port (fault 2): a read held; `reset()`; the held read answered with `[old]` | after `reset()` the entry is `.empty`; after the answer: no entry written, `count` never called |
| 16 | port: a read A held; `reset()`; `load(.books)` starts read B, held; A answered; then B answered | A writes nothing and does not touch B's in-flight slot (a third `load(.books)` while B is held starts no read); B's answer is the entry and counts |
| 17 | port: a read held; `account()` now answers `did:plc:b`; the read answered | no entry written for either account; `count` never called |
| 18 | port: a read answered; during the count, `reset()` runs before the second tracker | the counts stop at the tracker before (with two Books trackers, one `count` call) |

The web gives rows 13 and 15 the same answers since 25 December 2026.

02's rows (02 §5.37, "P10's library rows") run against this store: the
reset at sign-out step 4, the switch's held read writing nothing and
counting nothing, a forget leaving the store untouched.

### 5.5 `LibrarySheetStateTests` and `CatalogSearchStateTests` (`Tests/TrackerKitTests/Util/Trackers/`)

All computed from §2.11's rules (the hooks and sheets at `7ad3c23`); 03
§5.17's ask rows are carried as rows 13 to 15.

`LibrarySheetStateTests`:

| # | Steps | Expected |
|---|---|---|
| 1 | `LibrarySheetState(library: .books)` | `saving false`, `error ""`, `refusedScope false`, `asking false`, `accessError ""`, `retryAfter nil`; `accessLine` `Saving to Bookhive needs your account’s say-so once.` (Books' `access`, §2.1); `accessButton` `Let Ethogram save to Bookhive` |
| 2 | `needsAccess(allowed:)` for false, nil, true; then `refusedScope = true` with true | true, false, false; true |
| 3 | `beginSave()` twice | true then false (refused while saving); `error` cleared by the first |
| 4 | `finishSave(.ok(written: []), online: true)` | true; `saving false` |
| 5 | `finishSave(.failed(code SCOPE_MISSING, done 0), online: true)` (Books) | false; `refusedScope true`; `error` `Let Ethogram save to Bookhive first.`; `saving false` |
| 6 | `.failed(code InvalidSwap)` (Films) | `error` `It changed in Popfeed while this was open. Close it and try again.`; `refusedScope` unchanged |
| 7 | `.failed(code nil)`, online false | `error` `You’re offline. This needs a connection.` |
| 8 | `saveThrew(code: nil, online: true)` | `error` `That didn’t save. Check your connection and try again.`, `saving false` |
| 9 | `beginAsking(collections: [])` | false; `asking` stays false (no request) |
| 10 | `accessError "x"`, `retryAfter 5`; `beginAsking(collections: <Films' four>)` | true; `asking true`, `accessError ""`, `retryAfter nil` |
| 11 | `accessAnswered(.refused("No."))` | `asking false`, `accessError "No."`, `accessLine "No."` |
| 12 | `accessAnswered(.cancelled)` (after `refusedScope = true`) | `asking false`; `refusedScope` still true; `accessError ""` |
| 13 | 03's: Films, `beginAsking(collections: <the four in order>)`, then `accessAnswered(.already)` | `beginAsking` true (the view model then sends one `requestAccess` with that list in order); after: `asking false`, `refusedScope false` |
| 14 | 03's: Books, `.failed(XRPCError(code: "SCOPE_PENDING", retryAfter: 600))` | `asking false`; `accessError` `Your account’s server needs a moment to see this connection. Try again in about 10 minutes.`; `retryAfter 600` |
| 15 | 03's: `[]` | `beginAsking` false, no request |
| 16 | `accessAnswered(.granted)` after a refused write | `refusedScope false` (the port's rule; the web keeps it after `already`) |
| 17 | `route(tracker: nil)`; an archived Books tracker named `Books`; a plain number tracker with no name; BOOKS; FILMS | `.gone("This tracker", "This tracker is gone.")`; `.gone("Books", "This tracker is archived.")`; `.gone("This tracker", "Only a Books or Films tracker keeps these.")`; `.book`; `.film` |
| 18 | `onShelfWords` of status `buzz.bookhive.defs#reading`, `…#abandoned`, `reading`, `…#owned`, absent, `.int(5)` | `On your shelf · Reading`, `On your shelf · Didn’t finish`, `On your shelf · Reading`, `On your shelf`, `On your shelf`, `On your shelf` |
| 19 | `editWait(.books, status:)` for ready, offline, error, loading | `This book isn’t on your shelf any more.`, `Your shelf loads once you’re back online.`, `Your shelf didn’t load.`, `Loading your shelf…` |
| 20 | `editWait(.films, status:)` for the same | `This entry isn’t in your diary any more.`, `Your diary loads once you’re back online.`, `Your diary didn’t load.`, `Loading your diary…` |
| 21 | `blocked(.books, online: false, editing: false, status: .ready)`; `(online: true, editing: false, status: .error)`; `(… .loading)`; `(… editing: true, status: .loading)` | `You’re offline. Saving to Bookhive needs a connection.`; `Your shelf didn’t load, so this can’t be added yet.`; `Your shelf is still loading.`; `""` |
| 22 | `blocked(.films, …)` for the same four | `You’re offline. Saving to Popfeed needs a connection.`; `Your diary didn’t load, so this can’t be saved yet.`; `Your diary is still loading.`; `""` |
| 23 | `said(tried: false, problem: "P", blocked: "", error: "")`; `(true, "P", "B", "E")`; `(false, "P", "B", "E")`; `(false, "", "", "E")` | `""`; `P`; `B`; `E` |
| 24 | `searchMark(film: ARRIVAL, logs: [<a movie log of tmdb 329865>], …, ready: false)`; no log, `items: [queued]`, `lists: [WATCHLIST]`, `ready: true`; the same with `ready: false` | `In your diary`; `On your watchlist`; `""` |
| 25 | `bookSave(editing: book("x", {…reading}), book: nil, form:, shelf: [], now: NOW, cal:)` | `.put(<put buzz.bookhive.book x, bookRecord(prev: value, form:), swap "cid-x">, toast: "Saved.")` |
| 26 | `bookSave(editing: nil, book: cat, form:, shelf: [book("9", { hiveId: "bk_9" })])` | `.put(<onto rkey 9, swap "cid-9">, toast: "Saved.")` |
| 27 | `bookSave(editing: nil, book: cat, form:, shelf: [])` | `.create(cat, toast: "Piranesi is on your shelf.")`; `bookCreateOp(book: cat, form:, cover: nil, rkey: "3tid000000001", …)` = `create buzz.bookhive.book 3tid000000001` with §5.1.8 row 29's record (wantToRead) |
| 28 | `bookRemoveOp(book("x", {}))` | `delete buzz.bookhive.book x` swap `cid-x` |
| 29 | `queuedOnly(editing: false, form: <status .watchlist>, onWatchlist: true)`; `(… onWatchlist: false)`; `(editing: true, …, true)`; `(false, <status .watched>, true)` | true; false; false; false |
| 30 | `filmSaveToast(editing: true, …, title: "Arrival")`; `(false, <watched>, "Arrival")`; `(false, <watchlist>, "Arrival")` | `Saved.`; `Arrival is in your diary.`; `Arrival is on your watchlist.` |
| 31 | `dayChoice` of `"2026-12-17"`, `"2026-12-16"`, `"2026-12-10"`, `""`; `yesterday(now: cal.make(2027, 0, 1, 9))` | `.today`, `.yesterday`, `.pick`, `.pick`; `"2026-12-31"` |
| 32 | `bookRemovedToast`; `filmDeletedToast`; `unwatchlistToast(title: "Arrival")` | `Removed from your shelf.`; `Deleted from your diary.`; `Arrival is off your watchlist.` |
| 33 | `LibraryPartsWords`: `didNotLoad(.books)`, `didNotLoad(.films)`; `offline`, `offlineLine(.books)`, `notLoadedLine(.films)`; `loading(.books)`, `loading(.films)` | `Your Bookhive shelf didn’t load`, `Your Popfeed diary didn’t load`; `You’re offline`, `Your shelf loads once you’re back online.`, `Popfeed keeps it in your account, and it didn’t answer.`; `Loading your shelf`, `Loading your diary` |
| 34 | `showAll(7)`; `capped()`; `moreMonths(left: 1)`, `(left: 2)`; `filmRowLine` of §5.1.9 row 2's row and November's | `Show all 7`; `Only your latest 4,000 show here.`; `Show the month before`, `Show earlier months`; `15 Dec · Reviewed`, `30 Nov · Seen before` |

`CatalogSearchStateTests` (`CatalogSearchState<CatalogBook>`):

| # | Steps | Expected |
|---|---|---|
| 1 | new | `status idle`, `results []`, `query ""`, `ticket 0`; `pause` 350 ms |
| 2 | `update(query: " a ", online: true)` | `.none`; idle, `query ""`; `ticket` 1 |
| 3 | `update(query: "Piranesi", online: false)` | `.none`; `status offline`, `query "Piranesi"`, `results []` |
| 4 | `update(query: " Piranesi ", online: true)` | `.start(ticket: 3, query: "Piranesi")`; `status searching` |
| 5 | the same words again (`"Piranesi "`, online) | `.none`; nothing changes |
| 6 | `answer([b1, b3], ticket: 3)` | `status done`, `results [b1, b3]`, `query "Piranesi"` |
| 7 | `update(query: "Piranesi Clarke", online: true)` | `.start(ticket: 4, …)`; `status searching`, `results [b1, b3]` kept |
| 8 | `answer([x], ticket: 3)` (late); `failed(ticket: 3)` | ignored both: still searching, `[b1, b3]` |
| 9 | `failed(ticket: 4)` | `status error`, `results []` |
| 10 | `update(query: "", online: true)` (a work chosen) | `.none`; idle; a later `answer(…, ticket: 4)` ignored |
| 11 | `statusWords(none: "No books match.")` for offline, error, done with none, done with 2, idle, searching | `You’re offline. Finding one needs a connection.`, `The search didn’t answer. Try again in a moment.`, `No books match.`, `2 found.`, `""`, `""` |

### 5.6 Rows owned by 05

L360's rows through 05's functions (the head's are §5.1.14 and §5.1.15).
Computed and asserted at L360 to L390 (scratch `rows05.mjs` for the
extra rows). 05 carries them, with the same values, in its 5.5.3, 5.8,
5.9 and 5.17 (adding London, the goal cases and Films' unit); this spec
lists them so nothing is lost. `books`, `films`, `read` as §5.1.15; `plain` = a number
tracker `Posts`, public, connected to `app.bsky.feed.post` (count,
`connectedAt 2026-12-01T10:00:00Z`). The calls are 05's Swift: the JS's
`oneTapFor(t, entries, running)` is `OneTap.action(for:entries:running:now:cal:)`
(00 §5's name table) with §5.0's `NOW` and `cal`; the JS's
`pickKind(null, …)` is `TrackerForm.pickKind(.empty, …, viewer: V)`
(`TrackerDraft.empty`, a `KindID`), as 05's 5.3 writes it; `V` =
`UnitsViewer(system: .metric, did: nil)` (the bench sets no viewer;
Books and Films measure nothing, so either system gives these rows).

| # | Call (05) | Expected | From |
|---|---|---|---|
| 1 | `BoardTiles.rowReading(books, read, now: NOW)` | `2 books this year` | L369 `Trackers’ row, never "today" nor "automatic"` |
| 2 | the same with `visibility: "unlisted"` | `2 books this year · off your profile` | L370 `who can see it still follows` |
| 3 | `HomeModel.rowReading(books, read, NOW, …)` | `2 books this year` | L371 `Home’s row` |
| 4 | `HomeModel.trackerSubtitle(books, read, NOW, …)` | `2 books this year` | L372 `Home’s line: no "automatic"` |
| 5 | `trackerSubtitle(plain, [], NOW, …)`; `rowReading(plain, [], now: NOW)` | `Nothing logged yet · automatic`; `0 today · automatic` | L374 `another app counted on its own still reads "automatic"` |
| 6 | `BoardTiles.tileModel(books, read, now: NOW)` | `value "2"`, `unit "books this year"`, `note "1 this month"`, `chart nil`, `summary "Books, 2 books this year. 1 this month."` | L376 `the tile: the year’s count, the month’s as the note, no chart`; L377 `the tile’s name` |
| 7 | `tileModel(books, read, now: NOW, weekOffset: 1).value` | `"2"` | L378 `last week on the board reads the same year` |
| 8 | books with goal `{ type: reach, aggregation: sum, targetValue: 24, cadence: { frequency: yearly } }`: `libraryRowWords` and `rowReading` | `2 books this year`; `3 of 24` (the goal's reading: a sum with no `scope` counts all three, 2025's too; `cadence` does not window it) | L380 `a goal’s row is the goal’s reading` |
| 9 | `OneTap.action(for: books, entries: read, running: nil, now: NOW, cal: cal)`; `OneTap.action(for: films, entries: [], running: nil, now: NOW, cal: cal)` | `action library`, `label Add`, aria `Add a book to Books`; `action library`, `label Log`, aria `Log a film in Films` | L382 `Books’ row: Add, opening its sheet`; L384 `Films’ row: Log` |
| 10 | `OneTap.action(for: <books, archivedAt "2026-12-01T00:00:00Z">, entries: [], running: nil, now: NOW, cal: cal)`; `OneTap.action(for: plain, entries: [], running: nil, now: NOW, cal: cal)` | nil; nil | L385 `archived: none`; L386 `another app counted on its own: none` |
| 11 | `TrackerForm.previewModel(<TrackerForm.pickKind(.empty, .books, viewer: V), name "Books">, viewer: V)`; the same with `.films`, name `"Films"` | `row.action "Add"`, `tile.chart "none"`; `row.action "Log"` | L389 `New tracker’s preview: Add, no bars`; L390 `Films’ preview: Log` |

L341's `grantAllowsWrite(<known, [buzz.bookhive.book]>, "buzz.bookhive.book")`
→ true and `(…, "social.popfeed.feed.log")` → false are 03's (03 §5.2
row 30).

---

## 6. The page’s parts

The views over §2.7's model half ("The parts under the head"): the shelf,
or the diary and watchlist, on your own Books or Films tracker's page
(`LibraryPartsView`), its From another app section in settings
(`LibrarySectionView`), and the cover every row and sheet draws
(`CoverView`). 12 places the first two (12 §7.2, §7.3 item 8, §7.5,
§10.9); this section draws them. No artboard draws any of them (spec §6
"Books and films": built from the primitives, as a workout's parts are).
Web at `7ad3c23`: `LibraryParts.jsx`, `LibrarySection.jsx`, `Cover.jsx`,
`Library.module.css`. Every word below is §2.7's, verbatim.

### 6.1 `LibraryPartsView`

```swift
struct LibraryPartsView: View {          // Tracker/Screens/Tracker/Library/LibraryPartsView.swift
  let tracker: TrackerRef
  var headingLevel: Int = 2
}
```

- **Where.** `Library.libraryOf(tracker)` nil → `EmptyView()`. 12 draws
  it in the page's body (12 §7.3 item 8: a library, with `history`, not
  compact, `editable`) and in the iPad rail in the history's place (12
  §7.2, §7.5, `TrackerHistorySection`, level 2). Never in the inspector,
  on someone else's tracker or on a public page (§11 item 1).
- **The read.** The entry is `LibraryStore.entry(id)` (observed). On
  appear, `.task(id: "\(did)::\(id.rawValue)")` runs `await
  libraries.load(id)`, not forced (the web's `useLibrary(id)` on mount): a
  ready entry is kept, a read already running is joined (§2.10). The port
  also reads again, not forced, when the connection comes back while the
  entry is `.offline` (02's connectivity), so the words `Your shelf loads
  once you’re back online.` hold, as the web does (`useLibrary`). `now` is a minute clock (12 §1.4's
  `TimelineView(.everyMinute)`): the rows' day words and the year move
  with it.
- **Colour.** The ready parts take the tracker's label
  (`.trackerLabel(TrackerLabels.colorIdOf(tracker))`, the web's
  `data-label`), so a cover's tint and glyph are the tracker's. The
  waiting, failed and offline states sit outside it, as on the web.
- **Layout.** A `VStack(alignment: .leading, spacing: 24)` (`--s-6`, the
  body column's gap) of `SectionBlock(title:, headingLevel:, meta:)`s;
  inside a section the list and its `Show all` are 8 apart (`--s-2`).

### 6.2 Its states

| Entry | Draws | Words (verbatim) |
|---|---|---|
| `.idle`, `.loading` (no records yet) | `SectionBlock(title: "Your shelf" / "Your diary", headingLevel:)` over `LoadingRegion(label:) { SkeletonRow() }` with three rows | label `Loading your shelf` / `Loading your diary` (`LibraryPartsWords.loading`) |
| `.error` | the same section over `EmptyState(title:, message:, icon: .alert, headingLevel: headingLevel + 1, live: true) { action }` | title `Your Bookhive shelf didn’t load` / `Your Popfeed diary didn’t load` (`LibraryPartsWords.didNotLoad`); message `Bookhive keeps it in your account, and it didn’t answer.` / `Popfeed keeps it in your account, and it didn’t answer.`; the action `Try again` (secondary, sm), busy `Loading again` while its read runs → `await libraries.load(id, force: true)` |
| `.offline` | the same, icon `.offline`, no action | title `You’re offline`; message `Your shelf loads once you’re back online.` / `Your diary loads once you’re back online.` (`LibraryPartsWords.offline`, `.offlineLine(id)`) |
| `.ready`, Books, no record | `SectionBlock(title: "Your shelf")` over `EmptyState(title:, message:, icon: .book, headingLevel: headingLevel + 1)` | `Nothing on your shelf yet`; `Add a book you’re reading, or one you want to read.` |
| `.ready`, Films, no diary row and an empty watchlist | `SectionBlock(title: "Your diary")` over `EmptyState(…, icon: .film, …)` | `Nothing in your diary yet`; `Log a film you’ve watched, or one you want to watch.` |
| `.ready` | the shelf (§6.3) or the diary (§6.4), then, when `capped`, the note | `Only your latest 4,000 show here.` (`LibraryPartsWords.capped()`; 14/20 at 400 `dim`, the page's regular weight, inset 6, after the last section) |

- A refresh of a ready entry (a save's forced read; a sheet's Try again
  shows only on an entry with no records) keeps the parts drawn
  (`status` stays `.ready`; `refreshing` is not drawn), and a refresh
  that fails keeps them too (§2.10 step 8): a failed read is never none
  (architecture rule 9).
- The empty titles are `LibraryWords.empty`. The offline line is the sheet's
  wait line too (§7.1), as spec §6 words it.
- Try again follows 11 §2.16's focus rule: a read that lands takes the
  state away and VoiceOver focus goes to the first section heading; one
  that fails again leaves focus on Try again, and the `live` empty state
  is announced again (10's `EmptyState`: `Your Bookhive shelf didn’t
  load. Bookhive keeps it in your account, and it didn’t answer.`). So
  the card stays while the read it started runs (a view flag set by the
  press, cleared when the read returns), its button busy `Loading again`
  and keeping focus; the loading rows are drawn only for a read nobody
  pressed for. The web does the same (`LibraryParts.jsx#ReadState`).

### 6.3 The shelf (Books)

`Library.bookShelf(entry.records(BOOKHIVE_BOOK) ?? [], now:, cal:)`
(§2.5, §3.3). One section per part that has rows, in this order:

| Part | Title (verbatim) | Meta |
|---|---|---|
| `reading` | `Reading now` | none |
| `wantToRead` | `Want to read` | its row count |
| `finished` | `Finished` | its row count |
| `abandoned` | `Didn’t finish` | its row count |
| `other` | `On your shelf` | its row count |

Each part is a `ConceptList(label: <its title>)` of book rows. A part
with more than 6 rows (`LibraryPartsWords.firstRows`) shows its first 6,
then a text sm button `Show all {n}` (`LibraryPartsWords.showAll(n)`,
aligned to the start, inset 2) that shows the rest for as long as the
view lives (one flag per part, the web's `useState`). When it goes,
VoiceOver focus moves to the seventh row.

**A book row** (`BookRow`): 10's `ListRow` with drawn slots (10 §9.6,
the web's `subtitle` node):

```swift
ListRow(title: row.title,
        a11yValue: lines.joined(separator: ", "),   // §10.2
        target: .perform { overlays.openLibrarySheet(tracker.uri, uri: row.uri) },   // 11's OverlayCenter
        size: .lg,
        leading: { CoverView(did: <the DID of row.uri>, blob: row.cover, kind: .book) },
        subtitle: {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(lines.indices, id: \.self) { Text(lines[$0]) }
                if let p = row.progress {
                    ProgressBar(value: Double(p.value), max: Double(p.max), tone: .label, size: .sm)
                        .frame(maxWidth: 220).padding(.top, 6)
                }
            }
        })
```

- `lines` = `[row.authors, row.line]` without the empty ones, each its
  own line in the subtitle's style (13/18 at 500 `dim`, the slot's
  environment), 2 apart (`Library.module.css` `.lines`: a column, gap 2).
- The bar shows only for a book being read with `row.progress`: the
  text column's width, at most 220, 6 of its own above it (so 8 below
  the last line, the stack's 2 and its 6), with no `label` (decorative:
  the line says the page).
- The leading is §6.6's cover; the chevron is an interactive row's
  default (`chevron: nil`); the rules are `ConceptList`'s. A drawn
  subtitle makes the row one with a subtitle (title 16/22 at 800,
  `.lg`'s 64 high), as the web's node does even when both lines are
  empty.
- The action opens the book sheet on that record (§7).

Vectors (§5.1.6's shelf, check-library L124 `the shelf`; NOW 17 Dec 2026
18:30 local; scratch `14b/screens.mjs`, the same under Los Angeles and
London): sections `Reading now` (no meta), `Want to read` `2`,
`Finished` `2`, `Didn’t finish` `1`, `On your shelf` `2`; r1's bar 120 of
245; the rows read (§10.2) `r1, A, Page 120 of 245`, `r2, A, Started 10
Dec`, `w2, A`, `w1, A`, `f1, A, Finished 3 Dec · 4½ stars`, `f2, A,
Finished 1 Jun 2025`, `a1, A, Didn’t finish`, `o1, A`, `o2, A`.

### 6.4 The watchlist and the diary (Films)

`Library.filmWatchlist(items: entry.records(listItem) ?? [], lists:
entry.records(list) ?? [])` and `Library.filmDiary(logs:
entry.records(log) ?? [], reviews: entry.records(review) ?? [], now:,
cal:)` (§2.6, §3.4). In this order
(the code's and spec §6's: the watchlist first):

1. `Want to watch`, when the watchlist is not empty, meta its count: a
   `ConceptList(label: "Want to watch")` of watch rows, the first 6 and
   `Show all {n}` as the shelf's.
2. A section per month, newest first, the latest 3 at the start
   (`LibraryPartsWords.firstMonths`): title the month's `label`
   (`December`; another year's `December 2025`), meta its row count, and
   `ConceptList(label: "Watched in \(label)")` of every row of the month
   (a month has no `Show all`).
3. When months are left: a secondary sm button `Show the month before`
   (one left) or `Show earlier months` (more)
   (`LibraryPartsWords.moreMonths(left:)`), aligned to the start; each
   press shows 6 more (`moreMonthsStep`). While it stays, focus stays on
   it; when it goes, VoiceOver focus moves to the first new month's
   heading.

**A diary row** (`FilmRow`): 10's `ListRow` with drawn slots (10 §9.6,
the web's `subtitle` and `value` nodes):

```swift
ListRow(title: row.title,
        a11yValue: [first, row.line, row.stars.map { A11yText.starText($0) } ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ", "),       // §10.2
        target: .perform { overlays.openLibrarySheet(tracker.uri, uri: row.uri) },
        size: .lg,
        leading: { CoverView(did: <row.uri's DID>, blob: row.poster, url: row.posterUrl, kind: .film) },
        subtitle: {
            VStack(alignment: .leading, spacing: 2) {
                Text(first)
                if !row.line.isEmpty { Text(row.line) }
            }
        },
        value: {
            if let stars = row.stars { StarRating(value: stars, size: .sm, readOnly: true) }
        })
```

- `first` = `LibraryPartsWords.filmRowLine(row)`: `[dayWords, "Seen
  before" for a revisit, "Reviewed" when reviewed]` joined ` · `; the
  web draws its line even when it is empty. `row.line` (the year and the
  director) is a second line only when not empty. Both in the subtitle's
  style, 2 apart.
- The value is 10 §9.4's `StarRating`, read only and `.sm` (each star
  16×16), in the value's box at the row's end, only when the entry has
  stars; with none the box takes no room.
- The action opens the film sheet on that diary entry (§8).

**A watch row** (`WatchRow`): its subtitle is text or absent, so 10's
text form: `ListRow(title: row.title, subtitle: row.line.isEmpty ? nil :
row.line, leading: CoverView(<as a diary row's>), target: .perform {
overlays.openLibrarySheet(tracker.uri, film: row.film) }, size: .lg)`
(with no line the title is at 700, as the web's row without a
subtitle); the action opens the film sheet straight on the form with
that work (§8).

Vectors (§5.1.9's diary and watchlist, L200 `the diary and the
watchlist`; scratch `14b/screens.mjs`): `Want to watch` `2` with `Eight`,
`Seven` (no line: the fixture's items name no year or director); months
`December` `1` (its list `Watched in December`), `November` `1`
(`Watched in November`), `December 2025` `1` (`Watched in December
2025`); rows `One` (`15 Dec · Reviewed`, `2001 · D`, `4 stars`), `Two`
(`30 Nov · Seen before`), `Old` (`31 Dec 2025`); 3 months → no button, 4
→ `Show the month before`, 5 → `Show earlier months`.

### 6.5 `LibrarySectionView` (settings)

```swift
struct LibrarySectionView: View {        // Tracker/Screens/Tracker/Library/LibrarySectionView.swift
  let tracker: TrackerRef
  var online: Bool = true
  var bare: Bool = false
  var headingLevel: Int = 2
}
```

In `ConnectionSection`'s place (12 §10.9); `Library.libraryOf(tracker)`
nil → nothing. `bare` (a lone section's page, 12 §10.1) draws the stack
without a heading (the web's `SectionWrap`); otherwise 12's settings
section titled `From another app` at `headingLevel`. The stack, 14 apart
(18 on iPad; the settings form's `.stack`):

1. Two of 12's settings read rows: `Kept in` · `Bookhive` / `Popfeed`
   (`LibraryInfo.app`), and `Counts` · `Books you finish` / `Films you
   watch`.
2. While `connection.backfilledAt` is unset: a secondary sm button `Count
   the books you’ve already finished` / `Count the films already in your
   diary` (`LibraryWords.importLabel`), busy `Counting` while it runs,
   disabled offline → `await store.backfillWithFeedback(tracker)`, whose
   toasts are 02's (`Brought in 3 days.`, `Nothing new to bring in.`,
   `Couldn’t bring in past history. Try again.`, …). Once done the
   tracker carries `backfilledAt` and the button goes for good.
3. While the button shows and the device is offline: the note `You’re
   offline. This needs a connection.` (12's settings note: 13/18 at 500
   `dim`, inset 4).

No editor, no Disconnect, no Connect it again: the connection is fixed at
create (§0).

### 6.6 `CoverView`

```swift
struct CoverView: View {                 // Tracker/Screens/Tracker/Library/CoverView.swift
  var did: String = ""
  var blob: JSONValue? = nil             // the record's blob ref (`cover`, `poster`)
  var url: String? = nil                 // an https address: the catalogue's, or a record's posterUrl
  let kind: GlyphName                    // .book or .film
}
```

- **Shape.** 36×54 (2:3), radius 6, `l.tint` behind, the hairline
  (`--shadow-hairline`), clipped. The web's `md` (56×84, radius 8) and
  `lg` (72×108, radius 10) have no caller at `7ad3c23` and are not
  ported.
- **The address.** With a `did` and a `blob` (the record's blob ref,
  decoded as 01's `BlobRef`; its CID is `BlobRef.cid`): the owner's PDS
  `getBlob` URL through 05's `ImageService.resolveImageUrl(did:image:)`,
  passed `EntryImage(image: blob, alt: nil)` (cached per DID); while it
  resolves, and when it gives none, `url`; with no `did` or no `blob`,
  `url`; else none (the web's `useAvatarUrl(did, blob, url)`). It
  resolves again when the DID, the blob's CID or `url` changes.
- **Drawing.** `AsyncImage(request:)` (23 §6.14, through the app's
  `ImageSession`), `.resizable().scaledToFill()`. The request's cache
  policy goes by the address: the resolved `getBlob` URL is
  content-addressed by its CID, so `URLRequest(url:, cachePolicy:
  .returnCacheDataElseLoad)`; `url` (a catalogue's thumbnail or cover,
  or a record's `posterUrl`) is not, so `URLRequest(url:)` with its
  default `.useProtocolCachePolicy`, which caches by the server's headers
  as the web's `<img>` does.
  With no address, or when the image fails: `ConceptIcon.book` or `.film`,
  18 pt, `l.mark`, centred on the tint. While an address downloads, the
  tint alone (the web draws its `<img>`, empty until it loads, in the
  glyph's place). A failure is remembered for that address only (a new
  address tries again).
- **Decorative**: `.accessibilityHidden(true)`; the row or the sheet's
  title names the work (the web's `aria-hidden` and `alt=""`).
- **Callers.** A shelf row: `did`, `blob: row.cover`. A diary or watch
  row: `did`, `blob: row.poster`, `url: row.posterUrl`. The book search's
  row: `url: hit.thumbnail ?? hit.cover` (the catalogue keeps https
  addresses only, §2.5). The film search's row: nothing (Wikidata has no
  poster: the glyph). The book sheet's head: the edited record's `did` and
  `cover`, `url: book?.thumbnail ?? book?.cover`. The film sheet's head:
  the log's `did` and `poster`, no `url`.

## 7. Add a book

`BookSheet.swift`, inside the `LibrarySheet` presentation (§9.1), over
`LibrarySheetViewModel` (§3.10). Web `BookSheet.jsx` at `7ad3c23`; the
model is §2.11's "The book sheet".

```swift
struct BookSheet: View {
  @Bindable var model: LibrarySheetViewModel
  let uri: String?                        // a shelf row's record
  // view state, the web's useStates (never the store):
  @State private var query = ""
  @State private var book: CatalogBook?   // a catalogue book, for a new one
  @State private var pickedURI: String?   // the record being edited; starts at `uri`
  @State private var form: BookForm?
  @State private var tried = false
  @State private var confirming = false
}
```

Derived: `records = entry.records(BOOKHIVE_BOOK)` (nil until read);
`record` = the record in `records` whose `uri == pickedURI`; `editing =
pickedURI != nil`; `searching = !editing && book == nil`. The draft starts
once and is never replaced by a later read: `pickedURI` with its record
read → `Library.bookForm(record.value)`; a `book` →
`Library.bookForm(nil, pages: book.pages)` (the web's effect).

### 7.1 States

| State | When | Title | Description, leading | Body | Foot |
|---|---|---|---|---|---|
| Search | no `uri`, no book chosen | `Add a book` | none | `CatalogSearchView` (§9.3): label `Find a book`, prompt `Title, author or ISBN`, the rows (§7.2) | `Cancel` (secondary) |
| Wait | `pickedURI` set, its record not in the entry | `A book` (`words.item`) | none | one status line, below | `Try again` (secondary; only while the entry is `.error`), `Close` (secondary) |
| New book | a catalogue hit not on the shelf | the book's `title` | its authors; the cover from `url` | the form (§7.3) | `Back`, then `Add to your shelf` or the access button (§7.4) |
| Editing | a shelf row, or a hit the shelf holds | the record's `title`, else the book's, else `A book` | its authors (`Library.namesText(Library.authorsList(...))`, none when empty); the cover from the record's blob | the form | `Remove`, then `Save` or the access button |
| Saving | a save running | as it was | as it was | as it was | the primary busy `Saving`; `Back` and `Remove` disabled; the × inert, no swipe |
| Confirm | `Remove` pressed | the confirm sheet over the form (§7.5) | | | |

The wait's line (`LibrarySheetState.editWait(.books, status:)`; the
sheet's status line, 14/20 at 400 `dim` (no weight of its own: the
sheet's regular), padding 8 6, announced when it changes):

| Entry | Line |
|---|---|
| `.ready` (the record is gone) | `This book isn’t on your shelf any more.` |
| `.offline` | `Your shelf loads once you’re back online.` |
| `.error` | `Your shelf didn’t load.` |
| `.idle`, `.loading` | `Loading your shelf…` |

Try again runs `await libraries.load(.books, force: true)` (no busy label:
the line turns to `Loading your shelf…` and the button goes, so VoiceOver
focus moves to the line). A read that brings the record turns the wait
into the form in place (§10.1 moves focus to the new title). Offline, the
sheet reads again when the connection comes back (§6.1's rule).

### 7.2 The search's rows

For each hit of `model.books.results` (`CatalogBook`), `held` =
`Library.findBook(records, hiveId: hit.hiveId)` when the shelf is read,
else nil; a `ListRow(size: .lg)`:

- leading `CoverView(url: hit.thumbnail ?? hit.cover, kind: .book)`;
- title `hit.title`;
- subtitle `[Library.catalogBookLine(hit), held.map
  { LibrarySheetState.onShelfWords($0) } ?? ""]` without the empty ones,
  joined ` · `;
- action, choose: `held` → `pickedURI = held.uri`, `form =
  Library.bookForm(held.value)` (an edit: the book is never added twice); else
  `book = hit`, `form = Library.bookForm(nil, pages: hit.pages)`; `tried =
  false`. The search is then handed `""` (idle).

Vectors (§5.1.5's hit, L95 `the catalogue as the sheets read it`; scratch
`14b/screens.mjs`): `Piranesi` with `Susanna Clarke · 2020 · 245 pages`
(the shelf unread, or not holding it) and `Susanna Clarke · 2020 · 245
pages · On your shelf · Reading` (the shelf holding `bk_1` on Reading);
its cover `https://i.example/c.jpg` (the `http` thumbnail is dropped by
`catalogBook`). The shelf words' other cases are §2.11's and §5.5's.

### 7.3 The form

Top to bottom, 20 apart (`--s-5`), under the tracker's label (§9.1):

1. `ChipRadioGroup(legend: "Shelf", options:, selection:)` with `Reading`,
   `Want to read`, `Finished`, `Didn’t finish` (`BookStatus`' labels, in
   that order); a record on a shelf this app doesn't know selects none.
   Choosing one sets `form = Library.setBookStatus(form, id, today:)`
   (Reading fills Started with today, Finished fills Finished with today,
   each only when empty).
2. Reading, Finished or Didn't finish: `Started`, note `optional`: a
   compact `DatePicker(displayedComponents: .date)` up to today, behind an
   optional binding with a clear button (12 §10.5's `Finish by` pattern);
   cleared → `started = ""` (the record's `startedAt` is then deleted,
   §2.5). Finished adds, beside it in two equal columns 12 apart (stacked
   at accessibility text sizes), `Finished` (no note): a compact
   `DatePicker` up to today. While the draft's `finished` is empty (a
   record on Finished with no finish) it shows today, which is what Save
   writes then (§2.5 step 4: no valid day finishes now); it has no clear
   (a cleared day finishes now on the web too). The draft holds
   `YYYY-MM-DD`, read and written through 00's `LocalDay` at the device's
   calendar.
3. Reading only, two equal columns 12 apart: `ConceptField(label: "On
   page", note: "optional", kind: .number)` and `ConceptField(label:
   "Pages", note: "optional", kind: .number)`, each
   `.keyboardType(.numberPad)` (an iPhone's; `.numbersAndPunctuation` on an
   iPad) and keeping only the ASCII digits typed
   (`0` to `9`, the web's `/[^\d]/g`: anything else is dropped as it is
   typed).
4. `FieldLabel("Your stars", note: "optional")`, then 8 below a row (8
   apart, 6 to the left so the first star's box lines up):
   `StarRating(value: form.stars, onChange: { form.stars = $0 }, label:
   "Your stars")` (10 §9.4, `.md`, the tracker's colour) and, while stars
   are set, a text sm `Clear` button whose accessibility label is `Clear
   your stars, {Library.starWords(stars)}` → `form.stars = nil`.
5. `ConceptTextArea(label: "Review", note: "optional", text:, minLines: 3,
   maxLength: 15000)` (the cap: §9.6).
6. `Toggle(isOn:) { CheckboxLabel(title: "I own a copy") }` with 10's
   `CheckboxToggleStyle`.
7. When the record or the book has a `hiveId`: a text sm link `Open in
   Bookhive` to the Bookhive host (03's `AppConfig.bookhiveURL`, default
   `https://bookhive.buzz`), then `/books/`, then the id escaped by 00's
   `URIComponent.encode` (the web's `encodeURIComponent`: the allowed set
   `A-Z a-z 0-9 - _ . ! ~ * ' ( )`), opened with `openURL` (Safari, or
   Bookhive's app if it claims the address; the web opens a tab), inset −8
   so its text lines up. Vector: `bk_1` → `https://bookhive.buzz/books/bk_1`.
8. While `needsAccess`: the access line (§9.4).
9. `said`, when there is one (§9.5).
10. `PrivacyNote(kind: .public) { Text("Books you add are saved to your
    Bookhive shelf, where anyone can see them.") }`
    (`LibraryWords.kept`).

Vectors (§5.1.8, L149 `the book sheet: its draft and what stops a save`;
scratch `14b/screens.mjs`): a new Piranesi's draft `{ status: wantToRead,
started: "", finished: "", stars: nil, review: "", owned: false, page: "",
pages: "245" }`; choosing Finished on it fills `finished` `2026-12-17`
(NOW's day) and leaves `started` empty; choosing Reading on an empty draft
fills `started` `2026-12-17`. The Clear button's label: stars 7 → `Clear
your stars, 3½ stars`, 1 → `Clear your stars, ½ star`, 10 → `Clear your
stars, 5 stars`.

### 7.4 The foot, Save and the words under the form

Left to right, 8 apart, the primary taking the rest:

- `Back` (secondary; a new book only; disabled while saving): `book =
  nil`, `pickedURI = nil`, `form = nil`, `tried = false`; the search
  returns with its words kept and its field takes keyboard focus (§9.3).
- `Remove` (secondary; editing only; disabled while saving or while
  `needsAccess`): opens the confirm (§7.5).
- The access button while `needsAccess` (§9.4); else `Save` (editing) or
  `Add to your shelf` (new): primary, full, busy `Saving`, its
  accessibility hint the `said` line while there is one.

Save sets `tried = true` and does nothing more while `problem` or
`blocked` is set. Else `LibrarySheetState.bookSave(editing: record, book:,
form:, shelf: records ?? [], now:, cal:)` with the press's `now` (the
store clock, never the minute clock): `.put(op, toast: "Saved.")` → `await
model.run([op], done: "Saved.")` (an edit, or a new book the shelf now
holds: onto that record, never a second one); `.create(book, toast:)` →
`await model.runBookCreate(book, form:)` (the cover uploaded, then the
create, inside one busy save, §3.10).

- `problem = Library.bookProblem(form, today:)`, shown only after a
  press: `Choose a shelf for it.`, `The page is a whole number, 1 or
  more.`, `The pages are a whole number, 1 or more.`, `The page is past
  the last one, {pages}.`, `The day you started isn’t a date.`, `The day
  you finished isn’t a date.`, `The day you started is still to come.`,
  `The day you finished is still to come.`, `It finishes before it
  starts.`, `A review holds 15,000 characters at most.` The pickers keep
  a typed day valid and not past today, but a stored day can still reach
  the later ones, so all stay.
- `blocked = LibrarySheetState.blocked(.books, online:, editing:,
  status:)`, shown at once: `You’re offline. Saving to Bookhive needs a
  connection.`; for a new book while the shelf isn't read (so it never
  lands twice) `Your shelf didn’t load, so this can’t be added yet.`
  (`.error`) or `Your shelf is still loading.`
- A failed save's words (§9.5).
- Toasts (success, 2.5 s; the sheet closes as it shows): `Saved.`,
  `Piranesi is on your shelf.` (`"\(book.title) is on your shelf."`),
  `Removed from your shelf.`

### 7.5 Remove

13's `ConfirmSheet` (C-39) over the book sheet: title `Remove {title}
from your shelf?` (`Remove Piranesi from your shelf?`), message `It goes
from Bookhive too, with its stars and review.`, keep `Keep it` (secondary,
left: back to the form), confirm `Remove` (primary, full). Remove closes
the confirm, then `await model.run([LibrarySheetState.bookRemoveOp(record)],
done: "Removed from your shelf.")` (a delete naming `record.cid`). A swipe
or its × is `Keep it`. VoiceOver focus starts on its title (13).

## 8. Log a film

`FilmSheet.swift`, inside the same presentation (§9.1). Web
`FilmSheet.jsx` at `7ad3c23`; the model is §2.11's "The film sheet".

```swift
struct FilmSheet: View {
  @Bindable var model: LibrarySheetViewModel
  let uri: String?                        // a diary entry's log
  let given: FilmWork?                    // a watchlist row's work
  @State private var query = ""
  @State private var film: FilmWork?      // starts at `given`
  @State private var form: FilmForm?
  @State private var pick: DayChoice?     // the day's choice, once touched
  @State private var tried = false
  @State private var confirming = false
}
```

Derived: `logs = entry.records(POPFEED.log)`; `log` = the log whose `uri
== uri`; `review = log.flatMap { Library.reviewFor($0, reviews:
entry.records(review) ?? []) }`; `editing = uri != nil`; `onWatchlist =
film != nil && entry.status == .ready && Library.watchlistItemFor(items:
entry.records(listItem) ?? [], lists: entry.records(list) ?? [], film:
film!) != nil` (false while editing). The draft starts once: editing with its log
read → `Library.filmForm(log:, review:, today:)`; a film given (a row of
Want to watch) → `Library.filmForm(onWatchlist: true, today:)`, Want to
watch; a film chosen from the search → `Library.filmForm(today:)`, Watched.

### 8.1 States

| State | When | Title | Description, leading | Body | Foot |
|---|---|---|---|---|---|
| Search | no `uri`, no film | `Log a film` | none | `CatalogSearchView`: label `Find a film`, prompt `A film’s title`, the rows (§8.2) | `Cancel` (secondary) |
| Wait | `uri` set, its log not in the entry | `A film` (`words.item`) | none | one status line, below | `Try again` (only `.error`), `Close` |
| New entry | a hit chosen, or opened with `film` | the work's `title` | `Library.catalogFilmLine(work)` (none when empty); the glyph (no poster) | the form (§8.3) | `Back` (only when not opened with `film`), then the primary (§8.4) |
| Editing | a diary row | `Library.filmFromRecord(log.value)?.title` (never nil for a read log) | its line; the cover from the log's `poster` blob | the form | `Delete`, then `Save` or the access button |
| Saving | as the book's | | | | the primary busy `Saving`; `Back`, `Delete` disabled; the × inert |
| Confirm | `Delete` pressed | the confirm (§8.5) | | | |

The wait's line (`LibrarySheetState.editWait(.films, status:)`):

| Entry | Line |
|---|---|
| `.ready` (the log is gone) | `This entry isn’t in your diary any more.` |
| `.offline` | `Your diary loads once you’re back online.` |
| `.error` | `Your diary didn’t load.` |
| `.idle`, `.loading` | `Loading your diary…` |

Try again: `await libraries.load(.films, force: true)`, as the book's.

### 8.2 The search's rows

For each hit of `model.films.results` (`FilmWork`): a `ListRow(size:
.lg)` with leading `CoverView(kind: .film)` (the glyph), title
`hit.title`, subtitle `[Library.catalogFilmLine(hit), mark]` without the
empty ones, joined ` · `, where `mark =
LibrarySheetState.searchMark(film: hit, logs:, items:, lists:, ready:)`:
`In your diary` when a movie log of the read diary is the same work
(`Library.sameWork`), else `On your watchlist` when the entry is ready and
the watchlist holds it, else nothing. Choose: `film = hit`, the draft as
above, `tried = false`; the search is handed `""`.

Vectors (§5.1.9's `ARRIVAL`, L200's lists; scratch `14b/screens.mjs`):
`Arrival` with `2016 · Denis Villeneuve`; `2016 · Denis Villeneuve · In
your diary` (a log of TMDB 329865); `2016 · Denis Villeneuve · On your
watchlist` (an item in Movie Watchlist, the entry ready); the plain line
while the entry isn't ready.

### 8.3 The form

Top to bottom, 20 apart:

1. A new entry only: `ChipRadioGroup(legend: "Watched or want to watch",
   hideLegend: true, options:, selection: form.status)`, `Watched` and
   `Want to watch`.
2. While `queuedOnly` (`LibrarySheetState.queuedOnly(editing:, form:,
   onWatchlist:)`: new, Want to watch, already on the watchlist): the
   status line `It’s on your watchlist.`
3. Watched only:
   1. `DayPicker(day:, date:, range: ...today, legend: "The day you
      watched it", labels: (today: "Today", yesterday: "Yesterday", pick:
      "Pick a day", field: "The day you watched it"), dateHint: nil)` (10
      §9.4). `day` binds TrackerKit's `DayChoice` (05's, the one 10's
      `DayPicker` takes) to `pick ?? LibrarySheetState
      .dayChoice(form.day, now:, cal:)`; `date` binds a `Date` over
      `form.day` (`YYYY-MM-DD` read and written through 00's `LocalDay`
      at the device's calendar); `today` is the minute clock's date
      (§9.1), so `range` is 10's `PartialRangeThrough<Date>` ending today
      (the web's `max={today}`; no `min`). Today sets `form.day` to today, Yesterday to
      `LibrarySheetState.yesterday(now:, cal:)`, Pick a day only sets the
      choice and shows the compact picker on `form.day`. A diary entry
      watched on 15 Dec opens on Pick a day with 15 Dec.
   2. Your stars, as the book's (§7.3 item 4).
   3. `ConceptTextArea(label: "Review", note: "optional", minLines: 3,
      maxLength: 15000)`.
   4. The checks, 4 apart: `It has spoilers` (only while the review's
      trimmed text is not empty), `I’d seen it before`, and `Take it off
      your watchlist` (a new entry on the watchlist; on unless
      `unwatchlist == false`, so on at the start).
4. While `needsAccess`: the access line (§9.4).
5. `said` (§9.5).
6. `PrivacyNote(kind: .public) { Text("Films you log are saved to your
   Popfeed diary, where anyone can see them.") }`

Vectors (§5.1.11, L226 `the film sheet: its draft and what stops a save`;
scratch `14b/screens.mjs`): a new film's draft `{ status: watched, day:
"2026-12-17", stars: nil, review: "", spoilers: false, revisit: false,
unwatchlist: true }`; `dayChoice` `2026-12-17` → Today, `2026-12-16` (the
local day before) → Yesterday, any other day → Pick a day (§5.5).

### 8.4 The foot, Save and the words under the form

- `Back` (secondary; a new entry not opened with `film`; disabled while
  saving): `film = nil`, `form = nil`, `pick = nil`, `tried = false`; the
  search returns with its words and its field focused (§9.3).
- `Delete` (secondary; editing; disabled while saving or while
  `needsAccess`): the confirm (§8.5).
- The primary: the access button while `needsAccess`; else, while
  `queuedOnly`, `Take it off your watchlist` (primary, full, busy
  `Saving`, disabled while `blocked`: offline) → `await
  model.run(Library.planUnwatchlist(state, work), done: "\(work.title) is
  off your watchlist.")`; else `Save` (editing), `Log it` (Watched) or
  `Add to your watchlist` (Want to watch), busy `Saving`, its hint the
  `said` line.

Save sets `tried = true` and does nothing more while `problem`,
`blocked`, `queuedOnly` or no account DID. Else `ops =
Library.planFilmSave(state, form, work, log: editing ? log : nil, now:,
tid:)` with `state = FilmState(did: <the store's did>, logs:, reviews:,
items:, lists:)` from the entry, the press's `now` and `ids.tid`; `await
model.run(ops, done: LibrarySheetState.filmSaveToast(editing:, form:,
title: work.title))`.

- `problem = Library.filmProblem(form, today:)`, after a press: `Choose
  watched or want to watch.`, `Choose the day you watched it.`, `That day
  is still to come.`, `Give it stars to keep a review: Popfeed keeps a
  review with its stars.`, `A review holds 15,000 characters at most.`
- `blocked = LibrarySheetState.blocked(.films, …)`, at once: `You’re
  offline. Saving to Popfeed needs a connection.`; a new entry while the
  diary isn't read (so no list or item is made twice) `Your diary didn’t
  load, so this can’t be saved yet.` or `Your diary is still loading.`
- Toasts (success, 2.5 s): `Saved.`, `Arrival is in your diary.`,
  `Arrival is on your watchlist.`, `Arrival is off your watchlist.`,
  `Deleted from your diary.` (scratch `14b/screens.mjs` for the title
  ones).

### 8.5 Delete

13's `ConfirmSheet`: title `Delete {title} from your diary?` (`Delete
Arrival from your diary?`), message `It goes from Popfeed too, with its
stars and review.`, `Keep it`, `Delete` → the confirm closes, then (no
account DID → nothing) `await model.run(Library.planFilmDelete(state,
log), done: "Deleted from your diary.")`.

## 9. Shared sheet parts and New tracker’s fields

### 9.1 The presentation

- 11's `.library` overlay presents `LibrarySheet(trackerURI:, uri:,
  film:)` at the `.large` detent, a centred form sheet on iPad (11 §2.8).
  One presentation holds every state: the search, the wait, the form and
  the gone sheet swap inside it (the web swaps components in one
  `ResponsiveSheet`), so the detent never jumps; the keyboard rises over
  the search's rows.
- Each state is a `SheetScaffold(title:, description:, leading:,
  showClose: true, closeDisabled: model.state.saving) { body } footer: {
  … }` (10 §9.7): the body scrolls with 10's scroll edges (`.scrollEdges`,
  10 §6.5, which the scaffold's body applies; the web's `Sheet.jsx`
  `useScrollEdges('y')`), the foot is the scaffold's (no `ScrollFoot`),
  and `closeDisabled` also stops the swipe. The page's parts add no edges
  of their own: they scroll with the tracker's page, whose foot is 12's
  (`.scrollFoot`, 12 §7.2).
  A form's leading is its `CoverView` at its own 36×54 (the web's
  leading slot takes its content's size, 12 from the titles), so the
  head is 10 §9.7's head with a leading: the cover and the titles
  centred on each other, nothing above the titles, title 24/28,
  description 13/18 at 600 `dim` straight under it. The search, the
  wait and the gone sheet have neither a leading nor a description: 10
  §9.7's top-aligned head, the title 26/30 with 4 above it.
- The web loads `LibrarySheet` lazily (`OverlayHost.jsx`' `lazy()`, its
  `Suspense` fallback nothing); the app is one binary and draws it at
  once (11 §2.1: Swift views don't lazy-load).
- The search's body and the form's body take the tracker's label
  (`.trackerLabel(TrackerLabels.colorIdOf(tracker))`, the web's
  `data-label`): the covers, the stars and the bar are the tracker's.
- No leave guard: a swipe, the × or Cancel drops the draft (the web has
  none). No overlay busy claim and no update hold (C-186). Signed out, or
  on an account switch, 11 closes the overlay (11 §2.8).
- The view model is built once per presentation with the payload, and
  `.task { await model.open() }` reads the library (not forced) and the
  grant (`allowed`). `online` is 02's connectivity; the view model reads
  again when the connection returns with the entry `.offline` (§6.1's
  rule).
- Both sheets read `today` from a minute clock (12 §1.4) and write with
  the press's `now` (§2.11).

### 9.2 The router and the gone sheet (`LibrarySheet.swift`)

`LibrarySheetState.route(tracker:)` over the store's tracker for
`trackerURI`, read live (a tracker archived or deleted while the sheet is
open turns it into the gone sheet, as the web re-renders):

- `.book` → `BookSheet(model:, uri:)`; `.film` → `FilmSheet(model:, uri:,
  given: film)`.
- `.gone(title, line)` → `SheetScaffold(title:)` with the line (the status
  style, 14/20 at 400 `dim`, padding 8 6) and the foot `Close`
  (secondary, `.keyboardShortcut(.cancelAction)`):

| Case | Title | Line |
|---|---|---|
| no tracker | `This tracker` | `This tracker is gone.` |
| archived | its name, else `This tracker` | `This tracker is archived.` |
| not a library | its name, else `This tracker` | `Only a Books or Films tracker keeps these.` |

The gone sheet and the wait keep the foot's `Close` beside the
scaffold's ×, as the web does: 10 §9.7's rule for a foot `Close` (both
stay, both named `Close` and both closing the sheet; the foot's carries
`.keyboardShortcut(.cancelAction)` and the × then does not).

### 9.3 The search (`CatalogSearchView.swift`)

```swift
struct CatalogSearchView<Hit: Sendable & Hashable>: View {
  let label: String                       // LibraryWords.find: "Find a book" / "Find a film"
  let prompt: String                      // findHint: "Title, author or ISBN" / "A film’s title"
  @Binding var query: String
  let search: CatalogSearchState<Hit>
  let rows: [CatalogRow]                  // the sheet's rows (§7.2, §8.2)
  let none: String                        // "No books match." / "No films match."
  var focus: FocusState<Bool>.Binding
}

struct CatalogRow: Identifiable {         // app-side: one hit as its sheet draws it
  let id: String                          // the hit's hiveId (a book) or tmdbId (a film)
  let title: String                       // hit.title
  let subtitle: String                    // the line and the mark, joined " · " (§7.2, §8.2)
  let cover: CoverView                    // the leading cover (§6.6)
  let choose: () -> Void                  // §7.2's or §8.2's choose
}
```

Each `CatalogRow` draws as `ListRow(title:, subtitle:, leading: cover,
target: .perform(choose), size: .lg)` (10's), with the chevron of an
interactive row.

- The field: `ConceptSearchField(label:, text: $query, prompt:, size: .md,
  onClear: { query = "" })` (10 §9.5: inside a sheet's content the custom
  field, not `.searchable`, which belongs to a page's
  `NavigationStack`), `.autocorrectionDisabled()` (a title, a name or an
  ISBN), `.submitLabel(.search)`; the keyboard's Search key only hides the
  keyboard (the search runs as you type). Every change of `query` or of
  `online` calls `model.searchChanged(query, online:)`, which waits 350
  ms and searches (§3.7); a chosen work hands it `""`.
- Under it, 20 apart, the status line and the rows:

| `search.status` | Draws |
|---|---|
| `.idle` | nothing |
| `.searching`, no rows yet | `LoadingRegion(label: "Searching") { SkeletonRow() }`, three rows |
| `.searching` with the last search's rows | those rows (kept, §3.7); the web's `aria-busy` on the results has no native counterpart (10 §8.1 maps it for buttons only), and the status line speaks when the answer lands |
| `.done`, rows | `ConceptList(label: label)` of `ListRow(size: .lg)`; `"\(n) found."` announced, not drawn |
| `.done`, none | the line `none` |
| `.offline` | the line `You’re offline. Finding one needs a connection.` |
| `.error` | the line `The search didn’t answer. Try again in a moment.` |

  The words are `search.statusWords(none:)` (§3.7). The line is the
  status style; it is announced whenever its words change to something
  (the web's `role="status"`).
- Keyboard focus: on open, none on a touch screen with no hardware
  keyboard (10 §8.1; the web focuses the field and its touch guard blurs
  it, since no tap brought it into being), so VoiceOver starts at the
  title; with a hardware keyboard the field takes focus on open (the
  web's `initialFocus`). After `Back` the field takes keyboard focus and
  the keyboard rises: the web focuses it a frame after Back, which its
  guard leaves alone (one of 10 §8.1's exceptions).

Vectors (§2.11's table; scratch `14b/screens.mjs`): offline `You’re
offline. Finding one needs a connection.`, error `The search didn’t
answer. Try again in a moment.`, done with none `No books match.`, done
with 3 `3 found.`, with 1 `1 found.`, searching `''`.

### 9.4 Write access: the line, the button and the step-up

- `needsAccess = model.state.needsAccess(allowed: model.allowed)`: a grant
  refused for any of the library's collections (03's `hasWriteAccess`
  over Bookhive's one or Popfeed's four), or a write refused with
  `SCOPE_MISSING` in this presentation. Since #184 that is a session from
  before web D-33.
- The access line, in the form above `said`: `model.state.accessLine`,
  the access error, else `Saving to Bookhive needs your account’s say-so
  once.` / `Saving to Popfeed needs your account’s say-so once.`
  (`LibraryWords.access`); the status style, announced when it changes.
- The access button, in the primary's place: `Let Ethogram save to
  Bookhive` / `Let Ethogram save to Popfeed` (`state.accessButton`,
  `AppInfo.name`), primary, full, busy `Opening your account`
  (`LibrarySheetState.accessBusy`) while `asking`, disabled offline.
  `Remove` and `Delete` are disabled while it shows.
- A press: `await model.ask()`: `beginAsking(collections:)` (clears the
  access error and `retryAfter`; no collections, no request), one
  `auth.requestAccess(info.collections)` naming all of them (Bookhive's
  one, or Popfeed's four), `accessAnswered(outcome)`, then `allowed` read
  again (03 §3.4's `AuthSession.requestAccess(_:)`, C-132).
  The sheet stays open and the draft is kept, whatever comes back:

| Outcome | The sheet |
|---|---|
| `.already`, `.granted` | `refusedScope` cleared and `allowed` read again. When it reads true, the access line goes and the button gives way to the save button of the state (`Save`, `Add to your shelf`, `Log it`, `Add to your watchlist`, or `Take it off your watchlist`); VoiceOver focus moves to it. When it still reads false (the account granted less), the line reads `LibraryWords.access` again and the button stays |
| `.refused(words)` | the line shows `words` (the callback's sentence for another account); the button stays |
| `.cancelled` | nothing changes; focus stays on the button |
| `.failed(e)` | the line shows `AccessWords.words(for: e)`; `retryAfter` is kept (the words carry the wait; the button stays enabled, as on the web) |

**A grant does not retry the save.** On the web the step-up leaves the
page, comes back to the tracker's page with the sheet closed, and the
person opens the sheet and presses the save again. Natively the sheet
stays open on the outcome (C-132), and the port keeps the rule that
matters: a write goes only on a press of the save button. After
`.granted` the draft waits under the save button and nothing is sent
until it is pressed (C-132: an outcome is an addition, not a change of
behaviour). No marker: the web and C-132 settle it.

Vectors (03's `AccessWords`; `useWriteAccess.js#accessWords` copied
verbatim into `14b/screens.mjs`): `SCOPE_PENDING` with `retryAfter` 600
(a partner's collection's whole window) → `Your account’s server needs a
moment to see this connection. Try again in about 10 minutes.`; 30 → `…
Try again in about 1 minute.`; `OAUTH_SESSION_MISSING` → `Sign in again
first, then try once more.`; any other → `That didn’t start. Check your
connection and try again.` The buttons: `Let Ethogram save to
Bookhive`, `Let Ethogram save to Popfeed` (`APP_NAME` at `7ad3c23`).

### 9.5 Saving and the line under the form

- `model.run(ops, done:)` (§3.10): refused while saving; `saving` from
  the press (a cover upload included), the primary busy `Saving`, `Back`,
  `Remove` and `Delete` disabled, the × inert and no swipe. Landed → the
  toast `done` (success, 2.5 s, 02's `ToastCenter`) and the sheet closes;
  the store's forced read refreshes the parts and the count behind it
  (§2.10). Refused → `state.error = LibraryWriteWords.words(code:, app:,
  online:)` (§2.9, §3.8; a stale sheet's `InvalidSwap` among them) and
  `refusedScope` on `SCOPE_MISSING` (§9.4); the sheet stays with its
  draft. What a save writes is §2.5, §2.6 and §2.9: over the network,
  never the outbox.
- `said = LibrarySheetState.said(tried:, problem:, blocked:, error:)`:
  one line (14/20 at 600 `ink`) above the privacy note; it is the save
  button's accessibility hint while it shows (not the access button's,
  nor `Take it off your watchlist`'s, as on the web) and is announced
  when it changes. A problem shows only after a press; `blocked` and a failed
  save's words at once. When it appears after a press the body scrolls it
  into view (a native addition: on the web it can sit under the fold
  while the foot stays).
- Offline: `blocked`'s words show and the foot is disabled: `Save` (`Add to
  your shelf`, `Log it`, `Add to your watchlist`), `Delete` or `Remove`,
  `Take it off your watchlist` (while blocked at all) and the access button.

### 9.6 The review's cap

`ConceptTextArea(maxLength: 15000)` counts UTF-16 units (10:
`text.utf16.count`, as the web's `maxLength`), and its `CharCount` shows
`{n} characters left` from 12,000 units (the last 20%). A grapheme is at
least one UTF-16 unit, so a review typed here never passes Bookhive's
15,000 graphemes; `A review holds 15,000 characters at most.` (graphemes,
`String.count`, §2.4) arises only from a longer review written in Popfeed
(its limit is 100,000 bytes) or elsewhere. Such a stored review is never
cut: 10 §9.5's cap is a browser's `maxLength`, so an edit that makes the
text longer and over 15,000 units is cut to the cap when the text was
within it before, and put back as it was when it was already over;
opening, reading and saving it never changes it, and `CharCount` reads
`0 characters left`.

### 9.7 New tracker's fields (`LibraryDraftFields.swift`)

```swift
struct LibraryDraftFields: View {
  let library: LibraryID                  // Library.libraryOf(substrate:connection:) of the draft
  @Binding var backfill: Bool             // the draft's connectionBackfill
}
```

12 §11.4 draws it in Details after `Name` and `Colour` for a Books or
Films draft, and on the one page (`/trackers/new/all`) under How you log
it (the web's `InputFields`, New tracker only; a tracker's settings draw
§6.5 there instead). A stack, 14 apart (18 on iPad, the web's `.stack`
from 1000):

1. `Toggle(isOn: $backfill) { CheckboxLabel(title: importLabel,
   description: importNote) }` with 10's `CheckboxToggleStyle`: `Count the
   books you’ve already finished` with `From your Bookhive shelf, each on
   the day you finished it.`; `Count the films already in your diary`
   with `From your Popfeed diary, each on the day you watched it.` On at
   the start (05's `pickLibrary` sets `connectionBackfill`).
2. `PrivacyNote(kind: .public)`: `Books you add are saved to your Bookhive
   shelf, where anyone can see them.` / `Films you log are saved to your
   Popfeed diary, where anyone can see them.` (`LibraryWords.kept`).

No prompt, unit, precision or quick picks (12 §11.4). What Create does
with `backfill` (the past brought in, or deferred offline) is 12 §11.7's.

## 10. Accessibility and native idioms

### 10.1 The sheets

- The scaffold's title is a header and VoiceOver starts on it (10 §9.7);
  the cover beside it is hidden; the description is static text.
- `Cancel` and the foot's `Close` carry `.keyboardShortcut(.cancelAction)`
  (Esc on an iPad keyboard), and the × then does not (10 §9.7); a
  form's foot has neither, so its × carries it. The confirm sheet on top
  owns Esc while it shows.
- A swap inside the presentation moves VoiceOver focus to the new title:
  choosing a work, a wait turning into the form. After `Back` the search
  field takes focus (§9.3). After a grant, focus goes to the save button
  (§9.4).
- On close, focus returns to the opener (native). When the opener is gone
  (the row of a book just removed, of an entry just deleted), focus goes
  to the page's header (10 §9.7's rule).
- Status lines are announced politely when their words change
  (`AccessibilityNotification.Announcement`, the web's `role="status"`):
  the search's, the wait's, the access line, `said`, and `It’s on your
  watchlist.`

### 10.2 Rows

One element per row (10 §9.6's `ListRow`), `.isButton`, label the title.
A search row and a watch row (the text form) read their subtitle as the
value. A shelf row and a diary row (drawn slots, whose subtitle and value
are hidden) read the `a11yValue` §6.3 and §6.4 pass: the subtitle's lines
joined `, ` and then, on a diary row, the stars' words
(`A11yText.starText`: the web's read-only `role="img"` inside the
button). The bar is decorative (passed without a label). Read as (scratch `14b/screens.mjs`): a
search row `Piranesi`, `Susanna Clarke · 2020 · 245 pages · On your
shelf · Reading`; a shelf row `r1`, `A, Page 120 of 245`; a diary row
`One`, `15 Dec · Reviewed, 2001 · D, 4 stars`; a watch row `Eight`.

### 10.3 Controls

- `StarRating`: one adjustable element (10 §9.4): label `Your stars` (the
  visible label's words; the web's `labelledBy`), value
  `A11yText.starText(v)` (`No stars`, `½ star`, `3½ stars`), a swipe up
  or down a half star, an iPad keyboard's keys as 10 lists. The visible
  `Your stars · optional` stays static text before it. `Clear` reads
  `Clear your stars, 3½ stars`.
- `Shelf` and `Watched or want to watch`: 10's `ChipRadioGroup`, a
  container labelled by the legend (the film's hidden), each chip a
  button with `.isSelected`.
- Dates: native `DatePicker`s labelled `Started`, `Finished` and `The day
  you watched it`; the day's chips sit in a container labelled `The day
  you watched it` (`DayPicker`'s hidden legend). The optional `Started`'s
  clear button is 12 §10.5's.
- `On page`, `Pages`: number pads, labelled with their notes as 10's
  `ConceptField`.
- `Open in Bookhive`: a link (`.isLink`), 44 pt high.
- The access button's busy state reads `Opening your account`; a busy
  save `Saving` (10's `ConceptButtonStyle`).

### 10.4 The page's parts

- Section titles are headers at `headingLevel` (empty states at the next
  level), 10's `SectionBlock` and `EmptyState`.
- `LoadingRegion`: its blocks hidden, it posts its label once shortly
  after it appears and is never marked busy (10): `Loading your shelf` /
  `Loading your diary` (`Searching` in a sheet).
- The failed and offline states are `live`: announced once as they appear.
- `Show all {n}`, `Show the month before`, `Show earlier months`: buttons;
  focus moves as §6.3 and §6.4 say.
- The capped note is static text after the last section.

### 10.5 Covers

Decorative (§6.6). The packet's "covers as images with alt text" is
answered by the web's choice, kept: the title beside each cover names the
work, so a label would say it twice.

### 10.6 Dynamic Type, colour, motion

- Rows wrap; covers stay 36×54; the two date fields and the two page
  fields stack at accessibility text sizes (`dynamicTypeSize
  .isAccessibilitySize`); the foot's buttons wrap (10's scaffold); the
  stars keep their fixed boxes (10).
- Tokens only (10): a cover's `l.tint` and `l.mark`; `said` is ink at
  600, never red; status is never a colour.
- No motion of its own: the system's sheet, the scaffold's edges.

### 10.7 Web to iOS

| Web (`7ad3c23`) | iOS |
|---|---|
| `ResponsiveSheet` (a sheet, a centred dialog from 1000px) | `.sheet` at `.large` with `SheetScaffold`; iPad `.presentationSizing(.form)` (11 §2.8) |
| `lazy(() => import('LibrarySheet.jsx'))` in `OverlayHost`, `Suspense` fallback nothing | none: one binary, drawn at once (§9.1) |
| a second `ResponsiveSheet` to confirm | 13's `ConfirmSheet` over the sheet (C-39) |
| `SearchField` in the sheet | `ConceptSearchField` (10 §9.5) |
| `<input type="date" max={today}>` | a compact `DatePicker` up to today; an optional one with a clear button (12 §10.5) |
| `inputMode="numeric"` and the digit filter | `.keyboardType(.numberPad)` and the same filter |
| `<img loading="lazy">` over `useAvatarUrl` | `AsyncImage(request:)` (23 §6.14) over 05's `ImageService`: a `getBlob` URL `.returnCacheDataElseLoad`, any other address the default policy (§6.6) |
| `<a target="_blank">` Open in Bookhive | `openURL` |
| `role="slider"` StarRating | an adjustable element (10 §9.4) |
| `role="status"` lines | announcements |
| `useMinute` | `TimelineView(.everyMinute)` (12 §1.4) |
| `useSheetBusy`, `setOverlayBusy` | none (C-186) |
| `requestAnimationFrame(() => field.focus())` after Back | `@FocusState` set after the swap |
| the step-up's trip away and back | 03's `requestAccess` in an authentication session; the sheet stays (C-132, §9.4) |

### 10.8 Shots

No artboard: build from the JSX, spec §6 "Books and films" and this
file, and check against the web harness's `--variant library`
(`detail:Books`, `detail:Films`; `--writes` shows a save; never with
`--variant pace`), in both themes and sizes. Natively, `#Preview`s and the
F7.2 shots run over a fake `LibraryStoreEnvironment` holding §5.1.6's
shelf and §5.1.9's diary and watchlist, and a fake catalogue (no
network), for each row of §6.2, §7.1 and §8.1, plus the access line and
button, asking, a problem after a press, blocked offline, a failed save
and each confirm.

## 11. Open questions

None blocks a build step; the port follows the web on each until the
owner says otherwise. 12 §12.4 carries items 1 and 3 from the trackers'
side; items 5 to 10 are spec §10.34's.

1. **Someone else's Books or Films tracker.** Web: `RemoteTracker` reads
   it as a connected amount (`What it tracks` · `An amount`), with no
   `Kept in` row and no shelf or diary (the owner's records are public in
   Bookhive or Popfeed, but nothing reads them), signed in and signed out;
   Track this too copies the connection (`connectedAt` stamped now,
   `backfilledAt` dropped: 02's `copyTracker`), so the copy is a Books or
   Films tracker of your own, counting your own shelf or diary from now,
   with no past brought in until its settings' `Count the books you’ve
   already finished` (`Count the films already in your diary`) is pressed
   (12 §9.3). Spec §6 says nothing of either. Default: the web's.
2. **Home's `+ Log` picker.** Web: `loggableTrackers` leaves every
   connected tracker out, Books and Films with them, since `refusalFor`
   refuses them: `Books is kept in Bookhive. Add a book on its page.`,
   `Films is kept in Popfeed. Log a film on its page.` (vectors, scratch
   `14b/screens.mjs`: `loggableTrackers([Books, Films, Water])` →
   `[Water]`). Their rows' one tap (`Add`, `Log`) and the page's foot open
   the sheet instead. Spec §6 says nothing of the picker. Default: the
   web's (no picker entry, 11 §8.1; `…/log` opens 11's log sheet with that
   refusal, 12 §7.5).
3. **A hand-built connection that matches a library's.** Web: no flag; a
   From another app connection counting Bookhive's finished books, or
   Popfeed's diary of movies, is a Books or Films tracker everywhere once it
   is made: its settings show `LibrarySectionView` in the editor's place,
   with no Disconnect. New tracker keeps From another app's form until then
   (00 C-256; 12 §10.9). The rule is §2.1's
   `libraryOfConnection`: a count (`metric` absent, falsy or `count`) of
   `buzz.bookhive.book` with a condition `status` (`op` `eq`, absent or
   empty) `buzz.bookhive.defs#finished`, or of `social.popfeed.feed.log`
   with `creativeWorkType` `movie`; other conditions beside it and its
   date field don't matter (§5.1.1 rows 7 and 22). Its count still reads its
   own connection, so it counts on its own date field (`createdAt` when
   it names none), not the library's. Its settings stay as they are until
   the record can say how it was made (web-faults.md §1, A). Default: the web's.
4. **What Siri says.** 21 leaves Books and Films out of its logging
   queries, so `IntentFailure.connected` is reached only by a stale
   entity id: `{name} fills itself from another app, so it can’t be
   logged by hand.` (21 §7). The web's nearest are item 2's. Default:
   21's line. No intent adds a book or logs a film (D-31 names none).
5. **Posters and TMDB.** Web: a film is found through Wikidata (TMDB and
   IMDb ids, no key, no fee) and draws its glyph on the tint; a diary row
   draws a `poster` blob or `posterUrl` only when Popfeed itself wrote
   one. TMDB's API is free for non-commercial use with its attribution;
   commercial use needs an agreement with TMDB, so posters wait on the
   owner's call (spec §10.34, the web's own open question). Default: no
   TMDB; the glyph.
6. **TV and books in Popfeed.** Popfeed keeps shows, episodes, books and
   games in the same diary; Films counts and finds only films
   (`creativeWorkType` `movie`), and Books goes to Bookhive alone.
   Default: the web's.
7. **A book is not a card.** A finished book or a logged film reaches
   Friends only as the count's entry (no title, cover or review), and
   posting one to Bluesky is left to those apps; counted history
   (`backfill`) stays off the feeds. Default: the web's.
8. **Bookhive's catalogue only.** A book Bookhive can't find can't be
   added here (an invented `hiveId` is dropped by Bookhive); add it in
   Bookhive and it shows here on the next read. Default: the web's.
9. **Read each time.** The shelf and the diary are read from the network
   when the page or a sheet opens, at most 4,000 records (`Only your
   latest 4,000 show here.`), never kept for offline (the port persists
   nothing, §2.10); the count is kept as any connected tracker's.
   Default: the web's, which reads again when the connection comes back too
   (§6.1).
10. **Another device's edits** land on the next read; a write from a
    stale sheet is refused by `swapRecord` and says to try again
    (`LibraryWriteWords`, §2.9). Default: the web's.

---

## Verification log

2026-12-17, web `7ad3c23` (the working tree's `src/` and `scripts/`),
Node 22 (`/opt/node22/bin/node`). Scratch:
`<scratch>/s09p10/14a/`.

- `node scripts/check-library.mjs`: 119/119.
- The same bench as a scratch copy (`bench-london.mjs`: imports made
  absolute, its zone line set to `Europe/London`): 117/119; the two
  failures are L68's `an instant is still its local day` and `finished
  books counted on the local day finished`
  (`{"2026-12-10":1,"2026-12-11":1}`).
- Vectors computed by importing the web modules by absolute path, under
  the bench's zone and NOW: `vectors.mjs` (`library.js`,
  `connection.js#deriveEntries` and `recordLocalDate`, `catalogService.js`'
  pure parts, `libraryService.js#writeWords`; 145 lines out, rerun under
  London for the differences named in §5), `extra.mjs` (28 edge rows),
  `svc.mjs` (`runOps`, `listAll`, `listCollections`, `uploadCover`,
  `searchBooks`, `searchFilms` over fake agents and a fake `fetch`),
  `rows05.mjs` (05's rows, L360), `shelfwords.mjs` (a verbatim copy of
  `BookSheet.jsx#onShelfWords`), `storeharness/run.mjs`
  (`libraryStore.js` at `7ad3c23` with stubbed `trackerStore`,
  `libraryService` and React; the web's behaviour, faults included).
- §5's citations checked by a script against the bench: 126 `L<n>
  `<label>`` citations, 0 whose line does not hold its label; each of
  the bench's 119 `ok(` lines is cited in §5 (0 missing).
- §5 holds 291 numbered rows: §5.1 181, §5.2 8, §5.3 28, §5.4 18, §5.5
  45, §5.6 11.
- Strings checked by `grep` against the source: `LIBRARY_WORDS` (both
  libraries), the sheets' toasts, status and search words, the access
  words, `LibraryParts.jsx`' words.
- Read for the Swift names: 00 §3.10 (`JSCalendar`, `LocalDay`, `ISOTime`),
  01's `JSONValue`, 02 §3.4, §3.8, §3.10 and §5.37 (`syncLibraryCount`,
  the resets, the library rows), 03 §3.2 (`AppConfig`), §3.3
  (`XRPCError`, `HTTPTransport`), §3.4 (`RequestAccessOutcome`,
  `AccessWords`), §3.5 (`RepoAgent`), §3.7 (`HTTPStatusError`), §5.2 and
  §5.17 (`hasWriteAccess`'s list rows), 05 §3.1 (`Connections`,
  `GlyphName`).

Sections 6 to 11, 2026-12-17, the same web and Node. Scratch:
`<scratch>/s09p10/14b/`.

- Read in full at `7ad3c23`: `LibraryParts.jsx` (218 lines),
  `LibrarySection.jsx` (58), `Cover.jsx` (26), `Library.module.css` (190),
  `BookSheet.jsx` (291), `FilmSheet.jsx` (307), `LibrarySheet.jsx` (114),
  `LibraryDraftFields.jsx` (29); again for the views, `useLibrarySheet.js`,
  `useCatalogSearch.js`, `libraryStore.js` and `useWriteAccess.js`; for
  the primitives and the places, `ui/Sheet.jsx` and `Sheet.module.css`,
  `SearchField.jsx`, `TextArea.jsx` (`countShows`), `DayPicker.jsx`,
  `ProgressBar.jsx`, `useAvatarUrl.js`, `utils/mobileAutofocus.js`,
  `tracker/settings/Form.module.css` and `Sections.jsx`,
  `TrackerBody.jsx` (`LibraryParts`' two places), `Tracker.jsx`,
  `TrackerSettings.jsx`, `RemoteTracker.jsx` (`What it tracks`),
  `trackerStore.js#copyTracker` and `backfillWithFeedback`, `tokens.css`
  and `base.css` (sizes and weights); spec §6 "Books and films" and §10.34.
- `node scripts/check-library.mjs` again: 119/119.
- `screens.mjs` (the bench's fixtures for L95, L124 and L200 copied
  verbatim, its NOW; `BookSheet.jsx#onShelfWords`, the search's status
  words and `useWriteAccess.js#accessWords` copied verbatim, the rest
  imported by absolute path): 36 lines under `America/Los_Angeles`
  (`la.txt`) and under `Europe/London` (`london.txt`), identical but for
  the zone line; rerun after the edits, unchanged. Every vector in §6 to
  §11 is one of its lines.
- `strings.py`: of the 901 code spans in §6 to §11 (code blocks left
  out), the 133 that read as words (a capital, then a space or a curly
  apostrophe) checked against the library screens, `library.js`,
  `trackerPageLog.js`, `useWriteAccess.js`, `trackerStore.js`, the
  primitives, `RemoteTracker.jsx`, 21 and `screens.mjs`' output: 122
  found as written; the other 11 are composed and each was checked by
  hand (the two `Your {app} …didn’t load` titles, the two `{app} keeps it
  …` messages and the announcement joining one pair; `Brought in 3
  days.`; `toLocaleString`'s `15,000`; `Your stars · optional`, a label
  and its note; 12's `Finish by`; `An amount` capitalised as
  `RemoteTracker` does; 03's minute words).
- No em dash in the file; no provisional ruling or question id and no
  ruling or question marker; every table row in the file has its
  header's columns (code spans and escaped bars set aside).
- Read for the places and the names: 00 C-39, C-132, C-186 and
  `URIComponent`; 10 §6.5, §8.1, §9.2, §9.4 (`ChipRadioGroup`,
  `DayPicker`, `StarRating`), §9.5 (`ConceptField`, `ConceptTextArea`,
  `ConceptSearchField`), §9.6 (`ListRow`, `SectionBlock`, `EmptyState`,
  `LoadingRegion`, `PrivacyNote`), §9.7 (`SheetScaffold`), §9.8
  (`ProgressBar`); 11 §2.8, §2.16, §8.1, §8.2; 12 §1.4, §7.2, §7.3, §7.5,
  §9.3, §10.5, §10.9, §11.4, §11.7, §12.4; 21 §6.3, §7.1; 23 §6.14; 24
  §8.6; 05's `ImageService`.

The front matter and sections 0 to 5 again, 2026-12-17, the same web and
Node, read against the JS by a second reader. Scratch:
`<scratch>/s09p10/v14-model/`.

- Recomputed: every row of §5.1, §5.3 and §5.6, §5.2 rows 1 to 7, §5.4
  rows 1 to 12 and the web's behaviour behind rows 13 and 15, and §5.5
  rows 14, 18, 24 and 31; §5.5's other rows (the port's state types) read
  against §2.11's rules and the sheets' code, and §5.4 rows 13 to 18 and
  §5.2 row 8 are the port's own. `v1.mjs` (§5.1, 181 rows in 187 checks under
  `America/Los_Angeles`, 186 under `Europe/London` with the London
  values the rows name), `v2.mjs` (§5.2 rows 1 to 7, §5.3's 28 rows: 37
  checks over a fake `fetch` and a fake agent), `store/run.mjs` (§5.4
  rows 1 to 12 and the web's rows 13 and 15: 21 checks, `libraryStore.js`
  over stubs), `rows05.mjs` (§5.6's 11 rows: 13 checks through 05's
  modules), `s55.mjs` (§5.5 rows 14, 18, 24 and 31, the web's TypeError
  for a status of 5). 0 differ.
- §5.5's 46 quoted strings checked against the sheets, `LibraryParts.jsx`,
  `libraryService.js` and `useWriteAccess.js`: 39 found as written, the 7
  composed ones (`Let {APP_NAME} save to {app} first.`, the `InvalidSwap`
  sentence, `On your shelf · Didn’t finish`, the two `didn’t load` titles,
  `{app} keeps it …`) read in their templates.
- The exports of the six modules against §1's tables (all 58 of
  `library.js` listed) and their importers by `git grep` at `7ad3c23`.
- Every "NN §x.y" this spec cites exists in 00, 02, 03, 05, 10, 11, 12,
  21, 23 and 24 (the ask rows and `hasWriteAccess`'s list rows are 03
  §5.17's, not §5.2's); the headings match names.md's; no
  TrackerKit type here is declared by another spec, and the app's nine
  views and view model collide with none (C-25). No em dash, no marker,
  no trailing space.

Sections 6 to 11 and the whole document again, 2026-12-17, the same web
and Node, read against the JSX by a second reader. Scratch:
`<scratch>/s09p10/v14-screens/`.

- Read again at `7ad3c23`: the library screens, `useLibrarySheet.js`,
  `useCatalogSearch.js`, `useWriteAccess.js`, `libraryStore.js`; for the
  places, `InputFields.jsx`, `OnePage.jsx`, `create/Steps.jsx`,
  `ui/Sheet.module.css` (`.withLeading`), `tracker/settings/Form.module.css`
  (`.stack`), `ListRow.jsx`, `DayPicker.jsx`, `TextArea.jsx`,
  `StarRating.jsx`; `trackerPageLog.js#dayChoiceFor` beside
  `FilmSheet.jsx#dayChoice` (they differ on `""`).
- `recompute.mjs`, written apart from `14b/screens.mjs` (the bench's
  fixtures, `starText` and `accessWords` read out of their files): 35
  groups, one per vector line of §6 to §11, 70 values, under
  `America/Los_Angeles` and `Europe/London`; 0 differ from the spec, and
  the two zones agree. `check-library.mjs`: 119/119.
- `strings.py`: 908 code spans in §6 to §11, 141 that read as words; 121
  found as written, the other 20 composed or another spec's (the two
  `didn’t load` titles, the two `{app} keeps it …` messages and their
  announcement, the shelf's and the diary's row labels, `Brought in 3
  days.`, 12's `Finish by`, 03's minute words, `Your stars · optional`,
  `An amount`, `+ Log`), each read by hand.
- `xrefs.py`: 55 "NN §x.y" citations, every one a heading of its spec;
  this spec's own citations all exist.
- Read for the names: 00 C-25, C-186, `URIComponent`, `LocalDay`; 01
  `BlobRef`, `EntryImage`; 02 `backfillWithFeedback`, §5.20; 03 §5.2 row
  30; 04 `TrackerLabels`; 05 `DayChoice`, `TrackerPageLog`; 10 §9.4
  (`DayPicker`, `StarRating`), §9.6 (`ListRow`, `ActionTarget`), §9.7
  (`SheetScaffold`); 11 §2.8; 12 §1.4, §11.4.

The reconcile, 2026-12-17, the same web (`git diff 7ad3c23 -- src/
scripts/` empty) and Node 22. Scratch:
`<scratch>/s09p10/reconcile/r14/`.

- Read again at `7ad3c23`: `LibraryParts.jsx`, `BookSheet.jsx` (the
  save and the cover upload), `FilmSheet.jsx` (`DayPicker`'s props),
  `useWriteAccess.js`, `useLibrarySheet.js` (`returnPath`),
  `OverlayHost.jsx` (the lazy `LibrarySheet`), `libraryStore.js`,
  `useCreateTracker.js` (no spaces for a library), `catalogService.js`,
  `libraryService.js#uploadCover`, `library.js#libraryOfConnection`.
- `handbuilt.mjs` (`library.js` imported, `TZ=America/Los_Angeles`):
  §5.1.1 row 22's seven connections, through `libraryOfConnection` and a
  draft's `libraryOf`; the two agree. `check-library.mjs`: 119/119.
- Read for the names: 10 §8.1, §9.4 (`DayPicker`, `StarRating`), §9.5
  (the cap), §9.6 (`ListRow`'s drawn slots and accessibility), §9.7 (the
  head with and without a leading, the foot `Close` rule), §13
  (`A11yText.starText`); 00 §3.8 (`StoreClock`, `IDSource`), §3.15,
  C-132, C-186; 02 §3.4 (`did`, `syncLibraryCount`), §3.10; 03 §2.7,
  §3.2, §3.3, §3.4 (`BFFClient.agent(as:)`, `AuthSession.client`), §3.5
  (no typed `swapRecord`), §3.7, §5.2 row 30; 05 §4.2, §5.15, 2.21.2,
  and the sections carrying §5.6 (5.5.3, 5.8, 5.9, 5.17); 11 §2.8 and its
  no lazy-load line; 12 §7.3, §10.9, §11.4, §11.5. Every other spec's
  call of this spec's names (01, 02, 03, 05, 11, 12, 20, 21, 25) names
  one §3 declares.
- `xrefs.py` again: 64 "NN §x.y" citations, every one a heading of its
  spec; the new list-form citations (`12 (§7.3, §10.9, §11.4)`, `11 (…,
  §2.8)`, 03's and 05's) checked one by one.
- §5 holds 292 numbered rows: §5.1 182, §5.2 8, §5.3 28, §5.4 18, §5.5
  45, §5.6 11.

The reconcile's leftovers, 2026-12-18, the same web (`git diff 7ad3c23
-- src/ scripts/` empty) and Node 22. Scratch:
`<scratch>/s09p10/reconcile/f14/`.

- Eight leftover items checked against this file, the web and the specs
  they came from: three applied (§3.9's container names; §11 item 4's
  words, with the list of what other specs carry; §6.6's cache policy,
  with §10.7's row),
  five already in place (§6.3 and §6.4's drawn-slot rows; §8.3's
  `range: ...today` with §9.1, §9.2 and §9.6's citations of 10 §9.7 and
  §9.5; §5.1.2's `ConnectionConfig(raw:)` for §5.1.16; §3.8's raw
  procedure under 03 §3.5, settled in the list; the verification log's
  03 sections).
- Read for the names: 00 §3.15 (`libraries`, `signOut: StoreSignOut`);
  03 §3.2 to §3.5, §3.7 (each type cited at its section); 05's
  `Connections.deriveEntries(_:connection:scale:since:cal:)` (its
  `connection: ConnectionConfig?`); 10 §9.4 (`DayPicker`'s `range`),
  §9.6 (`ListRow`'s drawn slots), §9.7 (the head and the foot `Close`);
  21 §7 (`IntentFailure.connected`, `can’t`); 23 §6.14 (a `getBlob` URL
  content-addressed, `AsyncImage` caching by the server's headers).
  `Cover.jsx` and `useAvatarUrl.js` read again: the `<img>` takes the
  resolved blob URL or the given address, with the browser's caching.
- `check-library.mjs` under `America/Los_Angeles`: 119/119. No vector
  changed; §5 still holds 292 rows.

---

## Update log

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

This spec is new in this update. #177 (P9.2, P9.3) touched none of its
files.

| Section | Change | From/Rests on |
|---|---|---|
| Front matter, §0 | Update (2026-12-17, web `7ad3c23`): new. The scope, the sources read and the bench; twelve facts (a library only by its connection, the partner's record the truth, network writes with `swapRecord`, find before create, no invented id, never in a space, the public searches, the step-up, stars 1 to 10, bare dates, the store's two faults not kept, `reviewFor` as the web runs it). | packet 176-14-front; D-31, P10.1 to P10.3, architecture rule 16, `docs/books-and-films.md` |
| §1.1 to §1.8 | Update (2026-12-17, web `7ad3c23`): new. Every export of the six modules with its callers, the screens and the callers in other specs. | 176-14-inventory; the files at `7ad3c23` |
| §2.1 | Update (2026-12-17, web `7ad3c23`): new. `LIBRARIES`, `LIBRARY_WORDS` verbatim, the lookups and `libraryOfConnection`'s rule. | 176-14-library-model; check-library L54, L393 |
| §2.2 | Update (2026-12-17, web `7ad3c23`): new. Stars. | 176-14-stars; L90 |
| §2.3, §2.4 | Update (2026-12-17, web `7ad3c23`): new. Dates (bare days, noon instants) and text (graphemes, the review caps, names). | 176-14-dates-text; L68 |
| §2.5 | Update (2026-12-17, web `7ad3c23`): new. Books: the statuses, the catalogue, the draft, the problems, the record, the shelf. | both 176-14-books items; L95, L124, L149, L168 |
| §2.6 | Update (2026-12-17, web `7ad3c23`): new. Films: the catalogue, the works, the lists, `reviewFor`, the diary, the draft, the plans. | both 176-14-films items; L95, L200, L226, L236 |
| §2.7 | Update (2026-12-17, web `7ad3c23`): new. The head, row and tile with no goal; the parts under the head (the model half of §6: the words, the sections, the cover rule, `LibrarySection`, `LibraryDraftFields`). | 176-14-head-row-tile; the model half of 176-14-page-parts; L325, L360 |
| §2.8 | Update (2026-12-17, web `7ad3c23`): new. The catalogue, the exact SPARQL text, the search as you type. | 176-14-catalog; L95 |
| §2.9 | Update (2026-12-17, web `7ad3c23`): new. `listAll`, `listCollections`, `runOps`, `uploadCover`, `writeWords`. | 176-14-write; L289 |
| §2.10 | Update (2026-12-17, web `7ad3c23`): new. The store at `7ad3c23`, the count after a read, and the port's fix of its two faults (a forced read never joins; a read is current only when still the newest for its key, no reset since, the same account). | 176-14-store; L345; the task; 02 §3.8, §3.10 |
| §2.11 | Update (2026-12-17, web `7ad3c23`): new. The sheet's model: the router and the gone sheet, `run`, the step-up in the app (C-132), the search words, the book and film sheets' rules, blockers, toasts and words. | 176-14-sheet-model; the model halves of 176-14-book-sheet, 176-14-film-sheet, 176-14-shared-sheet; L339; 03 §5.17's ask rows |
| §2.12 | Update (2026-12-17, web `7ad3c23`): new. Bookhive's and Popfeed's record shapes as the code reads and writes them. | `library.js`; `docs/books-and-films.md` |
| §3.1 to §3.10 | Update (2026-12-17, web `7ad3c23`): new. The Swift mapping: `Util/Trackers/Library.swift` split into books and films files, `CatalogSearchState`, `LibrarySheetState`, the two services, the store, the app's view model and folder. | the round's fixed names; 00, 01, 02, 03, 05 |
| §4 | Update (2026-12-17, web `7ad3c23`): new. Port order L1 to L7 and the app step. | §3 |
| §5.0 to §5.6 | Update (2026-12-17, web `7ad3c23`): new. 291 rows: every assertion of check-library (119, L54 to L393) and the computed rows; the zone pinned to Los Angeles; 2 of 119 fail under London. | check-library; scratch `14a/` |
| Front matter (sections 6 to 11) | Update (2026-12-17, web `7ad3c23`): the builds-on list gains 05's `ImageService`, 10's primitives the screens draw with, 11, 12, 13 (`ConfirmSheet`, C-39) and 23 §6.14; the screens' words computed from the bench's fixtures and read the same under London. | scratch `14b/screens.mjs` |
| §6.1 to §6.4 | Update (2026-12-17, web `7ad3c23`): new. `LibraryPartsView`: where 12 places it (the history's place on your own page, not compact), its states (loading rows only for a read nobody pressed for; Try again keeping its card and focus while it runs, `Loading again`; offline `It loads once you’re back online.`, read again on reconnect; failed), the shelf's parts (`Reading now`, `Want to read`, `Finished`, `Didn’t finish`, `On your shelf`) with their rows and the capped note, Films' `Want to watch` then a section per month, each row opening the sheet. | 176-14-page-parts; `LibraryParts.jsx`, `Library.module.css`, `TrackerBody.jsx`; L325, L360; §2.7, §2.10 |
| §6.5 | Update (2026-12-17, web `7ad3c23`): new. `LibrarySectionView`, settings' `From another app` section on a library tracker: `Kept in` and `Counts`, `Count the books you’ve already finished` / `Count the films already in your diary` with 02's toasts until `backfilledAt`, the offline note; no editor, no Disconnect. | 176-14-page-parts; `LibrarySection.jsx`, `Sections.jsx`, `trackerStore.js#backfillWithFeedback` |
| §6.6 | Update (2026-12-17, web `7ad3c23`): new. `CoverView`: 36×54 (the web's `md` and `lg` have no caller and are not ported), the address through 05's `ImageService` from the record's blob, else the catalogue's url, the tint while it downloads, the glyph with no address or on failure, hidden from VoiceOver. | `Cover.jsx`, `useAvatarUrl.js`; 23 §6.14 |
| §7.1 to §7.5 | Update (2026-12-17, web `7ad3c23`): new. Add a book: the states (search, wait, new book, editing, saving, confirm) and the wait's lines, the search's rows, the form (shelf, dates, pages, stars, review, owned; the read edition's id escaped by `URIComponent.encode`), the foot and the words under it, Remove behind `ConfirmSheet`. | 176-14-book-sheet; `BookSheet.jsx`; L95, L124, L149, L168; §2.5, §2.11 |
| §8.1 to §8.5 | Update (2026-12-17, web `7ad3c23`): new. Log a film: the states and the wait's lines, the search's rows, the form (`DayPicker` over TrackerKit's `DayChoice` (05's) and a `Date` bound through `LocalDay`, stars, review, spoilers, rewatch, watchlist), the foot with `Take it off your watchlist`, the problems, blockers and toasts, Delete behind `ConfirmSheet`. | 176-14-film-sheet; `FilmSheet.jsx`; L95, L200, L226, L236; §2.6, §2.11 |
| §9.1 to §9.7 | Update (2026-12-17, web `7ad3c23`): new. The presentation (11's `.library` at `.large`, `SheetScaffold`, 10's scroll edges, the leading cover), the router and the gone sheet, the search (`ConceptSearchField`, 350 ms, the status words, results kept while searching), write access (the line, the button, the step-up: a grant waits for another press, no retry, under C-132), saving and the said line, the review's cap, New tracker's fields. No overlay busy claim (C-186). | 176-14-shared-sheet; `LibrarySheet.jsx`, `useLibrarySheet.js`, `useCatalogSearch.js`, `useWriteAccess.js`, `LibraryDraftFields.jsx`; C-132, C-186; L289, L339 |
| §10.1 to §10.8 | Update (2026-12-17, web `7ad3c23`): new. VoiceOver labels and announcements for the sheets, rows, controls (`StarRating` adjustable), the page's parts and covers; Dynamic Type, colour, motion; the web-to-iOS idioms table; the shots (`--variant library`, `#Preview`s and F7.2 over a fake store and catalogue). | 176-14-a11y-open; 10 §8.1, §9 |
| §11 | Update (2026-12-17, web `7ad3c23`): new. Ten open items, each with the web's behaviour and the port's default: someone else's Books or Films tracker, Home's `+ Log` picker, a hand-built connection that matches a library's, what Siri says (21's `IntentFailure.connected`), and spec §10.34's posters and TMDB, TV and books in Popfeed, a book not a card, Bookhive's catalogue only, read each time, another device's edits. | 176-14-a11y-open; spec §10.34; the inventory's not-settled list; `RemoteTracker.jsx`, `trackerStore.js#copyTracker`; 12 §12.4, 21 |
| Verification log | Update (2026-12-17, web `7ad3c23`): new; sections 6 to 11 add their reads, `check-library` again, `screens.mjs` under both zones and the string check. | this update |
| §1.1 to §1.4, §2.5, §2.9, §2.11, §3.1, §3.4, §4, §5.0, §5.1.15, §5.1.16, §5.5, Verification log | Update (2026-12-17, web `7ad3c23`): verified against the JS (the front matter and §0 to §5). The inventory's callers are the importers at `7ad3c23` (`BOOKHIVE_BOOK`, `LIBRARIES`, `LIBRARY_IDS`, `LIBRARY_WORDS`, `libraryById`, `libraryOfConnection`, `libraryOf`, `cleanStars`, `starWords`, `dayWords`, `BOOK_STATUSES`, `filmFromRecord`, `filmQuery`, `MAX_PAGES`, `useLibrary`); `bookRecord`'s base copies `book.identifiers` when truthy and stamps `createdAt` as an ISO string; `writeWords`' last two rows cover no error too; `onShelfWords` throws only on a status present and not a string; the `tid` counter resets at §5.1.12, which §3.4 cites; §5.1.15 row 6 cites §5.6 row 8; 03's ask rows and `hasWriteAccess` list rows are cited at 03 §5.17; §4 runs §5.1.16 at L1 and §5.1.17's words once L2 to L4 are in, and L7 needs L6 (`LibraryStatus`). | `library.js`, `libraryService.js`, `libraryStore.js`, `BookSheet.jsx`, `check-library.mjs`; `git grep` of the importers |
| Front matter, §3.1, §3.10, §6.2, §6.4, §7, §7.2, §8, §8.1, §8.3, §9.1, §9.3, §9.7, Verification log, For 00 and the README | Update (2026-12-17, web `7ad3c23`): verified against the JSX (sections 6 to 11 and the whole document). The builds-on list names every other spec's type the views use (00 `URIComponent`; 01 `BlobRef`, `EntryImage`; 02 `backfillWithFeedback`, `ToastCenter`, `ConnectivityProvider`, `StoreClock`; 04 `TrackerLabels.colorIdOf`; 05 `DayChoice`; 12 §1.4's minute clock); the film's day choice is 05's TrackerKit `DayChoice` (no type of this spec's own: `LibrarySheetState.dayChoice` returns it, `""` reading as `.pick`); a sheet's Try again is never a refresh of a ready entry (it shows only on `.error`); the Swift calls carry §3's labels (`filmWatchlist(items:lists:)`, `filmDiary(logs:reviews:now:cal:)`, `reviewFor(_:reviews:)`, `watchlistItemFor(items:lists:film:)`) and `bookForm` takes a record's `value`; `filmFromRecord` is optional; a head with a leading centres its items (the web's `.withLeading`); `CatalogRow` is defined; New tracker's fields stack 18 apart on iPad and are drawn on the one page under How you log it; For 00 names C-186's "Applies to" gaining 14, and other specs gain 10's `DayChoice` binding and its leading head, 03 §5.2 row 30's L341 cases and 03's `swapRecord:`. | `LibraryParts.jsx`, `BookSheet.jsx`, `FilmSheet.jsx`, `LibrarySheet.jsx`, `LibraryDraftFields.jsx`, `InputFields.jsx`, `OnePage.jsx`, `ui/Sheet.module.css`, `tracker/settings/Form.module.css`; 05 `DayChoice`; 10 §9.4, §9.6, §9.7; scratch `v14-screens/` |
| Front matter, §2.2 | Update (2026-12-17, web `7ad3c23`): reconcile. The star words are 10's `A11yText.starText` (10 §13), the words 10 §9.4's `StarRating` reads. | packet (101113v); 10 §9.4, §13 |
| §0 fact 6 | Update (2026-12-17, web `7ad3c23`): reconcile. New tracker never offers `A private space` for Books or Films (its `spaces` nil for a library, a space chosen before read as the account default), so `createBlocker`'s line is a backstop. | `useCreateTracker.js`; 12 §11.5; r12's report |
| §2.11 | Update (2026-12-17, web `7ad3c23`): reconcile. The web's `ask()` resolves true for `already`; its `returnPath` is `trackerPath(tracker.uri)`. | packet (0203v); `useWriteAccess.js`, `useLibrarySheet.js` |
| §3.7 | Update (2026-12-17, web `7ad3c23`): reconcile. The hosts are 03 §3.2's `AppConfig.bookhiveURL` (trailing `/`s stripped) and `wikidataSparqlURL` (as given), with their defaults; 03 §2.7's rows; `HTTPStatusError` is 03 §3.7's. | packet (0203v); `catalogService.js`; 03 §2.7, §3.2, §3.7 |
| §3.8 | Update (2026-12-17, web `7ad3c23`): reconcile. No typed call takes `swapRecord` (03 §3.5), so the raw procedure; `uploadCover` uploads through `/oauth/upload-blob` (03 §2.4.6) and a failure saves without a cover (03 §2.7); the agent is `client.agent(as: did)` for 02's `TrackerStore.did`, the web's `networkAccount()` (02 §3.4). | packet (0203v); r0203's report; `libraryService.js`; 02 §3.4; 03 §2.4.6, §2.7, §3.5 |
| §3.9 | Update (2026-12-17, web `7ad3c23`): reconcile. A read landing after `reset()` neither writes nor counts; never reset at a forget; the store never persists; `AppContainer.live()` builds it with the leaf stores before `StoreSignOut` (`libraries:`); no account gives the empty entry, no read and `Signed out`. | packet (0203v); r00's report; `libraryStore.js`; 00 §3.15, C-47, C-127; 02 §3.4, §3.10 |
| §3.10 | Update (2026-12-17, web `7ad3c23`): reconcile. The view model takes `transport:` (the cover's GET); `runBookCreate` uploads as `auth.client.agent(as:)` for `store.did`, no `did` no cover, its `now` after the upload; `ask()` returns `Bool` (false with no collections, true for `.already` and `.granted`). | packet (0203v); `BookSheet.jsx`, `useWriteAccess.js`; 03 §3.4 |
| §4 | Update (2026-12-17, web `7ad3c23`): reconcile. The app step needs `AuthSession.client`, `HTTPTransport` and 10's `ListRow` drawn slots, `DayPicker`, `SheetScaffold`; L1 lands in 05 §4.2's step 1 after `Connections` (05 §5.15's bare-day rows) and `GlyphName` with `.film`; 05's readers port in its steps 2 to 6. | packet (05v); 05 §4.2 |
| §5.1.1, §5.1.2, §5.1.16 | Update (2026-12-17, web `7ad3c23`): reconcile. Row 22: seven hand-built connections (the date field and other conditions don't matter; `op: contains` and `metric: distinct` are none), computed; `<Books'>` and `<Films'>` are `ConnectionConfig(raw: Library.libraryConnection(…)!)`. | packet (12v); r05's report; scratch `r14/handbuilt.mjs`; 05 2.21.2 |
| §5.6 | Update (2026-12-17, web `7ad3c23`): reconcile. 05 carries the rows in its 5.5.3, 5.8, 5.9 and 5.17, with the same values (and London, the goal cases, Films' unit). | packet (05v); 05 §5.5.3, §5.8, §5.9, §5.17 |
| §6.3, §6.4 | Update (2026-12-17, web `7ad3c23`): reconcile. The book and diary rows use 10 §9.6's drawn-slot `ListRow` (the lines and the bar in `subtitle`, a diary row's read-only `.sm` stars in `value`, `a11yValue` the words read); a watch row the text form. The rows drawn to `.lg`'s measure are gone. | r10's report; `LibraryParts.jsx`, `Library.module.css`; 10 §9.4, §9.6 |
| §8.3 | Update (2026-12-17, web `7ad3c23`): reconcile. `DayPicker(…, range: ...today, …)`: 10's `PartialRangeThrough<Date>` ending at the minute clock's date (the web's `max={today}`). | r10's report; `FilmSheet.jsx`; 10 §9.4 |
| §9.1, §10.7 | Update (2026-12-17, web `7ad3c23`): reconcile. The heads are 10 §9.7's (with a leading: centred, 24/28, 13/18 at 600; without: top-aligned, 26/30); the web's lazy `LibrarySheet` has no counterpart (one binary). | packet (101113v); r10's report; `OverlayHost.jsx`, `Sheet.module.css`; 10 §9.7; 11 §2.1 |
| §9.2, §10.1 | Update (2026-12-17, web `7ad3c23`): reconcile. The wait's and the gone sheet's foot `Close` follow 10 §9.7's rule (both stay; the foot's carries `.cancelAction`, the × then not); a form's × owns Esc. | r10's report; `LibrarySheet.jsx`; 10 §9.7 |
| §9.3, §9.6 | Update (2026-12-17, web `7ad3c23`): reconcile. The search field after `Back` is one of 10 §8.1's exceptions; the review's cap is 10 §9.5's browser `maxLength` (cut from within the cap, put back from over it, a stored value never cut). | r10's report; `TextArea.jsx`, `mobileAutofocus.js`; 10 §8.1, §9.5 |
| §10.2 | Update (2026-12-17, web `7ad3c23`): reconcile. A search or watch row reads its subtitle; a shelf or diary row reads the `a11yValue` §6.3 and §6.4 pass. | 10 §9.6 |
| §11 | Update (2026-12-17, web `7ad3c23`): reconcile. Item 3 states `libraryOfConnection`'s rule and that the count reads the tracker's own date field. | packet (12v); `library.js`, `trackerStore.js#syncConnectedTracker`; §5.1.1 row 22 |
| Verification log | Update (2026-12-17, web `7ad3c23`): reconcile. 03's types cited by their sections (§3.2, §3.3, §3.4, §3.5, §3.7); the reconcile's reads, `handbuilt.mjs`, the citations and the row count (292). | r0203's report; this round |
| For 00 and the README | Update (2026-12-17, web `7ad3c23`): reconcile. Other specs carry what sections 0 to 11 asked (10's primitives, 00's C-132 and C-186, 03 §3.5 and §5.2 row 30), but 21's apostrophe; the preset fixture is rerun. | r00, r0203, r10, r11, r12's reports; the committed fixture |
| §3.9 | Update (2026-12-17, web `7ad3c23`): reconcile. `AppContainer.live()` builds the store as the container's `libraries`, before `signOut` (the `StoreSignOut`), which takes it as `libraries:`. | r00's leftover; 00 §3.15 |
| §6.6, §10.7 | Update (2026-12-17, web `7ad3c23`): reconcile. The cover's request goes by its address: the resolved `getBlob` URL (content-addressed) with `.returnCacheDataElseLoad`; `url` (a catalogue's thumbnail or cover, a record's `posterUrl`) with the default `.useProtocolCachePolicy`, caching by the server's headers as the web's `<img>`. | r2123's leftover; `Cover.jsx`, `useAvatarUrl.js`; 23 §6.14 |
| §11, For 00 and the README | Update (2026-12-17, web `7ad3c23`): reconcile. Item 4 quotes 21 §7's line as it reads, `can’t` curled, and its default is that line; other specs have nothing left to carry. | r2123's leftover; 21 §7 |
| Verification log | Update (2026-12-17, web `7ad3c23`): reconcile. The leftovers' reads and checks (eight items: three applied, five already in place). | this reconcile |
| §0 fact 7, For 00 and the README | Critic (2026-12-18): the words typed into the book and film searches leave the device, so the App Privacy label and the privacy manifest declare them as Search History (not linked, App Functionality, not tracking) once the owner confirms I-12's third item, whose default is to declare it; until then its manifest dictionary waits in the XML comment with the other types I-12 waits on. The Owner questions bullet names I-12's third item as 00's, and §0 fact 7 points to it. | critic F40; 00 §2's privacy manifests row, C-80, I-12; 25 §10.4; `catalogService.js` (no account, no key, never the backend) |
| Front matter, §3.1, §3.7 | Critic (2026-12-18): the search URLs' query strings are `FormURLEncoding.query(items:)` (00 §3.10, `new URLSearchParams(params).toString()`) over 03 §3.3's `QueryItems`: books `[("q", .string(q)), ("limit", .int(limit))]`, films `[("query", .string(CatalogService.filmQuery(q, limit: limit))), ("format", .string("json"))]`; `FormURLEncoding.encode` takes one name or value. The builds-on list and §3.1's types from 03 gain `QueryItems` and `QueryValue`. | critic F13; `catalogService.js` L39, L102; 00 §3.10, §5's rename row; 03 §3.3; `ios/Packages/TrackerKit/…/Util/Core/FormURLEncoding.swift` and `Net/HTTPTransport.swift` as built |
| §3.8 | Critic (2026-12-18): `listAll`'s params are `QueryValue`s: `.string(did)`, `.string(collection)`, `.int(100)`, `cursor.map(QueryValue.string)` (nil on the first page, so no `cursor` pair, as the JS's `...(cursor ? { cursor } : {})`). | critic F14; `libraryService.js` L26; 03 §3.3, §3.5 (`RepoAgent.query`); `Net/HTTPTransport.swift` as built |
| §5.6 | Critic (2026-12-18): rows 9 to 11 call 05's Swift: `OneTap.action(for:entries:running:now:cal:)` (00 §5's name table) with §5.0's `NOW` and `cal`; `TrackerForm.pickKind(.empty, .books, viewer: V)` and `TrackerForm.previewModel(…, viewer: V)`, as 05's 5.3 writes them; `V` = `UnitsViewer(system: .metric, did: nil)` (metric, imperial and no system give the same three results). Expected values unchanged. | critic F15; 00 §5 (row 12); 05 §3's `TrackerForm`, §5.3; check-library L382 to L390; scratch `critic/fix/x14/v.mjs` |
| §0 fact 7 | Critic (2026-12-18): F7.3 settles I-12's label confirmations with the owner; with no answer by then, Search History's dictionary goes in on its default (declared, not linked), as 00 C-80 and the README's step 5 and F7.3 say. | critic H8, H2 (14's part); 00 §2's privacy manifests row, C-80; README step 5, F7.3 |
| §0 fact 7 | Critic (2026-12-18), the fifth pass: Search History's dictionary waits in an XML comment of its own in 25 §10.4's manifest, as the fragment has it | 25 §10.4 |

### For 00 and the README

- **00 §4.1 (TrackerKit files, owner 14):**
  `Util/Trackers/Library.swift`, `Util/Trackers/LibraryBooks.swift`,
  `Util/Trackers/LibraryFilms.swift` (one `enum Library`, split by
  books and films), `Util/Trackers/CatalogSearchState.swift`,
  `Util/Trackers/LibrarySheetState.swift`,
  `Services/CatalogService.swift`, `Services/LibraryService.swift`,
  `Store/LibraryStore.swift`. Their types: §3.1's table.
- **00 §4.3 (app target, owner 14):** the folder
  `Tracker/Screens/Tracker/Library/` with `LibrarySheetViewModel.swift`
  (14 §3.10), `LibrarySheet.swift` (§9.1, §9.2), `BookSheet.swift` (§7),
  `FilmSheet.swift` (§8), `CatalogSearchView.swift` (§9.3),
  `LibraryPartsView.swift` (§6.1 to §6.4), `LibrarySectionView.swift`
  (§6.5), `CoverView.swift` (§6.6) and `LibraryDraftFields.swift`
  (§9.7).
- **00 §4.6 (suites):** `Tests/TrackerKitTests/Util/Trackers/LibraryTests`,
  `CatalogSearchStateTests`, `LibrarySheetStateTests`;
  `Tests/TrackerKitTests/Services/CatalogServiceTests`,
  `LibraryServiceTests`; `Tests/TrackerKitTests/Store/LibraryStoreTests`.
  Every library suite pins `America/Los_Angeles` (§5.0).
- **Rulings:** none new. C-132's "what the sheet does next is 14's" is
  settled in §2.11 and §3.10 (`.already` and `.granted` clear
  `refusedScope` and read the grant again; `.refused` shows its words;
  `.cancelled` changes nothing; `.failed` shows `AccessWords` and keeps
  `retryAfter`). A grant does not retry the save: the draft waits under
  the save button for another press (§9.4), C-132's "an outcome is an
  addition, not a change of behaviour". C-186 applies, and its "Applies
  to" gains 14 (the `.library` overlay claims no busy state and holds no
  app update; `useLibrarySheet.js`' `useSheetBusy` has no port), as 11
  §2.8 also proposes. The store's read rule
  (§2.10) is this spec's own, as 02 §3.8 states what it needs of it.
- **Owner questions:** none new. I-12's third item (Search History on
  the label, for this spec's searches) is 00's; §0 fact 7 points to it.
  §11's ten items each carry the web's behaviour and the port's default
  (the first four from the inventory's not-settled list, the rest spec
  §10.34's); posters and TMDB stay the web's own open question (spec
  §10.34).
- **README:** the spec table gains 14 (Books and films; sections 0 to
  11). The build plan gains a Books and films core step after 05's
  `Connections` and 02's and 03's agents: 14 §4's L1 to L7 (Linux); and
  an app step after 10's primitives (`SheetScaffold`,
  `ConceptSearchField`, `StarRating`, `DayPicker`, `LoadingRegion`), 11's
  `.library` overlay, 12's slots (the page's body and iPad rail, the
  `From another app` section, New tracker's fields) and 13's
  `ConfirmSheet`: §6 to §9's views. F7.2's shots gain §10.8's library
  rows. The TrackerKit data exporter's preset fixture
  (`Tests/TrackerKitTests/Fixtures/preset-fields-london-2026-10-18T2020.json`)
  is rerun at `7ad3c23` and committed: `film-log` and `film-count` wear
  `film`.
- **Other specs must carry:** nothing left. What sections 0 to 11 asked
  of other specs is carried (the reconcile): 21 §7's
  `IntentFailure.connected` with its apostrophe curled (`can’t`; §11
  item 4); 10 §9.6's drawn-slot
  `ListRow` (§6.3, §6.4), §8.1's exception for the search field after
  `Back` (§9.3), §9.5's cap as a browser's `maxLength` (§9.6), §9.7's
  foot `Close` rule (§9.2) and its head with a leading (§9.1), §9.4's
  `DayPicker` over 05's `DayChoice` (§8.3); 00's C-132 names this sheet
  as its caller and C-186 applies to 14; 03 §5.2 row 30 has L341's
  cases; 03 §3.5 keeps the typed put and delete without `swapRecord:`,
  this service being the one sender through the raw procedure (§3.8). 02
  (§5.20 reads a `LibraryRecord` as its value), 05 (L360's rows, §5.6),
  11 (the `.library` overlay, §2.8) and 12 (§7.3, §10.9, §11.4's calls)
  carry what this spec needs already.

## Update log (2026-12-25: as built)

Built (README K2.4b, K3.5a, A5.10a, and P10's parts elsewhere). Corrected in place:
§3.3, §3.10, §7's page field. The rest, where this spec and the files differ:

| Section | As built |
|---|---|
| §3.3, §3.8, §5.1.8, §5.4 | `bookForm(_:pages:cal:)`: its days need the zone (C-31) |
| §3.8 | a write that throws anything but `XRPCError` is kept as `XRPCError(error)` (03), so its words are the error's own |
| §3.9 | one dictionary of the newest read a library, with tokens never used twice, does what `latest`, `inFlight` and the generation do |
| §3.10 | `bookSave` returns nil with neither a record nor a book, which the sheet never asks for |
| §3.7 | a catalogue's answer is held as a stranger's record is (C-240): no more rows than asked for, and 50 names a work |
| §5.1.1 row 20 | no exact Swift form (a `RepoRecord` holds only its value): the test asserts that the record's own connection is read |
| §6.5 | `LibrarySectionView` takes `tracker` and `bare`; `online` comes from the sync status and the heading's level is `SettingsSection`'s |
| §9.1 | the search opens at the full height, so its results don't move the field |

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: fact 12 and §2.6 (`reviewFor`), §2.1's words
(`empty`, `item`), §2.7 and §6.1 (what an offline shelf says), §2.10 (a forced read, and one that
lands late), §2.11 and §5.5 row 18 (`onShelfWords`), §2.11 and §8 (a film opened from Want to watch starts
there; an edit with no record is titled `A film`), §9.5 (the foot is disabled
offline), §11 items 2 and 3 (C-256). The log rows above keep the older words.

## Update log (2026-12-26: the web's last round)

00 C-274. Here: `A review holds 15,000 characters at most.` in the reader's
signs (§2.4, §3: `bookProblem` and `filmProblem` take a locale). The log rows
above keep the older sentence.

## Update log (2027-01-01: a save shows at once)

§1.4, §2.10, §3: what a save wrote is on the shelf and counted before the read after
it, which may fail (`withWritten`, `LibraryRunFailure.written`; `LibraryStoreTests`).
A fault noted and left, mended in both apps.
