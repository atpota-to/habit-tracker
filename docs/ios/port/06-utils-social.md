# iOS port spec 06: utils-social (feed, friends, groups, challenges, spaces, moderation, sharing, links)

Scope of this file, every one read in full:

- `src/utils/`: `feed.js`, `feedItem.js`, `friendsBluesky.js`, `friendsFeed.js`,
  `friendsGroups.js`, `friendsOccurrences.js`, `friendsProfile.js`, `groups.js`,
  `groupsNotes.js`, `spacesCreate.js`, `spacesView.js`, `challenge.js`,
  `challengeEdit.js`, `challengeView.js`, `engagement.js`, `moderation.js`,
  `notifications.js`, `profile.js`, `referrals.js`, `richtext.js`,
  `shareBoard.js`, `shareCompose.js`, `shareLog.js`, `shareText.js`,
  `shareTriggers.js`, `og.js`, `permalinks.js`, `appLink.js`.
- The benches that assert them, read in full: `scripts/check-social-models.mjs`,
  `scripts/check-friends.mjs`, `scripts/check-groups.mjs`,
  `scripts/check-spaces.mjs`, `scripts/check-moderation.mjs`,
  `scripts/check-referrals.mjs`, `scripts/check-sharing.mjs`; and the in-scope
  groups of `check-tracker-models.mjs` (permalinks), `check-shell.mjs`
  (isFlowPath), `check-preview-social.mjs` (featured card words, Sleep tile),
  `check-glyphs.mjs` (challengeGlyph).
- Read for exact semantics of what these call (ported by other specs, quoted
  here only where a rule leaks into this scope): `services/postService.js`
  (how mentions become facets), `services/referralService.js` (`REFERRAL_TIERS`,
  `referralPerks`), `utils/leveling.js` (`BADGES` referral tests),
  `utils/youSettings.js#badgeLook`, `utils/duration.js`, `utils/format.js`,
  `utils/scale.js`, `utils/labels.js`, `utils/spaceUri.js`, `utils/dates.js`,
  `constants/kinds.js`, `utils/dataset.js#fieldDisplay`, `utils/trackerDraft.js#clampText`,
  `constants/app.js` (the name and tagline), `utils/ownRecords.js` (the
  `own` state the gates take).

Target: `ios/Packages/TrackerKit` (SwiftPM, Swift 6 language mode, strict
concurrency; must build and test on Linux with Foundation /
FoundationNetworking / Observation only). **Everything in this file belongs in
TrackerKit**; nothing needs SwiftUI, UIKit, HealthKit or CryptoKit. All of it is
pure (no store, no network, no clock, no random) except `runGroupSteps`, which is
`async` and performs only the writes it is handed.

This spec builds on:

- `01-model.md`: `JSONValue`/`JSONObject`, the lenses (`TrackerRef`,
  `EntryRef`, `ChallengeRef`, `ParticipantRef`, `TrackerValue`, `EntryValue`,
  `ChallengeValue`, `ChallengeTemplate`, `Goal`, `Cadence`, `RatingDef`,
  `FieldDef`, `RollupDef`, `FieldValue`, `Milestone`, `ShareConfig`,
  `ProfileValue`, `BlobRef`, `LikeRef`, `CheckinsValue`, `CheckinDef`), the
  enums (`Substrate`, `InputMethod`, `Visibility`, `Engagement`, `GoalType`,
  `GoalAggregation`, `GoalBasis`, `GoalDirection`, `GoalPeriod`, `GoalScope`,
  `CadenceFrequency`, `ShareTrigger`, `JoinedVia`, `GameResult`), `Scale.toStored`
  / `Scale.fromStored`, `jsRound`, `jsNumberString`, `jsToFixed`, `jsNumber`,
  `jsTruthy`, `jsLocaleCompare`, `stableSorted(by:)`, `JSDate.parse`,
  `SpaceURI` (`isSpaceUri`, `parse`, `spaceOf`, `rkeyOf`, `buildSpaceUri`,
  `buildSpaceRecordUri`, `sameRepo`), `buildAtUri`, `TrackerCollection` /
  `TRACKER_COLLECTIONS`, `SpaceCopy`, `AppWords` (`name`, `tagline`: the
  web's `src/constants/app.js`).
- `04-utils-core.md`: `JSCalendar` (local time, `dayKey`, `parseLocal`,
  `startOfDay`, `addingDays`), `JSFormat.formatNum` / `formatReading` /
  `pluralize`, `DateWords` (+ `DateTemplate`), `DurationText.formatDuration` /
  `formatDurationPadded`, `TrackerLabels.labelOf` / `LabelID`, `Dates.weekWindow`,
  `GoalEngine.deriveGoalStatus` / `GoalStatus`, `Metrics.habitStreak` /
  `habitPeriod` / `habitTarget`, `Analytics.dailyItemCounts` /
  `dailyDurationTotals`, `Rollup` (`rollupAstsFor`, `astVars`),
  `DatasetSchema.fieldDisplay`, `GameModel.resultWord`, `CheckinModel`
  (`readOccurrence`, `parseOccurrenceRkey`, `isValidCheckinId`, `streak`),
  `Leveling` (`Badge`, `BADGES`, `XPWeights.referral`, `levelingFromXp`),
  `LevelWords`.
- `03-services.md`: `FeedService` (whose `enrichEntries` makes the AppView
  `FeedItem` rows this file reads), `PostService.sendComposedPost` (which feeds
  `RichText.buildRichText`), `ReferralService` (`REFERRAL_TIERS`, `referralPerks`).
- `05-utils-trackers.md` (which defines them; 12-screens-trackers only lists
  them): `Dashboard.widgetTile`, `boardCharts`, `boardName` in
  `Util/Boards/Dashboard.swift` (shareBoard reads them); the draft clamp and
  field builder in `Util/Forms/TrackerDraft.swift`, which 05 declares as
  `Drafts.clampText(_:graphemes:bytes:)` (graphemes + UTF-8 bytes) and
  `Drafts.buildFields(_:now:) -> JSONObject`. This file writes them
  `TrackerDraft.clampText` / `TrackerDraft.buildFields` below; read those as
  the `Drafts` functions (naming conflict logged in the verification log).
  Also 05's `OwnRecordsState` (`known`, `wait`, `offline`, `failed`: the web's
  `utils/ownRecords.js#ownRecordsState`, how far the store's lists of your own
  follows and likes can be read as the whole of them), which the like and
  reply gates take.
- `13-screens-social-you.md` §20: the screen side lists these modules by the
  TrackerKit type names used below (with three renames, section 6).

Every expected value in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22. Rows marked **en-GB** ran with
`LC_ALL=en_GB.UTF-8` (as `check-groups`, `check-spaces`, `check-sharing` do);
unmarked rows ran with the default `en-US` locale. Swift tests pin
`JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)` and
`Locale(identifier: "en_GB")` or `"en_US"` to match.

---

## 0. The facts a builder must not get wrong

1. **Facet offsets are UTF-8 byte offsets, accumulated per segment.**
   `RichText.buildRichText` concatenates segments and records
   `byteStart = bytes so far`, `byteEnd = byteStart + utf8Len(segment)`; empty
   segments are skipped and make no facet. `"🏃🏽‍♀️"` is 17 UTF-8 bytes (5
   scalars, 7 UTF-16 units, 1 grapheme). A composed post is
   `"<message>\n\n@h1 @h2"` with one mention facet per `"@handle"` (the spaces
   between handles are plain). Message `"Run 🏃🏽‍♀️ go"` + `mira.test`,
   `jonas.test` → facets `[26,36)` and `[37,48)`.
2. **Three different "lengths" are in play, each where the JS uses it.**
   UTF-16 code units (`str.length`, `slice`, `lastIndexOf`), Unicode scalars
   (`Array.from(str)`, called "graphemes" or "code points" in the JS but they are
   scalars), and grapheme clusters (`Intl.Segmenter`, only in
   `TrackerDraft.clampText` used by `cleanGroupDraft`). Section 2.0.2 lists every
   call site. `clampPostText` even mixes them: it counts scalars but compares a
   UTF-16 `lastIndexOf(' ')` against `max * 0.6`.
3. **`URLSearchParams` encoding, in insertion order.** OG and share links are
   `application/x-www-form-urlencoded`: unreserved = ASCII alphanumerics and
   `*-._`; space → `+`; everything else `%XX` (uppercase hex) of the UTF-8
   bytes (`~` → `%7E`, `'` → `%27`, `!` → `%21`, `(` → `%28`). Keys keep the JS
   object order; `null`, `undefined` and `''` are dropped, `0` is kept. In
   `shareUrl` the `ref` key always comes **last** (it is destructured out and
   re-added). Never use `URLComponents.queryItems` (it leaves `/ : @ ? ' ( ) ~`
   unescaped and writes `%20`).
4. **Date-only ISO strings parse as UTC midnight; date-times without an offset
   parse as local.** `new Date('2026-10-18')` is `2026-10-18T00:00:00Z`;
   `new Date('2026-10-18T12:00:00')` is local noon. `challengeView.fmtDate`,
   `friendsGroups` sort keys and `Date.parse` calls go through `JSDate.parse`
   (01-model), which must implement exactly this. In New York,
   `fmtDate('2026-10-01')` prints `Sep 30`.
5. **Both challenge lifecycles now read local days.** `Challenge.lifecycle`
   (`challenge.js#challengeLifecycle`) and `Groups.phaseOf` both compare the
   local day key of `now` against the **date part** of the stored datetime
   (`/^(\d{4}-\d{2}-\d{2})/`), so a challenge runs all of its first and last
   day (comparing the stored instants, as `origin/main` did, ended it at noon
   UTC on its last day). They are the same rule in two places; keep both
   functions (each module's callers use its own). `challengeProgressFor`
   reads an ended challenge at the close of its last local day.
6. **A challenge's window is the date part as written.** `dayOf(iso)` is
   `/^(\d{4}-\d{2}-\d{2})/` on the string, never a time-zone conversion;
   `dayIso(key)` writes `"<key>T12:00:00.000Z"` (noon UTC) and rejects keys that
   do not round-trip (`2026-02-30` → nil). `challengeProgressFor` slices the
   first 10 characters.
7. **The engagement gate fails safe.** `following` and `mutuals` need the
   owner→viewer follow edge, which only the AppView knows; `nil` (unknown) or
   `false` denies. A signed-out viewer passes no mode at all, `everyone`
   included: a like or a reply is a record in your own repo, so it needs an
   account (the signed-out public pages, D-22). The owner always passes. An
   unknown or missing mode is `everyone`. Until the store has read your own
   follows, a gate that needs your follow and does not find it says why it
   waits (`FOLLOWS_UNKNOWN`) instead of saying you don't follow them. Full
   truth table in 2.10.
8. **Like counts fold in your local tap without double counting.**
   `count = max(0, appViewLikeCount + (liked ? 1 : 0) - (likedByMe ? 1 : 0))`,
   where `liked` is your local like, or, until the store has read your likes,
   the AppView's `likedByMe` unless you took it back this session (2.10).
9. **Feed cards cluster on the card's newest item, not the chain.** A
   person's free-standing entries join their latest card when on the same local
   day and `card.newest - t <= 60 min`; entries 40 minutes apart in a chain
   start a new card at the third. Rows are walked newest first; a card keeps
   `items` oldest first; its lead is the earliest item unless a previously shown
   lead (by URI) is on it.
10. **Two number voices and one hidden pre-round.** `formatNum` (max 3
    fraction digits, shortest decimal rounded half away from zero, grouping,
    04 §2.0.2);
    `Number#toLocaleString(locale, {minimumFractionDigits: d, maximumFractionDigits: d})`
    (fixed digits, shortest decimal rounded half away from zero, ICU
    `halfExpand`: `1.005` → `"1.01"`, `-1.005` → `"-1.01"` (not `"-1.00"`),
    `-0.004` → `"-0.00"`, grouping); and `friendsProfile.fmt`, which first does
    `Math.round(n * 10^d) / 10^d` on the binary value (`1.005` → `1.00`) and
    then the fixed-digit locale format. Section 2.0.3 gives one Swift function
    for each.
11. **`Math.round` is half-up toward +∞** (`jsRound`, 01-model), used in
    `toStored`, `joinedCount`, `runningItem` seconds, `challengeView` day maths,
    `fmtFor(streak)`, `ordinal` (friendsGroups). Swift `.rounded()` is half away
    from zero; never use it for these.
12. **Comparators that produce `NaN` fall through.** `friendsGroups`
    `challengeEntries` sorts by `LIFE_ORDER`, then `key(a) - key(b)` where both
    keys can be `Infinity` (`Infinity - Infinity` is `NaN`, falsy), then
    `name.localeCompare`. Swift: treat equal infinities as a tie and fall
    through to `jsLocaleCompare`.
13. **Copy is byte-exact.** U+2019 `’` in contractions and possessives, U+201C/D
    `“ ”` around names and quotes, U+2026 `…`, U+00B7 `·` (always with a space
    either side), U+2013 `–` in date ranges (` – `), U+00D7 `×` in dataset rows.
    No em dash (U+2014) anywhere except `formatReading`'s default dash, which
    nothing here reaches. The app name is `AppWords.name` (01 §4.17, the web's
    `APP_NAME` from `src/constants/app.js`, `[App name]` until D-14) and the
    tagline `AppWords.tagline` (`APP_TAGLINE`, `Check in once or twice a day.
    Track anything.`), with one exception: `shareBoard.js` keeps its own copy
    of the old tagline (2.18).
14. **Nothing here is public that the web would keep private.**
    `shareableTracker` (public visibility AND not in a space),
    `myFeedItems` (public tracker outside any space, and an entry whose own
    visibility, else its tracker's, is public), `challengeInvitePayload` and
    `boardSharePayload` (nil for anything in a space), `composeBlocker` (a
    payload whose `subject` or `trackerUri` is a space URI is refused first).
    These are the privacy gates of the social port; port them first and test
    them hardest.
15. **Ranks, never names; and no rank from a partial read.** Board words
    (`gapWords`, `standingFor`, `groupPlace`) name ranks ("4.4 km to 2nd");
    `groupBoardRows` names only "You" and members' display names, never a
    figure beside a name in copy. A group board some members' servers didn't
    answer for ranks nobody: `rankedBoard` gives no rows to rank,
    `groupPlace` and `boardLine`'s total say nothing, and `heardFromRows`
    lists who was heard from with no rank or bar (architecture rule 9).
16. **`now`, `locale`, `timeZone` are parameters.** Every function that reads
    the clock or formats a date or number takes them; JS defaults
    (`now = new Date()`, `undefined` locale) become Swift defaults so call sites
    stay short, and tests pass them explicitly. `notifications.groupByDay`'s
    "Today/Yesterday", `friendsFeed.whenWords`, `feedItem.stampOf` and `clockOf`
    use English month/weekday tables, not the locale (2.0.4).
17. **Origins are injected.** `appOrigin()` is `window.location.origin` on the
    web; on iOS it is `AppConfig.webAppOrigin` (the deployed web app, e.g.
    `https://<app host>`), trailing slashes stripped. Share links and OG image
    URLs must point at the web origin, not a custom scheme, because other people
    open them. When unset, the JS falls back to `''` (relative links); Swift
    does the same so tests can assert `"/s?…"`.
18. **A group is never called a space.** Every word a person reads names a
    group (either kind) "a private group", or "open to anyone" once a group
    host's admins open it; "your private space" is your own personal space;
    "a private space" is someone else's or a space of unknown kind
    (`spaceRowWord`, `trackerVisibility`, `remoteSpaceWhy`, `spaceEngageWords`,
    `payloadPlace`, `takePartWords`). Read the kind with 01's
    `SpaceURI.groupKindOf`, never by matching the type string.
19. **No reading is not a 0** (04 fact 16). A member, a hero or a figure
    whose `current` is `null` shows no figure and takes no part in a board's
    scale (`readingOf`, `groupBoardRows`, `heroReading`, `paceLine`,
    `challengeFigure`).

---

## 1. Inventory

One line per export: `name(signature)`: purpose. "→" is the return.

### 1.1 `feed.js`

- `buildFeed(trackers, entriesByTracker)` → `[{ date, items }]`: your entries
  (minus backfill) and finished manual project steps as items, newest first,
  grouped by `date`, groups newest day first.

### 1.2 `feedItem.js`

- `isTextPayload(item)` → bool: list or dataset.
- `isNotes(item)` → bool: list, dataset, game or a milestone item.
- `feedEntryText(item)` → string: the item's reading ("8.4 km", "1h 06m", "Done").
- `feedDetailText(item)` → string: the quiet second line.
- `whoOf(item, myDid)` → string: "you", "@handle", the name, a cut DID, or "someone".
- `trackOf(item)` → string: "Reading · Papers" (time category) or the name.
- `clockOf(item)` → string: "08:20" of `startedAt`, else `createdAt`, else ''.
- `stampOf(iso)` → string: "Sat 08:20" or ''.
- `engagementWord(item)` → string: "2 likes · 1 reply" or ''.
- `feedItemFor(tracker, entry)` → item | null: one of your entries as a `buildFeed` row.
- `feedItemFromRecords(entry, tracker, profile, { did, rkey })` → item | null:
  someone's entry read cold off their PDS.
- `myFeedItems(trackers, entriesByTracker, { did, handle, from, to, now, totalOf, includeUnlisted })`
  → items: your own items shaped like AppView rows, privacy-filtered.
- `runningItem(runningTimer, trackers, now, did)` → item | null: the running clock as a live item.
- `entriesFromItems(items)` → `{ [trackerUri]: entry[] }`: AppView items back to store entries.
- `trackerFromRow(row)` → `{ uri, substrate, value }` | null: a discovery row as a tracker.

### 1.3 `friendsFeed.js`

- `SESSION_GAP_MIN = 60`.
- `itemTime(item)` → ms | null.
- `whenWords(ms, now)` → string: "20:12", "Yesterday 20:12", "Sat 20:12", "12 Oct 20:12", "30 Dec 2025 09:05".
- `checkinWords(name)` → string: "Evening check-in".
- `amountText(stored, scale, unit)` → string: "8.4 km", "12.0 km".
- `itemReading(item)` → string | null: the words after the chip's name; null hides the item.
- `itemNote(item)` → string.
- `rowWords(schema, fields)` → string: "Squat · 5 × 5 · 80 kg".
- `occurrenceIndex(records, config)` → `(item) => occ | null`.
- `clusterItems(items, { occurrenceOf, gapMin, leads })` → cards.
- `cardLikes(card, likes, { known, unliked })` → `{ liked, count, likedUris }`.
- `answerableItem(it)` → bool.
- `hasCounts(it)` → bool.
- `withCounts(items, counts)` → items (same array when nothing filled).
- `cardFigures(card, likes, { known, likesKnown, unliked, thread, needThread, countsReady, threadCount })` → `{ liked, likedUris, likes, replies }`.
- `listWords(names)` → "Run, Water and Stretch".
- `entryNames(items)` → `[{ short, long }]`.
- `offProfileWords(off, total)` → string | undefined.
- `cardWords(card, now)` → `{ meta, chips, notes, shown }`.
- `spaceEngageWords(uri, viewerDid = null)` → why an entry in a space can't be liked or replied to, by where it is.
- `cardGate(card, { viewerDid, follows, edge, own })` → `{ allowed, reason, needsEdge }`.
- `followsNobody({ scope, followingCount, followsKnown, live })` → bool: may the Following feed say you follow nobody.
- `mergeOwnItems(appItems, ownItems)` → items.
- `dailyTarget(tracker)` → real | null.
- `decorateOwnItem(item, tracker, defaultEngagement)` → item.
- `decorateAppItem(item)` → item.

### 1.4 `friendsOccurrences.js`

- `localDay(ms)` → 'YYYY-MM-DD' local.
- `dayAfter(day)` → 'YYYY-MM-DD' | '' (UTC calendar arithmetic).
- `occurrenceCursor(id, latest)` → `"<id>-<dayAfter(latest)>"` | ''.
- `isOccurrenceOf(rkey, id)` → bool.
- `checkinIds(config, max = 8)` → string[].
- `authorsToRead(items, { viewerDid, timeOf })` → `Map<did, newestDay>`.
- `pageFor(id, records)` → records of check-in `id`.

### 1.5 `friendsProfile.js`

- `PROFILE_TABS` (`[{value,label}]` ×3), `PEOPLE_TABS = ['followers','following']`.
- `profileTab(param)` → tab | null.
- `isPeopleTab(tab)` → bool.
- `countWords(n, known, noun)` → `{ figure, noun }`.
- `levelChip(row)` → "Level 14 · Dedicated" | ''.
- `streakWords(s)` → "23-day streak" | ''.
- `bestStreak(showStreak, config, records, now)` → `{ length, unit }` | null.
- `latestEntry(entries)` → entry | null.
- `trackerTile(row, entries, now, { partial })` → `{ uri, color, title, value, unit, note, quote }`.
- `kindWords(row)` → "Yes or no", "A count", ….
- `goalPhrase(row)` → "20 km a week", … | ''.
- `discoverLine(row)` → "An amount · 20 km a week".
- `DISCOVER_KINDS` (10 rows).
- `matchesKind(row, kindValue)` → bool.
- `tileLabel(tile)` → "Run, 32.1 km this week".
- `tileNames(rows, { titleOf, ownerOf })` → string[].

### 1.6 `friendsGroups.js`

- `ordinal(n)` → "1st" … ('' for ≤ 0 or non-finite; rounds).
- `ENDED_KEEP_DAYS = 7`.
- `challengeEntries({ challenges, participations, now })` → entries.
- `featuredChallenge(entries)` → entry | null.
- `featuredFromDiscovery(items, now)` → entry (+ `people`) | null.
- `featuredLine(entry)` → string.
- `firstName(profile)` → string.
- `featuredKicker(entry, locale)` → string.
- `challengeFigure(entry, status, rank)` → `{ big, small, compact? }` | null.
- `figureText(fig)` → string.
- `membersText(n)` → string.
- `stripGroups(groups, refusedBySpace)` → the groups Friends shows (both kinds).
- `groupTileWords(group)` → `{ kicker, line, subtitle, members, open }`.
- `rankOf(rows)` → `{ at, of }` | null.

### 1.7 `friendsBluesky.js`

- `SUGGEST_MAX = 3`.
- `midSentence(name)` → string.
- `tracksLine(names, max = 2)` → "Tracks climbing, sleep" | ''.
- `blueskySuggestions({ follows, trackersByDid, viewerDid, following, blocked, max })` → `[{ did, handle, displayName, avatar, line }]`.

### 1.8 `groups.js`

Small words: `ordinal(n)` (truncates; '0th' for 0), `peopleWords(n)`,
`memberWords(n)`, `joinedCount(n)` ("1.2k").
Window: `dayOf(iso)`, `dayIso(key)`, `phaseOf(v, now)`, `windowDays(v, now)` →
`{ total, elapsed, left, startsIn }`, `whenWords(v, now)`, `longDay(key)`,
`dayMonth(key)`, `monthOf(key)`, `wholeMonth(v)`.
Rule: `fmtFor(v, kind)` → formatter, `hasTarget(v)`, `whatWords(v)`,
`ruleLine(v)`, `ruleSentence(v, now)`, `rowLine(v, now)` → `{ rule, when, words }`.
Colour: `challengeColor(challenge, tracker)`, `colorTrackerFor(challenge, tracker, trackers, spaceOf)`,
`challengeGlyph(v, trackerGlyph)`.
Ranks: `rankOrder(v)`, `readingOf(x)` (a figure or null, never 0 for none),
`rankRows(rows, v)`, `rankedBoard(board)` (the rows that may be ranked out
loud: none on a partial board), `gapWords(ranked, v, fmt, unit)`.
Standing: `daysLogged(entries, v, now, { misses })`, `standingFor({ v, status, board, entries, now })`,
`boardMeasure(v)`, `boardSelfValue(v, { status, entries, now })`,
`boardValue(v, status)`, `eyebrowFor({ space, open, visibility, count })`, `boardNote(v, { days })`,
`togetherWords(rows, v)`.
Groups: `tidTime(key)`, `groupChoices(groups)`, `unreadChallengeWords(state, { online })`,
`groupLine({ members, together, running })`.
The two kinds (D-24): `CLOSED_CODES`, `isClosedCode(code)`, `sortGroupRows(groups)`,
`SPACE_OR_GROUP`, `spacePlace(where)`, `placesWords(wheres, { me })`,
`newTrackerGroupCode(row, { gate, covered })`, `newTrackerGroupWords(row, { gate, covered, copy })`,
`splitMembers(list, authority)` → `{ joined, pending }`, `profilesByDid(rows)`
→ `Map`, `myRecordsIn(space, store, spaceOf)` → `{ trackers, entries, other }`,
`inviteMode(space, myDid)` → `'public'|'add'|'link'|null`,
`createNeedsNet(draft, myDid)` → `'group'|'people'|null`, `createNetWords(need)`.
Joining: `joinable(v, now)`, `notInvited(challenge, viewerDid)`,
`actionWords(main, name)`, `qualifyWords(challenge, tracker)`,
`copyWords({ alsoAsks })`, `joinSentence(challenge, { open, hosted })`,
`joinModel(challenge, trackers, { spaceOf, checkins })`, `checkinWords(checkin)`.
Starting: `SCRATCH_KINDS`, `sourceTrackers(trackers)`, `metricOf(draft, trackers)`,
`winOptions(m)`, `targetKind(m)`, `goalForWin(win, m, target)`,
`scratchTemplate(m)`, `defaultDates(now)`, `NAME_MAX = 100`,
`emptyDraft(now)`, `draftProblem(draft, { trackers, now, step })`,
`draftBlocker(draft, opts)`, `bindsAsIs(tracker, draft, spaceOf)`,
`takePartWords(tracker, draft, spaceOf)`, `setupLeaves(tracker, draft, spaceOf)`,
`challengeFields(draft, { trackers, myDid })`, `draftRule(draft, { trackers })`.

### 1.9 `groupsNotes.js`

- `NOTE_MAX = 1500`.
- `mergeNotes(read, kept, myDid)` → `[{ id, uri, did, text, createdAt, mine }]` oldest first.
- `noteAuthor(note, profile, { space })` → string.
- `notesPrivacy(v, { space })` → string.

### 1.10 `spacesCreate.js`

- `groupMembersToAdd(owner, members)` → DIDs (each person you picked once, never you).
- `runGroupSteps(plan, resume, ops)` (async) → `{ uri, failed, pending, named, error }`: the space, then its name, then each person.

### 1.11 `spacesView.js`

The gate: `spaceGate(sp, { online })`, `recheckWords(before, sp, { online,
answered })`, `spacesRowValue(sp)`.
Your space and groups: `trackersInSpace(trackers, space, spaceOf)`,
`personalWords({ exists, count })`, `groupRowWords({ mine, members, kind,
handle, added, stuck })`, `groupPrivacyLead(row)`, `groupRefusedWords(code)`,
`closedGroupWords(code)`, `hostedStateWords(row)`, `hostLabel(host)`,
`hostedLookUpWords(host)`, `hostedLookUpTitle(host, { setting })`,
`hostedReadWords(host)`, `groupsListState({ count, listing, hostWaits })`,
`groupsListShort({ count, listing })`, `challengesGroupsShort(listing)`,
`groupClosedLine(code)`, `rowClosedCode(row)`, `spacesGroupLine(row, {
hostDown })`, `groupListLine(row, { members, together, running, idle,
hostDown })`, `groupKicker(row, members)`, `groupWaitTitle(kind)`,
`openGroupWords(kind, { handle, did })`, `groupRefusedPage(code, gate, {
hostedOff })`, `memberRoleWords(m, { authority })`, `ADDED_NOT_JOINED`,
`pickedGroupLead(row, { leaves, setupName })`, `spaceChoiceLead(option)`,
`groupsNoteLead(groups, { standings })`, `trackerVisibility(vis, group)`,
`spaceRowWord(tracker, group)`, `joinPrivacy(challenge, group)`,
`hostedStandingsLead(row)`, `wildcardWords()`, `addAppRefusedWords(code)`,
`groupDoneWords(kind, { name, count, who })`, `inviteeWords(name)`,
`deleteMyDataWords({ trackers, entries, other })`.
A new group: `GROUP_NAME_MAX = 100`, `GROUP_ABOUT_MAX = 300`,
`groupDraftHasContent(d)`, `newGroupProblem(d, { online, supported })`,
`cleanGroupDraft(d, myDid)`, `newGroupWhy(d, { online, supported, tried,
outcome })`, `afterFailedCreate(beforeUris, groupsAfter, { listed })`,
`halfMadeGroup(beforeUris, groupsAfter)`, `halfMadeWords({ failed, pending,
owner, picked })`, `deleteGroupWords({ trackers })`.
A group challenge's standings: `fieldPlaces(field, { space, challengeUri, skip
})`, `groupBoardRows(ranked, v, { hrefFor })`, `groupPlace(ranked, { partial
})`, `boardLine(ranked, v, { partial })`, `partialBoardWords()`,
`partialMembersWords()`, `partialChallengesWords()`,
`partialGroupPageWords({ list, boards })`, `shownMemberCount(count, {
partial })`, `heardFromRows(ranked, v, { days, hrefFor })`.
A record you hold that this session can't write (the store's `held`):
`heldKind(code)`, `closedTrackerWords(code)`, `CLOSED_STOP_WORDS`,
`heldRowWords(code)`, `closedLockOf(tracker)`, `OPEN_GROUP_COPY`,
`copyLockOf(tracker, group, { writable, gate, covered })`, `joinCopyLockOf(challenge, { group,
writable, closed, gate, covered })`, `JOIN_NONE_IN_GROUP`,
`challengesGroupsWait({ status, listing })`, `heldRowOf(tracker)`,
`heldSpacesLine({ personal, groups })`.
Records in a space this session can't show: `remoteSpaceWhy(reason, { group,
own })`, `unreadSpaceWords(what, { gate, covered, group, own })`,
`ownSpaceRecordState(uri, sp, { online, covered, listed, what })`,
`activityFailWords({ offline, cut, refused, gate, group })`,
`spaceReadReason(e)`.

### 1.12 `challenge.js`

- `rankDescriptor(value)` → "Most km", "Longest streak", ….
- `challengeLifecycle(value, now)` → 'upcoming' | 'active' | 'ended' (local days on the date part, fact 5).
- `LIFECYCLE_LABEL = { upcoming: 'Upcoming', active: 'Active', ended: 'Ended' }`.
- `challengeProgressFor(challengeValue, tracker, entries, { substrateOf, deriveGoalStatus, now })` → status | null.
- `rankParticipants(rows)` → rows by `status.progress` desc, nulls last.
- `TEMPLATE_KEYS` (9), `CHALLENGE_SUBSTRATES` (5).
- `templateFromTracker(tracker)`, `templateFromDraft(draft, buildFields)`,
  `buildTemplate({ tracker, challenge, draft, icon }, buildFields)`.
- `metricFor({ tracker, challenge, draft }, { serializeFields, serializeRollups })`.
- `goalAggregation(goal, substrate)` → 'sum' | 'latest' | 'mean' | null.
- `compatibleTrackers(challenge, trackers, spaceOf)` → trackers.

### 1.13 `challengeEdit.js`

`LOCK` (6 strings), `othersJoined(count, ownerIn)`, `targetField(v)`,
`targetToStored(v, real)`, `editModel(challenge, { now, others })`,
`editFields(challenge, draft, model)`,
`leaveModel({ challenge, participation, tracker, entries, participations, nameOf })` → `{ copy, entries, label, also, note }`.

### 1.14 `challengeView.js`

`clamp01(n)`, `fmtDate(iso, withYear)`, `windowText(v, withYear)`,
`challengeWindow(v, now)` → `{ totalDays, daysElapsed, daysLeft, startsInDays }`,
`heroReading(status, fmt)`, `readingText(status, fmt)`,
`paceLine(status, lifecycle, win, fmt)`, `valueFormatter(substrate, status)`,
`challengeCount(total, active, joined)`, `whenText(lifecycle, win)`.

### 1.15 `engagement.js`

`ENGAGEMENT_MODES`, `DEFAULT_ENGAGEMENT = 'everyone'`, `ENGAGEMENT_OPTIONS`,
`engagementLabel(mode)`, `effectiveEngagement(tracker)`,
`engagementToSave(mode)`, `engagementOptions(defaultMode)`,
`canEngage({ ownerDid, viewerDid, mode, rel })`, `needsOwnerEdge(mode)`,
`needsViewerEdge(mode)`, `FOLLOWS_UNKNOWN`, `FOLLOW_WAITS`,
`engagementBlockedReason(mode)`, `likeCountWithLocal(item, likes, uri, { known, unliked })`.

### 1.16 `moderation.js`

`REPORT_TYPES`, `whoWords(person)`, `personWords(person)`,
`blockWords({ following })`, `ownerWords(target)`, `snippet(text, max = 60)`,
`canReportTarget(target, viewerDid)`, `reportSubject(target)`,
`reportTitle(target)`, `reportDetail(target)`, `reportFailure(err, { online })`,
`FAILURE_WORDS`, `reportDraftKey(target)`.

### 1.17 `notifications.js`

`TYPE_WORD`, `notificationTime(n)` → ms | NaN, `textFor(n)`, `targetFor(n)`,
`clockFor(n)`, `groupByDay(items, now)` → `[{ key, label, today, count, countText, rows }]`.

### 1.18 `profile.js`

`DISPLAY_NAME_MAX = 64`, `BIO_MAX = 256`, `effectiveProfile(profileValue, session)`.

### 1.19 `referrals.js`

`REFERRAL_BADGE_IDS`, `OMITTED_REWARDS`, `badgeThreshold(badge, limit = 1000)`,
`referralSteps(badges, tiers)`, `stepWords(step)`, `peopleWords(n)`,
`nextStep(count, steps)`, `countWords({ count, state, online, loading, failed })`,
`invitesModel({ count, state, online, loading, failed, badges, tiers })`,
`answerWords(answer, name, { offline, followed })`, `inviteQuestion(name)`,
`INVITE_PUBLIC`, `INVITES_PUBLIC`.

### 1.20 `richtext.js`

`utf8Len(str)`, `buildRichText(segments)` → `{ text, facets? }`,
`externalEmbed({ uri, title, description, image })` → embed | null,
`clampPostText(text, max = 300)`, `POST_MAX_GRAPHEMES = 300`,
`postBudget(message, mentions, max)` → `{ used, left, max }`, `hostOf(uri)`.

### 1.21 `shareText.js`

`APP_NAME` (re-exported from `constants/app.js`), `logPostText({...})`, `logCardEmbed({...})`,
`accountabilityPost({...})` → `{ message, embed, link, ogImageUrl }`,
`challengeInviteText({...})` (legacy "league" words, kept), `challengeCardEmbed({...})`
(legacy), `referralInviteText()`, `inviteCardEmbed({ link, handle })`,
`widgetPostText({ title, valueText, sublabel })`, `widgetCardEmbed({...})`,
`GROUPS_PATH = '/friends/groups'`, `BOARD_PATH = '/trackers/board'`,
`recordSharePath(uri)`, `challengeSharePath(challenge)`,
`profileSharePath(session)`, `inSpace(record)`, `shareableTracker(tracker)`,
`cleanMentions(mentions)`, `challengeInvitePayload({ challenge, mentions, session, to })`,
`reportSharePayload({ title, widgetCount, session, to, dashboard })`,
`widgetSharePayload({ heading, headline, session, to, tracker })`,
`SUMMARY_ANSWER_MAX = 60`, `shareableAnswer(answer)`,
`fitPostLines({ head, lines, tail })`,
`checkinSummaryPayload({ name, dateLabel, answers, streak, session, to })`,
`referralInvitePayload({ session, to })`.

### 1.22 `shareCompose.js`

`bskyPostUrl(uri, handle)`, `isComposable(payload)`, `namesSpace(payload)`,
`postableMentions(mentions)`, `draftBudget(message, mentions, max)`,
`budgetWords(budget, mentions)`, `shortDid(did)`, `mentionName(m)`,
`mentionWords(m)`, `overWords(budget, mentions)`,
`composeBlocker({ payload, message, mentions, online, signedIn })`,
`blockerAnnouncement(blocker)`, `offProfileName(tracker, { visibility })`,
`composerPrivacy({ payload, mentions, offProfile })`, `firstRunLine(name)`,
`notNowWords(name)`, `autoShareWords({ enabled, offProfile })`,
`copiedWords(payload)`, `draftChanged(payload, message, mentions)`.

### 1.23 `shareBoard.js`

`chartShareable(widget, tracker, entries, now)`, `chartLine(widget, tracker, entries, now)`,
`chartSharePayload({ widget, tracker, entries, session, now })`,
`boardSharePayload({ dashboard, widgets, trackers, entriesByTracker, session, now })`.

### 1.24 `shareLog.js`

`goalPeriodWords(goal)`, `logShareFigure(tracker, entries, { valueScaled, now })`
→ `{ valueText, period, total, streak }`.

### 1.25 `shareTriggers.js`

`TRIGGERS` (8 lists), `triggersFor(tracker)`, `triggerFor(tracker)`,
`STREAK_MILESTONES_NOTE`, `clampEvery(n)`, `shareUnitWords(substrate)`, `everyText(n, substrate)`.

### 1.26 `og.js`

`ogImageUrl(params)` → `"<origin>/api/og?<qs>"`, `shareUrl({ ref, ...params })` → `"<origin>/s?<qs>"`.

### 1.27 `permalinks.js`

`PROFILE_TABS` (Set of 8), `splitAtUri(uri)`, `recordUri(actor, nsid, rkey, space)`,
`recordPathForUri(uri, suffix)`, `parseRecordRoute(pathname)`,
`isFlowPath(pathname, { firstRun, busy })`, `composerForCollection(nsid)`.

### 1.28 `appLink.js`

`appOrigin()` → string, `buildAppLink({ ref, path, params })` → string.

---
## 2. Semantics and gotchas the port must preserve

### 2.0 Cross-cutting rules

#### 2.0.1 JS text primitives (`Util/Core/JSText.swift`, shared)

02-store and 03-services both ask the utils specs for a shared `jsTrim`; this
file defines it with the rest of the string primitives the social modules use.

- **JS whitespace** (`\s` in a regex, and what `trim`, `trimEnd`, `trimStart`
  strip): U+0009, U+000A, U+000B, U+000C, U+000D, U+0020, U+00A0, U+1680,
  U+2000 through U+200A, U+2028, U+2029, U+202F, U+205F, U+3000, U+FEFF. Not
  U+0085, not U+180E, not U+200B. `CharacterSet.whitespacesAndNewlines`
  differs (on swift-corelibs-foundation it has U+0085 **and U+200B** and lacks
  U+FEFF), and so does `Unicode.Scalar.Properties.isWhitespace` (has U+0085,
  lacks U+FEFF): use neither. Implement the set above as a literal `switch`
  on the scalar value.
- `jsTrim(s)`, `jsTrimEnd(s)`: strip that set (by Unicode scalar).
- `collapseWS(s)`: `s.replace(/\s+/g, ' ')`: every maximal run of JS whitespace
  scalars becomes one U+0020.
- `utf16Count(s)` = `s.utf16.count` (JS `.length`).
- `utf16Prefix(s, n)`: JS `s.slice(0, n)`. If the cut falls between a high and
  a low surrogate, JS keeps a lone high surrogate; Swift cannot hold one, so it
  **drops** that unit (the JS string would render it as U+FFFD; the drop keeps
  the record valid UTF-8). Document this as the one deliberate deviation.
- `utf16LastIndex(of: " ", in: s)`: JS `lastIndexOf(' ')`, a UTF-16 offset or -1.
- `scalars(s)` = `Array(s.unicodeScalars)` (JS `Array.from(s)`; the JS names it
  "graphemes" or "code points"). `scalarPrefix(s, n)` joins the first `n`.
- Grapheme clusters (`Intl.Segmenter`) only via `TrackerDraft.clampText`
  (12-screens-trackers), which `SpacesView.cleanGroupDraft` calls. Swift
  `Character` is a grapheme cluster (Unicode 15 rules on both platforms).
- `jsStringOf(_ v: JSONValue?)`: JS `String(x)`: number → `jsNumberString`,
  `true` → `"true"`, null → `"null"`, undefined → `"undefined"`. Only reached in
  `String(f.value)` (dataset detail) and `String(status.current)` (project
  standing); both see numbers.

Where each length is used (exhaustive for this scope):

| Call site | Unit |
|---|---|
| `feedItem.words(s, max)` length test and `slice(0, max - 1)` | UTF-16 |
| `moderation.snippet` length, `slice`, `lastIndexOf(' ')`, `max * 0.5` | UTF-16 |
| `richtext.externalEmbed` title `slice(0, 300)`, description `slice(0, 1000)` | UTF-16 |
| `richtext.clampPostText` count and cut | scalars; **`lastIndexOf(' ')` in UTF-16** compared to `max * 0.6`, then `cut.slice(0, lastSpace)` in UTF-16 |
| `richtext.postBudget` message | scalars; each mention `handle.length` in UTF-16 |
| `richtext.utf8Len` | UTF-8 bytes |
| `shareText.fitPostLines` budget, `shareText.clip`, `shareBoard.clip` | scalars |
| `groups.challengeFields` name (`graphemes()` is `Array.from`) | scalars, max 100 |
| `challengeEdit.clip` (name 100, about 1500) | scalars after `jsTrim` |
| `spacesView.cleanGroupDraft` (`clampText(name, 100, 200)`, `clampText(about, 300, 600)`) | grapheme clusters + UTF-8 bytes |
| `shareCompose.shortDid` (`length > 16`, `slice(0, 15)`) | UTF-16 (DIDs are ASCII) |
| `friendsBluesky.midSentence` `charAt(0)` / `slice(1)` | UTF-16 (first unit lowercased; an astral first char is left as is because `toLowerCase` of a lone surrogate is itself) |
| `feedItem.whoOf` cut DID `slice(0, 18)` | UTF-16 (DIDs are ASCII) |
| `shareText.logPostText` list note `slice(0, 140)` (no ellipsis) | UTF-16 |
| `friendsProfile.countWords` unknown noun `charAt(0).toUpperCase() + slice(1)` | UTF-16 (the nouns are ASCII) |
| `groups.hashLabel` `for (const ch of key) ch.charCodeAt(0)` | per scalar, its **first UTF-16 unit** (a high surrogate for astral scalars) |

#### 2.0.2 Numbers

- `formatNum(n)` (04 §2.0.2): max 3 fraction digits, grouping, shortest
  round-trip decimal rounded half away from zero; `nil`/NaN → `"0"`.
- **`toLocaleFixed(n, digits, locale)`** = `n.toLocaleString(locale, { minimumFractionDigits: d, maximumFractionDigits: d })`:
  take the shortest round-trip decimal of `|n|` (`jsNumberString`), round
  half away from zero to `d` fraction digits **in decimal** (`1.005` → `1.01`,
  `2.345` → `2.35`, `0.125` → `0.13`), pad with zeros to exactly `d`, group the
  integer part, prefix the locale minus if `n` is negative **even when the
  rounded value is zero** (`-0.004` → `"-0.00"`; `-0` → `"-0"` at `d = 0`).
  Used by `friendsFeed.amountText`, `groups.fmtFor(number)`, and (after a
  pre-round) `friendsProfile.fmt`.
- `n.toLocaleString()` with no options = `formatNum` (max 3 digits). Used by
  `friendsFeed.itemReading` counter target, `friendsGroups.featuredLine`,
  `friendsProfile.countWords`, `challengeEdit.leaveModel`, and
  `referrals.countWords` (the device locale: `1200` → `"1,200"` in en-GB and
  en-US, `"1.200"` in de-DE; the web pinned it to en-GB until its P6.18 fix round, 7a9bedc).
- `Math.round(x)` = `jsRound` (floor(x + 0.5) semantics, half toward +∞).
  `Math.trunc` = `.rounded(.towardZero)`. `Math.floor` = `.rounded(.down)`.
- `Number(x)` coercions on JSON values: `jsNumber` (01-model): `null` → 0,
  `''` → 0, `'12'` → 12, `true` → 1, `undefined`/objects/`'x'` → NaN.
  `Number(x) || 0` maps NaN and 0 to 0.
- `num(x)` in `groups.js`: `Number.isFinite(Number(x)) && x !== null && x !== '' ? Number(x) : null`.
  So `null`, `''`, `undefined`, `NaN`, `'x'` → nil; `'5'` → 5; `true` → 1;
  `0` → 0. Swift rows carry `Double?`, so it is `x.flatMap { $0.isFinite ? $0 : nil }`.
- `String(n)` / template literals of a number: `jsNumberString`.

#### 2.0.3 Dates and words

- `JSDate.parse(s)` (01-model) everywhere the JS calls `Date.parse(s)` or
  `new Date(s)`: date-only `YYYY-MM-DD` → UTC midnight; `YYYY-MM-DDTHH:MM[:SS[.sss]]`
  without an offset → local; with `Z`/offset → that instant; anything else →
  NaN / Invalid Date. `new Date(undefined)` is Invalid Date; `new Date(null)`
  and `new Date(0)` are the epoch (relevant only to `notifications.notificationTime`).
- Local day keys: `JSCalendar.dayKey(date)`; parse a key at local midnight
  with `JSCalendar.parseLocal(day:)` (`new Date(`${key}T00:00:00`)`), at local
  noon with `parseLocal(day:hour: 12)` (`T12:00:00`).
- `toLocaleDateString(locale, opts)`: `DateWords.string(date, template)` (04
  §2.0.3) with the injected locale and zone. Templates used here:
  `{ weekday: 'long', day: 'numeric', month: 'long' }` (`EEEEdMMMM`;
  en-GB "Sunday 1 November", en-US "Sunday, November 1"),
  `{ day: 'numeric', month: 'long' }` (`dMMMM`; "31 October"),
  `{ month: 'long' }` (`MMMM`), `{ month: 'short', day: 'numeric' }`
  (`MMMd`; en-US "Oct 1", en-GB "1 Oct"), the same with `year: 'numeric'`
  (`MMMdy`; en-US "Oct 1, 2026", en-GB "1 Oct 2026").
- **`toLocaleDateString` of an Invalid Date returns the string
  `"Invalid Date"`; it does not throw.** `groups.fmtDay`'s `try/catch` never
  fires for that; `challengeView.fmtDate('nope')` returns `"Invalid Date"`.
  Swift: return `"Invalid Date"` when the parse fails, to match.
- English-only tables (never localized): `feedItem.DAY_SHORT`
  `['Sun','Mon','Tue','Wed','Thu','Fri','Sat']`; `friendsFeed.WEEKDAY` (same) and
  `MONTH` `['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec']`;
  `notifications`' "Today"/"Yesterday"/"Earlier" (older days ARE localized);
  `hhmm` = two-digit 24-hour `HH:MM` everywhere.
- `en-GB` ordinal plural rules (`friendsGroups.ordinal`) are the same as the
  arithmetic fallback: `n % 10 == 1 && n % 100 != 11` → st, `== 2 && != 12` → nd,
  `== 3 && != 13` → rd, else th. Swift implements the arithmetic only.

#### 2.0.4 Sorting and comparing

- Stable sorts: `stableSorted(by:)` for every `Array#sort`.
- `localeCompare` on ISO timestamps and day keys: plain `<` on the strings
  (02-store §2.1; the formats are fixed ASCII). `localeCompare` on names and
  free text (`challengeEntries` name tiebreak, `groupsNotes` id tiebreak):
  `jsLocaleCompare`.
- A comparator result of `NaN` is "equal" (JS treats a falsy result as 0 and
  `a || b` moves on). Swift: compute the numeric difference, map NaN to 0.

#### 2.0.5 Form URL encoding (`Util/Core/FormURLEncoding.swift`)

`URLSearchParams.toString()`:

```
for each (key, value) in insertion order:
    encode(key) + "=" + encode(value), joined with "&"
encode(s): for each UTF-8 byte b of s:
    b in [A-Za-z0-9] or b in "*-._"  → the character
    b == 0x20                         → "+"
    else                              → "%" + two uppercase hex digits
```

`og.qs(params)` only adds a key when `v != null && v !== ''` (so `0`, `false`
are kept as `"0"`, `"false"`), with `String(v)`. In Swift the parameters are an
ordered `[(String, String?)]` (never a `Dictionary`); a `nil` or `""` value is
skipped.

#### 2.0.6 Records the social code reads loosely

The JS reads records through optional chaining and `||` defaults, so missing,
`null` and `''` usually behave the same. The Swift ports read the 01-model
lenses and must apply the **same default at the same place**; the spec below
says which (`v.name || 'Untitled'` vs `?? 'a tracker'` etc.). Where the JS
distinguishes `undefined` from `null` (`?? 0` in `goalPhrase`, `typeof
likeCount === 'number'` in `hasCounts`, `actorSupporter` booleans), so does
Swift (`Optional` vs a value).

---

### 2.1 `feed.js` (`buildFeed`)

```
byUri = trackers keyed by uri
items = []
for (uri, list) in entriesByTracker (insertion order of the object):
    t = byUri[uri]; skip if missing
    for e in list:
        ev = e.value || {}
        skip if !ev.date, skip if ev.backfill (truthy)
        push {
          id: `${uri}-${e.rkey || ev.date}`, type: 'entry', uri (the TRACKER uri), rkey: e.rkey,
          substrate: substrateOf(t), inputMethod: inputMethodOf(t) (t.value.inputMethod ?? null),
          icon: t.value?.icon || '', name: t.value?.name || 'Untitled',
          date: ev.date, createdAt: ev.createdAt || `${ev.date}T12:00:00`,
          value: ev.value, title: ev.title || '', note: ev.note || '', choice: ev.choice || '',
          images: ev.images || [], scale: t.value?.scale || 0, unit: t.value?.unit || '' }
for t in trackers where substrateOf(t) === 'project':
    for m in t.value?.milestones || []:
        if m.done && m.doneAt:          // linked steps never persist done/doneAt
            push { id: `${t.uri}-ms-${m.id}`, type: 'milestone', uri: t.uri, milestoneId: m.id,
                   substrate: 'project', icon, name, date: m.doneAt.slice(0, 10),
                   createdAt: m.doneAt, title: m.title }
items.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))   // newest first, stable
groups in first-seen order of date, then groups.sort((a, b) => b.date.localeCompare(a.date))
```

Gotchas:
- The entry item's `uri` is the **tracker's** URI (the entry's own URI is not
  on a `buildFeed` row; `myFeedItems` adds it back).
- `createdAt` falls back to **local noon string** `"<date>T12:00:00"` (no `Z`),
  which sorts as a string against real ISO stamps (`…T07:40:00.000Z`): string
  order, not instant order. Keep string order.
- Iteration order is `Object.entries(entriesByTracker)`: Swift stores
  `entriesByTracker` as `[String: [EntryRef]]`, which is unordered. Because the
  only later step is a **stable** sort on `createdAt`, the input order matters
  only for exact `createdAt` ties. Swift iterates `trackers` order (each
  tracker's entries list, in list order) and visits only trackers that have a
  key in `entriesByTracker`. The only observable difference from the JS is
  the relative order of two items with byte-identical `createdAt` strings from
  different trackers (open question 7). Note this in the code.
- `m.doneAt.slice(0, 10)` is the UTC date of the ISO stamp, not the local day.

### 2.2 `feedItem.js`

**`words(s, max = 22)`**: `t = jsTrim(collapseWS(String(s || '')))`; if
`utf16Count(t) <= max` → `t`; else `jsTrimEnd(utf16Prefix(t, max - 1)) + '…'`.

**`isTextPayload(item)`**: `substrate === 'list' || === 'dataset'`.
**`isNotes(item)`**: list, dataset, game, or `type === 'milestone'`.

**`feedEntryText(item)`** (null → `''`), first match wins:

| Condition | Words |
|---|---|
| `type === 'milestone'` | `words(title || 'Step done', 26)` |
| `substrate === 'time'` | `formatDurationPadded(value || 0)` |
| `substrate === 'list'` | `words(choice || title || note || 'A note', 26)` |
| `substrate === 'dataset'` | `f = (fields || []).find(x => x && (x.text || x.choice))`; `words(f?.text || f?.choice || 'A row', 24)` |
| `substrate === 'game'` | `words(result ? RESULT_WORD[result] || result : 'A match', 20)` (`RESULT_WORD = { win: 'Won', loss: 'Lost', draw: 'Drew' }`) |
| `substrate === 'project'` | `words(title || 'A step', 24)` |
| `inputMethod === 'toggle'` | `(value || 0) >= 1 ? 'Done' : 'Not done'` |
| otherwise (number) | `real = Math.round(fromStored(value || 0, scale || 0) * 1000) / 1000`; `formatReading(real, unit)` |

**`feedDetailText(item)`**:
- dataset: `parts = fields.map(f => f?.text || f?.choice || (f?.value != null ? String(f.value) : '')).filter(Boolean)`;
  `[note, parts.join(' · ')].filter(Boolean).join(' · ')` (raw stored value, not scaled).
- list: `[title, note].filter(Boolean).join(' · ')`.
- anything else: `[choice, note].filter(Boolean).join(' · ')`.

**`whoOf(item, myDid)`**: `myDid && item.actorDid === myDid` → `'you'`;
`actorHandle` → `"@" + handle`; `actorName`; `actorDid` →
`utf16Prefix(did, 18) + '…'`; else `'someone'`.

**`trackOf(item)`**: `${name || 'a tracker'}${cat ? ` · ${cat}` : ''}` where
`cat = substrate === 'time' ? choice : ''`.

**`clockOf(item)`**: `timeOf(startedAt) || timeOf(createdAt)` (a parsed Date is
always truthy, even the epoch) → local `HH:MM`; neither parses → `''`.
**`stampOf(iso)`**: parse fails → `''`; else `"${DAY_SHORT[getDay()]} HH:MM"` local.
**`engagementWord(item)`**: `likes = Number(likeCount) || 0`,
`replies = Number(commentCount) || 0`; parts `"N like"/"N likes"`,
`"N reply"/"N replies"` for those `> 0`, joined `' · '`.

**`feedItemFor(tracker, entry)`**: null unless both; the `buildFeed` entry row
for that one entry (same keys and defaults, including the tracker URI as `uri`
and the `createdAt` fallback).

**`feedItemFromRecords(entry, tracker, profile, { did = null, rkey = null })`**:
null without `entry`. `owner = did || didOfUri(entry.uri)` where
`didOfUri(u) = u.startsWith('at://') ? u.slice(5).split('/')[0] || null : null`.
Keys (exact):

```
id: entry.uri, uri: entry.uri, actorDid: owner,
actorHandle: p.handle || null, actorName: p.displayName || p.handle || null, actorAvatar: p.avatar || '',
trackerUri: ev.tracker || null, engagement: tv.engagement || null,
substrate: ev.trackerKind || 'number', inputMethod: tv.inputMethod ?? null,
name: tv.name || 'a tracker', icon: tv.icon || '', color: tv.color || '', unit: tv.unit || '', scale: tv.scale || 0,
goal: tv.goal || null, rating: tv.rating || null, fieldSchema: Array.isArray(tv.fields) ? tv.fields : null,
date: ev.date, value: ev.value, title: ev.title || '', note: ev.note || '', choice: ev.choice || '',
fields: ev.fields || null, startedAt: ev.startedAt || null, endedAt: ev.endedAt || null,
images: ev.images || [], createdAt: ev.createdAt || null, type: 'entry',
rkey: rkey || rkeyOfUri(entry.uri)       // last path segment when the uri has ≥ 5 '/' parts, else null
```

Note `rkeyOfUri` here is the local helper (`split('/')`, `parts.length >= 5`),
which on a space URI also returns the last segment (the rkey). Same result as
`SpaceURI.rkeyOf` for record URIs.

**`myFeedItems(trackers, entriesByTracker, opts)`** (opts: `did = null`,
`handle = null`, `from = null`, `to = null`, `now = new Date()`,
`totalOf = null`, `includeUnlisted = false`):

```
shown = includeUnlisted ? trackers : trackers.filter(t => t.value.visibility === 'public' && !inSpace(t))
        // inSpace(t) = !!(t.space || spaceOfUri(t.uri))
for g in buildFeed(shown, entriesByTracker):
    skip g when (from && g.date < from) or (to && g.date > to)
    for it in g.items:
        t = shown tracker for it.uri
        entry = it.rkey ? entriesByTracker[it.uri].find(e => e.rkey === it.rkey) : null
        ev = entry?.value || {}
        if !includeUnlisted && entry && !isPublic(ev.visibility ? ev : t.value): skip
        push {
          id: it.id, uri: entry?.uri || it.uri, actorDid: did, actorHandle: handle, actorName: null, actorAvatar: '',
          trackerUri: it.uri, substrate: it.substrate, inputMethod: it.inputMethod || null,
          name, icon || '', unit || '', scale || 0, color: t.value?.color || null,
          date, createdAt, startedAt: ev.startedAt || null, endedAt: ev.endedAt || null,
          value: it.value, title || '', note || '', choice || '', fields: ev.fields || null, result: ev.result || '',
          images: it.images || [], type: it.type, rkey: it.rkey || null,
          total: totalOf ? totalOf(t, entriesByTracker[it.uri] || [], it.date, now) || '' : '',
          mine: true, tracker: t, entry: entry || null }
```

Gotchas:
- An entry's own `visibility` overrides its tracker's only when **truthy**:
  `ev.visibility ? ev : t.value`.
- Milestone items have no `rkey`, so no entry and no entry-level check; they
  show whenever their tracker is shown. Their `uri` is the tracker URI.
- `uri: entry?.uri || it.uri`: the JS store can hold an optimistic entry
  without `uri`, which then gets the **tracker** URI; the hook then fills a
  real one with `buildAtUri`. Swift `EntryRef.uri` is always filled (01-model),
  so Swift always yields the entry URI. Equivalent to the hook's result.
- Output order: `buildFeed`'s (days newest first, items newest first within a day).
- `totalOf` returns words or a falsy value; falsy → `''`.

**`runningItem(runningTimer, trackers = [], now = new Date(), did = null)`**:
null unless `runningTimer.trackerUri` names a known tracker and `startedAt`
parses. `secs = max(0, jsRound((now - start) / 1000))`. Keys:

```
id: `${t.uri}:live`, uri: t.uri, trackerUri: t.uri, actorDid: did, substrate: 'time',
name: t.value?.name || 'Untitled', color: t.value?.color || null, choice: runningTimer.category || '',
date: dayKey(start) (local), createdAt: now.toISOString(), startedAt: runningTimer.startedAt,
endedAt: now.toISOString(), value: secs, live: true, mine: true,
total: `${formatDurationPadded(secs)} today`
```

`toISOString()` is `YYYY-MM-DDTHH:MM:SS.sssZ` (always ms, always `Z`): Swift
`ISO8601DateFormatter` with `.withFractionalSeconds` in UTC, or 01-model's
`ISOTime.string`.

**`entriesFromItems(items)`**: skip items without `trackerUri`; group by it
(first-seen order); entry `{ rkey: last '/' segment of String(it.uri || it.id || ''), value: { date, value, createdAt, note: note || '', title: title || '', choice: choice || '', fields: fields || undefined } }`
(`fields` key omitted when falsy).

**`trackerFromRow(row)`**: null without `row.uri`;
`{ uri, substrate: row.kind, value: row.record || {} }`. Swift `TrackerRef`
needs a `Substrate`: use `Substrate(rawValue: row.kind)`, else the 01-model
decode fallbacks (`value.$type`, then the URI's collection); if all fail, `nil`
(the JS would carry `substrate: undefined` and every `substrateOf` check would
fail; returning nil drops the row, which every caller already tolerates).

### 2.3 `friendsFeed.js`

Constants: `SESSION_GAP_MIN = 60`; `MIN = 60000`; `DAY = 86400000`;
`RATING_WORDS = ['Awful', 'Low', 'Okay', 'Good', 'Great']`; `WEEKDAY`, `MONTH`
(2.0.3).

**`itemTime(item)`**: `parse(createdAt) ?? parse(endedAt) ?? parse(startedAt) ?? (date ? parse(`${date}T12:00:00`) : null)`;
`parse(s) = Date.parse(s || '')` finite or null. Note `??`: a parse that yields
`0` (the epoch) is kept. The date fallback is **local noon**.

**`whenWords(ms, now)`** (non-finite → `''`):

```
today = startOfDay(now) (local midnight), day = startOfDay(ms), time = HH:MM
day === today                → time
back = jsRound((today - day) / DAY)        // DST-safe
back === 1                   → `Yesterday ${time}`
1 < back < 7                 → `${WEEKDAY[getDay()]} ${time}`
else (back ≥ 7 or future)    → `${getDate()} ${MONTH[getMonth()]}${year} ${time}`
                               year = ` ${fullYear}` when it differs from now's year
```

Future instants (`back < 0`) read as a date ("19 Oct 09:05").

**`checkinWords(name)`**: `n = jsTrim(name || '')`; `''` → `'Check-in'`;
`/check-?in/i` matches → `n`; else `${n} check-in`.

**`amountText(stored, scale = 0, unit = '')`**:
`sc = max(0, min(6, jsRound(Number(scale) || 0)))`;
`real = fromStored(Number(stored) || 0, sc)`; `digits = min(sc, 2)`;
`n = toLocaleFixed(real, digits)`; `unit ? `${n} ${unit}` : n`.

**`itemReading(item)`** (null item → null):

```
type === 'milestone' → title || 'A step'
time    → formatDurationPadded(value || 0)
list    → choice || ''
dataset → ''
game    → result ? RESULT_WORD[result] || '' : ''
project → title || ''
(number:)
v = Number(item.value)
inputMethod === 'toggle' → v >= 1 ? '' : null          // null: a recorded miss is hidden
!isFinite(v) → ''
inputMethod === 'rating':
    labels = Array.isArray(ratingLabels) ? ratingLabels : null
    min = isFinite(Number(ratingMin)) ? Number(ratingMin) : 1
    labels && labels[v - min] (truthy) → String(labels[v - min])
    !labels && 1 <= v <= 5 && !scale → RATING_WORDS[v - 1]     // a non-integer v gives undefined: treat as ''
    else → amountText(v, scale, '')
target = Number(item.target)
inputMethod === 'counter' && isFinite(target) && target > 0 → `${amountText(v, scale, '')} of ${target.toLocaleString()}`
else → amountText(v, scale, unit)
```

Note `Number(undefined)` is NaN, so a missing `value` reads `''` for a number
(not hidden), and `null` for a toggle (`NaN >= 1` is false).
`labels[v - min]` with a non-integer index is `undefined` (falls through).

**`itemNote(item)`**: `note = jsTrim(note || '')`. list →
`[jsTrim(title || ''), note].filter(Boolean).join(' · ')`; dataset → `row =
fieldSchema (array, non-empty) ? rowWords(schema, fields || []) : ''`,
`[row, note].filter(Boolean).join(' · ')`; else `note`.

**`rowWords(schema = [], fields = [])`**: `byKey` = fields with a truthy `key`
(last wins). For each schema field in order: `text = fieldDisplay(f, byKey[f.key])`
(04: toggle → Yes/No, text → text, choice → choice, value null → '', else
`formatNum(round2(fromStored(value, scale)))` + `' ' + unit`); skip empty;
`text`/`choice` types → `words`; `number` type without unit → `plain`; all
else (number with unit, rating, duration, toggle) → `rest`. Result:
`[...words, plain.join(' × '), ...rest].filter(Boolean).join(' · ')`.
`f.type` missing is not `'number'` here (strict equality), so a type-less field
goes to `rest`.

**`occurrenceIndex(records = [], config = null)`**:

```
list = config?.value?.checkins || config?.checkins || []
names = Map(id → name) for list items with a truthy id
occs = records.map(readOccurrence).filter(Boolean), sorted by date (string) then n
for o in occs (ascending):
    at = o.finishedAt || o.startedAt || null
    occ = { key: o.rkey, name: checkinWords(names.get(o.checkin) || o.checkin), at, date: o.date, checkin: o.checkin }
    for u in o.entries: byEntry.set(u, occ)                      // later occurrences overwrite
    for t in o.answered:
        byTrackerDay.set(`${t}|${o.date}`, occ)                  // later overwrite
        from = parse(o.startedAt); to = parse(o.finishedAt)
        if from != null: spans.push({ tracker: t, from: from - 5min, to: (to ?? from + 30min) + 5min, occ })
lookup(item):
    !item → null
    item.uri && byEntry.has(uri) → that occ
    tracker = item.trackerUri; none → null
    number = item.substrate === 'number' || !item.substrate
    stamped = parse(item.createdAt)
    number && stamped == null → byTrackerDay.get(`${tracker}|${item.date}`) || null
    t = number ? stamped : itemTime(item); t == null → null
    hit = spans.find(s => s.tracker === tracker && s.from <= t <= s.to && (!number || s.occ.date === item.date))
          // FIRST matching span, i.e. the earliest occurrence
    hit?.occ ?? null
```

Gotchas: a URI listed by two occurrences belongs to the later one, but a time
match goes to the earlier one. A number entry re-logged after the window (new
`createdAt`) belongs to no occurrence; one with no `createdAt` falls back to
the day's answering occurrence.

**`clusterItems(items = [], { occurrenceOf = () => null, gapMin = 60, leads = null })`**:

```
gap = gapMin * 60000
rows = items with t = itemTime(it) != null, occ = occurrenceOf(it) || null; stable sort by t desc
cards = []; lastFree = Map(actor → card); byOcc = Map(`${actor}|${occ.key}` → card)
for r in rows:
    actor = r.it.actorDid || ''
    if r.occ: card = byOcc.get(`${actor}|${r.occ.key}`)
    else: c = lastFree.get(actor); card = c if c && dayOf(c.newest) === dayOf(r.t) && c.newest - r.t <= gap
    if !card:
        card = { actorDid: it.actorDid || null, actorHandle: || null, actorName: || null, actorAvatar: || '',
                 actorSupporter: typeof it.actorSupporter === 'boolean' ? it.actorSupporter : null,
                 occ: r.occ, items: [], newest: r.t, oldest: r.t }
        cards.push(card); register in byOcc (occ) or lastFree (free)
    card.items.unshift(r.it)                        // ends oldest first
    oldest = min, newest = max
    fill actorName/handle/avatar from the item when the card has none
    actorSupporter: item true → true; item false and card null → false
for c in cards:
    c.lead = (leads non-empty ? c.items.find(i => i.uri && leads.has(i.uri)) : null) || c.items[0]
    c.id = `${c.actorDid || ''}|${c.occ ? c.occ.key : c.lead.id || c.lead.uri}`
    c.at = c.occ?.at ? parse(c.occ.at) ?? c.newest : c.newest      // cardTime
stable sort cards by at desc, then newest desc
```

`dayOf(ms)` is the local day key. `lastFree` points at the actor's most
recently **created** free card only. Items of one person with an occurrence
and without one never share a card.

**`cardLikes(card, likes = [], { known = true, unliked = null })`**: over
`card.items` skipping no-`uri`, `live`, milestone items:
`r = likeCountWithLocal(it, likes, it.uri, { known, unliked })`; `count += r.count`;
`r.liked` → push uri. `{ liked: likedUris.length > 0, count, likedUris }`.
`known` is false until the store has read your likes (05's
`OwnRecordsState` is not `known`); `unliked` is the set of subjects you took
back this session (the web's `hooks/useUnliked.js`).

**`answerableItem(it)`** = `!!it.uri && !it.live && it.type !== 'milestone'`.
**`hasCounts(it)`** = `typeof it.likeCount === 'number'` (Swift: `likeCount != nil`).

**`withCounts(items, counts)`**: `counts` empty → items unchanged; per item with
a `uri` and no counts, `c = counts.get(uri)`; found → copy with
`likeCount: Number(c.likeCount) || 0, likedByMe: !!c.likedByMe, commentCount: Number(c.commentCount) || 0`.

**`cardFigures(card, likes, { known = true, likesKnown = true, unliked = null, thread = null, needThread = false, countsReady = true, threadCount = 0 })`**:

```
agg = cardLikes(card, likes, { known: likesKnown, unliked }); base = { liked: agg.liked, likedUris: agg.likedUris }
!known                    → { ...base, likes: null, replies: null }
thread && thread.loaded   → leadOwn = answerableItem(lead) ? likeCountWithLocal(lead, likes, lead.uri, { known: likesKnown, unliked }).count : 0
                            leadLiked = !!thread.liked && answerableItem(lead)    // the thread's own word on your like of the lead
                            liked: base.liked || leadLiked
                            likedUris: leadLiked && lead.uri not in base.likedUris ? [...base.likedUris, lead.uri] : base.likedUris
                            likes: countsReady ? max(0, agg.count - leadOwn + (Number(thread.likeCount) || 0)) : null
                            replies: max(0, Number(thread.replies) || 0)
needThread                → likes: null, replies: null
else                      → likes: countsReady ? agg.count : null
                            replies: max(Number(lead?.commentCount) || 0, Number(threadCount) || 0)
```

Two different "known"s: `known` says whether the figures can be printed at
all (the AppView's counts); `likesKnown` and `unliked` are `cardLikes`' (has
the store read your likes, and what you took back). `thread.liked` is the
open thread's own reading of your like (`ThreadReading.liked`), which counts
as pressed whether or not the store has read your likes.

**`listWords(names)`**: drop falsy; 0 → `''`; 1 → it; else
`${all but last joined ', '} and ${last}` (no Oxford comma).

**`entryNames(items)`** (aligned with `items`):

```
list = items.map(it => { name: it.name || 'A tracker', long: reading ? `${name} ${reading}` : name,
                         note: first part of String(itemNote(it) || '').split(' · '), jsTrim })
       // reading = itemReading(it); null and '' and undefined all read as "no reading"
nameTwice = counts of name taken NOW; longTwice = counts of long taken NOW (before mutation)
for x: x.short = nameTwice(x) ? x.long : x.name
       if longTwice(x) && x.note: x.long = `${x.long}: ${x.note}`; x.short = x.long
stillTwice = counts of long recomputed after the loop
result: stillTwice(x) ? numbered: k = (seen[x.long] || 0) + 1 → { short: `${x.short} (${k})`, long: `${x.long} (${k})` }
                      : { short, long }
```

**`offProfileWords(off = [], total = 0)`**: names = truthy `off`; none →
`undefined` (Swift `nil`); `names.length >= total` →
`'This check-in is off your profile. Replies are public.'`; else
`${listWords(names)} ${1 ? 'is' : 'are'} off your profile. The rest, and replies, are public.`

**`cardWords(card, now)`**:

```
for it in card.items (oldest first):
    reading = itemReading(it); reading === null → skip the item entirely (no chip, no note)
    key = milestone ? `${it.trackerUri || it.uri}|${it.id}` : it.trackerUri || it.uri || it.id
    color = labelOf(it.color) || 'grey'; name = it.name || 'A tracker'
    chip = byTracker[key] or new { id: it.id || it.uri || key, name, color, item: it, seconds: 0, reading }
    time items add Number(value) || 0 to chip.seconds
    text = itemNote(it); text → notes.push({ id: `${it.id || it.uri}-note`, tracker: name, color, text })
chips out: reading = chip.item.substrate === 'time' ? formatDurationPadded(seconds) : chip.reading (the FIRST item's)
           text: reading ? `${name} ${reading}` : name
when = whenWords(cardTime(card), now)
meta = card.occ ? `${occ.name} · ${when}` : (one chip ? `${chips[0].name} · ${when}` : when)
shown = chips.length > 0 || notes.length > 0
```

**`cardGate(card, { viewerDid = null, follows = () => false, edge = null, own = 'known' })`**:

```
no viewerDid, or lead missing, no uri, live, or milestone → { allowed: false, reason: '', needsEdge: false }
isSpaceUri(lead.uri) → { false, spaceEngageWords(lead.uri, viewerDid), false }
ownerDid = card.actorDid; mode = lead.engagement || 'everyone'
mine = !!viewerDid && ownerDid === viewerDid
needsEdge = !mine && needsOwnerEdge(mode)       // raw mode: an unknown string needs no edge
allowed = canEngage({ ownerDid, viewerDid, mode, rel: { viewerFollowsOwner: !!follows(ownerDid), ownerFollowsViewer: edge } })
waits = !allowed && !mine && own !== 'known' && needsViewerEdge(mode) && !follows(ownerDid)
        && !(mode === 'mutuals' && edge === false)
waits → { allowed: false, reason: FOLLOWS_UNKNOWN[own] || '', needsEdge }
reason = allowed ? '' : engagementBlockedReason(mode) || 'Responses are limited here.'
```

With no viewer (signed out, a public page) nothing is allowed and nothing is
said, a space lead included: the page's bar is the way to an account. `own`
is 05's `OwnRecordsState` for the store's follows: while it is not `known`,
a gate that needs your follow (followers, mutuals) and does not find it says
why it waits (`failed`, `offline`) or says nothing yet (`wait`), instead of
"Only followers can respond here." A follow the store holds still opens it,
and a mutuals gate whose owner→viewer edge is `false` is settled whatever
your follows say (the plain reason). `following` never waits: your follow
plays no part in it.

**`spaceEngageWords(uri, viewerDid = null)`**: `space = spaceOfUri(uri)`;
`mine = !!viewerDid && parseSpaceUri(space)?.authority === viewerDid`;
`where = groupKindOf(space) || mine ? spacePlace(space) : 'a private
space'`; `` `Likes and replies aren’t available in ${where} yet.` ``. So a
group this app made reads `a private group`, an Open Social group `a
group`, your own private space (the viewer is its owner) `your private
space`, and someone else's, or any private space when no viewer is given, `a
private space`. A group is never called a space. `cardGate` gives it for a
space lead with its `viewerDid`; the thread's gate (13's `useThread`) words
a space entry with it too and passes the viewer since the final sweep's S1
(`spaceEngageWords(uri, viewerDid)`, `useThread.js:171`), so the thread on
your own private-space entry reads `Likes and replies aren’t available in
your private space yet.`, as its card does.

**`followsNobody({ scope, followingCount, followsKnown = false, live = false })`**:
`scope === 'following' && followingCount === 0 && (!!followsKnown || !!live)`.
Following may say "You don’t follow anyone yet" only when the count is an
answer: the store has read your own follows (`followsKnown`, 05's
`ownRecordsState` `'known'`), or the AppView, seen answering this session
(`live`), listed them. A first load that failed, with the AppView dark (which
answers an empty list), proves nothing (architecture rule 9).
`followingCount` is `feedService.loadFollowingFeed`'s, `null` when unknown
(03 §1.13, §2.8.7; a `null` is never `0`).

The feeds that fill these cards are 03's (`FeedService`, §2.8.7): every AppView read
is one attempt (no retry) with a 15 s deadline over the whole answer
(`APPVIEW_TIMEOUT_MS`), and a timeout is an error answer, so the screen says
it didn't load (never "nobody yet"). Following reads up to `FOLLOW_CHUNK =
100` followed accounts in one read; past that it reads each part of 100 for
keys only (`uri`, `indexed_at`), merges them, then reads the page's own rows
whole, `URI_CHUNK = 50` URIs a read, and says from its own reads whether an
older page may follow (`hasMore`). Nothing in this file pages or retries; it
takes the rows it is given.

**`mergeOwnItems(appItems = [], ownItems = [])`**: `own` = Map(uri → own item)
for own items with a uri. For each app item (skip null): own match → push
`{ ...own, likeCount: a.likeCount, likedByMe: a.likedByMe, commentCount: a.commentCount, indexedAt: a.indexedAt,
engagement: a.engagement ?? o.engagement ?? null, actorName: o.actorName || a.actorName,
actorHandle: o.actorHandle || a.actorHandle, actorAvatar: o.actorAvatar || a.actorAvatar,
actorSupporter: a.actorSupporter ?? o.actorSupporter }` and mark seen; else push
the app item. Then append own items with a uri not seen (own order). Own items
without a uri are dropped.

**`dailyTarget(tracker)`**: `g = value.goal`; null unless `g.type === 'reach'`
and `g.direction !== 'decrease'`; `agg = g.aggregation || 'latest'`;
`daily = agg === 'latest' ? (!g.period || g.period === 'day') : (agg === 'sum' && g.period === 'day')`;
`target = Number(g.targetValue)` finite and `> 0`; → `fromStored(target, value.scale || 0)`.

**`decorateOwnItem(item, tracker, defaultEngagement = null)`**: copy;
`!out.color && v.color` → color; `out.engagement == null` →
`v.engagement || defaultEngagement || null`; `dailyTarget` non-null → `target`;
`v.rating.labels` an array with any truthy entry → `ratingLabels = labels`,
`ratingMin = isFinite(Number(v.rating.min)) ? Number(v.rating.min) : 1`;
`!out.fieldSchema && Array.isArray(v.fields)` → `fieldSchema`.

**`decorateAppItem(item)`**: unchanged when no `goal` and no `rating`, or when
`target != null` or `ratingLabels` already set; else
`decorateOwnItem(item, { value: { goal, rating, scale: item.scale || 0 } }, null)`
(so `engagement` becomes `null` when absent).

### 2.4 `friendsOccurrences.js`

- `DAY_RE = /^\d{4}-\d{2}-\d{2}$/`.
- `localDay(ms)`: local `YYYY-MM-DD`.
- `dayAfter(day)`: `''` unless `DAY_RE`; `Date.UTC(y, m - 1, d + 1)` read back
  in UTC. Overflow rolls (`'2026-13-01'` → `'2027-01-02'`; keep).
- `occurrenceCursor(id, latest)`: `id && dayAfter(latest) ? `${id}-${after}` : ''`.
- `isOccurrenceOf(rkey, id)`: `!!id && parseOccurrenceRkey(rkey)?.id === id`
  (04: `<id>-<YYYY-MM-DD>-<n>`, so `mood-sample-2026-10-18-1` is id `mood-sample`).
- `checkinIds(config, max = 8)`: list = `config?.value?.checkins || config?.checkins || []`;
  for each `c` with string `id` (trimmed) valid per `isValidCheckinId` and not
  yet taken → push; stop at `max`.
- `authorsToRead(items, { viewerDid, timeOf })`: per item with an `actorDid`
  that is not the viewer: `t = timeOf ? timeOf(it) : Date.parse(it.createdAt || '')`;
  `day = DAY_RE.test(it.date) ? it.date : isFinite(t) ? localDay(t) : ''`; skip `''`;
  keep the max day per DID (string compare). Map in first-seen DID order.
- `pageFor(id, records)`: records whose URI's last segment `isOccurrenceOf(_, id)`.

### 2.5 `friendsProfile.js`

**Tabs.** `PROFILE_TABS = [{ value: 'trackers', label: 'Trackers' }, { value: 'check-ins', label: 'Check-ins' }, { value: 'badges', label: 'Badges' }]`;
`PEOPLE_TABS = ['followers', 'following']`;
`LEGACY_TAB = { activity: 'check-ins', people: 'followers', checkins: 'check-ins' }`.
`profileTab(param)`: `null`/`''` → `'trackers'`; `t = lowercased`; `known = LEGACY_TAB[t] || t`;
known in the five → it; else `null`. `isPeopleTab(tab)`.

**`countWords(n, known, noun)`**: unknown → `{ figure: '', noun: capitalised first UTF-16 unit }`;
`count = max(0, Number(n) || 0)`; `word = count === 1 ? noun.replace(/s$/, '') : noun`;
`{ figure: count.toLocaleString(), noun: noun === 'following' ? noun : word }`.

**`levelChip(row)`**: `xp = Number(row?.xp)` finite and `> 0` →
`` `Level ${levelWords(levelingFromXp(xp)).head}` `` (04: head is
`"<level> · <title>"` or `"<level>"`); else `''`.

**`streakWords(s)`**: `n = Number(s?.length)` finite `> 0` →
`${n}-${s.unit === 'week' ? 'week' : 'day'} streak`; else `''`.

**`bestStreak(showStreak, config, records = [], now)`**: `showStreak !== true` →
null (strictly `true`). `list = Array.isArray(config?.checkins) ? … : []`
(`config` is the singleton **value**). For each `c` with a string `id`:
`st = CheckinModel.streak(c, records, now, { pausedUntil: config.pausedUntil, pauses: config.pauses })`
(a throw skips it); keep the first strictly longer `length > 0` →
`{ length, unit }`.

**`latestEntry(entries)`**: max by `compareEntries`: date string, then
`Date.parse(createdAt) || 0`, then rkey string; skip entries without `value`;
ties keep the earlier.

**`fmt(real, scale)`** (private): `digits = min(max(0, scale || 0), 2)`;
`toLocaleFixed(jsRound(real * 10^digits) / 10^digits, digits)`.

**`trackerTile(row, entries = [], now, { partial = false })`**:
`tile = weekTile(row, entries, now)`; if `partial && tile.note`, replace a
trailing `"this week"` with `"lately"` (`'average this week'` → `'average lately'`).

`weekTile(row, entries, now)`:

```
v = row.record || {}; substrate = row.kind || v.substrate || 'number'
base = { uri: row.uri || null, color: labelOf(v.color) || 'grey', title: v.name || row.name || 'A tracker',
         value: null, unit: '', note: '', quote: null }
describe() = { ...base, note: jsTrim(String(v.description || row.description || '')) }
wk = { from: monday key, to: today key }      // weekWindow(now, now): cols Mon..Sun; to = col with today, else cols[6]
week = entries with value.date != null and from <= date <= to
project: steps = Array.isArray(v.milestones) ? v.milestones : []; none → describe()
         done = steps.filter(m => m && m.done && !m.trackerUri).length
         → { value: String(done), unit: `of ${steps.length} steps` }      // "of 1 steps" for one step: keep
list:    last = latestEntry(ALL entries filtered by jsTrim(String(note || title || '')) non-empty)
         none → describe(); text = jsTrim(String(last.value.note || last.value.title))
         → { quote: { text, date: last.value.date || null } }
         // a whitespace-only note hides a real title (note is truthy): keep
week empty → describe()
time:    secs = Σ Number(value) || 0
         goal reach && aggregation 'mean' → days = distinct dates; value formatDurationPadded(jsRound(secs / days)), note 'average this week'
         else → value formatDurationPadded(secs), note 'this week'
dataset: value String(week.length), unit 'row' | 'rows', note 'this week'
game:    value String(week.length), unit 'match' | 'matches', note 'this week'
number:  method = v.inputMethod || (Array.isArray(v.categories) ? 'clock' : null); scale = v.scale || 0
         vals = week.map(e => fromStored(Number(e.value.value) || 0, scale))
         toggle → days = distinct dates with Number(value) || 0 >= 1; value String(days), unit 'day' | 'days', 'this week'
         rating → mean of vals; value fmt(mean, 1); unit = isFinite(Number(v.rating?.max)) ? `of ${max}` : ''; 'average this week'
         agg = goal.type === 'reach' ? goal.aggregation || 'latest' : null; unit = v.unit || row.unit || ''
         agg 'sum'  → fmt(Σ vals, scale), unit, 'this week'
         agg 'mean' → fmt(mean, scale), unit, 'average this week'
         else       → latest = latestEntry(week); value fmt(fromStored(Number(latest.value.value) || 0, scale), scale)
                      note latest.value.date === wk.to ? 'today' : 'last logged'
```

**`kindWords(row)`**: substrate time → `'Time spent'`, list → `'Notes'`,
dataset → `'A form'`, project → `'A project'`, game → `'A game'`; else by
method (`inputMethod || (categories array ? 'clock' : null)`): toggle →
`'Yes or no'`, counter → `'A count'`, rating → `'A rating'`, else `'An amount'`.

**`goalPhrase(row)`**:

```
PER = { day: 'a day', daily: 'a day', week: 'a week', weekly: 'a week', month: 'a month', monthly: 'a month', year: 'a year', yearly: 'a year' }
project → n = milestones count; n ? `${n} ${n === 1 ? 'step' : 'steps'}` : ''
g = v.goal; !g || !g.type → ''
g.basis && basis not in {value, count} → ''
time = substrate === 'time'; scale = number ? v.scale || 0 : 0; unit = number ? v.unit || row.unit || '' : ''
amount(raw):
    time → formatDurationPadded(max(0, jsRound(Number(raw) || 0)))
    n = fmt(fromStored(Number(raw) || 0, scale), scale).replace(/\.0+$/, '')   // "12.0" → "12", "10.50" stays
    substrate === 'list' || basis === 'count' → `${n} ${Number(raw) === 1 ? 'entry' : 'entries'}`
    unit ? `${n} ${unit}` : n
freq = g.cadence?.frequency || 'daily'
streak → times = Number(timesPerPeriod) || 1; per = PER[freq] || 'a day'
         times > 1 ? `${times} times ${per}` : `every ${per minus leading "a "}`
range  → `${amount(g.min ?? 0)} to ${amount(g.max ?? 0)}`
limit  → `under ${amount(g.targetValue ?? 0)} ${PER[freq] || 'a day'}`
reach  → agg = g.aggregation || 'latest'; target = amount(g.targetValue ?? 0)
         latest → (!g.period || g.period === 'day') ? `${target} a day` : target
         mean   → `${target} on average`
         period 'rolling' → `${target} over ${Number(g.rollingWindowDays) || 7} days`
         PER[period] → `${target} ${PER[period]}`; else `${target} in all`
```

Quirks to keep: a list reach with `basis: 'count'` and no aggregation reads
`"30 entries a day"` (aggregation defaults to `latest`); `.0+$` only strips
when every fraction digit is zero, and only with `.` as the decimal mark.

**`discoverLine(row)`** = `[kindWords, goalPhrase].filter(Boolean).join(' · ')`.

**`DISCOVER_KINDS`** (verbatim, order kept):

```
{ value: 'all', label: 'Any kind', substrate: 'all' },
{ value: 'toggle', label: 'Yes or no', substrate: 'number', method: 'toggle' },
{ value: 'counter', label: 'A count', substrate: 'number', method: 'counter' },
{ value: 'value', label: 'An amount', substrate: 'number', method: 'value' },
{ value: 'rating', label: 'A rating', substrate: 'number', method: 'rating' },
{ value: 'time', label: 'Time spent', substrate: 'time' },
{ value: 'list', label: 'Notes', substrate: 'list' },
{ value: 'dataset', label: 'A form', substrate: 'dataset' },
{ value: 'project', label: 'A project', substrate: 'project' },
{ value: 'game', label: 'A game', substrate: 'game' },
```

**`matchesKind(row, kindValue)`**: unknown kind or `'all'` → true; substrate
(`row.kind || record.substrate || 'number'`) must equal; no method → true;
`method = inputMethodOfRecord(record) || 'value'`; kind `value` matches
`value` or the retired `timer`; else exact.

**`tileLabel(tile)`**: `fig = [value, unit, note].filter(Boolean).join(' ')`;
`fig ? `${title}, ${fig}` : title`.

**`tileNames(rows, { titleOf, ownerOf })`**: title = `jsTrim(String(titleOf(r) || 'A tracker')) || 'A tracker'`
(default `titleOf = r.record?.name || r.name || 'A tracker'`); with an owner →
`${title} by ${owner}`. Names occurring more than once: the **first keeps the
bare name**, later ones get `" (2)"`, `" (3)"` (unlike `entryNames`, which
numbers all of them from 1).

### 2.6 `friendsGroups.js`

**`ordinal(n)`**: `k = jsRound(Number(n))`; non-finite or `k <= 0` → `''`;
else st/nd/rd/th (2.0.3). (Differs from `groups.ordinal`, which truncates and
prints `0th`, `-1th`.)

**`challengeEntries({ challenges = [], participations = [], now })`**:

```
joinedBy = Map(p.value.challenge → p) for participations with a challenge (last wins)
for c in challenges (dedupe by uri, first wins; skip without uri or value):
    lifecycle = Challenge.lifecycle(v, now)                       // local days on the date part (fact 5); `when` below still reads instants
    if ended: end = Date.parse(`${String(v.endDate).slice(0, 10)}T23:59:59`) (LOCAL); no endDate → NaN
              drop if !isFinite(end) || now - end > 7 * DAY
    space = c.space || spaceOfUri(c.uri) || null
    entry = { uri, challenge: c, joined: joinedBy.has(uri), participation: joinedBy.get(uri) || null, space, lifecycle,
              when: whenText(lifecycle, challengeWindow(v, now)) || (ended ? 'Ended' : ''),
              kind: space ? 'Group challenge' : 'Challenge', name: v.name || 'Challenge' }
key(e): active → Date.parse(endDate || '') || Infinity; upcoming → Date.parse(startDate || '') || Infinity;
        ended → -(Date.parse(endDate || '') || 0)
sort: LIFE_ORDER { active: 0, upcoming: 1, ended: 2 }, then key(a) - key(b) (NaN = tie), then jsLocaleCompare(a.name, b.name)
```

`Date.parse(x) || Infinity` maps NaN **and 0** to Infinity.

**`featuredChallenge(entries)`**: first `upcoming && !joined`, else null.
**`featuredFromDiscovery(items, now)`**: for each item with uri and value, its
single `challengeEntries` entry; first `upcoming` →
`{ ...entry, people: max(0, trunc(Number(it.joined) || 0)) }`; else null.
**`featuredLine(entry)`**: `n = Number(entry.people)` finite `> 0` →
`${n.toLocaleString()} ${n === 1 ? 'person' : 'people'} in` + (`entry.including` ?
`, including ${including}` : ''); else `jsTrim(String(challenge.value.description || ''))`.
**`firstName(profile)`**: first JS-whitespace-separated word of the trimmed
display name; else `"@" + handle`; else `''`.
**`featuredKicker(entry, locale)`**: kind = `entry.space ? 'Group challenge' :
v.visibility === 'public' ? 'Public challenge' : 'Challenge'` (the **raw**
field: an absent visibility reads `Challenge`, although 01-model's
`ChallengeValue.effectiveVisibility` defaults to public; likewise
`groups.eyebrowFor` and `groupsNotes.notesPrivacy` test the raw string); `start = local
noon of startDate.slice(0, 10)`; invalid → kind; else
`${kind} · starts ${long weekday, day, long month in locale}`.

**`challengeFigure(entry, status, rank = null)`**:

```
rank && rank.at > 0 && rank.of > 0 → { big: ordinal(rank.at), small: `of ${rank.of}` }
!status || status.indeterminate → null
status.current == null || status.current === '' → null  // nothing logged yet is no reading (04 fact 16), never "0"
cur = Number(status.current); !isFinite → null
substrate = entry.challenge.value.substrate
asTime = substrate === 'time' && !status.unit && (status.type in {reach, limit})
fmt = asTime ? formatDurationPadded : formatNum
tgt = Number(status.target); unit = status.unit || ''
status.type === 'streak' && !unit → period = PERIOD_WORD[goal.cadence.frequency] || 'day'
                                     { big: fmt(cur), small: `${cur === 1 ? period : period + 's'} in a row`, compact: 'in a row' }
isFinite(tgt) && tgt > 0 → { big: fmt(cur), small: `of ${[fmt(tgt), unit].filter(Boolean).join(' ')}` }
else → { big: fmt(cur), small: unit }
PERIOD_WORD = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }
```

`figureText(fig)` = `[big, small].filter(Boolean).join(' ')`;
`membersText(n)`: finite `> 0` → `${n} member(s)` (`1` singular; `2.5` →
`"2.5 members"`); `rankOf(rows)`: index of `you` → `{ at: i + 1, of: rows.length }`.

**`stripGroups(groups = [], refusedBySpace = {})`**: the groups Friends shows
(D11's cards, DD5's rows), of both kinds. `CLOSED = { 'not-member',
'closed-to-members', 'deleted', 'deactivated' }` (01's `GONE_REFUSALS` plus
`closed-to-members`; its own copy, as `groups.js` keeps one). Keep `g` when
`g?.uri` and `!CLOSED.has(refusedBySpace?.[g.uri])` (spaceStore's last refusal
per group), and either `g.kind !== 'hosted'` (a group this app made that you
made or joined), or a group host's that has added this app or you joined:
`(g.added || g.joined) && !g.deactivated && g.vouched !== false &&
!g.hostRefused` (one the host switched off, no longer lists you, or none of
this app's hosts knows can't be opened here; Groups and challenges lists it
and says so). One a group host lists that hasn't added this app holds nothing
yet and is left out.

**`groupTileWords(group = {})`** → `{ kicker, line, subtitle, members, open }`:
`members = membersText(group.members)`; a group this app made (`kind !==
'hosted'`) → `{ kicker: 'Private group', line: members, subtitle: 'Private
group', members, open: false }`; a group host's: `open = !!group.open`;
`kicker = open ? 'Group' : 'Private group'` (its icon the globe, not the
lock); `handle` = the trimmed handle unless it equals the trimmed name (a
group with no display name is named by its handle: never twice on one card);
`line = [handle, members].filter(Boolean).join(' · ')`, `subtitle = handle ||
kicker`. D11's card prints the kicker over the name and `line` under it;
DD5's row its `subtitle` under the name and `members` on the right.

### 2.7 `friendsBluesky.js`

- `midSentence(name)`: `n = jsTrim(String(name || ''))`; `''` → `''`;
  `first` = first word (`split(/\s+/)`), `rest = first.slice(1)`; if `rest`
  non-empty and `rest !== rest.toLowerCase()` → `n` unchanged; else lowercase
  the first UTF-16 unit (`"BJJ rolls"` and `"MyFitnessPal steps"` keep their case;
  `"iPhone time"` → `"iPhone time"` because `"Phone"` has capitals).
- `tracksLine(names = [], max = 2)`: for each (string or `{ name }`):
  `w = midSentence(...)`; skip `''` and repeats by `w.toLowerCase()`; first
  `max` → `"Tracks " + join(', ')`; none → `''`.
- `blueskySuggestions({ follows, trackersByDid, viewerDid, following, blocked, max = 3 })`:
  per follow with a `did`, skip seen, the viewer, followed (`following.has`),
  blocked; `line = tracksLine(trackersByDid.get(did) || [])`; skip `''`;
  collect `{ did, handle: || '', displayName: || '', avatar: || '', line, n: trackers.length, at: index }`;
  stable sort by `n` desc then `at` asc; first `max`; drop `n`/`at`.

### 2.8 `groups.js`

**Small words.**
- `ordinal(n)`: `i = trunc(Number(n))`; non-finite → `''`; `t = i % 100`
  (JS remainder keeps the sign); `11...13` → `th`; `last = i % 10`: 1 st, 2 nd,
  3 rd, else th. `0 → '0th'`, `-1 → '-1th'`, `111 → '111th'`.
- `plural(n, one, many = one + 's')` = `${n} ${n === 1 ? one : many}` (`n`
  printed with `jsNumberString`).
- `peopleWords(n)` (`person`/`people`), `memberWords(n)` (`member`/`members`).
- `joinedCount(n)`: `x = max(0, trunc(Number(n) || 0))`; `< 1000` → `String(x)`;
  `k = x / 1000`; `k >= 10 ? jsRound(k) : jsRound(k * 10) / 10` + `"k"`
  (`1050` → `1.1k`, `9950` → `10k`, `15500` → `16k`, `999999` → `1000k`).

**When it runs.**
- `dayOf(iso)`: `/^(\d{4}-\d{2}-\d{2})/` on `String(iso || '')` → match or `''`.
- `dayIso(key)`: not `^\d{4}-\d{2}-\d{2}$` → nil; `d = new Date(`${key}T12:00:00.000Z`)`;
  invalid or `d.toISOString().slice(0, 10) !== key` → nil; else
  `d.toISOString()` (`"2026-11-01T12:00:00.000Z"`). Feb 29 only in leap years.
- `phaseOf(v, now)`: `today = dayKey(now)`; `start && today < start` →
  `upcoming`; `end && today > end` → `ended`; else `active` (string compares of
  day keys).
- `daysBetween(a, b) = jsRound((parseLocal(b) - parseLocal(a)) / 86400000)` on
  local midnights.
- `windowDays(v, now)`:
  `startsIn = start && today < start ? daysBetween(today, start) : null`; if
  `!start || !end || end < start` →
  `{ total: null, elapsed: null, left: end && today <= end ? daysBetween(today, end) : null, startsIn }`;
  else `total = daysBetween(start, end) + 1`,
  `elapsed = max(0, min(total, daysBetween(start, today) + 1))`,
  `left = max(0, daysBetween(today, end))`.
- `whenWords(v, now)`: upcoming → `startsIn === 1 ? 'Starts tomorrow' :
  startsIn != null ? `Starts in ${plural(startsIn, 'day')}` : 'Starts soon'`;
  ended → `'Ended'`; `left == null` → `''`; `left === 0` → `'Ends today'`;
  else `${plural(left, 'day')} left`.
- `fmtDay(key, opts)`: `''` for no key; `parseLocal(key)` formatted (invalid →
  `"Invalid Date"`). `longDay` = weekday long + day + month long
  ("Saturday 31 October" en-GB); `dayMonth` = day + month long ("31 October");
  `monthOf` = month long ("October").
- `wholeMonth(v)`: both dates, same `YYYY-MM`, start ends `-01`, and the local
  day after `end` has `getDate() === 1`.

**The rule in words.**
- `clamp6(s) = max(0, min(6, trunc(Number(s) || 0)))`; `tpl(v) = v.template || {}`;
  `unitOf(v) = jsTrim(String(tpl.unit || ''))`.
- `fmtFor(v, kind)` returns a `(n) -> String`:
  - `kind === 'streak' || 'days'` → `formatNum(jsRound(Number(n) || 0))`;
  - substrate `time` → `formatDurationPadded(Number(n) || 0)`;
  - substrate `number` → `scale = min(3, clamp6(tpl.scale))`; `Number(n)`
    finite → `toLocaleFixed(Number(n), scale)` else `''`;
  - else → `formatNum(Number(n) || 0)`.
- `countsEntries(v)` = substrate list or dataset, or `goal.basis === 'count'`.
- `targetWords(v)` (private): `raw = Number(goal.targetValue)`; not finite or
  `<= 0` → `''`; countsEntries → `plural(trunc(raw), dataset ? 'row' : 'entry', dataset ? 'rows' : 'entries')`;
  time → `formatDurationPadded(raw)`; else `formatNum(fromStored(raw, clamp6(tpl.scale)))` + `' ' + unit` when unit.
- `hasTarget(v)` = `Number(goal.targetValue) > 0`.
- `cadenceWords(c)` (private): `freq = c.frequency || 'daily'`;
  `times = max(1, trunc(Number(c.timesPerPeriod) || 1))`; per =
  `{daily: day, weekly: week, monthly: month, yearly: year}[freq] || 'day'`;
  `times > 1` → `${times} times a ${per}`; per day → `'Every day'`; else `Every ${per}`.
- `whatWords(v)` (first match):

| Condition | Words |
|---|---|
| no `v` | `Track together` |
| substrate `project` | `Most steps done` |
| no `goal.type` | `Track together` |
| streak | `cadenceWords(goal.cadence)` |
| reach, `hasTarget` | `${direction === 'decrease' ? 'Get down to' : 'Reach'} ${targetWords(v)}` |
| reach, aggregation `mean`, not countsEntries | `Lowest average` (decrease) / `Highest average` |
| reach, decrease | `Least ${unit}` / `Lowest total` (no unit) |
| reach, countsEntries | `Most rows` (dataset) / `Most entries` |
| reach, time | `Most time` |
| reach, `template.inputMethod === 'toggle'` | `Most days` |
| reach | `Most ${unit}` / `Most in total` |
| limit, no target | `Most days without` |
| limit | `Under ${targetWords(v)} a ${per}` (per from `goal.cadence.frequency`, default day) |
| range | `Stay in range` |
| otherwise | `Track together` |

- `ruleLine(v)`: both dates → `wholeMonth && !hasTarget` →
  `${what} in ${monthOf(start)}`; else `from = same YYYY-MM ? String(local getDate of start) : dayMonth(start)`,
  `${what} between ${from} and ${dayMonth(end)}`; only end →
  `${what} until ${dayMonth(end)}`; only start → `${what} from ${dayMonth(start)}`; neither → `what`.
- `ruleSentence(v, now)`: `month = start && end && wholeMonth ? ` in ${monthOf(start)}` : ''`;
  upcoming with a start → `${what}${month || (end ? ` until ${dayMonth(end)}` : '')}. Starts ${longDay(start)}.`;
  with an end → `${what}${month || (start ? ` from ${dayMonth(start)}` : '')}. ${ended ? 'Ended' : 'Ends'} ${longDay(end)}.`;
  else `${ruleLine(v)}.`
- `rowLine(v, now)` = `{ rule: ruleLine(v), when: whenWords(v, now), words: [rule, when].filter(Boolean).join(' · ') }`
  (D12's row subtitle in its two parts, so the row can keep the time whole on
  its own line, as `screens/groups/ChallengeLine.jsx` does; `words` is the
  line as one string). Was `rowSubtitle(v, now)`, which returned `words`.

**Colour and icon.**
- `hashLabel(key)`: `h = 0`; for each scalar `ch` of `String(key || '')`:
  `h = (h * 31 + firstUTF16Unit(ch)) >>> 0` (Swift `UInt32` with `&*`, `&+`);
  `LABEL_IDS[h % 6]` with `LABEL_IDS = ['brick','slate','mustard','moss','plum','kraft']`.
- `challengeColor(challenge, tracker = null)` =
  `labelOf(v.color) || labelOf(tpl.color) || (tracker ? labelOf(tracker) || 'grey' : hashLabel(challenge?.uri || v.name))`.
- `colorTrackerFor(challenge, tracker, trackers, spaceOf)`: tracker; else no
  substrate → null; else `compatibleTrackers(challenge, trackers, spaceOf)[0] || null`.
- `challengeGlyph(v, trackerGlyph = null)` = `goal.type === 'streak' && trackerGlyph ? trackerGlyph : 'trophy'`.

**Ranks.**
- `rankOrder(v)`: no goal type or project → `desc`; limit → `hasTarget ? asc : desc`;
  reach decrease → `asc`; range → `progress`; else `desc`.
- `num(x)` (private) = `Number.isFinite(Number(x)) && x !== null && x !==
  undefined && x !== '' ? Number(x) : null`; exported as **`readingOf`**: a
  standing's figure as a number, or nil when there is none (nothing logged
  yet: the engine's `current: null`, 04 fact 16; `''`; not a number). Never
  0 for a missing reading (`Number(null)` is 0), so a reach goal with nothing
  logged reads nothing, not "0 kg". `challengeView`, `spacesView` and Home
  read figures through it.
- **`rankedBoard(board)`** = `board && !board.partial ? board.ranked || [] :
  []`: the rows of a board (`useChallengeBoard`'s or `useGroupBoard`'s `{
  ranked, partial }`) that can be ranked out loud: all of them on a whole
  board, none on one read in part. A rank, a lead
  ("4.4 km to 2nd") or a total over a partial board would be over the members
  heard from only, so a screen states your own figure instead (architecture
  rule 9: a partial read is never read as everyone; `spacesView.heardFromRows`
  draws those members with no rank).
- `rankRows(rows, v)`: key = `progress` (order progress) or `current`, via `num`;
  sort: both null → index; null last; equal → index; asc `ka - kb`, else `kb - ka`.
  Rank: `i === 0 || k !== prev || k == null` → `rank = i + 1` (ties share, `1, 2, 2, 4`; each null its own).
- `gapWords(ranked, v, fmt = fmtFor(v), unit = unitOf(v))`:

```
i = index of you; none → ''; mine = num(rows[i].current); null → ''
u = unit && substrate !== 'time' ? ` ${unit}` : ''
rank 1: next = rows.find(j ≠ i && rank > 1) || rows.find(j ≠ i); none → ''
        gap = |mine - (num(next.current) ?? 0)|
        gap > 0 && next.rank > 1 ? `${fmt(gap)}${u} ahead of ${ordinal(next.rank)}` : `Level with ${ordinal(next.rank)}`
        // everyone level at 1st: next.rank is 1, so "Level with 1st", never a rank nobody holds
else:   above = last row before i with rank < rows[i].rank; none → ''
        gap = |(num(above.current) ?? 0) - mine|
        gap > 0 ? `${fmt(gap)}${u} to ${ordinal(above.rank)}` : `Level with ${ordinal(above.rank)}`
```

05's `homeModel.rankLine(ranked, v, fmt, unit)` (Home's challenge rail) is
`gapWords` plus a full stop, so 05 depends on this file's `Groups`, never the
reverse: `groups.js` imports nothing from 05, and `Groups` keeps no 05 type in
its signatures. `fmt` is any `(Double?) -> String`: `fmtFor(v, kind:)`'s
result, or 05's `HomeModel.daysFmt` (`plural(round(n), 'day', 'days')`, for a
streak board counted in days), which 05 declares with that shape so it
passes as is.

**Standing.**
- `daysLogged(entries, v, now, { misses = false })`: `start = dayOf(startDate) || '0000-00-00'`,
  `end = dayOf(endDate) || '9999-12-31'`, `last = today < end ? today : end`;
  distinct `date` with `start <= date <= last`, skipping (unless `misses`)
  entries whose `value != null && Number(value) <= 0`; `{ done, of: windowDays(v, now).elapsed ?? done }`.
- `standingFor({ v, status, board, entries, now })` (first match):
  1. you on `board` and `board.length > 1` → `{ strong: ordinal(you.rank), rest: `of ${board.length}`, kind: 'rank' }`;
  2. streak goal with `entries` → `{ strong: String(done), rest: `of ${plural(of, 'day')}`, kind: 'days' }`;
  3. no status / indeterminate → null;
  4. project → `Number(current)` finite → `{ strong: String(current), rest: `of ${plural(Number(target) || 0, 'step')}`, kind: 'steps' }` else null;
  5. `cur = num(current)`; null → null; `fmt = fmtFor(v, status.type)`;
     `unit = time ? '' : unitOf(v) || (countsEntries ? (dataset ? 'rows' : 'entries') : '')`;
  6. `hasTarget && status.type === 'reach'` → `{ strong: fmt(cur), rest: `of ${number ? formatNum(tgt) : fmt(tgt)}${unit ? ' ' + unit : ''}`, kind: 'target' }` (`tgt = num(target) ?? 0`);
  7. else `{ strong: fmt(cur), rest: unit, kind: 'total' }`.
- `boardMeasure(v)`: no goal type, or substrate not number/list → null; streak →
  `days`; not reach → null; list → `(!aggregation || 'sum' || basis 'count') ? 'total' : null`;
  number → `aggregation === 'sum' && basis !== 'count' ? 'total' : null`.
- `boardSelfValue(v, { status, entries, now })`: `days` → entries ?
  `daysLogged(..., { misses: true }).done` : null; `total` → status not
  indeterminate ? `num(current)` : null; else null.
- `boardValue(v, status)` = `num(current)` null → `''`; else `fmtFor(v, status.type)(cur)`.
- `eyebrowFor({ space = false, open = false, visibility, count = null })`:
  `space ? (open ? 'Group' : 'Private group') : visibility === 'unlisted' ?
  'Challenge by link' : 'Public challenge'`, then `count` truthy →
  ` · ${peopleWords(count)}`. `open`: a group host's group its admins opened
  to anyone (the screen draws the globe, not the lock).
- `figureOf(v)` (private): what each person's figure on a board is, as the
  goal scores it: reach → `challenge.goalAggregation(v.goal, v.substrate)`
  (2.23: list, game or a count always `sum`; none `latest`); else
  `v.goal?.aggregation || null`.
- `boardNote(v, { days = false })`: `agg = figureOf(v)`; `figures = agg ===
  'mean' ? 'Averages' : agg === 'latest' ? 'Latest figures' : 'Totals'`;
  `what` = project `Steps done`; streak → `days ? 'Days logged' : 'Streaks in
  days'`; time `${figures} in hours and minutes`; countsEntries `Entries`;
  unit `${figures} in ${unit}`; else `figures`; then
  `${what}, from each person’s tracker for this challenge.` A figure that
  isn't a sum says what it is ("Averages in km, from each person’s tracker
  for this challenge.", "Latest figures in kg, …", "Averages in hours and
  minutes, …"), never a total.
- `togetherWords(rows, v)`: `agg = figureOf(v)`; `''` for no `v`, streak,
  range, `agg === 'mean'`, `agg === 'latest'` (two people's latest weights
  added up are no figure of anything), project; `vals = rows.map(r =>
  num(r.status?.current ?? r.current))` non-null;
  none → `''`; `sum`; `u = time ? '' : unitOf || (countsEntries ? 'entries' : '')`
  (dataset also `entries` here); `figure = number ? formatNum(jsRound(sum)) : fmtFor(v, 'reach')(sum)`;
  `${figure}${u ? ' ' + u : ''} together`.

**Groups.**
- `tidTime(key)`: `/^[2-7a-z]{13}$/` else nil; decode base32-sortable
  (`'234567abcdefghijklmnopqrstuvwxyz'`, 5 bits per char, 65 bits: use
  `UInt128`, available in the Swift 6 stdlib on Linux and iOS 18+); `ms =
  Double(n >> 10) / 1000`; finite and `> 0` → `floor(ms)`; else nil.
- `groupChoices(groups)`: `base(g) = jsTrim(name) || 'A private group'`; when a
  base occurs more than once and the group has a TID time
  (`tidTime(g.skey ?? lastSegment(g.uri))`: `??`, so an empty-string `skey`
  does **not** fall back to the URI and reads as no time) →
  `${base}, made ${new Date(t).toLocaleDateString(locale, { day: 'numeric', month: 'long' })}`
  (the local day of the instant: en-GB `3 October`, en-US `October 3`); then
  any label still repeated is numbered `" (1)"`, `" (2)"` in order (all of
  them). `[{ value: g.uri, label }]`.
- **`unreadChallengeWords(state, { online = true } = {})`** → `{ title,
  subtitle }`: a row on Your challenges for one you joined whose record
  isn't here, by `useChallengeList`'s item `state` (`groups.js:629-636`):
  `'missing'` → `{ 'A challenge that’s gone', 'It was deleted. Open it to
  take it off your list.' }`; `'confirm'` (in a group that isn't one of
  yours yet, so nothing was read: its page asks Open it first, never that a
  host didn't answer) → `{ 'A challenge you joined', 'It’s in a group you
  haven’t opened here yet. Open it to see it.' }`; anything else → `{ 'A
  challenge you joined', online ? 'Its host didn’t answer. Open it to try
  again or remove it.' : 'It needs a connection to load. Open it to remove
  it.' }`.
- `groupLine({ members = null, together = '', running = '' })` =
  `[members ? memberWords(members) : '', together || running].filter(Boolean).join(' · ')`.

**The two kinds of group (D-24): one this app made, one on a group host.**
- **`CLOSED_CODES`** (exported) = `{ 'not-member', 'closed-to-members',
  'deleted', 'deactivated', 'unknown-host', 'app-refused', 'version' }`,
  01's `CLOSED_SPACE_CODES` code for code (a copy, because
  `constants/spaces.js` reaches `services/` and this pure module may reach
  only utils and constants; `scripts/check-groups.mjs` asserts the two
  agree). **`isClosedCode(code)`** = `CLOSED_CODES.has(code)`: a group
  closed to you by its refusal's code, so what you wrote in it can only be
  deleted. Delete what I wrote works for every one of them: it is
  `com.atproto.space.clearRecords` on your own PDS under your own sign-in,
  and asks nothing of the group's authority or host, which is what
  `unknown-host`, `app-refused` and `version` are about (`groups.js:648-664`).
- `rowRank(g)` (private): no `g` → 9; `isClosedCode(g.refused)` or (hosted
  and (`g.deactivated` or `g.vouched === false` or
  `isClosedCode(g.hostRefused)`)) → 5; own → `g.mine ? 0 : 1`; hosted →
  `g.added ? 2 : 3`. **`sortGroupRows(groups)`**: stable sort by
  `rowRank` (index tiebreak): yours, then the ones you joined, then a group
  host's that added this app, then one that hasn't (or didn't finish), and
  one closed to you last (by its last read's refusal, or what its host said:
  switched off, no longer listing you, or none of this app's hosts knows it).
- `PLACES` (private) = `{ personal: 'your private space', own: 'a private
  group', hosted: 'a group' }`. **`SPACE_OR_GROUP`** = `'a private space or a
  private group'`: the place before it is known (New tracker's who step,
  which may not say which is picked), true of your own space and of every
  group New tracker offers (`writableGroups` keeps those private).
  **`spacePlace(where)`**: `where` one of `PLACES`' keys (New tracker's pick
  by kind) → that; else not a space URI (`parseSpaceUri` nil, `''`, nil) →
  `''`; else `PLACES[groupKindOf(where) || 'personal']`. A group is a group,
  never a space (spec §7); callers write `spacePlace(x) || SPACE_OR_GROUP`
  where the place may be unknown.
- **`placesWords(wheres = [], { me = null } = {})`**: where several things
  kept in spaces are, in one sentence's words. For each URI that parses as a
  space (or a record in one; anything else skipped): a group this app made
  counts `own`, an Open Social group `hosted`, any other space your own,
  unless `me` is given and isn't its authority (someone else's: `a private
  space`). `space = otherSpace ? 'a private space' : ownSpace ? 'your
  private space' : ''`; `group = hosted ? 'a group' : own ? 'a private
  group' : ''` (a private group is a group too, so both kinds read `a
  group`); `[space, group].filter(Boolean).join(' or ')`; `''` when none is
  in a space. 06's `shareCompose.payloadPlace` reads it.
- **`newTrackerGroupCode(row = null, { gate = null, covered = true } = {})`**:
  why a new tracker (New tracker's, a copy, a challenge's clone) can't go in
  an Open Social group, as a code (02's `createTracker` makes one only in a
  group `SpaceStore.writableGroups` offers). `row` is the spaces store's row
  (`groupRowFor`) or nil; `gate` (`spacesView#spaceGate`'s answer) and
  `covered` (whether this sign-in covers the space's type) come from 02's
  `SpaceStore.groupOfferWhy(uri)`. In order: `row.open` → `'open'` (its
  admins opened it to anyone); `row.known && !row.added` → `'not-added'`;
  `gate.state === 'off'` → `'spaces-off'`; `covered === false` →
  `'not-covered'`; else `'unknown'` (the host's word on it hasn't come in,
  so it isn't known to be private). Open comes first: a new sign-in would
  change nothing there (`groups.js:750-756`).
- **`newTrackerGroupWords(row = null, { gate = null, covered = true, copy =
  false } = {})`**: the same, in words. `copy` false is the tracker store's
  refusal toast and the join sheet's line (`group` `This group`, `what` `a
  new tracker`, `there` `this one`); `copy` true is More's line beside
  Duplicate, which makes its copy in the tracker's own group (`Its group`,
  `a copy`, `its group`). By `newTrackerGroupCode`: `open` → `${group} is
  open to anyone, so ${what} can’t go in it.`; `not-added` → `${group}
  hasn’t added [App name] yet, so ${what} can’t go in it.`; `spaces-off`
  with `gate.reason` `not-granted` or `scope` → `Your sign-in doesn’t cover
  groups yet, so ${what} can’t go in ${there}. Sign out and back in to use
  them.`, with no reason (the check had no answer) → `Couldn’t check
  whether groups work here, so ${what} can’t go in ${there}.`, any other
  reason → `Groups aren’t available here yet, so ${what} can’t go in
  ${there}.`; `not-covered` → `Your sign-in doesn’t cover groups on other
  servers, so ${what} can’t go in ${there}.` (no "sign out and back in":
  a new sign-in helps only once the server asks for the `hostedGroup`
  grant); `unknown` → `${group} hasn’t loaded, so ${what} can’t go in it.`
  (`groups.js:767-783`). A group is never called a space here.
- **`splitMembers(list = [], authority = null)`** → `{ joined, pending }`:
  walk `list` (spaceStore's `membersBySpace[uri]`, `{ did, joined, owner? }`),
  skipping a missing `did` and repeats; `m.joined === false && m.did !==
  authority && !m.owner` → `pending` (added, hasn't joined; only its owner
  sees these), else `joined`. Then the owner (`did === authority` or `owner`)
  moves to the front of `joined`. A `joined` of `null` (not known: the
  writer set couldn't be read, or was cut short before them,
  `spaceService.loadGroupMembers`, 03) goes to `joined`, never under "Added,
  hasn’t joined yet"; the read is then partial, so the page says someone may
  be missing. A group host's roster is everyone in it.
- **`profilesByDid(rows = [])`** → `Map(did → row)`, first row per DID wins:
  people's profiles (`hooks/useProfiles`) for any list a page draws (a
  group's members, someone's followers), always looked up by DID, never by
  place, since while a changed list is read afresh the rows still hold the
  last list's people in its order.
- **`myRecordsIn(space, store = {}, spaceOf = () => null)`** → `{ trackers,
  entries, other }`: no space → zeros; `here(r) = !!r && spaceOf(r) ===
  space`; `trackers` = the store's trackers here; `entries` = the sum of
  their `entriesByTracker` lengths; `other` = challenges, participations and
  folders here (for Delete what I wrote, `spacesView.deleteMyDataWords`).
- **`inviteMode(space, myDid = null)`**: no space → `'public'` (a post that
  mentions them); `groupKindOf(space) === 'own'` → `'add'` when `myDid` is
  the space URI's authority (you made it: add them), else `'link'` (only its
  owner adds people; you can pass its link on); otherwise (a group host's
  group: its admins decide on its own site) → `null`.
- **`createNeedsNet(draft = {}, myDid = null)`**: what Start something
  together's Create needs a connection for: `draft?.where !== 'group'` → null
  (a public challenge needs none); `!draft.group` → `'group'` (a new group is
  made now, on the server that hosts your account, not queued);
  `inviteMode(draft.group, myDid) === 'add' && invitees.length > 0` →
  `'people'` (the people picked are added now); else null (an existing group
  and nobody to add: the challenge, and your joining it, queue).
- **`createNetWords(need)`**: `'group'` → `'You’re offline. Making a group
  needs a connection.'`; `'people'` → `'You’re offline. Adding people to the
  group needs a connection.'`; else `''`. Shown beside Create before it is
  pressed.

**Joining.**
- `joinable(v, now)` = `!!v.substrate && phaseOf(v, now) !== 'ended' && substrate !== 'game'`.
- `notInvited(challenge, viewerDid)`: a space challenge → false; `allow` =
  allowlist array; `allow.length > 0 && !(viewerDid && allow.includes(viewerDid))`.
- `actionWords(main, name)`: no `main.label` → `''`; `n = jsTrim(name)`; `!n` or
  label contains `n` or kind `milestone` → label; kind start/stop/unarchive →
  `${label} ${n}`; label `Add a note` → `Add a note to ${n}`; `Pick one` →
  `Pick one for ${n}`; `Write an entry` → `Write in ${n}`; else `${label}: ${n}`.
- `qualifyWords(challenge, tracker)`:
  `What you log in ${name}${start ? ` from ${dayMonth(start)}` : ''} counts, so you log once. ${where}${how}, so it qualifies.`
  with `name = tracker.value.name || 'this tracker'`, `where = space ? 'It’s in this group' : 'It’s public'`,
  `how = unit ? ` and uses ${unit}` : ' and is set up the same way'`.
- `copyWords({ alsoAsks = '' })`: `'Starts empty, set up exactly like everyone else’s.'`
  + (alsoAsks ? ` Your check-in would ask for it as well as ${alsoAsks}.` : '').
- `boardScope(v)` (private): streak → `your days`; time → `${Month} time` when
  whole month else `your time`; unit → `${Month} ${unit}` / `your ${unit}`;
  else `your progress`.
- `joinSentence(challenge, { open = false, hosted = false })`: in a space
  (`spaceOfUri(challenge.uri)`): `open` →
  `Anyone can read this group, so your name and ${scope} show to anyone who opens it. Leave any time; what you log stays yours.`;
  `hosted` → `Joining shows your name and ${scope} to everyone who can read the group. Leave any time; what you log stays yours.`;
  else `Joining shows your name and ${scope} to the group’s members. Leave any time; what you log stays yours.`;
  not in a space → `Joining is public: your name and ${scope} show on the board. Leave any time; what you log stays yours.`
  (`spacesView.joinPrivacy` picks the options and leads a hosted group's with
  `SPACE_COPY.hostedLead`.)
- `joinModel(challenge, trackers, { spaceOf, checkins = [] })`:
  `compatible = compatibleTrackers(challenge, trackers, spaceOf)`; options
  `{ value: uri, tracker, title: `Your ${name} tracker`, description: qualifyWords }`;
  not in a space: `list` = checkins with a string id; `holding` = first whose
  `trackers` includes any compatible URI; `pick = holding || list[0]`;
  `checkin = { id, name: pick.name || 'your' }`; `alsoAsks` = name of the first
  compatible tracker the holding check-in asks for (only when holding).
  `{ options, defaultValue: options[0]?.value || 'copy', copy: { title: 'A new tracker for this', description: copyWords({ alsoAsks }) }, checkin }`.
- `checkinWords(checkin)`: `n = jsTrim(name)` → `Add it to the ${n} check-in` / `Add it to a check-in`.

**Starting one.**
- `SCRATCH_KINDS` (verbatim):

```
{ id: 'amount', title: 'An amount', sub: 'Km run, pages read', icon: 'amount', substrate: 'number', inputMethod: 'value' },
{ id: 'count', title: 'A count', sub: 'Glasses, push-ups', icon: 'count', substrate: 'number', inputMethod: 'counter' },
{ id: 'yesno', title: 'Yes or no', sub: 'Meditated, no sugar', icon: 'yesNo', substrate: 'number', inputMethod: 'toggle' },
{ id: 'time', title: 'Time spent', sub: 'Reading, practice', icon: 'time', substrate: 'time', inputMethod: 'clock' },
{ id: 'notes', title: 'Entries', sub: 'Books finished, walks', icon: 'notes', substrate: 'list', inputMethod: 'note' },
```

- `sourceTrackers(trackers)`: not archived, substrate in `CHALLENGE_SUBSTRATES`,
  and not (number with a truthy `connection`).
- `metricOf(draft, trackers)`: source `tracker` → found by `trackerUri` →
  `{ substrate, inputMethod: inputMethod || null, unit: jsTrim(unit || ''), scale: clamp6(v.scale), rating: v.rating || null }`,
  not found → null; source `scratch` → kind found →
  `{ substrate, inputMethod, unit: (value|counter) ? jsTrim(d.unit || '') : '', scale: value ? clamp6(d.scale) : 0, rating: null }`; else null.
- `winOptions(m)`: none or project → `[]`; `daily = { id: 'daily', title: 'Every day', description: 'The longest run of days wins.' }`;
  number toggle → `[daily, { id: 'most', title: 'Most days', description: 'The most days done wins.' }]`;
  number rating → `[{ id: 'average', title: 'Highest average', description: 'The best average wins.' }, daily]`;
  else `[{ id: 'most', title: most, description: 'The biggest total wins.' }, { id: 'reach', title: 'Reach a target', description: 'Everyone aims for the same figure; the board shows who is closest.' }, daily]`
  with `most` = time `Most time`; list `Most entries`; dataset `Most rows`; unit `Most ${unit}`; else `Most in total`.
- `targetKind(m)` = time `hours`; list/dataset `count`; else `amount`.
- `goalForWin(win, m, target)`: no `m` or `win` → nil; `daily` →
  `{ type: 'streak', cadence: { frequency: 'daily' } }`; `average` →
  `{ type: 'reach', basis: 'value', aggregation: 'mean', direction: 'increase' }`;
  base `g` = counts → `{ type: 'reach', basis: 'count' }`; time →
  `{ type: 'reach', aggregation: 'sum', direction: 'increase' }`; else
  `{ type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' }`.
  `reach`: `t = Number(target)`; not finite or `<= 0` → `{ ...g, targetValue: 0 }`;
  else `targetValue = time ? jsRound(t * 3600) : counts ? trunc(t) : toStored(t, m.scale || 0)`.
  Key order matters for JSON equality tests: `type, basis?, aggregation?, direction?, cadence?, targetValue?`.
- `scratchTemplate(m)`: number → `{ inputMethod }` + `unit` when truthy + `scale`
  when truthy; else `{ inputMethod }`.
- `defaultDates(now)` = `{ start: dayKey(now), end: dayKey(make(y, m, d + 29)) }` (local).
- `emptyDraft(now)` (key order kept):
  `{ source: null, trackerUri: null, kind: null, unit: '', scale: 0, win: null, target: '', name: '', start, end, where: 'public', group: null, groupName: '', invitees: [], takePart: true }`.
- `draftProblem(draft, { trackers, now, step = 'all' })`: steps =
  `all ? ['what', 'rules', 'who'] : [step]`; checks in order:
  - what: `!source` → `Pick what it counts.` (source); source tracker and no
    metric → `Pick one of your trackers.` (tracker); scratch and no metric →
    `Pick what it counts.` (kind);
  - rules: wins non-empty and `win` not among them → `Pick how it’s won.` (win);
    `win === 'reach' && !(Number(target) > 0)` → `Set a target above 0.` (target);
    `!jsTrim(name)` → `Give it a name.` (name); start not a day → `Pick a start and an end.` (start);
    end not a day → `Pick a start and an end.` (end); `end < start` →
    `The end is before the start.` (end); `end < dayKey(now)` →
    `The end has already passed.` (end);
  - who: `where === 'group' && !group && !jsTrim(groupName)` →
    `Name the new group, or pick one.` (group).
  Returns `{ step, field, message }` or null. `draftBlocker` = its message or `''`.
- `bindsAsIs(tracker, draft, spaceOf)`: no tracker → false; `at = spaceOf(tracker) || null`;
  group → `!!draft.group && at === draft.group`; else `!at && visibility === 'public'`.
- `takePartWords(tracker, draft, spaceOf)`: name = `jsTrim(tracker.value.name) || 'your tracker'`;
  binds → `{ label: `Take part, counting ${name}`, description: '' }`; label
  `'Take part with a tracker set up for it'`; no tracker → no description; in a space →
  `at = spaceOf(tracker)`; `where = groupKindOf(at) && group ? 'another group' : spacePlace(at) || 'your private space'`
  (your own space `your private space`, a group this app made `a private group`, an Open Social group
  `a group`; a group is never called a space);
  `${name} is in ${where}, so a new one set up the same way counts for you${group ? ' in the group' : ''}.`;
  not group and not public → `${name} is off your profile, so a new public one set up the same way counts for you.`;
  group → `${name} isn’t in the group, so a new one set up the same way counts for you there.`; else ''.
- `setupLeaves(tracker, draft, spaceOf)`: `at = tracker && spaceOf(tracker)`; none → false;
  `!(draft.where === 'group' && draft.group === at)`.
- `challengeFields(draft, { trackers, myDid })`: no metric → nil;
  `name = scalarPrefix(jsTrim(name), 100)`, `substrate`, `startDate: dayIso(start)`,
  `endDate: dayIso(end)` (nil omits the key); project → no goal, else
  `goalForWin(win, m, target)` when non-nil; template from tracker
  (`templateFromTracker(t)`, plus `icon` from the tracker when truthy) or
  `scratchTemplate(m)`; `dids` = unique truthy invitee DIDs in order; when
  `where !== 'group'` and any → `allowlist = myDid && !dids.includes(myDid) ? [myDid, ...dids] : dids`.
- `draftRule(draft, { trackers })` = `ruleLine(challengeFields(draft, { trackers }))` or `''`.

### 2.9 `groupsNotes.js`

- `keyOf(n)`: `rkey = SpaceURI.rkeyOf(n.uri)`; `rkey && did` → `${did}|${rkey}`;
  else `uri`; else `${did || ''}|${createdAt || ''}|${text || ''}`.
- `mergeNotes(read, kept, myDid)`: concat `read` then `kept`; skip nulls and
  blank text; first per key wins; map to `{ id: key, uri: || null, did: || null,
  text: jsTrim(text), createdAt: || '', mine: !!myDid && did === myDid }`;
  stable sort by `createdAt` string, then `jsLocaleCompare(id)`.
- `noteAuthor(note, profile, { space })`: mine → `You`; displayName; handle →
  `"@" + handle without a leading @`; else `A member` (space) / `Someone`.
- `notesPrivacy(v, { space })`: space → `''`; unlisted →
  `Notes show to anyone who opens the challenge.`; else `Notes are public, like the challenge.`

### 2.10 `engagement.js` (the gate)

```
ENGAGEMENT_MODES = ['everyone', 'followers', 'following', 'mutuals', 'nobody']
DEFAULT_ENGAGEMENT = 'everyone'
ENGAGEMENT_OPTIONS = [
  { value: 'everyone',  label: 'Everyone',          help: 'Anyone can like or reply.' },
  { value: 'followers', label: 'Followers',         help: 'Only accounts that follow you.' },
  { value: 'following', label: 'People you follow', help: 'Only accounts you follow.' },
  { value: 'mutuals',   label: 'Mutuals',           help: 'Only people you follow who follow you back.' },
  { value: 'nobody',    label: 'No one',            help: 'No new likes or replies. Ones already given stay.' },
]
```

- `norm(m)`: one of the five or null.
- `engagementLabel(mode)` = the label, unknown → `Everyone`.
- `effectiveEngagement(tracker)` = `norm(tracker?.value?.engagement ?? tracker?.engagement) || 'everyone'`
  (accepts a store record, a raw record or a feed item). The account default
  never reaches a viewer.
- `engagementToSave(mode)` = `norm(mode) || 'everyone'`.
- `engagementOptions(defaultMode)`: the five with the default's label suffixed
  `" · your default"` (unknown default → everyone).
- `needsOwnerEdge(mode)` = `mode === 'following' || mode === 'mutuals'` (raw, no norm).
- `needsViewerEdge(mode)` = `mode === 'followers' || mode === 'mutuals'` (raw,
  no norm): deciding the gate needs YOUR follow of the owner (the store's own
  follows).
- `FOLLOWS_UNKNOWN` (verbatim, keyed by `OwnRecordsState`; `known` and `wait`
  have no entry, so they read `''`): until the store has read your follows,
  the line under a card or a thread whose gate needs your follow:
  `failed: 'Likes and replies wait for who you follow, which couldn’t be loaded.'`,
  `offline: 'Likes and replies wait for who you follow, which loads when you’re back online.'`.
- `FOLLOW_WAITS` (verbatim, same keys): Follow's toast while it waits for
  your follows (`screens/profile/FollowButton.jsx`):
  `failed: 'Who you follow couldn’t be loaded.'`,
  `offline: 'Who you follow loads when you’re back online.'`.
- `engagementBlockedReason(mode)` (normalized): followers →
  `Only followers can respond here.`; following →
  `Only people the owner follows can respond here.`; mutuals →
  `Only mutuals can respond here.`; nobody → `Responses are turned off here.`; else `''`.

**`canEngage({ ownerDid, viewerDid, mode = 'everyone', rel = null })`**:

```
m = norm(mode) || 'everyone'
!viewerDid                       → false        // every mode: a like or a reply needs an account
ownerDid && viewerDid === ownerDid → true
m === 'everyone' → true; m === 'nobody' → false
vfo = rel?.viewerFollowsOwner === true; ofv = rel?.ownerFollowsViewer === true
followers → vfo; following → ofv; mutuals → vfo && ofv
```

Truth table (viewer signed in, not the owner; `vfo`/`ofv` columns; `nil` = unknown):

| mode | T/T | T/F | F/T | F/F | T/nil | nil/T | nil/nil |
|---|---|---|---|---|---|---|---|
| everyone | Y | Y | Y | Y | Y | Y | Y |
| followers | Y | Y | n | n | Y | n | n |
| following | Y | n | Y | n | n | Y | n |
| mutuals | Y | n | n | n | n | n | n |
| nobody | n | n | n | n | n | n | n |
| unknown / missing | Y | Y | Y | Y | Y | Y | Y |

Signed out (`viewerDid` nil or `''`): no mode passes, whatever `rel` says
and whoever the owner is (a like or a reply is a record in your own repo, so
it needs an account; the signed-out public pages, D-22). The owner
(`viewerDid === ownerDid`, owner non-empty): every mode passes, `nobody`
included. `ownerDid` nil with a viewer: as the table (not "owner"); `ownerDid`
nil and no viewer: `false` (never "the owner always can").

**`likeCountWithLocal(item, likes, uri = item?.uri, { known = true, unliked = null })`**:
`theirs = !known && !!item?.likedByMe && !unliked?.has(uri)`;
`liked = !!uri && (likes.some(l => l?.value?.subject === uri) || theirs)`;
`delta = (liked ? 1 : 0) - (item?.likedByMe ? 1 : 0)`;
`{ liked, count: max(0, (Number(item?.likeCount) || 0) + delta) }`.
`known` false means the store has not read your likes yet (a failed first
load holds none): the AppView's `likedByMe` is taken as yours rather than a
missing local like read as an unlike, unless `unliked` (the subjects you
took back this session) holds `uri`. A local like still counts when
`unliked` holds the subject (liked again after taking it back).

### 2.11 `moderation.js`

- `REPORT_TYPES = ['account', 'tracker', 'entry', 'comment', 'challenge']`.
- `clean(s) = jsTrim(collapseWS(String(s ?? '')))`; `bareHandle(h) = clean(h)` minus one leading `@`.
- `whoWords(p)`: handle → `@handle`; else `clean(name)`; else `this account`.
- `personWords(p)`: `name = clean(name)`; non-empty, not starting `@`, not
  `Someone` → name; else handle → `@handle`; else `this account`.
- `blockWords({ following = false })`:
  `${seen} They aren’t told, but blocks are public records, as on Bluesky.` with
  `seen = following ? 'You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them.' : 'You won’t see each other’s check-ins, likes or replies here.'`
- `ownerWords(t)`: `clean(name)` → it; handle → `@handle`; else `''`.
- `snippet(text, max = 60)`: `t = clean(text)`; `utf16Count(t) <= max` → t;
  `cut = utf16Prefix(t, max - 1)`; `at = utf16LastIndex(of: ' ', in: cut)`;
  `(at > max * 0.5 ? cut.slice(0, at) : cut)` with trailing `[\s,.;:!?-]+`
  removed, then `…`.
- `labelOf(t)` (private) = `clean(t.label || (t.type === 'tracker' ? t.trackerName : ''))`.
- `canReportTarget(t, viewerDid)`: known type; string `did`; not the viewer's;
  non-account needs `uri` starting `at://`.
- `reportSubject(t)`: not reportable (no viewer check) → nil; account →
  `{ type, did }`; else `{ type, uri, did, collection: collection || null }`.
- `reportTitle(t)`: account `Report ${personWords(t)}`; tracker
  `Report “${label}”` / `Report this tracker`; entry `Report this check-in`;
  comment `Report this note` (noun note) / `Report this reply`; challenge
  `Report this challenge`; else `Report`.
- `reportDetail(t)`: account → handle shown only when `personWords(t) !== '@' + handle`;
  tracker → `By ${owner}` or `''`; entry → `join(label, owner)`; comment →
  `join(said ? `“${snippet(label)}”` : '', owner)`; challenge →
  `join(label, owner ? `made by ${owner}` : '')`; `join` = non-empty parts with `' · '`.
- `reportFailure(err, { online = true })`: `online === false` → `offline`;
  code `not_configured`/`not-configured` → `unavailable`; status 401 →
  `signed-out`; status 429 or code `rate_limited` → `rate-limited`; else `error`.
- `FAILURE_WORDS` (verbatim):

```
offline:        'Reporting needs a connection. Send it once you’re back online.'
unavailable:    'Reporting isn’t available in this app yet, so it can’t be sent.'
'signed-out':   'Your sign-in has lapsed. Sign in again, then send it: what you chose here is kept.'
'rate-limited': 'You’ve sent a lot of reports in a short time. Try again in a while.'
error:          'Couldn’t send the report. Try again.'
```

- `reportDraftKey(t)`: needs type and did; `report-draft:${type}:${account ? did : uri || did}`.
  iOS keeps it in the app's per-session store (the web uses sessionStorage).

### 2.12 `notifications.js`

- `NS_CHALLENGE = 'to.atpota.tracker.challenge'`, `NS_ENTRY = 'to.atpota.tracker.entry'`
  (literal; mirror `TRACKER_COLLECTIONS`).
- `TYPE_WORD = { challenge_invite: 'Invite', challenge_join: 'Join', follow: 'Follow', like: 'Like', comment: 'Reply', referral: 'Referral' }`.
- `notificationTime(n)` = `new Date(n?.indexed_at || n?.created_at || 0).getTime()`:
  ms, `0` when both are falsy, `NaN` when the string does not parse.
- `textFor(n)`: `who = actor_handle ? '@' + handle : 'Someone'`; invite →
  `${who} invited you to “${record.name || 'a challenge'}”`; join →
  `${who} joined your challenge`; follow → `${who} followed you`; like →
  `${who} liked your entry`; comment → `${who} replied: ${record.text || ''}`;
  referral → `${who} joined through your invite`; else `${who} sent you a notification`.
- `targetFor(n)`: follow/referral → `{ kind: 'profile', did, handle: || null }`
  or null without `actor_did`; no `subject_uri` → null; invite, join, or
  collection challenge → `{ kind: 'challenge', uri }`; like or collection entry →
  `{ kind: 'activity', uri }`; else `{ kind: 'record', uri }`. A comment on an
  entry without `subject_collection` is `record` (the collection is not sniffed
  from the URI).
- `clockFor(n)`: `ts = notificationTime(n)`; falsy (0 or NaN) → `''`; else `HH:MM`.
- `groupByDay(items, now)`: per row `ts`; falsy → key `unknown` (`at: null`),
  else local day key (`at: Date`); groups in first-seen order then sorted:
  `unknown` last, else key desc. `label`: unknown → `Earlier`; today → `Today`;
  yesterday (local `setDate(-1)`) → `Yesterday`; else the localized long
  weekday + day + month of `new Date(`${key}T00:00:00`)`. `today` flag;
  `count`; `countText = '<n> notification(s)'`; rows `{ n, at }` in input order.

### 2.13 `profile.js`

`DISPLAY_NAME_MAX = 64`, `BIO_MAX = 256`.
`effectiveProfile(profileValue, session)`:
`{ hasCustom: profileValue has at least one key, handle: session.handle || '',
displayName: v.displayName || session.displayName || handle || '',
description: v.description || session.description || '',
avatarBlob: v.avatar || null, bannerBlob: v.banner || null, bskyAvatarUrl: session.avatar || null }`.
`hasCustom` counts any key (including `$type`, `createdAt`).

### 2.14 `referrals.js`

- `REFERRAL_BADGE_IDS = ['recruiter', 'evangelist', 'ambassador']`.
- `OMITTED_REWARDS`:
  `[{ id: 'premiumSchemes', at: 3, why: 'Colour schemes change nothing visible: the app has System, Light and Dark only.' }, { id: 'supporter', at: 10, why: 'There are no supporter perks yet.' }]`.
- `badgeThreshold(badge, limit = 1000)`: first `n` in `0...limit` where
  `badge.test({ referrals: n })` (Swift: `LevelStats` with `referrals: n`, all
  else zero); a throw → nil; never → nil. With the catalog: recruiter 1,
  evangelist 3, ambassador 10.
- `referralSteps(badges, tiers)`: one step per count `>= 1`; badges (by
  `REFERRAL_BADGE_IDS` order, name from `badgeLook(id).name`) then tiers
  (`REFERRAL_TIERS = [{min:1,'Friend'},{min:3,'Advocate'},{min:10,'Ambassador'},{min:25,'Champion'}]`)
  merged by `at`; sorted by `at`. Result:
  `[{1, recruiter, Friend}, {3, evangelist, Advocate}, {10, ambassador, Ambassador}, {25, nil, Champion}]`.
- `stepWords(step)`: badge and tier with the same name → `${tier} badge and rank`;
  else `[badge ? `${name} badge` : '', tier ? `${tier} rank` : ''].filter(Boolean).join(' · ')`.
- `peopleWords(n)`: `1 person` / `n people`.
- `nextStep(count, steps)`: `c = max(0, floor(Number(count) || 0))`; first step
  with `at > c`; none → nil; `left = at - c`; `what = badge ? `the ${badge} badge` : `the ${tier} rank``;
  `more = c === 0 ? (left === 1 ? 'One person' : `${left} people`) : `${left} more``;
  `{ ...step, left, words: `${more} for ${what}` }`.
- `countWords({ count = 0, state = 'dark', online = true, loading = false, failed = false })`
  (`c = failed ? 0 : max(0, floor(Number(count) || 0))`), first match:
  dark → `{ false, '', '', 'Counting who joined comes online soon. Your link works now.' }`;
  loading → `{ false, '', '', '' }`; `c > 0` → `{ true, c.toLocaleString() (the device locale), c === 1 ? 'person' : 'people', '' }`;
  offline → `{ false, ..., 'You’re offline. Counting who joined needs a connection.' }`;
  failed → `'Couldn’t count who joined just now.'`; unknown →
  `'Nobody yet, as far as the app can tell. The count may still be coming online.'`;
  else `{ true, '', '', 'Nobody yet.' }`.
- `invitesModel({...})`: `reading = countWords(...)`; `c = known ? max(0, floor(count)) : 0`;
  `perks = referralPerks(c)` (`xp = c * 100`, tier by `REFERRAL_TIERS`);
  `ladder`; `top = known ? last step with c >= at : null`; steps
  `{ ...s, people: peopleWords(at), words: stepWords(s), reached: known && c >= at, current: top && at === top.at }`;
  `next = known && c > 0 ? nextStep(c, steps) : null`;
  `{ count: c, known, reading, xp: perks.xp, xpEach: 100, xpWords: 'Each person who joins also earns you 100 XP toward your level.', tier: known ? perks.tier : null, steps, next, progress: next ? { value: c, max: next.at, words: `${c} of ${next.at}` } : null }`.
  Never prints premium schemes or supporter perks.
- `answerWords(answer, name, { offline, followed })`: who = name || `They`;
  yes → `Thanks. ${who} ${name ? 'gets' : 'get'} the credit` + (followed ?
  `, and you’re following them` : '') + (offline ? `. It saves when you’re back online.` : `.`);
  no → `No problem. Nothing was saved.`; none → `That invite was already answered.`;
  self → `That link is your own, so there’s nothing to answer.`; failed →
  offline ? `Couldn’t save that while you’re offline. Try again once you’re back online.` :
  `Couldn’t save that. Try again.`; else `''`.
- `inviteQuestion(name)` = `Did ${name} invite you?` / `Did someone invite you?`.
- `INVITE_PUBLIC = 'Saying yes writes a public record that names who invited you.'`;
  `INVITES_PUBLIC = 'Who joined through your link is public: each yes is a record that names you.'`

### 2.15 `richtext.js`

- `utf8Len(str)` = `String(str || '').utf8.count`.
- **`buildRichText(segments)`**:

```
text = ''; byte = 0; facets = []
for seg in segments:
    s = typeof seg === 'string' ? { text: seg } : seg || {}
    chunk = String(s.text ?? ''); chunk === '' → continue (no facet)
    start = byte; text += chunk; byte += utf8Len(chunk)
    features = []                               // in this order
    s.mention → { $type: 'app.bsky.richtext.facet#mention', did: s.mention }
    s.link    → { $type: 'app.bsky.richtext.facet#link', uri: s.link }
    s.tag     → { $type: 'app.bsky.richtext.facet#tag', tag: String(s.tag) minus one leading '#' }
    features non-empty → facets.push({ index: { byteStart: start, byteEnd: byte }, features })
return facets.length ? { text, facets } : { text }       // no `facets` key when empty
```

  The composed post (`PostService.sendComposedPost`, 03-services): mentions with
  a `did` and a `handle`; `reserve = mentions ? 2 + Σ(utf16Count(handle) + 2) : 0`;
  `body = clampPostText(jsTrim(message), max(60, 300 - reserve))`; segments
  `[{ text: body ? body + '\n\n' : '' }, '@h1'(mention), ' ', '@h2'(mention), …]`,
  or `[{ text: body }]` without mentions.
- `externalEmbed({ uri, title, description, image })`: no `uri` → nil;
  `{ $type: 'app.bsky.embed.external', external: { uri, title: utf16Prefix(String(title || ''), 300), description: utf16Prefix(String(description || ''), 1000), thumb?: image } }`.
- **`clampPostText(text, max = 300)`**:

```
s = String(text || ''); points = scalars(s)
points.count <= max → s
cut = scalarPrefix(s, max - 1)
lastSpace = utf16LastIndex(of: ' ', in: cut)           // UTF-16 offset!
(lastSpace > max * 0.6 ? utf16Prefix(cut, lastSpace) : cut), jsTrimEnd, + '…'
```

  The UTF-16 index makes emoji-heavy text cut at a space that a scalar count
  would not reach (vector 5.20).
- `POST_MAX_GRAPHEMES = 300`.
- `postBudget(message, mentions = [], max = 300)`: `m = Σ (utf16Count(x?.handle) || 0) + 2`
  over **all** list entries (nulls count 2); `used = scalars(message).count + (list.length ? m + 2 : 0)`;
  `{ used, left: max(0, max - used), max }`. It over-counts the real line by one
  (the last handle has no trailing space); keep it.
- `hostOf(uri)`: WHATWG `new URL(uri).host`, or the input when it does not
  parse: lowercase ASCII host, `:port` when a non-default port is given
  (defaults http 80, https 443, ws 80, wss 443, ftp 21), `''` for URLs without
  a host (`mailto:x@y`). Swift: `URLComponents(string:)` with a scheme →
  `(host ?? "").lowercased()` + port rule (`URLComponents` keeps the host's
  case and reports `port 443` for `https://example.com:443/`, so both the
  lowercasing and the default-port drop are Swift's job); no scheme or parse
  failure → the input. One accepted deviation: WHATWG punycodes an IDN host
  (`hostOf("http://bücher.de/")` → `"xn--bcher-kva.de"`) while
  `URLComponents` returns `"bücher.de"`; the only callers show the app's own
  share-link host, which is ASCII.

### 2.16 `shareText.js`

Constants: `APP_NAME` and `TAGLINE` come from `src/constants/app.js`
(`APP_NAME = '[App name]'`, the placeholder until D-14;
`APP_TAGLINE = 'Check in once or twice a day. Track anything.'`, imported as
`TAGLINE`), and `shareText.js` re-exports `APP_NAME`. Swift reads
`AppWords.name` and `AppWords.tagline` (01 §4.17), so naming the app is one
edit there. `TAIL = 'Your records stay in your own account, not in the app.'`
(inline in the JS). The web's earlier values, which this spec carried until
its 2026-10-31 refresh, were `'tracker'` and `'Track your habits and goals
on the AT Protocol.'` (P7.2, 5dc68b2).

`STREAK_UNITS = { 'day', 'week', 'month', 'year' }` (`metrics.PERIOD_LABEL`'s
words, 04): a streak counts periods of its goal's cadence, so a weekly streak
reads `7-week streak`, never `7-day`. Each function below reads `per =
STREAK_UNITS.has(streakUnit) ? streakUnit : 'day'`.

**`logPostText({ trackerName, kind, valueText, streak, streakUnit = 'day', note, custom, includeStreak = true, event = 'log', period = '', total = false })`**:

```
lines = []; custom trimmed non-empty → lines.push(trimmed custom)
name = trackerName || 'my tracker'; figure = includeStreak !== false
val = figure && valueText ? valueText : ''; when = val && period ? ` ${period}` : ''
event goal   → `Hit my goal on ${name}${when}${val ? `: ${val}` : ''}.`
event record → `New best on ${name}${val ? `: ${val}` : ''}.`              // period never shown
event streak → figure && streak ? `${streak}-${per} streak on ${name}.` : `Kept my streak going on ${name}.`
kind time    → head = val ? `${val} of ${name} today` : `Logged time on ${name} today`; figure && streak >= 2 → += ` · ${streak}-${per} streak`
kind list    → `New entry in ${name}${note ? `: “${collapseWS(note) trimmed, utf16Prefix 140}”` : ''}`
kind project → `Milestone done on ${name}${val ? ` (${val})` : ''}.`
else         → head = !val ? `Logged ${name}` : when ? `${name}${when}: ${val}` : total ? `${name} so far: ${val}` : `Logged ${name}: ${val}`
               figure && streak >= 2 → += ` · ${streak}-${per} streak`
lines.join('\n')
```

Note: the list snippet is `.slice(0, 140)` (UTF-16) without an ellipsis.

**`logCardEmbed({ link, trackerName, event = 'log', valueText, streak, streakUnit = 'day', image, period = '', nameOnly = false })`**:
`name = trackerName || 'My tracker'`; title `${name} · ${APP_NAME}`, goal →
`Goal reached: ${name}`, record → `Personal record: ${name}`, streak →
`nameOnly || !streak ? `Streak: ${name}` : `${streak}-${per} streak: ${name}``;
`val = nameOnly ? '' : valueText`; description `val ? `${val}${period ? ` ${period}` : ''} · ${TAGLINE}` : `${TAGLINE} ${TAIL}``.

**`accountabilityPost({ name, substrate, event = 'log', figure = {}, note, share = null, handle, ref, to = '/' })`**:

```
nameOnly = share?.includeStreak === false
title = jsTrim(String(name || '')) || 'My tracker'
{ valueText = '', period = '', total = false, streak = 0, streakUnit = 'day' } = figure || {}
per = STREAK_UNITS.has(streakUnit) ? streakUnit : 'day'
og = [kind: event, title, handle: handle || nil, subtitle: 'Public accountability on the AT Protocol']
if !nameOnly: event streak && streak → value String(streak), unit streak === 1 ? per : `${per}s`; else valueText → value period ? `${valueText} ${period}` : valueText
link = shareUrl(og + [ref: ref || nil, to])         // ref last after stripping (2.0.5)
message = logPostText({ trackerName: name, kind: substrate, valueText, period, total, streak, streakUnit: per, note, event, custom: share?.message, includeStreak: !nameOnly })
embed = logCardEmbed({ link, trackerName: name, event, valueText, period, streak, streakUnit: per, nameOnly })
{ message, embed, link, ogImageUrl: ogImageUrl(og) }
```

`trackerName` is the **untrimmed** `name` (a blank name `"  "` prints as is in
the message and the card title; only the OG title falls back to `My tracker`).

**Legacy (kept, still exported):** `challengeInviteText({ challengeName, unit, goalType })` =
`I started a league on ${APP_NAME}: “${name || 'a league'}”. Come compete for ${how}.`,
`how` = streak `the longest streak`, limit `staying under the cap`, unit
`the most ${unit}`, else `the top spot`; `challengeCardEmbed({ link, challengeName, description })`
= title `${challengeName || 'League'} · ${APP_NAME}`, description
`description || 'Join this league and track together on the AT Protocol.'`.
The new UI uses the private `challengeInviteMessage` / `challengeInviteEmbed`,
identical with `challenge` for `league` (`“a challenge”`, `Challenge · ${APP_NAME}`,
`Join this challenge and track together on the AT Protocol.`).

- `referralInviteText()` = `I’m tracking my habits and goals on ${APP_NAME}, an open app on the AT Protocol where your data stays yours.`
- `inviteCardEmbed({ link, handle })`: `who = handle ? '@' + handle minus leading @ : ''`;
  title `collapseWS(`Join ${who} on ${APP_NAME}`)` trimmed (`Join on ${APP_NAME}` without a handle);
  description `${TAGLINE} ${TAIL}`.
- `widgetPostText({ title, valueText, sublabel })` =
  `${title || 'My progress'}${valueText ? `: ${valueText}` : ''}${sublabel ? ` (${sublabel})` : ''}`.
- `widgetCardEmbed({ link, title, valueText, image })`: title
  `${title || 'My progress'} · ${APP_NAME}`; description `valueText ? `${valueText} · ${TAGLINE}` : TAGLINE`.

**Paths.** `GROUPS_PATH = '/friends/groups'`, `BOARD_PATH = '/trackers/board'`;
`recordSharePath(uri)`: `/^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/` → `/profile/$1/$2/$3`
else nil (space URIs have more segments: nil); `challengeSharePath(c)` =
`recordSharePath(c.uri) || GROUPS_PATH`; `profileSharePath(session)`: handle
(minus `@`) else did → `/profile/<who>`; else `/`.
`refOf(session) = session.handle || session.did` (the `@` is stripped later by
`shareUrl`); `handleOf(session)` = handle minus `@` or nil.

**Gates.** `inSpace(record) = !!(record?.space || isSpaceUri(record?.uri))`;
`shareableTracker(t) = t && !inSpace(t) && t.value.visibility === 'public'`
(absent visibility is not public).

**`cleanMentions(mentions)`**: per row with a `did` and a handle that is
non-empty after stripping one leading `@` and trimming; first per DID;
`[{ did, handle }]`. (`'@'` alone → dropped.)

**`challengeInvitePayload({ challenge, mentions = [], session = null, to = null })`**:
in a space → nil; `v = challenge.value ?? challenge ?? {}` (a record or a bare
value); og `[kind: 'challenge', title: v.name || 'Challenge', subtitle: v.description || rankDescriptor(v), handle: session?.handle]`;
`link = shareUrl(og + [ref: refOf(session), to: to || challengeSharePath(challenge)])`;
`{ kind: 'challenge', message: challengeInviteMessage({ challengeName: v.name, unit: v.template?.unit, goalType: v.goal?.type }), mentions: cleanMentions(mentions), embed: challengeInviteEmbed({ link, challengeName: v.name, description: v.description }), link, ogImageUrl: ogImageUrl(og), subject: challenge?.uri || nil }`.

**`reportSharePayload({ title, widgetCount = 0, session, to, dashboard })`**:
dashboard in a space → nil; `name = title || 'Untitled board'`;
`sub = pluralize(widgetCount, 'chart')`; og `[kind: 'log', title: name, subtitle: sub, handle]`;
link to `to || profileSharePath(session)`; message `widgetPostText({ title: name, sublabel: sub })`;
embed `widgetCardEmbed({ link, title: name, valueText: sub })`; `subject: dashboard?.uri`.

**`widgetSharePayload({ heading, headline, session, to, tracker })`**: no
headline → nil; a tracker that is not `shareableTracker` → nil; `valueText =
jsTrim(`${headline.value}${headline.unit ? ' ' + unit : ''}`)`; og
`[kind: 'log', title: heading, value: valueText, subtitle: headline.sublabel || nil, handle]`;
link to `to || recordSharePath(tracker?.uri) || profileSharePath(session)`;
message `widgetPostText({ title: heading, valueText, sublabel })`; embed
`widgetCardEmbed({ link, title: heading, valueText })`; `subject: tracker?.uri`.

**Check-in summary.**
- `SUMMARY_ANSWER_MAX = 60`; `clip(s, n)` = `scalars(jsTrim(collapseWS(s)))`; `> n` →
  `jsTrimEnd(first n - 1) + '…'`; `nameOfTracker(t) = jsTrim(t.value.name) || 'A tracker'`.
- `shareableAnswer(a)`: tracker shareable, text non-blank, and no
  `entries[].value.visibility === 'unlisted'`.
- `fitPostLines({ head = '', lines = [], tail = '' })`: `compose(n)` =
  `[head, ...lines[0..<n], rest > 0 ? `And ${rest} more.` : '', tail].filter(Boolean).join('\n')`;
  `n = lines.count`; while `n > 1 && scalars(message) > 300` → `compose(--n)`.
  (With one line left it may still exceed 300; the composer then refuses it.)
- `checkinSummaryPayload({ name = 'Check-in', dateLabel = '', answers = [], streak = '', session, to })`:
  `given` = answers with a tracker and a non-blank text; none → nil;
  `shown = given.filter(shareableAnswer)`; `omitted` = unique names of the rest;
  `title = jsTrim(name) || 'Check-in'`; `head = dateLabel ? `${title}, ${dateLabel}.` : `${title} done.``;
  `lines = shown.map(a => `${clip(name, 40)}: ${clip(a.text, 60)}`)`;
  `tail = streak ? `Check-in streak: ${clip(streak, 20)}.` : ''`;
  og `[kind: 'log', title, subtitle: names ? clip(names.join(' · '), 120) : nil, handle]`;
  link to `to || profileSharePath`; embed title `${title} · ${APP_NAME}`, description
  `names ? `${clip(names.join(', '), 200)}. ${TAGLINE}` : TAGLINE`;
  `omitted` nil when empty; `omittedAll: shown.isEmpty ? true : nil`.
- `referralInvitePayload({ session, to = '/' })`: `ref = refOf(session)`; none → nil;
  og `[kind: 'referral', title: `Join ${handle ? '@' + handle : 'me'} on ${APP_NAME}`, subtitle: TAGLINE, handle]`;
  `{ kind: 'invite', message: referralInviteText(), embed: inviteCardEmbed({ link, handle }), link, ogImageUrl }`.

### 2.17 `shareCompose.js`

- `bskyPostUrl(uri, handle)`: `/^at:\/\/([^/]+)\/([^/]+)\/([^/?#]+)$/`, collection
  must be `app.bsky.feed.post`; `who = jsTrim(handle minus leading @) || did`;
  `https://bsky.app/profile/${encodeURIComponent(who)}/post/${encodeURIComponent(rkey)}`.
  `encodeURIComponent` keeps `A-Za-z0-9 - _ . ! ~ * ' ( )` and escapes the rest
  (`:` → `%3A`), unlike form encoding.
- `isComposable(p)`: object with a non-blank message, an `embed.external.uri`,
  a `link`, or any `mentions`.
- `namesSpace(p)` = `[p.subject, p.trackerUri].some(isSpaceUri)`.
- `postableMentions(m)` = rows with `did` and `handle`.
- `draftBudget(message, mentions, max)` = `postBudget(message, postableMentions(mentions), max)` plus `over = max(0, used - max)`.
- `budgetWords(b, mentions)`: nil when over; `${left} left, mentions included`
  when any postable mention; else `${left} left`.
- `shortDid(did)`: `utf16Count > 16` → first 15 + `…`; else as is.
- `mentionName(m)`: handle → `@handle` (one leading @ stripped); else trimmed
  displayName; else `shortDid(did)`; else `Someone`.
- `mentionWords(m)`: handle and status not `missing` → `{ text: who, remove: `Remove ${who}` }`;
  status `finding` → `{ `Looking up ${who}`, ... }`; else
  `{ `Couldn’t find ${who}, so they aren’t mentioned`, `Remove ${who}` }`.
- `overWords(b, mentions)`: not over → nil; `Too long by ${over}. A Bluesky post holds ${max} ${mentions ? 'characters, mentions included' : 'characters'}.`
- `payloadPlace(p)`: `uris = [p.subject, p.trackerUri]` that are space URIs;
  none → nil; else `Groups.placesWords(uris) || nil` (2.8): `a private
  group` for a group this app made, `a group` for an Open Social group,
  `your private space` for your own (what you post is yours), and the two
  joined by ` or ` when the payload names both (never a space).
- `spaceRefusedToast(p)`: `place = payloadPlace(p)` → `That’s in ${place}, so
  it isn’t posted to Bluesky.` or nil (the composer's toast when it is opened
  on something private: it closes and nothing is posted).
- `composeBlocker({ payload, message, mentions, online = true, signedIn = true })`
  in order: space → `{ space, `This is in ${payloadPlace(payload)}, so it can’t go on Bluesky.` }`;
  signed out → `{ signed-out, 'Sign in to post to Bluesky.' }`; offline →
  `{ offline, 'You’re offline. Posting needs a connection.' }`; blank message
  and no postable mention → `{ empty, 'Write something to post.' }`; over →
  `{ over, overWords }`; else nil.
- `blockerAnnouncement(b)`: nil/empty → `''`; over → `Too long for a Bluesky post.`; else `b.text || ''`.
- `offProfileName(tracker, { visibility })`: no tracker or in a space → nil;
  `vis = visibility in {public, unlisted} ? visibility : tracker.value.visibility`;
  public → nil; else `jsTrim(name || '')` (`''` for unnamed). Absent visibility reads off-profile.
- `composerPrivacy({ payload, mentions, offProfile })` first match:
  `omittedAll` → `Bluesky posts are public, so your answers are left out.`;
  more than 3 omitted → `Bluesky posts are public, so ${n} trackers that aren’t public are left out.`;
  1...3 → `Bluesky posts are public, so ${listWords} ${1 ? 'is' : 'are'} left out.`
  (`listWords` = `a and b`, `a, b and c`); `offProfile != null` →
  `${trimmed || 'This tracker'} is off your profile, but this post is public on Bluesky.`;
  one postable mention → `Bluesky posts are public, and @${handle} is told.`;
  several → `Bluesky posts are public, and the people you mention are told.`;
  else `Bluesky posts are public: anyone can see this one.`
- `possessive(name)` = trimmed ? `${n}’s` : `this tracker’s`;
  `firstRunLine(name)` = `Post this one, and ${possessive} later posts go out without asking.`;
  `notNowWords(name)` = `Not posted. You’ll see ${possessive} next post before it goes out.`
- `autoShareWords({ enabled = false, offProfile = false })`: `where = offProfile ?
  'Public on Bluesky, though this tracker is off your profile.' : enabled ?
  'Public, on your Bluesky account.' : 'Public, on your own Bluesky account.'`;
  enabled → `${where} Until you post the first one, each opens for you to check.`; else `where`.
- `copiedWords(p)`: challenge `Challenge link copied`; invite `Invite link copied`; else `Link copied`.
- `draftChanged(p, message, mentions)`: no payload → false; `String(message ?? '') !== String(p.message || '')`
  → true; else compare the truthy DID lists of `p.mentions` and `mentions` (length and order).

### 2.18 `shareBoard.js`

- `clip` as 2.16. `TAGLINE` is **not** 2.16's: `shareBoard.js` keeps its own
  `const TAGLINE = 'Track your habits and goals on the AT Protocol.'` (the old
  words, left behind when `shareText.js` moved to `constants/app.js`), so a
  board's card ends with the old tagline while its title already says
  `${APP_NAME}`. The port matches the web byte for byte with a separate
  `ShareBoard.tagline` holding those words (not `AppWords.tagline`); when the
  web moves it to `APP_TAGLINE`, point it at `AppWords.tagline` (section 6
  item 11).
- Every function takes `now` (the web's default `new Date()`), passed through
  to `widgetTile(widget, tracker, entries, now)` (05), so a post says what the
  tile drew: pass the same `now` the board was drawn with.
- `chartShareable(widget, tracker, entries, now)`: both, `shareableTracker(tracker)`,
  `m = widgetTile(widget, tracker, entries, now)` not `missing` and `jsTrim(String(m.value || ''))` non-empty.
- `chartLine(widget, tracker, entries, now)` =
  `${clip(m.heading, 40)}: ${clip(value, 30)}${m.note ? ` (${clip(m.note, 40)})` : ''}`
  with `value = jsTrim(`${m.value}${m.unit ? ' ' + m.unit : ''}`)`.
- `chartSharePayload({ widget, tracker, entries, session, now })`: not shareable → nil;
  `widgetSharePayload({ heading: m.heading, headline: { value: m.value, unit: m.unit || nil, sublabel: m.note || nil }, session, tracker })`.
- `boardSharePayload({ dashboard, widgets, trackers, entriesByTracker, session, now })`:
  no dashboard or in a space → nil; `name = boardName(dashboard)`; charts =
  `boardCharts(dashboard, widgets)` each with its tracker (`w.value.tracker`) and
  entries; `shown` = shareable ones (at `now`); none → nil; `omitted` = unique names
  (`jsTrim || 'A tracker'`) of charts whose tracker exists and is not shareable
  (a chart whose tracker is gone is neither shown nor named);
  `message = fitPostLines({ head: `${name}:`, lines: shown.map(c => chartLine(c.w, c.tracker, c.entries, now)) })`;
  `headings` = unique tile headings (at `now`) of `shown`; og
  `[kind: 'log', title: name, subtitle: clip(headings.join(' · '), 120), handle]`;
  link `shareUrl(og + [ref: handle || did, to: profileSharePath(session)])`;
  embed title `${name} · ${APP_NAME}`, description `${clip(headings.join(', '), 200)}. ${TAGLINE}` (this file's old tagline);
  `{ kind: 'log', message, embed, link, ogImageUrl, subject: dashboard.uri || nil, omitted: nil when empty }`.

### 2.19 `shareLog.js`

- `goalPeriodWords(goal)`: needs `scope === 'current'`; day `today`, week
  `this week`, month `this month`, rolling `in the last ${Number(rollingWindowDays) || 7} days`; else `''`.
- `withUnit(n, unit) = formatNum(n) + (unit ? ' ' + unit : '')`.
- `streakUnitOf(t)` (private) = `PERIOD_LABEL[habitPeriod(t)] || 'day'`
  (04 `metrics`: daily → `day`, weekly → `week`, monthly → `month`, yearly →
  `year`).
- **`logShareFigure(tracker, entries, { valueScaled = null, now })`**
  → `{ valueText: '', period: '', total: false, streak: 0 }` by default, plus
  `streakUnit` with a streak goal:

```
number:
  valueScaled != null → valueText = withUnit(fromStored(valueScaled, scale), unit); return
  goal streak → streak = habitStreak(entries, habitPeriod(t), habitTarget(t), now); streakUnit = streakUnitOf(t); return
  s = deriveGoalStatus(t, entries, { now }); indeterminate or current null/non-finite → return
  u = s.unit || unit
  goal reach: agg = aggregation || 'latest'
     sum  → valueText = Number(s.target) > 0 ? `${formatNum(s.current)} of ${withUnit(s.target, u)}` : withUnit(s.current, u)
            period = goalPeriodWords(goal); total = !period
     mean → valueText = `${withUnit(s.current, u)} avg`; period = goalPeriodWords(goal)
     else → valueText = withUnit(s.current, u)
  other → valueText = withUnit(s.current, u)
time:
  goal streak → streak = habitStreak(dailyItemCounts(entries), habitPeriod(t), habitTarget(t), now); streakUnit = streakUnitOf(t)
  valueScaled != null → valueText = formatDuration(valueScaled); return     // UNPADDED "1h 6m"
  secs = dailyDurationTotals(entries).find(date === local today)?.value || 0
  secs > 0 → valueText = formatDuration(secs)
list, dataset, game, project → defaults
```

### 2.20 `shareTriggers.js`

`TRIGGERS` (verbatim; `[{ value, label }]`, cadence first):

```
streak:     [cadence 'As you log', streak 'Streak milestones']
reach:      [cadence 'As you log', goal 'Hit the goal', record 'New record']
number:     [cadence 'As you log']
list:       [cadence 'As you write']
project:    [cadence 'Every milestone', goal 'When complete']
time:       [cadence 'As you record']
timeStreak: [cadence 'As you record', streak 'Streak milestones']
timeReach:  [cadence 'As you record', goal 'Hit the goal']
```

`triggersFor(t)`: project → project; list or dataset → list (game falls to the
number lists by goal type); time → timeStreak / timeReach / time by goal;
else streak / reach / number by goal. `triggerFor(t)`: the stored
`share.trigger` when offered, else `cadence`. `STREAK_MILESTONES_NOTE = 'At 7, 30, 100 days…'`.
`clampEvery(n) = max(1, min(365, floor(Number(n) || 1)))`.
`shareUnitWords(s)`: list `entry/entries`, project `milestone/milestones`, time
`session/sessions`, else `log/logs`. `everyText(n, s) = ${n} ${n === 1 ? one : many}`.

### 2.21 `og.js` and `appLink.js`

- `appOrigin()`: the web origin; Swift `AppLinks.origin` from configuration
  (`AppConfig.webAppOrigin`, trailing `/` stripped), `""` when unset.
- `ogImageUrl(params)` = `${origin}/api/og?${qs(params)}`.
- `shareUrl({ ref, ...params })` = `${origin}/s?${qs({ ...params, ref: ref ? String(ref) minus one leading '@' : undefined })}`.
  `qs` per 2.0.5; `ref` is last.
- `buildAppLink({ ref, path = '/', params = {} })`: `usp` with `ref` first
  (minus `@`) when truthy, then `params` (skipping null and `''`); `p = path`
  with a leading `/` added when missing; `${origin}${p}${qs ? '?' + qs : ''}`.
  Used by `referralService.inviteLink`.
- On iOS a received share link (`https://<origin>/s?…&to=/profile/…&ref=…`, or
  `?ref=` on any path) is a Universal Link: the app reads `ref` (02-store's
  pending referral) and routes `to` with `Permalinks.parseRecordRoute`.

### 2.22 `permalinks.js`

The `/space/…` form survives the October 29 alpha unchanged (`permalinks.js`
is untouched on this branch): `/space/<authority>/<type>/<skey>/<did>/<nsid>/<rkey>[/…]`,
the type passed through as an opaque string, so all three types
(`to.atpota.tracker.personal`, `.group`, `.hostedGroup`, 01 §3.15) route
alike. The vectors in 5.18 still use the bench's made-up type
`to.atpota.tracker.space.group`; any type string reads the same.

- `PROFILE_TABS = Set(['trackers', 'check-ins', 'badges', 'followers', 'following', 'activity', 'people', 'checkins'])`
  (case-sensitive).
- `splitAtUri(uri)`: space form → `parseSpaceUri`; needs did, collection, rkey
  → `{ did, collection, rkey, space: { authority, type, skey } }`; else
  `/^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/` → `{ did, collection, rkey, space: null }`; else nil.
- `recordUri(actor, nsid, rkey, space)`: space → `buildSpaceRecordUri(buildSpaceUri(authority, type, skey), actor, nsid, rkey)`;
  else `at://${actor}/${nsid}/${rkey}`.
- `recordPathForUri(uri, suffix)`: `tail = ${collection}/${rkey}${suffix ? '/' + suffix : ''}`;
  space → `/space/${authority}/${type}/${skey}/${did}/${tail}`; else
  `/profile/${did}/${tail}`; unparseable → nil. Segments are **not** encoded.
- **`parseRecordRoute(pathname)`**:

```
segs = pathname with leading/trailing '/' runs removed, split on '/', empty segments dropped
decodeSeg(seg) = decodeURIComponent(seg), or null for a malformed escape (no throw)
segs[0] === 'space':
    decoded = segs.map(decodeSeg); any null → null
    [_, authority, type, skey, actor, nsid, rkey, suffix, section] = decoded
    any of the first six missing → null
    suffix === 'edit' → { kind: 'record-edit', actor, nsid, rkey, space: { authority, type, skey }, section: section || null }
    else              → { kind: 'record', actor, nsid, rkey, space, suffix: suffix || null }
segs[0] !== 'profile' or segs.length < 2 → null
actor = decodeSeg(segs[1]); null → null
actor.toLowerCase() === 'edit' → null          // your profile's editor, which the router matches in any case
length 2 → { kind: 'profile', actor, tab: null }
length 3 and PROFILE_TABS.has(segs[2]) → { kind: 'profile', actor, tab: segs[2] }       // raw, not mapped
nsid = segs[2]; rkey = segs[3]; no rkey → { kind: 'profile', actor, tab: null }
suffix = segs[4] || null; suffix 'edit' → { kind: 'record-edit', actor, nsid, rkey, space: null, section: segs[5] || null }
else { kind: 'record', actor, nsid, rkey, space: null, suffix }       // any suffix string kept ("weird")
```

  Only the actor (profile) or every segment (space) is percent-decoded. A
  malformed escape (`%E0%A4%A`) parses as no record route rather than
  throwing before the app has drawn (the web reads `isFlowPath` on every
  address): Swift `URIComponent.decode` (`removingPercentEncoding`, nil for a
  malformed escape) gives the same nil, so there is no deviation. The
  profile branch decodes only the actor: an undecodable nsid, rkey or suffix
  is kept raw (`/profile/did:me/<nsid>/%E0%A4%A` → a record whose rkey is
  `%E0%A4%A`), as before. `toLowerCase` on the decoded actor is Swift
  `lowercased()` (`/profile/Edit`, `/profile/%45dit` → nil).
- `isFlowPath(pathname, { firstRun = false, busy = false })`: `firstRun || busy` → true;
  `p = '/' + path with leading/trailing '/' runs stripped`; true for
  `/trackers/new` and `/trackers/new/…`; `^/check-in/[^/]+(/done)?$`;
  `^/check-ins/[^/]+$`; your profile's editor, matched as the router
  matches it: `segs = p.split('/')`, `segs.length === 3 && segs[1] === 'profile'
  && decodeSeg(segs[2])?.toLowerCase() === 'edit'` (`/profile/edit`,
  `/profile/Edit`, `/profile/EDIT/`, `/profile/%45dit`; not
  `/profile/edit/followers`); `/friends/groups/new`;
  `/friends/groups/new-group`; or `parseRecordRoute(p).kind === 'record-edit'`.
  `null` → `'/'` → false. Nothing throws on a malformed escape.
- `composerForCollection(nsid)`: dataset `formComposer`, time `timeEntry`, game
  `scorecard`, list `logComposer`, else nil.

### 2.23 `challenge.js`

- **`rankDescriptor(value)`**: no value → `Shared`; project → `Most milestones`;
  `unit = template.unit || ''`; no goal type → `Track together`; streak →
  `Longest streak`; reach → decrease `trim(`Lowest ${unit}`)` else
  `trim(`Most ${unit || 'progress'}`)`; range → `Best adherence`; limit →
  `trim(`Least ${unit || 'usage'}`)`; else `Ranked by goal`.
- **`challengeLifecycle(value, now)`**: `today = dayKey(now instanceof Date ?
  now : new Date(now))`; `dayPart(iso) = /^(\d{4}-\d{2}-\d{2})/.exec(String(iso
  || ''))?.[1] || ''` (a challenge writes its dates as noon UTC on the chosen
  day, `groups.dayIso`, so the date part is that day everywhere);
  `start && today < start` → upcoming; `end && today > end` → ended; else
  active (string compares of day keys, the same rule as `groups.phaseOf`). A
  date with no `YYYY-MM-DD` prefix reads as none.
- `LIFECYCLE_LABEL = { upcoming: 'Upcoming', active: 'Active', ended: 'Ended' }`.
- **`challengeProgressFor(cv, tracker, entries, { substrateOf, deriveGoalStatus })`**:
  nil without cv or tracker; `start = startDate ? String(startDate).slice(0, 10) : '0000-00-00'`,
  `end` likewise `'9999-12-31'`; project → `{ type: 'project', met: total > 0 && done >= total, progress: total ? done / total : null, current: done, target: total, unit: 'milestones', label: `${done} / ${total} milestones`, indeterminate: false }`
  with `done` = manual (`done && !trackerUri`) steps; else `within` = entries
  with `start <= date <= end`; when `cv.goal?.type` → the tracker with its goal
  replaced (`{ ...tracker, value: { ...tracker.value, goal } }`);
  `clock = now` (a Date, or `new Date(now)`); `close = parseDayKey(end)` set
  to 23:59:59.999 local; `at = close is valid && close < clock ? close :
  clock`; `deriveGoalStatus(shim, within, { now: at })`. An ended challenge is
  read as it stood at the close of its last day: read from today, a streak
  would walk back from a day after the window and a limit or a period goal
  would read an empty current period. `now` defaults to `new Date()`; an end
  of `'9999-12-31'` (none) never closes.
- **`rankParticipants(rows)`**: stable sort by `status.progress` desc; both null
  → 0, null last.
- `TEMPLATE_KEYS = ['inputMethod', 'unit', 'scale', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']`.
- `CHALLENGE_SUBSTRATES = ['number', 'time', 'list', 'dataset', 'project']` (SUBSTRATE_ORDER minus game).
- `pickTemplate(v)`: copies each template key whose value is `!== undefined`
  (a stored JSON `null` IS copied: `{ unit: null }` stays). Swift: copy the raw
  `JSONValue` when the key is present, including `.null`.
- `templateFromTracker(t)` = `pickTemplate(t.value || {})`.
- `templateFromDraft(draft, buildFields)`: no `buildFields` → throws
  `TypeError('templateFromDraft needs the buildFields serializer')`;
  `rec = buildFields({ ...d, name: d.name || ' ', description: '', visibility: 'public' })`;
  `pickTemplate(rec || {})`. Swift: `buildFields` is a required closure, so the
  throw becomes a compile-time requirement.
- `buildTemplate({ tracker, challenge, draft, icon }, buildFields)`: tracker →
  `{ icon: t.value.icon (when truthy), ...templateFromTracker(t) }` (icon key
  first); challenge → its stored `template` as is; else
  `templateFromDraft({ ...draft, icon }, buildFields)` (the icon reaches
  buildFields but is not a template key).
- `metricFor({ tracker, challenge, draft }, { serializeFields, serializeRollups })`:
  `clampScale(s) = max(0, min(6, Number(s) || 0))` (no trunc: `2.5` stays);
  tracker → `{ substrate, inputMethod: v.inputMethod || null, scale, unit: v.unit || '', rating: v.rating || null, fields: v.fields || [], rollups: v.rollups || [] }`;
  challenge → the same from `template` with `substrate: challenge.value.substrate`;
  draft → `fields = serializeFields ? serializeFields(cfg.fields || []) : cfg.fields || []`;
  `numericKeys` = keys of fields whose type is number/rating/duration/toggle;
  `rollups = (serializeRollups ? serializeRollups(cfg.rollups || [], numericKeys) : cfg.rollups) || []`;
  `{ substrate: d.substrate, inputMethod: d.inputMethod, scale: clampScale(cfg.scale), unit: cfg.unit || '', rating: cfg.rating || null, fields, rollups }`.
- **`goalAggregation(goal, substrate)`**: not reach → nil; list, game or
  `basis: 'count'` → `sum`; else `aggregation || 'latest'`.
- **`compatibleTrackers(challenge, trackers, spaceOf = defaultSpaceOf)`**
  (`defaultSpaceOf(r) = r.space || spaceOfUri(r.uri) || null`):

```
v = challenge.value; no substrate → []
tpl = v.template || {}; want = goalAggregation(v.goal, substrate); here = spaceOf(challenge) || null
bound = goal && basis in {field, rollup} && goal.key ? goal : null
tplInput = inputFamily(tpl.inputMethod, substrate)
keep t when ALL of:
  !t.value.archivedAt; substrateOf(t) === substrate
  substrate !== 'project' → inputFamily(t.inputMethod) === tplInput, and for 'rating' ratingSpan(t) === ratingSpan(tpl)
  unitKey(t.unit) === unitKey(tpl.unit)          // trim + lowercase
  clampScale(t.scale) === clampScale(tpl.scale)
  have = goalAggregation(t.goal, substrate); !(want && have && want !== have)
  !bound || carriesBound(t.value, tpl, bound)
  (spaceOf(t) || null) === here
  here || t.value.visibility === 'public'
INPUT_FAMILY = { toggle: 'yes-no', counter: 'amount', value: 'amount', timer: 'amount', rating: 'rating', clock: 'clock',
                 note: 'entries', composer: 'entries', choice: 'entries', form: 'form', scorecard: 'scorecard' }
DEFAULT_INPUT = { number: 'value', time: 'clock', list: 'note', dataset: 'form', game: 'scorecard' }
inputFamily(m, s) = (m || DEFAULT_INPUT[s]) ? INPUT_FAMILY[that] || that : null
ratingSpan(r) = `${isFinite(Number(r?.min)) ? Number(r.min) : 1}..${isFinite(Number(r?.max)) ? Number(r.max) : 5}`
                // note Number(undefined) is NaN → default; Number(null) is 0 → "0"
sameField(a, b): both; (type || 'number') equal; unitKey equal; clampScale equal; rating type → ratingSpan equal
exprKey(e) = String(e || '') with all JS whitespace removed
carriesBound(tv, tpl, bound):
  field: mine = tv.fields.find(key); none → false; theirs = tpl.fields.find(key); theirs ? sameField : true
  rollup: mine = tv.rollups.find(key); none → false; theirs = tpl.rollups.find(key); none → true
          exprKey differs → false
          ast = rollupAstsFor([theirs], tpl field keys)[0].ast; for each var of astVars(ast):
              sameField(tv field, tpl field) must hold (a missing one fails)
```

### 2.24 `challengeEdit.js`

- `LOCK` (verbatim): `started: 'Fixed once it starts.'`, `ended: 'Fixed: it has ended.'`,
  `joined: 'Fixed once someone else has joined.'`, `unknown: 'Fixed until who has joined can be read.'`,
  `laterOnly: 'Someone else has joined, so it can only move later.'`,
  `laterUnknown: 'It can only move later until who has joined can be read.'`.
- `othersJoined(count, ownerIn = false)`: `count == null` or not finite → nil;
  `max(0, trunc(n) - (ownerIn ? 1 : 0))`.
- `targetField(v)`: no target → nil; time → `{ kind: 'hours', value: jsRound(raw / 3600 * 100) / 100, unit: 'hours', step: 0.5 }`;
  list/dataset/count → `{ kind: 'count', value: trunc(raw), unit: dataset ? 'rows' : 'entries', step: 1 }`;
  else `{ kind: 'amount', value: fromStored(raw, scale), unit: jsTrim(tpl.unit || ''), step: scale ? 1 / 10^min(scale, 2) : 1 }`
  (`scale = clamp6(tpl.scale)`).
- `targetToStored(v, real)`: `t = Number(real)` finite `> 0` else nil; time →
  `jsRound(t * 3600)`; counts → `trunc(t)`; else `toStored(t, clamp6(tpl.scale))`.
- **`editModel(challenge, { now, others })`**:

```
phase = phaseOf(v, now); today = dayKey(now); start, end = dayOf(...)
nobody = others === 0; joinReason = others == null ? LOCK.unknown : LOCK.joined
start: ended → {false, LOCK.ended}; active → {false, LOCK.started}; !nobody → {false, joinReason}; else {true, '', min: today}
end:   ended → {false, LOCK.ended}
       floor = max string of [start, active ? today : ''] (non-empty), else today
       nobody → {true, '', min: floor}
       else   → {true, others == null ? LOCK.laterUnknown : LOCK.laterOnly, min: end && end > floor ? end : floor}
              // unknown: the end still only moves later, and the words don't claim anyone joined
target: field = targetField(v); none → nil; ended → {...field, false, LOCK.ended}; !nobody → {..., false, joinReason}; else {..., true, ''}
→ { phase, start, end, target }
```

- **`editFields(challenge, draft, model = editModel(challenge))`** returns
  `{ fields, problem }` (first problem wins, `fields` nil then):

```
name = scalarPrefix(jsTrim(draft.name), 100); '' → name 'Give it a name.'
fields = { name }
about = scalarPrefix(jsTrim(draft.about), 1500); about !== jsTrim(v.description || '') → fields.description = about || REMOVE
curStart, curEnd = dayOf(...)
start = model.start.editable ? String(draft.start || curStart) : curStart
end = String(draft.end || curEnd)
start editable && start !== curStart:
    !DAY → start 'Pick a start.'; min && start < min → start 'It can’t start in the past.'; fields.startDate = dayIso(start)
end editable && end !== curEnd:
    !DAY → end 'Pick an end.'; start && end < start → end 'The end is before the start.'
    min && end < min → end (reason is laterOnly or laterUnknown ? that reason : 'It can’t end in the past.'); fields.endDate = dayIso(end)
else if start && curEnd && end < start → start 'The start is after the end.'
target editable && draft.target not undefined/null/'':
    stored = targetToStored(v, draft.target); nil → target 'Give it a target above 0.'
    stored !== Number(goal.targetValue) → fields.goal = { ...goal, targetValue: stored }
```

  Swift: `ChallengeEditDraft.target` is the field's `String?` and
  `targetToStored` takes a `Double?`, so `editFields` converts with
  `jsNumber(draft.target)` (01-model) after the nil/empty test: `"abc"` →
  NaN → nil → `Give it a target above 0.`; `" 12 "` → 12 (JS `Number` trims).

  `description: undefined` means "remove the key" (store `updateChallenge`).
- `leaveModel({ challenge, participation, tracker, entries = [], participations = [], nameOf = null })`
  → `{ copy, entries, label, also, note }`: `copy` =
  tracker, `participation.value.joinedVia === 'clone'`, challenge uri, and
  `tracker.value.source.uri === challenge.uri`; `n` = entries count (an array)
  or `max(0, trunc(Number(entries) || 0))`; count words `nothing logged yet` /
  `1 entry` / `${n.toLocaleString()} entries`; `label = copy ? `Also delete my copy (${count})` : ''`.
  A copy is public and set up like the challenge, so another challenge
  counting the same thing picks it by default (D-3); deleting it takes it out
  of those too, and the note under the checkbox says so:

```
others = copy ? unique (first-seen order) p.value.challenge over participations
                where p.value.tracker === tracker.uri && p.value.challenge && p.value.challenge !== challenge.uri
              : []
name   = others.length === 1 && nameOf is a function ? jsTrim(String(nameOf(others[0]) || '')) : ''
note   = others.length === 0 ? ''
       : others.length > 1  ? `It also counts for ${others.length} other challenges.`     // jsNumberString, no grouping
       :                      `It also counts for ${name || 'another challenge'}.`
also   = others.length
```

  `participations` are your own participant records (the store's);
  `nameOf(uri)` names another challenge where it can (`''` when it can't).
  The web keeps offering the delete and says where else the copy counts;
  this supersedes the leave-sheet proposal in 13 §19.1 item 8.

### 2.25 `challengeView.js`

- `clamp01(n)`: finite → clamp to 0...1; else 0.
- `round2(n) = jsRound((Number(n) || 0) * 100) / 100`.
- `fmtDate(iso, withYear = false)`: `''` without; `new Date(iso)` (date-only =
  UTC midnight) formatted `{ month: 'short', day: 'numeric' }` (+ year);
  invalid → `"Invalid Date"`.
- `windowText(v, withYear)`: `[fmtDate(start), fmtDate(end)].filter(Boolean).join(' – ')` (U+2013).
- `parseDay(iso)`: local noon of `iso.slice(0, 10)` or nil.
- **`challengeWindow(v, now)`** (ms arithmetic, keep it). `start =
  parseDay(v.startDate)`, `end = parseDay(v.endDate)` (local noon of the date
  part, so `'2026-11-01T00:00:00.000Z'` and `'2026-11-01'` give the same
  `start`); `now` is the real instant (not a noon):

```
startsInDays = start && now < start ? max(0, ceil((start - now) / 86400000)) : null
!start || !end || end < start → { null, null, null, startsInDays }
totalDays   = max(1, jsRound((end - start) / DAY) + 1)
daysElapsed = min(totalDays, max(1, floor((now - start) / DAY) + 1))
daysLeft    = max(0, jsRound((end - now) / DAY))
```

- `heroReading(status, fmt = formatNum)`: `cur = readingOf(status?.current)`,
  `tgt = readingOf(status?.target)` (`groups.readingOf`, 2.8: a number, or
  nil for `null`, `undefined`, `''` or non-finite; never 0 for nothing
  logged, 04 fact 16); `cur != nil && tgt != nil && tgt > 0` →
  `{ big: `${fmt(cur)} of ${fmt(tgt)}`, unit: status.unit || '', paired: true }`;
  `cur != nil` → `{ big: fmt(cur), unit, paired: false }`; else `{ big: nil,
  unit: '', paired: false }`. (`Number(null)` was 0, so a reach with nothing
  logged read `0 of 70`.)
- `readingText(status, fmt)`: nil big → `''`; else `big` + (unit ? ' ' + unit : '').
- **`paceLine(status, lifecycle, win, fmt = formatNum)`**: no status /
  indeterminate → nil; `cur = readingOf(status.current)`; ended → `cur != nil
  ? `Ended, final ${fmt(cur)}` : 'Ended'` (nothing logged: `Ended`, never
  `Ended, final 0`); upcoming → nil; met → `Goal met`; `tgt =
  readingOf(status.target)`; cumulative = (reach and not decrease) or
  project; not cumulative or `cur == nil` or `tgt == nil` or `tgt <= 0` → nil; no
  `win.totalDays` → nil; `projection = cur / max(1, daysElapsed) * totalDays`;
  `perDay = max(0, tgt - cur) / max(1, daysLeft)`; verb = `projection >= tgt ?
  'stay ahead' : 'hit it'`; `On pace for ${fmt(round2(projection))} · ${fmt(round2(perDay))}/day to ${verb}`.
- `valueFormatter(substrate, status)`: time, status without unit, type reach or
  limit → `formatDurationPadded`; else `formatNum`.
- `challengeCount(total, active, joined)` = `${total} challenge(s)` +
  ` · ${active} running` + ` · ${joined} joined` (each when truthy).
- `whenText(lifecycle, win)`: upcoming with `startsInDays != null` →
  `Starts in ${n} day(s)`; active with `daysLeft != null` → `Ends today` (0) /
  `${n} day(s) left`; else nil.

### 2.26 `spacesCreate.js`

- `groupMembersToAdd(owner, members = [])`: each of `members` once, in order,
  skipping falsy DIDs and the owner (`seen` starts with `owner`): you are
  never added, since the authority of a space reads and writes it by being
  its authority.
- **`runGroupSteps(plan, resume, ops)`** (async): the space, then its name
  (so a group that stopped part way reads as itself, not "A private group",
  while you finish it), then each person you picked:

```
uri = resume?.uri || null
pending = groupMembersToAdd(plan.owner, resume ? resume.pending || [] : plan.members)   // a resume drops the owner too
named = !!resume?.named
out(failed, error) = { uri, failed, pending: copy, named, error }
if !uri: try uri = (await ops.createSpace()) || null catch e → out('space', e); !uri → out('space', null)
if !named && jsTrim(plan.name): try await ops.writeName(uri); named = true catch e → out('name', e)
while pending non-empty: try await ops.putMember(uri, pending[0]) catch e → out('members', e); pending.removeFirst()
out(null, null)
```

  Swift: `ops` is a protocol `GroupStepOps: Sendable` with three `async throws`
  methods (or a struct of `@Sendable` closures); `error: (any Error)?`.
  (Was: people first, you included, then the name.)

### 2.27 `spacesView.js`

Every string here is verbatim (U+2019 in contractions, U+201C/D around a
quoted name). `APP_NAME` is `AppWords.name` (`[App name]` until D-14);
`SPACE_COPY` and `GROUP_HOST_DEFAULT` (`opensocial.fyi`) are 01's (§3.15).
`plural(n, one, many = one + 's')`. A group of either kind is a group, never
a "space", in every word a person reads; the not-encrypted sentence is never
worded here (each surface prints `SPACE_COPY.notEncrypted` after the lead).

**The gate.**

- `spaceGate(sp = {}, { online = true })` (exact): `sp` is spaceStore's state
  (`supported`, `status`, `reason`, `error`, `errorStatus`):

```
sp.supported → { state: 'ready' }
status idle | checking → { state: 'checking' }
reason 'env-off' or 'backend' (the old name) → { state: 'off', reason: 'env-off', title: 'Not switched on for this app yet',
    line: 'This app’s server hasn’t turned private spaces on, so everything you track stays on the public network for now.',
    after: 'Once it does, sign out and back in to use them.', canRecheck: false }
'not-granted' → { off, 'not-granted', 'Sign in again to use them',
    'This app’s server turned private spaces on after you signed in, so your sign-in doesn’t cover them yet.',
    after: 'Sign out and back in to use them.', canRecheck: false }
'scope'       → { off, 'scope', 'Sign in again to use them',
    'The server that hosts your account says your sign-in doesn’t cover private spaces.',
    after: 'Sign out and back in to use them.', canRecheck: false }
'refused'     → { off, 'refused', 'Not allowed by your account yet',
    'Your account’s sign-in server doesn’t allow this yet, so everything you track stays on the public network for now.',
    after: 'Once it does, sign out and back in to use them.', canRecheck: false }
'pds'         → { off, 'pds', 'Your account’s server doesn’t offer them yet',
    'A private space is kept by the server that hosts your account, and most don’t offer one yet. Everything still works on the public network, and this turns on by itself once yours does.',
    canRecheck: true }                                       // no `after`
else (no answer) → refused = errorStatus 401 | 403 || /scope/i.test(String(error || ''))
    { off, reason: null, title: 'Couldn’t check just now',
      line: online ? 'The check didn’t get an answer. Check again in a moment.' : 'You’re offline. Checking needs a connection.',
      after: 'If it keeps happening, sign out and back in.' only when online && refused, canRecheck: true }
```

  The refused gate's `after` is the same line as env-off's (a new sign-in
  asks for spaces again and clears it once they're granted). `canRecheck`:
  only the host's answer and no answer can change by checking again.
- `recheckWords(before = {}, sp = {}, { online, answered = true })` →
  `{ text, quiet }`: `g = spaceGate(sp, { online })`; checking → `{ '',
  false }`; not answered → `${g.off && g.reason == null ? 'Still no answer.' :
  'Couldn’t check just now.'} Try again in a moment.`; the same state and
  reason as `before` → `Checked. Nothing has changed.`; else quiet (for a
  screen reader only: the page itself changed) `Checked. Private spaces work
  here now.` (ready) / `Checked. ${g.title}.`.
- `spacesRowValue(sp)`: not supported → `''` while idle, checking or with no
  reason (no answer isn't a no), else `Not available`; supported → `n` =
  groups that are yours to use (`kind !== 'hosted' || added || joined`) →
  `plural(n, 'group')` or `Just you`.

**Your personal space and your groups.**

- `trackersInSpace(trackers, space, spaceOf)`: no space → `[]`; trackers with
  a uri whose `spaceOf(t) === space` (archived ones too).
- `personalWords({ exists, count })`: `Not made yet` / `plural(count,
  'tracker')` / `Nothing in it yet`.
- `groupRowWords({ mine = false, members = null, kind = 'own', handle = null,
  added = true, stuck = false })`: `count = Number(members) > 0 ? ` ·
  ${plural(n, 'member')}` : ''`; hosted → `stuck` → `Didn’t finish adding`;
  `!added` → `Not added yet`; else `${handle}${count}` or `A group${count}`;
  own → `${mine ? 'Yours' : 'You’re a member'}${count}`.
- `groupPrivacyLead(row = null)`: none → `''`; hosted → `row.open ?
  SPACE_COPY.hostedOpen : SPACE_COPY.hostedLead`; else
  `SPACE_COPY.ownGroupLead` (the lead of the one privacy note, then
  `notEncrypted`).
- `groupRefusedWords(code)`: `not-member` → `This group isn’t open to you.`;
  `closed-to-members` → `${APP_NAME} isn’t open to this group’s members right
  now.`; `deleted` → `This group was deleted.`; `deactivated` → `This group is
  switched off.`; `unknown-host` → `This group is on a server ${APP_NAME}
  doesn’t know.`; else `''` (a code the gate words instead).
- `closedGroupWords(code)`: not in `CLOSED_SPACE_CODES` → `''`; `app-refused`
  → `This group doesn’t let ${APP_NAME} open it.`; `version` → `This group is
  on a server ${APP_NAME} can’t read yet.`; else `groupRefusedWords(code) ||
  'This group can’t be opened here.'`. The one line where a read of a group
  closed to you would be (a challenge's standings, its notes): a definite no,
  so nothing beside it says to try again.
- `hostedStateWords(row = null)`: not hosted → null; `stuck` → `{ line:
  `Adding ${APP_NAME} didn’t finish, or the group removed it. Its admins can
  sort it out on the group’s site.` }`; `added` → null; `canAdd` → `{ action:
  `Add ${APP_NAME} to this group`, line: `With ${APP_NAME} in it, its members
  can start challenges here and log to them.` }`; else `{ line: `An admin of
  the group can add ${APP_NAME}.` }`.
- `hostLabel(host = GROUP_HOST_DEFAULT)`: trimmed, `^https?://` and anything
  from the first `/ ? #` removed, else `GROUP_HOST_DEFAULT`.
- `hostedLookUpWords(host)`: the default host → `SPACE_COPY.hostedLookUp`;
  else `This asks ${name} which groups you’re in.`
- `hostedLookUpTitle(host, { setting = false })`: `Look up my groups on
  ${h}` (the setting) / `Your groups on ${h}` (the row).
- `hostedReadWords(host)` → `{ loading: `Looking up your groups on ${h}`,
  failed: `Couldn’t look up your groups on ${h}.`, offline: `Looking up your
  groups on ${h} needs a connection.`, truncated: `You’re in more groups on
  ${h} than this shows.` }`.
- **`groupsListState({ count = 0, listing = 'idle', hostWaits = false })`**:
  what a list of your groups (Groups and challenges' Private groups, Private
  spaces' Groups) shows in place of rows, from spaceStore's `ownListing`:
  `count > 0` → `'list'`; `listing === 'error'` → `'failed'` (Couldn't load
  your groups, with Try again); `listing !== 'ready'` → `'waiting'` (a
  loading row); `hostWaits` → `'host'` (yours are known, the group host's part
  is still being read and says so itself); else `'none'` (said only once the
  listing came back whole: none known is not none, rule 9).
- **`groupsListShort({ count = 0, listing = 'idle' })`**: the line under a
  list of your groups that has rows (`groupsListState` `'list'`) while the
  listing of your own groups didn't come back this session (`ownListing`
  `'error'`): the rows are a group host's, or what this device listed last,
  so one of yours may be missing (rule 9). `!(count > 0) || listing !==
  'error'` → nil; else `{ online: 'Couldn’t load all your groups, so some may
  be missing.', offline: 'Your groups need a connection.' }` (ReadFailed's two
  lines; Try again beside the online one).
- **`challengesGroupsShort(listing)`**: `listing === 'error'` → `'A challenge
  in one of your groups may be missing.'` (Your challenges' line while that
  listing is out: a challenge in a group the store doesn't know of isn't
  read, and an empty list isn't none); else `''`.
- `groupClosedLine(code)`: `not-member` | `closed-to-members` → `Not open to
  you`; `deleted` → `Deleted`; `deactivated` → `Switched off`;
  `unknown-host` | `app-refused` | `version` → `HOST_REFUSED` (`Can’t be
  opened here`); else `''`. Every code in 01's `CLOSED_SPACE_CODES` has its
  words, so a row `sortGroupRows` puts with the closed ones says why.
- `rowClosedCode(row = {})`: `row.refused` when it is in `CLOSED_SPACE_CODES`;
  hosted: `deactivated` → `'deactivated'`, `vouched === false` →
  `'not-member'`, `hostRefused` in `CLOSED_SPACE_CODES` → that code; else
  null.
- Private: `unknownHosted(row) = hosted && row.known === false` (a group
  host's group it hasn't answered for: its row comes from your own listing
  alone); `HOST_DOWN = 'Its host didn’t answer'`; `HOST_REFUSED = 'Can’t be
  opened here'` (one none of this app's hosts knows); `shownHandle(row)` =
  the trimmed handle unless it equals the trimmed name.
- `spacesGroupLine(row = {}, { hostDown = false })` (Private spaces): closed
  → its `groupClosedLine`; hosted and `hostRefused` → `HOST_REFUSED`;
  `unknownHosted` → `hostDown ? HOST_DOWN : ''`; `members =
  shownMemberCount(row.members, { partial: !!row.membersPartial })`; hosted,
  added, not stuck → `[shownHandle(row), count].filter(Boolean).join(' · ')`
  (`count = Number(members) > 0 ? plural(n, 'member') : ''`); else
  `groupRowWords({ mine, members, kind: row.kind || 'own', handle, added: kind
  !== 'hosted' || !!added, stuck })`.
- `groupListLine(row = {}, { members = null, together = '', running = '',
  idle = false, hostDown = false })` (Groups and challenges): closed, host
  refused, unknown hosted as above; `count` from `members`; `doing = together
  || running`; hosted: stuck or not added → `groupRowWords({ kind: 'hosted',
  added, stuck })`, else `[shownHandle(row), count, doing]` joined; own →
  `[count, doing]` joined, or `Nothing running yet` when `idle` (no
  challenge, and none being read), else `''`.
- `groupKicker(row = {}, members = null)`: `[hosted ? shownHandle(row) :
  'Private group', count].filter(Boolean).join(' · ')` (a group host's group
  its host hasn't named yet has no kicker: its title already says `A group`
  or is its handle).
- `groupWaitTitle(kind)`: hosted → `A group`; else `A private group`.
- `openGroupWords(kind, { handle = null, did = null })`: `address = kind ===
  'own' ? { title: 'A private group', subtitle: h ? `Made by @${h}` : did ?
  `Made by ${did}` : '' } : { title: 'A group', subtitle: h || did || '' }`;
  `{ title: 'Open this group?', address, line: SPACE_COPY.openUnknown, open:
  'Open it' }`. The page for a group link that isn't one of yours, before
  anything is read (also 13's `SpaceLinkConfirmView` on a record link).
- `groupRefusedPage(code, gate = null, { hostedOff = false })` → `{ title,
  line, recheck? }`:

```
not-member        → 'This group isn’t open to you' / 'It may have been deleted, or you’re not in it.'
closed-to-members → `${APP_NAME} isn’t open to this group’s members right now` / 'Its admins can change that on the group’s site.'
deleted           → 'This group was deleted' / ''
deactivated       → 'This group is switched off' / ''
unknown-host      → 'This group can’t be opened here' / `It’s on a server ${APP_NAME} doesn’t know.`
app-refused       → 'This group can’t be opened here' / `It doesn’t let ${APP_NAME} open it.`
version           → 'This group can’t be opened here' / `It’s on a server ${APP_NAME} can’t read yet.`
scope             → g = spaceGate({ status: 'unsupported', reason: 'scope' }); 'Sign in again to open it' / `${g.line} ${g.after}`
unsupported       → gate ready: hostedOff ? 'This group can’t be opened here' / 'Groups on other servers aren’t available on this account.'
                                          : 'This group can’t be opened here' / `It’s on a server ${APP_NAME} can’t read yet.`
                    gate off with no reason: { 'Couldn’t check whether groups work here', gate.line, recheck: true }
                    else g = gate off ? gate : spaceGate({ status: 'unsupported', reason: 'pds' })
                         'Groups aren’t available here' / (g.after ? `${g.line} ${g.after}` : g.line)
default           → 'This group can’t be opened here' / ''
```

- `memberRoleWords(m = {}, { authority = null })`: `owner` or `did ===
  authority` → `Owner`; `roles` includes `admin` → `Admin`; else `''`.
- `ADDED_NOT_JOINED = 'Added, hasn’t joined yet'` (the heading over added
  people, the owner's view only).
- `pickedGroupLead(row = null, { leaves = false, setupName = '' })`: `lead =
  groupPrivacyLead(row || { kind: 'own' })` (a new group is one this app
  makes); `leaves` → `${lead} Its members see how ${trim(setupName) || 'your
  tracker'} is set up.`
- `spaceChoiceLead(option = null)`: none, `personal` or no kind → `''`; else
  `groupPrivacyLead({ kind, open: !!open })` (New tracker's Which space).
- `groupsNoteLead(groups = [], { standings = false })`: any hosted → `Only
  members can open a group, unless its admins open it to anyone.`; else
  `standings ? 'Only members can open a group and see its standings.' : 'Only
  members can open a group.'` (Groups and challenges; Friends' groups with
  `standings`).
- **`trackerVisibility(vis, group = null)`**: a tracker's "Who can see it"
  reading (05 `trackerPage.visibilityOf`'s `{ kind, word }`): not a space or
  no `group` → `vis`; `group.kind === 'hosted' && group.open` → `{ kind:
  'public', word: 'Open to anyone' }` (the public icon); else `{ kind:
  'space', word: 'A private group' }`. Your own private space keeps `A
  private space` (pass `group` null). The note under it keeps the group's
  lead (`hostedOpen`).
- **`spaceRowWord(tracker, group = null)`**: a list row's few words beside a
  space tracker's reading (Trackers, Home's today, the log sheet's picker,
  the chart picker): `space = tracker.space || spaceOfUri(tracker.uri)`; none
  → `''`; `kind = groupKindOf(space)`; none → `your private space`; else
  `trackerVisibility({ kind: 'space', word: '' }, group || { kind }).kind ===
  'public' ? 'open to anyone' : 'private group'` (a group whose row isn't
  known reads as private).
- **`joinPrivacy(challenge, group = null)`** → `{ kind: 'public' | 'space',
  text }` (the join sheet's one note; the screen adds `notEncrypted` to a
  space's): not in a space → `{ public, joinSentence(challenge) }`; a group
  host's group: `group?.open` → `{ space, joinSentence(challenge, { open:
  true }) }`, else `{ space, `${SPACE_COPY.hostedLead} ${joinSentence(challenge,
  { hosted: true })}` }` (joining by copy makes a tracker there, which the host
  keeps a copy of); a group this app made → `{ space, joinSentence(challenge)
  }`.
- `hostedStandingsLead(row = null)` = `groupPrivacyLead({ kind: 'hosted',
  open: !!row?.open })`.
- `wildcardWords()` = `This sign-in lets ${APP_NAME} open every private space
  you can, and change or delete the ones you own, whichever app made them.`
- `addAppRefusedWords(code)`: `forbidden` → `An admin of the group can add
  ${APP_NAME}.`; `deactivated` → `This group is switched off.`;
  `unknown-host`, `not-member` → `groupRefusedWords(code)`; `stuck` →
  `hostedStateWords({ kind: 'hosted', stuck: true }).line`; `offline` →
  `Adding it needs a connection.`; `error`, null, undefined, `''` →
  `Couldn’t add it to the group. Try again.`; any other code (a definite no)
  → `Couldn’t add it to the group.`
- `groupDoneWords(kind, { name = '', count = 0, who = '' })`: `n = trim(name)
  || 'the group'`; `app` → `${APP_NAME} is in ${n} now.`; `joined` → `You’re
  in ${n} now.`; `added` → `count === 1 && who ? `Added ${who} to ${n}.` :
  `Added ${plural(count, 'person', 'people')} to ${n}.``; `cleared` → `What
  you wrote in ${n} is deleted.`; else `''`.
- `inviteeWords(name)`: `You were added to ${n}.` / `You were added to this
  group.`
- `deleteMyDataWords({ trackers = 0, entries = 0, other = 0 })`: all 0 → `{
  description: 'Nothing you wrote in it is left.', button: 'Delete what I
  wrote' }`; else `parts = [plural(t, 'tracker'), plural(e, 'entry',
  'entries'), plural(o, 'other record')]` (each when non-zero), joined `a, b
  and c`; `{ description: `Your ${list} in it go for good. What others have
  already read can’t be recalled.`, button: 'Delete what I wrote' }`.

**A new group.**

- `GROUP_NAME_MAX = 100`, `GROUP_ABOUT_MAX = 300`.
- `groupDraftHasContent(d)`: trimmed name or description, or any member.
- `newGroupProblem(d, { online, supported })`: unsupported → `{ null,
  'Groups need private spaces, which aren’t available on this account.' }`;
  blank name → `{ 'name', 'Give the group a name.' }`; offline → `{ null,
  'You’re offline. Making a group needs a connection.' }`; else nil.
- `cleanGroupDraft(d, myDid)`: `name = jsTrim(clampText(jsTrim(name), 100,
  200))`; `description` likewise `(300, 600)`, omitted when empty; members =
  DIDs (string or `{ did }`) starting `did:`, excluding `myDid`, deduped, in
  order.
- `newGroupWhy(d, { online, supported, tried, outcome })`: unsupported → its
  problem's message; offline → `You’re offline. Making a group needs a
  connection.`; outcome `none` → `Nothing was made. Try again.`; tried and a
  problem whose field is not `name` → its message; else `''`.
- `afterFailedCreate(before, after, { listed = true })`: not listed →
  `unsure`; `fresh` = groups with a uri, `mine`, not in `before`; one → `{
  made, uri }`; more → `unsure`; none → `none`. `halfMadeGroup` = the made uri
  or nil.
- `halfMadeWords({ failed, pending = [], owner = null, picked = 0 })`: the
  name is written before the people are added, so a stop at the name means
  nobody you picked is in it yet either. `left` = pending minus owner;
  `nobody = picked === 1 ? 'the person you picked isn’t' : `the ${picked}
  people you picked aren’t``; failed `name` → picked > 0 ? `It’s made, but its
  name didn’t save, so it shows as “A private group” for now, and ${nobody} in
  it yet.` : `It’s made, but its name didn’t save, so it shows as “A private
  group” for now.`; `left === 0` → `Setting it up stopped part way.`; `who =
  left >= picked ? nobody : `${left} of the ${picked} people you picked ${left
  === 1 ? 'isn’t' : 'aren’t'}``; `Adding people stopped part way, so ${who} in
  it yet.`
- `deleteGroupWords({ trackers })`: none → `{ 'Everyone loses access to the
  group, its challenges and what they keep in it. What their apps have
  already synced can’t be recalled.', 'Delete' }`; else names (`jsTrim ||
  'Untitled'`), `named` = more than 3 → first three + ` and ${n - 3} more`;
  2...3 → `a, b and c`; one → it; entries Σ `Number(entries) || 0`;
  `withEntries = entries ? `, with ${n === 1 ? 'its' : 'their'}
  ${plural(entries, 'entry', 'entries')}` : ''`; one → `Your tracker in it,
  ${named}, goes too${withEntries}.`; several → `Your ${n} trackers in it
  (${named}) go too${withEntries}.`; then ` Everyone else loses access to the
  group, its challenges and what they keep in it. What their apps have
  already synced can’t be recalled.`; button `Delete it and ${plural(n,
  'tracker')}`.

**A group challenge's standings.**

- `fieldPlaces(field, { space = null, challengeUri = null, skip = null })` →
  `[{ did, trackerUri, tracker, entries }]`: no field, space or challenge URI
  → `[]`; per member the latest (by `value.createdAt` string) participant
  record for this challenge (`value.challenge === challengeUri`, skipping
  `skip`, yours, which the store's copy stands for); its `value.tracker`
  counts only when it parses as a space record URI in this `space` whose
  author DID is the participant (a member can't count another's tracker, or
  log onto it; the public board's SQL has `e.did = p.did`), and then its
  entries are `field.entriesByTracker[trackerUri] || []`; otherwise
  `trackerUri: null, tracker: null, entries: []`.
- **`groupBoardRows(ranked, v, { hrefFor })`**: `order = rankOrder(v)`;
  `days = streak`; `vals = rows.map(r => readingOf(r.current))` non-null (a
  member with nothing logged yet is no figure and no part of the leader's
  scale); `top = vals ? (asc ? min : max) : 0`; `fmt = fmtFor(v, days ?
  'streak' : 'reach')`; per row: `cur = readingOf(r.current)`, `known = cur
  != null`; `fraction = !known ? 0 : asc ? (cur > 0 ? top / cur : 1) : top >
  0 ? cur / top : 0`, clamped 0...1; `{ id: r.id || r.did, rank, name: you ?
  'You' : name || 'A member', value: known ? fmt(cur) : '', fraction, you,
  href: you || !did || !hrefFor ? nil : hrefFor(did, r) }`. (On `origin/main`
  a `null` current was `Number(null) = 0` in `vals`, which emptied every bar
  of an `asc` board; it no longer is: `[a 1, b 4 you, c null]` on `{number s1,
  limit 5}` → fractions `[1, 0.25, 0]`.)
- `groupPlace(ranked, { partial = false })`: `partial`, you off the board,
  fewer than 2 rows, or your current `null` → nil; else `{ strong:
  ordinal(you.rank), rest: `of ${rows.length}` }` (a place among the members
  heard from isn't your place).
- `boardLine(ranked, v, { partial = false })`: `together = partial ? '' :
  togetherWords(ranked, v)`; `what = boardNote(v, { days: streak })`;
  `together ? `${together}. ${what}` : what` (a partial board gives no
  total).
- **The partial lines** (a read across a group's members that came back in
  part). `PARTIAL_OPENING = 'Not every member could be read'`, true of every
  way one does (a member's server didn't answer, the read ran out of room
  for someone, or the group lists more writers than one read takes), so it
  never says a server failed when none did:

```
partialBoardWords()      = `${PARTIAL_OPENING}, so someone may be missing. Places show once they can be.`
partialMembersWords()    = `${PARTIAL_OPENING}, so someone may be missing.`
partialChallengesWords() = `${PARTIAL_OPENING}, so a challenge may be missing.`
partialGroupPageWords({ list = false, boards = false }) = list && boards
    ? `${PARTIAL_OPENING}, so a challenge or someone’s figures may be missing. Places show once they can be.` : null
```

  `partialBoardWords` is the one line under a board read in part (a group's
  page and a challenge's), with Try again; `partialMembersWords` under a
  members list read in part (`membersPartialBySpace`); `partialChallengesWords`
  under a challenges list read in part (never "Nothing running yet" then);
  `partialGroupPageWords` replaces both of the last two on a group page whose
  challenges list and one or more boards are both partial (its Try again
  reads all of them again). These four are wave 6b item E6's wording (open
  question 13; owner sign-off).
- `shownMemberCount(count, { partial = false })` = `partial ? null : count`
  (a count of who was found isn't the group's).
- **`heardFromRows(ranked, v, { days = false, hrefFor = null })`** → `[{ id,
  did, name, value, you, href }]`: a board some members' servers didn't
  answer for, as plain rows with no rank and no bar (either would claim a
  place over everyone). `fmt = fmtFor(v, days || streak ? 'streak' :
  'reach')`; per row `cur = Number(r.current)`, `known = r.current != null &&
  finite` (a `''` current reads as 0 here, unlike `readingOf`); `{ id: r.id ||
  r.did || String(i), did: r.did || null, name: you ? 'You' : r.name || 'A
  member', value: known ? fmt(cur) : '', you, href }`; yours first, then the
  others: named before unnamed, each by `name.localeCompare` then `id`, so
  their order isn't read as a ranking.

**A record you hold in a space this session can't write** (the store's
`held`, 02; the codes are 01 §1.4's `HeldCode`). The tracker store's
closed-group toasts (02's `closedWords`, `trackerStore.js:2590`) read this
file's `groupRefusedWords`, and the spaces store's Add toasts read
`addAppRefusedWords` (`spaceStore.js:904-952`), so the page and the toast
say one thing.

- `heldKind(code)`: none → nil; in `CLOSED_SPACE_CODES` → `'closed'` (its
  group is closed to you: nothing can be logged or changed); any other code
  (`env-off`, `not-granted`, `refused`, `pds`, `scope`, `unsupported`,
  `unreachable`) → `'stale'` (it shows as this device last had it, and what
  you change waits to sync).
- **`closedTrackerWords(code)`**: `tail = 'so you can’t log to it or edit it.'`;
  `not-member` → `The group it’s in isn’t open to you any more, ${tail}`;
  `closed-to-members` → `${APP_NAME} isn’t open to its group’s members right
  now, ${tail}`; `deleted` → `The group it was in was deleted, ${tail}`;
  `deactivated` → `The group it’s in is switched off, ${tail}`; else `The
  group it’s in can’t be opened here, ${tail}`. The one line on a tracker's
  page, its foot and the log sheet; Delete still works, as does Stop on a
  clock already running.
- **`CLOSED_STOP_WORDS = 'Stop still works, and keeps the session on this
  device.'`** (beside a live Stop on a clock that was running when its group
  closed).
- `heldRowWords(code)`: stale → `May be out of date`; not closed → `''`;
  `not-member` | `closed-to-members` → `Its group isn’t open to you`;
  `deleted` → `Its group was deleted`; `deactivated` → `Its group is switched
  off`; else `Its group can’t be opened here`.
- `closedHere(tracker)` (private): `heldKind(tracker.held) === 'closed' &&
  !!groupKindOf(tracker.space || spaceOfUri(tracker.uri))`: only a group is
  ever closed (spaceStore reads groups alone), so a closed code on anything
  else is read as nothing and a screen never locks what the store would
  still write.
- **`closedLockOf(tracker)`**: `closedHere` → `{ code: tracker.held, line:
  closedTrackerWords(tracker.held) }`; else nil (not held, or held only until
  it can sync).
- **`OPEN_GROUP_COPY = newTrackerGroupWords({ open: true }, { copy: true })`**,
  so `'Its group is open to anyone, so a copy can’t go in it.'` (More's
  line beside Duplicate; derived since the final sweep's S7, so the copy,
  the join line and the store's toast read as one family).
- **`copyLockOf(tracker, group = null, { writable = true, gate = null,
  covered = true } = {})`** → `{ code, line }` or nil: why More's Duplicate
  makes no copy of a tracker of yours. A copy stays where its tracker is (the
  leak rule, 02's `copyTracker`), so: `closedLockOf(tracker)` wins when it
  answers; else not in an Open Social group (`groupKindOf(space) !==
  'hosted'`) → nil; else `row = group` when `group.kind === 'hosted'` and
  `group.uri`, when given, is the tracker's space; `row.open` → `{ code:
  'open', line: OPEN_GROUP_COPY }`: a group opened to anyone is never
  offered as a place for new data (02's `writableGroups` keeps private ones
  only, and New tracker's Which space never lists it). Else `writable !==
  false` → nil (without `writable` a group whose row isn't known yet holds
  nothing); else `{ code: Groups.newTrackerGroupCode(row, { gate, covered }),
  line: Groups.newTrackerGroupWords(row, { gate, covered, copy: true }) }`,
  the copy form of the store's refusal (`spacesView.js:1137-1146`). 12's
  `duplicateLockOf(tracker, spaces)` is the one caller: it passes `writable`
  (not a group host's group, or one `writableGroups` offers) and, for a group
  host's group, `SpaceStore.groupOfferWhy(space)`'s `gate` and `covered`.
- **`joinCopyLockOf(challenge, { group = null, writable = false, closed =
  null, gate = null, covered = true } = {})`** → `{ code, line }` or nil: why
  the join sheet offers no "A new tracker for this". `joinChallengeByClone`
  makes the copy in the challenge's group, so: no space → nil; `closed` (the
  spaces store's `isSpaceClosed` code) in `CLOSED_SPACE_CODES` and a group →
  `{ closed, closedGroupWords(closed) }`; not an Open Social group, or
  `writable` (the group is in `writableGroups`) → nil; else `row = group`
  when its `uri` is absent or the challenge's space, and `{ code:
  Groups.newTrackerGroupCode(row, { gate, covered }), line:
  Groups.newTrackerGroupWords(row, { gate, covered }) }`, the tracker store's
  own refusal words, word for word (02's `createTracker`;
  `spacesView.js:1164-1171`). The sheet passes `SpaceStore.groupOfferWhy`'s
  `gate` and `covered` beside `group`, `writable` and `closed`. A public
  challenge, a group this app made and your own space are never held here,
  short of closed.
- **`JOIN_NONE_IN_GROUP = 'None of your trackers in the group can count for
  it.'`**: the sheet's line after `joinCopyLockOf`'s when none of yours can
  count either (so nothing can be joined there).
- **`challengesGroupsWait({ status = 'idle', listing = 'idle' })`** → Bool:
  whether Your challenges waits before it may say "No challenges yet"
  (architecture rule 9: none read yet is not none). `status` `idle` or
  `checking` (a first launch with no spaces cache) → true; `listing`
  (`listingShown`'s) `loading` → true; `listing === 'idle' && status ===
  'ready'` → true (spaces work and the listing hasn't begun); else false (a
  listing that failed says so instead, `challengesGroupsShort`; one that
  came back, or a definite no, waits for nothing).
- `heldRowOf(tracker)`: a closed code outside a group → `''`; else
  `heldRowWords(tracker.held)`.
- `heldSpacesLine({ personal = 0, groups = 0 })`: `p`, `g` = non-negative
  truncated counts; none → `''`; `where = p && g ? 'in your private space and
  in groups' : p ? 'in your private space' : 'in groups'`; one → `Your tracker
  ${where} shows as this device last had it.`; else `Your ${n} trackers
  ${where} show as this device last had them.` (Private spaces' line under a
  definite no.)

**A record in a space this session can't show.**

- **`remoteSpaceWhy(reason, { group = null, own = false })`**: `group` is
  the group's kind when the record is in one (`groupKindOf`'s `'own'` or
  `'hosted'`, since the final sweep's S2; every caller passes the kind).
  `place = group === 'own' ? 'a private group' : group ? 'a group' : own ?
  'your private space' : 'a private space'`: an Open Social group is `a
  group` (its admins decide who reads it), as `Groups.spacePlace` words it,
  and the JS also reads a bare `true` as `a group`, which no caller passes:

```
unsupported:        `It’s kept in ${place}, and private spaces aren’t available on this account.`
personal:           'It’s kept in someone’s own private space, which only they can open.'
offline:            `It’s kept in ${place}. Opening it needs a connection.`
refused, not-member: `It’s kept in ${place}, and only its members can open it. This account isn’t one of them.`
closed-to-members:  `It’s kept in a group, and ${APP_NAME} isn’t open to its members right now.`
deleted:            'It was kept in a group that was deleted.'
deactivated:        'It’s kept in a group that is switched off right now.'
scope:              `It’s kept in ${place}. Sign out and back in to open it.`
app-refused:        `It’s kept in ${place} that doesn’t let ${APP_NAME} open it.`
version:            `It’s kept in ${place} on a server ${APP_NAME} can’t read yet.`
unknown-host:       `It’s kept in a group on a server ${APP_NAME} doesn’t know.`
signin:             `It’s kept in ${place}. Sign in again to open it.`
signedout:          `It’s kept in ${place}, which only its members can open once signed in.`
missing:            group ? 'It isn’t in the group any more. Its owner may have deleted it.' : 'It isn’t in the private space any more. Its owner may have deleted it.'
partial:            `It’s kept in ${place}, and not all of it could be read. Try again later.`   // the owner's server didn't answer, or the read was cut short: true of both
default (error):    `It’s kept in ${place}, and it couldn’t be read just now. Try again later.`
```

- **`unreadSpaceWords(what = 'record', { gate = null, covered = true, group =
  null, own = false })`** (`group` the kind, passed on to `remoteSpaceWhy`) → `{ title, line, recheck? }` or nil: a record in
  a space this session doesn't read at all. `gate` off: no reason (no answer)
  → `{ title: group ? 'Couldn’t check whether groups work here' : 'Couldn’t
  check whether private spaces work here', line: gate.line, recheck: true }`;
  a sign-in that doesn't cover them yet (`not-granted`, `scope`) → `{ title:
  `This ${what} can’t be opened here`, line: remoteSpaceWhy('scope', {
  group, own }) }`; any other reason → `{ same title, remoteSpaceWhy
  ('unsupported', { group, own }) }`. `covered === false` (the sign-in doesn't
  cover the space's type) → `{ same title, remoteSpaceWhy('scope', …) }`.
  Else nil. Never says gone, or asks to open a group you can't read.
- **`ownSpaceRecordState(uri, sp = {}, { online = true, covered = true, listed
  = true, what = 'tracker' })`**: one of your own trackers at its link, not in
  the store after a whole load, when the link names a space: no space →
  nil; `spaceGate(sp, { online })` checking → `'wait'`; `unread =
  unreadSpaceWords(what, { gate, covered, group: groupKindOf(space), own:
  true })` (the kind); `unread || listed !== false` → `unread` (nil: it was read, gone is
  gone); `ownListing` `loading`, `idle` or absent → `'wait'`; `whole = group ?
  ownListing === 'ready' : !sp.error`; whole → nil; offline → `{ why:
  'offline', title: `This ${what} needs a connection`, line:
  remoteSpaceWhy('offline', { group, own: true }) }`; else `{ why: 'failed',
  title: `This ${what} didn’t load`, line: remoteSpaceWhy('error', { group,
  own: true }), retry: true }` (Try again lists them again). 12's
  `OwnSpaceRecordView` draws it.
- **`activityFailWords({ offline = false, cut = false, refused = null, gate =
  null, group = null })`** (`group` the kind; Activity passes
  `groupKindOf(spaceOfUri(uri))` for a URI in a space, else nil) → `{ why, title, line }` for a check-in whose read
  came back without it but not as an answer that it is gone:

```
offline → { 'offline', 'This check-in needs a connection', 'It opens once you’re back online.' }
refused === 'unsupported' || gate off:
    w = unreadSpaceWords('check-in', { gate: gate off ? gate : null, group })
    w?.recheck → { 'failed', w.title, w.line }                   // the spaces check had no answer: Try again checks again
    → { 'unread', w?.title || 'This check-in can’t be opened here', w?.line || remoteSpaceWhy('unsupported', { group }) }   // no Try again
refused (another code the read named) → { 'failed', 'This check-in can’t be opened here', remoteSpaceWhy(refused, { group }) }
cut → { 'failed', 'This check-in can’t be opened here', `Its owner has more in this group than ${APP_NAME} can read at once.` }   // reading again brings the same; Try again stays
else → { 'failed', 'This check-in didn’t load', 'Its owner’s server didn’t answer. Try again in a moment.' }
```

- `spaceReadReason(e)`: nil → `error`; `code === 'SpaceRefused'` (the
  backend answered `{ refused }`) → `e.refused || 'refused'`; code
  `FRONTEND_SESSION_INVALID` / `OAUTH_SESSION_MISSING` or message `Not
  authenticated` → `signin` (a lapsed session, not "you aren't a member");
  status 403 or 401, or `/not a member|forbidden/i` in the message →
  `refused`; else `error`.

---
## 3. Swift mapping

### 3.1 Files

All under `ios/Packages/TrackerKit/Sources/TrackerKit/`. Foundation only.
Tests under `ios/Packages/TrackerKit/Tests/TrackerKitTests/Social/`.

| Path | Ports | Main types |
|---|---|---|
| `Util/Core/JSText.swift` | 2.0.1 (shared with 02, 03, 04) | `JSText` (`isWhitespace`, `trim`, `trimEnd`, `collapseWS`, `utf16Count`, `utf16Prefix`, `utf16LastIndex`, `scalars`, `scalarPrefix`, `removeAllWhitespace`) |
| `Util/Core/JSLocaleNumber.swift` | 2.0.2 | `JSLocaleNumber.fixed(_:digits:locale:)` (the plain `toLocaleString()` is 04's `JSFormat.formatNum`, 00 §5) |
| `Util/Core/FormURLEncoding.swift` | 2.0.5 | `FormURLEncoding.encode(_:)`, `.query(_ pairs: [(String, String?)])`, `URIComponent.encode(_:)` (encodeURIComponent), `URIComponent.decode(_:) -> String?` |
| `Util/Social/Feed/FeedItem.swift` | `feed.js`, `feedItem.js` | `FeedItem`, `FeedItemKind`, `FeedDay`, `FeedItem.buildFeed`, `FeedItem.forEntry`, `FeedItem.fromRecords`, `FeedItem.mine`, `FeedItem.running`, `FeedItem.entries(from:)`, `FeedItem.tracker(fromRow:)`, `FeedWords` |
| `Util/Social/Feed/FriendsFeed.swift` | `friendsFeed.js` | `FriendsFeed`, `FeedOccurrence`, `FeedCard`, `CardLikes`, `CardFigures`, `ThreadReading`, `EntryName`, `CardWords`, `CardChip`, `CardNote`, `CardGate`, `ItemCounts` |
| `Util/Social/Feed/FriendsOccurrences.swift` | `friendsOccurrences.js` | `FriendsOccurrences` |
| `Util/Social/Friends/FriendsProfile.swift` | `friendsProfile.js` | `FriendsProfile`, `ProfileTab`, `CountWords`, `TrackerTile`, `TileQuote`, `DiscoverKind`, `DiscoveryRowLite` (protocol view of 03's `DiscoveryRow`) |
| `Util/Social/Friends/FriendsGroups.swift` | `friendsGroups.js` | `FriendsGroups`, `ChallengeEntry`, `ChallengeFigure`, `Rank`, `GroupTileWords` |
| `Util/Social/Friends/FriendsBluesky.swift` | `friendsBluesky.js` | `FriendsBluesky`, `BlueskySuggestion` |
| `Util/Social/Challenges/Challenge.swift` | `challenge.js` | `Challenge` (namespace), `ChallengeLifecycle`, `ChallengeMetric`, `ParticipantRow` |
| `Util/Social/Challenges/ChallengeEdit.swift` | `challengeEdit.js` | `ChallengeEdit`, `EditLock`, `TargetField`, `EditModel`, `EditFieldState`, `ChallengeEditDraft`, `ChallengeEditFields`, `FieldChange`, `EditProblem`, `LeaveModel` |
| `Util/Social/Challenges/ChallengeReadings.swift` | `challengeView.js` | `ChallengeReadings` (13-screens calls it `ChallengeView`; renamed, section 6), `ChallengeWindow`, `HeroReading` |
| `Util/Social/Groups/Groups.swift` | `groups.js` (words, window, rule, colour, ranks, standing, the two kinds of group) | `Groups`, `WindowDays`, `Phase`, `RankOrder`, `RankedRow`, `Standing`, `BoardMeasure`, `GroupChoice`, `RowLine`, `Groups.InviteMode`, `Groups.CreateNeed` |
| `Util/Social/Groups/GroupsJoin.swift` | `groups.js` (joining) | `JoinModel`, `JoinOption`, `JoinCheckin`, `ActionMain` |
| `Util/Social/Groups/GroupsDraft.swift` | `groups.js` (starting one) | `ScratchKind`, `ChallengeDraft`, `DraftMetric`, `WinOption`, `DraftProblem`, `DraftStep`, `TakePart`, `ChallengeFields` |
| `Util/Social/Groups/GroupsNotes.swift` | `groupsNotes.js` | `GroupsNotes`, `ChallengeNote`, `NoteInput` |
| `Util/Social/Spaces/SpacesView.swift` | `spacesView.js` | `SpacesView`, `SpaceGateInput`, `GroupRowView`, `SpaceGate`, `SpaceGateState`, `RecheckWords`, `TitledLine`, `HostedState`, `HostedReadWords`, `OpenGroupWords`, `GroupsListState`, `JoinPrivacy`, `ConfirmWords` (was `DeleteGroupWords`), `GroupDraft`, `CleanGroupDraft`, `NewGroupProblem`, `FailedCreate`, `FieldPlace`, `GroupBoardRow`, `HeardFromRow`, `HeldKind`, `ClosedLock`, `OwnSpaceRecordState`, `ActivityFail`, `ActivityFailWhy`, `RemoteSpaceReason` |
| `Util/Social/Spaces/SpacesCreate.swift` | `spacesCreate.js` | `GroupPlan`, `GroupStepOps`, `GroupStepsResult`, `GroupStepFailure`, `SpacesCreate.runGroupSteps` |
| `Util/Social/Engagement.swift` | `engagement.js` | `extension Engagement` (the 01-model enum; `followsUnknown`, `followWaits` keyed by 05's `OwnRecordsState`), `Relationship` (03-services), `LikeCount` |
| `Util/Social/Moderation.swift` | `moderation.js` | `Moderation`, `ReportType`, `ReportTarget`, `ReportSubject`, `ReportFailure`, `PersonRef` |
| `Util/Social/Notifications.swift` | `notifications.js` | `Notifications`, `NotificationRow`, `NotificationType`, `NotificationTarget`, `NotificationDay` |
| `Util/Social/EffectiveProfile.swift` | `profile.js` | `EffectiveProfile`, `ProfileSessionLite` (13-screens calls it `Profile.effective`; renamed, section 6) |
| `Util/Social/Referrals.swift` | `referrals.js` | `Referrals`, `ReferralStep`, `ReferralCount`, `InvitesModel`, `InviteAnswer`, `AppViewState` |
| `Util/Social/Share/RichText.swift` | `richtext.js` | `RichText`, `RichSegment`, `Facet`, `FacetFeature`, `RichTextResult`, `ExternalEmbed`, `PostBudget` |
| `Util/Social/Share/ShareText.swift` | `shareText.js` | `ShareText`, `SharePayload`, `ShareKind`, `ShareSession`, `ShareFigure`, `ShareEvent`, `SummaryAnswer` |
| `Util/Social/Share/ShareCompose.swift` | `shareCompose.js` | `ShareCompose`, `ComposeMention`, `MentionStatus`, `DraftBudget`, `ComposeBlocker` |
| `Util/Social/Share/ShareBoard.swift` | `shareBoard.js` (12-screens lists `Boards/ShareBoard.swift`; one file, section 6) | `ShareBoard` |
| `Util/Social/Share/ShareLog.swift` | `shareLog.js` | `ShareLog` |
| `Util/Social/Share/ShareTriggers.swift` | `shareTriggers.js` | `ShareTriggers`, `TriggerOption` |
| `Util/Social/Share/OG.swift` | `og.js`, `appLink.js` | `AppLinks` (origin; instance methods `ogImageURL(_:)`, `shareURL(_:ref:)`, `buildAppLink(ref:path:params:)`, as 3.10), `OGKind` |
| `Util/Routing/Permalinks.swift` | `permalinks.js` | `Permalinks`, `SplitURI`, `SpaceAddress`, `RecordRoute`, `ComposerKind` |

Conventions (as 04): value types, `Sendable`, no global mutable state, `now`
/ `cal: JSCalendar` / `locale: Locale` as parameters. 00 C-31 is binding:
no defaults for them in TrackerKit. The sketches in this section still show
JS-like defaults (`now: Date = Date()`, `cal: JSCalendar = .current`,
`locale: Locale = .current`) where they were written before C-31; drop them
as 00 §5's rename row says. The `now`, `cal` and `locale` parameters added
on 2026-10-31 are written without defaults (other new options, such as
`cardLikes`' `known` and `unliked`, keep the JS defaults). `nil` for JS
`null`/`undefined`, `String` raw values equal
to the JS strings, copy strings as `static let` with the exact characters.

### 3.2 Core text, numbers, URL encoding

```swift
// Util/Core/JSText.swift
public enum JSText {
    /// ECMAScript WhiteSpace + LineTerminator (2.0.1). Not U+0085.
    public static func isWhitespace(_ s: Unicode.Scalar) -> Bool
    public static func trim(_ s: String) -> String          // String#trim
    public static func trimEnd(_ s: String) -> String       // String#trimEnd
    public static func collapseWS(_ s: String) -> String    // replace(/\s+/g, ' ')
    public static func removeAllWhitespace(_ s: String) -> String   // replace(/\s+/g, '')
    public static func utf16Count(_ s: String) -> Int
    /// s.slice(0, n) in UTF-16 units; a cut inside a surrogate pair drops the high surrogate.
    public static func utf16Prefix(_ s: String, _ n: Int) -> String
    /// s.lastIndexOf(needle) as a UTF-16 offset, -1 when absent.
    public static func utf16LastIndex(of needle: Character, in s: String) -> Int
    public static func scalars(_ s: String) -> [Unicode.Scalar]
    public static func scalarPrefix(_ s: String, _ n: Int) -> String
    /// JS String(x) of a JSON value (number → jsNumberString).
    public static func string(_ v: JSONValue?) -> String
}
// 2.0.1 and 02-store / 03-services call these by their JS-style names
// (`jsTrim`, `jsTrimEnd`, `collapseWS`); the namespaced spelling here and the
// free-function spelling there are one API under two names until the specs are
// reconciled (verification log).

// Util/Core/JSLocaleNumber.swift
public enum JSLocaleNumber {
    /// toLocaleString(locale, { minimumFractionDigits: d, maximumFractionDigits: d }) (2.0.2):
    /// shortest decimal, half away from zero in decimal, zero padded, grouped, keeps "-" on a negative that rounds to 0.
    public static func fixed(_ n: Double, digits: Int, locale: Locale) -> String
    // toLocaleString() with no options is 04's JSFormat.formatNum (00 §5 maps the old `plain` to it):
    // referrals.countWords calls JSFormat.formatNum in the device locale.
}

// Util/Core/FormURLEncoding.swift
public enum FormURLEncoding {
    /// application/x-www-form-urlencoded byte serializer (URLSearchParams).
    public static func encode(_ s: String) -> String
    /// Pairs in order; a nil or "" value drops the pair (og.js#qs, appLink.js).
    public static func query(_ pairs: [(String, String?)]) -> String
}
public enum URIComponent {
    public static func encode(_ s: String) -> String        // encodeURIComponent: keeps A-Za-z0-9 -_.!~*'()
    public static func decode(_ s: String) -> String?       // decodeURIComponent; nil where JS throws URIError
}
```

### 3.3 Feed items

```swift
// Util/Social/Feed/FeedItem.swift
public enum FeedItemKind: String, Codable, Sendable { case entry, milestone }

/// The one row shape every social surface reads (JS keys; Codable keys = property names).
/// Built by FeedService.enrichEntries (03), FeedItem.mine, FeedItem.fromRecords, FeedItem.running,
/// buildFeed, and decorated by FriendsFeed. Raw strings where the JS compares raw strings.
public struct FeedItem: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var type: FeedItemKind = .entry
    public var uri: String?                 // the entry's at-uri (a buildFeed row: the TRACKER uri)
    public var rkey: String?
    public var trackerUri: String?
    public var milestoneId: String?
    // actor
    public var actorDid: String?
    public var actorHandle: String?
    public var actorName: String?
    public var actorAvatar: String = ""
    public var actorXp: Int?
    public var actorFlair: String?
    public var actorSupporter: Bool?         // nil = not said (only AppView rows say)
    // tracker words
    public var substrate: String?            // raw ("number", "time", …); nil = absent
    public var inputMethod: String?
    public var engagement: String?           // raw mode; nil = absent
    public var name: String = "Untitled"
    public var icon: String = ""
    public var color: String?                // raw label id or legacy hex
    public var unit: String = ""
    public var scale: Int = 0
    public var goal: Goal?
    public var rating: RatingDef?
    public var fieldSchema: [FieldDef]?
    // entry
    public var date: String?
    public var createdAt: String?
    public var startedAt: String?
    public var endedAt: String?
    public var indexedAt: String?
    public var value: Double?                // nil = absent (a dataset row)
    public var title: String = ""
    public var note: String = ""
    public var choice: String = ""
    public var fields: [FieldValue]?
    public var result: String = ""
    public var images: [EntryImage] = []
    // counts (nil = not read: hasCounts == false)
    public var likeCount: Int?
    public var likedByMe: Bool?
    public var commentCount: Int?
    // own-item extras
    public var total: String?
    public var mine: Bool = false
    public var live: Bool = false
    public var target: Double?               // decorateOwnItem: a counter's daily target (real)
    public var ratingLabels: [String]?
    public var ratingMin: Int?
    public var tracker: TrackerRef?
    public var entry: EntryRef?
}

public struct FeedDay: Sendable, Hashable { public var date: String; public var items: [FeedItem] }

public extension FeedItem {
    /// feed.js#buildFeed
    static func buildFeed(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]]) -> [FeedDay]
    /// feedItemFor
    static func forEntry(_ tracker: TrackerRef?, _ entry: EntryRef?) -> FeedItem?
    /// feedItemFromRecords: entry read cold off a PDS ({ uri, value }), its tracker value, a Bluesky profile.
    static func fromRecords(entryURI: String, entry: EntryValue?, tracker: TrackerValue?, profile: ActorSummary?,
                            did: String? = nil, rkey: String? = nil) -> FeedItem?
    /// myFeedItems
    static func mine(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]],
                     did: String? = nil, handle: String? = nil, from: String? = nil, to: String? = nil,
                     now: Date = Date(), includeUnlisted: Bool = false,
                     totalOf: ((TrackerRef, [EntryRef], String, Date) -> String?)? = nil) -> [FeedItem]
    /// runningItem
    static func running(_ clock: RunningClock?, trackers: [TrackerRef], now: Date = Date(), did: String? = nil,
                        cal: JSCalendar = .current) -> FeedItem?
    /// entriesFromItems
    static func entries(from items: [FeedItem]) -> [String: [EntryRef]]
    /// trackerFromRow
    static func tracker(fromRow row: DiscoveryRow?) -> TrackerRef?
}

public enum FeedWords {
    public static let dayShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    public static func words(_ s: String?, max: Int = 22) -> String
    public static func isTextPayload(_ item: FeedItem?) -> Bool
    public static func isNotes(_ item: FeedItem?) -> Bool
    public static func entryText(_ item: FeedItem?, locale: Locale = .current) -> String      // feedEntryText
    public static func detailText(_ item: FeedItem?) -> String                                // feedDetailText
    public static func who(_ item: FeedItem?, myDid: String?) -> String                        // whoOf
    public static func track(_ item: FeedItem?) -> String                                      // trackOf
    public static func clock(_ item: FeedItem?, cal: JSCalendar = .current) -> String          // clockOf
    public static func stamp(_ iso: String?, cal: JSCalendar = .current) -> String             // stampOf
    public static func engagementWord(_ item: FeedItem?) -> String
}
```

`FeedItem` replaces the 03-services placeholder `public struct FeedItem { /* every key of §2.8.7 */ }`:
`FeedService.enrichEntries` fills it (CodingKeys equal the JS keys, so the
snapshot and the AppView row decode the same way).

**Write `init(from:)` by hand.** Synthesized `Decodable` ignores a `var`'s
default value and throws `keyNotFound` for every absent non-optional key
(checked with Swift 6.4.1: `struct S: Codable { var id: String; var title =
"" }` fails on `{"id":"a"}`). AppView rows, PDS reads and cached snapshots
routinely omit `title`, `note`, `choice`, `images`, `type`, `mine`, `live`,
`actorAvatar`, `name`, `icon`, `unit`, `scale`, so decode each defaulted
property with `decodeIfPresent(...) ?? <default>` (a JSON `null` also reads
as the default, matching the JS `|| ''`). `scale` and `value` may arrive as
any JSON number; decode them through `JSONValue` and convert, never as `Int`
directly.

### 3.4 Friends feed

```swift
// Util/Social/Feed/FriendsFeed.swift
public struct FeedOccurrence: Sendable, Hashable { public var key: String; public var name: String; public var at: String?; public var date: String; public var checkin: String }

public struct FeedCard: Sendable, Hashable, Identifiable {
    public var id: String
    public var actorDid: String?, actorHandle: String?, actorName: String?
    public var actorAvatar: String
    public var actorSupporter: Bool?
    public var occ: FeedOccurrence?
    public var items: [FeedItem]             // oldest first
    public var lead: FeedItem
    public var newest: Double, oldest: Double, at: Double   // epoch ms (JS numbers)
}
public struct CardLikes: Sendable, Hashable { public var liked: Bool; public var count: Int; public var likedUris: [String] }
public struct CardFigures: Sendable, Hashable { public var liked: Bool; public var likedUris: [String]; public var likes: Int?; public var replies: Int? }
public struct ThreadReading: Sendable, Hashable { public var loaded: Bool; public var liked: Bool = false; public var likeCount: Int; public var replies: Int }   // liked: the thread's reading of your like of the lead
public struct ItemCounts: Sendable, Hashable { public var likeCount: Int; public var likedByMe: Bool; public var commentCount: Int }
public struct EntryName: Sendable, Hashable { public var short: String; public var long: String }
public struct CardChip: Sendable, Hashable { public var id: String; public var text: String; public var color: String }   // label id or "grey"
public struct CardNote: Sendable, Hashable { public var id: String; public var tracker: String; public var color: String; public var text: String }
public struct CardWords: Sendable, Hashable { public var meta: String; public var chips: [CardChip]; public var notes: [CardNote]; public var shown: Bool }
public struct CardGate: Sendable, Hashable { public var allowed: Bool; public var reason: String; public var needsEdge: Bool }

public enum FriendsFeed {
    public static let sessionGapMin = 60
    public static let ratingWords = ["Awful", "Low", "Okay", "Good", "Great"]
    public static let weekday = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    public static let month = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    public static let spaceReason = "Likes and replies aren’t available in a private space yet."          // someone else's personal space, or no viewer; spaceEngageWords words the rest by place
    public static let groupSpaceReason = "Likes and replies aren’t available in a private group yet."   // a group this app made
    public static let limitedReason = "Responses are limited here."

    public static func itemTime(_ item: FeedItem?) -> Double?
    public static func whenWords(_ ms: Double?, now: Date, cal: JSCalendar = .current) -> String
    public static func checkinWords(_ name: String?) -> String
    public static func amountText(_ stored: Double?, scale: Double? = 0, unit: String = "", locale: Locale = .current) -> String
    /// nil = do not show the item (a recorded miss on a yes/no).
    public static func itemReading(_ item: FeedItem?, locale: Locale = .current) -> String?
    public static func itemNote(_ item: FeedItem?, locale: Locale = .current) -> String
    public static func rowWords(_ schema: [FieldDef], _ fields: [FieldValue], locale: Locale = .current) -> String
    public static func occurrenceIndex(records: [OccurrenceRecord], config: CheckinsValue?, model: CheckinModel)
        -> @Sendable (FeedItem?) -> FeedOccurrence?
    public static func clusterItems(_ items: [FeedItem], occurrenceOf: (FeedItem) -> FeedOccurrence? = { _ in nil },
                                    gapMin: Int = 60, leads: Set<String>? = nil, cal: JSCalendar = .current) -> [FeedCard]
    /// known: has the store read your likes (05 OwnRecordsState == .known); unliked: subjects you took back this session.
    public static func cardLikes(_ card: FeedCard?, likes: [LikeRef], known: Bool = true, unliked: Set<String>? = nil) -> CardLikes
    public static func answerableItem(_ it: FeedItem?) -> Bool
    public static func hasCounts(_ it: FeedItem?) -> Bool
    public static func withCounts(_ items: [FeedItem], counts: [String: ItemCounts]?) -> [FeedItem]
    public static func cardFigures(_ card: FeedCard?, likes: [LikeRef], known: Bool = true, likesKnown: Bool = true,
                                   unliked: Set<String>? = nil, thread: ThreadReading? = nil,
                                   needThread: Bool = false, countsReady: Bool = true, threadCount: Int = 0) -> CardFigures
    public static func listWords(_ names: [String]) -> String
    public static func entryNames(_ items: [FeedItem], locale: Locale = .current) -> [EntryName]
    public static func offProfileWords(_ off: [String], total: Int) -> String?
    public static func cardWords(_ card: FeedCard?, now: Date, cal: JSCalendar = .current, locale: Locale = .current) -> CardWords
    /// viewerDid nil (signed out): never allowed, reason "". own: 05's OwnRecordsState for the store's follows.
    public static func cardGate(_ card: FeedCard?, viewerDid: String?, follows: (String?) -> Bool = { _ in false },
                                edge: Bool? = nil, own: OwnRecordsState = .known) -> CardGate
    /// "…in a private group yet." for a group of either kind, else "…in a private space yet." (2.3).
    public static func spaceEngageWords(_ uri: String?, viewerDid: String? = nil) -> String
    public static func followsNobody(scope: String?, followingCount: Int?, followsKnown: Bool = false, live: Bool = false) -> Bool
    public static func mergeOwnItems(_ appItems: [FeedItem], _ ownItems: [FeedItem]) -> [FeedItem]
    public static func dailyTarget(_ tracker: TrackerValue?) -> Double?     // the value: decorateAppItem has no TrackerRef to pass
    /// decorateOwnItem; `tracker` may be a synthetic value (decorateAppItem).
    public static func decorateOwnItem(_ item: FeedItem, tracker: TrackerValue?, defaultEngagement: String? = nil) -> FeedItem
    public static func decorateAppItem(_ item: FeedItem) -> FeedItem
}
```

`dailyTarget` takes the tracker value's `goal` and `scale` (decorateAppItem
builds a `TrackerValue` from the item's `goal`, `rating`, `scale`).

### 3.5 Friends occurrences, profile, groups, Bluesky

```swift
// Util/Social/Feed/FriendsOccurrences.swift
public enum FriendsOccurrences {
    public static func localDay(_ ms: Double, cal: JSCalendar = .current) -> String
    public static func dayAfter(_ day: String?) -> String
    public static func occurrenceCursor(id: String?, latest: String?) -> String
    public static func isOccurrenceOf(_ rkey: String?, id: String?) -> Bool
    public static func checkinIds(_ config: CheckinsValue?, max: Int = 8) -> [String]
    /// Ordered (first-seen DID order): [(did, newestDay)].
    public static func authorsToRead(_ items: [FeedItem], viewerDid: String?, timeOf: ((FeedItem) -> Double?)? = nil,
                                     cal: JSCalendar = .current) -> [(did: String, day: String)]
    public static func pageFor(id: String, records: [OccurrenceRecord]) -> [OccurrenceRecord]
}

// Util/Social/Friends/FriendsProfile.swift
public enum ProfileTab: String, CaseIterable, Sendable { case trackers, checkIns = "check-ins", badges, followers, following }
public struct CountWords: Sendable, Hashable { public var figure: String; public var noun: String }
public struct TileQuote: Sendable, Hashable { public var text: String; public var date: String? }
public struct TrackerTile: Sendable, Hashable {
    public var uri: String?; public var color: String; public var title: String
    public var value: String?; public var unit: String; public var note: String; public var quote: TileQuote?
}
public struct DiscoverKind: Sendable, Hashable { public var value: String; public var label: String; public var substrate: String; public var method: String? }
public enum FriendsProfile {
    public static let profileTabs: [(value: ProfileTab, label: String)]   // Trackers, Check-ins, Badges
    public static let peopleTabs: [ProfileTab]                              // followers, following
    public static let discoverKinds: [DiscoverKind]                         // DISCOVER_KINDS, order kept
    public static func profileTab(_ param: String?) -> ProfileTab?
    public static func isPeopleTab(_ tab: ProfileTab?) -> Bool
    public static func countWords(_ n: Double?, known: Bool, noun: String, locale: Locale = .current) -> CountWords
    public static func levelChip(xp: Double?) -> String
    public static func streakWords(_ s: StreakResult?) -> String             // or (length, unit)
    public static func bestStreak(showStreak: Bool?, config: CheckinsValue?, records: [OccurrenceRecord], now: Date,
                                  model: CheckinModel) -> (length: Int, unit: SchedulePeriod)?
    public static func latestEntry(_ entries: [EntryRef]) -> EntryRef?
    public static func trackerTile(_ row: DiscoveryRow, entries: [EntryRef], now: Date, partial: Bool = false,
                                   dates: Dates, locale: Locale = .current) -> TrackerTile
    public static func kindWords(_ row: DiscoveryRow) -> String
    public static func goalPhrase(_ row: DiscoveryRow, locale: Locale = .current) -> String
    public static func discoverLine(_ row: DiscoveryRow, locale: Locale = .current) -> String
    public static func matchesKind(_ row: DiscoveryRow, kind: String) -> Bool
    public static func tileLabel(_ tile: TrackerTile?) -> String
    public static func tileNames(_ rows: [DiscoveryRow], titleOf: ((DiscoveryRow) -> String?)? = nil,
                                 ownerOf: ((DiscoveryRow) -> String?)? = nil) -> [String]
}
```

`DiscoveryRow` is 03-services' (`uri, did, handle, kind, name, description,
icon, unit, saveCount, createdAt, record`). Tiles read `record` through
`TrackerValue(raw: record ?? [:])`.

```swift
// Util/Social/Friends/FriendsGroups.swift
public struct Rank: Sendable, Hashable { public var at: Int; public var of: Int }
public struct ChallengeEntry: Sendable, Hashable, Identifiable {
    public var id: String { uri }
    public var uri: String; public var challenge: ChallengeRef; public var joined: Bool
    public var participation: ParticipantRef?; public var space: String?
    public var lifecycle: ChallengeLifecycle; public var when: String
    public var kind: String                      // "Group challenge" | "Challenge"
    public var name: String
    public var people: Int?                      // featuredFromDiscovery
    public var including: String?                // set by the hook (a first name)
}
public struct ChallengeFigure: Sendable, Hashable { public var big: String; public var small: String; public var compact: String? }
public enum FriendsGroups {
    public static let endedKeepDays = 7
    public static func ordinal(_ n: Double?) -> String
    public static func challengeEntries(challenges: [ChallengeRef], participations: [ParticipantRef], now: Date,
                                        cal: JSCalendar = .current) -> [ChallengeEntry]
    public static func featuredChallenge(_ entries: [ChallengeEntry]) -> ChallengeEntry?
    public static func featuredFromDiscovery(_ items: [OpenChallenge], now: Date, cal: JSCalendar = .current) -> ChallengeEntry?
    public static func featuredLine(_ entry: ChallengeEntry?, locale: Locale = .current) -> String
    public static func firstName(displayName: String?, handle: String?) -> String
    public static func featuredKicker(_ entry: ChallengeEntry?, locale: Locale, cal: JSCalendar = .current) -> String
    public static func challengeFigure(_ entry: ChallengeEntry?, status: GoalStatus?, rank: Rank? = nil, locale: Locale = .current) -> ChallengeFigure?
    public static func figureText(_ fig: ChallengeFigure?) -> String
    public static func membersText(_ n: Double?) -> String
    /// The groups Friends shows: `refusedBySpace` is SpaceStore.refusedBySpace's raw codes.
    public static func stripGroups(_ groups: [GroupRowView], refusedBySpace: [String: String] = [:]) -> [GroupRowView]
    public static func groupTileWords(_ g: GroupRowView) -> GroupTileWords
    public static func rankOf(_ rows: [RankedRow]) -> Rank?
}
public struct GroupTileWords: Sendable, Hashable { public var kicker: String; public var line: String; public var subtitle: String; public var members: String; public var isOpen: Bool }   // JS `open`

// Util/Social/Friends/FriendsBluesky.swift
public struct BlueskySuggestion: Sendable, Hashable { public var did, handle, displayName, avatar, line: String }
public enum FriendsBluesky {
    public static let suggestMax = 3
    public static func midSentence(_ name: String?) -> String
    public static func tracksLine(_ names: [String], max: Int = 2) -> String
    public static func blueskySuggestions(follows: [ActorSummary], trackersByDid: [String: [String]], viewerDid: String?,
                                          following: Set<String> = [], blocked: Set<String> = [], max: Int = 3) -> [BlueskySuggestion]
}
```

### 3.6 Challenges

```swift
// Util/Social/Challenges/Challenge.swift
public enum ChallengeLifecycle: String, Sendable, Codable { case upcoming, active, ended
    public var label: String { switch self { case .upcoming: "Upcoming"; case .active: "Active"; case .ended: "Ended" } }
}
public struct ChallengeMetric: Sendable, Hashable {     // metricFor
    public var substrate: String?; public var inputMethod: String?; public var scale: Double
    public var unit: String; public var rating: RatingDef?; public var fields: [JSONValue]; public var rollups: [JSONValue]
}
public struct ParticipantRow: Sendable, Hashable { public var id: String; public var status: GoalStatus? }   // rankParticipants input (+ caller payload)
public enum Challenge {
    public static let templateKeys = ChallengeTemplate.templateKeys
    public static let substrates: [Substrate] = [.number, .time, .list, .dataset, .project]     // CHALLENGE_SUBSTRATES
    public static func rankDescriptor(_ v: ChallengeValue?) -> String
    public static func lifecycle(_ v: ChallengeValue?, now: Date, cal: JSCalendar = .current) -> ChallengeLifecycle   // local days on the date part (fact 5)
    /// challengeProgressFor: the goal engine is injected (04's GoalEngine).
    public static func progress(_ v: ChallengeValue?, tracker: TrackerRef?, entries: [EntryRef], now: Date,
                                engine: GoalEngine) -> GoalStatus?
    public static func rankParticipants<T>(_ rows: [T], progress: (T) -> Double?) -> [T]
    public static func templateFromTracker(_ t: TrackerRef?) -> JSONObject
    public static func templateFromDraft(_ draft: TrackerDraft, buildFields: (TrackerDraft) -> JSONObject?) -> JSONObject
    public static func buildTemplate(tracker: TrackerRef? = nil, challenge: ChallengeRef? = nil, draft: TrackerDraft? = nil,
                                     icon: String = "", buildFields: (TrackerDraft) -> JSONObject?) -> JSONObject?
    public static func metric(tracker: TrackerRef? = nil, challenge: ChallengeRef? = nil, draft: ChallengeMetricDraft? = nil,
                              serializeFields: (([JSONValue]) -> [JSONValue])? = nil,
                              serializeRollups: (([JSONValue], [String]) -> [JSONValue]?)? = nil) -> ChallengeMetric
    public static func goalAggregation(_ goal: Goal?, substrate: String?) -> GoalAggregation?
    public static func compatibleTrackers(_ challenge: ChallengeRef?, trackers: [TrackerRef],
                                          spaceOf: ((String?, String?) -> String?)? = nil) -> [TrackerRef]
}
public struct ChallengeMetricDraft: Sendable, Hashable { public var substrate: String?; public var inputMethod: String?; public var config: JSONObject }
```

`spaceOf` takes `(space, uri)` of a record (`ChallengeRef` and `TrackerRef`
both carry them); the default is `space ?? SpaceURI.spaceOf(uri)`. The JS
passes record objects; Swift passes the two fields so one closure serves both
types. `templateFromTracker` copies raw JSON (a stored `null` stays `null`).
`GoalStatus` is 04's; the project branch builds one with `type: "project"`,
`unit: "milestones"`, `label: "<done> / <total> milestones"`.

```swift
// Util/Social/Challenges/ChallengeEdit.swift
public enum EditLock: String, Sendable {
    case started = "Fixed once it starts.", ended = "Fixed: it has ended.", joined = "Fixed once someone else has joined."
    case unknown = "Fixed until who has joined can be read.", laterOnly = "Someone else has joined, so it can only move later."
    case laterUnknown = "It can only move later until who has joined can be read."
}
public enum TargetKind: String, Sendable { case amount, hours, count }
public struct TargetField: Sendable, Hashable { public var kind: TargetKind; public var value: Double; public var unit: String; public var step: Double
    public var editable: Bool = false; public var reason: String = "" }
public struct EditFieldState: Sendable, Hashable { public var editable: Bool; public var reason: String; public var min: String? }
public struct EditModel: Sendable, Hashable { public var phase: Groups.Phase; public var start: EditFieldState; public var end: EditFieldState; public var target: TargetField? }
public struct ChallengeEditDraft: Sendable, Hashable { public var name: String?; public var about: String?; public var start: String?; public var end: String?; public var target: String? }
public enum FieldChange<T: Sendable & Hashable>: Sendable, Hashable { case set(T), remove }
public struct ChallengeEditFields: Sendable, Hashable {
    public var name: String
    public var description: FieldChange<String>?       // nil = unchanged; .remove = JS `description: undefined`
    public var startDate: String?; public var endDate: String?; public var goal: Goal?
}
public enum EditField: String, Sendable { case name, start, end, target }
public struct EditProblem: Sendable, Hashable { public var field: EditField; public var message: String }
public struct LeaveModel: Sendable, Hashable { public var copy: Bool; public var entries: Int; public var label: String
    public var also: Int; public var note: String }      // also: your other participations counting with the copy; note: "It also counts for …" or ""
public enum ChallengeEdit {
    public static func othersJoined(_ count: Double?, ownerIn: Bool = false) -> Int?
    public static func targetField(_ v: ChallengeValue) -> TargetField?
    public static func targetToStored(_ v: ChallengeValue, _ real: Double?) -> Int?
    public static func editModel(_ c: ChallengeRef, now: Date = Date(), others: Int? = nil, cal: JSCalendar = .current) -> EditModel
    public static func editFields(_ c: ChallengeRef, draft: ChallengeEditDraft, model: EditModel) -> (fields: ChallengeEditFields?, problem: EditProblem?)
    public static func leaveModel(challenge: ChallengeRef?, participation: ParticipantRef?, tracker: TrackerRef?, entries: Int,
                                  participations: [ParticipantRef] = [], nameOf: ((String) -> String?)? = nil) -> LeaveModel
}

// Util/Social/Challenges/ChallengeReadings.swift
public struct ChallengeWindow: Sendable, Hashable { public var totalDays: Int?; public var daysElapsed: Int?; public var daysLeft: Int?; public var startsInDays: Int? }
public struct HeroReading: Sendable, Hashable { public var big: String?; public var unit: String; public var paired: Bool }
public enum ChallengeReadings {
    public static func clamp01(_ n: Double) -> Double
    public static func fmtDate(_ iso: String?, withYear: Bool = false, words: DateWords) -> String
    public static func windowText(_ v: ChallengeValue?, withYear: Bool = false, words: DateWords) -> String
    public static func challengeWindow(_ v: ChallengeValue?, now: Date, cal: JSCalendar = .current) -> ChallengeWindow
    public static func heroReading(_ s: GoalStatus?, fmt: (Double) -> String) -> HeroReading
    public static func readingText(_ s: GoalStatus?, fmt: (Double) -> String) -> String
    public static func paceLine(_ s: GoalStatus?, lifecycle: ChallengeLifecycle, window: ChallengeWindow?, fmt: (Double) -> String) -> String?
    public static func valueFormatter(substrate: String?, status: GoalStatus?, locale: Locale = .current) -> (Double) -> String
    public static func challengeCount(total: Int, active: Int, joined: Int) -> String
    public static func whenText(_ lifecycle: ChallengeLifecycle, _ w: ChallengeWindow?) -> String?
}
```

### 3.7 Groups

```swift
// Util/Social/Groups/Groups.swift
public enum Groups {
    public enum Phase: String, Sendable { case upcoming, active, ended }
    public enum RankOrder: String, Sendable { case desc, asc, progress }
    public enum BoardMeasure: String, Sendable { case total, days }
    public struct WindowDays: Sendable, Hashable { public var total: Int?; public var elapsed: Int?; public var left: Int?; public var startsIn: Int? }
    public struct Standing: Sendable, Hashable { public var strong: String; public var rest: String; public var kind: String }   // rank|days|steps|target|total
    public struct GroupChoice: Sendable, Hashable { public var value: String; public var label: String }

    public static let nameMax = 100
    // small words
    public static func ordinal(_ n: Double?) -> String
    public static func peopleWords(_ n: Int) -> String
    public static func memberWords(_ n: Int) -> String
    public static func joinedCount(_ n: Double?) -> String
    // window
    public static func dayOf(_ iso: String?) -> String
    public static func dayIso(_ key: String?) -> String?
    public static func phaseOf(_ v: ChallengeValue?, now: Date, cal: JSCalendar = .current) -> Phase
    public static func windowDays(_ v: ChallengeValue?, now: Date, cal: JSCalendar = .current) -> WindowDays
    public static func whenWords(_ v: ChallengeValue?, now: Date, cal: JSCalendar = .current) -> String
    public static func longDay(_ key: String, words: DateWords, cal: JSCalendar) -> String
    public static func dayMonth(_ key: String, words: DateWords, cal: JSCalendar) -> String
    public static func monthOf(_ key: String, words: DateWords, cal: JSCalendar) -> String
    public static func wholeMonth(_ v: ChallengeValue?, cal: JSCalendar = .current) -> Bool
    // rule
    public static func fmtFor(_ v: ChallengeValue?, kind: String? = nil, locale: Locale = .current) -> (Double?) -> String
    public static func hasTarget(_ v: ChallengeValue?) -> Bool
    public static func whatWords(_ v: ChallengeValue?, locale: Locale = .current) -> String
    public static func ruleLine(_ v: ChallengeValue?, words: DateWords, cal: JSCalendar) -> String
    public static func ruleSentence(_ v: ChallengeValue?, now: Date, words: DateWords, cal: JSCalendar) -> String
    public struct RowLine: Sendable, Hashable { public var rule: String; public var when: String; public var words: String }
    public static func rowLine(_ v: ChallengeValue?, now: Date, words: DateWords, cal: JSCalendar) -> RowLine     // was rowSubtitle (→ .words)
    // colour
    public static func hashLabel(_ key: String?) -> LabelID
    public static func challengeColor(_ c: ChallengeRef?, tracker: TrackerRef? = nil) -> String          // label id or "grey"
    public static func colorTrackerFor(_ c: ChallengeRef?, tracker: TrackerRef?, trackers: [TrackerRef],
                                       spaceOf: ((String?, String?) -> String?)? = nil) -> TrackerRef?
    public static func challengeGlyph(_ v: ChallengeValue?, trackerGlyph: String? = nil) -> String
    // ranks
    public static func rankOrder(_ v: ChallengeValue?) -> RankOrder
    public static func rankRows(_ rows: [RankedRow], _ v: ChallengeValue?) -> [RankedRow]
    public static func gapWords(_ ranked: [RankedRow], _ v: ChallengeValue?, fmt: ((Double?) -> String)? = nil, unit: String? = nil) -> String
    // standing
    public static func daysLogged(_ entries: [EntryRef], _ v: ChallengeValue?, now: Date, misses: Bool = false,
                                  cal: JSCalendar = .current) -> (done: Int, of: Int)
    public static func standingFor(v: ChallengeValue?, status: GoalStatus? = nil, board: [RankedRow]? = nil,
                                   entries: [EntryRef]? = nil, now: Date, cal: JSCalendar = .current, locale: Locale = .current) -> Standing?
    public static func boardMeasure(_ v: ChallengeValue?) -> BoardMeasure?
    public static func boardSelfValue(_ v: ChallengeValue?, status: GoalStatus? = nil, entries: [EntryRef]? = nil, now: Date,
                                      cal: JSCalendar = .current) -> Double?
    public static func boardValue(_ v: ChallengeValue?, status: GoalStatus?, locale: Locale = .current) -> String
    public static func eyebrowFor(space: Bool = false, isOpen: Bool = false, visibility: String?, count: Int? = nil) -> String   // JS `open`
    public static func boardNote(_ v: ChallengeValue?, days: Bool = false) -> String          // "Averages in …", "Latest figures in …", "Totals in …"
    public static func togetherWords(_ rows: [RankedRow], _ v: ChallengeValue?, locale: Locale = .current) -> String   // '' for mean and latest
    public static func readingOf(_ x: JSONValue?) -> Double?             // num: nil for null, '', non-finite; never 0 for none
    public static func readingOf(_ x: Double?) -> Double?                // the typed rows: nil stays nil, non-finite → nil
    /// The rows a board may rank out loud: all of a whole board, none of a partial one.
    public static func rankedBoard(_ board: (ranked: [RankedRow], partial: Bool)?) -> [RankedRow]
    // the two kinds of group (2.8)
    public static let closedCodes = Set(SpaceRefusal.closedCodes.map(\.rawValue))   // CLOSED_CODES; one module, so no copy (01 §4.10)
    public static func isClosedCode(_ code: String?) -> Bool              // closedCodes.contains(code)
    public static let spaceOrGroup = "a private space or a private group" // SPACE_OR_GROUP
    public static func spacePlace(_ where: String?) -> String             // "your private space" | "a private group" | "a group" | ""
    public static func placesWords(_ wheres: [String], me: String? = nil) -> String   // "" when none is in a space
    /// Why a new tracker can't go in an Open Social group: "open" | "not-added" | "spaces-off" | "not-covered" | "unknown".
    public static func newTrackerGroupCode(_ row: GroupRowView?, gate: SpaceGate? = nil, covered: Bool = true) -> String
    /// The store's toast and the join line (copy false), or More's Duplicate line (copy true).
    public static func newTrackerGroupWords(_ row: GroupRowView?, gate: SpaceGate? = nil, covered: Bool = true, copy: Bool = false) -> String
    public static func sortGroupRows(_ groups: [GroupRowView]) -> [GroupRowView]
    public static func splitMembers(_ list: [SpaceStore.Member], authority: String?) -> (joined: [SpaceStore.Member], pending: [SpaceStore.Member])
    public static func profilesByDid<P: Sendable>(_ rows: [P], did: (P) -> String?) -> [String: P]   // first per DID wins
    public static func myRecordsIn(_ space: String?, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]],
                                   challenges: [ChallengeRef], participations: [ParticipantRef], folders: [FolderRef],
                                   spaceOf: (RepoRecord) -> String?) -> (trackers: Int, entries: Int, other: Int)
    public enum InviteMode: String, Sendable { case `public`, add, link }
    public static func inviteMode(_ space: String?, myDid: String?) -> InviteMode?     // nil: a group host's group
    public enum CreateNeed: String, Sendable { case group, people }
    public static func createNeedsNet(_ d: ChallengeDraft?, myDid: String?) -> CreateNeed?
    public static func createNetWords(_ need: CreateNeed?) -> String
    // groups
    public static func tidTime(_ key: String?) -> Double?
    public static func groupChoices(_ groups: [(uri: String, name: String?, skey: String?)], words: DateWords) -> [GroupChoice]
    public static func unreadChallengeWords(_ state: String?, online: Bool = true) -> (title: String, subtitle: String)   // "missing" | "confirm" | else
    public static func groupLine(members: Int? = nil, together: String = "", running: String = "") -> String
}

/// A board row as the JS passes it around: `{ id, did?, name?, current, progress?, you?, status?, rank }`.
public struct RankedRow: Sendable, Hashable {
    public var id: String; public var did: String?; public var name: String?
    public var current: Double?; public var progress: Double?; public var you: Bool
    public var statusCurrent: Double?        // togetherWords reads r.status?.current ?? r.current
    public var trackerUri: String?           // hrefFor reads it (check-spaces)
    public var rank: Int = 0
}
```

```swift
// Util/Social/Groups/GroupsJoin.swift
public struct JoinOption: Sendable, Hashable { public var value: String; public var tracker: TrackerRef; public var title: String; public var description: String }
public struct JoinCheckin: Sendable, Hashable { public var id: String; public var name: String }
public struct JoinModel: Sendable, Hashable {
    public var options: [JoinOption]; public var defaultValue: String     // a tracker uri or "copy"
    public var copyTitle: String; public var copyDescription: String; public var checkin: JoinCheckin?
}
public struct ActionMain: Sendable, Hashable { public var kind: String?; public var label: String? }
public extension Groups {
    static func joinable(_ v: ChallengeValue?, now: Date, cal: JSCalendar = .current) -> Bool
    static func notInvited(_ c: ChallengeRef?, viewerDid: String?) -> Bool
    static func actionWords(_ main: ActionMain?, name: String?) -> String
    static func qualifyWords(_ c: ChallengeRef?, tracker: TrackerRef?, words: DateWords, cal: JSCalendar) -> String
    static func copyWords(alsoAsks: String = "") -> String
    static func joinSentence(_ c: ChallengeRef?, isOpen: Bool = false, hosted: Bool = false, words: DateWords, cal: JSCalendar) -> String   // JS `{ open, hosted }`
    static func joinModel(_ c: ChallengeRef, trackers: [TrackerRef], spaceOf: ((String?, String?) -> String?)? = nil,
                          checkins: [CheckinDef] = [], words: DateWords, cal: JSCalendar) -> JoinModel
    static func checkinWords(_ checkin: JoinCheckin?) -> String
}

// Util/Social/Groups/GroupsDraft.swift
public struct ScratchKind: Sendable, Hashable { public var id, title, sub, icon: String; public var substrate: Substrate; public var inputMethod: InputMethod }
public enum DraftSource: String, Sendable, Codable { case tracker, scratch }
public enum DraftWhere: String, Sendable, Codable { case `public`, group }
public struct ChallengeDraft: Sendable, Hashable, Codable {     // emptyDraft
    public var source: DraftSource? = nil; public var trackerUri: String? = nil; public var kind: String? = nil
    public var unit: String = ""; public var scale: Double = 0          // the field's text through jsNumber; clamp6 truncates and clamps
    public var win: String? = nil; public var target: String = ""; public var name: String = ""
    public var start: String; public var end: String; public var `where`: DraftWhere = .public
    public var group: String? = nil; public var groupName: String = ""; public var invitees: [Mention] = []; public var takePart: Bool = true
}
public struct DraftMetric: Sendable, Hashable { public var substrate: Substrate; public var inputMethod: String?; public var unit: String; public var scale: Int; public var rating: RatingDef? }
public struct WinOption: Sendable, Hashable { public var id: String; public var title: String; public var description: String }
public enum DraftStep: String, Sendable { case what, rules, who }
public enum DraftField: String, Sendable { case source, tracker, kind, win, target, name, start, end, group }
public struct DraftProblem: Sendable, Hashable { public var step: DraftStep; public var field: DraftField; public var message: String }
public struct TakePart: Sendable, Hashable { public var label: String; public var description: String }
public struct ChallengeFields: Sendable, Hashable {       // createChallenge input
    public var name: String; public var substrate: Substrate; public var startDate: String?; public var endDate: String?
    public var goal: JSONObject?; public var template: JSONObject; public var icon: String?; public var allowlist: [String]?
    public var asValue: ChallengeValue { get }            // for ruleLine(draftRule)
}
public extension Groups {
    static let scratchKinds: [ScratchKind]
    static func sourceTrackers(_ trackers: [TrackerRef]) -> [TrackerRef]
    static func metricOf(_ d: ChallengeDraft?, trackers: [TrackerRef]) -> DraftMetric?
    static func winOptions(_ m: DraftMetric?) -> [WinOption]
    static func targetKind(_ m: DraftMetric?) -> TargetKind
    static func goalForWin(_ win: String?, _ m: DraftMetric?, target: String? = nil) -> JSONObject?   // key order kept
    static func scratchTemplate(_ m: DraftMetric?) -> JSONObject
    static func defaultDates(now: Date, cal: JSCalendar = .current) -> (start: String, end: String)
    static func emptyDraft(now: Date, cal: JSCalendar = .current) -> ChallengeDraft
    static func draftProblem(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], now: Date, step: DraftStep? = nil,
                             cal: JSCalendar = .current) -> DraftProblem?                   // step nil = 'all'
    static func draftBlocker(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], now: Date, step: DraftStep? = nil) -> String
    static func bindsAsIs(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> Bool
    static func takePartWords(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> TakePart
    static func setupLeaves(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> Bool
    static func challengeFields(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], myDid: String? = nil) -> ChallengeFields?
    static func draftRule(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], words: DateWords, cal: JSCalendar) -> String
}

// Util/Social/Groups/GroupsNotes.swift
public struct NoteInput: Sendable, Hashable { public var uri: String?; public var did: String?; public var text: String?; public var createdAt: String? }
public struct ChallengeNote: Sendable, Hashable, Identifiable { public var id: String; public var uri: String?; public var did: String?; public var text: String; public var createdAt: String; public var mine: Bool }
public enum GroupsNotes {
    public static let noteMax = 1500
    public static func mergeNotes(read: [NoteInput], kept: [NoteInput], myDid: String?) -> [ChallengeNote]
    public static func noteAuthor(_ note: ChallengeNote?, displayName: String?, handle: String?, space: Bool = false) -> String
    public static func notesPrivacy(visibility: String?, space: Bool = false) -> String
}
```

**`Mention` must be `Hashable` for this to compile.** 03-services declares
`public struct Mention: Sendable, Equatable, Codable` (no `Hashable`), so
`ChallengeDraft: Hashable` (here, `invitees: [Mention]`) and `SharePayload:
Hashable` (3.10, `mentions: [Mention]?`) fail synthesis. Synthesized
`Hashable` can only be added in the file that declares the type, so the fix
is in 03's declaration (`Sendable, Hashable, Codable`); until the specs are
reconciled, do not drop `Hashable` from these two types (SwiftUI diffing and
the tests rely on it). Logged as a cross-spec conflict.

`ChallengeDraft.scale` is a `Double`: the JS keeps what the field typed
(`scale: '1'` in check-groups) and `clamp6` coerces it with `Number`, so the
screen converts the text with `jsNumber` (NaN → 0) before storing it;
`emptyDraft` holds `0`, as the JS. `target` stays a `String` (the JS keeps
`''` and tests `Number(target) > 0`). `goalForWin` returns an ordered `JSONObject` (01-model
`JSONObject` preserves insertion order) so a JSON-equality test against the JS
output holds.

### 3.8 Spaces

```swift
// Util/Social/Spaces/SpacesCreate.swift
public struct GroupPlan: Sendable, Hashable { public var owner: String?; public var members: [String]; public var name: String }
public enum GroupStepFailure: String, Sendable, Codable { case space, name, members }
public struct GroupStepsResult: Sendable {
    public var uri: String?; public var failed: GroupStepFailure?; public var pending: [String]; public var named: Bool
    public var error: (any Error)?          // not Hashable; tests read failed/pending/named/uri
}
public protocol GroupStepOps: Sendable {
    func createSpace() async throws -> String?
    func writeName(_ uri: String) async throws
    func putMember(_ uri: String, _ did: String) async throws
}
public enum SpacesCreate {
    public static func groupMembersToAdd(owner: String?, members: [String?]) -> [String]     // never the owner
    public static func runGroupSteps(_ plan: GroupPlan, resume: GroupStepsResult?, ops: some GroupStepOps) async -> GroupStepsResult   // space, name, people
}

// Util/Social/Spaces/SpacesView.swift
/// SpaceStore's state as spaceGate and ownSpaceRecordState read it, built by 02 §3.8's `SpaceStore.gateInput` (06 owns
/// the fields), so the words stay pure and testable on Linux.
public struct SpaceGateInput: Sendable, Hashable {
    public var status: String?; public var supported: Bool; public var reason: String?   // SpaceStore.Reason (03's SpaceProbeReason) raw values: env-off, not-granted, refused, pds, scope; "backend" (the old name) reads as "env-off"
    public var error: String?; public var errorStatus: Int?
    public var groups: [GroupRowView] = []                                                // spacesRowValue counts the usable ones
    public var ownListing: String? = nil                                                  // "idle" | "loading" | "ready" | "error"
}
/// A group row as the words read it: 02's SpaceStore.GroupRow, its HostedPart and the reads a list adds, flattened
/// (the web's spaceStore#groupRowFor and useGroupRows' rows). JS `open`/`private` are `isOpen`/`isPrivate` (00 §5).
public struct GroupRowView: Sendable, Hashable {
    public var uri: String?; public var kind: GroupKind?                 // 01 .own / .hosted
    public var name: String?; public var handle: String?; public var members: Int?
    public var mine = false, joined = false, isOpen = false, isPrivate = false   // JS `open`, `private`
    public var added = false, stuck = false, canAdd = false, deactivated = false
    public var hostRefused: String? = nil                               // the host's refusal code (spaceStore.js:298, as unknown-host), nil when none
    public var vouched: Bool? = nil, known: Bool? = nil                 // nil = not said
    public var membersPartial = false
    public var refused: String? = nil                                   // a refusal's raw code (01 REFUSAL_CODES, closed-to-members)
}
public enum SpaceGateState: String, Sendable { case checking, ready, off }
public struct SpaceGate: Sendable, Hashable {
    public var state: SpaceGateState; public var reason: String?; public var title: String?; public var line: String?
    public var after: String?; public var canRecheck: Bool = false
}
public struct RecheckWords: Sendable, Hashable { public var text: String; public var quiet: Bool }
public struct TitledLine: Sendable, Hashable { public var title: String; public var line: String; public var recheck: Bool = false }
public struct HostedState: Sendable, Hashable { public var action: String?; public var line: String }
public struct HostedReadWords: Sendable, Hashable { public var loading, failed, offline, truncated: String }
public struct OpenGroupWords: Sendable, Hashable { public var title: String; public var addressTitle: String; public var addressSubtitle: String; public var line: String; public var open: String }
public enum GroupsListState: String, Sendable { case list, failed, waiting, host, none }
public struct JoinPrivacy: Sendable, Hashable { public var kind: String; public var text: String }        // "public" | "space"
public struct ConfirmWords: Sendable, Hashable { public var description: String; public var button: String }
public struct GroupDraft: Sendable, Hashable { public var name: String; public var description: String; public var members: [String] }  // DIDs
public struct CleanGroupDraft: Sendable, Hashable { public var name: String; public var description: String?; public var members: [String] }
public struct NewGroupProblem: Sendable, Hashable { public var field: String?; public var message: String }
public enum FailedCreate: Sendable, Hashable { case made(String), none, unsure }
public struct FieldPlace: Sendable, Hashable { public var did: String; public var trackerUri: String?; public var tracker: TrackerRef?; public var entries: [EntryRef] }
public struct GroupBoardRow: Sendable, Hashable { public var id: String; public var rank: Int; public var name: String; public var value: String; public var fraction: Double; public var you: Bool; public var href: String? }
public struct HeardFromRow: Sendable, Hashable { public var id: String; public var did: String?; public var name: String; public var value: String; public var you: Bool; public var href: String? }
public enum HeldKind: String, Sendable { case closed, stale }
public struct ClosedLock: Sendable, Hashable { public var code: String; public var line: String }
public enum OwnSpaceRecordState: Sendable, Hashable {
    case wait
    case unread(TitledLine)                                             // unreadSpaceWords: can't be opened here (or Check again)
    case offline(TitledLine), failed(TitledLine)                         // the listing didn't come back whole: needs a connection / Try again
}
public enum ActivityFailWhy: String, Sendable { case offline, unread, failed }
public struct ActivityFail: Sendable, Hashable { public var why: ActivityFailWhy; public var title: String; public var line: String }
public enum SpacesView {
    public static let groupNameMax = 100, groupAboutMax = 300
    public static let addedNotJoined = "Added, hasn\u{2019}t joined yet"                      // ADDED_NOT_JOINED
    public static let closedStopWords = "Stop still works, and keeps the session on this device."   // CLOSED_STOP_WORDS
    // the gate
    public static func spaceGate(_ sp: SpaceGateInput, online: Bool = true) -> SpaceGate
    public static func recheckWords(before: SpaceGate?, _ sp: SpaceGateInput, online: Bool = true, answered: Bool = true) -> RecheckWords
    public static func spacesRowValue(_ sp: SpaceGateInput) -> String
    // your space and groups
    public static func trackersInSpace(_ trackers: [TrackerRef], space: String?, spaceOf: (TrackerRef) -> String?) -> [TrackerRef]
    public static func personalWords(exists: Bool, count: Int) -> String
    public static func groupRowWords(mine: Bool = false, members: Int? = nil, kind: GroupKind = .own, handle: String? = nil,
                                     added: Bool = true, stuck: Bool = false) -> String
    public static func groupPrivacyLead(_ row: GroupRowView?) -> String
    public static func groupRefusedWords(_ code: String?) -> String
    public static func closedGroupWords(_ code: String?) -> String
    public static func hostedStateWords(_ row: GroupRowView?) -> HostedState?
    public static func hostLabel(_ host: String? = nil) -> String                              // nil → SpaceCopy.groupHostDefault
    public static func hostedLookUpWords(_ host: String? = nil) -> String
    public static func hostedLookUpTitle(_ host: String? = nil, setting: Bool = false) -> String
    public static func hostedReadWords(_ host: String? = nil) -> HostedReadWords
    public static func groupsListState(count: Int = 0, listing: String = "idle", hostWaits: Bool = false) -> GroupsListState
    public static func groupsListShort(count: Int = 0, listing: String = "idle") -> (online: String, offline: String)?
    public static func challengesGroupsShort(_ listing: String?) -> String
    public static func challengesGroupsWait(status: String?, listing: String?) -> Bool
    public static func groupClosedLine(_ code: String?) -> String
    public static func rowClosedCode(_ row: GroupRowView) -> String?
    public static func spacesGroupLine(_ row: GroupRowView, hostDown: Bool = false) -> String
    public static func groupListLine(_ row: GroupRowView, members: Int? = nil, together: String = "", running: String = "",
                                     idle: Bool = false, hostDown: Bool = false) -> String
    public static func groupKicker(_ row: GroupRowView, members: Int? = nil) -> String
    public static func groupWaitTitle(_ kind: GroupKind?) -> String
    public static func openGroupWords(_ kind: GroupKind?, handle: String? = nil, did: String? = nil) -> OpenGroupWords
    public static func groupRefusedPage(_ code: String?, gate: SpaceGate? = nil, hostedOff: Bool = false) -> TitledLine
    public static func memberRoleWords(_ m: SpaceStore.Member, authority: String? = nil) -> String
    public static func pickedGroupLead(_ row: GroupRowView?, leaves: Bool = false, setupName: String = "") -> String
    public static func spaceChoiceLead(kind: String?, isOpen: Bool = false) -> String            // "personal" | "own" | "hosted"
    public static func groupsNoteLead(_ groups: [GroupRowView], standings: Bool = false) -> String
    public static func trackerVisibility(_ vis: VisibilityWords, group: GroupRowView?) -> VisibilityWords   // 05 TrackerPage
    public static func spaceRowWord(_ t: TrackerRef, group: GroupRowView? = nil) -> String
    public static func joinPrivacy(_ c: ChallengeRef?, group: GroupRowView? = nil, words: DateWords, cal: JSCalendar) -> JoinPrivacy
    public static func hostedStandingsLead(_ row: GroupRowView?) -> String
    public static func wildcardWords() -> String
    public static func addAppRefusedWords(_ code: String?) -> String
    public enum GroupDone: String, Sendable { case app, joined, added, cleared }
    public static func groupDoneWords(_ kind: GroupDone?, name: String = "", count: Int = 0, who: String = "") -> String
    public static func inviteeWords(_ name: String?) -> String
    public static func deleteMyDataWords(trackers: Int = 0, entries: Int = 0, other: Int = 0) -> ConfirmWords
    // a new group
    public static func groupDraftHasContent(_ d: GroupDraft) -> Bool
    public static func newGroupProblem(_ d: GroupDraft, online: Bool = true, supported: Bool = true) -> NewGroupProblem?
    public static func cleanGroupDraft(_ d: GroupDraft, myDid: String?) -> CleanGroupDraft
    public static func newGroupWhy(_ d: GroupDraft, online: Bool = true, supported: Bool = true, tried: Bool = false, outcome: String? = nil) -> String
    public static func afterFailedCreate(before: [String], after: [(uri: String, mine: Bool)], listed: Bool = true) -> FailedCreate
    public static func halfMadeGroup(before: [String], after: [(uri: String, mine: Bool)]) -> String?
    public static func halfMadeWords(failed: GroupStepFailure?, pending: [String], owner: String?, picked: Int) -> String
    public static func deleteGroupWords(trackers: [(name: String?, entries: Int)]) -> ConfirmWords
    // a group challenge's standings
    public static func fieldPlaces(_ field: SpaceChallengeField?, space: String?, challengeUri: String?, skip: String? = nil) -> [FieldPlace]   // 03 SpaceChallengeField
    public static func groupBoardRows(_ ranked: [RankedRow], _ v: ChallengeValue?, hrefFor: ((String, RankedRow) -> String?)? = nil,
                                      locale: Locale = .current) -> [GroupBoardRow]
    public static func groupPlace(_ ranked: [RankedRow], partial: Bool = false) -> Groups.Standing?   // kind unused ("")
    public static func boardLine(_ ranked: [RankedRow], _ v: ChallengeValue?, partial: Bool = false, locale: Locale = .current) -> String
    public static func partialBoardWords() -> String
    public static func partialMembersWords() -> String
    public static func partialChallengesWords() -> String
    public static func partialGroupPageWords(list: Bool = false, boards: Bool = false) -> String?
    public static func shownMemberCount(_ count: Int?, partial: Bool = false) -> Int?
    public static func heardFromRows(_ ranked: [RankedRow], _ v: ChallengeValue?, days: Bool = false,
                                     hrefFor: ((String, RankedRow) -> String?)? = nil, locale: Locale = .current) -> [HeardFromRow]
    // a record you hold that this session can't write (the store's `held`)
    public static func heldKind(_ code: String?) -> HeldKind?
    public static func closedTrackerWords(_ code: String?) -> String
    public static func heldRowWords(_ code: String?) -> String
    public static func closedLockOf(_ t: TrackerRef?) -> ClosedLock?     // reads t.held and its space (02 RepoRecord.held)
    public static let openGroupCopy = Groups.newTrackerGroupWords(GroupRowView(isOpen: true), copy: true)   // OPEN_GROUP_COPY: "Its group is open to anyone, so a copy can’t go in it."
    public static func copyLockOf(_ t: TrackerRef?, group: GroupRowView? = nil, writable: Bool = true,
                                  gate: SpaceGate? = nil, covered: Bool = true) -> ClosedLock?          // closed code | newTrackerGroupCode's
    public static func joinCopyLockOf(_ c: ChallengeRef?, group: GroupRowView? = nil, writable: Bool = false, closed: String? = nil,
                                      gate: SpaceGate? = nil, covered: Bool = true) -> ClosedLock?      // closed code | newTrackerGroupCode's
    public static let joinNoneInGroup = "None of your trackers in the group can count for it."   // JOIN_NONE_IN_GROUP
    public static func heldRowOf(_ t: TrackerRef?) -> String
    public static func heldSpacesLine(personal: Int = 0, groups: Int = 0) -> String
    // a record in a space this session can't show
    public static func remoteSpaceWhy(_ reason: String?, group: GroupKind? = nil, own: Bool = false) -> String   // RemoteSpaceReason raw values or a refusal code
    public static func unreadSpaceWords(_ what: String = "record", gate: SpaceGate? = nil, covered: Bool = true,
                                        group: GroupKind? = nil, own: Bool = false) -> TitledLine?
    public static func ownSpaceRecordState(_ uri: String?, _ sp: SpaceGateInput, online: Bool = true, covered: Bool = true,
                                           listed: Bool = true, what: String = "tracker") -> OwnSpaceRecordState?
    public static func activityFailWords(offline: Bool = false, cut: Bool = false, refused: String? = nil, gate: SpaceGate? = nil,
                                         group: GroupKind? = nil) -> ActivityFail
    public static func spaceReadReason(status: Int?, code: String?, refused: String?, message: String?) -> String   // nil error → "error"
}
/// The reasons useSpaceRecord gives besides a refusal's own code.
public enum RemoteSpaceReason: String, Sendable { case unsupported, personal, offline, refused, signin, signedout, missing, partial, error }
```

`remoteSpaceWhy`, `unreadSpaceWords` and `activityFailWords` take the
group's kind as 01's `GroupKind?` (the JS `group`, `groupKindOf`'s answer):
`.own` words it `a private group`, `.hosted` `a group`, nil not a group (the
JS reading of a bare `true` has no Swift form, since no caller passes it).
`remoteSpaceWhy` takes a `String` because its reason is either one of
`RemoteSpaceReason` or a refusal code (01's `SpaceRefusal`); both enums'
raw values are what it switches on. `spaceReadReason` reads the error's
`status`, `code`, `refused` (03's `XRPCError` with code `SpaceRefused` and the
backend's `refused`) and `message`. `GroupRowView` is iOS-only shape: the web
passes whatever object a hook built, and every function here reads only the
fields listed; the app's view models fill it from `SpaceStore.GroupRow`
(`kind`, `mine`, `joined`, `name`, `hosted?.isOpen`, `hosted?.added`, …) plus
the list's own reads (members, partial).

### 3.9 Engagement, moderation, notifications, profile, referrals

```swift
// Util/Social/Engagement.swift  (extends 01-model's `Engagement` enum)
public struct LikeCount: Sendable, Hashable { public var liked: Bool; public var count: Int }
public extension Engagement {
    static let `default`: Engagement = .everyone
    static let options: [(value: Engagement, label: String, help: String)]       // ENGAGEMENT_OPTIONS
    var label: String { get }                                                    // engagementLabel
    static func label(_ raw: String?) -> String
    static func normalized(_ raw: String?) -> Engagement?                        // norm
    static func effective(raw: String?) -> Engagement                            // effectiveEngagement (pass value.engagement ?? item.engagement)
    static func toSave(_ raw: String?) -> Engagement                             // engagementToSave
    static func pickerOptions(default raw: String?) -> [(value: Engagement, label: String)]   // engagementOptions
    static func canEngage(ownerDid: String?, viewerDid: String?, mode raw: String?, rel: Relationship? = nil) -> Bool
    static func needsOwnerEdge(_ raw: String?) -> Bool
    static func needsViewerEdge(_ raw: String?) -> Bool                          // followers, mutuals (raw)
    /// FOLLOWS_UNKNOWN: [.failed: "Likes and replies wait for who you follow, which couldn’t be loaded.",
    ///                   .offline: "Likes and replies wait for who you follow, which loads when you’re back online."]
    static let followsUnknown: [OwnRecordsState: String]
    /// FOLLOW_WAITS: [.failed: "Who you follow couldn’t be loaded.", .offline: "Who you follow loads when you’re back online."]
    static let followWaits: [OwnRecordsState: String]
    static func blockedReason(_ raw: String?) -> String
    /// known: has the store read your likes; unliked: the subjects taken back this session (2.10).
    static func likeCountWithLocal(likeCount: Int?, likedByMe: Bool?, uri: String?, likes: [LikeRef],
                                   known: Bool = true, unliked: Set<String>? = nil) -> LikeCount
}
```

`canEngage` returns `false` for a nil or empty `viewerDid` before anything
else. `followsUnknown[own] ?? ""` is the JS `FOLLOWS_UNKNOWN[own] || ''`
(`known` and `wait` have no entry).

`Relationship` is 03-services' (`viewerFollowsOwner: Bool?`, `ownerFollowsViewer: Bool?`).

```swift
// Util/Social/Moderation.swift
public enum ReportType: String, CaseIterable, Sendable, Codable { case account, tracker, entry, comment, challenge }
public struct ReportTarget: Sendable, Hashable, Codable {
    public var type: String; public var did: String?; public var uri: String?; public var collection: String?
    public var handle: String?; public var name: String?; public var label: String?; public var trackerName: String?; public var noun: String?
}
public struct PersonRef: Sendable, Hashable { public var handle: String?; public var name: String? }
public struct ReportSubject: Sendable, Hashable, Codable { public var type: ReportType; public var did: String; public var uri: String?; public var collection: String? }
public enum ReportFailure: String, Sendable { case offline, unavailable, signedOut = "signed-out", rateLimited = "rate-limited", error
    public var words: String { get } }                                              // FAILURE_WORDS
public enum Moderation {
    public static func whoWords(_ p: PersonRef?) -> String
    public static func personWords(_ p: PersonRef?) -> String
    public static func blockWords(following: Bool = false) -> String
    public static func ownerWords(_ t: ReportTarget?) -> String
    public static func snippet(_ text: String?, max: Int = 60) -> String
    public static func canReportTarget(_ t: ReportTarget?, viewerDid: String?) -> Bool
    public static func reportSubject(_ t: ReportTarget?) -> ReportSubject?
    public static func reportTitle(_ t: ReportTarget?) -> String
    public static func reportDetail(_ t: ReportTarget?) -> String
    public static func reportFailure(status: Int?, code: String?, online: Bool = true) -> ReportFailure
    public static func reportDraftKey(_ t: ReportTarget?) -> String
}

// Util/Social/Notifications.swift
public struct NotificationRow: Sendable, Hashable, Codable {     // a trackerapp_notifications row (snake_case keys)
    public var id: JSONValue?; public var key: String?; public var type: String?
    public var actorDid: String?; public var actorHandle: String?
    public var subjectUri: String?; public var subjectCollection: String?
    public var record: JSONObject?; public var indexedAt: String?; public var createdAt: String?
    // CodingKeys: actor_did, actor_handle, subject_uri, subject_collection, indexed_at, created_at
}
public enum NotificationTarget: Sendable, Hashable { case profile(did: String, handle: String?), challenge(String), activity(String), record(String) }
public struct NotificationDay: Sendable, Hashable { public var key: String; public var label: String; public var today: Bool; public var count: Int; public var countText: String; public var rows: [(n: NotificationRow, at: Date?)] }
public enum Notifications {
    public static let typeWord: [String: String]      // TYPE_WORD
    public static func time(_ n: NotificationRow?) -> Double          // ms; 0 when both fields empty; NaN when unparseable
    public static func text(_ n: NotificationRow?) -> String
    public static func target(_ n: NotificationRow?) -> NotificationTarget?
    public static func clock(_ n: NotificationRow?, cal: JSCalendar = .current) -> String
    public static func groupByDay(_ rows: [NotificationRow], now: Date, cal: JSCalendar = .current, words: DateWords) -> [NotificationDay]
}
```

`NotificationDay.rows` holds a tuple, which is not `Hashable`; declare a small
`struct NotificationLine { var n: NotificationRow; var at: Date? }` instead.

```swift
// Util/Social/EffectiveProfile.swift
public struct ProfileSessionLite: Sendable, Hashable { public var handle: String?; public var displayName: String?; public var avatar: String?; public var description: String? }
public struct EffectiveProfile: Sendable, Hashable {
    public static let displayNameMax = 64, bioMax = 256
    public var hasCustom: Bool; public var handle: String; public var displayName: String; public var description: String
    public var avatarBlob: BlobRef?; public var bannerBlob: BlobRef?; public var bskyAvatarUrl: String?
    public static func resolve(_ custom: ProfileValue?, session: ProfileSessionLite?) -> EffectiveProfile
}

// Util/Social/Referrals.swift
public enum AppViewState: String, Sendable { case dark, unknown, live }
public struct ReferralStep: Sendable, Hashable {
    public var at: Int; public var badge: (id: String, name: String)?; public var tier: String?
    // + invitesModel fields:
    public var people: String = ""; public var words: String = ""; public var reached = false; public var current = false
}
public struct NextStep: Sendable, Hashable { public var step: ReferralStep; public var left: Int; public var words: String }
public struct ReferralCount: Sendable, Hashable { public var known: Bool; public var figure: String; public var noun: String; public var line: String }
public struct InvitesModel: Sendable, Hashable {
    public var count: Int; public var known: Bool; public var reading: ReferralCount; public var xp: Int; public var xpEach: Int
    public var xpWords: String; public var tier: String?; public var steps: [ReferralStep]; public var next: NextStep?
    public var progress: (value: Int, max: Int, words: String)?
}
public enum InviteAnswer: String, Sendable { case yes, no, none, `self`, failed }
public enum Referrals {
    public static let badgeIds = ["recruiter", "evangelist", "ambassador"]
    public static let omittedRewards: [(id: String, at: Int, why: String)]
    public static let invitePublic = "Saying yes writes a public record that names who invited you."
    public static let invitesPublic = "Who joined through your link is public: each yes is a record that names you."
    public static func badgeThreshold(_ badge: Badge?, limit: Int = 1000) -> Int?
    public static func referralSteps(badges: [Badge] = Leveling.badges, tiers: [(min: Int, name: String)] = ReferralService.tiers) -> [ReferralStep]
    public static func stepWords(_ s: ReferralStep?) -> String
    public static func peopleWords(_ n: Int) -> String
    public static func nextStep(_ count: Double?, steps: [ReferralStep]) -> NextStep?
    /// figure: JSFormat.formatNum(c, locale:) in the device locale (2.14).
    public static func countWords(count: Double? = 0, state: AppViewState = .dark, online: Bool = true, loading: Bool = false, failed: Bool = false,
                                  locale: Locale) -> ReferralCount
    public static func invitesModel(count: Double? = 0, state: AppViewState = .dark, online: Bool = true, loading: Bool = false, failed: Bool = false,
                                    badges: [Badge] = Leveling.badges, tiers: [(min: Int, name: String)] = ReferralService.tiers,
                                    locale: Locale) -> InvitesModel
    public static func answerWords(_ a: InviteAnswer?, name: String?, offline: Bool = false, followed: Bool = false) -> String
    public static func inviteQuestion(_ name: String?) -> String
}
```

(Tuples inside `Hashable` structs do not compile; use small named structs
`ReferralBadge { id, name }` and `InvitesProgress { value, max, words }`. The
sketches above show the shape.)

**Two enum-case traps (checked with Swift 6.4.1).** `InviteAnswer` has cases
named `none` and `self`. `answerWords(_ a: InviteAnswer?, …)` must not
`switch a { case .none: … }`: on the optional that pattern is
`Optional.none` (nil), so `InviteAnswer.none` falls to `default` and prints
`''` instead of `That invite was already answered.` (the compiler only
warns). Unwrap first (`guard let a else { return "" }`) or spell
`InviteAnswer.none`. The `self` case must be written with backticks at every
use (`` .`self` ``, `` InviteAnswer.`self` ``; plain `InviteAnswer.self` is the
metatype). The same `none` caution applies to `FailedCreate.none` (3.8)
wherever a `FailedCreate?` is switched; treat that warning as an error in
review.

### 3.10 Sharing

```swift
// Util/Social/Share/RichText.swift
public enum RichSegment: Sendable, Hashable {
    case plain(String)
    case rich(text: String, mention: String? = nil, link: String? = nil, tag: String? = nil)
}
public enum FacetFeature: Sendable, Hashable, Codable {
    case mention(did: String), link(uri: String), tag(String)
    // encodes {"$type":"app.bsky.richtext.facet#mention","did":…} etc.
}
public struct Facet: Sendable, Hashable, Codable { public var byteStart: Int; public var byteEnd: Int; public var features: [FacetFeature]
    // encodes {"index":{"byteStart":…,"byteEnd":…},"features":[…]}
}
public struct RichTextResult: Sendable, Hashable { public var text: String; public var facets: [Facet]? }   // nil = no "facets" key
public struct ExternalEmbed: Sendable, Hashable, Codable {
    public var uri: String; public var title: String; public var description: String; public var thumb: BlobRef?
    public var json: JSONObject { get }   // {"$type":"app.bsky.embed.external","external":{uri,title,description,thumb?}}
}
public struct PostBudget: Sendable, Hashable { public var used: Int; public var left: Int; public var max: Int }
public enum RichText {
    public static let postMaxGraphemes = 300
    public static func utf8Len(_ s: String?) -> Int
    public static func buildRichText(_ segments: [RichSegment?]) -> RichTextResult
    public static func externalEmbed(uri: String?, title: String?, description: String?, image: BlobRef? = nil) -> ExternalEmbed?
    public static func clampPostText(_ text: String?, max: Int = 300) -> String
    public static func postBudget(_ message: String?, mentionHandles: [String?], max: Int = 300) -> PostBudget
    public static func hostOf(_ uri: String) -> String
}

// Util/Social/Share/ShareText.swift
public enum ShareKind: String, Sendable, Codable { case log, challenge, invite }
public struct ShareSession: Sendable, Hashable { public var did: String?; public var handle: String? }
/// The `openBskyCompose` payload (data-map §2.19).
public struct SharePayload: Sendable, Hashable {
    public var kind: ShareKind; public var message: String; public var mentions: [Mention]?
    public var embed: ExternalEmbed?; public var link: String; public var ogImageUrl: String
    public var subject: String?; public var trackerUri: String?; public var visibility: String?
    public var omitted: [String]?; public var omittedAll: Bool?
}
public enum ShareEvent: String, Sendable { case log, goal, record, streak }
public struct ShareFigure: Sendable, Hashable { public var valueText = ""; public var period = ""; public var total = false; public var streak = 0
    public var streakUnit: String? = nil }        // "day" | "week" | "month" | "year" with a streak goal; anything else reads "day"
public struct SummaryAnswer: Sendable, Hashable { public var tracker: TrackerRef?; public var text: String; public var entries: [EntryRef] = [] }
public enum ShareText {
    public static var appName: String { AppWords.name }         // APP_NAME, "[App name]" until D-14 (01 §4.17)
    public static var tagline: String { AppWords.tagline }      // APP_TAGLINE, "Check in once or twice a day. Track anything."
    public static let groupsPath = "/friends/groups", boardPath = "/trackers/board"
    public static let summaryAnswerMax = 60
    public static let streakUnits: Set<String> = ["day", "week", "month", "year"]   // STREAK_UNITS
    public static func logPostText(trackerName: String?, kind: String?, valueText: String?, streak: Int?, streakUnit: String = "day", note: String?, custom: String?,
                                   includeStreak: Bool = true, event: ShareEvent = .log, period: String = "", total: Bool = false) -> String
    public static func logCardEmbed(link: String, trackerName: String?, event: ShareEvent = .log, valueText: String?, streak: Int?, streakUnit: String = "day",
                                    image: BlobRef? = nil, period: String = "", nameOnly: Bool = false) -> ExternalEmbed?
    public static func accountabilityPost(name: String?, substrate: String?, event: ShareEvent = .log, figure: ShareFigure = .init(),
                                          note: String? = nil, share: ShareConfig? = nil, handle: String? = nil, ref: String? = nil,
                                          to: String = "/", links: AppLinks) -> (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String)
    public static func challengeInviteText(challengeName: String?, unit: String?, goalType: String?) -> String   // legacy "league"
    public static func referralInviteText() -> String
    public static func inviteCardEmbed(link: String, handle: String?) -> ExternalEmbed?
    public static func widgetPostText(title: String?, valueText: String?, sublabel: String?) -> String
    public static func widgetCardEmbed(link: String, title: String?, valueText: String?, image: BlobRef? = nil) -> ExternalEmbed?
    public static func recordSharePath(_ uri: String?) -> String?
    public static func challengeSharePath(uri: String?) -> String
    public static func profileSharePath(_ s: ShareSession?) -> String
    public static func inSpace(space: String?, uri: String?) -> Bool
    public static func shareableTracker(_ t: TrackerRef?) -> Bool
    public static func cleanMentions(_ m: [ComposeMention?]) -> [Mention]
    public static func challengeInvitePayload(challenge: ChallengeRef?, value: ChallengeValue? = nil, mentions: [ComposeMention?] = [],
                                              session: ShareSession? = nil, to: String? = nil, links: AppLinks) -> SharePayload?
    public static func reportSharePayload(title: String?, widgetCount: Int = 0, session: ShareSession? = nil, to: String? = nil,
                                          dashboard: DashboardRef? = nil, links: AppLinks) -> SharePayload?
    public static func widgetSharePayload(heading: String?, headline: (value: String, unit: String?, sublabel: String?)?,
                                          session: ShareSession? = nil, to: String? = nil, tracker: TrackerRef? = nil, links: AppLinks) -> SharePayload?
    public static func shareableAnswer(_ a: SummaryAnswer?) -> Bool
    public static func fitPostLines(head: String = "", lines: [String], tail: String = "") -> String
    public static func checkinSummaryPayload(name: String = "Check-in", dateLabel: String = "", answers: [SummaryAnswer],
                                             streak: String = "", session: ShareSession? = nil, to: String? = nil, links: AppLinks) -> SharePayload?
    public static func referralInvitePayload(session: ShareSession?, to: String = "/", links: AppLinks) -> SharePayload?
}

// Util/Social/Share/ShareCompose.swift
public enum MentionStatus: String, Sendable { case ok, finding, missing }
public struct ComposeMention: Sendable, Hashable { public var did: String?; public var handle: String?; public var displayName: String?; public var status: MentionStatus? }
public struct DraftBudget: Sendable, Hashable { public var used: Int; public var left: Int; public var max: Int; public var over: Int }
public enum ComposeBlockerKind: String, Sendable { case space, signedOut = "signed-out", offline, empty, over }
public struct ComposeBlocker: Sendable, Hashable { public var kind: ComposeBlockerKind; public var text: String }
public enum ShareCompose {
    public static func bskyPostUrl(_ uri: String?, handle: String?) -> String?
    public static func isComposable(_ p: SharePayload?) -> Bool
    public static func namesSpace(_ p: SharePayload?) -> Bool
    public static func payloadPlace(_ p: SharePayload?) -> String?        // Groups.placesWords: "a private group" | "a group" | "your private space" | both joined by " or " | nil
    public static func spaceRefusedToast(_ p: SharePayload?) -> String?
    public static func postableMentions(_ m: [ComposeMention]) -> [ComposeMention]
    public static func draftBudget(_ message: String?, mentions: [ComposeMention], max: Int = 300) -> DraftBudget
    public static func budgetWords(_ b: DraftBudget?, mentions: [ComposeMention]) -> String?
    public static func shortDid(_ did: String?) -> String
    public static func mentionName(_ m: ComposeMention?) -> String
    public static func mentionWords(_ m: ComposeMention?) -> (text: String, remove: String)
    public static func overWords(_ b: DraftBudget?, mentions: [ComposeMention]) -> String?
    public static func composeBlocker(payload: SharePayload?, message: String?, mentions: [ComposeMention] = [],
                                      online: Bool = true, signedIn: Bool = true) -> ComposeBlocker?
    public static func blockerAnnouncement(_ b: ComposeBlocker?) -> String
    public static func offProfileName(_ t: TrackerRef?, visibility: String? = nil) -> String?
    public static func composerPrivacy(payload: SharePayload?, mentions: [ComposeMention] = [], offProfile: String? = nil) -> String
    public static func firstRunLine(_ name: String?) -> String
    public static func notNowWords(_ name: String?) -> String
    public static func autoShareWords(enabled: Bool = false, offProfile: Bool = false) -> String
    public static func copiedWords(_ p: SharePayload?) -> String
    public static func draftChanged(_ p: SharePayload?, message: String?, mentions: [ComposeMention]) -> Bool
}

// Util/Social/Share/ShareBoard.swift
public enum ShareBoard {
    /// shareBoard.js's own TAGLINE: the old words, not AppWords.tagline (2.18).
    public static let tagline = "Track your habits and goals on the AT Protocol."
    public static func chartShareable(_ w: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef],
                                      now: Date, cal: JSCalendar, locale: Locale) -> Bool
    public static func chartLine(_ w: WidgetRef, tracker: TrackerRef, entries: [EntryRef],
                                 now: Date, cal: JSCalendar, locale: Locale) -> String
    public static func chartSharePayload(widget: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef], session: ShareSession?,
                                         now: Date, cal: JSCalendar, locale: Locale, links: AppLinks) -> SharePayload?
    public static func boardSharePayload(dashboard: DashboardRef?, widgets: [WidgetRef], trackers: [TrackerRef],
                                         entriesByTracker: [String: [EntryRef]], session: ShareSession?,
                                         now: Date, cal: JSCalendar, locale: Locale, links: AppLinks) -> SharePayload?
}
```

`ShareBoard` calls 05's `Dashboard` helpers (`Util/Boards/Dashboard.swift`:
`widgetTile` with the same `now`, `cal` and `locale`, `boardCharts`,
`boardName`) rather than re-deriving tiles. The caller passes the `now` the
board was drawn with (the web's "pass the `now` the tile drew with"), so a
post says what the tile showed; per C-31 none of the three has a default.
Until this spec's 2026-10-31 refresh these took a `Dashboard` instance constructed with `now`;
the web added `now` to every function (`shareBoard.js`), which makes the
parameters explicit and settles cross-spec conflict 4.

```swift
// Util/Social/Share/ShareLog.swift
public enum ShareLog {
    public static func goalPeriodWords(_ g: Goal?) -> String
    public static func logShareFigure(_ t: TrackerRef?, entries: [EntryRef], valueScaled: Int? = nil, now: Date,
                                      engine: GoalEngine, metrics: Metrics, locale: Locale = .current, cal: JSCalendar = .current) -> ShareFigure
}

// Util/Social/Share/ShareTriggers.swift
public struct TriggerOption: Sendable, Hashable { public var value: ShareTrigger; public var label: String }
public enum ShareTriggers {
    public static let streak: [TriggerOption], reach: [TriggerOption], number: [TriggerOption], list: [TriggerOption]
    public static let project: [TriggerOption], time: [TriggerOption], timeStreak: [TriggerOption], timeReach: [TriggerOption]
    public static let streakMilestonesNote = "At 7, 30, 100 days…"
    public static func triggersFor(_ t: TrackerRef?) -> [TriggerOption]
    public static func triggerFor(_ t: TrackerRef?) -> ShareTrigger
    public static func clampEvery(_ n: Double?) -> Int
    public static func shareUnitWords(_ substrate: String?) -> (one: String, many: String)
    public static func everyText(_ n: Int, substrate: String?) -> String
}

// Util/Social/Share/OG.swift
public struct AppLinks: Sendable, Hashable {
    public var origin: String                         // AppConfig.webAppOrigin, trailing "/" stripped; "" when unset
    public init(origin: String?)
    public func ogImageURL(_ params: [(String, String?)]) -> String       // "<origin>/api/og?<qs>"
    public func shareURL(_ params: [(String, String?)], ref: String?) -> String    // "<origin>/s?<qs>&ref=<ref minus @>"
    public func buildAppLink(ref: String?, path: String = "/", params: [(String, String?)] = []) -> String
}
public enum OGKind: String, Sendable { case log, goal, record, streak, challenge, referral, profile }
```

### 3.11 Permalinks

```swift
// Util/Routing/Permalinks.swift
public struct SpaceAddress: Sendable, Hashable, Codable { public var authority: String; public var type: String; public var skey: String }
public struct SplitURI: Sendable, Hashable { public var did: String; public var collection: String; public var rkey: String; public var space: SpaceAddress? }
public enum RecordRoute: Sendable, Hashable {
    case profile(actor: String, tab: String?)                                                    // raw tab string (legacy names kept)
    case record(actor: String, nsid: String, rkey: String, space: SpaceAddress?, suffix: String?)
    case recordEdit(actor: String, nsid: String, rkey: String, space: SpaceAddress?, section: String?)
}
public enum ComposerKind: String, Sendable { case formComposer, timeEntry, scorecard, logComposer }
public enum Permalinks {
    public static let profileTabs: Set<String> = ["trackers", "check-ins", "badges", "followers", "following", "activity", "people", "checkins"]
    public static func splitAtUri(_ uri: String?) -> SplitURI?
    public static func recordUri(actor: String, nsid: String, rkey: String, space: SpaceAddress? = nil) -> String
    public static func recordPath(forUri uri: String?, suffix: String? = nil) -> String?
    /// nil for a malformed escape in a segment it decodes (URIComponent.decode), never a crash.
    public static func parseRecordRoute(_ pathname: String?) -> RecordRoute?
    /// your profile's editor in any case and escaped (/profile/Edit, /profile/%45dit), as the router matches it.
    public static func isFlowPath(_ pathname: String?, firstRun: Bool = false, busy: Bool = false) -> Bool
    public static func composer(forCollection nsid: String?) -> ComposerKind?
}
```

The app's router must match `/profile/edit` the same way (any case,
percent-decoded) so `isFlowPath` and the route agree; the web's
`app/nav.js#tabForPath` sends an undecodable actor to Friends and
`/profile/Edit` to You (11 §2.2 owns the route table).

---
## 4. Port order and dependencies

| Step | Files | Needs (this file / other specs) | Unblocks |
|---|---|---|---|
| 1 | `JSText`, `JSLocaleNumber`, `FormURLEncoding` / `URIComponent` | 01 `jsNumberString`, 04 `formatNum` | every module below |
| 2 | `RichText`, `AppLinks` (`OG.swift`) | 1 | `PostService.sendComposedPost` (03), every share payload |
| 3 | `Engagement` extension, `Moderation`, `Notifications`, `EffectiveProfile` | 1, 01 enums, 04 `DateWords`, 05 `OwnRecordsState` | cards, thread, report sheet, You, Follow |
| 4 | `Permalinks` | 01 `SpaceURI`, `TrackerCollection` | router, Universal Links, share paths |
| 5 | `FeedItem` (+ `buildFeed`, `FeedWords`) | 1, 01 lenses, 04 `formatReading`, `formatDurationPadded`, `GameModel.resultWord` | `FeedService.enrichEntries` (03) must produce this type |
| 6 | `Challenge` (`challenge.js`) | 01 lenses, 04 `GoalEngine`, `Rollup` | Groups, FriendsGroups, store `challengeSelfProgress`, `joinChallengeByClone` |
| 7 | `ChallengeReadings`, `Groups` (+ `GroupsJoin`, `GroupsDraft`), `ChallengeEdit`, `GroupsNotes` | 4 (none), 6, 04 `JSCalendar`, `DateWords`, `Scale`; 12 `TrackerDraft.buildFields` (closure); nothing from 05 | Groups screen, challenge page, New challenge, Home rail (05 `HomeModel.rankLine` over `gapWords`), intents |
| 8 | `FriendsOccurrences`, `FriendsFeed` | 5, 3, 04 `CheckinModel`, `DatasetSchema.fieldDisplay`, `TrackerLabels`, 05 `OwnRecordsState` | Friends feed, activity page |
| 9 | `FriendsProfile`, `FriendsGroups`, `FriendsBluesky` | 5, 6, 7, 04 `Dates.weekWindow`, `Leveling`, `LevelWords`, `CheckinModel.streak` | profile, Discover, groups strip |
| 10 | `SpacesCreate`, `SpacesView` | 7 (`fmtFor`, `rankOrder`, `togetherWords`, `boardNote`, `ordinal`), 12 `TrackerDraft.clampText` | `SpaceStore.createGroupSteps` (02), Settings spaces, group board |
| 11 | `ShareText`, `ShareCompose`, `ShareTriggers`, `ShareLog`, `ShareBoard` | 2, 6 (`rankDescriptor`), 01 `AppWords`, 04 `GoalEngine`, `Metrics`, `Analytics`; 05 `Dashboard` | composer, auto-share (02 `maybeAutoShare`), invites, board share |
| 12 | `Referrals` | 04 `Leveling.badges`, 03 `ReferralService.tiers`, 13 `YouSettings.badgeLook` | Invites page, referral prompt |

Within a step the files are independent. Port each with its tests from section
5 before the next step: steps 3, 5, 6 and 11 hold the privacy gates (fact 14).

The store (02) calls: `Challenge.progress`, `Challenge.compatibleTrackers`,
`Challenge.buildTemplate`, `ShareLog.logShareFigure`, `ShareText.accountabilityPost`,
`ShareTriggers.triggerFor`, `SpacesCreate.runGroupSteps`,
`FriendsFeed.decorateOwnItem`. The services (03) build `FeedItem` and call
`RichText.buildRichText` / `clampPostText`. The App Intents (21) reuse
`Groups.standingFor`, `Groups.rowLine(…).words` and `FeedWords.entryText` for spoken
answers; Foundation Models (22) must route any generated share text through
`ShareCompose.composeBlocker` and the `ShareText` gates, never around them.

---

## 5. Test vectors

### 5.0 Environment and fixtures

- Every suite: `cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)`;
  `locale = Locale(identifier: "en_US")` unless the group says **en-GB**
  (`Locale(identifier: "en_GB")`); `words = DateWords(locale:, timeZone:)`;
  `links = AppLinks(origin: nil)` (origin `""`, so links read `/s?…`).
- Where a vector feeds a JS string or junk to a parameter Swift types as a
  number (`amountText("x", …)`, `joinedCount("x")`, `membersText("2")`,
  `clampEvery("12")`, `metricOf(scale "9")`, `ordinal("x")`), the Swift test
  passes `jsNumber(thatString)` (01-model: `"12"` → 12, `"x"` → NaN) and the
  function must read NaN exactly as the JS reads it (`Number(x) || 0` → 0,
  `Number.isFinite` → false); `undefined` is `nil`. Each function's 2.x
  entry says which.
- `NOW_SOCIAL` = `cal.make(2026, 9, 18, 20, 12)` (Sunday 18 October 2026 20:12
  London) for `check-social-models` groups; `NOW_FRIENDS` = `20:20` the same day
  (`ARTBOARD_NOW = '2026-10-18T20:20'`) for `check-friends`, `check-groups`,
  `check-sharing`, `check-spaces`.
- **Artboard fixture**: export `buildFixture(PREVIEW_DID, new Date(ARTBOARD_NOW)).snapshot`
  (and the `{ variant: 'dashboards' }` and `buildSpaceFixture` outputs) from
  `scripts/preview/fixture.mjs` as JSON test resources once (02-store §5.21
  does the same), decoded into `StoreSnapshot`. `PREVIEW_DID = 'did:plc:preview7harness7fixturez'`.
  The values the vectors below lean on, restated so most tests need no fixture:

```
autumn  = at://did:plc:preview7harness7fixturez/to.atpota.tracker.challenge/3mwkx7bkl22k2
          { name: 'Autumn kilometres', description: 'Most km in October.', substrate: 'number',
            goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' },
            template: { inputMethod: 'value', unit: 'km', scale: 1 },
            startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z', visibility: 'public' }
reading = …/to.atpota.tracker.challenge/3mwigqe3t22k2
          { name: 'Read every day', description: '20 minutes a day in October.', substrate: 'time',
            goal: { type: 'streak', cadence: { frequency: 'daily' } },
            template: { inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'] },
            startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z', visibility: 'public' }
november = at://did:plc:someone/to.atpota.tracker.challenge/3nov
          { ...autumn.value, name: '100 km in November', goal: { ...autumn.goal, targetValue: 1000 },
            startDate: '2026-11-01T12:00:00.000Z', endDate: '2026-11-30T12:00:00.000Z' }
Run     = at://did:plc:preview7harness7fixturez/to.atpota.tracker.number/3mr2t7k2s22k2
          { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', icon: '🏃',
            goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200,
                    period: 'week', scope: 'current', cadence: { frequency: 'weekly' } }, visibility: 'public' }
Water   = { inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate',
            goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } } }
check-ins: morning 'Morning' [Meditate, Weight]; evening 'Evening' [Water, Stretch, Mood, Run, Strength, Garden log]; mood-sample 'Mood' [Mood]
colours/visibility: Meditate moss, Stretch moss, Strength kraft (dataset), Reading mustard (time), Weight none,
                    Garden log mustard (list), Run brick, Mood plum UNLISTED, Water slate, Kitchen reno kraft (project, 9 steps, 5 manual done)
```

- **Social fixture** (`check-social-models.mjs`, inline, `NS = to.atpota.tracker`,
  `DID = did:plc:alex`, `MIRA = did:plc:mira`, `SPACE = at://did:plc:alex/space/to.atpota.tracker.personal/self`,
  `GROUP = at://did:plc:alex/space/to.atpota.tracker.group/3kgroup`):
  tracker `T(substrate, rkey, value, { space })` → `{ substrate, uri: at://did:plc:alex/<NS>.<substrate>/<rkey>`
  (space form `<space>/did:plc:alex/<NS>.<substrate>/<rkey>`), `rkey`, `space?`,
  `value: { $type, visibility: 'public', createdAt: '2026-09-01T08:00:00.000Z', ...value } }`;
  entry `E(t, rkey, value)` → `{ uri: at://did:plc:alex/<NS>.entry/<rkey>` (space form likewise),
  `rkey, value: { $type, tracker: t.uri, trackerKind: t.substrate, visibility: t.value.visibility, ...value } }`;
  `at(day, hh, mm)` = local `2026-10-<day> hh:mm` as ISO (UTC).

```
run     T('number','run',  { name:'Run', inputMethod:'value', unit:'km', scale:1, color:'brick',
                             goal:{ type:'reach', aggregation:'sum', targetValue:2000, period:'week' } })
water   T('number','water',{ name:'Water', inputMethod:'counter', unit:'glasses', scale:0, color:'slate' })
stretch T('number','stretch',{ name:'Stretch', inputMethod:'toggle', scale:0 })
mood    T('number','mood', { name:'Mood', inputMethod:'rating', scale:0, rating:{min:1,max:5}, visibility:'unlisted' })
read    T('time','read',   { name:'Reading', inputMethod:'clock', categories:['Papers','Novel'], color:'plum' })
garden  T('list','garden', { name:'Garden log', inputMethod:'note' })
lifts   T('dataset','lifts',{ name:'Lifts', inputMethod:'form', fields:[{key:'exercise',label:'Exercise',type:'text'},
                             {key:'reps',label:'Reps',type:'number',scale:0}], rollups:[{key:'volume',label:'Volume',expr:'reps * 2'}] })
shed    T('project','shed',{ name:'Shed', milestones:[{id:'m1',title:'Pour the base',done:true,doneAt:at(17,15,0),order:0},{id:'m2',title:'Walls',order:1}] })
secret  T('number','secret',{ name:'Secret', inputMethod:'value', unit:'mg', scale:0 }, { space: SPACE })
entries:
  run:     r1 {date:'2026-10-17', value:84, createdAt:at(17,7,40)}; r2 {'2026-10-18', 59, at(18,7,40), note:'Canal loop'};
           r3 {'2026-10-16', 50, at(16,7,40), visibility:'unlisted'}; r4 {'2026-10-10', 30, at(10,7,40), backfill:true}
  water:   w1 {'2026-10-18', 6, at(18,12,0)}
  stretch: s1 {'2026-10-18', 1, at(18,8,0)}; s2 {'2026-10-17', 0, at(17,8,0)}
  mood:    m1 {'2026-10-18', 4, at(18,20,0)}
  read:    t1 {'2026-10-18', 3960, startedAt:at(18,18,0), endedAt:at(18,19,6), choice:'Papers', createdAt:at(18,19,6)};
           t2 {'2026-10-17', 2520, at(17,21,0)…at(17,21,42), choice:'Novel', createdAt:at(17,21,42)}
  garden:  g1 {'2026-10-18', 1, title:'Beds', note:'Canal loop, finally dry', at(18,16,0)}; g2 {'2026-10-15', 1, note:'Mulched', at(15,16,0)};
           g3 {'2026-10-14', 1, at(14,16,0)}
  lifts:   l1 {'2026-10-17', fields:[{key:'exercise',text:'Squat'},{key:'reps',value:5}], note:'Felt good', at(17,18,0)}
  secret:  x1 {'2026-10-18', 3, at(18,9,0)}
trackers order: run, water, stretch, mood, read, garden, lifts, shed, secret
```

### 5.1 Core primitives (`JSTextTests`, `JSLocaleNumberTests`, `FormURLEncodingTests`)

- `JSText.collapseWS("  a \u{00A0}\u{3000} b\n")` → `" a b "`; `trim` of it → `"a b"`.
- `JSText.trim("\u{FEFF}x\u{0085}")` → `"x\u{0085}"` (U+0085 is not JS whitespace; U+FEFF is).
- `utf16Count("🏃🏽‍♀️")` → 7; `scalars("🏃🏽‍♀️").count` → 5; `"🏃🏽‍♀️".count` (Characters) → 1; `RichText.utf8Len("🏃🏽‍♀️")` → 17;
  `utf8Len("é")` → 2; `utf8Len("’")` → 3; `utf8Len(nil)` → 0.
- `utf16Prefix("a😀b", 2)` → `"a"` (the cut splits the pair; the high surrogate is dropped).
- `JSLocaleNumber.fixed(1.005, digits: 2, en_US)` → `"1.01"`; `2.345` → `"2.35"`; `0.125` → `"0.13"`;
  `-0.004` → `"-0.00"`; `1234567 / 100` (12345.67) → `"12,345.67"`.
- (Moved to 04's `JSFormatTests`, 00 §5: `formatNum(2000.5)` → `"2,000.5"`; `1234.56789` → `"1,234.568"`.)
- `FormURLEncoding.encode("a b+c/d?e=f&g~h*i-j_k.l!m'n(o)p")` → `"a+b%2Bc%2Fd%3Fe%3Df%26g%7Eh*i-j_k.l%21m%27n%28o%29p"`.
- `FormURLEncoding.encode("🏃 é ’")` → `"%F0%9F%8F%83+%C3%A9+%E2%80%99"`.
- `FormURLEncoding.query([("kind","log"),("title","Run · km & “x”"),("value","0"),("subtitle",""),("handle",nil),("unit",nil)])`
  → `"kind=log&title=Run+%C2%B7+km+%26+%E2%80%9Cx%E2%80%9D&value=0"`.
- `URIComponent.encode("did:plc:preview7harness7fixturez")` → `"did%3Aplc%3Apreview7harness7fixturez"`;
  `URIComponent.decode("a%3Ab")` → `"a:b"`; `decode("%E0%A4%A")` → nil.

### 5.2 Rich text (`RichTextTests`; check-social-models "richtext", check-sharing "postService")

- `buildRichText([.plain("Hi "), .rich(text: "@mira.test", mention: "did:plc:mira"), .plain(" 🏃🏽‍♀️ "), .rich(text: "link", link: "https://x.test"), .plain(" "), .rich(text: "#Run", tag: "#Run"), .plain(""), nil, .rich(text: "")])` →
  text `"Hi @mira.test 🏃🏽‍♀️ link #Run"`, facets
  `[{3,13, mention did:plc:mira}, {32,36, link https://x.test}, {37,41, tag "Run"}]`.
- `buildRichText([.plain("a"), .plain("b")])` → `{ text: "ab" }` with **no** `facets` key.
- One segment with mention, link and tag → one facet `[0,1)` with features in the order mention, link, tag.
- Composed post: segments `[.plain("Run 🏃🏽‍♀️ go\n\n"), .rich(text: "@mira.test", mention: "did:plc:mira"), .plain(" "), .rich(text: "@jonas.test", mention: "did:plc:jonas")]`
  → text `"Run 🏃🏽‍♀️ go\n\n@mira.test @jonas.test"`, facets `[26,36)` and `[37,48)`; decoding
  `utf8[26..<36]` gives `"@mira.test"`, `utf8[37..<48]` gives `"@jonas.test"`.
- Empty body with mentions: `[.plain(""), .rich(text: "@a.b", mention: "did:a")]` → text `"@a.b"`, facet `[0,4)`.
- `clampPostText(String(repeating: "x", count: 301))` → 300 scalars ending `…` (299 `x` + `…`).
- `clampPostText((0..<80).map { "word\($0)" }.joined(separator: " "))` → `"word0 word1 … word43…"`, 298 scalars
  (the cut at the last space after `word43`).
- `clampPostText(String(repeating: "😀", count: 305))` → 300 scalars (299 emoji + `…`).
- `clampPostText(String(repeating: "a ", count: 200), max: 10)` → `"a a a a…"`.
- **UTF-16 cut**: `clampPostText(String(repeating: "😀", count: 150) + " " + String(repeating: "x", count: 200))`
  → 150 `😀` + `…` (151 scalars): `lastIndexOf(' ')` is UTF-16 offset 300 > 180, so the cut is at the space.
- `postBudget("Hello", [])` → `{5, 295, 300}`; `postBudget("Hello", ["mira.bsky.social"])` → `{25, 275, 300}`;
  `postBudget("Hello", ["a.b", "cc.dd"])` → `{19, 281, 300}`; `postBudget("", ["x"])` → `{5, 295, 300}`;
  `postBudget("👍🏽", [])` → used 2; `postBudget(String(repeating: "x", count: 320), [])` → left 0; `postBudget(nil, [])` → used 0.
- `externalEmbed(uri: "https://x", title: 305 × "t", description: nil)` → title of 300 `t`, description `""`, no thumb;
  `externalEmbed(uri: "", …)` → nil.
- `hostOf("https://bsky.app/profile/x?ref=1")` → `"bsky.app"`; `hostOf("https://Example.TEST:8080/a")` → `"example.test:8080"`;
  `hostOf("mailto:x@y")` → `""`; `hostOf("not a url")` → `"not a url"`; `hostOf("")` → `""`.
- Post service (03): `sendComposedPost` with a message the budget accepts exactly
  (`300 - (9 + 2) - 2` = 287 `y`, mention `mira.test`) posts it whole (no `…`), total ≤ 300 scalars.

### 5.3 Links (`OGTests`)

- `links.shareURL([("kind","challenge"),("title","Autumn kilometres"),("to","/profile/did:plc:mira/to.atpota.tracker.challenge/c1")], ref: "@alex.test")`
  → `"/s?kind=challenge&title=Autumn+kilometres&to=%2Fprofile%2Fdid%3Aplc%3Amira%2Fto.atpota.tracker.challenge%2Fc1&ref=alex.test"`.
- `links.ogImageURL([("kind","log"),("title","B"),("subtitle","1 chart"),("handle",nil)])` → `"/api/og?kind=log&title=B&subtitle=1+chart"`.
- `AppLinks(origin: "https://app.test/").shareURL([("title","x")], ref: nil)` → `"https://app.test/s?title=x"`.
- `buildAppLink(ref: "@alex", path: "invite", params: [("c","at://x"),("e","")])` → `"/invite?ref=alex&c=at%3A%2F%2Fx"`.

### 5.4 Engagement (`EngagementTests`; check-social-models, check-moderation, computed)

- The truth table of 2.10, all 49 cells, owner `did:o`, viewer `did:v`.
- `canEngage` with `rel: nil` for `[everyone, followers, following, mutuals, nobody, "bogus", nil]` →
  `[true, false, false, false, false, true, true]`; the same list signed out (viewer nil, `""`) → all `false`,
  also with `rel {viewerFollowsOwner true, ownerFollowsViewer true}`, and with owner nil too (never "the owner always can");
  viewer == owner → all `true`; owner nil, viewer `did:v` → `[true, false, false, false, false, true, true]`.
- `needsViewerEdge` for that list → `[false, true, false, true, false, false, false]`; `needsOwnerEdge` →
  `[false, false, true, true, false, false, false]`.
- `followsUnknown[.failed]` → `Likes and replies wait for who you follow, which couldn’t be loaded.`; `[.offline]` →
  `Likes and replies wait for who you follow, which loads when you’re back online.`; `[.known]`, `[.wait]` → nil.
  `followWaits[.failed]` → `Who you follow couldn’t be loaded.`; `[.offline]` → `Who you follow loads when you’re back online.`
- `blockedReason` for that list → `["", "Only followers can respond here.", "Only people the owner follows can respond here.", "Only mutuals can respond here.", "Responses are turned off here.", "", ""]`.
- `label` for that list → `["Everyone", "Followers", "People you follow", "Mutuals", "No one", "Everyone", "Everyone"]`.
- `effective(raw: nil)` → everyone; `effective(raw: "mutuals")` → mutuals; `effective(raw: "nope")` → everyone.
- `toSave("followers")` → followers; `toSave("")`, `toSave(nil)`, `toSave("whatever")` → everyone.
- `pickerOptions(default: "followers")` labels → `["Everyone", "Followers · your default", "People you follow", "Mutuals", "No one"]`;
  `default: nil` → first is `"Everyone · your default"`; `"bogus"` → exactly one label carries `your default`.
- No option label or help contains "comment"; the everyone help contains "reply"; the nobody help contains "new" and not "entirely".
- `likeCountWithLocal` (`ENTRY = at://did:plc:alex/to.atpota.tracker.entry/r2`, local likes `[subject ENTRY]`):
  `{likeCount 2, likedByMe false}` → `{true, 3}`; `{3, true}` → `{true, 3}`; `{3, true}` with no local likes → `{false, 2}`;
  `{0, true}` no likes → `{false, 0}`; `{likeCount 1}`, uri ENTRY passed separately → `{true, 2}`; all nil → `{false, 0}`.
  Before the store has read your likes (`indexed = {3, true}`, no local likes): `known: false` → `{true, 3}`;
  `known: false, unliked [ENTRY]` → `{false, 2}`; `known: false, unliked [ENTRY]` with local likes `[subject ENTRY]` → `{true, 3}`
  (liked again after it); computed: `known: true` → `{false, 2}`; `{2, false}` with `known: false` → `{false, 2}`;
  `known: false` and uri nil → `{false, 2}`.

### 5.5 Moderation (`ModerationTests`; check-moderation)

Fixtures: `MIRA = did:plc:miraokafor`, `ME = did:plc:alexrivera`; account
`{ account, MIRA, handle 'miraokafor.bsky.social', name 'Mira Okafor' }`; tracker
`{ tracker, MIRA, uri at://MIRA/to.atpota.tracker.number/3ktrk, collection, handle, name, label 'Morning run' }`;
entry `{ entry, MIRA, uri …/to.atpota.tracker.entry/3kabc, collection, name 'Mira Okafor', label 'Run 8.4 km' }`;
reply `{ comment, MIRA, uri …/to.atpota.tracker.comment/3kcom, collection, name 'Sam Lee', label 'Dry at last. Same loop tomorrow?' }`;
note = reply + `noun: 'note'`; challenge `{ challenge, MIRA, uri …/to.atpota.tracker.challenge/3kchl, collection, label 'Autumn kilometres' }`.

- `whoWords({handle '@miraokafor.bsky.social'})` → `@miraokafor.bsky.social`; `{name 'Mira Okafor'}` → `Mira Okafor`; `{}`/nil → `this account`.
- `personWords({name 'Mira Okafor', handle})` → `Mira Okafor`; `{handle '@miraokafor.bsky.social'}` → `@miraokafor.bsky.social`;
  `{name 'Someone', handle 'sam.bsky.social'}` → `@sam.bsky.social`; `{name '@sam.bsky.social'}` → `this account`; `{}` → `this account`.
- `blockWords(following: true)` →
  `You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them. They aren’t told, but blocks are public records, as on Bluesky.`;
  `following: false` (and the default) → without `, and you’ll stop following them`.
- `canReportTarget` true for each of the five by MIRA with viewer ME; false with `did: ME`; false for entry without uri,
  with `https://example.com`, type `post`, account without did; account with viewer nil → true.
- `reportSubject(account)` → `{account, MIRA}`; `(reply)` → `{comment, uri, MIRA, 'to.atpota.tracker.comment'}`;
  entry without collection → `collection: nil`; entry with `uri: nil` → nil.
- `reportTitle`: account → `Report Mira Okafor`; `{account, MIRA, handle}` → `Report @miraokafor.bsky.social`;
  `{account, MIRA}` → `Report this account`; tracker → `Report “Morning run”`; tracker without label, trackerName `Garden log` →
  `Report “Garden log”`; without either → `Report this tracker`; entry → `Report this check-in`; reply → `Report this reply`;
  note → `Report this note`; challenge → `Report this challenge`.
- `reportDetail`: account → `@miraokafor.bsky.social`; `{account, name only}` → `""`; `{account, handle only}` → `""`;
  tracker → `By Mira Okafor`; entry → `Run 8.4 km · Mira Okafor`; entry with handle instead of name →
  `Run 8.4 km · @miraokafor.bsky.social`; reply → `“Dry at last. Same loop tomorrow?” · Sam Lee`; challenge →
  `Autumn kilometres`; challenge with name `Ana Ruiz` → `Autumn kilometres · made by Ana Ruiz`;
  reply with label `This is a very long reply that keeps on going well past the length a single line can carry` →
  `“This is a very long reply that keeps on going well past…” · Sam Lee`.
- `snippet("short one")` → same; `snippet("one two three, four five six seven eight nine ten eleven twelve", 30)` →
  `"one two three, four five six…"`; 68 × `a` → 59 × `a` + `…`; `snippet("  a   b  ")` → `"a b"`; nil → `""`.
- `reportFailure(online: false)` → offline; code `not_configured` (503) → unavailable; 401 → signed-out; 500 → error;
  429 + `rate_limited` → rate-limited; a thrown fetch → error. `FAILURE_WORDS.unavailable` has no "server";
  `signed-out` contains "kept".
- `reportDraftKey(account)` → `report-draft:account:did:plc:miraokafor`; `(entry)` →
  `report-draft:entry:at://did:plc:miraokafor/to.atpota.tracker.entry/3kabc`; `{tracker, did 'd'}` → `report-draft:tracker:d`; nil → `""`.
- Every title, detail, failure word and block line: no U+2014, no `!`, first character in `[A-Z“@]`.

### 5.6 Notifications (`NotificationsTests`; check-social-models, NOW_SOCIAL)

Rows (CH = at://did:plc:mira/to.atpota.tracker.challenge/c1, ENTRY as 5.4):
`1 invite mira @mira.test CH record {name 'Autumn kilometres'} at(18,9,0)`; `2 join mira CH coll challenge at(18,8,30)`;
`3 follow mira @mira.test at(17,22,0)`; `4 like mira @mira.test ENTRY at(17,21,0)`;
`5 comment mira @mira.test ENTRY coll entry record {text 'Dry at last'} created_at at(15,10,0)`;
`6 referral did:plc:sam at(15,9,0)`; `7 mystery @sam.test run.uri coll number at(12,9,0)`;
`8 like @sam.test at(12,8,0)` (no subject); `9 invite record {}` (no times); `10 follow at(18,7,0)` (no actor).

- `text(1)` → `@mira.test invited you to “Autumn kilometres”`; `text(9)` → `Someone invited you to “a challenge”`;
  `text(2)` → `Someone joined your challenge`; `text(4)` → `@mira.test liked your entry`; `text(5)` →
  `@mira.test replied: Dry at last`; `text(7)` → `@sam.test sent you a notification`; `text(nil)` →
  `Someone sent you a notification`; `{comment}` → `Someone replied: `; `{referral, a}` → `@a joined through your invite`.
- `typeWord["like"]` → `Like`; `["comment"]` → `Reply`.
- `target(3)` → `.profile(did: MIRA, handle: "mira.test")`; `target(10)` → nil; `target(1)` → `.challenge(CH)`;
  `target(4)` → `.activity(ENTRY)`; `target(7)` → `.record(run.uri)`; `target(8)` → nil; `target(nil)` → nil;
  `{comment, subject at://x/to.atpota.tracker.entry/1}` (no collection) → `.record`; `{comment, at://x/y/1, coll entry}` →
  `.activity`; `{challenge_join, 'u'}` → `.challenge("u")`; `{referral, actor did:s}` → `.profile(did:s, nil)`.
- `clock(1)` → `09:00`; `clock(9)` → `""`; `time({})` → 0; `time({indexed_at: 'garbage'})` → NaN; `clock(garbage)` → `""`;
  `time(5)` → `Date.parse(at(15,10,0))`.
- `groupByDay(rows, NOW_SOCIAL)` keys → `["2026-10-18", "2026-10-17", "2026-10-15", "2026-10-12", "unknown"]`;
  labels `Today`, `Yesterday`, then the locale's long weekday-day-month (`Thursday, October 15` en-US;
  `Thursday 15 October` **en-GB**), …, `Earlier`; day 1 `count 3`, `countText "3 notifications"`, rows in order `[1, 2, 10]`;
  last group `countText "1 notification"`.
- `groupByDay` of `[18 Oct 09:00, 16 Oct 09:00, {}, {created_at 'nope'}, 17 Oct 23:30 local]` →
  `[("2026-10-18","Today",1), ("2026-10-17","Yesterday",1), ("2026-10-16","Friday, October 16",1), ("unknown","Earlier",2)]`.

### 5.7 Feed items (`FeedItemTests`; check-social-models "feedItem", social fixture, NOW_SOCIAL)

`byId` = `FeedItem.mine(trackers, entriesByTracker, did: DID, handle: "alex.test", now:, includeUnlisted: true)` keyed by `rkey ?? id`.

- `entryText`: r2 → `5.9 km`; w1 → `6 glasses`; s1 → `Done`; s2 → `Not done`; `{game, result win|loss|draw}` →
  `Won`/`Lost`/`Drew`; `{dataset, fields [{reps value 5}]}` → `A row`; t1 → `1h 06m`; t2 → `42m`; g1 → `Beds`;
  g2 → `Mulched`; g3 → `A note`; l1 → `Squat`; the milestone item → `Pour the base`; `{milestone}` → `Step done`;
  `{game}` → `A match`; `{project}` → `A step`; `{list, note: 40 × "x"}` → 26 UTF-16 units ending `…`.
- `detailText`: g1 → `Beds · Canal loop, finally dry`; l1 → `Felt good · Squat · 5`; t1 → `Papers`; r2 → `Canal loop`.
- `who({actorDid DID}, DID)` → `you`; `{actorHandle 'mira.test'}` → `@mira.test`; `{actorName 'Mira'}` → `Mira`; `{}` → `someone`.
- `track(t1)` → `Reading · Papers`; `track(g1)` → `Garden log`; `track({})` → `a tracker`.
- `clock(t1)` → `18:00`; `clock(r2)` → `07:40`; `clock({})` → `""`; `stamp(at(17,7,40))` → `Sat 07:40`; `stamp("nope")` → `""`.
- `engagementWord({2, 1})` → `2 likes · 1 reply`; `{1, 3}` → `1 like · 3 replies`; `{}` → `""`.
- `isTextPayload(g1)`, `(l1)` true, `(r2)` false; `isNotes(g1)`, `(milestone)`, `({game})` true, `(t1)`, `(r2)` false.
- `mine(…, includeUnlisted: true)` never contains `r4` (backfill), contains `r3`, `m1`, `x1`.
  Default (public only) excludes `r3` (unlisted entry), `m1` (unlisted tracker), `x1` (space tracker marked public) and nothing else.
  Every item `mine`, `actorDid DID`, `actorHandle "alex.test"`. With `totalOf = { t, e, d, _ in "\(e.count) for \(t.value.name) on \(d)" }`:
  r2's `total` → `4 for Run on 2026-10-18`. Without `totalOf` → `total ""`. `from: "2026-10-17", to: "2026-10-17"` →
  only `r1, s2, t2, l1` and milestone ids (`…-ms-…`).
- `running(RunningClock(trackerUri: read.uri, startedAt: at(18,19,30), category: "Novel"), trackers, now: NOW_SOCIAL, did: DID)` →
  `live`, `value 2520`, `total "42m today"`, `date "2026-10-18"`, `id "<read.uri>:live"`; nil clock → nil;
  unknown tracker → nil.
- `fromRecords(entryURI: at://did:plc:mira/to.atpota.tracker.entry/3kabc, entry {tracker at://did:plc:mira/to.atpota.tracker.number/run, trackerKind number, date 2026-10-18, value 84, note 'Canal loop', createdAt at(18,20,12)}, tracker {name Run, inputMethod value, unit km, scale 1, color moss, engagement followers}, profile {handle mira.test, displayName 'Mira Okafor', avatar https://x/a.jpg})` →
  `actorDid MIRA, rkey "3kabc", id == uri == entryURI, actorName "Mira Okafor", actorHandle "mira.test", actorAvatar "https://x/a.jpg",
  name Run, unit km, scale 1, color moss, engagement followers, inputMethod value`, `entryText` → `8.4 km`, `type entry`, `substrate number`.
  With no tracker and no profile, `did: "did:plc:other", rkey: "r"` → `name "a tracker"`, handle/name nil, inputMethod nil,
  actorDid `did:plc:other`, rkey `r`. No entry → nil.
- `entries(from: [it (fields nil), {uri …/3kdef, trackerUri: track.uri (nil), date 2026-10-17, value 50}, {uri at://x/y/z}])` →
  one key `at://did:plc:mira/to.atpota.tracker.number/run` with one entry
  `{ rkey "3kabc", value { date "2026-10-18", value 84, createdAt at(18,20,12), note "Canal loop", title "", choice "" } }` (no `fields` key).
- `tracker(fromRow: {uri at://a/b/c, kind time, record {name R}})` → `{uri, substrate time, value {name R}}`; `{}` → nil.
- `buildFeed` (one tracker, entries with createdAt `…T07:40:00.000Z` and one without): the one without sorts by its
  `"<date>T12:00:00"` string, days newest first.

### 5.8 Friends feed (`FriendsFeedTests`; check-friends, NOW_FRIENDS)

Row builder (AppView row as `enrichEntries` shapes it): `row(person, name, color, substrate = number, inputMethod = value, value, unit = "", scale = 0, note = "", at, engagement = nil, choice, title, fields, fieldSchema, trackerUri)`
with `uri = at://<did>/to.atpota.tracker.entry/3k<seq padded to 11>`, `trackerUri` default
`at://<did>/<collection>/<name lowercased, non-word removed>`, `date = at.prefix(10)`, `createdAt = indexedAt = at`
(local strings like `2026-10-18T20:05:00`), counts 0/false/0. People: `mira` (`did:plc:mira7okafor7fixturez`), `jonas`.

```
miraEvening = [Run brick 84 scale 1 km note 'Canal loop, finally dry.' 20:05,
               Water slate counter 8 glasses 20:08, Meditate moss toggle 1 20:10, Reading plum time clock 2400 20:12]
miraMorning = [Stretch moss toggle 1 07:40]
jonasMorning = [Run brick 120 scale 1 km 07:30, Sleep '' time 24600 07:35, Stretch moss toggle 1 07:40, Pushups kraft toggle 0 07:41]
cards = clusterItems(miraEvening + jonasMorning + miraMorning)
```

- `whenWords`: `20:12` today → `20:12`; `2026-10-17 21:02` → `Yesterday 21:02`; `2026-10-15 07:40` → `Thu 07:40`;
  `2026-10-02 09:05` → `2 Oct 09:05`; `2025-12-30 09:05` → `30 Dec 2025 09:05`; NaN → `""`;
  `2026-10-12 09:05` → `Mon 09:05`; `2026-10-11 09:05` → `11 Oct 09:05`; future `2026-10-19 09:05` → `19 Oct 09:05`.
- `checkinWords("Evening")` → `Evening check-in`; `"Sunday check-in"` → same; `""` → `Check-in`.
- `amountText(120, 1, "km")` → `12.0 km`; `(84, 1, "km")` → `8.4 km`; `(8, 0, "glasses")` → `8 glasses`; `(715, 1, "")` → `71.5`;
  `(1234567, 2, "km")` → `12,345.67 km`; `(5, 3, "")` → `0.01`; `(12345, 0, "")` → `12,345`; `("x", 1, "km")` → `0.0 km`; `(15, 9, "")` → `0.00`.
- `itemReading`: value 84 scale 1 km → `8.4 km`; counter 8 target 8 → `8 of 8`; counter 6 glasses → `6 glasses`;
  toggle 1 → `""`; toggle 0 → nil; rating 4 → `Good`; rating 2 labels `[Bad, Fine, Grand]` min 1 → `Fine`;
  rating 0 labels `[Zero, One]` min 0 → `Zero`; time 2400 → `40m`; time 4200 → `1h 10m`; list note only → `""`;
  list choice `Weeded` → `Weeded`; dataset → `""`; game win → `Won`; rating 7 scale 0 → `7`; rating 3 scale 1 → `0.3`;
  counter 1500 target 2000.5 ml → `1,500 of 2,000.5`; number value `"abc"` → `""`; milestone → `A step`;
  project title Walls → `Walls`; game result `x` → `""`; toggle 2 → `""`.
- `itemNote({number, note '  Canal loop, finally dry. '})` → `Canal loop, finally dry.`; `{list, title 'Bed three', note 'Garlic in.'}` →
  `Bed three · Garlic in.`; dataset with schema `[exercise text, sets number, weight number kg scale 1]` and fields
  `[Squat, 5, 800]` → `Squat · 5 · 80 kg`; without a schema → `""`.
- `rowWords([exercise, sets, reps, weight kg s1], [Bench, 5, 5, 525])` → `Bench · 5 × 5 · 52.5 kg`.
- `dailyTarget(Water)` → 8; `(Run)` → nil; `(Mood)` → nil; `{reach, targetValue 80, scale 1}` → 8;
  `{reach, 80, period week}` → nil; `{reach, sum, period day, 8}` → 8; `{reach, sum, 8}` → nil; `{decrease}` → nil;
  `{targetValue 0}` → nil; `{mean}` → nil.
- `cards.count` → 3. Card 0 is Mira's evening: `cardWords.meta` → `20:12`; chips →
  `["Run 8.4 km", "Water 8 glasses", "Meditate", "Reading 40m"]`, colours `["brick", "slate", "moss", "plum"]`;
  notes → `[{ id: "<miraEvening[0].id>-note", tracker: "Run", color: "brick", text: "Canal loop, finally dry." }]`;
  `lead.uri == miraEvening[0].uri`.
- Mira has two cards; the second's meta → `Stretch · 07:40`. Jonas's chips → `["Run 12.0 km", "Sleep 6h 50m", "Stretch"]`
  (the Pushups miss is hidden), Sleep's colour `grey`.
- A card of only `Pushups 0` → `shown false`. Jonas `Reading 600 at 2026-10-17T23:50` and `Water 2 at 2026-10-18T00:10` → 2 cards.
  Two `Guitar` sessions (same trackerUri `at://j/time/g`, 1200 at 18:00 and 1500 at 18:40) → 1 card, chips `["Guitar 45m"]`.
- Leads: `page1 = clusterItems(miraEvening[2...])`; `clusterItems(miraEvening, leads: Set(page1.map { $0.lead.uri }))` →
  same `id` and lead as `page1[0]`, 4 items; a fresh `clusterItems(miraEvening)` leads with `miraEvening[0]`.
- Likes over Mira's evening with counts `[3, 0, 0, 1]`, `likedByMe` on item 0, local likes `[item 0]`:
  `cardLikes` → `{true, 4, [item0]}`; no local likes → `{false, 3, []}`; local likes items 0 and 3 → `(true, 5, 2 uris)`.
- Likes before the store has read yours: counts `[3, 0, 0, 0]`, `likedByMe` on item 0, no local likes:
  `cardLikes(known: false)` → `{true, 3, [item0]}` (the AppView's like is yours, counted once); `known: true` → `{false, 2, []}`;
  `known: false, unliked [item0]` → `{false, 2, []}`. The cold card (no counts) with
  `cardFigures(likesKnown: false, thread {loaded, liked true, likeCount 3, replies 1})` → liked `true`, likedUris `[lead.uri]`,
  likes `3` (the open thread presses the like it read).
- `cardFigures` (comments `[2, 0, 0, 0]`, local like item 0): `known: false` → likes/replies nil, liked true;
  default → `likes 4, replies 2`; `threadCount: 3` → replies 3; thread loaded `{likeCount 5, replies 4}` → `[6, 4]`;
  thread not loaded → likes 4.
- Activity page parity: rows with likes `[2, 1, 0, 3]`, comments `[1, 0, 0, 0]`; the cold card (no counts) with `needThread` → likes nil;
  with thread `{loaded, 2, 1}` and `countsReady: false` → `{liked false, likedUris [], likes nil, replies 1}`; after
  `withCounts(cold.items, counts of items 1...3)` and `countsReady: true` → `[6, 1]`, equal to the feed card's figures; a local tap on
  item 1 gives the same likes on both.
- `withCounts([a {uri e/1, likeCount 4, likedByMe true}, b {uri e/2}], [e/1: {9}, e/2: {2, true, 1}])` → `a` unchanged,
  `b` → `{likeCount 2, likedByMe true, commentCount 1}`; nothing to fill → the same items (value-equal).
- `entryNames` for two `Strength` rows of one workout (fixture, 2026-10-15) → shorts `["Strength: Bench", "Strength: Squat"]` (sorted);
  `[Run, Water]` → `[{Run, "Run <reading>"}, {Water, "Water <reading>"}]`; two identical `Stretch` toggles → longs
  `["Stretch (1)", "Stretch (2)"]`; `[Run 5.0 km, Run 5.0 km note Hill, Run 6.0 km]` →
  `[{Run 5.0 km, Run 5.0 km}, {Run 5.0 km: Hill, Run 5.0 km: Hill}, {Run 6.0 km, Run 6.0 km}]`.
- `offProfileWords([], 3)` → nil; `(["Mood"], 1)` → `This check-in is off your profile. Replies are public.`;
  `(["Mood"], 3)` → `Mood is off your profile. The rest, and replies, are public.`;
  `(["Mood", "Weight"], 3)` → `Mood and Weight are off your profile. The rest, and replies, are public.`;
  `listWords(["Run", "Water", "Stretch"])` → `Run, Water and Stretch`; `[]` → `""`; `["a", "", "b"]` → `a and b`.
- `decorateAppItem(miraEvening[1] + goal {reach, 8, latest})` → reading `8 of 8`; with no goal or rating → unchanged;
  rating labels `[Low, Meh, Fine, Good, Great]`, value 3 → `Fine`.
- Gate (Mira row `Run` at 10:00, viewer PREVIEW_DID): engagement nil → allowed; `nobody` → not, reason
  `Responses are turned off here.`; `followers` with `follows → true` → allowed, `→ false` → not;
  `following`, `edge nil` → `(false, needsEdge true)`; `following`, `edge true` → allowed; `mutuals`, edge true, follows true → allowed;
  your own card (actor PREVIEW_DID) with `nobody` → allowed; a lead with a space URI → not allowed.
- Gate before the store has read your follows (same row): `followers`, `own: .failed` →
  `(false, "Likes and replies wait for who you follow, which couldn’t be loaded.")`; `own: .offline` →
  `Likes and replies wait for who you follow, which loads when you’re back online.`; `own: .wait` → `{false, "", false}`;
  `own: .failed`, `follows → true` → allowed; `mutuals`, `own: .failed`, `edge false` → `Only mutuals can respond here.`;
  `following`, `own: .failed`, `edge false` → `Only people the owner follows can respond here.`
- Gate with no viewer (signed out): for engagement `[nil, everyone, followers, following, mutuals, nobody]`, with and without
  `follows → true, edge true` → `{false, "", false}`; no options at all → the same; a lead with a space URI → the same (no sentence).
- `mergeOwnItems(app [own0 with actorName "Alex (AppView)", likeCount 3, commentCount 1, engagement nil; miraEvening[0]], own[0...2])` →
  4 items; own0 merged keeps `actorName "Alex Rivera"` and takes `likeCount 3, commentCount 1`; no duplicate.
- Supporter flag (check-referrals; items `{id, uri at://<did>/…/<id>, actorDid, date 2026-10-18}`): items `(false, true)` → card `true`;
  `(false, absent)` → `false`; `(absent)` → nil; `mergeOwnItems(app [m1 supporter true, likeCount 2], own [m1 actorName Alex, m2])` →
  `[(m1, true, "Alex"), (m2, nil, nil)]`.
- Own check-ins (artboard fixture; `own` = `FeedItem.mine(fixture, did: PREVIEW_DID, handle: "alexrivera.bsky.social", now: NOW_FRIENDS)`
  entries with URIs filled and `decorateOwnItem(…, defaultEngagement: "everyone")`): no `Mood`; Water today `target 8`, `color slate`;
  `occurrenceIndex(fixture.checkinRecords, fixture.checkins)`: Meditate today → `Morning check-in`, Weight today the same key;
  Water today → nil; Run 2026-10-17 → `Evening check-in`; a Garden log entry on 2026-10-15 → `Evening check-in`; the 2026-10-17
  Water re-logged at `2026-10-17T23:10:00` → nil and its one-item card meta → `Water · Yesterday 23:10`; the same Water with
  `createdAt` removed → the evening's key. Own cards: the 2026-10-18 morning card holds `[Meditate, Weight]`, meta
  `Morning check-in · 07:12`, chips `["Meditate", "Weight 71.4 kg"]`, Meditate `moss`; cards newest first and by `at`;
  every lead is the earliest item; the morning card's `at == Date.parse(occ.at)`.
- Someone else's occurrence: config `{checkins [{id morning, name Morning}]}`, occurrence `morning-2026-10-18-1` answering
  Jonas's `run` and `stretch`, `startedAt 07:29`, `finishedAt 07:40` (local): Jonas Run 07:30 and Stretch 07:40 → 1 card,
  meta `Morning check-in · 07:40`.

- `spaceEngageWords` (node, 2026-11-01) for an entry in a group this app made → `Likes and replies aren’t available in a
  private group yet.`; in a group host's group → `… in a group yet.`; in a personal space, no viewer → `… in a private
  space yet.`; your own personal space with you as the viewer → `… in your private space yet.`; someone else's with you
  as the viewer → `… in a private space yet.`; `cardGate` of a lead in a group this app made (viewer set) →
  `{ false, 'Likes and replies aren’t available in a private group yet.', false }`.
- `followsNobody({ following, 0, followsKnown })`, `({ following, 0, live })` → true; `({ following, 0 })`,
  `({ following, nil, followsKnown })`, `({ all, 0, followsKnown })` → false.

### 5.9 Friends occurrences (`FriendsOccurrencesTests`; check-friends)

- `dayAfter("2026-10-18")` → `2026-10-19`; `"2026-10-31"` → `2026-11-01`; `"2026-12-31"` → `2027-01-01`;
  `"2026-02-28"` → `2026-03-01`; `"2028-02-28"` → `2028-02-29`; `"2026-13-01"` → `2027-01-02`; `"nope"`, nil → `""`.
- `occurrenceCursor(id: "morning", latest: "2026-10-18")` → `morning-2026-10-19`; `("", …)` → `""`; `("m", "x")` → `""`.
- `"morning-2026-10-19" > "morning-2026-10-18-1"`; `"morning-2026-10-01-1" > "evening-2026-10-18-1"` (plain string order).
- `isOccurrenceOf("morning-2026-10-18-1", "morning")` → true; `("mood-sample-2026-10-18-1", "mood")` → false;
  `("evening-2026-10-18-1", "morning")` → false.
- `checkinIds({value {checkins [morning, 'Bad id', morning, evening]}})` → `["morning", "evening"]`.
- `pageFor("morning", [morning-2026-10-18-1, morning-2026-10-17-1, evening-2026-10-18-1])` → 2 records.
- `authorsToRead([{did:a, 2026-10-17}, {did:a, 2026-10-18}, {did:me, 2026-10-18}, {did:b, createdAt 2026-10-16T07:40:00}, {"" , 2026-10-18}], viewerDid: "did:me")`
  → `[("did:a", "2026-10-18"), ("did:b", "2026-10-16")]`.
- `localDay(cal.make(2026, 9, 18, 23, 59))` → `2026-10-18`.

### 5.10 Friends profile (`FriendsProfileTests`; check-friends, check-preview-social, computed)

- `profileTab(nil)` → trackers; `"check-ins"`, `"badges"`, `"followers"`, `"following"` → themselves; `"activity"` → check-ins;
  `"people"` → followers; `"nonsense"` → nil. Labels `["Trackers", "Check-ins", "Badges"]`; `isPeopleTab(followers)` true, `(badges)` false.
- `countWords(212, true, "followers")` → `{212, followers}`; `(1, true, "followers")` → `{1, follower}`; `(180, true, "following")` →
  `{180, following}`; `(0, false, "followers")` → `{"", Followers}`; `(1234, true, "followers")` → `{1,234, followers}`;
  `(-3, true, "followers")` → `{0, followers}`; `(1, true, "following")` → `{1, following}`; `(0, false, "following")` → `{"", Following}`.
- `levelChip(xp: 9000)` matches `^Level \d+ · \w+` (`Level 13 · Dedicated`); `xp 50` → `Level 1 · Sprout`; `100` → `Level 2 · Sprout`;
  `0`, nil, `"x"` → `""`. Mira's AppView XP reads `Level 14 · Dedicated` (check-preview-social).
- `streakWords({23, day})` → `23-day streak`; `{6, week}` → `6-week streak`; `{1, day}` → `1-day streak`; `{2, month}` → `2-day streak`; nil → `""`.
- `bestStreak(false | nil, fixture.checkins.value, records, NOW_FRIENDS)` → nil; `(true, …)` → length ≥ 23, unit day.
- Tiles (artboard fixture rows `{uri, did, handle, kind: substrate, name, record: value}`): Run → `["Run", "14.1", "km", "this week", "brick"]`;
  Reading → `("4h 31m", "this week")`; Garden log quote matches `Garlic in`; Stretch → `("5", "days")`; Kitchen reno with no entries →
  `("5", "of 9 steps")`; Weight → `["71.4", "kg", "today", "grey"]`; Water with entries before 2026-10-18 → `("8", "last logged")`.
  `partial: true` → Run `("14.1", "lately")`, Stretch note `lately`. The Garden log quote is the same with the entries reversed;
  `latestEntry([{a, 2026-10-18 09:00 Morning}, {b, 2026-10-18 18:00 Evening}])` → b in either order.
- Tile with nothing this week: `{uri at://x/number/y, kind number, name Steps, record {name Steps, description 'Ten thousand a day.', inputMethod counter, color moss}}`
  → `value nil, note "Ten thousand a day.", color moss`. `tileLabel({Run, 32.1, km, this week})` → `Run, 32.1 km this week`.
- Computed tiles (NOW_FRIENDS): rating `{3, 4, 4}` max 5 → `("3.7", "of 5", "average this week")`; rating without max →
  `("3.0", "", …)`; number mean scale 1 `{50, 55}` km → `("5.3", "km", "average this week")`; dataset 2 rows → `("2", "rows")`;
  game 1 → `("1", "match")`; time mean `{25200 + 1800 on Oct 13, 27000 on Oct 14}` → `("7h 30m", "average this week")`;
  an entry only on 2026-10-11 (before Monday) → `value nil, note ""`; a project `[done, done linked, open]` → `("1", "of 3 steps")`;
  a list whose only text is a title `" T "` → quote `{T, 2026-10-01}`. Mira's Sleep (five nights averaging 26400 s) →
  `("7h 20m", "average this week")` (check-preview-social gap).
- `discoverLine`: Run → `An amount · 20 km a week`; Water → `A count · 8 glasses a day`; Meditate → `Yes or no · every day`;
  Mood → `A rating`; Reading → `Time spent`; Garden log → `Notes`; Kitchen reno → `A project · 9 steps`; Strength starts `A form`.
- `goalPhrase` (computed): `{km s1, reach sum 200 week}` → `20 km a week`; `{glasses, reach 8}` → `8 glasses a day`;
  `{reach 8 period week}` → `8`; `{h, reach mean 7}` → `7 h on average`; `{sum rolling 7}` → `7 over 7 days`;
  `{sum rolling 14 days}` → `7 over 14 days`; `{sum 7}` → `7 in all`; `{sum period decade}` → `7 in all`; `{streak}` → `every day`;
  `{streak weekly ×3}` → `3 times a week`; `{streak monthly}` → `every month`; `{coffees, limit 2}` → `under 2 coffees a day`;
  `{limit 2 weekly}` → `under 2 coffees a week`; time `{range 25200…32400}` → `7h to 9h`; time `{reach 3600 sum day}` → `1h a day`;
  list `{reach 30 count}` → `30 entries a day`; dataset `{reach 1 count}` → `1 entry a day`; dataset `{basis field}` → `""`;
  project 2 / 1 / 0 steps → `2 steps` / `1 step` / `""`; `{km s2, reach 1050}` → `10.50 km a day`; `{km s1, reach 123456}` → `12,345.6 km a day`.
- `kindWords` for `[{}, toggle, counter, rating, timer, kind time, kind game, record.substrate list, {categories: []}]` →
  `[An amount, Yes or no, A count, A rating, An amount, Time spent, A game, Notes, An amount]`.
- `matchesKind(Water, counter)` true, `(Water, value)` false, `(Run, value)` true, `(Reading, time)` true, `(Reading, all)` true,
  `({inputMethod timer}, value)` true, `({}, value)` true, `({kind time}, counter)` false, `({}, nope)` true.
  No `DISCOVER_KINDS` label matches `/number|dataset|substrate|toggle|counter/i`.
- `tileNames([Run @jonas, Run @ana, Reading @sam, Run @jonas], ownerOf: "@handle")` →
  `["Run by @jonas.bsky.social", "Run by @ana.bsky.social", "Reading by @sam.bsky.social", "Run by @jonas.bsky.social (2)"]`;
  `[Run, Run, {name Sleep}]` → `["Run", "Run (2)", "Sleep"]`; `[{name "  "}, A, A, A]` → `["A tracker", "A", "A (2)", "A (3)"]`.
- Every `PROFILE_TABS` value and `PEOPLE_TABS` entry is in `Permalinks.profileTabs`, and
  `parseRecordRoute("/profile/<mira>/<tab>")` → `.profile(actor: mira, tab: tab)`; `activity`, `people`, `checkins` parse as profile
  routes and `profileTab` maps each.

### 5.11 Friends groups (`FriendsGroupsTests`; check-friends, check-preview-social, computed)

- `ordinal` of `[1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101]` → `[1st, 2nd, 3rd, 4th, 11th, 12th, 13th, 21st, 22nd, 23rd, 101st]`;
  `0` → `""`; `111` → `111th`; `2.4` → `2nd`; `2.5` → `3rd`; `-1` → `""`; `"x"` → `""`.
- `challengeEntries(fixture.challenges, fixture.participations, NOW_FRIENDS)`: names `{Autumn kilometres, Read every day}`, all joined
  and active, `list[0].when == "13 days left"`, `kind "Challenge"`.
- `mk(name, start, end)` with `uri at://x/to.atpota.tracker.challenge/<name>`, public: `[Old 08-01…08-31, Just ended 10-01…10-15,
  November 11-01…11-30, Soon 10-25…11-25]` → names `["Soon", "November", "Just ended"]`; `featuredChallenge` → Soon;
  `featuredKicker(Soon, en_GB)` → `Public challenge · starts Sunday 25 October`.
- Computed (NOW = 2026-10-18 20:20): `[a B 10-01…10-20, b A 10-01…10-20, c 'Ended long' 09-01…10-11, d 'Ended week' 09-01…10-12,
  e 'No dates', a dupe, group 'Grp' 10-25…11-01 in a space]`, participation on b →
  `[(b, active, "2 days left", Challenge, joined), (a, active, "2 days left", Challenge, false), (e, active, "", Challenge, false),
  (Grp, upcoming, "Starts in 7 days", Group challenge, false), (d, ended, Ended), (c, ended, Ended)]`.
- `challengeFigure({}, nil, rank {3, 6})` → `{3rd, of 6}`; number reach `{47.6, km}` → `{47.6, km}`; `{268, 400, km}` →
  `{268, of 400 km}`; time streak daily `{current 2}` → `{2, days in a row, compact in a row}`; time reach `{3960, unit ""}` →
  `{1h 06m, ""}`; `({}, nil)` → nil; indeterminate → nil; weekly streak `{1}` → `{1, week in a row, in a row}`;
  streak with unit days `{3}` → `{3, days}`; time limit `{3600, 7200}` → `{1h, of 2h}`; `{1234.5678, target 0, ml}` →
  `{1,234.568, ml}`; `{current nil}` → `{0, ""}`.
- `figureText({3rd, of 6})` → `3rd of 6`; `membersText(5|1|nil|0|"2"|2.5)` → `5 members`, `1 member`, `""`, `""`, `2 members`, `2.5 members`.
- `rankOf([you false, you false, you true, {}])` → `{3, 4}`; no you → nil.
- `featuredLine`: people 1 → `1 person in`; 1204 + including Jonas → `1,204 people in, including Jonas`; 0 with description
  `Reach 100 km.` → `Reach 100 km.`; nil → `""`. `firstName(Jonas Berg)` → `Jonas`; `{handle tk.bsky.social}` → `@tk.bsky.social`; `{}` → `""`.
- `featuredKicker({startDate 2026-11-01T12:00:00.000Z, public}, en_US)` → `Public challenge · starts Sunday, November 1`;
  space + en_GB → `Group challenge · starts Sunday 1 November`; unlisted, no date → `Challenge`; nil → `""`.
  The featured public card (check-preview-social) reads `Public challenge · starts Sunday 1 November`, `100 km in November`,
  `214 people in, including Jonas`; a running challenge from discovery is not featured.

- `challengeFigure(entry, { reach, current: nil, target 70, kg })` → nil (nothing logged is no reading, `check-friends`
  F4-n1); `current: ''` → nil; `current: 0` → `{ 0, of 70 kg }`.
- `stripGroups([a own, b own, h hosted, h2 hosted added, h3 hosted joined vouched false, h4 hosted added hostRefused, (no uri), c own],
  { b: deleted, c: unknown-host })` → `[a, h2, c]` (only the four closing codes leave a row out).
- `groupTileWords({ own, members 3 })` → `{ Private group, 3 members, Private group, 3 members, open false }`;
  `({ hosted, name Rainshadow riders, handle riders.opensocial.fyi, 12 })` → kicker `Private group`, line
  `riders.opensocial.fyi · 12 members`, subtitle the handle; named by its handle, `open`, 1 member → kicker `Group`, line
  `1 member`, subtitle `Group`, `open true`; `({ hosted, open })` → line `''`, subtitle `Group`.

### 5.12 Friends on Bluesky (`FriendsBlueskyTests`; check-friends)

- `midSentence`: `Sleep` → `sleep`; `Guitar practice` → `guitar practice`; `BJJ rolls` → same; `MyFitnessPal steps` → same;
  `"  "` → `""`; `A` → `a`; `Ab cD` → `ab cD`; `iPhone time` → same; `Éclair` → `éclair`.
- `tracksLine([Climbing, Sleep, "8 glasses, 30 days"])` → `Tracks climbing, sleep`; `[Sleep, sleep]` → `Tracks sleep`; `[]` → `""`.
- `blueskySuggestions` (follows ben, priya, mira, nobody, blocked, me; trackers ben [Guitar practice], priya [Climbing, Sleep, 8 glasses, 30 days],
  mira [Run], blocked [Cold plunges], me [Run]; viewer me; following {mira}; blocked {blocked}) →
  `[("Priya Nair", "Tracks climbing, sleep"), ("Ben Ortiz", "Tracks guitar practice")]`; with no trackers → `[]`.

### 5.13 Groups (`GroupsTests`; check-groups **en-GB**, NOW_FRIENDS; fixture values of 5.0)

- `ordinal` `[1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111]` → `[1st … 101st, 111th]`; computed `0` → `0th`, `-1` → `-1th`,
  `1.7` → `1st`, `1001` → `1001st`.
- `peopleWords(6)` → `6 people`; `(1)` → `1 person`; `memberWords(4)` → `4 members`; `joinedCount(214)` → `214`;
  `(1200)` → `1.2k`; `(15400)` → `15k`; computed `[0, 999, 1000, 1049, 1050, 1250, 9949, 9950, 9999, 10000, 15500, 999999, -5, "x"]` →
  `[0, 999, 1k, 1k, 1.1k, 1.3k, 9.9k, 10k, 10k, 10k, 16k, 1000k, 0, 0]`.
- Window: `phaseOf(autumn)` active; `windowDays(autumn)` → `{31, 18, 13, nil}`; `whenWords(autumn)` → `13 days left`;
  `phaseOf(november)` upcoming; `whenWords(november)` → `Starts in 14 days`; at `2026-10-31 21:00` → `Ends today`, phase active;
  at `2026-11-01 00:10` → ended; at `2026-11-02 09:00` → `Ended`; november at `2026-10-31 10:00` → `Starts tomorrow`.
  Computed: `windowDays({end 10-20})` → `{nil, nil, 2, nil}`; `({start 10-25})` → `{nil, nil, nil, 7}`; `({start 10-25, end 10-20})` →
  `{nil, nil, 2, 7}`; `({})` → all nil; `whenWords({start 10-25})` → `Starts in 7 days`; `({end 10-18})` → `Ends today`;
  `({})` → `""`; `({end 10-19})` → `1 day left`.
- `dayIso("2026-11-01")` → `2026-11-01T12:00:00.000Z`; `dayOf` of it → `2026-11-01`; `dayIso("nope")` → nil; `("2026-02-30")` → nil;
  `("2026-02-29")` → nil; `("2028-02-29")` → `2028-02-29T12:00:00.000Z`; `(" 2026-10-01")` → nil; `dayOf("2026-09-30T23:00:00.000Z")` →
  `2026-09-30`; `dayOf("2026-10-01T00:00:00+13:00")` → `2026-10-01`; `dayOf("")` → `""`.
- `Challenge.progress({start dayIso(10-01), end dayIso(10-31), goal reach sum}, {uri at://x/to.atpota.tracker.number/t, value {value, scale 0}, number},
  [{09-30, 5}, {10-01, 1}, {10-31, 2}])` → `current 3`.
- `wholeMonth(autumn)`, `(november)` true; `({start dayIso(10-03), end dayIso(10-31)})` false.
- Rules: `ruleLine(autumn)` → `Most km in October`; `rowLine(autumn)` → `{ rule: Most km in October, when: 13 days left, words: Most km in October · 13 days left }`
  (computed: `rowLine({})` → `{ Track together, "", Track together }`);
  `ruleSentence(autumn)` → `Most km in October. Ends Saturday 31 October.`; `ruleLine(november)` →
  `Reach 100 km between 1 and 30 November`; `ruleSentence(november)` → `Reach 100 km in November. Starts Sunday 1 November.`;
  `ruleLine(reading)` → `Every day in October`; `ruleSentence(autumn, at 2026-11-03 10:00)` → `Most km in October. Ended Saturday 31 October.`
- Crew `{number, template {km, 1}, goal {reach sum 4000}, start dayIso(09-20), end dayIso(10-20)}`: `ruleLine` →
  `Reach 400 km between 20 September and 20 October`; `ruleSentence` → `Reach 400 km from 20 September. Ends Tuesday 20 October.`;
  at `2026-09-10 10:00` → `Reach 400 km until 20 October. Starts Sunday 20 September.`; at `2026-10-25 10:00` →
  `Reach 400 km from 20 September. Ended Tuesday 20 October.`; `ruleSentence(reading)` → `Every day in October. Ends Saturday 31 October.`;
  `ruleSentence({number, template {km}, goal {reach sum}})` → `Most km.`
- Computed rules: `{km, reach sum, end 10-31}` → `Most km until 31 October`; `{streak, start 10-03}` → `Every day from 3 October`;
  `{streak, 10-03 … 11-17}` → `Every day between 3 October and 17 November`; nil → `Track together`.
- `whatWords` with `{number, template {km, 1}}`: `{reach sum increase}` → `Most km`; `+ targetValue 1000` → `Reach 100 km`;
  `{reach mean increase}` → `Highest average`; `{reach sum decrease}` → `Least km`; `{streak daily}` → `Every day`;
  `{streak weekly ×3}` → `3 times a week`; nil goal → `Track together`; time `{reach sum}` → `Most time`; time
  `{reach sum 36000}` → `Reach 10h`; list `{reach count}` → `Most entries`; list `{reach count 30}` → `Reach 30 entries`;
  number toggle `{reach value sum}` → `Most days`; project → `Most steps done`. Computed: `{limit}` → `Most days without`;
  `{limit 3 weekly}` → `Under 3 a week`; `{range}` → `Stay in range`; `{reach decrease}` no unit → `Lowest total`; dataset `{reach}` →
  `Most rows`; number `{reach}` no unit → `Most in total`; dataset `{reach 1}` → `Reach 1 row`; `{kg s1, decrease 750}` →
  `Get down to 75 kg`; `{type other}` → `Track together`; `{coffees, limit 2 daily}` → `Under 2 coffees a day`.
- Colour: `challengeColor(autumn, Run)` → `brick`; `(reading, Reading tracker)` → `mustard`; `({uri x, color slate}, Run)` → `slate`;
  `({uri x, template {color moss}})` → `moss`; `({uri at://a/b/c})` twice → the same label, one of the six. Computed hash labels:
  `at://a/b/c` → moss; `at://did:plc:mira/to.atpota.tracker.challenge/c1` → slate; `x` → brick; no uri with name `Named` → kraft;
  `Autumn kilometres` (as a name) → moss; `🏃` → brick. `challengeGlyph(autumn, "run")` → `trophy`; `(reading, "book")` → `book`;
  `({streak}, nil)` → `trophy`.
- D13 board `[jb 58.3, mo 52.0, you 47.6 (you), ar 31.0, sl 22.4, tk 9.8]` shuffled `[sl, you, jb, tk, mo, ar]` →
  `rankRows` ids `[jb, mo, you, ar, sl, tk]`, ranks `1…6`; `gapWords` → `4.4 km to 2nd`; `standingFor(board)` → `{3rd, of 6, rank}`.
- Ties `[a 10, b 8, c 8 (you), d nil]` → ranks `[1, 2, 2, 4]`, `d` last; gap → `2.0 km to 1st`. `[y 12 (you), z 5.7]` →
  `6.3 km ahead of 2nd`; `[y 5 (you), z 5]` → `Level with 1st` (a 1st everyone shares names 1st, not a rank nobody holds);
  `[x 5, y 5 (you), z 5]` → ranks `[1, 1, 1]`, `Level with 1st`; `[x 5, y 5 (you), z 2]` → `3.0 km ahead of 3rd`;
  a lone `[y 5 you rank 1]` → `""`. Computed: `[a 3 you, b 3, c 1]` →
  `2.0 km ahead of 3rd`; time `[a 3600 you, b 7200]` → `1h to 1st`; range `[a progress 0.5, b 0.9 (current 1), c current 5]` →
  ranks `[(b, 1), (a, 2), (c, 3)]`.
- Limit `{coffees, limit 2 daily}`: `rankRows([a 3, b 1])` → `[b, a]`.
- Standing: `standingFor(autumn, status of the bound Run)` → `{47.6, km, total}`; `daysLogged(Reading entries, reading)` → `of 18`,
  `1 ≤ done ≤ 18`; `standingFor(reading, status, entries)` → `{"<done>", "of 18 days", days}`; november `{reach 47.6 of 100}` →
  `{47.6, of 100 km, target}`; `{37.9 of 400}` → rest `of 400 km`; `{2 of 12.5}` → rest `of 12.5 km`; `standingFor(autumn, nil)` → nil.
- `daysLogged([{10-12, 0}, {10-13, 1}, {10-13, 1}, {10-14 no value}, {10-11, 1}], {start dayIso(10-12), end dayIso(10-31), streak})` →
  `{done 2, of 7}`.
- `boardValue(autumn, {reach 52})` → `52.0`; time `{reach 3960}` → `1h 06m`; `(reading, {streak 4})` → `4`; `(autumn, nil)` → `""`.
- `eyebrowFor(public, 6)` → `Public challenge · 6 people`; `(public)` → `Public challenge`; `(space, 3)` → `Private group · 3 people`;
  computed `(unlisted, 1)` → `Challenge by link · 1 person`; `()` → `Public challenge`.
- `boardNote(autumn)` → `Totals in km, from each person’s tracker for this challenge.`; `(reading)` →
  `Streaks in days, from each person’s tracker for this challenge.`; `(reading, days: true)` → `Days logged, …`; project →
  `Steps done, …`; time reach → `Totals in hours and minutes, …`; list → `Entries, …`; number no unit → `Totals, …`.
- `boardMeasure`: autumn → total; november → total; number streak → days; list `{reach count}` → total; list streak → days;
  number `{reach value mean}` → nil; `{reach latest}` → nil; `{limit 2}` → nil; `{range}` → nil; reading → nil; dataset `{reach count}` → nil;
  number without goal → nil.
- `boardSelfValue(autumn, status)` → 47.6; streak `{start dayIso(10-12), end dayIso(10-31)}` entries `[{10-12, 0}, {10-13}, {10-15}, {10-16}, {10-11}]`
  (values 0, 1, 1, 1, 1) with `status {streak 2}` → 4; mean → nil; indeterminate → nil.
- `notInvited`: allowlist `[maker, mira]`: `sam` → true, `mira` → false, nil → true; november (no list) → false; a space challenge → false.
  Computed: empty allowlist with nil viewer → false.
- `actionWords`: `{start Start}, Reading` → `Start Reading`; `{stop Stop}` → `Stop Reading`; `{sheet 'Add a note'}, Garden log` →
  `Add a note to Garden log`; `Pick one`, Mood words → `Pick one for Mood words`; `Log Run`, Run → `Log Run`; `{unarchive}` →
  `Unarchive Run`; `{milestone 'Mark Tiles done'}` → same; nil → `""`; computed `Write an entry`, Journal → `Write in Journal`;
  `Log`, `Run x` → `Log: Run x`; `Do thing`, Run → `Do thing: Run`; `Do thing`, `""` → `Do thing`.
- `togetherWords([121, 140.5, 6.4], crew)` → `268 km together`; `groupLine(4, that)` → `4 members · 268 km together`;
  `groupLine(nil, "", running: "Crew 400 km")` → `Crew 400 km`; `togetherWords(rows, reading)` → `""`. Computed: time `[3600, status 1800]` →
  `1h 30m together`; list count `[10, 2]` → `12 entries together`; number no unit `[10.6, 2.3]` → `13 together`; `[]` → `""`;
  `groupLine()` → `""`; `(members 1)` → `1 member`; `(2, running r)` → `2 members · r`.
- Joining november with the fixture trackers and check-ins: options titles `["Your Run tracker"]`, default Run's uri, description
  `What you log in Run from 1 November counts, so you log once. It’s public and uses km, so it qualifies.`; copy title
  `A new tracker for this`, description `Starts empty, set up exactly like everyone else’s. Your check-in would ask for it as well as Run.`;
  `checkin {evening, Evening}`; `checkinWords` → `Add it to the Evening check-in`; `joinSentence(november)` →
  `Joining is public: your name and November km show on the board. Leave any time; what you log stays yours.`
- A miles template: options `[]`, default `copy`, copy description `Starts empty, set up exactly like everyone else’s.`, checkin `morning`.
- In a group space (`at://did:plc:preview7harness7fixturez/space/to.atpota.tracker.group/3grp/<did>/to.atpota.tracker.challenge/3c`):
  options `[]`, checkin nil, sentence `Joining shows your name and November km to the group’s members. Leave any time; what you log stays yours.`;
  `joinable` before it starts; not at `2026-11-05` for autumn. Computed `joinable`: game → false; no substrate → false; ending today → true;
  ended yesterday → false.
- Computed `joinSentence` scopes: time Nov → `November time`; number streak → `your days`; number no unit → `your progress`;
  time partial → `your time`; km partial → `your km`. `qualifyWords` with no tracker → `What you log in this tracker counts, so you log once. It’s public and is set up the same way, so it qualifies.`;
  in a space from 1 October, Run → `… It’s in this group and is set up the same way, so it qualifies.`
- Starting: `scratchKinds` ids `[amount, count, yesno, time, notes]`, each `sub` ≤ 21 UTF-16 units; `metricOf(tracker Run)` →
  `{number, value, km, 1, nil}`; `winOptions(that)` titles `[Most km, Reach a target, Every day]`; yesno ids `[daily, most]`;
  time titles `[Most time, Reach a target, Every day]`; notes `[Most entries, Reach a target, Every day]`; project `[]`;
  `sourceTrackers` includes Run, Reading, Kitchen reno. Computed: rating ids `[average, daily]`; value with no unit titles
  `[Most in total, …]`; dataset `[Most rows, …]`; nil → `[]`; `targetKind` time hours, dataset count, number amount, nil amount;
  `metricOf(scratch amount, unit " km ", scale 9)` (the JS passes `"9"`) → `{number, value, km, 6, nil}`; count `x` scale 2 → `{counter, x, 0}`;
  time with unit → `{time, clock, "", 0}`; unknown kind → nil; tracker not found → nil; `{}` → nil.
- `goalForWin`: most km → `{reach, value, sum, increase}`; reach km 100 → `+ targetValue 1000`; daily → `{streak, cadence daily}`;
  time reach 10 → `{reach, sum, increase, 36000}`; list reach 30.7 → `{reach, count, 30}`; computed average →
  `{reach, value, mean, increase}`; scale 2 `"1.005"` → `targetValue 100`; target 0 → `targetValue 0`; list most → `{reach, count}`;
  nil win → nil; time 1.25 → 4500. `scratchTemplate({number value km 1})` → `{value, km, 1}`; time → `{clock}`.
- Draft flow (`d = emptyDraft(NOW_FRIENDS)`): start `2026-10-18`, end `2026-11-16`; blockers in order: `Pick what it counts.`;
  source tracker + Run → `Pick how it’s won.`; win reach → `Set a target above 0.`; target `"100"` → `Give it a name.`; name
  `"  100 km in November  "`, start `2026-11-01`, end `2026-10-30` → `The end is before the start.`; end `2026-11-30` → `""`.
  Invitees `[{mira, mira.bsky.social}, {mira}]` → `challengeFields`: name `100 km in November`, substrate number, goal
  `{reach value sum increase 1000}`, template `{value, km, 1}`, dates' day parts `2026-11-01`/`2026-11-30`, allowlist `[did:plc:mira]`;
  with `myDid PREVIEW_DID` → `[PREVIEW_DID, did:plc:mira]`; `ruleLine(fields)` and `draftRule` → `Reach 100 km between 1 and 30 November`;
  group → no allowlist; group with step who → `Name the new group, or pick one.`; start 09-01 end 10-01 → `The end has already passed.`
  `defaultDates(2026-02-15)` → `(2026-02-15, 2026-03-16)`; `emptyDraft` JSON key order as 2.8.
- `draftProblem(… step: rules)` → `{rules, win, Pick how it’s won.}`; win reach → field target; win most → field name;
  name x end 2026-01-01 → field end; complete → nil; where group (all steps) → field group; win nil + group → step rules.
- From scratch amount km scale 1 (JS `"1"`) most, Autumn kilometres 10-01…10-31 → template `{value, km, 1}`, goal `{reach value sum increase}`,
  `ruleLine` → `Most km in October`; yesno daily with unit `ignored` → template `{toggle}`, `Every day in October`.
- `bindsAsIs` / `takePartWords` / `setupLeaves` (`spaceOf = t.space`): public Run in a public challenge → binds,
  `{Take part, counting Run, ""}`; unlisted Mood → copy, `Mood is off your profile, so a new public one set up the same way counts for you.`;
  `Crew km` in its own group → binds; with `group: nil` → not; `Resting pulse` in the personal space → not, description
  `Resting pulse is in your private space, so a new one set up the same way counts for you.`; no tracker → label only;
  `setupLeaves(personal, public)` true; `(inGroup, other group)` true; `(inGroup, own group)` false; `(public Run)` false.
- `groupChoices` (TIDs from `tid(ms) = ((ms * 1000) << 10 | 7)` in the sortable base32 alphabet, 13 chars;
  `t = Date.UTC(2026, 9, 3, 9, 30)`): `tidTime(tid(t))` → t; `"self"`, `""` → nil; one `Morning run crew` → that label;
  unnamed → `A private group`; two unnamed 9 days apart → `A private group, made 3 October`, `… made 12 October`;
  `[Crew t, Crew t + 1 min, Crew 'notatid']` → `["Crew, made 3 October (1)", "Crew, made 3 October (2)", "Crew"]`.
  Computed `tidTime("3l3qo2vutsw2b")` → 1725911162251; uppercase → nil.
- `unreadChallengeWords` (node, 2026-11-01): `('missing')`, also offline → `A challenge that’s gone` / `It was deleted. Open
  it to take it off your list.`; `('confirm')`, also offline → `A challenge you joined` / `It’s in a group you haven’t
  opened here yet. Open it to see it.`; `('failed')`, nil → `A challenge you joined` / `Its host didn’t answer. Open it to
  try again or remove it.`; `('failed', { online: false })` → `… / It needs a connection to load. Open it to remove it.`
- Notes (`me = did:plc:me`): read `[mira 'Out in the rain' 10-17, me 'Week one done' 10-12, jonas '   ' 10-18]`, kept
  `[me 'Week one done' (same uri), me 'Just now' 10-18 20:20]` → texts `["Week one done", "Out in the rain", "Just now"]`, mine
  `[true, false, true]`; a space note read and kept with the same URI → 1. `noteAuthor(mine)` → `You`; `(displayName Mira Okafor)` →
  `Mira Okafor`; `(handle mira.bsky.social)` → `@mira.bsky.social`; nil → `Someone`; space → `A member`. `notesPrivacy(public)` →
  `Notes are public, like the challenge.`; `(unlisted)` → `Notes show to anyone who opens the challenge.`; space → `""`.

- Two kinds of group and the board rules (node, 2026-11-01, **en-GB**):
  `readingOf(nil)`, `(undefined)`, `('')`, `(NaN)`, `('x')`, `(Infinity)` → nil; `('3')` → 3; `(0)` → 0.
  `rankedBoard(nil)` → `[]`; `({ ranked: [a, b] })` → `[a, b]`; `({ ranked: [a, b], partial: true })` → `[]`; `({})` → `[]`.
  `eyebrowFor(space, open, 3)` → `Group · 3 people`; `(open)` without space → `Public challenge`.
  `boardNote`: number sum km → `Totals in km, …`; mean km → `Averages in km, from each person’s tracker for this challenge.`;
  reach with no aggregation, kg → `Latest figures in kg, …`; latest kg → the same; time mean → `Averages in hours and minutes, …`;
  time sum → `Totals in hours and minutes, …`; list reach → `Entries, …`; number mean, no unit → `Averages, …`; a limit with
  `aggregation: 'mean'` and unit cups → `Averages in cups, …`.
  `togetherWords([70, 80], …)`: sum km → `150 km together`; latest kg, no aggregation, mean → `''`; list → `150 entries together`;
  limit cups → `150 cups together`.
  `sortGroupRows([h1 hosted, c own closed 'deleted' mine, j own, h2 hosted added, m own mine, h3 hosted added vouched false,
  h4 hosted added hostRefused 'unknown-host', v own refused 'version'])` → `[m, j, h2, h1, c, h3, h4, v]`. `isClosedCode` true
  for `not-member`, `closed-to-members`, `deleted`, `deactivated`, `unknown-host`, `app-refused`, `version`; false for
  `unreachable`, `refused`, nil; `CLOSED_CODES` equals 01's `CLOSED_SPACE_CODES`.
  `spacePlace(personal space URI)`, `('personal')` → `your private space`; `(own group URI)`, `('own')` → `a private group`;
  `(hosted group URI)`, `('hosted')` → `a group`; `('')`, nil, a public record's URI → `''`. `SPACE_OR_GROUP` →
  `a private space or a private group`.
  `placesWords` (node, 2026-11-01): `[personal]` → `your private space`; `[own group]` → `a private group`; `[hosted]` →
  `a group`; `[personal, own]` → `your private space or a private group`; `[personal, hosted]` → `your private space or a
  group`; `[own, hosted]` → `a group`; `[someone else's personal]` → `your private space`, with `{ me }` not its authority
  → `a private space`. `newTrackerGroupWords({ open })` → `This group is open to anyone, so a new tracker can’t go in it.`;
  `({ known, added: false })` → `This group hasn’t added [App name] yet, so a new tracker can’t go in it.`; nil, `({ known,
  added })` → `This group hasn’t loaded, so a new tracker can’t go in it.`
  `newTrackerGroupCode` and `newTrackerGroupWords` (node, final sweep, working tree after S3/S7) over a row `{ hosted, known,
  added, private }` that `writableGroups` would offer but for the gate or the grant: `{ covered: false }` → `not-covered`,
  `Your sign-in doesn’t cover groups on other servers, so a new tracker can’t go in this one.`; a gate off for `pds`,
  `env-off` or `refused` → `spaces-off`, `Groups aren’t available here yet, so a new tracker can’t go in this one.`; off for
  `not-granted` or `scope` → `spaces-off`, `Your sign-in doesn’t cover groups yet, so a new tracker can’t go in this one.
  Sign out and back in to use them.`; nil row with a gate off for no reason → `spaces-off`, `Couldn’t check whether groups
  work here, so a new tracker can’t go in this one.`; nil row with the gate checking, or ready and covered → `unknown`,
  `This group hasn’t loaded, …`; an open row with `covered: false` → `open` (open comes first); a row not added with a gate
  off for `pds` → `not-added`; a gate off for `pds` and `covered: false` → `spaces-off`. With `{ copy: true }`: `open` →
  `Its group is open to anyone, so a copy can’t go in it.`; `not-added` → `Its group hasn’t added [App name] yet, so a copy
  can’t go in it.`; `unknown` → `Its group hasn’t loaded, so a copy can’t go in it.`; `not-covered` → `Your sign-in doesn’t
  cover groups on other servers, so a copy can’t go in its group.`; `spaces-off` → `Groups aren’t available here yet, so a
  copy can’t go in its group.`, `Your sign-in doesn’t cover groups yet, so a copy can’t go in its group. Sign out and back
  in to use them.`, `Couldn’t check whether groups work here, so a copy can’t go in its group.`
  `splitMembers([b true, own true owner, c false, d null, b again, (no did), own2 false], 'own2')` → joined `[own, b, d, own2]`,
  pending `[c]` (a null `joined` is with the people in it; the authority is never pending).
  `profilesByDid([{a,1}, {a,2}, {no did}, nil, {b}])` → `a → {a,1}`, `b → {b}`.
  `myRecordsIn(G, { trackers [t1 in G, t2], entries t1 ×2, t2 ×1, challenges [in G], participations [in G, none], folders [in G] })`
  → `{ 1, 2, 3 }`; no space → zeros.
  `inviteMode(nil)` → `public`; own group as its authority → `add`; as another DID or none → `link`; a hosted group → nil;
  a personal space → nil. `createNeedsNet`: public → nil; group, no group picked → `group`; your own group with an invitee → `people`;
  your own group, nobody → nil; someone else's group with an invitee → nil. `createNetWords('group')` →
  `You’re offline. Making a group needs a connection.`; `('people')` → `You’re offline. Adding people to the group needs a connection.`;
  nil → `''`.
  `takePartWords` description for Run (public visibility): in your private space, public challenge →
  `Run is in your private space, so a new one set up the same way counts for you.`; in a group this app made, public challenge
  → `Run is in a private group, so …`; in an Open Social group, public challenge → `Run is in a group, so …`; in another group
  (either kind) beside a group challenge → `Run is in another group, so a new one set up the same way counts for you in the
  group.`; in your private space beside a group challenge → `Run is in your private space, so … counts for you in the
  group.`
  `joinSentence(ownGroupChallenge)` → `Joining shows your name and November km to the group’s members. …`; `(…, { hosted: true })` →
  `Joining shows your name and November km to everyone who can read the group. Leave any time; what you log stays yours.`;
  `(…, { open: true })` → `Anyone can read this group, so your name and November km show to anyone who opens it. Leave any time; what you log stays yours.`

### 5.14 Challenge edit (`ChallengeEditTests`; check-groups)

- `othersJoined(6, true)` → 5; `(1, true)` → 0; `(0, false)` → 0; `(nil, true)` → nil.
- `editModel(november, now, others 0)` → start/end/target editable, `start.min "2026-10-18"`, target
  `{amount, 100, km, 0.1, editable, ""}`.
- `others 213` → start `(false, joined)`, target `(false, joined)`, end `(true, laterOnly, min "2026-11-30")`; `others nil` →
  start and target reason `unknown`, end `(true, laterUnknown, min "2026-11-30")` (it only moves later, without claiming anyone
  joined); with that model, `{name x, about "", start 11-01, end 11-20, target ""}` → problem message `LOCK.laterUnknown`.
- `editModel(autumn, others 0)` → start `(false, started)`, end `(true, min "2026-10-18")`, target nil; at `2026-11-03 10:00` → both not editable.
- `editFields(november, {name '  120 km in November ', about 'Canal loop counts.', start 11-01, end 11-30, target '120'}, model0)` →
  no problem, name `120 km in November`, description `.set("Canal loop counts.")`, startDate nil, goal.targetValue 1200, goal.type
  unchanged; moving to `11-02`…`12-02` → `startDate dayIso(11-02)`, `endDate dayIso(12-02)`.
- Problems: blank name → name; end 10-30 → end; start 10-01 → start; target `"0"` → target; with `others 3` end 11-20 → message
  `LOCK.laterOnly`; locked target 500 and start 11-05 → no problem, no goal, no startDate.
- `targetField(time 36000).value` → 10; `targetToStored(time, 12.5)` → 45000; list count 30 → `(count, entries)`;
  `targetToStored(list, 31.7)` → 31.
- `leaveModel(november, clone participation, copy tracker {source.uri november.uri}, 12 entries)` →
  `{true, 12, Also delete my copy (12 entries), also 0, note ""}`; 1 → `(1 entry)`; 0 → `(nothing logged yet)`; autumn with `bind`
  and Run → copy false; a copy of something else → copy false.
- The copy counting elsewhere (`copy.uri = at://me/to.atpota.tracker.number/c`; participations
  `[{november, clone, copy.uri}, {at://ana/to.atpota.tracker.challenge/dec, copy.uri}, {at://x/c/y, at://me/to.atpota.tracker.number/else}]`):
  with `nameOf` naming `dec` `December climb` → label `Also delete my copy (nothing logged yet)`, `also 1`,
  note `It also counts for December climb.`; without `nameOf` → `It also counts for another challenge.`; plus
  `{at://b/c/z, copy.uri}` → `It also counts for 2 other challenges.`; only this challenge's own participation → note `""`.

### 5.15 Challenge readings and model (`ChallengeReadingsTests`, `ChallengeTests`; check-social-models, NOW_SOCIAL)

- `clamp01(1.4)` 1, `(-2)` 0, `(.nan)` 0, `(0.25)` 0.25.
- `challengeWindow({10-01, 10-31})` → `{31, 18, 13, nil}`; `({start 2026-11-01T00:00:00.000Z, end 11-30})` → `startsInDays 14, total 30`;
  inverted → total nil. Computed (NOW_SOCIAL): `{10-18, 10-18}` → `{1, 1, 0, nil}`; `{10-19, 10-25}` → `{7, 1, 7, 1}`;
  `{10-01, 10-10}` → `{10, 10, 0, nil}`; `{start 10-19}` → `{nil, nil, nil, 1}`.
- Status vectors: `S1 = {reach increase 268/400 km}`, `S3 = {reach 420/400 met}`, `S5 = {streak 6}`, `S6 = {limit 3600/7200 unit ""}`,
  `S7 = {reach 42750/0 ml}`. `readingText(S1)` → `268 of 400 km`; `(S7)` → `42,750 ml`; `heroReading(nil).big` nil, `readingText(nil)` `""`.
- `paceLine(S1, active, w)` → `On pace for 461.56 · 10.15/day to stay ahead`; `(S3, active)` → `Goal met`; `(S1, ended)` →
  `Ended, final 268`; `(S1, upcoming)` → nil; `(S5, active)` → nil. Computed: project 2/5 window `{10, 4, 6}` →
  `On pace for 5 · 0.5/day to stay ahead`; reach 1/5 window `{10, 4, 0}` → `On pace for 2.5 · 4/day to hit it`; indeterminate → nil;
  ended with current `"x"` → `Ended`; no window → nil.
- `valueFormatter(time, S6)` is the duration formatter, `(time, S5)` formatNum; `readingText(S6, duration)` → `1h of 2h`;
  `formatDurationPadded(3960)` → `1h 06m`.
- `challengeCount(1, 0, 0)` → `1 challenge`; `(3, 2, 1)` → `3 challenges · 2 running · 1 joined`.
- `whenText(active, w)` → `13 days left`; `(upcoming, up)` → `Starts in 14 days`; `(upcoming, {startsIn 1})` → `Starts in 1 day`;
  `(active, {daysLeft 0})` → `Ends today`; `(ended, w)` → nil; `(active, {daysLeft nil})` → nil.
- `windowText(nil)` and `({})` → `""`; `windowText({10-01, 10-31})` contains ` – ` and no U+2014. **en-GB**:
  `fmtDate("2026-10-01T12:00:00.000Z")` → `1 Oct`; with year → `1 Oct 2026`; `windowText({…T12:00Z, …})` → `1 Oct – 31 Oct`.
  en-US: `fmtDate("2026-10-01")` → `Oct 1`; with year `"2026-10-01T12:00:00.000Z"` → `Oct 1, 2026`; `fmtDate("")` → `""`;
  `fmtDate("nope")` → `Invalid Date`. New York zone: `fmtDate("2026-10-01")` → `Sep 30`.
- `lifecycle` (NOW_SOCIAL, local days on the date part): `{start 10-19}` upcoming; `{end 10-18}` active (it runs all of its last
  day); `{end 10-17}` ended; `{end 2026-10-18T23:59:59}` active; `{start 10-18}` active; `{}` active; `{start 'nope'}` active.
  Around a November challenge (`2026-11-01T12:00Z` to `2026-11-30T12:00Z`): 31 Oct 23:59 upcoming, 1 Nov 00:01 active,
  30 Nov 23:59 active, 1 Dec 00:01 ended (the same as `Groups.phaseOf`). New York: `{end 10-18}` at Oct 18 10:00 and at Oct 17 19:00
  → active, at Oct 19 00:01 → ended.
- `progress` of a daily streak challenge that ended on 30 Oct, entries 28-30 Oct, read on 15 Nov → `current 3, '3 day streak'`
  (read at the close of 30 Oct); the same with no end → `current 0` (read on 15 Nov).
- `heroReading({ current nil, target 70, kg })` → `{ nil, '', false }`; `current: ''` → the same; `current: 0` → `{ '0 of 70', kg,
  true }`; `{ 5, target nil, kg }` → `{ '5', kg, false }`. `paceLine({ reach, current nil, target 70 }, ended)` → `Ended`;
  `({ 12.5 }, ended)` → `Ended, final 12.5`; `(current nil, active, w)` → nil; `(current 0, active, {30, 10, 20})` →
  `On pace for 0 · 3.5/day to hit it`.
- `Challenge.templateKeys` equals the 9 keys; `substrates` → `[number, time, list, dataset, project]`.
- `templateFromTracker(run)` → `{value, km, 1}`; `(lifts)` → `{form, fields, rollups}`; nil → `{}`; raw null kept:
  `{unit: null, scale: absent, inputMethod: value, name: x}` → `{inputMethod: value, unit: null}`.
- `templateFromDraft({number}, buildFields: { d in d + {unit km, scale 2, junk 1} })` → `{unit km, scale 2}`.
- `metric(tracker: run with scale 9)` → `{number, value, 6, km, nil, [], []}`; challenge `{time, template {clock, scale -3}}` →
  `{time, clock, 0, "", nil, [], []}`; tracker wins over challenge; draft `{dataset, form, config {scale '3', unit kg, fields [Reps number], rollups [X reps]}}`
  without serializers → scale 3, unit kg, fields and rollups as given; with `serializeFields` adding `key reps` and a `serializeRollups`
  returning nil → rollups `[]`, and it saw numeric keys `[["reps"]]`; nothing → `{nil, nil, 0, "", nil, [], []}`.
- `buildTemplate(tracker: run + icon 🏃)` → `{icon 🏃, value, km, 1}`; run → no icon key; challenge stored template → identical;
  draft `{number value}` with icon 🏃 and `buildFields` adding `unit km` → `{value, km}`, and buildFields saw `icon 🏃`.
- `goalAggregation({reach}, number)` → latest; `({reach mean}, time)` → mean; `({reach mean}, game)` → sum; `({limit})` → nil; nil → nil.
- `rankDescriptor(autumn-like {reach, km})` → `Most km`. Computed list: nil → `Shared`; project → `Most milestones`; `{}` →
  `Track together`; streak → `Longest streak`; reach → `Most progress`; reach km → `Most km`; reach decrease kg → `Lowest kg`;
  decrease no unit → `Lowest`; range → `Best adherence`; limit → `Least usage`; limit cups → `Least cups`; other → `Ranked by goal`.
- `rankParticipants([1 nil, 2 0.5, 3 1, 4 absent, 5 0])` → ids `[3, 2, 5, 1, 4]`.
- `compatibleTrackers` (social fixture, `ch(value, uri = at://did:plc:mira/<NS>.challenge/c1)` public, Autumn kilometres window):
  km sum `{number, reach sum 4000, template {value, km, 1}}` → `[run]`; Run variants: archived ✗, unlisted ✗, no visibility ✗,
  unit `mi` ✗, unit `" KM "` ✓, scale 2 ✗, own goal latest ✗, own goal reach without aggregation ✗, own streak ✓, no goal ✓,
  in a space ✗, a time tracker ✗. Yes/no streak `{toggle, scale 0}` → `[stretch]`. List reach 30 note → `[garden]`; a list with its own
  mean goal still fits. Dataset bound rollup `volume` → lifts fits; `tonnage` → not; bound field `reps` → fits; `basis count` → fits.
  Group challenge `${GROUP}/did:plc:mira/<NS>.challenge/c2` (space GROUP, unlisted) over `[run, groupRun (in GROUP, unlisted), personalRun]` →
  `[grun]`; with a caller `spaceOf = space` → 1. `nil` challenge / `{value {}}` → `[]`.
- Inputs: yes/no streak over `[water without unit, mood public, stretch]` → `[stretch]`; counter glasses sum over
  `[water, value, no input, timer]` → all four; template without input reads value → water fits; template toggle → water ✗;
  rating 1..5 over `[mood5, mood 1..10, mood no rating, mood with labels]` → `[mood, moodNo, moodW]`; note template over
  note/composer/choice → all three; dataset field `weight` (kg, scale 1) over `[same, lbs, fine (scale 2), text (reps text), other (reps + weight)]` →
  `[same, text, other]`; field `reps` → `[same, lbs, fine, other]`; rollup `volume` (`reps * weight`) → `[same]`; rating field 1..5 vs 1..10 →
  `[r5]`; a template that does not define the field → all five; a project with an empty template → shed fits.

### 5.16 Spaces (`SpacesViewTests`, `SpacesCreateTests`; check-spaces **en-GB**, and node over the working tree, 2026-11-01)

`AppWords.name` is `[App name]` in every row below.

- `spaceGate`: `{idle}`, `{checking}` → checking; `{supported}` → ready; reason `backend` (the old name) → reason `env-off`, title
  `Not switched on for this app yet`, `after` `Once it does, sign out and back in to use them.`, `canRecheck false`; `not-granted` and
  `scope` → title `Sign in again to use them`, `after` `Sign out and back in to use them.`; `refused` → title `Not allowed by your
  account yet`, `after` `Once it does, sign out and back in to use them.`; `pds` → no `after`, `canRecheck true`; `{error}` → title
  `Couldn’t check just now`, line `The check didn’t get an answer. Check again in a moment.`, no `after`; with `errorStatus 401` or
  error `InsufficientScope: missing space scope` → `after` `If it keeps happening, sign out and back in.`; `503` → no `after`;
  offline (401) → line `You’re offline. Checking needs a connection.` and no `after`.
- `recheckWords(pds gate, pds)` → `{ Checked. Nothing has changed., false }`; pds → ready → `{ Checked. Private spaces work here now.,
  true }`; ready → pds → `{ Checked. Your account’s server doesn’t offer them yet., true }`; not answered with no reason →
  `Still no answer. Try again in a moment.`; not answered, supported → `Couldn’t check just now. Try again in a moment.`
- `spacesRowValue`: checking `''`; pds `Not available`; `{error}` `''`; supported `Just you`; one own group `1 group`; own + hosted not
  added + hosted added → `2 groups`.
- `groupRowWords`: `(mine, 3)` → `Yours · 3 members`; `(1)` → `You’re a member · 1 member`; `(mine)` → `Yours`; hosted with handle,
  12 → `riders.opensocial.fyi · 12 members`; hosted no handle, 2 → `A group · 2 members`; not added → `Not added yet`; stuck →
  `Didn’t finish adding`.
- `groupPrivacyLead`: nil `''`; own → `SPACE_COPY.ownGroupLead`; hosted → `hostedLead`; hosted open → `Anyone can read this group’s
  [App name] data.`
- `groupRefusedWords` for `not-member`, `closed-to-members`, `deleted`, `deactivated`, `unknown-host` → `This group isn’t open to you.`,
  `[App name] isn’t open to this group’s members right now.`, `This group was deleted.`, `This group is switched off.`, `This group is
  on a server [App name] doesn’t know.`; `scope`, `app-refused` → `''`. `closedGroupWords`: `app-refused` → `This group doesn’t let
  [App name] open it.`; `version` → `This group is on a server [App name] can’t read yet.`; `scope`, `unsupported`, nil → `''`.
- `hostedStateWords`: own → nil; stuck → line `Adding [App name] didn’t finish, or the group removed it. Its admins can sort it out on
  the group’s site.`; added → nil; `canAdd` → `{ Add [App name] to this group, With [App name] in it, its members can start challenges
  here and log to them. }`; else `An admin of the group can add [App name].`
- `hostLabel()` → `opensocial.fyi`; `('https://groups.example.org/x?y')` → `groups.example.org`; `('')` → `opensocial.fyi`;
  `hostedLookUpWords()` → `This asks opensocial.fyi which groups you’re in.`; another host names it; `hostedLookUpTitle()` →
  `Your groups on opensocial.fyi`; `(…, setting)` → `Look up my groups on opensocial.fyi`; `hostedReadWords()` →
  `Looking up your groups on opensocial.fyi` / `Couldn’t look up your groups on opensocial.fyi.` / `Looking up your groups on
  opensocial.fyi needs a connection.` / `You’re in more groups on opensocial.fyi than this shows.`
- `groupsListState`: `{count 2}` → list; `{listing error}` → failed; `{loading}`, `{}` → waiting; `{ready, hostWaits}` → host;
  `{ready}` → none; `{count 1, error}` → list (and `groupsListShort({1, error})` → `{ online: 'Couldn’t load all your groups, so some
  may be missing.', offline: 'Your groups need a connection.' }`; `({0, error})`, `({2, ready})` → nil; `challengesGroupsShort('error')`
  → `A challenge in one of your groups may be missing.`, else `''`).
- `groupClosedLine` (node, 2026-11-01) → `Not open to you` (not-member, closed-to-members), `Deleted`, `Switched off`,
  `Can’t be opened here` (unknown-host, app-refused, version), `''` (scope, nil).
  `rowClosedCode`: `{refused deleted}` → deleted; `{refused unknown-host}` → unknown-host; `{refused version}` → version;
  `{refused scope}` → nil; hosted deactivated → deactivated; hosted `vouched false` → not-member; own `vouched false` → nil;
  hosted `hostRefused unknown-host` → unknown-host; hosted `hostRefused` another code → nil. `spacesGroupLine` of an own
  row refused `version`, or a hosted row `hostRefused` → `Can’t be opened here`.
- With `H = { hosted, added, known, handle riders.opensocial.fyi, name Rainshadow riders, members 12 }`: `spacesGroupLine` → own mine 3
  `Yours · 3 members`; own 3 with `membersPartial` → `You’re a member` (no count); `H` → `riders.opensocial.fyi · 12 members`; named by
  its handle → `12 members`; `known false` → `''`, with `hostDown` → `Its host didn’t answer`; `hostRefused` → `Can’t be opened here`;
  not added → `Not added yet`; own `refused deleted` → `Deleted`; `H` deactivated → `Switched off`.
  `groupListLine`: own, 3 members, `361 km together` → `3 members · 361 km together`; own idle → `Nothing running yet`; own, nothing →
  `''`; `H`, 12, `2 running` → `riders.opensocial.fyi · 12 members · 2 running`; not added → `Not added yet`; stuck → `Didn’t finish
  adding`; unknown with `hostDown` → `Its host didn’t answer`; own `refused not-member` → `Not open to you`.
- `groupKicker(own, 3)` → `Private group · 3 members`; `(own)` → `Private group`; `(H, 12)` → `riders.opensocial.fyi · 12 members`;
  a hosted group named by its handle, 0 → `''`. `groupWaitTitle(hosted)` → `A group`; else `A private group`.
- `openGroupWords(own, { handle alex.test })` → title `Open this group?`, address `{ A private group, Made by @alex.test }`, line
  `Opening it tells whoever runs the group who you are.`, open `Open it`; `(own, { did })` → `Made by did:plc:a`; `(hosted, { handle })`
  → `{ A group, riders.opensocial.fyi }`; `(hosted, {})` → subtitle `''`.
- `groupRefusedPage` (the table in 2.27, verbatim): `scope` → `{ Sign in again to open it, The server that hosts your account says your
  sign-in doesn’t cover private spaces. Sign out and back in to use them. }`; an unknown code → `{ This group can’t be opened here, '' }`.
  `unsupported` with the gate ready → line `It’s on a server [App name] can’t read yet.`, with `hostedOff` → `Groups on other servers
  aren’t available on this account.`; with no answer → `{ Couldn’t check whether groups work here, The check didn’t get an answer. Check
  again in a moment., recheck true }`; env-off → `{ Groups aren’t available here, This app’s server hasn’t turned private spaces on, so
  everything you track stays on the public network for now. Once it does, sign out and back in to use them. }`; pds, or no gate →
  `{ Groups aren’t available here, A private space is kept by the server that hosts your account, … once yours does. }`.
- `memberRoleWords`: owner → `Owner`; the authority → `Owner`; roles admin → `Admin`; member → `''`. `ADDED_NOT_JOINED` →
  `Added, hasn’t joined yet`.
- Leads: `pickedGroupLead(nil)` → `ownGroupLead`; `({hosted}, { leaves, setupName ' Run ' })` → `hostedLead` + ` Its members see how Run
  is set up.`; `(nil, { leaves })` → `… how your tracker is set up.`; `spaceChoiceLead({personal})`, `(nil)` → `''`; `({hosted, open})` →
  `hostedOpen`; `groupsNoteLead([own])` → `Only members can open a group.`; `(…, standings)` → `Only members can open a group and see
  its standings.`; any hosted → `Only members can open a group, unless its admins open it to anyone.`; `hostedStandingsLead({open})` →
  `hostedOpen`, `(nil)` → `hostedLead`.
- `trackerVisibility({ space, A private space }, nil)` → unchanged; `({own})` → `{ space, A private group }`; `({hosted, open})` →
  `{ public, Open to anyone }`; `({hosted})` → `A private group`; a public reading stays as it is.
- `joinPrivacy` (November km): public → `{ public, Joining is public: your name and November km show on the board. Leave any time; what
  you log stays yours. }`; own group → `{ space, Joining shows your name and November km to the group’s members. … }`; hosted →
  `hostedLead` + ` Joining shows your name and November km to everyone who can read the group. Leave any time; what you log stays
  yours.`; hosted `{ open }` → `{ space, Anyone can read this group, so your name and November km show to anyone who opens it. … }`.
- `wildcardWords()` → `This sign-in lets [App name] open every private space you can, and change or delete the ones you own, whichever
  app made them.`
- `addAppRefusedWords`: `forbidden` → `An admin of the group can add [App name].`; `deactivated` → `This group is switched off.`;
  `unknown-host`, `not-member` → `groupRefusedWords`; `stuck` → the stuck line; `offline` → `Adding it needs a connection.`; `error`, nil,
  `''` → `Couldn’t add it to the group. Try again.`; `version` → `Couldn’t add it to the group.`
- `groupDoneWords`: app Crew → `[App name] is in Crew now.`; joined, no name → `You’re in the group now.`; added 1 Rowan →
  `Added Rowan to Crew.`; added 3 → `Added 3 people to Crew.`; added 1, no who → `Added 1 person to the group.`; cleared →
  `What you wrote in Crew is deleted.`; unknown → `''`. `inviteeWords('Crew')` → `You were added to Crew.`; blank → `You were added to
  this group.`
- `deleteMyDataWords({})` → `{ Nothing you wrote in it is left., Delete what I wrote }`; `({ trackers 1 })` → `Your 1 tracker in it go
  for good. What others have already read can’t be recalled.` (sic: open question 15); `({ 2, 1, 3 })` → `Your 2 trackers, 1 entry and
  3 other records in it go for good. …`; `({ entries 5, other 1 })` → `Your 5 entries and 1 other record in it go for good. …`
- `groupDraftHasContent`: `{}` false; name `"  "` false; name, description or a member → true. `newGroupProblem({name ""})` →
  `{ name, Give the group a name. }`; offline → field nil, `You’re offline. Making a group needs a connection.`; unsupported →
  `Groups need private spaces, which aren’t available on this account.`; ok → nil.
- `cleanGroupDraft({name: "  " + 150 × "x" + "  ", description "  ", members [{did:a}, did:b, {did:a}, {did:me}, {did 'nope'}, nil]}, myDid: did:me)` →
  name 100 chars, no description key, members `[did:a, did:b]`; description `" For runs "` → `For runs`; 60 × `👨‍👩‍👧` (18 bytes each)
  → 11 of them (198 bytes ≤ 200); 150 × `é` → 100.
- `newGroupWhy`: name `""` tried or not → `''`; offline → `You’re offline. Making a group needs a connection.`; outcome none →
  `Nothing was made. Try again.`; unsupported → its problem's message.
- `afterFailedCreate([g1], [g1 mine, g2 mine])` → made g2; `[g1 mine]` → none; not listed → unsure; `([], [a mine, b mine])` → unsure;
  `halfMadeGroup` → g2 / nil.
- `halfMadeWords`: name failed, picked 2 → `It’s made, but its name didn’t save, so it shows as “A private group” for now, and the 2
  people you picked aren’t in it yet.`; picked 1 → `…, and the person you picked isn’t in it yet.`; picked 0 → `It’s made, but its name
  didn’t save, so it shows as “A private group” for now.`; members `[b]` picked 2 → `Adding people stopped part way, so 1 of the 2
  people you picked isn’t in it yet.`; `[a]` picked 1 → `… so the person you picked isn’t in it yet.`; `[a, b, c]` picked 3 → `… so the
  3 people you picked aren’t in it yet.`; `[me]`, owner me, picked 0 → `Setting it up stopped part way.`
- `groupMembersToAdd(me, [a, b, me, a, nil])` → `[a, b]` (never you). `runGroupSteps` (plan `{owner me, members [a, b, me, a], name
  Crew}`; fakes that log and fail on cue): success → `(nil, at://me/space/g/1, named, [])`, log `[space, name, a, b]`; fail space →
  `(space, nil, [a, b], not named)`, log `[space]`; fail name → `(name, uri, [a, b], not named)`, log `[space, name]`, and resuming it logs
  `[name, a, b]` and ends `(nil, named, [])`; fail b → `(members, uri, [b], named)`, log `[space, name, a, b]`, and resuming it logs `[b]`;
  resuming `{ uri, pending [me, b], named }` logs `[b]` (the owner is dropped).
- Board (space fixture Crew 400 km, `hrefFor = /profile/<did>`, check-spaces): rows `[(1, Rowan, 48.6), (2, You, 37.9), (3, Imani,
  16.3)]`; yours has no href; Rowan's → `/profile/did:plc:preview7member7rowan`; fractions: leader 1, Imani in (0.3, 0.35);
  `groupPlace` → `{2nd, of 3}`; alone → nil; `boardLine` → `103 km together. Totals in km, from each person’s tracker for this
  challenge.`; a streak goal → no `together`. `groupBoardRows([a 1, b 4 you, c nil], {number s1, limit 5})` → fractions
  `[1, 0.25, 0]` (a nil current is no part of the scale); `[a 1 did:a, b 4 you, c nil did:c, d 0 Dee]` → values `[1.0, 4.0, '', 0.0]`,
  fractions `[0, 0, 0, 1]` (the leader is the 0), names `[A member, You, A member, Dee]`, hrefs `[/p/did:a, nil, /p/did:c, /p/did:d]`.
  `groupPlace([5, you 3])` → `{2nd, of 2}`; with `partial` → nil; your current nil → nil. `boardLine(…, partial)` → no total;
  latest kg → `Latest figures in kg, …`; mean km → `Averages in km, …`; time mean → `Averages in hours and minutes, …`.
- Partial lines: `Not every member could be read, so someone may be missing. Places show once they can be.`; `Not every member could be
  read, so someone may be missing.`; `Not every member could be read, so a challenge may be missing.`;
  `partialGroupPageWords({ list, boards })` → `Not every member could be read, so a challenge or someone’s figures may be missing.
  Places show once they can be.`; `({ list })` → nil. `shownMemberCount(5)` → 5; `(5, partial)` → nil.
- `heardFromRows([z Zed 10, y (no name) 5, a Amy nil, me you 7, e Amy '' (no did)], km s1, { hrefFor })` → `[You 7.0, Amy '' (did:a,
  href), Amy 0.0 (no href), Zed 10.0, A member 5.0]`: yours first, then named by name and id, then unnamed.
- `heldKind`: the seven `CLOSED_SPACE_CODES` → closed; `scope`, `unsupported`, `pds`, `unreachable` → stale; nil → nil.
  `closedTrackerWords`: not-member → `The group it’s in isn’t open to you any more, so you can’t log to it or edit it.`;
  closed-to-members → `[App name] isn’t open to its group’s members right now, so you can’t log to it or edit it.`; deleted → `The group
  it was in was deleted, so you can’t log to it or edit it.`; deactivated → `The group it’s in is switched off, so you can’t log to it or
  edit it.`; unknown-host, version → `The group it’s in can’t be opened here, so you can’t log to it or edit it.` `heldRowWords`:
  not-member `Its group isn’t open to you`, deleted `Its group was deleted`, deactivated `Its group is switched off`, version `Its group
  can’t be opened here`, pds and unreachable `May be out of date`, nil `''`.
- `closedLockOf(group tracker held deleted)` → `{ deleted, The group it was in was deleted, … }`; the same code on a personal-space
  tracker → nil; a stale code → nil. `heldRowOf`: the group tracker → `Its group was deleted`; the personal one → `''`; stale → `May be out
  of date`. `copyLockOf(hosted tracker, { hosted, open, uri its space })` → `{ open, Its group is open to anyone, so a copy can’t go
  in it. }` (equal to `OPEN_GROUP_COPY`); a row for another space, a closed row, or no row → nil without `writable`; a closed
  lock wins. With `{ writable: false }` (node, final sweep): no row → `{ unknown, Its group hasn’t loaded, so a copy can’t go
  in it. }`; a row not added → `{ not-added, Its group hasn’t added [App name] yet, so a copy can’t go in it. }`; an offered
  row with `covered: false` → `{ not-covered, Your sign-in doesn’t cover groups on other servers, so a copy can’t go in its
  group. }`; with a gate off for `refused` → `{ spaces-off, Groups aren’t available here yet, so a copy can’t go in its
  group. }`, for `scope` → `{ spaces-off, Your sign-in doesn’t cover groups yet, so a copy can’t go in its group. Sign out
  and back in to use them. }`, for no reason → `{ spaces-off, Couldn’t check whether groups work here, so a copy can’t go in
  its group. }`.
- `joinCopyLockOf` (node, 2026-11-01): a public challenge, one in a group this app made, an Open Social group's with
  `writable` → nil; an Open Social group's whose row is `open` → `{ open, This group is open to anyone, so a new tracker
  can’t go in it. }`; no row → `{ unknown, This group hasn’t loaded, so a new tracker can’t go in it. }`; a row `{ private,
  known }` not added → `{ not-added, This group hasn’t added [App name] yet, so a new tracker can’t go in it. }`; a group
  this app made with `closed: 'deleted'` → `{ deleted, This group was deleted. }`. Final sweep (node): an offered row with
  `covered: false` → `{ not-covered, Your sign-in doesn’t cover groups on other servers, so a new tracker can’t go in this
  one. }`; with a gate off for `pds` → `{ spaces-off, Groups aren’t available here yet, so a new tracker can’t go in this
  one. }`; the `open` line equals `newTrackerGroupWords`' toast word for word. `challengesGroupsWait({})`,
  `({ checking })`, `({ ready, loading })`, `({ ready, idle })` → true; `({ ready, ready })`, `({ unsupported, idle })`,
  `({ ready, error })` → false.
- `heldSpacesLine({})` → `''`; `({ personal 1 })` → `Your tracker in your private space shows as this device last had it.`;
  `({ groups 3 })` → `Your 3 trackers in groups show as this device last had them.`; `({1, 1})` → `Your 2 trackers in your private space
  and in groups show as this device last had them.`; `({ 2.7, -1 })` → `Your 2 trackers in your private space show as …`
- `remoteSpaceWhy`, the 17 reasons of 2.27 in its order, plain / `{ group: 'own' }` / `{ group: 'hosted' }` / `{ own }`
  (node, final sweep S2): each line in the table with `place` `a private space` / `a private group` / `a group` / `your
  private space` (`{ group: true }` words it as `'hosted'` does); the place-free lines (personal, closed-to-members, deleted,
  deactivated, unknown-host) the same in all four; missing → `It isn’t in the private space any more. …` / `It isn’t in the
  group any more. …` (both kinds); partial → `It’s kept in a private space, and not all of it could be read. Try again
  later.` (wave 6c item G4), `It’s kept in a group, and not all of it could be read. Try again later.` for `'hosted'`; e.g.
  `not-member` with `'hosted'` → `It’s kept in a group, and only its members can open it. This account isn’t one of them.`
- `unreadSpaceWords('tracker', { gate: no answer })` → `{ Couldn’t check whether private spaces work here, The check didn’t get an
  answer. Check again in a moment., recheck }`; with `group` of either kind → `Couldn’t check whether groups work here`;
  `('challenge', { not-granted, group: 'own' })` → `{ This challenge can’t be opened here, It’s kept in a private group. Sign
  out and back in to open it. }`, with `group: 'hosted'` → `… It’s kept in a group. Sign out and back in to open it.`;
  `('challenge', { env-off, group: 'hosted' })` → `… It’s kept in a group, and private spaces aren’t available on this
  account.`; `('tracker',
  { env-off, own })` → `{ This tracker can’t be opened here, It’s kept in your private space, and private spaces aren’t available on
  this account. }`; ready with `covered: false` → `… It’s kept in a private space. Sign out and back in to open it.`; ready, or
  checking → nil.
- `ownSpaceRecordState`: a public URI → nil; checking → `wait`; group, supported → nil (read: gone is gone); `listed: false` with no
  listing yet or `loading` → `wait`; `ready` → nil; `error` → `{ failed, This tracker didn’t load, It’s kept in a private group, and it
  couldn’t be read just now. Try again later., retry }`; offline → `{ offline, This tracker needs a connection, It’s kept in a private
  group. Opening it needs a connection. }`; your personal space with no `error` → nil, with `error` → `{ failed, …, It’s kept in your
  private space, and it couldn’t be read just now. Try again later., retry }`; pds → `{ This tracker can’t be opened here, It’s kept in
  your private space, and private spaces aren’t available on this account. }`; `covered: false` → `… It’s kept in your private space.
  Sign out and back in to open it.` The group cases above are a group this app made; in an Open Social group the same
  lines read `a group` (`It’s kept in a group, and it couldn’t be read just now. Try again later.`, `It’s kept in a group.
  Opening it needs a connection.`, `It’s kept in a group. Sign out and back in to open it.`; node, final sweep).
- `activityFailWords`: offline → `{ offline, This check-in needs a connection, It opens once you’re back online. }`; `refused unsupported`
  with env-off, group → `{ unread, This check-in can’t be opened here, It’s kept in a private group, and private spaces aren’t available on
  this account. }`; with no answer → `{ failed, Couldn’t check whether groups work here, The check didn’t get an answer. Check again in a
  moment. }`; `refused unsupported`, no gate → the unread line; `refused not-member` → `{ failed, This check-in can’t be opened here,
  It’s kept in a private group, and only its members can open it. This account isn’t one of them. }`; `cut` → `{ failed, …, Its owner has
  more in this group than [App name] can read at once. }`; `{}` → `{ failed, This check-in didn’t load, Its owner’s server didn’t answer.
  Try again in a moment. }`; a scope gate → `{ unread, This check-in can’t be opened here, It’s kept in a private group. Sign out and back
  in to open it. }`. Those group cases pass `group: 'own'`; with `group: 'hosted'` each reads `a group` (`{ unread, This
  check-in can’t be opened here, It’s kept in a group, and private spaces aren’t available on this account. }`, `{ failed,
  This check-in can’t be opened here, It’s kept in a group, and only its members can open it. This account isn’t one of them.
  }`; node, final sweep).
- `spaceReadReason`: nil → error; `{ SpaceRefused, refused deleted }` → deleted; `{ SpaceRefused }` → refused; `FRONTEND_SESSION_INVALID`,
  message `Not authenticated` → signin; 403, `{ 401, InvalidToken }` → refused; 500 → error.
- Copy rules over every string returned: no U+2014, no `PDS`, no `encrypt`; `private` only inside `private space(s)` or `private
  group(s)`; no group called a space.

### 5.17 Sharing (`ShareTextTests`, `ShareComposeTests`, `ShareBoardTests`, `ShareLogTests`, `ShareTriggersTests`; check-sharing **en-GB** with NOW_FRIENDS, check-social-models)

Session `{did PREVIEW_DID, handle alexrivera.bsky.social}`; `pulse = {uri <SPACE>/<did>/to.atpota.tracker.number/p1, space SPACE, value {name 'Resting pulse', visibility public}}`
with `SPACE = at://<PREVIEW_DID>/space/to.atpota.tracker.personal/self`. `[App name]` below is `AppWords.name` and
`<TAGLINE>` is `AppWords.tagline` (`Check in once or twice a day. Track anything.`), as the web's `constants/app.js` has them
on 2026-10-31; a test reads both from `AppWords`, so naming the app (D-14) changes no expected value by hand.

- `shareableTracker(Run)` true; `(Mood)` false; `(pulse)` false; `({uri pulse.uri, public})` false; nil and `{value {}}` false.
- Summary with answers `[Water '8 of 8', Stretch 'Done', Mood 'Good', Run '5.9 km', pulse '52 bpm']`, name `Evening check-in`:
  message `"Evening check-in done.\nWater: 8 of 8\nStretch: Done\nRun: 5.9 km"`; nothing of Mood or pulse in the message or card;
  `omitted ["Mood", "Resting pulse"]`; kind log; `embed.uri == link`; card title `Evening check-in · [App name]`; description starts
  `Water, Stretch, Run. `. Link path `/s`; params `ref alexrivera.bsky.social`, `to /profile/alexrivera.bsky.social`,
  `title Evening check-in`, `subtitle Water · Stretch · Run`; `ogImageUrl == ogImageURL([kind log, title, subtitle, handle])`.
  Session without handle → `ref` and `to` use the DID.
- Only Mood + streak `24 days` → `"Evening check-in done.\nCheck-in streak: 24 days."`, `omittedAll true`, no subtitle param,
  composer privacy `Bluesky posts are public, so your answers are left out.`; only pulse → omittedAll; no answers → nil;
  a blank reading → nil; some public → `omittedAll` nil.
- An entry moved off the profile: `[Run 5.9 km with entries [{visibility unlisted}], Water 8 of 8 with [{public}]]` →
  `"Evening check-in done.\nWater: 8 of 8"`, omitted `[Run]`; `shareableAnswer(Run, offEntry)` false, `(Run, [])` true.
- Earlier day: dateLabel `Saturday 17 October`, Run 6.1 km, streak 24 days →
  `"Evening check-in, Saturday 17 October.\nRun: 6.1 km\nCheck-in streak: 24 days."`; no streak param → no "streak" in the message.
- Fit: 12 public trackers `Tracker number <i>` with 80 × `x` readings + streak → ≤ 300 scalars, `And <k> more.`, lines + k = 12, each
  reading ≤ 60 scalars, ends `Check-in streak: 24 days.`
- `fitPostLines(head H, [a, b], tail T)` → `"H\na\nb\nT"`; `([200 x, 200 y, 200 z])` → `"<200 x>\nAnd 2 more."`.
- Invite: `referralInvitePayload(session)` → kind invite, message `referralInviteText()` (no em dash), params ref, `to /`, `kind referral`;
  link equals `shareURL([kind referral, title Join @alexrivera.bsky.social on [App name], subtitle <TAGLINE>, handle], ref)`;
  embed `inviteCardEmbed(link, handle)`, title `Join @alexrivera.bsky.social on [App name]`; no handle → `Join on [App name]` and ref the DID;
  handle `@alex.test` → ref `alex.test`; no session → nil.
- Challenge invite (social fixture, `CH`, value `{Autumn kilometres, 'Most km in October.', number, {reach}, template {km}}`,
  mentions `[{mira, mira.test, avatar}, {did:plc:nohandle, ""}, nil]`, session `{did:plc:alex, alex.test}`):
  message `I started a challenge on [App name]: “Autumn kilometres”. Come compete for the most km.`; mentions `[{mira, mira.test}]`;
  card title `Autumn kilometres · [App name]`, description `Most km in October.`, `uri == link`; link ==
  `shareURL([kind challenge, title Autumn kilometres, subtitle Most km in October., handle alex.test, to /profile/did:plc:mira/to.atpota.tracker.challenge/c1], ref alex.test)`;
  `challengeSharePath(CH)` → `/profile/did:plc:mira/to.atpota.tracker.challenge/c1`; no uri → `/friends/groups`; a space URI →
  `/friends/groups`; a legacy `to: "/challenges"` lands in the link as `to=%2Fchallenges`; no `to=%2Fchallenges|%2Finsights` otherwise;
  OG image `ogImageURL([kind challenge, title, subtitle, handle alex.test])`. A bare value `{number, streak}` with no session →
  message contains `“a challenge”` and `the longest streak`, card `Challenge · [App name]` / `Join this challenge and track together on the AT Protocol.`;
  nothing contains `league`. The legacy `challengeInviteText` equals the new message with `a league` for `a challenge`; the legacy card
  equals the new one when there is a description; `challengeInviteText({})` contains `league`.
  Mentions `[{MIRA, @mira.test}, {MIRA, mira.test}, {did:plc:x, ""}, nil]` → `[{MIRA, mira.test}]`; `subject == autumn.uri`; a space-form
  uri or a record with `space` → nil. `cleanMentions` computed: `[{a, " @x "}, {a, y}, {b, "@"}, {c, z}]` → `[{a, "@x"}, {c, z}]`
  (one leading `@` then trim: `" @x "` keeps its `@`).
- Report share: `reportSharePayload(Autumn, 3, session)` → `{log, "Autumn (3 charts)", widgetCardEmbed(link, Autumn, "3 charts"), link, og}` with
  link `shareURL([kind log, title Autumn, subtitle 3 charts, handle alex.test, to /profile/alex.test], ref alex.test)`;
  `reportSharePayload({})` message → `Untitled board (0 charts)`; computed `(B, 1)` no session → link `/s?kind=log&title=B&subtitle=1+chart&to=%2F`.
- Widget: `(Run, {22.6, km, this week}, session {did:plc:alex})` → message `Run: 22.6 km (this week)`, link ==
  `shareURL([kind log, title Run, value 22.6 km, subtitle this week, handle nil, to /profile/did:plc:alex], ref did:plc:alex)`;
  no headline → nil; `(Mood, {3.3, sublabel})` → nil; pulse → nil; `(Run, {14.1, km}, tracker Run)` → message `Run: 14.1 km`,
  `subject run.uri`. Computed: `widgetPostText()` → `My progress`; `(Run, 5 km)` → `Run: 5 km`; `(Run, sublabel s)` → `Run (s)`;
  `widgetCardEmbed(L)` → `{My progress · [App name], <TAGLINE>}`.
- Paths: `recordSharePath(at://did:plc:a/to.atpota.tracker.number/r)` → `/profile/did:plc:a/to.atpota.tracker.number/r`; a space URI → nil;
  `profileSharePath({handle @a.b})` → `/profile/a.b`; `({did did:x})` → `/profile/did:x`; nil → `/`.
- Boards (dashboards fixture, board `Weekly review`): the Run chart's message starts `<heading>: <value>`, its link `to` is
  Run's `/profile/<did>/<nsid>/<rkey>`; Run's chart shareable; Mood's chart nil and not shareable; a chart with no tracker → nil;
  the board's first line `Weekly review:`, contains Run's `chartLine`, nothing of Mood, `omitted [Mood]`, composer privacy
  `Bluesky posts are public, so Mood is left out.`, `subject` the board, `to /profile/alexrivera.bsky.social`, ≤ 300 scalars;
  no board → nil; only Mood's chart → nil; a board in a space → nil. Every call passes `now: ARTBOARD_NOW` (`2026-10-18T20:20`
  local). Computed: the board's card → title `Weekly review · [App name]`, description
  `Run, Water, Reading time, Strength volume. Track your habits and goals on the AT Protocol.` (`ShareBoard.tagline`, not
  `<TAGLINE>`); `chartLine(Run's chart, now)` → `Run: 163.4 km (total, the last 90 days)`; the same chart at
  `now + 120 days` → `chartShareable` false (the tile has no figure, its note `Nothing logged yet.`), so `now` is not cosmetic.
- Accountability: `logShareFigure(Run, entries, now)` → `{14.1 of 20 km, this week, false, 0}`; `accountabilityPost(Run, number, f, handle, ref)` →
  message `Run this week: 14.1 of 20 km` (no `163`), card description `14.1 of 20 km this week · Check in once or twice a day. Track anything.`,
  OG `value` param `14.1 of 20 km this week`; goal event with `20.3 of 20 km` → `Hit my goal on Run this week: 20.3 of 20 km.`;
  Run with scope and period removed → `total true`, no period, message matches `^Run so far: [\d.,]+ of 20 km$`;
  `goalPeriodWords({current month})` → `this month`; rolling 14 → `in the last 14 days`; `{period week}` → `""`.
  Computed: nil → `""`; day → `today`; week → `this week`; rolling no days → `in the last 7 days`; year → `""`; scope all → `""`.
- Other figures: Stretch (streak goal) → `streak > 0`, no valueText, post `Logged Stretch · <n>-day streak`; Weight (open) →
  `71.4 kg`, post `Logged Weight: 71.4 kg`; `logShareFigure(Run, [], valueScaled: 102)` → `10.2 km`; Garden log → all defaults.
- Name only (`share.includeStreak false`): `Weight number 82.4 kg` → `Logged Weight`; record → `New best on Weight.`; goal with period →
  `Hit my goal on Run.`; Stretch streak 6 → `Logged Stretch`; streak event 30 → `Kept my streak going on Stretch.`; Reading time
  `1h 30m` streak 4 → `Logged time on Reading today`; Kitchen reno project `50% complete` → `Milestone done on Kitchen reno.`;
  in each the card title and description contain no digit, the link has no `value` param, the OG URL has no `value=`.
  With `share.message "Keeping myself honest."` → `"Keeping myself honest.\nLogged Weight"`.
  `logPostText(Weight, number, 82.4 kg, includeStreak false)` → `Logged Weight`; with the figure → `Logged Weight: 82.4 kg`.
  `logPostText(Garden log, list, note "Garlic in")` → `New entry in Garden log: “Garlic in”`.
- `logPostText` computed table: `{}` → `Logged my tracker`; `Run 5 km` → `Logged Run: 5 km`; `+ streak 3` → `Logged Run: 5 km · 3-day streak`;
  streak 1 → no streak; period this week → `Run this week: 5 km`; total + streak 4 → `Run so far: 5 km · 4-day streak`; streak 4 no value →
  `Logged Run · 4-day streak`; goal → `Hit my goal on Run.`; goal 20 km this week → `Hit my goal on Run this week: 20 km.`;
  record 9 km this week → `New best on Run: 9 km.`; streak 7 → `7-day streak on Run.`; streak none → `Kept my streak going on Run.`;
  time `1h 30m` streak 2 → `1h 30m of Read today · 2-day streak`; time none → `Logged time on Read today`; list note
  `"  Garlic\n in  "` → `New entry in Garden: “Garlic in”`; list none → `New entry in Garden`; list 150 × `x` → length 163
  (`New entry in Garden: “` + 140 + `”`); project 50% → `Milestone done on Shed (50% complete).`; project → `Milestone done on Shed.`;
  custom `"  Honest.  "` → `"Honest.\nLogged Run: 5 km"`; custom blank → `Logged Run: 5 km`.
- `logCardEmbed` computed: `{Run, 5 km}` → `{Run · [App name], 5 km · <TAGLINE>}`; goal no name `5 km this week` →
  `{Goal reached: My tracker, 5 km this week · <TAGLINE>}`; record Run → `{Personal record: Run, <TAGLINE> Your records stay in your own account, not in the app.}`;
  streak 7 → `7-day streak: Run`; streak 7 name only → `Streak: Run`.
- `accountabilityPost(Run, number, streak event, streak 7, handle alex.test, ref @alex.test)` → message `7-day streak on Run.`, link
  `/s?kind=streak&title=Run&handle=alex.test&subtitle=Public+accountability+on+the+AT+Protocol&value=7&unit=days&to=%2F&ref=alex.test`,
  OG `/api/og?kind=streak&title=Run&handle=alex.test&subtitle=Public+accountability+on+the+AT+Protocol&value=7&unit=days`.
  Name `"  "`, time, `1h 30m`, streak 3 → message `1h 30m of    today · 3-day streak`, card title `   · [App name]`, OG title `My tracker`.
- Composer: `draftBudget("Hello", [{MIRA, mira.test}])` → `{18, 282, 300, 0}`; `budgetWords` → `282 left`; with the mention →
  `282 left, mentions included`; a handle-less mention → `282 left`; 295 × `x` + mention → over 8, `budgetWords` nil, `overWords` →
  `Too long by 8. A Bluesky post holds 300 characters, mentions included.`; 305 × `x` → `Too long by 5. A Bluesky post holds 300 characters.`;
  not over → nil; `draftBudget("Hi", [{MIRA, ""}]).used` → 2.
- `composeBlocker`: ready → nil; subject pulse offline → space; trackerUri pulse → space; signed out + offline → signed-out;
  offline → `{offline, You’re offline. Posting needs a connection.}`; blank → empty; blank + mention → nil; 301 × `x` → over;
  `blockerAnnouncement(over)` → `Too long for a Bluesky post.`; offline → its text; empty → `""`; nil → `""`; empty's text
  `Write something to post.`
- `mentionWords({MIRA, mira.test, ok})` → `{@mira.test, Remove @mira.test}`; `{did:plc:nobody7fixturez1, missing}` →
  `{Couldn’t find did:plc:nobody7…, so they aren’t mentioned, Remove did:plc:nobody7…}`; with displayName Nobody →
  `Couldn’t find Nobody, so they aren’t mentioned`; finding → `Looking up did:plc:nobody7…`; `shortDid("did:web:a.test")` → unchanged.
- `composerPrivacy`: offProfile Mood → `Mood is off your profile, but this post is public on Bluesky.`; offProfile `""` →
  `This tracker is off your profile, but …`; omitted Mood beats offProfile → `Bluesky posts are public, so Mood is left out.`; plain →
  `Bluesky posts are public: anyone can see this one.`; two omitted → `… so Mood and Resting pulse are left out.`; four →
  `… so 4 trackers that aren’t public are left out.`; one mention → `Bluesky posts are public, and @mira.test is told.`; two →
  `Bluesky posts are public, and the people you mention are told.`
- `autoShareWords(false)` → `Public, on your own Bluesky account.`; `(true)` → `Public, on your Bluesky account. Until you post the first one, each opens for you to check.`;
  `(false, off)` → `Public on Bluesky, though this tracker is off your profile.`; `(true, off)` → that + ` Until you post …`.
- `offProfileName(run public)` → nil; unlisted → `Run`; public with draft unlisted → `Run`; unlisted with draft public → nil;
  draft `bogus` → the saved one (nil for public); no visibility saved → `Run`; unnamed unlisted → `""`; in a space → nil; nil → nil;
  `composerPrivacy({visibility unlisted}, offProfile: offProfileName(run public, unlisted))` → `Run is off your profile, but this post is public on Bluesky.`
- `firstRunLine(Run)` → `Post this one, and Run’s later posts go out without asking.`; `("")` → `… this tracker’s later posts …`;
  `notNowWords(Run)` → `Not posted. You’ll see Run’s next post before it goes out.`; `copiedWords` challenge / invite / log →
  `Challenge link copied` / `Invite link copied` / `Link copied`.
- `bskyPostUrl(at://<PREVIEW_DID>/app.bsky.feed.post/3kpost, alexrivera.bsky.social)` → `https://bsky.app/profile/alexrivera.bsky.social/post/3kpost`;
  without a handle → `https://bsky.app/profile/did%3Aplc%3Apreview7harness7fixturez/post/3kpost`; Run's URI → nil.
- `draftChanged({Hi, [MIRA]}, "Hi", [MIRA ok])` → false; `"Hi there"` → true; mentions removed → true; nil payload → false.
  `isComposable({message x})`, `({link})`, `({mentions [MIRA]})` true; `({})`, nil, `({message "  "})` false;
  `namesSpace({subject pulse})` true, `({subject run})` false.
- Copy: no payload above contains U+2014 or `league`.
- Triggers: number reach → values `[cadence, goal, record]`; time reach → `[cadence, goal]`; dataset → labels `[As you write]`;
  number streak with stored streak → `streak`; number limit with stored streak → `cadence`; nil → `cadence`.
  `clampEvery` of `[0, -5, 1.9, "12", 400, NaN, nil, "x", 365]` → `[1, 1, 1, 12, 365, 1, 1, 1, 365]`.
  `shareUnitWords(list)` → `(entry, entries)`; dataset → `(log, logs)`; time → `(session, sessions)`; `everyText(1, project)` → `1 milestone`;
  `(3, number)` → `3 logs`. Every label matches `^[A-Z][a-z ]+$`.

- Streak units: `logPostText({ Floss, event streak, streak 7, streakUnit week })` → `7-week streak on Floss.`;
  `({ Run, 5 km, streak 4, week })` → `Logged Run: 5 km · 4-week streak`; an unknown unit (`fortnight`) → `· 4-day streak`;
  `logCardEmbed({ Floss, streak, 3, month })` title → `3-month streak: Floss`; `accountabilityPost({ Floss, streak, figure
  { streak 1, week } })` → OG `unit=week` (`weeks` above 1), message `1-week streak on Floss.`; `logShareFigure` of a weekly
  toggle streak with entries on 12 and 18 Oct (one week) at `D(2026,9,18,20)` → `{ streak 1, streakUnit week }`.
- `payloadPlace` (node, 2026-11-01): `({ subject in a group this app made })` → `a private group`; `({ subject in an Open
  Social group })` → `a group`; `({ trackerUri in your personal space })` → `your private space`; a subject in your space
  and a tracker in a group this app made → `your private space or a private group`; a public subject → nil.
  `spaceRefusedToast(Open Social group subject)` → `That’s in a group, so it isn’t posted to Bluesky.`; `({})` → nil.
  `composeBlocker({ trackerUri in a group this app made })` → `{ space, 'This is in a private group, so it can’t go on
  Bluesky.' }`; in an Open Social group `This is in a group, …`; in your space `This is in your private space, …`.

### 5.18 Permalinks (`PermalinksTests`; check-tracker-models, check-shell, check-friends, computed)

`run.uri = at://did:plc:test/to.atpota.tracker.number/run`; `uris[2] = at://did:plc:auth/space/to.atpota.tracker.space.group/3kx/did:plc:me/to.atpota.tracker.time/3ky`.

- `recordPath(forUri: run.uri)` → `/profile/did:plc:test/to.atpota.tracker.number/run`; `(uris[2])` →
  `/space/did:plc:auth/to.atpota.tracker.space.group/3kx/did:plc:me/to.atpota.tracker.time/3ky`;
  `recordUri(did:plc:me, time NSID, 3ky, {did:plc:auth, to.atpota.tracker.space.group, 3kx})` → `uris[2]`. Computed: with suffix
  `edit/goal` → `…/run/edit/goal`; empty suffix → no trailing part; a bare space URI → nil; `recordUri(did:a, n, r)` → `at://did:a/n/r`;
  with space `{did:b, t, k}` → `at://did:b/space/t/k/did:a/n/r`.
- `parseRecordRoute`:

| Path | Result |
|---|---|
| `/profile/did:plc:me` | `.profile(did:plc:me, nil)` |
| `/profile/alice.bsky.social/activity` | `.profile(alice.bsky.social, "activity")` |
| `/profile/did:plc:me/nsid` | `.profile(did:plc:me, nil)` |
| `/profile/did:plc:me/to.atpota.tracker.number/run` | `.record(did:plc:me, number NSID, run, nil, nil)` |
| `…/run/history` | `.record(…, suffix "history")` |
| `/profile/did:plc:me/to.atpota.tracker.list/x/log` | `.record(…, list NSID, x, nil, "log")` |
| `…/number/run/edit/goal` | `.recordEdit(did:plc:me, number NSID, run, nil, "goal")` |
| `/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time/3ky/edit/categories` | `.recordEdit(did:plc:me, time NSID, 3ky, {did:plc:auth, t, 3kx}, "categories")` |
| `/space/a%3Ab/t/k/d/n/r/log` | `.record(d, n, r, {a:b, t, k}, "log")` |
| `/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time` | nil |
| `/profile/edit`, `/profile/Edit`, `/profile/%45dit`, `/trackers`, `""`, nil | nil |
| `/profile/%E0%A4%A`, `/profile/%E0%A4%A/to.atpota.tracker.number/r1/edit` (a malformed escape) | nil, no throw |
| `/profile/did:me/to.atpota.tracker.number/%E0%A4%A` | `.record(did:me, number NSID, "%E0%A4%A", nil, nil)` (only the actor is decoded) |
| `/profile/a%40b/trackers` | `.profile(a@b, "trackers")` |
| `/profile/did:plc:me/followers/` | `.profile(did:plc:me, "followers")` |
| `//profile//did:plc:me//` | `.profile(did:plc:me, nil)` |
| `/profile/did:plc:me/to.atpota.tracker.number/run/weird` | `.record(…, suffix "weird")` |
| `/profile/did:plc:me/to.atpota.tracker.number/run/edit` | `.recordEdit(…, section nil)` |
| `/space/a/t/k/d/n/r/history` | `.record(d, n, r, {a, t, k}, "history")` |
| `/space/a/t/k/d/n/r/edit` | `.recordEdit(d, n, r, {a, t, k}, nil)` |
| `/profile` | nil |
| `/profile/did:x/Trackers` | `.profile(did:x, nil)` (tabs are case-sensitive) |

- `splitAtUri(run.uri)` → `{did:plc:test, number NSID, run, nil}`; `(uris[2])` → `{did:plc:me, time NSID, 3ky, {did:plc:auth, to.atpota.tracker.space.group, 3kx}}`;
  `not-a-uri`, `""`, nil, `at://did:plc:x/only-two` → nil.
- `composer(forCollection:)` for `[dataset, time, game, list, number, project, "x"]` → `[formComposer, timeEntry, scorecard, logComposer, nil, nil, nil]`.
- `isFlowPath` true: `/check-in/evening`, `/check-in/evening/`, `/check-in/evening/done`, `/check-ins/morning`, `/check-ins/new`,
  `/trackers/new`, `/trackers/new/`, `/trackers/new/goal`, `/trackers/new/2`, `/profile/edit`, `/friends/groups/new`,
  `/friends/groups/new-group`, `/profile/Edit`, `/profile/EDIT/`, `/profile/%45dit`, `/profile/%65dit`,
  `/profile/<did>/to.atpota.tracker.number/run/edit`, `…/edit/goal`,
  `/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time/3ky/edit`. False: `/check-in/evening/other`, `/check-in`, `/check-ins`,
  `/trackers`, `/trackers/board`, `/`, `/friends`, `/profile`, `/profile/<did>/to.atpota.tracker.number/run`,
  `/profile/<did>/to.atpota.tracker.list/x/log`, `/quick-log`, `/compose`, `/settings`, nil, `/profile/edit/followers`
  (an actor named edit is a profile, not the editor), `/profile/%E0%A4%A` and its settings path (nothing throws).
  `firstRun: true` on `/` and `/friends` → true;
  `busy: true` on `/friends/groups` → true; `/friends/groups` alone → false.

### 5.19 Referrals and profile (`ReferralsTests`, `EffectiveProfileTests`; check-referrals)

- `referralSteps()` → `[(1, recruiter, Friend), (3, evangelist, Advocate), (10, ambassador, Ambassador), (25, nil, Champion)]`;
  `stepWords` → `["Recruiter badge · Friend rank", "Evangelist badge · Advocate rank", "Ambassador badge and rank", "Champion rank"]`.
- `badgeThreshold` for each referral badge: `> 0`, the test passes at it and fails one below; never → nil; a throwing test → nil; nil → nil.
- The steps' tiers equal `REFERRAL_TIERS`; for `n` in `[0, 1, 2, 3, 9, 10, 24, 25, 99]` the last reached tier equals `referralTier(n)`.
- `nextStep(0)` → `One person for the Recruiter badge`; `(1)` → `2 more for the Evangelist badge`; `(2)` → `1 more for the Evangelist badge`;
  `(3)` → `7 more for the Ambassador badge`; `(10)` → `15 more for the Champion rank`; `(25)` → nil; `(-4).at` → 1; `(2.7).left` → 1.
- `countWords({4, dark})` → not known, no figure, line contains `comes online soon`; `{live, loading}` → `{false, "", "", ""}`;
  `{0, unknown, offline}` → line contains `offline`; `{0, unknown}` → `may still be coming online`; `{0, live}` → known, `Nobody yet.`;
  `{3, unknown}` → `{true, 3, people, ""}`; `{1, live}` noun `person`; `{1200, live}` figure `1,200` (en-GB and en-US; computed:
  `locale de_DE` → `1.200`: the device locale, no longer en-GB); no reading repeats
  `joined through your link`; `{4, live, failed}` → not known, `Couldn’t count`; `{unknown, offline, failed}` → `offline`.
- `invitesModel({5, unknown, failed})` → not known, nothing reached, no next, xp 0. `{3, live}` → reached `[t, t, f, f]`, current
  `[f, t, f, f]`, `next.at 10`, progress `{3, 10, "3 of 10"}`, xp 300, tier Advocate, `xpEach 100`, people
  `["1 person", "3 people", "10 people", "25 people"]`. Unknown counts (`{7 dark}`, `{0 unknown}`, `{0 unknown offline}`, `{5 live loading}`)
  → nothing reached or current, no next/progress, tier nil, xp 0; `{0 live}` → known, no next; `{30 live}` → all reached, last current, no next.
- Honesty: across counts 0...30 and the three states, the serialized model and `nextStep` words never match
  `/premium|scheme|perk|supporter|free/i`; `omittedRewards` → `[(premiumSchemes, 3), (supporter, 10)]`.
- `answerWords(yes, Mira Okafor)` → `Thanks. Mira Okafor gets the credit.`; followed → `…, and you’re following them.`; offline →
  `Thanks. Mira Okafor gets the credit. It saves when you’re back online.`; `(yes, nil)` → `Thanks. They get the credit.`;
  no → `No problem. Nothing was saved.`; none → `That invite was already answered.`; self → `That link is your own, so there’s nothing to answer.`;
  failed → `Couldn’t save that. Try again.`; failed offline → `Couldn’t save that while you’re offline. Try again once you’re back online.`;
  nil → `""`. `inviteQuestion(Mira Okafor)` → `Did Mira Okafor invite you?`; nil → `Did someone invite you?`. `invitePublic` contains
  `public record` and `names who invited you`; none of these contains U+2014 or `!`.
- `EffectiveProfile.resolve({displayName Alex R, description 'Runs slowly.'}, {handle alex.test, displayName Alex Rivera, avatar https://x/me.jpg})` →
  `{hasCustom true, handle alex.test, displayName Alex R, description Runs slowly., avatarBlob nil, bannerBlob nil, bskyAvatarUrl https://x/me.jpg}`;
  nil custom → `displayName Alex Rivera`, `hasCustom false`; nil custom and no displayName → the handle; `{}` custom → `hasCustom false`.

---

## 6. Open questions and coordination notes

1. **Type-name collisions across specs.** (a) `Engagement` is the 01-model enum,
   a namespace in 13-screens §20, and a result struct in 03-services
   (`loadEngagement`). This spec puts the gate functions in
   `extension Engagement` (the enum); 03's struct should become
   `EngagementCounts`. (b) `FeedItem` is a placeholder struct in 03 and a
   namespace in 13; here it is one struct with static constructors
   (`FeedItem.mine`, `.fromRecords`, `.running`), and the text helpers are
   `FeedWords`. (c) 13-screens names `ChallengeView` as a TrackerKit type and
   also an app-target screen file `ChallengeView.swift` (D13): the app's
   SwiftUI view would shadow the TrackerKit enum, so this spec renames the
   TrackerKit side `ChallengeReadings`. (d) 13's `Profile.effective` becomes
   `EffectiveProfile.resolve` (a SwiftUI `Profile` screen is likely).
2. **`shareBoard.js` is listed twice** (12-screens `Boards/ShareBoard.swift`,
   this spec `Util/Social/Share/ShareBoard.swift`). Keep one file; this spec
   proposes the Share folder because it depends on `ShareText` and `RichText`,
   and it takes 12's `Dashboard` helper as a parameter.
3. **Lone surrogates.** `utf16Prefix` drops a high surrogate a JS cut would keep
   (`words`, `snippet`, `externalEmbed`, `logPostText`'s 140-unit note,
   `whoOf`'s 18-unit DID). The JS output would carry an unpaired surrogate into
   the UI or a record; Swift cannot. Confirm the drop (vs. keeping the whole
   pair, which would exceed the JS length by one unit).
4. **`parseRecordRoute` on malformed escapes**: settled. The web now returns
   null too (`decodeSeg`, 2.22), so Swift's nil matches it; the app router
   shows the address as no record rather than crashing, as the web does.
5. **Universal Links.** Share links point at the web origin (`/s?…&to=…&ref=…`).
   For an iOS user who has the app, `apple-app-site-association` on the web
   host must claim `/s`, `/profile/*` and `/space/*`, and the app must read
   `ref` before routing `to`. That is a deploy step on the web host (Vercel),
   outside TrackerKit; flagged for the app spec (23).
6. **`AppConfig.webAppOrigin` is required for sharing.** With no origin the JS
   produces relative links (useless outside the web app). The iOS app must
   ship a configured origin; when it is empty, `ShareCompose.composeBlocker`
   should arguably refuse with a new kind. The JS has no such case; this spec
   does not add one. Owner decision.
7. **`buildFeed` iteration order**: it walks `Object.entries(entriesByTracker)`;
   Swift dictionaries are unordered, so the port walks `trackers` order. This
   only changes order among items with identical `createdAt` strings. Accept.
8. **Locale.** The JS formats most dates and numbers in the device locale
   (`undefined`), but some words are English-only (2.0.3). `referrals.countWords`
   follows the device locale too (the web pinned it to en-GB until 7a9bedc).
   The port keeps exactly this mix; any localization of the English-only
   tables is a product decision, not a port task.
9. **`dayAfter('2026-13-01')` rolls to `2027-01-02`**, `goalPhrase` reads a
   count-basis list reach as "a day", `trackerTile` writes "of 1 steps",
   `groupBoardRows` gives every non-zero row a 0 bar on an `asc` board led by
   0 (and on any `asc` board where a member's `current` is `null`, which
   `Number(null)` reads as 0). All are JS behaviours the port reproduces;
   listed so nobody "fixes" one without the web.
10. **Foundation Models and App Intents** (22, 21) that compose or speak social
    text must call these functions (`ShareText` payload builders,
    `ShareCompose.composeBlocker`, `Engagement.canEngage`, `FeedItem.mine`'s
    privacy filter) instead of formatting their own; a generated post about a
    tracker in a space or off the profile must be refused by the same gates.
11. **The board card's old tagline.** On `origin/main` (efc5032)
    `shareBoard.js` still declares its own `TAGLINE = 'Track your habits and
    goals on the AT Protocol.'`, while every other card reads `APP_TAGLINE`
    (2.18). It looks like a leftover of the move to `constants/app.js`. The
    port copies it (`ShareBoard.tagline`) so a board post reads the same from
    either app; if the web fixes it, `ShareBoard` reads `AppWords.tagline` and
    the 5.17 board vector changes with it. Raise it with the web owner rather
    than fixing it on iOS alone.
12. **"[App name]" in real posts.** Every composed post and link card now
    names the app `AppWords.name`, which is the placeholder `[App name]` until
    D-14. Whether a post may go out saying "[App name]" before D-14 is open on
    the web too (00 §8 I-2; `docs/design/plan.md`, "Next session"). The port
    follows the web: the same constant, so both apps change together.
13. **The partial-read opening (wave 6b item E6, owner sign-off).** Every
    line about a read across a group's members that came back in part now
    opens `Not every member could be read` (true of a timeout, a budget cut
    and a listing cut alike); the four lines in 2.27 are that wording, landed
    in `1781e0f`. Flagged by the web for the owner's sign-off; the port copies
    it verbatim.
14. **Wave 6c, still in flight when this was read.** Three of its items touch
    `spacesView.js`, described here as the working tree had them on
    2026-11-01 09:05: G1 (`copyLockOf`, `OPEN_GROUP_COPY`: Duplicate makes no
    copy of a tracker in a group opened to anyone), G3 (`groupsListShort`,
    `challengesGroupsShort`: a list whose own listing failed says one may be
    missing) and G4 (`remoteSpaceWhy('partial')` now `…, and not all of it
    could be read. Try again later.`). If the verifier changes any of them,
    2.27, 3.8 and 5.16 change with it.
15. **`deleteMyDataWords` says "Your 1 tracker in it go for good."** The
    verb doesn't agree with a single thing (`go` for every count). The port
    copies it; the owner may want `goes` when the total is one (the web's
    fix, not iOS's alone).
16. **Words to sign off.** The group copy in 2.27 that came with the groups
    work (the gate's `refused` and `not-granted` lines, `hostedStateWords`,
    `groupRefusedPage`, `addAppRefusedWords`, `closedTrackerWords`,
    `CLOSED_STOP_WORDS`, `heldRowWords`, `heldSpacesLine`,
    `unreadSpaceWords`, `ownSpaceRecordState`'s lines, `activityFailWords`,
    `groupsListShort`, `OPEN_GROUP_COPY`), `createNetWords`, `joinSentence`'s
    hosted and open sentences, `spaceEngageWords`' group line,
    `spaceRefusedToast`, `payloadPlace`'s composer line and the streak units
    in posts are the web's, logged in `docs/design/plan.md` for the owner's
    sign-off; the port ships them verbatim and changes with the web.
17. **`GroupRowView` is an iOS-only shape.** The web passes whatever object a
    hook built (spaceStore's `groupRowFor`, `useGroupRows`' rows) and each
    function reads only the fields it needs; Swift flattens them into one
    struct (3.8) filled by the view models from 02's `SpaceStore.GroupRow`.
    02 and 13 should build it the same way; if 02 prefers to hand out this
    shape itself, the struct moves there and keeps its name.

---

## Verification log

Adversarial pass against the source (2026-10-20). Every scoped file in
`src/utils/` (28 modules) was read in full and diffed against sections 0 to
3; the export list of each module was matched against section 1 (all 320
exports present; `SUGGEST_MAX`, `ENDED_KEEP_DAYS`, `NAME_MAX`, `NOTE_MAX`
appear in sections 1 and 3 only, which is enough for constants). Vectors were
recomputed by importing the real modules under Node 22 with `TZ=Europe/London`,
once with the default `en-US` locale and once with `LC_ALL=en_GB.UTF-8`
(throwaway harness in the session scratchpad; `services/supabase.js` and bare
npm imports stubbed so `referrals.js` loads). Swift constructs were compiled
with the Swift 6.4.1 toolchain on Linux in Swift 6 language mode.

### What was checked (counts by category)

| Category | Checked | Wrong or incomplete |
|---|---|---|
| Constants, enums and verbatim copy (ENGAGEMENT_OPTIONS, FAILURE_WORDS, LOCK, TRIGGERS, SCRATCH_KINDS, DISCOVER_KINDS, both PROFILE_TABS, LEGACY_TAB, PER, RATING_WORDS, RESULT_WORD, LABEL_IDS order, INPUT_FAMILY, DEFAULT_INPUT, TEMPLATE_KEYS, CHALLENGE_SUBSTRATES, REFERRAL_TIERS, OMITTED_REWARDS, remoteSpaceWhy, spaceGate lines, blockWords, TYPE_WORD, APP_NAME/TAGLINE/TAIL, paths, cardGate and composeBlocker reasons, halfMade/deleteGroup words, notes, join words) | 34 | 0 |
| Algorithms read line by line (facets, clampPostText, postBudget, form encoding, toLocaleFixed, hashLabel, tidTime, rankRows, gapWords, clusterItems, occurrenceIndex, entryNames, both whenWords, windowDays, challengeWindow, dayIso, dayAfter, compatibleTrackers, goalForWin, editModel/editFields, groupBoardRows, canEngage, likeCountWithLocal, latestEntry, weekTile, goalPhrase, runGroupSteps, parseRecordRoute, isFlowPath, groupChoices, cardFigures, mergeOwnItems, logShareFigure, checkinSummaryPayload, accountabilityPost) | 38 | 3 (groupBoardRows, groupChoices, challengeWindow ambiguity) |
| Cross-cutting facts and rules (section 0, 2.0.x) | 22 | 4 (facts 5 and 10, whitespace set, the "exhaustive" length table) |
| Test vectors re-run against the JS (5.1 to 5.19: facets, clamp, budgets, hostOf, OG/share URLs, form encoding, toLocaleFixed, engagement truth table (49 cells), whenWords, amountText, itemReading, rowWords, entryNames, dailyTarget, dayAfter, authorsToRead, both ordinals, joinedCount, membersText, featuredKicker, challengeFigure, hash labels, tidTime, groupBoardRows, snippet, notification times and day groups (en-US and en-GB), goalPhrase (19 rows), kindWords, tileNames, countWords, tiles, midSentence, windowDays, group whenWords, rules (en-GB), whatWords, dayIso, rankRows, gapWords, ties, daysLogged, standingFor, togetherWords, goalForWin, emptyDraft, defaultDates, metricOf, groupChoices, editModel ×3, editFields, targetField, leaveModel, challengeEntries ordering, Crew rule sentences, spaceGate, recheckWords, halfMadeWords, runGroupSteps + resume, summary payload, fitPostLines, logPostText, logCardEmbed, blank-name accountability, inviteCardEmbed, composerPrivacy, mentionWords, invitesModel, stepWords, referral countWords, reportDetail, mergeNotes, words/whoOf, stampOf, goalPeriodWords, levelChip, widget share link, record/profile share paths, challengeWindow, paceLine, fmtDate, lifecycle, rankParticipants, clampEvery, parseRecordRoute, isFlowPath, bskyPostUrl, draftBudget, overWords, cleanMentions, report-share link, nextStep) | ~160 values | 0 (all section 5 values recomputed agree with the JS) |
| Swift sanity (compiled): optional-parameter closure passed as `occurrenceOf`; `Sendable` struct holding `(any Error)?`; `UInt128` shift and `Double(UInt128)` on Linux; enum cases with defaulted associated values; `FieldChange<T>`; string-raw-value enums with sentences; `` case `public` ``; static tuple arrays in extensions under strict concurrency; synthesized `Codable` with defaulted `var`s; `Optional<InviteAnswer>` vs `case .none`; `URLComponents` host/port; `CharacterSet.whitespacesAndNewlines` and `isWhitespace` vs the JS set | 13 | 4 (FeedItem Codable, `Mention` not Hashable, `.rich(` labels in 5.2, `dailyTarget` parameter type) |
| Cross-spec references (01, 02, 03, 04, 05, 12, 13) | 11 | 9 conflicts, listed below |

The benches were also run: `check-moderation` 28 passed, `check-sharing` 26,
`check-friends` 52, `check-groups` 39, `check-social-models` 233 (3 groups
skipped: esbuild not installed); `check-spaces` and `check-referrals` do not
start in this checkout (no `node_modules`), so their pure vectors were
recomputed directly instead.

### Corrections made (old → new)

1. Fact 5: "`friendsGroups`, `challengeView.whenText` and `shareText` use the
   first [instant lifecycle]" → `friendsGroups.challengeEntries` uses it (and
   hands it to `whenText`); `shareText` uses neither (it only calls
   `rankDescriptor`).
2. Fact 10: both number voices "shortest-decimal half-up" → "rounded half
   away from zero (ICU `halfExpand`)"; added `-1.005` → `"-1.01"` (half-up
   toward +∞ would give `"-1.00"`).
3. 2.0.1: "`CharacterSet.whitespacesAndNewlines` … has U+0085 and lacks
   U+FEFF" → it also has **U+200B** on swift-corelibs-foundation, and
   `Unicode.Scalar.Properties.isWhitespace` is wrong too (has U+0085, lacks
   U+FEFF); added "not U+200B" to the JS set.
4. 2.0.1 length table claimed "exhaustive" but missed three UTF-16 call
   sites → added `feedItem.whoOf` (`slice(0, 18)`), `shareText.logPostText`
   (`slice(0, 140)`), `friendsProfile.countWords` (`charAt(0)`).
5. 2.8 `groupChoices`: "TID time (from `skey`, else the URI's last segment)"
   → `tidTime(g.skey ?? lastSegment(uri))`: an empty-string `skey` does not
   fall back (re-run: `skey: ''` gives `Crew (1)`, `Crew (2)`); the made-day
   format and its locale spelled out.
6. 2.27 `groupBoardRows`: "`vals` finite currents" → `Number(r.current)`, so
   a `null` current counts as **0** in `vals` (the JS caller `useGroups`
   always writes `null` for unknown); Swift `nil` counts as 0 there. Re-run:
   `[1, 4 you, null]` on an `asc` board → fractions `[0, 0, 0]`, not
   `[1, 0.25, 0]`. Open question 9 extended to match.
7. 2.25 `challengeWindow`: the code block left `start`/`end` implicit →
   stated `start = parseDay(startDate)`, `end = parseDay(endDate)` (local
   noon), `now` the real instant.
8. "This spec builds on": "`12-screens-trackers.md`: `Dashboard.widgetTile`
   … `TrackerDraft.clampText` … `TrackerDraft.buildFields`" → defined in
   `05-utils-trackers.md` (`Util/Boards/Dashboard.swift`;
   `Util/Forms/TrackerDraft.swift` with the functions on `Drafts`).
9. 3.1 `OG.swift` row "`OG.imageURL`, `OG.shareURL`" (contradicted 3.10) →
   `AppLinks` instance methods `ogImageURL(_:)`, `shareURL(_:ref:)`,
   `buildAppLink(ref:path:params:)`, plus `OGKind`.
10. 3.3 "`CodingKeys` equal the JS keys, so the snapshot and the AppView row
    decode the same way" (with synthesized `Codable`) → synthesized
    `Decodable` throws `keyNotFound` for absent defaulted `var`s (compiled
    proof); `FeedItem` needs a hand-written `init(from:)` with
    `decodeIfPresent ?? default`.
11. 3.4 `dailyTarget(_ tracker: TrackerRef?)` → `TrackerValue?` (the prose
    and `decorateAppItem` only have a value; a `TrackerRef` cannot be
    synthesized without a substrate and URI).
12. 5.2 `.rich("@mira.test", mention: …)`, `.rich("@jonas.test", …)`,
    `.rich("@a.b", …)` → `.rich(text: …)` (the case is declared
    `rich(text:mention:link:tag:)`; the unlabeled form does not compile).
13. 2.15 `hostOf` Swift: `host?.lowercased()` → `(host ?? "").lowercased()`
    (a `mailto:` URL has no host and must read `""`), with the note that
    `URLComponents` keeps case and reports port 443, so both the lowercasing
    and the default-port drop are the port's job.

### Added

- 3.7: `Mention` must be `Hashable` for `ChallengeDraft` and `SharePayload`
  to compile (03 declares it `Equatable` only; synthesis cannot be added
  from another file).
- 3.9: the `InviteAnswer.none` / `` `self` `` traps (compiled: `switch a {
  case .none }` on `InviteAnswer?` matches nil, so `.none` prints `''`), and
  the same caution for `FailedCreate.none`.
- 2.24: `editFields` converts the draft's target text with `jsNumber`.
- 2.15: the IDN (punycode) deviation of `hostOf`, accepted.
- 5.0: how a Swift test passes the JS vectors that feed strings or junk to a
  numeric parameter (`jsNumber`, NaN read as the JS reads it).
- 3.2: the `JSText.trim` vs `jsTrim` naming note; 3.8: the missing
  `SpaceStoreSnapshot` note.

### Cross-spec conflicts (noted, not resolved)

1. **`FeedItem` shape and home.** 03-services declares a placeholder in
   `FeedService.swift` with `value/goal/rating/fields/fieldSchema/images` as
   `JSONValue`; this file puts the real struct in
   `Util/Social/Feed/FeedItem.swift` with typed fields (`Double?`, `Goal?`,
   `RatingDef?`, `[FieldValue]?`, `[FieldDef]?`, `[EntryImage]`).
2. **`Mention` conformance.** 03: `Sendable, Equatable, Codable`; 06 needs
   `Hashable` (`ChallengeDraft`, `SharePayload`).
3. **Draft helpers.** 05 names `Drafts.clampText(_:graphemes:bytes:)` and
   `Drafts.buildFields(_:now:) -> JSONObject` (non-optional, takes `now`);
   06 writes `TrackerDraft.clampText` and types the injected builder
   `(TrackerDraft) -> JSONObject?` (`Challenge.templateFromDraft`,
   `buildTemplate`).
4. **`Dashboard` as a value.** 05 lists `Dashboard` ("every export") in
   `Util/Boards/Dashboard.swift`, by all appearances a namespace; 06's
   `ShareBoard` takes `dashboard: Dashboard` / `board: Dashboard` instances
   "constructed with `now`, calendar and locale".
5. **`SpaceStoreSnapshot`** (06 `SpaceGateInput.init`) does not exist in
   02-store, which has `@MainActor @Observable final class SpaceStore`.
6. **OG helpers.** 13-screens calls `OG.shareUrl(kind:title:…)` /
   `ogImageUrl`; 06 has `AppLinks.shareURL(_:ref:)` / `ogImageURL(_:)`
   instance methods on an injected origin.
7. **`jsTrim`.** 02-store and 03-services call a free `jsTrim` they say lives
   in 06's `JSText.swift`; 06 declares `JSText.trim`.
8. **Renames already listed in section 6** (still open): 13's
   `ChallengeView` vs 06 `ChallengeReadings`; 13's `Profile.effective` vs
   `EffectiveProfile.resolve`; `Engagement` as enum / namespace / 03 struct;
   `ShareBoard.swift` in 12 (`Boards/`) and here (`Share/`).
9. **`RunningClock` declared twice** (01-model and 02-store, identical keys);
   `FeedItem.running` takes it, so one of them must go.

### Residual concerns

- Fixture-dependent vectors (Run's 14.1 km tile, own check-in cards, the
  Weekly review board, the space board) were not recomputed from
  `scripts/preview/fixture.mjs` outputs here; they are covered by the
  passing `check-friends`, `check-groups` and `check-sharing` runs, and the
  fixture values restated in 5.0 (Autumn's `…T11:00:00.000Z` start from local
  noon in BST, `…T12:00:00.000Z` end after the clocks change) were confirmed
  against the fixture source.
- `buildFeed`'s `localeCompare` on timestamps is ported as plain `<`
  (02-store's rule). That is exact for the fixed ASCII formats the app
  writes, but ICU orders `:` before digits where ASCII does not; a stored
  offset form (`+01:00`) compared against a `Z` form could in principle sort
  differently.
- Lone-surrogate drops (`utf16Prefix`) and the `parseRecordRoute` URIError
  → nil mapping remain owner decisions (section 6 items 3 and 4).
- `hostOf` punycode deviation is accepted on the grounds that only the app's
  own ASCII host is shown; a future caller showing arbitrary link hosts would
  need IDNA.
- While compiling Swift snippets this pass created a build directory in a
  pre-existing scratch folder another task had used; the build files were
  removed afterwards, but a scratch `main.swift` there may have been
  replaced. Nothing in the repo was touched other than this file.

### 2026-10-31: refresh against the web at `origin/main` (efc5032)

Written from the web at 80b1978; this pass brought it to `origin/main`
(efc5032). Every in-scope module was diffed `80b1978..origin/main`: nine
changed (`engagement.js`, `friendsFeed.js`, `groups.js`, `challengeEdit.js`,
`shareText.js`, `shareBoard.js`, `permalinks.js`, `referrals.js`,
`spacesView.js`; `og.js` changed comments only, and `api/og.js` now ignores
`hue`, which nothing here sends), plus the new `constants/app.js`. Behaviour
and copy were read from `git show origin/main:<path>`. `check-friends` (55),
`check-groups` (39), `check-sharing` (26) and `check-social-models` (355)
pass on an extract of `origin/main` under `TZ=Europe/London`; the new and
changed vectors in section 5 were recomputed there with a throwaway harness
(en-GB where the group says so). No Swift toolchain was available, so the
changed Swift sketches were not compiled.

Changed:

- Engagement (0 fact 7, 2.10, 3.9, 5.4): `canEngage` refuses every mode with
  no viewer (was: `everyone` passed signed out), for the signed-out public
  pages (D-22). Added `needsViewerEdge`, `FOLLOWS_UNKNOWN`, `FOLLOW_WAITS`
  (verbatim) keyed by 05's `OwnRecordsState`.
- Likes (0 fact 8, 2.3, 2.10, 3.4, 3.9, 5.4, 5.8): `likeCountWithLocal`,
  `cardLikes` and `cardFigures` take `known`/`likesKnown` and `unliked`, so
  the AppView's `likedByMe` stands until the store has read your likes;
  `cardFigures` also presses the like an open thread read
  (`ThreadReading.liked`).
- `cardGate` (2.3, 3.4, 5.8): no viewer → refused with no sentence (before
  the space check); the `own` option says why a gate that needs your follow
  waits.
- Groups (1.8, 2.8, 3.7, 4, 5.13): `rowSubtitle` → `rowLine` (`{ rule, when,
  words }`); `gapWords` says `Level with 1st` when everyone shares 1st.
- Challenge edit (1.13, 2.24, 3.6, 5.14): `LOCK.laterUnknown` for the end
  while who joined is unknown, also as `editFields`' message; `leaveModel`
  takes `participations` and `nameOf` and returns `also` and `note` ("It also
  counts for …").
- Sharing (0 fact 13, 1.21, 1.23, 2.16, 2.18, 3.10, 5.17): `APP_NAME` and
  the tagline come from `constants/app.js` (`[App name]`, `Check in once or
  twice a day. Track anything.`), read as `AppWords` (01 §4.17);
  `shareBoard.js` keeps the old tagline (section 6 item 11); every
  `shareBoard` function takes `now`, and `ShareBoard` takes `now`, `cal`,
  `locale` instead of a `Dashboard` instance (resolves cross-spec conflict 4
  above).
- Permalinks (2.22, 3.11, 5.18, section 6 item 4): a malformed escape parses
  as nil instead of throwing, so the earlier "only deviation" and the
  residual concern on it are gone; `/profile/edit` matches in any case and
  escaped, in both `parseRecordRoute` and `isFlowPath`.
- Referrals (2.0.2, 2.14, 3.2, 3.9, 5.19, section 6 item 8):
  `countWords`' figure uses the device locale (was pinned to en-GB);
  `JSLocaleNumber.enGB` removed; `countWords` and `invitesModel` take
  `locale`.
- 3.1's conventions paragraph now defers to 00 C-31 (no `now`/`cal`/`locale`
  defaults); parameters added here have none. Section 4's step 11 names 05
  (not 12) for `Dashboard`.
- Cross-file pass (same day), from the other specs' editors, checked against
  `origin/main` (`homeModel.js`, `groups.js`): 2.8 "Ranks" and section 4's step 7
  say 05's `HomeModel.rankLine` wraps `gapWords` (05 depends on `Groups`,
  `groups.js` imports nothing from 05) and that `fmt` takes 05's
  `HomeModel.daysFmt`; 5.1 drops the leftover `enGB(1200)` vector (the
  function is gone). Already here: `gapWords` says `Level with 1st` when
  everyone shares 1st; `ShareText.appName`/`.tagline` read `AppWords` and
  the share vectors use them; `canEngage` with no viewer is false.
- Verification pass (same day): every hunk was read against `origin/main`
  (`engagement.js`, `friendsFeed.js`, `groups.js`, `challengeEdit.js`,
  `shareText.js`, `shareBoard.js`, `permalinks.js`, `referrals.js`,
  `constants/app.js`, `app/nav.js#tabForPath`). check-friends 55,
  check-groups 39, check-sharing 26 and check-social-models 355 pass on an
  extract of efc5032; the 5.17 board vectors (the card's title and
  description, `chartLine` at `ARTBOARD_NOW`, not shareable 120 days later),
  the 5.13 tie rows, `rowLine({})`, `needsViewerEdge`/`needsOwnerEdge` and
  the signed-out `canEngage` row were recomputed there and match. Corrected:
  3.1's conventions paragraph said every parameter added on 2026-10-31 has
  no default; it is the `now`, `cal` and `locale` ones (`cardLikes`' `known`
  and `unliked` keep the JS defaults). The 2.22 space branch's decode line
  is the web's shared `decodeSeg` rule only; the `/space/…` form itself is
  unchanged.

Left for the spaces pass (unchanged here, though the web changed or will
change them): `spacesView.remoteSpaceWhy` gained `signedout` ("It’s kept in
a private space, which only its members can open once signed in."), not
added to 2.27, 3.8 or 5.16; and everything 06-14 of the drift report lists
(2.8's space-backed group rows, 2.9, the `/space/…` permalink form beyond
the shared decode rule, 3.7's group parts, 3.8, 5.0 and 5.13's space
fixtures).

### 2026-11-01: pass 2, against this branch (working tree over `5395742`)

`git diff efc5032` over this spec's scope changes ten modules, all read
whole at the working tree (and `spacesView.js` read again at 09:05, after
wave 6b's `1781e0f` and with wave 6c's edits in place): `spacesView.js`
(rewritten: the alpha's gate reasons, both kinds of group, the partial
lines, held records, records this session can't show; 2.27 is new from the
source), `groups.js` (`readingOf`, `rankedBoard`, `figureOf`, `boardNote`
and `togetherWords` by the figure, `eyebrowFor`'s `open`, the two kinds of
group, `joinSentence`'s options, `takePartWords`), `spacesCreate.js` (the
name before the people, never the owner), `friendsFeed.js`
(`spaceEngageWords`, `followsNobody`), `friendsGroups.js` (`challengeFigure`'s
null, `stripGroups`, `groupTileWords`), `challenge.js` (`challengeLifecycle`
by local days, `challengeProgressFor` at the close), `challengeView.js`
(`readingOf` in `heroReading` and `paceLine`), `shareText.js` and
`shareLog.js` (streak units), `shareCompose.js` (`payloadPlace`,
`spaceRefusedToast`). Changed here: facts 4, 5, 15, 18, 19; the inventory
(1.3, 1.6, 1.8, 1.10, 1.11, 1.12); 2.3 (`spaceEngageWords`, `followsNobody`,
the feeds' read rules from 03), 2.6, 2.8, 2.16, 2.17, 2.19, 2.22's note, 2.23,
2.25, 2.26 and 2.27 (rewritten); 3.1, 3.2 (`JSLocaleNumber.plain` dropped
for 04's `JSFormat.formatNum`, as 00 §5 maps it), 3.4, 3.5, 3.6, 3.7, 3.8
(rewritten, with `GroupRowView`), 3.10; 5.1, 5.8, 5.11, 5.13, 5.15, 5.16
(rewritten), 5.17; open questions 13 to 17.

Every new row in section 5 was run in node 22 under `TZ=Europe/London`
(`LC_ALL=en_GB.UTF-8` for the en-GB groups; New York for the lifecycle row)
against the working-tree modules, or copied from the check scripts that
assert it. `check-spaces` (160), `check-groups` (98), `check-friends` (60),
`check-social-models` (429) and `check-sharing` (30) pass on the working
tree with wave 6c's edits in it. No Swift was compiled.


### 2026-11-01: final sweep (working tree over `a1a2ca3`)

Against the final code sweep's working tree over `a1a2ca3` (S1 to S8, uncommitted when read on 2026-11-01; its line numbers are cited as that tree has them). Changed:

- 2.8: `newTrackerGroupCode(row, { gate, covered })` is new and
  `newTrackerGroupWords` takes `{ gate, covered, copy }`: a group left out
  of `writableGroups` only because private spaces don't work here or the
  sign-in doesn't cover `hostedGroup` says so (S3); `copy` gives Duplicate's
  form of the same sentence (S7). Inventory 1.8 and 3.7 follow.
- 2.27: `OPEN_GROUP_COPY` is now derived (`Its group is open to anyone, so a
  copy can’t go in it.`); `copyLockOf` takes `{ writable, gate, covered }`
  and `joinCopyLockOf` `{ gate, covered }`, both answering
  `newTrackerGroupCode`'s codes; `remoteSpaceWhy`, `unreadSpaceWords`,
  `activityFailWords` and `ownSpaceRecordState` take the group's kind, so an
  Open Social group reads `a group` (S2). Inventory 1.11 and 3.8 follow,
  with `group: GroupKind?` in Swift.
- 2.3's note on the thread: `useThread` now passes the viewer (S1).
- The toast line numbers in 2.27's lead (`trackerStore.js:2590`,
  `spaceStore.js:904-952`) are the working tree's.
- 5.13 and 5.16: new vectors for the codes, the copy form, the join and
  Duplicate locks and the kind-worded lines, all run in node 22
  (`TZ=UTC`) over the working-tree modules.

`check-groups` (111), `check-friends` (60), `check-social-models` (445) and
`check-store` (271) pass on that tree (`TZ=UTC`). No Swift was compiled.
